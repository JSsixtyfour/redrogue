"""TURN REWIND after the moves were reordered with SELECT puts each PP back on its own move.

The snapshot keeps PP and the disabled move by slot. A reorder between the snapshot and the rewind used
to leave them in the old order, so the rewind gave each swapped move the other's PP and PP Ups, in the
party too, and a Disable landed on the other move (2027-01-01).

Real battles through FIGHT 2: the snapshot is taken by a real turn and the swap made through the menu.
"""
from __future__ import annotations

import unittest

import test_transform_move_reorder as reorder  # as a module: an imported TestCase would run here too
from source_constants import parse_rgbds_constants

OWN_MOVES = ("SPLASH", "GROWL", "LEER", "TAIL_WHIP")
PP = (10, 20 | 1 << 6, 30 | 3 << 6, 5)  # different counts and PP Ups on each


class TurnRewindMoveReorderTest(unittest.TestCase):
    setUp = reorder.TransformMoveReorderTest.setUp
    battle = reorder.TransformMoveReorderTest.battle
    read = reorder.TransformMoveReorderTest.read
    open_move_menu = reorder.TransformMoveReorderTest.open_move_menu
    transform = reorder.TransformMoveReorderTest.transform
    swap_slots_one_and_three = reorder.TransformMoveReorderTest.swap_slots_one_and_three

    def own_turn_rewind(self) -> None:
        """TURN REWIND owned and equipped: bits 0 and 1 of its pair in sKeyItemsBitfield."""
        items = parse_rgbds_constants(reorder.ROOT / "constants/item_constants.asm")
        self.h.park_before_hijack()
        self.h.write8("wCurItem", items["TURN_REWIND"])
        self.h.call_routine("OwnKeyItem")

    def play_first_move(self) -> None:
        self.open_move_menu()
        start = self.loops["count"]
        for _ in range(300):
            self.h.tap("a", 2)
            self.h.tick(8)
            if self.loops["count"] > start:
                return
        self.fail("the turn never finished")

    def rewind(self) -> None:
        self.h.tap("b", 2)
        self.h.tick(20)
        self.h.park_before_hijack()
        self.h.call_routine("TurnRewindRestore", limit=300)

    def by_move(self, struct: str) -> dict[int, int]:
        return dict(zip(*self.read(struct)))

    def snapshot(self) -> list[int]:
        buffer = self.h.read_sram_bytes("sTurnRewindBuf", 34)
        self.assertEqual(buffer[0], self.h.read8("wPlayerMonNumber"), "the turn took no snapshot")
        return buffer

    def test_each_move_gets_its_own_pp_back(self) -> None:
        self.battle(OWN_MOVES)
        self.own_turn_rewind()
        for slot, value in enumerate(PP):
            self.h.write8("wBattleMonPP", value, offset=slot)
            self.h.write8("wPartyMon1PP", value, offset=slot)
        before = self.by_move("wBattleMon")
        self.play_first_move()
        self.assertEqual(self.snapshot()[4:8], list(PP))
        self.swap_slots_one_and_three()
        self.rewind()
        self.assertEqual(self.by_move("wBattleMon"), before)
        self.assertEqual(self.by_move("wPartyMon1"), before)

    def test_picked_from_the_item_list_then_played_on(self) -> None:
        self.battle(OWN_MOVES)
        self.own_turn_rewind()
        self.h.write8("wTurnRewindUsages", 2)
        for slot, value in enumerate(PP):
            self.h.write8("wBattleMonPP", value, offset=slot)
            self.h.write8("wPartyMon1PP", value, offset=slot)
        before = self.by_move("wBattleMon")
        self.play_first_move()
        self.swap_slots_one_and_three()
        restored = self.h.hook_flag("TurnRewindRestore")
        self.h.tap("b", 2)     # back to FIGHT
        self.h.tick(30)
        self.h.tap("down", 2)  # ITEM
        self.h.tick(20)
        self.h.tap("a", 2)
        self.h.tick(60)
        self.h.tap("a", 2)     # TURN REWIND, the only item
        self.h.tick(60)
        self.assertEqual(restored["count"], 1, "the item list never used TURN REWIND")
        self.assertEqual(self.h.read8("wTurnRewindUsages"), 1)
        self.assertEqual(self.by_move("wBattleMon"), before)
        self.assertEqual(self.by_move("wPartyMon1"), before)
        for _ in range(20):    # close the text and the list, back to the battle menu
            self.h.tap("b", 2)
            self.h.tick(16)
        self.h.tap("up", 2)
        self.h.tick(20)
        self.play_first_move()
        used = self.moves[OWN_MOVES[2]]  # now in the first slot
        before[used] -= 1
        self.assertEqual(self.by_move("wBattleMon"), before)
        self.assertEqual(self.by_move("wPartyMon1"), before)

    def test_a_disabled_move_stays_the_disabled_one(self) -> None:
        self.battle(OWN_MOVES)
        self.own_turn_rewind()
        self.h.write8("wPlayerDisabledMove", 3 << 4 | 7)  # the third move, for 7 more turns
        self.h.write8("wPlayerDisabledMoveNumber", self.moves[OWN_MOVES[2]])
        self.play_first_move()
        self.assertEqual(self.snapshot()[27] >> 4, 3)
        self.swap_slots_one_and_three()
        self.rewind()
        self.assertEqual(self.h.read8("wPlayerDisabledMove"), 1 << 4 | 7)
        self.assertEqual(self.read("wBattleMon")[0][0], self.h.read8("wPlayerDisabledMoveNumber"))

    def test_while_transformed_only_the_copied_moves_are_rewound(self) -> None:
        self.battle(("TRANSFORM",))
        self.own_turn_rewind()
        self.transform("TRANSFORM")
        own = self.read("wPartyMon1")
        for slot, value in enumerate((5, 4, 3, 2)):
            self.h.write8("wBattleMonPP", value, offset=slot)
        before = self.by_move("wBattleMon")
        self.play_first_move()
        self.swap_slots_one_and_three()
        self.rewind()
        self.assertEqual(self.by_move("wBattleMon"), before)
        self.assertEqual(self.read("wPartyMon1"), own)


if __name__ == "__main__":
    unittest.main()
