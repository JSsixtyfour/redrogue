"""A trainer who spots the player as a ledge hop lands holds them in place (FOLLOWUPS #147).

At 60 FPS the hop advances every other frame, on a half-step that flips while the player walks. A hop
that began on half-step 1 landed one count short of its last step, with BIT_LEDGE_OR_FISHING still set.
The trainer check runs on that frame. The hop then only ended on the player's next step, which also
cleared the input lock, so the player could walk away while the trainer walked up.

Route 3, real map and trainer: hop down from (24, 6) into the Lass's sight at (28, 8). Only the arrival
position is set. The same stuck hop softlocked Route 25's entrance text from ledges that cannot be reached
on foot. Control: on 2316ddfed the 60 FPS cases that begin on half-step 1 fail and the rest pass.
"""
from __future__ import annotations

import io
import unittest
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm")
HOPPING = 1 << RAM["BIT_LEDGE_OR_FISHING"]
FPS60 = 1 << RAM["BIT_60_FPS"]
EDGE, LANDING = (24, 6), (24, 8)


def position(h) -> tuple[int, int]:
    return h.read8("wXCoord"), h.read8("wYCoord")


def enter_at(h, map_id: int, x: int, y: int) -> None:
    """Take the lobby's first stage door to map_id, arriving at step (x, y), follower included."""
    def arrive(_context) -> None:
        if h.read8("hCurMap") != map_id:
            return
        width = h.read8("wCurMapWidth")
        view = h.address("wOverworldMap") + 7 + width + (width + 6) * (y >> 1) + (x >> 1)
        h.write8("wCurrentTileBlockMapViewPointer", view & 0xFF)
        h.write8("wCurrentTileBlockMapViewPointer", view >> 8, offset=1)
        for label, value in (("wYCoord", y), ("wXCoord", x), ("wYBlockCoord", y & 1), ("wXBlockCoord", x & 1)):
            h.write8(label, value)

    h.register_hook("FGResolveArrival", arrive)
    try:
        h.enter_stage_door1(map_id, description=f"map {map_id}")
    finally:
        h.unregister_hook("FGResolveArrival", arrive)


class LedgeHopTest(unittest.TestCase):
    CGB = False

    def test_spotted_on_landing(self) -> None:
        cgb = self.CGB
        h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=cgb)
        self.addCleanup(h.close)
        h.boot_to_lobby()
        enter_at(h, parse_map_constants(ROOT / "constants/map_constants.asm")["ROUTE_3"], *EDGE)
        self.assertEqual(position(h), EDGE)
        saved = io.BytesIO()
        h.save_state(saved)
        spotted: list[tuple] = []
        h.register_hook("TrainerWalkUpToPlayer", lambda _: spotted.append(
            (position(h), h.read8("wMovementFlags") & HOPPING)))
        for fps in (FPS60, 0):
            for half_step, held in ((0, None), (0, "left"), (1, None), (1, "left"), (1, "down")):
                with self.subTest(cgb=cgb, fps60=bool(fps), half_step=half_step, held=held):
                    saved.seek(0)
                    h.load_state(saved)
                    h.write8("wOptions2", h.read8("wOptions2") & ~FPS60 | fps)
                    h.tick(4)
                    spotted.clear()
                    h.pyboy.button_press("down")
                    for _ in range(40):
                        if h.read8("wMovementFlags") & HOPPING:
                            break
                        h.tick(1)
                    self.assertTrue(h.read8("wMovementFlags") & HOPPING, "no hop started")
                    h.write8("wSpritePlayerStateData2", half_step, offset=0x0A)
                    h.pyboy.button_release("down")
                    for _ in range(200):
                        if spotted:
                            break
                        h.tick(1)
                    self.assertEqual(spotted, [(LANDING, 0)], "(position, hop flag) when spotted")
                    if held:
                        h.pyboy.button_press(held)
                    for _ in range(110):  # the Lass is still walking over
                        h.tick(1)
                        self.assertEqual(position(h), LANDING, "the player walked away from the trainer")
                        self.assertFalse(h.read8("wMovementFlags") & HOPPING, "the hop never ended")
                    if held:
                        h.pyboy.button_release(held)


if __name__ == "__main__":
    unittest.main()
