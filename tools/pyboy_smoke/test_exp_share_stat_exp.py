"""EXP Share pays 68.75% of normal EXP and 81.25% of stat EXP (2026-12-27).

A real enemy KO is played out, so FaintEnemyPokemon's own EXP Share branch
prepares the values GainExperience reads.
"""
from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants
from test_smoke import HarnessTestCase, REPO_ROOT

MOVES = parse_rgbds_constants(REPO_ROOT / 'constants/move_constants.asm')
RAM = parse_rgbds_constants(REPO_ROOT / 'constants/ram_constants.asm')
SPECIES = parse_rgbds_constants(REPO_ROOT / 'constants/pokemon_constants.asm')
TRAINERS = parse_trainer_constants(REPO_ROOT / 'constants/trainer_constants.asm')

BASE_STATS = (11, 80, 101, 134, 255)
BASE_EXPS = (101, 255)  # odd: the half rounds up; 255: the largest value


class ExpShareStatExpTest(HarnessTestCase):
    def knock_out(self, share, base_exp):
        h = RedRogueHarness(REPO_ROOT, REPO_ROOT / 'tools/pyboy_smoke/artifacts')
        try:
            mon = {'species': SPECIES['SNORLAX'], 'level': 50, 'moves': [MOVES['TACKLE']]}
            h.inject_fight2_spec(
                [mon, mon, mon],
                [{'species': SPECIES['MAGIKARP'], 'level': 2, 'moves': [MOVES['SPLASH']]}],
                trainer_class=TRAINERS['COOLTRAINER_M'], ai_tier=0)
            h.boot_fight2(seed=1)
            bit = 1 << RAM['BIT_EXP_SHARE']
            options = h.read8('wOptions3')
            h.write8('wOptions3', options | bit if share else options & ~bit)
            for slot in (1, 2, 3):
                for i in range(10):
                    h.write8(f'wPartyMon{slot}HPExp', 0, i)
            h.write8('wPartyMon3HP', 0)
            h.write8('wPartyMon3HP', 0, 1)
            seen = {}

            def prepare(_):
                for i, value in enumerate(BASE_STATS):
                    h.write8('wEnemyMonBaseStats', value, i)
                h.write8('wEnemyMonBaseExp', base_exp)

            h.register_hook('FaintEnemyPokemon.expShareGate', prepare)
            h.register_hook('GainExperience', lambda _: seen.setdefault(
                'base_exp', h.read8('wEnemyMonBaseExp')))
            ended = h.hook_flag('EndOfBattle')
            for frame in range(6500):
                if frame % 12 == 0:
                    h.pyboy.button_press('a')
                elif frame % 12 == 2:
                    h.pyboy.button_release('a')
                h.tick(1)
                if ended['count']:
                    break
            else:
                self.fail('the enemy was never knocked out')
            self.assertEqual(h.hook_errors, [])
            stat_exp = []
            for slot in (1, 2, 3):
                raw = h.read_bytes(f'wPartyMon{slot}HPExp', 10)
                stat_exp.append(tuple(raw[i] << 8 | raw[i + 1] for i in range(0, 10, 2)))
            return seen['base_exp'], stat_exp
        finally:
            h.close()

    def test_share_cuts_exp_and_stat_exp_for_every_living_mon(self):
        shared = tuple(v - v // 8 - v // 16 for v in BASE_STATS)
        nothing = (0,) * 5
        for base_exp in BASE_EXPS:
            with self.subTest(share=True, base_exp=base_exp):
                cut = (base_exp + 1) // 2 + base_exp // 8 + base_exp // 16
                self.assertEqual(self.knock_out(True, base_exp),
                                 (cut, [shared, shared, nothing]))
        with self.subTest(share=False):
            self.assertEqual(self.knock_out(False, 101),
                             (101, [BASE_STATS, nothing, nothing]))
