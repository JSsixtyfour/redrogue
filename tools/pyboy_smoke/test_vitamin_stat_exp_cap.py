"""Vitamins add 2560 stat exp up to the true $ffff ceiling (Pokemon Yume 1fbb8a926).

Vanilla refused at 25600 (MSB >= 100), about +40 to a level-100 stat where $ffff
is worth +63. Now only an exact $ffff refuses, and the dose that would overflow
caps both bytes at $ff.

Runs just the cap logic: from ItemUseMedicine.noCarry2 (hl = the stat exp MSB,
the party-struct pointer pushed) to either the instruction after the store or
.vitaminNoEffect. The party menu, CalcStats and PrintText around it are not
exercised here.
"""
import io
from pathlib import Path
import unittest

from harness import SymbolTable
from pyboy import PyBoy


ROOT = Path(__file__).resolve().parents[2]
STUB = 0xC100  # jr @, the fixture park used across the suite
STORE_LEN = 1  # `ld [hl], a` at .noCarry3

# (MSB, LSB) before -> (MSB, LSB) after, or None for "no effect".
CASES = (
    ((0x00, 0x00), (0x0A, 0x00)),
    ((0x63, 0x00), (0x6D, 0x00)),
    ((0x64, 0x00), (0x6E, 0x00)),  # 25600: vanilla refused here
    ((0xF5, 0x34), (0xFF, 0x34)),  # lands exactly on MSB $ff without overflow
    ((0xF6, 0x12), (0xFF, 0xFF)),  # would overflow: capped
    ((0xFF, 0x00), (0xFF, 0xFF)),
    ((0xFF, 0xFE), (0xFF, 0xFF)),
    ((0xFF, 0xFF), None),
)


class VitaminStatExpCapTest(unittest.TestCase):
    def run_variant(self, variant: str) -> None:
        symbols = SymbolTable(ROOT / f"{variant}.sym")
        rom = bytearray((ROOT / f"{variant}.gbc").read_bytes())
        rom[0x143] = 0  # DMG fixture, as in the shared harness.
        rom[0x14D] = (-sum(rom[0x134:0x14D]) - 25) & 0xFF
        checksum = (sum(rom) - rom[0x14E] - rom[0x14F]) & 0xFFFF
        rom[0x14E:0x150] = checksum.to_bytes(2, "big")
        pb = PyBoy(io.BytesIO(rom), cgb=False, window="null",
                   sound_emulated=False, log_level="CRITICAL")
        try:
            pb.tick(80, False)
            pb.memory[0xFFFF] = 0
            pb.memory[0xFF40] = 0
            pb.memory[STUB:STUB + 2] = [0x18, 0xFE]
            bank, start = symbols.get("ItemUseMedicine.noCarry2")
            stored = symbols.address("ItemUseMedicine.noCarry3") + STORE_LEN
            result = {}

            def at(outcome):
                def hook(_):
                    result["outcome"] = outcome
                    pb.register_file.PC = STUB
                return hook

            pb.hook_register(bank, stored, at("applied"), None)
            pb.hook_register(*symbols.get("ItemUseMedicine.vitaminNoEffect"), at("refused"), None)
            # The stat exp word sits between guard bytes in scratch WRAM.
            buf = symbols.address("wStringBuffer")

            def dose(msb: int, lsb: int):
                result.clear()
                pb.memory[buf:buf + 4] = [0xA5, msb, lsb, 0x5A]
                pb.memory[symbols.address("hLoadedROMBank")] = bank
                pb.memory[0x2000] = bank
                pb.register_file.SP = 0xDFE0
                pb.register_file.HL = buf + 1
                pb.register_file.PC = start
                for _ in range(10):
                    pb.tick(1, False)
                    if result:
                        break
                self.assertIn("outcome", result, f"{variant}: neither exit reached")
                self.assertEqual(pb.memory[buf], 0xA5, "byte before the stat exp changed")
                self.assertEqual(pb.memory[buf + 3], 0x5A, "byte after the stat exp changed")
                return result["outcome"], (pb.memory[buf + 1], pb.memory[buf + 2])

            for before, after in CASES:
                with self.subTest(variant=variant, before=before):
                    outcome, now = dose(*before)
                    if after is None:
                        self.assertEqual(outcome, "refused")
                        self.assertEqual(now, before)
                    else:
                        self.assertEqual(outcome, "applied")
                        self.assertEqual(now, after)

            # From zero: 26 doses fill the word, the 27th has no effect.
            word, applied = (0, 0), 0
            while applied < 40:
                outcome, word = dose(*word)
                if outcome == "refused":
                    break
                applied += 1
            with self.subTest(variant=variant, check="doses from zero"):
                self.assertEqual((applied, word), (26, (0xFF, 0xFF)))
        finally:
            pb.stop(save=False)

    def test_vitamins_reach_ffff_in_all_roms(self) -> None:
        for variant in ("pokered", "pokeblue", "pokeblue_debug"):
            self.run_variant(variant)


if __name__ == "__main__":
    unittest.main()
