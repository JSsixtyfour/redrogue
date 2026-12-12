"""CGB trainer card colours follow what each slot holds (trainer_card_colors.asm).

Playtest report 2026-12-12: on CGB the unearned slots' leader faces took the
colours of the badge vanilla drew in that position. ShinRed's fixed attribute
map paints every slot, and its own clean-up pass (HandleBadgeFaceAttributes)
was never ported; slots here also fill in defeat order with any of 17 leaders,
so position alone cannot pick a colour.

The card is opened through the real START menu on a CGB machine, so the whole
path runs: SetPal_TrainerCard's packet, the attribute load and its post-pass,
GBPalNormal and the palette 4-7 upload after it.

REDROGUE_CARD_COLORS_ROM names another build stem (relative to the repo root)
to point the attribute half at, e.g. an archived pre-fix ROM from builds/, to
confirm the test fails there.
"""
import os
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import ARTIFACTS, REPO_ROOT

TRAINER_CONSTANTS = REPO_ROOT / "constants" / "trainer_constants.asm"
ROM = os.environ.get("REDROGUE_CARD_COLORS_ROM", "pokeblue_debug")
NUM_BADGES = 8
TRAINER_INFO_MENU_ITEM = 3  # RedisplayStartMenu.displayMenuItem's index for the card
BIT_GBC_GAMMA = 5

# Slot -> (leader, CGB palettes top-left, top-right, bottom-left, bottom-right).
# Misty first (Cascade, BADGE), Bugsy second in Sabrina's badge bit (Hive, his
# Crystal green in palette 4), Erika third (Rainbow's mixed cells). Slots 3-7
# are unearned and must all be the card's palette 0 - in ShinRed's map slot 3
# is the Rainbow stripes and slots 4-7 are palettes 2, 3, 2, 1.
EARNED = [("MISTY", 1, (1, 1, 1, 1)), ("BUGSY", 5, (4, 4, 4, 4)), ("ERIKA", 3, (0, 2, 1, 3))]


def slot_cell(slot: int) -> tuple[int, int]:
    """(column, row) of a slot's top-left cell, as DrawBadges places it."""
    return 3 + 4 * (slot & 3), 12 if slot < 4 else 15


class TrainerCardColorsCGBTest(unittest.TestCase):
    """One boot for the whole class: every method only reads the shown card."""

    @classmethod
    def setUpClass(cls) -> None:
        cls.h = RedRogueHarness(REPO_ROOT, ARTIFACTS, cgb_mode=True, rom=ROM)
        cls.classes = parse_trainer_class_indexes(TRAINER_CONSTANTS)
        cls.packet = None
        try:
            cls._open_card()
        except Exception:
            cls.h.close()
            raise

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()

    @classmethod
    def _open_card(cls) -> None:
        h = cls.h
        h.boot_to_lobby()
        badges = 0
        for _slot, (leader, bit, _pals) in enumerate(EARNED):
            badges |= 1 << bit
        h.write8("wObtainedBadges", badges)
        for index in range(NUM_BADGES):
            h.write8("wRunGymLineup", 0, offset=index)
        h.write8("wRunGymLineup", cls.classes["BUGSY"], offset=5)
        for index in range(NUM_BADGES):
            leader = EARNED[index][0] if index < len(EARNED) else None
            h.write8("wBadgeSlotOrder", cls.classes[leader] if leader else 0, offset=index)
        # No foresight reveal, so every unearned slot is the "?".
        h.write8("wGymChoice", 0)
        h.write8("wRogueFlagsBitfield", h.read8("wRogueFlagsBitfield") & 0xFE)
        # Raw colours, so palettes 4-7 can be compared with the ROM table.
        h.write8("wOptions3", h.read8("wOptions3") & ~(1 << BIT_GBC_GAMMA) & 0xFF)

        def choose_card(_context) -> None:
            h.pyboy.register_file.A = TRAINER_INFO_MENU_ITEM

        def take_packet() -> None:
            if cls.packet is None:
                cls.packet = h.read_bytes("wTrainerCardBlkPacket", 0x40)

        h.register_hook("RedisplayStartMenu.displayMenuItem", choose_card)
        if "RogueBuildCardBlkPacket" in h.symbols._symbols:
            h.hook_flag("LoadCGBScreenAttributesForBlkPacket", take_packet)
        start_menu = h.hook_flag("DisplayStartMenu")
        h.tick(60)
        for _ in range(300):  # the lobby takes a few presses before it listens (test_dex_list_menu)
            h.tap("start", 2)
            h.tick(2)
            if start_menu["count"]:
                break
        if not start_menu["count"]:
            raise AssertionError("the START menu never opened")
        h.tick(30)
        card = h.hook_flag("StartMenu_TrainerInfo")
        shown = {"count": 0}

        def card_shown() -> None:
            if card["count"]:
                shown["count"] += 1

        h.hook_flag("WaitForTextScrollButtonPress", card_shown)
        h.tap("a")
        h.wait_until(lambda: shown["count"] > 0, "the trainer card on screen", limit=900)

    def _attribute(self, bg_map: int, col: int, row: int) -> int:
        memory = self.h.pyboy.memory
        old = memory[0xFF4F] & 1
        try:
            memory[0xFF4F] = 1
            return memory[bg_map + row * 32 + col] & 0x07
        finally:
            memory[0xFF4F] = old

    def _slot(self, bg_map: int, slot: int) -> tuple[int, int, int, int]:
        col, row = slot_cell(slot)
        return (
            self._attribute(bg_map, col, row),
            self._attribute(bg_map, col + 1, row),
            self._attribute(bg_map, col, row + 1),
            self._attribute(bg_map, col + 1, row + 1),
        )

    def test_every_slot_takes_the_palettes_of_what_it_holds(self) -> None:
        for bg_map in (0x9800, 0x9C00):
            got = [self._slot(bg_map, slot) for slot in range(NUM_BADGES)]
            want = [pals for _leader, _bit, pals in EARNED]
            want += [(0, 0, 0, 0)] * (NUM_BADGES - len(EARNED))
            self.assertEqual(got, want, f"slot palettes in BG map ${bg_map:04X}")

    def test_the_rainbow_stripes_outside_the_slot_are_gone(self) -> None:
        """ShinRed's map also paints (16,11), (17,11), (17,12) and (17,13), the
        Rainbow Badge's SGB stripes. The revealed leader's name uses row 11."""
        for bg_map in (0x9800, 0x9C00):
            cells = [self._attribute(bg_map, col, row)
                     for col, row in ((16, 11), (17, 11), (17, 12), (17, 13))]
            self.assertEqual(cells, [0, 0, 0, 0], f"BG map ${bg_map:04X}")

    def test_palettes_4_to_7_hold_the_crystal_colours(self) -> None:
        h = self.h
        if "CardExtraPalettes" not in h.symbols._symbols:
            self.skipTest("build predates the card palettes")
        import autoplay_screen
        bank, address = h.symbols.get("CardExtraPalettes")
        rom = h.rom_path.read_bytes()
        start = bank * 0x4000 + (address - 0x4000)
        for index in range(4):
            raw = rom[start + index * 8 : start + index * 8 + 8]
            want = tuple(raw[i] | raw[i + 1] << 8 for i in range(0, 8, 2))
            got = autoplay_screen.read_cgb_bg_palette(h.pyboy.memory, 4 + index)
            self.assertEqual(got, want, f"BG palette {4 + index}")
        self.assertNotEqual(want[1], 0x7FFF)

    def test_sgb_packet_is_built_per_slot(self) -> None:
        """The same table drives the SGB packet; palette 4 (Bugsy) maps to
        YELLOWMON (3), and Rainbow's three non-zero cells get a set each."""
        if self.packet is None:
            self.skipTest("build predates the per-slot packet")

        def data_set(pal, x1, y1, x2, y2):
            return [0b010, pal | pal << 2, x1, y1, x2, y2]

        want = [0x24, 10]
        want += data_set(1, 3, 12, 4, 13)       # Misty, 2x2
        want += data_set(3, 7, 12, 8, 13)       # Bugsy, 2x2, SGB YELLOWMON
        want += data_set(2, 12, 12, 12, 12)     # Rainbow top-right
        want += data_set(1, 11, 13, 11, 13)     # Rainbow bottom-left
        want += data_set(3, 12, 13, 12, 13)     # Rainbow bottom-right
        want += [0] * (0x40 - len(want))
        self.assertEqual(self.packet, want)


if __name__ == "__main__":
    unittest.main()
