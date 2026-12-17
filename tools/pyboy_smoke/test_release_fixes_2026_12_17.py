"""Regression tests for the 2026-12-17 release audit fixes.

Each one failed on the ROM before the fix: fusion move slots, the fused TM/HM
list, the AI's Leech Seed check, the Champion's animation setting and the DVs
saved when an enemy transforms, and what KO Defiance and Full Restore clear. The
color fades are in test_cgb_fade_steps.py.
"""
from pathlib import Path
import unittest

import test_dex_forms
from harness import RedRogueHarness
from source_constants import parse_rgbds_constants
from test_move_tutor_prices import return_from_call, run_entry

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).parent / "artifacts"
SPECIES = parse_rgbds_constants(ROOT / "constants" / "pokemon_constants.asm")
NUM_TM_HM = 55
FLAG_Z, FLAG_C = 0x80, 0x10


class LobbyCase(unittest.TestCase):
    run_routine = test_dex_forms.DexFormsTest.run_routine

    @classmethod
    def setUpClass(cls) -> None:
        cls.h = RedRogueHarness(ROOT, ARTIFACTS)
        cls.h.boot_to_lobby()

    @classmethod
    def tearDownClass(cls) -> None:
        cls.h.close()


class FusionMovesTest(LobbyCase):
    def fuse(self, primary, secondary):
        """Moves and PP after fusing. PP is 10 + slot for the primary, 20 + slot for the other."""
        h = self.h

        def setup(h):
            h.write8("wRentalOwner", 0)
            h.write8("hSpriteDataOffset", 0)
            h.write8("hSpriteHeight", 1)
            for mon, moves in ((1, primary), (2, secondary)):
                for i, move in enumerate(moves):
                    h.write8(f"wPartyMon{mon}Moves", move, i)
                    h.write8(f"wPartyMon{mon}PP", 10 * mon + i if move else 0, i)

        result = run_entry(
            h, "CreateFusion.checkRental", setup=setup,
            hooks={k: lambda _: return_from_call(h) for k in ("PrintText", "ReloadMapData")},
            capture=lambda h: {"moves": h.read_bytes("wPartyMon1Moves", 4),
                               "pp": h.read_bytes("wPartyMon1PP", 4)})
        return list(result["moves"]), list(result["pp"])

    def test_moves_have_no_gap_and_no_repeat(self):
        cases = [
            # primary, secondary, moves, PP
            ([33, 45, 52, 55], [10, 14, 0, 0], [33, 45, 10, 14], [10, 11, 20, 21]),  # plain
            ([33, 45, 52, 55], [10, 0, 0, 0], [33, 45, 10, 55], [10, 11, 20, 13]),   # keeps its 4th
            ([33, 45, 52, 55], [33, 10, 0, 0], [33, 45, 52, 10], [10, 11, 12, 21]),  # keeps its 3rd
            ([33, 45, 0, 0], [33, 52, 0, 0], [33, 45, 52, 0], [10, 11, 21, 0]),      # had a gap
            ([33, 45, 52, 55], [55, 45, 0, 0], [33, 45, 55, 52], [10, 11, 20, 12]),  # had 55 twice
            ([33, 45, 52, 55], [10, 52, 0, 0], [33, 45, 10, 52], [10, 11, 20, 21]),
            ([144, 0, 0, 0], [33, 45, 0, 0], [144, 33, 45, 0], [10, 20, 21, 0]),     # had a gap
            ([33, 0, 0, 0], [33, 0, 0, 0], [33, 0, 0, 0], [10, 0, 0, 0]),
        ]
        for primary, secondary, moves, pp in cases:
            with self.subTest(primary=primary, secondary=secondary):
                self.assertEqual(self.fuse(primary, secondary), (moves, pp))


class FormStatsTest(LobbyCase):
    """A form keeps its own base stats through fusion and the stat gifts."""
    MAGIKARP = SPECIES["MAGIKARP"]
    FORMS = (("VAPOREON", 1), ("MEOWTH", 1))

    def mon(self, species, form=0, fused=0):
        h = self.h
        struct = [0] * 44
        struct[0], struct[7], struct[0x21] = species, form << 5 | fused << 1, 50
        struct[2] = 50  # current HP
        for i, byte in enumerate(struct):
            h.write8("wPartyMon1", byte, i)
        for i in range(4):
            h.write8("wBridgeSelectedEffects", 0, i)
        h.write8("hWhichPokemon", 0)
        # Another Pokemon's data is loaded when the stats are recalculated.
        h.write8("wCurSpecies", SPECIES["BULBASAUR"])
        h.write8("wFormContextSpecies", SPECIES["BULBASAUR"])
        h.write8("wFormContextForm", 0)
        self.run_routine("GetMonHeader")

    def stats(self):
        data = self.h.read_bytes("wPartyMon1Stats", 10)
        return [data[i] << 8 | data[i + 1] for i in range(0, 10, 2)]

    def recalculated(self, *mon):
        self.mon(*mon)
        at = self.h.address("wPartyMon1")
        self.run_routine("BridgeRecalcStatsFar", D=at >> 8, E=at & 0xFF)
        return self.stats()

    def test_stat_gifts_keep_the_form(self):
        for name, form in self.FORMS:
            with self.subTest(name):
                right = self.recalculated(SPECIES[name], form)
                self.assertNotEqual(right, self.recalculated(SPECIES[name], 0), "the form has its own stats")
                self.mon(SPECIES[name], form)
                # No effect is on record, so this recalculation changes nothing of its own.
                self.run_routine("BridgeRecalculateGrantedRayMon", A=2)
                self.assertEqual(self.stats(), right)

    def test_fusion_keeps_the_first_ones_form(self):
        h = self.h
        other = self.recalculated(self.MAGIKARP)
        for name, form in self.FORMS:
            for first_form in (form, 0):
                with self.subTest(name=name, form=first_form):
                    h.write8("wFusionSecondarySpecies", 0)
                    want = [max(pair) for pair in zip(self.recalculated(SPECIES[name], first_form), other)]

                    def setup(h):
                        self.mon(SPECIES[name], first_form)
                        for i in range(44):
                            h.write8("wPartyMon2", {0: self.MAGIKARP, 0x21: 50}.get(i, 0), i)
                        h.write8("wPartyCount", 2)
                        h.write8("wRentalOwner", 0)
                        h.write8("hSpriteDataOffset", 0)
                        h.write8("hSpriteHeight", 1)

                    fused = run_entry(
                        h, "CreateFusion.checkRental", setup=setup,
                        hooks={k: lambda _: return_from_call(h) for k in ("PrintText", "ReloadMapData")},
                        capture=lambda h: {"stats": self.stats()})
                    self.assertEqual(fused["stats"], want, "just fused")
                    h.write8("wFusionSecondarySpecies", self.MAGIKARP)
                    h.write8("wFusionSecondaryForm", 0)
                    self.assertEqual(self.recalculated(SPECIES[name], first_form, 1), want, "recalculated later")
        h.write8("wFusionSecondarySpecies", 0)


class FusedTMListTest(LobbyCase):
    def learnset(self, species: int, form: int) -> list[bool]:
        h = self.h
        h.write8("wCurSpecies", species)
        h.write8("wFormContextSpecies", species)
        h.write8("wFormContextForm", form)
        self.run_routine("GetMonHeader")
        bits = h.read_bytes("wMonHLearnset", 7)
        return [bool(bits[i >> 3] >> (i & 7) & 1) for i in range(NUM_TM_HM)]

    def test_fused_list_is_every_tm_either_pokemon_learns(self):
        h = self.h
        bulbasaur, charmander, vaporeon = (SPECIES[n] for n in ("BULBASAUR", "CHARMANDER", "VAPOREON"))
        form = next(f for f in (1, 2, 3) if self.learnset(vaporeon, f) != self.learnset(vaporeon, 0))
        for a, form_a, b, form_b in ((bulbasaur, 0, charmander, 0), (charmander, 0, bulbasaur, 0),
                                     (bulbasaur, 0, vaporeon, form), (vaporeon, form, bulbasaur, 0)):
            with self.subTest(primary=(a, form_a), secondary=(b, form_b)):
                expected_b = self.learnset(b, form_b)
                expected_a = self.learnset(a, form_a)  # last: leaves the primary's header loaded
                self.assertNotEqual(expected_a, expected_b)
                h.write8("wLoadedMon", a)
                h.write8("wLoadedMonCatchRate", 2 | form_a << 5)
                h.write8("wFusionSecondarySpecies", b)
                h.write8("wFusionSecondaryForm", form_b)
                listed = [not self.run_routine("LearndexTMHMBitSet", A=i)["F"] & FLAG_Z
                          for i in range(NUM_TM_HM)]
                self.assertEqual(listed, [x or y for x, y in zip(expected_a, expected_b)])
                self.assertEqual(h.read8("wMonHIndex"), a, "the primary's header was not restored")


class AILeechSeedTest(LobbyCase):
    def test_chip_damage_sees_leech_seed(self):
        h = self.h
        for status, status1, status2, chip in ((0, 0, 0, False), (0, 0, 0x80, True), (0, 0x80, 0, False),
                                               (8, 0, 0, True), (16, 0, 0, True)):
            with self.subTest(status=status, status1=status1, status2=status2):
                h.write8("wBattleMonStatus", status)
                h.write8("wPlayerBattleStatus1", status1)
                h.write8("wPlayerBattleStatus2", status2)
                self.assertEqual(bool(self.run_routine("AIPlayerHasChipDamage")["F"] & FLAG_C), chip)


class ChampionAnimationsTest(LobbyCase):
    def test_champion_fight_keeps_the_animation_setting(self):
        h = self.h
        for options in (0x80, 0x00):
            with self.subTest(options=options):
                reached = []

                def setup(h):
                    h.write8("wOptions", options)
                    h.write8("hSimulatedJoypadStatesIndex", 0)
                    h.write8("wRunChampion", 0)  # none of the special cases: the rival's own path

                def rival(_):
                    reached.append(h.read8("wOptions"))
                    return_from_call(h)

                run_entry(h, "ChampionsRoomRivalReadyToBattleScript", setup=setup,
                          hooks={"Delay3": lambda _: return_from_call(h),
                                 "ChampionsRoomRivalReadyToBattleScript.rival3": rival})
                self.assertEqual(reached, [options])


class TransformDVsTest(LobbyCase):
    def test_wild_transform_saves_the_enemys_own_dvs(self):
        # LoadEnemyMonData reads them back when the transformed Pokemon is caught.
        h = self.h
        for entry in ('TransformEffect_', 'SuperTransformEffect_'):
            with self.subTest(entry=entry):
                saved = []

                def setup(h):
                    for label, value in dict(wEnemyMonSpecies=SPECIES["DITTO"], wEnemyMonSpecies2=SPECIES["DITTO"],
                                             wBattleMonSpecies=SPECIES["BULBASAUR"], hWhoseTurn=1, hIsInBattle=1,
                                             wPlayerBattleStatus1=0, wPlayerBattleStatus2=0, wPlayerBattleStatus3=0,
                                             wEnemyBattleStatus2=0, wEnemyBattleStatus3=0).items():
                        h.write8(label, value)
                    for i in range(2):
                        h.write8("wEnemyMonDVs", 0xAB + i, i)
                        h.write8("wBattleMonDVs", 0xCD, i)
                        h.write8("wTransformedEnemyMonOriginalDVs", 0, i)

                def dvs_saved(_):
                    saved.append(h.read_bytes("wTransformedEnemyMonOriginalDVs", 2))
                    h.pyboy.register_file.SP += 2  # the target pointer pushed for the copies
                    return_from_call(h)

                run_entry(h, entry, setup=setup,
                          hooks={"Bankswitch": lambda _: return_from_call(h),  # animations only, up to here
                                 f"{entry}.next": dvs_saved})
                self.assertEqual([list(dvs) for dvs in saved], [[0xAB, 0xAC]])


class BossGiftTest(LobbyCase):
    def test_gift_takes_nothing_from_a_transformed_enemy(self):
        # A beaten wild-area boss joins through GivePokemon: a fresh mon, to the party or the box.
        h = self.h
        for count in (1, 6):
            with self.subTest(party=count):
                def setup(h):
                    for label, value in dict(wPartyCount=count, wBoxCount=0, hIsInBattle=0, wSpawnDVSlot=0,
                                             wSpawnForm=0, wSpawnShiny=0, wEnemyBattleStatus3=8, wCurEnemyLevel=20,
                                             wMonDataLocation=0, wEnemyMonSpecies=SPECIES["BULBASAUR"],
                                             wCurPartySpecies=SPECIES["KANGASKHAN"]).items():
                        h.write8(label, value)
                    for i in range(2):
                        h.write8("wEnemyMonDVs", 0x11, i)
                        h.write8("wTransformedEnemyMonOriginalDVs", 0x11, i)
                    for i in range(4):
                        h.write8("wEnemyMonMoves", 1, i)

                mon = "wPartyMon2" if count == 1 else "wBoxMon1"
                result = run_entry(
                    h, "_GivePokemon", setup=setup,
                    hooks={k: lambda _: return_from_call(h) for k in ("PrintText", "AskName")},
                    capture=lambda h: dict(species=h.read8(mon), dvs=h.read_bytes(mon + "DVs", 2),
                                           moves=h.read_bytes(mon + "Moves", 4)))
                self.assertEqual(result["species"], SPECIES["KANGASKHAN"])
                self.assertNotEqual(list(result["dvs"]), [0x11, 0x11])
                self.assertNotEqual(list(result["moves"]), [1, 1, 1, 1])


class CureTest(LobbyCase):
    STATS = ("Attack", "Defense", "Speed", "Special")

    def write16(self, label, value):
        self.h.write8(label, value >> 8)
        self.h.write8(label, value & 0xFF, 1)

    def read16(self, label):
        return self.h.read8(label) << 8 | self.h.read8(label, 1)

    def prepare(self, **bytes_in):
        """A mon with 100 in every stat and 160 max HP, before any penalty or stage."""
        h = self.h
        state = dict(wPlayerMonNumber=0, hWhoseTurn=0, wPlayerBattleStatus1=0, wPlayerBattleStatus2=0,
                     wPlayerBattleStatus3=0, wPlayerToxicCounter=0, wPlayerDisabledMove=0,
                     wPlayerDisabledMoveNumber=0, wBattleMonStatus=0, wPartyMon1Status=0, wLinkState=0,
                     wEarnedStatBoosts=0)
        for label, value in (state | bytes_in).items():
            h.write8(label, value)
        for i in range(6):
            h.write8("wPlayerMonStatMods", 7, i)
        for label in ("wBattleMonMaxHP", "wPartyMon1MaxHP", "wPartyMon1HP"):
            self.write16(label, 160)
        self.write16("wBattleMonHP", 0)
        for stat in self.STATS:
            self.write16("wBattleMon" + stat, 100)
            self.write16("wPlayerMonUnmodified" + stat, 100)

    def test_ko_defiance_drops_what_hurts_and_keeps_what_helps(self):
        h = self.h
        burn, paralysis = 1 << 4, 1 << 6
        # status, {stat: (battle value, stage)} going in, {stat: (battle value, stage)} coming out
        cases = [
            ("burned", burn, {"Attack": (50, 7)}, {}),
            ("paralyzed", paralysis, {"Speed": (25, 7)}, {}),
            ("Swords Dance", 0, {"Attack": (200, 9)}, {"Attack": (200, 9)}),
            ("Swords Dance, burned", burn, {"Attack": (100, 9)}, {"Attack": (200, 9)}),
            ("Agility, paralyzed", paralysis, {"Speed": (50, 9)}, {"Speed": (200, 9)}),
            ("Screech", 0, {"Defense": (50, 5)}, {}),
            ("mixed", 0, {"Special": (200, 9), "Speed": (66, 6)}, {"Special": (200, 9)}),
        ]
        for name, status, before, after in cases:
            with self.subTest(name):
                self.prepare(wBattleMonStatus=status)
                for stat, (value, stage) in before.items():
                    self.write16("wBattleMon" + stat, value)
                    h.write8("wPlayerMonStatMods", stage, self.STATS.index(stat))
                self.run_routine("KODefianceRevive")
                self.assertEqual(h.read8("wBattleMonStatus"), 0)
                self.assertEqual(self.read16("wBattleMonHP"), 96)
                self.assertEqual({s: (self.read16("wBattleMon" + s), h.read8("wPlayerMonStatMods", i))
                                  for i, s in enumerate(self.STATS)},
                                 {s: after.get(s, (100, 7)) for s in self.STATS})

    def test_ko_defiance_ends_toxic_seed_confusion_and_disable_only(self):
        h = self.h
        # Everything in bytes 2 and 3 that helps: X Accuracy, Mist, Focus Energy, Substitute, screens, Transform.
        good2, good3 = 0b00010111, 0b00001110
        self.prepare(wBattleMonStatus=8, wPlayerBattleStatus1=0x80, wPlayerBattleStatus2=0x80 | good2,
                     wPlayerBattleStatus3=1 | good3, wPlayerToxicCounter=5, wPlayerDisabledMove=0x23,
                     wPlayerDisabledMoveNumber=33)
        h.write8("wPlayerMonStatMods", 5, 4)  # accuracy lowered
        h.write8("wPlayerMonStatMods", 9, 5)  # evasion raised
        self.run_routine("KODefianceRevive")
        self.assertEqual([h.read8(label) for label in (
            "wPlayerBattleStatus1", "wPlayerBattleStatus2", "wPlayerBattleStatus3", "wPlayerToxicCounter",
            "wPlayerDisabledMove", "wPlayerDisabledMoveNumber")], [0, good2, good3, 0, 0, 0])
        self.assertEqual([h.read8("wPlayerMonStatMods", i) for i in (4, 5)], [7, 9])

    def test_medicine_on_the_active_mon_ends_toxic_and_the_burn_penalty(self):
        h = self.h
        full_restore, full_heal, burn, slot = 0x10, 0x34, 1 << 4, 0
        cases = [(item, status, flag) for item in (full_restore, full_heal) for status, flag in ((8, 1), (burn, 0))]
        for item, status, flag in cases:
            with self.subTest(item=item, status=status):
                def setup(h):
                    self.prepare(wBattleMonStatus=status, wPartyMon1Status=status, wCurItem=item,
                                 wPlayerBattleStatus3=flag | 4)
                    if status == burn:
                        self.write16("wBattleMonAttack", 50)
                    cpu = h.pyboy.register_file
                    if item == full_restore:  # its tail pops the party slot into d
                        cpu.SP -= 2
                        h.pyboy.memory[cpu.SP:cpu.SP + 2] = [0x99, slot]
                        cpu.HL = h.address("wPartyMon1MaxHP") + 1
                        cpu.D, cpu.E = divmod(h.address("wPartyMon1HP"), 256)
                    else:
                        cpu.HL, cpu.B, cpu.C, cpu.D = h.address("wPartyMon1Status"), 0, 0xFF, slot

                entry, stop = (("doneHealingPartyHP", "calculateHPBarCoords") if item == full_restore
                               else ("checkMonStatus", "doneHealing"))
                result = run_entry(
                    h, "ItemUseMedicine." + entry, setup=setup,
                    hooks={"ItemUseMedicine." + stop: lambda _: return_from_call(h)},
                    capture=lambda h: dict(status=h.read8("wBattleMonStatus"), party=h.read8("wPartyMon1Status"),
                                           status3=h.read8("wPlayerBattleStatus3"), attack=self.read16("wBattleMonAttack"),
                                           slot=h.pyboy.register_file.D))
                self.assertEqual({k: result[k] for k in ("status", "party", "status3", "attack", "slot")},
                                 dict(status=0, party=0, status3=4, attack=100, slot=slot))


if __name__ == "__main__":
    unittest.main()
