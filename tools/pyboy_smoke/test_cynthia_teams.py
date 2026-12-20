"""The teams Cynthia fields, built by the real ReadTrainer (CYNTHIA_PLAN_2026-12-19.md, phase 2).

Her field class is a stage event at mini-boss strength: the stage-event size and level curve, her own
rarity rows (the final route trainer's with the weakest slot one tier rarer, checked against
trainer_difficulty_settings), and the Time Warp group weighted CYNTHIA_WARP_WEIGHT times in the group
roll. Her Champion class is Green's Champion shape on her row 9. The weight is a one-draw state: the
byte that carries it must be zero after every build, and with it zero the roller's counts are the
plain ones.
"""
import sys

from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants, parse_trainer_class_indexes
from test_smoke import REPO_ROOT, HarnessTestCase

sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
import parse  # noqa: E402

CLASSES = parse_trainer_class_indexes(REPO_ROOT / "constants/trainer_constants.asm")
EVENTS = parse_rgbds_constants(REPO_ROOT / "constants/event_constants.asm")
BALANCE = parse_rgbds_constants(REPO_ROOT / "constants/balance_constants.asm")
GROUPS = parse_rgbds_constants(REPO_ROOT / "constants/rogue_species_groups.asm")
SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
MONS = parse.load_species()
FAMILY = {MONS[k].internal_id: v for k, v in parse.trainer_families(MONS).items()}
LEGENDARY = {SPECIES[n] for n in ("ARTICUNO", "ZAPDOS", "MOLTRES", "RAIKOU", "ENTEI", "SUICUNE")}

STRUCT, MON_TYPE1, MON_LEVEL = 0x2C, 0x05, 0x21
WARP = GROUPS["SPECIES_GROUP_WARP"]
WEIGHT = 1 << BALANCE["CYNTHIA_WARP_WEIGHT_SHIFT"]
# GetRandMon's inverted classes (4 Poke .. 1 Master) -> the roller's tier ids (0 Poke .. 3 Master)
TIER_OF_CLASS = {4: 0, 3: 1, 2: 2, 1: 3}


def stage_curve(tier):
    return (BALANCE[f"STAGE_EVENT_R{tier}_MONS"], BALANCE[f"STAGE_EVENT_R{tier}_BASE"],
            BALANCE[f"STAGE_EVENT_R{tier}_STEP"])


class CynthiaTeamTest(HarnessTestCase):
    def setUp(self):
        super().setUp()
        h = self.harness
        h.boot_to_lobby()
        session = isolated_routine_calls(h)
        session.__enter__()
        self.addCleanup(session.__exit__, None, None, None)
        for name in ("wEndlessDepth", "wLinkState", "wGymLeaderNo", "wMoneyMatchState", "wRogueFlagsBitfield",
                     "wWitchChallenge", "wLegendaryBossSpecies", "wRoguePreferGroup"):
            h.write8(name, 0)
        h.set_difficulty("HARD")
        self.groups(warp=True)
        self.seed = 0
        self.asked = []   # (class, slot) of every rarity draw
        self.rolled = []  # (tier, group, preference byte) of every group roll during a build

        def on_rand_mon(_):
            self.asked.append((h.pyboy.register_file.E, h.read8("wPartyGenSlot")))

        def on_found(_):
            self.rolled.append((h.pyboy.register_file.B, h.pyboy.register_file.C, h.read8("wRoguePreferGroup")))

        h.register_hook("GetRandMonFar", on_rand_mon)
        h.register_hook("RogueRollGroupForTier.found", on_found)

    def groups(self, johto=False, warp=False):
        h = self.harness
        for name, on in (("EVENT_JOHTO_ACTIVATED", johto), ("EVENT_KANTO_TIMEWARP_ACTIVATED", warp)):
            address = h.address("wEventFlags") + EVENTS[name] // 8
            bit = 1 << EVENTS[name] % 8
            value = h.pyboy.memory[address]
            h.pyboy.memory[address] = value | bit if on else value & ~bit
        h.write_sram_bytes("sRogueSpeciesGroupsEnabled", [1 | johto << 1 | warp << 2], bank=1)

    def build(self, name, count, trainer_no=1, reseed=True):
        """One ReadTrainer: a list of (species, level, type1)."""
        h = self.harness
        if reseed:
            self.seed += 1
            h.seed_rng((self.seed & 255, self.seed >> 8, 23, 71))
        h.write8("wBattleCount", count)
        h.write8("wTrainerClass", CLASSES[name])
        h.write8("wTrainerNo", trainer_no)
        self.asked.clear()
        self.rolled.clear()
        h.call_routine("ReadTrainer", limit=60000)
        self.assertEqual(h.read8("wRoguePreferGroup"), 0, "the preference must not outlive the build")
        n = h.read8("wEnemyPartyCount")
        raw = h.read_bytes("wEnemyMons", n * STRUCT)
        return [(raw[i * STRUCT], raw[i * STRUCT + MON_LEVEL], raw[i * STRUCT + MON_TYPE1]) for i in range(n)]

    def fights(self):
        """(tier, wBattleCount, wTrainerNo, class) for every field round and the Champion."""
        for tier in range(1, 10):
            yield tier, min((tier - 1) * 8 + 4, 68), tier, "CYNTHIA"
        yield 9, 72, 1, "CYNTHIA_CHAMPION"

    @staticmethod
    def promoted(counts):
        row = [4 - c for c, n in enumerate(counts) for _ in range(n)]
        row[0] = max(1, row[0] - 1)
        return sorted(row, reverse=True)

    def test_rows_sizes_and_levels(self):
        blocks = parse._blocks("trainer_difficulty_settings")
        champion = (BALANCE["CHAMPION_R1_MONS"], BALANCE["CHAMPION_BASE_LEVEL"], BALANCE["CHAMPION_LEVEL_STEP"])
        for tier, count, number, name in self.fights():
            team = self.build(name, count, number)
            size, base, step = champion if name == "CYNTHIA_CHAMPION" else stage_curve(tier)
            first = {}
            for cls, slot in self.asked:
                self.assertEqual(first.setdefault(slot, cls), cls, "a redraw keeps its slot's tier")
            row = [first[s] for s in range(size)]
            self.assertEqual(row, self.promoted(blocks[tier - 1].final_counts), (name, tier))
            self.assertEqual([m[1] for m in team], [base + i * step for i in range(size)], (name, tier))
            families = [FAMILY[m[0]] for m in team]
            self.assertEqual(len(set(families)), len(team), (name, tier, team))

    def test_every_group_roll_in_her_build_carries_the_warp_preference(self):
        for tier, count, number, name in self.fights():
            self.build(name, count, number)
            self.assertTrue(self.rolled, (name, tier))
            self.assertEqual({p for _, _, p in self.rolled}, {WARP + 1}, (name, tier))

    def test_green_and_red_draw_without_it(self):
        for name, count in (("GREEN_MINIBOSS", 28), ("GREEN_CHAMPION", 72), ("RED_CHAMPION", 72)):
            self.build(name, count)
            self.assertEqual({p for _, _, p in self.rolled}, {0} if self.rolled else set(), name)

    def test_weighted_count_only_moves_the_named_group(self):
        h = self.harness
        bank, entry = h.symbols.get("RogueGetTierBaseCount")
        for johto in (False, True):
            self.groups(johto=johto, warp=True)
            for prefer in (0, WARP + 1):
                for group in range(3):
                    for tier in range(4):
                        def arguments(_, group=group, tier=tier):
                            h.pyboy.register_file.A = group
                            h.pyboy.register_file.B = tier
                            h.pyboy.register_file.C = group
                        counts = []
                        for byte in (0, prefer):
                            h.write8("wRoguePreferGroup", byte)
                            h.pyboy.hook_register(bank, entry, arguments, None)
                            try:
                                h.call_routine("RogueGetTierBaseCount")
                            finally:
                                h.pyboy.hook_deregister(bank, entry)
                            counts.append(h.last_call_registers["A"])
                        want = counts[0] * (WEIGHT if prefer == group + 1 else 1)
                        self.assertEqual(counts[1], want, (johto, prefer, group, tier))
        h.write8("wRoguePreferGroup", 0)

    def test_warp_share_follows_the_weight(self):
        """The share of group rolls won by Warp, per tier, against the weighted counts."""
        rarity = parse.load_rarity()
        for johto in (False, True):
            self.groups(johto=johto, warp=True)
            active = ("KANTO", "JOHTO", "WARP") if johto else ("KANTO", "WARP")
            won, total = {}, {}
            for _ in range(24):
                for tier, count, number, name in ((8, 60, 8, "CYNTHIA"), (9, 72, 1, "CYNTHIA_CHAMPION"),
                                                  (5, 36, 5, "CYNTHIA")):
                    self.build(name, count, number)
                    for t, group, _ in self.rolled:
                        total[t] = total.get(t, 0) + 1
                        won[t] = won.get(t, 0) + (group == WARP)
            for t in total:
                counts = {g: len(parse.base_species_for_tier(rarity, g, t, active)) for g in active}
                want = counts["WARP"] * WEIGHT / (counts["WARP"] * WEIGHT + sum(
                    v for g, v in counts.items() if g != "WARP"))
                got = won[t] / total[t]
                sigma = (want * (1 - want) / total[t]) ** .5
                print(f"\njohto={johto} tier {t}: Warp {got:.1%} of {total[t]}, {want:.1%} expected")
                self.assertLess(abs(got - want), 4 * sigma + .02, (johto, t, won[t], total[t]))

    def test_narrow_pools_stay_quick(self):
        """Four Ultra slots in Kanto + Warp: Warp Ultra has two families, so redraws must fall back."""
        h = self.harness
        tries = []
        h.register_hook("ProtagonistDrawMon", lambda _: tries.append(0))
        h.register_hook("EvolvePoolMon", lambda _: tries.__setitem__(-1, tries[-1] + 1) if tries else None)
        for johto in (False, True):
            self.groups(johto=johto, warp=True)
            tries.clear()
            for _ in range(40):
                team = self.build("CYNTHIA_CHAMPION", 72)
                self.assertEqual(len({FAMILY[m[0]] for m in team}), len(team), team)
            print(f"\njohto={johto}: draws per slot mean {sum(tries) / len(tries):.2f}, max {max(tries)}")
            self.assertLess(sum(tries) / len(tries), 6)
            self.assertLessEqual(max(tries), 40)

    def test_endless_row_and_uber(self):
        """Her Champion takes one Endless Uber attempt on its last slot; her field team takes none."""
        h = self.harness
        h.write8("wEndlessDepth", 1)
        steps = []
        h.register_hook("EndlessUberStep", lambda _: steps.append(h.read8("wPartyGenSlot")))
        h.write8("wRunChampion", CLASSES["CYNTHIA_CHAMPION"])
        steps.clear()
        self.build("CYNTHIA_CHAMPION", 72)
        self.assertEqual(steps, [5])
        steps.clear()
        self.build("CYNTHIA", 60, 9)
        self.assertEqual(steps, [])
