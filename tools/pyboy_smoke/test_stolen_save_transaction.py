"""The raw theft holder must roll back with the saved party and run state."""
import unittest

from harness import RedRogueHarness
from test_save_header import ARTIFACTS, REPO_ROOT


class StolenSaveTransactionTest(unittest.TestCase):
    def test_burglar_keeps_full_stack_debt_until_one_item_fits(self):
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS)
        try:
            h.boot_to_lobby()
            h.park_before_hijack(idle=True)
            for item, slot in ((0x34, 10), (0x35, 11)):  # Full Heal, Revive
                with self.subTest(item=item):
                    h.write8("wStageEvent", 0x0B)  # hiding Burglar
                    h.write_sram_bytes("sStolenKind", [2, item])
                    h.write8("wRecoveryItemCounts", 99, slot)
                    for _ in range(2):  # initial return and another full-stack attempt
                        h.call_routine("StageEventGiveBack")
                        self.assertEqual(h.read8("wStageEventScratch"), 3)  # no room
                        self.assertEqual(h.read8("wStageEvent"), 0x1B)  # owed
                        self.assertEqual(h.read_sram_bytes("sStolenKind", 2), [2, item])
                        self.assertEqual(h.read8("wRecoveryItemCounts", slot), 99)
                    h.call_routine("SaveGameData")
                    h.write_sram_bytes("sStolenKind", [0, 0])
                    h.write8("wStageEvent", 0)
                    h.call_routine("LoadMainData")
                    self.assertEqual(h.read8("wStageEvent"), 0x1B)
                    self.assertEqual(h.read_sram_bytes("sStolenKind", 2), [2, item])
                    h.write8("wRecoveryItemCounts", 98, slot)
                    h.call_routine("StageEventGiveBack")
                    self.assertEqual(h.read8("wStageEventScratch"), 2)  # returned item
                    self.assertEqual(h.read8("wRecoveryItemCounts", slot), 99)
                    self.assertEqual(h.read8("wStageEvent"), 0x13)  # settled
                    self.assertEqual(h.read_sram_bytes("sStolenKind", 2), [0, 0])
        finally:
            h.close()

    def test_continue_restores_complete_holder_and_party_from_same_save(self):
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS)
        try:
            h.boot_to_lobby()
            # boot_to_lobby does not park; a hijack over the lobby's reward roll
            # (mid AllSpeciesCheckFar's family walk) sank SP each call until
            # LoadMainData ran it into BaseStats (SP $C398, measured 2026-11-30).
            h.park_before_hijack(idle=True)
            party = h.read_bytes("wPartyMons", 44)
            for kind in (0, 1, 2, 255):
                with self.subTest(kind=kind):
                    holder = [kind] + [(i * 17 + 3) & 255 for i in range(1, 57)]
                    h.write_sram_bytes("sStolenRecord", holder)
                    h.call_routine("SaveGameData")
                    h.write_sram_bytes("sStolenRecord", [0xA5] * 57)
                    h.write8("wPartyMon1Species", 0)
                    h.call_routine("LoadMainData")
                    # Party data is restored by the ordinary separate loader.
                    h.call_routine("LoadPartyAndDexData")
                    self.assertEqual(h.read_sram_bytes("sStolenRecord", 57), holder)
                    self.assertEqual(h.read_bytes("wPartyMons", 44), party)
            # Failed validation must leave the live holder alone.
            h.write_sram_bytes("sStolenRecord", [0xA5] * 57)
            checksum = h.read_sram_bytes("sMainDataCheckSum", 1)[0]
            h.write_sram_bytes("sMainDataCheckSum", [checksum ^ 1])
            h.call_routine("LoadMainData")
            self.assertEqual(h.read_sram_bytes("sStolenRecord", 57), [0xA5] * 57)
        finally:
            h.close()
