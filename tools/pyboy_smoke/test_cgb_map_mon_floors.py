#!/usr/bin/env python3
"""Battle colors of map Pokemon on the deep floors, in both side rooms, the grotto
and the fixed characters' maps (2026-12-16). The trips are the existing deep-floor
and side-room tests' own; this only looks at the colors at every stop."""

import unittest

import map_mon_color_checks as colors
import save_reload
import test_cave_deep_floor as cave
import test_cave_subroom as cave_room
import test_facility_deep_floor as facility
import test_facility_subroom as facility_room
import test_forest_deep_floor as forest
import test_optional_encounter as optional
from harness import RedRogueHarness
from test_move_tutor_prices import return_from_call


def harness(enhanced=True):
    h = RedRogueHarness(colors.ROOT, colors.ARTIFACTS, cgb_mode=True)

    # The boss is the stage's first offer, and which offer the lobby rolls
    # depends on exact timing: VBlank draws from the same generator, so a few
    # cycles anywhere before the roll change it (measured 2026-12-20: eight
    # NOPs in StageEventRoll swapped one result, Cynthia's sixth event type
    # another). A regional form needs its own color test, so these trips keep
    # the species they rolled in its plain form.
    def colors_on(_):
        colors.set_enhanced(h, enhanced)
        h.write8("wRoguePokemonForm1", 0)

    h.register_hook("SetMapMonColors", colors_on)
    return h


class DeepCave(cave.CaveDeepFloorTest):
    """Every check it makes after a ladder trip also checks the colors."""

    def setUp(self):
        self.h = harness()
        self.h.allow_deep_cave_floor = True
        self.seen = []

    def ladder_warp(self, slot, dest):
        frames = super().ladder_warp(slot, dest)
        self.h.tick(60)
        self.seen.append(colors.check_map(self, self.h))
        return frames

    def trip_colors(self):
        self._test_floor_2_hosts_the_b1f_resident_and_cold_encounter()
        self.assert_onix_floor()

    def assert_onix_floor(self):
        self.assertIn({10: "BLUE"}, self.seen)  # Onix, and no boss


class DeepForest(forest.ForestDeepFloorTest):
    def setUp(self):
        self.h = harness()
        self.h.allow_deep_forest_floor = True

    def trip_colors(self):
        h = self.h
        self.encounter_on_deep_forest("SNORLAX")
        one = colors.check_map(self, h)
        self.assertEqual(list(one), [1], "floor 1 is the boss alone")
        self.scripted_warp(forest.FG_WARP, "down")
        self.assertEqual(colors.check_map(self, h), {8: "BLUE"})
        self.scripted_warp(forest.FG_WARP, "up")
        self.assertEqual(colors.check_map(self, h), one, "the boss lost its color on the way back")


class DeepFacility(facility.FacilityDeepFloorTest):
    def setUp(self):
        self.h = harness()
        self.h.allow_deep_facility_floor = True

    def trip_colors(self):
        h = self.h
        self.deep_facility_with_encounter("PROCEDURAL_FACILITY_SUBROOM")
        one = colors.check_map(self, h)
        self.assertEqual(list(one), [1])
        self.trip("down")
        self.assertEqual(colors.check_map(self, h), {13: "PINK"})  # Psyduck
        self.trip("up")
        self.assertEqual(colors.check_map(self, h), one)


class FacilityRoom(facility_room.FacilitySubroomTest):
    def setUp(self):  # the borrowed one opens a DMG harness
        self.maps = colors.MAPS
        self.h = harness()

    def trip_colors(self):
        h = self.h

        def force(_):  # a Psyduck rolled for the side room
            for i, value in enumerate((colors.MONS["PSYDUCK"], facility.PSYCHIC_PACKAGE, 20, 0, 0, 0, 0)):
                h.write8("wOptionalEncounterSpecies", value, offset=i)
            h.write8("wOptionalEncounterMap", colors.MAPS["PROCEDURAL_FACILITY_SUBROOM"])

        h.register_hook("FacilityDeepLobbyDecide", force)
        site = self.enter_with_subroom_pad()
        h.write8("wProcFacilityWildBudget", 0)
        main = colors.check_map(self, h)
        self.assertEqual(list(main), [1], "the side room's Psyduck is in the Facility")
        px, py = self.facility_pad_tile(site)
        h.wait_until(lambda: h.read8("wYCoord") == 39, "on the entrance", 600)
        h.write8("wWarpEntries", 39, offset=0)
        h.write8("wWarpEntries", facility_room.FIRST_PAD_WARP + site, offset=2)
        h.write8("wWarpEntries", colors.MAPS["PROCEDURAL_FACILITY"], offset=3)
        self.press_until("down", lambda: (h.read8("wXCoord"), h.read8("wYCoord")) == (px, py), "onto the pad")
        self.press_until("left", lambda: h.read8("wXCoord") == px - 1, "off the pad")
        self.press_until("right", lambda: h.read8("hCurMap") == colors.MAPS["PROCEDURAL_FACILITY_SUBROOM"],
                         "into the side room")
        self.assertEqual(colors.check_map(self, h), {3: "PINK"})


class CaveRoom(cave_room.CaveSubroomTest):
    def setUp(self):
        self.maps, self.sprites = colors.MAPS, colors.SPRITES
        self.h = h = harness()
        self.seen = []

        def plain_boss(_):  # species_color does not cover a regional one
            h.pyboy.register_file.D, h.pyboy.register_file.E = colors.MONS["STANTLER"], 0
            return_from_call(h)

        h.register_hook("Random_Boss_Selection_Far", plain_boss)

    def press_until(self, button, done, description):
        super().press_until(button, done, description)
        self.seen.append((self.h.read8("hCurMap"), colors.check_map(self, self.h)))


class Grotto(optional.OptionalEncounterTest):
    def setUp(self):
        self.maps = colors.MAPS
        self.toggles = colors.parse_rgbds_constants(colors.ROOT / "constants/toggle_constants.asm")
        self.h = harness()
        # ForestWalk.setUp's roll-out of the route trainer, which this replaces.
        self.h.register_hook("ForestGenericRoll.store",
                             lambda _: setattr(self.h.pyboy.register_file, "A", 0))


for _cls in (DeepCave, DeepForest, DeepFacility, FacilityRoom, CaveRoom, Grotto):
    for _name in [n for n in dir(_cls) if n.startswith("test_")]:
        setattr(_cls, "_" + _name, getattr(_cls, _name))
        setattr(_cls, _name, None)


class MapMonFloorsTest(unittest.TestCase):
    """One runner, so the borrowed classes do not run their own suites again."""

    def flow(self, cls, method="trip_colors"):
        case = cls(method)
        case.setUp()
        try:
            getattr(case, method)()
        finally:
            case.tearDown()
        return case

    def test_deep_forest(self):
        self.flow(DeepForest)

    def test_deep_facility(self):
        self.flow(DeepFacility)

    def test_facility_side_room(self):
        self.flow(FacilityRoom)

    def test_save_and_continue_on_the_deep_facility_floor(self):
        case = DeepFacility("trip_colors")
        case.setUp()
        try:
            h = case.h
            case.deep_facility_with_encounter("PROCEDURAL_FACILITY_SUBROOM")
            case.trip("down")
            before = colors.check_map(self, h)
            self.assertEqual(before, {13: "PINK"})
            self.assertTrue(save_reload.settle(h))
            h.park_before_hijack()
            h.call_routine("SaveGameData")
            reboot = save_reload.Reboot(save_reload.sram_image(h), cgb_mode=True)
            try:
                reboot.load()
                self.assertTrue(reboot.overworld, "Continue did not reach the overworld")
                reboot.h.tick(120)
                self.assertEqual(reboot.h.read8("hCurMap"), colors.MAPS["PROCEDURAL_FACILITY"])
                self.assertEqual(colors.check_map(self, reboot.h), before)
            finally:
                reboot.close()
        finally:
            case.tearDown()

    def test_deep_cave(self):
        self.flow(DeepCave)

    def test_cave_side_room(self):
        # (lake, mountain): Lapras + Clefairy, Seel + Cubone, Delibird alone, Wobbuffet
        # alone, and a room with neither.
        for index, water, land, expected in ((0, 1, 1, {4: "CYAN", 5: "PINK"}),
                                             (1, 2, 4, {4: "BLUE", 5: "GRAY"}),
                                             (2, 0, 5, {5: "RED"}),  # Delibird
                                             (2, 0, 6, {5: "BLUE"}),  # Wobbuffet
                                             (2, 0, 0, {})):
            with self.subTest(room=index):
                case = CaveRoom("_test_lake_room")
                case.setUp()
                try:
                    case.ride(index, water, land)
                    rooms = [seen for where, seen in case.seen
                             if where == colors.MAPS["PROCEDURAL_CAVE_SUBROOM"]]
                    self.assertTrue(rooms, "never in the side room")
                    for seen in rooms:
                        self.assertEqual({k: v for k, v in seen.items() if k != 6}, expected)
                finally:
                    case.tearDown()

    def test_grotto(self):
        case = Grotto("_test_decline_resolves_without_gift")
        case.setUp()
        try:
            h = case.enter_grove()
            self.assertEqual(colors.check_map(self, h), {1: "PINK"})  # Pink Butterfree
        finally:
            case.tearDown()


class ColorTableTest(unittest.TestCase):
    """The lookup itself on one parked lobby: maps and pictures are written in."""

    @classmethod
    def setUpClass(cls):
        cls.h = RedRogueHarness(colors.ROOT, colors.ARTIFACTS, cgb_mode=True)
        cls.h.boot_to_lobby()

    @classmethod
    def tearDownClass(cls):
        cls.h.close()

    def lookup(self, map_name, pictures, optional_mon=None, boss=None):
        """Returns {slot: PAL id} and the two palettes' ids."""
        h = self.h
        saved = h.read8("hCurMap")
        page = h.read_bytes("wSpriteStateData1", 256)
        cache = h.read_bytes("wBallRarityPal", 16)
        try:
            for slot in range(1, 16):
                h.write8("wSpriteStateData1", colors.SPRITES[pictures[slot]] if slot in pictures else 0, slot * 16)
                h.write8("wBallRarityPal", 0, slot)
            if optional_mon:
                h.write8("wOptionalEncounterSpecies", colors.MONS[optional_mon])
            if boss:
                h.write8("wRoguePokemon1", colors.MONS[boss[0]])
                h.write8("wRoguePokemonForm1", boss[1])
            h.write8("hCurMap", colors.MAPS[map_name])

            # Not call_routine: it resumes the parked game, which would run a frame
            # of the faked map.
            optional.direct_call(h, "SetMapMonColors")
            ids = h.read_bytes("wMapMonColors", 2)
            slots = h.read_bytes("wBallRarityPal", 16)
            return {s: ids[slots[s] - 5] for s in range(16) if slots[s] in (5, 6)}, ids
        finally:
            h.write8("hCurMap", saved)
            for i, value in enumerate(page):
                h.write8("wSpriteStateData1", value, i)
            for i, value in enumerate(cache):
                h.write8("wBallRarityPal", value, i)

    PALS = colors.parse_rgbds_constants(colors.ROOT / "constants/palette_constants.asm")

    def pal(self, name):
        return self.PALS[f"PAL_{name}MON"]

    def test_third_color_in_the_cave_side_room(self):
        room = {4: "SPRITE_LAPRAS", 5: "SPRITE_CLEFAIRY", 6: "SPRITE_GENERIC_SERPENT"}
        # Ice Onix blue, Lapras cyan: the mountain Clefairy finds no palette.
        for mon in ("ONIX", "SNORLAX"):
            self.assertEqual(self.lookup("PROCEDURAL_CAVE_SUBROOM", room, mon)[0],
                             {6: self.pal("BLUE"), 4: self.pal("CYAN")})
        # A pink encounter: Clefairy shares it.
        self.assertEqual(self.lookup("PROCEDURAL_CAVE_SUBROOM", room, "BUTTERFREE")[0],
                         {6: self.pal("PINK"), 4: self.pal("CYAN"), 5: self.pal("PINK")})

    def test_delibird_is_red_in_the_cave_side_room(self):
        room = {4: "SPRITE_LAPRAS", 5: "SPRITE_DELIBIRD"}
        self.assertEqual(self.lookup("PROCEDURAL_CAVE_SUBROOM", room)[0],
                         {4: self.pal("CYAN"), 5: self.pal("RED")})

    def test_wobbuffet_is_blue_in_the_cave_side_room(self):
        # Seel's blue, but shaded on the light shade: a palette of its own.
        room = {4: "SPRITE_SEEL", 5: "SPRITE_WOBBUFFET"}
        slots, ids = self.lookup("PROCEDURAL_CAVE_SUBROOM", room)
        self.assertEqual({s: v & 0x3f for s, v in slots.items()}, {4: self.pal("BLUE"), 5: self.pal("BLUE")})
        self.assertNotEqual(ids[0], ids[1])

    def test_matching_boss_and_optional_share(self):
        slots, ids = self.lookup("PROCEDURAL_FACILITY", {1: "SPRITE_MONSTER", 13: "SPRITE_PSYDUCK"},
                                 "PSYDUCK", ("CLEFAIRY", 0))
        self.assertEqual(slots, {1: self.pal("PINK"), 13: self.pal("PINK")})
        self.assertEqual(ids[1], 0)

    def test_sheet_shading_is_part_of_the_color(self):
        # Two pink Pokemon on sheets shaded differently (Jigglypuff's and Psyduck's)
        # cannot share a palette; two on light-shade sheets can.
        light, body = 1 << 7, 1 << 6
        yellow, pink = self.pal("YELLOW"), self.pal("PINK")
        room = {1: "SPRITE_JIGGLYPUFF", 13: "SPRITE_PSYDUCK"}
        self.assertEqual(self.lookup("PROCEDURAL_FACILITY", room, "PSYDUCK", ("CLEFAIRY", 0))[0],
                         {1: pink | light, 13: pink})
        room = {1: "SPRITE_JIGGLYPUFF", 13: "SPRITE_PIKACHU"}
        slots, ids = self.lookup("PROCEDURAL_FACILITY", room, "PSYDUCK", ("CLEFAIRY", 0))
        self.assertEqual((slots, ids[1]), ({1: pink | light, 13: pink | light}, 0))
        self.assertEqual(self.lookup("PROCEDURAL_FOREST", {1: "SPRITE_MEOWTH"}, boss=("MEOWTH", 0))[0],
                         {1: yellow | body})

    def test_regional_boss(self):
        for form, name in ((0, "GRAY"), (1, "PURPLE")):  # Marowak, Alolan Marowak
            slots, _ = self.lookup("PROCEDURAL_FOREST", {1: "SPRITE_MONSTER"}, boss=("MAROWAK", form))
            self.assertEqual(slots, {1: self.pal(name)})

    def test_unlisted_map_clears_the_colors(self):
        self.lookup("PROCEDURAL_FOREST", {1: "SPRITE_MONSTER"}, boss=("MAROWAK", 0))
        slots, ids = self.lookup("INDIGO_PLATEAU_LOBBY", {1: "SPRITE_MONSTER"})
        self.assertEqual((slots, ids), ({}, [0, 0]))

    def test_fixed_characters(self):
        for map_name, slots in FIXED.items():
            with self.subTest(map=map_name):
                pictures = {slot: sprite for slot, (_, sprite) in slots.items()}
                light = {slot: 1 << 7 if colors.SPRITES[sprite] in colors.LIGHT_SHEETS else 0
                         for slot, (_, sprite) in slots.items()}
                want = {slot: self.pal(colors.SPECIES_COLOR[mon]) | light[slot]
                        for slot, (mon, _) in slots.items()}
                self.assertEqual(self.lookup(map_name, pictures)[0], want)


# map -> {slot: (species, the picture its map file declares)}
FIXED = {
    "MR_FUJIS_HOUSE": {3: ("PSYDUCK", "SPRITE_PSYDUCK"), 4: ("NIDORINO", "SPRITE_NIDORINO")},
    "REDS_HOUSE_1F": {2: ("MR_MIME", "SPRITE_MR_MIME_BROOM")},
    "IGAS_DOJO": {3: ("NIDORINO", "SPRITE_NIDORINO")},
    "POKEMON_FAN_CLUB": {3: ("PIKACHU", "SPRITE_PIKACHU"), 4: ("SEEL", "SPRITE_SEEL")},
    "COPYCATS_HOUSE_2F": {2: ("DODUO", "SPRITE_DODUO")},
    "BILLS_HOUSE": {1: ("KABUTO", "SPRITE_KABUTO")},
    "SS_ANNE_B1F_ROOMS": {6: ("MACHOKE", "SPRITE_MACHOKE")},
    "ROUTE_12": {11: ("SNORLAX", "SPRITE_SNORLAX")},
    "POWER_PLANT": {14: ("ZAPDOS", "SPRITE_ZAPDOS")},
}


class FixedCharacterMapsTest(unittest.TestCase):
    """Walk into each map through the lobby's door, in both color modes."""

    def enter(self, map_name, enhanced):
        h = harness(enhanced)
        try:
            h.boot_to_lobby(battle_count=1)
            h.enter_stage_door1(colors.MAPS[map_name], description=map_name)
            h.tick(90)
            self.assertEqual(h.read8("hCurMap"), colors.MAPS[map_name])
            slots = FIXED[map_name]
            for slot, (_, sprite) in slots.items():
                self.assertEqual(colors.picture(h, slot), colors.SPRITES[sprite], "the object moved slot")
            seen = colors.check_map(self, h, {slot: mon for slot, (mon, _) in slots.items()})
            self.assertEqual(set(seen), set(slots))
        finally:
            h.close()


for _map in FIXED:
    for _mode in (True, False):
        def _test(self, name=_map, mode=_mode):
            self.enter(name, mode)
        setattr(FixedCharacterMapsTest, f"test_{_map.lower()}_{'enhanced' if _mode else 'plain'}", _test)


if __name__ == "__main__":
    unittest.main()
