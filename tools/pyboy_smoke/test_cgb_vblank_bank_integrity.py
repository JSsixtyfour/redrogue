"""CGB half of test_vblank_bank_integrity, with enhanced colours on so the
scrolling row/column attribute redraw runs inside VBlank."""
import unittest

from test_vblank_bank_integrity import VBlankIntegrity


class CGBVBlankIntegrityTest(VBlankIntegrity, unittest.TestCase):
    cgb = True


if __name__ == "__main__":
    unittest.main()
