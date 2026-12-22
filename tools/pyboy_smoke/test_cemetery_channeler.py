"""The Cemetery's possessed Channeler (PROCEDURAL_SUBROOMS_PLAN Phase 4).

He stands on one random floor per Cemetery (object 4 of every floor map; his
flag shown on that floor only, his picture installed there only), offers a
fight, battles as a route trainer at MONEY_MATCH_STEP with no bet, heals the
party Mom's way after a win, and then says his after line.

The test generates Cemeteries until his floor is floor 1 (where the player
arrives), so the real roll, flags, picture and placement are what it checks;
then it walks to him and plays the whole exchange.
"""

from __future__ import annotations

import io
import re
import unittest
from collections import deque
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants
from text_contract import text_blocks

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
ATTEMPTS = 40
W, H, STRIDE, BASE = 10, 9, 16, 51     # CEMAP_*
QUADRANT = (4, 6, 12, 14)              # bottom-left tile of TL, TR, BL, BR
CONST = parse_rgbds_constants(ROOT / "constants/cemetery_channeler_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm",
                            parse_rgbds_constants(ROOT / "constants/round_constants.asm"))


def walkable_tiles() -> set[int]:
    text = (ROOT / "data/tilesets/collision_tile_ids.asm").read_text(encoding="utf-8")
    m = re.search(r"^Cemetery_Coll::\s*\n\s*coll_tiles\s+([^\n;]+)", text, re.M)
    return {int(t.strip().lstrip("$"), 16) for t in m.group(1).split(",")}


def from_bcd(values) -> int:
    return int("".join(f"{v:02x}" for v in values))


class CemeteryChannelerTest(unittest.TestCase):
    def setUp(self) -> None:
        self.maps = parse_map_constants(ROOT / "constants/map_constants.asm")
        self.toggles = parse_rgbds_constants(ROOT / "constants/toggle_constants.asm")
        self.sprites = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
        self.h = RedRogueHarness(ROOT, ARTIFACTS)

    def tearDown(self) -> None:
        self.h.close()

    def hidden(self, name: str) -> bool:
        i = self.toggles[name]
        return bool(self.h.read8("wToggleableObjectFlags", offset=i // 8) & 1 << i % 8)

    def press_until(self, button: str, done, description: str) -> None:
        h = self.h
        h.pyboy.button_press(button)
        try:
            h.wait_until(done, description, 600)
        finally:
            h.pyboy.button_release(button)
        h.tick(60)

    def screen_text(self) -> str:
        out = []
        for tile in self.h.read_bytes("wTileMap", 360):
            if 0x80 <= tile <= 0x99:
                out.append(chr(ord("A") + tile - 0x80))
            elif 0xA0 <= tile <= 0xB9:
                out.append(chr(ord("a") + tile - 0xA0))
            else:
                out.append(" ")
        return "".join(out)

    def walk_to(self, goal: tuple[int, int], blocked: set) -> None:
        h = self.h
        blockset = (ROOT / "gfx/blocksets/cemetery.bst").read_bytes()
        walk = walkable_tiles()
        origin = h.address("wOverworldMap") + BASE
        cells = set()
        for by in range(H):
            for bx in range(W):
                block = h.pyboy.memory[origin + by * STRIDE + bx]
                for q, i in enumerate(QUADRANT):
                    if blockset[block * 16 + i] in walk:
                        cells.add((2 * bx + q % 2, 2 * by + q // 2))
        cells -= blocked
        start = (h.read8("wXCoord"), h.read8("wYCoord"))
        came = {start: None}
        todo = deque([start])
        moves = (("up", 0, -1), ("down", 0, 1), ("left", -1, 0), ("right", 1, 0))
        while todo and goal not in came:
            here = todo.popleft()
            for button, dx, dy in moves:
                there = (here[0] + dx, here[1] + dy)
                if there in cells and there not in came:
                    came[there] = (here, button)
                    todo.append(there)
        self.assertIn(goal, came, f"no path from {start} to {goal}")
        path = []
        at = goal
        while came[at]:
            here, button = came[at]
            path.append((button, at))
            at = here
        for button, to in reversed(path):
            self.press_until(button, lambda to=to: (h.read8("wXCoord"), h.read8("wYCoord")) == to,
                             f"step to {to}")

    def follower_sheet_tiles(self, picture: int) -> list[int]:
        """The 12 standing-frame tiles (192 bytes) of a SpriteSheetPointerTable entry."""
        memory = self.h.pyboy.memory
        table_bank = self.h.symbols.bank("SpriteSheetPointerTable")
        entry = self.h.address("SpriteSheetPointerTable") + (picture - 1) * 4
        low, high, _length, bank = (memory[table_bank, entry + i] for i in range(4))
        bank &= ~(1 << self.sprites.get("SPRITE_SHEET_STAND_ONLY_F", 7)) & 0xFF
        return [memory[bank, (low | high << 8) + i] for i in range(192)]

    def follower_vram_tiles(self) -> list[int]:
        # Image base 2 = vNPCSprites tile 12.
        return [self.h.pyboy.memory[0, 0x80C0 + i] for i in range(192)]

    def talk_up(self) -> None:
        h = self.h
        h.move_tile("up")
        h.tick(10)
        h.tap("a", frames=8)
        h.tick(30)

    def test_floor_one_channeler_fights_and_heals(self) -> None:
        h = self.h
        floor1 = self.maps["PROCEDURAL_CEMETERY_1"]
        h.boot_to_lobby(battle_count=11, encounter_kind=4)
        h.write8("wStageEvent", 0)
        lobby = io.BytesIO()
        h.save_state(lobby)
        # No generic route trainer: he sees one step, and a walk past him starts
        # his battle (measured 2026-12-22: a layout put him above the path).
        # Forcing his row draws the same random numbers as rolling it.
        def no_generic(_context) -> None:
            h.pyboy.register_file.A = 0
        h.register_hook("CemGenericRoll.store", no_generic)
        for offset in range(ATTEMPTS):
            h.load_state(lobby)
            h.tick(offset * 7)
            h.preload_and_enter_wild_area(floor1, "cemetery")
            got = h.read_sram_bytes("sProcCemeteryItemGot", 1, bank=0)[0]
            if got & CONST["CEM_CHANNELER_FLOOR_MASK"] == 0:
                break
        else:
            self.fail(f"his floor was never floor 1 in {ATTEMPTS} Cemeteries")
        h.unregister_hook("CemGenericRoll.store", no_generic)
        self.assertEqual(h.read8("wSprite06StateData1PictureID"), 0, "a generic trainer stands here")
        self.assertFalse(got & 1 << CONST["BIT_CEM_CHANNELER_WON"], "a fresh Cemetery starts him beaten")
        for n in range(1, 5):
            self.assertEqual(self.hidden(f"TOGGLE_CEMETERY_{n}_CHANNELER"), n != 1,
                             f"floor {n}'s Channeler flag is wrong")
        self.assertEqual(h.read8("wSprite04StateData1"), self.sprites["SPRITE_CHANNELER"],
                         "no picture on his floor")
        cy, cx = h.sprite_positions(4)[3]                 # step coords (y, x)
        self.assertEqual((cx % 2, cy % 2), (0, 0), "not on a block's top-left step")
        ball = tuple(h.sprite_positions(1)[0])
        self.assertNotEqual((cy, cx), ball, "standing on the ball")

        # Walk to the step below him and talk; decline once. No wild encounters
        # on the way, as every stage walk does: an encounter here stalled the
        # walk once the layout moved.
        h.write8("wProcCemWildBudget", 0)
        # Every object standing on the floor is solid: the ball, the stage pair,
        # him and the resurrector (slots 1-5, those with a picture).
        blocked = {(x, y) for slot, (y, x) in enumerate(h.sprite_positions(5), 1)
                   if h.read8(f"wSprite{slot:02d}StateData1PictureID")}
        self.walk_to((cx, cy + 1), blocked)
        self.talk_up()
        for _ in range(16):
            h.tap("b", frames=8)
            h.tick(20)
        self.assertEqual(h.read8("hIsInBattle"), 0, "declining started a battle")

        # Accept and win. The lead is fainted and slot 2 is a Pikachu (its own
        # overworld sheet), so slot 2 follows into the heal and the heal must
        # bring slot 1 back as the follower, drawn with its own tiles, before
        # his "fully healed" line (old code showed slot 2's tiles until it closed).
        lead_picture = h.read8("wSprite15StateData1PictureID")
        self.assertNotEqual(lead_picture, 0, "no follower out in the Cemetery")
        pokemon = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        h.write8("wPartySpecies", pokemon["PIKACHU"], offset=1)
        h.write8("wPartyMon2", pokemon["PIKACHU"])
        h.write8("wPartyMon1HP", 0)
        h.write8("wPartyMon1HP", 0, offset=1)
        battle_count = h.read8("wBattleCount")
        seen = {"step": [], "payout": [], "themed": 0, "before_heal": [], "healed": []}
        healed_text = h.address("CemChannelerHealedText")

        def before_heal(_c):
            seen["before_heal"].append(h.read8("wSprite15StateData1PictureID"))

        def healed_line(_c):
            if (h.pyboy.register_file.HL == healed_text and not seen["healed"]
                    and h.read8("hLoadedROMBank") == h.symbols.bank("CemChannelerHealedText")):
                seen["healed"].append((h.read8("wSprite15StateData1PictureID"),
                                       h.read8("wSprite15StateData1ImageIndex"),
                                       self.follower_vram_tiles()))

        def ko(_c):
            h.write8("wEnemyMonHP", 0)
            h.write8("wEnemyMonHP", 0, offset=1)

        def no_exp(_c):
            h.write8("wPartyGainExpFlags", 0)

        def step(_c):
            seen["step"].append(h.pyboy.register_file.A)

        def payout(_c):
            seen["payout"].append(h.read8("wMoneyMatchState"))

        def themed(_c):
            seen["themed"] += 1

        hooks = (("MainInBattleLoop", ko), ("GainExperience", no_exp), ("GetRandRoster.stepReady", step),
                 ("MoneyMatchApplyPayout", payout), ("AIMoveChoiceModification5", themed),
                 ("CemChannelerHeal", before_heal), ("PrintText", healed_line))
        for label, cb in hooks:
            h.register_hook(label, cb)
        try:
            self.talk_up()
            for _ in range(40):
                if h.read8("hIsInBattle"):
                    break
                h.tap("a", frames=8)
                h.tick(20)
            self.assertTrue(h.read8("hIsInBattle"), "YES did not start the battle")
            for _ in range(200):
                if not h.read8("hIsInBattle") and seen["payout"] and h.read8("wSafariZoneGateCurScript") == 0:
                    break
                h.tap("b", frames=8)
                h.tick(20)
            for _ in range(30):                           # the heal and its boxes
                h.tap("b", frames=8)
                h.tick(20)
            h.tick(180)
        finally:
            for label, cb in reversed(hooks):
                h.unregister_hook(label, cb)
        self.assertEqual(h.read8("hCurMap"), floor1)
        self.assertEqual(seen["step"], [RAM["MONEY_MATCH_STEP"]], "party not rolled as route step 3")
        self.assertEqual(seen["themed"], 0, "Gambler's Paradise AI ran")
        self.assertEqual([s & 0xC0 for s in seen["payout"]], [0xC0], "not a no-bet fight")
        self.assertEqual(h.read8("wBattleCount"), battle_count, "he advanced the run")
        got = h.read_sram_bytes("sProcCemeteryItemGot", 1, bank=0)[0]
        self.assertTrue(got & 1 << CONST["BIT_CEM_CHANNELER_WON"], "the win was not recorded")
        hp = (h.read8("wPartyMon1HP") << 8) | h.read8("wPartyMon1HP", offset=1)
        max_hp = (h.read8("wPartyMon1MaxHP") << 8) | h.read8("wPartyMon1MaxHP", offset=1)
        self.assertEqual(hp, max_hp, "he did not heal the party")
        slot2_picture = seen["before_heal"][0] if seen["before_heal"] else None
        self.assertNotIn(slot2_picture, (None, lead_picture), "slot 2 was not following into the heal")
        self.assertNotEqual(self.follower_sheet_tiles(slot2_picture), self.follower_sheet_tiles(lead_picture))
        self.assertTrue(seen["healed"], "his healed line was never printed")
        picture, image, tiles = seen["healed"][0]
        self.assertEqual(picture, lead_picture, "slot 1 is not the follower again after his heal")
        self.assertNotEqual(image, 0xFF, "the follower is hidden during his healed line")
        self.assertEqual(tiles, self.follower_sheet_tiles(lead_picture),
                         "the follower is drawn with the wrong tiles during his healed line")
        self.assertFalse(self.hidden("TOGGLE_CEMETERY_1_CHANNELER"), "he left after the fight")

        # Talking again: his after line, no battle.
        after_pointer=h.address('CemChannelerAfterText')
        printed=[]
        def after_line(_):
            if (h.pyboy.register_file.HL==after_pointer
                    and h.read8('hLoadedROMBank')==h.symbols.bank('CemChannelerAfterText')):
                printed.append(after_pointer)
        h.register_hook('PrintText',after_line)
        try:self.talk_up()
        finally:h.unregister_hook('PrintText',after_line)
        self.assertEqual(printed,[after_pointer],"did not use the after-battle dialogue")
        authored=' '.join(text_blocks(ROOT/'custom_functions/cemetery_channeler.asm')['CemChannelerAfterText'])
        expected=' '.join(re.sub(r'[^A-Za-z]+',' ',authored).split())
        self.assertIn(expected,' '.join(self.screen_text().split()),"not the authored after line")
        for _ in range(6):
            h.tap("b", frames=8)
            h.tick(20)
        self.assertEqual(h.read8("hIsInBattle"), 0)


if __name__ == "__main__":
    unittest.main()
