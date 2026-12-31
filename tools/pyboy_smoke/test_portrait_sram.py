"""Read the SRAM latch before the overworld checks can close it themselves."""
import unittest

import autoplay
from audit_runtime_stack_sram import LatchDetector
from harness import RedRogueHarness
from test_smoke import ARTIFACTS, REPO_ROOT


class PortraitSRAMTest(unittest.TestCase):
    def test_intro_and_victory_portraits_release_sram(self):
        # Retail new game through the first rival victory. No injected latch writes.
        detector = LatchDetector(False)
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS, rom="pokered")
        self.addCleanup(h.close)
        intro = []
        victory = []
        pending = h.hook_flag("IntroDisplayPicCenteredOrUpperRight")

        def tilemap(_context):
            if pending["count"] > len(intro):
                intro.append(detector.enabled(h.pyboy))

        h.register_hook("CopyUncompressedPicToTilemap", tilemap)
        h.register_hook("_ScrollTrainerPicAfterBattle.scrollLoop",
                        lambda _: victory.append(detector.enabled(h.pyboy)))
        seed = 942031
        autoplay.boot_new_game(h, seed)
        agent = autoplay.AutoplayAgent(h, seed=seed, menu_chaos=0.25)
        while not victory and h.pyboy.frame_count < 40000:
            agent.step()

        self.assertFalse(h.hook_errors)
        self.assertTrue(intro, "no intro portrait copied")
        self.assertEqual(len(intro), pending["count"])
        self.assertTrue(victory, "trainer victory portrait never scrolled")
        self.assertEqual((any(intro), any(victory)), (False, False),
                         "SRAM enabled after intro or victory portrait")
