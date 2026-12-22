"""Stage reward offer odds by round, next to what enemy trainers field (model only).

Every stage's Reward Room offers three Pokemon (rogue_pokemon_randomized_batch).
Slot 1 can first become a trade offer (RogueRewardTradeRoll); every other slot
rolls its class on the stage-reward ladder at the room's luck (model.reward_luck:
the witch's rarity prize, the Fan Club gift, a mini-boss stage, Rare Scope, and the
reduced-rarity challenge). Odds are exact per room (model.reward_class_odds /
trade_offer_odds), averaged over the rooms the simulated runs reach.

Not modelled: the duplicate-species re-roll between slots (a second roll of the same
species re-rolls its class too) and Debug mode's forced trade attempt.

  python tools/balance/reward_odds.py                      # the default player, HARD
  python tools/balance/reward_odds.py --rare-scope 3 --fan-club 1
  python tools/balance/reward_odds.py --sweep              # each luck source on its own
"""
from __future__ import annotations

import argparse
import statistics
import sys
from dataclasses import replace
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import model  # noqa: E402
import parse  # noqa: E402

CLASS_NAMES = ("Poke", "Great", "Ultra", "Master")
TRAINER_KINDS = ("route", "route_final", "gym_trainer", "gym_final", "wild_trainer", "wild_trainer_final")


def room_odds(luck: int, party: list[int], row: int | None = None) -> dict[str, float]:
    """One room, exactly: P(offer class) averaged over its 3 slots, P(at least one
    Ultra or better), P(at least one Master), P(a trade offer). row = the room's
    reward_class_width_rows row (round - 1); None = the fixed tables."""
    roll = model.reward_class_odds(luck, row=row)
    p_trade, trade = model.trade_offer_odds(party)
    slot1 = [p_trade * t + (1 - p_trade) * r for t, r in zip(trade, roll)]
    per_offer = [(a + 2 * b) / 3 for a, b in zip(slot1, roll)]
    ultra1, ultra = sum(slot1[2:]), sum(roll[2:])
    return {
        **{name: per_offer[i] for i, name in enumerate(CLASS_NAMES)},
        "ultra_plus_room": 1 - (1 - ultra1) * (1 - ultra) ** 2,
        "master_room": 1 - (1 - slot1[3]) * (1 - roll[3]) ** 2,
        "trade": p_trade,
    }


def enemy_mix(g, runs) -> dict[int, dict[str, float]]:
    """Per round: share of route/gym trainers' Pokemon that are Ultra or Master class,
    and share of those trainers fielding at least one."""
    mons: dict[int, list[int]] = {}
    trainers: dict[int, list[int]] = {}
    for run in runs:
        rnd = 0
        for battle, (r, kind, _) in zip([b for b in run.battles if b.mons], run.gaps):
            if kind not in TRAINER_KINDS or not 1 <= r <= 8:
                continue
            classes = []
            for sp, _ in battle.mons:
                c = parse.classify(g.rarity, sp, ("KANTO",))
                classes.append(c[1] + 1 if c else 0)
            hi = [c >= 3 for c in classes]
            mons.setdefault(r, []).extend(hi)
            trainers.setdefault(r, []).append(any(hi))
    return {r: {"mons": statistics.mean(mons[r]), "trainers": statistics.mean(trainers[r])}
            for r in sorted(mons)}


def table(g, cfg: model.Config, runs: int, seed: int) -> tuple[list[str], dict]:
    sims = model.simulate(g, cfg, runs, seed)
    rows: dict[int, list[dict]] = {}
    lucks: dict[int, list[int]] = {}
    for run in sims:
        for rnd, _, luck, party in run.rewards:
            rows.setdefault(rnd, []).append(room_odds(luck, party, min(max(rnd - 1, 0), len(model.REWARD_ROWS) - 1)))
            lucks.setdefault(rnd, []).append(luck)
    enemy = enemy_mix(g, sims)
    out = ["| Round | Rooms | Mean luck | Poke | Great | Ultra | Master | Ultra+ in room | Master in room "
           "| Trade | Enemy mons Ultra+ | Trainers with an Ultra+ |",
           "|---" * 12 + "|"]
    summary = {}
    for r in sorted(rows):
        avg = {k: statistics.mean(d[k] for d in rows[r]) for k in rows[r][0]}
        summary[r] = avg
        e = enemy.get(r, {})
        out.append(f"| {r} | {len(rows[r])} | {statistics.mean(lucks[r]):.0f} | "
                   + " | ".join(f"{100 * avg[n]:.1f}%" for n in CLASS_NAMES)
                   + f" | {100 * avg['ultra_plus_room']:.1f}% | {100 * avg['master_room']:.1f}% | "
                   f"{100 * avg['trade']:.1f}% | "
                   + (f"{100 * e['mons']:.0f}% | {100 * e['trainers']:.0f}% |" if e else "- | - |"))
    return out, summary


def config_from(args, base: model.Config) -> model.Config:
    return replace(base, difficulty=args.difficulty, rare_scope=args.rare_scope,
                   take_rarity_gift=args.fan_club, reduced_rarity=args.reduced,
                   reward_prize_start_count=args.prize_from)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--runs", type=int, default=2000)
    ap.add_argument("--seed", type=int, default=1)
    ap.add_argument("--difficulty", choices=model.DIFFICULTIES, default="hard")
    ap.add_argument("--prize-from", type=int, default=None, metavar="COUNT",
                    help="the witch's rarity prize is owned from this wBattleCount")
    ap.add_argument("--fan-club", type=float, default=0.0, metavar="P",
                    help="chance the player takes the Fan Club's rarity gift when offered")
    ap.add_argument("--rare-scope", type=int, default=0, choices=(0, 1, 2, 3))
    ap.add_argument("--reduced", action="store_true", help="the reduced-rarity run challenge")
    ap.add_argument("--sweep", action="store_true",
                    help="the default player, then each luck source on its own (owned all run)")
    args = ap.parse_args(argv)
    g = parse.load_all()
    base = model.Config(difficulty=args.difficulty)
    if not args.sweep:
        cfg = config_from(args, base)
        out, _ = table(g, cfg, args.runs, args.seed)
        print(f"### Stage reward offers, {args.difficulty.upper()}, {args.runs} runs "
              f"(prize from {args.prize_from}, Fan Club {args.fan_club}, Rare Scope {args.rare_scope}, "
              f"reduced {args.reduced})\n")
        print("\n".join(out))
        return 0
    cases = [("Default player (only mini-boss stages add luck)", base),
             ("Witch rarity prize, owned all run", replace(base, reward_prize_start_count=0)),
             ("Fan Club rarity gift, always taken", replace(base, take_rarity_gift=1.0)),
             ("Rare Scope tier 1", replace(base, rare_scope=1)),
             ("Rare Scope tier 3", replace(base, rare_scope=3)),
             ("Witch prize + Fan Club + Rare Scope 3", replace(base, reward_prize_start_count=0,
                                                              take_rarity_gift=1.0, rare_scope=3)),
             ("Reduced-rarity challenge", replace(base, reduced_rarity=True))]
    for title, cfg in cases:
        out, _ = table(g, cfg, args.runs, args.seed)
        print(f"### {title}\n")
        print("\n".join(out) + "\n")
    return 0


if __name__ == "__main__":
    sys.exit(main())
