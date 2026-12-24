"""The Dorm TV's picture on CGB: drawn in four neutral greys, and the room's
own colours come back when it closes (engine/events/dorm_tv.asm)."""

from __future__ import annotations

import unittest

import numpy as np

from test_dorm_tv import ARTIFACTS, TOP_TV_GAME, DormTV, picture_frames, screen_shades


class CGBDormTVTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tv = DormTV(self, cgb=True)
        self.h = self.tv.h

    def tearDown(self) -> None:
        self.tv.close()

    def test_picture_is_grey_and_room_colours_return(self) -> None:
        h, tv = self.h, self.tv
        tv.enter_through_the_door(TOP_TV_GAME)
        tv.stand_facing_up(5, 3)
        h.tick(1, render=True)
        room = np.array(h.pyboy.screen.image.convert("RGB"))
        h.tap("a", 4)
        tinted = 0
        for _ in range(60):
            h.tick(1, render=True)
            pixels = np.array(h.pyboy.screen.image.convert("RGB")).reshape(-1, 3).astype(int)
            tinted += int((pixels.max(axis=1) - pixels.min(axis=1) > 8).any())
        self.assertEqual(tinted, 0, "a frame showed a tinted palette while the TV opened")
        image = h.pyboy.screen.image.convert("RGB")
        image.save(ARTIFACTS / "cgb_dorm_tv.png")
        shades = screen_shades(image)
        self.assertIsNotNone(shades, "the picture should use exactly four colours")
        self.assertTrue(any(np.array_equal(shades, frame) for frame in picture_frames()))
        colours = {tuple(c) for c in np.array(image).reshape(-1, 3)}
        self.assertTrue(all(max(c) - min(c) <= 8 for c in colours), f"not grey: {sorted(colours)}")

        h.tap("b", 4)
        h.tick(150, render=True)
        h.pyboy.screen.image.save(ARTIFACTS / "cgb_dorm_tv_after.png")
        after = np.array(h.pyboy.screen.image.convert("RGB"))
        self.assertTrue(np.array_equal(room, after), "the room did not come back as it was")


if __name__ == "__main__":
    unittest.main()
