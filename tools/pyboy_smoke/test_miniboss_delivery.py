"""Red and Green on their stages: the sheet in VRAM, the class, the words and the lobby sign.

Outdoor maps draw only the sheets of a fixed set, and neither of the two is in any. The stage
tests enter through the lobby door and compare VRAM with the sheets in ROM, so a boss who draws
his neighbour's sheet fails here even when every table agrees.
"""
import io
import re

from source_constants import (parse_map_constants, parse_rgbds_constants,
                              parse_trainer_class_indexes)
from route_contracts import ROUTE_CONTRACTS
from test_smoke import REPO_ROOT, HarnessTestCase

MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
SPRITES = parse_rgbds_constants(REPO_ROOT / "constants/sprite_constants.asm")
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
EVENTS = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
MOVES = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")

RIVAL, GIOVANNI, KARATE, RED, GREEN = range(1, 6)
NAMES = {RIVAL: "RIVAL", GIOVANNI: "GIOVANNI", KARATE: "KOICHI", RED: "RED", GREEN: "GREEN"}
PICTURE = {RIVAL: "SPRITE_BLUE", GIOVANNI: "SPRITE_GIOVANNI", RED: "SPRITE_RED", GREEN: "SPRITE_GREEN"}
OUTDOOR = ["ROUTE_1", "ROUTE_3", "ROUTE_5", "ROUTE_6", "ROUTE_9", "ROUTE_12", "ROUTE_13", "ROUTE_15",
           "ROUTE_25"]
INDOOR = ["UNDERGROUND_PATH_WEST_EAST", "VIRIDIAN_FOREST", "DIGLETTS_CAVE", "MT_MOON_1F",
          "ROCK_TUNNEL_1F", "ROCKET_HIDEOUT_B1F", "POKEMON_TOWER_2F", "POKEMON_TOWER_7F",
          "POWER_PLANT", "POKEMON_MANSION_1F", "SEAFOAM_ISLANDS_1F"]
CLASS_OF = {KARATE: "KARATE"}  # Koichi's class is not his name
BOSS_SLOT = 5
OPP_OFFSET = 160
FOLLOWER_OFF = 1 << RAM["BIT_FOLLOWER_DISABLED"]
TILE = {" ": 0x7F, ".": 0xE8, ":": 0x9C}


def tiles(text):
    return [TILE[c] if c in TILE else 0xF6 + int(c) if c.isdigit() else ord(c) - ord("a") + 0xA0
            if c.islower() else ord(c) - ord("A") + 0x80 for c in text]


def rom_lines(h, label):
    """The first two lines of a text, as tiles read from the ROM: Green's words are the
    author's to change. A line stops at a name or other token that expands when printed."""
    bank, address = h.symbols.get(label)
    data = h.rom_path.read_bytes()
    at = bank * 0x4000 + address - 0x4000 + 1  # past TX_START
    lines, open_line = [[]], True
    while len(lines) < 3:
        byte = data[at]
        at += 1
        if byte == 0x4F:  # line
            lines.append([])
            open_line = True
        elif byte in (0x50, 0x51, 0x55, 0x57, 0x58):  # end, para, cont, done, prompt
            break
        elif byte < 0x60:
            open_line = False
        elif open_line:
            lines[-1].append(byte)
    return (lines + [[]])[:2]


def box_shows(h, lines, prefix=""):
    """The text box starts with these lines, the first one after prefix."""
    first, second = lines
    rows = [h.read_bytes("wTileMap", 18, row * 20 + 1) for row in (14, 16)]
    first = tiles(prefix) + first
    return rows[0][:len(first)] == first and rows[1][:len(second)] == second and any(first + second)


def offer(t, door=0):
    """(wRogueFlagsBitfield bits 4-6, wMiniBossCount) of boss t offered at a door."""
    return ((t - 3 if t > 3 else t) << 4 | door << 6), (0x80 if t > 3 else 0)


class MiniBossStageDeliveryTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        self.harness.boot_to_lobby(battle_count=17)
        self.lobby = io.BytesIO()
        self.harness.save_state(self.lobby)
        self.rom = self.harness.rom_path.read_bytes()
        self.reloads = self.harness.hook_flag("InitMapSprites")

    def enter(self, stage, boss, follower):
        h = self.harness
        self.lobby.seek(0)
        h.load_state(self.lobby)
        self.set_follower(follower)
        bits, count = offer(boss)
        h.write8("wMiniBossCount", count)
        h.enter_stage_door1(MAPS[stage], description=stage, miniboss_bits=bits)
        self.assertEqual(h.read8("hCurMap"), MAPS[stage])

    def set_follower(self, on):
        options = self.harness.read8("wOptions2")
        self.harness.write8("wOptions2", options & ~FOLLOWER_OFF if on else options | FOLLOWER_OFF)

    def sheet(self, picture):
        bank, table = self.harness.symbols.get("SpriteSheetPointerTable")
        at = bank * 0x4000 + table - 0x4000 + (picture - 1) * 4
        address, size, bank = self.rom[at] | self.rom[at + 1] << 8, self.rom[at + 2], self.rom[at + 3]
        at = (bank & 0x7F) * 0x4000 + address - 0x4000
        stand = self.rom[at:at + size]
        return stand, stand if bank & 0x80 else self.rom[at + size:at + 2 * size]

    def check_sheets(self, context):
        """Every walking sprite of the map, the follower too, has its own sheet at its base."""
        h = self.harness
        vram = h.pyboy.memory
        checked = 0
        for slot in [*range(1, h.read8("wNumSprites") + 1), 15]:
            picture = h.read8("wSpriteStateData1", slot * 16)
            base = h.read8("wSpriteStateData2", slot * 16 + 0x0E)
            if not picture:
                continue
            stand, walk = self.sheet(picture)
            if len(stand) != 0xC0:
                continue  # a ball or the like: 4 tiles, its own area
            # A picture missing from an outdoor set reads a base from past the set's end.
            self.assertIn(base, range(2, 11), (context, slot, picture))
            at = 0x8000 + (base - 1) * 0xC0
            self.assertEqual(bytes(vram[0, at:at + 0xC0]), stand, (context, "standing", slot, picture))
            self.assertEqual(bytes(vram[0, at + 0x800:at + 0x8C0]), walk, (context, "walking", slot, picture))
            checked += 1
        self.assertGreater(checked, 2, context)

    def reload_by_menu(self, during=None):
        """Open and close the START menu: its font overwrites the walking frames, and closing
        it runs the text-close reload, which keeps the standing ones."""
        h = self.harness
        before = self.reloads["count"]
        h.tap("start", 6)
        h.tick(60)
        self.assertTrue(h.read8("wFontLoaded") & 1, "the START menu did not open")
        if during:
            during()
        h.tap("b", 6)
        h.tick(90)
        self.assertGreater(self.reloads["count"], before)

    def check_stage(self, stage, boss, follower):
        h = self.harness
        self.enter(stage, boss, follower)
        context = (stage, NAMES[boss], "follower" if follower else "alone")
        slot = (BOSS_SLOT - 1)
        self.assertTrue(h.read8("wRogueFlagsBitfield") & 0x80, context)
        self.assertEqual(h.read8("wMapSpriteExtraData", slot * 2),
                         OPP_OFFSET + CLASSES[f"{PICTURE[boss][7:].replace('BLUE', 'RIVAL')}_MINIBOSS"], context)
        self.assertEqual(h.read8("wSpriteStateData1", BOSS_SLOT * 16), SPRITES[PICTURE[boss]], context)
        self.assertEqual(h.read8("wSpriteStateData1", 15 * 16) != 0, follower, context)
        self.check_sheets(context)
        self.reload_by_menu()
        self.check_sheets((*context, "after a menu"))

    def test_every_outdoor_stage_draws_both(self):
        for stage in OUTDOOR:
            for boss in (RED, GREEN):
                for follower in (False, True):
                    with self.subTest(stage=stage, boss=NAMES[boss], follower=follower):
                        self.check_stage(stage, boss, follower)

    def test_every_indoor_stage_draws_both(self):
        for stage in INDOOR:
            for boss in (RED, GREEN):
                with self.subTest(stage=stage, boss=NAMES[boss]):
                    self.check_stage(stage, boss, True)

    def row(self, row):
        return self.harness.read_bytes("wTileMap", 18, row * 20 + 1)

    def says(self, first, second=None):
        """The text box holds exactly these lines."""
        want = [tiles(line) + [0x7F] * (17 - len(line)) for line in (first, second or "")]
        return [self.row(14)[:17], self.row(16)[:17]] == want

    def advance(self, button, seen, description, limit=3000, step=None):
        """Tap button until seen() holds."""
        h = self.harness
        for i in range(limit):
            if i % 24 == 0:
                h.tap(button, 4)
            h.tick(1)
            if step:
                step()
            if seen():
                return
        self.fail((description, h.diagnostic_state()))

    def stand_in_front(self, slot=BOSS_SLOT):
        """Put the boss on the tile the player faces; his screen position is redone from it."""
        h = self.harness
        facing = h.read8("wSpritePlayerStateData1FacingDirection")
        dy, dx = {0: (1, 0), 4: (-1, 0), 8: (0, -1), 12: (0, 1)}[facing]
        at = slot * 16
        h.write8("wSpriteStateData2", h.read8("wYCoord") + 4 + dy, at + 4)
        h.write8("wSpriteStateData2", h.read8("wXCoord") + 4 + dx, at + 5)
        h.write8("wSpriteStateData1", 0, at + 1)
        h.tick(20)

    def weaken(self):
        """One enemy at 1 HP against a sure hit: the fight itself is not under test."""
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

    def check_encounter(self, stage, boss):
        h = self.harness
        name = NAMES[boss].capitalize()
        before, defeat, after = (rom_lines(h, f"_{name}MiniBoss{part}Text")
                                 for part in ("Battle", "EndBattle", "AfterBattle"))
        self.enter(stage, boss, True)
        contract = next(c for c in ROUTE_CONTRACTS if c.map_constant == stage)
        for event in contract.trainer_events[:3]:
            h.set_event(EVENTS[event])
        self.stand_in_front()
        self.advance("a", lambda: box_shows(h, before), "battle line", 400)
        self.advance("a", lambda: h.read8("hIsInBattle") == 2 and h.read8("wEnemyPartyCount"), "battle")
        self.assertEqual(h.read8("wTrainerClass"), CLASSES[f"{NAMES[boss]}_MINIBOSS"])
        self.assertGreaterEqual(h.read8("wEnemyPartyCount"), 2)
        self.advance("a", lambda: box_shows(h, defeat, f"{NAMES[boss]}: "), "defeat line",
                     step=self.weaken)
        self.advance("a", lambda: self.says("You may choose", "one reward."), "reward")
        self.assertEqual(h.read8("wMiniBossCount"), 0x80 | 1 << (boss + 1) | 1)
        self.assertTrue(h.event_is_set(EVENTS[contract.trainer_events[3]]))
        # the reward is taken: from now on he has his own line
        h.set_event(EVENTS["EVENT_GOT_ROGUE_POKEMON"])
        self.advance("b", lambda: not h.read8("wFontLoaded") & 1 and h.read8("hWY") == 0x90, "reward closed")
        h.tick(30)
        self.stand_in_front()
        self.advance("a", lambda: box_shows(h, after), "re-talk line", 600)
        self.assertEqual(h.read8("hIsInBattle"), 0)

    def test_every_stage_from_first_word_to_last(self):
        for stage in OUTDOOR + INDOOR:
            with self.subTest(stage=stage, boss="RED"):
                self.check_encounter(stage, RED)
            with self.subTest(stage=stage, boss="GREEN"):
                self.check_encounter(stage, GREEN)

    def test_all_five_put_the_same_money_in_the_wallet(self):
        """Hard, round 8, the whole battle: 8,550 each, Red's level 61 Pikachu included."""
        h = self.harness
        slots = {KARATE: 1}
        for boss, stage in ((RIVAL, "ROUTE_1"), (GIOVANNI, "MT_MOON_1F"), (KARATE, "FIGHTING_DOJO"),
                            (RED, "ROUTE_1"), (GREEN, "ROUTE_1")):
            with self.subTest(boss=NAMES[boss]):
                self.lobby.seek(0)
                h.load_state(self.lobby)
                h.set_difficulty("HARD")
                bits, count = offer(boss)
                h.write8("wMiniBossCount", count)
                for label in ("wWitchChallenge", "wWitchPrizesEarned", "wMoneyMatchState", "wRunChallenges",
                              "wRunChallengesExt"):
                    h.write8(label, 0)
                for i in range(3):
                    h.write8("wBridgeGlobalEffects", 0, i)
                h.write_sram_bytes("sKeyItemsBitfield", [0] * 4)
                h.enter_stage_door1(MAPS[stage], description=stage, miniboss_bits=bits)
                if boss == KARATE:
                    self.assertEqual(h.read8("wSpriteStateData1", 16), SPRITES["SPRITE_BLACK_BELT"])
                    trainers = [EVENTS[f"EVENT_BEAT_FIGHTING_DOJO_TRAINER_{i}"] for i in range(3)]
                else:
                    contract = next(c for c in ROUTE_CONTRACTS if c.map_constant == stage)
                    trainers = [EVENTS[event] for event in contract.trainer_events[:3]]
                for event in trainers:
                    h.set_event(event)
                h.write8("wBattleCount", 7 * 8 + 4)
                for i in range(3):
                    h.write8("wPlayerMoney", 0, i)
                self.stand_in_front(slots.get(boss, BOSS_SLOT))
                self.advance("a", lambda: h.read8("hIsInBattle") == 2 and h.read8("wEnemyPartyCount"), "battle")
                self.assertEqual(h.read8("wTrainerClass"), CLASSES[f"{CLASS_OF.get(boss, NAMES[boss])}_MINIBOSS"])
                levels = [h.read8("wEnemyMons", i * 44 + 0x21) for i in range(h.read8("wEnemyPartyCount"))]
                self.assertEqual(levels[-1], 61 if boss == RED else 51)
                self.advance("a", lambda: h.read8("hIsInBattle") == 0 or h.read_bytes("wPlayerMoney", 3) != [0] * 3,
                             "the prize", 6000, step=self.weaken)
                wallet = h.read_bytes("wPlayerMoney", 3)
                self.assertEqual(int("".join(f"{b:02x}" for b in wallet)), 8550)

    def test_old_bosses_still_draw(self):
        for stage, boss in (("ROUTE_1", RIVAL), ("ROUTE_9", RIVAL), ("MT_MOON_1F", GIOVANNI)):
            self.check_stage(stage, boss, True)

    def test_follower_toggled_in_a_menu_reorders_the_set(self):
        """The set's order changes with the follower, so the boss's base moves too."""
        for first in (False, True):
            self.enter("ROUTE_12", RED, first)
            self.reload_by_menu(lambda: self.set_follower(not first))
            self.assertEqual(self.harness.read8("wSpriteStateData1", 15 * 16) != 0, not first)
            self.check_sheets(("ROUTE_12", "follower now", not first))

    def test_both_halves_of_split_maps_hold_the_boss(self):
        """The half is chosen from the player's position; the tables must serve either."""
        h = self.harness
        halves = {"ROUTE_5": ("wYCoord", 5, 40), "ROUTE_6": ("wYCoord", 1, 30),
                  "ROUTE_12": ("wYCoord", 5, 60), "ROUTE_15": ("wXCoord", 2, 50)}
        for stage, (axis, low, high) in halves.items():
            sets = set()
            for position in (low, high):
                self.enter(stage, GREEN, True)
                # only the set is read here: the map itself is not redrawn at the new position
                real = h.read8(axis)

                def pin(_, position=position):
                    h.write8(axis, position)

                def unpin(_, real=real):
                    h.write8(axis, real)
                h.register_hook("InitOutsideMapSprites", pin)
                h.register_hook("AdjustOutsideSpriteSet", unpin)
                self.reload_by_menu()
                h.unregister_hook("InitOutsideMapSprites", pin)
                h.unregister_hook("AdjustOutsideSpriteSet", unpin)
                self.assertEqual(h.read_bytes("wSpriteSet", 11).count(SPRITES["SPRITE_GREEN"]), 1)
                self.assertEqual(h.read_bytes("wSpriteSet", 1)[0], h.read8("wSpriteStateData1", 15 * 16))
                sets.add(tuple(h.read_bytes("wSpriteSet", 11)))
            self.assertEqual(len(sets), 2, stage)


class MiniBossWordsTest(HarnessTestCase):
    """Rendered through the real far-text interpreter."""

    def setUp(self):
        super().setUp()
        h = self.harness
        h.boot_fight2(seed=17)
        h.write8("wStatusFlags5", h.read8("wStatusFlags5") | 0x40)
        self.baseline = io.BytesIO()
        h.save_state(self.baseline)
        self.pending = {}
        self.first_page = []
        h.register_hook("TextCommandProcessor", self.enter_text)
        h.register_hook("ManualTextScroll", self.skip_page)
        self.rendering = False
        for wait in ("DelayFrame", "DelayFrames", "Delay3", "ProtectedDelay3"):
            h.register_hook(wait, self.skip_wait)  # no VBlank reaches a hijacked callee

    def enter_text(self, _):
        if not self.pending:
            return
        h = self.harness
        bank, address = h.symbols.get(self.pending["label"])
        row, column = self.pending["at"]
        self.pending = {}
        for i, value in enumerate((0x17, address & 255, address >> 8, bank, 0x50)):
            h.write8("wStringBuffer", value, offset=i)
        h.pyboy.register_file.HL = h.address("wStringBuffer")
        cursor = h.address("wTileMap") + row * 20 + column
        h.pyboy.register_file.B, h.pyboy.register_file.C = cursor >> 8, cursor & 255

    def skip_page(self, _):
        """No button to wait for; keep what was on screen at the first one."""
        if self.rendering and not self.first_page:
            self.first_page = self.harness.read_bytes("wTileMap", 360)
        self.skip_wait(_)

    def skip_wait(self, _):
        if not self.rendering:
            return
        h = self.harness
        r, memory = h.pyboy.register_file, h.pyboy.memory
        address = memory[r.SP] | memory[r.SP + 1] << 8
        r.SP += 2
        r.PC = address

    def render(self, label, boss, *, door=0, at=(14, 1), setup=None):
        h = self.harness
        self.baseline.seek(0)
        h.load_state(self.baseline)
        bits, count = offer(boss, door)
        h.write8("wRogueFlagsBitfield", 0x82 | bits)
        h.write8("wMiniBossCount", count)
        for i in range(360):
            h.write8("wTileMap", 0x7F, offset=i)
        if setup:
            setup(h)
        self.first_page = []
        self.pending = {"label": label, "at": at}
        self.rendering = True

        def capture(h):
            self.rendering = False
            return h.read_bytes("wTileMap", 360)
        return h.call_routine("TextCommandProcessor", capture=capture)

    def assert_row(self, grid, row, text, column=1, context=None):
        want = tiles(text)
        self.assertEqual(grid[row * 20 + column:row * 20 + column + len(want)], want, (text, context))
        rest = grid[row * 20 + column + len(want):row * 20 + 19]
        self.assertEqual([t for t in rest if t != 0xEE], [0x7F] * len([t for t in rest if t != 0xEE]),
                         ("stray tiles after", text, context))

    def test_sign_names_boss_door_and_prize(self):
        prizes = ("HEALING ITEMS", "STAT BOOSTS", "TM ITEMS", "MONEY")
        for boss in NAMES:
            for door in (0, 1):
                for signs in (2, 1):
                    for prize, words in enumerate(prizes):
                        def setup(h):
                            h.write8("wNumSigns", signs)
                            h.write8("wSignCoords", 0)
                            h.write8("wRogueDoor1", prize if door == 0 else (prize + 1) % 4)
                            h.write8("wRogueDoor2", prize if door == 1 else (prize + 1) % 4)
                        context = (NAMES[boss], door, signs, words)
                        grid = self.render("MiniBossSignText", boss, door=door, setup=setup)
                        heading = f"DOOR {door + 1}: " if signs == 2 else ""
                        self.assert_row(self.first_page, 14, heading + NAMES[boss], context=context)
                        self.assert_row(self.first_page, 16, "RARITY BOOST", context=context)
                        self.assert_row(grid, 14, "RARITY BOOST", context=context)
                        self.assert_row(grid, 16, words, context=context)

    def test_red_is_silent_and_green_has_three_lines(self):
        for part in ("Battle", "EndBattle", "AfterBattle"):
            self.assertEqual(rom_lines(self.harness, f"_RedMiniBoss{part}Text"), [tiles("..."), []])
            for boss, column in ((RED, 6), (GREEN, 8)):  # past "RED: " / "GREEN: "
                start = column if part == "EndBattle" else 1
                grid = self.render(f"MiniBoss{part}Text", boss, at=(14, start))
                grid = self.first_page or grid
                first, second = rom_lines(self.harness, f"_{NAMES[boss].capitalize()}MiniBoss{part}Text")
                self.assertEqual(grid[280 + start:280 + start + len(first)], first, (part, boss))
                self.assertEqual(grid[321:321 + len(second)], second, (part, boss))

    def test_old_bosses_keep_their_lines(self):
        for label, boss, words in (("MiniBossEndBattleText", RIVAL, "A"),
                                   ("MiniBossEndBattleText", GIOVANNI, "N"),
                                   ("MiniBossBattleText", GIOVANNI, "S"),
                                   ("MiniBossAfterBattleText", RIVAL, "I"),
                                   ("MiniBossAfterBattleText", GIOVANNI, "I")):
            self.render(label, boss)
            self.assertEqual(self.first_page[14 * 20 + 1], tiles(words)[0], (label, NAMES[boss]))


class MiniBossStageSourceTest(HarnessTestCase):
    def setUp(self):
        pass

    def tearDown(self):
        pass

    def test_every_offered_map_is_fully_wired(self):
        """A map in a pick list needs the setup hook and all three shared lines."""
        scripts = {re.sub(r"[^a-z0-9]", "", p.stem.lower()): p for p in (REPO_ROOT / "scripts").glob("*.asm")}
        for stage in OUTDOOR + INDOOR:
            source = re.sub(r";.*", "", scripts[stage.replace("_", "").lower()].read_text(encoding="utf-8"))
            for needle in ("farcall MiniBossApplyStageTrainer", "text_far MiniBossBattleText",
                           "text_far MiniBossEndBattleText", "farcall RogueBossAfterBattle"):
                self.assertEqual(source.count(needle), 1, (stage, needle))
