#!/usr/bin/env python3
"""SS Anne B1F's balls keep their rarity colors, and the stage its rolls, when the
player comes back from the cabins (2026-12-25). Every warp clears EVENT_ENTER_ROOM,
so the map load leaves the balls red for a roll to recolor; B1F skips that roll on
the way back and has to recolor them itself."""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
MONS = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
ITEMS = parse_rgbds_constants(ROOT / "constants/item_constants.asm")
B1F, ROOMS = MAPS["SS_ANNE_B1F"], MAPS["SS_ANNE_B1F_ROOMS"]
# Slot 6 is the random item, 7-9 the reward balls. None of these is the plain red 7.
OFFERS = ("BULBASAUR", "GASTLY", "TAUROS")
COLORS = [2, 1, 2, 3]


class SSAnneBallColorTest(unittest.TestCase):
    def setUp(self):
        self.h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=True)

    def tearDown(self):
        self.h.close()

    def press_until(self, button, done, description):
        h = self.h
        h.pyboy.button_press(button)
        try:
            h.wait_until(done, description, 600)
        finally:
            h.pyboy.button_release(button)
        h.tick(30)

    def test_cabin_trip_keeps_rolls_and_colors(self):
        h = self.h
        h.boot_to_lobby()
        h.enter_stage_door1(B1F, description="SS Anne B1F")
        h.write8("wRogueItem", ITEMS["HYPER_POTION"])
        h.write8("wRogueFlagsBitfield", h.read8("wRogueFlagsBitfield") & ~0x04)  # no trade
        for i, name in enumerate(OFFERS):
            h.write8("wRoguePokemon1", MONS[name], offset=i)
            h.write8("wRoguePokemonForm1", 0, offset=i)
        rolls = h.hook_flag("Random_Item_Selection")

        self.assertEqual(h.read8("wYCoord"), 5, "not in the corridor's lower row")
        self.press_until("up", lambda: h.read8("wYCoord") == 4, "the upper row")
        self.press_until("left", lambda: h.read8("wXCoord") == 23, "below the first door")
        self.press_until("up", lambda: h.read8("hCurMap") == ROOMS, "into the cabin")
        h.tick(120)
        self.press_until("down", lambda: h.read8("hCurMap") == B1F, "out of the cabin")
        h.tick(180)

        self.assertEqual(rolls["count"], 0, "the item was rolled again")
        self.assertEqual(h.read8("wRogueItem"), ITEMS["HYPER_POTION"])
        self.assertEqual(h.read_bytes("wBallRarityPal", 16)[6:10], COLORS)


if __name__ == "__main__":
    unittest.main()
