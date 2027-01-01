"""Endless values that outgrow a byte or a field: the Facility's fake balls and the credits tally.

A fake ball's level shared its byte with the OW_POKEMON flag (bit 7), so a level 142 Voltorb fought at
14. Its base level and species also read the circuit's own battle count, which starts over each circuit.
The "EARNED nn CREDITS" box had room for two digits, and the tally behind it wrapped at 256 (2027-01-01).
"""
from __future__ import annotations

import unittest

from routine_session import isolated_routine_calls
from source_constants import parse_map_constants, parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
OW_POKEMON = 0x80
FAKE_SLOTS = range(6, 10)
LEVEL_BYTE = 80  # in sProcFacilityGenScratch
CIRCUIT = 72     # ENDLESS_CIRCUIT_SPAN
DIGITS = {0xF6 + value: str(value) for value in range(10)}


class EndlessByteLimitsTest(HarnessTestCase):
    def test_a_fake_ball_fights_at_the_level_its_floor_rolled(self) -> None:
        h = self.harness
        h.boot_to_lobby(battle_count=20)
        with isolated_routine_calls(h):
            h.write8("hCurMap", MAPS["PROCEDURAL_FACILITY"])
            h.write8("wRoguePokemon1", SPECIES["ELECTRODE"])  # the staged boss may be one too
            h.write8("wRoguePokemonForm1", 1)
            scratch = h.read_sram_bytes("sProcFacilityGenScratch", LEVEL_BYTE)
            for slot in FAKE_SLOTS:
                for level in (9, 127, 128, 142, 192, 255):
                    with self.subTest(slot=slot, level=level):
                        h.write_sram_bytes("sProcFacilityGenScratch", scratch + [level])
                        h.write8("wMapSpriteExtraData", SPECIES["ELECTRODE"], offset=2 * (slot - 1))
                        h.write8("wMapSpriteExtraData", level | OW_POKEMON, offset=2 * (slot - 1) + 1)
                        h.write8("hActiveSpriteIndex", slot)
                        h.write8("wSpawnForm", 1)
                        got: list[int] = []
                        h.call_routine("EngageMapTrainer", limit=400000, capture=lambda x: got.extend(
                            x.read8(label) for label in ("wEngagedTrainerClass", "wEngagedTrainerSet", "wSpawnForm")))
                        self.assertEqual(got, [SPECIES["ELECTRODE"], level, 0])

    def test_fake_balls_scale_with_the_whole_run(self) -> None:
        h = self.harness
        h.boot_to_lobby()
        h.set_difficulty("HARD")  # no level change from the setting
        h.write8("wEndlessDepth", 1)
        h.write8("wBattleCount", 10)
        h.preload_and_enter_wild_area(MAPS["PROCEDURAL_FACILITY"], "the Facility in the second circuit")
        self.assertEqual(h.read_sram_bytes("sProcFacilityEntryBattleCount", 1), [CIRCUIT + 10])
        extra = h.read_bytes("wMapSpriteExtraData", 18)[10:]
        self.assertEqual(extra[::2], [SPECIES["ELECTRODE"]] * 4)
        with isolated_routine_calls(h):
            wild = []
            for _ in range(12):
                h.call_routine("PCGetWildLevel")
                wild.append(h.read8("wCurEnemyLevel"))
        # both roll base + 0 to 2, so two rolls are at most 2 apart
        level = h.read_sram_bytes("sProcFacilityGenScratch", LEVEL_BYTE + 1)[LEVEL_BYTE]
        self.assertLessEqual(max(abs(level - other) for other in wild), 2, (level, wild))

    def test_the_credits_tally_stops_instead_of_wrapping(self) -> None:
        h = self.harness
        h.boot_to_lobby()
        with isolated_routine_calls(h):
            h.write8("wPlayerCoins", 0)
            h.write8("wPlayerCoins", 0, offset=1)
            h.write8("wCreditsEarnedThisRun", 244)
            tally, balance = [], []
            for _ in range(6):
                h.call_routine("RogueAwardCredits4")
                tally.append(h.read8("wCreditsEarnedThisRun"))
                balance.append(int("".join(f"{b:02x}" for b in h.read_bytes("wPlayerCoins", 2))))
        each = balance[0]
        self.assertEqual(balance, [each * n for n in range(1, 7)], "the real balance must keep growing")
        want, total = [], 244
        for _ in range(6):
            total = total + each if total + each <= 255 else total
            want.append(total)
        self.assertEqual(tally, want)

    def test_the_credits_box_prints_three_digits(self) -> None:
        h = self.harness
        h.boot_to_lobby()
        for credits in (3, 54, 99, 100, 255):
            with self.subTest(credits=credits), isolated_routine_calls(h):
                h.write8("wCreditsEarnedThisRun", credits)
                rows: list[list[int]] = []

                def capture(_context) -> None:
                    rows.append(h.read_bytes("wTileMap", 20, offset=40))

                h.register_hook("DisplayTextIDInit", capture)
                try:
                    h.call_routine("RogueCreditPopupCheck", limit=30)
                except AssertionError:
                    pass  # the box stays up for 90 frames; only what it drew matters
                finally:
                    h.unregister_hook("DisplayTextIDInit", capture)
                self.assertTrue(rows, "the box was never drawn")
                self.assertEqual("".join(DIGITS.get(tile, "") for tile in rows[0]), str(credits))
                self.assertEqual(rows[0][0], rows[0][19], "the text ran over the border")


if __name__ == "__main__":
    unittest.main()
