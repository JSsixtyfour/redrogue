"""audit_bot_transcript_text.py flags planted bad lines, and passes clean ones.
The audit itself plays the bot and takes minutes (audits.json); this checks the
rules and the box bookkeeping without an emulator."""
import unittest
from unittest.mock import patch

from audit_bot_transcript_text import Collector, check, check_line, collect
from text_transcript import TILES


def say(collector: Collector, *boxes: list[str]) -> None:
    for rows in boxes:
        collector.transcript.add(rows)


class LineRuleTest(unittest.TestCase):
    def test_planted_bad_lines_are_flagged(self) -> None:
        self.assertEqual(check_line("Fees vary by move"), ["punctuation"])
        self.assertEqual(check_line("A ODDISH with SPORE."), ["article"])
        self.assertEqual(check_line("It came with a ELECTRIC type CARTRIDGE!"), ["article"])
        self.assertEqual(check_line("Go to the the gym."), ["doubled"])

    def test_clean_lines_pass(self) -> None:
        for line in ("An ODDISH with SPORE.", "A PIDGEY appeared!", "Ha ha! No no!", "He said that thing.",
                     "Choose a POKéMON.", "Got ¥500…"):
            self.assertEqual(check_line(line), [], line)


class TileDecodeTest(unittest.TestCase):
    def test_low_id_text_glyphs_are_not_dropped(self) -> None:
        self.assertEqual(TILES[0x6D], ":")
        self.assertEqual(TILES[0x75], "…")


class RunOutcomeTest(unittest.TestCase):
    def test_autoplay_crash_outcome_is_reported(self) -> None:
        with patch(
            "audit_bot_transcript_text.autoplay.play",
            return_value={"outcome": "crashed", "detail": "illegal opcode"},
        ):
            boxes, failure = collect(seed=1, frames=1)
        self.assertEqual(boxes, [])
        self.assertIn("autoplay outcome crashed", failure)
        self.assertIn("illegal opcode", failure)


class ConversationRuleTest(unittest.TestCase):
    def rules(self, collector: Collector) -> list[str]:
        return [finding.rule for finding in check(collector.boxes)]

    def test_two_people_with_one_opening_line(self) -> None:
        collector = Collector()
        for speaker in (2, 2, 3):  # the same person twice is not a finding
            collector.start("ROUTE_1", speaker=speaker)
            say(collector, ["Splash!"])
            if speaker == 2:
                self.assertEqual(self.rules(collector), [])
        self.assertEqual(self.rules(collector), ["same-intro"])

    def test_the_same_line_on_another_map_is_not_a_finding(self) -> None:
        collector = Collector()
        for map_name, speaker in (("ROUTE_1", 2), ("ROUTE_2", 3)):
            collector.start(map_name, speaker=speaker)
            say(collector, ["Splash!"])
        self.assertEqual(self.rules(collector), [])

    def test_a_prize_before_the_victory_line(self) -> None:
        collector = Collector()
        collector.start("PEWTER_GYM", battle=True)
        say(collector, ["Received the", "ELEMENT BOY!"], ["RED defeated", "BROCK!"])
        self.assertEqual(self.rules(collector), ["prize-order"])

    def test_a_prize_after_the_victory_line_or_in_another_battle_passes(self) -> None:
        collector = Collector()
        collector.start("PEWTER_GYM", battle=True)
        say(collector, ["RED defeated", "BROCK!"], ["Sent to Dorm PC."])
        collector.start("PEWTER_GYM", battle=True)
        say(collector, ["RED defeated", "BIKER!"])
        self.assertEqual(self.rules(collector), [])

    def test_a_box_that_prints_and_scrolls_is_checked_once_whole(self) -> None:
        collector = Collector()
        collector.start("ROUTE_1", speaker=1)
        say(collector, ["Wake any"], ["Wake any", "sleeping"], ["sleeping", "POKéMON."])
        self.assertEqual([box.text for box in collector.boxes], ["Wake any sleeping POKéMON."])
        self.assertEqual(self.rules(collector), [])


if __name__ == "__main__":
    unittest.main(verbosity=2)
