"""VBlank leaves the ROM bank and the per-frame clocks exactly as it should.

Since 2026-12-09 VBlank switches banks directly for _UpdateSound, TrackPlayTime
and the CGB row/column redraw instead of going through UpdateSound's wrapper and
farcall, and restores the interrupted bank once at the end. At every VBlank
exit (its reti) this checks:
  - hLoadedROMBank is the bank that was mapped when the interrupt arrived,
  - the bytes at $4000-$407F are that bank's bytes in the ROM file (so the MBC
    really maps it; addresses carrying PyBoy hooks are skipped),
  - the input-ignore countdown, the play-time clock and the run timer each
    advanced exactly one step.
Lobby idle, walking on Route 1 and a FIGHT2 battle menu; the CGB module turns
enhanced colours on so the redraw path runs while scrolling.

Negative control (2026-12-09): with the final `ld [rROMB], a` NOPed out of a
copy of the new ROM, the first VBlank exit records "bank 1c not mapped (127
bytes differ)". The wrong bank then wedges the game inside one PyBoy tick, so
under make smoke that build fails by the per-test timeout, not this message.
Both the pre-change and the new ROM pass.
"""
from __future__ import annotations

from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
WINDOW = 0x80
BIT_ENHANCED_COLORS = 6


def total(values):
    total = 0
    for value, base in values:
        total = total * base + value
    return total


class VBlankIntegrity:
    cgb = False

    def harness(self):
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts", cgb_mode=self.cgb)
        self.addCleanup(h.close)
        self.rom = h.rom_path.read_bytes()
        return h

    def watch(self, h):
        state = {"frames": 0, "bad": [], "entry": None}
        start, end = h.symbols.routine_range("VBlank")[1:]
        reti = next(a for a in range(start, end) if self.rom[a] == 0xD9)

        def clocks():
            return {
                "ignore": h.read8("wIgnoreInputCounter"),
                "play_on": h.read8("wStatusFlags6") & 1 and not h.read8("wPlayTimeMaxed"),
                "play": total([(h.read8("wPlayTimeHours"), 1), (h.read8("wPlayTimeMinutes"), 60),
                               (h.read8("wPlayTimeSeconds"), 60), (h.read8("wPlayTimeFrames"), 60)]),
                "run_on": h.read8("wRunTimerState") == 1 and h.read8("wRunTimerHours") != 0xFF,
                "run": total([(h.read8("wRunTimerHours"), 1), (h.read8("wRunTimerMinutes"), 60),
                              (h.read8("wRunTimerSeconds"), 60), (h.read8("wRunTimerFrames"), 60)]),
            }

        def enter(_):
            state["entry"] = (h.read8("hLoadedROMBank"), clocks())

        def leave(_):
            if state["entry"] is None:
                return
            bank_in, before = state["entry"]
            state["entry"] = None
            state["frames"] += 1
            after = clocks()
            bank = h.read8("hLoadedROMBank")
            hooked = {addr for (b, addr) in h._registered_hooks if b == bank}
            mapped = bank or 1
            mismatch = [a for a in range(0x4000, 0x4000 + WINDOW) if a not in hooked
                        and h.pyboy.memory[a] != self.rom[mapped * 0x4000 + a - 0x4000]]
            problems = []
            if bank != bank_in:
                problems.append(f"hLoadedROMBank {bank_in:02x} -> {bank:02x}")
            if mismatch:
                problems.append(f"bank {bank:02x} not mapped ({len(mismatch)} bytes differ)")
            expect_ignore = 0xFF if before["ignore"] == 0 else before["ignore"] - 1
            if after["ignore"] != expect_ignore:
                problems.append(f"ignore counter {before['ignore']} -> {after['ignore']}")
            if before["play_on"] and after["play"] != before["play"] + 1:
                problems.append(f"play time {before['play']} -> {after['play']}")
            if before["run_on"] and after["run"] != before["run"] + 1:
                problems.append(f"run timer {before['run']} -> {after['run']}")
            if problems and len(state["bad"]) < 5:
                state["bad"].append((state["frames"], problems))

        redraw = h.hook_flag("GBCEnhancedRedrawRowOrColumn")
        state["redraw"] = redraw
        h.register_hook("VBlank", enter)
        h._register_at((0, reti), leave)
        return state

    def start_clocks(self, h):
        h.write8("wStatusFlags6", h.read8("wStatusFlags6") | 1)
        h.write8("wRunTimerState", 1)

    def check(self, state, minimum, where):
        self.assertEqual(state["bad"], [], f"{where}: VBlank exit problems")
        self.assertGreaterEqual(state["frames"], minimum, f"{where}: too few VBlanks observed")

    def test_lobby_and_route_walk(self):
        h = self.harness()
        h.boot_to_lobby()
        if self.cgb:
            h.write8("wOptions2", h.read8("wOptions2") | 1 << BIT_ENHANCED_COLORS)
        self.start_clocks(h)
        state = self.watch(h)
        h.tick(240)
        self.check(state, 200, "lobby")
        h.enter_stage_door1(MAPS["ROUTE_1"], description="route1")
        self.start_clocks(h)
        for direction in ("up", "left", "up", "right", "down"):
            h.pyboy.button_press(direction)
            h.tick(48)
            h.pyboy.button_release(direction)
            h.tick(4)
        self.check(state, 400, "route 1")
        if self.cgb:
            self.assertGreater(state["redraw"]["count"], 0, "no scrolling redraw ran: the CGB path was not covered")

    def test_battle_menu(self):
        h = self.harness()
        h.boot_fight2(seed=1)
        self.start_clocks(h)
        state = self.watch(h)
        h.tick(300)
        self.check(state, 250, "battle")


class DMGVBlankIntegrityTest(VBlankIntegrity, unittest.TestCase):
    pass


if __name__ == "__main__":
    unittest.main()
