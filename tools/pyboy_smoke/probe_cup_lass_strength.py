"""Cup Lass strength probe (CUP_LASS_PLAN.md Phase 3b).

Is the Cup Lass harder than the Super Nerd she replaces, and not harder than the
PokeManiac, in each round? Paired from identical state, so the difference is the
trainer and not the run (an observational comparison of different battles would
not be causal):

1. The autoplay agent plays a seed normally (Debug 2 boot, HARD unless --difficulty)
   and saves a state on its first overworld frame in a wild area in each round.
2. From each state, every arm arms a resident battle exactly as the resident talk
   does (wMoneyMatchState ACTIVE | NO_PAYOUT, wCurOpponent, wTrainerNo 1,
   wIsTrainerBattle) and a fresh agent plays it with its battle policy:
     super_nerd  OPP_SUPER_NERD (MONEY_MATCH_STEP), the floor
     cup_lass    OPP_LASS       (FINAL_ROUTE_STEP, her pool and sets)
     pokemaniac  OPP_POKEMANIAC (FINAL_ROUTE_STEP), the ceiling
3. Per arm, at EndOfBattle's entry (before anything after the battle touches the
   party): party HP lost (% of the party's max HP at the start), mons fainted, a
   loss (every mon fainted), and turns (MainInBattleLoop entries).

One JSON line per (seed, round, arm) to --out. The bot is not a human: trust the
arm-versus-arm differences, not the absolute numbers. Not the AI scenario runner.

    python3 tools/pyboy_smoke/probe_cup_lass_strength.py --seeds 1-4 --out /tmp/lass.jsonl
"""
from __future__ import annotations

import argparse
import io
import json
import multiprocessing
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "pyboy_smoke"))

import autoplay  # noqa: E402
from harness import RedRogueHarness  # noqa: E402
from source_constants import (  # noqa: E402
    parse_map_constants,
    parse_rgbds_constants,
    parse_trainer_constants,
)

ARTIFACTS = ROOT / "tools" / "pyboy_smoke" / "artifacts"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
ROUNDS = parse_rgbds_constants(ROOT / "constants/round_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm", ROUNDS)
OPPONENTS = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
R = ROUNDS["ROUND_BATTLES"]
WILD_MAPS = {MAPS[n] for n in ("PROCEDURAL_FOREST", "PROCEDURAL_CAVE_1",
                               "PROCEDURAL_FACILITY", "PROCEDURAL_CEMETERY_1")}
ARMS = {"super_nerd": "SUPER_NERD", "cup_lass": "LASS", "pokemaniac": "POKEMANIAC"}  # OPP_* values
ARMED = (1 << RAM["BIT_MONEY_MATCH_ACTIVE"]) | (1 << RAM["BIT_MONEY_MATCH_NO_PAYOUT"])


PLAYER = "strong"
RUNS_PER_SEED = 12


class DoneCollecting(Exception):
    pass


class Collector(autoplay.AutoplayAgent):
    """The ordinary agent, saving a state on its first overworld frame in a wild
    area per round index (gyms beaten)."""

    def __init__(self, *args, last_round_index: int, **kwargs):
        super().__init__(*args, **kwargs)
        self.last_round_index = last_round_index
        self.states: dict[int, bytes] = {}
        self.pending: int | None = None

    def on_map_change(self, current_map: int) -> None:
        super().on_map_change(current_map)
        if current_map in WILD_MAPS and not self.h.read8("wEndlessDepth"):
            round_index = self.h.read8("wBattleCount") // R
            if round_index not in self.states:
                self.pending = round_index

    def step(self) -> None:
        if (self.pending is not None and self.game_world_reads_ready()
                and not self.h.read8("hIsInBattle") and self.mode() == "overworld"):
            buf = io.BytesIO()
            self.h.save_state(buf)
            self.states[self.pending] = buf.getvalue()
            self.pending = None
            if max(self.states) >= self.last_round_index:
                raise DoneCollecting()
        super().step()


def party(h: RedRogueHarness) -> list[tuple[int, int]]:
    """[(HP, max HP)] per party mon."""
    stride = h.address("wPartyMon2") - h.address("wPartyMon1")
    out = []
    for slot in range(h.read8("wPartyCount")):
        hp = h.read_bytes("wPartyMon1HP", 2, offset=slot * stride)
        mx = h.read_bytes("wPartyMon1MaxHP", 2, offset=slot * stride)
        out.append((hp[0] << 8 | hp[1], mx[0] << 8 | mx[1]))
    return out


def fight(state: bytes, arm: str, seed: int, difficulty: str, max_frames: int,
          rng_seed: tuple[int, ...] | None = None) -> dict:
    """One arm from one state. rng_seed, when given, reseeds the game's RNG after
    loading, so states built down one fixed path still draw different enemy parties
    (pass the same seed to every arm of a sample to keep the arms paired)."""
    h = RedRogueHarness(ROOT, ARTIFACTS)
    try:
        h.load_state(io.BytesIO(state))
        if rng_seed is not None:
            h.seed_rng(rng_seed)
        before = party(h)
        seen = {"turns": 0, "end": None, "class": None, "enemy": None}

        def turn(_c) -> None:
            seen["turns"] += 1

        def end(_c) -> None:
            if seen["end"] is None:
                seen["end"] = party(h)
                seen["class"] = h.read8("wTrainerClass")
                count = h.read8("wEnemyPartyCount")
                seen["enemy"] = [h.read8("wEnemyPartySpecies", offset=i) for i in range(count)]

        h.register_hook("MainInBattleLoop", turn)
        h.register_hook("EndOfBattle", end)
        h.write8("wMoneyMatchState", ARMED)
        h.write8("wCurOpponent", OPPONENTS[ARMS[arm]])
        h.write8("wTrainerNo", 1)
        h.write8("wIsTrainerBattle", 1)
        agent = autoplay.AutoplayAgent(h, seed=seed, player=PLAYER)
        start = h.pyboy.frame_count
        started = False
        while h.pyboy.frame_count - start < max_frames:
            agent.step()
            if h.read8("hIsInBattle"):
                started = True
            if started and seen["end"] is not None and not h.read8("hIsInBattle"):
                break
        if seen["end"] is None:
            return {"arm": arm, "error": "no battle end" if started else "no battle start"}
        max_hp = sum(m for _, m in before) or 1
        lost = sum(max(0, a - b) for (a, _), (b, _) in zip(before, seen["end"]))
        fainted = sum(1 for (a, _), (b, _) in zip(before, seen["end"]) if a > 0 and b == 0)
        return {"arm": arm, "hp_lost_pct": round(100 * lost / max_hp, 2), "fainted": fainted,
                "loss": all(b == 0 for b, _ in seen["end"]), "turns": seen["turns"],
                "trainer_class": seen["class"], "enemy": seen["enemy"]}
    finally:
        h.close()


def run_seed(args: tuple[int, str, int, int, str]) -> list[dict]:
    seed, difficulty, collect_frames, fight_frames, rounds = args
    wanted = {int(r) - 1 for r in rounds.split(",")}
    h = RedRogueHarness(ROOT, ARTIFACTS)
    try:
        autoplay.boot_new_game(h, seed, difficulty=difficulty)   # a real new game: Debug 2 boots a debug party
        # The strong player (merit offers, a better battle policy) so runs reach
        # the late rounds; several runs, each round's first wild-area entry from
        # whichever run gets there (the arms still share one state each).
        agent = Collector(h, seed=seed, last_round_index=max(wanted), player=PLAYER)
        try:
            agent.run(runs=RUNS_PER_SEED, max_frames=collect_frames)
        except DoneCollecting:
            pass
        states = {r: s for r, s in agent.states.items() if r in wanted}
    finally:
        h.close()
    out = []
    for round_index, state in sorted(states.items()):
        for arm in ARMS:
            result = fight(state, arm, seed, difficulty, fight_frames)
            out.append({"seed": seed, "round": round_index + 1, "difficulty": difficulty, **result})
    return out


def parse_seeds(text: str) -> list[int]:
    seeds = []
    for part in text.split(","):
        if "-" in part:
            a, b = part.split("-")
            seeds += range(int(a), int(b) + 1)
        else:
            seeds.append(int(part))
    return seeds


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--seeds", default="1-4")
    ap.add_argument("--difficulty", default="HARD")
    ap.add_argument("--rounds", default="2,3,4,5,6,7,8", help="1-based rounds to fight in")
    ap.add_argument("--collect-frames", type=int, default=3_000_000)
    ap.add_argument("--fight-frames", type=int, default=60_000)
    ap.add_argument("--jobs", type=int, default=1)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()
    jobs = [(s, args.difficulty, args.collect_frames, args.fight_frames, args.rounds)
            for s in parse_seeds(args.seeds)]
    started = time.monotonic()
    with open(args.out, "a", encoding="utf-8") as out, multiprocessing.Pool(args.jobs) as pool:
        for rows in pool.imap_unordered(run_seed, jobs):
            for row in rows:
                out.write(json.dumps(row) + "\n")
            out.flush()
            print(f"seed {rows[0]['seed'] if rows else '?'}: {len(rows)} fights "
                  f"({time.monotonic() - started:.0f}s)", flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
