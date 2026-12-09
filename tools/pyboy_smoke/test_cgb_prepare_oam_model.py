"""CGB half of test_prepare_oam_model: PrepareOAMData matches the model of the
original routine with CGB ball-rarity palettes in the attribute bytes."""
import unittest

import test_prepare_oam_model as base


class CGBPrepareOAMModelTest(base.PrepareOAMFuzz, unittest.TestCase):
    def test_cgb(self):
        self.fuzz(cgb=True, seed=0x0C6B)


if __name__ == "__main__":
    unittest.main()
