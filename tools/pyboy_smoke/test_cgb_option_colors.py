"""Changing CGB colors in START must also change the live overworld attributes."""
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants
from test_smoke import ARTIFACTS, REPO_ROOT


class TestCGBOptionColors(unittest.TestCase):
    def test_vr_room_repause(self):
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS, cgb_mode=True)
        self.addCleanup(h.close)
        h.boot_to_lobby()
        vr = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")["SILPH_CO_VR"]
        h.write8("wOptions2", h.read8("wOptions2") | 0x40)
        h.write8("wOptions3", h.read8("wOptions3") & ~0x20)
        h.write8("hWarpDestinationMap", vr)
        h.write8("wDestinationWarpID", 0)
        h.write8("wStatusFlags3", h.read8("wStatusFlags3") | 8)
        h.wait_until(lambda: h.read8("hCurMap") == vr, "VR room", 900)
        h.tick(180)

        def press(keys):
            for key in keys.split():
                h.tap(key)
                h.tick(40)

        def check_map(enhanced, y):
            self.assertEqual(h.read8("hCurMap"), vr)
            self.assertEqual(h.read8("wYCoord"), y)
            self.assertEqual(bool(h.read8("wOptions2") & 0x40), enhanced)
            self.assertEqual(bool(h.read8("wRogueFlagsBitfield2") & 8), enhanced)
            for addr in (0x9800, 0x9C00):
                mem = h.pyboy.memory
                # PyBoy rejects banked slices ending at the VRAM boundary.
                attrs = mem[1, addr:addr + 0x3FF] + [mem[1, addr + 0x3FF]]
                self.assertEqual(any(a & 7 for a in attrs), enhanced, hex(addr))

        # Enter OPTION, disable ENH COLOR, enable ENH GAMMA, walk and reopen START.
        press("start up up a down down right down right b b up start")
        self.assertTrue(h.read8("wOptions3") & 0x20)
        check_map(False, 6)
        # Re-enabling must color the current window just like a fresh START
        # at the same position, even before another step rebuilds the map.
        press("a down down right b")
        window = h.pyboy.memory[1, 0x9C00:0x9E40]
        press("b start")
        self.assertEqual(window, h.pyboy.memory[1, 0x9C00:0x9E40])
        press("b up start")
        check_map(True, 5)
