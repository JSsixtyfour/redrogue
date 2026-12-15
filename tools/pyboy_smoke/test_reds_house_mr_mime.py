#!/usr/bin/env python3
"""Red's House 1F has a wandering Mr. Mime with a broom (2026-12-15).

Its text id sits before the TV's on purpose: DisplayTextID reads any id up to
wNumSprites as a sprite, so a TV id of 2 would have shown Mr. Mime's text.
"""

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants


ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
MIME = 2  # object slot
STEPS = {"down": (0, 1), "up": (0, -1), "left": (-1, 0), "right": (1, 0)}


class RedsHouseMrMimeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        maps = parse_map_constants(ROOT / "constants/map_constants.asm")
        self.h.boot_to_lobby(battle_count=1)
        self.h.enter_stage_door1(maps["REDS_HOUSE_1F"], description="Red's House 1F")

    def tearDown(self) -> None:
        self.h.close()

    def player(self) -> tuple[int, int]:
        return self.h.read8("wXCoord"), self.h.read8("wYCoord")

    def mime(self) -> tuple[int, int]:
        # MapY/MapX carry the engine's 4-step border.
        return (self.h.read8("wSprite02StateData2MapX") - 4,
                self.h.read8("wSprite02StateData2MapY") - 4)

    def test_wanders_with_its_own_sheet(self) -> None:
        h = self.h
        sprites = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
        self.assertEqual(h.read8("wNumSprites"), 2)
        self.assertEqual(h.read8("wSprite02StateData1PictureID"), sprites["SPRITE_MR_MIME_BROOM"])
        sheet = (ROOT / "gfx/sprites/mr_mime_broom.2bpp").read_bytes()
        base = (h.read8("wSprite02StateData2ImageBaseOffset") - 1) * 0xC0
        for start, name in ((0x8000, "standing"), (0x8800, "walking")):
            half = sheet[:192] if name == "standing" else sheet[192:]
            vram = bytes(h.pyboy.memory[start + base + i] for i in range(192))
            self.assertEqual(vram, half, f"{name} frames are not the broom sheet")
        seen = set()
        for _ in range(200):
            h.tick(16)
            seen.add(self.mime())
        self.assertGreater(len(seen), 3, f"never wandered: {seen}")
        for x, y in seen:
            self.assertTrue(0 <= x < 8 and 1 <= y < 8, f"left the room: {(x, y)}")

    def test_talking_shows_its_text(self) -> None:
        h = self.h
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        hits: list[int] = []
        cries: list[int] = []
        h.register_hook("DisplayTextID", lambda _context: hits.append(h.read8("hTextID")))
        h.register_hook("PlayCry", lambda _context: cries.append(h.pyboy.register_file.A))
        for _ in range(400):
            (px, py), (mx, my) = self.player(), self.mime()
            dx, dy = mx - px, my - py
            facing = next((d for d, step in STEPS.items() if step == (dx, dy)), None)
            if facing:
                h.tap(facing)
                h.tick(8)
                h.tap("a")
                h.tick(30)
                if hits:
                    break
                continue
            # The door row is a warp: never step onto it.
            if abs(dx) >= abs(dy):
                want = "right" if dx > 0 else "left"
            else:
                want = "down" if dy > 0 else "up"
            if want == "down" and py >= 6:
                want = "left"
            h.tap(want, 8)
            h.tick(16)
        self.assertTrue(hits, f"never talked: player {self.player()}, Mr. Mime {self.mime()}")
        for _ in range(60):
            if cries:
                break
            h.tick(10)
        self.assertEqual(hits, [MIME])
        self.assertEqual(cries, [species["MR_MIME"]], "its text never played its cry")
        h.tick(60, render=True)
        ARTIFACTS.mkdir(exist_ok=True)
        h.pyboy.screen.image.save(ARTIFACTS / "reds_house_mr_mime.png")


class RedsHouseTextOrderTest(unittest.TestCase):
    def test_tv_text_id_is_not_read_as_a_sprite(self) -> None:
        constants = (ROOT / "scripts/RedsHouse1F.asm").read_text()
        order = [constants.index(f", TEXT_REDSHOUSE1F_{name}") for name in ("MOM", "MR_MIME")]
        order.append(constants.index("TEXT_REDSHOUSE1F_TV\n"))
        self.assertEqual(order, sorted(order), "object text ids must come before sign text ids")


if __name__ == "__main__":
    unittest.main()
