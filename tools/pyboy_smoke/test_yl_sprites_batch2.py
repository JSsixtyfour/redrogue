"""Yellow Legacy sprite batch 2: 24 Pokemon sheets in three shapes.

Walking sheets (16x96) are followers/bosses and dolls; standing-only (16x48)
and one-pose (16x16) sheets are dolls only. The walking-slot loader reads 384
bytes (sheet, then sheet + $C0 for walk frames). One-pose sheets are padded to
that in the ROM; standing-only sheets are stored once (2026-11-26) and their
overworld_sprite_stand_only row makes the loader read the walk frames from the
sheet's start, so VRAM gets the same 384 bytes the old doubled copy gave.
"""

from pathlib import Path
import re
import struct
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants


ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"

WALKING = ("FEAROW", "KANGASKHAN", "LAPRAS", "MACHOP", "MEW", "NIDORAN_F", "PIDGEY", "SLOWPOKE")
STANDING = ("VAPOREON", "BULBASAUR", "CLEFAIRY", "JIGGLYPUFF", "MACHOKE", "MEOWTH", "MR_MIME",
            "NIDORAN_M", "ODDISH", "PIDGEOT", "POLIWRATH", "SANDSHREW", "SEEL2")
ONE_POSE = ("JOLTEON", "FLAREON", "WIGGLYTUFF")
BATCH = WALKING + STANDING + ONE_POSE
# Batch members later replaced by full walking sheets. They keep their place in
# BATCH (the id order above), but are tested as walking sheets.
UPGRADED_TO_WALKING = ("MR_MIME", "SANDSHREW", "CLEFAIRY",  # 2026-10-27, 2026-12-07, 2026-12-07
                       "JIGGLYPUFF", "MEOWTH",  # 2026-12-17, 2026-12-22
                       "BULBASAUR", "ODDISH", "POLIWRATH", "MACHOKE",  # 2026-12-22 x2, 2026-12-26 x2
                       "PIDGEOT")  # 2026-12-26
SHAPE = {**{n: (16, 96) for n in WALKING + UPGRADED_TO_WALKING},
         **{n: (16, 48) for n in STANDING if n not in UPGRADED_TO_WALKING},
         **{n: (16, 16) for n in ONE_POSE}}
SHEET_BYTES = 384


def sprite_ids() -> dict[str, int]:
    source = (ROOT / "constants" / "sprite_constants.asm").read_text(encoding="utf-8")
    return {m[0]: int(m[1], 16) for m in re.findall(r"const SPRITE_(\w+)\s*; \$([0-9a-f]{2})", source)}


def png_size(name: str) -> tuple[int, int]:
    data = (ROOT / "gfx" / "sprites" / f"{name.lower()}.png").read_bytes()
    return struct.unpack(">II", data[16:24])


def padded_sheet(name: str) -> bytes:
    raw = (ROOT / "gfx" / "sprites" / f"{name.lower()}.2bpp").read_bytes()
    return (raw * (SHEET_BYTES // len(raw)))[:SHEET_BYTES]


class BatchTwoSourceTest(unittest.TestCase):
    def test_ids_follow_batch_one_in_pointer_table_order(self) -> None:
        constants = (ROOT / "constants" / "sprite_constants.asm").read_text(encoding="utf-8")
        pointers = (ROOT / "data" / "sprites" / "sprites.asm").read_text(encoding="utf-8")
        for order in (re.findall(r"const SPRITE_(\w+)", constants),
                      re.findall(r"; SPRITE_(\w+)$", pointers, re.M)):
            start = order.index(BATCH[0])
            self.assertEqual(order[start - 1], "MEWTWO")
            self.assertEqual(order[start:start + len(BATCH)], list(BATCH))
        ids = sprite_ids()
        self.assertEqual([ids[n] for n in BATCH], list(range(ids["MEWTWO"] + 1, ids["MEWTWO"] + 1 + len(BATCH))),
                         "the hex comments on the constants drifted from their real values")

    def test_png_shapes(self) -> None:
        for name in BATCH:
            with self.subTest(name=name):
                self.assertEqual(png_size(name), SHAPE[name])

    def test_only_walking_sheets_resolve_for_followers_and_bosses(self) -> None:
        source = (ROOT / "custom_functions" / "procedural_cave_gen.asm").read_text(encoding="utf-8")
        table = source.split("\n.speciesSprites\n", 1)[1].split(".speciesSpritesEnd", 1)[0]
        for name in WALKING + UPGRADED_TO_WALKING:
            self.assertIn(f"db {name}, SPRITE_{name}", table)
        for name in STANDING + ONE_POSE:
            if name in UPGRADED_TO_WALKING:
                continue
            self.assertNotIn(f"SPRITE_{name}", table, f"{name} has no walk frames")


class BatchTwoRuntimeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.harness = RedRogueHarness(ROOT, ARTIFACTS)
        self.maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")

    def tearDown(self) -> None:
        self.harness.close()

    def park(self) -> None:
        pc = self.harness.pyboy.register_file.PC
        if self.harness.address("VBlank") <= pc < self.harness.address("DelayFrame"):
            return
        bank = self.harness.read8("hLoadedROMBank")
        name = self.harness.symbols.nearest(bank, pc) or ""
        self.assertTrue(
            name.startswith("PrepareOAMData") and bank == self.harness.symbols.bank("PrepareOAMData"),
            f"not parked in a VBlank context: PC=${pc:04x} bank ${bank:02x} ({name})",
        )

    def load_sprites(self) -> None:
        """InitMapSprites as any room but the Dorm runs it. The Dorm is the one map
        boot_debug1 reaches, but its dolls load no walking frames (test_dorm_dolls),
        so SpriteNeedsWalkFrames is shown another map number at its Dorm check."""
        h = self.harness
        bank, start = h.symbols.get("SpriteNeedsWalkFrames")
        dorm = self.maps["SILPH_CO_DORM"]
        check = next((address for address in range(start, start + 20)
                      if list(h.pyboy.memory[bank, address:address + 2]) == [0xFE, dorm]), None)
        self.assertIsNotNone(check, "no `cp SILPH_CO_DORM` in SpriteNeedsWalkFrames")

        def other_map(_context) -> None:
            h.pyboy.register_file.A = 0

        h.pyboy.hook_register(bank, check, other_map, None)
        # A full load (wFontLoaded clear) copies with FarCopyData2, which only
        # works with the LCD off, as it is during a map load. With the LCD on,
        # the copies outlast VBlank and every VRAM write in mode 3 is dropped,
        # so the sheets read back depended on where in the frame each byte fell.
        lcdc = h.pyboy.memory[0xFF40]
        h.pyboy.memory[0xFF40] = lcdc & 0x7F
        try:
            h.call_routine("InitMapSprites")
        finally:
            h.pyboy.hook_deregister(bank, check)
            h.pyboy.memory[0xFF40] = lcdc

    def test_each_shape_loads_both_halves_from_its_own_sheet(self) -> None:
        h = self.harness
        ids = sprite_ids()
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        chosen = ("MEW", "VAPOREON", "JOLTEON", "PORYGON")  # shapes plus imported walking sheet
        for slot, name in enumerate(chosen, start=1):
            h.write8(f"wSprite0{slot}StateData1", ids[name])
        self.park()
        self.load_sprites()
        memory = h.pyboy.memory
        vram = h.address("vNPCSprites")
        for slot, name in enumerate(chosen, start=1):
            base = h.read8(f"wSprite0{slot}StateData2ImageBaseOffset")
            with self.subTest(name=name, base=base):
                self.assertTrue(1 <= base <= 10, "not given a walking VRAM slot")
                standing = vram + (base - 1) * 192
                walking = standing + 0x800
                sheet = padded_sheet(name)
                self.assertEqual(bytes(memory[standing:standing + 192]), sheet[:192], "standing half")
                self.assertEqual(bytes(memory[walking:walking + 192]), sheet[192:], "walk half")

    def test_stand_only_sheets_load_their_poses_as_walk_frames(self) -> None:
        """Every overworld_sprite_stand_only row (the batch-2 standing sheets and
        Chansey), plus Officer Jenny (one copy of a full 16x96 sheet since
        2026-11-26), puts the same 384 bytes in VRAM that the doubled copies did."""
        h = self.harness
        ids = sprite_ids()
        pointers = (ROOT / "data" / "sprites" / "sprites.asm").read_text(encoding="utf-8")
        stand_only = re.findall(r"^\toverworld_sprite_stand_only \w+, 12 +; SPRITE_(\w+)$", pointers, re.M)
        self.assertEqual(len(stand_only), 3, stand_only)
        names = stand_only + ["OFFICER_JENNY"]
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        for start in range(0, len(names), 4):
            chosen = names[start:start + 4]
            for slot in range(1, 5):
                h.write8(f"wSprite0{slot}StateData1", ids[chosen[slot - 1]] if slot <= len(chosen) else 0)
            self.park()
            self.load_sprites()
            memory = h.pyboy.memory
            vram = h.address("vNPCSprites")
            for slot, name in enumerate(chosen, start=1):
                base = h.read8(f"wSprite0{slot}StateData2ImageBaseOffset")
                with self.subTest(name=name, base=base):
                    self.assertTrue(1 <= base <= 10, "not given a walking VRAM slot")
                    standing = vram + (base - 1) * 192
                    walking = standing + 0x800
                    sheet = padded_sheet(name)
                    self.assertEqual(bytes(memory[standing:standing + 192]), sheet[:192], "standing half")
                    self.assertEqual(bytes(memory[walking:walking + 192]), sheet[192:], "walk half")

    def test_picture_ids_past_80_load_their_own_sheet(self) -> None:
        """The loader's SpriteSheetPointerTable index was 8-bit until 2026-12-09:
        (id - 1) * 4 lost a carry, so ids $81+ read a row $200 bytes too early.
        These four straddle that edge."""
        h = self.harness
        ids = sprite_ids()
        chosen = ("GENERIC_QUAD", "DRATINI", "DRAGONAIR", "MAGIKARP")
        self.assertEqual(ids["GENERIC_QUAD"], 0x80)
        self.assertTrue(all(ids[n] > 0x80 for n in chosen[1:]), "no id past $80 to test")
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        for slot, name in enumerate(chosen, start=1):
            h.write8(f"wSprite0{slot}StateData1", ids[name])
        self.park()
        self.load_sprites()
        memory = h.pyboy.memory
        vram = h.address("vNPCSprites")
        for slot, name in enumerate(chosen, start=1):
            base = h.read8(f"wSprite0{slot}StateData2ImageBaseOffset")
            with self.subTest(name=name, base=base):
                self.assertTrue(1 <= base <= 10, "not given a walking VRAM slot")
                standing = vram + (base - 1) * 192
                walking = standing + 0x800
                sheet = padded_sheet(name)
                self.assertEqual(bytes(memory[standing:standing + 192]), sheet[:192], "standing half")
                self.assertEqual(bytes(memory[walking:walking + 192]), sheet[192:], "walk half")


if __name__ == "__main__":
    unittest.main()
