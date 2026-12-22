"""The balance model's AI tier (tools/balance/model.ai_tier_raw) agrees with the
ROM's AIResolveTier on every difficulty.

The model reads AITierByRound / AITierCeiling from ai_core.asm and mirrors the
round arithmetic and the three bumps (gym leader, mini-boss class, final
trainer). Expectations come from calling the model, never from re-deriving the
formula here, so a wrong model is what fails.

The cases include each leader count the 2026-12-13 off-by-one got wrong: a
leader is fought at count ROUND_BATTLES * n, and dividing that count (not
count - 1) gave it the NEXT round's base tier, so Gym 2 and Gym 4 on HARD and
Gym 3 on NORMAL / VERY HARD played two tiers above their round. A ROM with that
bug fails the leader cases below.

HARNESS LIMIT: call_routine corrupts the machine after roughly ten invocations
per boot, so each test boots once and makes at most MAX_CALLS calls.
"""
from __future__ import annotations

import sys

from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import HarnessTestCase, REPO_ROOT

sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
import model  # noqa: E402
import parse  # noqa: E402

MAX_CALLS = 8
R = parse.load_round_constants()["ROUND_BATTLES"]

# (progress, leader, miniboss, final). Leaders sit at R * n, the gym's final
# trainer at R * n - 1, a round's first route trainer at R * n + 1.
EARLY = [(0, 0, 0, 0), (1, 0, 0, 0), (R - 1, 0, 0, 1), (R, 1, 0, 0),
         (2 * R, 1, 0, 0), (2 * R + 1, 0, 0, 0), (3 * R, 1, 0, 0), (4 * R, 1, 0, 0)]
LATE = [(R + 4, 0, 1, 0), (4 * R + 4, 0, 0, 1), (5 * R, 1, 0, 0), (6 * R, 1, 0, 0),
        (7 * R, 1, 0, 0), (8 * R - 1, 0, 0, 1), (8 * R, 1, 0, 0), (11 * R - 2, 0, 0, 0)]
assert len(EARLY) <= MAX_CALLS and len(LATE) <= MAX_CALLS


class AITierMatchesRomTest(HarnessTestCase):
    def _check(self, difficulty: str, cases) -> None:
        h = self.harness
        assert h is not None
        ram = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
        classes = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
        g = parse.load_all()
        mask, final_bit = ram["DIFFICULTY_MASK"], ram["BIT_ROGUE_FINAL_TRAINER"]
        diff = ram[f"DIFFICULTY_{difficulty.upper()}"]
        h.boot_fight2(seed=1)
        h.write8("wEndlessDepth", 0)
        h.write8("wAIDebugTierOverride", 0)
        for progress, leader, miniboss, final in cases:
            h.write8("wAITier", 0)
            h.write8("wBattleCount", progress)
            h.write8("wGymLeaderNo", 1 if leader else 0)
            flags = h.read8("wRogueFlagsBitfield") & ~(1 << final_bit)
            h.write8("wRogueFlagsBitfield", flags | ((1 << final_bit) if final else 0))
            h.write8("wOptions2", (h.read8("wOptions2") & ~mask) | diff)
            h.write8("wTrainerClass", classes["RIVAL_MINIBOSS" if miniboss else "COOLTRAINER_M"])
            h.park_before_hijack()
            rom = h.call_routine("AIResolveTier", capture=lambda hh: hh.read8("wAITier")) - 1
            want = model.ai_tier_raw(g, progress, difficulty, bool(leader), bool(miniboss), bool(final))
            with self.subTest(progress=progress, leader=leader, miniboss=miniboss, final=final):
                self.assertEqual(rom, want)

    def test_cynthia_wild_area_class_takes_the_miniboss_bump(self) -> None:
        """CYNTHIA (her wild-area stage event) takes AIResolveTier's mini-boss bump;
        CYNTHIA_CHAMPION does not. Expected values from model.ai_tier on the battles
        model.protagonist_battle builds for her (2026-12-22)."""
        import random
        h = self.harness
        assert h is not None
        ram = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
        classes = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
        g = parse.load_all()
        cfg = model.Config(groups=("KANTO", "WARP"))
        mask, final_bit = ram["DIFFICULTY_MASK"], ram["BIT_ROGUE_FINAL_TRAINER"]
        h.boot_fight2(seed=1)
        h.write8("wEndlessDepth", 0)
        h.write8("wAIDebugTierOverride", 0)
        h.write8("wGymLeaderNo", 0)
        h.write8("wRogueFlagsBitfield", h.read8("wRogueFlagsBitfield") & ~(1 << final_bit))
        h.write8("wOptions2", (h.read8("wOptions2") & ~mask) | ram["DIFFICULTY_HARD"])
        for count in (R + 1, 2 * R + 1, 4 * R + 1):
            for cls, champion in (("CYNTHIA", False), ("CYNTHIA_CHAMPION", True)):
                h.write8("wAITier", 0)
                h.write8("wBattleCount", count)
                h.write8("wTrainerClass", classes[cls])
                h.park_before_hijack()
                rom = h.call_routine("AIResolveTier", capture=lambda hh: hh.read8("wAITier")) - 1
                battle = model.protagonist_battle(g, cfg, "CYNTHIA", count, random.Random(count), champion=champion)
                with self.subTest(count=count, cls=cls):
                    self.assertEqual(rom, model.ai_tier(g, battle, "hard"))


def _add(difficulty: str) -> None:
    for name, cases in (("early", EARLY), ("late", LATE)):
        def test(self, d=difficulty, c=cases):
            self._check(d, c)
        setattr(AITierMatchesRomTest, f"test_{difficulty}_{name}", test)


for _d in model.DIFFICULTIES:
    _add(_d)
