"""Cynthia as a wild-area stage event (CYNTHIA_PLAN_2026-12-19.md, phase 3).

She is a good NPC like Joy and Jenny: found at the hideout with no greeting, never moving, fought only
if the player talks to her. In each of the four areas this enters with her type armed and checks the
settled phase, her staged picture, the trainer class and round tier the slot carries, and that every
per-type text table's Cynthia row points at her own lines. Her roll (only with Time Warp) is
test_stage_event_eligibility's; her team is test_cynthia_teams's.
"""
import unittest
from pathlib import Path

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


if __name__ == "__main__":
    unittest.main()
