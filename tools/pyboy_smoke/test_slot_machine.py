"""Credit Exchange slot machine: every lined-up match pays, and only a paid bet uses a pull."""

import io
from pathlib import Path
import re
import unittest

from harness import RedRogueHarness
import slot_fuzz

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
PAYOUT = {"7": 100, "BAR": 50, "CHERRY": 3, "FISH": 14, "BIRD": 14, "MOUSE": 14}
# (wheel 1, wheel 2, wheel 3) rows, 0 = bottom, in the order the ROM checks them.
LINES = ((0, 1, 2), (2, 1, 0), (2, 2, 2), (0, 0, 0), (1, 1, 1))
START_CREDITS = 50


def wheels():
    text = (ROOT / "data/events/slot_machine_wheels.asm").read_text()
    return [re.findall(r"dw SLOTS(\w+)", part) for part in text.split("SlotMachineWheel")[1:]]


class SlotMachineTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.base = slot_fuzz.arrive(False)

    def setUp(self):
        self.h = RedRogueHarness(ROOT, ARTIFACTS)
        self.addCleanup(self.h.close)
        self.h.load_state(io.BytesIO(self.base))
        self.set_credits(START_CREDITS)
        self.h.write8("wRogueFlagsBitfield2", self.h.read8("wRogueFlagsBitfield2") & ~3)

    def set_credits(self, value):
        self.h.write8("wPlayerCoins", int(str(value // 100), 16))
        self.h.write8("wPlayerCoins", int(str(value % 100), 16), 1)

    def credits(self):
        return int("".join(f"{b:02x}" for b in self.h.read_bytes("wPlayerCoins", 2)))

    def pulls(self):
        return self.h.read8("wRogueFlagsBitfield2") & 3

    def press_until(self, hook, button="a", limit=80):
        before = hook["count"]
        for _ in range(limit):
            if hook["count"] > before:
                return
            self.h.tap(button, 4)
            self.h.tick(16)
        self.fail("the slot machine did not get there")

    def open_bet_menu(self):
        bet = self.h.hook_flag("MainSlotMachineLoop.loop")
        self.press_until(bet)
        self.h.tick(40)

    def test_backing_out_of_the_bet_keeps_the_pull(self):
        for credits in (START_CREDITS, 0):
            with self.subTest(credits=credits):
                self.h.load_state(io.BytesIO(self.base))
                self.set_credits(credits)
                self.h.write8("wRogueFlagsBitfield2", self.h.read8("wRogueFlagsBitfield2") & ~3)
                self.open_bet_menu()
                done = self.h.hook_flag("PromptUserToPlaySlots.done")
                self.press_until(done, "b")
                self.assertEqual((self.pulls(), self.credits()), (0, credits))

    def test_whatever_lines_up_pays(self):
        reels = wheels()
        self.open_bet_menu()
        paid = {"stops": None}
        # Replace the reels' final positions at the moment the result is judged.
        def place(_context=None):
            for number, stop in enumerate(paid["stops"], 1):
                self.h.write8(f"wSlotMachineWheel{number}Offset", stop * 2 + 1)
        judged = self.h.hook_flag("SlotMachine_CheckForMatches", place)
        asked = self.h.hook_flag("MainSlotMachineLoop.skip2")
        state = io.BytesIO()
        self.h.save_state(state)
        # One case per symbol (7 and BAR included), plus a dead spin.
        cases = {}
        for a in range(15):
            for b in range(15):
                for c in range(15):
                    shown = [reels[w][s:s + 3] for w, s in enumerate((a, b, c))]
                    hit = next((shown[0][x] for x, y, z in LINES
                                if shown[0][x] == shown[1][y] == shown[2][z]), None)
                    cases.setdefault(hit, (a, b, c))
        self.assertEqual(set(cases), set(PAYOUT) | {None})
        for symbol, stops in cases.items():
            with self.subTest(symbol=symbol):
                self.h.load_state(io.BytesIO(state.getvalue()))
                paid["stops"] = stops
                before = judged["count"]
                self.press_until(asked, limit=400)       # bet 3, stop the reels, collect
                self.assertEqual(judged["count"], before + 1, "wheel 3 was moved after it stopped")
                self.assertEqual(self.credits(), START_CREDITS - 3 + PAYOUT.get(symbol, 0))
                self.assertEqual(self.pulls(), 1)


if __name__ == "__main__":
    unittest.main()
