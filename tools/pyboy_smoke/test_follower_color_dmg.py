#!/usr/bin/env python3
"""DMG half of test_cgb_follower_colors (the runner keeps the two modes in separate modules)."""

import unittest

import test_cgb_follower_colors as colors


class DmgFollowerColorTest(colors.FollowerColorBase):
    cgb = False

    def test_dmg_writes_nothing(self):
        self.assertEqual(self.h.read8("wFollowerColor"), 0)
        self.assertEqual(self.h.read8("wBallRarityPal", colors.SLOT), 0)
        self.assertEqual(self.follower_attributes(), {0})


if __name__ == "__main__":
    unittest.main()
