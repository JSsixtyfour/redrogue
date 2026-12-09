"""CheckForEngagingTrainers' pre-filter never hides a trainer that would engage.

home/trainers.asm skips TrainerEngage (and the flag predef before it) for any
trainer whose sprite is off screen (IMAGEINDEX $ff) or in neither the player's
screen row (YPIXELS $3c) nor column (XPIXELS $40). That is only safe while
TrainerEngage itself can never engage such a trainer. This fuzzes the real
TrainerEngage: each sample loads one parked state on a trainer map, writes
random visibility, screen position, facing and sight range into a sprite slot,
calls TrainerEngage and reads whether it engaged (wTrainerSpriteOffset $ff).

Route 1 is an ordinary stage; the Facility runs StageEventLimitTrainerSight's
clamp. The test also requires engagements and filter-rejected calls to occur,
so it can fail. Negative control (measured 2026-12-09): a row-only filter
(dropping the XPIXELS $40 test) fails on Route 1 with 12 violations among 24
engagements; the real filter has 0 among 24, with 174 samples rejected.
"""
from __future__ import annotations

import io
import random
import unittest
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
IMAGEINDEX, YPIXELS, XPIXELS, FACING = 2, 4, 6, 9
SAMPLES = 400


def prefilter_passes(image: int, y: int, x: int) -> bool:
    """The asm pre-filter in CheckForEngagingTrainers, transcribed."""
    return image != 0xFF and (y == 0x3C or x == 0x40)


class TrainerSightPrefilterTest(unittest.TestCase):
    def fuzz(self, h: RedRogueHarness, seed: int) -> tuple[int, int, list]:
        h.park_before_hijack()
        parked = io.BytesIO()
        h.save_state(parked)
        base = h.address("wSpriteStateData1")
        slots = [s for s in range(1, 16) if h.pyboy.memory[base + s * 16] != 0]
        self.assertTrue(slots, "no sprites on the map")
        rng = random.Random(seed)
        engaged = rejected = 0
        violations = []
        for _ in range(SAMPLES):
            h.load_state(parked)
            slot = rng.choice(slots)
            image = 0xFF if rng.random() < 0.15 else rng.choice((0x00, 0x01, 0x10, 0x23))
            y = 0x3C if rng.random() < 0.4 else rng.randrange(0, 0x90, 4)
            x = 0x40 if rng.random() < 0.4 else rng.randrange(0, 0xA0, 4)
            facing = rng.choice((0x00, 0x04, 0x08, 0x0C))
            distance = rng.choice((0x00, 0x10, 0x20, 0x30, 0x40, 0x50))
            for offset, value in ((IMAGEINDEX, image), (YPIXELS, y), (XPIXELS, x), (FACING, facing)):
                h.pyboy.memory[base + slot * 16 + offset] = value
            h.write8("hActiveSpriteIndex", slot)
            h.write8("wTrainerSpriteOffset", slot << 4)
            h.write8("wTrainerEngageDistance", distance)
            result = h.call_routine("TrainerEngage", capture=lambda hh: hh.read8("wTrainerSpriteOffset"))
            passes = prefilter_passes(image, y, x)
            if result == 0xFF:
                engaged += 1
                if not passes:
                    violations.append((slot, image, y, x, facing, distance))
            if not passes:
                rejected += 1
        return engaged, rejected, violations

    def check(self, engaged, rejected, violations, where):
        self.assertEqual(violations, [], f"{where}: TrainerEngage engaged a trainer the pre-filter skips")
        self.assertGreater(engaged, 0, f"{where}: no engagement sampled, the test cannot fail")
        self.assertGreater(rejected, SAMPLES // 4, f"{where}: too few filter-rejected samples")

    def test_route1_stage(self):
        h = RedRogueHarness(ROOT, ARTIFACTS)
        try:
            h.boot_to_lobby()
            h.enter_stage_door1(MAPS["ROUTE_1"], description="Route 1")
            self.check(*self.fuzz(h, 1), "Route 1")
        finally:
            h.close()

    def test_facility_stage_event_clamp(self):
        h = RedRogueHarness(ROOT, ARTIFACTS)
        try:
            h.boot_to_lobby(encounter_kind=4, wild_type="facility")
            h.preload_and_enter_wild_area(MAPS["PROCEDURAL_FACILITY"], "facility")
            self.check(*self.fuzz(h, 2), "Facility")
        finally:
            h.close()


if __name__ == "__main__":
    unittest.main()
