"""The Cup Lass in the forest rest house and the Cemetery (CUP_LASS_PLAN.md
Phases 5-6, 2026-12-15): the gambler's place and the possessed Channeler's.

End to end in a real Forest and a real Cemetery in her first round, with her odds
raised in the loaded ROM so the stage's own roll, and everything that runs after
it, is real (the Cemetery writes its boss's form into the same byte next):

  - her picture on the FIRST entry;
  - NO starts nothing; YES fights a LASS at the final route step, with no bet;
  - one of her six prizes, once, and her after line from then on;
  - a prize a full bag left owed is handed over by talking to her again;
  - the Channeler's heal does not run for her;
  - outside her rounds the gambler and the Channeler are always home.
"""
from __future__ import annotations

import io
import unittest
from pathlib import Path

import test_cemetery_channeler as tcc
import test_forest_rest_house as tfr
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from text_contract import text_blocks

ROOT = Path(__file__).resolve().parents[2]
ROUNDS = parse_rgbds_constants(ROOT / "constants/round_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm", ROUNDS)
R = ROUNDS["ROUND_BATTLES"]
FIRST = RAM["CUP_LASS_FIRST_ROUND"]
SPRITES = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
ITEMS = parse_rgbds_constants(ROOT / "constants/item_constants.asm")
LASS = parse_trainer_class_indexes(ROOT / "constants/trainer_constants.asm")["LASS"]
HOUSE = parse_rgbds_constants(ROOT / "constants/forest_house_site_constants.asm")
CEM = parse_rgbds_constants(ROOT / "constants/cemetery_channeler_constants.asm")
PRIZES = {ITEMS[n] for n in ("HP_UP", "PROTEIN", "IRON", "CARBOS", "CALCIUM", "PP_UP")}
# The first word of her after line, as written in the source.
AFTER = text_blocks(ROOT / "custom_functions/cup_lass.asm")["CupLassPostBattleText"][0].split()[0]
HOUSE_PAID = 64                       # PF_HOUSE_LASS_PAID, in sProcForestGenScratch


def raise_odds(h) -> None:
    """CupLassRollOdds' `cp CUP_LASS_ODDS` / `ret` -> 255 of 256, in the loaded ROM."""
    bank, start = h.symbols.bank("CupLassRollOdds"), h.address("CupLassRollOdds")
    for at in range(start, start + 64):
        if [h.pyboy.memory[bank, at + i] for i in range(3)] == [0xFE, RAM["CUP_LASS_ODDS"], 0xC9]:
            h.pyboy.memory[bank, at + 1] = 0xFF
            assert h.pyboy.memory[bank, at + 1] == 0xFF, "the ROM was not patched"
            return
    raise AssertionError("CupLassRollOdds' odds compare not found")


class Exchange:
    """The whole exchange, from the cell below her."""

    def boot(self, round_index: int) -> None:
        h = self.h
        h.boot_to_lobby(battle_count=round_index * R + 3, encounter_kind=4)
        h.set_difficulty("HARD")
        h.write8("wStageEvent", 0)
        raise_odds(h)

    def tap_out(self, presses: int = 16) -> None:
        for _ in range(presses):
            self.h.tap("b", frames=8)
            self.h.tick(20)

    def talk_to_her(self) -> None:
        self.h.move_tile("up")           # blocked by her: only turns
        self.h.tick(10)
        self.h.tap("a", frames=8)
        self.h.tick(30)

    def exchange(self) -> None:
        h = self.h
        here = h.read8("hCurMap")
        self.assertFalse(self.won() or self.paid(), "a fresh stage starts her beaten or paid")
        self.talk_to_her()
        self.tap_out()
        self.assertEqual(h.read8("hIsInBattle"), 0, "declining started a battle")
        self.assertEqual(h.read8("wMoneyMatchState"), 0)
        battle_count = h.read8("wBattleCount")
        seen = {"step": [], "class": [], "prize": [], "state": [], "heal": 0}

        def ko(_c) -> None:
            h.write8("wEnemyMonHP", 0)
            h.write8("wEnemyMonHP", 0, offset=1)

        def step(_c) -> None:
            seen["step"].append(h.pyboy.register_file.A)
            seen["class"].append(h.read8("wTrainerClass"))

        def heal(_c) -> None:
            seen["heal"] += 1

        hooks = (("MainInBattleLoop", ko), ("GetRandRoster.stepReady", step),
                 ("GainExperience", lambda _c: h.write8("wPartyGainExpFlags", 0)),
                 ("GiveItem", lambda _c: seen["prize"].append(h.pyboy.register_file.B)),
                 ("MoneyMatchApplyPayout", lambda _c: seen["state"].append(h.read8("wMoneyMatchState"))),
                 ("CemChannelerHeal.him", heal))
        for label, callback in hooks:
            h.register_hook(label, callback)
        try:
            self.talk_to_her()
            for _ in range(40):
                if h.read8("hIsInBattle"):
                    break
                h.tap("a", frames=8)
                h.tick(20)
            self.assertTrue(h.read8("hIsInBattle"), "YES did not start the battle")
            for _ in range(200):
                if not h.read8("hIsInBattle") and seen["prize"]:
                    break
                h.tap("b", frames=8)
                h.tick(20)
            self.tap_out(20)
            h.tick(120)
            self.assertEqual(h.read8("hIsInBattle"), 0, "the battle never ended")
            self.assertEqual(h.read8("hCurMap"), here)
            self.assertEqual(seen["class"], [LASS], "she did not fight as a LASS")
            self.assertEqual(seen["step"], [ROUNDS["FINAL_ROUTE_STEP"]], "not at PokeManiac levels")
            self.assertEqual([s & 0xC0 for s in seen["state"]], [0xC0], "not a no-bet fight")
            self.assertEqual(len(seen["prize"]), 1, "no prize, or more than one")
            self.assertIn(seen["prize"][0], PRIZES, "the prize is not one of her six")
            self.assertEqual(seen["heal"], 0, "the Channeler's heal ran for her")
            self.assertEqual(h.read8("wBattleCount"), battle_count, "she advanced the run")
            self.assertEqual(h.read8("wSafariZoneGateCurScript"), 0, "the map script did not settle")
            self.assertTrue(self.won(), "the win was not recorded")
            self.assertTrue(self.paid(), "the prize was not recorded as given")

            self.talk_to_her()           # her after line: no second prize or fight
            self.assertIn(AFTER, self.screen_text(), "no after line")
            self.tap_out()
            self.assertEqual(len(seen["prize"]), 1, "talking again paid twice")
            self.assertEqual(h.read8("hIsInBattle"), 0)

            self.clear_paid()            # as a full bag leaves it
            self.talk_to_her()
            self.tap_out()
            self.assertEqual(len(seen["prize"]), 2, "an owed prize was not handed over")
            self.assertTrue(self.paid(), "the owed prize was not recorded as given")
        finally:
            for label, callback in reversed(hooks):
                h.unregister_hook(label, callback)


class CupLassForestHouseTest(Exchange, tfr.ForestWalk, unittest.TestCase):
    def state(self) -> int:
        return self.h.read_sram_bytes("sProcForestItemGot", 1, bank=0)[0]

    def won(self) -> bool:
        return bool(self.state() & 1 << HOUSE["BIT_PF_MONEY_MATCH_WON"])

    def paid(self) -> bool:
        return self.h.read_sram_bytes("sProcForestGenScratch", 81, bank=0)[HOUSE_PAID] != 0

    def clear_paid(self) -> None:
        scratch = self.h.read_sram_bytes("sProcForestGenScratch", 81, bank=0)
        scratch[HOUSE_PAID] = 0
        self.h.write_sram_bytes("sProcForestGenScratch", scratch, bank=0)

    def enter_house(self, round_index: int) -> None:
        h = self.h
        self.boot(round_index)
        h.preload_and_enter_wild_area(self.maps["PROCEDURAL_FOREST"], "forest")
        for name in ("SALESMAN", "MOVE_TUTOR"):          # clear of the walk
            self.hide(f"TOGGLE_PFRESTHOUSE_{name}")
        x, y = self.sites[(self.state() & tfr.SITE_MASK) - 1]
        h.write8("wProcForestWildBudget", 0)
        self.walk_to((2 * x + 1, 2 * y + 2))
        self.press_until("up", self.maps["PROCEDURAL_FOREST_REST_HOUSE"], "into the rest house")

    def test_she_has_the_gamblers_place(self) -> None:
        self.enter_house(FIRST)
        self.assertTrue(self.state() & 1 << HOUSE["BIT_PF_CUP_LASS"], "her roll did not stick")
        self.assertEqual(self.h.read8("wSprite07StateData1"), SPRITES["SPRITE_COOLTRAINER_F"],
                         "first entry: the gambler's object does not wear her picture")
        for move in ("up", "up", "up", "up", "right", "right", "right"):   # (2,7) -> (5,3)
            self.step(move)
        self.exchange()

    def test_the_gambler_stays_outside_her_rounds(self) -> None:
        self.enter_house(FIRST - 1)
        self.assertFalse(self.state() & 1 << HOUSE["BIT_PF_CUP_LASS"])
        self.assertEqual(self.h.read8("wSprite07StateData1"), SPRITES["SPRITE_GAMBLER"])


class CupLassCemeteryTest(Exchange, tcc.CemeteryChannelerTest):
    test_floor_one_channeler_fights_and_heals = None     # the parent's own

    def ready(self) -> int:
        return self.h.read_sram_bytes("sProcCemeteryReady", 1, bank=0)[0]

    def got(self) -> int:
        return self.h.read_sram_bytes("sProcCemeteryItemGot", 1, bank=0)[0]

    def won(self) -> bool:
        return bool(self.got() & 1 << CEM["BIT_CEM_CHANNELER_WON"])

    def paid(self) -> bool:
        return bool(self.ready() & 1 << CEM["BIT_CEM_LASS_PAID"])

    def clear_paid(self) -> None:
        self.h.write_sram_bytes("sProcCemeteryReady",
                                [self.ready() & ~(1 << CEM["BIT_CEM_LASS_PAID"])], bank=0)

    def enter_on_the_residents_floor(self, round_index: int) -> None:
        """Cemeteries until the resident's floor is floor 1, where the player arrives."""
        h = self.h
        self.boot(round_index)
        lobby = io.BytesIO()
        h.save_state(lobby)
        for offset in range(tcc.ATTEMPTS):
            h.load_state(lobby)
            h.tick(offset * 7)
            h.preload_and_enter_wild_area(self.maps["PROCEDURAL_CEMETERY_1"], "cemetery")
            if self.got() & CEM["CEM_CHANNELER_FLOOR_MASK"] == 0:
                return
        self.fail(f"the floor was never floor 1 in {tcc.ATTEMPTS} Cemeteries")

    def test_she_has_the_channelers_place(self) -> None:
        h = self.h
        self.enter_on_the_residents_floor(FIRST)
        self.assertTrue(self.ready() & 1 << CEM["BIT_CEM_LASS"], "her roll did not survive the preload")
        self.assertTrue(self.ready() & 1, "floor 1 is not recorded as generated")
        self.assertEqual(h.read8("wSprite04StateData1"), SPRITES["SPRITE_COOLTRAINER_F"],
                         "first entry: the Channeler's object does not wear her picture")
        h.write8("wProcCemWildBudget", 0)
        cy, cx = h.sprite_positions(4)[3]
        self.walk_to((cx, cy + 1), {(x, y) for y, x in h.sprite_positions(6)})
        self.exchange()

    def test_the_channeler_stays_outside_her_rounds(self) -> None:
        self.enter_on_the_residents_floor(FIRST - 1)
        self.assertFalse(self.ready() & 1 << CEM["BIT_CEM_LASS"])
        self.assertEqual(self.h.read8("wSprite04StateData1"), SPRITES["SPRITE_CHANNELER"])


if __name__ == "__main__":
    unittest.main()
