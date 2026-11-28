"""Read the matchup and effect tiles produced by the player's FIGHT menu."""
import io
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants
from test_item_descriptions import decode_tiles


ROOT = Path(__file__).resolve().parents[2]
CONSTANTS = ROOT / "constants"


class BattleMovePreviewTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        cls.addClassCleanup(cls.h.close)
        cls.moves = parse_rgbds_constants(CONSTANTS / "move_constants.asm")
        cls.types = parse_rgbds_constants(CONSTANTS / "type_constants.asm")
        species = parse_rgbds_constants(CONSTANTS / "pokemon_constants.asm")
        trainers = parse_trainer_constants(CONSTANTS / "trainer_constants.asm")
        mon = {"species": species["TAUROS"], "level": 50, "moves": [cls.moves["TACKLE"]]}
        cls.h.inject_fight2_spec([mon], [mon], trainer_class=trainers["COOLTRAINER_M"], ai_tier=1)
        cls.h.boot_fight2(seed=1)
        # Debug test battles normally skip the move info box.
        cls.h.write8("wStatusFlags7", cls.h.read8("wStatusFlags7") & 0xfe)
        cls.start = io.BytesIO()
        cls.h.save_state(cls.start)

    def preview(self, move, type1, type2, multistrike=False):
        h = self.h
        h.load_state(self.start)
        h.write8("wBattleMonMoves", self.moves[move])
        h.write8("wEnemyMonType", self.types[type1])
        h.write8("wEnemyMonType", self.types[type2], offset=1)
        h.write8("wWitchPrizesEarned", int(multistrike), offset=1)
        rows = []
        tilemap = h.address("wTileMap")

        def row(x, y, width):
            start = tilemap + y * 20 + x
            return decode_tiles(h.pyboy.memory[start:start + width]).strip()

        def capture(_):
            rows.append((row(6, 5, 4), row(1, 11, 9)))

        bank, addr = h.symbols.get("PrintMenuItem.moveDisabled")
        h.pyboy.hook_register(bank, addr, capture, None)
        try:
            for _ in range(300):
                h.tap("a", 1)
                h.tick(8)
                if rows:
                    return rows[0]
            self.fail("The FIGHT menu never drew its move info box")
        finally:
            h.pyboy.hook_deregister(bank, addr)

    def test_type_multiplier(self):
        for types, expected in [
            (("NORMAL", "NORMAL"), "x1"), (("WATER", "WATER"), "x2"),
            (("WATER", "FLYING"), "x4"), (("GRASS", "GRASS"), "x1/2"),
            (("GRASS", "DRAGON"), "x1/4"), (("GROUND", "FLYING"), "x0"),
        ]:
            with self.subTest(types=types):
                self.assertEqual(self.preview("THUNDERBOLT", *types)[0], expected)

    def test_fixed_damage_and_ohko(self):
        for move, target, expected in [
            ("FISSURE", "FLYING", "x0"), ("HORN_DRILL", "GHOST", "x0"),
            ("FISSURE", "FIRE", "-"), ("SEISMIC_TOSS", "GHOST", "-"),
            ("COUNTER", "GHOST", "-"),
        ]:
            with self.subTest(move=move, target=target):
                self.assertEqual(self.preview(move, target, target)[0], expected)

    def test_multistrike(self):
        for move, prize, expected in [
            ("FURY_ATTACK", False, "2-5 HITS"), ("FURY_ATTACK", True, "4-5 HITS"),
            ("DOUBLE_KICK", True, "2 HITS"),
        ]:
            with self.subTest(move=move, prize=prize):
                self.assertEqual(self.preview(move, "NORMAL", "NORMAL", prize)[1], expected)
