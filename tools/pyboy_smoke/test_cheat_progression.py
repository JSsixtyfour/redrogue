"""Active expansion overrides must neither grant nor erase story progress."""

import io

from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

SELECTIONS = (0x81, 0x83, 0x85, 0x87, 0x8F)


class CheatProgressionTest(HarnessTestCase):
    def test_everything_reaches_endless_prompt_without_ai_win(self):
        h = self.harness
        h.boot_fight2(seed=1)
        events = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
        prompt = h.hook_flag("EndlessOffer.eligible")
        h.park_before_hijack()
        h.write8("wEventFlags", 0, offset=events["EVENT_AI_DEFEATED"] // 8)
        h.write8("wEndlessDebugOverride", 0)
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [0x8F])
        # Stop at the first screen operation. The hijacked call cannot wait for VBlank.
        h.probe_routine_until("EndlessOffer", lambda: bool(prompt["count"]), limit=10)

    def test_cycle_preserves_story_and_saves_active_selection(self):
        h = self.harness
        h.boot_fight2(seed=1)
        baseline = io.BytesIO()
        h.save_state(baseline)
        events = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
        event_offset = events["EVENT_RIVAL_CHAMPION_DEFEATED"] // 8
        # Before Johto, after Johto, after Warp, and after the final boss.
        # Keep lower story bits distinct to catch whole-byte overwrites too.
        # The cursor is read as OptCycleCheat leaves it, at its own ret: the
        # parked battle menu owns hCurrentMenuItem, and call_routine lets it
        # run to the end of the frame, which zeroed it on some cycles.
        cursor = {}
        h.register_hook("OptCycleCheat.done", lambda _ctx:
                        cursor.update(value=h.read8("hCurrentMenuItem")))
        for story in (0x01, 0x21, 0x63, 0xFF):
            for right in (True, False):
                with self.subTest(story=story, right=right):
                    h.load_state(baseline)
                    h.park_before_hijack()
                    h.write8("wEventFlags", story, offset=event_offset)
                    h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [1], bank=1)
                    index = 0
                    h.write8("wEndlessDebugOverride", 0)
                    for _ in SELECTIONS:
                        h.write8("hJoy5", 0x10 if right else 0x20)
                        h.write8("hCurrentMenuItem", 7)
                        cursor.clear()
                        h.call_routine("OptCycleCheat")
                        index = (index + (1 if right else -1)) % len(SELECTIONS)
                        self.assertEqual(h.read_sram_bytes(
                            "sRogueSpeciesGroupsEnabled", 1), [SELECTIONS[index]])
                        self.assertEqual(h.read8("wEventFlags", offset=event_offset),
                                         story)
                        self.assertEqual(cursor.get("value"), 7)
                        h.call_routine("RogueGetActiveGroupMaskFar")
                        self.assertEqual(h.last_call_registers["E"], SELECTIONS[index] & 7)
                        # Exercise the real save written by OptCycleCheat.
                        h.write8("wEventFlags", 0, offset=event_offset)
                        h.call_routine("LoadMainData")
                        self.assertEqual(h.read8("wEventFlags", offset=event_offset),
                                         story)
                        h.call_routine("OptCheatIndex")
                        self.assertEqual(h.last_call_registers["A"], index)
                        h.call_routine("EndlessEligible")
                        self.assertEqual(bool(h.last_call_registers["F"] & 0x10),
                                         index == 4 or bool(story & 0x10))

    def test_pc_disabled_groups_drive_selector_and_pool(self):
        h = self.harness
        h.boot_fight2(seed=1)
        events = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
        h.set_event(events["EVENT_JOHTO_ACTIVATED"])
        h.set_event(events["EVENT_KANTO_TIMEWARP_ACTIVATED"])
        for index in range(4):
            with self.subTest(index=index):
                h.park_before_hijack()
                h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [1 | index << 1])
                h.write8("hJoy5", 0x10)
                h.call_routine("OptCycleCheat")
                self.assertEqual(h.read_sram_bytes("sRogueSpeciesGroupsEnabled", 1),
                                 [SELECTIONS[index + 1]])
                self.assertTrue(h.event_is_set(events["EVENT_JOHTO_ACTIVATED"]))
                self.assertTrue(h.event_is_set(events["EVENT_KANTO_TIMEWARP_ACTIVATED"]))

    def test_legacy_ff_and_ordinary_toggles_still_require_story_unlocks(self):
        h = self.harness
        h.boot_fight2(seed=1)
        events = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
        offset = events["EVENT_RIVAL_CHAMPION_DEFEATED"] // 8
        baseline = io.BytesIO()
        h.save_state(baseline)
        for story, enabled, expected in (
            (0, 0xff, 1), (0, 7, 1), (0x20, 0xff, 3),
            (0x60, 0xff, 7), (0x60, 1, 1),
            (0, 0x83, 3), (0, 0x85, 5), (0, 0x87, 7),
            (0, 0x8F, 7), (0, 0x8B, 3), (0, 0x8D, 5),
        ):
            with self.subTest(story=story, enabled=enabled):
                h.load_state(baseline)
                h.write8("wEventFlags", story, offset=offset)
                h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [enabled])
                h.call_routine("RogueGetActiveGroupMaskFar")
                self.assertEqual(h.last_call_registers["E"], expected)
                self.assertEqual(h.read8("wEventFlags", offset=offset), story)
                h.pyboy.register_file.E = 7
                h.call_routine("FirstClearChampion")
                everything = enabled in (0x8F, 0x8B, 0x8D)
                self.assertEqual(h.last_call_registers["A"] == 0, everything)
                h.write8("wEndlessDebugOverride", 0)
                h.call_routine("EndlessEligible")
                self.assertEqual(bool(h.last_call_registers["F"] & 0x10), everything)
