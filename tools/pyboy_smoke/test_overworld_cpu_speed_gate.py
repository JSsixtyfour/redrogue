"""DMG half of test_cgb_overworld_cpu_speed: the overworld loop never
dispatches SetCPUSpeed on DMG, where double speed does not exist, whatever the
60 FPS option says. The pre-change ROM dispatched it once per overworld pass."""
import unittest

from test_cgb_overworld_cpu_speed import OverworldCPUSpeedGate


class DMGOverworldCPUSpeedTest(OverworldCPUSpeedGate, unittest.TestCase):
    cgb = False

    def test_no_dispatch_on_dmg(self):
        h, calls = self.run_lobby()
        for on in (False, True):
            self.set_option(h, on)
            self.assertEqual(self.window(h, calls), 0, f"60 FPS={on}: SetCPUSpeed dispatched on DMG")
            self.assertFalse(self.double_speed(h))


if __name__ == "__main__":
    unittest.main()
