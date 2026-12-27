"""Solve, check and record level curves against gap targets (model only).

  # Record the targets: measure the curve the source holds today (also records
  # the trainer class mix in data/rarity_snapshot.csv; later runs warn when it drifts).
  # The run shape options (--curve, --starter-level, --skip, --exp-all, --explore)
  # are honoured and written into the file's header; options that would change the
  # curve itself are rejected.
  python tools/balance/curve_solver.py --write-targets --curve I --runs 2000

  # Record to or check against another targets file (its class mix goes beside it).
  python tools/balance/curve_solver.py --write-targets --targets tmp/targets.csv

  # How far is the source from the targets? (no solve)
  python tools/balance/curve_solver.py --from-round 0

  # Re-solve every round for a new run shape, then show the edits to make.
  python tools/balance/curve_solver.py --starter-level 8 --skip 4,7 --exp-all equal6875

  # A named curve (shifts + hand adjustments), optionally re-solved from a round.
  # Curve I is what the source holds today, so --curve I --from-round 0 checks it.
  python tools/balance/curve_solver.py --curve I --from-round 0
  python tools/balance/curve_solver.py --curve I --from-round 1

  # Hand adjustments on top: KIND@ROUND:DELTA, KIND in route/gym/leader/wild/boss/stage/miniboss
  python tools/balance/curve_solver.py --curve I --from-round 0 --adjust leader@6:+1

Gap = enemy top level - the rolled starter's level when the battle starts.
Difficulty is HARD (the balance baseline). Nothing is written to the .asm: the
"Edits" section lists the values to change by hand (BALANCE_CHANGELOG rule).
"""

from __future__ import annotations

import argparse
import math
import subprocess
import sys
import time
from dataclasses import replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import curve  # noqa: E402
import model  # noqa: E402
import parse  # noqa: E402
from model import Config  # noqa: E402

# Named curves: the run shape they assume, per-round shifts from the source's
# tables, and hand adjustments after. The shifts are applied to the source as it
# stands, so F and G only reproduce from the 2026-10-09 tables (check out that
# commit to rebuild them) and H from 196e3367's parent; I is the source since
# 2026-12-22 and needs no shifts.
CURVES = {
    "F": dict(config={}, shifts={}, adjust=[]),
    # Curve G (2026-10-09 player-feedback pass, "A+" in the Phase 0 docs): Curve
    # F's gaps re-solved from round 1 for an L8 start, routes 4 and 7 skipped and
    # EXP Share 68.75%; then Gym 4 -1 and round 8's non-gym fights -1.
    "G": dict(config=dict(starter_level=8, rival_level=8, skip_rounds=(4, 7), exp_all="equal6875"),
              shifts={1: 2, 2: 2, 3: 2, 7: -3, 8: -2, 9: -1},
              adjust=[("gym", 4, -1), ("route", 8, -1), ("wild", 8, -1), ("boss", 8, -1), ("stage", 8, -1)]),
    # Curve H (2026-12-12 balance check, BALANCE_EXP_SOURCES_INVENTORY_2026-12-12.md):
    # the model counts wild-area trainers and their encounter-cap cost, a 1.5x
    # exploration player; Gyms 1-2 raised to leader gaps +3.1/+3.2, then rounds
    # 2-9 re-solved with --explore 1.5 and the hand adjustments in
    # BALANCE_SOLVE_PROPOSAL_2026-12-12_adjust.txt. Aces 15 21 28 31 37 45 49 57.
    # Its targets are data/gap_targets.csv as recorded that day. Follow-up
    # (2026-12-13, CURVE_H_FOLLOWUP_PLAN): round 8's wild boss 54 -> 55, so its
    # recorded gap target (+4.3) clears the Gym 8 ace's (+3.3). Then
    # CHAMPION_BASE_LEVEL 59 -> 60: the shared finale shift had left the
    # Champion at +2.6, under Gym 8's leader; now +3.6, the hardest leader.
    "H": dict(config=dict(starter_level=8, rival_level=8, skip_rounds=(4, 7), exp_all="equal6875", explore=1.5),
              shifts={}, adjust=[]),
    # Curve I (2026-12-22, BALANCE_ASSESSMENT_2026-12-22.md, commit 196e3367): Curve H
    # plus changes picked from paired played fights, not a re-solve. Gym 1 L13/16
    # (leader gap +3.1 -> +3.9 on purpose), Gym 4 four mons L25/27/29/31 (same
    # ace), round 1 route L5-6, wild EXP -12.5% with the budget 10..21, wild-area
    # boss rarity bump 128. Aces 16 21 28 31 37 45 49 57. Targets re-recorded the
    # same day. Not in the model: the boss stat stages, the gym TM bonus and the
    # reward-Pokemon ramp (no level effect). 2026-12-27: Gym 1 is L14/15 (ace 15,
    # leader gap +2.9); only that target was changed.
    "I": dict(config=dict(starter_level=8, rival_level=8, skip_rounds=(4, 7), exp_all="equal6875", explore=1.5),
              shifts={}, adjust=[]),
}


def parse_adjust(spec: str) -> tuple[str, int, int]:
    kind, rest = spec.split("@")
    rnd, delta = rest.split(":")
    if kind not in curve.ADJUST_KINDS:
        raise argparse.ArgumentTypeError(f"kind must be one of {curve.ADJUST_KINDS}")
    return kind, int(rnd), int(delta)


def parse_target(spec: str) -> tuple[int, str, float]:
    """'ROUND,COLUMN=GAP'. Rounds 1-8 take curve.COLUMNS, 9 takes FINALE_COLUMNS."""
    try:
        where, value = spec.split("=")
        r, column = where.split(",", 1)
        rnd, gap = int(r), float(value)
    except ValueError:
        raise argparse.ArgumentTypeError(f"{spec!r}: expected ROUND,COLUMN=GAP, e.g. '1,Leader=+2.3'")
    if not 1 <= rnd <= 9:
        raise argparse.ArgumentTypeError(f"{spec!r}: round must be 1-9 (9 = the finale)")
    columns = curve.FINALE_COLUMNS if rnd == 9 else curve.COLUMNS
    if column not in columns:
        raise argparse.ArgumentTypeError(f"{spec!r}: round {rnd} has no column {column!r}; "
                                         f"one of {', '.join(columns)}")
    if not math.isfinite(gap):
        raise argparse.ArgumentTypeError(f"{spec!r}: the gap must be a finite number")
    return rnd, column, gap


def rarity_path(targets_path: Path) -> Path:
    """The class-mix snapshot that belongs to a targets file."""
    if targets_path.resolve() == curve.TARGETS_CSV.resolve():
        return curve.RARITY_CSV
    return targets_path.with_name(targets_path.stem + "_rarity.csv")


def run_shape(cfg: Config) -> str:
    return (f"starter L{cfg.starter_level}, rival L{cfg.rival_level}, "
            f"skipped routes {list(cfg.skip_rounds) or 'none'}, EXP Share {cfg.exp_all}, "
            f"explore {cfg.explore:g}")


def git_commit() -> str:
    try:
        sha = subprocess.run(["git", "rev-parse", "--short", "HEAD"], capture_output=True, text=True,
                             cwd=curve.HERE).stdout.strip()
        dirty = subprocess.run(["git", "status", "--porcelain"], capture_output=True, text=True,
                               cwd=curve.HERE).stdout.strip()
        return sha + ("+dirty" if dirty else "")
    except OSError:
        return "?"


def edits(before, after) -> list[str]:
    out = []
    a, b = curve.table_values(before), curve.table_values(after)
    for name in a:
        if a[name] != b[name]:
            changed = [(f"R{i + 1} " if len(a[name]) > 1 else "") + f"{x}->{y}" for i, (x, y) in enumerate(zip(a[name], b[name])) if x != y]
            out.append(f"- `{name}`: {' '.join(map(str, b[name]))}  ({', '.join(changed)})")
    return out or ["- none"]


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", type=int, default=1000, help="runs for the final measurement")
    ap.add_argument("--solve-runs", type=int, default=300)
    ap.add_argument("--curve", choices=tuple(CURVES), help="start from a named curve (shape, shifts, adjustments)")
    ap.add_argument("--starter-level", type=int)
    ap.add_argument("--skip", help="rounds whose route is skipped, e.g. 4,7")
    ap.add_argument("--exp-all", choices=model.EXP_SHARE_CANDIDATES)
    ap.add_argument("--from-round", type=int, help="solve rounds from here on (default 1; 0 = no solve)")
    ap.add_argument("--ease", help="target minus this: round 1, later rounds (default 0,0)")
    ap.add_argument("--adjust", action="append", type=parse_adjust, default=[], metavar="KIND@ROUND:DELTA")
    ap.add_argument("--write-targets", action="store_true", help="measure the current source and save targets")
    ap.add_argument("--tolerance", type=float, default=0.5)
    ap.add_argument("--explore", type=float, help="wild-area steps as a multiple of the measured path")
    ap.add_argument("--target", action="append", type=parse_target, default=[], metavar="ROUND,COLUMN=GAP",
                    help="override one target for this run, e.g. '1,Leader=+2.3'")
    ap.add_argument("--targets", type=Path, default=curve.TARGETS_CSV,
                    help="targets file to check against, or to write with --write-targets")
    ap.add_argument("--out", type=Path)
    args = ap.parse_args()

    g0 = parse.load_all()
    named = CURVES[args.curve] if args.curve else dict(config={}, shifts={}, adjust=[])
    cfg = Config(**named["config"])
    if args.starter_level is not None:
        cfg = replace(cfg, starter_level=args.starter_level, rival_level=args.starter_level)
    if args.skip is not None:
        cfg = replace(cfg, skip_rounds=tuple(int(x) for x in args.skip.split(",") if x))
    if args.exp_all is not None:
        cfg = replace(cfg, exp_all=args.exp_all)
    if args.explore is not None:
        cfg = replace(cfg, explore=args.explore)

    if args.write_targets:
        # Targets are measured, never solved or hand-edited: reject what would
        # record a curve other than the source's.
        moved = args.curve and (named["shifts"] or named["adjust"])
        bad = [flag for flag, used in (("--adjust", args.adjust), ("--from-round", args.from_round),
                                       ("--ease", args.ease), ("--target", args.target), ("--out", args.out),
                                       (f"--curve {args.curve} (it moves the source's levels)", moved)) if used]
        if bad:
            ap.error(f"--write-targets measures the source as it stands; drop {', '.join(bad)}")
        _, gaps, rows = curve.run(g0, cfg, args.runs)
        note = (f"Measured {time.strftime('%Y-%m-%d')} at {git_commit()} from the source as it stands "
                f"(curve {args.curve or 'source'}; {run_shape(cfg)}; HARD), {args.runs} runs.")
        curve.write_targets(gaps, note, args.tolerance, args.targets)
        curve.write_rarity_snapshot(g0.tables, note, rarity_path(args.targets))
        print(f"wrote {args.targets}")
        print(f"wrote {rarity_path(args.targets)}")
        return 0

    from_round = 1 if args.from_round is None else args.from_round
    targets = curve.load_targets(args.targets)
    if not targets:
        print(f"no targets in {args.targets}: run with --write-targets first")
        return 1
    for r, column, value in args.target:
        tol = targets.get(r, {}).get(column, (0.0, args.tolerance))[1]
        targets.setdefault(r, {})[column] = (value, tol)
    target_means = {r: {c: t for c, (t, _) in cols.items()} for r, cols in targets.items()}

    g = g0
    for r, d in named["shifts"].items():
        g = curve.shift_round(g, r, d)
    for kind, r, d in named["adjust"]:
        g = curve.adjust(g, kind, r, d)
    shifts = {}
    if from_round:
        solve_targets = [(r, column) for r, column, _ in args.target if r >= from_round]
        if solve_targets:
            _, sampled, _ = curve.run(g, cfg, args.solve_runs)
            for r, column in solve_targets:
                if column not in sampled.get(r, {}):
                    ap.error(f"--target {r},{column}: no samples for the solve. "
                             "Check the run shape or increase --solve-runs.")
        ease = tuple(float(x) for x in (args.ease or "0,0").split(","))
        g, shifts = curve.solve(g, cfg, target_means, from_round, args.solve_runs, ease)
    for kind, r, d in args.adjust:
        g = curve.adjust(g, kind, r, d)

    runs, gaps, rows = curve.run(g, cfg, args.runs)
    for r, column, _ in args.target:
        if column not in gaps.get(r, {}):
            ap.error(f"--target {r},{column}: no such fight is measured in the final "
                     f"{args.runs} runs. Check the run shape or increase --runs.")
    misses = curve.out_of_tolerance(gaps, targets)
    snapshot = curve.load_rarity_snapshot(rarity_path(args.targets))
    drift = curve.fmt_rarity_drift(curve.rarity_drift(g.tables, snapshot), cfg.skip_rounds)
    if drift and args.out:   # the report carries it too; make a file-only run say so on the console
        print(drift[0], file=sys.stderr)
    shape = run_shape(cfg)
    out = [f"# Curve solve ({time.strftime('%Y-%m-%d %H:%M')}, {git_commit()})", "",
           f"Run shape: {shape}. Difficulty HARD. {args.runs} runs. Curve: {args.curve or 'source'}; "
           f"solved from round {from_round or 'none'}; adjustments {args.adjust or 'none'}.", "",
           f"- Leader aces: {' '.join(map(str, curve.leader_aces(g)))} "
           f"(source {' '.join(map(str, curve.leader_aces(g0)))})",
           f"- Team average at the Champion: {rows[-1]['team_rolled']:.1f}; starter {rows[-1]['ace_rolled']:.1f}",
           f"- Spendable money (HARD, its prize bonus included): {rows[-1]['spendable']:,.0f}",
           f"- Cells outside tolerance: {len(misses)} of {len(curve.deviations(gaps, targets))}",
           f"- Curve rules broken: {len(curve.rule_violations(gaps))}", ""]
    if not snapshot:
        out += [f"_No rarity snapshot (`{rarity_path(args.targets)}`): the targets' class mix "
                "is unknown. Run `--write-targets` to record both._", ""]
    out += drift
    if shifts:
        out += ["Per-round shift from the solve: "
                + ", ".join(f"R{r if r < 9 else 'finale'} {d:+d}" for r, d in shifts.items()), ""]
    out += curve.fmt_gap_table("Gaps: target / this curve (`!` = outside tolerance)", gaps, rows, targets,
                               compare=target_means, tables=g.tables)
    out += curve.fmt_rule_check(gaps)
    out += curve.fmt_paired(curve.paired_boss_leader(runs))
    out += curve.fmt_split_bosses(curve.split_route_bosses(runs))
    out += curve.fmt_ai_tiers(curve.ai_tier_table(runs), "AI tier by round and fight (HARD)")
    out += curve.fmt_effective_gaps(curve.effective_gap_table(runs, curve.load_tier_worth()))
    out += curve.fmt_slow_payoff(curve.slow_payoff(g, runs))
    out += ["## Edits to make in the source (vs today's values)", ""] + edits(g0, g) + [""]
    text = "\n".join(out) + "\n"
    if args.out:
        args.out.write_text(text, encoding="utf-8", newline="\n")
        print(f"wrote {args.out}")
    else:
        print(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())
