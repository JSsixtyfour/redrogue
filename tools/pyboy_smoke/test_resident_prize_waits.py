"""A wild area resident's prize line stays up until the player presses a button.

Accepting a resident's fight sets hNoWaitAfterText, so the offer box closes as the
battle starts. The flag outlived the battle: the Facility, Cave and Cemetery floor
scripts settle the win before their own EnableAutoTextBoxDrawing, so the prize box
closed by itself as soon as its jingle ended (2026-12-25). The settle routines clear
it now.

Each test wins a real fight and then presses nothing.
"""
from __future__ import annotations

import unittest

import test_cave_subroom as tcs
import test_cup_lass_hosts as tclh

HANDS_OFF = 600                         # frames; the longest jingle is about 2 seconds


class HandsOff:
    def win_hands_off(self, prize_label: str) -> list[tuple[int, str]]:
        """Fight and win, stop pressing when the prize starts, and return the
        screen's text each time it changed, with the frames since the prize."""
        h = self.h
        started = []

        def ko(_c) -> None:
            h.write8("wEnemyMonHP", 0)
            h.write8("wEnemyMonHP", 0, offset=1)

        hooks = (("MainInBattleLoop", ko),
                 ("GainExperience", lambda _c: h.write8("wPartyGainExpFlags", 0)),
                 (prize_label, lambda _c: started.append(h.read8("hNoWaitAfterText"))))
        for label, callback in hooks:
            h.register_hook(label, callback)
        try:
            self.talk_up()
            for _ in range(40):
                if h.read8("hIsInBattle"):
                    break
                h.tap("a", frames=8)
                h.tick(20)
            self.assertTrue(h.read8("hIsInBattle"), "YES did not start the battle")
            for _ in range(200):
                if started:
                    break
                h.tap("b", frames=8)
                h.tick(20)
            self.assertTrue(started, "the prize never started")
            log = []
            for frame in range(0, HANDS_OFF, 4):
                text = " ".join(self.screen_text().split())
                if not log or log[-1][1] != text:
                    log.append((frame, text))
                h.tick(4)
        finally:
            for label, callback in reversed(hooks):
                h.unregister_hook(label, callback)
        return log

    def assert_got_line_waits(self, log) -> None:
        self.assertIn(" got", log[-1][1], f"the prize line did not wait for a button: {log[-4:]}")


class CemeteryPrizeWaitsTest(HandsOff, tclh.CupLassCemeteryTest):
    """A main-floor script: the flag is not cleared for it."""

    test_she_has_the_channelers_place = None
    test_the_channeler_stays_outside_her_rounds = None

    def test_prize_line_waits(self) -> None:
        h = self.h
        self.enter_on_the_residents_floor(tclh.FIRST)
        h.write8("wProcCemWildBudget", 0)
        cy, cx = h.sprite_positions(4)[3]
        self.walk_to((cx, cy + 1), {(x, y) for y, x in h.sprite_positions(6)})
        self.assert_got_line_waits(self.win_hands_off("CupLassPrize"))


class CavePokemaniacPrizeWaitsTest(HandsOff, tcs.CaveSubroomResidentTest):
    """The PokeManiac's Pokemon goes like any gift, to the party or the BOX: one
    "got" line, then the nickname question, which waits."""

    def assert_gift_flow(self, log) -> None:
        got = [text for i, (_f, text) in enumerate(log)
               if " got" in text and (i == 0 or " got" not in log[i - 1][1])]
        self.assertEqual(len(got), 1, f"not exactly one got line: {log}")
        self.assertIn("nickname", log[-1][1], f"no nickname question waiting: {log[-4:]}")

    def nick(self) -> list[int]:
        raw = self.h.read_bytes("wPartyMonNicks", 11 * 6)[11 * 5:]
        return list(raw[:list(raw).index(0x50)])

    def win_with_room(self) -> None:
        h = self.h
        self.enter_subroom_as("maniac", 1)
        h.write8("wPartyCount", 5)
        h.write8("wPartySpecies", 0xFF, offset=5)
        self.assert_gift_flow(self.win_hands_off("FacManiacPrize"))
        self.assertEqual(h.read8("wPartyCount"), 6)

    def to_yes_no(self) -> None:
        """The question is three lines: one press scrolls it to the YES/NO box."""
        self.h.tap("a", frames=8)
        self.h.wait_until(lambda: "YES" in self.screen_text(), "the YES/NO box", 300)
        self.h.tick(30)

    def finish(self) -> None:
        h = self.h
        h.tick(120)
        self.assertEqual(h.read8("wSpawnForm"), 0, "a form was left for the next Pokemon made")
        self.assertNotIn("nickname", self.screen_text(), "the box did not close")
        x = h.read8("wXCoord"), h.read8("wYCoord")
        h.move_tile("down")
        h.tick(30)
        self.assertNotEqual((h.read8("wXCoord"), h.read8("wYCoord")), x, "the player cannot move")

    def test_party_prize_declined_nickname(self) -> None:
        self.win_with_room()
        species_name = list(self.h.read_bytes("wStringBuffer", 11))
        self.to_yes_no()
        self.h.tap("b", frames=8)
        self.finish()
        self.assertEqual(self.nick(), species_name[:species_name.index(0x50)])

    def test_party_prize_takes_a_nickname(self) -> None:
        h = self.h
        self.win_with_room()
        self.to_yes_no()
        h.tap("a", frames=8)            # YES
        h.tick(180)
        for button in ("a", "a", "start"):
            h.tap(button, frames=8)
            h.tick(30)
        self.finish()
        self.assertEqual(self.nick(), [0x80, 0x80], "the typed name was not kept")

    def test_box_prize_prints_one_got_line(self) -> None:
        self.enter_subroom_as("maniac", 0)
        self.assertEqual(self.h.read8("wPartyCount"), 6)
        self.assert_gift_flow(self.win_hands_off("FacManiacPrize"))


for _name in dir(tcs.CaveSubroomResidentTest):
    if _name.startswith("test_"):       # the parent's own
        setattr(CavePokemaniacPrizeWaitsTest, _name, None)


if __name__ == "__main__":
    unittest.main()
