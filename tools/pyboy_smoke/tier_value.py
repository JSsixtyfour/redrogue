"""What an AI tier is worth, in levels (balance part B, 2026-12-13). A probe, not a test.

Matchups are the balance model's own leader fights (tools/balance/model.py, HARD): the
player's party as the model has it when the leader is fought (species, levels; moves =
level-up learnset, movesets.vanilla_moves) against the leader's team (species, levels,
moves dealt by movesets.battle_movesets). Each matchup is injected as a FIGHT 2 fixture and
played once per ARM, from a fresh boot:

  T0 .. T3       the enemy at the curve's levels, AI tier pinned (DVs and stat exp follow
                 the tier inside AddPartyMon, as in the game)
  T0+2, T0+4     tier 0 with every enemy 2 / 4 levels higher: the level calibration

Pairing: the same fixture and boot seed in every arm, and the battle RNG is overwritten
with one seed-derived state at InitOpponent, after the rosters are built (tier 0 rolls no
DVs, so without this the arms would start from different random streams). Differences
after that are the AI's (and the DVs') doing.

Outcome, read at TrainerBattleVictory / HandlePlayerBlackOut (FIGHT 2 rebuilds both
parties afterwards): result, the player's party HP lost (fraction), player mons fainted,
the enemy's HP left (fraction). One JSON line per (matchup, arm); resumable.

Not modelled: forms (the fixture takes the base species byte), player TMs, items (enemy
trainers use none: AI_TRAINER_ITEMS 0; the player uses none here).

  python3 tier_value.py --matchups 20 --rounds 1,4,8 --out ../../tmp/tier_value/pilot.jsonl
  python3 tier_value.py --summarize ../../tmp/tier_value/pilot.jsonl
"""
from __future__ import annotations

import argparse
import json
import random
import statistics
import sys
import time
from pathlib import Path

from harness import RedRogueHarness, fight2_rng_state
from fight2_driver import Fight2Driver
from source_constants import parse_rgbds_constants, parse_trainer_constants

REPO = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
sys.path.insert(0, str(REPO / "tools" / "balance"))
import model  # noqa: E402
import movesets  # noqa: E402
import parse  # noqa: E402

# (name, roster tier, battle tier, enemy level delta). The roster tier sets the enemy's DVs
# and stat exp (AddPartyMon); the battle tier is the AI that plays. S1-S3 = a tier's stats
# with T0's play, so tier n's worth splits into stats (Sn - T0) and play (Tn - Sn).
ARMS = [("T0", 0, 0, 0), ("T1", 1, 1, 0), ("T2", 2, 2, 0), ("T3", 3, 3, 0),
        ("S1", 1, 0, 0), ("S2", 2, 0, 0), ("S3", 3, 0, 0), ("T0+2", 0, 0, 2), ("T0+4", 0, 0, 4)]
# --boss: the wild-area boss as a one-mon fixture. Stats stay at roster tier 0 in every arm
# (fixed 9/8/8/8 DVs, no stat exp: near a wild mon's average), so only move choice differs.
# "R" = random moves, the wild branch of ChooseEnemyMove (what a boss does today); T0-T3 =
# the trainer AI at that tier, never switching (one mon). R+2 / R+4 calibrate levels.
BOSS_ARMS = [("R", 0, "random", 0), ("T0", 0, 0, 0), ("T1", 0, 1, 0), ("T2", 0, 2, 0), ("T3", 0, 3, 0),
             ("R+2", 0, "random", 2), ("R+4", 0, "random", 4)]
FULL_CAL = ("T0", "T0+2", "T0+4")
BOSS_CAL = ("R", "R+2", "R+4")


def arm_spec(rows: list[dict]) -> tuple[list[str], str, tuple[str, str, str], tuple[int, ...]]:
    """(arm names, baseline arm, calibration arms, tiers compared) for a run: the boss run
    is recognised by its "R" arm and compares T0-T3 with random moves."""
    if any(r["arm"] == "R" for r in rows):
        return [a[0] for a in BOSS_ARMS], "R", BOSS_CAL, (0, 1, 2, 3)
    return [a[0] for a in ARMS], "T0", FULL_CAL, (1, 2, 3)


PARTY_STRUCT = 44
BATTLE_RNG_SALT = 50_000


def build_matchups(n: int, rounds: list[int], seed: int, policy_cfg: model.Config,
                   kinds: tuple[str, ...] = ("leader",)) -> list[dict]:
    """n fights per round and kind from the model (model.Battle.kind: leader, route,
    route_final, gym_trainer, gym_final), each with both teams' moves."""
    g = parse.load_all()
    d = movesets.load()
    species_ids = parse_rgbds_constants(REPO / "constants" / "pokemon_constants.asm")
    move_ids = parse_rgbds_constants(REPO / "constants" / "move_constants.asm")
    want = {(r, k): n for r in rounds for k in kinds}
    out: list[dict] = []
    original_fight = model.Simulator.fight
    move_rng = random.Random(seed)

    def mon(name: str, level: int, moves: list[str]) -> dict:
        base = g.species[name].base_species
        return {"species": species_ids[base], "name": base, "level": level,
                "moves": [move_ids[m] for m in moves if m and m != "NO_MOVE"][:4]}

    def fight(self, battle):
        if battle.kind in kinds:
            # A leader is fought at count ROUND_BATTLES * n (its own round n); every
            # other step is 1-7 into its round.
            rnd = (battle.count - 1) // g.knobs["ROUND_BATTLES"] + 1
            if want.get((rnd, battle.kind), 0) > 0:
                want[(rnd, battle.kind)] -= 1
                enemy_sets = movesets.battle_movesets(d, g, self.cfg, battle, move_rng)
                if enemy_sets is None:
                    enemy = [mon(sp, lv, movesets.vanilla_moves(
                        d.mons[(g.species[sp].base_species, g.species[sp].form)], lv)) for sp, lv in battle.mons]
                else:
                    enemy = [mon(s.species, s.level, s.moves) for s in enemy_sets]
                player = []
                for m in self.members[:6]:
                    lv = m.level(g)
                    # The model keeps each member's species from when it joined; a real
                    # player's Pokemon evolve by level (stone evolutions stay as they are).
                    name = model.evolve_by_level(g, self.cfg, m.species, lv, move_rng)
                    sp = g.species[name]
                    player.append(mon(name, lv, movesets.vanilla_moves(d.mons[(sp.base_species, sp.form)], lv)))
                out.append({"round": rnd, "kind": battle.kind, "player": player, "enemy": enemy})
        return original_fight(self, battle)

    model.Simulator.fight = fight
    try:
        run_seed = seed
        while any(want.values()) and run_seed < seed + 50 * n * len(rounds) + 100:
            model.simulate(g, policy_cfg, 1, run_seed)
            run_seed += 1
    finally:
        model.Simulator.fight = original_fight
    for i, m in enumerate(out):
        m["id"] = i
    return out


def hp_frac(h: RedRogueHarness, base: str, count: int, active: int, live: str) -> tuple[float, int]:
    """(HP left / max HP over the party, fainted count). The active mon's HP comes from
    its battle struct (live), which the party struct only gets on switch or battle end."""
    start = h.address(f"{base}1HP")
    max_start = h.address(f"{base}1MaxHP")
    hp_sum = max_sum = fainted = 0
    for i in range(count):
        if i == active:
            hp = h.read8(live) << 8 | h.read8(live, 1)
        else:
            a = start + i * PARTY_STRUCT
            hp = h.pyboy.memory[a] << 8 | h.pyboy.memory[a + 1]
        b = max_start + i * PARTY_STRUCT
        mx = h.pyboy.memory[b] << 8 | h.pyboy.memory[b + 1]
        hp_sum += hp
        max_sum += mx
        fainted += hp == 0
    return (hp_sum / max_sum if max_sum else 0.0), fainted


def play(matchup: dict, arm: tuple, *, rom: str, policy: str, max_steps: int) -> dict:
    name, roster_tier, tier, dlv = arm
    random_moves = tier == "random"
    if random_moves:
        tier = 0            # pinned for the driver; the AI never chooses a move below
    h = RedRogueHarness(REPO, ARTIFACTS, rom=rom)
    try:
        opponents = parse_trainer_constants(REPO / "constants" / "trainer_constants.asm")
        enemy = [{**m, "level": min(100, m["level"] + dlv)} for m in matchup["enemy"]]
        h.inject_fight2_spec(matchup["player"], enemy, trainer_class=opponents["COOLTRAINER_M"],
                             ai_tier=roster_tier)
        seed = 1000 + matchup["id"]
        rng_state = fight2_rng_state(seed + BATTLE_RNG_SALT)
        reseeded = {"done": False}

        def reseed(_context) -> None:
            if not reseeded["done"]:
                reseeded["done"] = True
                # The roster is built (at roster_tier); from here the battle tier plays.
                # wAITier is cleared so the first AI decision resolves it afresh.
                h.write8("wAIDebugTierOverride", tier + 1)
                h.write8("wAITier", 0)
                h.write8("hRandomAdd", rng_state[0])
                h.write8("hRandomSub", rng_state[1])
                h.write8("wRandomTable", 1)
                h.write8("wRandomTable", 0, offset=1)
                for i, v in enumerate(rng_state[2:10]):
                    h.write8("wRandomTable", v, offset=2 + i)
        h.register_hook("InitOpponent", reseed)
        counts = {"ai_calls": 0, "random_choices": 0}
        h.register_hook("AIEnemyTrainerChooseMoves",
                        lambda _c: counts.__setitem__("ai_calls", counts["ai_calls"] + 1))
        if random_moves:
            # ChooseEnemyMove.choose tests hIsInBattle == 1 (wild) to skip the trainer AI;
            # claim "wild" for exactly that test, and restore the trainer battle at the
            # random draw it jumps to. Every move choice, the turn planner's included,
            # goes through SelectEnemyMove -> ChooseEnemyMove.
            def as_wild(_c) -> None:
                counts["random_choices"] += 1
                h.write8("hIsInBattle", 1)
                h.write8("wAITier", 0)   # since 2026-12-13 a wild mon with wAITier set uses the AI
            h.register_hook("ChooseEnemyMove.choose", as_wild)
            h.register_hook("ChooseEnemyMove.chooseRandomMove", lambda _c: h.write8("hIsInBattle", 2))
        outcome: dict = {}

        def read_end(_context) -> None:
            if outcome:
                return
            p_frac, p_faint = hp_frac(h, "wPartyMon", h.read8("wPartyCount"),
                                      h.read8("wPlayerMonNumber"), "wBattleMonHP")
            e_frac, e_faint = hp_frac(h, "wEnemyMon", h.read8("wEnemyPartyCount"),
                                      h.read8("wEnemyMonPartyPos"), "wEnemyMonHP")
            outcome.update(ai_tier_used=h.read8("wAITier") - 1,
                           enemy_dvs=h.read_bytes("wEnemyMon1DVs", 2),
                           player_hp_left=p_frac, player_fainted=p_faint,
                           enemy_hp_left=e_frac, enemy_fainted=e_faint)
        h.register_hook("TrainerBattleVictory", read_end)
        h.register_hook("HandlePlayerBlackOut", read_end)
        move_powers = __import__("run_ai_benchmark").parse_move_powers(REPO / "data" / "moves" / "moves.asm")
        driver = Fight2Driver(h, tier=tier, player_policy=policy, move_powers=move_powers)
        t0 = time.time()
        driver.boot(seed)
        result = driver.play(max_steps)
        return {"id": matchup["id"], "round": matchup["round"], "kind": matchup.get("kind", "leader"),
                "arm": name, "tier": "random" if random_moves else tier, **counts,
                "roster_tier": roster_tier, "dlv": dlv,
                "result": result, "turns": len(driver.turns), "seconds": round(time.time() - t0, 1),
                **outcome}
    finally:
        h.close()


def margin(r: dict) -> float:
    """Player HP left minus enemy HP left, both as party fractions: +1 a flawless win,
    -1 a flawless loss. Unlike HP lost it keeps separating fights the player loses."""
    return r.get("player_hp_left", 0.0) - r.get("enemy_hp_left", 0.0)


def _ci(values: list[float]) -> str:
    m = statistics.mean(values)
    if len(values) < 2:
        return f"{m:+.3f}"
    se = statistics.stdev(values) / len(values) ** 0.5
    return f"{m:+.3f} ({m - 1.96 * se:+.3f} to {m + 1.96 * se:+.3f})"


def level_slope(by: dict, ids: list[int], cal: tuple[str, str, str] = FULL_CAL) -> float:
    """Margin lost per enemy level at the baseline: least squares over its 0 / +2 / +4 arms."""
    xs, ys = [], []
    for i in ids:
        for arm, dlv in zip(cal, (0, 2, 4)):
            xs.append(dlv)
            ys.append(margin(by[(i, arm)]))
    mx, my = statistics.mean(xs), statistics.mean(ys)
    sxx = sum((x - mx) ** 2 for x in xs)
    return sum((x - mx) * (y - my) for x, y in zip(xs, ys)) / sxx


def matchup_slope(by: dict, i: int, cal: tuple[str, str, str] = FULL_CAL) -> float:
    """One matchup's T0 margin change per enemy level (least squares over 0/+2/+4). The
    arms share x values, so a round's pooled slope is the mean of these."""
    ys = [margin(by[(i, a)]) for a in cal]
    return (ys[2] - ys[0]) / 4      # least squares on x = 0, 2, 4


def shrunk_slopes(by: dict, complete_by_round: dict[int, list[int]],
                  cal: tuple[str, str, str] = FULL_CAL) -> dict[int, float]:
    """Each round's level calibration, shrunk toward the run's average (empirical Bayes):
    a round's own slope has a ~+/-50% 95% range at 40 fights (measured 2026-12-13), so a
    noisy round is pulled to the average in proportion to its noise, and a round whose
    slope is clearly different (early small-team trainer fights, about -0.15 per level)
    keeps most of it. tau^2 = the between-round variance left after the noise."""
    est = {}
    for rnd, ids in complete_by_round.items():
        if len(ids) < 3:
            continue
        sl = [matchup_slope(by, i, cal) for i in ids]
        est[rnd] = (statistics.mean(sl), statistics.variance(sl) / len(sl))
    if not est:
        return {}
    w = {r: 1 / v for r, (_, v) in est.items() if v > 0}
    mean = sum(w[r] * est[r][0] for r in w) / sum(w.values())
    spread = statistics.pvariance([m for m, _ in est.values()]) if len(est) > 1 else 0.0
    tau2 = max(0.0, spread - statistics.mean(v for _, v in est.values()))
    out = {}
    for r, (m, v) in est.items():
        out[r] = mean if tau2 == 0 or v == 0 else (m / v + mean / tau2) / (1 / v + 1 / tau2)
    return out


def worth_table(path: Path) -> dict[int, dict[int, float]]:
    """{round: {tier 1-3: levels over T0}} from one run's complete matchups: the paired
    margin difference over T0 (this round's fights), divided by the round's shrunk level
    calibration (shrunk_slopes). summarize prints the unshrunk per-round figures."""
    rows = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    by = {}
    for r in rows:
        by.setdefault((r["id"], r["arm"]), r)
    arms, base, cal, tiers = arm_spec(rows)
    complete_by_round: dict[int, list[int]] = {}
    for rnd in sorted({r["round"] for r in rows}):
        ids = sorted({r["id"] for r in rows if r["round"] == rnd})
        complete_by_round[rnd] = [i for i in ids
                                  if all((i, a) in by and by[(i, a)]["result"] in ("win", "loss") for a in arms)]
    slopes = shrunk_slopes(by, complete_by_round, cal)
    out: dict[int, dict[int, float]] = {}
    for rnd, complete in complete_by_round.items():
        slope = slopes.get(rnd)
        if slope is None or slope >= 0:
            continue
        out[rnd] = {n: statistics.mean(margin(by[(i, f"T{n}")]) - margin(by[(i, base)]) for i in complete) / slope
                    for n in tiers}
    return out


def write_worth(path: Path, group: str, csv_path: Path, note: str) -> None:
    """Replace `group`'s rows in the tier-worth CSV (tools/balance/data/tier_worth.csv,
    read by curve.py's effective gap) with this run's figures."""
    table = worth_table(path)
    keep = []
    if csv_path.exists():
        keep = [line for line in csv_path.read_text().splitlines()
                if line and not line.startswith("#") and not line.startswith("group,")
                and not line.startswith(group + ",")]
    header = ["# AI tier worth in enemy levels over T0 (tools/pyboy_smoke/tier_value.py). Rows are",
              "# replaced per group by --write-worth. T0 = 0 by definition; wild Pokemon have no AI.",
              "# Level calibration: per-round slopes shrunk toward the run's average (shrunk_slopes). INFORMATIONAL ONLY:",
              "# curve.py prints an effective gap from it; no curve rule, target or solve reads it.",
              f"# {group}: {note}"]
    old_notes = [line for line in (csv_path.read_text().splitlines() if csv_path.exists() else [])
                 if line.startswith("# ") and not line.startswith(f"# {group}:")
                 and not line.startswith("# AI tier worth") and not line.startswith("# replaced per")
                 and not line.startswith("# Level calibration") and not line.startswith("# curve.py prints")]
    lines = header + old_notes + ["group,round,tier,levels"] + keep
    lines += [f"{group},{r},{t},{v:.2f}" for r, tiers in sorted(table.items()) for t, v in sorted(tiers.items())]
    csv_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {csv_path} ({group}: {len(table)} rounds)")


def summarize(path: Path) -> None:
    rows = [json.loads(line) for line in path.read_text().splitlines() if line.strip()]
    by = {}
    for r in rows:
        by.setdefault((r["id"], r["arm"]), r)
    ids = sorted({r["id"] for r in rows})
    arms, base, cal, tiers = arm_spec(rows)
    rounds = sorted({r["round"] for r in rows})
    kinds = sorted({r.get("kind", "leader") for r in rows})
    scopes = ["all"] + rounds + ([f"kind:{k}" for k in kinds] if len(kinds) > 1 else [])

    def in_scope(i, scope) -> bool:
        r = by.get((i, base), {})
        if scope == "all":
            return True
        if isinstance(scope, str):
            return r.get("kind", "leader") == scope[5:]
        return r.get("round") == scope

    for scope in scopes:
        sel = [i for i in ids if in_scope(i, scope)]
        complete = [i for i in sel
                    if all((i, a) in by and by[(i, a)]["result"] in ("win", "loss") for a in arms)]
        title = ("All rounds" if scope == "all" else f"Kind {scope[5:]}" if isinstance(scope, str)
                 else f"Round {scope}")
        print(f"\n### {title}: {len(complete)} complete matchups")
        if not complete:
            continue
        print("| Arm | Player loses | Margin (player HP - enemy HP) | Player mons fainted "
              f"| Paired margin vs {base} (95% CI) |")
        print("|---|---|---|---|---|")
        for a in arms:
            rs = [by[(i, a)] for i in complete]
            loses = statistics.mean(1.0 if r["result"] == "loss" else 0.0 for r in rs)
            diffs = [margin(by[(i, a)]) - margin(by[(i, base)]) for i in complete]
            print(f"| {a} | {100 * loses:.0f}% | {statistics.mean(margin(r) for r in rs):+.3f} | "
                  f"{statistics.mean(r.get('player_fainted', 0) for r in rs):.2f} | {_ci(diffs)} |")
        if len(complete) > 1:
            slope = level_slope(by, complete, cal)
            line = f"Margin per enemy level at {base}: {slope:+.4f}"
            if slope < 0:
                eq = {f"T{n}": statistics.mean(margin(by[(i, f"T{n}")]) - margin(by[(i, base)]) for i in complete)
                      / slope for n in tiers}
                line += (f". Worth in enemy levels over {base}: "
                         + ", ".join(f"{a} {v:+.1f}" for a, v in eq.items()))

                def lv(a: str, b: str) -> float:
                    return statistics.mean(margin(by[(i, a)]) - margin(by[(i, b)]) for i in complete) / slope
                if base == "T0":
                    line += ("\nSplit, in levels (stats = Sn - T0, play = Tn - Sn): "
                             + "; ".join(f"T{n} stats {lv(f'S{n}', 'T0'):+.1f}, "
                                         f"play {lv(f'T{n}', f'S{n}'):+.1f}" for n in (1, 2, 3)))
            else:
                line += " (not negative: no level equivalent)"
            print(line)
    secs = [r["seconds"] for r in rows if "seconds" in r]
    if secs:
        print(f"\n{len(rows)} battles, {statistics.mean(secs):.1f} s each on average")


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--matchups", type=int, default=10, help="leader fights per round")
    ap.add_argument("--rounds", default="1,2,3,4,5,6,7,8")
    ap.add_argument("--kinds", default="leader",
                    help="comma list of model.Battle kinds: leader, route, route_final, gym_trainer, gym_final")
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--policy", default="type_aware")
    ap.add_argument("--rom", default="pokeblue_debug", help="ROM stem under the repo root (pin a copy)")
    ap.add_argument("--max-steps", type=int, default=5000)
    ap.add_argument("--out", type=Path)
    ap.add_argument("--summarize", type=Path)
    ap.add_argument("--write-worth", type=Path, metavar="JSONL",
                    help="turn this run into tier-worth rows (with --group) in tools/balance/data/tier_worth.csv")
    ap.add_argument("--group", choices=("leader", "trainer", "miniboss", "stage_event", "wild_boss"),
                    default="leader")
    ap.add_argument("--boss", action="store_true",
                    help="wild-area bosses (one mon) with BOSS_ARMS: random moves vs T0-T3; rounds 2,3,5,6,8")
    args = ap.parse_args()
    if args.write_worth:
        write_worth(args.write_worth, args.group, REPO / "tools" / "balance" / "data" / "tier_worth.csv",
                    f"{args.write_worth.name}, written {time.strftime('%Y-%m-%d')}")
        return 0
    if args.summarize:
        summarize(args.summarize)
        return 0
    if not args.out:
        ap.error("--out is required to run")
    if args.boss and args.rounds == "1,2,3,4,5,6,7,8":
        args.rounds = "2,3,5,6,8"          # the rounds that hold a wild area
    rounds = [int(x) for x in args.rounds.split(",")]
    kinds = ("wild_boss",) if args.boss else tuple(args.kinds.split(","))
    arm_list = BOSS_ARMS if args.boss else ARMS
    matchups = build_matchups(args.matchups, rounds, args.seed, model.Config(), kinds)
    args.out.parent.mkdir(parents=True, exist_ok=True)
    done = set()
    if args.out.exists():
        for line in args.out.read_text().splitlines():
            if line.strip():
                r = json.loads(line)
                done.add((r["id"], r["arm"]))
    (args.out.with_suffix(".matchups.json")).write_text(json.dumps(matchups, indent=1))
    with args.out.open("a") as f:
        for m in matchups:
            for arm in arm_list:
                if (m["id"], arm[0]) in done:
                    continue
                row = play(m, arm, rom=args.rom, policy=args.policy, max_steps=args.max_steps)
                f.write(json.dumps(row) + "\n")
                f.flush()
                print(row["id"], row["round"], row["arm"], row["result"],
                      f"{row.get('player_hp_left', -1):.2f}", f"{row['seconds']}s", flush=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
