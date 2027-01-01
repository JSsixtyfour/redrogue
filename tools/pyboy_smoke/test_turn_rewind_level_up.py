"""TURN REWIND is refused, at no charge, once the mon has leveled up since the snapshot.

The snapshot holds the old level's PP and stats, so a rewind against the next enemy left each move the
level up had taught with 0 PP, in the party too, and put the old battle stats back (2027-01-01).

A real FIGHT 2 knockout, with TURN REWIND picked from the real ITEM list against the next enemy.
"""
from __future__ import annotations

import unittest

import test_transform_move_reorder as reorder  # as modules: an imported TestCase would run here too
import test_turn_rewind_move_reorder as rewind

STATE = (("wBattleMonPP", 4), ("wPartyMon1PP", 4), ("wBattleMonAttack", 8), ("wBattleMonHP", 2))


class TurnRewindLevelUpTest(unittest.TestCase):
    setUp = reorder.TransformMoveReorderTest.setUp
    own_turn_rewind = rewind.TurnRewindMoveReorderTest.own_turn_rewind

    def rewind_after_a_knockout(self, victim_level: int) -> tuple[int, int, list, list]:
        """(levels gained, charges left, state before the rewind, state after it)."""
        h = self.h
        h.inject_fight2_spec(
            [{"species": self.species["CHARMANDER"], "level": 14, "moves": [self.moves["SLASH"]]}],
            [{"species": self.species["CHANSEY"], "level": victim_level, "moves": [self.moves["SPLASH"]]},
             {"species": self.species["SNORLAX"], "level": 20, "moves": [self.moves["SPLASH"]]}],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=0)
        menu = h.hook_flag("SelectMenuItem")
        h.boot_fight2(seed=3)
        self.own_turn_rewind()
        h.write8("wTurnRewindUsages", 2)
        h.write8("wEnemyMonHP", 0)
        h.write8("wEnemyMonHP", 1, offset=1)
        for _ in range(500):
            seen = menu["count"]
            h.tap("a", 2)
            h.tick(14)
            if menu["count"] > seen and h.read8("wEnemyMonPartyPos") == 1:
                break
        else:
            self.fail("the second enemy never came out")
        h.tick(20)
        before = [h.read_bytes(label, size) for label, size in STATE]
        restore = h.hook_flag("TurnRewindRestore")
        for button, wait in (("b", 30), ("down", 20), ("a", 60), ("a", 60)):  # back, ITEM, TURN REWIND
            h.tap(button, 2)
            h.tick(wait)
        self.assertEqual(restore["count"], 1, "the item list never used TURN REWIND")
        return (h.read8("wPartyMon1Level") - 14, h.read8("wTurnRewindUsages"), before,
                [h.read_bytes(label, size) for label, size in STATE])

    def test_refused_after_a_level_up(self) -> None:
        gained, charges, before, after = self.rewind_after_a_knockout(60)
        self.assertGreater(gained, 0)
        self.assertTrue(self.h.read8("wPartyMon1Moves", 1), "the level up should have taught a move")
        self.assertEqual(charges, 2, "a refusal must be free")
        self.assertEqual(after, before)

    def test_still_works_after_a_knockout_without_one(self) -> None:
        gained, charges, before, after = self.rewind_after_a_knockout(2)
        self.assertEqual(gained, 0)
        self.assertEqual(charges, 1)
        self.assertEqual(after[0][0], before[0][0] + 1, "Slash's PP comes back")


if __name__ == "__main__":
    unittest.main()
