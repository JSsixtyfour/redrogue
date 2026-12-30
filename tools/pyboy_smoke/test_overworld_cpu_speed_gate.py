"""DMG half of test_cgb_overworld_cpu_speed: the overworld loop never
dispatches SetCPUSpeed on DMG, where double speed does not exist, whatever the
60 FPS option says. The pre-change ROM dispatched it once per overworld pass."""
import unittest

from test_cgb_overworld_cpu_speed import OverworldCPUSpeedGate


class DMGOverworldCPUSpeedTest(OverworldCPUSpeedGate, unittest.TestCase):
    cgb = False

    def test_no_dispatch_on_dmg(self):
        h, calls = self.run_lobby()
        # KEY1 does not exist on DMG: its address reads $FF, bit 7 included, so
        # it cannot show the speed. ToggleCPUSpeed holds the ROM's only STOP, the
        # one instruction that changes speed, so it must never run here.
        toggles = h.hook_flag("ToggleCPUSpeed")
        for on in (False, True):
            self.set_option(h, on)
            self.assertEqual(self.window(h, calls), 0, f"60 FPS={on}: SetCPUSpeed dispatched on DMG")
            self.assertEqual(toggles["count"], 0, f"60 FPS={on}: a speed switch ran on DMG")


if __name__ == "__main__":
    unittest.main()
