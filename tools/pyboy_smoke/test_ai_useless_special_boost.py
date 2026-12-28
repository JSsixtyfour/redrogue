"""AISpecialBoostUseless, AIAttackBoostUseless (B40, 2026-12-28): no push for a boost that does nothing.

Snorlax with only physical attacks used Amnesia in front of a physical attacker. The setup
gate (AISetupWithheld, ai_setup_gate.asm) now withholds Growth and Amnesia when the user has
no special attack with PP left and none is believed on the player's active mon. Swords
Dance, Sharpen and Meditate need a physical attack with PP left; the player does not matter.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
PHYSICAL = ("ROCK_SLIDE", "BODY_SLAM", "EARTHQUAKE", "SPLASH")


class UselessSpecialBoostTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        cls.species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        cls.moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        cls.battle = parse_rgbds_constants(ROOT / "constants/battle_constants.asm")
        cls.ai = parse_rgbds_constants(ROOT / "constants/ai_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        cls.h.inject_fight2_spec(
            [{"species": cls.species["AERODACTYL"], "level": 50, "moves": [cls.moves[m] for m in PHYSICAL]}],
            [{"species": cls.species["SNORLAX"], "level": 50, "moves": [cls.moves["AMNESIA"]] * 4}],
            trainer_class=trainers["COOLTRAINER_M"], ai_tier=3)
        cls.h.boot_fight2(seed=1)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()

    def board(self, ours, theirs, pp) -> None:
        h = self.h
        h.park_before_hijack()
        for slot in range(4):
            h.write8("wEnemyMonMoves", self.moves[ours[slot]] if slot < len(ours) else 0, offset=slot)
            h.write8("wEnemyMonPP", pp[slot], offset=slot)
            h.write8("wBattleMonMoves", self.moves[theirs[slot]], offset=slot)
        h.reveal_player_moves(0, [0, 1, 2, 3])

    def withheld(self, ours, theirs=PHYSICAL, *, pp=(10,) * 4) -> bool:
        self.board(ours, theirs, pp)
        return self.h.call_routine("AISpecialBoostUseless", capture=lambda h: bool(h.pyboy.register_file.F & 0x10))

    def score_after_gate(self, ours, *, theirs=PHYSICAL, substitute=False) -> int:
        """Slot 0's score after AISetupGate: AI_SETUP's push is taken back (+2) if the move is withheld."""
        self.board(ours, theirs, (10,) * 4)
        h = self.h
        h.write8("wBuffer", 18)
        h.write8("wBuffer", 1, offset=self.ai["AI_BUF_SETUPMASK"])
        h.write8("wBuffer", 0xFF, offset=self.ai["AI_BUF_BESTSLOT"])
        h.write8("wAIReliableKOFound", 0)
        h.write8("wEnemyMonHP", 3)  # far from fainting, so the lost turn never hurts
        h.write8("wEnemyBattleStatus2", 1 << self.battle["HAS_SUBSTITUTE_UP"] if substitute else 0)
        return h.call_routine("AISetupGate", capture=lambda h: h.read8("wBuffer"))

    def test_withheld_when_neither_side_uses_special(self) -> None:
        self.assertTrue(self.withheld(("AMNESIA", "BODY_SLAM", "REST")))

    def test_gate_takes_the_push_back(self) -> None:
        for move in ("AMNESIA", "GROWTH"):
            for substitute in (False, True):
                with self.subTest(move=move, substitute=substitute):
                    self.assertEqual(self.score_after_gate((move, "BODY_SLAM", "REST"), substitute=substitute), 20)
                    self.assertEqual(self.score_after_gate((move, "SURF", "REST"), substitute=substitute), 18)

    def test_attack_boost_needs_a_physical_attack(self) -> None:
        for move in ("SWORDS_DANCE", "SHARPEN", "MEDITATE"):
            for theirs in (PHYSICAL, ("THUNDERBOLT",) * 4):
                with self.subTest(move=move, theirs=theirs[0]):
                    self.assertEqual(self.score_after_gate((move, "PSYBEAM", "RECOVER", "SONICBOOM"), theirs=theirs), 20)
                    self.assertEqual(self.score_after_gate((move, "PSYBEAM", "BODY_SLAM"), theirs=theirs), 18)

    def test_a_physical_attack_without_pp_does_not_count(self) -> None:
        for pp, useless in ((10, False), (0, True)):
            self.board(("SHARPEN", "BODY_SLAM", "PSYBEAM"), PHYSICAL, (10, pp, 10, 10))
            self.assertEqual(self.h.call_routine("AIAttackBoostUseless", capture=lambda h: bool(h.pyboy.register_file.F & 0x10)), useless)

    def test_gate_leaves_other_boosts_alone(self) -> None:
        for move in ("SWORDS_DANCE", "AGILITY", "BARRIER"):
            with self.subTest(move=move):
                self.assertEqual(self.score_after_gate((move, "BODY_SLAM", "REST")), 18)

    def test_fixed_damage_does_not_use_special(self) -> None:
        self.assertTrue(self.withheld(("AMNESIA", "PSYWAVE", "DRAGON_RAGE", "BODY_SLAM")))

    def test_allowed_with_a_special_attack(self) -> None:
        for slot in range(4):
            ours = ["AMNESIA", "BODY_SLAM", "REST", "HEADBUTT"]
            ours[slot] = "SURF"
            with self.subTest(slot=slot):
                self.assertFalse(self.withheld(ours))

    def test_a_special_attack_without_pp_does_not_count(self) -> None:
        self.assertTrue(self.withheld(("AMNESIA", "SURF", "BODY_SLAM"), pp=(10, 0, 10, 10)))

    def test_allowed_against_a_special_attacker(self) -> None:
        for slot in range(4):
            theirs = list(PHYSICAL)
            theirs[slot] = "THUNDERBOLT"
            with self.subTest(slot=slot):
                self.assertFalse(self.withheld(("AMNESIA", "BODY_SLAM", "REST"), theirs))


if __name__ == "__main__":
    unittest.main()
