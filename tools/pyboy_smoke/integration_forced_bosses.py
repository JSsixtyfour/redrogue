"""Named boss fights played from the door to the way out: Champions Red and Cynthia, and the
mini-bosses Red and Green with every Dorm PC challenge on.

Configured: the party (level 100 to win, level 5 to lose), the run's Champion or the lobby's
mini-boss offer, and, for a Champion, the starting lobby's arrival warp, which leads to the
Champion's room with its entry scene armed. The agent plays everything after that with real input, under every autoplay check.
A new case is one row of CASES. Run it by hand; it is not part of smoke:

    python3 tools/pyboy_smoke/integration_forced_bosses.py
    python3 tools/pyboy_smoke/integration_forced_bosses.py --only cynthia --cgb
"""
from __future__ import annotations

import argparse
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, replace
import os
from pathlib import Path
import sys

import autoplay
from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants, parse_trainer_class_indexes

ROOT = autoplay.ROOT
OUTPUT = Path(__file__).parent / "artifacts/forced_bosses"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm")
CLASSES = parse_trainer_class_indexes(ROOT / "constants/trainer_constants.asm")
ALL_CHALLENGES = (1 << autoplay.CHALLENGE_BITS) - 1
MAX_FRAMES = 150_000


@dataclass(frozen=True)
class Case:
    name: str
    trainer: str  # the class name the battle must start with
    stage: str | None = None  # a mini-boss's stage; None is a Champion
    challenges: int = 0
    difficulty: str = "HARD"
    win: bool = True
    seed: int = 1
    cgb: bool = False


CASES = [
    Case("champion_red", "RED_CHAMPION"),
    Case("champion_cynthia", "CYNTHIA_CHAMPION"),
    Case("champion_cynthia_loss", "CYNTHIA_CHAMPION", win=False),
    Case("red_all_challenges", "RED_MINIBOSS", stage="ROUTE_1", challenges=ALL_CHALLENGES),
    Case("green_all_challenges", "GREEN_MINIBOSS", stage="MT_MOON_1F", challenges=ALL_CHALLENGES),
]


def boot(h: RedRogueHarness, case: Case) -> None:
    def party_level(_context) -> None:
        h.write8("wCurEnemyLevel", 100 if case.win else 5)

    h.register_hook("_AddPartyMon", party_level)
    try:
        autoplay.boot(h, case.seed, battle_count=25 if case.stage else 73, difficulty=case.difficulty,
                      challenges=case.challenges)
    finally:
        h.unregister_hook("_AddPartyMon", party_level)


def enter(h: RedRogueHarness, agent: autoplay.AutoplayAgent, case: Case) -> None:
    if case.stage is None:
        h.write8("wRunChampion", CLASSES[case.trainer])
        # The last Elite Four room arms the walk up to the Champion (Elite4PatchRoomWarps).
        h.write8("wChampionsRoomCurScript", 1)  # SCRIPT_CHAMPIONSROOM_PLAYER_ENTERS
        h.write8("wWarpEntries", 0, offset=2)
        h.write8("wWarpEntries", MAPS["CHAMPIONS_ROOM"], offset=3)
        agent.walk("up")
        agent.walk("down")
        return
    # Types above 3 are stored as 1-2 with the extension bit (MiniBossAssignDoors.setType).
    kind = RAM["MINIBOSS_" + case.trainer.removesuffix("_MINIBOSS")]
    if kind > RAM["MINIBOSS_EXT_TYPE_BASE"]:
        kind -= RAM["MINIBOSS_EXT_TYPE_BASE"]
        h.write8("wMiniBossCount", h.read8("wMiniBossCount") | 1 << RAM["BIT_MINIBOSS_OFFER_EXT"])
    h.enter_stage_door1(MAPS[case.stage], description=case.stage,
                        miniboss_bits=kind << RAM["MINIBOSS_TYPE_SHIFT"])


def play(case: Case) -> list[str]:
    """What went wrong; empty when the fight and what follows it are right."""
    OUTPUT.mkdir(parents=True, exist_ok=True)
    h = RedRogueHarness(ROOT, OUTPUT, cgb_mode=case.cgb)
    try:
        boot(h, case)
        agent = autoplay.AutoplayAgent(h, seed=case.seed, player="strong")
        enter(h, agent, case)
        start = h.pyboy.frame_count
        while h.pyboy.frame_count - start < MAX_FRAMES:
            agent.step()
            agent.checks.after_step()
            if agent.checks.crash or h.hook_errors or agent.report.runs:
                break
            if case.stage and case.trainer in agent.specials["fought"] and agent.current_map == agent.lobby_map:
                break
        problems = [f"crash: {agent.checks.crash}"] if agent.checks.crash else []
        problems += [f"hook error: {error}" for error in h.hook_errors[:3]]
        problems += [f"anomaly: {a['check']}: {a['detail']}" for a in agent.checks.anomalies]
        # A run that ended has moved its record into the report.
        run = agent.report.runs[0] if agent.report.runs else None
        specials = run["specials"] if run else agent.specials
        if specials["fought"] != [case.trainer]:
            problems.append(f"fought {specials['fought']}, not {case.trainer} once")
        if case.stage is None and specials["champion"] != case.trainer:
            problems.append(f"the Champion in the room was {specials['champion']}")
        want = "blackout" if not case.win else "champion" if case.stage is None else None
        got = run["outcome"] if run else None
        if got != want:
            problems.append(f"the run ended as {got}, not {want}, on {agent.map_name(h.read8('hCurMap'))}")
        elif case.stage and case.win and agent.current_map != agent.lobby_map:
            problems.append(f"never came back to the lobby from {case.stage}")
        if not run and autoplay.challenge_mask(h) != case.challenges:
            problems.append(f"challenges became {autoplay.challenge_mask(h):#x}")
        if problems:
            h.pyboy.screen.image.save(OUTPUT / f"{case.name}{'_cgb' if case.cgb else ''}.png")
        return problems
    finally:
        h.close()


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--only", default="", help="cases whose name contains this")
    parser.add_argument("--cgb", action="store_true", help="CGB alone (default: every case in both modes)")
    parser.add_argument("--jobs", type=int, default=min(5, os.cpu_count() or 1))
    args = parser.parse_args(argv)
    cases = [replace(case, cgb=cgb) for case in CASES if args.only in case.name
             for cgb in ((True,) if args.cgb else (False, True))]
    if not cases:
        parser.error(f"no case matches {args.only!r}")
    failed = 0
    with ProcessPoolExecutor(args.jobs) as pool:
        for case, problems in zip(cases, pool.map(play, cases)):
            failed += bool(problems)
            print(f"{'FAIL' if problems else 'ok  '} {case.name} {'CGB' if case.cgb else 'DMG'}", flush=True)
            for problem in problems:
                print(f"       {problem}")
    print(f"{len(cases) - failed}/{len(cases)} cases passed")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
