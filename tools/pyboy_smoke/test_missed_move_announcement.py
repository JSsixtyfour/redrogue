"""A status move that misses or fails must leave "<mon> used <move>!" up long enough to read.

That line ends in `done`, so nothing waits for a button after it. Until
2026-12-15 a missed confusion, poison or paralysis move went straight on to
"attack missed!", which redraws the text box: with instant text the
announcement was gone within a few frames. This measures the frames between
the announcement finishing and the next text box, for both sides. Mist, Conversion
and Transform had the same zero wait before "But, it failed!".
"""
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
INVULNERABLE_MASK = 1 << 6
TEXT_DELAY_MASK = 0b111
WAIT = parse_rgbds_constants(ROOT / "constants/battle_constants.asm")["MOVE_ANNOUNCE_DELAY"]
# Disable runs on through the damage path, whose crit-text step adds 20.
EXTRA = {"DISABLE": 20}
# Player moves made to fail by a flag that is set as the move is announced.
FAIL_FLAG = {
    "MIST": ("wPlayerBattleStatus2", 1 << 1),
    "FOCUS_ENERGY": ("wPlayerBattleStatus2", 1 << 2),
    "REFLECT": ("wPlayerBattleStatus3", 1 << 2),
    "SUBSTITUTE": ("wPlayerBattleStatus2", 1 << 4),
    "CONVERSION": ("wEnemyBattleStatus1", INVULNERABLE_MASK),
    "TRANSFORM": ("wEnemyBattleStatus1", INVULNERABLE_MASK),
    "RECOVER": None,  # fails at full HP
}


class MissedMoveAnnouncementTest(unittest.TestCase):
    def measure(self, player_moves, enemy_moves, turns, enemy_turn=False):
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts")
        try:
            def mon(name, names):
                return {"species": species[name], "level": 50, "moves": [moves[m] for m in names]}

            h.inject_fight2_spec([mon("JOLTEON", player_moves)], [mon("SNORLAX", enemy_moves)],
                                 trainer_class=trainers["COOLTRAINER_M"], ai_tier=0)
            h.boot_fight2(seed=1)
            h.write8("wOptions", h.read8("wOptions") & ~TEXT_DELAY_MASK)  # instant text

            side = 1 if enemy_turn else 0
            target = "wPlayerBattleStatus1" if enemy_turn else "wEnemyBattleStatus1"
            move_num = "wEnemyMoveNum" if enemy_turn else "wPlayerMoveNum"
            names = {moves[m]: m for m in (enemy_moves if enemy_turn else player_moves)}
            state = {"announced": None, "missed": False}
            gaps: dict[str, int] = {}

            def announced():
                name = names.get(h.read8(move_num))
                fails = name in FAIL_FLAG and not enemy_turn
                state.update(announced=h.pyboy.frame_count, missed=fails)
                if fails and FAIL_FLAG[name]:
                    label, mask = FAIL_FLAG[name]
                    h.write8(label, h.read8(label) | mask)

            def force_miss():
                if h.read8("hWhoseTurn") == side and state["announced"] is not None:
                    state["missed"] = True
                    h.write8(target, h.read8(target) | INVULNERABLE_MASK)

            def next_text():
                if state["announced"] is None or h.read8("hWhoseTurn") != side:
                    return
                if state["missed"]:
                    name = names[h.read8(move_num)]
                    gaps[name] = h.pyboy.frame_count - state["announced"]
                    if FAIL_FLAG.get(name) and not enemy_turn:
                        label, mask = FAIL_FLAG[name]
                        h.write8(label, h.read8(label) & ~mask)
                    h.write8(target, h.read8(target) & ~INVULNERABLE_MASK)
                state["announced"] = None

            # Each is the first call after that side's DisplayUsedMoveText.
            h.hook_flag("EnemyMoveExecuted" if enemy_turn else "AITrackSeenPlayerMove", action=announced)
            h.hook_flag("MoveHitTest", action=force_miss)
            h.hook_flag("PrintText", action=next_text)
            h.hook_flag("DisplayBattleMenu", action=lambda: h.write8("wBattleAndStartSavedMenuItem", 0))
            slot = lambda: min(len(gaps), len(player_moves) - 1)
            h.hook_flag("MoveSelectionMenu",
                        action=lambda: h.write8("wPlayerMoveListIndex", 0 if enemy_turn else slot()))
            for _ in range(3000):
                h.tap("a", 1)
                h.tick(8)
                if len(gaps) >= turns:
                    break
            self.assertFalse(h.hook_errors)
            self.assertEqual(len(gaps), turns, (gaps, h.diagnostic_state()))
            return gaps
        finally:
            h.close()

    def check(self, gaps):
        bad = {m: g for m, g in gaps.items() if abs(g - WAIT - EXTRA.get(m, 0)) > 2}
        self.assertFalse(bad, f"frames between the announcement and the next text: {gaps}")

    def test_player_confusion_poison_paralysis_disable(self):
        self.check(self.measure(["CONFUSE_RAY", "POISONPOWDER", "THUNDER_WAVE", "DISABLE"], ["SPLASH"], 4))

    def test_player_sleep_stat_mimic_damage(self):
        self.check(self.measure(["HYPNOSIS", "GROWL", "MIMIC", "TACKLE"], ["SPLASH"], 4))

    def test_player_failures(self):
        self.check(self.measure(["MIST", "CONVERSION", "TRANSFORM", "FOCUS_ENERGY"], ["SPLASH"], 4))

    def test_player_failures_2(self):
        self.check(self.measure(["REFLECT", "SUBSTITUTE", "RECOVER", "LEECH_SEED"], ["SPLASH"], 4))

    def test_enemy_confusion(self):
        self.check(self.measure(["SPLASH"], ["CONFUSE_RAY"], 1, enemy_turn=True))


if __name__ == "__main__":
    unittest.main()
