"""LoadFrontSpriteByMonIndex (through Evolution_LoadPic) leaves SRAM disabled.

UncompressSpriteData opens SRAM for the sprite buffers and, as in vanilla, does
not close it. An evolution returns to the overworld, which then idled with SRAM
latched (audit_runtime_stack_sram DMG seed 3, 2026-12-04: the last enable was
Evolution_LoadPic -> LoadFlippedFrontSpriteByMonIndex). The front-pic loader now
closes it after the copy.

The latch is read through the bus: with SRAM disabled the cartridge RAM window
reads $FF, so a just-decompressed sprite buffer looks blank only when closed.
"""
from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

SPECIES = parse_rgbds_constants(REPO_ROOT / "constants" / "pokemon_constants.asm")


class FrontPicClosesSRAMTest(HarnessTestCase):
    def sram_window(self, label: str = "sSpriteBuffer1", length: int = 64) -> list[int]:
        base = self.harness.address(label)
        return [self.harness.pyboy.memory[base + i] for i in range(length)]

    def test_front_pic_loader_closes_sram(self) -> None:
        h = self.harness
        h.boot_to_lobby()
        decompressed = []
        h.register_hook("UncompressSpriteData", lambda _c: decompressed.append(True))
        # Evolution_LoadPic is the failing path itself and sets its own hl (hlcoord 7, 2):
        # call_routine's bank trampoline clobbers hl, and a stray hl made the pic copy
        # write tile IDs into the MBC registers, toggling the very latch under test.
        for label, species in (("Evolution_LoadPic", "IVYSAUR"), ("Evolution_LoadPic", "GYARADOS")):
            with self.subTest(species):
                decompressed.clear()
                h.write8("wCurPartySpecies", SPECIES[species])
                h.write8("wCurSpecies", SPECIES[species])
                # Read at the callee's own return: the parked lobby frame that runs
                # afterwards can close SRAM itself, which hid the bug (mutation check).
                def capture(_h):
                    closed = self.sram_window()
                    _h.pyboy.memory[0x0000] = 0x0A     # open it to see the buffer
                    opened = self.sram_window()
                    _h.pyboy.memory[0x0000] = 0x00 if set(closed) == {0xFF} else 0x0A
                    return closed, opened
                closed, opened = h.call_routine(label, limit=400000, capture=capture)
                self.assertTrue(decompressed, "no sprite was decompressed: SRAM was never opened, "
                                "so the test would pass vacuously")
                self.assertNotEqual(set(opened), {0xFF}, "the buffer is blank even with SRAM open: "
                                    "the probe cannot tell open from closed")
                self.assertEqual(set(closed), {0xFF}, "SRAM was left enabled after the front pic load")
