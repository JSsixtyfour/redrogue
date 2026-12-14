"""The Cup Lass resident's party (CUP_LASS_PLAN.md Phase 1, 2026-12-13).

ReadTrainer builds real parties, as the resident battle does: class LASS with
wMoneyMatchState's ACTIVE and NO_PAYOUT bits set (FacSuperNerdTalk's arming),
in rounds 3 and 6 (the two edges of her window: rounds 4 and 7 have no wild area) at HARD.

  - every species comes from her band's pool in PARTY_ROSTER.md and is fielded
    as drawn: never evolved, so never fully evolved for the run;
  - and under-evolved: another trainer's copy would already have evolved at its
    level (gen_movesets.trainer_evolve_level, the lint's mirror of the ROM rule);
  - every slot carries one of her TIER_CUP_LASS sets for that species, whatever
    its level (a set is not level-gated), with her origin id;
  - levels are the route's final trainer's (the PokeManiac's: FINAL_ROUTE_STEP);
  - she plays one AI tier above a Super Nerd fought in the same round, and her
    DVs meet that tier's floor;
  - a route Lass (resident bit clear) gets none of it.

Expectations are read from the roster doc and the generated movesets, never
written out here.
"""
from __future__ import annotations

import re
import sys
import unittest

from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import HarnessTestCase, REPO_ROOT

sys.path.insert(0, str(REPO_ROOT / "tools"))
sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
import gen_movesets  # noqa: E402
import gen_party_roster  # noqa: E402
import parse  # noqa: E402

MAX_CALLS = 8                         # ReadTrainer calls per boot (harness ceiling)
FORM_MASK = 0x60                      # MON_CATCH_RATE bits 5-6
ROUND = parse.load_round_constants()
R = ROUND["ROUND_BATTLES"]
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
ACTIVE = 1 << RAM["BIT_MONEY_MATCH_ACTIVE"]
NO_PAYOUT = 1 << RAM["BIT_MONEY_MATCH_NO_PAYOUT"]
FINAL_BIT = 1 << RAM["BIT_ROGUE_FINAL_TRAINER"]
DV_FLOOR = {1: 10, 2: 12, 3: 14}      # AIEnemyDVFloorTable, by tier
# Her 0-based band -> the doc band whose pool she draws (CupLassBandPools).
DOC_BAND = {0: 2, 1: 2, 2: 3, 3: 3}
# Round index (gyms beaten) for "round 3" and "round 6": her first and last rounds.
EDGE_ROUNDS = (2, 5)


def _final_route_levels(round_index: int) -> tuple[int, int]:
    """trainer_difficulty_settings' (min, max) for this round's final route
    trainer: the route range plus its level bonus (byte 6)."""
    text = (REPO_ROOT / "data/balance/trainer_levels.asm").read_text(encoding="utf-8")
    body = text.split("trainer_difficulty_settings:", 1)[1].split("trainer_difficulty_settings_gym:", 1)[0]
    values = [int(v, 0) for v in re.findall(r"^\s*db\s+(0x[0-9A-Fa-f]+|\d+)", body, re.M)]
    block = values[round_index * 11:(round_index + 1) * 11]
    return block[1] + block[6], block[1] + block[0] - 1 + block[6]


def _cup_sets() -> dict[str, list[tuple[list[str], int]]]:
    """{species: [(moves, origin id)]}: every record tools/gen_movesets.py tagged
    TIER_CUP_LASS (tag_cup_lass), with the origin label it keeps."""
    out: dict[str, list[tuple[list[str], int]]] = {}
    species = None
    text = (REPO_ROOT / "data/trainers/movesets.asm").read_text(encoding="utf-8")
    for line in text.splitlines():
        m = re.match(r"Moveset_(\w+)::", line)
        if m:
            species = m.group(1)
            continue
        m = re.match(r"\s*db (\w+), (\w+), (\w+), (\w+), ([\w |]+), (\d+), (\d+), (\d+)", line)
        if m and species and "TIER_CUP_LASS" in m.group(5):
            moves = [mv for mv in m.group(1, 2, 3, 4) if mv != "NO_MOVE"]
            out.setdefault(species, []).append((moves, int(m.group(6))))
    return out


def _only_hers() -> dict[str, list[tuple[list[str], int]]]:
    """The records emitted for her alone (`; cup lass`: TIER_CUP_LASS and nothing else)."""
    out: dict[str, list[tuple[list[str], int]]] = {}
    species = None
    text = (REPO_ROOT / "data/trainers/movesets.asm").read_text(encoding="utf-8")
    for line in text.splitlines():
        m = re.match(r"Moveset_(\w+)::", line)
        if m:
            species = m.group(1)
            continue
        m = re.match(r"\s*db (\w+), (\w+), (\w+), (\w+), TIER_CUP_LASS, (\d+), ", line)
        if m and species:
            out.setdefault(species, []).append(
                ([mv for mv in m.group(1, 2, 3, 4) if mv != "NO_MOVE"], int(m.group(5))))
    return out


class CupLassPartyTest(HarnessTestCase):
    @classmethod
    def setUpClass(cls):
        cls.classes = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
        names = gen_party_roster.Names()
        doc = gen_party_roster.read(gen_party_roster.DOC)
        chars = {c["prefix"]: c for c in gen_party_roster.parse_doc(doc, names)}
        cls.pools = {band: {sp for sp, _, _ in lists["Fod"]}
                     for band, lists in chars["CupLass"]["bands"].items()}
        cls.sets = _cup_sets()
        cls.graph = gen_party_roster.load_evolution_graph()
        cls.groups = gen_party_roster.load_rarity_groups()
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        cls.species_name = {}
        for name in gen_party_roster.load_species():
            if name in species:
                cls.species_name.setdefault(species[name], name)
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        cls.move_name = {v: k for k, v in moves.items() if k.isupper() and not k.startswith("NUM_")}

    def setUp(self) -> None:
        super().setUp()
        self.harness.boot_fight2(seed=1)
        self.harness.set_difficulty("HARD")
        self.calls = 0

    def _build(self, trainer_class: str, count: int, resident: bool):
        """ReadTrainer as the battle would; returns (party, wAITier, final bit)."""
        h = self.harness
        self.calls += 1
        self.assertLessEqual(self.calls, MAX_CALLS, "past the harness's per-boot call ceiling")
        h.write8("wRogueFlagsBitfield",
                 h.read8("wRogueFlagsBitfield") & ~(1 << RAM["BIT_WITCH_ACCEPTED"]) & 0xFF)
        h.write8("wLinkState", 0)
        h.write8("wEndlessDepth", 0)
        h.write8("wBattleCount", count)
        h.write8("wTrainerClass", self.classes[trainer_class])
        h.write8("wTrainerNo", 1)
        h.write8("wMoneyMatchState", (ACTIVE | NO_PAYOUT) if resident else 0)
        h.write8("wAITier", 0)        # InitBattleVariables' zeroing
        h.call_routine("ReadTrainer", limit=60000)
        stride = h.address("wEnemyMon2") - h.address("wEnemyMon1")
        party = []
        for slot in range(h.read8("wEnemyPartyCount")):
            at = slot * stride
            party.append({
                "species": self.species_name[h.read8("wEnemyMon1", offset=at)],
                "form": (h.read8("wEnemyMon1CatchRate", offset=at) & FORM_MASK) >> 5,
                "level": h.read8("wEnemyMon1Level", offset=at),
                "moves": [self.move_name[m] for m in h.read_bytes("wEnemyMon1Moves", 4, offset=at) if m],
                "dvs": h.read_bytes("wEnemyMon1DVs", 2, offset=at),
                "origin": h.read8("wEnemyMoveOrigins", offset=slot),
            })
        tier = h.read8("wAITier")
        final = bool(h.read8("wRogueFlagsBitfield") & FINAL_BIT)
        h.write8("wMoneyMatchState", 0)
        return party, tier, final

    def test_party_at_both_edges(self) -> None:
        for round_index in EDGE_ROUNDS:
            count = round_index * R + RAM["MONEY_MATCH_STEP"]
            pool = self.pools[DOC_BAND[min(round_index // 2, 3)]]
            lo, hi = _final_route_levels(round_index)
            for attempt in range(3):          # three draws per edge
                party, _, _ = self._build("LASS", count, resident=True)
                with self.subTest(round=round_index + 1, attempt=attempt):
                    self.assertTrue(party, "no party built")
                    for mon in party:
                        sp = mon["species"]
                        self.assertIn(sp, pool, "{} is not in her band pool".format(sp))
                        self.assertEqual(mon["form"], 0, "{} rolled a form".format(sp))
                        self.assertTrue(any(self.groups.get(t) == "kanto"
                                            for t in self.graph.get(sp, [])),
                                        "{} is fully evolved in a Kanto run".format(sp))
                        self.assertIn((mon["moves"], mon["origin"]), self.sets.get(sp, []),
                                      "{} L{} moves {} are not one of her sets".format(
                                          sp, mon["level"], mon["moves"]))
                        self.assertLessEqual(gen_movesets.trainer_evolve_level(sp), mon["level"],
                                             "{} L{} is not under-evolved".format(sp, mon["level"]))
                        self.assertTrue(lo <= mon["level"] <= hi,
                                        "{} L{} outside the final route step's {}-{}".format(
                                            sp, mon["level"], lo, hi))

    def test_one_tier_up_with_its_dv_floor(self) -> None:
        for round_index in EDGE_ROUNDS:
            count = round_index * R + RAM["MONEY_MATCH_STEP"]
            _, nerd_tier, nerd_final = self._build("SUPER_NERD", count, resident=True)
            party, lass_tier, lass_final = self._build("LASS", count, resident=True)
            with self.subTest(round=round_index + 1):
                self.assertFalse(nerd_final, "the Super Nerd should not be a final trainer")
                self.assertTrue(lass_final, "her tier bit was not set")
                self.assertGreater(nerd_tier, 0, "the Super Nerd's tier was never resolved")
                self.assertEqual(lass_tier, nerd_tier + 1, "not one tier above the Super Nerd")
                floor = DV_FLOOR[lass_tier - 1]
                for mon in party:
                    nibbles = [b >> 4 for b in mon["dvs"]] + [b & 15 for b in mon["dvs"]]
                    self.assertGreaterEqual(min(nibbles), floor,
                                            "{} DVs {} under the T{} floor".format(
                                                mon["species"], mon["dvs"], lass_tier - 1))

    def _roll_hits(self, round_index: int, samples: int, difficulty: str = "HARD") -> int:
        """How many of `samples` CupLassRollOdds calls (every resident roll) say
        "hers", each from one reloaded baseline with the RNG seeded afresh."""
        import io
        h = self.harness
        if not hasattr(self, "_baseline"):
            h.park_before_hijack()
            self._baseline = io.BytesIO()
            h.save_state(self._baseline)
        hits = 0
        for i in range(samples):
            self._baseline.seek(0)
            h.load_state(self._baseline)
            h.seed_rng((i * 7 + 1, (i * 13) ^ 0xA5, round_index, 1))
            h.set_difficulty(difficulty)
            h.write8("wEndlessDepth", 0)
            h.write8("wBattleCount", round_index * R + 1)
            hits += h.call_routine("CupLassRollOdds",
                                   capture=lambda hh: bool(hh.pyboy.register_file.F & 0x10))
        return hits

    def test_spawn_roll_only_in_her_rounds(self) -> None:
        """Never outside rounds CUP_LASS_FIRST_ROUND..LAST_ROUND, about
        CUP_LASS_ODDS/256 inside (Hard)."""
        first, last = RAM["CUP_LASS_FIRST_ROUND"], RAM["CUP_LASS_LAST_ROUND"]
        hits = {}
        for round_index in range(0, ROUND["LAST_ROUND"] + 1):
            inside = first <= round_index <= last
            hits[round_index] = self._roll_hits(round_index, 64 if inside else 16)
            with self.subTest(round=round_index + 1):
                if not inside:
                    self.assertEqual(hits[round_index], 0, "she rolled outside her rounds")
        rate = sum(hits[r] for r in range(first, last + 1)) / (64 * (last - first + 1))
        expected = RAM["CUP_LASS_ODDS"] / 256
        self.assertTrue(expected - 0.08 <= rate <= expected + 0.08,
                        f"rate {rate:.2f} in her rounds, odds {expected:.2f}: {hits}")

    def test_spawn_roll_only_on_normal_and_harder(self) -> None:
        """Not on Easy or Very Easy (user, 2026-12-13); Normal, Hard and Very
        Hard all roll her, in a round of her window."""
        round_index = RAM["CUP_LASS_FIRST_ROUND"] + 1
        for difficulty, allowed in (("VERY_EASY", False), ("EASY", False), ("NORMAL", True),
                                    ("HARD", True), ("VERY_HARD", True)):
            hits = self._roll_hits(round_index, 64, difficulty)
            with self.subTest(difficulty=difficulty):
                if allowed:
                    self.assertGreater(hits, 0, "she never rolled")
                else:
                    self.assertEqual(hits, 0, "she rolled on an easy setting")

    def test_route_lass_is_untouched(self) -> None:
        count = EDGE_ROUNDS[0] * R + RAM["MONEY_MATCH_STEP"]
        for attempt in range(3):
            party, _, final = self._build("LASS", count, resident=False)
            with self.subTest(attempt=attempt):
                self.assertFalse(final, "a route Lass got the tier bit")
                only_hers = {(sp, tuple(mv), og) for sp, recs in _only_hers().items() for mv, og in recs}
                self.assertFalse(any((m["species"], tuple(m["moves"]), m["origin"]) in only_hers
                                     for m in party), "a route Lass drew a set emitted for her alone")


import test_facility_subroom as tfs  # noqa: E402  (a module, so its classes are not collected here)

SPRITES = parse_rgbds_constants(REPO_ROOT / "constants/sprite_constants.asm")
ITEMS = parse_rgbds_constants(REPO_ROOT / "constants/item_constants.asm")
CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
LASS_BIT = 1 << parse_rgbds_constants(REPO_ROOT / "constants/cave_ladder_site_constants.asm")["BIT_CAVESUB_LASS"]
PRIZES = {ITEMS[n] for n in ("HP_UP", "PROTEIN", "IRON", "CARBOS", "CALCIUM", "PP_UP")}


class CupLassFacilityResidentTest(tfs.FacilitySuperNerdTest):
    """Step 2, end to end in a real Facility subroom in round 3, with her roll
    forced at PFacPreload (the odds are CUP_LASS_ODDS): her picture on the
    FIRST entry, a NO that starts nothing, a YES that fights a LASS at the
    final route step, and one of her six prizes."""

    test_generated_files_are_current = None
    test_pad_leads_to_the_room_and_back = None
    test_ball_gives_an_item_and_stays_picked_up = None
    test_decline_then_win_then_prize_and_after_line = None
    BATTLE_COUNT = RAM["CUP_LASS_FIRST_ROUND"] * R + 3

    def setUp(self) -> None:
        super().setUp()
        h = self.h

        def force(_context) -> None:     # SRAM is open on the Facility's bank here
            address = h.address("sProcFacilityItemGot")
            h.pyboy.memory[address] |= LASS_BIT

        h.register_hook("CupLassRollFacility", force)

    def test_she_offers_fights_and_pays(self) -> None:
        h = self.h
        piece = self.enter_subroom()
        flags = h.read_sram_bytes("sProcFacilityItemGot", 1)[0]
        self.assertTrue(flags & LASS_BIT, "the forced roll did not stick")
        self.assertEqual(h.read8("wSprite01StateData1"), SPRITES["SPRITE_COOLTRAINER_F"],
                         "first entry: the Super Nerd's object does not wear her picture")
        nx, ny = piece["nerd"]
        self.walk_to(piece, (nx, ny + 1))

        self.talk_up()                   # NO: B answers the prompt
        for _ in range(16):
            h.tap("b", frames=8)
            h.tick(20)
        self.assertEqual(h.read8("hIsInBattle"), 0, "declining started a battle")
        self.assertEqual(h.read8("wMoneyMatchState"), 0)

        seen = {"step": [], "class": [], "prize": []}

        def ko(_context) -> None:
            h.write8("wEnemyMonHP", 0)
            h.write8("wEnemyMonHP", 0, offset=1)

        def no_exp(_context) -> None:
            h.write8("wPartyGainExpFlags", 0)

        def step(_context) -> None:
            seen["step"].append(h.pyboy.register_file.A)
            seen["class"].append(h.read8("wTrainerClass"))

        def prize(_context) -> None:
            seen["prize"].append(h.pyboy.register_file.B)

        hooks = (("MainInBattleLoop", ko), ("GainExperience", no_exp),
                 ("GetRandRoster.stepReady", step), ("GiveItem", prize))
        for label, callback in hooks:
            h.register_hook(label, callback)
        try:
            self.talk_up()
            for _ in range(40):
                if h.read8("hIsInBattle"):
                    break
                h.tap("a", frames=8)
                h.tick(20)
            self.assertTrue(h.read8("hIsInBattle"), "YES did not start the battle")
            for _ in range(200):
                if not h.read8("hIsInBattle") and seen["prize"] and h.read8("wSafariZoneGateCurScript") == 0:
                    break
                h.tap("b", frames=8)
                h.tick(20)
            for _ in range(20):          # the prize box
                h.tap("b", frames=8)
                h.tick(20)
            h.tick(120)
        finally:
            for label, callback in reversed(hooks):
                h.unregister_hook(label, callback)

        self.assertEqual(h.read8("hIsInBattle"), 0, "the battle never ended")
        self.assertEqual(seen["class"], [CLASSES["LASS"]], "she did not fight as a LASS")
        self.assertEqual(seen["step"], [ROUND["FINAL_ROUTE_STEP"]], "not at PokeManiac levels")
        self.assertEqual(len(seen["prize"]), 1, "no prize, or more than one")
        self.assertIn(seen["prize"][0], PRIZES, "the prize is not one of her six")
        self.assertEqual(h.read8("wMoneyMatchState"), 0, "state byte leaked past the battle")
        flags = h.read_sram_bytes("sProcFacilityItemGot", 1)[0]
        self.assertTrue(flags & 1, "the win was not recorded")
        self.assertTrue(flags & 2, "the prize was not handed over")


import test_cave_subroom as tcs  # noqa: E402
import test_cave_deep_floor as tcd  # noqa: E402


class CupLassCaveSubroomTest(tcs.CaveSubroomResidentTest):
    """The cave subroom with her in the Super Nerd's object (state forced before
    the subroom's first load): her picture there, then the parent's whole
    decline / fight / prize / after-line run as kind "lass"."""

    test_ball_gives_an_item = test_gambler = test_super_nerd = None
    test_pokemaniac_gives_one_of_his_pokemon = None
    test_pokemaniac_with_a_full_party_sends_it_to_the_box = None

    def test_she_stands_in_the_subroom_and_pays_out(self) -> None:
        h = self.h
        self.enter_subroom_as("lass", 0)
        seen = []                        # after the boot, whose new game gives items too
        h.register_hook("GiveItem", lambda _c: seen.append(h.pyboy.register_file.B))
        # CAVESUB_SLOT_SUPER_NERD (constants/cave_ladder_site_constants.asm) is 2.
        self.assertEqual(h.read8("wSprite02StateData1"), SPRITES["SPRITE_COOLTRAINER_F"],
                         "first entry: the Super Nerd's object does not wear her picture")
        self.fight_and_win("lass")
        self.assertEqual(len(seen), 1, f"items given: {seen}")
        self.assertIn(seen[0], PRIZES, "the prize is not one of her six")


class CupLassCaveFallbackTest(tcs.CaveResidentFallbackTest):
    """Cave 1's own fallback spot (CaveFallbackPatchSprites): her picture."""

    RESIDENT = tcs.NERD | tcs.LASS
    PICTURE = "SPRITE_COOLTRAINER_F"


class CupLassCaveFloor2Test(tcd.CaveDeepFloorTest):
    """A deep cave's floor 2: its resident forced to the Super Nerd, her roll
    forced in CupLassRollCaveFloor2 (CAVE_DEEP_FLAGS bit 1). On floor 2's FIRST
    load the resident wears her picture (CaveDeepPatchSprites), and the one-time
    settle copies her into CAVESUB_STATE (CupLassSettleFloor2)."""

    def test_floor_2_resident_is_her(self) -> None:
        h = self.h

        def nerd(_context) -> None:
            h.pyboy.register_file.B = 1 << 2          # CAVE_DEEP_SUPER_NERD << SHIFT

        def lass(_context) -> None:                    # SRAM open, bank 1 selected
            h.pyboy.memory[h.address("sProcFacilityGenScratch") + tcd.FLAGS_OFFSET] |= 2

        h.register_hook("CaveDeepGenerateFloor2.resident", nerd)
        h.register_hook("CupLassRollCaveFloor2.close", lass)
        self.deep_cave()
        self.ladder_warp(2, 0)
        h.tick(60)
        self.assertTrue(self.h.read_sram_bytes("sProcFacilityGenScratch", tcd.FLAGS_OFFSET + 1,
                                               bank=1)[tcd.FLAGS_OFFSET] & 2, "the forced roll did not stick")
        self.assertEqual(h.read8("wSprite09StateData1"), SPRITES["SPRITE_COOLTRAINER_F"],
                         "floor 2's first load: the resident does not wear her picture")
        state = h.read_sram_bytes("sProcCaveStagingBuffer", tcd.TAIL + 3, bank=0)[tcd.TAIL + 2]
        self.assertEqual(state & (tcs.NERD | tcs.MANIAC | tcs.LASS), tcs.NERD | tcs.LASS,
                         f"CAVESUB_STATE {state:02x}: not her in the Super Nerd's object")


# Only her test: the parent's are not repeated here.
for _name in dir(tcd.CaveDeepFloorTest):
    if _name.startswith("test_"):
        setattr(CupLassCaveFloor2Test, _name, None)


if __name__ == "__main__":
    unittest.main()
