"""The balance model's moveset mirror (tools/balance/movesets.py) agrees with the ROM.

STATIC. The tables movesets.py parsed from source are the bytes in all three
built ROMs: MovesetMixTable (every column), MoveRankWeightTable, MoveRankByID
and MoveFlagsByID.

RUNTIME. ReadTrainer builds real parties; every enemy mon's four moves and its
wEnemyMoveOrigins byte are then explained by the mirror. The origin byte says
which path wrote the moves, exactly:

  0  vanilla WriteMonMoves  -> the moves equal movesets.trainer_vanilla_moves
  1  a generated roll       -> movesets.could_generate accepts them for some
                               generated source the mix row can deal
  2+ a curated set          -> one of movesets.passing_sets' records
                               (exact window or the widened one) with that
                               origin id carries exactly these moves

plus the rules that do not depend on the dice: no more set slots than the
row's set quota, and endgame aces take a passing set at any positive percentage.

Expectations come from movesets.py's own functions, never re-derived here.
HARNESS LIMIT: at most MAX_CALLS ReadTrainer calls per boot.
"""
from __future__ import annotations

import io
import random
import sys
import unittest
from unittest.mock import Mock, patch

from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_party_spec_coverage import Image, ROMS
from test_smoke import HarnessTestCase, REPO_ROOT

sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
import model  # noqa: E402
import movesets  # noqa: E402
import parse  # noqa: E402

MAX_CALLS = 8
HARNESS_ROM = "pokeblue_debug"
NUM_ROUND_VARIANTS = 3
FORM_MASK = 0x60      # MON_CATCH_RATE bits 5-6
ROUND = parse.load_round_constants()
R = ROUND["ROUND_BATTLES"]


class MovesetTablesMatchRomTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.d = movesets.load()
        cls.images = [Image(name) for name in ROMS]

    def test_mix_table(self):
        for image in self.images:
            base = image.offset("MovesetMixTable")
            for i, row in enumerate(self.d.mixes):
                with self.subTest(rom=image.name, row=row.name):
                    self.assertEqual(
                        list(image.rom[base + i * 14:base + (i + 1) * 14]),
                        [*row.quotas, row.tier_mask, row.rank_row, row.tm_cap,
                         row.require & 0xFF, row.require >> 8, row.forbid & 0xFF, row.forbid >> 8,
                         row.fallback])

    def test_rank_weights(self):
        for image in self.images:
            base = image.offset("MoveRankWeightTable")
            flat = [w for row in self.d.weights for w in row]
            with self.subTest(rom=image.name):
                self.assertEqual(list(image.rom[base:base + len(flat)]), flat)

    def test_difficulty_moveset_mods(self):
        """DifficultyMovesetMods rows, in stored DIFFICULTY_* order (model.DIFFICULTIES)."""
        for image in self.images:
            base = image.offset("DifficultyMovesetMods")
            for i, name in enumerate(model.DIFFICULTIES):
                with self.subTest(rom=image.name, difficulty=name):
                    self.assertEqual(list(image.rom[base + 4 * i:base + 4 * i + 4]),
                                     [v & 0xFF for v in self.d.diff_mods[name]])

    def test_tm_gate_table(self):
        for image in self.images:
            base = image.offset("TMGateLevelByRank")
            with self.subTest(rom=image.name):
                self.assertEqual(list(image.rom[base:base + len(self.d.tm_gate)]), self.d.tm_gate)

    def test_weak_cap_table(self):
        for image in self.images:
            base = image.offset("WeakCapLevelByRank")
            with self.subTest(rom=image.name):
                self.assertEqual(list(image.rom[base:base + len(self.d.weak_cap)]), self.d.weak_cap)

    def test_move_ranks_and_flags(self):
        ranks = list(self.d.rank.values())        # file order is move id order
        flags = list(self.d.flags.values())
        for image in self.images:
            with self.subTest(rom=image.name, table="MoveRankByID"):
                base = image.offset("MoveRankByID")
                self.assertEqual(list(image.rom[base:base + len(ranks)]), ranks)
            with self.subTest(rom=image.name, table="MoveFlagsByID"):
                base = image.offset("MoveFlagsByID")
                raw = image.rom[base:base + 2 * len(flags)]
                self.assertEqual([raw[2 * i] | raw[2 * i + 1] << 8 for i in range(len(flags))], flags)


class MovesetDecisionsTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = parse.load_all()
        cls.d = movesets.load()

    def test_endgame_windows_and_percentage(self):
        d = self.d
        elite, hard = d.consts["TIER_ELITE"], d.consts["TIER_HARD"]
        key = ("MEGANIUM", 0)
        def record(tier, hi):
            return movesets.SetRecord(("TACKLE", "NO_MOVE", "NO_MOVE", "NO_MOVE"), tier, 30, hi)
        ex, ew, hx, hw = record(elite, 50), record(elite, 49), record(hard, 50), record(hard, 49)
        with patch.dict(d.sets, {key: [hw, hx, ew, ex]}):
            for expected, label in ((ex, "exact"), (ew, "widened"), (hx, "exact"), (hw, "widened")):
                self.assertEqual(movesets.passing_sets(d, key, 50, elite), ([expected], label))
                d.sets[key].pop()
            self.assertEqual(movesets.passing_sets(d, key, 50, elite), ([], "fallback"))
        for kind in ("e4", "champion"):
            battle = model.Battle(kind, 68, [("MEGANIUM", 50)] * 6, True, ace_last=True)
            for difficulty in model.DIFFICULTIES:
                slots = movesets.battle_movesets(d, self.g, model.Config(difficulty=difficulty),
                                                 battle, random.Random(13))
                self.assertEqual(sum(s.claimed == "SET" for s in slots), 5)
                ace = slots[-1]
                if difficulty == "very_easy":
                    self.assertTrue(all(s.origin == 1 for s in slots))
                else:
                    self.assertEqual(ace.source, "SET")
                    self.assertIn((ace.origin, ace.moves), [(r.origin, list(r.moves)) for r in d.sets[key]
                                                           if r.tier & hard and r.lo <= 50 <= r.hi])
                self.assertEqual(ace.pp, [d.pp[m] for m in ace.moves])
        rng = Mock()
        rng.randrange.return_value = 99
        mix = d.mixes[d.e4_mix]
        self.assertTrue(movesets.allows_set(d, mix, "easy", True, rng))
        rng.randrange.assert_not_called()
        self.assertFalse(movesets.allows_set(d, mix, "easy", False, rng))

    def test_attack_repair_after_a_nonempty_roll(self):
        d = self.d
        mix = d.mixes[d.e4_mix]
        mon = d.mons["CHANSEY", 0]
        # Draw four status moves without replacement, before the guaranteed attack.
        # Growl and Defense Curl are past the weak-move cap at 47, which would make
        # them last resorts; the cap is lifted here so the draw stays all status.
        rng = Mock()
        rng.randrange.side_effect = [3, 4, 5, 6]
        no_cap = [d.consts["WEAK_CAP_NONE"]] * len(d.weak_cap)
        with patch.object(d, "weak_cap", no_cap):
            moves = movesets.roll_generated(d, mix, mon, 47, movesets.MSRC["LEARNSET_FULL"], rng)
        self.assertIn("SING", moves)
        self.assertIn("DOUBLESLAP", moves)
        self.assertEqual(len(set(moves)), 4)
        self.assertFalse(movesets.could_generate(d, mix, mon, 47, movesets.MSRC["LEARNSET_FULL"],
                                                  ["SING", "GROWL", "MINIMIZE", "DEFENSE_CURL"]))
        self.assertIn("DOUBLESLAP", movesets.trainer_vanilla_moves(d, mix, d.mons["BLISSEY", 0], 47))
        empty = movesets.Mon(["SING"], [], ["HYPER_BEAM"])
        for level, expected in ((38, ["SING"]), (39, ["SING", "HYPER_BEAM"])):
            self.assertEqual(movesets.ensure_attack(d, mix, empty, level, ["SING"], empty.tms, 3), expected)
        self.assertEqual(movesets.ensure_attack(d, mix, empty, 50, ["SING"]), ["SING"])

    def test_character_sets_and_money_match(self):
        d, g = self.d, self.g
        cfg = model.Config(difficulty="very_easy")
        bet = model.Battle("wild_trainer", 17, [("RHYDON", 30)], True,
                           step=g.constants["MONEY_MATCH_STEP"], bet=True)
        self.assertEqual(movesets.mix_for(d, g, bet), d.route_band[1])
        themed = model.Battle("route", 17, bet.mons, True, themed_gambler=True)
        slot, = movesets.battle_movesets(d, g, cfg, themed, random.Random(1))
        self.assertEqual(slot.source, "SET")
        self.assertIn("FISSURE", slot.moves)
        for difficulty in model.DIFFICULTIES:
            cfg = model.Config(difficulty=difficulty)
            for rnd in range(1, 9):
                count = (rnd - 1) * R + 1
                rng = Mock()
                rng.randrange.return_value = 50
                # Her window from the source (rounds 3, 5 and 6 since 2026-12-13:
                # rounds 4 and 7 have no wild area), not a literal.
                first, last = g.constants["CUP_LASS_FIRST_ROUND"], g.constants["CUP_LASS_LAST_ROUND"]
                eligible = difficulty not in ("very_easy", "easy") and first + 1 <= rnd <= last + 1
                self.assertEqual(model.cup_lass_rolls(g, cfg, count, rng), eligible)
                if not eligible:
                    rng.randrange.assert_not_called()
                    continue
                rng.randrange.return_value = 51
                self.assertFalse(model.cup_lass_rolls(g, cfg, count, rng))
                battle = model.cup_lass_battle(g, cfg, count, random.Random(1))
                self.assertEqual(battle.step, ROUND["FINAL_ROUTE_STEP"])
                slots = movesets.battle_movesets(d, g, cfg, battle, random.Random(1))
                self.assertTrue(slots and all(s.source == "SET" for s in slots))


class MovesetMirrorMatchesRomSmokeTest(HarnessTestCase):
    @classmethod
    def setUpClass(cls):
        cls.g = parse.load_all()
        cls.d = movesets.load()
        cls.classes = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
        cls.ram = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        cls.move_name = {v: k for k, v in moves.items() if k.isupper() and not k.startswith("NUM_")}
        cls.move_name[0] = "NO_MOVE"
        cls.species_of = {}
        for name, sp in cls.g.species.items():
            cls.species_of.setdefault((sp.internal_id, sp.form), name)

    def setUp(self) -> None:
        super().setUp()
        self.calls = 0

    def _boot(self) -> None:
        self.harness.boot_fight2(seed=1)

    def _build(self, trainer_class: str, trainer_no: int, count: int, difficulty: str = "hard"):
        """ReadTrainer; returns [(model species, level, moves, origin)] per slot."""
        h = self.harness
        self.calls += 1
        self.assertLessEqual(self.calls, MAX_CALLS, "past the harness's per-boot call ceiling")
        mask = self.ram["DIFFICULTY_MASK"]
        h.write8("wOptions2", (h.read8("wOptions2") & ~mask & 0xFF) | model.DIFFICULTIES.index(difficulty))
        h.write8("wRogueFlagsBitfield",
                 h.read8("wRogueFlagsBitfield") & ~(1 << self.ram["BIT_WITCH_ACCEPTED"]) & 0xFF)
        h.write8("wLinkState", 0)
        h.write8("wBattleCount", count)
        h.write8("wTrainerClass", self.classes[trainer_class])
        h.write8("wTrainerNo", trainer_no)
        h.call_routine("ReadTrainer", limit=60000)
        stride = h.address("wEnemyMon2") - h.address("wEnemyMon1")
        out = []
        for slot in range(h.read8("wEnemyPartyCount")):
            sid = h.read8("wEnemyMon1", offset=slot * stride)
            form = (h.read8("wEnemyMon1CatchRate", offset=slot * stride) & FORM_MASK) >> 5
            name = self.species_of.get((sid, form)) or self.species_of[(sid, 0)]
            moves = [self.move_name[m] for m in h.read_bytes("wEnemyMon1Moves", 4, offset=slot * stride) if m]
            self.assertEqual(h.read_bytes("wEnemyMon1PP", 4, offset=slot * stride),
                             [self.d.pp[m] for m in moves] + [0] * (4 - len(moves)), (name, moves))
            out.append((name, h.read8("wEnemyMon1Level", offset=slot * stride), moves,
                        h.read8("wEnemyMoveOrigins", offset=slot)))
        return out

    def _check(self, mix_id: int, party, ace_last: bool, difficulty: str = "hard") -> None:
        d = self.d
        mix = d.mixes[mix_id]
        rolled, gate_shift = movesets.for_difficulty(d, mix, difficulty)
        set_pct = d.diff_mods[difficulty][0]
        generated = [s for s in range(len(mix.quotas)) if (mix.quotas[s] or s == mix.fallback)
                     and s not in (movesets.MSRC["LEARNSET"], movesets.MSRC["SET"])]
        if mix.quotas[movesets.MSRC["SET"]] and mix.fallback not in generated:
            generated.append(mix.fallback)
        sets = 0
        for slot, (name, level, moves, origin) in enumerate(party):
            sp = self.g.species[name]
            key = (sp.base_species, sp.form)
            mon = d.mons[key]
            where = f"slot {slot} {name} L{level} {moves} origin {origin} (mix {mix.name})"
            passing, _ = movesets.passing_sets(d, key, level, mix.tier_mask)
            if origin >= 2:
                sets += 1
                self.assertTrue(any([m for m in r.moves if m != "NO_MOVE"] == moves and r.origin == origin
                                    for r in passing), f"no passing set record explains {where}")
            elif origin == 1:
                self.assertTrue(any(movesets.could_generate(d, rolled, mon, level, s, moves, gate_shift)
                                    for s in generated),
                                f"no generated source of the row explains {where}")
            else:
                self.assertEqual(moves, movesets.trainer_vanilla_moves(d, rolled, mon, level),
                                 f"vanilla moves: {where}")
            # E4-only aces bypass the draw at every positive percentage.
            if ace_last and slot == len(party) - 1 and mix.quotas[movesets.MSRC["SET"]]:
                if not passing or set_pct == 0:
                    self.assertLess(origin, 2, f"ace took a set the mirror rules out: {where}")
                elif set_pct == 100 or mix.tier_mask == d.consts["TIER_ELITE"]:
                    self.assertGreaterEqual(origin, 2, f"ace skipped a set it must take: {where}")
        self.assertLessEqual(sets, mix.quotas[movesets.MSRC["SET"]], "more set slots than the set quota")
        if set_pct == 0:
            self.assertEqual(sets, 0, f"{difficulty} (0% set chance) fielded a curated set")

    def _select(self, species: str, level: int, mask: int) -> list[str] | None:
        """PartyGenApplySetMovesetMask on one hand-written mon; None = no match."""
        h = self.harness
        self.calls += 1
        self.assertLessEqual(self.calls, MAX_CALLS, "past the harness's per-boot call ceiling")
        h.park_before_hijack()
        h.write8("wEnemyPartyCount", 1)
        h.write8("wPartyGenSlot", 0)
        h.write8("wEnemyMon1", self.g.species[species].internal_id)
        h.write8("wEnemyMon1CatchRate", 0)
        h.write8("wCurEnemyLevel", level)
        for i in range(4):
            h.write8("wEnemyMon1Moves", 0xEE, offset=i)
        verdict = []
        h.register_hook("PartyGenApplySetMovesetMask.noMatch", lambda ctx: verdict.append("none"))
        h.pyboy.register_file.E = mask
        h.call_routine("PartyGenApplySetMovesetMask", limit=4000)
        if verdict:
            return None
        return [self.move_name[m] for m in h.read_bytes("wEnemyMon1Moves", 4) if m]

    def _set_cases(self):
        """(label, species, level, mask) for each branch of the set filter, found
        in the data rather than named, so they survive a catalog edit."""
        d = self.d
        hard, normal = d.consts["TIER_HARD"], d.consts["TIER_NORMAL"]
        cases = {}
        for (sp, form), recs in sorted(d.sets.items()):
            if form or sp not in self.g.species:
                continue
            for r in recs:
                for mask in (normal, hard):
                    if not r.tier & mask or r.hi + 3 > 100:
                        continue
                    lv = r.hi + 3
                    if "widened" not in cases and not movesets.set_records(d, (sp, 0), lv, mask, 0) \
                            and movesets.set_records(d, (sp, 0), lv, mask, d.slack):
                        cases["widened"] = (sp, lv, mask)
                    if "exact" not in cases and movesets.set_records(d, (sp, 0), r.lo, mask, 0):
                        cases["exact"] = (sp, r.lo, mask)
                bad = d.consts["TIER_BAD"]
                if "masked out" not in cases and not movesets.set_records(d, (sp, 0), r.lo, bad, d.slack):
                    cases["masked out"] = (sp, r.lo, bad)
        self.assertEqual(sorted(cases), ["exact", "masked out", "widened"], "the data lost a filter branch")
        return cases

    def test_set_filter_branches(self):
        """Exact window, the widened window and a mask that excludes every record."""
        self._boot()
        for label, (species, level, mask) in self._set_cases().items():
            with self.subTest(case=label, species=species, level=level, mask=mask):
                key = (species, 0)
                want = (movesets.set_records(self.d, key, level, mask, 0)
                        or movesets.set_records(self.d, key, level, mask, self.d.slack))
                got = self._select(species, level, mask)
                if not want:
                    self.assertIsNone(got, "the ROM found a set the mirror rules out")
                else:
                    self.assertIn(got, [[m for m in r.moves if m != "NO_MOVE"] for r in want])

    def test_gambler_sets_ignore_levels_for_him_alone(self):
        """The Gambler gets his set far below its lvl_min; a trainer drawing HARD
        sets gets it from lvl_min on and never one level before."""
        d, gambler, hard = self.d, self.d.consts["TIER_GAMBLER"], self.d.consts["TIER_HARD"]
        shared = {sp: r for (sp, form), recs in sorted(d.sets.items()) if not form
                  for r in recs if r.tier & gambler and r.tier & hard}
        self.assertTrue(shared)
        for sp, r in shared.items():
            self.assertGreater(r.lo, 1, f"{sp}: a shared set must carry its real level")
        self._boot()
        h = self.harness
        h.park_before_hijack()
        base = io.BytesIO()
        h.save_state(base)

        def draws(species, level, mask, count):
            out = []
            for i in range(count):
                h.load_state(base)
                h.seed_rng((i * 7 + 1, (i * 13) ^ 0xA5, level, 1))
                self.calls = 0          # load_state rewinds the stack the ceiling protects
                out.append(self._select(species, level, mask))
            return out

        for sp in ("ONIX", "DUGTRIO", "TANGELA"):
            r = shared[sp]
            want = [m for m in r.moves if m != "NO_MOVE"]
            with self.subTest(species=sp, lvl_min=r.lo):
                for level in (5, r.lo - 1, r.lo):
                    self.assertEqual(draws(sp, level, gambler, 2), [want] * 2, f"Gambler at L{level}")
                self.assertNotIn(want, draws(sp, r.lo - 1, hard, 40), "a HARD draw got it early")
                self.assertIn(want, draws(sp, r.lo, hard, 80), "a HARD draw never gets it at lvl_min")

    def _probe(self, label: str, at: str, registers: dict[str, int]) -> int:
        """Run `label` from a direct jump with `registers` set and return `a` the
        moment execution reaches `at`, then restore the machine (test_ai_fairplay's
        call_a_preserving pattern: call_routine's trampoline destroys a and e)."""
        h = self.harness
        h.park_before_hijack()
        baseline = io.BytesIO()
        h.save_state(baseline)
        bank, address = h.symbols.get(label)
        at_bank, at_address = h.symbols.get(at)
        result: dict[str, int] = {}
        h.pyboy.hook_register(at_bank, at_address, lambda _c: result.setdefault("a", h.pyboy.register_file.A), None)
        try:
            sp = (h.pyboy.register_file.SP - 2) & 0xFFFF
            h.pyboy.memory[sp], h.pyboy.memory[sp + 1] = 0xFF, 0x3F   # return sentinel $3FFF
            h.pyboy.register_file.SP = sp
            h.pyboy.memory[0x2000] = bank
            h.write8("hLoadedROMBank", bank)
            for name, value in registers.items():
                setattr(h.pyboy.register_file, name, value)
            h.pyboy.register_file.PC = address
            h.wait_until(lambda: "a" in result, at, limit=300)
        finally:
            h.pyboy.hook_deregister(at_bank, at_address)
            h.load_state(baseline)
        return result["a"]

    def test_difficulty_reaches_the_readers(self):
        """PartyGenRankWeight, PartyGenTMCapReached and PartyGenTMGated read the
        difficulty's row: the effective rank_row, tm_cap and gate equal
        movesets.for_difficulty's, for every difficulty, on ELITE and ROUTE_EARLY."""
        self._boot()
        h = self.harness
        moves = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
        mask = self.ram["DIFFICULTY_MASK"]
        pseudo = h.address("MixOnlySpecs")
        for row in ("ELITE", "ROUTE_EARLY"):
            mix_id = self.d.mix_id[row]
            for difficulty in model.DIFFICULTIES:
                with self.subTest(row=row, difficulty=difficulty):
                    want, shift = movesets.for_difficulty(self.d, self.d.mixes[mix_id], difficulty)
                    h.write8("wOptions2", (h.read8("wOptions2") & ~mask & 0xFF)
                             | model.DIFFICULTIES.index(difficulty))
                    ptr = pseudo + mix_id * self.d.consts["MIX_ONLY_SPEC_SIZE"]
                    h.write8("wPartyGenSpecPtr", ptr & 0xFF)
                    h.write8("wPartyGenSpecPtr", ptr >> 8, offset=1)
                    self.assertEqual(self._probe("PartyGenRankWeight", "PartyGenRankWeight.rowShifted",
                                                 {"A": 5}), want.rank_row, "effective rank_row")
                    self.assertEqual(self._probe("PartyGenTMCapReached", "PartyGenTMCapReached.capShifted",
                                                 {}), want.tm_cap, "effective tm_cap")
                    self.assertEqual(self._probe("PartyGenTMGated", "PartyGenTMGated.noOverflow",
                                                 {"E": moves["BLIZZARD"]}),
                                     self.d.tm_gate[self.d.rank["BLIZZARD"]] + shift, "effective S gate")
                    self.assertEqual(self._probe("PartyGenWeakCapped", "PartyGenWeakCapped.noOverflow",
                                                 {"A": movesets.RANKS.index("F")}),
                                     min(self.d.weak_cap[movesets.RANKS.index("F")] + shift,
                                         self.d.consts["WEAK_CAP_NONE"]), "effective F weak-move cap")

    def _mix(self, kind: str, count: int, spec_round: int = 0) -> int:
        return movesets.mix_for(self.d, self.g, model.Battle(kind, count, [], True, spec_round=spec_round))

    def test_leaders_every_round(self):
        """Brock, rounds 1-8: GYM_EARLY through ELITE, ace on the strongest source.
        VERY HARD (the table as written, 100% set chance) so the ace rule is exact."""
        self._boot()
        for rnd in range(1, 9):
            with self.subTest(round=rnd):
                party = self._build("BROCK", (rnd - 1) * NUM_ROUND_VARIANTS + 2, rnd * R, "very_hard")
                self._check(self._mix("leader", rnd * R, rnd), party, ace_last=True, difficulty="very_hard")

    def test_status_roll_matches_rom_after_repair(self):
        self._boot()
        h, d = self.harness, self.d
        ids = {name: i for i, name in self.move_name.items()}
        mix_id = d.mix_id["ELITE"]
        header = h.address("wEnemyMon2")
        h.write8("wEnemyMon2", mix_id, offset=4)
        h.write8("wPartyGenSpecPtr", header & 255)
        h.write8("wPartyGenSpecPtr", header >> 8, offset=1)
        h.write8("wEnemyPartyCount", 1)
        h.write8("wPartyGenSlot", 0)
        h.write8("wPartyGenSlotSource", movesets.MSRC["RANDOM"])
        h.write8("wEnemyMon1", self.g.species["CHANSEY"].internal_id)
        h.write8("wEnemyMon1CatchRate", 0)
        h.write8("wCurEnemyLevel", 47)
        h.write8("wEnemyMon1Level", 47)
        status = ["SING", "GROWL", "MINIMIZE", "DEFENSE_CURL"]

        def force_status(_context):
            for i, name in enumerate(status):
                h.write8("wEnemyMon1Moves", ids[name], offset=i)
                h.write8("wEnemyMon1PP", d.pp[name], offset=i)

        h.register_hook("PartyGenRollMoveset.rolled", force_status)
        try:
            h.call_routine("PartyGenApplyMoveset")
        finally:
            h.unregister_hook("PartyGenRollMoveset.rolled", force_status)
        mon = d.mons["CHANSEY", 0]
        expected = movesets.finish_roll(d, d.mixes[mix_id], mon, 47, status,
                                       movesets.level_candidates(mon, 47), [], 0)
        self.assertEqual(h.read_bytes("wEnemyMon1Moves", 4), [ids[m] for m in expected])
        self.assertEqual(h.read_bytes("wEnemyMon1PP", 4), [d.pp[m] for m in expected])
        self.assertEqual(h.read8("wEnemyMoveOrigins"), d.consts["LOSS_ORIGIN_GENERATED"])

    def test_weak_moves_stop_at_their_cap(self):
        """Nidoqueen's level-up roll (MSRC_RANDOM) on HARD: below the F cap its
        pool is mostly grade F (Tackle, Scratch, Tail Whip, Poison Sting) and the
        rolls carry them; at the cap the same rolls carry none, since Body Slam,
        Headbutt, Double Kick, Dig and Sludge fill all four slots. The control
        below the cap is what shows the check ran at all."""
        self._boot()
        h, d = self.harness, self.d
        f = movesets.RANKS.index("F")
        mix_id = d.mix_id["TRAINER_FINAL"]
        _, shift = movesets.for_difficulty(d, d.mixes[mix_id], "hard")
        cap = d.weak_cap[f] + shift
        mask = self.ram["DIFFICULTY_MASK"]
        h.write8("wOptions2", (h.read8("wOptions2") & ~mask & 0xFF) | model.DIFFICULTIES.index("hard"))
        header = h.address("wEnemyMon2")
        h.write8("wEnemyMon2", mix_id, offset=4)
        h.write8("wPartyGenSpecPtr", header & 255)
        h.write8("wPartyGenSpecPtr", header >> 8, offset=1)
        h.write8("wEnemyPartyCount", 1)
        h.park_before_hijack()
        base = io.BytesIO()
        h.save_state(base)

        def roll(level, seed):
            h.load_state(base)
            h.seed_rng((seed * 7 + 1, (seed * 13) ^ 0xA5, level, 3))
            self.calls += 1
            self.assertLessEqual(self.calls, MAX_CALLS, "past the harness's per-boot call ceiling")
            h.write8("wPartyGenSlot", 0)
            h.write8("wPartyGenSlotSource", movesets.MSRC["RANDOM"])
            h.write8("wEnemyMon1", self.g.species["NIDOQUEEN"].internal_id)
            h.write8("wEnemyMon1CatchRate", 0)
            h.write8("wCurEnemyLevel", level)
            h.write8("wEnemyMon1Level", level)
            h.call_routine("PartyGenApplyMoveset")
            return [self.move_name[m] for m in h.read_bytes("wEnemyMon1Moves", 4) if m]

        below = [roll(cap - 5, i) for i in range(3)]
        at = [roll(cap, i) for i in range(3)]
        weak = [[m for m in moves if d.rank[m] == f] for moves in below + at]
        self.assertTrue(any(weak[:3]), f"no grade F move below the cap: {below}")
        self.assertEqual(weak[3:], [[], [], []], f"grade F moves at the cap: {at}")
        self.assertTrue(all(len(moves) == 4 for moves in at), at)

    def test_endgame_sources_by_difficulty(self):
        self._boot()
        for difficulty in model.DIFFICULTIES:
            count = ROUND["E4_FIRST_BATTLECOUNT"]
            party = self._build("LORELEI", 1, count, difficulty)
            self._check(self.d.e4_mix, party, True, difficulty)
            sources = self.harness.read_bytes("wPartyGenSlotSource", 6)
            self.assertEqual(sources[-1], movesets.MSRC["SET"])
            self.assertEqual(sources.count(movesets.MSRC["SET"]), 5)
            self.assertEqual(sources.count(movesets.MSRC["RANDOM_TM"]), 1)

    def test_elite_four(self):
        """Lorelei and Agatha, five set claims with random+TM fallback."""
        self._boot()
        for member in ("LORELEI", "AGATHA"):
            for tier in (1, 2, 3, 4):
                count = ROUND["E4_FIRST_BATTLECOUNT"] - 1 + tier
                with self.subTest(member=member, tier=tier):
                    party = self._build(member, (tier - 1) * NUM_ROUND_VARIANTS + 1, count, "very_hard")
                    self._check(self._mix("e4", count, tier), party, ace_last=True, difficulty="very_hard")

    def test_rosters_every_band(self):
        """Route and trainer rows in all four bands, and the Victory Road clamp."""
        self._boot()
        fr, g1, fg = ROUND["FINAL_ROUTE_STEP"], ROUND["FIRST_GYM_STEP"], ROUND["FINAL_GYM_TRAINER_STEP"]
        for count in (1, 2 * R + 1, 2 * R + g1, 4 * R + 2, 4 * R + fg, 7 * R + 1, 7 * R + fr,
                      ROUND["LAST_ROUND_BATTLECOUNT"]):
            with self.subTest(wBattleCount=count):
                party = self._build("YOUNGSTER", 1, count)
                self._check(self._mix("route", count), party, ace_last=False)

    def _roster_mix_id(self, trainer_class: str, count: int, money_match: bool) -> int:
        """RogueRosterMixId's a, caught at its final ret (the byte before
        RogueBossMixId; the Gambler's early ret is not taken under Money Match)."""
        h = self.harness
        h.write8("wBattleCount", count)
        h.write8("wEndlessDepth", 0)
        h.write8("wTrainerClass", self.classes[trainer_class])
        bit = 1 << self.ram["BIT_MONEY_MATCH_ACTIVE"]
        state = h.read8("wMoneyMatchState")
        h.write8("wMoneyMatchState", (state | bit) if money_match else (state & ~bit & 0xFF))
        h.park_before_hijack()
        baseline = io.BytesIO()
        h.save_state(baseline)
        bank, address = h.symbols.get("RogueRosterMixId")
        ret_bank, ret_address = h.symbols.get("RogueBossMixId")
        ret_address -= 1
        self.assertEqual(ret_bank, bank)
        result: dict[str, int] = {}
        h.pyboy.hook_register(ret_bank, ret_address,
                              lambda _c: result.setdefault("a", h.pyboy.register_file.A), None)
        try:
            sp = (h.pyboy.register_file.SP - 2) & 0xFFFF
            h.pyboy.memory[sp], h.pyboy.memory[sp + 1] = 0xFF, 0x3F
            h.pyboy.register_file.SP = sp
            h.pyboy.memory[0x2000] = bank
            h.write8("hLoadedROMBank", bank)
            h.pyboy.register_file.PC = address
            h.wait_until(lambda: "a" in result, "RogueRosterMixId return", limit=300)
        finally:
            h.pyboy.hook_deregister(ret_bank, ret_address)
            h.load_state(baseline)
        return result["a"]

    def test_wild_area_residents_take_the_route_grid_at_their_step(self):
        """Curve H follow-up: the model routes wild-area trainers through
        RogueRosterMixId. Money Match residents (Super Nerd, Channeler, Gambler) at
        MONEY_MATCH_STEP take the route row, a PokeManiac at FINAL_ROUTE_STEP the
        trainer row, the generic trainer its own count's step. Both sides of the
        first band boundary and the last route round."""
        self._boot()
        mm, fr = self.g.constants["MONEY_MATCH_STEP"], ROUND["FINAL_ROUTE_STEP"]
        cut = self.d.gym_band_rounds * R
        for count in (cut - R + 1, cut + 1, 7 * R + 2):
            cases = (("SUPER_NERD", True, "wild_trainer", mm), ("CHANNELER", True, "wild_trainer", mm),
                     ("GAMBLER", True, "wild_trainer", mm), ("POKEMANIAC", True, "wild_trainer_final", fr),
                     ("YOUNGSTER", False, "wild_trainer", count % R))
            for cls, money_match, kind, step in cases:
                with self.subTest(wBattleCount=count, trainer=cls):
                    want = movesets.mix_for(self.d, self.g, model.Battle(kind, count, [], True, step=step))
                    self.assertIsNotNone(want)
                    self.assertEqual(self._roster_mix_id(cls, count, money_match), want)

    def test_mini_bosses_and_very_easy(self):
        """GIOVANNI_MINIBOSS (gym row of its round) on NORMAL (move preference -1,
        tm_cap -1, gate +3), then VERY EASY on gym 8 and the E4."""
        self._boot()
        for count in (5, 35, 65, 85):
            with self.subTest(wBattleCount=count):
                party = self._build("GIOVANNI_MINIBOSS", 2, count, "normal")
                tier = model.round_of(self.g, count) + 1
                self._check(self._mix("miniboss", count, tier), party, ace_last=True, difficulty="normal")
        for trainer, no, count, kind, spec_round in (
                ("BROCK", 23, 8 * R, "leader", 8), ("LORELEI", 10, ROUND["E4_FIRST_BATTLECOUNT"] + 3, "e4", 4)):
            with self.subTest(very_easy=trainer):
                party = self._build(trainer, no, count, "very_easy")
                self._check(self._mix(kind, count, spec_round), party, ace_last=True, difficulty="very_easy")


if __name__ == "__main__":
    unittest.main()
