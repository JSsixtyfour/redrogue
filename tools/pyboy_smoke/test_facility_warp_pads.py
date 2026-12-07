"""Facility warp pads carry the player both ways (PROCEDURAL_SUBROOMS_PLAN Phase 2).

PFacPlacePads stores the pair in sProcFacilityGenScratch bytes 0-1 and stamps
block $2F at both sites; PFacArmPads points each end's warp at the other.
tools/pyboy_smoke/audit_facility_pad_sites.py --runtime checks placement over a
corpus. This rides the pads in the real engine: the entrance warp is
retargeted at pad A's warp so the player arrives standing on it, steps off
and back on, and must come out on pad B; then the same from B back to A.
Stepping off is always possible: the placement rule keeps all 8 quadrants
around a pad walkable.
"""

from __future__ import annotations

import io
import unittest
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_map_constants
from audit_facility_pad_sites import FIRST_PAD_WARP, PAD_BLOCK, pad_block, pad_pair

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
ENTRY_ATTEMPTS = 8


class FacilityWarpPadTest(unittest.TestCase):
    def setUp(self) -> None:
        self.maps = parse_map_constants(ROOT / "constants/map_constants.asm")
        self.h = RedRogueHarness(ROOT, ARTIFACTS)

    def tearDown(self) -> None:
        self.h.close()

    def pad_tile(self, pad: int) -> tuple[int, int]:
        x, y = pad_block(self.scratch, pad, self.layout)
        return 2 * y + 1, 2 * x + 1  # (wYCoord, wXCoord)

    def enter_with_pads(self) -> tuple[int, int]:
        """Enter a Facility whose layout got a pad pair; return (a, b), the pads
        as the ROM names them (ordinals, or sites in an older Facility)."""
        h = self.h
        facility = self.maps["PROCEDURAL_FACILITY"]
        h.boot_to_lobby(battle_count=11, encounter_kind=4)
        h.write8("wStageEvent", 0)
        lobby = io.BytesIO()
        h.save_state(lobby)
        for offset in range(ENTRY_ATTEMPTS):
            h.load_state(lobby)
            h.tick(offset * 7)  # a different RNG state at generation
            h.preload_and_enter_wild_area(facility, "facility")
            self.scratch = h.read_sram_bytes("sProcFacilityGenScratch", 2)
            pair = pad_pair(self.scratch)
            if pair:
                self.layout = h.read_bytes("wOverworldMap", 601)
                return pair
        self.fail(f"no layout with warp pads in {ENTRY_ATTEMPTS} entries")

    def ride(self, start: int, end: int) -> None:
        """Standing on pad `start`: step off, step back on, land on `end`.

        The terrain around a pad is always walkable, but a wandering wild mon
        can stand on any one neighbour (2026-12-07: a Psyduck west of the pad),
        so the first free side is used."""
        h = self.h
        facility = self.maps["PROCEDURAL_FACILITY"]
        y, x = self.pad_tile(start)
        sides = (("left", "right", 0, -1), ("up", "down", -1, 0),
                 ("down", "up", 1, 0), ("right", "left", 0, 1))
        for off, back, dy, dx in sides:
            h.move_tile(off)
            if (h.read8("wYCoord"), h.read8("wXCoord")) == (y + dy, x + dx):
                break
        else:
            self.fail(f"could not step off pad {start} on any side")
        h.pyboy.button_press(back)
        try:
            h.wait_until(
                lambda: (h.read8("wYCoord"), h.read8("wXCoord")) == self.pad_tile(end)
                and h.read8("hCurMap") == facility,
                f"pad {start} -> pad {end}",
                900,
            )
        finally:
            h.pyboy.button_release(back)
        h.tick(120)
        self.assertEqual((h.read8("wYCoord"), h.read8("wXCoord")), self.pad_tile(end),
                         "the player moved after landing (a re-warp or a slide)")

    def test_pads_carry_the_player_both_ways(self) -> None:
        h = self.h
        facility = self.maps["PROCEDURAL_FACILITY"]
        a, b = self.enter_with_pads()
        h.write8("wProcFacilityWildBudget", 0)  # no encounter mid-walk
        layout = h.read_bytes("wOverworldMap", 601)
        for pad in (a, b):
            x, y = pad_block(self.scratch, pad, layout)
            self.assertEqual(layout[81 + y * 26 + x], PAD_BLOCK, f"pad {pad} is not a pad block")
        battle_count = h.read8("wBattleCount")

        # Arrive standing on pad A through the retargeted entrance warp.
        h.wait_until(lambda: h.read8("wYCoord") == 39, "back on the entrance", 600)
        h.write8("wWarpEntries", 39, offset=0)  # re-arm: entry maps disarm their entrance on load
        h.write8("wWarpEntries", FIRST_PAD_WARP + a, offset=2)
        h.write8("wWarpEntries", facility, offset=3)
        h.pyboy.button_press("down")
        try:
            h.wait_until(lambda: (h.read8("wYCoord"), h.read8("wXCoord")) == self.pad_tile(a),
                         f"arrive on pad {a}", 900)
        finally:
            h.pyboy.button_release("down")
        h.tick(120)

        self.ride(a, b)
        self.ride(b, a)

        self.assertEqual(h.read_bytes("wOverworldMap", 601), layout, "a pad warp changed the map")
        self.assertEqual(h.read8("wBattleCount"), battle_count)
        self.assertEqual(h.read8("wWarpedFromWhichMap"), facility)


if __name__ == "__main__":
    unittest.main()
