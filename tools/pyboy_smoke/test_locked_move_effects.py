"""Locked-in player attacks count as attacks, and a hit rounded down to 0 says so.

Thrash and Petal Dance after the first turn, a trapping move's later turns and Bide's release
skip PlayerCanExecuteMove, so they never published wBridgeRepeatState: the witch's recoil, the
same-move penalty, Life Orb and Repeat! treated them as turns without an attack (playthrough
2026-12-24: Petal Dance knocked out a SANDSLASH for free under the recoil challenge).

REDROGUE_LOCKED_MOVE_ROM names another build stem, to confirm the tests fail on an older ROM.
"""
from __future__ import annotations

import os
import unittest
from pathlib import Path

import fight2_driver
import run_ai_benchmark as rab
from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
ROM = os.environ.get("REDROGUE_LOCKED_MOVE_ROM", "pokeblue_debug")
SPECIES = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
MOVES = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
TYPES = parse_rgbds_constants(ROOT / "constants/type_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm")
TRAINERS = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
LOCKED = 1 << 0 | 1 << 1 | 1 << 5  # STORING_ENERGY, THRASHING_ABOUT, USING_TRAPPING_MOVE
HIT_TARGET = 1 << 1  # wMoveDidntMiss: the attack reached the target itself


class LockedMoveEffectsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(ROOT, ARTIFACTS, rom=ROM)
        self.addCleanup(self.h.close)

    def mon(self, species: str, move: str, level: int) -> dict:
        return {"species": SPECIES[species], "level": level, "moves": [MOVES[move]]}

    def start(self, player: tuple, enemy: tuple) -> fight2_driver.Fight2Driver:
        self.h.inject_fight2_spec([self.mon(*player)], [self.mon(*enemy)],
                                  trainer_class=TRAINERS["COOLTRAINER_M"], ai_tier=0)
        driver = fight2_driver.Fight2Driver(
            self.h, tier=0, player_policy="random",
            move_powers=rab.parse_move_powers(ROOT / "data/moves/moves.asm"))
        driver.move_override = 0
        return driver

    def damaging_turns(self, move: str, enemy_move: str = "SPLASH") -> list[dict]:
        """Every player turn that dealt damage: was it a locked turn, and what did recoil take?"""
        h = self.h
        driver = self.start(("DRAGONITE", move, 30), ("SNORLAX", enemy_move, 60))
        regs = h.pyboy.register_file
        turns: list[dict] = []
        turn = {"locked": False}
        state = {"after": 0}
        mask = 1 << RAM["RUN_CH_RECOIL_PHYSICAL"] | 1 << RAM["RUN_CH_RECOIL_SPECIAL"]

        def committed(_context) -> None:
            state["after"] = len(turns)  # every turn up to here is over
            turn["locked"] = bool(h.read8("wPlayerBattleStatus1") & LOCKED)
            h.write8("wRunChallenges", mask & 0xFF)
            h.write8("wRunChallenges", mask >> 8, offset=1)
            for offset in range(2):  # never faint of the recoil
                h.write8("wBattleMonHP", h.read8("wBattleMonMaxHP", offset=offset), offset=offset)

        def post_move(_context) -> None:
            high, low = h.read_bytes("wDamage", 2)
            if h.read8("wMoveDidntMiss") & HIT_TARGET:
                turns.append({**turn, "damage": high << 8 | low, "recoil": None})

        def recoil(_context) -> None:
            turns[-1]["recoil"] = regs.B << 8 | regs.C

        h.register_hook("BattleTurnCommitted", committed)
        h.register_hook("HandlePostPlayerMoveWitchEffects", post_move)
        h.register_hook("ApplyWitchSelfDamage", recoil)
        driver.boot(1)
        driver.play(1200, stop=lambda: sum(t["locked"] for t in turns[:state["after"]]) >= 2)
        self.assertEqual(h.hook_errors, [])
        done = turns[:state["after"]]
        self.assertTrue(any(t["locked"] for t in done), f"no locked turn dealt damage: {turns}")
        return done

    def check_recoil(self, move: str, enemy_move: str = "SPLASH") -> None:
        turns = self.damaging_turns(move, enemy_move)
        for turn in turns:
            self.assertEqual(turn["recoil"], max(1, turn["damage"] // 4), turns)

    def test_thrash_pays_recoil_every_turn(self) -> None:
        self.check_recoil("THRASH")

    def test_petal_dance_pays_recoil_every_turn(self) -> None:
        self.check_recoil("PETAL_DANCE")

    def test_wrap_pays_recoil_every_turn(self) -> None:
        self.check_recoil("WRAP")

    def test_bide_pays_recoil_on_release(self) -> None:
        self.check_recoil("BIDE", enemy_move="CONSTRICT")  # too weak for the release to end the battle

    def test_failure_text_tells_a_miss_an_immunity_and_no_damage_apart(self) -> None:
        h = self.h
        self.start(("GASTLY", "SPLASH", 50), ("SNORLAX", "SPLASH", 50))
        h.boot_fight2(seed=1)
        regs = h.pyboy.register_file
        bank, done = h.symbols.get("ExecutePlayerMoveDone")
        bare_ret = done + 6
        self.assertEqual(h.pyboy.memory[bank, bare_ret], 0xC9)
        shown: list[int] = []

        def text(_context) -> None:  # note the text and leave the routine
            shown.append(regs.HL)
            regs.PC = bare_ret

        h.register_hook("PrintMoveFailureText.gotTextToPrint", text)
        # side, move type, defender types, damage before the matchup, forced miss, text
        cases = [
            (0, "POISON", ("GHOST", "POISON"), 3, None, "NoScratchText"),
            (1, "POISON", ("GHOST", "POISON"), 3, None, "NoScratchText"),
            (0, "NORMAL", ("GHOST", "POISON"), 30, None, "DoesntAffectMonText"),
            (0, "POISON", ("NORMAL", "NORMAL"), 30, 1, "AttackMissedText"),
        ]
        for side, kind, defender, damage, missed, expected in cases:
            with self.subTest(side=side, kind=kind, defender=defender):
                attacker, target, move = (("wBattleMon", "wEnemyMon", "wPlayer"),
                                          ("wEnemyMon", "wBattleMon", "wEnemy"))[side]
                h.write8("hWhoseTurn", side)
                h.write8(move + "MoveType", TYPES[kind])
                h.write8(move + "MoveEffect", 0)
                for slot, name in enumerate(defender, 1):
                    h.write8(f"{attacker}Type{slot}", TYPES["WATER"])
                    h.write8(f"{target}Type{slot}", TYPES[name])
                h.write8("wDamage", 0)
                h.write8("wDamage", damage, offset=1)
                h.write8("wMoveMissed", 0)
                h.write8("wCriticalHitOrOHKO", 0)
                h.call_routine("AdjustDamageForMoveType", limit=4000)
                if missed is not None:
                    h.write8("wMoveMissed", missed)
                self.assertNotEqual(h.read8("wMoveMissed"), 0)
                h.write8("hWhoseTurn", side)
                shown.clear()
                h.call_routine("PrintMoveFailureText", limit=4000)
                self.assertEqual(shown, [h.symbols.get(expected)[1]])


if __name__ == "__main__":
    unittest.main()
