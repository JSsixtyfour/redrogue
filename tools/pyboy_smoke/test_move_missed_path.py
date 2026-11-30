"""Mist blocks Growl through MoveMissed, prints failure, and returns to battle input."""
from pathlib import Path
import unittest
from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]

class MoveMissedPathTest(unittest.TestCase):
    def test_mist_blocks_growl_and_battle_continues(self):
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            def mon(name, move):
                return {"species": species[name], "level": 50, "moves": [moves[move]]}
            h.inject_fight2_spec([mon("JOLTEON", "GROWL")], [mon("SNORLAX", "SPLASH")],
                                trainer_class=trainers["COOLTRAINER_M"], ai_tier=0)
            h.boot_fight2(seed=1)
            h.write8("wEnemyBattleStatus2", h.read8("wEnemyBattleStatus2") | 2)
            before = h.read8("wEnemyMonStatMods")
            missed = h.hook_flag("MoveMissed")
            text = h.hook_flag("PrintButItFailedText_")
            returned = {"value": False}
            def menu(_):
                h.write8("wBattleAndStartSavedMenuItem", 0)
                if missed["count"] and text["count"]:
                    returned["value"] = True
            h.register_hook("DisplayBattleMenu", menu)
            h.hook_flag("MoveSelectionMenu", action=lambda: h.write8("wPlayerMoveListIndex", 0))
            for _ in range(1000):
                h.tap("a", 1)
                h.tick(8)
                if returned["value"]:
                    break
            self.assertGreater(missed["count"], 0)
            self.assertGreater(text["count"], 0)
            self.assertTrue(returned["value"], h.diagnostic_state())
            self.assertEqual(h.read8("wEnemyMonStatMods"), before)
            self.assertFalse(h.hook_errors)
        finally:
            h.close()
