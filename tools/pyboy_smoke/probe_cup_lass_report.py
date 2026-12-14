"""Report for probe_cup_lass_strength.py (CUP_LASS_PLAN.md Phase 3b).

Per round: each arm's mean player HP lost %, mons fainted, loss rate and turns,
then the PAIRED differences (same saved state, different trainer):
    Lass - Super Nerd     (is she harder than the slot's usual resident?)
    Lass - PokeManiac     (is she harder than the harder resident?)
with a 95% bootstrap interval (resampling states). The rule (user, 2026-12-13):
a round is IN when she is clearly harder than the Super Nerd (the Lass - Nerd
interval on HP lost is above 0) and not clearly harder than the PokeManiac (the
Lass - Maniac interval is not above 0). TOO WEAK / TOO STRONG otherwise. Only
complete states (all three arms, no error) count. Rounds 2 and 8 are outside her
window: measured as the edges.

    python3 tools/pyboy_smoke/probe_cup_lass_report.py ~/cuplass_probe_100.jsonl
"""
from __future__ import annotations

import collections
import json
import random
import statistics
import sys

ARMS = ("super_nerd", "cup_lass", "pokemaniac")
METRICS = ("hp_lost_pct", "fainted", "loss", "turns")


def interval(diffs: list[float], rng: random.Random, n: int = 4000) -> tuple[float, float]:
    if len(diffs) < 2:
        return (float("nan"), float("nan"))
    means = sorted(statistics.fmean(rng.choices(diffs, k=len(diffs))) for _ in range(n))
    return means[int(0.025 * n)], means[int(0.975 * n) - 1]


def main(path: str) -> int:
    rows = [json.loads(line) for line in open(path, encoding="utf-8") if line.strip()]
    states = collections.defaultdict(dict)
    errors = collections.Counter()
    for r in rows:
        if "error" in r:
            errors[(r["round"], r["arm"], r["error"])] += 1
            continue
        states[(r["seed"], r["round"])][r["arm"]] = r
    complete = {k: v for k, v in states.items() if all(a in v for a in ARMS)}
    rng = random.Random(1)
    print(f"{len(rows)} fights, {len(complete)} complete states, errors: {dict(errors) or 'none'}\n")
    print("| Round | States | Arm | HP lost % | Fainted | Loss rate | Turns |")
    print("|---|---|---|---|---|---|---|")
    by_round = collections.defaultdict(list)
    for (seed, rnd), arms in complete.items():
        by_round[rnd].append(arms)
    for rnd in sorted(by_round):
        group = by_round[rnd]
        for arm in ARMS:
            vals = {m: statistics.fmean(float(a[arm][m]) for a in group) for m in METRICS}
            print(f"| {rnd} | {len(group)} | {arm} | {vals['hp_lost_pct']:.1f} | {vals['fainted']:.2f} | "
                  f"{100 * vals['loss']:.0f}% | {vals['turns']:.1f} |")
    print("\n| Round | States | Lass - Nerd, HP lost (95%) | Lass - Maniac, HP lost (95%) | "
          "Lass - Nerd, loss rate | Lass - Maniac, loss rate | Verdict |")
    print("|---|---|---|---|---|---|---|")
    for rnd in sorted(by_round):
        group = by_round[rnd]
        vs_nerd = [a["cup_lass"]["hp_lost_pct"] - a["super_nerd"]["hp_lost_pct"] for a in group]
        vs_maniac = [a["cup_lass"]["hp_lost_pct"] - a["pokemaniac"]["hp_lost_pct"] for a in group]
        loss_nerd = statistics.fmean(float(a["cup_lass"]["loss"]) - float(a["super_nerd"]["loss"]) for a in group)
        loss_maniac = statistics.fmean(float(a["cup_lass"]["loss"]) - float(a["pokemaniac"]["loss"]) for a in group)
        lo_n, hi_n = interval(vs_nerd, rng)
        lo_m, hi_m = interval(vs_maniac, rng)
        if len(group) < 10:
            verdict = "too few states"
        elif lo_m > 0:
            verdict = "TOO STRONG"
        elif lo_n <= 0:
            verdict = "TOO WEAK"
        else:
            verdict = "IN"
        print(f"| {rnd} | {len(group)} | {statistics.fmean(vs_nerd):+.1f} ({lo_n:+.1f}, {hi_n:+.1f}) | "
              f"{statistics.fmean(vs_maniac):+.1f} ({lo_m:+.1f}, {hi_m:+.1f}) | {100 * loss_nerd:+.0f} pts | "
              f"{100 * loss_maniac:+.0f} pts | {verdict} |")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
