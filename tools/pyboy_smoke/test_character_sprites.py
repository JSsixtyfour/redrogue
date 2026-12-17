"""The named characters wear their own sheets on the maps they stand on.

Every map is entered for real, then each named object's picture id and the tiles
the loader put in VRAM are compared with the sheet built from that character's PNG.
The expected pairs are written out here, not read from the object files.
"""
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants
from test_smoke import ARTIFACTS, REPO_ROOT, HarnessTestCase

MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
SPRITES = parse_rgbds_constants(REPO_ROOT / "constants/sprite_constants.asm")
HALF = 192  # one half of a walking sheet: three 16x16 frames

# map -> {object slot: character}
CAST = {
    "PEWTER_GYM": {1: "brock"},
    "CERULEAN_GYM": {1: "misty"},
    "VERMILION_GYM": {1: "lt_surge"},
    "CELADON_GYM": {1: "erika"},
    "FUCHSIA_GYM": {1: "koga", 6: "janine"},
    "SAFFRON_GYM": {1: "sabrina"},
    "CINNABAR_GYM": {1: "blaine"},
    "VIOLET_GYM": {1: "falkner"},
    "AZALEA_GYM": {1: "bugsy"},
    "GOLDENROD_GYM": {1: "whitney"},
    "ECRUTEAK_GYM": {1: "morty"},
    "CIANWOOD_GYM": {1: "chuck"},
    "OLIVINE_GYM": {1: "jasmine"},
    "MAHOGANY_GYM": {1: "pryce"},
    "BLACKTHORN_GYM": {1: "clair"},
    "WILLS_ROOM": {1: "will"},
    "KARENS_ROOM": {1: "karen"},
    "BILLS_HOUSE": {2: "bill", 3: "bill"},
    "IGAS_DOJO": {2: "black_belt"},
    "FIGHTING_DOJO": {1: "black_belt", 2: "black_belt"},
}
# Three standing frames only, so both halves of VRAM hold the same tiles.
STAND_ONLY = {"will", "karen"}


class CharacterSpriteTest(HarnessTestCase):
    def test_each_character_draws_their_own_sheet(self) -> None:
        for map_name, cast in CAST.items():
            with self.subTest(map=map_name):
                # boot_to_lobby() only works from power-on: one harness per map.
                self.harness.close()
                self.harness = h = RedRogueHarness(REPO_ROOT, ARTIFACTS)
                h.boot_to_lobby()
                h.enter_stage_door1(MAPS[map_name], description=map_name)
                self.assertEqual(h.read8("hCurMap"), MAPS[map_name])
                vram = h.address("vNPCSprites")
                for slot, name in cast.items():
                    with self.subTest(map=map_name, name=name, slot=slot):
                        self.check(h, vram, slot, name)

    def check(self, h, vram: int, slot: int, name: str) -> None:
        self.assertEqual(h.read8("wSpriteStateData1", slot * 16), SPRITES[f"SPRITE_{name.upper()}"])
        base = h.read8("wSpriteStateData2", slot * 16 + 0x0E)
        self.assertTrue(1 <= base <= 10, f"no walking VRAM slot: {base}")
        sheet = (REPO_ROOT / "gfx/sprites" / f"{name}.2bpp").read_bytes()
        stand = sheet[:HALF]
        walk = stand if name in STAND_ONLY else sheet[HALF:]
        self.assertEqual(len(walk), HALF)
        standing = vram + (base - 1) * HALF
        self.assertEqual(bytes(h.pyboy.memory[standing:standing + HALF]), stand, "standing half")
        walking = standing + 0x800
        self.assertEqual(bytes(h.pyboy.memory[walking:walking + HALF]), walk, "walk half")


if __name__ == "__main__":
    unittest.main()
