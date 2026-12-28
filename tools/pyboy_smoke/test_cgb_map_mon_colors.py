#!/usr/bin/env python3
"""Wild Pokemon standing in a procedural stage wear their battle colors on CGB
(2026-12-16, custom_functions/map_mon_color.asm): the boss in OBJ palette 5, the
optional encounter in 6, beside the follower (4) and the rarity balls (1-3, 7).

Colors are read back from palette RAM and the palette numbers from the OAM
entries at each sprite's own screen position. Expected colors are written out.
"""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
MONS = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
SPRITES = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")

WHITE, BLACK = (31, 31, 31), (3, 3, 3)
# Battle palette -> the one color that shows at overworld shading.
SHOWN = {"MEW": (30, 17, 11), "BLUE": (16, 18, 31), "RED": (31, 17, 0), "CYAN": (16, 26, 31),
         "PURPLE": (25, 15, 31), "BROWN": (29, 18, 10), "GREEN": (17, 31, 11), "PINK": (31, 15, 18),
         "YELLOW": (31, 31, 0), "GRAY": (21, 14, 16)}
BALLS = {1: (2, 8, 31), 2: (5, 5, 5), 3: (14, 0, 10), 7: (26, 4, 4)}
BOSS, OPTIONAL_FACILITY = 1, 13
ENHANCED = 1 << 6


class MapMonColorBase(unittest.TestCase):
    enhanced = True
    boss = ("CHARIZARD", 0)       # forced, so the expected color is known
    optional = "PSYDUCK"
    forcing = True
    map_name, kind = "PROCEDURAL_FACILITY", "facility"

    def setUp(self):
        self.h = h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=True)
        h.boot_to_lobby(battle_count=11)

        def lead(_):
            h.write8("wPartySpecies", MONS["HYPNO"])
            h.write8("wPartyMon1Species", MONS["HYPNO"])
            h.write8("wPartyMon1CatchRate", 0)
            options = h.read8("wOptions2")
            h.write8("wOptions2", options | ENHANCED if self.enhanced else options & ~ENHANCED)

        h.register_hook("FollowerPrepareMap", lead)
        # Debug 2 gives the Facility its encounter on theme 1 only, and any ROM change
        # moves the theme roll: always use theme 1 (its species is forced below).
        h.register_hook("OptionalFacilityAssignEncounter", lambda _:
                        h.pyboy.memory.__setitem__(h.address("sProcFacilityPalette"), 1))
        h.register_hook("SetMapMonColors", lambda _: self.force())
        h.preload_and_enter_wild_area(MAPS[self.map_name], self.kind)
        h.tick(120)

    def force(self):
        """The species the stage rolled, at the moment the colors are chosen."""
        h = self.h
        if not self.forcing or h.read8("hCurMap") != MAPS[self.map_name]:
            return
        h.write8("wRoguePokemon1", MONS[self.boss[0]])
        h.write8("wRoguePokemonForm1", self.boss[1])
        if self.picture(OPTIONAL_FACILITY) and self.map_name == "PROCEDURAL_FACILITY":
            h.write8("wOptionalEncounterSpecies", MONS[self.optional])

    def tearDown(self):
        self.h.close()

    def picture(self, slot):
        return self.h.read8("wSpriteStateData1", slot * 16)

    def palette(self, index):
        mem, raw = self.h.pyboy.memory, []
        for offset in range(8):
            mem[0xFF6A] = index * 8 + offset
            raw.append(mem[0xFF6B])
        colors = [raw[i] | raw[i + 1] << 8 for i in range(0, 8, 2)]
        return [(c & 31, c >> 5 & 31, c >> 10 & 31) for c in colors]

    def cache(self):
        return self.h.read_bytes("wBallRarityPal", 16)

    def beside_player(self, slot, dx, dy):
        """Stand a stage object next to the player, so it is drawn."""
        h = self.h
        h.write8("wSpriteStateData2", h.read8("wYCoord") + 4 + dy, slot * 16 + 4)
        h.write8("wSpriteStateData2", h.read8("wXCoord") + 4 + dx, slot * 16 + 5)

    def drawn_palettes(self, slot):
        """The palette numbers of the four OBJs at this sprite's position."""
        h = self.h
        y = h.read8("wSpriteStateData1", slot * 16 + 4)
        x = h.read8("wSpriteStateData1", slot * 16 + 6)
        shadow = h.address("wShadowOAM")
        out = []
        for i in range(40):
            oy, ox, _, attr = (h.pyboy.memory[shadow + i * 4 + k] for k in range(4))
            if oy in (y + 16, y + 24) and ox in (x + 8, x + 16):
                out.append(attr & 7)
        return out

    def assert_shown(self, index, name):
        self.assertEqual(self.palette(index), [WHITE, WHITE, SHOWN[name], BLACK], f"OBJ {index}")


class FacilityMapMonColorTest(MapMonColorBase):
    def test_boss_optional_follower_and_balls_together(self):
        h = self.h
        self.assertNotEqual(self.picture(BOSS), 0)
        self.assertNotEqual(self.picture(OPTIONAL_FACILITY), 0, "this seed has no optional encounter")
        self.assert_shown(4, "YELLOW")
        self.assert_shown(5, "RED")      # Charizard
        self.assert_shown(6, "PINK")     # the Psychic Psyduck, as in battle
        cache = self.cache()
        self.assertEqual((cache[BOSS], cache[OPTIONAL_FACILITY], cache[15]), (5, 6, 4))
        for slot in range(2, 10):
            self.assertIn(cache[slot], BALLS, f"ball in slot {slot}")
        for index, top in BALLS.items():
            self.assertEqual(self.palette(index)[2], top, f"ball palette {index}")
        for slot in (10, 12, 14):
            self.assertEqual(cache[slot], 0, f"a person in slot {slot} got a color")
        self.beside_player(BOSS, 1, 0)
        self.beside_player(OPTIONAL_FACILITY, -1, 0)
        self.beside_player(2, 0, -1)
        h.tick(6)
        self.assertEqual(self.drawn_palettes(BOSS), [5] * 4)
        self.assertEqual(self.drawn_palettes(2), [cache[2]] * 4)
        self.assertEqual(self.drawn_palettes(OPTIONAL_FACILITY), [6] * 4)

    def test_wild_battle_and_back_keeps_the_colors(self):
        # Make Charizard the boss this stage saved, then stop forcing: what comes
        # back after the battle is the game's own restore.
        h = self.h
        variant = h.read_sram_bytes("sProcFacilitySignVariant", 1)[0]
        h.write_sram_bytes("sProcFacilityBossSpecies", [MONS["CHARIZARD"]])
        h.write_sram_bytes("sProcFacilitySignVariant", [variant & 1])
        self.forcing = False
        runs = h.hook_flag("SetMapMonColors")
        fade = []  # the fade back in from white: player, follower, boss, optional
        h.register_hook("IncrementAllColorsGBC_improved", lambda _: runs["count"] and fade.append(
            [sum(self.palette(i)[2]) for i in (0, 4, 5, 6)]))
        self.real_battle()
        self.assertEqual(h.read8("hCurMap"), MAPS[self.map_name])
        self.assertGreater(len(fade), 10, "no fade recorded")
        for column, name in enumerate(("player", "follower", "boss", "optional")):
            values = [step[column] for step in fade[1:]]
            self.assertEqual(values, sorted(values, reverse=True), f"{name} does not fade in smoothly")
            self.assertGreater(values[0], values[-1], f"{name} pops instead of fading")
        self.assertGreater(runs["count"], 0, "the stage never reloaded")
        self.assertEqual((h.read8("wRoguePokemon1"), h.read8("wRoguePokemonForm1")), (MONS["CHARIZARD"], 0))
        self.assert_shown(4, "YELLOW")
        self.assert_shown(5, "RED")
        self.assert_shown(6, "PINK")

    def real_battle(self):
        h = self.h
        for attempt in range(400):
            if h.read8("hIsInBattle"):
                break
            h.write8("wGrassRate", 255)
            h.move_tile(("up", "down", "left", "right")[attempt % 4])
            h.tick(4)
        self.assertEqual(h.read8("hIsInBattle"), 1, "no wild battle came")
        h.write8("wGrassRate", 0)
        h.tick(200)
        h.write8("wEnemyMonHP", 0)
        h.write8("wEnemyMonHP", 1, 1)
        for _ in range(3000):
            if h.read8("hIsInBattle") == 0:
                break
            h.tap("a")
            h.tick(2)
        self.assertEqual(h.read8("hIsInBattle"), 0, "battle never ended")
        h.tick(300)

    def test_leaving_gives_the_palettes_back(self):
        h = self.h
        self.forcing = False
        h.write8("hCurMap", MAPS["INDIGO_PLATEAU_LOBBY"])
        h.park_before_hijack(idle=True)
        h.call_routine("SetMapMonColors")
        self.assertEqual(h.read_bytes("wMapMonColors", 2), [0, 0])


class PlainFacilityMapMonColorTest(FacilityMapMonColorTest):
    enhanced = False


class PsychicGolduckColorTest(MapMonColorBase):
    optional = "GOLDUCK"

    def test_golduck_is_pink_not_its_species_cyan(self):
        self.assertNotEqual(self.picture(OPTIONAL_FACILITY), 0, "this seed has no optional encounter")
        self.assert_shown(6, "PINK")


class RegionalBossColorTest(MapMonColorBase):
    boss = ("MAROWAK", 1)  # Alolan Marowak: its own palette, not Marowak's

    def test_form_palette(self):
        import re
        source = (ROOT / "data/pokemon/forms/amarowak.asm").read_text()
        name = re.search(r"form_end PAL_(\w+)MON", source)[1]
        self.assert_shown(5, name)
        base = re.search(r"PAL_(\w+)MON\s*; MAROWAK", (ROOT / "data/pokemon/palettes.asm").read_text())[1]
        self.assertNotEqual(name, base, "pick a form whose color differs")


class ForestMapMonColorTest(MapMonColorBase):
    map_name, kind = "PROCEDURAL_FOREST", "forest"

    def test_boss_color(self):
        self.assert_shown(5, "RED")
        self.assertEqual(self.cache()[BOSS], 5)


class CaveMapMonColorTest(MapMonColorBase):
    map_name, kind = "PROCEDURAL_CAVE_1", "cave"

    def test_boss_color(self):
        self.assert_shown(5, "RED")
        self.assertEqual(self.cache()[BOSS], 5)
        self.assertEqual(self.picture(10), 0)  # the optional encounter is floor 2's
        self.assertEqual(self.h.read8("wMapMonColors", 1), 0)


if __name__ == "__main__":
    unittest.main()
