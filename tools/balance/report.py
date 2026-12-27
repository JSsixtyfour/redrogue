"""Red Rogue balance report: runs model.py across the configs that matter for
tuning and writes BALANCE_REPORT.md plus one CSV per section.

Doesn't duplicate any ROM-mirroring logic: everything here calls parse.load_all,
model.simulate, model.summarize and model.format_round_table. If a number looks
wrong, the bug is in model.py, not here.

Usage:
  python tools/balance/report.py --runs 2000
  python tools/balance/report.py --runs 2000 --witch-exp-start-count 17 --no-history
  python tools/balance/report.py --out "K:/Other computers/My Laptop/Red Rogue Files/balance"
"""

from __future__ import annotations

import argparse
import csv
import json
import statistics
import subprocess
import sys
import time
from dataclasses import replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import curve  # noqa: E402
import model  # noqa: E402
import movesets  # noqa: E402
import parse  # noqa: E402
import stat_exp  # noqa: E402

ROOT = Path(__file__).resolve().parents[2]
# One row per report on the unmodified knobs (no --set), committed with the
# tree, so the economy can be compared across tuning passes. The dated report
# folders under --out are local and per machine; this file is the history.
HERE = Path(__file__).resolve().parent
HISTORY_CSV = HERE / "data" / "economy_history.csv"
HISTORY_ROWS_SHOWN = 12
# The moveset mirror rolls every slot of every battle, so its section uses at most this many
# runs however many the report asks for (the shares settle well before 2000).
MOVESET_RUNS_CAP = 300
# Stat exp averages settle within 1% well before this many runs.
STAT_EXP_RUNS_CAP = 200

# Battle terms: least-squares fit over the WON battles in
# tools/balance/data/battle_time.csv (calibrate_battle_time.py, 2026-09-25):
# sec = 17.8 + 15.3 x enemy mons, ~9.2 s per turn. That is a FLOOR: the harness
# taps A as fast as it can and the clock starts at the first battle menu, so the
# trainer intro and a human's reading time are not in it. The overworld term is
# still a placeholder; one real timed run replaces it.
CALIBRATION = {
    "source": "battle terms measured (fast-tap floor); overworld placeholder",
    "fixed_sec_per_trainer_battle": 18,
    "sec_per_enemy_mon": 15,
    "sec_per_wild_battle": 33,          # the fit at one mon
    "overworld_sec_per_stage": 180,
}

TARGET_DURATION_SEC = 2 * 3600
GROUP_SHORT = [c.removeprefix("GROWTH_").lower() for c in model.GROWTH_CURVES]


def config_row(cfg: model.Config) -> dict:
    return {
        "difficulty": cfg.difficulty,
        "exp_all": "off" if cfg.exp_all is None else cfg.exp_all,
        "policy": cfg.policy,
        "take_wild": cfg.take_wild,
        "witch_exp_start_count": cfg.witch_exp_start_count,
    }


def write_csv(path: Path, rows: list[dict]) -> None:
    if not rows:
        return
    fieldnames = list(rows[0].keys())
    with path.open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fieldnames)
        w.writeheader()
        w.writerows(rows)


def duration_estimate(g: parse.GameData, run: model.Run) -> float:
    """Sigma battles * sec-per-battle(mons) + Sigma stages * overworld_sec (see CALIBRATION)."""
    sec = 0.0
    for bt in run.battles:
        if bt.trainer:
            sec += CALIBRATION["fixed_sec_per_trainer_battle"] + CALIBRATION["sec_per_enemy_mon"] * len(bt.mons)
        else:
            sec += CALIBRATION["sec_per_wild_battle"]
    sec += len(run.stages) * CALIBRATION["overworld_sec_per_stage"]
    return sec


def sink_price_yen(g: parse.GameData, knob: str) -> int:
    """A lobby sink price in yen. The salesman and TM knobs are ONE BCD byte of
    THOUSANDS since 2026-09-28 ($20 = 20,000; the ROM splits it across the top
    two money bytes, see the *_WORD DEFs). The Move Tutor fees and the
    daycare's per-level fee are plain integers (encoded with bcd3)."""
    if knob.startswith(("MOVE_TUTOR_PRICE", "DAYCARE_PRICE")):
        return g.knobs[knob]
    return model.bcd(g.knobs[knob]) * 1000


TM_TIERS = ("F", "D", "C", "B", "A", "S")


def shop_prices(g: parse.GameData) -> dict[str, int]:
    """Every price the economy sections quote, in yen. Vitamins (HP Up,
    Protein, Iron, Carbos, Calcium) share one price; the report reads HP Up's
    and checks the rest match."""
    vit = {g.item_prices[i] for i in ("HP_UP", "PROTEIN", "IRON", "CARBOS", "CALCIUM")}
    if len(vit) != 1:
        raise ValueError(f"vitamin prices differ: {sorted(vit)}")
    out = {
        "full_restore": g.item_prices["FULL_RESTORE"],
        "revive": g.item_prices["REVIVE"],
        "vitamin": g.item_prices["HP_UP"],
        "pp_up": g.item_prices["PP_UP"],
        "rare_candy": g.item_prices["RARE_CANDY"],
        "salesman_pokeball": sink_price_yen(g, "SALESMAN_PRICE_POKEBALL_BCD"),
        "daycare_level": sink_price_yen(g, "DAYCARE_PRICE_PER_LEVEL"),
    }
    for t in TM_TIERS:
        out[f"tm_{t}"] = sink_price_yen(g, f"TM_PRICE_{t}_BCD")
    for t in TM_TIERS:
        out[f"tutor_{t}"] = sink_price_yen(g, f"MOVE_TUTOR_PRICE_{t}")
    return out


# Battle.kind -> the money source it is reported under.
MONEY_SOURCES = {
    "route": "route trainers", "route_final": "route trainers",
    "gym_trainer": "gym trainers", "gym_final": "gym trainers",
    "leader": "gym leaders",
    "miniboss": "mini-bosses", "victory_road": "mini-bosses",
    "stage_event": "stage events",
    "wild_trainer": "wild-area trainers", "wild_trainer_final": "wild-area trainers",
    "oak_rival": "Oak's Lab rival",
    "e4": "Elite Four (unspendable)", "champion": "Champion (unspendable)",
}


# MONEY_SOURCES bucket -> economy_history.csv column (spendable sources only).
HISTORY_SOURCES = {
    "route trainers": "from_route_trainers",
    "gym trainers": "from_gym_trainers",
    "gym leaders": "from_gym_leaders",
    "mini-bosses": "from_mini_bosses",
    "stage events": "from_stage_events",
    "wild-area trainers": "from_wild_area_trainers",
    "Oak's Lab rival": "from_oak_rival",
    "starting money": "from_starting_money",
}


def money_by_source(g: parse.GameData, cfg: model.Config, runs: list[model.Run]) -> dict[str, float]:
    """Mean yen per run from each MONEY_SOURCES bucket, plus the starting money."""
    totals: dict[str, float] = {"starting money": model.bcd(g.knobs["START_MONEY"]) * len(runs)}
    for run in runs:
        for bt in run.battles:
            won = model.money_for(g, bt, cfg.amulet_coin, cfg.difficulty)
            if won:
                src = MONEY_SOURCES.get(bt.kind, bt.kind)
                totals[src] = totals.get(src, 0) + won
    return {k: v / len(runs) for k, v in totals.items()}


def money_match_range(g: parse.GameData, cfg: model.Config, runs: list[model.Run]) -> dict[str, float]:
    """Mean yen per run from the Money Match bet fights: what the model credits
    (the ordinary prize B) and what MoneyMatchApplyPayout could pay instead,
    B x k / 8 with k 1..MONEY_MATCH_DECAY_STEPS by the turns taken. The model
    does not count turns, so only the range is known."""
    k_max = g.constants["MONEY_MATCH_DECAY_STEPS"]
    ordinary = low = high = 0
    for run in runs:
        for bt in run.battles:
            if bt.bet:
                won = model.money_for(g, bt, cfg.amulet_coin, cfg.difficulty)
                ordinary += won
                low += won // 8
                high += won * k_max // 8
    n = len(runs)
    return {"ordinary": ordinary / n, "min": low / n, "max": high / n}


def git_commit() -> str:
    try:
        sha = subprocess.run(["git", "rev-parse", "--short", "HEAD"], cwd=ROOT, capture_output=True,
                             text=True, check=True).stdout.strip()
        dirty = subprocess.run(["git", "status", "--porcelain", "--untracked-files=no"], cwd=ROOT,
                               capture_output=True, text=True, check=True).stdout.strip()
        return sha + ("+dirty" if dirty else "")
    except (OSError, subprocess.CalledProcessError):
        return "unknown"


# =============================================================================
# Sections
# =============================================================================

# The headline configs. With EXP Share on, every party mon gets the same cut of
# every KO whoever lands it, so carry and rotate are the same run and only one
# is shown. With it off, the two are the extremes of how a player spreads KOs.
HEADLINE_CONFIGS = (
    ("EXP Share on", "equal", "rotate"),
    ("EXP Share off, carry (the starter takes every KO)", None, "carry"),
    ("EXP Share off, rotate (KOs spread across the party)", None, "rotate"),
)


def section_headline(g: parse.GameData, args, out: Path) -> list[str]:
    lines = ["## 1. Headline: HARD (the balance baseline), EXP Share on vs off\n",
             "Target: player's level ~ the enemy ace's level - 2 (the gym leader's ace at Gyms 1-8). "
             "Gaps are vs that target, Medium Slow curve; rows with `|gap| > 3` are bolded. "
             "`ace` is the starter, `team` the party average.\n"]
    all_rows = []
    args.headline = {}

    def gap_str(gap: float) -> str:
        return f"**{gap:+.1f}**" if abs(gap) > 3 else f"{gap:+.1f}"

    for title, exp_all, policy in HEADLINE_CONFIGS:
        cfg = model.Config(difficulty="hard", exp_all=exp_all, policy=policy)
        runs = model.simulate(g, cfg, args.runs, args.seed)
        rows = model.summarize(g, runs)
        args.headline[title] = rows
        lines.append(f"### {title}\n")
        lines.append("| checkpoint | battles | enemy ace | ace (p10-p90) | ace gap | team avg | team gap "
                     "| spendable money |")
        lines.append("|---|---|---|---|---|---|---|---|")
        for r in rows:
            target = r["enemy_ace"] - 2
            lines.append(f"| {r['label']} | {r['battles']:.0f} | {r['enemy_ace']:.1f} "
                         f"| {r['ace_medium_slow']:.1f} ({r['ace_medium_slow_p10']}-{r['ace_medium_slow_p90']}) "
                         f"| {gap_str(r['ace_medium_slow'] - target)} | {r['team_medium_slow']:.1f} "
                         f"| {gap_str(r['team_medium_slow'] - target)} | {r['spendable']:,.0f} |")
            all_rows.append({**config_row(cfg), **r, "team_gap_medium_slow": r["team_medium_slow"] - target})
        lines.append("")
    write_csv(out / "headline.csv", all_rows)
    return lines


def section_difficulty(g: parse.GameData, args, out: Path) -> list[str]:
    lines = ["## 3. Per difficulty (EXP Share on)\n"]
    all_rows = []
    for diff in model.DIFFICULTIES:
        cfg = model.Config(difficulty=diff, exp_all="equal", policy="rotate")
        runs = model.simulate(g, cfg, args.runs, args.seed)
        rows = model.summarize(g, runs)
        lines.append(f"### {diff}\n")
        lines.append(model.format_round_table(rows, cfg))
        lines.append("")
        for r in rows:
            all_rows.append({**config_row(cfg), **r})
    write_csv(out / "per_difficulty.csv", all_rows)
    return lines


def section_witch_exp(g: parse.GameData, args, out: Path) -> list[str]:
    """Keep the baseline unchanged; compare one explicitly timed prize scenario."""
    start = args.witch_exp_start_count
    if start is None:
        return []
    baseline = model.Config(difficulty="hard", exp_all="equal", policy="rotate")
    alternative = replace(baseline, witch_exp_start_count=start)
    base_rows = model.summarize(g, model.simulate(g, baseline, args.runs, args.seed))
    prize_rows = model.summarize(g, model.simulate(g, alternative, args.runs, args.seed))
    if start == 0:
        timing = "from the Oak's Lab rival battle"
    elif start <= g.knobs["NUM_ROGUE_ROUNDS"] * g.knobs["ROUND_BATTLES"]:
        rnd = (start - 1) // g.knobs["ROUND_BATTLES"] + 1
        step = (start - 1) % g.knobs["ROUND_BATTLES"] + 1
        timing = f"round {rnd}, battle-count step {step}, after {rnd - 1} badges"
    else:
        timing = "during or after the finale"
    lines = ["## Witch EXP prize: alternative trajectory\n",
             f"Same {args.runs} seeds as the HARD, EXP Share on baseline. The alternative owns "
             f"the permanent +10% EXP prize before every battle whose `wBattleCount >= {start}` "
             f"({timing}). "
             "This is an acquisition-time scenario, not a simulation of witch offers or challenge "
             "battles. Other report sections retain the no-prize baseline.\n",
             "| checkpoint | starter baseline | starter with prize | change | team baseline | team with prize | change |",
             "|---|---|---|---|---|---|---|"]
    csv_rows = []
    for base, prize in zip(base_rows, prize_rows):
        row = {"label": base["label"], "witch_exp_start_count": start,
               "starter_baseline": base["ace_rolled"], "starter_with_prize": prize["ace_rolled"],
               "starter_change": prize["ace_rolled"] - base["ace_rolled"],
               "team_baseline": base["team_rolled"], "team_with_prize": prize["team_rolled"],
               "team_change": prize["team_rolled"] - base["team_rolled"]}
        csv_rows.append(row)
        lines.append(f"| {row['label']} | {row['starter_baseline']:.2f} | {row['starter_with_prize']:.2f} "
                     f"| {row['starter_change']:+.2f} | {row['team_baseline']:.2f} "
                     f"| {row['team_with_prize']:.2f} | {row['team_change']:+.2f} |")
    lines.append("\nLevels use each rolled Pokemon's own growth curve.\n")
    write_csv(out / "witch_exp.csv", csv_rows)
    return lines


def section_wild_vs_route(g: parse.GameData, args, out: Path) -> list[str]:
    lines = ["## 4. Route vs wild area (take_wild 0.0 vs 1.0; forced areas happen in both)\n",
             "Encounter-rolling steps come from ROM-generated layouts measured by "
             "`measure_wild_paths.py` (`tools/balance/data/wild_paths.json`), per wild-area "
             "type, on the `full` route (every ball, then the boss).\n"]
    all_rows = []
    cfgs = {"take_wild=0.0": model.Config(difficulty="hard", exp_all="equal", policy="rotate", take_wild=0.0),
            "take_wild=1.0": model.Config(difficulty="hard", exp_all="equal", policy="rotate", take_wild=1.0)}
    results = {}
    for name, cfg in cfgs.items():
        runs = model.simulate(g, cfg, args.runs, args.seed)
        rows = model.summarize(g, runs)
        results[name] = rows
        for r in rows:
            all_rows.append({**config_row(cfg), "label": name, **r})
    lines.append("| checkpoint | ace MedSlow (wild 0.0) | ace MedSlow (wild 1.0) | delta ace | "
                 "money (0.0) | money (1.0) | delta money |")
    lines.append("|---|---|---|---|---|---|---|")
    for r0, r1 in zip(results["take_wild=0.0"], results["take_wild=1.0"]):
        d_ace = r1["ace_medium_slow"] - r0["ace_medium_slow"]
        d_money = r1["spendable"] - r0["spendable"]
        lines.append(f"| {r0['label']} | {r0['ace_medium_slow']:.1f} | {r1['ace_medium_slow']:.1f} "
                     f"| {d_ace:+.1f} | {r0['spendable']:,.0f} | {r1['spendable']:,.0f} | {d_money:+,.0f} |")
    lines.append("")
    write_csv(out / "route_vs_wild.csv", all_rows)
    return lines


def section_money(g: parse.GameData, args, out: Path) -> list[str]:
    lines = ["## 5. Money: spendable earnings, converted to purchases\n",
             "Every money figure in this report is **spendable**: cumulative earned (starting money "
             "included) minus Elite Four and Champion winnings. Those five battles run back to back "
             "with no shop between them and the run ends after the Champion, so that money can't buy "
             "anything (`model.DEAD_MONEY_KINDS`). Spending isn't modelled. Purchases are what that "
             "amount alone could buy of one item, not a shopping plan.\n"]
    cfg = model.Config(difficulty="hard", exp_all="equal", policy="rotate")
    runs = model.simulate(g, cfg, args.runs, args.seed)
    rows = model.summarize(g, runs)
    prices = shop_prices(g)
    spend = statistics.mean(r.spendable_money for r in runs)
    total = statistics.mean(r.total_money for r in runs)
    lines.append(f"Per run: **Y{spend:,.0f} spendable** of Y{total:,.0f} earned; "
                 f"Y{total - spend:,.0f} ({(total - spend) / total:.0%}) is Elite Four + Champion "
                 "prize money and is excluded.\n")

    lines.append("### Where the money comes from (mean per run)\n")
    lines.append("| source | yen | share of earned |")
    lines.append("|---|---|---|")
    sources = money_by_source(g, cfg, runs)
    for src, yen in sorted(sources.items(), key=lambda kv: -kv[1]):
        lines.append(f"| {src} | {yen:,.0f} | {yen / total:.0%} |")
    lines.append("")
    mm = money_match_range(g, cfg, runs)
    lines.append(f"**Money Match approximation.** The Forest and Cave Gamblers bet: the prize is the ordinary "
                 f"one x k/8, k from 1 to 16 by the turns taken. The model credits the ordinary prize "
                 f"(Y{mm['ordinary']:,.0f} per run, inside wild-area trainers). The bet could make it anywhere "
                 f"from Y{mm['min']:,.0f} to Y{mm['max']:,.0f}, so every spendable figure here carries "
                 f"{mm['min'] - mm['ordinary']:+,.0f} / {mm['max'] - mm['ordinary']:+,.0f}.\n")

    lines.append("### Prices\n")
    lines.append("| item | price |")
    lines.append("|---|---|")
    names = {"full_restore": "Full Restore", "revive": "Revive", "vitamin": "Vitamin / HP Up",
             "pp_up": "PP Up", "rare_candy": "Rare Candy", "salesman_pokeball": "salesman Pokeball",
             "daycare_level": "daycare level"}
    names |= {f"tm_{t}": f"TM grade {t}" for t in TM_TIERS}
    names |= {f"tutor_{t}": f"tutor grade {t}" for t in TM_TIERS}
    for key, label in names.items():
        lines.append(f"| {label} | Y{prices[key]:,} |")
    lines.append("")

    lines.append("### Purchasing power at each checkpoint\n")
    lines.append("| checkpoint | spendable | Full Restores | Revives | Vitamins | PP Ups | "
                 "TMs (C) | TMs (B) | TMs (S) | tutor (B) | salesman Pokeballs | daycare levels |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|")
    buys = ("full_restore", "revive", "vitamin", "pp_up", "tm_C", "tm_B", "tm_S", "tutor_B",
            "salesman_pokeball", "daycare_level")
    all_rows = []
    for r in rows:
        m = r["spendable"]
        all_rows.append({**config_row(cfg), **r, **{f"buy_{k}": m / prices[k] for k in buys}})
        lines.append(f"| {r['label']} | {m:,.0f} | " + " | ".join(f"{m / prices[k]:.1f}" for k in buys) + " |")
    lines.append("")
    write_csv(out / "money.csv", all_rows)
    write_csv(out / "money_sources.csv", [{"source": k, "yen_per_run": v} for k, v in sources.items()])
    args.economy = {"rows": rows, "runs": runs, "spend": spend, "total": total,
                    "sources": sources, "prices": prices, "money_match": mm}
    return lines


def section_duration(g: parse.GameData, args, out: Path) -> list[str]:
    marker = CALIBRATION["source"]
    lines = [f"## 7. Duration (partly calibrated: {marker})\n",
             "Coefficients: " + ", ".join(f"{k}={v}" for k, v in CALIBRATION.items() if k != "source") + ".\n",
             "Battle seconds are fitted to `calibrate_battle_time.py` frame counts, a machine-speed "
             "floor (no trainer intro, no reading time). The overworld term is still a guess until "
             "one real timed run replaces it.\n"]
    cfg = model.Config(difficulty="hard", exp_all="equal", policy="rotate")
    durations = []
    for seed in range(args.runs):
        sim = model.Simulator(g, cfg, args.seed * 100003 + seed)
        run = sim.simulate()
        durations.append(duration_estimate(g, run))
    mean_sec = sum(durations) / len(durations)
    lines.append(f"Mean estimated duration: **{mean_sec / 3600:.2f} h** "
                 f"({mean_sec:.0f} s) across {len(durations)} runs. Target: {TARGET_DURATION_SEC / 3600:.1f} h.")
    lines.append(f"Delta vs target: {(mean_sec - TARGET_DURATION_SEC) / 60:+.0f} min.\n")
    write_csv(out / "duration.csv", [{"run": i, "seconds": d, **CALIBRATION} for i, d in enumerate(durations)])
    return lines


def _grade_mean(s: dict, rnd: int, kinds=None) -> float | None:
    """Mean move grade (F=0 .. S=5, four slots) of round `rnd`, over `kinds` or every kind."""
    gs = gn = 0
    for (r, kind), (a, n) in s["grade"].items():
        if r == rnd and (kinds is None or kind in kinds):
            gs += a
            gn += n
    return gs / (4 * gn) if gn else None


def _class_share(s: dict, rnd: int, cls: int, kinds=("Route", "Trainer")) -> float | None:
    """Share of the round's `kinds` mons in rarity class index `cls` (3 = Master)."""
    tot = hit = 0
    for kind in kinds:
        c = s["rarity"].get((rnd, kind))
        if c:
            tot += sum(c.values())
            hit += c[cls]
    return hit / tot if tot else None


def section_movesets(g: parse.GameData, args, out: Path) -> list[str]:
    runs_n = min(args.runs, MOVESET_RUNS_CAP)
    lines = ["## 8. Movesets and enemy rarity (HARD, EXP Share on)\n",
             "How enemy movesets are sourced and what rarity classes appear, by round, from "
             "`tools/balance/movesets.py` (a mirror of the party builder, checked against the ROM by "
             "`test_balance_movesets_match_rom.py`). Kanto run. "
             f"{runs_n} runs (capped at {MOVESET_RUNS_CAP}).\n"]
    d = movesets.load()
    summaries = {}
    for diff in ("hard", "very_easy"):
        cfg = model.Config(difficulty=diff, exp_all="equal", policy="rotate", groups=("KANTO",))
        runs = model.simulate(g, cfg, runs_n, args.seed)
        summaries[diff] = movesets.summarize(d, g, cfg, runs, args.seed)
    hard, easy = summaries["hard"], summaries["very_easy"]
    lines.append(movesets.format_summary(hard).replace("\n## ", "\n### ").replace("## ", "### ", 1))
    lines.append("")
    lines.append("### Very Easy, for comparison\n")
    lines.append("| Round | Mean move grade (all kinds) | Enemy mons with a TM-only A or S move |")
    lines.append("|---|---|---|")
    for rnd in range(1, 10):
        grade = _grade_mean(easy, rnd)
        st = easy["strong"].get(rnd)
        if grade is None or not st:
            continue
        lines.append(f"| {rnd} | {grade:.2f} | {movesets._pct(st[1], st[0])} |")
    lines.append("")
    args.movesets = hard
    return lines


def history_row(g: parse.GameData, args) -> dict:
    eco = args.economy
    row = {
        "date": time.strftime("%Y-%m-%d %H:%M"),
        "commit": git_commit(),
        "runs": args.runs,
        "seed": args.seed,
        "spendable_per_run": round(eco["spend"]),
        "unspendable_per_run": round(eco["total"] - eco["spend"]),
    }
    for r in eco["rows"]:
        if r["round"] <= 9:
            key = "e4" if r["round"] == 9 else f"gym{r['round']}"
            row[f"spendable_{key}"] = round(r["spendable"])
    # Every spendable source, so the from_ columns add up to spendable_per_run.
    # Rows before 2026-12-13 lack wild-area trainers, the lab rival and the
    # starting money; those cells stay empty.
    for src, column in HISTORY_SOURCES.items():
        row[column] = round(eco["sources"].get(src, 0))
    for key, yen in eco["money_match"].items():
        row[f"money_match_{key}"] = round(yen)
    for k in ("MONEY_BASE_TRAINER", "MONEY_BASE_LEADER", "MONEY_BASE_LEADER_GIOVANNI"):
        row[k.lower()] = g.knobs[k]
    for k, v in eco["prices"].items():
        row[f"price_{k}"] = v
    # Credit Exchange key items (credits, not yen); added 2026-10-09. Rows before
    # that date have these columns empty.
    for k, v in parse.load_credit_prices().items():
        row[f"credit_{k.lower()}"] = v
    # Level curve (added 2026-10-09): mean leader gap per round and at the Champion
    # (HARD, EXP Share on), and the team's level there. Older rows leave them empty.
    lv = getattr(args, "levels", None)
    if lv:
        for r in range(1, 9):
            row[f"gap_leader_r{r}"] = round(lv["gaps"][r]["Leader"], 2)
        row["gap_champion"] = round(lv["gaps"][9]["Champion"], 2)
        row["gap_leader_p90_max"] = max(lv["p90"][r]["Leader"] for r in range(1, 9))
        row["team_at_champion"] = round(lv["rows"][-1]["team_rolled"], 2)
        row["leader_aces"] = " ".join(map(str, curve.leader_aces(g)))
        # Curve rules and the slow-growth payoff (added 2026-11-08). Older rows leave them empty.
        row["curve_rules_broken"] = len(lv["rules"])
        # The latest final evolution of curve.PAYOFF_SPECIES (fixed column names, so a
        # changed evolution level reads as a value change, not a new column).
        last = max(lv["payoff"], key=lambda p: p["level"])
        row["slow_payoff_level"] = last["level"]
        row["slow_payoff_e4_pct"] = round(last["e4"], 1)
        row["slow_payoff_champion_pct"] = round(last["champion"], 1)
    # Mean trainer class per round, 0 = Poke .. 3 = Master (added 2026-11-08): the
    # rarity half of "what changed" when team_gymN moves. Older rows leave them empty.
    mix = curve.rarity_mix(g.tables)
    for r in range(1, 10):
        row[f"class_route_r{r}"] = round(curve.mean_class(mix[("route", r, "regular")]), 2)
        row[f"class_gym_r{r}"] = round(curve.mean_class(mix[("gym", r, "regular")]), 2)
    row["wild_levels"] = " ".join(map(str, g.tables.wild))
    row["wild_boss_levels"] = " ".join(map(str, g.tables.wild_boss))
    # EXP and run shape (added 2026-10-10): what the level columns above were
    # measured under, plus the team's level at every gym. Older rows leave them empty.
    cfg = model.Config()
    row["starter_level"] = cfg.starter_level
    row["skip_rounds"] = " ".join(map(str, cfg.skip_rounds))
    row["exp_share_pct"] = round(100 * model.exp_share_split(cfg.exp_all, 1600, 6)[0] / 1600, 2)
    if lv:
        for r, cp in enumerate(lv["rows"][:8], 1):
            row[f"team_gym{r}"] = round(cp["team_rolled"], 2)
    row.update(credit_awards())
    # Movesets and rarity (added 2026-10-27, HARD): leader set share and mean move grade
    # per gym round, the share of mons with a TM-only A/S move, the Master Ball share of
    # route + gym trainer mons, and the share of those trainers with a legendary bird.
    # Older rows leave them empty.
    ms = getattr(args, "movesets", None)
    if ms:
        def pct(x):
            return "" if x is None else round(100 * x, 1)

        for r in range(1, 9):
            c = ms["spread"].get((r, "Leader"))
            row[f"set_share_leader_r{r}"] = pct(c["Set"] / sum(c.values())) if c else ""
            row[f"move_grade_leader_r{r}"] = (round(_grade_mean(ms, r, ("Leader",)), 2)
                                              if ms["grade"].get((r, "Leader")) else "")
        for r in range(1, 10):
            n, a, _ = ms["strong"].get(r, (0, 0, 0))
            row[f"tm_strong_r{r}"] = pct(a / n) if n else ""
            row[f"master_share_r{r}"] = pct(_class_share(ms, r, 3))
            bn, bk = ms["birds"].get(r, (0, 0))
            row[f"bird_rate_r{r}"] = pct(bk / bn) if bn else ""
    return row


DRIFT_THRESHOLD = 0.3   # levels: a team_gymN move bigger than this between ledger rows is called out


def ledger_drift(prev: dict, row: dict) -> list[str]:
    """Name every gym where the team level moved more than DRIFT_THRESHOLD since the
    previous ledger row, and say whether the trainer class mix, the level tables, or
    neither changed (a model/run-shape change reads as neither)."""
    out = []
    for r in range(1, 9):
        key = f"team_gym{r}"
        try:
            old, new = float(prev[key]), float(row[key])
        except (KeyError, TypeError, ValueError):
            continue
        if abs(new - old) <= DRIFT_THRESHOLD:
            continue
        mix_cols = [f"class_{t}_r{i}" for t in ("route", "gym") for i in range(1, r + 1)]
        if any(not str(prev.get(c, "")).strip() for c in mix_cols):
            why = "the previous row has no class columns, so the cause is unknown"
        elif any(str(prev.get(c)) != str(row.get(c)) for c in mix_cols):
            why = "trainer class mix changed (" + ", ".join(
                f"{c} {prev[c]}->{row[c]}" for c in mix_cols if str(prev.get(c)) != str(row.get(c))) + ")"
        elif any(str(prev.get(c)) != str(row.get(c)) for c in ("leader_aces", "wild_levels", "wild_boss_levels")):
            why = "level tables changed (leader aces, wild or boss levels)"
        else:
            why = "neither mix nor those level tables changed (route/gym minimums, EXP, or the model)"
        out.append(f"- Team at gym {r}: {old:.2f} -> {new:.2f} ({new - old:+.2f}); {why}.")
    return out


def credit_awards() -> dict:
    """Credits paid per route boss / wild-area boss / gym leader, read from the
    call sites (RogueAwardCreditsN; the N is the amount, before expansion bonuses)."""
    import re
    def amount(path: str, anchor: str) -> int | str:
        text = (ROOT / path).read_text(encoding="utf-8")
        i = text.find(anchor)
        m = re.search(r"RogueAwardCredits(\d)", text[i:]) if i >= 0 else None
        return int(m.group(1)) if m else ""
    return {
        "credits_route": amount("engine/battle/core.asm", "cp FINAL_ROUTE_STEP + 1"),
        "credits_wild_boss": amount("scripts/ProceduralForest.asm", "farcall RogueAwardCredits"),
        "credits_gym_leader": amount("custom_functions/element_boy.asm", "RogueGymLeaderVictory::"),
        "credits_champion": amount("scripts/ChampionsRoom.asm", "farcall RogueAwardCredits"),
        "credits_ai_lair": amount("scripts/AILair.asm", "farcall RogueAwardCredits"),
    }


def section_levels(g: parse.GameData, args, out: Path) -> list[str]:
    """Level gaps by round against tools/balance/data/gap_targets.csv, the hardest
    10% of fights, and the leader gap by the starter's growth rate. HARD, EXP
    Share on, today's run shape (Config defaults)."""
    cfg = model.Config(difficulty="hard", exp_all="equal", policy="rotate")
    runs = model.simulate(g, cfg, args.runs, args.seed)
    rows = model.summarize(g, runs)
    gaps = curve.gap_table(runs)
    p90 = curve.gap_percentile(runs, 0.9)
    targets = curve.load_targets()
    misses = curve.out_of_tolerance(gaps, targets) if targets else []
    payoff = curve.slow_payoff(g, runs)
    args.levels = {"gaps": gaps, "p90": p90, "rows": rows, "payoff": payoff,
                   "rules": curve.rule_violations(gaps)}
    lines = ["## 2. Level gaps vs targets (HARD, EXP Share on)\n",
             "Gap = enemy top level - the rolled starter's level when the battle starts. Targets: "
             f"`{curve.TARGETS_CSV.relative_to(ROOT).as_posix()}` (cells marked `!` are outside their "
             "tolerance). Re-solve or check a curve with `tools/balance/curve_solver.py`.\n"]
    if targets:
        lines.append(f"**{len(misses)} of {len(curve.deviations(gaps, targets))} cells outside tolerance.**\n")
    else:
        lines.append("_No targets file: run `curve_solver.py --write-targets`._\n")
    snapshot = curve.load_rarity_snapshot()
    if targets and not snapshot:
        lines.append("_No rarity snapshot: the targets' class mix is unknown "
                     "(`curve_solver.py --write-targets` records both)._\n")
    lines += curve.fmt_rarity_drift(curve.rarity_drift(g.tables, snapshot), cfg.skip_rounds)
    lines += curve.fmt_gap_table("Mean gap per round", gaps, rows, targets or None, tables=g.tables)
    lines += curve.fmt_rule_check(gaps)
    lines += curve.fmt_paired(curve.paired_boss_leader(runs))
    lines += curve.fmt_split_bosses(curve.split_route_bosses(runs))
    lines += curve.fmt_slow_payoff(payoff)
    lines += ["### The hardest 10% of fights (90th-percentile gap)\n",
              "| Round | " + " | ".join(("Route boss", "Wild boss", "Gym final", "Leader")) + " |",
              "|---|---|---|---|---|"]
    for r in range(1, 9):
        cells = [f"{p90[r][c]:+.0f}" if c in p90.get(r, {}) else "" for c in ("Route boss", "Wild boss", "Gym final", "Leader")]
        lines.append(f"| {r} | " + " | ".join(cells) + " |")
    fin = p90.get(9, {})
    lines += ["", "Finale: " + ", ".join(f"{c} {fin[c]:+.0f}" for c in ("E4", "Champion") if c in fin) + ".\n"]

    # Leader gap by the starter's growth rate (the rolled starter, not a pinned curve).
    by_growth: dict[str, dict[int, list[int]]] = {}
    for run in runs:
        growth = run.checkpoints[0].ace_growth.removeprefix("GROWTH_").lower()
        for rnd, kind, gap in run.gaps:
            if kind in ("leader", "champion"):
                by_growth.setdefault(growth, {}).setdefault(rnd, []).append(gap)
    lines += ["### Leader gap by the starter's growth rate\n",
              "| Growth (share of runs) | " + " | ".join(f"L{r}" for r in range(1, 9)) + " | Champion |",
              "|---" * 10 + "|"]
    total = len(runs)
    for growth, per in sorted(by_growth.items(), key=lambda kv: -len(kv[1].get(1, []))):
        share = len(per.get(1, [])) / total
        cells = [f"{statistics.mean(per[r]):+.1f}" if r in per else "" for r in range(1, 10)]
        lines.append(f"| {growth} ({share:.0%}) | " + " | ".join(cells) + " |")
    lines.append("")
    flat = [{"round": r, "column": c, "mean": gaps[r][c], "p90": p90[r].get(c),
             "target": targets.get(r, {}).get(c, (None,))[0] if targets else None}
            for r in sorted(gaps) for c in gaps[r]]
    write_csv(out / "level_gaps.csv", flat)
    return lines


def load_shopping_plan() -> dict:
    return json.loads((HERE / "data" / "shopping_plan.json").read_text(encoding="utf-8"))


def simulate_shopping(spend_by_gym: list[float], prices: dict[str, int], plan: list[dict]) -> dict:
    """Greedy buyer over mean spendable money at each leader (Gyms 1-8, then the
    E4 checkpoint): at each stop buy plan lines in priority order, as many units
    as the purse allows. Returns per-line completion stop and the money left."""
    bought = [0] * len(plan)
    done_at: list[str | None] = [None] * len(plan)
    spent = 0.0
    stops = [f"Gym {i + 1}" for i in range(8)] + ["E4"]
    for stop_i, (stop, earned) in enumerate(zip(stops, spend_by_gym)):
        gyms_beaten = stop_i + 1 if stop_i < 8 else 8
        for i, line in enumerate(plan):
            if line["from_gym"] > gyms_beaten or bought[i] >= line["count"]:
                continue
            price = prices[line["item"]]
            while bought[i] < line["count"] and earned - spent >= price:
                spent += price
                bought[i] += 1
            if bought[i] >= line["count"] and done_at[i] is None:
                done_at[i] = stop
    return {"done_at": done_at, "bought": bought, "spent": spent, "left": spend_by_gym[-1] - spent}


def section_shopping(g: parse.GameData, args, out: Path) -> list[str]:
    plan_doc = load_shopping_plan()
    plan = plan_doc["plan"]
    prices = shop_prices(g)
    cost = sum(prices[l["item"]] * l["count"] for l in plan)
    lines = ["## 6. Shopping plan per difficulty (assumed plan)\n",
             f"_{plan_doc['note']}_ Plan cost Y{cost:,}. Each cell is the stop where that line is fully "
             "bought (`-` = never). Money is the mean spendable at each leader; Amulet Coin off. "
             "**Not a real budget:** the model spends nothing elsewhere (balls, Psychic, daycare, healing, "
             "salesman mons), so the money left over is overstated; use it only to compare difficulties.\n"]
    header = "| Line | Cost |"
    sep = "|---|---|"
    results = {}
    for diff in ("very_easy", "easy", "normal", "hard", "very_hard"):
        cfg = model.Config(difficulty=diff, exp_all="equal", policy="rotate")
        runs = model.simulate(g, cfg, args.runs, args.seed)
        rows = model.summarize(g, runs)
        spend = [r["spendable"] for r in rows[:9]]
        results[diff] = simulate_shopping(spend, prices, plan)
        header += f" {diff.replace('_', ' ').title()} |"
        sep += "---|"
    lines += [header, sep]
    out_rows = []
    for i, line in enumerate(plan):
        label = f"{line['count']}x {line['item']} (from Gym {line['from_gym']})"
        cells = [results[d]["done_at"][i] or "-" for d in results]
        lines.append(f"| {label} | Y{prices[line['item']] * line['count']:,} | " + " | ".join(cells) + " |")
        out_rows.append({"line": label, **{d: results[d]["done_at"][i] for d in results}})
    lines.append("| **Left at the E4** | | " + " | ".join(f"Y{results[d]['left']:,.0f}" for d in results) + " |")
    lines.append("")
    write_csv(out / "shopping.csv", out_rows)
    return lines


def section_history(g: parse.GameData, args, out: Path) -> list[str]:
    lines = ["## 9. Economy history\n",
             f"`{HISTORY_CSV.relative_to(ROOT).as_posix()}` gets one row per report run on the "
             "unmodified knobs (what-if runs with `--set` are not recorded). Commit it with the "
             "tuning change it measures.\n"]
    row = history_row(g, args)
    history: list[dict] = []
    if HISTORY_CSV.exists():
        with HISTORY_CSV.open(newline="", encoding="utf-8") as f:
            history = list(csv.DictReader(f))
    if args.set or args.no_history:
        lines.append("_This run was not recorded (" + ("--set overrides" if args.set else "--no-history")
                     + "); it is shown last for comparison._\n")
    else:
        history.append(row)
        fields = list(dict.fromkeys([*(history[0].keys() if history else []), *row.keys()]))
        with HISTORY_CSV.open("w", newline="", encoding="utf-8") as f:
            w = csv.DictWriter(f, fieldnames=fields, restval="", lineterminator="\n")
            w.writeheader()
            w.writerows(history)
    prior = history[-2] if (not (args.set or args.no_history) and len(history) > 1) else (
        history[-1] if (args.set or args.no_history) and history else None)
    drift = ledger_drift(prior, row) if prior else []
    if drift:
        lines += [f"**Team level drift vs the previous ledger row (more than {DRIFT_THRESHOLD} levels):**\n", *drift, ""]
    shown = history[-HISTORY_ROWS_SHOWN:] + ([row] if (args.set or args.no_history) else [])
    lines.append("| date | commit | spendable/run | by Gym 4 | by E4 | leaders | route | "
                 "trainer/leader base | TM B | Vitamin | PP Up | wild L (r1-r8) | boss L (r1-r8) |")
    lines.append("|---|---|---|---|---|---|---|---|---|---|---|---|---|")
    prev = None
    for h in shown:
        spend = int(h["spendable_per_run"])
        delta = f" ({(spend - prev) / prev:+.0%})" if prev else ""
        prev = spend
        wild = " ".join(str(h["wild_levels"]).split()[1:])
        boss = " ".join(str(h["wild_boss_levels"]).split()[1:])
        lines.append(f"| {h['date']} | {h['commit']} | {spend:,}{delta} | {int(h['spendable_gym4']):,} "
                     f"| {int(h['spendable_e4']):,} | {int(h['from_gym_leaders']):,} "
                     f"| {int(h['from_route_trainers']):,} "
                     f"| {h['money_base_trainer']}/{h['money_base_leader']} | {int(h['price_tm_B']):,} "
                     f"| {int(h['price_vitamin']):,} | {int(h['price_pp_up']):,} | {wild} | {boss} |")
    lines.append("")
    return lines


def level_findings(args) -> list[str]:
    """Finding 1: each headline config's gap at a few checkpoints, read off the
    section 1 tables so the text can't go stale."""
    picks = ("Gym 1", "Gym 4", "Gym 8", "Champion")
    out = ["1. **Levels vs \"enemy ace - 2\"** (Medium Slow; ace gap / team gap at "
           + ", ".join(picks) + "):\n"]
    for title, rows in args.headline.items():
        by = {r["label"]: r for r in rows}
        cells = ", ".join(f"{by[p]['ace_medium_slow'] - by[p]['enemy_ace'] + 2:+.0f} / "
                          f"{by[p]['team_medium_slow'] - by[p]['enemy_ace'] + 2:+.0f}" for p in picks)
        out.append(f"   - {title}: {cells}.\n")
    return ["".join(out)]


def section_findings(args) -> list[str]:
    return [
        "## 10. Findings\n",
        *level_findings(args),
        "2. **Special encounters: two wild areas and two mini-bosses every run.** "
        "`SpecialEncounterPolicy`'s joint quota (completed encounters, by half-run) is mirrored by "
        "`model.special_encounter_policy`; the selfcheck asserts 2 + 2 even for a player who declines "
        "every optional door, with and without skipped routes. (The 2026-09 \"fails 53%\" finding was "
        "the retired per-kind logic.)\n",
        f"3. **Spendable money is about Y{args.economy['spend']:,.0f} per run** "
        f"(Y{args.economy['total']:,.0f} earned, minus the Elite Four and Champion prizes). "
        f"Gym leaders give {args.economy['sources'].get('gym leaders', 0) / args.economy['spend']:.0%} "
        "of it; see section 5 for the full breakdown.\n",
    ]


def section_stat_exp(g: parse.GameData, args, out: Path) -> list[str]:
    """The player's stat exp against each boss's, under every rule the game has had."""
    runs = min(args.runs, STAT_EXP_RUNS_CAP)
    lines = ["## 12. Stat experience (EXP Share on)\n",
             f"Average per stat, with the stat points it adds in brackets, {runs} runs. `Party` is everyone but "
             "the starter; `Boss` is the last Pokemon's. One pair of columns per rule in "
             "`stat_exp.RULES`, oldest first. No vitamins or Stat Booster. "
             "Logged by `stat_exp.py --write-history` in `tools/balance/data/stat_exp_history.csv`.\n"]
    if stat_exp.rom_rule() != (stat_exp.CURRENT.share_16ths, stat_exp.CURRENT.join_multiplier):
        lines.append("**The ROM's stat exp rule is not the last row of `stat_exp.RULES`: append it.**\n")
    all_rows = []
    for diff in model.DIFFICULTIES:
        rows = stat_exp.table(g, diff, runs, args.seed)
        all_rows += rows
        lines += [f"### {diff}\n", *stat_exp.markdown(rows), ""]
    write_csv(out / "stat_exp.csv", all_rows)
    return lines


def section_caveats() -> list[str]:
    return [
        "## 11. Known approximations\n",
        "- Johto/Warp runs: leaders are sampled from all 17 records and the E4 stays the Kanto "
        "four. The real Phase 7 lineup roll isn't mirrored. The default uses the Kanto lineup.\n",
        "- The Gambler class, witch challenges and other prizes, Element Boy, Rare Scope, and the "
        "ownership re-roll in `RogueSelectFromTier` are ignored.\n",
        "- The baseline assumes no witch EXP prize. `--witch-exp-start-count COUNT` adds a "
        "paired alternative trajectory with explicit acquisition timing; it does not change baseline sections.\n",
        "- Wild encounters are `min(budget, Binomial(rolling steps, rate/256))`, with rolling "
        "steps sampled from measured layouts of the offered type. The route is the shortest "
        "tour past every ball to the boss; a player who wanders gets more rolls.\n",
        "- One reward mon joins per stage, at `GetRewardMonLevel`. Boss catches, salesman "
        "buys and daycare aren't modelled as joins.\n",
        "- A stage event is one battle when armed and taken. Jessie & James counts as a "
        "single battle, matching \"beating either half ends the encounter\".\n",
        "- Money spending isn't modelled; every money figure is cumulative earned, minus the "
        "Elite Four and Champion prizes (unspendable).\n",
        "- The player wins every battle. Win difficulty is Phase 3.\n",
        "- Pool duplicate preferences use species IDs. The final duplicate retry after a "
        "random split evolution is not simulated; occasional duplicate teams can differ.\n",
        "- Explicit form identities, form EXP/growth records, and form-specific evolution lists "
        "are parsed from source. Species-group classification follows the ROM's base-ID check; "
        "form unlocks are checked separately. Player evolution stones and party management "
        "choices remain outside the simulated policy.\n",
        "- The Champion is RIVAL3 (`Rival3Spec`, levels 60-65). Champion Lance / Oak aren't modelled.\n",
        "- Duration (section 7): battle seconds are a measured machine-speed floor; the overworld "
        "term waits on a real timed run.\n",
    ]


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", type=int, default=2000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--witch-exp-start-count", type=int, default=None, metavar="COUNT",
                    help="add a paired +10%% EXP prize scenario starting before battles at this "
                         "wBattleCount (default: no alternative)")
    ap.add_argument("--out", default=str(ROOT / "tmp" / "balance"))
    ap.add_argument("--set", action="append", default=[], metavar="KNOB=VALUE")
    ap.add_argument("--no-history", action="store_true",
                    help=f"don't append this run to {HISTORY_CSV.name}")
    ap.add_argument("--no-stamp", action="store_true",
                    help="write straight into --out instead of a new dated subfolder")
    args = ap.parse_args(argv)
    if args.witch_exp_start_count is not None and args.witch_exp_start_count < 0:
        ap.error("--witch-exp-start-count must be nonnegative")

    # Each report gets its own dated folder under --out: an older report that
    # is open in Excel can't block the new one, and the folders are the tuning
    # history. LATEST.md beside them names the newest.
    base = Path(args.out)
    stamp = time.strftime("%Y-%m-%d_%H%M%S")
    out = base if args.no_stamp else base / stamp
    out.mkdir(parents=True, exist_ok=True)

    g = model.apply_overrides(parse.load_all(), args.set)

    fails = model.selfcheck(g, 200)
    if fails:
        for f in fails:
            print("FAIL", f)
        print("report: aborted, selfcheck failed")
        return 1

    lines = ["# Red Rogue Balance Report\n",
             f"Generated from `tools/balance/report.py`, {args.runs} runs per config, seed {args.seed}.\n"]
    for section in (section_headline, section_witch_exp, section_levels, section_difficulty,
                    section_wild_vs_route, section_money, section_shopping, section_duration, section_movesets,
                    section_history):
        lines += section(g, args, out)
    lines += section_findings(args)
    lines += section_caveats()
    lines += section_stat_exp(g, args, out)

    report_path = out / "BALANCE_REPORT.md"
    report_path.write_text("\n".join(lines), encoding="utf-8")
    print(f"wrote {report_path}")
    for csv_path in sorted(out.glob("*.csv")):
        print(f"wrote {csv_path}")
    if not args.no_stamp:
        overrides = ", ".join(args.set) or "none"
        latest = base / "LATEST.md"
        try:
            latest.write_text(
                f"# Latest balance report\n\n[{stamp}/BALANCE_REPORT.md]({stamp}/BALANCE_REPORT.md)\n\n"
                f"{args.runs} runs per config, seed {args.seed}, overrides: {overrides}.\n",
                encoding="utf-8")
            print(f"wrote {latest}")
        except PermissionError:
            print(f"note: {latest} is open elsewhere; the report itself is in {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
