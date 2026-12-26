"""A wild area's boss always has an attack, in its battle and when it joins
(custom_functions/boss_attack.asm).

A wild mon gets its last four level-up moves, which can all be status moves. A
boss then gets the last attack it learned in slot 1, in place of its oldest move.
The battle side runs LoadEnemyMonData with the signals the game sets for a boss
and wAITier 0, as in the rounds where a boss has no AI. The gift side runs the
four areas' real join offers, with only the text, menus and boss level replaced,
and must give the moves and PP of the battle. audit_boss_has_attack.py checks
every boss the game can roll.
"""
from __future__ import annotations

import io
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "tools/balance"), str(ROOT / "tools")]
from harness import RedRogueHarness  # noqa: E402
from source_constants import parse_map_constants, parse_rgbds_constants  # noqa: E402
from test_move_tutor_prices import return_from_call, run_entry  # noqa: E402
import movesets  # noqa: E402

MOVES = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
SPECIES = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm")
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
PP = movesets.load().pp
CARRY = 0x10
PARTY, BOX, MON_MOVES, MON_PP = 44, 33, 8, 29
PARTY_LENGTH, MONS_PER_BOX = 6, 20

# species, form, level, moves without the repair, attack that belongs in slot 1
REPAIRED = [
    ("HOPPIP", 0, 21, ["STUN_SPORE", "RECOVER", "SLEEP_POWDER", "LEECH_SEED"], "ABSORB"),
    ("CHIKORITA", 0, 27, ["LEECH_SEED", "REFLECT", "POISONPOWDER", "RECOVER"], "RAZOR_LEAF"),
    ("CHANSEY", 0, 44, ["SING", "GROWL", "MINIMIZE", "DEFENSE_CURL"], "DOUBLESLAP"),
    ("MEWTWO", 0, 55, ["BARRIER", "RECOVER", "MIST", "AMNESIA"], "PSYCHIC_M"),
    # A form's own learnset: the ordinary Vaporeon would get AURORA_BEAM.
    ("VAPOREON", 1, 48, ["MIST", "HAZE", "BARRIER", "REST"], "ICE_BEAM"),
]
OFFERS = {
    "cave": "ProceduralCave1BossOfferText",
    "forest": "ProceduralForestBossOfferText",
    "facility": "ProceduralFacilityBossOfferText",
    "cemetery": "ProceduralCemetery4BossOfferText",
}


def with_pp(names: list[str]) -> tuple[list[int], list[int]]:
    """(move ids, full PP), four slots each."""
    names = names + [""] * (4 - len(names))
    return [MOVES[n] if n else 0 for n in names], [PP[n] if n else 0 for n in names]


class BossHasAttackTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.h = h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        h.boot_to_lobby()
        h.park_before_hijack(idle=True)
        cls.state = io.BytesIO()
        h.save_state(cls.state)
        for label in OFFERS.values():  # the code after the text_asm byte
            bank, address = h.symbols.get(label)
            assert h.pyboy.memory[bank, address] == 8, f"{label} does not start with text_asm"
            h.symbols._symbols[f"{label}.code"] = (bank, address + 1)

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()

    def battle(self, species: str, form: int, level: int, *, area: str | None = "cave"):
        """(moves, PP, random state) of a wild mon as its battle loads it; area None = no boss."""
        h = self.h
        self.state.seek(0)
        h.load_state(self.state)
        talked = 1 << RAM["BIT_TALKED_TO_TRAINER"]
        overworld_boss = area not in (None, "cemetery")
        status = h.read8("wStatusFlags3") & ~talked & 0xFF
        maps = {"cave": "PROCEDURAL_CAVE_1", "forest": "PROCEDURAL_FOREST", "facility": "PROCEDURAL_FACILITY",
                "cemetery": "PROCEDURAL_CEMETERY_4", None: "PROCEDURAL_CAVE_1"}

        def setup(h) -> None:
            for label, value in {
                "hIsInBattle": 1, "wIsTrainerBattle": 0, "wAITier": 0, "wLinkState": 0, "wEnemyBattleStatus3": 0,
                "wProcCemBossBattle": int(area == "cemetery"), "wOptionalEncounterBattle": 0,
                "wStatusFlags3": status | talked * overworld_boss, "hActiveSpriteIndex": 1,
                "hCurMap": MAPS[maps[area]], "wEnemyMonSpecies2": SPECIES[species],
                "wCurPartySpecies": SPECIES[species], "wCurSpecies": SPECIES[species], "wCurEnemyLevel": level,
                "wSpawnForm": form, "wSpawnDVSlot": 0, "wSpawnShiny": 0,
            }.items():
                h.write8(label, value)
            h.write_sram_bytes("sProcCemeteryBossMove", [MOVES["CONFUSE_RAY"]], bank=0)
            h.seed_rng([3, 5, 7, 11])
            h.pyboy.memory[0xFFFF] = 0  # VBlank draws from the random state too

        # run_entry, not call_routine: the lobby frame that call_routine resumes ran
        # with the Cemetery's map id and crashed after a correct return (2026-12-25).
        got = run_entry(h, "LoadEnemyMonData", setup=setup, capture=lambda h: {
            "mon": (h.read8("wEnemyMonSpecies"), h.read8("wEnemyMonLevel")),
            "moves": h.read_bytes("wEnemyMonMoves", 4), "pp": h.read_bytes("wEnemyMonPP", 4),
            "random": h.read_bytes("wRandomTable", 10)})
        self.assertEqual(got["mon"], (SPECIES[species], level))
        return got["moves"], got["pp"], got["random"]

    def gift(self, entry: str, species: str, form: int, level: int, *, party: int = 1, box: int = 2):
        """Say yes to a join offer. Every byte of the party and box, and how the entry returned."""
        h = self.h
        self.state.seek(0)
        h.load_state(self.state)

        def everything(h) -> dict:
            return {"party_count": h.read8("wPartyCount"), "box_count": h.read8("wBoxCount"),
                    "party": h.read_bytes("wPartyMon1", PARTY * PARTY_LENGTH),
                    "box": h.read_bytes("wBoxMon1", BOX * MONS_PER_BOX)}

        def setup(h) -> None:
            self.assertEqual(h.read8("hIsInBattle"), 0)
            for label, value in {
                "wPartyCount": party, "wBoxCount": box, "wRoguePokemon1": SPECIES[species],
                "wRoguePokemonForm1": form, "wSpawnForm": form, "wSpawnDVSlot": 0, "wSpawnShiny": 0,
                "wEnemyMonCatchRate": 0, "wEnemyBattleStatus3": 0, "wProcCemBossBattle": 0,
                "wCurEnemyLevel": 0, "wAddedToParty": 0,
            }.items():
                h.write8(label, value)
            if party < PARTY_LENGTH:
                h.write8("wPartySpecies", 0xFF, offset=party)
            for i in range(box):
                h.write8("wBoxSpecies", SPECIES["RATTATA"], offset=i)
                for j in range(BOX):
                    h.write8("wBoxMon1", 0x40 + i, offset=i * BOX + j)
            h.write8("wBoxSpecies", 0xFF, offset=box)
            h.write_sram_bytes("sProcCemeteryBossMove", [MOVES["CONFUSE_RAY"]], bank=0)
            self.before = everything(h)

        def yes(_context) -> None:
            h.write8("hCurrentMenuItem", 0)
            return_from_call(h)

        def boss_level(_context) -> None:
            h.write8("wCurEnemyLevel", level)
            return_from_call(h)

        def skip(_context) -> None:
            return_from_call(h)

        return run_entry(h, entry, setup=setup, capture=everything, hooks={
            "PrintText": skip, "AskName": skip, "HideObject": skip, "PCemRestoreBossSpecies": skip,
            "YesNoChoice": yes, "PCGetBossLevel": boss_level})

    @staticmethod
    def moves_of(mon: list[int]) -> tuple[list[int], list[int]]:
        return list(mon[MON_MOVES:MON_MOVES + 4]), list(mon[MON_PP:MON_PP + 4])

    # ---------------------------------------------------------------- battle
    def test_a_boss_without_an_attack_gets_its_last_one(self) -> None:
        for species, form, level, known, attack in REPAIRED:
            for area in ("cave", "forest", "facility"):
                with self.subTest(species, form=form, area=area):
                    moves, pp, _ = self.battle(species, form, level, area=area)
                    self.assertEqual((moves, pp), with_pp([attack] + known[1:]))

    def test_the_cemetery_ghost_move_takes_slot_4(self) -> None:
        for species, form, level, known, attack in REPAIRED:
            with self.subTest(species, form=form):
                moves, pp, _ = self.battle(species, form, level, area="cemetery")
                self.assertEqual((moves, pp), with_pp([attack, *known[1:3], "CONFUSE_RAY"]))

    def test_an_ordinary_wild_mon_is_left_alone(self) -> None:
        for species, form, level, known, _ in REPAIRED:
            with self.subTest(species, form=form):
                self.assertEqual(self.battle(species, form, level, area=None)[:2], with_pp(known))

    def test_a_boss_that_can_attack_or_never_learns_to_is_left_alone(self) -> None:
        for species, level, known in (
            ("CHANSEY", 30, ["DOUBLESLAP", "TAIL_WHIP", "SING", "GROWL"]),
            ("HOPPIP", 30, ["RECOVER", "SLEEP_POWDER", "LEECH_SEED", "MEGA_DRAIN"]),
            ("DITTO", 40, ["TRANSFORM"]),
        ):
            with self.subTest(species):
                self.assertEqual(self.battle(species, 0, level)[:2], with_pp(known))

    def test_the_repair_draws_no_random_number(self) -> None:
        for species, form, level, *_ in REPAIRED:
            with self.subTest(species, form=form):
                self.assertEqual(self.battle(species, form, level)[2],
                                 self.battle(species, form, level, area=None)[2])

    # ------------------------------------------------------------------ gift
    def test_the_boss_that_joins_has_the_moves_it_fought_with(self) -> None:
        cases = [(area, mon) for area in ("cave", "cemetery") for mon in REPAIRED]
        cases += [(area, REPAIRED[2]) for area in ("forest", "facility")]
        cases += [("cave", ("DITTO", 0, 40)), ("cemetery", ("DITTO", 0, 40))]
        for area, (species, form, level, *_) in cases:
            fought = self.battle(species, form, level, area=area)[:2]
            for party in (1, PARTY_LENGTH):
                with self.subTest(species, form=form, area=area, party=party):
                    got = self.gift(f"{OFFERS[area]}.code", species, form, level, party=party)
                    if party == 1:
                        self.assertEqual((got["party_count"], got["box_count"]), (2, 2))
                        mon = got["party"][PARTY:2 * PARTY]
                        others, was = got["party"][:PARTY], self.before["party"][:PARTY]
                        self.assertEqual(mon[33], level)
                    else:
                        self.assertEqual((got["party_count"], got["box_count"]), (PARTY_LENGTH, 3))
                        mon = got["box"][:BOX]
                        others, was = got["box"][BOX:3 * BOX], self.before["box"][:2 * BOX]
                        self.assertEqual(mon[3], level)
                    self.assertEqual((mon[0], mon[7] >> 5 & 3), (SPECIES[species], form))
                    self.assertEqual(self.moves_of(mon), fought)
                    self.assertEqual(others, was, "another mon changed")

    def test_with_no_room_nothing_is_written(self) -> None:
        for entry in [f"{label}.code" for label in OFFERS.values()] + ["GiveBossPokemon"]:
            with self.subTest(entry):
                got = self.gift(entry, "CHANSEY", 0, 44, party=PARTY_LENGTH, box=MONS_PER_BOX)
                self.assertEqual({key: got[key] for key in self.before}, self.before)
                if entry == "GiveBossPokemon":
                    self.assertFalse(got["flags"] & CARRY)

    def test_carry_reports_a_gift(self) -> None:
        for party in (1, PARTY_LENGTH):
            with self.subTest(party=party):
                got = self.gift("GiveBossPokemon", "CHANSEY", 0, 44, party=party)
                self.assertTrue(got["flags"] & CARRY)


if __name__ == "__main__":
    unittest.main()
