"""AIThawingMoveYields (2026-12-25): do not thaw a frozen player for a bit more damage.

At T2/T3, with the player frozen and no Substitute up, a Fire move with a burn chance is
scored last when another live attack takes 1/8 of the player's current HP, unless the
Fire move is a reliable KO. Fire Spin does not thaw and keeps its score.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
FRZ = 1 << 5


class ThawingMoveTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        cls.moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        cls.ai = parse_rgbds_constants(ROOT / "constants/ai_constants.asm")
        cls.battle = parse_rgbds_constants(ROOT / "constants/battle_constants.asm")
        cls.last = cls.ai["AI_SCORE_MAX"]
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        cls.h.inject_fight2_spec(
            [{"species": species["SNORLAX"], "level": 50, "moves": [cls.moves["SPLASH"]]}],
            [{"species": species["TAUROS"], "level": 50, "moves": [cls.moves["TACKLE"]] * 4}],
            trainer_class=trainers["COOLTRAINER_M"], ai_tier=3)
        cls.h.boot_fight2(seed=1)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()

    def scores(self, moves, estimates, *, tier=2, status=FRZ, substitute=False, hp=200, sure_ko=0, pp=(10,) * 4, disabled=0,
               start=(14, 16, 18, 20)):
        """Final scores; an estimate of None is a slot AI_DAMAGE never estimated."""
        h = self.h
        h.park_before_hijack()
        for slot, name in enumerate(moves):
            h.write8("wEnemyMonMoves", self.moves[name], offset=slot)
            h.write8("wEnemyMonPP", pp[slot], offset=slot)
            h.write8("wBuffer", start[slot], offset=slot)
            e = estimates[slot]
            h.write8("wAIEnemyEstimateCache", 0 if e is None else 0x80 | e >> 8, offset=2 * slot)
            h.write8("wAIEnemyEstimateCache", 0 if e is None else e & 0xFF, offset=2 * slot + 1)
        h.write8("wEnemyDisabledMove", disabled << 4 | 3 if disabled else 0)
        h.write8("wAITier", tier + 1)
        h.write8("wBattleMonStatus", status)
        h.write8("wPlayerBattleStatus2", 1 << self.battle["HAS_SUBSTITUTE_UP"] if substitute else 0)
        h.write8("wBattleMonHP", hp >> 8)
        h.write8("wBattleMonHP", hp & 0xFF, offset=1)
        h.write8("wAIReliableKOFound", sure_ko)
        h.call_routine("AIThawingMoveYields", fresh_decision=False)
        return list(h.read_bytes("wBuffer", 4))

    BOARD = ("FLAMETHROWER", "BODY_SLAM", "GROWL", "FIRE_SPIN")
    HITS = (90, 60, None, 10)

    def test_every_thawing_move_goes_last(self) -> None:
        for tier in (2, 3):
            for move in ("FLAMETHROWER", "EMBER", "FIRE_PUNCH", "FIRE_BLAST"):
                with self.subTest(tier=tier, move=move):
                    self.assertEqual(self.scores((move,) + self.BOARD[1:], self.HITS, tier=tier), [self.last, 16, 18, 20])

    def test_two_thawing_moves_both_go_last(self) -> None:
        self.assertEqual(self.scores(("EMBER", "SURF", "FIRE_BLAST", "SPLASH"), (40, 60, 90, None)),
                         [self.last, 16, self.last, 20])

    def test_t0_and_t1_are_untouched(self) -> None:
        for tier in (0, 1):
            with self.subTest(tier=tier):
                self.assertEqual(self.scores(self.BOARD, self.HITS, tier=tier), [14, 16, 18, 20])

    def test_only_a_frozen_target_counts(self) -> None:
        for name, status in (("healthy", 0), ("asleep", 3), ("poisoned", 1 << 3), ("burned", 1 << 4), ("paralysed", 1 << 6)):
            with self.subTest(name):
                self.assertEqual(self.scores(self.BOARD, self.HITS, status=status), [14, 16, 18, 20])

    def test_a_substitute_stops_the_thaw(self) -> None:
        self.assertEqual(self.scores(self.BOARD, self.HITS, substitute=True), [14, 16, 18, 20])

    def test_a_sure_ko_keeps_its_score(self) -> None:
        self.assertEqual(self.scores(self.BOARD, (250, 60, None, 10), sure_ko=0b0001), [14, 16, 18, 20])
        # only the slot that KOs is spared
        self.assertEqual(self.scores(("FIRE_BLAST", "BODY_SLAM", "EMBER", "SPLASH"), (250, 60, 40, None), sure_ko=0b0001),
                         [14, 16, self.last, 20])

    def test_the_other_attack_must_take_an_eighth(self) -> None:
        for hp, hit, last in ((200, 25, True), (200, 24, False), (201, 25, False), (999, 125, True), (999, 124, False),
                              (256, 32, True), (256, 31, False), (1, 1, True), (999, 999, True), (200, 0, False)):
            with self.subTest(hp=hp, hit=hit):
                self.assertEqual(self.scores(self.BOARD, (90, hit, None, None), hp=hp)[0], self.last if last else 14)

    def test_moves_that_do_not_count_as_the_other_attack(self) -> None:
        for move in ("EXPLOSION", "SELFDESTRUCT", "FISSURE", "DREAM_EATER", "EMBER"):
            with self.subTest(move):
                self.assertEqual(self.scores(("FLAMETHROWER", move, "GROWL", "SPLASH"), (90, 150, None, None)), [14, 16, 18, 20])

    def test_the_other_attack_must_be_usable(self) -> None:
        self.assertEqual(self.scores(self.BOARD, (90, 60, None, None), pp=(10, 0, 10, 10)), [14, 16, 18, 20])

    def test_counter_is_not_the_other_attack(self) -> None:
        # Its estimate is a plain 1-power hit, enough against 16 HP, but it only answers a
        # Normal or Fighting attack (2026-12-26: a Magmar chose it over Fire Blast into Rest).
        with_tackle = ("FIRE_BLAST", "COUNTER", "TACKLE", "SPLASH")
        for tier in (2, 3):
            for name, moves, kwargs, last in (
                    ("alone", ("FIRE_BLAST", "COUNTER", "GROWL", "SPLASH"), {}, False),
                    ("beside an attack", with_tackle, {}, True),
                    ("the attack has no PP", with_tackle, {"pp": (5, 20, 0, 10)}, False),
                    ("the attack is disabled", with_tackle, {"disabled": 3}, False),
                    ("the Fire move is a sure KO", with_tackle, {"sure_ko": 1}, False)):
                with self.subTest(tier=tier, case=name):
                    hits = [{"FIRE_BLAST": 106, "COUNTER": 4, "TACKLE": 9}.get(m) for m in moves]
                    self.assertEqual(self.scores(moves, hits, tier=tier, hp=16, **kwargs),
                                     [self.last if last else 14, 16, 18, 20])

    def test_no_other_attack_leaves_the_fire_move_alone(self) -> None:
        self.assertEqual(self.scores(("FLAMETHROWER", "GROWL", "TAIL_WHIP", "SPLASH"), (90, None, None, None)), [14, 16, 18, 20])



class ThawingMoveDecisionTest(unittest.TestCase):
    """The same rule through the whole move choice: Flamethrower is the stronger attack."""

    def choice(self, status, tier):
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        names = ("FLAMETHROWER", "BODY_SLAM")
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            h.inject_fight2_spec(
                [{"species": species["SNORLAX"], "level": 50, "moves": [moves["BODY_SLAM"]]}],
                [{"species": species["ARCANINE"], "level": 50, "moves": [moves[n] for n in names]}],
                trainer_class=trainers["COOLTRAINER_M"], ai_tier=tier)
            h.boot_fight2(seed=1)
            h.park_before_hijack()
            h.write8("wBattleMonStatus", status)
            h.write8("wAITier", tier + 1)
            h.call_routine("AIEnemyTrainerChooseMoves", limit=12000)
            return [n for n, m in zip(names, h.read_bytes("wBuffer", 2)) if m]
        finally:
            h.close()

    def test_the_ai_does_not_thaw_a_frozen_target(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                self.assertEqual(self.choice(0, tier), ["FLAMETHROWER"])
                self.assertEqual(self.choice(FRZ, tier), ["BODY_SLAM"])


class CounterAgainstRestTest(unittest.TestCase):
    """The final review's board, through the real turn: a frozen Snorlax at 16 HP with Rest."""

    def attempted(self, tier, second, disabled=0):
        """(the move Magmar uses, the Fire move's score before and after the rule)."""
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        names = {moves[n]: n for n in ("FIRE_BLAST", second)}
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            h.inject_fight2_spec(
                [{"species": species["SNORLAX"], "level": 50, "moves": [moves["REST"]]}],
                [{"species": species["MAGMAR"], "level": 50, "moves": list(names)}],
                trainer_class=trainers["COOLTRAINER_M"], ai_tier=tier)
            seen = {}

            def board():
                h.write8("wBattleMonStatus", FRZ)
                h.write8("wBattleMonHP", 0)
                h.write8("wBattleMonHP", 16, offset=1)
                h.write8("wEnemyDisabledMove", disabled << 4 | 3 if disabled else 0)
            h.hook_flag("AIPlanEnemyTurn", action=board)
            h.hook_flag("AIThawingMoveYields", action=lambda: seen.setdefault("pre", h.read8("wBuffer")))
            h.hook_flag("AIEnemyTrainerChooseMoves.findMinimum",
                        action=lambda: seen.setdefault("post", h.read8("wBuffer")))
            used = h.hook_flag("ExecuteEnemyMove",
                               action=lambda: seen.setdefault("move", h.read8("wEnemySelectedMove")))
            h.boot_fight2(seed=1)
            for _ in range(240):
                if used["count"]:
                    break
                h.tap("a")
            return names[seen["move"]], seen["pre"], seen["post"]
        finally:
            h.close()

    def test_counter_is_not_used_in_place_of_the_only_attack(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                move, pre, post = self.attempted(tier, "COUNTER")
                self.assertEqual((move, post), ("FIRE_BLAST", pre))

    def test_a_real_second_attack_is_still_used(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                move, pre, post = self.attempted(tier, "BODY_SLAM")
                self.assertEqual(move, "BODY_SLAM")
                self.assertGreater(post, pre)

    def test_a_disabled_second_attack_is_not(self) -> None:
        self.assertEqual(self.attempted(2, "BODY_SLAM", disabled=2)[0], "FIRE_BLAST")


if __name__ == "__main__":
    unittest.main()
