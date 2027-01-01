"""Trainer payouts around the one-byte boundary and at the Endless level cap."""
from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_key_item_effects import tier_bytes
from test_key_item_equipment import bits
from test_smoke import HarnessTestCase, REPO_ROOT

CLASSES = parse_trainer_class_indexes(REPO_ROOT / 'constants/trainer_constants.asm')
BALANCE = parse_rgbds_constants(REPO_ROOT / 'constants/balance_constants.asm')
BATTLE = parse_rgbds_constants(REPO_ROOT / 'constants/battle_constants.asm')
DIFFICULTIES = ('VERY_EASY', 'EASY', 'NORMAL', 'HARD', 'VERY_HARD')
AMULET_PCT = (10, 15, 20)
BASES = (BALANCE['MONEY_BASE_TRAINER'], BALANCE['MONEY_BASE_CHAMPION'])


def counted_levels(level, pct):
    return level + level * pct // 100


def levels_to_check(pct):
    """Both ends of the range, and the levels whose count straddles 255-257."""
    levels = {1, 100, BATTLE['MAX_LEVEL'], 255}
    for level in range(1, 256):
        if counted_levels(level, pct) in (255, 256, 257):
            levels.update({level - 1, level, level + 1})
    return sorted(level for level in levels if 1 <= level <= 255)


class TrainerPrizeTest(HarnessTestCase):
    def test_easy_leader_with_top_amulet(self):
        h = self.harness
        h.boot_fight2(seed=17)
        with isolated_routine_calls(h):
            h.set_difficulty('EASY')
            h.write_sram_bytes('sKeyItemsBitfield', bits(['AMULET_COIN'], ['AMULET_COIN']))
            h.write_sram_bytes('sKeyItemTiers', tier_bytes('AMULET_COIN', 2))
            h.write8('wTrainerClass', CLASSES['BROCK'])
            h.call_routine('GetTrainerInformation')
            h.write8('wCurEnemyLevel', 165)
            h.call_routine('ComputeTrainerPrize')
            # 215 x (165 + floor(165 x 73 / 100)) = 61,275. Formerly 6,235.
            self.assertEqual(h.read_bytes('wAmountMoneyWon', 3), [0x06, 0x12, 0x75])

    def test_prize_counts_every_level_past_255(self):
        h = self.harness
        h.boot_fight2(seed=17)
        with isolated_routine_calls(h):
            h.write8('wTrainerClass', CLASSES['YOUNGSTER'])
            for difficulty in DIFFICULTIES:
                h.set_difficulty(difficulty)
                for tier in (None, 0, 1, 2):
                    active = [] if tier is None else ['AMULET_COIN']
                    h.write_sram_bytes('sKeyItemsBitfield', bits(['AMULET_COIN'], active))
                    h.write_sram_bytes('sKeyItemTiers', tier_bytes('AMULET_COIN', tier or 0))
                    pct = BALANCE[f'DIFF_PRIZE_BONUS_PCT_{difficulty}']
                    pct += 0 if tier is None else AMULET_PCT[tier]
                    for level in levels_to_check(pct):
                        for base in BASES:
                            with self.subTest(difficulty=difficulty, amulet_tier=tier,
                                              level=level, base=base):
                                before = h.read_bytes('wAmountMoneyWon', 7, -2)
                                for i, digits in enumerate(bytes.fromhex(f'{base:06d}')):
                                    h.write8('wTrainerBaseMoney', digits, i)
                                h.write8('wCurEnemyLevel', level)
                                h.call_routine('ComputeTrainerPrize')
                                want = base * counted_levels(level, pct)
                                self.assertLessEqual(want, 999999)
                                self.assertEqual(h.read_bytes('wAmountMoneyWon', 3),
                                                 list(bytes.fromhex(f'{want:06d}')))
                                after = h.read_bytes('wAmountMoneyWon', 7, -2)
                                self.assertEqual(after[:2] + after[5:], before[:2] + before[5:],
                                                 'bytes around the prize changed')
