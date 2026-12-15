"""Red, Green and Koichi in the balance model (Phase 7 of the Red/Green plan)."""
import random
import unittest
from collections import Counter

import model
import parse

G = parse.load_all()
CFG = model.Config()


class PickTests(unittest.TestCase):
    def test_weights_are_3_3_1_2_2(self):
        n = 22000
        rng = random.Random(5)
        got = Counter(model.pick_miniboss(CFG, set(), False, rng) for _ in range(n))
        for who, w in model.MINIBOSS_WEIGHTS.items():
            self.assertAlmostEqual(got[who] / n, w / 11, delta=0.012, msg=who)

    def test_exclusions(self):
        rng = random.Random(1)
        for _ in range(300):
            who = model.pick_miniboss(model.Config(appearance="RED"), {"RIVAL"}, True, rng)
            self.assertNotIn(who, ("RED", "RIVAL", "KARATE"))

    def test_no_repeat_in_a_circuit_and_dojo_once(self):
        for seed in range(60):
            run = model.Simulator(G, CFG, seed).simulate()
            picks = [b for b in run.battles if b.kind == "miniboss"]
            self.assertLessEqual(len(picks), 3)


class TeamTests(unittest.TestCase):
    def test_red_pikachu_above_the_curve_and_prize_at_the_ace_level(self):
        cfg = model.Config(difficulty="normal")
        k = G.knobs
        for count in range(0, 72, 8):
            b = model.protagonist_battle(G, cfg, "RED", count, random.Random(count))
            idx = model.round_of(G, count)
            raw = k[f"MINIBOSS_R{idx + 1}_BASE"] + (k[f"MINIBOSS_R{idx + 1}_MONS"] - 1) * k[f"MINIBOSS_R{idx + 1}_STEP"]
            self.assertEqual(b.mons[-1][0], "PIKACHU")
            self.assertEqual(b.mons[-1][1], model.apply_difficulty(
                (raw * k["RED_PIKACHU_LEVEL_PCT"] + 50) // 100, "normal", 0))
            self.assertEqual(b.money_level, model.apply_difficulty(raw, "normal", 0))
            self.assertEqual(len({G.families[m] for m, _ in b.mons}), len(b.mons))

    def test_red_pool_bands(self):
        early = {s for s in (model.protagonist_battle(G, CFG, "RED", 0, random.Random(i)).mons[0][0] for i in range(300))}
        self.assertFalse(early & {"ARTICUNO", "ZAPDOS", "MOLTRES", "SNORLAX", "LAPRAS", "SCYTHER"})

    def test_green_champion_has_six_and_champion_prize(self):
        b = model.protagonist_battle(G, CFG, "GREEN", 72, random.Random(3), champion=True)
        self.assertEqual(len(b.mons), 6)
        self.assertEqual(b.kind, "champion")
        self.assertEqual(b.money_base, G.money["GREEN_CHAMPION"])

    def test_champion_draw(self):
        rng = random.Random(9)
        cfg = model.Config(champion="DRAW", appearance="GREEN")
        got = Counter(model.champion_for_run(cfg, rng) for _ in range(2000))
        self.assertEqual(set(got), {"RIVAL3", "RED"})
        self.assertAlmostEqual(got["RED"] / 2000, 0.5, delta=0.05)


if __name__ == "__main__":
    unittest.main()
