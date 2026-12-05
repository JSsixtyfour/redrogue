"""The LEVELS setting's enemy level change, ROM against the balance model.

RogueApplyDifficulty moves wCurEnemyLevel by level*|pct|//100, capped at
DifficultyLevelCap (DIFF_LEVEL_CAP_PER_10PCT levels per 10%, since 2026-12-05),
floor 1, ENEMY_MAX_LEVEL cap. tools/balance/model.py's apply_difficulty mirrors
it, and every balance figure is measured through that mirror, so the two must
agree at every level and setting.
"""
import sys
import unittest

from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

RAM = parse_rgbds_constants(REPO_ROOT / "constants" / "ram_constants.asm")
KNOBS = parse_rgbds_constants(REPO_ROOT / "constants" / "balance_constants.asm")
LEVELS = list(range(1, 41)) + [43, 50, 57, 64, 75, 99, 100, 101, 128, 200, 240, 253, 254, 255]


class DifficultyLevelsTest(HarnessTestCase):
    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
        import model
        cls.model = model

    def setUp(self) -> None:
        super().setUp()
        self.harness.boot_to_lobby()
        self.session = isolated_routine_calls(self.harness)
        self.session.__enter__()

    def tearDown(self) -> None:
        try:
            self.session.__exit__(None, None, None)
        finally:
            self.harness.close()

    def rom_level(self, stored: int, level: int) -> int:
        h = self.harness
        options = h.read8("wOptions2") & ~RAM["DIFFICULTY_MASK"] & 0xFF
        h.write8("wOptions2", options | stored)
        h.write8("wCurEnemyLevel", level)
        h.call_routine("RogueApplyDifficulty")
        return h.read8("wCurEnemyLevel")

    def test_rom_matches_the_model_at_every_setting(self) -> None:
        for name in self.model.DIFFICULTIES:
            stored = RAM[f"DIFFICULTY_{name.upper()}"]
            for level in LEVELS:
                self.assertEqual(self.rom_level(stored, level), self.model.apply_difficulty(level, name),
                                 (name, level))

    def test_the_cap_holds_late_and_the_percent_rules_early(self) -> None:
        """NORMAL: L15 loses 1 (10%, under the cap), L60 loses the cap, not 6."""
        cap = KNOBS["DIFF_LEVEL_CAP_PER_10PCT"]
        normal = RAM["DIFFICULTY_NORMAL"]
        self.assertEqual(self.rom_level(normal, 15), 14)
        self.assertEqual(self.rom_level(normal, 60), 60 - cap)
        self.assertEqual(self.rom_level(RAM["DIFFICULTY_VERY_EASY"], 60), 60 - 3 * cap)
        up = KNOBS["DIFF_LEVEL_CAP_UP_PER_10PCT"]
        self.assertEqual(self.rom_level(RAM["DIFFICULTY_VERY_HARD"], 35), 38)
        self.assertEqual(self.rom_level(RAM["DIFFICULTY_VERY_HARD"], 60), 60 + up)
        self.assertEqual(self.rom_level(RAM["DIFFICULTY_HARD"], 60), 60)


if __name__ == "__main__":
    unittest.main()
