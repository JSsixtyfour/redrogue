"""The mart's SELL list names its bag pocket (2026-12-17).

LEFT and RIGHT switch pockets there as in the bag, but nothing said so: a
playtester read "Sell at a mart" on a BIG PEARL and could not find it in the
list. PrintBagInfoText now prints the pocket's label, arrows included, on the
sell box's top border. The BUY list (PRICEDITEMLISTMENU) keeps a plain border.
"""

from __future__ import annotations

import unittest
from pathlib import Path

from harness import RedRogueHarness
from text_transcript import SCREEN_WIDTH, tile_text

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools" / "pyboy_smoke" / "artifacts"
CLERK_SPOT = (2, 7)        # facing the lobby's second clerk across the counter
LABELS = ["RECOVERY", "KEY ITEMS", "TM PACK", "STAT ITEMS", "VALUABLES"]


class MartSellPocketLabelTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        h = self.h
        h.boot_to_lobby()
        for offset in range(18):
            h.write8("wStatItemCounts", 1, offset=offset)
        for _ in range(20):
            x, y = h.read8("wXCoord"), h.read8("wYCoord")
            if (x, y) == CLERK_SPOT:
                break
            h.move_tile("down" if y < 7 else "up" if y > 7 else "left" if x > 2 else "right")
            h.tick(8)
        self.assertEqual((h.read8("wXCoord"), h.read8("wYCoord")), CLERK_SPOT)
        h.move_tile("left")
        h.tick(10)
        h.tap("a")
        h.tick(120)                          # the BUY / SELL / QUIT menu

    def tearDown(self) -> None:
        self.h.close()

    def border(self) -> str:
        return tile_text(self.h.read_bytes("wTileMap", SCREEN_WIDTH, 2 * SCREEN_WIDTH))

    def test_sell_names_each_pocket(self) -> None:
        h = self.h
        h.tap("down")
        h.tick(20)
        h.tap("a")
        h.tick(150)
        seen = []
        for _ in range(len(LABELS) + 1):
            seen.append(self.border())
            h.tap("right")
            h.tick(40)
        names = [next((label for label in LABELS if label in row), row) for row in seen]
        self.assertTrue(all(name in LABELS for name in names), seen)
        start = LABELS.index(names[0])
        self.assertEqual(names, [LABELS[(start + n) % len(LABELS)] for n in range(len(LABELS) + 1)], seen)
        self.assertTrue(all(row.count("◀") == 1 and row.count("▶") == 1 for row in seen), seen)

    def test_buy_keeps_a_plain_border(self) -> None:
        h = self.h
        h.tap("a")
        h.tick(150)
        row = self.border()
        self.assertFalse(any(label in row for label in LABELS), row)

    def test_sale_requires_room_for_the_entire_quote(self) -> None:
        h = self.h
        h.write8("wRecoveryItemCounts", 3)  # POTION sells for 100
        h.write8("wBagPocketsFlags", 0)

        def press(key):
            h.tap(key)
            h.tick(110)

        press("down")
        press("a")
        for funds in (999998, 999999, 999899):
            with self.subTest(funds=funds):
                for offset, byte in enumerate(bytes.fromhex(str(funds))):
                    h.write8("wPlayerMoney", byte, offset)
                press("a")  # select Potion
                press("a")  # one
                text = tile_text(h.read_bytes("wTileMap", 100, 260))
                fits = funds + 100 <= 999999
                self.assertIn("100 for that" if fits else "that much money", text)
                press("a")
                self.assertEqual(h.read8("wRecoveryItemCounts"), 3 - int(fits))
                self.assertEqual(bytes(h.read_bytes("wPlayerMoney", 3)).hex(),
                                 str(funds + 100 * int(fits)))


if __name__ == "__main__":
    unittest.main()
