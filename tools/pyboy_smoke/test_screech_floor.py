"""A failed Screech must not silently lower Defense by one stage."""
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]


class ScreechFloorTest(unittest.TestCase):
    def test_repeated_screech_at_one_defense_preserves_stage(self):
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        self.addCleanup(h.close)
        h.inject_fight2_spec(
            [{"species": species["JOLTEON"], "level": 50, "moves": [moves["SCREECH"]]}],
            [{"species": species["CHANSEY"], "level": 5, "moves": [moves["SPLASH"]]}],
            trainer_class=trainers["COOLTRAINER_M"], ai_tier=0)
        h.boot_fight2(seed=1)
        failed = h.hook_flag("CantLowerAnymore_Pop")
        turns = []

        def menu(_):
            h.write8("wBattleAndStartSavedMenuItem", 0)
            turns.append((h.read8("wEnemyMonDefenseMod"), h.read8("wEnemyMonDefense", 1),
                          failed["count"], h.pyboy.register_file.SP))

        h.register_hook("DisplayBattleMenu", menu)
        h.hook_flag("MoveSelectionMenu", action=lambda: h.write8("wPlayerMoveListIndex", 0))
        for _ in range(2000):
            h.tap("a", 1)
            h.tick(8)
            if turns and turns[-1][2] >= 2:
                break
        self.assertFalse(h.hook_errors)
        self.assertTrue(turns and turns[-1][2] >= 2, turns)
        # Neutral is 7. Two successful drops reach -4, already Defense 1.
        self.assertIn((3, 1, 0), [turn[:3] for turn in turns])
        for stage, defense, failures, sp in turns:
            if failures:
                self.assertEqual((stage, defense, sp), (3, 1, turns[-1][3]), turns)
