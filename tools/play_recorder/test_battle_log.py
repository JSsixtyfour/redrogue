"""The battle log only watches: a battle plays the same with it, and it describes what happened.

Uses a FIGHT 2 battle on pokeblue_debug. See README.md to run.
"""
from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import battle_log  # noqa: E402  (adds tools/pyboy_smoke to the path)
import core  # noqa: E402
from ai_telemetry import parse_move_powers  # noqa: E402
from fight2_driver import Fight2Driver  # noqa: E402
from harness import RedRogueHarness  # noqa: E402

THREE_BYTES = {0x01, 0x08, 0x11, 0x21, 0x31, 0xC2, 0xC3, 0xC4, 0xCA, 0xCC, 0xCD, 0xD2, 0xD4, 0xDA, 0xDC, 0xEA, 0xFA}
TWO_BYTES = {0x06, 0x0E, 0x10, 0x16, 0x18, 0x1E, 0x20, 0x26, 0x28, 0x2E, 0x30, 0x36, 0x38, 0x3E, 0xC6, 0xCB, 0xCE,
             0xD6, 0xDE, 0xE0, 0xE6, 0xE8, 0xEE, 0xF0, 0xF6, 0xF8, 0xFE}
JUMPS = {0xC2, 0xC3, 0xC4, 0xCA, 0xCC, 0xCD, 0xD2, 0xD4, 0xDA, 0xDC}
SHORT_JUMPS = {0x18, 0x20, 0x28, 0x30, 0x38}
NO_FALL_THROUGH = {0x18, 0xC3, 0xC9, 0xCD, 0xD9, 0xE9}


def next_addresses(rom: bytes, bank: int, address: int) -> set[int]:
    """Where the instruction at bank:address can go next (returns and rst are not followed)."""
    at = address if address < 0x4000 else bank * 0x4000 + address - 0x4000
    opcode = rom[at]
    length = 3 if opcode in THREE_BYTES else 2 if opcode in TWO_BYTES else 1
    result = set() if opcode in NO_FALL_THROUGH else {address + length}
    if opcode in JUMPS:
        result.add(rom[at + 1] | rom[at + 2] << 8)
    if opcode in SHORT_JUMPS:
        result.add(address + 2 + (rom[at + 1] ^ 0x80) - 0x80)
    return result


def back_to_back(rom: bytes, hooks) -> list[tuple]:
    hooks = set(hooks)
    return [((bank, address), (other, target)) for bank, address in sorted(hooks)
            for target in next_addresses(rom, bank, address)
            for other in ([0] if target < 0x4000 else [bank] if bank else range(1, len(rom) // 0x4000))
            if (other, target) in hooks]


class BattleLogTest(unittest.TestCase):
    def play(self, seed: int, tier: int, logged: bool):
        with tempfile.TemporaryDirectory() as artifacts:
            harness = RedRogueHarness(battle_log.ROOT, Path(artifacts))
            log = battle_log.BattleLog(harness) if logged else None
            driver = Fight2Driver(harness, player_policy="early_switcher", tier=tier,
                                  move_powers=parse_move_powers(battle_log.ROOT / "data/moves/moves.asm"))
            driver.boot(seed)
            result = driver.play(6000)
            state = (result, harness.pyboy.frame_count, core.ram_hash(harness.pyboy))
            for _ in range(60):  # past the closing text, to EndOfBattle
                if not harness.read8("hIsInBattle"):
                    break
                harness.tap("a")
                harness.tick(20)
            hooks = set(harness._registered_hooks)
            harness.close()
        return state, log, hooks

    def test_hooks_are_never_back_to_back(self):
        """PyBoy steps one instruction past a hook. If that lands on another hook, the second can fire early:
        measured 2026-12-23 with MainInBattleLoop.battleMenu (`call DisplayBattleMenu`) and DisplayBattleMenu."""
        rom = (battle_log.ROOT / "pokeblue_debug.gbc").read_bytes()
        symbols = core.load_symbols(battle_log.ROOT / "pokeblue_debug.sym")
        known = [symbols["MainInBattleLoop.battleMenu"], symbols["DisplayBattleMenu"]]
        self.assertEqual(back_to_back(rom, known), [tuple(known)])
        with tempfile.TemporaryDirectory() as artifacts:
            harness = RedRogueHarness(battle_log.ROOT, Path(artifacts))
            battle_log.BattleLog(harness)
            hooks = set(harness._registered_hooks)
            harness.close()
        self.assertGreater(len(hooks), 30)
        # The test bot and the Claude player hook these too.
        hooks |= {symbols[name] for name in ("DisplayBattleMenu", "MoveSelectionMenu", "PartyMenuInit")}
        names = {place: name for name, place in symbols.items() if place in hooks}
        pairs = [(names[a], names[b]) for a, b in back_to_back(rom, hooks)]
        # In the shared telemetry, and harmless there: both only read the scores, which an interrupt never
        # changes, so an early or repeated call records the same values (its timing can be a little off).
        self.assertEqual(pairs, [("AIEnemyTrainerChooseMoves.layersDone", "AIRunPersonality")])

    def test_tier_3_battle(self):
        self.check_battle(17, 3)

    def test_tier_1_battle(self):
        self.check_battle(5, 1)

    def check_battle(self, seed: int, tier: int) -> None:
        plain, _, _ = self.play(seed, tier, False)
        logged, log, _ = self.play(seed, tier, True)
        self.assertIn(plain[0], ("win", "loss"))
        self.assertEqual(logged, plain)
        self.assertEqual(log.errors + log.telemetry.errors, [])
        self.assertEqual(len(log.battles), 1)
        battle = log.battles[0]
        self.assertEqual(battle["result"], "won" if plain[0] == "win" else "lost")
        self.assertEqual(battle["tier"], tier)
        self.assertGreater(len(battle["turns"]), 3)
        scored = 0
        for turn in battle["turns"]:
            self.assertIn("you_did", turn)
            self.assertIn("ai_did", turn)
            if turn.get("ai_scores"):
                scored += 1
                for item in turn["ai_scores"]:  # the parts explain the whole
                    if item["score"] is not None:
                        self.assertEqual(20 + sum(item["why"].values()), item["score"], item)
                known = [item["move"] for item in turn["ai_scores"]]
                self.assertTrue(turn["ai_did"] in known + ["STRUGGLE", "(cannot move)"]
                                or turn["ai_did"].startswith("switch to "), turn["ai_did"])
        self.assertGreater(scored, 0)
        self.assertIn("## 1. ", battle_log.render(log.battles, "test"))


class MarksTest(unittest.TestCase):
    def test_marks_land_on_their_turn(self):
        battles = [{"frame": 100, "end_frame": 500, "turns": [{"frame": 150}, {"frame": 300}]}]
        self.assertEqual(battle_log.place_marks(battles, [[50, "mark", 1], [310, "mark", 2]]), 1)
        self.assertEqual([turn.get("marked", False) for turn in battles[0]["turns"]], [False, True])


if __name__ == "__main__":
    unittest.main()
