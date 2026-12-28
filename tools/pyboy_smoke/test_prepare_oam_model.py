"""PrepareOAMData matches a model of the original table-driven routine.

PrepareOAMData used to walk per-OBJ Y/X/attribute layouts from
data/sprites/facings.asm (.NormalOAM / .FlippedOAM), run a CGB attribute
rewrite on every OBJ and stop on an end-of-data bit. The 2026-12-09 rewrite
writes the only layout those tables ever described directly. This fuzzes the
real routine with random sprite slots (empty, off screen, every tile base,
every facing row, unchanging sprites, wrapped screen positions, grass priority,
ball rarity, the ledge/fishing reservation) and compares the whole shadow OAM,
each slot's YADJUSTED/XADJUSTED and hOAMBufferOffset with the model below,
which transcribes the original layouts and attribute rewrite.

Both directions were checked on 2026-12-09: the test passes on the pre-rewrite
ROM (so the model is the old routine) and fails on the new ROM with the X flip
removed from the facing table (so it can fail).

No-flip sheets (PrepareOAMNoFlip, also 2026-12-09): for the pictures in
NO_FLIP, rows 3 and 7 (walk down/up step 3) are drawn unmirrored, so their walk
cycle is 1 4 1 4. Every other picture and row is unchanged.
"""
from __future__ import annotations

import io
import random
import unittest
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
SAMPLES = 120
FILL = 0x55
BIT_LEDGE_OR_FISHING = 6
CLEAR_Y = 144 + 16  # SCREEN_HEIGHT_PX + OAM_Y_OFS
_SPRITES = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
NO_FLIP = {_SPRITES[name] for name in ("SPRITE_DRATINI", "SPRITE_DRAGONAIR", "SPRITE_MAGIKARP",
                                          "SPRITE_MUK", "SPRITE_HYPNO", "SPRITE_GENERIC_GHOST",
                                          "SPRITE_MEW", "SPRITE_SHUCKLE", "SPRITE_DUGTRIO",
                                          "SPRITE_KRABBY", "SPRITE_KINGLER")}
NO_FLIP_ROWS = (3, 7)

# The original data/sprites/facings.asm, transcribed.
TILE_BASES = (0, 12, 24, 36, 48, 60, 72, 84, 96, 108, 120, 124, 108, 112)
TILES = {
    "SD": (0x00, 0x01, 0x02, 0x03), "WD": (0x80, 0x81, 0x82, 0x83),
    "SU": (0x04, 0x05, 0x06, 0x07), "WU": (0x84, 0x85, 0x86, 0x87),
    "SL": (0x08, 0x09, 0x0A, 0x0B), "WL": (0x88, 0x89, 0x8A, 0x8B),
}
UNDER_GRASS, FACING_END, XFLIP = 0x02, 0x01, 0x20
LAYOUTS = {
    "N": ((0, 0, 0), (0, 8, 0), (8, 0, UNDER_GRASS), (8, 8, UNDER_GRASS | FACING_END)),
    "F": ((0, 8, XFLIP), (0, 0, XFLIP), (8, 8, XFLIP | UNDER_GRASS),
          (8, 0, XFLIP | UNDER_GRASS | FACING_END)),
}
FACINGS = [("SD", "N"), ("WD", "N"), ("SD", "N"), ("WD", "F"),
           ("SU", "N"), ("WU", "N"), ("SU", "N"), ("WU", "F"),
           ("SL", "N"), ("WL", "N"), ("SL", "N"), ("WL", "N"),
           ("SL", "F"), ("WL", "F"), ("SL", "F"), ("WL", "F")] + [("SD", "N")] * 16


def model(slots, grass, rarity, movement_flags):
    """Original PrepareOAMData with hUpdateSpritesEnabled == 1."""
    oam = [FILL] * 160
    adjusted = {}
    offset = 0
    for slot, (picture, image, y, x) in enumerate(slots):
        if picture == 0:
            continue
        adjusted[slot] = ((y + 4) & 0xF0, x & 0xF0)
        if image == 0xFF:
            continue
        row = (image & 0xF) + (0x10 if image >= 0xA0 else 0)
        tiles, layout = FACINGS[row]
        if picture in NO_FLIP and row in NO_FLIP_ROWS:
            layout = "N"
        priority = grass[slot] & 0x80
        for tile, (dy, dx, attr) in zip(TILES[tiles], LAYOUTS[layout]):
            if attr & UNDER_GRASS:
                attr |= priority
            attr &= 0xF0
            if attr & 0x10:
                attr |= 0x04
            oam[offset:offset + 4] = [(y + 0x10 + dy) & 0xFF, (x + 8 + dx) & 0xFF,
                                      (TILE_BASES[image >> 4] + tile) & 0xFF, attr]
            offset += 4
        for entry in range(offset - 16, offset, 4):
            oam[entry + 3] |= rarity[slot]
    end = 144 if movement_flags & (1 << BIT_LEDGE_OR_FISHING) else 160
    for entry in range(offset, end, 4):
        oam[entry] = CLEAR_Y
    return oam, adjusted, offset


class PrepareOAMFuzz:
    """Shared by this DMG test and test_cgb_prepare_oam_model (the smoke runner
    gives CGB harnesses only to test_cgb_* modules)."""

    def fuzz(self, cgb: bool, seed: int):
        h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=cgb)
        try:
            h.boot_to_lobby()
            h.tick(120)
            parked = io.BytesIO()
            h.save_state(parked)
            done = {}

            def returned(_):
                done.update(oam=h.read_bytes("wShadowOAM", 160),
                            state1=h.read_bytes("wSpriteStateData1", 256),
                            offset=h.read8("hOAMBufferOffset"),
                            sp=h.pyboy.register_file.SP)
                h.pyboy.register_file.PC = h.address("DelayFrame.halt")

            h.register_hook("Bankswitch.Return", returned)
            state1 = h.address("wSpriteStateData1")
            state2 = h.address("wSpriteStateData2")
            rng = random.Random(seed)
            drawn = flipped = grassy = no_flip = 0
            for sample in range(SAMPLES):
                parked.seek(0)
                h.load_state(parked)
                h.pyboy.memory[0xFFFF] = 0  # no VBlank: one isolated call
                movement = rng.choice((0, 1 << BIT_LEDGE_OR_FISHING, 0xFF))
                h.write8("hUpdateSpritesEnabled", 1)
                h.write8("wMovementFlags", movement)
                for i in range(160):
                    h.pyboy.memory[h.address("wShadowOAM") + i] = FILL
                visible_budget = 9 if movement & (1 << BIT_LEDGE_OR_FISHING) else 10
                slots, grass, rarity = [], [], []
                for slot in range(16):
                    kind = rng.random()
                    picture = 0 if kind < 0.25 else rng.randrange(1, 256)
                    if picture and rng.random() < 0.3:
                        picture = rng.choice(sorted(NO_FLIP))
                    if picture and kind < 0.35:
                        image = 0xFF
                    else:
                        image = (rng.randrange(14) << 4) | rng.randrange(16)
                    if picture and image != 0xFF:
                        if visible_budget == 0:
                            image = 0xFF
                        else:
                            visible_budget -= 1
                    y, x = rng.randrange(256), rng.randrange(256)
                    slots.append((picture, image, y, x))
                    grass.append(rng.randrange(256))
                    rarity.append(rng.choice((0, 0, 1, 2, 3, 7)) if cgb else 0)
                    base = state1 + slot * 16
                    h.pyboy.memory[base:base + 16] = [rng.randrange(256) for _ in range(16)]
                    h.pyboy.memory[base] = picture
                    h.pyboy.memory[base + 2] = image
                    h.pyboy.memory[base + 4] = y
                    h.pyboy.memory[base + 6] = x
                    h.pyboy.memory[state2 + slot * 16 + 7] = grass[-1]
                    h.write8("wBallRarityPal", rarity[-1], slot)
                    if picture and image != 0xFF:
                        drawn += 1
                        row = (image & 0xF) + (0x10 if image >= 0xA0 else 0)
                        flipped += FACINGS[row][1] == "F"
                        no_flip += picture in NO_FLIP and row in NO_FLIP_ROWS
                        grassy += bool(grass[-1] & 0x80)
                sp = 0xDFF0
                target = h.address("Bankswitch.Return")
                h.pyboy.memory[sp:sp + 2] = [target & 0xFF, target >> 8]
                bank, addr = h.symbols.get("PrepareOAMData")
                h.pyboy.memory[0x2000] = bank
                h.write8("hLoadedROMBank", bank)
                h.pyboy.register_file.SP = sp
                h.pyboy.register_file.PC = addr
                done.clear()
                h.wait_until(lambda: bool(done), "isolated PrepareOAMData return", 4)
                self.assertEqual(done["sp"], sp + 2)
                oam, adjusted, offset = model(slots, grass, rarity, movement)
                where = f"cgb={cgb} sample={sample} slots={slots}"
                self.assertEqual(list(done["oam"]), oam, where)
                self.assertEqual(done["offset"], offset, where)
                for slot, (yadj, xadj) in adjusted.items():
                    self.assertEqual((done["state1"][slot * 16 + 10], done["state1"][slot * 16 + 11]),
                                     (yadj, xadj), where)
            self.assertFalse(h.hook_errors, h.hook_errors)
            # Coverage, so the comparison cannot pass vacuously.
            self.assertGreater(drawn, SAMPLES * 3)
            self.assertGreater(flipped, SAMPLES // 2)
            self.assertGreater(grassy, SAMPLES)
            self.assertGreater(no_flip, SAMPLES // 10)
        finally:
            h.close()

class PrepareOAMModelTest(PrepareOAMFuzz, unittest.TestCase):
    def test_dmg(self):
        self.fuzz(cgb=False, seed=0x0A11)


if __name__ == "__main__":
    unittest.main()
