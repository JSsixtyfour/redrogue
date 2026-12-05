"""Species party icons (gfx/party_mon_icons.asm): Pokedex 1-151 load their own
eight tiles from banks $40/$41; later species keep a category icon.

Expected bytes come from the built sheet, not from the loader's bank math, so a
wrong bank or offset fails here. Slots are chosen on both sides of the bank
split (Pokedex 128 is the last icon in the first bank, 129 the first in the
second) and at both ends of the range.

Bill's PC shows the same icons: each box slot n owns BG tiles 4n..4n+3, and
the party column is the party menu's OAM (sprites), so it is checked through
the real PC in Viridian's Pokemon Center."""

from pathlib import Path
import unittest

import autoplay
from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
DEX = parse_rgbds_constants(REPO_ROOT / "constants/pokedex_constants.asm")
SHEET = REPO_ROOT / "gfx/icons/party_mon_icons.2bpp"
ICON = 0x80  # eight tiles
POISON = 0xA5
ARTIFACTS = Path(__file__).parent / "artifacts" / "party_icons_unique"


def sheet_icon(dex: int) -> bytes:
    data = SHEET.read_bytes()
    return data[(dex - 1) * ICON:dex * ICON]


class UniquePartyIconTest(HarnessTestCase):
    # (species constant, Pokedex number or None for a category icon)
    PARTY = [("BULBASAUR", 1), ("TAUROS", 128), ("MAGIKARP", 129),
             ("MEW", 151), ("CHIKORITA", None), ("PIKACHU", 25)]

    def load_party_icons(self) -> list[bytes]:
        h = self.harness
        h.boot_to_lobby()
        h.write8("wPartyCount", len(self.PARTY))
        for slot, (name, _) in enumerate(self.PARTY):
            h.write8("wPartySpecies", SPECIES[name], slot)
        h.write8("wPartySpecies", 0xFF, len(self.PARTY))
        for i in range(len(self.PARTY) * ICON):
            h.pyboy.memory[0x8000 + i] = POISON  # a skipped copy cannot pass
        # The species each category slot asks GetPartyMonSpriteID about.
        self.category_lookups = []
        h.register_hook("GetPartyMonSpriteID", lambda _: self.category_lookups.append(
            (h.read8("hPartyMonIndex"), h.pyboy.register_file.A)))
        h.call_routine("LoadMonPartySpriteGfxWithLCDDisabled")
        return [bytes(h.pyboy.memory[0x8000 + slot * ICON + i] for i in range(ICON))
                for slot in range(len(self.PARTY))]

    def test_kanto_slots_load_their_own_icon(self):
        self.assertEqual(SHEET.stat().st_size, 151 * ICON)
        slots = self.load_party_icons()
        for slot, (name, dex) in enumerate(self.PARTY):
            if dex is None:
                continue
            with self.subTest(species=name, dex=dex):
                self.assertEqual(slots[slot], sheet_icon(dex))

    def test_species_past_151_keep_a_category_icon(self):
        slots = self.load_party_icons()
        slot = next(i for i, (_, dex) in enumerate(self.PARTY) if dex is None)
        self.assertNotEqual(slots[slot], bytes([POISON]) * ICON, "the slot was never written")
        icons = {sheet_icon(dex) for dex in range(1, 152)}
        self.assertNotIn(slots[slot], icons)
        # ...and the category is CHIKORITA's own. GetUniquePartyIcon used to hand
        # back Pokedex - 1 ($97, PIDGEOT) instead, so a bird was drawn; both checks
        # above still passed (measured 2026-12-05).
        self.assertEqual(self.category_lookups, [(slot, SPECIES["CHIKORITA"])])


class BillsPCIconTest(unittest.TestCase):
    cgb = False
    PARTY = UniquePartyIconTest.PARTY
    # 20 slots: Kanto icons around the bank split and at both ends, plus
    # category species past 151 in the middle and the last slot.
    BOX = ["BULBASAUR", "IVYSAUR", "CHIKORITA", "PIKACHU", "MEWTWO",
           "TAUROS", "MAGIKARP", "GYARADOS", "CYNDAQUIL", "EEVEE",
           "VOLTORB", "OMANYTE", "CHANSEY", "TOTODILE", "SNORLAX",
           "DRAGONITE", "ABRA", "ZUBAT", "MEW", "CHIKORITA"]

    def setUp(self):
        out = ARTIFACTS / ("cgb" if self.cgb else "dmg") / self._testMethodName
        out.mkdir(parents=True, exist_ok=True)
        self.out = out
        self.h = RedRogueHarness(REPO_ROOT, out, cgb_mode=self.cgb)
        self.addCleanup(self.h.close)
        self.phase = None
        self.h.register_hook("BillsPC_.inputLoop", lambda _: setattr(self, "phase", "grid"))
        self.h.register_hook("DisplayChangeBoxMenu", lambda _: setattr(self, "phase", "changebox"))
        self.h.register_hook("ExitBillsPC", lambda _: setattr(self, "phase", "exit"))
        maps = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
        target = maps["VIRIDIAN_POKECENTER"]
        self.h.boot_debug1(maps["SILPH_CO_DORM"])
        self.h.write8("wWarpEntries", 0, offset=6)
        self.h.write8("wWarpEntries", target, offset=7)
        for _ in range(3):
            self.press("right", 30)
        for _ in range(6):
            if self.h.read8("hCurMap") == target:
                break
            self.press("down", 40)
        self.h.wait_until(lambda: self.h.read8("hCurMap") == target, "Viridian Pokemon Center", 600)
        self.h.tick(120)

    def press(self, button, settle=20):
        self.h.tap(button, 4)
        self.h.tick(settle)

    def open_pc(self):
        h = self.h
        h.write8("wPartyCount", len(self.PARTY))
        for slot, (name, _) in enumerate(self.PARTY):
            h.write8("wPartySpecies", SPECIES[name], slot)
        h.write8("wPartySpecies", 0xFF, len(self.PARTY))
        h.write8("wBoxCount", len(self.BOX))
        for slot, name in enumerate(self.BOX):
            h.write8("wBoxSpecies", SPECIES[name], slot)
        h.write8("wBoxSpecies", 0xFF, len(self.BOX))
        agent = autoplay.AutoplayAgent(h, seed=7)
        for _ in range(60):
            if agent.position() == (13, 4):
                break
            path = autoplay.world.find_path(agent.read_grid(), agent.position(), {(13, 4)}, agent.obstacles())
            self.assertTrue(path, "no legal route to the PC")
            agent.walk(path[0])
        self.press("up", 30)
        for _ in range(30):
            if self.phase == "grid":
                break
            self.press("a")
        self.assertEqual(self.phase, "grid", "PC grid did not open")
        h.tick(30)

    def shot(self, name):
        self.h.pyboy.tick(1, render=True)
        self.h.pyboy.screen.image.save(self.out / f"{name}.png")

    def oam(self, entry):
        return [self.h.read8("wShadowOAM", entry * 4 + i) for i in range(4)]

    def tilemap(self, col, row):
        return self.h.read8("wTileMap", row * 20 + col)

    def test_box_slots_and_party_column_show_species_icons(self):
        h = self.h
        self.open_pc()
        self.shot("grid")
        vram = h.pyboy.memory
        for slot, name in enumerate(self.BOX):
            with self.subTest(box_slot=slot, species=name):
                col, row = 5 + 3 * (slot % 5), 1 + 2 * (slot // 5)
                self.assertEqual([self.tilemap(col, row), self.tilemap(col + 1, row),
                                  self.tilemap(col, row + 1), self.tilemap(col + 1, row + 1)],
                                 [4 * slot + i for i in range(4)])
                tiles = bytes(vram[0x9000 + slot * 0x40 + i] for i in range(0x40))
                dex = DEX[f"DEX_{name}"]
                if dex <= 151:
                    self.assertEqual(tiles, sheet_icon(dex)[:0x40])
                else:
                    self.assertNotIn(tiles, {sheet_icon(d)[:0x40] for d in range(1, 152)})
                    self.assertNotEqual(tiles, bytes(0x40), "the category icon was never loaded")
        for slot, (name, dex) in enumerate(self.PARTY):
            with self.subTest(party_slot=slot, species=name):
                self.assertEqual([self.tilemap(1, 2 * slot), self.tilemap(2, 2 * slot)], [0x7F, 0x7F],
                                 "the party column must be blank BG under the OAM icon")
                entries = [self.oam(4 * slot + i) for i in range(4)]
                self.assertEqual(sorted((y, x) for y, x, _, _ in entries),
                                 sorted((16 + 16 * slot + dy, 16 + dx) for dy in (0, 8) for dx in (0, 8)))
                # The hovered slot (0) animates, so it may show either frame.
                # Category icons mirror two tiles, so frame 1 may use only some.
                first = {8 * slot + i for i in range(4)}
                tiles = {tile for _, _, tile, _ in entries}
                self.assertTrue(tiles <= first or (slot == 0 and tiles <= {t + 4 for t in first}),
                                f"tiles {sorted(tiles)} are not one frame of slot {slot}")
                if dex is not None:
                    gfx = bytes(vram[0x8000 + slot * ICON + i] for i in range(ICON))
                    self.assertEqual(gfx, sheet_icon(dex))

    def test_selected_icons_animate_and_restore_when_the_cursor_leaves(self):
        h = self.h
        self.open_pc()
        self.assertEqual(h.read8("hCurrentMenuItem"), 0)
        seen = set()
        for _ in range(40):
            h.tick(1)
            seen.add(self.oam(0)[2])
        self.assertEqual(seen, {0, 4}, "the hovered party icon must alternate between its frames")
        # Leave the party slot on every phase of its animation: frame 1 must come back.
        for wait in range(14):
            self.press("right", 0)
            h.tick(2)
            self.assertGreaterEqual(h.read8("hCurrentMenuItem"), 6)
            self.assertEqual([self.oam(i)[2] for i in range(4)], [0, 1, 2, 3], f"party icon stuck after {wait} frames")
            # The hovered box slot 0 (Bulbasaur) shows its own second frame from the scratch tiles.
            frames = set()
            for _ in range(14):
                h.tick(1)
                frames.add(self.tilemap(5, 1))
            self.assertEqual(frames, {0x00, 0x50})
            self.assertEqual(bytes(h.pyboy.memory[0x9500 + i] for i in range(0x40)), sheet_icon(1)[0x40:])
            self.press("left", 0)
            h.tick(wait)
        self.press("right", 0)
        h.tick(2)
        self.press("left", 0)
        self.assertEqual(h.read8("hCurrentMenuItem"), 0)

    def palettes(self, index_reg):
        m, out = self.h.pyboy.memory, []
        for i in range(64):
            m[index_reg] = i
            out.append(m[index_reg + 1])
        return [bytes(out[n * 8:n * 8 + 8]) for n in range(8)]

    def test_party_icons_use_the_box_colors_and_exit_restores_the_map_colors(self):
        h, m = self.h, self.h.pyboy.memory
        obp0, obj = m[0xFF48], self.palettes(0xFF6A)
        self.open_pc()
        self.assertEqual(m[0xFF48], m[0xFF47], "party icons must use the BG shades")
        if self.cgb:
            self.assertTrue(all(self.oam(i)[3] & 7 == 1 for i in range(4 * len(self.PARTY))))
            self.assertEqual(self.palettes(0xFF6A)[1], self.palettes(0xFF68)[1],
                             "OBJ palette 1 must be the party column's BG palette")
        for _ in range(20):
            if self.phase == "exit":
                break
            self.press("b")
        self.assertEqual(self.phase, "exit")
        for _ in range(10):  # the PC's own menu: log off back to the map
            self.press("b", 40)
        h.tick(120)
        self.assertEqual(m[0xFF48], obp0)
        if self.cgb:
            self.assertEqual(self.palettes(0xFF6A), obj, "map object palettes not restored")

    def test_change_box_hides_party_icons_and_exit_clears_them(self):
        h = self.h
        self.open_pc()
        self.press("start", 60)
        for _ in range(10):  # through "When you change a box..." and its YES/NO
            if self.phase == "changebox":
                break
            self.press("a", 30)
        self.assertEqual(self.phase, "changebox")
        h.tick(30)
        self.shot("change_box")
        self.assertTrue(all(self.oam(i)[0] == 0 or self.oam(i)[0] >= 160 for i in range(24)),
                        "party icon OAM drawn over the CHANGE BOX list")
        for _ in range(10):
            if self.phase == "grid":
                break
            self.press("b", 30)
        self.assertEqual(self.phase, "grid")
        h.tick(30)
        self.assertEqual(self.oam(0)[:2], [16, 16], "party icons not redrawn after CHANGE BOX")
        party_oam = {tuple(self.oam(i)) for i in range(4 * len(self.PARTY))}
        # Back on the PC's own menu (normal palettes, map sprites not yet
        # reloaded): nothing has rewritten OAM since the grid closed.
        on_return = []
        h.register_hook("ReloadMainMenu", lambda _: on_return.append({tuple(self.oam(i)) for i in range(40)}))
        for _ in range(20):
            if self.phase == "exit":
                break
            self.press("b")
        self.assertEqual(self.phase, "exit")
        h.tick(240)
        self.shot("after_exit")
        icon_gfx = bytes(h.pyboy.memory[0x8000 + i] for i in range(ICON))
        self.assertNotEqual(icon_gfx, sheet_icon(1), "overworld sprite tiles were not restored")
        self.assertTrue(on_return, "the PC menu was not reloaded")
        self.assertFalse(party_oam & on_return[0], "party icon OAM still live when the PC menu returns")
        left = party_oam & {tuple(self.oam(i)) for i in range(40)}
        self.assertFalse(left, "party icon OAM left on the map")


# The CGB pass is BillsPCIconCGBTest in test_cgb_party_icons_unique.py: run_smoke.py
# sets each module's hardware mode from its name (test_cgb_*), so a CGB class here
# is refused ("classified DMG but requested CGB mode").


if __name__ == "__main__":
    unittest.main()
