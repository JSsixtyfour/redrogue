"""The blind review shows nothing that gives the AI's choice away, and compares honestly."""
from __future__ import annotations

import contextlib
import copy
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import ai_review  # noqa: E402


def mon(species: str, speed: int, moves: list[tuple]) -> dict:
    return {"name": species, "species": species, "types": ["NORMAL"], "level": 30, "hp": 60, "max_hp": 80,
            "speed": speed, "status": "", "effects": [], "stages": {},
            "moves": [{"move": move, "pp": pp, "pct": pct} for move, pp, pct in moves]}


def turn(ai_did: str, you_did: str, scores: dict, text: list[str]) -> dict:
    return {"you": mon("SNORLAX", 30, [("BODY_SLAM", 15, 40), ("REST", 10, 0)]),
            "foe": mon("PIDGEOT", 90, [("WING_ATTACK", 35, 30), ("SAND_ATTACK", 15, 0), ("FLY", 0, 45)]),
            "you_slot": 0, "foe_slot": 0, "you_alive": 3, "foe_alive": 2,
            "foe_party": [{"hp": 60, "status": ""}, {"hp": 50, "status": "PAR"}, {"hp": 0, "status": ""}],
            "ai_did": ai_did, "you_did": you_did, "text": text,
            "ai_scores": [{"move": move, "score": score, "why": {"DAMAGE": score - 20} if score else {}}
                          for move, score in scores.items()]}


def battle(tier: int = 3) -> dict:
    party = [{"species": name, "level": 30, "hp": 80, "max_hp": 80, "moves": ["TACKLE"]}
             for name in ("PIDGEOT", "GOLEM", "RATTATA")]
    return {"trainer": True, "opponent": "BIRD_KEEPER #1", "tier": tier, "result": "won", "enemy_party": party,
            "turns": [turn("SAND_ATTACK", "BODY_SLAM", {"WING_ATTACK": 19, "SAND_ATTACK": 18, "FLY": None}, ["first"]),
                      turn("WING_ATTACK", "REST", {"WING_ATTACK": 17, "SAND_ATTACK": 17, "FLY": None}, ["second"]),
                      turn("switch to GOLEM", "REST", {"WING_ATTACK": 17, "SAND_ATTACK": 20}, ["third"])]}


class PacketTest(unittest.TestCase):
    def test_the_current_choice_never_shows(self):
        shown = battle()
        changed = copy.deepcopy(shown)
        changed["turns"][1].update(ai_did="SAND_ATTACK", you_did="BODY_SLAM", text=["other"], hits=[1],
                                   feared_hit={"damage": 99}, planned_switch=1, fear="a secret", bot="REST")
        changed["turns"][1]["ai_scores"][0].update(score=1, why={"RISKY": -16})
        changed["turns"].pop()
        self.assertEqual(ai_review.packet("1.2", shown, 1), ai_review.packet("1.2", changed, 1))

    def test_only_moves_already_shown_are_named(self):
        self.assertNotIn("BODY_SLAM", ai_review.packet("1.1", battle(), 0))
        second = ai_review.packet("1.2", battle(), 1)
        self.assertIn("BODY_SLAM (about 34-40% of your HP now, accuracy 100)", second)
        self.assertNotIn("REST", second)

    def test_an_old_score_becomes_the_damage_of_a_hit(self):
        self.assertEqual(ai_review.hit_text({"move": "EXPLOSION", "pct": 10}, "their"),
                         "about 68-80% of their HP now, the user faints, accuracy 100")
        self.assertEqual(ai_review.hit_text({"move": "EXPLOSION", "pct": 10, "hit": [70, 82]}, "their"),
                         "70-82% of their HP now, the user faints, accuracy 100")
        self.assertEqual(ai_review.hit_text({"move": "REST", "pct": 0}, "their"), "no damage")

    def test_choices(self):
        first = battle()["turns"][0]
        self.assertEqual(ai_review.options(battle(), first), ["WING_ATTACK", "SAND_ATTACK", "switch to GOLEM"])
        self.assertEqual(ai_review.options(battle(1), first), ["WING_ATTACK", "SAND_ATTACK"])


class ReviewTest(unittest.TestCase):
    def run_cli(self, *args) -> str:
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            ai_review.main([str(arg) for arg in args])
        return out.getvalue()

    def test_picks_go_in_order_and_are_compared(self):
        with tempfile.TemporaryDirectory() as temporary:
            directory = Path(temporary)
            (directory / "battles.jsonl").write_text("".join(json.dumps(b) + "\n" for b in (battle(), battle(1))),
                                                     encoding="utf-8")
            shown = self.run_cli("next", directory)
            self.assertIn("=== 1.1", shown)
            self.assertNotIn("=== 1.2", shown)  # it would tell what happened on 1.1
            self.assertNotIn("=== 2.1", shown)  # below the tier
            with self.assertRaises(SystemExit):
                self.run_cli("pick", directory, "1.2", "WING_ATTACK", "too early")
            with self.assertRaises(SystemExit):
                self.run_cli("pick", directory, "1.1", "FLY", "no PP")
            self.run_cli("pick", directory, "1.1", "WING_ATTACK", "just hit it")
            self.run_cli("pick", directory, "1.2", "SAND_ATTACK", "why not")
            self.run_cli("pick", directory, "1.3", "switch to GOLEM", "resists")
            self.assertIn("Nothing left", self.run_cli("next", directory))
            self.assertIn("| 3 | 3 | 1 | 1 | 1 |", self.run_cli("report", directory))
            text = (directory / "review.md").read_text(encoding="utf-8")
            self.assertIn("### 1.1: AI SAND_ATTACK, reviewer WING_ATTACK", text)
            self.assertNotIn("### 1.2", text)
            with self.assertRaises(SystemExit):
                self.run_cli("pick", directory, "1.1", "WING_ATTACK", "again")


if __name__ == "__main__":
    unittest.main()
