"""Reordering moves with SELECT while Transformed must leave the mon's own moves alone.

SwapMovesInMenu (engine/battle/core.asm) used to swap the party mon's moves and PP too, as vanilla
does. A mon with fewer than four moves of its own could trade a real slot for an empty one: a Ditto
that knows only Transform became [empty, empty, Transform, empty]. Its next move menu opened on the
empty slot, listed nothing, and no move could be picked again (2027-01-01).

Real battles through FIGHT 2, with the swap made through the menu.
"""
from __future__ import annotations

import unittest
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
TRANSFORMED = 1 << 3  # wPlayerBattleStatus3
TARGET_MOVES = ("SPLASH", "GROWL", "LEER", "TAIL_WHIP")  # nothing that ends or disturbs the battle
NUM_MOVES = 4


class TransformMoveReorderTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        self.addCleanup(self.h.close)
        self.species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        self.moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        self.trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")

    def battle(self, own_moves: tuple[str, ...]) -> None:
        self.h.inject_fight2_spec(
            [{"species": self.species["DITTO"], "level": 50, "moves": [self.moves[m] for m in own_moves]}],
            [{"species": self.species["SNORLAX"], "level": 50,
              "moves": [self.moves[m] for m in TARGET_MOVES]}],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=0)
        self.menu = self.h.hook_flag("SelectMenuItem")
        self.loops = self.h.hook_flag("MainInBattleLoop")
        self.h.boot_fight2(seed=1)

    def read(self, struct: str) -> tuple[list[int], list[int]]:
        return (self.h.read_bytes(struct + "Moves", NUM_MOVES), self.h.read_bytes(struct + "PP", NUM_MOVES))

    def open_move_menu(self) -> None:
        start = self.menu["count"]
        for _ in range(120):
            if self.menu["count"] > start:
                self.h.tick(20)
                return
            self.h.tap("a", 2)
            self.h.tick(16)
        self.fail("the move menu never opened")

    def transform(self, move: str) -> None:
        """Play the first move and wait for the next round."""
        self.open_move_menu()
        start = self.loops["count"]
        for _ in range(300):
            self.h.tap("a", 2)
            self.h.tick(8)
            if self.loops["count"] > start:
                break
        self.assertGreater(self.loops["count"], start, "the turn never finished")
        self.assertTrue(self.h.read8("wPlayerBattleStatus3") & TRANSFORMED, f"{move} did not work")

    def swap_slots_one_and_three(self) -> None:
        self.open_move_menu()
        self.assertEqual(self.h.read8("hCurrentMenuItem"), 1, "the cursor starts on the first move")
        for button in ("select", "down", "down", "select"):
            self.h.tap(button, 2)
            self.h.tick(20)
        self.assertEqual(self.h.read8("wMenuItemToSwap"), 0, "the swap never finished")

    def check_transformed(self, move: str) -> None:
        self.battle((move,))
        self.transform(move)
        own_before, copied_before = self.read("wPartyMon1"), self.read("wBattleMon")
        self.assertEqual(own_before[0], [self.moves[move], 0, 0, 0])
        self.assertEqual(copied_before[0], [self.moves[m] for m in TARGET_MOVES])
        self.swap_slots_one_and_three()
        swapped = tuple([row[2], row[1], row[0], row[3]] for row in copied_before)
        self.assertEqual(self.read("wBattleMon"), swapped, "the copied moves can still be reordered")
        self.assertEqual(self.read("wPartyMon1"), own_before, "the mon's own moves and PP moved")

    def test_transform_keeps_the_mons_own_moves(self) -> None:
        self.check_transformed("TRANSFORM")

    def test_super_transform_keeps_the_mons_own_moves(self) -> None:
        self.check_transformed("SUPER_TRANSFORM")

    def check_disable_cleared(self, move: str) -> None:
        self.battle(("SPLASH", "GROWL", move))
        self.open_move_menu()
        self.h.write8("wPlayerDisabledMove", 2 << 4 | 7)  # Growl, the second move, for 7 more turns
        self.h.write8("wPlayerDisabledMoveNumber", self.moves["GROWL"])
        for _ in range(2):
            self.h.tap("down", 2)
            self.h.tick(20)
        self.assertEqual(self.h.read8("hCurrentMenuItem"), 3)
        start = self.loops["count"]
        for _ in range(300):
            self.h.tap("a", 2)
            self.h.tick(8)
            if self.loops["count"] > start:
                break
        self.assertTrue(self.h.read8("wPlayerBattleStatus3") & TRANSFORMED, f"{move} did not work")
        self.assertEqual(self.h.read_bytes("wPlayerDisabledMove", 1) + self.h.read_bytes("wPlayerDisabledMoveNumber", 1),
                         [0, 0], "a copied move inherited the Disable")

    def test_transform_clears_the_users_disable(self) -> None:
        self.check_disable_cleared("TRANSFORM")

    def test_super_transform_clears_the_users_disable(self) -> None:
        self.check_disable_cleared("SUPER_TRANSFORM")

    def test_an_enemys_super_transform_clears_only_its_own_disable(self) -> None:
        self.h.inject_fight2_spec(
            [{"species": self.species["SNORLAX"], "level": 50, "moves": [self.moves[m] for m in TARGET_MOVES]}],
            [{"species": self.species["DITTO"], "level": 50, "moves": [self.moves["SUPER_TRANSFORM"]]}],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=0)
        self.menu = self.h.hook_flag("SelectMenuItem")
        self.loops = self.h.hook_flag("MainInBattleLoop")
        self.h.boot_fight2(seed=1)
        self.open_move_menu()
        self.h.write8("wEnemyDisabledMove", 2 << 4 | 7)  # a slot it has no move in, so it can still act
        self.h.write8("wEnemyDisabledMoveNumber", self.moves["GROWL"])
        self.h.write8("wPlayerDisabledMove", 4 << 4 | 7)
        self.h.write8("wPlayerDisabledMoveNumber", self.moves["TAIL_WHIP"])
        start = self.loops["count"]
        for _ in range(300):
            self.h.tap("a", 2)
            self.h.tick(8)
            if self.loops["count"] > start:
                break
        self.assertTrue(self.h.read8("wEnemyBattleStatus3") & TRANSFORMED, "the enemy never transformed")
        self.assertEqual([self.h.read8("wEnemyDisabledMove"), self.h.read8("wEnemyDisabledMoveNumber")], [0, 0])
        self.assertEqual(self.h.read8("wPlayerDisabledMove") >> 4, 4, "the player's Disable must stay")
        self.assertEqual(self.h.read8("wPlayerDisabledMoveNumber"), self.moves["TAIL_WHIP"])

    def test_an_ordinary_reorder_still_moves_both_copies(self) -> None:
        self.battle(TARGET_MOVES)
        before = self.read("wPartyMon1")
        self.swap_slots_one_and_three()
        swapped = tuple([row[2], row[1], row[0], row[3]] for row in before)
        self.assertEqual(self.read("wBattleMon"), swapped)
        self.assertEqual(self.read("wPartyMon1"), swapped)


if __name__ == "__main__":
    unittest.main()
