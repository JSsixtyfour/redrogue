"""Who the lobby may offer as a mini-boss, how the offer is stored, and what a win records.

Expectations are written out here, not read back from the ROM's tables: the weights, the two
doubles (Red, Green), and the packing of wMiniBossCount (schema 28).
"""
import re

from routine_session import isolated_routine_calls
from source_constants import (parse_map_constants, parse_rgbds_constants,
                              parse_trainer_class_indexes)
from test_smoke import REPO_ROOT, HarnessTestCase

RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
EVENTS = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")

RIVAL, GIOVANNI, KARATE, RED, GREEN = range(1, 6)
WEIGHTS = {RIVAL: 3, GIOVANNI: 3, KARATE: 1, RED: 2, GREEN: 2}
LOOKS_RED, LOOKS_GREEN, NUM_APPEARANCES = 0x00, 0x19, 0x20
DOUBLES = {LOOKS_RED: RED, LOOKS_GREEN: GREEN}
NUM_STAGES = 22
NEVER_PROTAGONISTS = {MAPS["ROUTE_24"], MAPS["SS_ANNE_B1F"]}

COUNT_MASK, OFFER_EXT = 0x03, 0x80
DOOR2, ACTIVE, TYPE_FIELD = 0x40, 0x80, 0x30
# Highest type the build offers; the picker tests follow it, so they cover RED and GREEN the
# moment they are switched on.
ROLLABLE = RAM["MINIBOSS_MAX_ROLLABLE_TYPE"]


def defeated(*types):
    return sum(1 << (t + 1) for t in types)


def allowed(appearance, beaten, top=GREEN):
    return [t for t in range(1, top + 1) if t not in beaten and DOUBLES.get(appearance) != t]


class MiniBossIdentityTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        h = self.harness
        h.boot_to_lobby(battle_count=17)
        h.park_before_hijack(idle=True)
        # These tests fake hCurMap, which the live lobby must never run on.
        session = isolated_routine_calls(h)
        session.__enter__()
        self.addCleanup(session.__exit__, None, None, None)
        h.write8("wStatusFlags6", 0)  # no Debug 2 forces
        h.write8("wObtainedBadges", 1)
        self.regs = {}
        self.hooked = set()
        self.rolls = None
        self.roll_args = []
        h.register_hook("Rangerandom", self._rangerandom)

    def _rangerandom(self, _):
        if self.rolls is None:
            return
        r = self.harness.pyboy.register_file
        self.roll_args.append(r.C)
        value = self.rolls.pop(0) if self.rolls else 0
        self.assertLess(value, r.C)
        memory = self.harness.pyboy.memory
        r.A = value
        address = memory[r.SP] | memory[r.SP + 1] << 8
        r.SP += 2
        r.PC = address

    def call(self, label, **regs):
        """Run label with the given registers; its (A, B, carry) at return."""
        h = self.harness
        if label not in self.hooked:
            self.hooked.add(label)

            def enter(_, label=label):
                pending = self.regs.pop(label, None)
                for name, value in (pending or {}).items():
                    setattr(h.pyboy.register_file, name, value)

            h.register_hook(label, enter)
        self.regs[label] = regs
        r = h.pyboy.register_file
        return h.call_routine(label, capture=lambda _: (r.A, r.B, bool(r.F & 0x10)))

    def put(self, *, count=0, flags=2, looks=1, visited=0):
        h = self.harness
        h.write8("wMiniBossCount", count)
        h.write8("wRogueFlagsBitfield", flags)
        h.write8("wPlayerAppearance", looks)
        for i in range(4):
            h.write8("wVisitedStagesBitfield", visited >> (8 * i) & 0xFF, i)

    # -- eligibility ------------------------------------------------------

    def test_weight_is_zero_for_the_double_and_the_beaten(self):
        checked = 0
        for looks in (LOOKS_RED, LOOKS_GREEN, 1, NUM_APPEARANCES - 1):
            for mask in range(32):
                beaten = [t for t in WEIGHTS if mask >> (t - 1) & 1]
                # the count and the offer bit must not read as a defeated boss
                self.put(count=defeated(*beaten) | COUNT_MASK | OFFER_EXT, looks=looks)
                for t in WEIGHTS:
                    expected = WEIGHTS[t] if t in allowed(looks, beaten) else 0
                    got = self.call("MiniBossTypeWeight", C=t, E=0)[0]
                    self.assertEqual(got, expected, (looks, beaten, t))
                    checked += 1
        for looks in range(NUM_APPEARANCES):
            self.put(looks=looks)
            got = [self.call("MiniBossTypeWeight", C=t, E=0)[0] for t in WEIGHTS]
            self.assertEqual(sum(got), 9 if looks in DOUBLES else 11, looks)
        self.assertEqual(checked, 4 * 32 * 5)

    def test_every_roll_lands_on_its_boss_and_one_of_his_maps(self):
        for looks in (LOOKS_RED, LOOKS_GREEN, 1):
            for beaten in ([], [RIVAL], [GIOVANNI], [KARATE], [RED], [GREEN], [RIVAL, GIOVANNI]):
                who = allowed(looks, beaten, ROLLABLE)
                order = [t for t in who for _ in range(WEIGHTS[t])]
                if not order:
                    continue
                for roll, expected in enumerate(order):
                    self.put(count=defeated(*beaten) | 1, looks=looks)
                    self.rolls, self.roll_args = [roll, 0], []
                    got, stage, offered = self.call("MiniBossPickTypeAndStage")
                    self.rolls = None
                    self.assertTrue(offered)
                    self.assertEqual(self.roll_args[0], len(order), (looks, beaten))
                    self.assertEqual(got, expected, (looks, beaten, roll))
                    if expected in (RED, GREEN):
                        self.assertNotIn(stage, NEVER_PROTAGONISTS)
                    self.assertEqual(stage == MAPS["FIGHTING_DOJO"], expected == KARATE)

    def test_protagonist_map_list_is_every_stage_but_two(self):
        stages = self.rom_list("RogueStageMapTable", 0xFF)
        self.assertEqual(len(stages), NUM_STAGES)
        self.assertEqual(sorted(self.rom_list("ProtagonistMaps", 0xFF)),
                         sorted(set(stages) - NEVER_PROTAGONISTS))

    def rom_list(self, label, end):
        bank, address = self.harness.symbols.get(label)
        rom = self.harness.rom_path.read_bytes()
        at = bank * 0x4000 + address - 0x4000
        return list(rom[at:rom.index(bytes([end]), at)])

    # -- exhausted maps ---------------------------------------------------

    def test_exhausted_maps_give_a_fresh_stage_and_never_the_dojo(self):
        h = self.harness
        beaten_event = EVENTS["EVENT_BEAT_ROUTE_1_TRAINER_0"]
        dojo_event = EVENTS["EVENT_FIGHTING_DOJO_VISITED"]
        events = h.address("wEventFlags")
        seen = set()
        for roll in range(6):  # Rival 3 + Giovanni 3 (+ 2 + 2)
            self.put(visited=(1 << NUM_STAGES) - 1)
            h.pyboy.memory[events + beaten_event // 8] |= 1 << beaten_event % 8
            h.pyboy.memory[events + dojo_event // 8] |= 1 << dojo_event % 8
            self.rolls, self.roll_args = [roll, 0], []
            got, stage, offered = self.call("MiniBossPickTypeAndStage")
            self.rolls = None
            self.assertTrue(offered)
            self.assertEqual(self.roll_args[0],
                             sum(WEIGHTS[t] for t in range(1, ROLLABLE + 1) if t != KARATE))
            self.assertNotEqual(stage, MAPS["FIGHTING_DOJO"])
            self.assertEqual(h.pyboy.memory[events + beaten_event // 8] >> beaten_event % 8 & 1, 0,
                             "the revisited stage's trainers are still beaten")
            seen.add(got)
        self.assertEqual(seen, {RIVAL, GIOVANNI})

    # -- the offer ----------------------------------------------------------

    def test_offer_round_trips_for_every_boss_and_door(self):
        h = self.harness
        stage_table = {RIVAL: "RIVAL_MINIBOSS", GIOVANNI: "GIOVANNI_MINIBOSS", KARATE: "KARATE_MINIBOSS"}
        for t in WEIGHTS:
            for door in (0, 1):
                history = defeated(RIVAL) | 1
                self.put(count=history, flags=2)
                h.write8("wRogueMap", MAPS["ROUTE_1"])
                self.rolls = [door]
                self.call("MiniBossAssignDoors", A=t, B=MAPS["FIGHTING_DOJO"])
                self.rolls = None
                flags = h.read8("wRogueFlagsBitfield")
                self.assertTrue(flags & TYPE_FIELD, "presence is tested on this field alone")
                self.assertEqual(bool(flags & DOOR2), bool(door))
                self.assertEqual(flags & 0x0F, 2)
                count = h.read8("wMiniBossCount")
                self.assertEqual(count & ~OFFER_EXT, history)
                self.assertEqual(bool(count & OFFER_EXT), t > KARATE)
                doors = [h.read8("wLobbyDoor1StageMap"), h.read8("wLobbyDoor2StageMap")]
                self.assertEqual(doors[door], MAPS["FIGHTING_DOJO"])
                self.assertEqual(doors[1 - door], MAPS["ROUTE_1"])
                self.assertEqual(self.call("MiniBossOfferedType")[0], t)
                # walking into the other door starts nothing; the boss's door does
                h.write8("hCurMap", MAPS["ROUTE_1"])
                self.assertEqual(self.call("MiniBossCheckActivate")[0], 0)
                self.assertFalse(h.read8("wRogueFlagsBitfield") & ACTIVE)
                h.write8("hCurMap", MAPS["FIGHTING_DOJO"])
                self.assertEqual(self.call("MiniBossCheckActivate")[0], t)
                self.assertTrue(h.read8("wRogueFlagsBitfield") & ACTIVE)
                if t in stage_table:
                    h.write8("wMapSpriteExtraData", 0)
                    self.call("MiniBossApplyStageTrainer")
                    self.assertEqual(h.read8("wMapSpriteExtraData"), 160 + CLASSES[stage_table[t]])

    def test_codes_no_boss_has_read_as_nothing_offered(self):
        self.put(flags=0x30, count=OFFER_EXT)  # extension with code 3
        self.assertEqual(self.call("MiniBossOfferedType")[0], 0)
        self.put(flags=0x00, count=OFFER_EXT)  # extension with nothing offered
        self.assertEqual(self.call("MiniBossOfferedType")[0], 0)

    def test_clearing_an_offer_keeps_the_history(self):
        h = self.harness
        history = defeated(GIOVANNI, GREEN) | 2
        for label in ("MiniBossClearOffer", "ForceVictoryRoadDoors"):
            self.put(flags=0xFF, count=history | OFFER_EXT)
            self.call(label)
            self.assertEqual(h.read8("wRogueFlagsBitfield"), 0x0F, label)
            self.assertEqual(h.read8("wMiniBossCount"), history, label)

    def test_normal_route_never_shares_the_bosss_map(self):
        """Two stages left, one of them the boss's: a single re-pick repeats it half the time."""
        h = self.harness
        stages = self.rom_list("RogueStageMapTable", 0xFF)
        left = (1 << stages.index(MAPS["ROUTE_1"])) | (1 << stages.index(MAPS["ROUTE_9"]))
        for _ in range(24):
            self.put(visited=((1 << NUM_STAGES) - 1) & ~left)
            h.write8("wRogueMap", MAPS["ROUTE_9"])
            self.call("MiniBossAssignDoors", A=RIVAL, B=MAPS["ROUTE_9"])
            doors = {h.read8("wLobbyDoor1StageMap"), h.read8("wLobbyDoor2StageMap")}
            self.assertEqual(doors, {MAPS["ROUTE_1"], MAPS["ROUTE_9"]})
        # The boss's map is the only stage left: it must still come back.
        self.put(visited=((1 << NUM_STAGES) - 1) & ~(1 << stages.index(MAPS["ROUTE_9"])))
        h.write8("wRogueMap", MAPS["ROUTE_9"])
        self.call("MiniBossAssignDoors", A=RIVAL, B=MAPS["ROUTE_9"])

    # -- wins ---------------------------------------------------------------

    def test_a_win_records_who_even_when_the_count_is_full(self):
        h = self.harness
        bosses = {"RIVAL_MINIBOSS": RIVAL, "GIOVANNI_MINIBOSS": GIOVANNI, "KARATE_MINIBOSS": KARATE}
        for name, t in bosses.items():
            for count in (0, 1, 2):
                self.put(count=count, flags=ACTIVE | 0x10)
                h.write8("wRoutesSinceSpecial", 3)
                h.write8("wTrainerClass", CLASSES[name])
                self.call("RecordMiniBossVictory")
                self.assertEqual(h.read8("wMiniBossCount"), defeated(t) | min(count + 1, 2), (name, count))
                self.assertEqual(self.call("MiniBossTypeWeight", C=t, E=0)[0], 0)
                if count < 2:
                    self.assertEqual(h.read8("wRoutesSinceSpecial"), 0)

    def test_other_wins_record_nothing(self):
        h = self.harness
        cases = [("YOUNGSTER", ACTIVE | 0x10, 1),        # an ordinary trainer on the boss's route
                 ("BLACKBELT", ACTIVE | 0x30, 1),        # the Dojo's own
                 ("GIOVANNI", ACTIVE | 0x20, 1),         # the gym leader class
                 ("RIVAL_MINIBOSS", 0x10, 1),            # offered, not entered
                 ("RIVAL_MINIBOSS", ACTIVE | 0x10, 0xFF)]  # Victory Road's own Rival
        for name, flags, badges in cases:
            self.put(count=defeated(GIOVANNI) | 1, flags=flags)
            h.write8("wObtainedBadges", badges)
            h.write8("wTrainerClass", CLASSES[name])
            self.call("RecordMiniBossVictory")
            self.assertEqual(h.read8("wMiniBossCount"), defeated(GIOVANNI) | 1, name)

    def test_policy_counts_wins_without_the_packed_bits(self):
        """Badge 3 is the first half's last route: one win there must satisfy the quota."""
        h = self.harness
        h.write8("wObtainedBadges", 0b111)
        wild_done = 1 << 3
        for packed in (0, defeated(RIVAL), defeated(*WEIGHTS) | OFFER_EXT):
            for count, wanted in ((0, 1), (1, 0)):
                self.put(count=packed | count)
                h.write8("wWildAreaState", wild_done)
                r = h.pyboy.register_file
                got = h.call_routine("SpecialEncounterPolicy", capture=lambda _: r.E)
                self.assertEqual(got & 1, wanted, (packed, count))


class MiniBossSourceTest(HarnessTestCase):
    def setUp(self):
        pass

    def tearDown(self):
        pass

    def test_nothing_reads_the_packed_count_unmasked(self):
        """Every reader of wMiniBossCount is one of the three files that know its packing, or a
        plain clear. A new one has to be added here on purpose."""
        users = {}
        for folder in ("custom_functions", "engine", "home", "scripts"):
            for path in (REPO_ROOT / folder).rglob("*.asm"):
                text = re.sub(r";.*", "", path.read_text(encoding="utf-8", errors="replace"))
                if "wMiniBossCount" in text:
                    users[path.name] = text
        self.assertEqual(set(users), {"miniboss.asm", "miniboss_stage.asm",
                                      "special_encounter_policy.asm", "endless.asm"})
        self.assertEqual(users["endless.asm"].count("wMiniBossCount"), 1)
        self.assertIn("ld [wMiniBossCount], a", users["endless.asm"])
