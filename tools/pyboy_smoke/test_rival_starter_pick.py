"""Blue's starter pick scores each candidate's type matchup against the
player's starter: attack first (+5 if the candidate's types hit the player's
super-effectively), then defense (+4 immune, +3 resisted, +2 neutral, +1 weak,
+0 double weak, from the player's best type). Rarity still decides first, and
an equal score still goes to the coin.

Every case uses Great Ball species, so rarity ties and the score decides. Each
case runs with the taken ball in every slot, so the outcome cannot come from
ball order or from the coin.
"""
from __future__ import annotations

from itertools import permutations
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]

# (player's starter, expected pick, other candidate, why)
CASES = (
    ("MEOWTH", "GEODUDE", "CHARMANDER", "Rock/Ground resists Normal; Fire takes it neutrally"),
    ("DIGLETT", "DODUO", "MEOWTH", "Flying is immune to Ground; Normal takes it neutrally"),
    ("SQUIRTLE", "MEOWTH", "CHARMANDER", "neutral beats weak"),
    ("SQUIRTLE", "CHARMANDER", "GEODUDE", "2x weak beats 4x weak"),
    ("MEOWTH", "MACHOP", "GEODUDE", "a super-effective attack outranks any defense"),
)


class RivalStarterPickTest(unittest.TestCase):
    def test_matchup_score_decides_equal_rarity(self) -> None:
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            h.boot_to_lobby()
            for player, expected, other, why in CASES:
                for order in permutations((player, expected, other)):
                    slot = order.index(player) + 1
                    with self.subTest(order=order, why=why):
                        h.park_before_hijack()
                        for index, mon in enumerate(order):
                            h.write8("wRoguePokemon1", species[mon], offset=index)
                            h.write8("wRoguePokemonForm1", 0, offset=index)
                        h.pyboy.register_file.E = slot
                        rival, packed = h.call_routine(
                            "RivalPickStarter",
                            capture=lambda x: (x.read8("wRivalStarter"),
                                               x.read8("wRivalStarterBallSpriteIndex")))
                        self.assertEqual(rival, species[expected], why)
                        self.assertEqual(packed & 15, order.index(expected) + 1,
                                         "the walk targets the chosen ball")
        finally:
            h.close()


if __name__ == "__main__":
    unittest.main()
