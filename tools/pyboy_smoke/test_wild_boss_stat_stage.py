"""Wild-area boss stat stages (2026-12-22): WildBossStatStage
(engine/battle/init_battle_variables.asm), run by WildBossApplyStatStage right
after "Wild X appeared!".

An armed boss (nonzero wAITier in a wild battle) gets the stages
BossStatStageByRound gives its round and difficulty, exactly as a stat-up move
does in Gen 1: the mod byte 7 -> 8 and the stat recomputed as unmodified x 15/10,
capped at 999. BOSS_STAGE_BEST raises the higher of unmodified Attack and Special,
BOSS_STAGE_SPEED raises Speed. Checked against the table read from the source on
every difficulty across the run; an unarmed wild mon and a trainer battle are left
alone. The text wrapper is not called here (PrintText waits for frames).
"""
from __future__ import annotations

import io

from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
ROUNDS = parse_rgbds_constants(REPO_ROOT / "constants/round_constants.asm")
R = ROUNDS["ROUND_BATTLES"]
COUNTS = [0, 1, R + 1, 2 * R + 1, 3 * R + 1, 4 * R + 1, 5 * R + 1, 6 * R + 1, 7 * R + 1, 8 * R + 1, 90]
DIFFICULTY_ROWS = ("NORMAL", "EASY", "VERY_EASY", "HARD", "VERY_HARD")  # DIFFICULTY_* value order
BEST, SPEED = 1, 2
STATS = ("Attack", "Defense", "Speed", "Special")


def stage_table() -> list[list[int]]:
    """BossStatStageByRound's rows, one per difficulty (S_B = best, S_BS = best + Speed)."""
    text = (REPO_ROOT / "engine/battle/init_battle_variables.asm").read_text(encoding="utf-8")
    body = text.split("BossStatStageByRound:", 1)[1]
    names = {"0": 0, "S_B": BEST, "S_BS": BEST | SPEED}
    rows = []
    for line in body.splitlines():
        code = line.split(";", 1)[0].strip()
        if code.startswith("db "):
            rows.append([names[tok.strip()] for tok in code[3:].split(",")])
        elif code.startswith("assert"):
            break
    return rows


def round_index(count: int) -> int:
    """AIResolveTier's round: (progress - 1) / ROUND_BATTLES, 0 staying 0, capped at 8."""
    return min(max(count - 1, 0) // R, 8)


class WildBossStatStageTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        h = self.harness
        h.boot_fight2(seed=1)
        self.baseline = io.BytesIO()
        h.save_state(self.baseline)
        self.table = stage_table()

    def write_word(self, label: str, value: int) -> None:
        self.harness.write8(label, value >> 8)
        self.harness.write8(label, value & 0xFF, offset=1)

    def run_stage(self, *, difficulty: str, count: int, stats: tuple[int, int, int, int],
                  ai_tier: int = 2, in_battle: int = 1) -> dict:
        h = self.harness
        self.baseline.seek(0)
        h.load_state(self.baseline)
        h.write8("hIsInBattle", in_battle)
        h.write8("wAITier", ai_tier)
        h.write8("wEndlessDepth", 0)
        h.write8("wBattleCount", count)
        mask = RAM["DIFFICULTY_MASK"]
        h.write8("wOptions2", (h.read8("wOptions2") & ~mask) | RAM[f"DIFFICULTY_{difficulty}"])
        for name, value in zip(STATS, stats):
            self.write_word(f"wEnemyMonUnmodified{name}", value)
            self.write_word(f"wEnemyMon{name}", value)
        for i in range(6):
            h.write8("wEnemyMonStatMods", 7, offset=i)
        h.park_before_hijack()

        def capture(hh):
            return {"mods": [hh.read8("wEnemyMonStatMods", i) for i in range(6)],
                    "stats": [hh.read8(f"wEnemyMon{n}") << 8 | hh.read8(f"wEnemyMon{n}", 1) for n in STATS]}
        return h.call_routine("WildBossStatStage", capture=capture)

    @staticmethod
    def expected(flags: int, stats: tuple[int, int, int, int]) -> dict:
        mods, out = [7] * 6, list(stats)
        raise_ = []
        if flags & BEST:
            raise_.append(0 if stats[0] >= stats[3] else 3)
        if flags & SPEED:
            raise_.append(2)
        for i in raise_:
            mods[i] = 8
            out[i] = min(999, stats[i] * 15 // 10)
        return {"mods": mods, "stats": out}

    def test_every_difficulty_and_round_matches_the_table(self) -> None:
        self.assertEqual(len(self.table), len(DIFFICULTY_ROWS))
        stats = (101, 80, 91, 120)  # Special is the higher attacking stat; odd values round down
        for row, difficulty in enumerate(DIFFICULTY_ROWS):
            for count in COUNTS:
                flags = self.table[row][round_index(count)]
                with self.subTest(difficulty=difficulty, count=count, flags=flags):
                    self.assertEqual(self.run_stage(difficulty=difficulty, count=count, stats=stats),
                                     self.expected(flags, stats))

    def test_rounds_5_and_up_are_staged_on_hard(self) -> None:
        hard = self.table[DIFFICULTY_ROWS.index("HARD")]
        self.assertEqual([hard[i] for i in (1, 2)], [0, 0])          # rounds 2-3: none
        self.assertEqual([hard[i] for i in (4, 5)], [BEST | SPEED] * 2)  # rounds 5-6
        self.assertEqual(hard[7], BEST)                                # round 8

    def test_attack_is_raised_when_it_is_higher_and_the_stat_caps_at_999(self) -> None:
        got = self.run_stage(difficulty="HARD", count=4 * R + 1, stats=(700, 80, 90, 300))
        self.assertEqual(got["mods"][:4], [8, 7, 8, 7])
        self.assertEqual(got["stats"], [999, 80, 135, 300])

    def test_unarmed_wild_and_trainer_battles_are_left_alone(self) -> None:
        stats = (100, 80, 90, 120)
        untouched = {"mods": [7] * 6, "stats": list(stats)}
        for name, kw in {"unarmed wild mon": dict(ai_tier=0),
                         "trainer battle": dict(in_battle=2)}.items():
            with self.subTest(case=name):
                self.assertEqual(self.run_stage(difficulty="HARD", count=4 * R + 1, stats=stats, **kw), untouched)
