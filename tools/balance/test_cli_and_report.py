"""Literal --wild-steps, target validation and recording, and the economy history row."""

import argparse
import contextlib
import io
import random
import sys
import tempfile
import unittest
from dataclasses import replace
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

import curve
import curve_solver
import model
import parse
import report


class WildStepsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.game = parse.load_all()

    def encounters(self, game, **kw):
        """Wild fights per visit with every encounter roll succeeding and no cap in the way."""
        cfg = model.Config(wild_path="beeline", budget_per_trainer=0, **kw)
        sim = model.Simulator(game, cfg, 1)
        sim.count = 7 * game.knobs["ROUND_BATTLES"] + 1     # cap 19
        fought = []
        sim.fight = fought.append
        real = sim.rng.randrange
        sim.rng.randrange = lambda n, *a: 0 if n == 256 and not a else real(n, *a)
        with patch.object(model, "wild_area_trainers", return_value=[]):
            for area in parse.WILD_AREA_TYPES:
                sim.wild_area(False, area)
        n = sum(1 for bt in fought if bt.kind == "wild")
        self.assertEqual(n % len(parse.WILD_AREA_TYPES), 0)
        return n // len(parse.WILD_AREA_TYPES)

    def test_explicit_steps_are_literal(self):
        # A deep floor on every visit: it must add nothing, and neither may explore.
        with patch.object(model, "deep_odds", return_value=256):
            self.assertEqual(self.encounters(self.game, wild_steps=10), 10)
            self.assertEqual(self.encounters(self.game, wild_steps=10, explore=3.0), 10)

    def test_measured_paths_keep_explore_and_deep_walking(self):
        g = replace(self.game, wild_paths={t: {"beeline": [4], "full": [4]} for t in parse.WILD_AREA_TYPES})
        self.assertEqual(self.encounters(g, deep_floors=False), 6)              # 4 x 1.5
        flat = dict.fromkeys(parse.WILD_AREA_TYPES, 0.5)
        with patch.object(model, "deep_odds", return_value=256):
            self.assertEqual(self.encounters(g, deep_steps=flat), 9)            # (4 + 2) x 1.5


class TargetArgsTest(unittest.TestCase):
    def solver(self, *argv):
        """(exit code, stderr) of a curve_solver run."""
        err = io.StringIO()
        with patch.object(sys, "argv", ["curve_solver.py", *argv]), \
                contextlib.redirect_stderr(err), contextlib.redirect_stdout(io.StringIO()):
            try:
                return curve_solver.main(), err.getvalue()
            except SystemExit as e:
                return e.code, err.getvalue()

    def test_parse_target(self):
        self.assertEqual(curve_solver.parse_target("1,Leader=+2.3"), (1, "Leader", 2.3))
        self.assertEqual(curve_solver.parse_target("9,E4=2"), (9, "E4", 2.0))
        for bad in ("1,Leadr=1", "9,Leader=1", "1,E4=1", "0,Leader=1", "10,Leader=1",
                    "x,Leader=1", "1,Leader=x", "1,Leader=nan", "1,Leader", "Leader=1"):
            with self.subTest(bad=bad), self.assertRaises(argparse.ArgumentTypeError):
                curve_solver.parse_target(bad)

    def test_misspelled_column_fails_clearly(self):
        code, err = self.solver("--from-round", "0", "--target", "1,Leadr=+2")
        self.assertEqual(code, 2)
        self.assertIn("no column 'Leadr'", err)

    def test_unmeasured_cell_is_rejected(self):
        # Round 1 never has a wild boss: the override would be silently ignored.
        code, err = self.solver("--from-round", "0", "--runs", "30", "--target", "1,Wild boss=+2")
        self.assertEqual(code, 2)
        self.assertIn("no such fight is measured", err)

    def test_solve_requires_samples_for_overridden_round(self):
        code, err = self.solver("--solve-runs", "1", "--target", "2,Route boss=+1")
        self.assertEqual(code, 2)
        self.assertIn("increase --solve-runs", err)

    def test_override_uses_final_sample(self):
        args = ("--from-round", "0", "--target", "2,Route boss=+1")
        # The first seeded run misses the PokéManiac, the larger sample includes it.
        code, err = self.solver(*args, "--solve-runs", "1", "--runs", "100")
        self.assertEqual(code, 0, err)
        code, err = self.solver(*args, "--solve-runs", "100", "--runs", "1")
        self.assertEqual(code, 2)
        self.assertIn("no such fight is measured", err)

    def test_write_targets_rejects_curve_changes(self):
        for extra in (["--adjust", "leader@6:+1"], ["--from-round", "1"], ["--target", "1,Leader=1"],
                      ["--ease", "1,1"], ["--curve", "G"]):
            with self.subTest(extra=extra):
                with patch.object(curve, "write_targets") as write:
                    code, err = self.solver("--write-targets", *extra)
                self.assertEqual(code, 2, err)
                write.assert_not_called()

    def test_temporary_target_file_records_the_configuration_used(self):
        before = (curve.TARGETS_CSV.read_bytes(), curve.RARITY_CSV.read_bytes())
        with tempfile.TemporaryDirectory() as d:
            path = Path(d) / "t.csv"
            code, err = self.solver("--write-targets", "--targets", str(path), "--runs", "20",
                                    "--starter-level", "9", "--skip", "4", "--explore", "1.0")
            self.assertEqual(code, 0, err)
            header = path.read_text(encoding="utf-8").splitlines()[0]
            for want in ("starter L9", "rival L9", "skipped routes [4]", "explore 1;", "20 runs"):
                self.assertIn(want, header)
            self.assertTrue((Path(d) / "t_rarity.csv").exists())
            self.assertTrue(curve.load_targets(path))
        self.assertEqual((curve.TARGETS_CSV.read_bytes(), curve.RARITY_CSV.read_bytes()), before)


class HistoryRowTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.game = parse.load_all()

    def test_money_columns_add_up_to_spendable(self):
        g = self.game
        with tempfile.TemporaryDirectory() as d:
            args = SimpleNamespace(runs=60, seed=1)
            report.section_money(g, args, Path(d))
        row = report.history_row(g, args)
        columns = [c for c in row if c.startswith("from_")]
        self.assertEqual(sorted(columns), sorted(report.HISTORY_SOURCES.values()))
        # Each cell is rounded separately.
        self.assertAlmostEqual(sum(row[c] for c in columns), row["spendable_per_run"], delta=len(columns))
        self.assertGreater(row["from_wild_area_trainers"], 0)
        self.assertGreater(row["from_oak_rival"], 0)
        self.assertEqual(row["from_starting_money"], model.bcd(g.knobs["START_MONEY"]))
        self.assertLess(row["money_match_min"], row["money_match_ordinary"])
        self.assertLess(row["money_match_ordinary"], row["money_match_max"])
        self.assertLess(row["money_match_ordinary"], row["from_wild_area_trainers"])

    def test_only_the_gamblers_carry_a_bet(self):
        g, c = self.game, self.game.constants
        for wtype, roll, want in (("forest", None, True), ("cemetery", None, False), ("facility", None, False),
                                  ("cave", 0, True), ("cave", c["CAVESUB_GAMBLER_ODDS"] - 1, True),
                                  ("cave", c["CAVESUB_GAMBLER_ODDS"], False), ("cave", 255, False)):
            with self.subTest(wtype=wtype, roll=roll):
                rng = random.Random(1)
                if roll is not None:
                    real = rng.randrange
                    rng.randrange = lambda n, *a: roll if n == 256 and not a else real(n, *a)
                team = model.Battle("route", 9, [("RATTATA", 5)], True)
                with patch.object(model, "roster_battle", return_value=team):
                    generic, resident = model.wild_area_trainers(g, model.Config(), wtype, 9, rng, 1)
                self.assertEqual((generic.bet, resident.bet), (False, want))


if __name__ == "__main__":
    unittest.main()
