#!/usr/bin/env python3
"""The follower's own battle color on CGB (2026-12-16, custom_functions/follower_color.asm).

OBJ palette 4 holds the lead's battle color, read through rOBP0 like the player's
palette 0. Every color below is read back from palette RAM, so a builder that
never writes the palette fails, as does one that writes the dark battle shade.
Expected colors are written out, not taken from the ROM's own tables.
"""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
MONS = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
TYPES = parse_rgbds_constants(ROOT / "constants/type_constants.asm")

WHITE, BLACK = (31, 31, 31), (3, 3, 3)
YELLOW, BROWN, PURPLE = (31, 31, 0), (29, 18, 10), (25, 15, 31)
PINK = (31, 15, 18)
BLUE, CYAN = (16, 18, 31), (16, 26, 31)
TEAL = (9, 18, 19)  # PAL_SNORLAX_FOLLOWER, base Snorlax only
GHOST, TYPE_VARIANT, SPECIAL_FORM, SHINY = 1 << 0, 1 << 2, 1 << 3, 1 << 4
ENHANCED = 1 << 6
SLOT = 15


class FollowerColorBase(unittest.TestCase):
    enhanced = True
    cgb = True

    def setUp(self):
        self.h = h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=self.cgb)
        self.lead = ("HYPNO", 0)

        def fixture(_):
            self.write_lead(*self.lead)
            options = h.read8("wOptions2")
            h.write8("wOptions2", options | ENHANCED if self.enhanced else options & ~ENHANCED)

        h.register_hook("FollowerPrepareMap", fixture)
        prepared = h.hook_flag("FollowerPrepareMap")
        h.boot_debug1(MAPS["SILPH_CO_DORM"])
        for _ in range(300):
            if prepared["count"]:
                break
            h.tap("a", 1)
            h.tick(4)
        self.assertTrue(prepared["count"])
        h.tick(200)
        # Off the arrival tile, so the follower is out and drawn.
        for step in ("down", "left", "left", "up", "right", "right", "left"):
            h.move_tile(step)
            h.tick(14)
        h.tick(30)
        self.assertNotEqual(h.read8("wSprite15StateData1ImageIndex"), 0xFF, "follower not on screen")

    def tearDown(self):
        self.h.close()

    def write_lead(self, species, flags):
        h = self.h
        h.write8("wPartySpecies", MONS[species])
        h.write8("wPartyMon1Species", MONS[species])
        h.write8("wPartyMon1CatchRate", flags)

    def palette(self, index):
        mem, raw = self.h.pyboy.memory, []
        for offset in range(8):
            mem[0xFF6A] = index * 8 + offset
            raw.append(mem[0xFF6B])
        colors = [raw[i] | raw[i + 1] << 8 for i in range(0, 8, 2)]
        return [(c & 31, c >> 5 & 31, c >> 10 & 31) for c in colors]

    def follower_attributes(self):
        shadow = self.h.address("wShadowOAM")
        return {self.h.pyboy.memory[shadow + i * 4 + 3] & 7 for i in range(40)}

    def assert_follower(self, color):
        self.assertEqual(self.palette(4), [WHITE, WHITE, color, BLACK])


class EnhancedFollowerColorTest(FollowerColorBase):
    def test_map_load_colors_only_the_follower(self):
        player = self.palette(0)
        self.assert_follower(YELLOW)
        self.assertNotEqual(player[2], YELLOW)
        self.assertEqual(self.follower_attributes(), {0, 4})
        self.assertEqual(self.h.read8("wBallRarityPal", SLOT), 4)

    def test_species_ghost_and_shiny(self):
        player = self.palette(0)
        for species, flags, color in [("HYPNO", SHINY, BROWN),
                                      ("CHARIZARD", GHOST, PURPLE),
                                      ("HYPNO", GHOST | SHINY, PURPLE),  # ghost beats shiny, as in battle
                                      ("CLEFAIRY", 0, PINK),
                                      ("HYPNO", 0, YELLOW)]:
            with self.subTest(species=species, flags=flags):
                dex = self.h.read8("wPokedexNum")
                self.write_lead(species, flags)
                self.h.call_routine("FollowerResolveLeadPicture")
                self.assert_follower(color)
                self.assertEqual(self.palette(0), player)
                self.assertEqual(self.h.read8("wPokedexNum"), dex)

    def test_snorlax_walks_in_teal_and_snowlax_keeps_blue(self):
        # Base Snorlax battles in pink; its follower gets its own teal. Snowlax
        # (Ice type variant) keeps the blue it battles in, and shiny and ghost
        # keep their battle colors.
        h = self.h
        snowlax = SPECIAL_FORM | TYPE_VARIANT
        for flags, types, color in [(0, ("NORMAL", "NORMAL"), TEAL),
                                    (SHINY, ("NORMAL", "NORMAL"), CYAN),
                                    (GHOST, ("NORMAL", "NORMAL"), PURPLE),
                                    (snowlax, ("ICE", "ICE"), BLUE),
                                    (snowlax | SHINY, ("ICE", "ICE"), BLUE),
                                    (0, ("NORMAL", "NORMAL"), TEAL)]:
            with self.subTest(flags=flags):
                dex = h.read8("wPokedexNum")
                self.write_lead("SNORLAX", flags)
                h.write8("wPartyMon1Type1", TYPES[types[0]])
                h.write8("wPartyMon1Type2", TYPES[types[1]])
                h.call_routine("FollowerResolveLeadPicture")
                self.assert_follower(color)
                self.assertEqual(h.read8("wPokedexNum"), dex)
        # Another pink species keeps its battle pink.
        self.write_lead("CLEFAIRY", 0)
        h.call_routine("FollowerResolveLeadPicture")
        self.assert_follower(PINK)

    def test_sheet_shading(self):
        # A sheet whose body is the light shade wears the battle color there, and
        # the palette's darker color on the details (2026-12-24). A few white
        # bodies only take the darker details. The rest stay white + battle color.
        orange, dark_brown = (28, 14, 0), (17, 9, 5)
        light = [("PIKACHU", 0, YELLOW, orange), ("RAICHU", 0, YELLOW, orange),
                 ("DIGLETT", 0, BROWN, dark_brown), ("DUGTRIO", 0, BROWN, dark_brown),
                 ("JIGGLYPUFF", 0, PINK, (31, 0, 6)), ("DROWZEE", 0, YELLOW, orange),
                 ("SHUCKLE", 0, YELLOW, orange), ("HITMONCHAN", 0, BROWN, dark_brown),
                 ("LICKITUNG", 0, PINK, (31, 0, 6)), ("LICKILICKY", 0, PINK, (31, 0, 6)),
                 ("DRAGONITE", 0, BROWN, dark_brown), ("ZAPDOS", 0, YELLOW, orange),
                 ("PIKACHU", SHINY, BROWN, dark_brown)]
        body = [("MEOWTH", 0, WHITE, orange), ("ELECTRODE", 0, WHITE, (31, 0, 0)),
                ("MEWTWO", 0, WHITE, (11, 5, 14)), ("PIDGEY", 0, WHITE, dark_brown)]
        same = [("ARCANINE", 0, WHITE, (31, 17, 0)), ("CLEFAIRY", 0, WHITE, PINK),
                ("PIKACHU", GHOST, WHITE, PURPLE),  # the ghost sheet, not Pikachu's
                ("SNORLAX", 0, WHITE, TEAL), ("HYPNO", 0, WHITE, YELLOW)]
        for species, flags, first, second in light + body + same:
            with self.subTest(species=species, flags=flags):
                self.write_lead(species, flags)
                self.h.call_routine("FollowerResolveLeadPicture")
                self.assertEqual(self.palette(4), [WHITE, first, second, BLACK])

    def test_white_out_leaves_no_silhouette(self):
        # Pikachu's light shade is yellow, but a white screen must be all white.
        h = self.h
        self.lead = ("PIKACHU", 0)
        self.write_lead(*self.lead)
        h.call_routine("FollowerResolveLeadPicture")
        normal = self.palette(4)
        self.assertEqual(normal[1], YELLOW)
        h.park_before_hijack(idle=True)
        self.assertEqual(h.call_routine("GBPalWhiteOut", capture=lambda _: self.palette(4)), [WHITE] * 4)
        h.park_before_hijack(idle=True)
        self.assertEqual(h.call_routine("GBPalNormal", capture=lambda _: self.palette(4)), normal)

    def test_white_out_then_normal_restores_follower(self):
        # GBPalNormal changes OBP0 but leaves OBP1 white. Inspect each return
        # before the main loop gets a chance to repair a stale OBJ 4.
        def rows(h):
            return self.palette(0), self.palette(4)

        normal = rows(self.h)
        white = [WHITE] * 4
        self.h.park_before_hijack(idle=True)
        self.assertEqual(self.h.call_routine("GBPalWhiteOut", capture=rows), (white, white))
        self.h.park_before_hijack(idle=True)
        if self.enhanced:
            self.assertEqual(rows(self.h), (white, white), "main loop already restored colors")
        self.assertEqual(self.h.call_routine("GBPalNormal", capture=rows), normal)
        self.h.tick(90)
        self.assertEqual(rows(self.h), normal)

    def test_obp0_only_updates_follower(self):
        h = self.h
        h.park_before_hijack(idle=True)
        h.pyboy.memory[0xFF48] = 0  # rOBP0, no background or OBP1 change
        rows = h.call_routine("UpdateGBCPal_OBP0", capture=lambda _: (self.palette(0), self.palette(4)))
        self.assertEqual(rows, ([WHITE] * 4, [WHITE] * 4))

    def test_no_conscious_lead_clears_color(self):
        h = self.h
        h.park_before_hijack(idle=True)
        h.write8("wPartyCount", 1)
        h.write8("wPartyMon1HP", 0)
        h.write8("wPartyMon1HP", 0, 1)
        h.call_routine("FollowerResolveLeadPicture")
        self.assertEqual(h.read8("wFollowerColor"), 0)
        self.assertEqual(h.read8("wBallRarityPal", SLOT), 0)

    def test_fainted_lead_hands_the_color_on_and_healing_takes_it_back(self):
        h = self.h
        h.write8("wPartyCount", 2)
        h.write8("wPartySpecies", MONS["CHARIZARD"], 1)
        h.write8("wPartyMon2Species", MONS["CHARIZARD"])
        h.write8("wPartyMon2CatchRate", GHOST)
        h.write8("wPartyMon2HP", 0)
        h.write8("wPartyMon2HP", 9, 1)
        hp = h.read8("wPartyMon1HP"), h.read8("wPartyMon1HP", 1)
        h.write8("wPartyMon1HP", 0)
        h.write8("wPartyMon1HP", 0, 1)
        h.call_routine("FollowerPrepareAfterBattle")
        self.assert_follower(PURPLE)
        h.write8("wPartyMon1HP", hp[0])
        h.write8("wPartyMon1HP", hp[1], 1)
        h.call_routine("FollowerRefreshAfterHeal")
        self.assert_follower(YELLOW)

    def test_party_menu_lead_change(self):
        # Through the real START menu: the party menu loads its own palettes, and
        # closing it must bring back the new lead's color.
        h = self.h
        party = h.hook_flag("DisplayPartyMenu")
        h.tap("start")
        h.tick(40)
        for _ in range(8):
            h.tap("a")
            h.tick(60)
            if party["count"]:
                break
            h.tap("b")
            h.tick(40)
            h.tap("start")
            h.tick(40)
            h.tap("down")
            h.tick(10)
        self.assertTrue(party["count"], "party menu never opened")
        h.tick(60)
        self.lead = ("CHARIZARD", GHOST)  # the FollowerPrepareMap fixture writes it on the way out
        self.write_lead(*self.lead)
        for _ in range(4):
            h.tap("b")
            h.tick(60)
        self.assertEqual(h.read8("wFontLoaded") & 1, 0, "still in a menu")
        self.assert_follower(PURPLE)
        self.assertIn(4, self.follower_attributes())

    def test_door_fade_keeps_step_with_the_player(self):
        h, trace = self.h, []

        def frames(count):
            for _ in range(count):
                h.tick(1)
                trace.append((self.palette(0)[2], self.palette(4)[2], h.read8("hCurMap")))

        start = h.read8("hCurMap")
        x, y = h.read8("wXCoord"), h.read8("wYCoord")
        for step in ["right"] * (4 - x) + ["down"] * (9 - y):
            h.pyboy.button_press(step)
            frames(20)
            h.pyboy.button_release(step)
            frames(4)
        frames(200)
        self.assertNotEqual(trace[-1][2], start, "never left the room")

        def changes(which):
            return [i for i in range(1, len(trace)) if trace[i][which] != trace[i - 1][which]]

        player, follower = changes(0), changes(1)
        self.assertGreater(len(follower), 10)
        self.assertEqual((follower[0], follower[-1]), (player[0], player[-1]))
        dark = player[len(player) // 2]
        red, green, blue = trace[dark][1]
        self.assertTrue(blue < red < 31 and red == green, f"not a darker yellow mid-fade: {trace[dark][1]}")
        self.assert_follower(YELLOW)

    def test_follower_turned_off_clears_the_color(self):
        h = self.h
        bit = parse_rgbds_constants(ROOT / "constants/ram_constants.asm")["BIT_FOLLOWER_DISABLED"]
        h.write8("wOptions2", h.read8("wOptions2") | 1 << bit)
        h.call_routine("FollowerPrepareMap")
        self.assertEqual(h.read8("wFollowerColor"), 0)
        h.call_routine("RefreshBallRarityCache")
        self.assertEqual(h.read8("wBallRarityPal", SLOT), 0)

    def test_ball_refresh_keeps_the_follower_color(self):
        self.h.call_routine("RefreshBallRarityCache")
        self.assertEqual(self.h.read8("wBallRarityPal", SLOT), 4)


class PlainFollowerColorTest(EnhancedFollowerColorTest):
    enhanced = False

    def test_map_load_colors_only_the_follower(self):
        self.assert_follower(YELLOW)
        self.assertEqual(self.follower_attributes(), {0, 4})


class DarkCaveFollowerColorTest(FollowerColorBase):
    def test_dark_base_set_keeps_the_dark_row(self):
        h = self.h
        h.write8("wEnhBasePalSet", 2)  # ENH_BASE_DARK
        self.write_lead("CHARIZARD", GHOST)
        h.call_routine("FollowerResolveLeadPicture")
        color = self.palette(4)[2]
        self.assertNotIn(color, (PURPLE, YELLOW))
        self.assertLess(max(color), 20, "the follower glows in the dark")


class BattleKeepsItsPalettesTest(unittest.TestCase):
    def test_follower_color_does_not_reach_battle(self):
        def battle(color):
            h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=True)
            try:
                def fixture(_):
                    for i in range(3):
                        h.write8("wFollowerColor", color, i)  # and wMapMonColors
                h.register_hook("_RunPaletteCommand", fixture)
                h.boot_fight2(seed=7)
                h.tick(240)
                self.assertNotEqual(h.read8("hIsInBattle"), 0)
                mem, out = h.pyboy.memory, []
                for i in range(64):
                    mem[0xFF6A] = i
                    out.append(mem[0xFF6B])
                return out
            finally:
                h.close()

        self.assertEqual(battle(0x14), battle(0))


if __name__ == "__main__":
    unittest.main()
