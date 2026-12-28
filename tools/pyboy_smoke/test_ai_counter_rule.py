"""AICounterRule (2026-12-27, AI_BACKLOG B37): when a Tier 2 or 3 trainer uses Counter.

1. Nothing the player has shown, or is guessed to have, can be countered (or it cannot attack):
   Counter goes one behind the best other move, unless every other move is useless too.
2. The player is locked into Thrash, Razor Wind or Skull Bash and is faster, the hit can be
   survived, there is no sure KO, and double the hit beats the best other attack: one ahead.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
C = ROOT / "constants"
SPECIES = parse_rgbds_constants(C / "pokemon_constants.asm")
MOVES = parse_rgbds_constants(C / "move_constants.asm")
TYPES = parse_rgbds_constants(C / "type_constants.asm")
AI = parse_rgbds_constants(C / "ai_constants.asm")
BATTLE = parse_rgbds_constants(C / "battle_constants.asm")
TRAINERS = parse_trainer_constants(C / "trainer_constants.asm")
FRZ = 1 << 5
BASE = [20, 20, 22, 25]  # COUNTER first, the best other move at 20


class CounterRuleTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        cls.h.inject_fight2_spec(
            [{"species": SPECIES["SNORLAX"], "level": 50, "moves": [MOVES["SPLASH"]] * 4}],
            [{"species": SPECIES["TAUROS"], "level": 50, "moves": [MOVES["TACKLE"]] * 4}],
            trainer_class=TRAINERS["COOLTRAINER_M"], ai_tier=3)
        cls.h.boot_fight2(seed=1)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()

    def word(self, label, value):
        self.h.write8(label, value >> 8)
        self.h.write8(label, value & 0xFF, offset=1)

    def scores(self, *, mine=("COUNTER", "PIN_MISSILE", "FURY_ATTACK", "TAKE_DOWN"), start=BASE, tier=3,
               shown=("ROCK_SLIDE", "EARTHQUAKE"), types=("ROCK", "GROUND"), locked=None, lock="THRASHING_ABOUT",
               status=0, recharging=False, faster=False, hit=60, hp=100, others=(30, 20, 10), sure_ko=0,
               substitute=False, pp=(10,) * 4, disabled=0):
        h = self.h
        h.park_before_hijack()
        for i in range(4):
            h.write8("wEnemyMonMoves", MOVES[mine[i]] if i < len(mine) else 0, offset=i)
            h.write8("wEnemyMonPP", pp[i], offset=i)
            h.write8("wBuffer", start[i], offset=i)
            e = 1 if i == 0 else others[i - 1]
            h.write8("wAIEnemyEstimateCache", 0x80 | e >> 8, offset=2 * i)
            h.write8("wAIEnemyEstimateCache", e & 0xFF, offset=2 * i + 1)
            h.write8("wBattleMonMoves", MOVES[shown[i]] if i < len(shown) else 0, offset=i)
        h.write8("wPlayerMonNumber", 0)
        h.write8("wAISeenPlayerMoveMask", (1 << len(shown)) - 1)
        h.write8("wBattleMonType1", TYPES[types[0]])
        h.write8("wBattleMonType2", TYPES[types[1]])
        h.write8("wBattleMonStatus", status)
        h.write8("wPlayerBattleStatus1", 1 << BATTLE[lock] if locked and lock != "USING_RAGE" else 0)
        h.write8("wPlayerBattleStatus2", (1 << BATTLE["USING_RAGE"] if lock == "USING_RAGE" else 0)
                 | (1 << BATTLE["NEEDS_TO_RECHARGE"] if recharging else 0))
        h.write8("wPlayerSelectedMove", MOVES[locked or shown[0]])
        h.write8("wEnemyBattleStatus2", 1 << BATTLE["HAS_SUBSTITUTE_UP"] if substitute else 0)
        self.word("wEnemyMonSpeed", 120 if faster else 80)
        self.word("wBattleMonSpeed", 100)
        self.word("wEnemyMonHP", hp)
        h.write8("wAIPlayerKOCache", AI["AI_KO_CACHE_YES" if hit >= hp else "AI_KO_CACHE_NO"])
        self.word("wAIPlayerKOMaxDamage", hit | 1 << 15 | (1 << 14 if hit >= hp else 0))
        h.write8("wAIReliableKOFound", sure_ko)
        h.write8("wEnemyDisabledMove", disabled << 4 | 3 if disabled else 0)
        h.write8("wAITier", tier + 1)
        h.call_routine("AICounterRule", fresh_decision=False)
        return list(h.read_bytes("wBuffer", 4))

    # --- 1. the limiter ---------------------------------------------------------------

    def test_counter_loses_the_tie_when_nothing_can_be_countered(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                self.assertEqual(self.scores(tier=tier), [21, 20, 22, 25])
        self.assertEqual(self.scores(start=[18, 20, 22, 25]), [21, 20, 22, 25])
        self.assertEqual(self.scores(start=[24, 20, 22, 25]), [24, 20, 22, 25], "only ever raised")

    def test_t0_and_t1_are_untouched(self) -> None:
        for tier in (0, 1):
            with self.subTest(tier=tier):
                self.assertEqual(self.scores(tier=tier), BASE)

    def test_a_counterable_attack_leaves_counter_alone(self) -> None:
        for move in ("DOUBLE_EDGE", "KARATE_CHOP", "SEISMIC_TOSS", "STRUGGLE", "QUICK_ATTACK"):
            with self.subTest(move):
                self.assertEqual(self.scores(shown=("ROCK_SLIDE", move)), BASE)

    def test_moves_that_are_not_an_attack_to_counter(self) -> None:
        for move in ("GROWL", "COUNTER", "BIDE", "NIGHT_SHADE", "SURF"):
            with self.subTest(move):
                self.assertEqual(self.scores(shown=("ROCK_SLIDE", "EARTHQUAKE", move)), [21, 20, 22, 25])

    def test_a_guessed_normal_attack_counts(self) -> None:
        # Nothing damaging shown: a Normal type is still expected to have a Normal attack.
        self.h.write8("wBattleMonSpecies", SPECIES["SNORLAX"])
        self.h.write8("wBattleMonLevel", 50)
        h = self.h
        original = h.write8

        def one_shown(label, value, **kw):  # two slots held, only the first one shown
            original(label, 1 if label == "wAISeenPlayerMoveMask" else value, **kw)

        h.write8 = one_shown
        try:
            self.assertEqual(self.scores(shown=("REST", "BODY_SLAM"), types=("NORMAL", "NORMAL")), BASE)
        finally:
            h.write8 = original

    def test_a_player_that_cannot_attack(self) -> None:
        for name, kw in (("asleep", {"status": 3}), ("frozen", {"status": FRZ}), ("recharging", {"recharging": True})):
            with self.subTest(name):
                self.assertEqual(self.scores(shown=("BODY_SLAM",), types=("NORMAL", "NORMAL"), **kw), [21, 20, 22, 25])

    def test_locked_into_something_else(self) -> None:
        self.assertEqual(self.scores(shown=("BODY_SLAM", "PETAL_DANCE"), locked="PETAL_DANCE"), [21, 20, 22, 25])
        self.assertEqual(self.scores(shown=("BODY_SLAM", "SOLARBEAM"), locked="SOLARBEAM", lock="CHARGING_UP"), [21, 20, 22, 25])

    def test_counter_stays_a_gamble_when_the_rest_is_useless(self) -> None:
        self.assertEqual(self.scores(start=[20, 79, 78, 30]), [20, 79, 78, 30])
        self.assertEqual(self.scores(start=[20, 79, 78, 29]), [30, 79, 78, 29])

    def test_only_usable_moves_are_compared(self) -> None:
        self.assertEqual(self.scores(pp=(10, 0, 10, 10)), [23, 20, 22, 25])
        self.assertEqual(self.scores(disabled=2), [23, 20, 22, 25])
        self.assertEqual(self.scores(pp=(0, 10, 10, 10)), BASE)
        self.assertEqual(self.scores(mine=("COUNTER",)), BASE)
        self.assertEqual(self.scores(mine=("SURF", "PIN_MISSILE", "FURY_ATTACK", "TAKE_DOWN")), BASE)

    def test_counter_in_any_slot(self) -> None:
        self.assertEqual(self.scores(mine=("PIN_MISSILE", "FURY_ATTACK", "TAKE_DOWN", "COUNTER"), start=[20, 22, 25, 20]),
                         [20, 22, 25, 21])

    # --- 2. the encouragement ---------------------------------------------------------

    THRASH = dict(shown=("THRASH",), types=("NORMAL", "NORMAL"), locked="THRASH")

    def test_locked_into_a_normal_attack(self) -> None:
        for tier in (2, 3):
            for move, lock in (("THRASH", "THRASHING_ABOUT"), ("RAZOR_WIND", "CHARGING_UP"), ("SKULL_BASH", "CHARGING_UP")):
                with self.subTest(tier=tier, move=move):
                    self.assertEqual(self.scores(tier=tier, shown=(move,), types=("NORMAL", "NORMAL"), locked=move, lock=lock),
                                     [19, 20, 22, 25])

    def test_it_beats_the_best_other_move(self) -> None:
        self.assertEqual(self.scores(start=[20, 13, 22, 25], **self.THRASH), [12, 13, 22, 25])
        self.assertEqual(self.scores(start=[10, 13, 22, 25], **self.THRASH), [10, 13, 22, 25], "already ahead")
        self.assertEqual(self.scores(start=[20, 1, 22, 25], **self.THRASH), [20, 1, 22, 25], "no room below the minimum")

    def test_cases_without_the_push(self) -> None:
        for name, kw in (("not locked", {"locked": None}),
                         ("Rage", {"shown": ("RAGE",), "locked": "RAGE", "lock": "USING_RAGE"}),
                         ("the trainer is faster", {"faster": True}),
                         ("a sure KO", {"sure_ko": 0b0010}),
                         ("a possible KO that wins the battle", {"sure_ko": 0x80}),
                         ("behind a Substitute", {"substitute": True}),
                         ("the attack does nothing", {"hit": 0}),
                         ("even a low roll KOs", {"hit": 115}),
                         ("an attack of its own does more", {"others": (121, 0, 0)})):
            with self.subTest(name):
                self.assertEqual(self.scores(**{**self.THRASH, **kw}), BASE)

    def test_survival_only_has_to_be_possible(self) -> None:
        self.assertEqual(self.scores(**self.THRASH, hit=110), [19, 20, 22, 25])
        self.assertEqual(self.scores(**self.THRASH, hit=300, hp=280), [19, 20, 22, 25])

    def test_an_equal_attack_does_not_stop_it(self) -> None:
        self.assertEqual(self.scores(**self.THRASH, others=(120, 0, 0)), [19, 20, 22, 25])
        self.assertEqual(self.scores(**self.THRASH, others=(121, 0, 0), pp=(10, 0, 10, 10), start=[24, 20, 22, 25]), [21, 20, 22, 25])


class CounterDecisionTest(unittest.TestCase):
    """The whole move choice on real boards."""

    def choice(self, player, theirs, enemy, mine, *, locked=None, lock="THRASHING_ABOUT", level=50, reveal=0xF):
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            h.inject_fight2_spec(
                [{"species": SPECIES[player], "level": 50, "moves": [MOVES[m] for m in theirs]}] * 2,
                [{"species": SPECIES[enemy], "level": level, "moves": [MOVES[m] for m in mine]}],
                trainer_class=TRAINERS["COOLTRAINER_M"], ai_tier=3)
            h.boot_fight2(seed=1)
            h.park_before_hijack()
            h.write8("wAISeenPlayerMoveMask", reveal)
            if locked:
                h.write8("wPlayerBattleStatus1", 1 << BATTLE[lock])
                h.write8("wPlayerSelectedMove", MOVES[locked])
            h.call_routine("AIEnemyTrainerChooseMoves", limit=12000)
            return [n for n, m in zip(mine, h.read_bytes("wBuffer", len(mine))) if m]
        finally:
            h.close()

    HERACROSS = ("TAKE_DOWN", "PIN_MISSILE", "COUNTER", "FURY_ATTACK")

    def test_not_into_a_golem_that_showed_rock_and_ground(self) -> None:
        # opus_v5 d2652-d2656: Counter three times in a row.
        self.assertNotIn("COUNTER", self.choice("GOLEM", ("ROCK_SLIDE", "EARTHQUAKE"), "PINSIR", self.HERACROSS))

    def test_into_a_thrash_it_can_survive(self) -> None:
        board = ("NIDOKING", ("THRASH", "EARTHQUAKE"), "SNORLAX", ("COUNTER", "TACKLE", "REST"))
        self.assertEqual(self.choice(*board, locked="THRASH"), ["COUNTER"])

    def test_a_strong_attack_of_its_own_comes_first(self) -> None:
        board = ("RATICATE", ("THRASH", "TACKLE"), "MACHAMP", ("COUNTER", "SUBMISSION"))
        self.assertEqual(self.choice(*board, locked="THRASH"), ["SUBMISSION"])


if __name__ == "__main__":
    unittest.main()
