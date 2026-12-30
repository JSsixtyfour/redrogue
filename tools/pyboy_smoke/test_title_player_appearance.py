"""The title screen shows the player character of the save on the cartridge.

DrawTitlePlayerCharacter (engine/movie/title_player.asm) asks
GetSavedTitleAppearance (engine/menus/save.asm) for the saved choice. RED, and
every save that is missing, erased, from another schema, interrupted, has a bad
checksum or an out-of-range index, keeps the original 40x56 art in 8x8 objects
with the animated Poke Ball. Any other choice is its 56x56 front pic in 8x16
objects, standing still.

Everything goes through real cold boots from a temporary .sav: one save is made
in the lobby, then the appearance byte (and the checksum, when the case wants a
valid one) is patched in the file image. The portrait is rebuilt from VRAM and
OAM and compared pixel for pixel with the source PNG.
"""

from __future__ import annotations

import re
import tempfile
import unittest
from pathlib import Path

from PIL import Image

from harness import RedRogueHarness
from test_save_header import SRAM_LABELS, dump_sram

REPO_ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
BANK_SIZE = 0x2000

PORTRAIT_X = 82  # screen pixels, engine/movie/title_player.asm
PORTRAIT_Y = 80
RED_TILES = 35
STARTER1 = 0xB0  # CHARMANDER's internal id (constants/pokemon_constants.asm)
TITLE_BALL_Y = [0x71, 0x6F, 0x6E, 0x6D, 0x6C, 0x6D, 0x6E, 0x6F, 0x71, 0x74]  # TitleBallYTable


def save_header_writing() -> int:
    text = (REPO_ROOT / "constants/save_constants.asm").read_text(encoding="utf-8")
    return int(re.search(r"DEF SAVE_HEADER_WRITING EQU \$([0-9A-Fa-f]+)", text).group(1), 16)


SAVE_HEADER_WRITING = save_header_writing()


def sram_offset(label: str) -> int:
    bank, address = SRAM_LABELS[label]
    return bank * BANK_SIZE + address - 0xA000


def wram_symbol(label: str) -> int:
    for line in (REPO_ROOT / "pokeblue_debug.sym").read_text(encoding="utf-8").splitlines():
        parts = line.split()
        if len(parts) == 2 and parts[1] == label:
            return int(parts[0].split(":")[1], 16)
    raise KeyError(label)


def appearance_front_pics() -> list[Path]:
    """Source PNG of each PlayerAppearanceTable row, in index order."""
    labels = []
    for line in (REPO_ROOT / "data/player/appearance.asm").read_text(encoding="utf-8").splitlines():
        m = re.match(r"\s*player_appearance\s+\w+,\s*(\w+),", line)
        if m:
            labels.append(m.group(1))
    pics = {}
    for line in (REPO_ROOT / "gfx/pics.asm").read_text(encoding="utf-8").splitlines():
        m = re.match(r'(\w+)::?\s+INCBIN\s+"([^"]+)\.lz"', line)
        if m:
            pics[m.group(1)] = REPO_ROOT / f"{m.group(2)}.png"
    return [pics[label] for label in labels]


FRONT_PICS = appearance_front_pics()
NUM_APPEARANCES = len(FRONT_PICS)
# Fixed and stored in saves (constants/player_constants.asm), unlike the select order.
GALLERY_ORDER = list(range(NUM_APPEARANCES))


def png_indices(path: Path) -> list[list[int]]:
    """2bpp colour index per pixel (0 = white ... 3 = black), as rgbgfx assigns them."""
    image = Image.open(path)
    gray = image.convert("L")
    levels = sorted(set(gray.getdata()), reverse=True)
    if len(levels) > 4:
        raise AssertionError(f"{path} has more than four shades")
    # Map by brightness band, so a 2- or 3-shade pic still lands on the right index.
    def index(value: int) -> int:
        return min(3, max(0, round((255 - value) / 85)))
    w, h = gray.size
    return [[index(gray.getpixel((x, y))) for x in range(w)] for y in range(h)]


def checksum(image: bytearray) -> int:
    start, end = sram_offset("sGameData"), sram_offset("sGameDataEnd")
    return (~sum(image[start:end])) & 0xFF


def with_appearance(sav: bytes, index: int, *, fix_checksum: bool = True, joey: bool = False) -> bytes:
    image = bytearray(sav)
    offset = sram_offset("sMainData") + wram_symbol("wPlayerAppearance") - wram_symbol("wMainDataStart")
    image[offset] = index
    if joey:
        # RUN_CH_JOEY = 16: bit 0 of wRunChallengesExt (macros/code.asm run_challenge)
        image[sram_offset("sMainData") + wram_symbol("wRunChallengesExt") - wram_symbol("wMainDataStart")] |= 1
    if fix_checksum:
        image[sram_offset("sMainDataCheckSum")] = checksum(image)
    return bytes(image)


class TitleBoot:
    """Cold-boot a .sav to the settled title screen."""

    def __init__(self, sav: bytes | None, *, cgb: bool = False, rom: str = "pokeblue_debug"):
        self.tmp = tempfile.TemporaryDirectory()
        ram = None
        if sav is not None:
            ram = Path(self.tmp.name) / "game.sav"
            ram.write_bytes(sav)
        self.h = RedRogueHarness(REPO_ROOT, ARTIFACTS, ram_path=ram, cgb_mode=cgb, rom=rom)
        self.drawn = self.h.hook_flag("DrawTitlePlayerCharacter")
        self.waiting = self.h.hook_flag("DisplayTitleScreen.awaitUserInterruptionLoop")
        self.ball = self.h.hook_flag("TitleScreenAnimateBallIfStarterOut.ok")
        self.menu = self.h.hook_flag("MainMenu.mainMenuLoop")

    def to_title(self) -> None:
        h = self.h
        for _ in range(400):
            if self.drawn["count"]:
                break
            h.tap("start", 2)
            h.tick(6)
        if not self.drawn["count"]:
            raise AssertionError("title screen never drawn")
        h.wait_until(lambda: self.waiting["count"] > 0, "title screen settled", 1200)
        h.tick(2, render=True)

    def lcdc(self) -> int:
        return self.h.pyboy.memory[0xFF40]

    def oam(self) -> list[tuple[int, int, int, int]]:
        base = self.h.address("wShadowOAM")
        mem = self.h.pyboy.memory
        return [tuple(mem[base + 4 * i + j] for j in range(4)) for i in range(40)]

    def vram_tile_row(self, tile: int, row: int) -> list[int]:
        mem = self.h.pyboy.memory
        lo = mem[0x8000 + tile * 16 + row * 2]
        hi = mem[0x8000 + tile * 16 + row * 2 + 1]
        return [((lo >> (7 - b)) & 1) | (((hi >> (7 - b)) & 1) << 1) for b in range(8)]

    def portrait(self) -> list[list[int]]:
        """56x64 canvas rebuilt from the visible 8x16 objects."""
        canvas = [[None] * 56 for _ in range(64)]
        for y, x, tile, attr in self.oam():
            if y == 0:
                continue
            left, top = x - 8 - PORTRAIT_X, y - 16 - PORTRAIT_Y
            assert 0 <= left < 56 and 0 <= top < 64 and left % 8 == 0 and top % 16 == 0, (x, y)
            assert attr == 2, attr
            for half in range(2):
                for row in range(8):
                    pixels = self.vram_tile_row((tile & 0xFE) + half, row)
                    for b, value in enumerate(pixels):
                        canvas[top + half * 8 + row][left + b] = value
        return canvas

    def close(self) -> None:
        self.h.close()
        self.tmp.cleanup()


def make_base_sav(*, cgb: bool = False) -> bytes:
    h = RedRogueHarness(REPO_ROOT, ARTIFACTS, cgb_mode=cgb)
    try:
        h.boot_to_lobby(battle_count=11)
        h.call_routine("SaveGameData")
        return dump_sram(h)
    finally:
        h.close()


class TitlePlayerAppearanceTest(unittest.TestCase):
    sav: bytes

    @classmethod
    def setUpClass(cls) -> None:
        cls.sav = make_base_sav()

    def boot(self, sav: bytes | None, *, cgb: bool = False) -> TitleBoot:
        boot = TitleBoot(sav, cgb=cgb)
        self.addCleanup(boot.close)
        boot.to_title()
        return boot

    def assert_red(self, boot: TitleBoot) -> None:
        self.assertFalse(boot.lcdc() & 0x04, "Red keeps 8x8 objects")
        oam = boot.oam()
        visible = [entry for entry in oam if entry[0]]
        self.assertEqual(len(visible), RED_TILES)
        self.assertEqual([entry[2] for entry in oam[:RED_TILES]], list(range(RED_TILES)))
        self.assertEqual(oam[0][:2], (0x60, 0x5A))
        self.assertEqual(oam[10][0], 0x74, "the Poke Ball starts in Red's hand")

    def assert_portrait(self, boot: TitleBoot, index: int) -> None:
        self.assertTrue(boot.lcdc() & 0x04, "a portrait uses 8x16 objects")
        oam = boot.oam()
        self.assertEqual(sum(1 for entry in oam if entry[0]), 28)
        canvas = boot.portrait()
        expected = png_indices(FRONT_PICS[index])
        for y in range(64):
            for x in range(56):
                want = expected[y][x] if y < 56 else 0
                self.assertEqual(canvas[y][x], want,
                                 f"appearance {index} ({FRONT_PICS[index].name}) pixel {x},{y}")

    def test_every_appearance_dmg(self) -> None:
        for index in GALLERY_ORDER:
            with self.subTest(index=index):
                boot = TitleBoot(with_appearance(self.sav, index))
                try:
                    boot.to_title()
                    if index == 0:
                        self.assert_red(boot)
                    else:
                        self.assert_portrait(boot, index)
                finally:
                    boot.close()

    def test_fallbacks_show_red(self) -> None:
        header = sram_offset("sSaveHeader")
        green = with_appearance(self.sav, 25)
        cases = {"missing": None, "erased": bytes([0xFF]) * len(self.sav), "zeroed": bytes(len(self.sav))}
        old = bytearray(green)
        old[header + 4] ^= 1  # another schema id
        cases["other schema"] = bytes(old)
        interrupted = bytearray(green)
        interrupted[header] = SAVE_HEADER_WRITING
        cases["interrupted"] = bytes(interrupted)
        cases["bad checksum"] = with_appearance(self.sav, 25, fix_checksum=False)
        cases["out of range"] = with_appearance(self.sav, NUM_APPEARANCES)
        cases["255"] = with_appearance(self.sav, 0xFF)
        for name, sav in cases.items():
            with self.subTest(case=name):
                self.assert_red(self.boot(sav))

    def starter_wait(self, boot: TitleBoot) -> list[list[tuple[int, int, int, int]]]:
        """Force the next rotation to be a starter; return OAM on every frame of its wait."""
        h = boot.h
        force = h.hook_flag("TitleScreenAnimateBallIfStarterOut",
                            lambda: h.write8("wTitleMonSpecies", STARTER1))
        h.wait_until(lambda: boot.ball["count"] > 0, "starter wait", 2400)
        h.unhook_flag("TitleScreenAnimateBallIfStarterOut", force)
        frames = []
        for _ in range(40):
            h.tick(1)
            frames.append(boot.oam())
        return frames

    def test_red_ball_still_animates(self) -> None:
        boot = self.boot(with_appearance(self.sav, 0))
        ys = []
        for oam in self.starter_wait(boot):
            if not ys or ys[-1] != oam[10][0]:
                ys.append(oam[10][0])
        # The first step can land in the hook's own frame, before the first sample.
        self.assertGreaterEqual(len(ys), len(TITLE_BALL_Y) - 1)
        self.assertEqual(ys, TITLE_BALL_Y[-len(ys):])

    def test_portrait_stays_still_and_exit_restores_8x8(self) -> None:
        boot = self.boot(with_appearance(self.sav, 14))
        h = boot.h
        before = boot.oam()
        for oam in self.starter_wait(boot):
            self.assertEqual(oam, before)
        for _ in range(4):  # several more rotations
            h.tick(240)
            self.assertEqual(boot.oam(), before)
            self.assertTrue(boot.lcdc() & 0x04)
        # Held until the menu opens, as a player holds it: the title reads the
        # buttons only inside CheckForUserInterruption, and a mon rotation can
        # keep it out of there for several frames, so a 2-frame tap was missed
        # whenever it fell in one of those stretches.
        h.pyboy.button_press("start")
        try:
            h.wait_until(lambda: boot.menu["count"] > 0, "main menu", 900)
        finally:
            h.pyboy.button_release("start")
        self.assertFalse(boot.lcdc() & 0x04, "8x8 objects again after the title")

    def test_title_does_not_change_sram(self) -> None:
        sav = with_appearance(self.sav, 18)
        boot = self.boot(sav)
        boot.h.tick(600)
        after = dump_sram(boot.h)
        # Only the decode buffers may change: sSpriteBuffer0-2, bank 0 $a000-$a497.
        start = sram_offset("sSpriteBuffer0")
        skip = set(range(start, sram_offset("sSpriteBuffer2") + (sram_offset("sSpriteBuffer2") - sram_offset("sSpriteBuffer1"))))
        diffs = [i for i in range(len(sav)) if sav[i] != after[i] and i not in skip]
        self.assertEqual([hex(i) for i in diffs[:8]], [])

    def test_joey_title_shows_the_saved_choice(self) -> None:
        # JOEY plays as YOUNGSTER, but the title shows the look the player chose.
        boot = self.boot(with_appearance(self.sav, 25, joey=True))
        self.assert_portrait(boot, 25)

    def test_b_from_main_menu_redraws_the_portrait(self) -> None:
        boot = self.boot(with_appearance(self.sav, 1))
        h = boot.h
        h.tap("start", 2)
        h.wait_until(lambda: boot.menu["count"] > 0, "main menu", 900)
        drawn = boot.drawn["count"]
        for _ in range(120):  # until the menu takes input
            h.tap("b", 2)
            h.tick(4)
            if boot.drawn["count"] > drawn:
                break
        self.assertGreater(boot.drawn["count"], drawn, "B from the main menu")
        boot.waiting["count"] = 0
        h.wait_until(lambda: boot.waiting["count"] > 0, "title settled again", 1200)
        h.tick(2)
        self.assert_portrait(boot, 1)


if __name__ == "__main__":
    unittest.main()
