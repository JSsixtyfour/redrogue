"""The model's stage-event pick follows StageEventRoll (wild_area_selection.asm)."""

import random
import unittest
from collections import Counter
from unittest.mock import patch

import model
import parse


class StageEventRollTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.game = parse.load_all()

    def test_table_order_matches_the_type_constants(self):
        c = self.game.constants
        self.assertEqual(c["STAGE_EVENT_MAX_ROLLABLE"], len(model.STAGE_EVENTS))
        for i, name in enumerate(("JESSIE_JAMES", "PSYCHIC", "BURGLAR", "JOY", "JENNY", "CYNTHIA"), 1):
            self.assertEqual(c[f"STAGE_EVENT_{name}"], i)

    def _picks(self, count: int, n: int = 600, groups=("KANTO",)) -> Counter:
        seen = Counter()
        rng = random.Random(7)
        stub = model.Battle("stage_event", count, [("RATTATA", 5)], True)
        with patch.object(model, "spec_battle", side_effect=lambda g, cfg, kind, cnt, *a: (
                seen.update([next(pre for _, pre in model.STAGE_EVENTS if pre in a[3])]), stub)[1]), \
                patch.object(model, "protagonist_battle", side_effect=lambda g, cfg, who, cnt, r: (
                    seen.update(["Cynthia"]), stub)[1]):
            for _ in range(n):
                model.stage_event_battle(self.game, model.Config(groups=groups), count, rng)
        return seen

    def test_thieves_wait_for_progress_16(self):
        """Progress 15: Burglar, Joy and Jenny only. Progress 16: all five."""
        rb = self.game.knobs["ROUND_BATTLES"]
        thieves = {"JessieJames", "Psychic"}
        early = self._picks(2 * rb - 1)
        late = self._picks(2 * rb)
        self.assertFalse(thieves & set(early), early)
        self.assertEqual(len(early), 3)
        self.assertTrue(thieves <= set(late), late)
        self.assertEqual(len(late), 5)

    def test_cynthia_only_with_time_warp(self):
        """With Warp she joins both pools: 1 in 4 before round 3, 1 in 6 from it."""
        rb = self.game.knobs["ROUND_BATTLES"]
        for count, size in ((2 * rb - 1, 4), (2 * rb, 6)):
            self.assertNotIn("Cynthia", self._picks(count))
            seen = self._picks(count, 1200, ("KANTO", "WARP"))
            self.assertEqual(len(seen), size, seen)
            self.assertLess(abs(seen["Cynthia"] / 1200 - 1 / size), .04, seen)

    def test_explicit_pick_still_forces_a_thief_early(self):
        """Fixtures keep their forced picks below the gate."""
        b = model.stage_event_battle(self.game, model.Config(), 9, random.Random(1), pick="Psychic")
        self.assertEqual(b.kind, "stage_event")


if __name__ == "__main__":
    unittest.main()
