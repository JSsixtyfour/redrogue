"""The Dorm TV's full-screen two-frame picture (engine/events/dorm_tv.asm).

Each furniture choice that puts a TV in the Dorm is checked through the real
hidden event: the picture's tiles reach VRAM, the two frames alternate with no
frame drawn half from each, and leaving restores every tile pattern, the
background map region frame 2 borrowed, and the window's tilemap bit. Furniture
that puts a decoration doll on a TV cell must still let the doll be talked to.
"""

from __future__ import annotations

from pathlib import Path
import unittest

import numpy as np
from PIL import Image

from harness import RedRogueHarness
from source_constants import parse_map_constants


ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"

TOP_TV, TOP_TV_GAME, TOP_COUCH = 5, 6, 8
MIDDLE_TV_GAME, MIDDLE_SPACESHIP = 4, 5
SCREEN_AREA = 20 * 18
LCDC_WIN_MAP = 1 << 6
PICTURE_FRAMES = 150


def picture_frames() -> list[np.ndarray]:
    """The two 160x144 frames as shade indexes, 0 = white ... 3 = black."""
    png = np.array(Image.open(ROOT / "gfx/fullscreen/dorm_tv.png").convert("L"))
    shades = np.zeros(png.shape, dtype=np.uint8)
    for index, grey in enumerate((255, 170, 85, 0)):
        shades[png == grey] = index
    return [shades[:144], shades[144:]]


def screen_shades(image: Image.Image) -> np.ndarray | None:
    """The screen as shade indexes by brightness, or None unless it has 4 shades."""
    grey = np.array(image.convert("L"))
    values = sorted(set(grey.flatten().tolist()), reverse=True)
    if len(values) != 4:
        return None
    shades = np.zeros(grey.shape, dtype=np.uint8)
    for index, value in enumerate(values):
        shades[grey == value] = index
    return shades


class DormTV:
    """Boot into the Dorm with a furniture layout and walk to a spot."""

    def __init__(self, test: unittest.TestCase, *, cgb: bool = False):
        self.test = test
        self.h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=cgb)
        self.maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")

    def close(self) -> None:
        self.h.close()

    def park(self) -> None:
        # Same VBlank-context park as test_room_decor_new_pieces.
        h = self.h
        for _ in range(10):
            pc = h.pyboy.register_file.PC
            if h.address("VBlank") <= pc < h.address("DelayFrame"):
                return
            name = h.symbols.nearest(h.read8("hLoadedROMBank"), pc) or ""
            if name.startswith("PrepareOAMData"):
                return
            h.tick(1)
        self.test.fail("could not park in a VBlank context")

    def enter(self, furniture: int, dolls=(0,) * 8) -> None:
        h = self.h
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        h.write_sram_bytes("sRoomFurniture", [furniture, 0])
        h.write_sram_bytes("sRoomDecorSlots", list(dolls))
        self.park()
        h.call_routine("LoadMapData")
        h.tick(30)

    def enter_through_the_door(self, furniture: int, dolls=(0,) * 8) -> None:
        """Same layout as enter, applied by leaving and coming back in. On CGB a
        frame does not end at a parkable boundary in the Dorm (it ends in the
        sound engine), so LoadMapData cannot be called directly there."""
        h = self.h
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        h.write_sram_bytes("sRoomFurniture", [furniture, 0])
        h.write_sram_bytes("sRoomDecorSlots", list(dolls))
        for _ in range(6):
            if h.read8("wXCoord") >= 4:
                break
            self.step("right")
        self.step("down")
        h.wait_until(lambda: h.read8("hCurMap") == self.maps["SILPH_CO_B1F"], "Silph Co B1F", 600)
        h.tick(60)
        self.step("up")
        h.wait_until(lambda: h.read8("hCurMap") == self.maps["SILPH_CO_DORM"], "the Dorm again", 600)
        h.tick(90)

    def step(self, direction: str) -> None:
        # A short press walks exactly one tile in this small room.
        self.h.pyboy.button_press(direction)
        self.h.tick(3)
        self.h.pyboy.button_release(direction)
        self.h.tick(30)

    def stand_facing_up(self, x: int, y: int) -> None:
        h = self.h
        for _ in range(10):
            if h.read8("wYCoord") <= y:
                break
            self.step("up")
        for _ in range(10):
            if h.read8("wXCoord") >= x:
                break
            self.step("right")
        self.step("up")  # blocked: only turns to face the cell above
        self.test.assertEqual((h.read8("wXCoord"), h.read8("wYCoord")), (x, y), "walk was blocked")

    def vram(self, start: int, end: int) -> bytes:
        return bytes(self.h.pyboy.memory[address] for address in range(start, end))


class DormTVAssetTest(unittest.TestCase):
    def test_picture_fits_the_background_tile_space(self) -> None:
        tiles = (ROOT / "gfx/fullscreen/dorm_tv.2bpp").read_bytes()
        tilemap = (ROOT / "gfx/fullscreen/dorm_tv.tilemap").read_bytes()
        self.assertLessEqual(len(tiles), 256 * 16)
        self.assertEqual(len(tilemap), 2 * SCREEN_AREA)
        self.assertLess(max(tilemap), len(tiles) // 16)


class DormTVRuntimeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.tv = DormTV(self)
        self.h = self.tv.h

    def tearDown(self) -> None:
        self.tv.close()

    def watch(self, name: str) -> None:
        """Press A at the TV, record every frame, press B, check the restore."""
        h, tv = self.h, self.tv
        patterns = tv.vram(0x8000, 0x9800)
        background = tv.vram(0x9800, 0x9C00)
        shows = h.hook_flag("DormTVShow")
        frames = picture_frames()
        h.tap("a", 4)
        seen = []
        for _ in range(PICTURE_FRAMES):
            h.tick(1, render=True)
            shades = screen_shades(h.pyboy.screen.image)
            if shades is None:
                seen.append("-")
            elif np.array_equal(shades, frames[0]):
                seen.append("1")
            elif np.array_equal(shades, frames[1]):
                seen.append("2")
            else:
                seen.append("x")
        h.pyboy.screen.image.save(ARTIFACTS / f"dorm_tv_{name}.png")
        self.assertEqual(shows["count"], 1, "the TV did not open")
        shown = "".join(seen).strip("-")
        # One fade-in frame may be drawn while the palette changes mid-frame;
        # after that every frame is a whole picture frame.
        body = shown[1:] if shown.startswith("x") else shown
        self.assertNotIn("x", body, f"a frame mixed the two pictures: {shown}")
        self.assertIn("12", body, f"frame 2 never followed frame 1: {shown}")
        self.assertIn("21", body, f"frame 1 never came back: {shown}")

        h.tap("b", 4)
        h.tick(150, render=True)
        self.assertEqual(h.read8("hWY"), 0x90, "the text window did not close")
        self.assertEqual(tv.vram(0x8000, 0x9800), patterns, "tile patterns were not restored")
        self.assertEqual(tv.vram(0x9800, 0x9C00), background, "vBGMap0 was not restored")
        self.assertTrue(h.pyboy.memory[0xFF40] & LCDC_WIN_MAP, "the window must read vBGMap1 again")
        self.assertEqual(h.read8("hUpdateSpritesEnabled"), 1)

    def test_wall_tv(self) -> None:
        self.tv.enter(TOP_TV)
        self.tv.stand_facing_up(5, 2)
        self.watch("wall")

    def test_wall_tv_game_console(self) -> None:
        self.tv.enter(TOP_TV_GAME)
        self.tv.stand_facing_up(5, 3)
        self.watch("wall_game")

    def test_table_tv_game_console(self) -> None:
        self.tv.enter(MIDDLE_TV_GAME << 4)
        self.tv.stand_facing_up(3, 6)
        self.watch("table")

    def check_from(self, furniture: int, route: list[str], cell: tuple[int, int], facing: int) -> None:
        """Walk the route, press A at the TV from there, expect no picture."""
        h, tv = self.h, self.tv
        tv.enter(furniture)
        for _ in range(10):
            if h.read8("wYCoord") <= 6:
                break
            tv.step("up")
        for _ in range(10):
            if h.read8("wXCoord") >= 4:
                break
            tv.step("right")
        for direction in route:
            tv.step(direction)
        self.assertEqual((h.read8("wXCoord"), h.read8("wYCoord")), cell, "walk was blocked")
        self.assertEqual(h.read8("wSpritePlayerStateData1FacingDirection"), facing)
        asked = h.hook_flag("DormTVHiddenEvent")
        shows = h.hook_flag("DormTVShow")
        h.tap("a", 4)
        h.tick(60)
        self.assertEqual(asked["count"], 1, "the player is not next to a TV cell")
        self.assertEqual(shows["count"], 0, "the TV opened from the side or back")

    def test_table_console_from_the_side(self) -> None:
        self.check_from(MIDDLE_TV_GAME << 4, ["up", "left"], (4, 5), 8)

    def test_table_tv_from_the_side(self) -> None:
        self.check_from(MIDDLE_TV_GAME << 4, ["up", "up", "left"], (4, 4), 8)

    def test_table_tv_from_behind(self) -> None:
        self.check_from(MIDDLE_TV_GAME << 4, ["up", "up", "up", "left", "down"], (3, 3), 0)

    def test_wall_console_from_the_side(self) -> None:
        self.check_from(TOP_TV_GAME, ["up"] * 4 + ["right"], (4, 2), 12)

    def check_held(self, *buttons: str) -> None:
        """Buttons held from before the TV opens must not freeze or close it."""
        h, tv = self.h, self.tv
        tv.enter(TOP_TV)
        tv.stand_facing_up(5, 2)
        shows = h.hook_flag("DormTVShow")
        swaps = h.hook_flag("DormTVSwapFrame")
        exits = h.hook_flag("DormTVShow.exit")
        for button in buttons:
            h.pyboy.button_press(button)
            h.tick(2)
        h.tick(PICTURE_FRAMES)
        self.assertEqual(shows["count"], 1, "the TV did not open")
        self.assertGreaterEqual(swaps["count"], 2, "a held button froze the animation")
        self.assertEqual(exits["count"], 0, "a held button closed the TV")
        for button in buttons:
            h.pyboy.button_release(button)
        h.tick(10)
        self.assertEqual(exits["count"], 0, "letting go closed the TV")
        h.tap("a", 4)
        h.tick(60)
        self.assertEqual(exits["count"], 1, "a new press did not close the TV")
        self.assertEqual(shows["count"], 1, "the closing press opened the TV again")

    def test_a_held_while_opening(self) -> None:
        self.check_held("a")

    def test_b_held_while_opening(self) -> None:
        self.check_held("b", "a")

    def test_doll_on_a_tv_cell_still_talks(self) -> None:
        """The couch puts the TOP doll on the wall TV's cell, (5,1)."""
        h, tv = self.h, self.tv
        tv.enter(TOP_COUCH, (0, 0, 8, 0, 0, 0, 0, 0))
        tv.stand_facing_up(5, 2)
        declined = h.hook_flag("DormTVHiddenEvent")
        shows = h.hook_flag("DormTVShow")
        text_ids = []
        texts = h.hook_flag("DisplayTextID", lambda: text_ids.append(h.read8("hTextID")))
        h.tap("a", 4)
        h.tick(60)
        self.assertEqual(declined["count"], 1, "the TV cell's hidden event should be checked first")
        self.assertEqual(shows["count"], 0, "no TV is placed")
        self.assertEqual(texts["count"], 1, "the doll's text did not open")
        self.assertEqual(text_ids, [3], "expected the TOP doll's text (slot 3)")


if __name__ == "__main__":
    unittest.main()
