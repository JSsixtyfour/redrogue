"""Room decor pieces added on the Dorm's extended tiles, MONSTER POSTER (TOP 9)
and SPACESHIP (MIDDLE 5), plus the 47 decoration dolls and the scrolling
pick list they need.

Source checks keep the vendor's piece-id tables, the stamp tables and the
Dorm's collision honest; the runtime checks stamp both pieces through the real
LoadMapData path and drive the PC's decoration picker past its first screen.
"""

from pathlib import Path
import re
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants


ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"

FIRST_BORDER = 0x79
RESERVED_GLYPHS = {0x6D, 0x70, 0x71, 0x72, 0x73, 0x75}
TOP_DINO_POSTER = 9
MIDDLE_SPACESHIP = 5
NUM_DECORATIONS = 47
NUM_PIECES = 64


def asm(name: str) -> str:
    return (ROOT / "custom_functions" / name).read_text(encoding="utf-8")


def db_rows(source: str, label: str) -> list[list[int]]:
    """Every `db` row after `label:` up to the next label."""
    body = source.split(f"\n{label}:", 1)[1]
    rows = []
    for line in body.splitlines()[1:]:
        line = line.split(";", 1)[0].strip()
        if not line:
            continue
        if not line.startswith("db "):
            break
        rows.append([int(v) for v in line[3:].split(",")])
    return rows


def dw_count(source: str, label: str) -> int:
    body = source.split(f"\n{label}:", 1)[1]
    names = re.match(r"\s*dw ((?:[^\n]*\\\n)*[^\n]*)", body).group(1)
    return len([n for n in names.replace("\\", "").split(",") if n.strip()])


def bcd2_count(source: str, label: str) -> int:
    body = source.split(f"\n{label}:", 1)[1]
    return len(re.findall(r"^\s*bcd2 \d+", re.match(r"(\s*bcd2 \d+[^\n]*)+", body).group(0), re.M))


def dorm_passable_tiles() -> set[int]:
    source = (ROOT / "data" / "tilesets" / "collision_tile_ids.asm").read_text(encoding="utf-8")
    body = source.split("\nDorm_Coll::", 1)[1]
    line = next(l for l in body.splitlines() if "coll_tiles" in l)
    return {int(v.strip().lstrip("$"), 16) for v in line.split("coll_tiles", 1)[1].split(",")}


def block_steps(block: int) -> list[list[int]]:
    """Collision tile of each 16px step: the lower-left tile of its 2x2."""
    tiles = (ROOT / "gfx" / "blocksets" / "dorm.bst").read_bytes()[block * 16:(block + 1) * 16]
    return [[tiles[(sy * 2 + 1) * 4 + sx * 2] for sx in range(2)] for sy in range(2)]


class RoomDecorSourceTest(unittest.TestCase):
    def test_vendor_piece_ids_are_a_permutation_of_the_owned_bits(self) -> None:
        vendor = asm("room_vendor.asm")
        seen = []
        for category in ("Top", "Middle", "Desk", "Plant", "Pals"):
            with self.subTest(category=category):
                rows = db_rows(vendor, f"RoomVendor{category}Ids")
                count, ids = rows[0][0], [i for row in rows[1:] for i in row]
                self.assertEqual(count, len(ids))
                if category == "Pals":  # the PC's own name table, past NONE
                    self.assertIn("dw RoomDecorationNameTable + 2, RoomVendorPalsPrices", vendor)
                    names = dw_count(asm("room_pc.asm"), "RoomDecorationNameTable") - 1
                else:
                    names = dw_count(vendor, f"RoomVendor{category}Names")
                self.assertEqual(count, names)
                self.assertEqual(count, bcd2_count(vendor, f"RoomVendor{category}Prices"))
                seen += ids
        # RoomGrantAllPieces sets exactly these bits across sRoomOwned + sRoomOwnedExt.
        self.assertEqual(sorted(seen), list(range(NUM_PIECES)))

    def test_decoration_tables_agree_on_the_count(self) -> None:
        pc = asm("room_pc.asm")
        self.assertEqual(dw_count(pc, "RoomDecorationNameTable"), NUM_DECORATIONS + 1)
        self.assertEqual(dw_count(pc, "RoomDecorationDescTable"), NUM_DECORATIONS + 1)
        self.assertIn(f"ld b, {NUM_DECORATIONS + 1}\n\tcall RoomDrawPickList", pc)
        self.assertIn(f"DEF NUM_ROOM_DECORATIONS EQU {NUM_DECORATIONS}", asm("room_decor.asm"))
        script = (ROOT / "scripts" / "SilphCoDorm.asm").read_text(encoding="utf-8")
        table = script.split("RoomDecorationTextTable:", 1)[1].split("\n\n", 1)[0]
        self.assertEqual(table.count("dw ."), NUM_DECORATIONS + 1)

    def test_every_doll_table_is_in_the_same_order(self) -> None:
        """Pokedex order, then the two objects. The owned bit belongs to the doll,
        not to its place in the list: these pairs must never change."""
        bits = {"BULBASAUR": 46, "CHARMANDER": 14, "SQUIRTLE": 15, "PIDGEY": 43, "PIDGEOT": 54,
                "SPEAROW": 31, "FEAROW": 37, "PIKACHU": 21, "SANDSHREW": 56, "NIDORAN F": 42,
                "NIDORAN M": 52, "NIDORINO": 29, "CLEFAIRY": 47, "JIGGLYPUFF": 48, "WIGGLYTUFF": 60,
                "ODDISH": 53, "MEOWTH": 50, "PSYDUCK": 28, "POLIWRATH": 55, "MACHOP": 40,
                "MACHOKE": 49, "SLOWPOKE": 44, "DODUO": 27, "SEEL": 57, "GENGAR": 18, "VOLTORB": 17,
                "CUBONE": 32, "CHANSEY": 19, "KANGASKHAN": 38, "MR. MIME": 51, "LAPRAS": 39,
                "EEVEE": 24, "VAPOREON": 45, "JOLTEON": 58, "FLAREON": 59, "PORYGON": 62,
                "OMANYTE": 16, "KABUTO": 30, "SNORLAX": 20, "ARTICUNO": 33, "ZAPDOS": 34,
                "MOLTRES": 35, "DRAGONITE": 63, "MEWTWO": 36, "MEW": 41, "POKEDEX": 22, "OLD AMBER": 23}
        order = list(bits)
        plain = lambda name: re.sub(r"[^A-Z]", "", name.upper())
        pc, vendor = asm("room_pc.asm"), asm("room_vendor.asm")

        def strings(label: str) -> list[str]:
            body = pc.split(f"\n{label}:", 1)[1]
            names = re.match(r"\s*dw ((?:[^\n]*\\\n)*[^\n]*)", body).group(1).replace("\\", "").split(",")
            return [re.search(rf"\n\{name.strip()}:\s+db \"([^@]*)@", body).group(1) for name in names][1:]

        self.assertEqual(strings("RoomDecorationNameTable"), order)
        for name, text in zip(order, strings("RoomDecorationDescTable"), strict=True):
            self.assertIn(plain(name), plain(text.replace("<NEXT>", " ")))
        ids = [i for row in db_rows(vendor, "RoomVendorPalsIds")[1:] for i in row]
        self.assertEqual(dict(zip(order, ids, strict=True)), bits)
        costs = vendor.split("\nRoomVendorPalsPrices:", 1)[1].split("RoomVendorPalsIds", 1)[0]
        self.assertEqual([plain(n).rstrip() for n in re.findall(r"bcd2 \d+ ; ([A-Z. ]+)", costs)],
                         [plain(n) for n in order])
        sprites = re.findall(r"db SPRITE_(\w+)", asm("room_decor.asm").split("DecorationSpriteTable:", 1)[1])
        self.assertEqual([plain(s.removesuffix("_DECO")) for s in sprites[:len(order)]], [plain(n) for n in order])
        script = (ROOT / "scripts" / "SilphCoDorm.asm").read_text(encoding="utf-8")
        table = script.split("RoomDecorationTextTable:", 1)[1].split("\n\n", 1)[0]
        texts = [plain(t.replace("YL", "")) for t in re.findall(r"dw \.(\w+)Text", table)][1:]
        self.assertEqual(texts, [plain(n) for n in order])

    def test_new_pieces_have_their_stamp_rows(self) -> None:
        decor = asm("room_decor.asm")
        self.assertEqual(db_rows(decor, "RoomTopBlockTable")[TOP_DINO_POSTER], [32, 3, 15])
        middle = db_rows(decor, "RoomMiddleBlockTable")
        self.assertTrue(all(len(row) == 4 for row in middle), "MIDDLE rows are (1,2) (2,2) (3,2) (1,3)")
        self.assertEqual(middle[MIDDLE_SPACESHIP], [15, 7, 8, 15])

    def test_spaceship_cannot_be_walked_on(self) -> None:
        passable = dorm_passable_tiles()
        left, right = block_steps(7), block_steps(8)
        solid = [left[0][0], left[0][1], left[1][0], left[1][1], right[0][0], right[1][0]]
        self.assertFalse([f"${t:02X}" for t in solid if t in passable],
                         "a ship step is walkable")

    def test_stamped_blocks_use_only_loaded_non_glyph_tiles(self) -> None:
        decor = asm("room_decor.asm")
        bst = (ROOT / "gfx" / "blocksets" / "dorm.bst").read_bytes()
        blocks = set((ROOT / "maps" / "SilphCoDorm.blk").read_bytes())
        for table in ("RoomTopBlockTable", "RoomMiddleBlockTable", "RoomBottomBlockTable", "RoomPCBlockTable"):
            for row in db_rows(decor, table):
                blocks.update(row)
        for block in sorted(blocks):
            tiles = bst[block * 16:(block + 1) * 16]
            with self.subTest(block=hex(block)):
                self.assertEqual(len(tiles), 16, "block is past the end of dorm.bst")
                self.assertFalse([t for t in tiles if t >= FIRST_BORDER], "tile $79+ is never loaded")
                self.assertFalse(RESERVED_GLYPHS & set(tiles), "block draws a live text glyph slot")


def prices(label: str) -> list[int]:
    body = asm("room_vendor.asm").split(f"\n{label}:", 1)[1]
    return [int(v) for v in re.findall(r"bcd2 (\d+)", re.match(r"(\s*bcd2 \d+[^\n]*)+", body).group(0))]


class RoomDecorRuntimeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.harness = RedRogueHarness(ROOT, ARTIFACTS)
        self.maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")

    def tearDown(self) -> None:
        self.harness.close()

    def park(self) -> None:
        # Same VBlank-context park as test_dorm_extended_tiles: in the Dorm every
        # frame boundary lands in PrepareOAMData, one call below VBlank.
        pc = self.harness.pyboy.register_file.PC
        if self.harness.address("VBlank") <= pc < self.harness.address("DelayFrame"):
            return
        bank = self.harness.read8("hLoadedROMBank")
        name = self.harness.symbols.nearest(bank, pc) or ""
        self.assertTrue(
            name.startswith("PrepareOAMData") and bank == self.harness.symbols.bank("PrepareOAMData"),
            f"not parked in a VBlank context: PC=${pc:04x} bank ${bank:02x} ({name})",
        )

    def test_poster_and_spaceship_stamp_and_place_their_dolls(self) -> None:
        h = self.harness
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        h.write_sram_bytes("sRoomFurniture", [TOP_DINO_POSTER | (MIDDLE_SPACESHIP << 4), 0])
        # slots 4, 5 beside the ship; slot 6 filled to prove it stays hidden
        h.write_sram_bytes("sRoomDecorSlots", [0, 0, 0, 8, 1, 2, 0, 0])
        self.park()
        h.call_routine("LoadMapData")

        cells = {offset: h.read8("wOverworldMap", offset) for offset in (35, 36, 45, 54, 55, 56, 64)}
        self.assertEqual(cells, {35: 32, 36: 3, 45: 15, 54: 15, 55: 7, 56: 8, 64: 15})

        positions = h.sprite_positions(6)
        self.assertEqual(positions[3], [4, 3], "slot 4 should stand beside the ship at (3,4)")
        self.assertEqual(positions[4], [5, 3], "slot 5 should stand beside the ship at (3,5)")
        self.assertEqual(h.read8("wSprite06StateData1"), 0, "slot 6 has no spot with the ship")
        self.assertNotEqual(h.read8("wSprite04StateData1"), 0)
        self.assertNotEqual(h.read8("wSprite05StateData1"), 0)

        h.tick(30, render=True)
        ARTIFACTS.mkdir(exist_ok=True)
        h.pyboy.screen.image.save(ARTIFACTS / "room_decor_new_pieces.png")

    def test_mewtwo_doll_keeps_its_dedicated_picture(self) -> None:
        h = self.harness
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        h.write_sram_bytes("sRoomDecorSlots", [44])
        self.park()
        h.call_routine("LoadMapData")
        sprites = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
        self.assertEqual(h.read8("wSprite01StateData1PictureID"), sprites["SPRITE_MEWTWO"])

    def test_statue_selection_preserves_other_furniture_and_dolls(self) -> None:
        h = self.harness
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        h.write_sram_bytes("sRoomFurniture", [0x59, 0xA1])
        h.write_sram_bytes("sRoomDecorSlots", [0, 8, 0, 0, 0, 0, 0, 0])
        for option, expected, block in (
            (2, [0xD9, 0xA3], 0x21),
            (1, [0xD9, 0xA1], 0x1A),
            (0, [0x59, 0xA1], 0x0F),
        ):
            with self.subTest(option=option):
                self.park()
                # The real caller uses a same-bank call with A as its input;
                # the harness trampoline clobbers A, so supply it at entry.
                bank, address = h.symbols.get("RoomWriteFurnitureBottom")
                def select(_context):
                    h.pyboy.register_file.A = option
                h.pyboy.hook_register(bank, address, select, None)
                try:
                    h.call_routine("RoomWriteFurnitureBottom")
                finally:
                    h.pyboy.hook_deregister(bank, address)
                self.assertEqual(h.read_sram_bytes("sRoomFurniture", 2), expected)
                h.call_routine("LoadMapData")
                self.assertEqual(h.read8("wOverworldMap", 66), block)
                self.assertEqual(h.read8("wOverworldMap", 33), 16, "long desk changed")
                self.assertEqual(h.read8("wOverworldMap", 35), 32, "poster changed")
                self.assertEqual(h.sprite_positions(2)[1], [7, 6])
                self.assertNotEqual(h.read8("wSprite02StateData1"), 0)

    def press(self, button: str, settle: int = 8) -> None:
        self.harness.tap(button, 4)
        self.harness.tick(settle)

    def test_decoration_picker_scrolls_to_the_new_dolls(self) -> None:
        h = self.harness
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        self.assertEqual((h.read8("wXCoord"), h.read8("wYCoord")), (1, 7), "spawn moved; re-plan the walk")
        def step(direction: str) -> None:
            # move_tile's 20-frame hold outlasts a 16-frame step in this small
            # room and walks two tiles; a short press walks exactly one.
            h.pyboy.button_press(direction)
            h.tick(3)
            h.pyboy.button_release(direction)
            h.tick(30)

        for _ in range(10):
            if h.read8("wYCoord") <= 2:
                break
            step("up")
        step("left")
        self.assertEqual((h.read8("wXCoord"), h.read8("wYCoord")), (0, 2), "did not reach the PC's front")
        step("up")  # the desk blocks the step; this only turns to face it

        picker = h.hook_flag("RoomPickDecorationForSlot")
        self.press("a", 60)
        for _ in range(40):  # PC boot text, if any, then the RoomPC menu
            if h.read8("wMaxMenuItem") >= 3 and h.read8("wTopMenuItemY") == 2:
                break
            self.press("a", 20)
        self.press("down")
        self.press("down")
        self.press("a", 30)      # DECORATIONS
        for _ in range(4):
            self.press("down")
        self.press("a", 30)      # BEDSIDE (slot 0)
        self.assertEqual(picker["count"], 1, "the decoration picker did not open")
        self.assertEqual(h.read8("wMaxMenuItem"), 11, "the picker should show 12 of its 48 rows")

        def state() -> tuple[int, int]:
            return h.read8("wBuffer", 14), h.read8("hCurrentMenuItem")

        for _ in range(NUM_DECORATIONS):
            self.press("down")
        self.assertEqual(state(), (36, 11), "down to OLD AMBER: offset 36, bottom row")
        for _ in range(12):
            self.press("up")
        self.assertEqual(state(), (35, 0), "back up past the top row scrolls one entry")
        for _ in range(12):
            self.press("down")
        self.assertEqual(state(), (36, 11))
        h.tick(10, render=True)
        ARTIFACTS.mkdir(exist_ok=True)
        h.pyboy.screen.image.save(ARTIFACTS / "room_decor_scrolled_picker.png")
        self.press("a", 30)
        self.assertEqual(h.read_sram_bytes("sRoomDecorSlots", 1), [NUM_DECORATIONS], "OLD AMBER was not stored")
        self.assertEqual(h.read8("wMenuWatchMovingOutOfBounds"), 0, "left the out-of-bounds watch on")

    def open_vendor(self) -> None:
        """Real presses: the Dorm's exit led to the Credit Exchange, then vendor 3."""
        h = self.harness
        exchange = self.maps["CREDIT_EXCHANGE"]
        h.boot_debug1(self.maps["SILPH_CO_DORM"])
        warps = h.warp_entries()
        for i in range(len(warps)):
            h.write8("wWarpEntries", 0, offset=4 * i + 2)
            h.write8("wWarpEntries", exchange, offset=4 * i + 3)

        def step(direction: str) -> None:
            h.pyboy.button_press(direction)
            h.tick(3)
            h.pyboy.button_release(direction)
            h.tick(30)

        def walk(column: int, row: int, done) -> None:
            for _ in range(40):
                x, y = h.read8("wXCoord"), h.read8("wYCoord")
                if done():
                    return
                step("up" if y > row else "down" if y < row else "right" if x < column else "left")
            self.fail(f"did not reach {(column, row)}")

        x = warps[0][1]
        while h.read8("wXCoord") != x:
            step("right" if h.read8("wXCoord") < x else "left")
        walk(x, warps[0][0] + 1, lambda: h.read8("hCurMap") == exchange)
        h.tick(200)
        walk(6, 3, lambda: (h.read8("wXCoord"), h.read8("wYCoord")) == (6, 3))
        step("up")  # face the vendor
        for i, byte in enumerate((0x12, 0x34)):
            h.write8("wPlayerCoins", byte, offset=i)
        opened = h.hook_flag("RoomVendorMenu")
        for _ in range(12):
            self.press("a", 40)
            if opened["count"] and h.read8("wMaxMenuItem") == 4:
                break
        self.assertTrue(opened["count"], "the room vendor did not open")

    def test_vendor_keeps_your_place(self) -> None:
        h = self.harness
        self.open_vendor()
        for label in ("sRoomOwned", "sRoomOwnedExt"):
            h.write_sram_bytes(label, [0] * 4)

        def credit(tens: int) -> None:
            h.write8("wPlayerCoins", 0)
            h.write8("wPlayerCoins", tens << 4, offset=1)

        def place() -> tuple[int, int, int]:
            """Scroll, cursor row, and the row the arrow is drawn on."""
            column = h.read_bytes("wTileMap", 360)[1::20]
            arrows = [row for row, tile in enumerate(column) if tile == 0xED]
            self.assertEqual(len(arrows), 1, "one arrow on the list")
            return h.read8("wBuffer", 14), h.read8("hCurrentMenuItem"), arrows[0] - 3

        def back_to_list() -> None:
            for _ in range(20):
                h.tick(20)
                if h.read8("wMaxMenuItem") == 9 and h.read8("wTopMenuItemY") == 3:
                    return
                self.press("a", 10)
            self.fail("the list did not come back")

        for _ in range(4):
            self.press("down")
        self.press("a", 30)          # PALS
        for _ in range(23):
            self.press("down")
        self.press("up")
        here = place()
        self.assertEqual(here, (14, 8, 8))
        credit(0)
        self.press("a", 60)          # refused: too dear
        self.press("a", 40)
        back_to_list()
        self.assertEqual(place(), here, "after a refusal")
        credit(9)
        self.press("a", 60)
        self.press("b", 40)          # NO
        back_to_list()
        self.assertEqual(place(), here, "after NO")
        self.press("a", 60)
        self.press("a", 240)         # YES
        for _ in range(6):
            if h.read8("wPlayerCoins", 1) != 0x90 and h.read8("wTopMenuItemY") == 3:
                break
            self.press("a", 40)
        back_to_list()
        self.assertNotEqual(h.read8("wPlayerCoins", 1), 0x90, "nothing was bought")
        self.assertEqual(place(), here, "after a purchase")
        self.press("b", 30)
        self.press("a", 30)          # the category again, from its first piece
        self.assertEqual(place(), (0, 0, 0))

    def test_vendor_shows_the_balance_and_every_price(self) -> None:
        h = self.harness
        self.open_vendor()

        def number(column: int, row: int, width: int) -> int:
            tiles = h.read_bytes("wTileMap", width, offset=row * 20 + column)
            digits = "".join(str(t - 0xF6) if t >= 0xF6 else " " for t in tiles).strip()
            return int(digits) if digits else -1

        self.assertEqual(number(13, 1, 4), 1234, "no balance on the category menu")
        for row, name in enumerate(("Top", "Middle", "Desk", "Plant", "Pals")):
            table = prices(f"RoomVendor{name}Prices")
            with self.subTest(category=name):
                self.assertLess(max(table), 100, "the price column holds two digits")
                self.press("a", 30)
                self.assertEqual(number(13, 1, 4), 1234, "no balance on the list")
                shown = h.read8("wBuffer", 18)
                for _ in range(len(table)):
                    offset = h.read8("wBuffer", 14)
                    self.assertEqual([number(17, 3 + i, 2) for i in range(shown)],
                                     table[offset:offset + shown])
                    self.press("down")
                self.assertEqual(h.read8("wBuffer", 14), len(table) - shown, "did not reach the last entry")
                self.press("b", 30)
            self.press("down")


if __name__ == "__main__":
    unittest.main()
