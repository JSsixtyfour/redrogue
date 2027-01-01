"""Freezing a mon ends the move it was locked into (FOLLOWUPS #145).

The battle loop skips the menu while a mon is charging, Thrashing or using Rage. Freezing kept those
flags, and a frozen mon never thaws by itself, so the player had no menu until it fainted.

Real battles through FIGHT 2: the lock and the freeze both come from moves used in battle. Only the
freeze chance, the enemy's choice and both sides' HP are set.
"""
from __future__ import annotations

import unittest
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants, parse_trainer_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
FROZEN = 1 << 5
THRASHING, CHARGING, INVULNERABLE = 1 << 1, 1 << 4, 1 << 6  # status 1
PUMPED, RECHARGE, RAGE, SEEDED = 1 << 2, 1 << 5, 1 << 6, 1 << 7  # status 2
NO_GUARD = 1 << 3  # BIT_SPECIAL_FORM in the catch rate byte, on a Machamp
BLANK = 0x7F
LOCKS = (("SKULL_BASH", 1, CHARGING), ("THRASH", 1, THRASHING), ("RAGE", 2, RAGE))


class FrozenLockedMoveTest(unittest.TestCase):
    def battle(self, player: list[str], enemy: list[str], *, player_locked: bool, no_guard=False):
        """The locked side is Jolteon, so it always moves first. `log` has one entry per turn.
        no_guard: a No Guard Machamp instead, the only mon that can be frozen in mid Fly or Dig."""
        species = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
        moves = parse_rgbds_constants(ROOT / "constants/move_constants.asm")
        trainers = parse_trainer_constants(ROOT / "constants/trainer_constants.asm")
        fast, slow = species["MACHAMP" if no_guard else "JOLTEON"], species["SNORLAX"]
        h = RedRogueHarness(ROOT, ARTIFACTS)
        self.addCleanup(h.close)
        h.inject_fight2_spec(
            [{"species": fast if player_locked else slow, "level": 50, "moves": [moves[m] for m in player]}],
            [{"species": slow if player_locked else fast, "level": 50, "moves": [moves[m] for m in enemy]}],
            trainer_class=trainers["COOLTRAINER_M"], ai_tier=0)
        side, foe = ("Player", "Battle") if player_locked else ("Enemy", "Enemy")
        log: list[dict] = []

        def picture() -> int:
            """Tiles of the locked side's picture that are on screen."""
            row, column = (5, 1) if player_locked else (0, 12)
            return sum(h.read8("wTileMap", offset=(row + y) * 20 + column + x) != BLANK
                       for y in range(7) for x in range(7))

        def turn() -> None:
            if no_guard and not log:
                label = f"w{foe}MonCatchRate"
                h.write8(label, h.read8(label) | NO_GUARD)
            for mon in ("wBattleMon", "wEnemyMon"):  # nobody faints
                for i in (0, 1):
                    h.write8(mon + "HP", h.read8(mon + "MaxHP", offset=i), offset=i)
            log.append({"s1": h.read8(f"w{side}BattleStatus1"), "s2": h.read8(f"w{side}BattleStatus2"),
                        "status": h.read8(f"w{foe}MonStatus"), "menu": 0, "acted": []})

        def freeze_lands() -> None:
            h.pyboy.register_file.B = 255
            log[-1]["locked"] = (h.read8(f"w{side}BattleStatus1"), h.read8(f"w{side}BattleStatus2"))
            # unrelated effects that must survive
            h.write8(f"w{side}BattleStatus2", h.read8(f"w{side}BattleStatus2") | PUMPED | SEEDED)

        def menu() -> None:
            if log:
                log[-1]["menu"] += 1
                log[-1]["picture"] = picture()

        def acted() -> None:
            if log:
                log[-1]["acted"].append(h.read8("wPlayerSelectedMove"))

        h.hook_flag("MainInBattleLoop.mainLoopPlayerAlive", action=turn)
        h.hook_flag("FreezeBurnParalyzeEffect.regular_effectiveness" + ("2" if player_locked else ""),
                    action=freeze_lands)
        h.hook_flag("DisplayBattleMenu", action=menu)
        h.hook_flag("PlayerCanExecuteMove", action=acted)
        h.boot_fight2(seed=1)
        return h, log, moves

    def play_until(self, h, log, turns: int) -> None:
        for _ in range(900):
            if len(log) >= turns:
                return
            h.tap("a", 1)
            h.tick(8)
        self.fail(f"only {len(log)} of {turns} turns: {log}")

    def check_cleared(self, log: list[dict], byte: int, bit: int) -> dict:
        frozen = next((i for i, t in enumerate(log) if t["status"] == FROZEN), None)
        self.assertIsNotNone(frozen, "the freeze never landed")
        self.assertTrue(log[frozen - 1]["locked"][byte - 1] & bit, "it was never locked in: this proves nothing")
        after = log[frozen]
        self.assertEqual(after["s1"] & (THRASHING | CHARGING | INVULNERABLE), 0, "still locked in")
        self.assertEqual(after["s2"] & (RECHARGE | RAGE), 0, "still locked in")
        self.assertEqual(after["s2"] & (PUMPED | SEEDED), PUMPED | SEEDED, "an unrelated effect was lost")
        return after

    def test_player_gets_the_menu_back(self) -> None:
        for move, byte, bit in LOCKS:
            with self.subTest(move=move):
                h, log, _ = self.battle([move], ["ICE_BEAM"], player_locked=True)
                self.play_until(h, log, 3)
                after = self.check_cleared(log, byte, bit)
                self.assertGreater(after["menu"], 0, "no battle menu while frozen")

    def test_enemy_is_released_too(self) -> None:
        for move, byte, bit in LOCKS:
            with self.subTest(move=move):
                h, log, _ = self.battle(["ICE_BEAM"], [move], player_locked=False)
                self.play_until(h, log, 2)
                self.check_cleared(log, byte, bit)

    def test_mon_frozen_in_mid_fly_or_dig_is_drawn_again(self) -> None:
        for move in ("FLY", "DIG"):
            for player_locked in (True, False):
                with self.subTest(move=move, player_locked=player_locked):
                    sides = ([move], ["ICE_BEAM"]) if player_locked else (["ICE_BEAM"], [move])
                    h, log, _ = self.battle(*sides, player_locked=player_locked, no_guard=True)
                    self.play_until(h, log, 3)
                    after = self.check_cleared(log, 1, INVULNERABLE)
                    self.assertEqual(after["picture"], log[0]["picture"], "its picture is still hidden")
                    self.assertGreater(after["picture"], 0)

    def test_thawed_mon_acts_from_the_menu_not_from_the_old_charge(self) -> None:
        h, log, moves = self.battle(["SKULL_BASH", "STRENGTH"], ["ICE_BEAM", "FLAMETHROWER"], player_locked=True)
        h.hook_flag("MoveSelectionMenu", action=lambda: h.write8("wPlayerMoveListIndex", int(len(log) > 1)))
        h.hook_flag("ExecuteEnemyMove", action=lambda: h.write8(
            "wEnemySelectedMove", moves["ICE_BEAM" if len(log) == 1 else "FLAMETHROWER"]))
        self.play_until(h, log, 4)
        self.assertEqual([t["status"] for t in log[:3]], [0, FROZEN, 0], "frozen on turn 1, thawed on turn 2")
        self.assertEqual(log[1]["acted"], [], "it acted while frozen")
        self.assertEqual(log[2]["acted"], [moves["STRENGTH"]], "the old charge came out after the thaw")


if __name__ == "__main__":
    unittest.main()
