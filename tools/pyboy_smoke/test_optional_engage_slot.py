"""A special wandering Pokemon answers only for its own sprite (FOLLOWUPS #141).

It used to claim every OW_POKEMON on its floor until beaten: a Facility boss that
announced HITMONLEE fought as GOLDUCK, and so did the fake balls.
"""
from __future__ import annotations

import unittest

from routine_session import isolated_routine_calls
from source_constants import parse_map_constants, parse_rgbds_constants
from test_optional_cold_moves import SPECIES
from test_smoke import HarnessTestCase, REPO_ROOT

MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
OW_POKEMON = 0x80
SPECIAL_LEVEL, PLACED_LEVEL = 42, 40
BOSS, BALL = "PINSIR", "VOLTORB"

# map: (special species, package, deep floor, its slot, {other slot: species})
FLOORS = {
    "PROCEDURAL_FACILITY": ("GOLDUCK", RAM["OPTIONAL_PACKAGE_PSYCHIC"], 0, 13,
                            {1: BOSS, 6: BALL, 7: BALL, 8: BALL, 9: BALL}),
    "PROCEDURAL_CAVE_1": ("ONIX", 2, 1, 10, {1: BOSS}),
    "PROCEDURAL_FOREST": ("BUTTERFREE", 1, 1, 8, {1: BOSS}),
    # Rooms where it is the only Pokemon: it must still be fightable.
    "PROCEDURAL_FACILITY_SUBROOM": ("PSYDUCK", RAM["OPTIONAL_PACKAGE_PSYCHIC"], 0, 3, {}),
    "PROCEDURAL_CAVE_SUBROOM": ("SNORLAX", 3, 0, 6, {}),
    "PROCEDURAL_FOREST_GROTTO": ("BUTTERFREE", 1, 0, 1, {}),
}


class OptionalEngageSlotTest(HarnessTestCase):
    def engage(self, name: str, slot: int, placed: str, state: int) -> tuple[int, int, int]:
        h = self.harness
        species, package, deep, _, _ = FLOORS[name]
        h.write8("hCurMap", MAPS[name])
        h.write8("wOptionalEncounterMap", MAPS[name])
        h.write8("wOptionalEncounterSpecies", SPECIES[species])
        h.write8("wOptionalEncounterPackage", package)
        h.write8("wOptionalEncounterLevel", SPECIAL_LEVEL)
        h.write8("wOptionalEncounterState", state)
        h.write8("wOptionalEncounterBattle", 0)
        h.write8("wRogueFlagsBitfield2", deep << RAM["BIT_ROGUE_DEEP_FLOOR"])
        h.write8("wRoguePokemon1", SPECIES[BOSS])
        h.write8("wMapSpriteExtraData", SPECIES[placed], offset=2 * (slot - 1))
        h.write8("wMapSpriteExtraData", OW_POKEMON | PLACED_LEVEL, offset=2 * (slot - 1) + 1)
        h.write8("hActiveSpriteIndex", slot)
        # a fake ball's level comes from the byte its floor rolled, sProcFacilityGenScratch + 80
        scratch = h.read_sram_bytes("sProcFacilityGenScratch", 80)
        h.write_sram_bytes("sProcFacilityGenScratch", scratch + [PLACED_LEVEL])
        got: list[int] = []
        h.call_routine("EngageMapTrainer", limit=400000, capture=lambda x: got.extend(
            x.read8(label) for label in ("wEngagedTrainerClass", "wEngagedTrainerSet", "wOptionalEncounterBattle")))
        return tuple(got)

    def test_only_its_own_sprite_starts_the_special_fight(self) -> None:
        self.harness.boot_to_lobby(battle_count=20)
        with isolated_routine_calls(self.harness):
            for name, (species, _, _, own, others) in FLOORS.items():
                with self.subTest(map=name, slot=own):
                    self.assertEqual(self.engage(name, own, species, 0), (SPECIES[species], SPECIAL_LEVEL, 1))
                for slot, placed in others.items():
                    for state in (0, 1 << RAM["BIT_OPTIONAL_DEFEATED"]):
                        with self.subTest(map=name, slot=slot, state=state):
                            self.assertEqual(self.engage(name, slot, placed, state), (SPECIES[placed], PLACED_LEVEL, 0))


if __name__ == "__main__":
    unittest.main()
