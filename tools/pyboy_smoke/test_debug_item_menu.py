"""Debug item screen (engine/debug/debug_item_menu.asm), driven with real input.

SELECT opens it from the Debug 2 setup screen and from START > OPTION in a run.
Key item rows walk OFF / TIER1-3 (or PC once three are equipped); the last row
sets any bag item's count.
"""
import re
import unittest

from source_constants import parse_rgbds_constants
from test_smoke import ARTIFACTS, HarnessTestCase, REPO_ROOT

RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
KEY_ROWS = re.findall(
    r"^\s+db (\w+),\s+KEY_ITEM_BIT_(\w+)_OWNED$",
    (REPO_ROOT / "custom_functions/key_item_pocket.asm").read_text(encoding="utf-8"), re.M)
MENU_ROWS = re.findall(
    r"^\s+db (\w+),\s+KEY_ITEM_BIT_(\w+)_OWNED / 2$",
    (REPO_ROOT / "engine/debug/debug_item_menu.asm").read_text(encoding="utf-8"), re.M)
NAMES = [item for item, _ in MENU_ROWS]
BAG_ROW = len(NAMES)
OPTION_ROW = 5  # START menu, with the Pokedex
GLYPHS = {0x7F: " ", 0x9C: ":", 0xF1: "x", 0xF3: "/", 0xEC: ">", 0xE8: "."}
GLYPHS.update({0x80 + i: chr(ord("A") + i) for i in range(26)})
GLYPHS.update({0xF6 + i: str(i) for i in range(10)})


class DebugItemMenuSourceTest(unittest.TestCase):
    def test_rows_match_the_key_item_pocket(self) -> None:
        self.assertTrue(KEY_ROWS)
        self.assertEqual(MENU_ROWS, KEY_ROWS)


class DebugItemMenuTest(HarnessTestCase):
    def line(self, y: int) -> str:
        return "".join(GLYPHS.get(b, "?") for b in self.harness.read_bytes("wTileMap", 20, offset=y * 20))

    def press(self, *buttons: str) -> None:
        for button in buttons:
            self.harness.tap(button, 6)
            self.harness.tick(10)

    def go(self, row: int) -> None:
        for _ in range(20):
            if self.harness.read8("wOptionsMenuRow") == row:
                return
            self.press("down")
        self.fail(f"cursor never reached row {row}")

    def state(self, name: str) -> tuple[bool, bool, int]:
        """(owned, equipped, tier) from SRAM."""
        bit = RAM[f"KEY_ITEM_BIT_{dict(MENU_ROWS)[name]}_OWNED"]
        owned = int.from_bytes(bytes(self.harness.read_sram_bytes("sKeyItemsBitfield", 4)), "little") >> bit
        tier = int.from_bytes(bytes(self.harness.read_sram_bytes("sKeyItemTiers", 4)), "little") >> bit
        return bool(owned & 1), bool(owned & 2), tier & 3

    def value(self, name: str) -> str:
        return self.line(1 + NAMES.index(name))[14:19].strip()

    def set_off(self, name: str) -> None:
        self.go(NAMES.index(name))
        for _ in range(5):
            if self.value(name) == "OFF":
                return
            self.press("left")
        self.fail(f"{name} never reached OFF")

    def open_items(self) -> None:
        opened = self.harness.hook_flag("DebugItemMenu")
        self.press("select")
        self.assertEqual(opened["count"], 1)
        self.harness.tick(20)
        self.assertIn("LEFTOVERS", self.line(1))

    def shot(self, name: str) -> None:
        self.harness.tick(4, render=True)
        self.harness.pyboy.screen.image.save(ARTIFACTS / f"debug_item_menu_{name}.png")

    def open_debug_menu(self) -> None:
        h = self.harness
        debug_menu = h.hook_flag("DebugMenu")
        h.tick(240)
        h.pyboy.button_press("select")
        for _ in range(300):
            h.tap("start", 1)
            if debug_menu["count"]:
                break
        h.pyboy.button_release("select")
        h.tick(30)

    def test_setup_screen_choices_reach_the_lobby(self) -> None:
        h = self.harness
        drawn = h.hook_flag("OptDrawCursor")
        self.open_debug_menu()
        for button in ("down", "down", "down", "a"):
            h.tap(button)
        h.wait_until(lambda: drawn["count"] >= 1, "the Debug 2 config screen", 600)
        h.tick(10)
        self.assertIn("SEL:ITEMS", self.line(15))
        h.write8("wItemQuantity", 77)  # the SEED row
        h.write8("wBattleCount", 12)
        self.press("down")
        self.shot("setup")

        self.open_items()
        self.assertEqual(self.value("LEFTOVERS"), "TIER1")
        for name in ("LEFTOVERS", "PP_TONIC", "KO_DEFIANCE"):
            self.set_off(name)
            self.assertEqual(self.state(name), (False, False, 0))
        self.go(NAMES.index("ITEM_DICE"))
        self.press("right", "right", "right")
        self.assertEqual(self.value("ITEM_DICE"), "TIER3")
        self.go(NAMES.index("ELEMENT_BOY"))
        self.press("right", "a")
        self.assertIn("FIGHTING", self.line(17))
        self.shot("keys")
        self.press("b")
        h.tick(20)

        # Back on the setup screen with nothing of its own disturbed.
        self.assertIn("BATTLES", self.line(1))
        self.assertEqual(h.read8("wOptionsMenuRow"), 1)
        self.assertEqual(h.read8("wOptionsMenuPage"), 0)
        self.assertEqual(h.read8("wItemQuantity"), 77)
        self.assertEqual(h.read8("wBattleCount"), 12)

        entered = h.hook_flag("SelectAndPatchLobbyExit.noDebug2DoorForce")
        self.press("start")
        for _ in range(400):
            h.tap("a", 1)
            if entered["count"]:
                break
        self.assertTrue(entered["count"], "lobby never loaded")
        self.assertEqual(self.state("ITEM_DICE"), (True, True, 2))
        self.assertEqual(self.state("ELEMENT_BOY"), (True, True, 0))
        self.assertEqual(self.state("LEFTOVERS"), (False, False, 0))
        self.assertEqual((h.read8("wDiceCharges") >> 4) & 3, 3)

    def test_mid_run_from_the_start_menu(self) -> None:
        h = self.harness
        h.boot_to_lobby()
        h.tick(240)
        h.write8("wCurItem", 0x99)
        menu = h.hook_flag("DrawStartMenu")
        for _ in range(10):
            self.press("start")
            h.tick(20)
            if menu["count"]:
                break
            self.press("b")
        self.assertTrue(menu["count"], "START menu never opened")
        for _ in range(10):
            if h.read8("hCurrentMenuItem") == OPTION_ROW:
                break
            self.press("down")
        drawn = h.hook_flag("OptDrawCursor")
        self.press("a")
        h.wait_until(lambda: drawn["count"] >= 1, "the option screen", 600)
        h.tick(20)
        self.assertIn("SEL:ITEMS", self.line(15))
        self.open_items()

        # Every state of one row, both directions.
        self.set_off("LEFTOVERS")
        seen = []
        for _ in range(4):
            self.press("right")
            seen.append((self.value("LEFTOVERS"), self.state("LEFTOVERS")))
        self.assertEqual(seen, [("TIER1", (True, True, 0)), ("TIER2", (True, True, 1)),
                                ("TIER3", (True, True, 2)), ("OFF", (False, False, 0))])
        self.press("left")
        self.assertEqual(self.state("LEFTOVERS"), (True, True, 2))
        self.assertEqual(h.read8("wHealAllItemLevel"), 8)

        # LEFTOVERS, PP TONIC and KO DEFIANCE fill the three slots.
        self.go(NAMES.index("TURN_REWIND"))
        self.press("right")
        self.assertEqual((self.value("TURN_REWIND"), self.state("TURN_REWIND")), ("PC", (True, False, 0)))
        self.press("right")
        self.assertEqual(self.value("TURN_REWIND"), "OFF")
        self.press("right")
        self.set_off("PP_TONIC")
        self.go(NAMES.index("TURN_REWIND"))
        self.press("right", "right")
        self.assertEqual(self.state("TURN_REWIND"), (True, True, 1))
        self.assertEqual(h.read8("wTurnRewindUsages"), 3)

        # Bag row: POTION is first, LEFT wraps to BIG NUGGET. A run starts with
        # some potions, so clear them to see every step.
        h.write8("wRecoveryItemCounts", 0)
        h.write8("wValuableItemCounts", 0, offset=3)
        self.go(BAG_ROW)
        counts = []
        for _ in range(4):
            self.press("a")
            counts.append((h.read8("wRecoveryItemCounts"), self.line(1 + BAG_ROW)[16:19]))
        self.assertEqual(counts, [(1, "x 1"), (10, "x10"), (99, "x99"), (0, "x 0")])
        self.press("left", "a")
        self.assertIn("BIG NUGGET", self.line(1 + BAG_ROW))
        self.assertEqual(h.read8("wValuableItemCounts", 3), 1)
        self.press("right")
        self.assertIn("POTION", self.line(1 + BAG_ROW))
        self.shot("bag")

        self.press("b")
        h.tick(20)
        self.assertIn("SEL:ITEMS", self.line(15))
        self.assertEqual(h.read8("wOptionsMenuPage"), 0)
        self.shot("option")
        self.press("b")
        h.tick(60)
        overworld = h.hook_flag("OverworldLoop")
        self.press("b")
        h.wait_until(lambda: overworld["count"] > 0, "the overworld after closing the menus", 600)

    def test_every_bag_item_name_and_count_byte(self) -> None:
        h = self.harness
        h.boot_fight2(seed=17)
        tables = (REPO_ROOT / "custom_functions/pocket_items.asm").read_text(encoding="utf-8")
        items = parse_rgbds_constants(REPO_ROOT / "constants/item_constants.asm")
        index = 0
        for table, counts in (("Recovery", "wRecoveryItemCounts"), ("Stat", "wStatItemCounts"),
                              ("Valuable", "wValuableItemCounts")):
            body = tables.split(f"{table}ItemTable::")[1].split("db $FF")[0]
            names = [n.strip() for row in re.findall(r"^\s+db ([^;\n]+)", body, re.M) for n in row.split(",")]
            for slot, name in enumerate(names):
                with self.subTest(item=name):
                    h.write8("wOptionsMenuPage", index)
                    h.call_routine("DebugItemBagEntry")
                    self.assertEqual(h.read8("wCurItem"), items[name])
                    regs = h.last_call_registers
                    hl = regs["HL"] if "HL" in regs else regs["H"] << 8 | regs["L"]
                    self.assertEqual(hl, h.address(counts) + slot)
                index += 1
        self.assertEqual(index, 43)


if __name__ == "__main__":
    unittest.main()
