"""The overworld loop only dispatches SetCPUSpeed when the speed must change.

OverworldLoopLessDelay used to run `predef SetCPUSpeed` on every pass (~520
clocks of dispatch, measured 2026-12-08) although it only acts on CGB when the
60 FPS option (wOptions2 bit 7) disagrees with KEY1's current-speed bit. Since
2026-12-09 the loop tests that itself. This checks, standing in the lobby:
the CPU still follows the option both ways, the predef runs once per change,
and not at all while the speed already matches. DMG never dispatches it.

KEY1 bit 7 is read through the harness's KEY1 fix ($FE double, $7E single).
Negative control (2026-12-09): on the pre-change ROM the steady-state windows
count one dispatch per overworld pass, so the zero-count assertions fail.
"""
from pathlib import Path
import unittest

from harness import RedRogueHarness

ROOT = Path(__file__).resolve().parents[2]
FPS60 = 0x80
WINDOW = 60


class OverworldCPUSpeedGate:
    cgb = True

    def run_lobby(self):
        h = RedRogueHarness(ROOT, ROOT / "tools/pyboy_smoke/artifacts", cgb_mode=self.cgb)
        self.addCleanup(h.close)
        h.boot_to_lobby()
        h.tick(30)
        calls = h.hook_flag("SetCPUSpeed")
        return h, calls

    def window(self, h, calls, frames=WINDOW):
        start = calls["count"]
        h.tick(frames)
        return calls["count"] - start

    @staticmethod
    def double_speed(h):
        return bool(h.pyboy.memory[0xFF4D] & 0x80)

    def set_option(self, h, on):
        options = h.read8("wOptions2")
        h.write8("wOptions2", (options | FPS60) if on else (options & ~FPS60 & 0xFF))


class CGBOverworldCPUSpeedTest(OverworldCPUSpeedGate, unittest.TestCase):
    def test_speed_follows_the_option_with_one_dispatch_per_change(self):
        h, calls = self.run_lobby()
        for on in (False, True, False, True):
            self.set_option(h, on)
            changed = self.window(h, calls, 10)
            self.assertEqual(self.double_speed(h), on, f"60 FPS={on}: KEY1 did not follow")
            self.assertGreaterEqual(changed, 1, f"60 FPS={on}: SetCPUSpeed never ran")
            steady = self.window(h, calls)
            self.assertEqual(steady, 0, f"60 FPS={on}: SetCPUSpeed dispatched with nothing to do")
            self.assertEqual(self.double_speed(h), on)


if __name__ == "__main__":
    unittest.main()
