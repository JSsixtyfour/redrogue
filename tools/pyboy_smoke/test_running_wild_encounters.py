"""Running steps roll for wild encounters, out of Debug mode.

TryDoWildEncounter gives up when wMovementFlags is non-zero (door exit, ledge,
fishing, spinning, warp). BIT_RUNNING lives in the same byte and stays set
through the end of the step, where the roll happens, so a whole-byte test
skipped every running step: holding B through a cave rolled only on the first
(walking) step after each turn. Measured 2026-12-04 on the pre-fix ROM: 0 of
192 running steps reached the roll; fixed, all of them did.

The walk is real (held d-pad and B in a procedural cave). Debug mode is cleared
so DetermineWildOpponent's deliberate Debug B-hold skip does not hide the gate,
and the cave's wild budget is 0 so a won roll is rejected without a battle.
"""

from __future__ import annotations

import unittest

from source_constants import parse_map_constants, parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT


class RunningWildEncounterTest(HarnessTestCase):
    def test_running_steps_reach_the_encounter_roll(self):
        h = self.harness
        assert h is not None
        maps = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
        ram = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
        running_bit = 1 << ram["BIT_RUNNING"]
        debug_bit = 1 << ram["BIT_DEBUG_MODE"]

        h.boot_to_lobby(battle_count=11, encounter_kind=4, wild_type="cave")
        # The lobby rolls a stage event with Random; an armed Burglar's arrival
        # text holds the player still, so a cycle change anywhere can turn this
        # walk into 0 steps (2026-12-09). The test is about running, not events.
        h.write8("wStageEvent", 0)
        h.preload_and_enter_wild_area(maps["PROCEDURAL_CAVE_1"], "cave")
        h.write8("wStatusFlags6", h.read8("wStatusFlags6") & ~debug_bit & 0xFF)
        h.write8("wProcCaveWildBudget", 0)
        h.write8("wRepelRemainingSteps", 0)
        h.write8("wNumberOfNoRandomBattleStepsLeft", 0)

        counts = {"running": 0, "running_past_gate": 0, "walking": 0}
        current = {"running": False}

        def entry(_context) -> None:
            current["running"] = bool(h.read8("wMovementFlags") & running_bit)
            counts["running" if current["running"] else "walking"] += 1

        def past_gate(_context) -> None:
            if current["running"]:
                counts["running_past_gate"] += 1

        hooks = (
            ("TryDoWildEncounter", entry),
            ("TryDoWildEncounter.notStandingOnDoorOrWarpTile", past_gate),
        )
        for label, callback in hooks:
            h.register_hook(label, callback)
        h.pyboy.button_press("b")
        try:
            for leg in range(12):
                direction = ("right", "down", "left", "up")[leg % 4]
                h.pyboy.button_press(direction)
                h.tick(60)
                h.pyboy.button_release(direction)
                h.tick(2)
                self.assertEqual(h.read8("hIsInBattle"), 0, "a battle interrupted the walk")
        finally:
            h.pyboy.button_release("b")
            for label, callback in hooks:
                h.unregister_hook(label, callback)

        # Measured 2026-12-04: ~50 running steps in 12 legs.
        self.assertGreaterEqual(counts["running"], 20, f"too few running steps: {counts}")
        # A warp or door tile legitimately stops a step before the gate's
        # successor, so allow a couple; before the fix this was 0.
        self.assertGreaterEqual(
            counts["running_past_gate"], counts["running"] - 2,
            f"running steps skipped the wild encounter check: {counts}",
        )


if __name__ == "__main__":
    unittest.main()
