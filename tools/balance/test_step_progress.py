"""Roster steps come from the circuit-local count, rounds from progress
(GetRunRoundStep, home/run_progress.asm). Progress saturates at 255, and
255 % ROUND_BATTLES is always the final gym trainer step."""

import unittest

import model
import parse


class StepProgressTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.game = parse.load_all()
        k = cls.game.knobs
        cls.rb, cls.span = k["ROUND_BATTLES"], k["LAST_ROUND_BATTLECOUNT"] + 1

    def _sim(self, depth: int, count: int, seed: int = 42) -> model.Simulator:
        sim = model.Simulator(self.game, model.Config(), seed)
        sim.depth, sim.count = depth, count
        return sim

    def test_generic_resident_uses_its_local_step_past_saturation(self):
        """Depth 4, local count 9, seed 42: progress 255, the generic resident at route step 1."""
        sim = self._sim(4, 9)
        prog = sim.p()
        self.assertEqual(prog, 255)
        residents = model.wild_area_trainers(self.game, sim.cfg, "cave", prog, sim.rng,
                                             model.step_of(self.game, sim.count))
        self.assertEqual(residents[0].step, 1)
        self.assertEqual(residents[0].kind, "wild_trainer")
        self.assertIn(residents[1].step, (self.game.constants["MONEY_MATCH_STEP"],
                                          self.game.knobs["FINAL_ROUTE_STEP"]))

    def test_roster_step_at_progress_254_255_and_beyond(self):
        """Below saturation local and progress steps agree; at and past 255 only the
        local one is right. Covers route (step 1-4) and gym (5-7) callers."""
        k = self.game.knobs
        for depth, count in ((3, 254 - 3 * self.span), (3, 255 - 3 * self.span), (4, 9), (5, 14), (6, 3)):
            sim = self._sim(depth, count)
            local = count % self.rb
            with self.subTest(depth=depth, count=count, progress=min(255, count + depth * self.span)):
                b = sim.roster()
                self.assertEqual(b.step, local)
                gym = local >= k["FIRST_GYM_STEP"]
                self.assertEqual(b.kind.startswith("gym"), gym)

    def test_identical_below_saturation(self):
        """At depth 0 the explicit local step changes nothing: same battle, same RNG."""
        for count in range(1, self.span):
            a, b = self._sim(0, count, 5), self._sim(0, count, 5)
            ra = a.roster()
            rb = model.roster_battle(self.game, b.cfg, b.p(), b.rng)
            self.assertEqual((ra.kind, ra.mons, ra.step), (rb.kind, rb.mons, rb.step))


if __name__ == "__main__":
    unittest.main()
