"""Every open lobby door leads where its sign says, when a mini-boss is offered.

The lobby makes its own selection here: its entry event is cleared, so the live script runs
SelectAndPatchLobbyExit, sets the doors and turns a sign off as it does on arrival. The draws are
steered toward the worst case, the normal route landing on the boss's stage whenever it can. Signs
are read by pressing A at them and doors are taken through WarpFound2.
"""
import io
import os
from itertools import product

import save_reload
from source_constants import (parse_map_constants, parse_rgbds_constants,
                              parse_trainer_class_indexes)
from test_miniboss_delivery import GREEN, NAMES, RED, RIVAL, TILE
from test_smoke import REPO_ROOT, HarnessTestCase

RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
EVENTS = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
WILD = {MAPS[n]: n.split("_")[1] for n in ("PROCEDURAL_CAVE_1", "PROCEDURAL_FOREST",
                                           "PROCEDURAL_CEMETERY_1", "PROCEDURAL_FACILITY")}
PRIZES = ("HEALING ITEMS", "STAT BOOSTS", "TM ITEMS", "MONEY")
BOSS_MAP = MAPS["ROUTE_9"]  # on the Rival's list and on Red and Green's
NUM_STAGES = 22
ALL_VISITED = (1 << NUM_STAGES) - 1
OPEN_DOOR, WALL = 0x08, 0x0C
DOOR2, ACTIVE, TYPE_FIELD = 0x40, 0x80, 0x30
# (badges, mini-bosses beaten, wild areas done), with the special's chance at its maximum
OPTIONAL, MANDATORY, BOTH = (1, 0, 1), (2, 0, 1), (1, 0, 0)
# the stages still unvisited when the lobby picks
LEFT = {2: ("ROUTE_9", "ROUTE_1"), 1: ("ROUTE_9",), 0: ()}
GLYPH = {**{0x80 + i: chr(65 + i) for i in range(26)}, **{0xA0 + i: chr(97 + i) for i in range(26)},
         **{0xF6 + i: str(i) for i in range(10)}, **{v: k for k, v in TILE.items()}}
VERBOSE = os.environ.get("REDROGUE_DOOR_TABLE") == "1"


class LobbyDoors:
    """What a player can see and do at the two doors of a live lobby."""

    def __init__(self, test, h):
        self.test, self.h = test, h

    def stages(self):
        return [self.h.read8(f"wLobbyDoor{d}StageMap") for d in (1, 2)]

    def visited(self):
        return int.from_bytes(bytes(self.h.read_bytes("wVisitedStagesBitfield", 4)), "little")

    def block(self, door):
        stride = self.h.read8("wCurMapWidth") + 6
        return self.h.read8("wOverworldMap", 3 * stride + 3 + 4 + door)

    def open_doors(self):
        blocks = [self.block(d) for d in (0, 1)]
        self.test.assertEqual(blocks[0], OPEN_DOOR)
        self.test.assertIn(blocks[1], (OPEN_DOOR, WALL))
        both = blocks[1] == OPEN_DOOR
        self.test.assertEqual(self.h.read8("wNumSigns"), 2 if both else 1, "sign count")
        return (0, 1) if both else (0,)

    def sign(self, door):
        """Press A at the door's sign: every line it shows, in order."""
        h = self.h
        real = h.read8("wYCoord"), h.read8("wXCoord"), h.read8("wSpritePlayerStateData1FacingDirection")
        h.write8("wYCoord", 1)
        h.write8("wXCoord", 9 + 2 * door)
        h.write8("wSpritePlayerStateData1FacingDirection", 4)
        seen = []
        h.tap("a", 6)
        for i in range(900):
            if h.read8("wFontLoaded") & 1:
                for row in (14, 16):
                    tiles = h.read_bytes("wTileMap", 17, row * 20 + 1)
                    line = "".join(GLYPH.get(t, "~") for t in tiles).strip()
                    if not line or "~" in line:
                        continue
                    grown = next((k for k, old in enumerate(seen) if line.startswith(old)), None)
                    if grown is not None:
                        seen[grown] = line  # still printing
                    elif not any(old.startswith(line) for old in seen):
                        seen.append(line)
            elif seen:
                break
            if i % 40 == 39:
                h.tap("a", 4)
            h.tick(1)
        else:
            self.test.fail(("the sign did not close", door, seen, h.diagnostic_state()))
        for label, value in zip(("wYCoord", "wXCoord", "wSpritePlayerStateData1FacingDirection"), real):
            h.write8(label, value)
        h.tick(20)
        return seen

    def take(self, door):
        """Walk through a door: the arrival warp is given its parity and destination."""
        h = self.h
        here, lobby = h.read8("wXCoord"), h.read8("hCurMap")
        h.write8("wWarpEntries", here, offset=door * 4 + 1)
        h.write8("wWarpEntries", h.ROGUE_MAP, offset=door * 4 + 3)
        h.write8("wWarpEntries", here + 1, offset=(1 - door) * 4 + 1)
        h.tick(4)
        h.move_tile("up")
        for _ in range(6):
            h.pyboy.button_press("down")
            h.tick(40)
            h.pyboy.button_release("down")
            h.tick(6)
            if h.read8("hCurMap") != lobby:
                break
        h.wait_until(lambda: h.read8("hCurMap") != lobby, f"door {door + 1}", 1200)


class SteeredLobby(LobbyDoors):
    """A lobby that makes its selection again, its draws steered."""

    def __init__(self, test, h):
        super().__init__(test, h)
        self.table = self.rom_list("RogueStageMapTable")
        test.assertEqual(len(self.table), NUM_STAGES)
        self.lists = {RIVAL: self.rom_list("RivalMaps"), RED: self.rom_list("ProtagonistMaps"),
                      GREEN: self.rom_list("ProtagonistMaps")}
        self.boss, self.door, self.steering, self.done, self.recycled = None, 0, False, 0, 0
        h.register_hook("Rangerandom", self.steer)
        h.register_hook("MiniBossPickTypeAndStage.found", self.force_boss)
        h.register_hook("SelectAndPatchLobbyExit.noDebug2DoorForce", self.selected)
        h.register_hook("RecycleStagePool", self.recycle)

    def rom_list(self, label):
        bank, address = self.h.symbols.get(label)
        data = self.h.rom_path.read_bytes()[bank * 0x4000 + address - 0x4000:][:64]
        return list(data[:data.index(0xFF)])

    def bits(self, *names):
        return sum(1 << self.table.index(MAPS[n]) for n in names)

    def force_boss(self, _):
        if self.steering:
            self.h.pyboy.register_file.C = self.boss

    def selected(self, _):
        self.done += 1

    def recycle(self, _):
        self.recycled += self.steering

    def steer(self, _):
        if not self.steering:
            return
        h = self.h
        r, memory = h.pyboy.register_file, h.pyboy.memory
        address = memory[r.SP] | memory[r.SP + 1] << 8
        caller = (h.symbols.nearest(h.read8("hLoadedROMBank"), address) or "").split(".")[0].split("+")[0]
        visited = self.visited()
        free = [m for i, m in enumerate(self.table) if not visited >> i & 1]
        if caller == "_PickRandomUnvisitedStage":
            pool = free or self.table
        elif caller == "PickUnvisitedMapForBoss":
            pool = [m for m in self.lists[self.boss] if m in free]
        elif caller == "PickAnyMapForBoss":
            pool = self.lists[self.boss]
        elif caller == "MiniBossAssignDoors":
            pool = None
        else:
            return
        self.test.assertEqual(r.C, 2 if pool is None else len(pool), caller)
        r.A = self.door if pool is None else pool.index(BOSS_MAP) if BOSS_MAP in pool else 0
        r.SP += 2
        r.PC = address

    def choose(self, boss, door, kind, unvisited, dojo_visited=False):
        """Run the live selection as on arrival. unvisited: stage names."""
        h = self.h
        badges, beaten, wild = kind
        h.write8("wStatusFlags6", h.read8("wStatusFlags6") & ~(1 << RAM["BIT_DEBUG2_MODE"]))
        h.write8("wStatusFlags4", h.read8("wStatusFlags4") | 1 << RAM["BIT_LOBBY_HEAL_HANDLED"])
        h.write8("wPlayerAppearance", 1)
        h.write8("wObtainedBadges", (1 << badges) - 1)
        h.write8("wBattleCount", badges * 8 + 1)
        h.write8("wRogueFlagsBitfield", 2)
        h.write8("wMiniBossCount", beaten)
        h.write8("wWildAreaState", wild << 3)
        h.write8("wRoutesSinceSpecial", 3)
        visited = ALL_VISITED & ~self.bits(*unvisited)
        for i in range(4):
            h.write8("wVisitedStagesBitfield", visited >> 8 * i & 0xFF, i)
        if dojo_visited:
            h.set_event(EVENTS["EVENT_FIGHTING_DOJO_VISITED"])
        event = EVENTS["EVENT_ENTER_ROOM"]
        self.boss, self.door, self.steering, self.done, self.recycled = boss, door, True, 0, 0
        h.pyboy.memory[h.address("wEventFlags") + event // 8] &= ~(1 << event % 8) & 0xFF
        h.wait_until(lambda: self.done, "the lobby's selection", 600)
        self.steering = False
        h.tick(150)
        self.test.assertEqual(h.hook_errors, [])
        flags = h.read8("wRogueFlagsBitfield")
        self.test.assertTrue(flags & TYPE_FIELD, "no boss was offered")
        self.test.assertFalse(flags & ACTIVE)
        self.test.assertEqual(h.read8("wMiniBossCount"), 0x80 if boss > 3 else 0)


class MiniBossDoorTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        h = self.harness
        h.boot_to_lobby(battle_count=17)
        h.tick(120)
        self.lobby = io.BytesIO()
        h.save_state(self.lobby)
        self.doors = SteeredLobby(self, h)

    def select(self, *args, **kwargs):
        self.doors.steering = False
        self.lobby.seek(0)
        self.harness.load_state(self.lobby)
        self.doors.choose(*args, **kwargs)

    def boss_door(self):
        return 1 if self.harness.read8("wRogueFlagsBitfield") & DOOR2 else 0

    def check_assignment(self, context, kind, door, unvisited):
        """Doors, walls and stages against what the offer promises."""
        doors, stages, boss_door = self.doors.open_doors(), self.doors.stages(), self.boss_door()
        self.assertIn(boss_door, doors, (context, "the boss's door is a wall", stages))
        self.assertEqual(stages[boss_door], BOSS_MAP, context)
        if kind == MANDATORY:
            self.assertEqual((doors, boss_door), ((0,), 0), context)
            return
        self.assertEqual((doors, boss_door), ((0, 1), door), (context, stages))
        other = stages[1 - boss_door]
        if kind == BOTH:
            self.assertIn(other, WILD, context)
            return
        self.assertIn(other, self.doors.table, context)
        self.assertNotEqual(other, BOSS_MAP, context)
        if len(unvisited) > 1:
            self.assertIn(other, [MAPS[n] for n in unvisited], (context, "a repeat with stages left"))

    def expected_sign(self, door, boss, kind):
        heading = f"DOOR {door + 1}:" if kind != MANDATORY else ""
        prize = PRIZES[self.harness.read8(f"wRogueDoor{door + 1}")]
        if door == self.boss_door():
            return [f"{heading} {NAMES[boss]}".strip(), "RARITY BOOST", prize]
        stage = self.doors.stages()[door]
        return ["WILD AREA:", WILD[stage]] if stage in WILD else [heading, prize]

    # -- every path through the selection -----------------------------------

    def check_every_path(self, boss):
        checked = 0
        for (name, kind), left, door in product(
                (("optional", OPTIONAL), ("mandatory", MANDATORY), ("both", BOTH)), LEFT, (0, 1)):
            context = (NAMES[boss], name, f"{left} unvisited", f"door {door + 1}")
            with self.subTest(context):
                self.select(boss, door, kind, LEFT[left])
                if VERBOSE:
                    print(*context, "| maps", self.doors.stages(), "boss door", self.boss_door() + 1,
                          "blocks", [hex(self.doors.block(d)) for d in (0, 1)], "recycled", self.doors.recycled)
                self.check_assignment(context, kind, door, LEFT[left])
                # The pool recycles when the normal route needs a stage and none is left. A
                # single door or a wild alternative never needs one.
                self.assertEqual(self.doors.recycled, left == 0 or (left == 1 and kind == OPTIONAL), context)
                checked += 1
        self.assertEqual(checked, 18)

    def test_red_every_path(self):
        self.check_every_path(RED)

    def test_green_every_path(self):
        self.check_every_path(GREEN)

    def test_rival_every_path(self):
        self.check_every_path(RIVAL)

    # -- signs, doors and stages ----------------------------------------------

    def check_delivery(self, boss, door, kind, unvisited):
        h = self.harness
        context = (NAMES[boss], door + 1, kind, unvisited)
        self.select(boss, door, kind, unvisited)
        boss_door, stages = self.boss_door(), self.doors.stages()
        signs = {d: self.doors.sign(d) for d in self.doors.open_doors()}
        if VERBOSE:
            print(*context, "| maps", stages, "boss door", boss_door + 1, "signs", signs)
        self.assertEqual(signs, {d: self.expected_sign(d, boss, kind) for d in signs}, context)
        ready = io.BytesIO()
        h.save_state(ready)
        boss_class = 160 + CLASSES[f"{NAMES[boss]}_MINIBOSS"]
        for which in signs:
            ready.seek(0)
            h.load_state(ready)
            prize = h.read8(f"wRogueDoor{which + 1}")
            self.doors.take(which)
            where = (context, f"through door {which + 1}")
            self.assertEqual(h.read8("hCurMap"), stages[which], where)
            if stages[which] in WILD:
                # No prize check: a wild door's sign promises none, and the Cemetery and
                # Forest roll their balls on arrival through wRogueDoorSelection.
                self.assertFalse(h.read8("wRogueFlagsBitfield") & ACTIVE, where)
                continue
            self.assertEqual(h.read8("wRogueDoorSelection"), prize, where)
            h.tick(180)
            trainer = h.read8("wMapSpriteExtraData", 4 * 2)
            # A sign that does not name the boss must not lead to one.
            self.assertEqual(bool(h.read8("wRogueFlagsBitfield") & ACTIVE), which == boss_door, where)
            self.assertEqual(trainer == boss_class, which == boss_door, where)
            if which != boss_door:
                h.park_before_hijack(idle=True)
                h.write8("wTrainerClass", trainer - 160)
                h.call_routine("RecordMiniBossVictory")
                self.assertEqual(h.read8("wMiniBossCount") & 0x7F, 0, (where, "a declined offer counted"))
        ready.seek(0)
        h.load_state(ready)
        self.check_assignment(context, kind, door, unvisited)

    def test_red_last_stage_signs_and_doors(self):
        for door in (0, 1):
            with self.subTest(door=door + 1):
                self.check_delivery(RED, door, OPTIONAL, LEFT[1])

    def test_green_last_stage_signs_and_doors(self):
        for door in (0, 1):
            with self.subTest(door=door + 1):
                self.check_delivery(GREEN, door, OPTIONAL, LEFT[1])

    def test_rival_last_stage_signs_and_doors(self):
        for door in (0, 1):
            with self.subTest(door=door + 1):
                self.check_delivery(RIVAL, door, OPTIONAL, LEFT[1])

    def test_two_and_zero_stages_left_signs_and_doors(self):
        self.check_delivery(RED, 1, OPTIONAL, LEFT[2])
        self.check_delivery(GREEN, 0, OPTIONAL, LEFT[0])

    def test_single_door_and_wild_choice_signs_and_doors(self):
        self.check_delivery(GREEN, 1, MANDATORY, LEFT[1])
        self.check_delivery(RED, 1, BOTH, LEFT[1])

    def test_a_stage_no_protagonist_uses_is_the_normal_door(self):
        """Only Route 24 or the S.S. Anne left: the boss takes a used stage, not that one."""
        for name in ("ROUTE_24", "SS_ANNE_B1F"):
            self.select(RED, 1, OPTIONAL, (name,), dojo_visited=True)  # or Koichi alone could come
            self.assertEqual(self.doors.stages(), [MAPS[name], BOSS_MAP])
            self.assertEqual(self.doors.open_doors(), (0, 1))

    def test_the_boss_stage_is_hidden_from_one_draw_only(self):
        self.select(RED, 1, OPTIONAL, LEFT[2])
        self.assertEqual(self.doors.visited(), ALL_VISITED & ~self.doors.bits(*LEFT[2]))
        for left in (1, 0):
            self.select(RED, 1, OPTIONAL, LEFT[left])
            self.assertEqual(self.doors.visited(), 0)

    def test_a_saved_lobby_comes_back_with_the_same_doors(self):
        h = self.harness
        self.select(GREEN, 1, OPTIONAL, LEFT[1])
        stages, flags = self.doors.stages(), h.read8("wRogueFlagsBitfield")
        signs = [self.expected_sign(d, GREEN, OPTIONAL) for d in (0, 1)]
        self.assertTrue(save_reload.settle(h))
        h.park_before_hijack(idle=True)
        save_reload.save_now(h)
        boot = save_reload.Reboot(save_reload.sram_image(h))
        try:
            boot.load()
            self.assertTrue(boot.overworld)
            boot.h.tick(120)
            again = LobbyDoors(self, boot.h)
            self.assertEqual(again.stages(), stages)
            self.assertEqual(boot.h.read8("wRogueFlagsBitfield"), flags)
            self.assertEqual(again.open_doors(), (0, 1))
            self.assertEqual([again.sign(d) for d in (0, 1)], signs)
            again.take(1)
            boot.h.tick(180)
            self.assertEqual(boot.h.read8("hCurMap"), BOSS_MAP)
            self.assertTrue(boot.h.read8("wRogueFlagsBitfield") & ACTIVE)
        finally:
            boot.close()
