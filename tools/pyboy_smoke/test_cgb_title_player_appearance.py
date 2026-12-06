"""CGB half of test_title_player_appearance: the runner starts CGB only for
test_cgb_* modules. Same cold boots, same pixel comparison against the source
PNGs; CGB object palette 2 is checked on every portrait object."""

from __future__ import annotations

import unittest

import test_title_player_appearance as dmg  # a module import: a class import would be discovered twice

# Red, Biker, Juggler, Rocket, Green, Channeler (PLAYER_APPEARANCE_* order)
CGB_CASES = (0, 1, 14, 18, 25, 27)


class CgbTitlePlayerAppearanceTest(unittest.TestCase):
    sav: bytes

    @classmethod
    def setUpClass(cls) -> None:
        cls.sav = dmg.make_base_sav(cgb=True)
    assert_red = dmg.TitlePlayerAppearanceTest.assert_red
    assert_portrait = dmg.TitlePlayerAppearanceTest.assert_portrait

    def boot(self, sav, *, cgb=True):
        return dmg.TitlePlayerAppearanceTest.boot(self, sav, cgb=True)

    def test_portraits_cgb(self) -> None:
        for index in CGB_CASES:
            with self.subTest(index=index):
                boot = self.boot(dmg.with_appearance(self.sav, index))
                self.assertEqual(boot.h.hardware_mode, "CGB")
                if index == 0:
                    self.assert_red(boot)
                else:
                    self.assert_portrait(boot, index)


if __name__ == "__main__":
    unittest.main()
