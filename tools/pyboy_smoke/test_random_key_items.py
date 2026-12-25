"""pokerandom.gbc: Palm gives three different random key items (make test_randomitem).

Plays the real NEW GAME intro, because a release ROM has no debug menu.
"""
from pathlib import Path
import os
import re
import unittest

import autoplay
from harness import RedRogueHarness

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
RANDOM_ROM = os.environ.get("REDROGUE_RANDOM_ITEM_ROM")
SEEDS = range(1, 7)
OWNED, ACTIVE = 0x55, 0xAA


def pool_bits() -> set[int]:
    """Owned bit of every key item but ELEMENT BOY, from the game's own table."""
    table = (ROOT / "custom_functions/key_item_pocket.asm").read_text(encoding="utf-8")
    ram = (ROOT / "constants/ram_constants.asm").read_text(encoding="utf-8")
    names = re.findall(r"^\s*db \w+,\s*(KEY_ITEM_BIT_\w+_OWNED)", table, re.M)
    names.remove("KEY_ITEM_BIT_ELEMENT_BOY_OWNED")
    return {int(re.search(rf"DEF {name}\s+EQU (\d+)", ram)[1]) for name in names}


@unittest.skipUnless(RANDOM_ROM, "optional ROM: run make test_randomitem")
class RandomKeyItemsTest(unittest.TestCase):
    def gift(self, seed: int) -> set[int]:
        h = RedRogueHarness(ROOT, ARTIFACTS, rom=RANDOM_ROM)
        try:
            autoplay.boot_new_game(h, seed)
            agent = autoplay.AutoplayAgent(h, seed=seed)
            given = h.hook_flag("GiveRandomKeyItems")
            # A save from before the gift, loaded after a reset: leftovers must go.
            h.register_hook("GiveRandomKeyItems",
                            lambda _c: h.write_sram_bytes("sKeyItemsBitfield", [0xFF] * 4))
            finished = h.hook_flag("SilphCoVRWaitForPalm")
            while not finished["count"]:
                self.assertLess(h.pyboy.frame_count, 60_000, "the intro did not finish")
                agent.step()
                agent.checks.after_step()
                agent.note_progress()
            self.assertEqual(given["count"], 1)
            self.assertEqual(h.hook_errors, [])
            self.assertIsNone(agent.checks.crash)
            self.assertEqual(agent.checks.anomalies, [])
            flags = h.read_sram_bytes("sKeyItemsBitfield", 4)
            self.assertEqual([(b & OWNED) << 1 for b in flags], [b & ACTIVE for b in flags],
                             "every item given must be equipped")
            self.assertEqual(h.read8("wDiceCharges"), 0b010101)
            self.assertEqual(h.read8("wKODefianceUsages"), 1)
            self.assertEqual(h.read8("wTurnRewindUsages"), 2)
            return {i * 8 + bit for i, b in enumerate(flags) for bit in range(0, 8, 2) if b >> bit & 1}
        finally:
            h.close()

    def test_three_different_items_that_vary_by_game(self) -> None:
        gifts = {seed: self.gift(seed) for seed in SEEDS}
        print(gifts)
        for seed, bits in gifts.items():
            with self.subTest(seed=seed):
                self.assertEqual(len(bits), 3)
                self.assertLessEqual(bits, pool_bits())
        self.assertGreater(len(set(map(frozenset, gifts.values()))), 1, "every game got the same items")


if __name__ == "__main__":
    unittest.main()
