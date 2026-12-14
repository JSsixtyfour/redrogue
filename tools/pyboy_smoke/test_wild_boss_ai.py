"""Wild-area boss AI (2026-12-13): WildBossArmAI / WildBossAITier
(engine/battle/init_battle_variables.asm) and ChooseEnemyMove's wild branch
(engine/battle/enemy_move_pp.asm).

ARM: WildBossArmAI, at battle start, stores the boss's tier + 1 in wAITier when
IsStageBossBattle says this wild battle is a stage boss and BossAITierByRound gives
the round a tier. Checked against tools/balance/model.boss_ai_tier_raw on every
difficulty across the run, for a Cave/Forest/Facility boss (talked-to sprite 1 on a
procedural map) and the Cemetery boss (wProcCemBossBattle), and left at 0 for an
ordinary wild battle, a Facility fake-ball Voltorb (slot 6) and a trainer battle.

PLAY: the boss's move AI runs in a wild battle, where wEnemyPartyCount and
wEnemyMonPartyPos are whatever the last trainer battle left. A FIGHT 2 battle with a
3-mon enemy party (live reserves to find) is switched to a wild battle at its first
MainInBattleLoop, armed, and played for several enemy decisions: the trainer AI
chooses every move, and none of the switching / post-KO routines (the code that reads
the enemy party) is ever entered. The unarmed control draws at random (no AI call).

HARNESS LIMIT: each ARM case reloads one saved state before its single call.
"""
from __future__ import annotations

import io
import re
import sys

from source_constants import parse_map_constants, parse_rgbds_constants, parse_trainer_constants
from test_smoke import HarnessTestCase, REPO_ROOT

sys.path.insert(0, str(REPO_ROOT / "tools" / "balance"))
import model  # noqa: E402
import parse  # noqa: E402

RAM = parse_rgbds_constants(REPO_ROOT / "constants/ram_constants.asm")
MAPS = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")
SPECIES = parse_rgbds_constants(REPO_ROOT / "constants/pokemon_constants.asm")
MOVES = parse_rgbds_constants(REPO_ROOT / "constants/move_constants.asm")
R = parse.load_round_constants()["ROUND_BATTLES"]
COUNTS = [0, 1, R + 1, 2 * R + 1, 3 * R + 1, 4 * R + 1, 5 * R + 1, 6 * R + 1, 7 * R + 1, 8 * R + 1, 90]


# Entered in a wild battle, and read to be safe there (2026-12-13):
#   TrainerAI         - its third instruction returns for hIsInBattle == 1 ("not a trainer");
#   AIHazeYieldsToKO  - lives in ai_postko.asm but is AI_DAMAGE's helper: it reads only
#                       wBuffer's scores and the active mon's own wEnemyMonMoves.
WILD_SAFE = {"TrainerAI", "AIHazeYieldsToKO"}


def party_reading_routines() -> list[str]:
    """Every global label in the switching and post-KO code, plus the class
    handlers' entry: the AI code that reads the enemy party, less WILD_SAFE."""
    labels = ["AISwitchIfEnoughMons"]
    for rel in ("engine/battle/ai/ai_switching.asm", "engine/battle/ai/ai_postko.asm"):
        for line in (REPO_ROOT / rel).read_text(encoding="utf-8").splitlines():
            m = re.match(r"^([A-Za-z_][A-Za-z0-9_]*)::?(\s|;|$)", line)
            if m:
                labels.append(m.group(1))
    return [label for label in labels if label not in WILD_SAFE]


class WildBossArmTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        h = self.harness
        h.boot_fight2(seed=1)
        self.baseline = io.BytesIO()
        h.save_state(self.baseline)
        self.g = parse.load_all()

    def arm(self, *, difficulty: str, count: int, trainer=False, talked=False, sprite=0,
            cemetery=False, map_name="PROCEDURAL_CAVE_1") -> int:
        h = self.harness
        self.baseline.seek(0)
        h.load_state(self.baseline)
        h.write8("wIsTrainerBattle", 1 if trainer else 0)
        h.write8("hCurMap", MAPS[map_name])
        status = h.read8("wStatusFlags3")
        bit = 1 << RAM["BIT_TALKED_TO_TRAINER"]
        h.write8("wStatusFlags3", status | bit if talked else status & ~bit & 0xFF)
        h.write8("hActiveSpriteIndex", sprite)
        h.write8("wProcCemBossBattle", 1 if cemetery else 0)
        h.write8("wEndlessDepth", 0)
        h.write8("wBattleCount", count)
        mask = RAM["DIFFICULTY_MASK"]
        h.write8("wOptions2", (h.read8("wOptions2") & ~mask) | RAM[f"DIFFICULTY_{difficulty.upper()}"])
        h.write8("wAITier", 0)
        h.park_before_hijack()
        return h.call_routine("WildBossArmAI", capture=lambda hh: hh.read8("wAITier"))

    def test_boss_tier_matches_the_model(self) -> None:
        for difficulty in model.DIFFICULTIES:
            for count in COUNTS:
                want = model.boss_ai_tier_raw(self.g, count, difficulty)
                got = self.arm(difficulty=difficulty, count=count, talked=True, sprite=1)
                with self.subTest(difficulty=difficulty, count=count):
                    self.assertEqual(got, 0 if want is None else want + 1)

    def test_cemetery_boss_is_armed(self) -> None:
        for count in (2 * R + 1, 7 * R + 1):
            want = model.boss_ai_tier_raw(self.g, count, "hard")
            got = self.arm(difficulty="hard", count=count, cemetery=True, map_name="PROCEDURAL_CEMETERY_4")
            with self.subTest(count=count):
                self.assertEqual(got, want + 1)

    def test_non_bosses_stay_random(self) -> None:
        count = 7 * R + 1  # HARD round 8: T2 for a boss
        cases = {"ordinary wild": dict(),
                 "talked, not the boss slot (fake-ball Voltorb)": dict(talked=True, sprite=6),
                 "talked boss slot off a procedural map": dict(talked=True, sprite=1, map_name="REDS_HOUSE_1F"),
                 "trainer battle": dict(trainer=True, talked=True, sprite=1)}
        for name, kw in cases.items():
            with self.subTest(case=name):
                self.assertEqual(self.arm(difficulty="hard", count=count, **kw), 0)


class WildBossPlayTest(HarnessTestCase):
    def play(self, tier: int | None) -> dict:
        """An armed (tier) or unarmed (None) wild battle; returns what the hooks saw."""
        h = self.harness
        opponents = parse_trainer_constants(REPO_ROOT / "constants" / "trainer_constants.asm")
        player = [{"species": SPECIES["SNORLAX"], "level": 70, "moves": [MOVES["GROWL"]]}]
        enemy = [{"species": SPECIES[name], "level": 40,
                  "moves": [MOVES[m] for m in moves]}
                 for name, moves in (("GENGAR", ("HYPNOSIS", "NIGHT_SHADE", "CONFUSE_RAY", "DREAM_EATER")),
                                     ("ARCANINE", ("FLAMETHROWER", "BITE", "TAKE_DOWN", "AGILITY")),
                                     ("STARMIE", ("SURF", "RECOVER", "THUNDERBOLT", "PSYCHIC_M")))]
        h.inject_fight2_spec(player, enemy, trainer_class=opponents["COOLTRAINER_M"], ai_tier=0)
        seen = {"ai_calls": 0, "ai_calls_not_wild": 0, "forbidden": [], "flipped": False}

        def flip(_c) -> None:
            if not seen["flipped"]:
                seen["flipped"] = True
                h.write8("hIsInBattle", 1)          # a wild battle from here on
                h.write8("wIsTrainerBattle", 0)
                h.write8("wTrainerClass", 0)        # InitWildBattle's value
                h.write8("wAITier", 0 if tier is None else tier + 1)  # WildBossArmAI's
        h.register_hook("MainInBattleLoop", flip)

        def ai_call(_c) -> None:
            if seen["flipped"]:
                seen["ai_calls"] += 1
                if h.read8("hIsInBattle") != 1:
                    seen["ai_calls_not_wild"] += 1
        h.register_hook("AIEnemyTrainerChooseMoves", ai_call)
        for label in party_reading_routines():
            if label in h.symbols._symbols:
                h.register_hook(label, lambda _c, name=label: seen["forbidden"].append(name)
                                if seen["flipped"] else None)
        # One enemy move decision = one entry to ChooseEnemyMove.choose (redraws of a
        # PP-less or disabled slot loop at .chooseRandomMove, not here).
        draws = {"n": 0}
        h.register_hook("ChooseEnemyMove.choose",
                        lambda _c: draws.__setitem__("n", draws["n"] + 1) if seen["flipped"] else None)
        from fight2_driver import Fight2Driver
        from run_ai_benchmark import parse_move_powers
        driver = Fight2Driver(h, tier=0, player_policy="best_power",
                              move_powers=parse_move_powers(REPO_ROOT / "data" / "moves" / "moves.asm"))
        driver.boot(4242)
        driver.play(3000, stop=lambda: draws["n"] >= 8)
        seen["draws"] = draws["n"]
        self.assertEqual(h.hook_errors, [], h.hook_errors)
        return seen

    def check_armed(self, tier: int) -> None:
        seen = self.play(tier)
        self.assertTrue(seen["flipped"])
        self.assertGreaterEqual(seen["draws"], 8, seen)
        self.assertEqual(seen["ai_calls"], seen["draws"], f"the AI did not choose every move: {seen}")
        self.assertEqual(seen["ai_calls_not_wild"], 0, seen)
        self.assertEqual(seen["forbidden"], [], f"party-reading AI code ran in a wild battle: {seen}")

    def test_armed_t0(self) -> None:
        self.check_armed(0)

    def test_armed_t1(self) -> None:
        self.check_armed(1)

    def test_armed_t2(self) -> None:
        self.check_armed(2)

    def test_armed_t3(self) -> None:
        self.check_armed(3)

    def test_unarmed_wild_draws_at_random(self) -> None:
        seen = self.play(None)
        self.assertGreaterEqual(seen["draws"], 8, seen)
        self.assertEqual(seen["ai_calls"], 0, seen)
