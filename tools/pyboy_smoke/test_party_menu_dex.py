"""The party menu's DEX option, played through the real START menu.

Each case opens START > POKéMON > a mon > DEX with button presses, checks which
page opened, closes it, and checks the party menu and then the map came back:
the dex overwrites the tileset and party icon tiles in VRAM.
"""
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
SPECIES = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
MOVES = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
MON_CATCH_RATE, MON_MOVES, PARTY_STRUCT = 7, 8, 0x2C
SLOT = 1  # the second mon, so a page that ignores the cursor fails
DEX_CORNER = 0x63  # the dex frame's upper left tile


class PartyMenuDexTest(unittest.TestCase):
    CGB = False

    @classmethod
    def setUpClass(cls):
        cls.h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts", cgb_mode=cls.CGB)
        cls.h.boot_to_lobby()
        cls.h.tick(120)
        for label, size in (("wPokedexSeen", 32), ("wPokedexFormSeen", 7),
                            ("wPokedexOwned", 32), ("wPokedexFormOwned", 7)):
            for i in range(size):
                cls.h.write8(label, 0xFF, offset=i)

    @classmethod
    def tearDownClass(cls):
        cls.h.close()

    def press(self, button, wait=30):
        self.h.tap(button, 6)
        self.h.tick(wait)

    def tiles(self):
        return self.h.read_bytes("wTileMap", 360)

    def text_at(self, y, x, word):
        self.assertEqual(self.tiles()[y * 20 + x:y * 20 + x + len(word)],
                         [0x80 + ord(c) - ord("A") for c in word])

    def tileset_vram(self):
        return list(self.h.pyboy.memory[0x9000:0x9600])

    def to_mon_menu(self):
        h = self.h
        h.write8("wPartyAndBillsPCSavedMenuItem", SLOT)
        self.press("start", 60)
        for _ in range(8):  # POKéMON is START item 1
            if h.read8("hCurrentMenuItem") == 1:
                break
            self.press("up")
        self.assertEqual(h.read8("hCurrentMenuItem"), 1)
        self.press("a", 120)
        self.assertEqual(h.read8("hCurrentMenuItem"), SLOT)
        self.party_screen = self.tiles()
        self.press("a", 60)

    def play(self, species, form, *, softboiled=False):
        """Open the mon's DEX page, close it, back out to the map."""
        h = self.h
        base = SLOT * PARTY_STRUCT
        h.write8("wPartyMon1Species", SPECIES[species], base)
        h.write8("wPartySpecies", SPECIES[species], SLOT)
        h.write8("wPartyMon1Species", form << 5, base + MON_CATCH_RATE)
        for i in range(4):
            move = "SOFTBOILED" if softboiled and i == 0 else "TACKLE"
            h.write8("wPartyMon1Species", MOVES[move], base + MON_MOVES + i)
        h.tick(10)
        map_vram, map_tiles = self.tileset_vram(), self.tiles()
        party = h.read_bytes("wPartyMon1Species", 2 * PARTY_STRUCT)
        opened = []

        def species_page(_):
            opened.append(("species", h.read8("wPokedexNum")))

        def form_page(_):
            opened.append(("form", h.pyboy.register_file.C))

        h.register_hook("ShowPokedexData", species_page)
        h.register_hook("FormDexShowData", form_page)
        try:
            self.to_mon_menu()
            x, top = (9, 8) if softboiled else (13, 8)
            for i, word in enumerate(("STATS", "SWITCH", "DEX", "RENAME", "CANCEL")):
                self.text_at(top + 2 * i, x, word)
            for _ in range(3 if softboiled else 2):
                self.press("down")
            self.press("a", 240)
            self.assertEqual(len(opened), 1, opened)
            self.assertEqual(h.read8("wCurPartySpecies"), SPECIES[species])
            self.assertEqual(self.tiles()[0], DEX_CORNER)
            sprite_ys = list(h.pyboy.memory[0xFE00:0xFEA0:4])
            self.assertTrue(all(y == 0 or y >= 160 for y in sprite_ys),
                            "party icons drawn over the page")
            for _ in range(20):  # through the text and all three pages
                self.press("b", 90)
                if self.tiles()[0] != DEX_CORNER:
                    break
            h.tick(120)
            self.assertEqual(self.tiles(), self.party_screen)
            self.assertEqual(h.read8("hCurrentMenuItem"), SLOT)
            self.assertEqual(h.read8("wRewardInfoSlot"), 0)
            self.press("b", 120)  # party menu -> START
            self.press("b", 60)   # START -> map
            self.assertEqual(self.tiles(), map_tiles)
            self.assertEqual(self.tileset_vram(), map_vram)
            self.assertEqual(h.read_bytes("wPartyMon1Species", 2 * PARTY_STRUCT), party)
        finally:
            h.unregister_hook("ShowPokedexData", species_page)
            h.unregister_hook("FormDexShowData", form_page)
        return opened[0]

    def test_species_page(self):
        self.assertEqual(self.play("SNORLAX", 0), ("species", SPECIES["SNORLAX"]))

    def test_form_page(self):
        self.assertEqual(self.play("RATICATE", 1), ("form", 1))  # DEX_FORM_A_RATICATE

    def test_species_page_right_after_its_form(self):
        self.play("RATICATE", 1)
        self.assertEqual(self.play("RATICATE", 0), ("species", SPECIES["RATICATE"]))

    def test_form_with_no_entry_shows_its_species(self):
        self.assertEqual(self.play("MEWTWO", 1), ("species", SPECIES["MEWTWO"]))

    def test_below_softboiled(self):
        self.assertEqual(self.play("CHANSEY", 0, softboiled=True), ("species", SPECIES["CHANSEY"]))


if __name__ == "__main__":
    unittest.main()
