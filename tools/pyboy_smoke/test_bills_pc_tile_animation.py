"""Bill's PC icons must not be rewritten by the room's tile animation.

The PC draws its party/box icons as BG tiles $00-$4b. The overworld animates the
flower tile ($03) and the water tile ($14) in the same tile range, so a PC in a room
on an animated tileset (Flora's Grotto is on Gym, TILEANIM_WATER_FLOWER) used to see
two icon quarters overwritten while the grid was open. This opens Flora's Grotto's
bridge PC through the real hidden event and watches those two tiles.
"""
import os
from pathlib import Path
import unittest

import autoplay
from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).parent / "artifacts" / "bills_pc_tile_animation"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
TILEANIM_WATER_FLOWER = 2
ICON_TILES = {"flower $03": 0x9030, "water $14": 0x9140}  # vChars2 tiles
PC_SPOT = (0, 2)  # below the hidden event at (0, 1), facing up
WATCH_FRAMES = 300  # the flower and water steps each run about 14 times in this window


class BillsPCTileAnimationTest(unittest.TestCase):
    def setUp(self):
        ARTIFACTS.mkdir(parents=True, exist_ok=True)
        # REDROGUE_TILEANIM_ROM lets a pre-fix build be checked (it must fail).
        self.h = RedRogueHarness(ROOT, ARTIFACTS, rom=os.environ.get("REDROGUE_TILEANIM_ROM", "pokeblue_debug"))
        self.addCleanup(self.h.close)
        self.phase = None
        self.h.register_hook("BillsPC_.inputLoop", lambda _: setattr(self, "phase", "grid"))
        self.h.register_hook("ExitBillsPC", lambda _: setattr(self, "phase", "exit"))
        self.anim_calls = 0
        for label in ("AnimateFlowerTile", "AnimateWaterTile"):
            self.h.register_hook(label, lambda _: setattr(self, "anim_calls", self.anim_calls + 1))

    def press(self, button, settle=20):
        self.h.tap(button, 4)
        self.h.tick(settle)

    def enter_grotto(self):
        h, target = self.h, MAPS["FLORAS_GROTTO"]
        h.boot_debug1(MAPS["SILPH_CO_DORM"])
        # Send the Dorm's first warp to Flora's Grotto and walk through it, so the
        # room loads its own tileset and animation setting through the engine.
        h.write8("wWarpEntries", 0, offset=6)
        h.write8("wWarpEntries", target, offset=7)
        for _ in range(3):
            self.press("right", 30)
        for _ in range(6):
            if h.read8("hCurMap") == target:
                break
            self.press("down", 40)
        h.wait_until(lambda: h.read8("hCurMap") == target, "Flora's Grotto", 600)
        h.tick(120)
        # The bridge PC answers only when the room was entered from the lobby.
        h.write8("wWarpedFromWhichMap", MAPS["INDIGO_PLATEAU_LOBBY"])

    def open_pc(self):
        agent = autoplay.AutoplayAgent(self.h, seed=7)
        for _ in range(40):
            if agent.position() == PC_SPOT:
                break
            path = autoplay.world.find_path(agent.read_grid(), agent.position(), {PC_SPOT}, agent.obstacles())
            self.assertTrue(path, f"no route to the PC from {agent.position()}")
            agent.walk(path[0])
        self.assertEqual(agent.position(), PC_SPOT)
        self.press("up", 30)
        for _ in range(30):
            if self.phase == "grid":
                break
            self.press("a")
        self.assertEqual(self.phase, "grid", "BILL's PC grid did not open")

    def icon_tiles(self):
        return {name: bytes(self.h.pyboy.memory[a:a + 16]) for name, a in ICON_TILES.items()}

    def test_flora_grotto_pc_icons_are_not_animated(self):
        h = self.h
        self.enter_grotto()
        self.assertEqual(h.read8("hTileAnimations"), TILEANIM_WATER_FLOWER,
                         "Flora's Grotto no longer animates its tiles, so this test proves nothing")
        self.open_pc()
        h.tick(30)
        start, self.anim_calls = self.icon_tiles(), 0
        changed = {name: 0 for name in ICON_TILES}
        before = start
        for _ in range(WATCH_FRAMES):
            h.tick(1)
            now = self.icon_tiles()
            for name in ICON_TILES:
                changed[name] += now[name] != before[name]
            before = now
        self.assertEqual(changed, {name: 0 for name in ICON_TILES}, "frames on which an icon tile was rewritten")
        self.assertEqual(self.anim_calls, 0, "tile animation ran while the PC grid was open")

        for _ in range(20):
            if self.phase == "exit":
                break
            self.press("b")
        self.assertEqual(self.phase, "exit", "BILL's PC did not close")
        h.tick(240)
        self.assertEqual(h.read8("hTileAnimations"), TILEANIM_WATER_FLOWER,
                         "the room's tile animation was not restored after the PC")


if __name__ == "__main__":
    unittest.main()
