"""Stage reward luck and offer odds (model.reward_luck / reward_class_odds /
trade_offer_odds, reward_odds.room_odds). The ROM agreement for the luck sum is
tools/pyboy_smoke/test_rarity_spread_class.py (test_stage_reward_luck_matches_model);
RollSpreadClass itself is checked roll by roll there too."""
import unittest

import model
import parse
import reward_odds

G = parse.load_all()


class LuckTest(unittest.TestCase):
    def test_sources_add_up(self):
        self.assertEqual(model.reward_luck(G), 0)
        self.assertEqual(model.reward_luck(G, prize=True), 51)
        self.assertEqual(model.reward_luck(G, fan_club=True), 51)
        self.assertEqual(model.reward_luck(G, miniboss=True), G.constants["MINIBOSS_POKEMON_RARITY_BONUS"])
        self.assertEqual([model.reward_luck(G, rare_scope=t) for t in (1, 2, 3)], list(model.RARE_SCOPE_BONUS))
        # Every source at once is 51+51+51+95 = 248: under the 255 clamp (ROM-measured).
        self.assertEqual(model.reward_luck(G, True, True, True, 3), 248)
        self.assertEqual(model.reward_luck(G, reduced=True), -G.constants["CHALLENGE_REDUCED_RARITY_PENALTY"])
        self.assertEqual(model.reward_luck(G, prize=True, reduced=True), 0)


class OddsTest(unittest.TestCase):
    def test_no_luck_is_the_base_ladder(self):
        self.assertEqual(model.reward_class_odds(0), [128 / 256, 102 / 256, 26 / 256, 0.0])

    def test_round_ramp_keeps_the_run_average(self):
        """reward_class_width_rows (2026-12-22): stingier early, richer late, with the
        fixed table's odds on average over rounds 0-7 (one Reward Room each)."""
        rows = model.REWARD_ROWS
        self.assertEqual(len(rows), 9)
        mean = [sum(model.reward_class_odds(0, row=r)[i] for r in range(8)) / 8 for i in range(3)]
        for got, want in zip(mean, model.reward_class_odds(0)[:3]):
            self.assertAlmostEqual(got, want)
        ultra = [model.reward_class_odds(0, row=r)[2] for r in range(9)]
        self.assertEqual(ultra, sorted(ultra))
        self.assertLess(ultra[0], 26 / 256)
        self.assertGreater(ultra[7], 26 / 256)

    def test_one_plus_51_opens_masterball_about_7_percent(self):
        odds = model.reward_class_odds(51)
        self.assertAlmostEqual(sum(odds), 1.0)
        self.assertAlmostEqual(odds[3], 18 / 256)

    def test_penalty_never_reaches_ultra_when_fully_owed(self):
        odds = model.reward_class_odds(-51)
        self.assertEqual(odds[2:], [0.0, 0.0])

    def test_trade_needs_three_and_offers_one_class_up(self):
        self.assertEqual(model.trade_offer_odds([1, 1]), (0.0, [0.0] * 4))
        p, offer = model.trade_offer_odds([1, 1, 1])
        self.assertAlmostEqual(offer[1], 1.0)                       # class 1 -> offered class 2
        self.assertAlmostEqual(p, 26 / 256 * (1 - (2 / 3) ** 8))
        self.assertEqual(model.trade_offer_odds([4, 4, 4]), (0.0, [0.0] * 4))

    def test_room_odds_are_a_distribution(self):
        room = reward_odds.room_odds(51, [1, 2, 3])
        self.assertAlmostEqual(sum(room[n] for n in reward_odds.CLASS_NAMES), 1.0)
        self.assertGreater(room["ultra_plus_room"], room["Ultra"] + room["Master"])


class DefaultRunTest(unittest.TestCase):
    def test_only_miniboss_rooms_have_luck_by_default(self):
        runs = model.simulate(G, model.Config(), 50, 1)
        for run in runs:
            for _, kind, luck, _ in run.rewards:
                self.assertEqual(luck, G.constants["MINIBOSS_POKEMON_RARITY_BONUS"] if kind == "miniboss" else 0)
        self.assertTrue(all(len(run.rewards) == 8 for run in runs), "one stage reward room per round")


if __name__ == "__main__":
    unittest.main()
