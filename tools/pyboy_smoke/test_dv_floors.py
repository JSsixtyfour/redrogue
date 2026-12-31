"""DV BOOSTER and M.GENE floors reach the HP DV too (custom_functions/dv_floor.asm).

The HP DV is not stored: it is the low bit of Atk (8), Def (4), Spd (2) and Spc
(1). Flooring the four stored nibbles alone left HP anywhere from 0 to 15 (about
62% of tier 1 and 94% of tier 2 Pokemon came out below the tier's floor). The
floor now sets the fewest low bits that bring HP up to it, so no stored DV goes
down and none goes up by more than 1.
"""
from itertools import product

from routine_session import isolated_routine_calls
from test_key_item_effects import tier_bytes
from test_key_item_equipment import bits
from test_smoke import HarnessTestCase

BOOSTER_FLOORS = (6, 10, 13)
MGENE_FLOOR = 13


def hp_dv(atkdef, spdspc):
    return ((atkdef >> 4) & 1) << 3 | (atkdef & 1) << 2 | ((spdspc >> 4) & 1) << 1 | (spdspc & 1)


def all_dvs(atkdef, spdspc):
    return [atkdef >> 4, atkdef & 15, spdspc >> 4, spdspc & 15, hp_dv(atkdef, spdspc)]


def player_dv_floor(atkdef, spdspc, floor):
    """Expected (Atk/Def, Spd/Spc) bytes after a player DV floor of `floor`."""
    def nibbles(byte):
        return max(byte >> 4, floor) << 4 | max(byte & 15, floor)
    atkdef, spdspc = nibbles(atkdef), nibbles(spdspc)
    have = hp_dv(atkdef, spdspc)
    target = next(v for v in range(have, 16) if v >= floor and v & have == have)
    add = target ^ have
    atkdef |= (0x10 if add & 8 else 0) | (0x01 if add & 4 else 0)
    spdspc |= (0x10 if add & 2 else 0) | (0x01 if add & 1 else 0)
    return atkdef, spdspc


def sample_pairs():
    """Every HP pattern over even and odd nibbles on both sides of each floor."""
    values = (0, 1, 5, 6, 9, 10, 12, 13, 14, 15)
    pairs = set()
    for a, d, s, c in product(values, repeat=4):
        if (a + 2 * d + 3 * s + 5 * c) % 7 == 0:
            pairs.add((a << 4 | d, s << 4 | c))
    return sorted(pairs)


class DVFloorTest(HarnessTestCase):
    def configure(self, tier, active=True):
        h = self.harness
        h.write_sram_bytes('sKeyItemsBitfield', bits(['DV_BOOSTER'], ['DV_BOOSTER'] if active else []))
        h.write_sram_bytes('sKeyItemTiers', tier_bytes('DV_BOOSTER', tier))

    def test_model_never_lowers_a_dv_and_meets_every_floor(self):
        for floor in BOOSTER_FLOORS:
            for atkdef, spdspc in product(range(256), repeat=2):
                out = player_dv_floor(atkdef, spdspc, floor)
                plain = [max(v, floor) for v in all_dvs(atkdef, spdspc)[:4]]
                got = all_dvs(*out)
                self.assertTrue(all(v >= floor for v in got))
                self.assertTrue(all(p <= g <= p + 1 for p, g in zip(plain, got[:4])))

    def test_routines_match_the_model(self):
        h = self.harness
        h.boot_fight2(seed=17)
        species = h.read8('wPartyMon1Species')
        pairs = sample_pairs()
        with isolated_routine_calls(h):
            for tier, floor in enumerate(BOOSTER_FLOORS):
                for active in (False, True):
                    self.configure(tier, active)
                    for atkdef, spdspc in pairs:
                        with self.subTest(tier=tier, active=active, pair=(atkdef, spdspc)):
                            h.write8('wCurPartySpecies', species)
                            h.pyboy.register_file.D = spdspc
                            h.pyboy.register_file.E = atkdef
                            h.call_routine('FloorDVsByBooster')
                            result = h.last_call_registers['HL']
                            expected = player_dv_floor(atkdef, spdspc, floor) if active else (atkdef, spdspc)
                            self.assertEqual((result & 255, result >> 8), expected)
                            self.assertEqual(h.read8('wCurPartySpecies'), species)
            for atkdef, spdspc in pairs:
                with self.subTest(item='M_GENE', pair=(atkdef, spdspc)):
                    h.pyboy.register_file.D = spdspc
                    h.pyboy.register_file.E = atkdef
                    h.call_routine('FloorDVsMGene')
                    result = h.last_call_registers['HL']
                    self.assertEqual((result & 255, result >> 8), player_dv_floor(atkdef, spdspc, MGENE_FLOOR))

    def test_mgene_only_caps_excess_hp(self):
        h = self.harness
        h.boot_fight2(seed=17)
        with isolated_routine_calls(h):
            for hp, maximum in ((0, 150), (134, 150), (150, 150), (152, 150), (256, 255), (255, 256)):
                with self.subTest(hp=hp, maximum=maximum):
                    for field, value in (('wPartyMon1HP', hp), ('wPartyMon1MaxHP', maximum)):
                        h.write8(field, value >> 8)
                        h.write8(field, value & 255, 1)
                    base = h.address('wPartyMon1')
                    h.pyboy.register_file.D = base >> 8
                    h.pyboy.register_file.E = base & 255
                    h.call_routine('CapMGeneHP')
                    self.assertEqual(int.from_bytes(h.read_bytes('wPartyMon1HP', 2), 'big'), min(hp, maximum))
                    self.assertEqual(int.from_bytes(h.read_bytes('wPartyMon1MaxHP', 2), 'big'), maximum)

    def test_received_mon_has_every_dv_at_the_floor(self):
        """The real AddPartyMon roll, unforced: before this fix most tier 1 and 2
        Pokemon here had an HP DV under the floor."""
        h = self.harness
        h.boot_fight2(seed=17)
        species = h.read8('wPartyMon1Species')
        with isolated_routine_calls(h):
            for tier, floor in enumerate(BOOSTER_FLOORS):
                self.configure(tier)
                for attempt in range(12):
                    with self.subTest(tier=tier, attempt=attempt):
                        h.write8('wPartyCount', 0)
                        h.write8('hIsInBattle', 0)
                        h.write8('wCurPartySpecies', species)
                        h.write8('wCurEnemyLevel', 10)
                        h.write8('wMonDataLocation', 0x10)
                        h.write8('wSpawnForm', 0); h.write8('wSpawnDVSlot', 0)
                        h.call_routine('_AddPartyMon', limit=60000)
                        dvs = all_dvs(*h.read_bytes('wPartyMon1DVs', 2))
                        self.assertTrue(all(v >= floor for v in dvs), dvs)
                        self.assertGreater(h.read8('wPartyMon1Level'), 0)
                        self.assertEqual(h.read8('wCurPartySpecies'), species)

    def test_gift_sent_to_the_box_gets_the_floor_and_wild_mons_do_not(self):
        """_GivePokemon with a full party builds the box mon through
        LoadEnemyMonData outside battle. It had no DV Booster floor at all."""
        h = self.harness
        h.boot_fight2(seed=17)
        species = h.read8('wPartyMon1Species')
        with isolated_routine_calls(h):
            for tier, floor in enumerate(BOOSTER_FLOORS):
                self.configure(tier)
                for attempt in range(12):
                    with self.subTest(tier=tier, attempt=attempt):
                        h.write8('hIsInBattle', 0)
                        h.write8('wEnemyBattleStatus3', 0)
                        h.write8('wEnemyMonSpecies2', species)
                        h.write8('wSpawnDVSlot', 0)
                        h.call_routine('LoadEnemyMonData', limit=60000)
                        dvs = all_dvs(*h.read_bytes('wEnemyMonDVs', 2))
                        self.assertTrue(all(v >= floor for v in dvs), dvs)
            # Even a stale gift slot must leave a wild roll unchanged.
            seen_low = False
            for attempt in range(15):
                rolls = []
                for slot in (0, 2):
                    h.seed_rng([17, 34, 51, attempt])
                    h.write8('hIsInBattle', 1)
                    h.write8('wEnemyBattleStatus3', 0)
                    h.write8('wEnemyMonSpecies2', species)
                    h.write8('wSpawnDVSlot', slot)
                    h.call_routine('LoadEnemyMonData', limit=60000)
                    rolls.append(h.read_bytes('wEnemyMonDVs', 2))
                self.assertEqual(rolls[0], rolls[1])
                seen_low |= min(all_dvs(*rolls[0])[:4]) < BOOSTER_FLOORS[-1]
            self.assertTrue(seen_low)
            h.write8('wSpawnDVSlot', 0)
            h.write8('hIsInBattle', 0)
            self.assertEqual(h.hook_errors, [])
