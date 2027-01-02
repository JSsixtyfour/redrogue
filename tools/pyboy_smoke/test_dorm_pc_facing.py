"""The Dorm PC answers only from the front, like every other PC."""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants


ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
SPRITE_FACING_UP, SPRITE_FACING_LEFT = 0x04, 0x08


class DormPCFacingTest(unittest.TestCase):
    def setUp(self) -> None:
        h = self.h = RedRogueHarness(ROOT, ARTIFACTS)
        self.addCleanup(h.close)
        dorm = parse_map_constants(ROOT / "constants" / "map_constants.asm")["SILPH_CO_DORM"]
        h.boot_debug1(dorm)
        # The plain DESK with no doll leaves the cell beside the PC free to stand on.
        h.write_sram_bytes("sRoomFurniture", [0, 0])
        h.write_sram_bytes("sRoomDecorSlots", [0] * 8)
        h.park_before_hijack(idle=True)
        h.call_routine("LoadMapData")
        h.tick(60)

    def step(self, direction: str) -> None:
        # Held until the step starts: turning toward the follower blocks for up to
        # 16 frames first. A blocked direction only turns.
        self.h.pyboy.button_press(direction)
        for _ in range(24):
            self.h.tick(1)
            if self.h.read8("wWalkCounter"):
                break
        self.h.pyboy.button_release(direction)
        self.h.tick(30)

    def stand(self, *moves: str, at: tuple[int, int], facing: int) -> None:
        for move in moves:
            self.step(move)
        self.assertEqual((self.h.read8("wXCoord"), self.h.read8("wYCoord")), at)
        self.assertEqual(self.h.read8("wSpritePlayerStateData1FacingDirection"), facing)

    def test_front_opens_and_side_does_not(self) -> None:
        h = self.h
        opened = h.hook_flag("RoomPC")
        self.stand(*["up"] * 6, "left", at=(1, 1), facing=SPRITE_FACING_LEFT)
        h.tap("a", 4)
        h.tick(90)
        self.assertEqual(opened["count"], 0, "the PC opened from the side")
        self.assertEqual(h.read8("wFontLoaded") & 1, 0, "a text box opened from the side")

        self.stand("down", "left", "up", at=(0, 2), facing=SPRITE_FACING_UP)
        h.tap("a", 4)
        h.tick(90)
        self.assertEqual(opened["count"], 1, "the PC did not open from the front")


if __name__ == "__main__":
    unittest.main()
