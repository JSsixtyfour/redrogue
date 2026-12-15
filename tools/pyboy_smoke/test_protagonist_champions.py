"""Red and Green as Champion: who may be drawn, and the whole Champion room with each of the five.

The room tests walk the live scripts from the door to the Hall of Fame. Only the enemy team is
weakened. The draw tests write the rule out here instead of reading it back from the ROM.
"""
import io
import re

from harness import RedRogueHarness
from source_constants import (parse_map_constants, parse_rgbds_constants,
                              parse_trainer_class_indexes)
from test_miniboss_delivery import box_shows, rom_lines, tiles
from test_smoke import REPO_ROOT, HarnessTestCase

MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
SPRITES = parse_rgbds_constants(REPO_ROOT / "constants/sprite_constants.asm")
EVENTS = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
MOVES = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
GROUPS = parse_rgbds_constants(REPO_ROOT / "constants/rogue_species_groups.asm")
CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
BY_ID = {number: name for name, number in CLASSES.items()}

LOOKS_RED, LOOKS_GREEN, LOOKS_OTHER = 0x00, 0x19, 0x01
KANTO, JOHTO, WARP = (1 << GROUPS[f"BIT_GROUP_{g}"] for g in ("KANTO", "JOHTO", "WARP"))
ELITE4 = ("LORELEI", "BRUNO", "AGATHA", "LANCE")


class ChampionDrawTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        self.harness.boot_fight2(seed=1)
        self.baseline = io.BytesIO()
        self.harness.save_state(self.baseline)
        self.pick = None
        self.pool = None
        self.harness.register_hook("Rangerandom", self._rangerandom)
        self.harness.register_hook("RollChampion.randomChampion", self._armed)
        self.armed = False

    def _armed(self, _):
        self.armed = True

    def _rangerandom(self, _):
        if not self.armed:
            return
        self.armed = False
        r, memory = self.harness.pyboy.register_file, self.harness.pyboy.memory
        self.pool = r.C
        r.A = self.pick % r.C
        address = memory[r.SP] | memory[r.SP + 1] << 8
        r.SP += 2
        r.PC = address

    def roll(self, pick, *, looks, ai, groups=KANTO, beaten=(), lance_in_e4=True, minibosses=0, tag=0):
        h = self.harness
        self.baseline.seek(0)
        h.load_state(self.baseline)
        h.write8("wStatusFlags6", 0)
        h.write8("wEndlessDebugOverride", 0)
        h.write8("wPlayerAppearance", looks)
        h.write8("wMiniBossCount", minibosses)
        for bit, event in ((JOHTO, "EVENT_JOHTO_ACTIVATED"), (WARP, "EVENT_KANTO_TIMEWARP_ACTIVATED")):
            if groups & bit:
                h.set_event(EVENTS[event])
        for event in beaten:
            h.set_event(EVENTS[event])
        if ai:
            h.set_event(EVENTS["EVENT_AI_DEFEATED"])
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [groups | tag], bank=1)
        for i, name in enumerate(ELITE4 if lance_in_e4 else ("LORELEI", "BRUNO", "AGATHA", "WILL")):
            h.write8("wRunElite4", CLASSES[name], offset=i)
        self.pick, self.pool, self.armed = pick, None, False
        h.call_routine("RollChampion")
        return BY_ID[h.read8("wRunChampion")]

    def candidates(self, **kwargs):
        """Every Champion the draw can give, each from exactly one roll."""
        first = self.roll(0, **kwargs)
        got = [first] + [self.roll(i, **kwargs) for i in range(1, self.pool or 1)]
        self.assertEqual(len(set(got)), len(got), (kwargs, got))
        return got

    BOTH_WON = ("EVENT_LANCE_CHAMPION_DEFEATED", "EVENT_OAK_CHAMPION_DEFEATED")

    def test_who_can_be_drawn(self):
        for looks in (LOOKS_RED, LOOKS_GREEN, LOOKS_OTHER):
            for ai in (False, True):
                for groups in (KANTO, KANTO | JOHTO, KANTO | WARP, KANTO | JOHTO | WARP):
                    for lance_in_e4 in (False, True):
                        want = ["RIVAL3"]
                        if groups & JOHTO and not lance_in_e4:
                            want.append("LANCE")
                        if groups & WARP:
                            want.append("PROF_OAK")
                        if ai and looks != LOOKS_RED:
                            want.append("RED_CHAMPION")
                        if ai and looks != LOOKS_GREEN:
                            want.append("GREEN_CHAMPION")
                        case = dict(looks=looks, ai=ai, groups=groups, lance_in_e4=lance_in_e4,
                                    beaten=self.BOTH_WON)
                        self.assertEqual(self.candidates(**case), want, case)

    def test_a_pending_first_win_comes_first(self):
        case = dict(looks=LOOKS_OTHER, ai=True, lance_in_e4=False)
        self.assertEqual(self.candidates(groups=KANTO | JOHTO, **case), ["LANCE"])
        self.assertEqual(self.candidates(groups=KANTO | JOHTO | WARP, **case), ["PROF_OAK"])

    def test_the_everything_cheat_opens_the_whole_draw(self):
        got = self.candidates(looks=LOOKS_OTHER, ai=False, groups=KANTO | JOHTO | WARP, lance_in_e4=False,
                              tag=GROUPS["EVERYTHING_OVERRIDE_TAG"])
        self.assertEqual(got, ["RIVAL3", "LANCE", "PROF_OAK", "RED_CHAMPION", "GREEN_CHAMPION"])

    def test_a_mini_boss_win_does_not_exclude_the_rematch(self):
        got = self.candidates(looks=LOOKS_OTHER, ai=True, minibosses=0xFE)
        self.assertEqual(got, ["RIVAL3", "RED_CHAMPION", "GREEN_CHAMPION"])


class ChampionRoomTest(HarnessTestCase):
    """RIVAL3, LANCE and PROF_OAK run too: the branches the two joined were theirs."""

    PICTURE = {"RIVAL3": "SPRITE_BLUE", "LANCE": "SPRITE_LANCE", "PROF_OAK": "SPRITE_OAK",
               "RED_CHAMPION": "SPRITE_RED", "GREEN_CHAMPION": "SPRITE_GREEN"}
    SLOT = {"RIVAL3": 1, "LANCE": 3, "PROF_OAK": 4, "RED_CHAMPION": 1, "GREEN_CHAMPION": 1}
    WON = {"RIVAL3": "RIVAL", "LANCE": "LANCE", "PROF_OAK": "OAK"}

    def setUp(self):
        super().setUp()
        self.boot()

    def boot(self):
        h = self.harness
        h.boot_to_lobby(battle_count=70)
        self.lobby = io.BytesIO()
        h.save_state(self.lobby)
        self.rom = h.rom_path.read_bytes()
        self.shown = []
        h.register_hook("DisplayTextID", lambda _: self.shown.append(h.read8("hTextID")))

    def enter(self, champion):
        h = self.harness
        self.lobby.seek(0)
        h.load_state(self.lobby)
        self.shown.clear()
        h.write8("wRunChampion", CLASSES[champion])
        for i, name in enumerate(("LORELEI", "BRUNO", "AGATHA", "WILL")):
            h.write8("wRunElite4", CLASSES[name], offset=i)
        h.write8("wPlayerAppearance", LOOKS_OTHER)
        h.write8("wMiniBossCount", 0)
        h.write8("wChampionsRoomCurScript", 1)  # PLAYER_ENTERS, armed by the fourth member's room
        # An earlier run left the wrong Champions hidden.
        toggles = parse_rgbds_constants(REPO_ROOT / "constants/toggle_constants.asm")
        for name in ("RIVAL", "LANCE", "OAK_CHAMPION"):
            index = toggles[f"TOGGLE_CHAMPIONS_ROOM_{name}"]
            flags = h.read8("wToggleableObjectFlags", index // 8)
            h.write8("wToggleableObjectFlags", flags | 1 << index % 8, index // 8)
        # enter_stage_door1 settles for 180 frames; the entrance walk runs meanwhile
        h.enter_stage_door1(MAPS["CHAMPIONS_ROOM"], description="Champion room")

    def advance(self, seen, description, limit=6000, step=None):
        h = self.harness
        for i in range(limit):
            if seen():
                return
            if i % 24 == 0:
                h.tap("a", 4)
            h.tick(1)
            if step:
                step()
        self.fail((description, h.diagnostic_state()))

    def visible(self):
        """Pictures of the objects drawn, Oak-who-arrives aside."""
        h = self.harness
        return {slot: h.read8("wSpriteStateData1", slot * 16) for slot in (1, 3, 4)
                if h.read8("wSpriteStateData1", slot * 16 + 2) != 0xFF}

    def standing_sheet(self, slot):
        h = self.harness
        base = h.read8("wSpriteStateData2", slot * 16 + 0x0E)
        at = 0x8000 + (base - 1) * 0xC0
        return bytes(h.pyboy.memory[0, at:at + 0xC0])

    def rom_sheet(self, picture):
        bank, table = self.harness.symbols.get("SpriteSheetPointerTable")
        at = bank * 0x4000 + table - 0x4000 + (picture - 1) * 4
        address, size, bank = self.rom[at] | self.rom[at + 1] << 8, self.rom[at + 2], self.rom[at + 3] & 0x7F
        return self.rom[bank * 0x4000 + address - 0x4000:][:size]

    def weaken(self):
        h = self.harness
        if h.read8("hIsInBattle") == 2 and h.read8("wEnemyMonSpecies") and h.read8("wBattleMonMoves"):
            if h.read8("wEnemyMonHP") | h.read8("wEnemyMonHP", 1):
                h.write8("wEnemyPartyCount", 1)
                h.write8("wEnemyMonHP", 0)
                h.write8("wEnemyMonHP", 1, 1)
            for i in (0, 1):
                h.write8("wEnemyMonType", 0, i)  # NORMAL: a Ghost would be immune to Swift
            h.write8("wBattleMonMoves", MOVES["SWIFT"])
            h.write8("wBattleMonPP", 20)

    def play(self, champion):
        """Door to Hall of Fame. Returns the text ids shown, in order."""
        h = self.harness
        self.enter(champion)
        slot, picture = self.SLOT[champion], SPRITES[self.PICTURE[champion]]
        self.assertEqual(self.visible(), {slot: picture}, champion)
        self.assertEqual(self.standing_sheet(slot), self.rom_sheet(picture), champion)
        name = {"RED_CHAMPION": "RED", "GREEN_CHAMPION": "GREEN"}.get(champion)
        if name:
            intro, defeat, after = (rom_lines(h, f"_{name.capitalize()}Champion{part}Text")
                                    for part in ("Intro", "Defeated", "AfterBattle"))
            self.advance(lambda: box_shows(h, intro), "intro", 900)
        self.advance(lambda: h.read8("hIsInBattle") == 2 and h.read8("wEnemyPartyCount") == 6, "battle")
        self.assertEqual(h.read8("wTrainerClass"), CLASSES[champion])
        if name:
            self.advance(lambda: box_shows(h, defeat, f"{name}: "), "defeat line", step=self.weaken)
        self.advance(lambda: h.read8("hIsInBattle") == 0 and self.shown.count(self.shown[0]) > 1
                     or h.read8("wChampionsRoomCurScript") > 3, "victory", step=self.weaken)
        if name:
            self.advance(lambda: box_shows(h, after), "after-battle line", 900)
            self.assertEqual(self.visible(), {slot: picture}, champion)
        self.advance(lambda: h.read8("hCurMap") == MAPS["HALL_OF_FAME"], "Hall of Fame", 9000)
        return [i for i in self.shown]

    def check(self, champion):
        h = self.harness
        shown = self.play(champion)
        for name, event in self.WON.items():
            self.assertEqual(h.event_is_set(EVENTS[f"EVENT_{event}_CHAMPION_DEFEATED"]), name == champion,
                             (champion, name))
        return shown

    # ids in ChampionsRoom_TextPointers order
    RIVAL, OAK, LANCE, OAK_CHAMPION, CONGRATULATES, ABOUT_RIVAL, ABOUT_PLAYER, OAK_WON, COME = range(1, 10)

    def test_red_and_green_from_door_to_hall_of_fame(self):
        for champion in ("RED_CHAMPION", "GREEN_CHAMPION"):
            self.assertEqual(self.check(champion), [self.RIVAL, self.RIVAL, self.OAK, self.CONGRATULATES,
                                                    self.ABOUT_PLAYER, self.COME], champion)

    def test_the_other_three_are_unchanged(self):
        self.assertEqual(self.check("RIVAL3"), [self.RIVAL, self.RIVAL, self.OAK, self.CONGRATULATES,
                                                self.ABOUT_RIVAL, self.COME])
        self.assertEqual(self.check("LANCE"), [self.LANCE, self.LANCE, self.OAK, self.CONGRATULATES,
                                               self.ABOUT_PLAYER, self.COME])
        self.assertEqual(self.check("PROF_OAK"), [self.OAK_CHAMPION, self.OAK_WON])

    def test_a_loss_ends_the_run_and_records_nothing(self):
        h = self.harness

        def give_up():
            if h.read8("hIsInBattle") == 2 and h.read8("wBattleMonMoves"):
                for mon in range(h.read8("wPartyCount")):
                    for i in (0, 1):
                        h.write8("wPartyMon1HP", 0, mon * 44 + i)
                if h.read8("wBattleMonHP") | h.read8("wBattleMonHP", 1):
                    h.write8("wBattleMonHP", 0)
                    h.write8("wBattleMonHP", 1, 1)
                h.write8("wBattleMonMoves", MOVES["SPLASH"])
                h.write8("wBattleMonPP", 20)
        for champion in ("RED_CHAMPION", "GREEN_CHAMPION"):
            self.enter(champion)
            self.advance(lambda: h.read8("hIsInBattle") == 2 and h.read8("wEnemyPartyCount") == 6, "battle")
            self.advance(lambda: h.read8("hCurMap") not in (MAPS["CHAMPIONS_ROOM"],), "blackout", 12000, give_up)
            self.assertNotEqual(h.read8("hCurMap"), MAPS["HALL_OF_FAME"])
            self.assertEqual(h.read8("wChampionsRoomCurScript"), 0)
            self.assertFalse(h.event_is_set(EVENTS["EVENT_BEAT_CHAMPION_RIVAL"]))
            for event in self.WON.values():
                self.assertFalse(h.event_is_set(EVENTS[f"EVENT_{event}_CHAMPION_DEFEATED"]))


class ChampionTextTest(HarnessTestCase):
    def test_red_is_silent(self):
        for part in ("Intro", "Defeated", "Victory", "AfterBattle"):
            self.assertEqual(rom_lines(self.harness, f"_RedChampion{part}Text"), [tiles("..."), []])


class ChampionTextSourceTest(HarnessTestCase):
    def setUp(self):
        pass

    def tearDown(self):
        pass

    def test_the_players_epilogue_names_no_champion(self):
        """Red and Green borrow the text written for a Lance run."""
        text = (REPO_ROOT / "text/ChampionsRoom.asm").read_text(encoding="utf-8")
        body = re.search(r"_ChampionsRoomOakDisappointedWithLanceText::(.*?)\n\tdone", text, re.S).group(1)
        self.assertNotIn("LANCE", body)
        self.assertNotIn("<RIVAL>", body)
