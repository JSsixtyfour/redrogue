"""The teams Red and Green field, built by the real ReadTrainer.

The approved numbers (RED_GREEN_SOL_EXECUTION_PLAN_2026-12-14.md) are written out here. Green's
rarity row is checked against the final route trainer's row, so a change there cannot leave him
behind. Legendary odds are checked against plain draws without replacement.
"""
import re
import sys
from collections import Counter

from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import REPO_ROOT, HarnessTestCase

sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
import parse  # noqa: E402

CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
EVENTS = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
MOVES = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
TYPES = parse_rgbds_constants(REPO_ROOT / "constants/type_constants.asm")
SPEC = parse_rgbds_constants(REPO_ROOT / "constants/party_spec_constants.asm")
MONS = parse.load_species()
FAMILY = {MONS[k].internal_id: v for k, v in parse.trainer_families(MONS).items()}
LEGENDARY = {SPECIES[n] for n in ("ARTICUNO", "ZAPDOS", "MOLTRES", "RAIKOU", "ENTEI", "SUICUNE")}

STRUCT, MON_TYPE1, MON_CATCH_RATE, MON_MOVES, MON_PP, MON_LEVEL = 0x2C, 0x05, 0x07, 0x08, 0x1D, 0x21
# round -> (first level, size, Red's Pikachu)
ROUNDS = {2: (13, 3, 18), 3: (20, 4, 25), 4: (24, 4, 32), 5: (28, 5, 38),
          6: (34, 5, 46), 7: (38, 6, 52), 8: (46, 6, 61)}
CHAMPION = (60, 6, 75)
# Debug 2's round 1 and the round 9 clamp
EDGE_ROUNDS = {1: (7, 2, 11), 9: (53, 6, 70)}
RED_BANDS = [
    "BULBASAUR CHARMANDER SQUIRTLE EEVEE MACHOP GROWLITHE POLIWAG GASTLY NIDORAN_M BELLSPROUT MEOWTH "
    "DODUO DRATINI KABUTO".split(),
    "SCYTHER AERODACTYL".split(),
    "SNORLAX LAPRAS TAUROS GYARADOS".split(),
    "ARTICUNO ZAPDOS MOLTRES".split()]
RED_JOHTO = ["CHIKORITA CYNDAQUIL TOTODILE".split(), [], [], "RAIKOU ENTEI SUICUNE".split()]
TIERS = {1: "NORMAL", 2: "HARD", 3: "HARD ELITE", 4: "ELITE"}


def levels(tier, base, size):
    return [base + i * (2 if tier == 1 else 1) for i in range(size)]


def band(tier):
    return min((tier - 1) // 2 + 1, 4)


def pikachu_records():
    text = (REPO_ROOT / "data/trainers/movesets.asm").read_text(encoding="utf-8")
    body = re.search(r"^Moveset_PIKACHU::\n(.*?)^Moveset_", text, re.S | re.M).group(1)
    out = []
    for line in body.splitlines():
        f = [x.strip() for x in line.split(";")[0].replace("db", "", 1).split(",")]
        if len(f) == 8:
            out.append((tuple(0 if m == "NO_MOVE" else MOVES[m] for m in f[:4]),
                        set(f[4].replace("TIER_", "").replace("|", " ").split()), int(f[6]), int(f[7])))
    return out


class ProtagonistTeamTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        h = self.harness
        h.boot_to_lobby()
        session = isolated_routine_calls(h)
        session.__enter__()
        self.addCleanup(session.__exit__, None, None, None)
        for name in ("wEndlessDepth", "wLinkState", "wGymLeaderNo", "wMoneyMatchState", "wRogueFlagsBitfield",
                     "wWitchChallenge", "wLegendaryBossSpecies"):
            h.write8(name, 0)
        h.set_difficulty("HARD")
        self.groups()
        self.seed = 0
        self.asked = []  # (class, slot) of every rarity draw

        def on_rand_mon(_):
            self.asked.append((h.pyboy.register_file.E, h.read8("wPartyGenSlot")))

        h.register_hook("GetRandMonFar", on_rand_mon)

    def groups(self, johto=False, warp=False):
        h = self.harness
        for name, on in (("EVENT_JOHTO_ACTIVATED", johto), ("EVENT_KANTO_TIMEWARP_ACTIVATED", warp)):
            address = h.address("wEventFlags") + EVENTS[name] // 8
            bit = 1 << EVENTS[name] % 8
            value = h.pyboy.memory[address]
            h.pyboy.memory[address] = value | bit if on else value & ~bit
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [1 | johto << 1 | warp << 2], bank=1)

    def build(self, name, count, reseed=True):
        """One ReadTrainer: a list of (species, form, level, type1, moves, pp)."""
        h = self.harness
        if reseed:
            self.seed += 1
            h.seed_rng((self.seed & 255, self.seed >> 8, 17, 91))
        h.write8("wBattleCount", count)
        h.write8("wTrainerClass", CLASSES[name])
        h.write8("wTrainerNo", 1)
        self.asked.clear()
        h.call_routine("ReadTrainer", limit=60000)
        n = h.read8("wEnemyPartyCount")
        listed = list(h.read_bytes("wEnemyPartySpecies", n + 1))
        self.assertEqual(listed[n], 0xFF)
        raw = h.read_bytes("wEnemyMons", n * STRUCT)
        team = []
        for i in range(n):
            m = raw[i * STRUCT:(i + 1) * STRUCT]
            self.assertEqual(m[0], listed[i])
            team.append((m[0], m[MON_CATCH_RATE] >> 5 & 3, m[MON_LEVEL], m[MON_TYPE1],
                         tuple(m[MON_MOVES:MON_MOVES + 4]), tuple(m[MON_PP:MON_PP + 4])))
        return team

    def check_types_and_families(self, team, where):
        families = [FAMILY[m[0]] for m in team]
        self.assertEqual(len(set(families)), len(team), (where, team))
        types = [m[3] for m in team if m[0] not in LEGENDARY]
        return len(types) - len(set(types))

    def fights(self):
        for tier, shape in {**ROUNDS, **EDGE_ROUNDS}.items():
            yield tier, (tier - 1) * 8 + 4, shape, "MINIBOSS"
        yield 9, 72, CHAMPION, "CHAMPION"

    # -- Red ----------------------------------------------------------------

    def test_red_sizes_levels_pool_and_types(self):
        builds = 0
        for johto in (False, True):
            self.groups(johto=johto)
            for tier, count, (base, size, pikachu), role in self.fights():
                pool = [s for b in range(band(tier)) for s in RED_BANDS[b] + (RED_JOHTO[b] if johto else [])]
                allowed = {FAMILY[SPECIES[s]] for s in pool}
                for _ in range(8):
                    team = self.build(f"RED_{role}", count)
                    where = (role, tier, johto)
                    self.assertEqual([m[2] for m in team], levels(tier, base, size - 1) + [pikachu], where)
                    self.assertEqual(team[-1][:2], (SPECIES["PIKACHU"], 0), where)
                    for m in team[:-1]:
                        self.assertIn(FAMILY[m[0]], allowed, where)
                        if m[0] not in LEGENDARY:
                            self.assertNotEqual(m[3], TYPES["ELECTRIC"], (where, team))
                    self.assertEqual(self.check_types_and_families(team, where), 0, (where, team))
                    builds += 1
        self.assertEqual(builds, 2 * 10 * 8)

    def test_red_draws_every_entry_of_his_band(self):
        self.groups(johto=True)
        for tier, count in ((2, 12), (4, 28), (8, 60)):
            pool = {FAMILY[SPECIES[s]] for b in range(band(tier)) for s in RED_BANDS[b] + RED_JOHTO[b]}
            seen = set()
            for _ in range(130):
                seen |= {FAMILY[m[0]] for m in self.build("RED_MINIBOSS", count)[:-1]}
                if seen == pool:
                    break
            self.assertEqual(seen, pool, tier)

    def test_pikachu_gets_a_set_of_his_tier(self):
        h = self.harness
        records = pikachu_records()
        pp_of = {}
        missed = set()
        for difficulty in ("EASY", "NORMAL", "HARD", "VERY_HARD"):
            h.set_difficulty(difficulty)
            for tier, count, _, role in self.fights():
                want = {"NORMAL"} if tier == 3 else set(TIERS[band(tier)].split())
                for _ in range(4):
                    m = self.build(f"RED_{role}", count)[-1]
                    sets = [r for r in records if r[0] == m[4] and r[1] & want]
                    in_window = any(r[1] & want and r[2] <= m[2] <= r[3] for r in records)
                    if not sets:
                        missed.add((difficulty, role, tier, m[2]))
                        self.assertFalse(in_window, (difficulty, role, tier, m))
                    for move, pp in zip(m[4], m[5]):
                        if move:
                            self.assertGreater(pp, 0)
                            self.assertEqual(pp_of.setdefault(move, pp), pp, "one move, one PP")
        # On Hard every fight has one. Only lowered levels fall short: round 3 below 22, where his
        # set there starts, and Debug's round 1 below the level 10 set.
        self.assertTrue(all((tier, level) < (1, 10) or tier == 3 and level < 22
                            for _, _, tier, level in missed), missed)
        self.assertNotIn("HARD", {d for d, *_ in missed})
        print(f"\nno set at this level: {sorted(missed)}")
        # VERY EASY never uses curated sets
        h.set_difficulty("VERY_EASY")
        tried = []
        h.register_hook("PartyGenApplySetMovesetMask", lambda _: tried.append(1))
        for _ in range(4):
            self.build("RED_CHAMPION", 72)
        self.assertEqual(tried, [])

    def test_pikachu_level_takes_the_difficulty_once(self):
        h = self.harness
        for difficulty in ("VERY_EASY", "EASY", "NORMAL", "HARD", "VERY_HARD"):
            h.set_difficulty(difficulty)
            for name, count, base in (("RED_MINIBOSS", 60, 61), ("RED_CHAMPION", 72, 75)):
                h.write8("wCurEnemyLevel", base)
                h.call_routine("RogueApplyTrainerLevelModifiers")
                want = h.read8("wCurEnemyLevel")
                self.assertEqual(self.build(name, count)[-1][2], want, (difficulty, name))

    # -- Green --------------------------------------------------------------

    @staticmethod
    def promoted(counts):
        """The final route trainer's slots as classes 4 (Poke) .. 1 (Master), weakest one tier up."""
        row = [4 - c for c, n in enumerate(counts) for _ in range(n)]
        row[0] = max(1, row[0] - 1)
        return sorted(row, reverse=True)

    def test_green_is_the_final_trainer_with_the_weakest_promoted(self):
        blocks = parse._blocks("trainer_difficulty_settings")
        approved = {2: "PGU", 3: "PGGU", 4: "GGGG", 5: "GGUUU", 6: "GUUUU", 7: "GUUUUM", 8: "GUUUUM", 9: "UUUUMM"}
        letters = {4: "P", 3: "G", 2: "U", 1: "M"}
        for tier, count, (base, size, _), role in self.fights():
            team = self.build(f"GREEN_{role}", count)
            first = {}
            for cls, slot in self.asked:
                self.assertEqual(first.setdefault(slot, cls), cls, "a redraw keeps its slot's tier")
            row = [first[s] for s in range(size)]
            if tier not in (2, 3):  # her own rows there, since the tuning of 2026-12-17
                self.assertEqual(row, self.promoted(blocks[tier - 1].final_counts), (role, tier))
            if tier in approved:
                self.assertEqual("".join(letters[c] for c in row), approved[tier])
            want = levels(tier, base, size)
            if tier in (2, 3):
                want[0] -= 3
            self.assertEqual([m[2] for m in team], want, (role, tier))

    def test_green_types_and_families(self):
        repeats = {}
        for johto, warp in ((False, False), (True, False), (False, True), (True, True)):
            self.groups(johto=johto, warp=warp)
            for tier, count, _, role in self.fights():
                for _ in range(6):
                    team = self.build(f"GREEN_{role}", count)
                    extra = self.check_types_and_families(team, (role, tier))
                    if extra:
                        repeats[role, tier, johto, warp] = team
        # Only the two-Master rows can run out of new types (Kanto has four ordinary Masters).
        self.assertTrue(all(key[1] == 9 for key in repeats), repeats)

    def test_rarer_foes_raises_every_slot_once(self):
        h = self.harness
        h.write8("wWitchChallenge", RAM["CHALLENGE_INCREASED_RARITY_FOES"])
        rolled = []
        h.register_hook("RogueRollGroupForTier", lambda _: rolled.append(
            (h.read8("wPartyGenSlot"), h.pyboy.register_file.B)))
        for accepted in (0, 1):
            h.write8("wRogueFlagsBitfield", accepted << RAM["BIT_WITCH_ACCEPTED"])
            rolled.clear()
            self.build("GREEN_MINIBOSS", 60)
            tiers = dict(rolled)  # 0 Poke .. 3 Master
            base = [1, 2, 2, 2, 2, 3]
            self.assertEqual([tiers[s] for s in range(6)], [min(3, t + accepted) for t in base])

    # -- legendaries --------------------------------------------------------

    def test_legendary_odds_are_plain_draws(self):
        """At least two legendaries: Red 5 of 23 (3) or 29 (6), Green 2 of 7 (3) or 10 (6)."""
        # Free-running: a fresh seed per team skews the first draw (measured, chi2 52 on 28).
        self.build("RED_CHAMPION", 72)
        n = 700
        for name, johto, want in (("RED_CHAMPION", False, .1073), ("RED_CHAMPION", True, .2693),
                                  ("GREEN_CHAMPION", False, .1429), ("GREEN_CHAMPION", True, .3333)):
            self.groups(johto=johto)
            hits = Counter(sum(m[0] in LEGENDARY for m in self.build(name, 72, reseed=False)) for _ in range(n))
            got = sum(v for k, v in hits.items() if k >= 2) / n
            sigma = (want * (1 - want) / n) ** .5
            print(f"\n{name} johto={johto}: {got:.1%} with two or more, {want:.1%} expected, {dict(hits)}")
            self.assertLess(abs(got - want), 3.5 * sigma, (name, johto, hits))

    # -- Endless ------------------------------------------------------------

    def test_endless_uber_takes_the_slot_before_pikachu(self):
        h = self.harness
        h.write8("wEndlessDepth", 1)
        ubers = {SPECIES[s] for s in ("MEW", "MEWTWO")}
        marker = 1 << SPEC["MSRC_LEGENDARY_BOSS_BIT"]
        forced = [True]
        steps = []

        def at_step(_):
            steps.append(h.read8("wPartyGenSlot"))

        def at_done(_):
            if steps and h.read8("wPartyGenSlot") == steps[-1]:
                h.pyboy.register_file.C = 2 if forced[0] else 1

        h.register_hook("EndlessUberStep", at_step)
        h.register_hook("RollSpreadClass.done", at_done)
        for name, count in (("RED_MINIBOSS", 60), ("RED_CHAMPION", 72), ("GREEN_MINIBOSS", 60),
                            ("GREEN_CHAMPION", 72), ("GIOVANNI_MINIBOSS", 60)):
            h.write8("wRunChampion", CLASSES[name])
            for forced[0] in (True, False):
                steps.clear()
                team = self.build(name, count)
                slot = 4 if name.startswith("RED") else 5
                self.assertEqual(steps, [slot], (name, "one attempt, in that slot"))
                self.assertEqual([i for i, m in enumerate(team) if m[0] in ubers], [slot] if forced[0] else [], name)
                sources = list(h.read_bytes("wPartyGenSlotSource", 6))
                self.assertEqual([i for i, s in enumerate(sources) if s & marker], [slot] if forced[0] else [], name)
                if name.startswith("RED"):
                    self.assertEqual(team[-1][0], SPECIES["PIKACHU"])
        h.write8("wEndlessDepth", 0)
        steps.clear()
        self.build("RED_MINIBOSS", 60)
        self.assertEqual(steps, [])

    def test_green_endless_classes_beat_the_ordinary_floors(self):
        """Masters per team, Green against an ordinary final trainer, by Endless rounds so far."""
        h = self.harness
        h.write8("wEndlessDepth", 1)
        rolled = {}
        h.register_hook("RogueRollGroupForTier", lambda _: rolled.setdefault(
            h.read8("wPartyGenSlot"), h.pyboy.register_file.B))
        # s = 1..4 are fixed: one Master more than the ordinary roster's 2, 2, 3, 4
        for s, masters in ((1, 3), (2, 3), (3, 4), (4, 5)):
            h.write8("wBattleCount", 0)
            rolled.clear()
            self.build("GREEN_MINIBOSS", (8 + s) * 8 + 4 - 72)
            self.assertEqual(sorted(rolled.values()), [2] * (6 - masters) + [3] * masters, s)
        # from s = 5 an ordinary roster is all Master 1 time in 4; Green 3 in 4, never two short
        full = 0
        for _ in range(120):
            rolled.clear()
            self.build("GREEN_MINIBOSS", 14 * 8 + 4 - 72)
            short = list(rolled.values()).count(2)
            self.assertLessEqual(short, 1)
            full += short == 0
        self.assertLess(abs(full / 120 - .75), .15, full)

    # -- cost ---------------------------------------------------------------

    def test_building_stays_quick(self):
        """Draws per slot; a hopeless type search must not stall the battle."""
        h = self.harness
        tries = []
        h.register_hook("ProtagonistDrawMon", lambda _: tries.append(0))
        h.register_hook("EvolvePoolMon", lambda _: tries.__setitem__(-1, tries[-1] + 1) if tries else None)
        for johto in (False, True):
            self.groups(johto=johto)
            for name in ("RED_CHAMPION", "GREEN_CHAMPION"):
                tries.clear()
                for _ in range(60):
                    self.build(name, 72)
                print(f"\n{name} johto={johto}: draws per slot mean {sum(tries) / len(tries):.2f}, "
                      f"max {max(tries)}, at the limit {sum(t >= 40 for t in tries)}/{len(tries)}")
                self.assertLess(sum(tries) / len(tries), 5)
                self.assertLessEqual(max(tries), 40)
