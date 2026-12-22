"""The offline wild encounter cap follows the source budget curve."""

import unittest
from unittest.mock import Mock, patch

import model
import parse


class WildBudgetModelTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.game = parse.load_all()

    def test_round_start_curve_and_all_counts_limit_encounters(self):
        knobs = self.game.knobs
        self.assertEqual((knobs["WILD_BUDGET_BASE"], knobs["WILD_BUDGET_MAX"],
                          knobs["WILD_BUDGET_DIVISOR"]), (10, 21, 4))
        cfg = model.Config(wild_steps=255, wild_path="beeline")
        sim = model.Simulator(self.game, cfg, 1)
        sim.fight = Mock()
        # Make every encounter roll succeed so sampling variance cannot hide
        # a missing or wrong cap. Boss fights are counted separately.
        sim.rng.randrange = Mock(return_value=0)
        observed = {}
        with patch.object(model, "wild_battle", return_value="wild") as wild, \
                patch.object(model, "wild_boss_battle", return_value="boss") as boss, \
                patch.object(model, "wild_area_trainers", return_value=[]):
            # The residents are not part of the cap (model.wild_area_trainers).
            for area in parse.WILD_AREA_TYPES:
                for count in range(256):
                    with self.subTest(area=area, battle_count=count):
                        sim.count = count
                        sim.fight.reset_mock()
                        wild.reset_mock()
                        boss.reset_mock()
                        sim.wild_area(False, area)
                        expected = min(21, 10 + count // 4)
                        self.assertEqual(wild.call_count, expected)
                        self.assertEqual(boss.call_count, 1)
                        self.assertEqual(sim.fight.call_count, expected + 1)
                        observed[count] = wild.call_count
        self.assertEqual([observed[r * knobs["ROUND_BATTLES"]] for r in range(8)],
                         [10, 12, 14, 16, 18, 20, 21, 21])

    def _visit(self, area: str, count: int, stage_event: bool, fight: float):
        """One visit with every encounter roll succeeding, the real resident list
        (wild_area_trainers) and stub teams. Returns (wild fights, trainer fights)."""
        cfg = model.Config(wild_steps=255, wild_path="beeline", wild_trainers=fight,
                           fight_stage_event=fight)
        sim = model.Simulator(self.game, cfg, 1)
        sim.count = count
        fought = []
        sim.fight = fought.append
        real_randrange = sim.rng.randrange
        # Encounter rolls are randrange(256): force them under the rate. Other
        # draws (the cave/facility resident pick) stay real.
        sim.rng.randrange = lambda n, *a: 0 if n == 256 and not a else real_randrange(n, *a)
        team = model.Battle("route", count, [("RATTATA", 5)], True)
        with patch.object(model, "roster_battle", return_value=team), \
                patch.object(model, "stage_event_battle", return_value=model.Battle("stage_event", count,
                                                                                    [("RATTATA", 5)], True)):
            sim.wild_area(stage_event, area)
        wild = sum(1 for bt in fought if bt.kind == "wild")
        return wild, sum(1 for bt in fought if bt.trainer)

    def test_every_present_trainer_costs_its_round_band_fought_or_not(self):
        """SetWildAreaBudget: cap - (route team >> 1) x (2 residents + armed event).
        The 1/2/3 cost bands at 1, 2 and 7 badges; skipped fights still cost.
        Matches the ROM's own pinned case: 7 badges, cap 21, three trainers leave 12."""
        k = self.game.knobs
        rb = k["ROUND_BATTLES"]
        for count, band in ((rb + 1, 1), (2 * rb + 1, 2), (7 * rb + 1, 3)):
            cap = min(k["WILD_BUDGET_MAX"], k["WILD_BUDGET_BASE"] + count // k["WILD_BUDGET_DIVISOR"])
            for area in parse.WILD_AREA_TYPES:
                for stage_event in (False, True):
                    for fight in (1.0, 0.0):
                        with self.subTest(count=count, area=area, event=stage_event, fight=fight):
                            present = 2 + stage_event
                            wild, trainers = self._visit(area, count, stage_event, fight)
                            self.assertEqual(wild, cap - band * present)
                            self.assertEqual(trainers, present if fight else 0)
        self.assertEqual(self._visit("facility", 7 * rb + 1, True, 0.0)[0], 12)
        self.assertEqual(self._visit("facility", 7 * rb + 1, False, 0.0)[0], 15)


if __name__ == "__main__":
    unittest.main()
