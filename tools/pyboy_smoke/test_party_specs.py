"""Runtime checks for the Phase 2 party spec system (RogueBuildParty).

A clean link proves nothing here: this is ~800 lines of new hand-written
assembly full of hl/bc juggling across farcalls, in a project whose most
repeated bug class is exactly that. These tests drive the real routine in the
real ROM and read the resulting enemy party out of WRAM.

The specs under test are in data/trainers/party_specs.asm:

  FalknerSpec2  3 mons, base level 13 step +1, POOL_FALKNER, MIX_GYM_EARLY,
                NO_DUPES | ACE_LAST, and a slot 2 override pinning PIDGEOT at
                level 17 with four explicit moves
  FalknerSpec3  the same pool and mix with ALLOW_UBER and no overrides

Until 2026-09-29 these were Falkner's round 1 B and C variants, reached through
ReadTrainer. The gym 1 authored hole is gone and every round is banded now, so
no (class, wTrainerNo) reaches them: they are test fixtures, built through
RogueBuildPartyFromSpecPtr with wPartyGenSpecPtr written by hand. Phase 3 also removed FalknerPool's
MEWTWO, which was only ever a fixture for test_uber_filter_reads_the_spec_flag -
and that test never read the pool, it writes wCurPartySpecies itself.

⚠ HARNESS LIMIT, MEASURED, NOT GUESSED. `call_routine("ReadTrainer")` cannot be
invoked more than roughly ten times per boot: somewhere between build 10 and
build 40 the machine corrupts - SP ends up in echo RAM and WRAM fills with the
$39/$00 pair Bankswitch pushes. It is NOT caused by this feature. The control
experiment is BROCK, which has no party spec at all and therefore runs the
original authored path: it dies at build 16 just the same. So the loops below
are capped at 8 builds, and anything needing more statistical power than that is
asserted deterministically instead - see test_uber_filter_reads_the_spec_flag,
which drives the filter predicate directly rather than sampling draws.
"""
import io
import re

from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import HarnessTestCase, REPO_ROOT

# Keep well under the harness's repeated-invocation ceiling described above.
MAX_BUILDS = 8

# All rank F (see data/moves/move_ranks.asm), so a "replace the weakest chosen
# move" test that uses all four has a tied lowest rank and must deterministically
# pick the FIRST slot - exercising the tie-break rather than avoiding it.
NO_SLEEP_MOVES = ["TACKLE", "SCRATCH", "GROWL", "TAIL_WHIP"]
# Every move in this tree whose MoveFlagsByID row has MOVEFLAG_SLEEP (bit 0 in
# THIS tree's numbering - see tools/reorder_move_ranks.py) set. Confirmed by
# reading the generated table directly, not assumed from the corpus.
SLEEP_FLAGGED_MOVE = "HYPNOSIS"
ALREADY_SLEEP_FLAGGED_MOVE = "SPORE"


def _mix_id(name):
    return parse_rgbds_constants(REPO_ROOT / "data/trainers/party_specs.asm")[name]


def _balance(name):
    return parse_rgbds_constants(
        REPO_ROOT / "constants/balance_constants.asm",
        parse_rgbds_constants(REPO_ROOT / "constants/round_constants.asm"))[name]

# FalknerPool's Kanto run, in data/trainers/pools.asm order. Only this run is
# eligible on a fresh save: RogueGetActiveGroupMask enables Johto only after a
# champion win, so the Johto entries must be unreachable here.
FALKNER_KANTO_RUN = [
    "PIDGEY", "PIDGEOTTO", "PIDGEOT", "SPEAROW", "FEAROW", "DODUO", "DODRIO",
    "ZUBAT", "GOLBAT", "FARFETCHD", "AERODACTYL", "ARTICUNO",
]
FALKNER_JOHTO_RUN = [
    "HOOTHOOT", "NOCTOWL", "CROBAT", "MURKROW", "SKARMORY", "YANMA", "GLIGAR",
]
ACE_MOVES = ["WING_ATTACK", "SAND_ATTACK", "QUICK_ATTACK", "AGILITY"]


class PartySpecSmokeTest(HarnessTestCase):
    def _build(self, spec_label):
        """Build the fixture spec at `spec_label` as FALKNER; return (count, species).

        RogueBuildPartyFromSpecPtr skips PartyGenFindSpec, so the party reset
        ReadTrainer does first is done here by hand.
        """
        h = self.harness
        assert h is not None
        classes = parse_trainer_class_indexes(
            REPO_ROOT / "constants/trainer_constants.asm"
        )
        h.write8("wTrainerClass", classes["FALKNER"])
        h.write8("wTrainerNo", 1)
        spec = h.address(spec_label)
        h.write8("wPartyGenSpecPtr", spec & 0xFF)
        h.write8("wPartyGenSpecPtr", spec >> 8, offset=1)
        h.write8("wEnemyPartyCount", 0)
        h.write8("wEnemyPartySpecies", 0xFF)
        h.call_routine("RogueBuildPartyFromSpecPtr", limit=4000)
        count = h.read8("wEnemyPartyCount")
        return count, h.read_bytes("wEnemyPartySpecies", count + 1)

    def _build_many(self, n=MAX_BUILDS, trainer_no="FalknerSpec2"):
        """Build the same spec n times after ONE boot.

        Each ReadTrainer call advances the RNG on its own, so repeated builds
        sample different draws. See the harness-limit note at module level for
        why n is small.
        """
        assert n <= MAX_BUILDS, "see the harness-limit note at module level"
        return [self._build(trainer_no) for _ in range(n)]

    def test_spec_and_authored_team_coexist_on_one_class(self):
        """A wTrainerNo past a class's spec list keeps the authored path.

        This is the migration property: a class may carry specs for some
        wTrainerNo values and authored teams for the rest. GIOVANNI is the live
        case since the gym 1 hole went away (2026-09-29): his spec list is 24
        long, GiovanniData holds 27, and 25-27 are the Rocket Hideout, Silph Co.
        and Viridian teams, reached through the authored path.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        classes = parse_trainer_class_indexes(
            REPO_ROOT / "constants/trainer_constants.asm"
        )

        def read_trainer(trainer_no):
            h.write8("wTrainerClass", classes["GIOVANNI"])
            h.write8("wTrainerNo", trainer_no)
            h.call_routine("ReadTrainer", limit=4000)
            count = h.read8("wEnemyPartyCount")
            return count, h.read_bytes("wEnemyPartySpecies", count + 1)

        # wTrainerNo 25: past the list. Must be the authored Rocket Hideout team.
        count, party = read_trainer(25)
        self.assertEqual(count, 3)
        self.assertEqual(
            party,
            [species[s] for s in ("ONIX", "RHYHORN", "KANGASKHAN")] + [0xFF],
        )

        # wTrainerNo 1: a spec now (no hole). Gym 1 is two mons.
        count, party = read_trainer(1)
        self.assertEqual(count, 2)
        self.assertEqual(party[2], 0xFF)

    def test_pool_rolls_stay_inside_the_active_group_run(self):
        """Slots without an override roll only from the pool's Kanto run.

        The three-run layout is indexed by "total the ACTIVE runs, roll inside
        that total, then walk the runs advancing the list offset past inactive
        ones too". Conflating those two would return a Johto species on a fresh
        save, where Johto is locked until a champion win.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        kanto = {species[s] for s in FALKNER_KANTO_RUN}
        johto = {species[s] for s in FALKNER_JOHTO_RUN}

        seen = set()
        for build, (count, party) in enumerate(self._build_many()):
            self.assertEqual(count, 3)
            for slot in (0, 1):
                self.assertIn(
                    party[slot], kanto,
                    f"build {build} slot {slot} rolled {party[slot]}, which is "
                    "not in the pool's Kanto run",
                )
                self.assertNotIn(party[slot], johto)
                seen.add(party[slot])

        # A stuck roller that always returned entry 0 would satisfy every
        # assertion above, so require the draw to actually move around.
        self.assertGreater(
            len(seen), 2,
            f"only {len(seen)} distinct species across {MAX_BUILDS} builds; the "
            "pool draw looks stuck rather than random",
        )

    def test_roster_family_lookup(self):
        import sys
        sys.path.insert(0, str(REPO_ROOT / "tools"))
        try:
            from balance import parse
        finally:
            sys.path.pop(0)
        h = self.harness
        species = parse.load_species()
        families = parse.trainer_families(species)
        start = (h.symbols.bank("TrainerFamilies") - 1) * 0x4000 + h.address("TrainerFamilies")
        rom = h.rom_path.read_bytes()
        for name, mon in species.items():
            self.assertEqual(rom[start + mon.internal_id], families[name], name)

        h.boot_fight2(seed=1)
        used = []
        h.register_hook("TrainerFamilyUsed.used", lambda ctx: used.append(True))
        h.write8("wEnemyPartyCount", 1)
        h.write8("wEnemyPartySpecies", species["DRATINI"].internal_id)
        for name in ("DRAGONAIR", "DRAGONITE", "MAGIKARP"):
            used.clear()
            h.write8("wCurPartySpecies", species[name].internal_id)
            h.call_routine("RosterSpeciesAlreadyUsed", limit=600)
            self.assertEqual(bool(used), name != "MAGIKARP")

    def test_family_filter(self):
        h = self.harness
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        verdict = []
        h.register_hook("PartyGenPoolCandidateOk.accept", lambda ctx: verdict.append(True))
        h.register_hook("PartyGenPoolCandidateOk.reject", lambda ctx: verdict.append(False))
        ptr = h.address("FalknerSpec2")
        h.write8("wPartyGenSpecPtr", ptr & 255)
        h.write8("wPartyGenSpecPtr", ptr >> 8, offset=1)
        h.write8("wPartyGenSlot", 0)
        for built, draw, expected in (
            ("DRATINI", "DRAGONAIR", False), ("DRAGONITE", "DRATINI", False),
            ("VAPOREON", "JOLTEON", False), ("DRATINI", "SPEAROW", True),
            ("DRATINI", "PIDGEY", False),  # pinned Pidgeot
        ):
            for reserved in (False, True):
                verdict.clear()
                h.write8("wEnemyPartyCount", int(not reserved))
                h.write8("wEnemyPartySpecies", species[built])
                h.write8("wPartyGenAceSpecies", species[built] if reserved else 0)
                h.write8("wCurPartySpecies", species[draw])
                h.call_routine("PartyGenPoolCandidateOk", limit=600)
                self.assertEqual(verdict, [expected], (built, draw, reserved))

    def test_no_dupes_flag_is_honoured(self):
        """NO_DUPES must also see species PINNED by a not-yet-built slot.

        Slots build in order, so when slots 0 and 1 roll, the party is still
        empty and the pinned PIDGEOT ace does not exist yet. A dupe check that
        only looked at wEnemyPartySpecies would let slot 0 roll PIDGEOT and
        produce a team with two of them - which is exactly what this test caught
        on its first run.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        for build, (count, party) in enumerate(self._build_many()):
            rolled = party[:count]
            self.assertEqual(
                len(set(rolled)), len(rolled),
                f"build {build} produced {rolled}, a duplicate species despite "
                "BIT_PSPEC_NO_DUPES",
            )

    def test_explicit_slot_moves_are_written_with_correct_pp(self):
        """The ace's four moves come from the override, each with real PP.

        PP matters as much as the move ids: WriteMonMoves already set PP for the
        moves IT chose, so an override that rewrites the moves and not the PP
        leaves a mon holding Agility on Wing Attack's PP - or 0 PP in a slot the
        vanilla walk had left empty.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        self._build("FalknerSpec2")

        # The ace is slot 2. The struct stride comes from the built symbol table
        # rather than a hardcoded 44, so it cannot rot if the party struct ever
        # changes width.
        stride = h.address("wEnemyMon2") - h.address("wEnemyMon1")
        self.assertEqual(
            h.read_bytes("wEnemyMon1Moves", 4, offset=2 * stride),
            [moves[m] for m in ACE_MOVES],
        )
        for move, pp in zip(ACE_MOVES, h.read_bytes("wEnemyMon1PP", 4, offset=2 * stride)):
            with self.subTest(move=move):
                self.assertGreater(
                    pp, 0,
                    f"{move} was written with 0 PP; the override rewrote the "
                    "move ids without rewriting PP",
                )

    def test_uber_filter_reads_the_spec_flag(self):
        """BIT_PSPEC_ALLOW_UBER, tested deterministically and in both directions.

        Sampling draws cannot test this within the harness's ~10-invocation
        ceiling: MEWTWO is 1 of 13 eligible pool entries, so 8 builds would flake
        outright. So the filter predicate is driven directly instead -
        PartyGenPoolCandidateOk reads wCurPartySpecies plus the spec at
        wPartyGenSpecPtr and answers in the carry flag.

        The verdict is observed by hooking the routine's own .accept and .reject
        labels rather than by reading the carry flag afterwards. That is not a
        stylistic choice: call_routine's return trampoline RESTORES every saved
        register including F (harness.py, `for name, value in
        saved_registers.items()`), so a callee's flags are discarded by design
        and a post-call carry read silently reports the CALLER's flags. A first
        attempt did exactly that and reported "rejected" for all three cases.

        Three cases, which together pin the behaviour down:
          MEWTWO  + FalknerSpec2 (no flag)   -> rejected
          MEWTWO  + FalknerSpec3 (flag set)  -> accepted
          ARTICUNO+ FalknerSpec2 (no flag)   -> accepted, because it is
                    KantoMasterball (KantoUltraball before 2026-09-28), NOT KantoUber. Measured in
                    engine/pokemon/rarity.asm: RARITY_TIER_UBER in this tree is
                    exactly {MEW, MEWTWO}, so the legendary BIRDS are not
                    covered. That is why the flag is not called ALLOW_LEGEND -
                    see its note in constants/party_spec_constants.asm - and
                    this case fails if anyone later widens it to match the
                    friendlier name.

        A filter that always rejected and one that always accepted each satisfy
        some of these, so all three are needed.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")

        verdict = []
        h.register_hook("PartyGenPoolCandidateOk.accept",
                        lambda ctx: verdict.append(True))
        h.register_hook("PartyGenPoolCandidateOk.reject",
                        lambda ctx: verdict.append(False))

        for spec_label, mon, expected in (
            ("FalknerSpec2", "MEWTWO", False),
            ("FalknerSpec3", "MEWTWO", True),
            ("FalknerSpec2", "ARTICUNO", True),
        ):
            with self.subTest(spec=spec_label, mon=mon):
                verdict.clear()
                spec_addr = h.address(spec_label)
                h.write8("wPartyGenSpecPtr", spec_addr & 0xFF)
                h.write8("wPartyGenSpecPtr", spec_addr >> 8, offset=1)
                # Slot 0, so PartyGenFindOverrideForSlot finds nothing on either
                # spec and only the flag-driven filters run.
                h.write8("wPartyGenSlot", 0)
                h.write8("wEnemyPartyCount", 0)
                h.write8("wCurPartySpecies", species[mon])
                h.call_routine("PartyGenPoolCandidateOk", limit=600)
                self.assertEqual(
                    len(verdict), 1,
                    f"expected exactly one verdict, got {verdict}",
                )
                self.assertEqual(
                    verdict[0], expected,
                    f"{mon} with {spec_label} was "
                    f"{'accepted' if verdict[0] else 'rejected'}; expected "
                    f"{'accepted' if expected else 'rejected'}",
                )

    def _type_demand_spec(self, demanded_type):
        """A synthetic spec in wEnemyMon2's struct: a zeroed 6-byte header, then
        one slot-0 override demanding `demanded_type`. No shipping spec uses
        BIT_POVR_TYPE yet, so the mechanism is exercised directly, the same
        isolation style as the uber test above."""
        h = self.harness
        povr = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
        body = [0] * 6 + [0, 1 << povr["BIT_POVR_TYPE"], demanded_type, povr["PARTY_SPEC_OVERRIDES_END"]]
        for i, value in enumerate(body):
            h.write8("wEnemyMon2", value, offset=i)
        addr = h.address("wEnemyMon2")
        h.write8("wPartyGenSpecPtr", addr & 0xFF)
        h.write8("wPartyGenSpecPtr", addr >> 8, offset=1)
        h.write8("wPartyGenSlot", 0)
        h.write8("wEnemyPartyCount", 0)

    def test_type_demand_judges_the_entrys_form(self):
        """BIT_POVR_TYPE judges a pool entry by the form it PINS (2026-10-17).

        It used to read every entry as its base species, so an Alolan Vulpix
        entry passed a Fire demand and failed an Ice one. A rolled spec
        (POOL_FORM_ROLL) is still judged as the base species here; its form is
        re-checked once resolved (next test).
        """
        h = self.harness
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        types = parse_rgbds_constants(REPO_ROOT / "constants/type_constants.asm")
        povr = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
        verdict = []
        h.register_hook("PartyGenPoolCandidateOk.accept", lambda ctx: verdict.append(True))
        h.register_hook("PartyGenPoolCandidateOk.reject", lambda ctx: verdict.append(False))
        cases = (
            (povr["POOL_FORM_ROLL"], "FIRE", True),
            (povr["POOL_FORM_BASE"], "ICE", False),
            (1, "FIRE", False),                          # Alolan Vulpix is Ice
            (1, "ICE", True),
            ((1 << povr["POOL_FORM_KEEP_BIT"]) | 1, "ICE", True),  # an ace pin, as pool_ace writes it
        )
        for spec, wanted, expected in cases:
            with self.subTest(spec=spec, type=wanted):
                verdict.clear()
                self._type_demand_spec(types[wanted])
                h.write8("wCurPartySpecies", species["VULPIX"])
                h.write8("wSpawnForm", spec)
                h.call_routine("PartyGenPoolCandidateOk", limit=600)
                self.assertEqual(verdict, [expected])

    def test_type_demand_drops_a_resolved_form_that_loses_the_type(self):
        """PartyGenTypeDemandKeepsForm: Espeon is JOLTEON form 1 and Psychic, so a
        slot demanding Electric fields plain Jolteon instead, and one demanding
        Psychic keeps the form."""
        h = self.harness
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        types = parse_rgbds_constants(REPO_ROOT / "constants/type_constants.asm")
        for wanted, form_after in (("ELECTRIC", 0), ("PSYCHIC_TYPE", 1)):
            with self.subTest(type=wanted):
                self._type_demand_spec(types[wanted])
                h.write8("wCurPartySpecies", species["JOLTEON"])
                h.write8("wSpawnForm", 1)
                h.call_routine("PartyGenTypeDemandKeepsForm", limit=600)
                self.assertEqual(h.read8("wSpawnForm"), form_after)


class RequireFlagsSmokeTest(HarnessTestCase):
    """PartyGenApplyRequireFlags, driven directly rather than through a full
    ReadTrainer build.

    No shipping spec uses a nonzero require_flags mask yet (MIX_ELITE has one,
    MOVEFLAG_SLEEP, but nothing is wired to it until a later phase), so these
    point wPartyGenSpecPtr at a synthetic 6-byte header written into
    wEnemyMon2's struct - unused scratch in a test that sets wEnemyPartyCount
    to 1, since PartyGenSpecHeader just returns wPartyGenSpecPtr verbatim and
    does not care whether it points into ROM or WRAM. Only the header's mix_id
    byte (offset 4) is read by anything this routine touches.

    This is the same isolation-testing style as test_uber_filter_reads_the_
    spec_flag above: the mechanism is exercised directly because no production
    data exercises it yet, and because the four-way branch (already satisfied,
    empty slot wins, weakest real move replaced, no legal candidate) needs
    exact control over both the chosen moves and the candidate space to pin
    down deterministically.
    """

    MIX_ID_OFFSET = 4

    def _set_synthetic_header(self, mix_id):
        h = self.harness
        assert h is not None
        header_addr = h.address("wEnemyMon2")
        for i in range(6):
            h.write8("wEnemyMon2", mix_id if i == self.MIX_ID_OFFSET else 0, offset=i)
        h.write8("wPartyGenSpecPtr", header_addr & 0xFF)
        h.write8("wPartyGenSpecPtr", header_addr >> 8, offset=1)

    def _setup(self, mix_id, moves, candidates):
        """One mon (wEnemyMon1) with `moves` written into its 4 move slots,
        and `candidates` available as the level-up candidate segment. The TM
        segment is left empty (wPartyGenTMCount = 0) - these tests only need
        one candidate segment to pin the behaviour down."""
        h = self.harness
        assert h is not None
        move_ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        self._set_synthetic_header(mix_id)
        h.write8("wEnemyPartyCount", 1)
        # Phase 5 made PartyGenSlotMonMoves index by wPartyGenSlot instead of
        # wEnemyPartyCount - 1, so "the mon under test" is now slot 0 because
        # this says so, not because the party happens to hold one mon.
        h.write8("wPartyGenSlot", 0)
        for i, name in enumerate(moves):
            h.write8("wEnemyMon1Moves", move_ids[name] if name else 0, offset=i)
        h.write8("wPartyGenCandidateCount", len(candidates))
        for i, name in enumerate(candidates):
            h.write8("wPartyGenCandidates", move_ids[name], offset=i)
        h.write8("wPartyGenTMCount", 0)
        return move_ids

    def _run(self):
        h = self.harness
        assert h is not None
        h.call_routine("PartyGenApplyRequireFlags", limit=2000)
        return h.read_bytes("wEnemyMon1Moves", 4)

    def test_fills_empty_slot_before_touching_a_real_move(self):
        """An empty (NO_MOVE) slot wins over replacing any real move, even the
        weakest one - nothing has to be sacrificed."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        move_ids = self._setup(
            mix_id=_mix_id("MIX_ELITE"),
            moves=["TACKLE", None, "GROWL", "TAIL_WHIP"],
            candidates=[SLEEP_FLAGGED_MOVE],
        )
        result = self._run()
        self.assertEqual(
            result,
            [move_ids["TACKLE"], move_ids[SLEEP_FLAGGED_MOVE],
             move_ids["GROWL"], move_ids["TAIL_WHIP"]],
            f"expected the empty slot (index 1) to receive {SLEEP_FLAGGED_MOVE}, "
            f"got {result}",
        )

    def test_replaces_weakest_move_when_no_empty_slot(self):
        """No empty slot: replace the weakest chosen move.

        All four of NO_SLEEP_MOVES are MOVE_RANK_F - a tie - so this also pins
        the tie-break: the FIRST slot (index 0) must be the one replaced.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        move_ids = self._setup(
            mix_id=_mix_id("MIX_ELITE"),
            moves=NO_SLEEP_MOVES,
            candidates=[SLEEP_FLAGGED_MOVE],
        )
        result = self._run()
        self.assertEqual(
            result,
            [move_ids[SLEEP_FLAGGED_MOVE]] + [move_ids[m] for m in NO_SLEEP_MOVES[1:]],
            f"expected slot 0 (the tie-break winner among four MOVE_RANK_F "
            f"moves) replaced with {SLEEP_FLAGGED_MOVE}, got {result}",
        )

    def test_noop_when_one_chosen_move_already_satisfies_it(self):
        """Pass 1 must short-circuit: a move already on the team that carries
        the flag means nothing gets touched, even if a candidate also
        qualifies (which would otherwise look like a second, wrong injection).
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        moves = ["TACKLE", ALREADY_SLEEP_FLAGGED_MOVE, "GROWL", "TAIL_WHIP"]
        move_ids = self._setup(
            mix_id=_mix_id("MIX_ELITE"),
            moves=moves,
            candidates=[SLEEP_FLAGGED_MOVE],
        )
        result = self._run()
        self.assertEqual(
            result, [move_ids[m] for m in moves],
            f"already-satisfied team was changed anyway: got {result}",
        )

    def test_noop_when_no_legal_candidate_exists(self):
        """'When a legal candidate exists' - and here none does, so this must
        do nothing rather than loop or crash."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        move_ids = self._setup(
            mix_id=_mix_id("MIX_ELITE"),
            moves=NO_SLEEP_MOVES,
            candidates=["POUND", "LEER"],  # neither carries MOVEFLAG_SLEEP
        )
        result = self._run()
        self.assertEqual(
            result, [move_ids[m] for m in NO_SLEEP_MOVES],
            f"team changed despite no candidate carrying the required flag: {result}",
        )

    def test_noop_when_mix_has_no_requirement(self):
        """mix_id 0 (MIX_ROUTE_EARLY) has require_flags == 0: the whole
        routine must return immediately without touching anything, even
        though a qualifying candidate is sitting right there."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        move_ids = self._setup(
            mix_id=_mix_id("MIX_ROUTE_EARLY"),
            moves=NO_SLEEP_MOVES,
            candidates=[SLEEP_FLAGGED_MOVE],
        )
        result = self._run()
        self.assertEqual(
            result, [move_ids[m] for m in NO_SLEEP_MOVES],
            f"a zero require_flags mask should be a pure no-op: got {result}",
        )



class SourceAssignmentSmokeTest(HarnessTestCase):
    """PartyGenAssignSources: quotas dealt strongest first, the rest fallback.

    Driven directly with a synthetic spec header in wEnemyMon2 (the same trick
    RequireFlagsSmokeTest uses), so the team size and the ace flag are exact
    and the result is a multiset of sources with no RNG left in it: the shuffle
    only decides WHICH slot gets a source, never how many of each.
    """

    def _assign(self, mix_name, n_mons, ace_last):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        header_addr = h.address("wEnemyMon2")
        flags = 1 if ace_last else 0  # BIT_PSPEC_ACE_LAST is bit 0
        header = [n_mons, 0, 0, 0, _mix_id(mix_name), flags, 0xFF]
        for i, byte in enumerate(header):  # 0xFF: PARTY_SPEC_OVERRIDES_END
            h.write8("wEnemyMon2", byte, offset=i)
        h.write8("wPartyGenSpecPtr", header_addr & 0xFF)
        h.write8("wPartyGenSpecPtr", header_addr >> 8, offset=1)
        h.write8("wPartyGenNMons", n_mons)
        h.call_routine("PartyGenAssignSources", limit=20000)
        return h.read_bytes("wPartyGenSlotSource", n_mons)

    def _msrc(self):
        return parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")

    def test_an_overflowing_mix_drops_its_weakest_units(self):
        """GYM_LATE is 1 random+TM, 1 TM-only, 2 sets: on two mons, two sets.

        Dealt weakest first (the pre-2026-10-05 order) the same row gave a
        two-mon team random+TM and TM-only and no curated set at all.
        """
        m = self._msrc()
        self.assertEqual(sorted(self._assign("MIX_GYM_LATE", 2, False)),
                         [m["MSRC_SET"], m["MSRC_SET"]])

    def test_unclaimed_slots_take_the_rows_fallback(self):
        """GYM_MID on six mons: ace set, one random+TM, one random, and three
        slots no quota reaches, which take its MSRC_RANDOM fallback."""
        m = self._msrc()
        sources = self._assign("MIX_GYM_MID", 6, True)
        self.assertEqual(sources[-1], m["MSRC_SET"], "the ace takes the set")
        self.assertEqual(
            sorted(sources),
            sorted([m["MSRC_SET"], m["MSRC_RANDOM_TM"]] + [m["MSRC_RANDOM"]] * 4))

    def test_a_learnset_fallback_stays_vanilla(self):
        m = self._msrc()
        self.assertEqual(self._assign("MIX_ROUTE_EARLY", 3, False),
                         [m["MSRC_LEARNSET"]] * 3)


_RECORD_RE = re.compile(r"^	db (\w+), (\w+), (\w+), (\w+), ([A-Z_| ]+?), (\d+), (\d+), (\d+)", re.M)


def _curated_runs():
    """{SPECIES: [(moves, tier tokens, lo, hi)]} from the species runs of
    data/trainers/movesets.asm (form records live in a later section and are skipped)."""
    text = (REPO_ROOT / "data/trainers/movesets.asm").read_text(encoding="utf-8")
    runs, name = {}, None
    for line in text.splitlines():
        m = re.match(r"^(\w+)::", line)
        if m:                      # any label ends the previous run (forms use MovesetForm_)
            name = m.group(1)[len("Moveset_"):] if m.group(1).startswith("Moveset_") else None
            if name:
                runs[name] = []
        elif name:
            r = _RECORD_RE.match(line)
            if r and int(r.group(8)):   # lvl_max 0: the Cup Lass's alone, no window passes it
                runs[name].append((list(r.group(i) for i in range(1, 5)),
                                   {t.strip() for t in r.group(5).split("|")},
                                   int(r.group(7)), int(r.group(8))))
    return runs


def _pick(mask_tokens, want):
    """The first species (alphabetical) for which want(records matching the mask) is a
    (level, record) pair; the tests below pin behaviour, not one species' data."""
    for species, recs in sorted(_curated_runs().items()):
        hits = [r for r in recs if r[1] & mask_tokens]
        found = want(hits)
        if found:
            return species, found
    raise AssertionError(f"no species in movesets.asm fits {sorted(mask_tokens)}")


class SetMovesetSmokeTest(HarnessTestCase):
    """PartyGenApplySetMoveset (MSRC_SET), driven directly.

    A clean build proves nothing about this routine specifically: it is the
    first thing in RogueBuildParty that reads a DIFFERENT ROMX bank
    (data/trainers/movesets.asm lives in $3A/$3B/$3D, this routine in $39) via
    FarCopyData2 rather than a same-bank [hli] walk - exactly this project's
    single most-repeated bug class when it goes wrong, so it gets its own
    real-ROM test rather than trusting the assembly.

    The species under test is picked from data/trainers/movesets.asm (_pick): one
    with exactly one record matching the mix row's tier mask, so the "found" case
    is deterministic with no RNG dependency: only one record can ever be picked,
    so there is nothing to sample and no seed to depend on. (Until 2026-10-27 this
    pinned BAYLEEF and GROWLITHE by name, which every catalog revision broke.)
    MIX_ELITE's set_tier_mask is TIER_HARD | TIER_ELITE.
    """

    ELITE_TOKENS = {"TIER_HARD", "TIER_ELITE"}
    NORMAL_TOKENS = {"TIER_NORMAL"}

    def _setup(self, mix_id, species_name, level):
        h = self.harness
        assert h is not None
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        # A 6-byte spec header, then PARTY_SPEC_OVERRIDES_END: without the end byte the
        # override walk runs on into whatever follows. In wEnemyMon6, because _curated_rate
        # builds its ace in wEnemyMon2.
        header_addr = h.address("wEnemyMon6")
        for i, byte in enumerate([0, 0, 0, 0, mix_id, 0, 0xFF]):
            h.write8("wEnemyMon6", byte, offset=i)
        h.write8("wPartyGenSpecPtr", header_addr & 0xFF)
        h.write8("wPartyGenSpecPtr", header_addr >> 8, offset=1)
        h.write8("wEnemyPartyCount", 1)
        h.write8("wPartyGenSlot", 0)  # see the same note in RequireFlagsSmokeTest
        h.write8("wEnemyMon1", species[species_name])  # MON_SPECIES, struct offset 0
        h.write8("wCurEnemyLevel", level)

    def _run(self):
        h = self.harness
        assert h is not None
        verdict = []
        h.register_hook("PartyGenApplySetMovesetMask.noMatch", lambda ctx: verdict.append(False))
        h.call_routine("PartyGenApplySetMoveset", limit=4000)
        # PartyGenApplySetMoveset's success path has no single labelled exit
        # (it returns straight from the fourth PartyGenWriteMove call), so the
        # positive case is read back from the mon's struct rather than hooked
        # - the .noMatch hook is enough to disambiguate a genuine "found and
        # wrote" carry from the call_routine harness's own flag-restore trap
        # (see project_call_routine_harness_limits: never read a callee's
        # carry after call_routine, its F is discarded and overwritten with
        # the caller's).
        found = not verdict
        moves = h.read_bytes("wEnemyMon1Moves", 4)
        return found, moves

    def test_finds_and_writes_the_single_matching_record(self):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        species, (rec_moves, _lo, _hi) = _pick(
            self.ELITE_TOKENS,
            lambda hits: (hits[0][0], hits[0][2], hits[0][3]) if len(hits) == 1 and hits[0][2] <= 50 <= hits[0][3] else None)
        self._setup(_mix_id("MIX_ELITE"), species, 50)
        found, result = self._run()
        self.assertTrue(found, f"{species} has one Hard/Elite record covering level 50 and "
                               "MIX_ELITE allows it; expected a match")
        self.assertEqual(result, [moves[m] for m in rec_moves])
        pp = h.read_bytes("wEnemyMon1PP", 4)
        for i, p in enumerate(pp):
            with self.subTest(slot=i):
                self.assertGreater(p, 0, f"slot {i} was written with 0 PP")

    def test_falls_back_when_tier_mask_excludes_every_record(self):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        # MIX_ROUTE_EARLY's set_tier_mask is 0: it can never intersect any
        # record's tier bit, so this must fail regardless of level.
        self._setup(_mix_id("MIX_ROUTE_EARLY"), "BAYLEEF", 50)
        found, _ = self._run()
        self.assertFalse(found, "a zero set_tier_mask should never match")

    def _apply(self, mix_id, species_name, level):
        """The whole slot path, PartyGenApplyMoveset. VERY HARD so the difficulty's
        set roll (100% there) cannot send the slot to the fallback by chance."""
        h = self.harness
        assert h is not None
        constants = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        h.set_difficulty("VERY_HARD")
        self._setup(mix_id, species_name, level)
        h.write8("wPartyGenSlotSource", constants["MSRC_SET"])
        h.call_routine("PartyGenApplyMoveset", limit=12000)
        written = h.read_bytes("wEnemyMon1Moves", 4)
        return written, h.read8("wPartyGenSource"), constants, moves

    def test_e4_row_prefers_elite_over_hard(self):
        self.harness.boot_fight2(seed=1)

        def want(hits):
            elite = [r for r in hits if "TIER_ELITE" in r[1] and r[2] <= 50 <= r[3]]
            hard = [r for r in hits if "TIER_ELITE" not in r[1] and r[2] <= 50 <= r[3]]
            return elite if elite and hard else None

        species, elite = _pick(self.ELITE_TOKENS, want)
        written, source, constants, moves = self._apply(_mix_id("MIX_E4_SETS"), species, 50)
        self.assertEqual(source, constants["MSRC_SET"])
        self.assertIn(written, [[moves[m] for m in r[0]] for r in elite])

    def test_e4_row_falls_back_to_hard_sets_before_a_roll(self):
        self.harness.boot_fight2(seed=1)

        def want(hits):
            if any("TIER_ELITE" in r[1] for r in hits):
                return None
            hard = [r for r in hits if r[2] <= 50 <= r[3]]
            return hard or None

        species, hard = _pick(self.ELITE_TOKENS, want)
        written, source, constants, moves = self._apply(_mix_id("MIX_E4_SETS"), species, 50)
        self.assertEqual(source, constants["MSRC_SET"], f"{species} has a Hard set: it must not roll")
        self.assertIn(written, [[moves[m] for m in r[0]] for r in hard])

    def test_e4_row_rolls_when_it_has_neither_elite_nor_hard(self):
        self.harness.boot_fight2(seed=1)
        species, _ = _pick(self.NORMAL_TOKENS, lambda hits: hits or None)
        runs = _curated_runs()
        species = next(name for name, recs in sorted(runs.items())
                       if recs and not any(r[1] & self.ELITE_TOKENS for r in recs))
        _, source, constants, _ = self._apply(_mix_id("MIX_E4_SETS"), species, 50)
        self.assertEqual(source, constants["MSRC_RANDOM_TM"])

    def test_other_rows_do_not_borrow_hard_sets(self):
        self.harness.boot_fight2(seed=1)
        # MIX_GYM_MID accepts TIER_NORMAL only, so a species with only Hard sets rolls.
        runs = _curated_runs()
        species = next(name for name, recs in sorted(runs.items())
                       if recs and all(r[1] == {"TIER_HARD"} for r in recs))
        _, source, constants, _ = self._apply(_mix_id("MIX_GYM_MID"), species, 50)
        self.assertEqual(source, constants["MSRC_RANDOM"])

    def _curated_rate(self, difficulty, n_mons, slot, seeds=24):
        """How many of `seeds` slots on the E4 row kept a curated set."""
        h = self.harness
        constants = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
        species, _ = _pick(self.ELITE_TOKENS,
                           lambda hits: hits if any("TIER_ELITE" in r[1] and r[2] <= 50 <= r[3] for r in hits) else None)
        kept = 0
        for seed in range(seeds):
            h.set_difficulty(difficulty)
            self._setup(_mix_id("MIX_E4_SETS"), species, 50)
            h.write8("wPartyGenNMons", n_mons)
            h.write8("wPartyGenSlot", slot)
            h.write8("wEnemyPartyCount", n_mons)
            base = h.address("wEnemyMon1") + slot * 44
            h.pyboy.memory[base] = h.read8("wEnemyMon1")
            h.pyboy.memory[base + 7] = 0  # MON_CATCH_RATE: form 0
            h.write8("wPartyGenSlotSource", constants["MSRC_SET"], offset=slot)
            h.seed_rng([seed, seed * 7 & 0xFF, 3, seed * 13 & 0xFF])
            h.call_routine("PartyGenApplyMoveset", limit=12000)
            kept += h.read8("wPartyGenSource") == constants["MSRC_SET"]
        return kept

    def test_e4_ace_skips_the_generated_chance(self):
        self.harness.boot_fight2(seed=1)
        self.assertEqual(self._curated_rate("EASY", 2, 1), 24)

    def test_e4_non_ace_keeps_the_generated_chance(self):
        self.harness.boot_fight2(seed=1)
        kept = self._curated_rate("EASY", 2, 0)  # 40% at EASY
        self.assertGreater(kept, 0)
        self.assertLess(kept, 24)

    def test_very_easy_ace_still_has_no_curated_sets(self):
        self.harness.boot_fight2(seed=1)
        self.assertEqual(self._curated_rate("VERY_EASY", 2, 1), 0)

    def test_never_widens_upward_to_a_higher_level_set(self):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        # Tier matches (MIX_ELITE allows TIER_HARD), but the level is one under
        # the species' only Hard/Elite record. The widened window only relaxes
        # lvl_max, so a set written for higher levels must still be refused -
        # this isolates the level check from the tier check above.
        species, (_moves, lo, _hi) = _pick(
            self.ELITE_TOKENS,
            lambda hits: (hits[0][0], hits[0][2], hits[0][3]) if len(hits) == 1 and hits[0][2] >= 2 else None)
        self._setup(_mix_id("MIX_ELITE"), species, lo - 1)
        found, _ = self._run()
        self.assertFalse(found, f"level {lo - 1} is below {species}'s {lo}-{_hi} record "
                                "and the window never widens upward")

    def test_widened_window_reaches_a_record_just_below_the_level(self):
        """No set covers the level exactly, so the second attempt widens down.

        A species with exactly one TIER_NORMAL record (hi <= 89) and MIX_GYM_MID,
        which allows TIER_NORMAL only. One level past the record's top misses the
        exact window and is caught by SET_LEVEL_SLACK_BELOW; one level past the
        slack is not.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        slack = _balance("SET_LEVEL_SLACK_BELOW")
        species, (rec_moves, _lo, hi) = _pick(
            self.NORMAL_TOKENS,
            lambda hits: (hits[0][0], hits[0][2], hits[0][3]) if len(hits) == 1 and hits[0][3] + slack + 1 <= 100 else None)
        self._setup(_mix_id("MIX_GYM_MID"), species, hi + 1)
        found, result = self._run()
        self.assertTrue(found, f"level {hi + 1} is within SET_LEVEL_SLACK_BELOW of "
                               f"{species}'s NORMAL record ending at {hi}")
        self.assertEqual(result, [moves[m] for m in rec_moves])
        level = hi + slack + 1
        self._setup(_mix_id("MIX_GYM_MID"), species, level)
        found, _ = self._run()
        self.assertFalse(found, f"level {level} is past the widened window")


def band_ace_pools():
    """{<Leader>_Ace<band>: {species, ...}} from data/trainers/band_pools.asm,
    every run, following `band_same` aliases. Aces are used as written, so the
    fielded ace is always one of these exact species."""
    out, name = {}, None
    text = (REPO_ROOT / "data/trainers/band_pools.asm").read_text(encoding="utf-8")
    for raw in text.splitlines():
        code = raw.split(";")[0].strip()
        op, _, arg = code.partition(" ")
        args = [a.strip() for a in arg.split(",")]
        if op == "band_pool":
            name = args[0]
            out[name] = set()
        elif op == "band_same":
            out[args[0]] = out[args[1]]
        elif op == "band_ace" and name:
            out[name].add(args[0])
    return out


class PartySpecRoundCoverageSmokeTest(HarnessTestCase):
    """Phase 3: a high wTrainerNo must reach a SPEC, not another class's data.

    test_party_spec_coverage.py proves all 434 records decode correctly from the
    built ROM, but decoding a table is not the same as the resolver reaching it.
    The failure this guards against is silent and specific: before Phase 3,
    wTrainerNo above a class's authored team count fell through to
    TrainerDataPointers, where .SkipTrainer walked forward wTrainerNo - 1
    terminators and stopped inside the NEXT class's data. The party that came
    back was well-formed, just somebody else's.

    So each case below is chosen to be DISTINGUISHABLE from what the old path
    would have produced, rather than merely plausible:

      BROCK 4      round 2 A. The authored team 4 is also two mons, so a count
                   check proves nothing - but it is 18 ONIX / 21 AERODACTYL,
                   ace AERODACTYL, and the banded spec's gym 1-2 ace pool is
                   ONIX / SUDOWOODO. The ACE, not the size, is the
                   discriminator.
      WHITNEY 22   round 8 A. WhitneyData holds ONE team, so the old path would
                   have walked into MORTY's. Six mons ending on a member of her
                   gym 7-8 ace pool cannot come from anywhere else.
      WHITNEY 24   round 8 C, the same record (banded design: the variants of a
                   round share one), reached through a different wTrainerNo.
      KAREN 12     E4 tier 4 C. Proves the twelve-team Elite Four grid resolves
                   at its top end, ending on a member of her Ace1 pool (party
                   roster Phase 7a; the form byte is the next test's job).

    Capped well under the harness's ~10-invocation ceiling; see the module note.
    """

    def _build(self, trainer_class, trainer_no):
        h = self.harness
        assert h is not None
        classes = parse_trainer_class_indexes(
            REPO_ROOT / "constants/trainer_constants.asm"
        )
        h.write8("wTrainerClass", classes[trainer_class])
        h.write8("wTrainerNo", trainer_no)
        h.call_routine("ReadTrainer", limit=4000)
        count = h.read8("wEnemyPartyCount")
        return count, h.read_bytes("wEnemyPartySpecies", count + 1)

    def test_generated_rounds_resolve_to_their_own_specs(self):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")

        aces = band_ace_pools()
        for trainer_class, trainer_no, mons, allowed in (
            ("BROCK", 4, _balance("GYM_R2_MONS"), aces["Brock_Ace1"]),  # round 2
            ("WHITNEY", 22, 6, aces["Whitney_Ace4"]),
            ("WHITNEY", 24, 6, aces["Whitney_Ace4"]),
            ("KAREN", 12, 6, aces["Karen_Ace1"]),  # six since the Trainer Revamp
        ):
            with self.subTest(trainer=trainer_class, wTrainerNo=trainer_no):
                count, party = self._build(trainer_class, trainer_no)
                self.assertEqual(
                    count, mons,
                    f"{trainer_class} wTrainerNo {trainer_no} built {count} mons")
                self.assertEqual(party[count], 0xFF, "party list not terminated")
                self.assertIn(
                    party[count - 1], {species[s] for s in allowed},
                    f"{trainer_class} wTrainerNo {trainer_no} ace is "
                    f"{party[count - 1]}, expected one of {sorted(allowed)}")
                for slot, got in enumerate(party[:count]):
                    self.assertNotIn(
                        got, (0, 0xFF),
                        f"slot {slot} holds {got}, which is not a species")

    def test_ace_form_byte_survives_into_the_built_mon(self):
        """KAREN's Ace1 holds Umbreon, JOLTEON form 2, and the form must stick.

        Since party roster Phase 7a her ace is a pool draw (Houndoom or Umbreon,
        both Johto), so Johto is switched on and she is built until an Umbreon
        comes up; every Houndoom on the way must carry form 0.

        AddPartyMon folds wSpawnForm into that mon's MON_CATCH_RATE bits 5-6 and
        then clears wSpawnForm, so reading the species alone cannot tell Umbreon
        from an ordinary Jolteon. The established rule is "write wSpawnForm only
        just before a creation"; a pool or override that rolled the form earlier
        would leak it into whichever mon is built first, which is exactly the
        bug this reads back.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        events = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
        h.set_event(events["EVENT_JOHTO_ACTIVATED"])
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [0b111], bank=1)
        jolteon = parse_rgbds_constants(
            REPO_ROOT / "constants/pokemon_constants.asm")["JOLTEON"]
        stride = h.address("wEnemyMon2") - h.address("wEnemyMon1")
        for _attempt in range(6):
            count, party = self._build("KAREN", 12)
            self.assertEqual(count, 6)  # E4 teams are six since the Trainer Revamp
            forms = [(h.read8("wEnemyMon1CatchRate", offset=slot * stride) >> 5) & 0b11
                     for slot in range(count)]
            if party[count - 1] == jolteon:
                self.assertEqual(
                    forms[-1], 2,
                    f"the ace's form index is {forms[-1]}, expected 2 (Umbreon); "
                    f"whole party read {forms}")
                return
            self.assertEqual(forms[-1], 0, f"a non-Umbreon ace carries form {forms[-1]}")
        self.fail("six Karen builds drew no Umbreon ace; the form byte went untested")


class RolledMovesetSmokeTest(HarnessTestCase):
    """PartyGenRollMoveset fills all four slots when the pool allows it, and
    never leaves a mon with no moves.

    Found by the autoplay soak test (seed 10, 2026-10-19): Whitney's ELITE-row
    team dealt its TM-only slot to a Ditto. TM-only rolls left out the
    level-up pool, Ditto has no TMs, so it came out with no moves and the
    battle froze in SelectEnemyMove's random pick. The same omission made
    every TM-only pick count against tm_cap, so GYM_LATE (cap 3) left every
    TM-only slot one move short. And PartyGenPickOne, out of draws, only
    looked at its final draw, so an unlucky last draw ended the roll early."""

    MIX_ID_OFFSET = RequireFlagsSmokeTest.MIX_ID_OFFSET

    def _roll(self, species_name, moves, source, mix="MIX_ELITE", level=30, seed=None, form=0):
        h = self.harness
        assert h is not None
        if not getattr(self, "_booted", False):
            h.boot_fight2(seed=1)
            self._baseline = io.BytesIO()
            h.save_state(self._baseline)
            self._booted = True
        h.load_state(self._baseline)
        if seed is not None:
            h.seed_rng(seed)
        species = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
        move_ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        sources = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
        # VERY HARD: the mix table as written. Other settings move tm_cap and the
        # TM gate (DifficultyMovesetMods), which test_balance_movesets_match_rom covers.
        ram = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
        h.write8("wOptions2", (h.read8("wOptions2") & ~ram["DIFFICULTY_MASK"] & 0xFF)
                 | ram["DIFFICULTY_VERY_HARD"])
        RequireFlagsSmokeTest._set_synthetic_header(self, _mix_id(mix))
        h.write8("wEnemyPartyCount", 1)
        h.write8("wPartyGenSlot", 0)
        h.write8("wEnemyMon1", species[species_name])
        h.write8("wEnemyMon1CatchRate", form << 5)
        h.write8("wEnemyMon1Level", level)
        h.write8("wCurEnemyLevel", level)  # GetLevelUpMovesFar's level cap
        for i in range(4):
            name = moves[i] if i < len(moves) else None
            h.write8("wEnemyMon1Moves", move_ids[name] if name else 0, offset=i)
        h.write8("wPartyGenSource", sources[source])
        h.call_routine("PartyGenRollMoveset", limit=6000)
        names = {value: name for name, value in move_ids.items()}
        rolled = [names.get(m, m) for m in h.read_bytes("wEnemyMon1Moves", 4)]
        return rolled, h.read_bytes("wEnemyMon1PP", 4)

    def _only_tm(self, move):
        h = self.harness
        items = (REPO_ROOT / "constants/item_constants.asm").read_text()
        index = re.findall(r"add_tm (\w+)", items).index(move)
        h.write8("wPartyGenTMCount", 1)
        for byte in range(8):
            h.write8("wMonHLearnset", 1 << (index & 7) if byte == index >> 3 else 0, offset=byte)

    def test_route_explosive_moves_follow_tm_gates(self):
        h = self.harness
        ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        ram = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
        # Gengar learns both only by TM. Use a three-TM row so even
        # Very Easy has room to isolate the gate from the cap.
        for diff, shift in (("VERY_EASY", 10), ("EASY", 6), ("NORMAL", 3), ("HARD", 0), ("VERY_HARD", 0)):
            for move, base in (("SELFDESTRUCT", 30), ("EXPLOSION", 36)):
                mix = "MIX_ROUTE_FINAL" if shift == 0 else "MIX_TRAINER_FINAL"
                self._roll("GENGAR", [], "MSRC_RANDOM_TM", mix=mix, level=50)
                self._only_tm(move)
                h.write8("wOptions2", ram["DIFFICULTY_" + diff])
                h.write8("wPartyGenCandidateCount", 0)
                for i in range(4):
                    h.write8("wEnemyMon1Moves", 0, offset=i)
                for delta, expected in ((-1, 0), (0, ids[move])):
                    h.write8("wCurEnemyLevel", base + shift + delta)
                    h.write8("wPartyGenTMUsed", 0)
                    h.call_routine("PartyGenPickOne")
                    self.assertEqual(h.last_call_registers["A"], expected, (diff, move, delta))
                    self.assertEqual(h.read8("wPartyGenTMUsed"), int(bool(expected)))
                if shift == 0:
                    h.call_routine("PartyGenPickOne")
                    self.assertEqual(h.last_call_registers["A"], 0, "route TM cap already spent")

    def test_route_natural_explosives_ignore_full_tm_cap(self):
        h = self.harness
        ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        for move, level in (("SELFDESTRUCT", 31), ("EXPLOSION", 48)):
            for band in ("EARLY", "MID", "LATE", "FINAL"):
                mix = "MIX_ROUTE_" + band
                for lv in (level - 1, level):
                    self._roll("GOLEM", [], "MSRC_RANDOM_TM", mix=mix, level=lv,
                               form=int(band in ("MID", "LATE")))
                    candidates = h.read_bytes("wPartyGenCandidates", h.read8("wPartyGenCandidateCount"))
                    self.assertEqual(ids[move] in candidates, lv == level)
                self._only_tm(move)
                for i in range(4):
                    h.write8("wEnemyMon1Moves", 0, offset=i)
                h.write8("wPartyGenCandidateCount", 1)
                h.write8("wPartyGenCandidates", ids[move])
                h.write8("wPartyGenTMUsed", 1)
                h.call_routine("PartyGenPickOne")
                self.assertEqual(h.last_call_registers["A"], ids[move], (move, band))
                self.assertEqual(h.read8("wPartyGenTMUsed"), 1)

    def _dream(self, moves, learned=None, tm=None, level=48):
        h = self.harness
        ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        self._roll("GENGAR", [], "MSRC_RANDOM_TM", mix="MIX_ROUTE_FINAL", level=level)
        if learned is not None:
            h.write8("wPartyGenCandidateCount", len(learned))
            for i, name in enumerate(learned):
                h.write8("wPartyGenCandidates", ids[name], offset=i)
            h.write8("wPartyGenTMCount", 0)
        if tm:
            self._only_tm(tm)
        for i in range(4):
            h.write8("wEnemyMon1Moves", ids[moves[i]] if i < len(moves) else 0, offset=i)
            h.write8("wEnemyMon1PP", 9 if i < len(moves) else 0, offset=i)
        h.call_routine("PartyGenCheckDreamEater")
        names = {v: k for k, v in ids.items()}
        return [names[m] for m in h.read_bytes("wEnemyMon1Moves", 4)], h.read_bytes("wEnemyMon1PP", 4)

    def test_rolled_attack_boost_repair(self):
        for boost in ("SHARPEN", "MEDITATE", "SWORDS_DANCE"):
            moves = ["PSYBEAM", boost, "SEISMIC_TOSS"]
            repaired, pp = self._dream(moves, ["TACKLE", "PSYCHIC_M", "LICK"])
            self.assertEqual(repaired[:3], ["PSYBEAM", "PSYCHIC_M", "SEISMIC_TOSS"])
            self.assertEqual(list(pp), [9, 10, 9, 0])
            self.assertEqual(self._dream([boost, "LICK"], ["PSYBEAM"])[0][0], boost)
            self.assertEqual(self._dream(moves, ["PSYBEAM"])[0][:3], moves)
        for boost in ("AMNESIA", "GROWTH"):
            self.assertEqual(self._dream([boost, "TACKLE"], ["PSYBEAM"])[0][0], boost)

    def test_rolled_attack_boost_after_dream_eater(self):
        moves = ["SHARPEN", "DREAM_EATER"]
        self.assertEqual(self._dream(moves, ["LICK"])[0][:2], ["SHARPEN", "LICK"])
        self.assertEqual(self._dream(moves, ["LICK", "PSYCHIC_M"])[0][:2], ["LICK", "PSYCHIC_M"])
        moves.append("HYPNOSIS")
        self.assertEqual(self._dream(moves, ["LICK"])[0][:3], ["LICK", "DREAM_EATER", "HYPNOSIS"])

    def test_dream_eater_support_and_replacement(self):
        for partner in ("HYPNOSIS", "SING", "LOVELY_KISS", "SPORE", "SLEEP_POWDER"):
            moves = ["DREAM_EATER", "LICK", "NIGHT_SHADE", partner]
            self.assertEqual(self._dream(moves), (moves, [9] * 4))
        moves = ["CONFUSE_RAY", "DREAM_EATER", "PSYWAVE", "POISON_GAS"]
        self.assertEqual(self._dream(moves), (["CONFUSE_RAY", "NIGHT_SHADE", "PSYWAVE", "POISON_GAS"], [9, 15, 9, 9]))
        # The best grade it learned, the newest on a tie, and a weak move only last.
        self.assertEqual(self._dream(["DREAM_EATER"])[0][0], "NIGHT_SHADE")
        self.assertEqual(self._dream(["DREAM_EATER", "NIGHT_SHADE"])[0][0], "SMOG")
        self.assertEqual(self._dream(["DREAM_EATER", "NIGHT_SHADE", "SMOG"])[0][0], "LICK")
        self.assertEqual(self._dream(["DREAM_EATER", "NIGHT_SHADE", "SMOG", "LICK"])[0][0], "PSYWAVE")

    def test_dream_eater_trainer_only_after_required_sleep(self):
        h = self.harness
        ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        sources = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")

        def force_roll(_context):
            for i, name in enumerate(("DREAM_EATER", "LICK", "NIGHT_SHADE", "NO_MOVE")):
                h.write8("wEnemyMon1Moves", ids[name], offset=i)
                h.write8("wEnemyMon1PP", 0 if i == 3 else 9, offset=i)

        for mix in ("MIX_ROUTE_FINAL", "MIX_ELITE"):
            self._roll("GENGAR", [], "MSRC_RANDOM", mix=mix, level=48)
            h.register_hook("PartyGenRollMoveset.rolled", force_roll)
            try:
                h.call_routine("PartyGenRollMoveset")  # shared entry used by rentals
                self.assertEqual(h.read8("wEnemyMon1Moves"), ids["DREAM_EATER"])
                h.write8("wPartyGenSlotSource", sources["MSRC_RANDOM"])
                h.call_routine("PartyGenApplyMoveset")
                if mix == "MIX_ELITE":
                    self.assertEqual(h.read8("wEnemyMon1Moves", offset=3), ids["HYPNOSIS"])
                    self.assertEqual(h.read8("wEnemyMon1Moves"), ids["DREAM_EATER"])
                else:
                    self.assertEqual(h.read8("wEnemyMon1Moves"), ids["SMOG"])
            finally:
                h.unregister_hook("PartyGenRollMoveset.rolled", force_roll)

    def test_dream_eater_tm_budget_gate_and_depleted_pool(self):
        moves = ["DREAM_EATER", "LICK"]
        # Dream Eater itself frees one TM. A second remaining TM consumes it.
        self.assertEqual(self._dream(moves, ["LICK"], "THUNDERBOLT", 36),
                         (["THUNDERBOLT", "LICK", "NO_MOVE", "NO_MOVE"], [15, 9, 0, 0]))
        self.assertEqual(self._dream(moves, ["LICK"], "THUNDERBOLT", 35),
                         (["LICK", "NO_MOVE", "NO_MOVE", "NO_MOVE"], [30, 0, 0, 0]))
        self.assertEqual(self._dream(moves, ["DREAM_EATER"], "THUNDERBOLT")[0][0], "LICK")
        self.assertEqual(self._dream(moves, ["LICK", "CONFUSE_RAY"])[0][0], "CONFUSE_RAY")
        self.assertEqual(self._dream(["LICK", "DREAM_EATER"], ["LICK"])[1], [9, 0, 0, 0])
        self.assertEqual(self._dream(["DREAM_EATER"], [])[0][0], "DREAM_EATER")

    def _ensure(self, species_name, moves, level=30, mix="MIX_ELITE"):
        """Build the roll's candidate buffers, then run the guarantee on a chosen set."""
        h = self.harness
        move_ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        self._roll(species_name, [], "MSRC_RANDOM_TM", mix=mix, level=level)
        for i in range(4):
            h.write8("wEnemyMon1Moves", move_ids[moves[i]] if i < len(moves) else 0, offset=i)
            h.write8("wEnemyMon1PP", 0, offset=i)
        h.call_routine("PartyGenEnsureAttack", limit=6000)
        names = {value: name for name, value in move_ids.items()}
        return [names.get(m, m) for m in h.read_bytes("wEnemyMon1Moves", 4)], h.read_bytes("wEnemyMon1PP", 4)

    @staticmethod
    def _powers():
        rows = re.findall(r"^\s*move (\w+),\s*\w+,\s*(\d+),", (REPO_ROOT / "data/moves/moves.asm").read_text(), re.M)
        return {name: int(power) for name, power in rows}

    def test_all_status_set_gains_an_attack_in_place_of_its_weakest_move(self):
        status = ["GROWL", "SING", "MINIMIZE", "TAIL_WHIP"]
        moves, pp = self._ensure("CHANSEY", status)
        new = [m for m in moves if m not in status]
        self.assertEqual(len(new), 1, moves)
        self.assertGreater(self._powers()[new[0]], 0, moves)
        self.assertIn("SING", moves)  # Growl and Tail Whip rank lower
        self.assertGreater(pp[moves.index(new[0])] & 0x3F, 0, "the new move needs PP")

    def test_empty_slot_is_filled_before_a_move_is_replaced(self):
        moves, _ = self._ensure("CHANSEY", ["SING", "MINIMIZE"])
        self.assertEqual(moves[:2], ["SING", "MINIMIZE"])
        self.assertGreater(self._powers()[moves[2]], 0, moves)
        self.assertEqual(moves[3], "NO_MOVE")

    def test_a_set_that_can_attack_is_untouched(self):
        for kept in (["GROWL", "SING", "MINIMIZE", "POUND"],
                     ["GROWL", "SING", "MINIMIZE", "SEISMIC_TOSS"],  # fixed damage
                     ["GROWL", "SING", "MINIMIZE", "METRONOME"],
                     ["GROWL", "SING", "MINIMIZE", "MIMIC"],
                     ["GROWL", "SING", "MINIMIZE", "BIDE"]):
            with self.subTest(kept=kept[3]):
                self.assertEqual(self._ensure("CHANSEY", kept)[0], kept)

    def test_required_moves_are_never_replaced(self):
        # MIX_ELITE requires a sleep move: with all four required there is no slot.
        sleep = ["SING", "HYPNOSIS", "SPORE", "SLEEP_POWDER"]
        self.assertEqual(self._ensure("CHANSEY", sleep)[0], sleep)

    def test_no_legal_attack_changes_nothing(self):
        self.assertEqual(self._ensure("DITTO", ["TRANSFORM"])[0], ["TRANSFORM", "NO_MOVE", "NO_MOVE", "NO_MOVE"])

    def _ensure_only_tm(self, level):
        """A mon that learns nothing and whose one TM is Hyper Beam (grade S, TM15)."""
        h = self.harness
        move_ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        status = ["GROWL", "LEER", "TAIL_WHIP", "HARDEN"]
        self._roll("MR_MIME", [], "MSRC_RANDOM_TM", level=level)
        h.write8("wPartyGenCandidateCount", 0)
        self._only_tm("HYPER_BEAM")
        for i, name in enumerate(status):
            h.write8("wEnemyMon1Moves", move_ids[name], offset=i)
        h.call_routine("PartyGenEnsureAttack", limit=6000)
        names = {value: name for name, value in move_ids.items()}
        return [names.get(m, m) for m in h.read_bytes("wEnemyMon1Moves", 4)]

    def test_tm_attacks_respect_the_level_gate(self):
        self.assertNotIn("HYPER_BEAM", self._ensure_only_tm(20), "under its gate")
        self.assertIn("HYPER_BEAM", self._ensure_only_tm(60), "past its gate")

    def test_level_up_path_clears_a_stale_tm_count(self):
        # Reads the guard, not the moves: every species and form with TMs has a legal attack
        # at level 1, so no mon can reach the TM scan on this path and a stale count changes
        # no moveset today. The first species that could would be taught TMs without this.
        status = ["SING", "GROWL", "MINIMIZE", "DEFENSE_CURL"]
        self._learnset_slot("BLISSEY", status, 47)  # writes a stale count of 9 first
        self.assertEqual(self.harness.read8("wPartyGenTMCount"), 0)

    def _learnset_slot(self, species_name, moves, level, source="MSRC_LEARNSET"):
        """The whole slot path for a level-up set that AddPartyMon already wrote."""
        h = self.harness
        move_ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        constants = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
        self._roll(species_name, [], "MSRC_RANDOM_TM", mix="MIX_ROUTE_EARLY", level=level)
        h.write8("wPartyGenCandidateCount", 0)  # a level-up set arrives with no candidates
        h.write8("wPartyGenTMCount", 9)         # and stale scratch: must not reach the TM scan
        for i in range(4):
            h.write8("wEnemyMon1Moves", move_ids[moves[i]] if i < len(moves) else 0, offset=i)
            h.write8("wEnemyMon1PP", 0, offset=i)
        h.write8("wPartyGenSlotSource", constants[source])
        h.call_routine("PartyGenApplyMoveset", limit=6000)
        names = {value: name for name, value in move_ids.items()}
        return [names.get(m, m) for m in h.read_bytes("wEnemyMon1Moves", 4)], h.read_bytes("wEnemyMon1PP", 4)

    def test_all_status_level_up_set_gains_a_move_it_learns(self):
        # Blissey at 47, its last four level-up moves: it learns Pound and Doubleslap.
        status = ["SING", "GROWL", "MINIMIZE", "DEFENSE_CURL"]
        moves, pp = self._learnset_slot("BLISSEY", status, 47)
        new = [m for m in moves if m not in status]
        self.assertEqual(len(new), 1, moves)
        self.assertIn(new[0], ("POUND", "DOUBLESLAP"), "level-up sets take no TMs")
        self.assertGreater(pp[moves.index(new[0])] & 0x3F, 0)

    def test_tutor_source_behaves_as_learnset(self):
        status = ["SING", "GROWL", "MINIMIZE", "DEFENSE_CURL"]
        moves, _ = self._learnset_slot("BLISSEY", status, 47, source="MSRC_TUTOR")
        self.assertEqual(len([m for m in moves if m not in status]), 1, moves)

    def test_level_up_set_that_can_attack_stays_vanilla(self):
        kept = ["POUND", "GROWL", "SING", "TAIL_WHIP"]
        self.assertEqual(self._learnset_slot("BLISSEY", kept, 47)[0], kept)

    def test_level_up_set_with_no_learned_attack_is_untouched(self):
        self.assertEqual(self._learnset_slot("DITTO", ["TRANSFORM"], 30)[0],
                         ["TRANSFORM", "NO_MOVE", "NO_MOVE", "NO_MOVE"])

    def test_rolled_sets_always_attack_when_they_can(self):
        powers = self._powers()
        rows = dict(re.findall(r"^\s*move (\w+),\s*(\w+),", (REPO_ROOT / "data/moves/moves.asm").read_text(), re.M))
        indirect = {"METRONOME", "MIRROR_MOVE", "MIMIC", "BIDE"}
        for species in ("CHANSEY", "BLISSEY", "BAYLEEF", "MR_MIME", "JYNX"):
            for seed in range(12):
                with self.subTest(species=species, seed=seed):
                    moves, _ = self._roll(species, [], "MSRC_RANDOM_TM", level=45, seed=[seed, 5, seed * 11 & 0xFF, 9])
                    self.assertTrue(any(powers.get(m, 0) > 0 or rows.get(m) == "SPECIAL_DAMAGE_EFFECT"
                                        or m in indirect for m in moves), moves)

    def test_tm_only_roll_on_a_species_with_no_tms_keeps_a_move(self):
        moves, pp = self._roll("DITTO", ["TRANSFORM"], "MSRC_RANDOM_TM_ONLY")
        self.assertEqual(moves, ["TRANSFORM", "NO_MOVE", "NO_MOVE", "NO_MOVE"])
        self.assertGreater(pp[0] & 0x3F, 0)

    @staticmethod
    def _tm_moves(species_name):
        """The moves in a species' tmhm list (its base stats file)."""
        text = (REPO_ROOT / f"data/pokemon/base_stats/{species_name.lower()}.asm").read_text()
        match = re.search(r"tmhm(.*?); end", text, re.S)
        body = match.group(1).replace("\\", " ") if match else ""
        return {name.strip() for name in re.split(r"[,\s]+", body) if name.strip()}

    def test_tm_only_roll_takes_tms_first(self):
        # ELITE's tm_cap is 4: every slot comes from the TM pool. (Drawing from
        # TMs and learned moves together, Pikachu came out all-TM in 19 of 30.)
        tms = self._tm_moves("PIKACHU")
        for seed in range(10):
            with self.subTest(seed=seed):
                moves, _ = self._roll("PIKACHU", [], "MSRC_RANDOM_TM_ONLY", mix="MIX_ELITE",
                                      seed=[seed, 7, 3, seed * 13])
                self.assertTrue(all(move in tms for move in moves), moves)

    def test_tm_only_roll_falls_back_to_the_learnset_past_its_tm_cap(self):
        # GYM_LATE's tm_cap is 3: three TM-only moves, then the fourth slot
        # from the learnset (or a TM the mon also learns, which costs no cap),
        # never left empty.
        tms = self._tm_moves("GENGAR")
        for seed in range(5):
            with self.subTest(seed=seed):
                moves, _ = self._roll("GENGAR", [], "MSRC_RANDOM_TM_ONLY", mix="MIX_GYM_LATE",
                                      seed=[seed, 7, 3, seed * 13])
                self.assertNotIn("NO_MOVE", moves)
                self.assertGreaterEqual(sum(move in tms for move in moves), 3, moves)

    def test_a_roll_that_finds_nothing_keeps_the_mons_moves(self):
        # No species can empty its own pool any more (every one has a
        # level-1 move off the excluded list), so empty both candidate
        # segments by hand once they are counted: the guard behind the roll
        # must still leave the mon AddPartyMon's moves.
        h = self.harness
        assert h is not None

        def empty_pools(_context):
            h.write8("wPartyGenCandidateCount", 0)
            h.write8("wPartyGenTMCount", 0)

        h.register_hook("PartyGenRollMoveset.tmsDone", empty_pools)
        moves, pp = self._roll("PIKACHU", ["THUNDERSHOCK", "GROWL"], "MSRC_RANDOM_TM")
        h.unregister_hook("PartyGenRollMoveset.tmsDone", empty_pools)
        self.assertEqual(moves, ["THUNDERSHOCK", "GROWL", "NO_MOVE", "NO_MOVE"])
        self.assertTrue(all(value & 0x3F for value in pp[:2]), pp)

    def test_running_out_of_draws_still_takes_an_eligible_move(self):
        # ELITE's rank weights reject most of Kangaskhan's level-up moves, so a
        # pick often spends its whole draw budget; 5 of 30 rolls came out short
        # while only the final draw was considered.
        for seed in range(20):
            with self.subTest(seed=seed):
                moves, _ = self._roll("KANGASKHAN", [], "MSRC_RANDOM", seed=[seed, 7, 3, seed * 13])
                self.assertNotIn("NO_MOVE", moves)

    def test_enemy_with_no_moves_struggles_instead_of_freezing(self):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        move_ids = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        for i in range(4):
            h.write8("wEnemyMonMoves", 0, offset=i)
        h.write8("wEnemyDisabledMove", 0)
        h.write8("wEnemySelectedMove", 0)
        h.call_routine("SelectEnemyMove", limit=2000)
        self.assertEqual(h.read8("wEnemySelectedMove"), move_ids["STRUGGLE"])
