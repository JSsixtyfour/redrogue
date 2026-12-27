"""Stat experience over a run: the player's team against each boss's (2026-12-27).

model.py tracks EXP and levels only. This adds the five stat-exp words of every party
member, under every rule set the game has had, from one simulation: stat exp never
changes levels, encounters or random rolls, so all rules see identical runs.

RULES is the history. When the ROM's rule changes, APPEND a row (never edit an old one);
rom_rule() reads the current rule from the assembly and test_stat_exp.py fails until the
last row matches it.

Not modelled: vitamins, Stat Booster, Oak's Expert Training, trades, forms' own base
stats (the base species' are used).

  python tools/balance/stat_exp.py --runs 200                      # HARD, all rules
  python tools/balance/stat_exp.py --runs 200 --difficulty all --write-history
"""
from __future__ import annotations

import argparse
import csv
import math
import re
import statistics
import sys
import time
from dataclasses import dataclass
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import model  # noqa: E402
import parse  # noqa: E402

HISTORY_CSV = Path(__file__).resolve().parent / "data" / "stat_exp_history.csv"
NUM_STATS = 5
MAX_STAT_EXP = 0xFFFF
STAGES = [f"Gym {i}" for i in range(1, 9)] + ["E4", "Champion"]


@dataclass(frozen=True)
class Rule:
    name: str
    share_16ths: int          # what EXP Share pays of each stat, in sixteenths (see share_cut)
    join_multiplier: int | None    # a given mon starts at level^2 times multiplier; None = zero


RULES = (
    Rule("before 2026-12-27", 11, None),
    Rule("2026-12-27", 16, 4),            # d7f3571d only
    Rule("2026-12-27 81%", 13, 4),
    Rule("2026-12-27 81% x3", 13, 3),
)
CURRENT = RULES[-1]


# The code after .expShare that prepares the base stats, comments and spacing removed.
SHARE_CODE = {
    13: ("ld hl, wEnemyMonBaseStats|ld b, NUM_STATS|.expShareStatLoop|ld a, [hl]|srl a|srl a|srl a|ld c, a|"
         "srl a|add c|ld c, a|ld a, [hl]|sub c|ld [hli], a|dec b|jr nz, .expShareStatLoop|"),
    16: "ld hl, wEnemyMonBaseExp|",        # base stats left whole
}


def rom_rule() -> tuple[int, int | None]:
    """(share_16ths, join_multiplier) as the assembly has them now."""
    core = (parse.ROOT / "engine/battle/core.asm").read_text(encoding="utf-8")
    body = core.split("\n.expShare\n", 1)[1].splitlines()[:60]
    code = "|".join(filter(None, (line.split(";", 1)[0].strip() for line in body))) + "|"
    share = next((k for k, v in SHARE_CODE.items() if code.startswith(v)), None)
    if share is None:
        raise ValueError("core.asm: FaintEnemyPokemon.expShare changed; add its shape to SHARE_CODE")
    bridge = (parse.ROOT / "custom_functions/bridge_effects.asm").read_text(encoding="utf-8")
    mult = re.search(r"^DEF NEW_MON_STAT_EXP_MULT EQU (\d+)", bridge, re.M)
    return share, int(mult[1]) if mult else None


def load_base_stats() -> dict[str, tuple[int, ...]]:
    """Species -> base HP, Attack, Defense, Speed, Special."""
    out = {}
    for path in sorted((parse.ROOT / "data/pokemon/base_stats").glob("*.asm")):
        text = path.read_text(encoding="utf-8")
        dex = re.search(r"db\s+DEX_([A-Z0-9_]+)", text)
        stats = re.search(r"^\s*db\s+(\d+),\s*(\d+),\s*(\d+),\s*(\d+),\s*(\d+)\b", text, re.M)
        if not (dex and stats):
            raise ValueError(f"{path.name}: missing dex id or base stats")
        out[dex[1]] = tuple(int(x) for x in stats.groups())
    return out


def share_cut(value: int, sixteenths: int) -> int:
    """What EXP Share pays of one base stat, with the ROM's own rounding."""
    if sixteenths == 11:             # 68.75%: half (rounding up) + an eighth + a sixteenth
        return value - (value >> 1) + (value >> 3) + (value >> 4)
    if sixteenths == 13:             # 81.25%: all of it - an eighth - a sixteenth
        return value - (value >> 3) - (value >> 4)
    if sixteenths == 16:
        return value
    raise ValueError(f"no ROM formula for {sixteenths}/16")


def join_stat_exp(rule: Rule, level: int) -> int:
    return 0 if rule.join_multiplier is None else min(MAX_STAT_EXP, level * level * rule.join_multiplier)


def enemy_stat_exp(level: int, tier: int | None) -> int:
    """AIFinishEnemyMonStats (ai_roster.asm): level x 64 / 128 / 256 at tiers 1 / 2 / 3."""
    return level << (5 + tier) if tier else 0


def bonus(stat_exp: int) -> int:
    """_CalcStat's stat-exp term: ceil(sqrt), at most 255, over 4 (0-63)."""
    return min(255, math.isqrt(stat_exp - 1) + 1) // 4 if stat_exp else 0


def points(stat_exp: float, level: int) -> float:
    """Stat points it adds at this level (before the formula's own rounding)."""
    return bonus(int(stat_exp)) * level / 100


class StatExpSimulator(model.Simulator):
    """model.Simulator, with member.stat_exp[rule name] = [HP, Atk, Def, Spd, Spc]."""
    base_stats: dict[str, tuple[int, ...]] | None = None

    def __init__(self, g, cfg, seed):
        super().__init__(g, cfg, seed)
        if StatExpSimulator.base_stats is None:
            StatExpSimulator.base_stats = load_base_stats()
        self.kos = 0
        self.stat_rows: list[dict] = []
        for m in self.members:       # the starter joins with none under every rule
            m.stat_exp = {r.name: [0] * NUM_STATS for r in RULES}

    def ensure_joined(self) -> None:
        for m in self.members:
            if not hasattr(m, "stat_exp"):
                m.stat_exp = {r.name: [join_stat_exp(r, m.join_level)] * NUM_STATS for r in RULES}

    def fight(self, battle) -> None:
        self.ensure_joined()
        self.before_fight(battle)
        shared = self.cfg.exp_all not in (None, "off")
        for species, _level in battle.mons:
            self.kos += 1
            stats = self.base_stats.get(species) or self.base_stats[self.g.species[species].base_species]
            gains = {r.name: [share_cut(v, r.share_16ths) for v in stats] if shared else stats for r in RULES}
            for m in self.members if shared else self.members[:1]:
                for r in RULES:
                    m.stat_exp[r.name] = [min(MAX_STAT_EXP, a + b) for a, b in zip(m.stat_exp[r.name], gains[r.name])]
        super().fight(battle)

    def before_fight(self, battle) -> None:
        if battle.kind == "leader":
            stage = f"Gym {self.cur_round}"
        elif battle.kind in ("e4", "champion"):
            stage = "E4" if battle.kind == "e4" else "Champion"
        else:
            return
        tier = model.ai_tier(self.g, battle, self.cfg.difficulty)
        level = battle.mons[-1][1]
        enemy = enemy_stat_exp(level, tier)
        for r in RULES:
            team = [(statistics.mean(m.stat_exp[r.name]), m.level(self.g)) for m in self.members]
            rest = team[1:] or team
            self.stat_rows.append({
                "rule": r.name, "stage": stage, "kos": self.kos,
                "starter_level": team[0][1], "starter": team[0][0], "starter_points": points(*team[0]),
                "party": statistics.mean(s for s, _ in rest),
                "party_points": statistics.mean(points(s, lv) for s, lv in rest),
                "enemy_level": level, "enemy": enemy, "enemy_points": points(enemy, level)})


def table(g, difficulty: str, runs: int, seed: int = 1) -> list[dict]:
    """One averaged row per rule and stage."""
    cells: dict[tuple[str, str], list[dict]] = {}
    for i in range(runs):
        sim = StatExpSimulator(g, model.Config(difficulty=difficulty), seed * 100003 + i)
        sim.simulate()
        for row in sim.stat_rows:
            cells.setdefault((row["rule"], row["stage"]), []).append(row)
    out = []
    for r in RULES:
        for stage in STAGES:
            rows = cells[(r.name, stage)]
            out.append({"rule": r.name, "difficulty": difficulty, "stage": stage,
                        **{k: round(statistics.mean(x[k] for x in rows), 1)
                           for k in rows[0] if k not in ("rule", "stage")}})
    return out


def markdown(rows: list[dict]) -> list[str]:
    """Stat exp per stat (stat points): starter / rest of the party under each rule, then the boss."""
    lines = ["| Before | " + " | ".join(f"Starter, {r.name} | Party, {r.name}" for r in RULES) + " | Boss |",
             "|---" * (2 + 2 * len(RULES)) + "|"]
    by = {(x["rule"], x["stage"]): x for x in rows}

    def cell(x, key):
        return f"{x[key]:,.0f} (+{x[key + '_points']:.1f})"
    for stage in STAGES:
        now = by[(CURRENT.name, stage)]
        lines.append(f"| {stage} | " + " | ".join(
            f"{cell(by[(r.name, stage)], 'starter')} | {cell(by[(r.name, stage)], 'party')}" for r in RULES)
            + f" | {cell(now, 'enemy')} |")
    return lines


def write_history(rows: list[dict], runs: int, commit: str) -> None:
    fields = ["date", "commit", "runs", *rows[0]]
    new = not HISTORY_CSV.exists()
    with HISTORY_CSV.open("a", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fields, lineterminator="\n")
        if new:
            w.writeheader()
        for row in rows:
            w.writerow({"date": time.strftime("%Y-%m-%d %H:%M"), "commit": commit, "runs": runs, **row})


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", type=int, default=200)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--difficulty", default="hard", choices=(*model.DIFFICULTIES, "all"))
    ap.add_argument("--write-history", action="store_true", help=f"append the rows to {HISTORY_CSV.name}")
    args = ap.parse_args(argv)
    if rom_rule() != (CURRENT.share_16ths, CURRENT.join_multiplier):
        print(f"RULES is out of date: the ROM has {rom_rule()}. Append a row.", file=sys.stderr)
        return 1
    g = parse.load_all()
    every = []
    for difficulty in model.DIFFICULTIES if args.difficulty == "all" else (args.difficulty,):
        rows = table(g, difficulty, args.runs, args.seed)
        every += rows
        print(f"\n## {difficulty} ({args.runs} runs)\n")
        print("\n".join(markdown(rows)))
    if args.write_history:
        import report
        write_history(every, args.runs, report.git_commit())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
