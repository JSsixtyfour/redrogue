"""Red, Green and Koichi in the balance model (Phase 7 of the Red/Green plan)."""
import random
import unittest
from collections import Counter
from unittest import mock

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



class CircuitTests(unittest.TestCase):
    """Who Simulator.circuit really fights on its scheduled routes. Victory Road's Rival and
    the Champion have their own battle kinds and are not in the trace."""

    def circuits(self, cfg, seed):
        run = model.Simulator(G, cfg, seed).simulate()
        fought = [b for b in run.battles if b.kind == "miniboss"]
        self.assertEqual(len(fought), len(run.minibosses))
        self.assertEqual(run.stages.count("miniboss"), len(run.minibosses))
        return [[who for depth, who in run.minibosses if depth == d] for d in range(cfg.endless_depth + 1)]

    def test_two_different_bosses_every_circuit(self):
        seen = set()
        for looks in (None, "RED", "GREEN"):
            for take in (1.0, 0.5, 0.0):  # 0 declines every boss that can be declined
                cfg = model.Config(appearance=looks, take_miniboss=take, endless_depth=2)
                for seed in range(12):
                    for picks in self.circuits(cfg, seed):
                        self.assertEqual((len(picks), len(set(picks))), (2, 2), (looks, take, seed, picks))
                        self.assertNotIn(looks, picks)
                        seen.update(picks)
        self.assertEqual(seen, set(model.MINIBOSS_WEIGHTS))

    def test_koichi_comes_back_in_the_next_circuit_but_not_in_the_same_one(self):
        with mock.patch.dict(model.MINIBOSS_WEIGHTS, KARATE=10 ** 9):
            for seed in range(6):
                for picks in self.circuits(model.Config(endless_depth=2), seed):
                    self.assertEqual(picks[0], "KARATE")
                    self.assertEqual(picks.count("KARATE"), 1)


class TeamTests(unittest.TestCase):
    def test_red_pikachu_above_the_curve_and_prize_at_the_ace_level(self):
        cfg = model.Config(difficulty="normal")
        k = G.knobs
        for count in range(0, 72, 8):
            b = model.protagonist_battle(G, cfg, "RED", count, random.Random(count))
            idx = model.round_of(G, count)
            raw = k[f"MINIBOSS_R{idx + 1}_BASE"] + (k[f"MINIBOSS_R{idx + 1}_MONS"] - 1) * k[f"MINIBOSS_R{idx + 1}_STEP"]
            self.assertEqual(b.mons[-1][0], "PIKACHU")
            pikachu = k["RED_PIKACHU_R3_LEVEL"] if idx == 2 else (raw * k["RED_PIKACHU_LEVEL_PCT"] + 50) // 100
            self.assertEqual(b.mons[-1][1], model.apply_difficulty(pikachu, "normal", 0))
            self.assertEqual(b.money_level, model.apply_difficulty(raw, "normal", 0))
            self.assertEqual(len({G.families[m] for m, _ in b.mons}), len(b.mons))

    def test_red_pool_bands(self):
        early = {s for s in (model.protagonist_battle(G, CFG, "RED", 0, random.Random(i)).mons[0][0] for i in range(300))}
        self.assertFalse(early & {"ARTICUNO", "ZAPDOS", "MOLTRES", "SNORLAX", "LAPRAS", "SCYTHER"})

    def test_green_opens_low_in_rounds_two_and_three_only(self):
        hard = model.Config(difficulty="hard")
        for count, want in ((12, [10, 14, 15]), (20, [17, 21, 22, 23]), (28, [24, 25, 26, 27])):
            b = model.protagonist_battle(G, hard, "GREEN", count, random.Random(1))
            self.assertEqual([level for _, level in b.mons], want)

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
