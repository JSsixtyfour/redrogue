#!/usr/bin/env python3
"""Forms that share an overworld sheet (2026-10-27).

PCGetDedicatedPokemonSprite resolves a form through its .formSprites
list (Galarian Mr. Mime -> the Mr. Mime sheet), then its .anyFormSprites
list, whose species (Rattata, Raticate, Sandshrew, Sandslash, Charizard, Clefairy, Raichu, Grimer, Muk, Mewtwo) use their sheet for every form. Every unlisted form keeps the category
fallback. Driven through FollowerResolveLeadPicture so the follower's
catch-rate bits -> form index normalisation is measured too.
"""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants


ROOT = Path(__file__).resolve().parents[2]
SPECIES = parse_rgbds_constants(ROOT / 'constants/pokemon_constants.asm')
SPRITES = parse_rgbds_constants(ROOT / 'constants/sprite_constants.asm')
FORM_1 = 0b00100000      # MON_CATCH_RATE bits 5-6 = form 1
FUSION = 1 << 1
SPECIAL_FORM = 1 << 3


class FormOverworldSpritesTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.h = RedRogueHarness(ROOT, ROOT / 'tools/pyboy_smoke/artifacts')
        cls.h.boot_to_lobby()

    @classmethod
    def tearDownClass(cls):
        cls.h.close()

    def run_direct(self, label, **regs_in):
        """Run one routine to its `ret` through a `jr @` stub with IE masked
        (reference_pyboy_direct_stub_executor); returns A, D, E and carry."""
        h = self.h
        regs, mem = h.pyboy.register_file, h.pyboy.memory
        stub = h.address('wStringBuffer') + 16
        mem[stub], mem[stub + 1] = 0x18, 0xFE  # jr @
        mem[0xFFFF] = 0
        bank, addr = h.symbols.get(label)
        h.write8('hLoadedROMBank', bank)
        mem[0x2000] = bank
        sp = (regs.SP - 2) & 0xFFFF
        mem[sp], mem[sp + 1] = stub & 0xFF, stub >> 8
        regs.SP = sp
        for name, value in regs_in.items():
            setattr(regs, name, value)
        regs.PC = addr
        for _ in range(20):
            h.pyboy.tick()
            if regs.PC == stub:
                break
        self.assertEqual(regs.PC, stub, f'{label} did not return')
        self.assertEqual(regs.SP, (sp + 2) & 0xFFFF, f'{label} unbalanced the stack')
        out = {name: getattr(regs, name) for name in ('A', 'D', 'E')}
        out['carry'] = bool(regs.F & 0x10)
        return out

    def follower_picture(self, species, catch_rate_bits):
        h = self.h
        h.write8('wPartyCount', 1)
        h.write8('wPartySpecies', SPECIES[species])
        h.write8('wPartySpecies', 0xFF, offset=1)
        h.write8('wPartyMon1HP', 0)
        h.write8('wPartyMon1HP', 50, offset=1)
        h.write8('wPartyMon1CatchRate', catch_rate_bits)
        return self.run_direct('FollowerResolveLeadPicture')

    def test_follower_form_sheets(self):
        cases = [
            ('MR_MIME', 0, 'SPRITE_MR_MIME'),
            ('MR_MIME', FORM_1, 'SPRITE_MR_MIME'),       # Galarian Mr. Mime
            ('MR_RIME', 0, 'SPRITE_MR_MIME'),
            ('MEWTWO', 0, 'SPRITE_MEWTWO'),
            ('MEWTWO', FORM_1, 'SPRITE_MEWTWO'),
            ('MR_MIME', FORM_1 | SPECIAL_FORM, 'SPRITE_MR_MIME'),  # keeps the regional sheet
            ('MR_MIME', FUSION, None),                   # fusion: fallback
            ('DROWZEE', 0, 'SPRITE_DROWZEE'),            # own sheet
            ('DROWZEE', FUSION, 'SPRITE_GENERIC_MONGOOSE'),  # fusion: category
            ('BUTTERFREE', 0, 'SPRITE_BUTTERFREE'),
            ('BUTTERFREE', SPECIAL_FORM, 'SPRITE_BUTTERFREE'),  # Pink Butterfree
            ('BUTTERFREE', FUSION | SPECIAL_FORM, 'SPRITE_MONSTER'),  # fusion still takes precedence
            ('CUBONE', SPECIAL_FORM, 'SPRITE_CUBONE'),
            ('MACHOP', SPECIAL_FORM, 'SPRITE_MACHOP'),
            ('HITMONLEE', SPECIAL_FORM, 'SPRITE_HITMONLEE'),
            ('HITMONCHAN', SPECIAL_FORM, 'SPRITE_HITMONCHAN'),
            ('NIDORAN_F', SPECIAL_FORM, 'SPRITE_NIDORAN_F'),
            ('NIDORINA', SPECIAL_FORM, 'SPRITE_NIDORAN_F'),
            ('PSYDUCK', SPECIAL_FORM | (1 << 2), 'SPRITE_PSYDUCK'),  # Psychic type variant
            ('FARFETCHD', 0, None),                      # no sheet at all
            ('EXEGGUTOR', FORM_1, None),                 # unlisted form (Alolan): fallback
            ('EXEGGUTOR', 0, 'SPRITE_EXEGGUTOR'),        # 2026-12-14 base-only sheets
            ('EEVEE', 0, 'SPRITE_EEVEE'),
            ('SCYTHER', 0, 'SPRITE_SCYTHER'),
        ]
        for species, bits, sprite in cases:
            with self.subTest(species=species, bits=bits):
                out = self.follower_picture(species, bits)
                self.assertTrue(out['carry'])
                if sprite is None:
                    self.assertNotIn(out['E'], (SPRITES['SPRITE_MR_MIME'], SPRITES['SPRITE_MEWTWO']))
                else:
                    self.assertEqual(out['E'], SPRITES[sprite])

    def test_ghost_variant_follows_as_the_generic_ghost(self):
        # 2026-12-16: MON_CATCH_RATE bit 0 (a Cemetery ghost) wins over the
        # species' own sheet, its form and its category, for the follower only.
        # Type (bit 2) and shiny (bit 4) flags still change nothing.
        for species, bits in [('CHARIZARD', 0), ('PIDGEY', 0), ('FARFETCHD', 0),
                              ('MR_MIME', FORM_1), ('KABUTOPS', 0b01100000), ('KABUTOPS', 0),
                              ('RATTATA', 0b00000010), ('SNORLAX', 0b00010100)]:
            with self.subTest(species=species, bits=bits):
                plain = self.follower_picture(species, bits)
                self.assertTrue(plain['carry'])
                self.assertNotEqual(plain['E'], SPRITES['SPRITE_GENERIC_GHOST'])
                ghost = self.follower_picture(species, bits | 1)
                self.assertTrue(ghost['carry'])
                # 2026-12-18: a ghost Kabutops has its own sheet, every form included.
                # Native Ghost types are never flagged (the Cemetery rerolls them).
                expected = 'SPRITE_FOSSIL_KABUTOPS' if species == 'KABUTOPS' else 'SPRITE_GENERIC_GHOST'
                self.assertEqual(ghost['E'], SPRITES[expected])

    def test_lookup_takes_a_form_index(self):
        # The cave/boss encoding: D = wRoguePokemonForm1's plain form index.
        for species, form, sprite in [('MR_MIME', 1, 'SPRITE_MR_MIME'),
                                      ('MEWTWO', 0, 'SPRITE_MEWTWO'),
                                      ('MEWTWO', 1, 'SPRITE_MEWTWO'),
                                      ('MR_MIME', 2, None),
                                      ('MR_MIME', 0xFF, None)]:
            with self.subTest(species=species, form=form):
                out = self.run_direct('PCGetDedicatedPokemonSprite', D=form, E=SPECIES[species])
                if sprite is None:
                    self.assertFalse(out['carry'])
                    self.assertEqual(out['E'], SPECIES[species])
                else:
                    self.assertTrue(out['carry'])
                    self.assertEqual(out['E'], SPRITES[sprite])

    def test_rattata_family_sheets_cover_every_form(self):
        # .anyFormSprites (2026-11-30): base, Alolan, special and fused Rattata
        # and Raticate all show their own sheet, as a follower and as a boss.
        # Sandshrew and Sandslash joined the list 2026-12-07.
        for species, sprite in [('RATTATA', 'SPRITE_RATTATA'),
                                ('RATICATE', 'SPRITE_RATICATE'),
                                ('SANDSHREW', 'SPRITE_SANDSHREW'),
                                ('SANDSLASH', 'SPRITE_SANDSLASH'),
                                ('CHARIZARD', 'SPRITE_CHARIZARD'),
                                ('CLEFAIRY', 'SPRITE_CLEFAIRY'),
                                ('RAICHU', 'SPRITE_RAICHU'),  # 2026-12-13, Alolan included
                                ('GRIMER', 'SPRITE_GRIMER'),  # 2026-12-14, Alolan included
                                ('MUK', 'SPRITE_MUK'),
                                ('MEWTWO', 'SPRITE_MEWTWO'),  # 2026-12-15, Armored included
                                ('MEW', 'SPRITE_MEW'),  # 2026-12-17
                                ('JIGGLYPUFF', 'SPRITE_JIGGLYPUFF'),  # Scream Tail included
                                ('SHUCKLE', 'SPRITE_SHUCKLE'),
                                ('KABUTOPS', 'SPRITE_KABUTOPS'),  # 2026-12-18
                                ('HAUNTER', 'SPRITE_HAUNTER'),  # 2026-12-18
                                ('DIGLETT', 'SPRITE_DIGLETT'),  # 2026-12-20
                                ('DUGTRIO', 'SPRITE_DUGTRIO'),
                                ('GASTLY', 'SPRITE_GASTLY'),  # 2026-12-22
                                ('LUGIA', 'SPRITE_LUGIA'),
                                ('VOLTORB', 'SPRITE_VOLTORB'),  # Hisuian included
                                ('ELECTRODE', 'SPRITE_ELECTRODE'),
                                ('MEOWTH', 'SPRITE_MEOWTH'),  # 2026-12-22, Alolan and Galarian included
                                ('MAGNEMITE', 'SPRITE_MAGNEMITE'),
                                ('MAGNETON', 'SPRITE_MAGNETON'),  # Sandy Shocks included
                                ('PARASECT', 'SPRITE_PARASECT'),
                                ('MAGNEZONE', 'SPRITE_MAGNETON'),  # family share
                                ('JYNX', 'SPRITE_JYNX'),
                                ('BULBASAUR', 'SPRITE_BULBASAUR'),  # 2026-12-22, one sheet per line
                                ('ODDISH', 'SPRITE_ODDISH'),
                                ('IVYSAUR', 'SPRITE_BULBASAUR'),
                                ('VENUSAUR', 'SPRITE_BULBASAUR'),
                                ('GLOOM', 'SPRITE_ODDISH'),
                                ('VILEPLUME', 'SPRITE_ODDISH'),
                                ('BELLOSSOM', 'SPRITE_ODDISH'),
                                ('BELLSPROUT', 'SPRITE_BELLSPROUT'),  # 2026-12-23
                                ('PINSIR', 'SPRITE_PINSIR'),
                                ('POLIWAG', 'SPRITE_POLIWAG'),
                                ('POLIWHIRL', 'SPRITE_POLIWAG'),  # shares Poliwag's sheet
                                ('POLITOED', 'SPRITE_POLIWAG'),
                                ('CHARMANDER', 'SPRITE_CHARMANDER'),  # 2026-12-24
                                ('CHARMELEON', 'SPRITE_CHARMANDER'),  # shares Charmander's sheet
                                ('SQUIRTLE', 'SPRITE_SQUIRTLE'),  # 2026-12-26, one sheet for the line
                                ('WARTORTLE', 'SPRITE_SQUIRTLE'),
                                ('BLASTOISE', 'SPRITE_SQUIRTLE'),
                                ('POLIWRATH', 'SPRITE_POLIWRATH'),  # 2026-12-26
                                ('MACHOKE', 'SPRITE_MACHOKE'),  # 2026-12-26, shared by Machamp
                                ('MACHAMP', 'SPRITE_MACHOKE'),
                                ('PIDGEOT', 'SPRITE_PIDGEOT'),  # 2026-12-26
                                ('KRABBY', 'SPRITE_KRABBY'),  # 2026-12-27
                                ('KINGLER', 'SPRITE_KINGLER')]:
            for bits in (0, FORM_1, FORM_1 | 0b00001000, 0b00000010, 0b00001000):
                with self.subTest(species=species, follower_bits=bits):
                    out = self.follower_picture(species, bits)
                    self.assertTrue(out['carry'])
                    self.assertEqual(out['E'], SPRITES[sprite])
            for form in (0, 1, 2, 0xFF):
                with self.subTest(species=species, form=form):
                    out = self.run_direct('PCGetDedicatedPokemonSprite', D=form, E=SPECIES[species])
                    self.assertTrue(out['carry'])
                    self.assertEqual(out['E'], SPRITES[sprite])
                    out = self.run_direct('PCGetSpeciesOWSprite', D=form, E=SPECIES[species])
                    self.assertEqual(out['E'], SPRITES[sprite])

    def test_stand_in_assignments(self):
        # 2026-12-07 stand-in review: species categories and form overrides,
        # checked on the boss path (form index in D) and the follower path
        # (form index in catch-rate bits 5-6).
        cases = [
            ('POLIWAG', 0, 'SPRITE_POLIWAG'),     # own sheet 2026-12-23 (was MONSTER)
            ('POLIWHIRL', 0, 'SPRITE_POLIWAG'),
            ('POLITOED', 0, 'SPRITE_POLIWAG'),
            ('POLIWRATH', 0, 'SPRITE_POLIWRATH'), # own sheet 2026-12-26 (was MONSTER)
            ('SEADRA', 0, 'SPRITE_SEEL'),
            ('TENTACRUEL', 0, 'SPRITE_SEEL'),
            ('KRABBY', 0, 'SPRITE_KRABBY'),       # own sheet 2026-12-27 (was MONSTER)
            ('FARFETCHD', 0, 'SPRITE_BIRD'),
            ('FARFETCHD', 1, 'SPRITE_BIRD'),      # Galarian Farfetch'd follows its base
            ('SLOWBRO', 0, 'SPRITE_MONSTER'),
            ('SLOWBRO', 1, 'SPRITE_MONSTER'),     # Galarian Slowbro follows its base
            ('NATU', 0, 'SPRITE_BIRD'),
            ('SLOWPOKE', 1, 'SPRITE_SLOWPOKE'),   # Galarian Slowpoke
            ('VAPOREON', 0, 'SPRITE_GENERIC_QUAD2'), # quadruped party icon
            ('VAPOREON', 1, 'SPRITE_GENERIC_QUAD2'), # Glaceon follows its base
            ('VAPOREON', 2, 'SPRITE_GENERIC_QUAD2'), # Sylveon follows its base
            ('QWILFISH', 0, 'SPRITE_SEEL'),
            ('QWILFISH', 1, 'SPRITE_SEEL'),       # Hisuian Qwilfish follows its base
            ('QWILFISH', 2, 'SPRITE_SEEL'),       # Overqwil follows its base
            ('TENTACOOL', 0, 'SPRITE_SEEL'),
            ('TENTACOOL', 1, 'SPRITE_MONSTER'),   # Toedscool
            ('TENTACRUEL', 1, 'SPRITE_MONSTER'),  # Toedscruel
            ('VULPIX', 0, 'SPRITE_GENERIC_QUAD2'),
            ('VULPIX', 1, 'SPRITE_GENERIC_QUAD2'),        # Alolan Vulpix
            ('NINETALES', 1, 'SPRITE_GENERIC_QUAD2'),     # Alolan Ninetales
            ('DRAGONAIR', 0, 'SPRITE_DRAGONAIR'),  # own no-flip sheet 2026-12-09 (was MONSTER)
            ('KINGDRA', 0, 'SPRITE_SEEL'),
            ('MAGIKARP', 0, 'SPRITE_MAGIKARP'),    # own no-flip sheet 2026-12-09 (was SEEL)
            ('CHINCHOU', 0, 'SPRITE_SEEL'),
            ('LANTURN', 0, 'SPRITE_SEEL'),
            ('REMORAID', 0, 'SPRITE_SEEL'),
            ('MANTINE', 0, 'SPRITE_SEEL'),
            ('CORSOLA', 0, 'SPRITE_SEEL'),
            ('CLOYSTER', 0, 'SPRITE_MONSTER'),    # unchanged
            ('HOPPIP', 0, 'SPRITE_FAIRY'),        # kept fairy over the generic plant sheet
            ('SKIPLOOM', 0, 'SPRITE_FAIRY'),
            ('JUMPLUFF', 0, 'SPRITE_FAIRY'),
            ('TOGEPI', 0, 'SPRITE_FAIRY'),
            ('TOGETIC', 0, 'SPRITE_FAIRY'),
            ('CELEBI', 0, 'SPRITE_FAIRY'),
            ('HO_OH', 0, 'SPRITE_BIRD'),          # shares Celebi's byte
            ('SIRFETCHD', 0, 'SPRITE_BIRD'),      # shares Magnezone's byte
            # 2026-12-09 generic sheets; dedicated sheets still win over them.
            ('BULBASAUR', 0, 'SPRITE_BULBASAUR'),  # own sheet 2026-12-22
            ('BELLSPROUT', 0, 'SPRITE_BELLSPROUT'),  # own sheet 2026-12-23
            ('WEEPINBELL', 0, 'SPRITE_GENERIC_PLANT'),  # not part of Bellsprout's sheet
            ('VICTREEBEL', 0, 'SPRITE_GENERIC_PLANT'),
            ('CATERPIE', 0, 'SPRITE_GENERIC_BUG'),
            ('ARCANINE', 0, 'SPRITE_GENERIC_QUAD2'),
            ('SCIZOR', 0, 'SPRITE_SCYTHER'),
            ('KLEAVOR', 0, 'SPRITE_SCYTHER'),
            # 2026-12-14 canid/feline sheet, and the byte partners of its rows.
            ('NINETALES', 0, 'SPRITE_GENERIC_QUAD2'),
            ('GROWLITHE', 0, 'SPRITE_GENERIC_QUAD2'),
            ('GROWLITHE', 1, 'SPRITE_GENERIC_QUAD2'),
            ('ARCANINE', 1, 'SPRITE_GENERIC_QUAD2'),
            ('PERSIAN', 0, 'SPRITE_GENERIC_QUAD2'),
            ('PERSIAN', 1, 'SPRITE_GENERIC_QUAD2'),
            ('JOLTEON', 0, 'SPRITE_GENERIC_QUAD2'),
            ('JOLTEON', 1, 'SPRITE_GENERIC_QUAD2'),
            ('JOLTEON', 2, 'SPRITE_GENERIC_QUAD2'),
            ('FLAREON', 0, 'SPRITE_GENERIC_QUAD2'),
            ('FLAREON', 1, 'SPRITE_GENERIC_QUAD2'),
            ('HOUNDOUR', 0, 'SPRITE_GENERIC_QUAD2'),
            ('HOUNDOOM', 0, 'SPRITE_GENERIC_QUAD2'),
            ('RAIKOU', 0, 'SPRITE_GENERIC_QUAD2'),
            ('ENTEI', 0, 'SPRITE_GENERIC_QUAD2'),
            ('SUICUNE', 0, 'SPRITE_GENERIC_QUAD2'),
            ('NOCTOWL', 0, 'SPRITE_BIRD'),
            ('PIKACHU', 0, 'SPRITE_PIKACHU'),
            ('WIGGLYTUFF', 0, 'SPRITE_FAIRY'),
            ('WEEZING', 0, 'SPRITE_MONSTER'),
            ('SKARMORY', 0, 'SPRITE_BIRD'),
            ('STANTLER', 0, 'SPRITE_GENERIC_QUAD'),
            # 2026-12-15 bat, serpent and mongoose sheets, then byte partners.
            ('ZUBAT', 0, 'SPRITE_GENERIC_BAT'),
            ('GOLBAT', 0, 'SPRITE_GENERIC_BAT'),
            ('CROBAT', 0, 'SPRITE_GENERIC_BAT'),
            ('GLIGAR', 0, 'SPRITE_GENERIC_BAT'),
            ('EKANS', 0, 'SPRITE_GENERIC_SERPENT'),
            ('ARBOK', 0, 'SPRITE_GENERIC_SERPENT'),
            ('ONIX', 0, 'SPRITE_GENERIC_SERPENT'),
            ('GYARADOS', 0, 'SPRITE_GENERIC_SERPENT'),
            ('DUNSPARCE', 0, 'SPRITE_GENERIC_SERPENT'),
            ('STEELIX', 0, 'SPRITE_GENERIC_SERPENT'),
            ('SLUGMA', 0, 'SPRITE_GENERIC_SERPENT'),
            ('MANKEY', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('PRIMEAPE', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('ANNIHILAPE', 0, 'SPRITE_GENERIC_GHOST'),       # 2026-12-16 (was MONGOOSE)
            ('MEOWTH', 0, 'SPRITE_MEOWTH'),                # own sheet 2026-12-22 (was MONGOOSE)
            ('ELECTABUZZ', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('ELECTIVIRE', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('ABRA', 0, 'SPRITE_MONSTER'),
            ('KADABRA', 0, 'SPRITE_MONSTER'),
            ('ALAKAZAM', 0, 'SPRITE_MONSTER'),
            # 2026-12-16 own sheets, and the generic ghost for native Ghost types.
            ('HYPNO', 0, 'SPRITE_HYPNO'),
            ('LICKITUNG', 0, 'SPRITE_LICKITUNG'),
            ('GASTLY', 0, 'SPRITE_GASTLY'),                # own sheet 2026-12-22
            ('MISDREAVUS', 0, 'SPRITE_GENERIC_GHOST'),
            ('MISMAGIUS', 0, 'SPRITE_GENERIC_GHOST'),
            ('MAROWAK', 1, 'SPRITE_GENERIC_GHOST'),          # Alolan Marowak
            ('GENGAR', 0, 'SPRITE_GENGAR'),                # its own sheet still wins
            ('CYNDAQUIL', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('QUILAVA', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('TYPHLOSION', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('SENTRET', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('FURRET', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('AIPOM', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('SNUBBULL', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('GRANBULL', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('TEDDIURSA', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('URSARING', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('SNEASEL', 0, 'SPRITE_MONSTER'),
            ('WEAVILE', 0, 'SPRITE_MONSTER'),
            ('MILTANK', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('MARILL', 0, 'SPRITE_FAIRY'),
            ('AZUMARILL', 0, 'SPRITE_FAIRY'),
            ('MAREEP', 0, 'SPRITE_GENERIC_QUAD'),
            ('FLAAFFY', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('AMPHAROS', 0, 'SPRITE_GENERIC_MONGOOSE'),
            ('MEOWTH', 1, 'SPRITE_MEOWTH'),                # Alolan, own sheet 2026-12-22
            ('MEOWTH', 2, 'SPRITE_MEOWTH'),                # Galarian
            ('PERSIAN', 2, 'SPRITE_GENERIC_MONGOOSE'),
            ('URSARING', 1, 'SPRITE_GENERIC_QUAD'),
            ('MEW', 0, 'SPRITE_MEW'),                # own sheet 2026-12-17 (was MONGOOSE)
            ('CHANSEY', 0, 'SPRITE_CHANSEY'),
            ('SEEL', 0, 'SPRITE_SEEL'),
            ('DUGTRIO', 0, 'SPRITE_DUGTRIO'),     # own no-flip sheet 2026-12-20 (was MONSTER)
            ('HOOTHOOT', 0, 'SPRITE_BIRD'),
            ('PIDGEOTTO', 0, 'SPRITE_PIDGEY'),     # shares Pidgey's sheet 2026-12-26
            ('HAUNTER', 0, 'SPRITE_HAUNTER'),          # own sheet 2026-12-18
            ('MAROWAK', 0, 'SPRITE_MONSTER'),
            ('SUDOWOODO', 0, 'SPRITE_MONSTER'),
            ('MAMOSWINE', 0, 'SPRITE_GENERIC_QUAD'),
            ('HERACROSS', 0, 'SPRITE_GENERIC_BUG'),
            ('MAGCARGO', 0, 'SPRITE_MONSTER'),
            ('HITMONTOP', 0, 'SPRITE_MONSTER'),
            ('LICKILICKY', 0, 'SPRITE_LICKITUNG'),   # family share 2026-12-16
            ('MAGMORTAR', 0, 'SPRITE_MONSTER'),
            ('CHARMANDER', 0, 'SPRITE_CHARMANDER'), # own sheet 2026-12-24 (was MONSTER)
            ('BUTTERFREE', 0, 'SPRITE_BUTTERFREE'),
            ('RATTATA', 0, 'SPRITE_RATTATA'),
            ('SLOWPOKE', 0, 'SPRITE_SLOWPOKE'),
            ('CUBONE', 0, 'SPRITE_CUBONE'),
            ('CHARIZARD', 0, 'SPRITE_CHARIZARD'),
        ]
        for species, form, sprite in cases:
            with self.subTest(species=species, form=form, path='boss'):
                out = self.run_direct('PCGetSpeciesOWSprite', D=form, E=SPECIES[species])
                self.assertEqual(out['E'], SPRITES[sprite])
            with self.subTest(species=species, form=form, path='follower'):
                out = self.follower_picture(species, form << 5)
                self.assertTrue(out['carry'])
                self.assertEqual(out['E'], SPRITES[sprite])

    def test_consumer_specific_stand_ins(self):
        # Poke Ball and Chansey categories: bosses show the Poke Ball / Chansey,
        # followers show the Voltorb doll for the ball and Chansey for Chansey.
        cases = [
            # The Magnemite line has its own sheets since 2026-12-22.
            ('BLISSEY', 0, 'SPRITE_CHANSEY', 'SPRITE_CHANSEY'),
        ]
        for species, form, boss, follower in cases:
            with self.subTest(species=species, form=form, path='boss'):
                out = self.run_direct('PCGetSpeciesOWSprite', D=form, E=SPECIES[species])
                self.assertEqual(out['E'], SPRITES[boss])
            with self.subTest(species=species, form=form, path='follower'):
                out = self.follower_picture(species, form << 5)
                self.assertTrue(out['carry'])
                self.assertEqual(out['E'], SPRITES[follower])

    def test_mewtwo_encounter_picture_uses_its_own_sheet(self):
        for form in (0, 1):
            with self.subTest(form=form):
                out = self.run_direct('PCGetSpeciesOWSprite', D=form, E=SPECIES['MEWTWO'])
                self.assertEqual(out['E'], SPRITES['SPRITE_MEWTWO'])


if __name__ == '__main__':
    unittest.main()
