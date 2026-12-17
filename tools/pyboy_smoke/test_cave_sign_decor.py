"""No cave boulder decal beside the entrance sign (2026-12-17).

The sign blocks the bottom-right quadrant of its block and a decal below it can
block the top-left, which closes a one-block corridor. That corridor is the only
way out of the entrance, so the player was walled in (1 cave in 10,000: seed
1526 of audit_cave_ladder_sites.py --runtime --layouts 10000).
"""

from __future__ import annotations

import unittest
from pathlib import Path

from harness import RedRogueHarness

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools" / "pyboy_smoke" / "artifacts"
BASE, STRIDE = 81, 26
FLOOR, FILL, SIGN = 1, 25, 42
SIGN_BLOCK = (9, 17)
CUR_X, CUR_Y, TARGET = 8, 9, 27          # wProcCaveCurX/CurY/TargetBase in wBuffer


class CaveSignDecorTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        self.h.boot_to_lobby()

    def tearDown(self) -> None:
        self.h.close()

    def rejected(self, candidate, neighbour, block) -> bool:
        """Does the decal placer refuse `candidate` with `block` at `neighbour`?"""
        h = self.h
        origin = h.address("wOverworldMap") + BASE
        for y in range(20):
            for x in range(20):
                h.pyboy.memory[origin + y * STRIDE + x] = FLOOR
        h.pyboy.memory[origin + neighbour[1] * STRIDE + neighbour[0]] = block
        h.write8("wBuffer", candidate[0], offset=CUR_X)
        h.write8("wBuffer", candidate[1], offset=CUR_Y)
        h.write8("wBuffer", origin & 0xFF, offset=TARGET)
        h.write8("wBuffer", origin >> 8, offset=TARGET + 1)
        return h.call_routine("PCNearFloorDecor",
                              capture=lambda g: bool(g.pyboy.register_file.F & 0x10))

    def test_decal_is_refused_beside_the_sign(self) -> None:
        x, y = SIGN_BLOCK
        for candidate in ((x, y + 1), (x, y - 1), (x - 1, y), (x + 1, y)):
            with self.subTest(candidate=candidate):
                self.assertTrue(self.rejected(candidate, SIGN_BLOCK, SIGN))
                self.assertFalse(self.rejected(candidate, SIGN_BLOCK, FLOOR))

    def test_other_neighbours_are_unchanged(self) -> None:
        for block, refused in ((11, False), (12, True), (19, True), (20, False),
                               (FILL, False), (41, False), (43, False)):
            with self.subTest(block=block):
                self.assertEqual(self.rejected((5, 5), (5, 4), block), refused)
        # Two blocks from the sign is fine.
        self.assertFalse(self.rejected((9, 19), SIGN_BLOCK, SIGN))


if __name__ == "__main__":
    unittest.main()
