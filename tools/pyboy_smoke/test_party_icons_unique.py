"""Species party icons (gfx/party_mon_icons.asm): Pokedex 1-151 load their own
eight tiles from banks $40/$41; later species keep a category icon.

Expected bytes come from the built sheet, not from the loader's bank math, so a
wrong bank or offset fails here. Slots are chosen on both sides of the bank
split (Pokedex 128 is the last icon in the first bank, 129 the first in the
second) and at both ends of the range."""

from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
SHEET = REPO_ROOT / "gfx/icons/party_mon_icons.2bpp"
ICON = 0x80  # eight tiles
POISON = 0xA5


def sheet_icon(dex: int) -> bytes:
    data = SHEET.read_bytes()
    return data[(dex - 1) * ICON:dex * ICON]


class UniquePartyIconTest(HarnessTestCase):
    # (species constant, Pokedex number or None for a category icon)
    PARTY = [("BULBASAUR", 1), ("TAUROS", 128), ("MAGIKARP", 129),
             ("MEW", 151), ("CHIKORITA", None), ("PIKACHU", 25)]

    def load_party_icons(self) -> list[bytes]:
        h = self.harness
        h.boot_to_lobby()
        h.write8("wPartyCount", len(self.PARTY))
        for slot, (name, _) in enumerate(self.PARTY):
            h.write8("wPartySpecies", SPECIES[name], slot)
        h.write8("wPartySpecies", 0xFF, len(self.PARTY))
        for i in range(len(self.PARTY) * ICON):
            h.pyboy.memory[0x8000 + i] = POISON  # a skipped copy cannot pass
        h.call_routine("LoadMonPartySpriteGfxWithLCDDisabled")
        return [bytes(h.pyboy.memory[0x8000 + slot * ICON + i] for i in range(ICON))
                for slot in range(len(self.PARTY))]

    def test_kanto_slots_load_their_own_icon(self):
        self.assertEqual(SHEET.stat().st_size, 151 * ICON)
        slots = self.load_party_icons()
        for slot, (name, dex) in enumerate(self.PARTY):
            if dex is None:
                continue
            with self.subTest(species=name, dex=dex):
                self.assertEqual(slots[slot], sheet_icon(dex))

    def test_species_past_151_keep_a_category_icon(self):
        slots = self.load_party_icons()
        slot = next(i for i, (_, dex) in enumerate(self.PARTY) if dex is None)
        self.assertNotEqual(slots[slot], bytes([POISON]) * ICON, "the slot was never written")
        icons = {sheet_icon(dex) for dex in range(1, 152)}
        self.assertNotIn(slots[slot], icons)

    def test_bills_pc_reserved_icons_come_from_the_sheet(self):
        h = self.harness
        h.boot_to_lobby()
        h.call_routine("LoadBillsPCBoxIconTilePatterns", limit=60000)
        # BG tile $34+ in vChars2 ($9000): first frames, four tiles each.
        for tile, dex in ((0x34, 103), (0x38, 151), (0x3C, 135),
                          (0x40, 51), (0x44, 144), (0x48, 25)):
            with self.subTest(dex=dex):
                vram = bytes(h.pyboy.memory[0x9000 + tile * 16 + i] for i in range(64))
                self.assertEqual(vram, sheet_icon(dex)[:64])
