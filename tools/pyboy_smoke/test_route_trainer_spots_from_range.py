"""An ordinary route trainer still spots the player from more than one tile away.

CheckForEngagingTrainers (home/trainers.asm) skips the full sight check for any
trainer that is off screen or in neither the player's screen row nor column
(2026-12-09 performance pre-filter). test_trainer_sight_prefilter fuzzes the
sight check itself, and the procedural tests cover the adjacent-only stage
events and beaten trainers; this is the end-to-end case they leave out. The
player walks onto Route 1 from its stage door and heads left along row 28, into
a trainer's line of sight. The trainer must start walking up
(TrainerWalkUpToPlayer) from at least two tiles away, lined up with the player.
Measured 2026-12-09: Route 1's Youngster (slot 2, sight 3) engages from 3 tiles
on the same screen row and walks up to the player. Passes on 470589d7 (before
the pre-filter) and b072ddc3. Control: with the pre-filter's row test NOPed out
of a copy of the new ROM (`cp $3c / jr z` -> the column test only), it fails.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
PLAYER_Y, PLAYER_X = 0x3C, 0x40  # the player's fixed screen position


class RouteTrainerSpotsFromRangeTest(unittest.TestCase):
    def test_trainer_walks_up_from_range(self) -> None:
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        self.addCleanup(h.close)
        h.boot_to_lobby()
        h.enter_stage_door1(MAPS["ROUTE_1"], description="route1")
        h.tick(10)
        engaged = []

        def walk_up(_):
            slot = h.read8("hActiveSpriteIndex")
            base = h.address("wSpriteStateData1") + slot * 16
            y, x = h.pyboy.memory[base + 4], h.pyboy.memory[base + 6]
            engaged.append((slot, y, x, h.read8("wXCoord"), h.read8("wYCoord")))

        h.register_hook("TrainerWalkUpToPlayer", walk_up)
        # The first "up" only turns the player; the second steps onto row 28.
        moves = [("up", 1)] * 2 + [("left", 1)] * 8
        for direction, _ in moves:
            if engaged:
                break
            h.pyboy.button_press(direction)
            h.tick(18)
            h.pyboy.button_release(direction)
            h.tick(20)
        self.assertTrue(engaged, "no trainer engaged along row 28 of Route 1")
        slot, y, x, px, py = engaged[0]
        lined_up = y == PLAYER_Y or x == PLAYER_X
        self.assertTrue(lined_up, f"engaged trainer {slot} not lined up: screen ({x:#x}, {y:#x})")
        tiles = max(abs(y - PLAYER_Y), abs(x - PLAYER_X)) // 16
        self.assertGreaterEqual(tiles, 2, f"trainer {slot} engaged from {tiles} tile(s), not from range")


if __name__ == "__main__":
    unittest.main()
