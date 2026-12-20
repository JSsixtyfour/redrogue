"""Circuits that follow one another: a Champion win, Endless, and the next Champion, in one game.

Real: the Champion's room, the battle, the Hall of Fame, the Endless prompt, the warp to the next
route, and every lobby selection. Accelerated, and only after the real transition was checked: the
walk from that first route to the lobby (the script warp the prompt itself uses), and the badges and
battle count that stand for the gyms between. The Champion is drawn by the ROM; only the number it
rolls is chosen.
"""
import save_reload
from source_constants import parse_rgbds_constants
from test_miniboss_delivery import GREEN, RED
from test_miniboss_doors import ACTIVE, BOSS_MAP, LEFT, OPTIONAL, TYPE_FIELD, SteeredLobby
from test_protagonist_champions import (BY_ID, CLASSES, EVENTS, JOHTO, KANTO, LOOKS_OTHER,
                                        MAPS, SPRITES, WARP, ChampionRoom)
from test_smoke import REPO_ROOT

POOL = ("RIVAL3", "LANCE", "PROF_OAK", "RED_CHAMPION", "GREEN_CHAMPION", "CYNTHIA_CHAMPION")
STORY = {"RIVAL3": "EVENT_RIVAL_CHAMPION_DEFEATED", "LANCE": "EVENT_LANCE_CHAMPION_DEFEATED",
         "PROF_OAK": "EVENT_OAK_CHAMPION_DEFEATED"}
ARRIVING_OAK = 2
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
GYMS = {MAPS[f"{town}_GYM"] for town in ("PEWTER", "CERULEAN", "VERMILION", "CELADON", "FUCHSIA", "SAFFRON",
                                         "CINNABAR", "VIRIDIAN", "VIOLET", "AZALEA", "GOLDENROD", "ECRUTEAK",
                                         "CIANWOOD", "OLIVINE", "MAHOGANY", "BLACKTHORN")}


class ConsecutiveCircuitsTest(ChampionRoom):
    def setUp(self):
        super().setUp()
        h = self.harness
        self.doors = SteeredLobby(self, h)
        self.target = None
        self.continued = h.hook_flag("EndlessContinue")
        h.register_hook("Rangerandom", self.steer_champion)
        h.set_event(EVENTS["EVENT_AI_DEFEATED"])
        h.write8("wEndlessDebugOverride", 0)
        h.write8("wPlayerAppearance", LOOKS_OTHER)
        h.write8("wEndlessDepth", 0)
        self.won = set()
        self.groups = KANTO
        self.open_groups(KANTO)

    def open_groups(self, groups):
        h = self.harness
        self.groups = groups
        for bit, event in ((JOHTO, "EVENT_JOHTO_ACTIVATED"), (WARP, "EVENT_KANTO_TIMEWARP_ACTIVATED")):
            if groups & bit:
                h.set_event(EVENTS[event])
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [groups], bank=1)

    def steer_champion(self, _):
        if self.target is None:
            return
        h = self.harness
        r, memory = h.pyboy.register_file, h.pyboy.memory
        address = memory[r.SP] | memory[r.SP + 1] << 8
        bank = h.symbols.bank("RollChampion")
        if h.read8("hLoadedROMBank") != bank or not (h.symbols.nearest(bank, address) or "").startswith("RollChampion"):
            return
        candidates = [name for i, name in enumerate(POOL) if r.B >> i & 1]
        self.assertEqual(r.C, len(candidates))
        self.assertIn(self.target, candidates)
        r.A = candidates.index(self.target)
        r.SP += 2
        r.PC = address

    def lobby_arrival(self):
        """The script warp EndlessOffer uses, from wherever the player can move."""
        h = self.harness
        self.assertTrue(save_reload.settle(h))
        h.write8("hWarpDestinationMap", MAPS["INDIGO_PLATEAU_LOBBY"])
        h.write8("wDestinationWarpID", 0)
        h.write8("wStatusFlags3", h.read8("wStatusFlags3") | 1 << RAM["BIT_WARP_FROM_CUR_SCRIPT"])
        done = self.doors.done
        h.wait_until(lambda: h.read8("hCurMap") == MAPS["INDIGO_PLATEAU_LOBBY"] and self.doors.done > done,
                     "the lobby", 1200)
        h.tick(180)

    def beat(self, champion):
        """Draw this Champion, beat him and stop in the Hall of Fame."""
        h = self.harness
        h.write8("wObtainedBadges", 0xFF)
        h.write8("wBattleCount", 72)
        h.set_event(EVENTS["EVENT_VICTORY_ROAD_CLEARED"])
        self.target = champion
        h.park_before_hijack(idle=True)
        h.call_routine("RollElite4AndChampion")
        self.target = None
        self.assertEqual(BY_ID[h.read8("wRunChampion")], champion)
        four = [BY_ID[h.read8("wRunElite4", i)] for i in range(4)]
        self.assertEqual(len(set(four)), 4)
        self.assertNotIn(champion, four)
        # Nothing hides or shows the room's objects by hand here: the last circuit left them.
        h.write8("wChampionsRoomCurScript", 1)  # armed by the fourth member's room
        self.shown.clear()
        h.enter_stage_door1(MAPS["CHAMPIONS_ROOM"], description="Champion room")
        self.assertFalse(self.arriving_oak(), (champion, "an Oak was waiting in the room"))
        arrived = []

        def watch(_):
            if h.read8("hCurMap") == MAPS["CHAMPIONS_ROOM"] and self.arriving_oak():
                arrived.append(1)
        h.register_hook("JoypadOverworld", watch)
        self.assertEqual(self.play_on(champion), self.SPEECHES[champion], champion)
        h.unregister_hook("JoypadOverworld", watch)
        self.assertEqual(bool(arrived), champion != "PROF_OAK", (champion, "the Oak who walks in"))
        if champion in STORY:
            self.won.add(champion)
        self.check_story(champion)

    def weaken(self):
        """Also outrun him: three circuits on, his level 150s knock out the party's lead first."""
        super().weaken()
        if self.harness.read8("hIsInBattle") == 2:
            self.harness.write8("wEnemyMonSpeed", 0)
            self.harness.write8("wEnemyMonSpeed", 1, 1)

    def arriving_oak(self):
        h = self.harness
        return h.read8("wSpriteStateData1", ARRIVING_OAK * 16) == SPRITES["SPRITE_OAK"] \
            and h.read8("wSpriteStateData1", ARRIVING_OAK * 16 + 2) != 0xFF

    def check_story(self, where):
        h = self.harness
        for champion, event in STORY.items():
            self.assertEqual(h.event_is_set(EVENTS[event]), champion in self.won, (where, event))
        self.assertTrue(h.event_is_set(EVENTS["EVENT_AI_DEFEATED"]), where)
        self.assertEqual(h.event_is_set(EVENTS["EVENT_JOHTO_ACTIVATED"]), bool(self.groups & JOHTO), where)
        self.assertEqual(h.event_is_set(EVENTS["EVENT_KANTO_TIMEWARP_ACTIVATED"]), bool(self.groups & WARP), where)

    def accept_endless(self, champion):
        """Hall of Fame, YES, and the first frame the player can move on the next route."""
        h = self.harness
        depth, before = h.read8("wEndlessDepth"), self.continued["count"]
        for label in ("wMiniBossCount", "wWildAreaState"):  # a circuit's worth of both
            h.write8(label, {"wMiniBossCount": 0b0110_0010, "wWildAreaState": 2 << 3}[label])
        h.set_event(EVENTS["EVENT_FIGHTING_DOJO_VISITED"])
        visited = self.doors.visited()
        self.advance(lambda: h.read8("hCurMap") != MAPS["HALL_OF_FAME"], "the Endless route", 12000)
        self.assertEqual(self.continued["count"], before + 1)
        route = h.read8("hCurMap")
        self.assertIn(route, self.doors.table)
        self.assertEqual(route, h.read8("wRogueMap"))
        self.assertTrue(save_reload.settle(h), "no input on the first route")
        self.assertEqual(h.read8("wEndlessDepth"), depth + 1)
        self.assertEqual(h.read8("wBattleCount"), 1)
        self.assertEqual(h.read8("wObtainedBadges"), 0)
        self.assertEqual(h.read8("wMiniBossCount"), 0, "who was beaten outlived the circuit")
        self.assertEqual(h.read8("wWildAreaState") >> 3 & 3, 0)
        self.assertEqual(h.read8("wRoutesSinceSpecial"), 0)
        self.assertEqual(self.doors.visited() & visited, visited, "route history was lost")
        for event in ("EVENT_FIGHTING_DOJO_VISITED", "EVENT_BEAT_CHAMPION_RIVAL", "EVENT_VICTORY_ROAD_CLEARED"):
            self.assertFalse(h.event_is_set(EVENTS[event]), event)
        self.assertEqual(h.read_bytes("wRunElite4", 5), [0] * 5, "the old finale was kept")
        self.assertEqual(h.read8("wChampionsRoomCurScript"), 0)
        self.check_story(champion)

    def first_lobbies(self, boss):
        """The gym lobby after the first route, then the first one that can offer a boss."""
        h = self.harness
        self.lobby_arrival()
        self.assertTrue(h.read8("wRogueFlagsBitfield") & 1, "the route did not lead to a gym")
        self.assertFalse(h.read8("wRogueFlagsBitfield") & (TYPE_FIELD | ACTIVE))
        self.assertEqual(h.read8("wMiniBossCount"), 0)
        stages = self.doors.stages()
        self.assertLessEqual(set(stages), GYMS)
        self.assertEqual(self.doors.open_doors(), (0, 1))
        # The gym and its badge are skipped; the last stage left is the worst case for the doors.
        self.doors.choose(boss, 1, OPTIONAL, LEFT[1])
        stages = self.doors.stages()
        self.assertEqual((self.doors.open_doors(), stages[1]), ((0, 1), BOSS_MAP))
        self.assertNotEqual(stages[0], BOSS_MAP)
        name = {RED: "RED", GREEN: "GREEN"}[boss]
        self.assertEqual(self.doors.sign(1)[:2], [f"DOOR 2: {name}", "RARITY BOOST"])
        self.assertEqual(self.doors.sign(0)[0], "DOOR 1:")
        self.doors.take(1)
        h.tick(180)
        self.assertEqual(h.read8("hCurMap"), BOSS_MAP)
        self.assertTrue(h.read8("wRogueFlagsBitfield") & ACTIVE)
        self.assertEqual(h.read8("wMapSpriteExtraData", 4 * 2), 160 + CLASSES[f"{name}_MINIBOSS"])

    def sequence(self, *champions):
        """champions: names, or (name, species groups to open first)."""
        for i, champion in enumerate(champions):
            if isinstance(champion, tuple):
                champion, groups = champion
                self.open_groups(groups)
            self.beat(champion)
            self.accept_endless(champion)
            self.lobby_arrival()
            self.assertEqual(self.harness.read8("wEndlessDepth"), i + 1)
        self.assertEqual(self.harness.hook_errors, [])

    def test_red_then_endless_then_his_first_offer(self):
        self.beat("RED_CHAMPION")
        self.accept_endless("RED_CHAMPION")
        self.first_lobbies(RED)

    def test_green_then_endless_then_his_first_offer(self):
        self.beat("GREEN_CHAMPION")
        self.accept_endless("GREEN_CHAMPION")
        self.first_lobbies(GREEN)

    def test_red_green_and_the_rival_in_turn(self):
        self.sequence("RED_CHAMPION", "GREEN_CHAMPION", "RED_CHAMPION", "RIVAL3", "GREEN_CHAMPION", "RIVAL3")

    def test_cynthia_joins_once_time_warp_opens(self):
        """Oak's first win comes first; then Cynthia is in the draw, and can follow herself."""
        self.sequence("RED_CHAMPION", ("PROF_OAK", KANTO | WARP), "CYNTHIA_CHAMPION", "RIVAL3",
                      "CYNTHIA_CHAMPION", "GREEN_CHAMPION")

    def test_lance_and_oak_after_them_and_back(self):
        """Each is owed his first win as soon as his group opens, then joins the draw."""
        self.sequence("RED_CHAMPION", ("LANCE", KANTO | JOHTO), "GREEN_CHAMPION",
                      ("PROF_OAK", KANTO | JOHTO | WARP), "RED_CHAMPION", "PROF_OAK")
