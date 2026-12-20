"""Cynthia as a wild-area stage event (CYNTHIA_PLAN_2026-12-19.md, phase 3).

She is a good NPC like Joy and Jenny: found at the hideout with no greeting, never moving. Like the
Channeler she never walks up to start a battle: the player talks to her, she asks yes or no, and only
yes starts the fight (a no leaves her there to ask again). In each of the four areas this enters with her type armed and checks the
settled phase, her staged picture, the trainer class and round tier the slot carries, and that every
per-type text table's Cynthia row points at her own lines. Her roll (only with Time Warp) is
test_stage_event_eligibility's; her team is test_cynthia_teams's.
"""
import unittest
from pathlib import Path

import test_cave_deep_floor as cave
import test_dex_forms
from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants, parse_trainer_class_indexes

ROOT = Path(__file__).resolve().parents[2]
ROUNDS = parse_rgbds_constants(ROOT / "constants/round_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm", ROUNDS)
SPRITES = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
CLASSES = parse_trainer_class_indexes(ROOT / "constants/trainer_constants.asm")
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
BALANCE = parse_rgbds_constants(ROOT / "constants/balance_constants.asm", ROUNDS)
FLAGS = parse_rgbds_constants(ROOT / "constants/event_constants.asm")
CYNTHIA = RAM["STAGE_EVENT_CYNTHIA"]
OPP_OFFSET = 160  # OPP_ID_OFFSET

# map, description for the entry helper, the base object slot StageEventApplyTrainers writes
AREAS = {
    "cave": ("PROCEDURAL_CAVE_1", "Procedural Cave", 6),
    "forest": ("PROCEDURAL_FOREST", "Procedural Forest", 6),
    "facility": ("PROCEDURAL_FACILITY", "Procedural Facility", 10),
}
# label prefix -> the per-type tables each script carries
TABLES = {
    "PC": ("Arrival", "Hideout", "Defeat"),
    "PF": ("Arrival", "Hideout", "Defeat"),
    "PFac": ("Arrival", "Hideout", "Defeat"),
    "PCem": ("Arrival", "Hideout"),
}


class CynthiaStageEventTest(unittest.TestCase):
    def harness(self):
        h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts")
        self.addCleanup(h.close)
        h.boot_to_lobby()
        flag = FLAGS["EVENT_KANTO_TIMEWARP_ACTIVATED"]
        address = h.address("wEventFlags") + flag // 8
        h.pyboy.memory[address] |= 1 << flag % 8
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [5], bank=1)
        return h

    def phase(self, h):
        return (h.read8("wStageEvent") & RAM["STAGE_EVENT_PHASE_MASK"]) >> RAM["STAGE_EVENT_PHASE_SHIFT"]

    def test_found_settled_with_her_picture_class_and_round(self):
        count = 3 * ROUNDS["ROUND_BATTLES"] + 2  # round 4
        for area, (map_name, description, slot) in AREAS.items():
            with self.subTest(area=area):
                h = self.harness()
                h.write8("wBattleCount", count)
                h.write8("wStageEvent", CYNTHIA)
                h.preload_and_enter_wild_area(MAPS[map_name], description)
                self.assertEqual(self.phase(h), RAM["STAGE_EVENT_PHASE_SETTLED"], "no greeting")
                self.assertEqual(h.read_sram_bytes("sStageEventSprite6", 1, bank=0)[0], SPRITES["SPRITE_CYNTHIA"])
                self.assertEqual(h.read_sram_bytes("sStageEventSprite7", 1, bank=0)[0], 0, "she comes alone")
                pair = h.address("wMapSpriteExtraData") + (slot - 1) * 2
                self.assertEqual(h.pyboy.memory[pair], OPP_OFFSET + CLASSES["CYNTHIA"])
                self.assertEqual(h.pyboy.memory[pair + 1], count // ROUNDS["ROUND_BATTLES"] + 1)
                before = h.sprite_positions(slot)[slot - 1]
                for _ in range(4):
                    h.tap("a", frames=12)
                    h.tick(40)
                self.assertEqual(self.phase(h), RAM["STAGE_EVENT_PHASE_SETTLED"])
                self.assertEqual(h.sprite_positions(slot)[slot - 1], before, "a good NPC stays put")

    def test_cemetery_waits_on_the_hideout_floor(self):
        h = self.harness()
        h.write8("wStageEvent", CYNTHIA)
        h.preload_and_enter_wild_area(MAPS["PROCEDURAL_CEMETERY_1"], "Procedural Cemetery 1")
        self.assertEqual(self.phase(h), RAM["STAGE_EVENT_PHASE_SETTLED"])
        self.assertEqual(h.read_sram_bytes("sStageEventSprite6", 1, bank=0)[0], SPRITES["SPRITE_CYNTHIA"])
        self.assertIn(h.read_sram_bytes("sStageEventHideoutFloor", 1, bank=0)[0], (1, 2, 3))

    def test_her_rows_in_every_text_table(self):
        h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts")
        self.addCleanup(h.close)
        rom = h.rom_path.read_bytes()

        def row(label, index):
            bank, address = h.symbols.get(label)
            offset = bank * 0x4000 + address - (0x4000 if bank else 0) + 2 * (index - 1)
            return rom[offset] | rom[offset + 1] << 8

        for prefix, beats in TABLES.items():
            for beat in beats:
                with self.subTest(prefix=prefix, beat=beat):
                    got = row(f"{prefix}StageEvent{beat}Texts", CYNTHIA)
                    # A good NPC's arrival is never printed: she shares Joy's empty one.
                    own = f"{prefix}Stage{beat}Joy" if beat == "Arrival" else f"{prefix}Stage{beat}Cynthia"
                    self.assertEqual(got, h.symbols.get(own)[1], own)
        self.assertEqual(row("StageEventTrainerTable", CYNTHIA) & 0xFF, OPP_OFFSET + CLASSES["CYNTHIA"])
        self.assertEqual(row("StageEventAfterTexts", CYNTHIA), h.symbols.get("StageEventAfterCynthia")[1])


class CynthiaSightTest(unittest.TestCase):
    """StageEventLimitTrainerSight: her slots are talk-only; Joy's and the generic trainer's keep one step."""

    def test_only_her_slots_are_talk_only(self):
        h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts")
        self.addCleanup(h.close)
        h.boot_to_lobby()
        runner = test_dex_forms.DexFormsTest()
        runner.h = h
        saved_map = h.read8("hCurMap")
        cases = [(CYNTHIA, 1, 0), (CYNTHIA, 6, 0), (CYNTHIA, 7, 0), (CYNTHIA, 11, 16),
                 (RAM["STAGE_EVENT_JOY"], 6, 16), (RAM["STAGE_EVENT_JOY"], 7, 16)]
        try:
            for event, slot, want in cases:
                with self.subTest(event=event, slot=slot):
                    h.write8("hCurMap", MAPS["PROCEDURAL_CAVE_1"])
                    h.write8("hActiveSpriteIndex", slot)
                    h.write8("wStageEvent", event)
                    h.write8("wTrainerEngageDistance", 0 if slot == 1 else 64)  # the boss's header says 0
                    runner.run_routine("StageEventLimitTrainerSight")
                    self.assertEqual(h.read8("wTrainerEngageDistance"), want)
        finally:
            h.write8("hCurMap", saved_map)


class CynthiaAsksTest(unittest.TestCase):
    """In a cave: walk up and talk, answer NO (no battle, not beaten), talk again, answer YES (her battle)."""

    # The cave deep-floor tests' walking helpers, without their tests.
    walk_to = cave.CaveDeepFloorTest.walk_to
    face_and_press_a = cave.CaveDeepFloorTest.face_and_press_a
    press_until = cave.CaveDeepFloorTest.press_until
    timed = cave.CaveDeepFloorTest.timed

    def setUp(self):
        self.h = RedRogueHarness(ROOT, Path(__file__).parent / "artifacts")
        self.addCleanup(self.h.close)

    def menu_open(self):
        """The yes/no menu is waiting for a button (its box is drawn and the cursor is live)."""
        return self.h.read8("wTopMenuItemX") != 0 and self.h.read8("wMaxMenuItem") == 1

    def test_no_then_yes(self):
        h = self.h
        h.boot_to_lobby(battle_count=3 * ROUNDS["ROUND_BATTLES"] + 2)
        flag = FLAGS["EVENT_KANTO_TIMEWARP_ACTIVATED"]
        h.pyboy.memory[h.address("wEventFlags") + flag // 8] |= 1 << flag % 8
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [5], bank=1)
        h.write8("wStageEvent", CYNTHIA)
        h.preload_and_enter_wild_area(MAPS["PROCEDURAL_CAVE_1"], "cave")
        h.write8("wProcCaveWildBudget", 0)
        h.wait_until(lambda: h.read8("wYCoord") == 39, "on the cave entrance", 600)
        her = (h.read8("wSprite06StateData2MapX") - 4, h.read8("wSprite06StateData2MapY") - 4)
        beaten = h.address("wEventFlags") + FLAGS["EVENT_BEAT_STAGE_EVENT_NPC_1"] // 8
        bit = 1 << FLAGS["EVENT_BEAT_STAGE_EVENT_NPC_1"] % 8
        asked = []
        h.register_hook("YesNoChoice", lambda _: asked.append(1))

        self.face_and_press_a(her)              # walking up beside her starts nothing
        for _ in range(8):                      # through the question to the menu
            if asked:
                break
            h.tap("a", 4)
            h.tick(30)
        self.assertEqual(len(asked), 1, "she did not ask")
        h.tick(60)
        h.tap("b", 4)                           # NO
        for _ in range(6):
            h.tick(30)
        self.assertEqual(h.read8("hIsInBattle"), 0, "NO started a battle")
        self.assertFalse(h.pyboy.memory[beaten] & bit, "NO counted as beating her")

        h.tap("a", 4)                           # she is still there: talk again
        h.tick(60)
        for _ in range(10):
            if len(asked) == 2:
                break
            h.tap("a", 4)
            h.tick(30)
        self.assertEqual(len(asked), 2, "she did not ask again")
        h.tick(60)
        h.tap("a", 4)                           # YES, the menu's first answer
        h.wait_until(lambda: h.read8("hIsInBattle"), "YES starts her battle", 900)
        self.assertEqual(len(asked), 2, "YES asked again instead of fighting")
        self.assertEqual(h.read8("wTrainerClass"), CLASSES["CYNTHIA"])


if __name__ == "__main__":
    unittest.main()
