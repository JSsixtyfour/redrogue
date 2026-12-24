"""CGB party-menu HP bars take their own colour (LoadPartyHPBarAttributes, cgb_attributes.asm).

ShinRed's fixed attribute map gives every bar palette 0 (purple) and its post-pass was not
ported, so a bar looked the same at full HP and at 2/52 (playthrough 2026-12-24).

REDROGUE_PARTY_BARS_ROM names another build stem, to confirm the test fails on an older ROM.
"""
import os
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants
from test_smoke import ARTIFACTS, REPO_ROOT

ROM = os.environ.get("REDROGUE_PARTY_BARS_ROM", "pokeblue_debug")
SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
POKEMON_MENU_ITEM = 1
MON_LENGTH, MON_HP, MON_LEVEL, MON_MAX_HP = 44, 1, 33, 34
GREEN, YELLOW, RED = 1, 2, 3
HP_AND_PALETTE = [(100, GREEN), (40, YELLOW), (5, RED), (100, GREEN)]  # of 100


class PartyHPBarColorsCGBTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(REPO_ROOT, ARTIFACTS, cgb_mode=True, rom=ROM)
        self.addCleanup(self.h.close)

    def attribute(self, bg_map: int, col: int, row: int) -> int:
        return self.h.pyboy.memory[1, bg_map + row * 32 + col]

    def test_each_bar_takes_its_own_palette(self) -> None:
        h = self.h
        h.boot_to_lobby()
        memory = h.pyboy.memory
        base = h.address("wPartyMon1")
        for slot, (hp, _palette) in enumerate(HP_AND_PALETTE):
            mon = [0] * MON_LENGTH
            mon[0] = SPECIES["PIKACHU"]
            mon[MON_HP + 1], mon[MON_LEVEL], mon[MON_MAX_HP + 1] = hp, 20, 100
            memory[base + slot * MON_LENGTH: base + (slot + 1) * MON_LENGTH] = mon
            h.write8("wPartySpecies", SPECIES["PIKACHU"], offset=slot)
            for i, char in enumerate((0x80, 0x50)):  # "A@"
                h.write8("wPartyMonNicks", char, offset=slot * 11 + i)
        h.write8("wPartySpecies", 0xFF, offset=len(HP_AND_PALETTE))
        h.write8("wPartyCount", len(HP_AND_PALETTE))

        def choose_pokemon(_context) -> None:
            h.pyboy.register_file.A = POKEMON_MENU_ITEM

        h.register_hook("RedisplayStartMenu.displayMenuItem", choose_pokemon)
        start_menu = h.hook_flag("DisplayStartMenu")
        drawn = h.hook_flag("RedrawPartyMenu_.done")
        h.tick(60)
        for _ in range(300):  # the lobby takes a few presses before it listens
            h.tap("start", 2)
            h.tick(2)
            if start_menu["count"]:
                break
        h.tick(30)
        h.tap("a")
        h.wait_until(lambda: drawn["count"] > 0, "the party menu on screen", limit=900)
        h.tick(30, render=True)
        shot = os.environ.get("REDROGUE_PARTY_BARS_SHOT")
        if shot:
            h.pyboy.screen.image.save(shot)
        self.assertEqual(h.hook_errors, [])
        for bg_map in (0x9800, 0x9C00):
            for slot in range(6):
                want = HP_AND_PALETTE[slot][1] if slot < len(HP_AND_PALETTE) else 0
                row = 1 + 2 * slot
                with self.subTest(bg_map=hex(bg_map), slot=slot):
                    self.assertEqual([self.attribute(bg_map, col, row) for col in range(5, 12)], [want] * 7)
                    # The cells either side and the name row above keep the map's palette.
                    self.assertEqual([self.attribute(bg_map, col, row) for col in (4, 12)], [1, 1])
                    self.assertEqual(self.attribute(bg_map, 5, row - 1), 1)


if __name__ == "__main__":
    unittest.main()
