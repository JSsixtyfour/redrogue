"""A real battle turn with the player locked into Skull Bash (2026-12-26).

A Snorlax shows Swift or Quick Attack, charges Skull Bash, and is locked into it on turn 3.
Electrode would be knocked out by it but can knock Snorlax out first (with Strength, or by
hiding with Dig). It used to flee instead, because it still feared the move it had seen.
Every choice goes through the menus; only HP is set, at the start of each turn.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
CHARGING_UP = 1 << 4


def play(root: Path, tier: int, shown: str, finisher: str, picks: tuple[int, ...], turns: int = 3,
         seed: int = 1) -> list[dict]:
    """Play `turns` turns and return them. picks: Snorlax's move slot for each turn
    (0 Skull Bash, 1 `shown`, 2 Growl, 3 Strength); a locked turn has no menu and ignores it."""
    species = parse_rgbds_constants(root / "constants/pokemon_constants.asm")
    moves = parse_rgbds_constants(root / "constants/move_constants.asm")
    trainers = parse_trainer_constants(root / "constants/trainer_constants.asm")
    names = {v: k for k, v in moves.items() if 0 < v <= moves["STRUGGLE"]}
    h = RedRogueHarness(root, root / "tools/pyboy_smoke/artifacts")
    log: list[dict] = []
    done: list[bool] = []

    def word(label: str) -> int:
        return int.from_bytes(bytes(h.read_bytes(label, 2)), "big")

    def put(label: str, value: int) -> None:
        h.write8(label, value >> 8)
        h.write8(label, value & 255, offset=1)

    def mon(name: str, *attacks: str) -> dict:
        return {"species": species[name], "level": 50, "moves": [moves[m] for m in attacks]}

    def turn_starts() -> None:
        if len(log) >= turns:
            done.append(True)
            return
        if len(log) < 3:
            low = len(log) == 2  # turn 3: each side can knock the other out
            put("wEnemyMonHP", word("wEnemyMonMaxHP") // 4 + 2 if low else word("wEnemyMonMaxHP"))
            put("wBattleMonHP", 5 if low else 100)
        log.append({"locked": bool(h.read8("wPlayerBattleStatus1") & CHARGING_UP),
                    "seen": h.revealed_player_moves(0), "enemy_hp": word("wEnemyMonHP"),
                    "player_hp": word("wBattleMonHP"), "events": []})

    def event(text: str, label: str | None = None) -> None:
        if log and not done:
            log[-1]["events"].append(f"{text} {names.get(h.read8(label), '?')}" if label else text)

    def player_faints() -> None:
        event("player faints")
        done.append(True)

    try:
        h.inject_fight2_spec(
            [mon("SNORLAX", "SKULL_BASH", shown, "GROWL", "STRENGTH"), mon("RATTATA", "GROWL")],
            [mon("ELECTRODE", finisher), mon("GEODUDE", "ROCK_THROW")],
            trainer_class=trainers["COOLTRAINER_M"], ai_tier=tier)
        h.hook_flag("MainInBattleLoop.mainLoopPlayerAlive", action=turn_starts)
        h.hook_flag("DisplayBattleMenu", action=lambda: h.write8("wBattleAndStartSavedMenuItem", 0))
        h.hook_flag("MoveSelectionMenu", action=lambda: h.write8(
            "wPlayerMoveListIndex", picks[min(len(log), len(picks)) - 1]))
        h.hook_flag("SwitchEnemyMon", action=lambda: event("AI switches"))
        h.hook_flag("ExecuteEnemyMove", action=lambda: event("AI", "wEnemySelectedMove"))
        h.hook_flag("ExecutePlayerMove", action=lambda: event("player", "wPlayerSelectedMove"))
        h.hook_flag("HandlePlayerMonFainted", action=player_faints)
        h.boot_fight2(seed=seed)
        for _ in range(1500):
            if done:
                break
            h.tap("a", 1)
            h.tick(8)
        return log
    finally:
        h.close()


class LockedTurnTest(unittest.TestCase):
    def third(self, *args, **kwargs) -> dict:
        log = play(ROOT, *args, **kwargs)
        self.assertGreaterEqual(len(log), 3, log)
        return log[2]

    def test_a_shown_quick_attack_does_not_stop_the_finish(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                turn = self.third(tier, "QUICK_ATTACK", "STRENGTH", (1, 0))
                self.assertTrue(turn["locked"])
                self.assertIn(1, turn["seen"])
                self.assertEqual(turn["events"], ["AI STRENGTH", "player faints"], turn)

    def test_a_shown_swift_does_not_stop_dig(self) -> None:
        for tier in (2, 3):
            with self.subTest(tier=tier):
                log = play(ROOT, tier, "SWIFT", "DIG", (1, 0, 0, 2), turns=4)
                self.assertTrue(log[2]["locked"])
                self.assertIn(1, log[2]["seen"])
                self.assertEqual(log[2]["events"], ["AI DIG", "player SKULL_BASH"], log)
                self.assertEqual(log[3]["events"], ["AI DIG", "player faints"], log)

    def test_without_a_lock_both_are_still_feared(self) -> None:
        # Quick Attack alone would not knock Electrode out, so Strength has been shown too.
        for shown, finisher, picks in (("QUICK_ATTACK", "STRENGTH", (1, 3, 1)), ("SWIFT", "DIG", (1, 1, 1))):
            with self.subTest(shown):
                turn = self.third(2, shown, finisher, picks)
                self.assertFalse(turn["locked"])
                self.assertEqual(turn["events"][0], "AI switches", turn)

    def test_nothing_shown_finishes_as_before(self) -> None:
        turn = self.third(2, "QUICK_ATTACK", "STRENGTH", (2, 0))
        self.assertTrue(turn["locked"])
        self.assertNotIn(1, turn["seen"])
        self.assertEqual(turn["events"], ["AI STRENGTH", "player faints"], turn)


if __name__ == "__main__":
    unittest.main()
