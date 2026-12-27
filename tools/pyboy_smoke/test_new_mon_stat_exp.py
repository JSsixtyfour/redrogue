"""A mon given mid-run starts with level * level * 3 stat exp (2026-12-27)."""
import math
import sys

import test_trade_redraw
from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

sys.path.insert(0, str(REPO_ROOT / 'tools/balance'))
import stat_exp  # noqa: E402

SPECIES = parse_rgbds_constants(REPO_ROOT / 'constants/pokemon_constants.asm')
SNORLAX_BASE = (160, 110, 65, 30, 65)
DVS = (0x9A, 0xBC)  # Atk 9, Def 10, Spd 11, Spc 12
GUARD = 0x5A


def stats(level, stat_exp):
    attack, defense, speed, special = 9, 10, 11, 12
    hp = (attack & 1) << 3 | (defense & 1) << 2 | (speed & 1) << 1 | special & 1
    root = min(255, math.isqrt(stat_exp - 1) + 1) if stat_exp else 0
    values = [((base + dv) * 2 + root // 4) * level // 100 + 5
              for base, dv in zip(SNORLAX_BASE, (hp, attack, defense, speed, special))]
    values[0] += level + 5
    return [min(999, value) for value in values]


def words(values):
    return [byte for value in values for byte in (value >> 8, value & 255)]


class NewMonStatExpTest(HarnessTestCase):
    def give(self, level, battles, party):
        """Run the stat exp step on a mon just placed by _GivePokemon."""
        h = self.harness
        h.write8('wBattleCount', battles)
        h.write8('wAddedToParty', int(party))
        h.write8('wPartyCount', 3)
        for name in ('wPartyMon2', 'wPartyMon3', 'wBoxMon1', 'wBoxMon2'):
            for i in range(10):
                h.write8(f'{name}HPExp', GUARD if name[-1] == '2' else 0, i)
        for name in ('wPartyMon3', 'wBoxMon1'):
            h.write8(f'{name}Species', SPECIES['SNORLAX'])
            h.write8(f'{name}CatchRate', 0)
            for i, value in enumerate(DVS):
                h.write8(f'{name}DVs', value, i)
        h.write8('wPartyMon3Level', level)
        h.write8('wBoxMon1BoxLevel', level)
        for i in range(10):
            h.write8('wPartyMon3MaxHP', 0, i)
        h.call_routine('GiveNewMonStatExp')
        # The neighbours are never touched.
        self.assertEqual(h.read_bytes('wPartyMon2HPExp', 10), [GUARD] * 10)
        self.assertEqual(h.read_bytes('wBoxMon2HPExp', 10), [GUARD] * 10)

    def test_balance_tracker_has_this_rule(self):
        self.assertEqual(stat_exp.rom_rule(), (stat_exp.CURRENT.share_16ths, stat_exp.CURRENT.join_multiplier),
                         'append the new rule to RULES in tools/balance/stat_exp.py')

    def test_party_box_and_starter(self):
        h = self.harness
        h.boot_fight2(seed=17)
        with isolated_routine_calls(h):
            for level in (1, 8, 35, 54, 100, 127, 128, 147, 148, 235):
                expected = min(65535, level * level * 3)
                with self.subTest(level=level, where='party'):
                    self.give(level, battles=9, party=True)
                    self.assertEqual(h.read_bytes('wPartyMon3HPExp', 10), words([expected] * 5))
                    self.assertEqual(h.read_bytes('wPartyMon3MaxHP', 10), words(stats(level, expected)))
                    self.assertEqual(h.read_bytes('wPartyMon3HP', 2), words(stats(level, expected)[:1]))
                    self.assertEqual(h.read_bytes('wBoxMon1HPExp', 10), [0] * 10)
                with self.subTest(level=level, where='box'):
                    self.give(level, battles=9, party=False)
                    self.assertEqual(h.read_bytes('wBoxMon1HPExp', 10), words([expected] * 5))
                    self.assertEqual(h.read_bytes('wPartyMon3HPExp', 10), [0] * 10)
            with self.subTest('starter'):
                self.give(8, battles=0, party=True)
                self.assertEqual(h.read_bytes('wPartyMon3HPExp', 10), [0] * 10)
            self.assertEqual(h.hook_errors, [])

    def test_boxed_gift_withdraws_at_full_hp(self):
        h = self.harness
        h.boot_fight2(seed=17)
        with isolated_routine_calls(h):
            # SendNewMonToBox copies current HP before the gift earns stat EXP.
            for i, byte in enumerate(words(stats(40, 0)[:1])):
                h.write8('wBoxMon1HP', byte, i)
            for i, byte in enumerate((40 ** 3 * 5 // 4).to_bytes(3, 'big')):  # Slow
                h.write8('wBoxMon1Exp', byte, i)
            self.give(40, battles=9, party=False)
            h.write8('wBoxCount', 1)
            h.write8('wBoxSpecies', SPECIES['SNORLAX'])
            h.write8('wBoxSpecies', 255, 1)
            h.write8('wMoveMonType', 0)
            h.write8('hWhichPokemon', 0)
            h.write8('wCurPartySpecies', SPECIES['SNORLAX'])
            h.call_routine('MoveMon', limit=200000)
            self.assertEqual(h.read8('wPartyMon4Level'), 40)
            self.assertEqual(h.read_bytes('wPartyMon4MaxHP', 2), words(stats(40, 4800)[:1]))
            self.assertEqual(h.read_bytes('wPartyMon4HP', 2), h.read_bytes('wPartyMon4MaxHP', 2))

    def test_give_pokemon_reaches_it_for_party_and_box(self):
        h = self.harness
        h.boot_fight2(seed=17)
        bank, start = h.symbols.get('_GivePokemon')
        end = h.symbols.get('SetPokedexOwnedFlag')[1]
        target_bank, target = h.symbols.get('GiveNewMonStatExp')
        code = bytes(h.pyboy.memory[bank, start:end])
        # farcall = ld b, BANK / ld hl, addr / call Bankswitch
        call = bytes((0x06, target_bank, 0x21, target & 255, target >> 8))
        given = h.symbols.get('_GivePokemon.given')[1] - start
        self.assertEqual(code.count(call), 1)
        self.assertEqual(code.index(call), given)
        # The box path jumps there (jr .given); the party path falls through.
        self.assertTrue(any(code[i] == 0x18 and i + 2 + code[i + 1] == given
                            for i in range(given - 1)))

    def check_trade(self, received, final):
        """Play a whole lobby trade and read the mon that arrives."""
        level = 40
        arrived = {}

        def before(h):
            h.write8('wPartyMon1Level', level)

        def after(h):
            stride = h.address('wPartyMon2') - h.address('wPartyMon1')
            offset = (h.read8('wPartyCount') - 1) * stride

            def read(name, size):
                return [h.read8(f'wPartyMon1{name}', offset + i) for i in range(size)]
            arrived.update(species=read('Species', 1)[0], level=read('Level', 1)[0],
                           stat_exp=read('HPExp', 10), hp=read('HP', 2),
                           max_hp=read('MaxHP', 2))

        test_trade_redraw.TradeRedrawTest('trade').trade(
            given=SPECIES['PIKACHU'], received=received, before_trade=before, after_trade=after)
        self.assertEqual(arrived['species'], final)
        self.assertEqual(arrived['level'], level)
        self.assertEqual(arrived['stat_exp'], words([level * level * 3] * 5))
        self.assertEqual(arrived['hp'], arrived['max_hp'])

    def test_traded_mon(self):
        self.check_trade(SPECIES['PIDGEY'], SPECIES['PIDGEY'])

    def test_traded_mon_that_evolves(self):
        self.check_trade(SPECIES['KADABRA'], SPECIES['ALAKAZAM'])
