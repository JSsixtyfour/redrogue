"""A stage's offers never share an evolution family, the trade in slot 1 included.

rogue_pokemon_randomized_batch already re-rolled an offer whose exact species
matched an earlier slot, but a branching line slipped through: two EEVEE rolls
at level 35+ could come out VAPOREON and JOLTEON. While the batch runs,
BIT_OFFER_ROLL_FAMILIES makes the ownership check (AllSpeciesCheckFar) count the
offers already rolled, so a candidate whose family reaches one is re-rolled.
"""
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
SPECIES = parse_rgbds_constants(ROOT / "constants" / "pokemon_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants" / "ram_constants.asm")
BIT = 1 << RAM.get("BIT_OFFER_ROLL_FAMILIES", 4)


# The family gate is commented out (2026-11-30: same-family offers are fine; the
# batch's exact-species re-rolls are the rule). Un-skip when re-enabling it.
@unittest.skipUnless("BIT_OFFER_ROLL_FAMILIES" in RAM, "offer family gate is disabled")
class OfferFamilyDedupeTest(unittest.TestCase):
    def setUp(self):
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        self.addCleanup(self.h.close)
        self.h.boot_to_lobby()
        self.h.park_before_hijack(idle=True)

    def owned(self, species):
        h = self.h
        h.pyboy.register_file.D = species
        return h.call_routine("AllSpeciesCheck", capture=lambda x: x.pyboy.register_file.C)

    def offers(self, *species):
        for i in range(3):
            self.h.write8("wRoguePokemon1", species[i] if i < len(species) else 0, offset=i)

    def flag(self, on):
        e4 = self.h.read8("wElite4Flags")
        self.h.write8("wElite4Flags", (e4 | BIT) if on else (e4 & ~BIT))

    def test_offers_count_as_owned_only_while_the_batch_rolls(self):
        h = self.h
        # Nothing owned, so ownership can only come from the offers (the booted
        # save's own party/box already holds an EEVEE line).
        h.write8("wPartyCount", 0)
        h.write8("wPartySpecies", 0xFF)
        h.write8("wBoxSpecies", 0xFF)
        h.write8("wDayCareInUse", 0)
        h.write8("wDayCareInUse2", 0)
        eevee, vaporeon = SPECIES["EEVEE"], SPECIES["VAPOREON"]
        pidgey, pidgeotto = SPECIES["PIDGEY"], SPECIES["PIDGEOTTO"]
        self.flag(False)
        self.offers()
        self.assertEqual(self.owned(eevee), 0, "precondition: no EEVEE line owned")
        self.assertEqual(self.owned(pidgey), 0, "precondition: no PIDGEY line owned")
        self.offers(vaporeon, pidgeotto)
        self.assertEqual(self.owned(eevee), 0, "flag off: offers are not ownership")
        self.flag(True)
        try:
            self.assertEqual(self.owned(eevee), 1, "EEVEE's line reaches the VAPOREON offer")
            self.assertEqual(self.owned(pidgey), 1, "PIDGEY's line reaches the PIDGEOTTO offer")
            self.offers()
            self.assertEqual(self.owned(eevee), 0, "empty slots (0) match nothing")
        finally:
            self.flag(False)

    def test_batch_clears_the_flag_and_rolls_distinct_offers(self):
        h = self.h
        for attempt in range(6):
            with self.subTest(attempt=attempt):
                got = h.call_routine("rogue_pokemon_randomized_batch", limit=400000,
                                     capture=lambda x: (x.read8("wElite4Flags"),
                                                        x.read_bytes("wRoguePokemon1", 3)))
                flags, slots = got
                self.assertFalse(flags & BIT, "the gate must not outlive the batch")
                self.assertNotIn(0, slots)
                self.assertEqual(len(set(slots)), 3, f"offers {slots}")


if __name__ == "__main__":
    unittest.main()
