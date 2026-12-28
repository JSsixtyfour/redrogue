"""AIDangerSetupYields (2026-12-23): no slow setup when about to be KO'd.

At T2/T3, with the player believed to KO the enemy mon this turn and no Substitute up,
an encouraged move that only pays off on a later turn (attack, special and speed boosts,
speed drops, Conversion, Transform) goes back to neutral. Defense, evasion and drops that
can blunt this turn's hit keep their score, as do Dig and Fly. Attack boosts, Focus Energy and exposed charges yield to immediate hits.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]


class DangerSetupTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        cls.moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        cls.ai = parse_rgbds_constants(ROOT / "constants/ai_constants.asm")
        cls.battle = parse_rgbds_constants(ROOT / "constants/battle_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        cls.h.inject_fight2_spec(
            [{"species": species["SNORLAX"], "level": 50, "moves": [cls.moves["SPLASH"]]}],
            [{"species": species["TAUROS"], "level": 50, "moves": [cls.moves["TACKLE"]] * 4}],
            trainer_class=trainers["COOLTRAINER_M"], ai_tier=3)
        cls.h.boot_fight2(seed=1)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()

    def scores(self, moves, scores, *, tier=2, danger=True, substitute=False, pp=(10,) * 4, hits=(), disabled=0):
        h = self.h
        h.park_before_hijack()
        for slot, name in enumerate(moves):
            h.write8("wEnemyMonMoves", self.moves[name], offset=slot)
            h.write8("wEnemyMonPP", pp[slot], offset=slot)
            h.write8("wBuffer", scores[slot], offset=slot)
            h.write8("wAIEnemyEstimateCache", 0x80, offset=2 * slot)
            h.write8("wAIEnemyEstimateCache", int(slot in hits), offset=2 * slot + 1)
        h.write8("wEnemyDisabledMove", disabled << 4)
        h.write8("wAITier", tier + 1)
        h.write8("wEnemyBattleStatus2", 1 << self.battle["HAS_SUBSTITUTE_UP"] if substitute else 0)
        h.write8("wAIPlayerKOCache", self.ai["AI_KO_CACHE_YES" if danger else "AI_KO_CACHE_NO"])
        h.call_routine("AIDangerSetupYields", fresh_decision=False)
        return list(h.read_bytes("wBuffer", 4))

    SLOW = ("SWORDS_DANCE", "AGILITY", "AMNESIA", "TRANSFORM")

    def test_slow_setup_goes_back_to_neutral_in_danger(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                self.assertEqual(self.scores(self.SLOW, (18, 17, 16, 19), tier=tier), [20] * 4)
        self.assertEqual(self.scores(("GROWTH", "STRING_SHOT", "CONVERSION", "MEDITATE"),
                                     (18, 17, 16, 19)), [20] * 4)

    def test_scyther_keeps_leer_but_focus_loses_the_tie(self):
        for tier in (2, 3):
            board = ("LEER", "WING_ATTACK", "CUT", "FOCUS_ENERGY")
            self.assertEqual(self.scores(board, (20, 20, 21, 20), hits=(1, 2), tier=tier),
                             [20, 20, 21, 21])
            self.assertEqual(self.scores(board, (20, 20, 21, 30), hits=(1, 2), tier=tier),
                             [20, 20, 21, 30])

    def test_attack_boosts_and_exposed_charges_yield(self):
        for moves in (("SWORDS_DANCE", "SHARPEN", "MEDITATE"),
                      ("SOLARBEAM", "RAZOR_WIND", "SKULL_BASH"),
                      ("SKY_ATTACK", "FOCUS_ENERGY", "SWORDS_DANCE")):
            self.assertEqual(self.scores((*moves, "TACKLE"), (17, 20, 21, 22), hits=(3,)),
                             [23, 23, 23, 22])

    def test_preserve_evasive_charges_and_debuffs(self):
        for move in ("DIG", "FLY", "SCREECH", "LEER"):
            self.assertEqual(self.scores((move, "TACKLE", "GROWTH", "AMNESIA"),
                                         (16, 22, 18, 19), hits=(1,)), [16, 22, 20, 20])

    def test_no_immediate_hit_no_extra_penalty(self):
        board = ("FOCUS_ENERGY", "DIG", "SOLARBEAM", "TACKLE")
        for options in (dict(hits=(1, 2)), dict(hits=(3,), disabled=4),
                        dict(hits=(3,), pp=(10, 10, 10, 0))):
            self.assertEqual(self.scores(board, (17, 18, 19, 20), **options), [17, 18, 19, 20])

    def test_no_danger_no_change(self) -> None:
        self.assertEqual(self.scores(self.SLOW, (18, 17, 16, 19), danger=False), [18, 17, 16, 19])

    def test_other_moves_keep_their_score(self) -> None:
        board = ("BARRIER", "GROWL", "DOUBLE_TEAM", "BODY_SLAM")
        self.assertEqual(self.scores(board, (18, 17, 16, 15)), [18, 17, 16, 15])

    def test_a_worse_than_neutral_score_is_not_improved(self) -> None:
        self.assertEqual(self.scores(self.SLOW, (20, 22, 30, 80)), [20, 22, 30, 80])

    def test_a_substitute_makes_setup_safe(self) -> None:
        self.assertEqual(self.scores(self.SLOW, (18, 17, 16, 19), substitute=True), [18, 17, 16, 19])

    def test_t0_and_t1_are_untouched(self) -> None:
        for tier in (0, 1):
            with self.subTest(tier=tier):
                self.assertEqual(self.scores(self.SLOW, (18, 17, 16, 19), tier=tier), [18, 17, 16, 19])

    def test_a_slot_without_pp_is_skipped(self) -> None:
        self.assertEqual(self.scores(self.SLOW, (18, 17, 16, 19), pp=(10, 0, 10, 10)), [20, 17, 20, 20])


if __name__ == "__main__":
    unittest.main()
