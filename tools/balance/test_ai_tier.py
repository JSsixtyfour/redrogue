"""model.ai_tier: the design rule and the battle-to-input mapping.

The ROM agreement is tools/pyboy_smoke/test_balance_ai_tier_matches_rom.py; this
file checks the rule the tables are meant to express, without booting anything.
"""
import random
import unittest

import model
import parse

G = parse.load_all()
K = G.knobs
R = K["ROUND_BATTLES"]


class LeaderRuleTest(unittest.TestCase):
    def test_leader_is_one_tier_above_its_rounds_trainers_up_to_the_ceiling(self):
        # Design (2026-12-13): a gym leader plays exactly one tier above the
        # trainers of its own round, until the difficulty's ceiling.
        for d in model.DIFFICULTIES:
            ceiling = G.ai_tier_ceiling[model.DIFFICULTIES.index(d)]
            for n in range(1, K["NUM_ROGUE_ROUNDS"] + 1):
                with self.subTest(difficulty=d, gym=n):
                    trainer = model.ai_tier_raw(G, (n - 1) * R + K["FIRST_GYM_STEP"], d)
                    leader = model.ai_tier_raw(G, n * R, d, leader=True)
                    self.assertEqual(leader, min(trainer + 1, ceiling))

    def test_progress_zero_is_round_zero(self):
        for d in model.DIFFICULTIES:
            self.assertEqual(model.ai_tier_raw(G, 0, d), G.ai_tier_rows[model.DIFFICULTIES.index(d)][0])

    def test_what_if_difficulty_has_no_tier(self):
        self.assertIsNone(model.ai_tier_raw(G, 10, "pct:15"))


class BattleMappingTest(unittest.TestCase):
    def test_cynthia_stage_event_takes_the_miniboss_bump(self):
        # AIResolveTier's .miniBoss path includes CYNTHIA (her wild-area class), not
        # her Champion class and not the other stage events (2026-12-22).
        cfg = model.Config(groups=("KANTO", "WARP"))
        for count in (2 * R + 1, 4 * R + 1, 7 * R + 1):
            for d in model.DIFFICULTIES:
                with self.subTest(count=count, difficulty=d):
                    cyn = model.protagonist_battle(G, cfg, "CYNTHIA", count, random.Random(count))
                    self.assertEqual(cyn.kind, "stage_event")
                    self.assertEqual(model.ai_tier(G, cyn, d), model.ai_tier_raw(G, count, d, miniboss=True))
                    champ = model.protagonist_battle(G, cfg, "CYNTHIA", count, random.Random(count), champion=True)
                    self.assertEqual(model.ai_tier(G, champ, d), model.ai_tier_raw(G, count, d))
                    other = model.Battle("stage_event", count, [("RATTATA", 20)], True)
                    self.assertEqual(model.ai_tier(G, other, d), model.ai_tier_raw(G, count, d))

    def test_wild_battles_have_no_ai(self):
        b = model.Battle("wild", 20, [("PIDGEY", 30)], False)
        self.assertIsNone(model.ai_tier(G, b, "hard"))

    def test_wild_boss_follows_the_boss_ramp(self):
        # BossAITierByRound (WildBossArmAI, 2026-12-13): wild areas stand in for rounds
        # 2, 3, 5, 6 and 8. Owner's ramp, by difficulty, in that order.
        want = {"very_easy": [None] * 5, "easy": [None, None, 0, 0, 0], "normal": [None, None, 0, 0, 1],
                "hard": [None, 0, 1, 1, 2], "very_hard": [None, 0, 1, 2, 3]}
        for d, tiers in want.items():
            got = [model.ai_tier(G, model.Battle("wild_boss", (r - 1) * R + 1, [("PIDGEY", 30)], False), d)
                   for r in (2, 3, 5, 6, 8)]
            with self.subTest(difficulty=d):
                self.assertEqual(got, tiers)

    def test_final_bump_only_for_final_roster_steps(self):
        rng = random.Random(1)
        cfg = model.Config()
        for step in range(1, R):
            b = model.roster_battle(G, cfg, 2 * R + step, rng)
            final = step in (K["FINAL_ROUTE_STEP"], K["FINAL_GYM_TRAINER_STEP"])
            with self.subTest(step=step):
                self.assertEqual(model.ai_tier(G, b, "hard"),
                                 model.ai_tier_raw(G, 2 * R + step, "hard", final=final))

    def test_spec_fights_never_carry_the_final_bump(self):
        # read_trainer_party clears BIT_ROGUE_FINAL_TRAINER; only GetRandRoster sets it.
        b = model.Battle("stage_event", 2 * R + 4, [("PIDGEY", 20)], True)
        self.assertEqual(model.ai_tier(G, b, "hard"), model.ai_tier_raw(G, 2 * R + 4, "hard"))


if __name__ == "__main__":
    unittest.main()
