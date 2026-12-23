"""Mr. Fuji's THICK CLUB CUBONE draws its own front pic (custom_functions/thick_club_pic.asm).

The mon is a CUBONE with BIT_SPECIAL_FORM, no form record, so each screen swaps
the pic into the loaded header itself. Every case records the pics the screen
really decompresses, as (bank, pointer). The stub skips the menu setup, so the
screen itself is not worth a screenshot here.
"""
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants
from test_save_header import ARTIFACTS, REPO_ROOT

SPECIES = parse_rgbds_constants(REPO_ROOT / "constants" / "pokemon_constants.asm")
IDENTITY = parse_rgbds_constants(REPO_ROOT / "constants" / "pokedex_constants.asm")
MOVES = parse_rgbds_constants(REPO_ROOT / "constants" / "move_constants.asm")
TRAINERS = parse_trainer_constants(REPO_ROOT / "constants" / "trainer_constants.asm")
SPECIAL = 1 << 3
FUSION = 1 << 1
CATCH_RATE = 7
STRUCT_LENGTH = 44


class ThickClubPicTest(unittest.TestCase):
    cgb = False

    def setUp(self):
        self.h = h = RedRogueHarness(REPO_ROOT, ARTIFACTS, cgb_mode=self.cgb)
        self.addCleanup(h.close)
        h.boot_to_lobby()
        self.pics = []
        h.register_hook("UncompressSpriteData", lambda _c: self.pics.append(
            (h.pyboy.register_file.A, h.read8("wSpriteInputPtr") | h.read8("wSpriteInputPtr", 1) << 8)))

    def seed(self, species, flags):
        """The first party mon, and wLoadedMon as an evolution leaves it."""
        h = self.h
        h.write8("wPartyCount", 1)
        h.write8("wPartySpecies", SPECIES[species])
        h.write8("wPartySpecies", 0xFF, offset=1)
        for base in ("wPartyMon1", "wLoadedMon"):
            for offset in range(STRUCT_LENGTH):
                h.write8(base, 0, offset=offset)
            h.write8(base, SPECIES[species], offset=0)
            h.write8(base, 20, offset=2)           # HP
            h.write8(base, flags, offset=CATCH_RATE)
            h.write8(base, 1, offset=8)            # POUND
            h.write8(base, 10, offset=33)          # level
            h.write8(base, 20, offset=35)          # max HP
        for offset, value in enumerate((0x82, 0x94, 0x81, 0x8E, 0x8D, 0x84, 0x50)):
            h.write8("wPartyMonNicks", value, offset=offset)
        h.write8("wFusionSecondarySpecies", SPECIES["PIDGEY"] if flags & FUSION else 0)
        h.write8("wMonDataLocation", 0)
        h.write8("hWhichPokemon", 0)

    def run_screen(self, label, pics, a=0):
        """Run a routine that waits for frames: from a WRAM stub, interrupts on.
        Stops once it has decompressed `pics` pics and the screen has settled."""
        h = self.h
        h.park_before_hijack(idle=True)
        bank, address = h.symbols.get(label)
        loaded = h.address("hLoadedROMBank") & 0xFF
        stub = [0xFB,                                   # ei
                0x3E, bank, 0xE0, loaded, 0xEA, 0x00, 0x20,
                0x3E, a, 0xCD, address & 0xFF, address >> 8,
                0x18, 0xFE]                             # jr @
        start = h.address("wEnemyMons")
        for offset, value in enumerate(stub):
            h.pyboy.memory[start + offset] = value
        self.pics.clear()
        h.pyboy.register_file.PC = start
        for _ in range(900):
            h.tick(1)
            if len(self.pics) >= pics:
                break
        h.tick(90)
        self.assertFalse(h.hook_errors, h.hook_errors)
        return list(self.pics)

    def pic(self, label):
        return self.h.symbols.get(label)

    def check_status(self, species, flags, expected):
        self.seed(species, flags)
        pics = self.run_screen("StatusScreen", len(expected))
        self.assertEqual(pics, [self.pic(label) for label in expected])

    def test_status_screen_draws_fujis_pic(self):
        self.check_status("CUBONE", SPECIAL, ["FujiCubonePicFront"])

    def test_status_screen_keeps_an_ordinary_cubone(self):
        self.check_status("CUBONE", 0, ["CubonePicFront"])

    def test_status_screen_keeps_a_special_marowak(self):
        self.check_status("MAROWAK", SPECIAL, ["MarowakPicFront"])

    def test_status_screen_keeps_a_fusions_own_pics(self):
        # The second species is staged first, then the first is drawn.
        self.check_status("CUBONE", SPECIAL | FUSION, ["PidgeyPicFront", "CubonePicFront"])

    def test_hall_of_fame_draws_both_pics_from_one_bank(self):
        self.seed("CUBONE", SPECIAL)
        self.h.write8("wHoFMonSpecies", SPECIES["CUBONE"])
        self.h.write8("wHoFPartyMonIndex", 0)
        self.h.write8("wHoFMonOrPlayer", 0)
        pics = self.run_screen("HoFShowMonOrPlayer", 2)
        self.assertEqual(pics, [self.pic("FujiCubonePicFront"), self.pic("FujiCubonePicBack")])

    def test_special_forms_page(self):
        self.h.write8("wSpecialCollected", 0xFF)
        self.h.write8("wSpecialCollected", 0xFF, offset=1)
        pics = self.run_screen("SpecialShowPage", 1, a=IDENTITY["SPECIAL_THICK_CLUB"])
        self.assertEqual(pics, [self.pic("FujiCubonePicFront")])

    def test_evolution_changes_only_the_old_pic(self):
        h = self.h
        for flags, species, expected in ((SPECIAL, "CUBONE", "FujiCubonePicFront"),
                                         (SPECIAL, "MAROWAK", "MarowakPicFront"),
                                         (0, "CUBONE", "CubonePicFront")):
            with self.subTest(flags=flags, species=species):
                self.seed("CUBONE", flags)
                h.write8("wCurSpecies", SPECIES[species])
                h.write8("wCurPartySpecies", SPECIES[species])
                h.write8("wFormContextSpecies", 0)
                self.pics.clear()
                h.park_before_hijack(idle=True)
                seen = h.call_routine("Evolution_LoadPic", limit=400000, capture=lambda _h: list(self.pics))
                self.assertEqual(seen, [self.pic(expected)])

    def press(self, button, settle=40):
        self.h.tap(button, 4)
        self.h.tick(settle)

    def test_the_swap_does_not_leak_to_the_next_mon_viewed(self):
        """Up/Down on the status screen, through the real menus."""
        h = self.h
        party = (("CUBONE", SPECIAL), ("CUBONE", 0), ("PIDGEY", 0), ("MAROWAK", SPECIAL))
        self.seed("CUBONE", SPECIAL)
        first = h.read_bytes("wPartyMon1", STRUCT_LENGTH)
        for slot, (species, flags) in enumerate(party):
            for offset, value in enumerate(first):
                h.write8("wPartyMon1", value, offset=slot * STRUCT_LENGTH + offset)
            h.write8("wPartyMon1", SPECIES[species], offset=slot * STRUCT_LENGTH)
            h.write8("wPartyMon1", flags, offset=slot * STRUCT_LENGTH + CATCH_RATE)
            h.write8("wPartySpecies", SPECIES[species], offset=slot)
            h.write8("wPartyMonNicks", 0x80 + slot, offset=slot * 11)
            h.write8("wPartyMonNicks", 0x50, offset=slot * 11 + 1)
        h.write8("wPartySpecies", 0xFF, offset=len(party))
        h.write8("wPartyCount", len(party))
        h.tick(30)
        self.press("start")
        self.press("down")
        self.press("a", 90)      # POKEMON
        self.press("a")          # the first mon's submenu
        self.pics.clear()
        self.press("a", 150)     # STATS
        for button, expected in ((None, "FujiCubonePicFront"), ("down", "CubonePicFront"),
                                 ("up", "FujiCubonePicFront"), ("down", "CubonePicFront"),
                                 ("down", "PidgeyPicFront"), ("down", "MarowakPicFront")):
            if button:
                self.pics.clear()
                self.press(button, 150)
            self.assertEqual(self.pics, [self.pic(expected)], (button, expected))
        self.assertFalse(h.hook_errors, h.hook_errors)


class ThickClubBattleTest(unittest.TestCase):
    cgb = False

    def test_stats_in_battle_leaves_both_battle_pics_alone(self):
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS, cgb_mode=self.cgb)
        self.addCleanup(h.close)
        h.inject_fight2_spec(
            [dict(species=SPECIES["CUBONE"], level=28, moves=[MOVES["BONE_CLUB"]])] * 2,
            [dict(species=SPECIES["MAGIKARP"], level=2, moves=[MOVES["SPLASH"]])],
            trainer_class=TRAINERS["COOLTRAINER_M"], ai_tier=0)
        h.boot_fight2(seed=1)
        h.write8("wPartyMon1CatchRate", SPECIAL)
        h.write8("wBattleMonCatchRate", SPECIAL)
        pics = []
        h.register_hook("UncompressSpriteData", lambda _c: pics.append(
            (h.pyboy.register_file.A, h.read8("wSpriteInputPtr") | h.read8("wSpriteInputPtr", 1) << 8)))

        def press(button, settle):
            h.tap(button, 4)
            h.tick(settle)

        def battle_pics():
            vram = h.pyboy.memory[0x9000:0x9000 + 2 * 49 * 16]  # vFrontPic, then vBackPic
            return bytes(vram)

        before = battle_pics()
        self.assertGreater(len(set(before)), 16, "no battle pics to compare")
        press("right", 40)
        press("a", 90)           # PKMN
        press("a", 40)
        press("down", 40)
        press("a", 170)          # STATS
        self.assertEqual(pics, [h.symbols.get("FujiCubonePicFront")])
        self.assertNotEqual(battle_pics(), before, "the status screen drew nothing")
        for _ in range(4):
            press("b", 90)
        self.assertEqual(pics[1:], [h.symbols.get("MagikarpPicFront")])
        self.assertEqual(battle_pics(), before)
        self.assertFalse(h.hook_errors, h.hook_errors)


if __name__ == "__main__":
    unittest.main()
