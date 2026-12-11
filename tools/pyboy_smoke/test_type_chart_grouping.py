"""Packed ROM lookup against the readable type chart.

Both the ROM table and the expected values here are built from
data/types/type_matchups.asm, so this guards the packing and the lookup
routine only. A wrong entry in the chart itself passes this test.
"""
from itertools import product
from pathlib import Path
import re
import unittest

from harness import RedRogueHarness
from benchmark_policies import load_rules
from source_constants import parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
CHART = ROOT / "data/types/type_matchups.asm"


class TypeChartStructureTest(unittest.TestCase):
    def test_each_attacker_has_exactly_one_group(self):
        attackers = re.findall(r"^\s*type_group\s+(\w+)", CHART.read_text(), re.M)
        self.assertEqual(len(attackers), len(set(attackers)), attackers)
        self.assertGreater(len(attackers), 10)


class TypeChartRuntimeTest(unittest.TestCase):
    def test_every_type_triple(self):
        chart = load_rules(ROOT).chart
        ids = [*range(9), *range(20, 27), 9, 19, 27, 255]
        triples = list(product(ids, repeat=3))
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            # Isolated CPU fixture. Run batches in scratch WRAM with interrupts
            # disabled so no game code shares the scratch or changes the bank.
            h.tick(100)
            mem = h.pyboy.memory
            mem[0xffff] = 0
            bank, addr = h.symbols.get("TypeMatchupLookup")
            mem[0x2000] = bank
            h.write8("hLoadedROMBank", bank)
            for start in range(0, len(triples), 32):
                batch = triples[start:start + 32]
                code = []
                for i, (attack, first, second) in enumerate(batch):
                    # ld bc, attack:20 / ld de, first:second / call lookup
                    # ld a,c / ld [$cf00+i],a
                    code.extend([0x01, 20, attack, 0x11, second, first,
                                 0xcd, addr & 255, addr >> 8, 0x79, 0xea, i, 0xcf])
                code.extend([0x18, 0xfe])  # jr to self once the batch finishes
                mem[0xc400:0xc400 + len(code)] = code
                h.pyboy.register_file.SP = 0xdff0
                h.pyboy.register_file.PC = 0xc400
                h.tick(2)
                self.assertEqual(h.pyboy.register_file.PC, 0xc400 + len(code) - 2)
                for i, (attack, first, second) in enumerate(batch):
                    expected = 20 * chart.get((attack, first), 1)
                    if second != first:
                        expected *= chart.get((attack, second), 1)
                    self.assertEqual(mem[0xcf00 + i], expected, batch[i])
        finally:
            h.close()

    # (attacking type, defender type 1, defender type 2, expected tenths)
    CASES = [
        ("GROUND", "FIRE", "FLYING", 0),         # Earthquake vs Charizard: immune
        ("ICE", "DRAGON", "FLYING", 40),         # Ice vs Dragonite: x4
        ("ELECTRIC", "WATER", "FLYING", 40),     # Electric vs Gyarados: x4
        ("GRASS", "GRASS", "POISON", 2),         # Grass vs Venusaur: x1/4 (5/20 -> 2/10)
        ("NORMAL", "ROCK", "GROUND", 5),         # Normal vs Geodude: x1/2
        ("GROUND", "GRASS", "POISON", 10),       # x1/2 and x2 cancel to neutral
        ("GHOST", "PSYCHIC_TYPE", "PSYCHIC_TYPE", 20),  # the ShinRed Ghost fix
        ("BIRD", "NORMAL", "NORMAL", 10),        # attacker with no group: neutral
    ]

    def test_packed_lookup_matches_the_real_multipliers(self):
        types = parse_rgbds_constants(ROOT / "constants/type_constants.asm")
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        from source_constants import parse_trainer_constants
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            mon = {"species": species["SNORLAX"], "level": 50, "moves": [moves["TACKLE"]]}
            h.inject_fight2_spec([mon], [mon], trainer_class=trainers["COOLTRAINER_M"],
                                 ai_tier=0)
            h.boot_fight2(seed=1)
            saved = [h.read8("wEnemyMoveType"), *h.read_bytes("wBattleMonType", 2)]
            for attacker, def1, def2, expected in self.CASES:
                with self.subTest(attacker=attacker, defender=(def1, def2)):
                    h.park_before_hijack()
                    h.write8("wEnemyMoveType", types[attacker])
                    h.write8("wBattleMonType", types[def1])
                    h.write8("wBattleMonType", types[def2], offset=1)
                    h.call_routine("AIGetTypeEffectiveness", limit=120)
                    self.assertEqual(h.read8("wTypeEffectiveness"), expected)
            h.write8("wEnemyMoveType", saved[0])
            h.write8("wBattleMonType", saved[1])
            h.write8("wBattleMonType", saved[2], offset=1)
        finally:
            h.close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
