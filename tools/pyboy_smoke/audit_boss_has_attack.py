"""No wild-area boss may come to battle without an attack.

    python3 tools/pyboy_smoke/audit_boss_has_attack.py                 # HARD, every species group
    python3 tools/pyboy_smoke/audit_boss_has_attack.py --draws 10000 --difficulty NORMAL --groups 1

All four areas roll their boss the same way, so one set of rolls covers them: the game's own
level, class and species routines, `--draws` times in each round. Every distinct boss is then
loaded by LoadEnemyMonData with the signals the game itself uses for a boss (IsStageBossBattle):
the map and the talked-to sprite, or the Cemetery's own flag, which also brings the Ghost step,
here with its status move, the one that leaves the fewest attacks. wAITier stays 0: that is what
a boss has in the early rounds, so a fix that waits for the boss AI cannot pass. Because both the roll
and the loader are the game's, a fix in either place turns this green.

An attack is what the game's trainer repair accepts: a move that deals damage (Dream Eater does
not count, it needs a sleeping target), or METRONOME, MIRROR MOVE, MIMIC or BIDE.
Exits 1 when any boss has none, with the share of rolls it stands for.
"""
from __future__ import annotations

import argparse
from collections import Counter
from concurrent.futures import ProcessPoolExecutor
import io
import os
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tools/balance"), str(ROOT / "tools")]
from harness import RedRogueHarness  # noqa: E402
from source_constants import names_by_value, parse_map_constants, parse_rgbds_constants  # noqa: E402
import movesets  # noqa: E402

DIFFICULTIES = ("VERY_EASY", "EASY", "NORMAL", "HARD", "VERY_HARD")
FIRST_ROUND = 1  # 0-based: wild areas start in round 2
GROUPS_OVERRIDE = 0x80  # GROUP_OVERRIDE_TAG: active without Palm's events


def constants(name: str) -> dict[str, int]:
    return parse_rgbds_constants(ROOT / f"constants/{name}.asm")


RAM = constants("ram_constants")
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")


def boss_moves(h, state, species, form, level, move_names, cemetery_move=None) -> list[str]:
    state.seek(0)
    h.load_state(state)
    h.write8("hIsInBattle", 1)
    h.write8("wIsTrainerBattle", 0)
    h.write8("wAITier", 0)
    cemetery = cemetery_move is not None
    h.write8("wProcCemBossBattle", int(cemetery))
    talked = 1 << RAM["BIT_TALKED_TO_TRAINER"]
    status = h.read8("wStatusFlags3")
    h.write8("wStatusFlags3", status & ~talked & 0xFF if cemetery else status | talked)
    h.write8("hActiveSpriteIndex", 1)
    h.write8("hCurMap", MAPS["PROCEDURAL_CEMETERY_4" if cemetery else "PROCEDURAL_CAVE_1"])
    if cemetery:
        h.write_sram_bytes("sProcCemeteryBossMove", [cemetery_move], bank=0)
    h.write8("wLinkState", 0)
    h.write8("wRoguePokemon1", species)
    h.write8("wRoguePokemonForm1", form)
    for label in ("wEnemyMonSpecies2", "wCurPartySpecies", "wCurSpecies"):
        h.write8(label, species)
    h.write8("wCurEnemyLevel", level)
    h.write8("wSpawnForm", form)

    def moves(harness) -> list[int]:
        if harness.read8("wEnemyMonSpecies") != species or harness.read8("wEnemyMonLevel") != level:
            raise AssertionError(f"species {species} L{level} did not load")
        return harness.read_bytes("wEnemyMonMoves", 4)

    got = h.call_routine("LoadEnemyMonData", capture=moves)
    if cemetery:
        # A boss that knows the rolled move already is given another of the three.
        if not {"LICK", "NIGHT_SHADE", "CONFUSE_RAY"} & {move_names[move] for move in got if move}:
            raise AssertionError(f"species {species} L{level} did not get the Ghost move: {got}")
    return [move_names[move] for move in got if move]


def audit_round(job) -> tuple[int, int, int, int, dict[str, Counter]]:
    """(round, level, rolls, distinct bosses, area -> {text: rolls it stands for})"""
    index, draws, difficulty, groups = job
    ram, species_ids, move_ids = constants("ram_constants"), constants("pokemon_constants"), constants("move_constants")
    round_battles = constants("round_constants")["ROUND_BATTLES"]
    move_names = names_by_value(move_ids)
    data = movesets.load()
    names = {}
    for name, value in species_ids.items():
        if (name, 0) in data.mons:
            names.setdefault(value, name)
    h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts")
    try:
        # Rolled in the lobby, where the game rolls it, and loaded in a battle below.
        h.boot_to_lobby()
        h.park_before_hijack(idle=True)
        # GetRunProgress reads the battle count alone unless this is an Endless run.
        h.write8("wEndlessDepth", 0)
        h.write8("wBattleCount", index * round_battles + 1)
        h.write8("wOptions2", h.read8("wOptions2") & ~ram["DIFFICULTY_MASK"] & 0xFF | ram[f"DIFFICULTY_{difficulty}"])
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [groups | GROUPS_OVERRIDE], bank=1)
        state = io.BytesIO()
        h.save_state(state)
        level = h.call_routine("PCGetBossLevel", capture=lambda hh: hh.read8("wCurEnemyLevel"))
        rng, rolled = random.Random(f"{index}/{difficulty}/{groups}"), Counter()
        entry = {"e": 0}
        bank, address = h.symbols.get("Random_Boss_Selection_Far")

        def inject(_context) -> None:
            h.pyboy.register_file.E = entry["e"]

        h.pyboy.hook_register(bank, address, inject, None)
        try:
            for _ in range(draws):
                state.seek(0)
                h.load_state(state)
                h.seed_rng([rng.randrange(256) for _ in range(4)])
                entry["e"] = h.call_routine("PCRollBossClassFar", capture=lambda hh: hh.pyboy.register_file.E)
                rolled[h.call_routine("Random_Boss_Selection_Far", capture=lambda hh: (
                    hh.pyboy.register_file.D, hh.pyboy.register_file.E))] += 1
        finally:
            h.pyboy.hook_deregister(bank, address)
    finally:
        h.close()

    h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts")
    try:
        h.boot_fight2(seed=1)
        state = io.BytesIO()
        h.save_state(state)
        bad = {"cave, forest, facility": Counter(), "cemetery": Counter()}
        for (species, form), count in rolled.items():
            text = names.get(species, f"species {species}") + (f" form {form}" if form else "")
            for area, ghost in (("cave, forest, facility", None), ("cemetery", move_ids["CONFUSE_RAY"])):
                got = boss_moves(h, state, species, form, level, move_names, ghost)
                if not any(move in data.damaging and move != "DREAM_EATER" or move in movesets.ABLE_TO_DAMAGE
                           for move in got):
                    bad[area][f"{text} L{level} {'/'.join(got)}"] += count
        return index + 1, level, draws, len(rolled), bad
    finally:
        h.close()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--draws", type=int, default=2000, help="bosses rolled per round")
    parser.add_argument("--difficulty", choices=DIFFICULTIES, default="HARD")
    parser.add_argument("--groups", type=int, default=7, choices=range(1, 8),
                        help="species groups: 1 Kanto, +2 Johto, +4 Time Warp")
    parser.add_argument("--jobs", type=int, default=min(5, os.cpu_count() or 1))
    args = parser.parse_args()
    rounds = constants("round_constants")
    last = rounds["LAST_ROUND_BATTLECOUNT"] // rounds["ROUND_BATTLES"]
    jobs = [(index, args.draws, args.difficulty, args.groups) for index in range(FIRST_ROUND, last + 1)]
    failed = distinct_total = 0
    with ProcessPoolExecutor(args.jobs) as pool:
        for number, level, draws, distinct, bad in pool.map(audit_round, jobs):
            distinct_total += distinct
            print(f"round {number} L{level}: {distinct} different bosses in {draws} rolls", flush=True)
            for area, found in bad.items():
                failed += len(found)
                if found:
                    print(f"  {area}: {sum(found.values()) / draws:.2%} have no attack: "
                          + "; ".join(f"{text} x{n}" for text, n in found.most_common()))
    if distinct_total < 100:  # the rolls must really have varied
        print(f"only {distinct_total} different bosses rolled: the audit measured nothing")
        return 2
    print("FAIL: bosses without an attack" if failed else "every boss rolled has an attack")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
