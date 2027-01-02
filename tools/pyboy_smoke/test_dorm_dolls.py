"""Dorm dolls on changed furniture and on the LONG DESK.

Leaving the Room PC must put every doll on its new spot from the first frame
the room is visible (engine/events/dorm_dolls.asm), and both LONG DESK dolls
must answer from the cells in front of and beside the desk. Dolls always face
down, so the Dorm does not load their walking frames.
"""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants


ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"

DESK, LONG_DESK = 0, 1
DOLLS = [0, 0, 0, 0, 0, 0, 8, 1]  # PC spots 1 and 2


class DormDollsTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        self.dorm = parse_map_constants(ROOT / "constants" / "map_constants.asm")["SILPH_CO_DORM"]

    def tearDown(self) -> None:
        self.h.close()

    def enter(self, desk: int, dolls=DOLLS) -> None:
        h = self.h
        h.boot_debug1(self.dorm)
        h.write_sram_bytes("sRoomFurniture", [0, desk])
        h.write_sram_bytes("sRoomDecorSlots", dolls)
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

    def position(self) -> tuple[int, int]:
        return self.h.read8("wXCoord"), self.h.read8("wYCoord")

    def go(self, *moves: str, to: tuple[int, int]) -> None:
        """Each move is a direction, or direction*count; a blocked one only turns."""
        for move in moves:
            direction, _, count = move.partition("*")
            for _ in range(int(count or 1)):
                self.step(direction)
        self.assertEqual(self.position(), to, "the walk ended elsewhere")

    def screen_xy(self, slot: int) -> tuple[int, int]:
        return (self.h.read8("wSpriteStateData1", slot * 16 + 6),
                self.h.read8("wSpriteStateData1", slot * 16 + 4))

    def expected_xy(self, column: int, row: int) -> tuple[int, int]:
        px, py = self.position()
        return (0x40 + 16 * (column - px)) & 0xFF, (0x3C + 16 * (row - py)) & 0xFF

    def change_desk_at_the_pc(self, desk: int, spots: dict[int, tuple[int, int]]) -> None:
        h = self.h
        self.go("up*5", "left", "up", to=(0, 2))
        h.tap("a", 4)
        h.tick(60)
        for _ in range(40):
            if h.read8("wMaxMenuItem") >= 3 and h.read8("wTopMenuItemY") == 2:
                break
            h.tap("a", 4)
            h.tick(20)
        h.write_sram_bytes("sRoomFurniture", [0, desk])
        settled = h.hook_flag("DormSettleDolls")
        h.tap("b", 4)
        h.wait_until(lambda: settled["count"], "log off", 300)
        h.tick(2)
        for frame in range(150):
            for slot, spot in spots.items():
                self.assertEqual(self.screen_xy(slot), self.expected_xy(*spot),
                                 f"doll {slot} is off its spot {frame} frames after log off")
            h.tick(1)
        for slot in spots:
            self.assertNotEqual(h.read8("wSpriteStateData1", slot * 16 + 2), 0xFF, f"doll {slot} is hidden")

    def test_long_desk_lifts_its_dolls_at_once(self) -> None:
        self.enter(DESK)
        self.change_desk_at_the_pc(LONG_DESK, {7: (1, 0), 8: (2, 0)})

    def test_plain_desk_brings_its_doll_back_down_at_once(self) -> None:
        self.enter(LONG_DESK)
        self.change_desk_at_the_pc(DESK, {7: (1, 1)})
        self.assertEqual(self.h.read8("wSpriteStateData1", 8 * 16 + 2), 0xFF, "doll 8 has no spot")

    def check(self) -> int:
        """Press A; the slot of the doll that spoke, or 0."""
        h = self.h
        # +1: the label itself is the text_asm command byte, which never executes
        bank, address = h.symbols.get("RoomDecorationText")
        spoke: list[int] = []
        h.pyboy.hook_register(bank, address + 1,
                              lambda _context: spoke.append(h.read8("hActiveSpriteIndex")), None)
        try:
            h.tap("a", 4)
            h.tick(90)
            for slot in range(1, 9):
                self.assertEqual(h.read8("wSpriteStateData1", slot * 16 + 9), 0,
                                 f"doll {slot} turned to the player")
            for _ in range(8):
                if not h.read8("wFontLoaded") & 1:
                    break
                h.tap("b", 4)
                h.tick(40)
        finally:
            h.pyboy.hook_deregister(bank, address + 1)
        self.assertEqual(h.read8("wFontLoaded") & 1, 0, "the text did not close")
        self.assertLessEqual(len(spoke), 1, "a doll spoke twice")
        return spoke[0] if spoke else 0

    def test_long_desk_dolls_answer_from_the_front_and_the_side(self) -> None:
        self.enter(LONG_DESK)
        self.go("up*5", "up", to=(1, 2))
        self.assertEqual(self.check(), 7, "spot 1 from below")
        self.go("right", "up", to=(2, 2))
        self.assertEqual(self.check(), 8, "spot 2 from below")
        self.go("right", "up", "left", to=(3, 1))
        self.assertEqual(self.check(), 8, "spot 2 from the side")
        self.go("down", to=(3, 2))

    def test_empty_long_desk_says_nothing(self) -> None:
        self.enter(LONG_DESK, [0] * 8)
        self.go("up*5", "up", to=(1, 2))
        self.assertEqual(self.check(), 0)

    def test_plain_desk_doll_still_answers(self) -> None:
        self.enter(DESK)
        self.go("up*5", "up", to=(1, 2))
        self.assertEqual(self.check(), 7)

    def test_bedside_doll_does_not_turn_to_the_player(self) -> None:
        self.enter(DESK, [1, 0, 0, 0, 0, 0, 0, 0])   # at (1,6)
        self.go("right", "up", "left", to=(2, 6))
        self.assertEqual(self.check(), 1)

    def close_menu(self, dolls: list[int]) -> tuple[int, list[bytes], list[bytes]]:
        """Frames the START menu's sprite reload took, and VRAM before and after:
        standing tiles of image bases 3-10, then the follower's walking tiles."""
        h = self.h
        self.enter(LONG_DESK, dolls)
        h.write_sram_bytes("sRoomFurniture", [0x30, LONG_DESK])  # all eight spots live
        h.park_before_hijack(idle=True)
        h.call_routine("LoadMapData")
        h.tick(60)

        def tiles() -> list[bytes]:
            return [bytes(h.pyboy.memory[start:end]) for start, end in
                    ((0x8000 + 2 * 192, 0x8000 + 10 * 192), (0x8800 + 192, 0x8800 + 2 * 192))]

        before = tiles()
        marks: dict[str, int] = {}
        for label in ("CloseTextDisplay", "LoadPlayerSpriteGraphics"):
            h.register_hook(label, lambda _context, name=label: marks.setdefault(name, h.pyboy.frame_count))
        h.tap("start", 4)
        h.tick(60)
        marks.clear()
        h.tap("b", 4)
        h.tick(120)
        return marks["LoadPlayerSpriteGraphics"] - marks["CloseTextDisplay"], before, tiles()

    def test_dolls_do_not_reload_walking_frames(self) -> None:
        empty, _, _ = self.close_menu([0] * 8)
        self.h.close()
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        full, before, after = self.close_menu([1, 2, 3, 8, 12, 13, 14, 15])
        print(f"sprite reload: {empty} frames empty, {full} with eight dolls")
        self.assertLessEqual(full, empty + 1)
        self.assertTrue(any(before[0]))
        self.assertEqual(after[0], before[0], "a doll's standing tiles changed")
        self.assertNotEqual(self.h.read8("wSprite15StateData1"), 0, "no follower to check")
        self.assertEqual(after[1], before[1], "the follower's walking tiles were not restored")


if __name__ == "__main__":
    unittest.main()
