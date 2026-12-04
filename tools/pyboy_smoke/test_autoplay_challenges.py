"""autoplay --challenges: the mask reaches the game's challenge bytes on both
boot paths and is still set once a run is under way. On a new game,
RunChallengesNewGame clears the bytes before Oak's speech, so a write made
too early would be lost; this test catches that."""
import argparse
import unittest

import autoplay
from test_smoke import HarnessTestCase

# REDUCED RARITY (bit 0), DOUBLE PP (bit 5), BLIND (bit 17): one bit in each byte.
MASK = 0x20021


class ChallengesArgTest(unittest.TestCase):
    def test_parses_any_base_and_rejects_out_of_range(self):
        self.assertEqual(autoplay.challenges_arg("0x20021"), MASK)
        self.assertEqual(autoplay.challenges_arg("33"), 33)
        for bad in ("-1", hex(1 << autoplay.CHALLENGE_BITS)):
            with self.subTest(bad=bad), self.assertRaises(argparse.ArgumentTypeError):
                autoplay.challenges_arg(bad)


class AutoplayChallengesTest(HarnessTestCase):
    def test_debug2_boot_sets_the_mask(self):
        h = self.harness
        autoplay.boot(h, seed=1, challenges=MASK)
        self.assertEqual(autoplay.challenge_mask(h), MASK)

    def test_new_game_keeps_the_mask_into_the_run(self):
        h = self.harness
        autoplay.boot_new_game(h, seed=1, challenges=MASK)
        agent = autoplay.AutoplayAgent(h, seed=1)
        for _ in range(20000):
            agent.step()
            if h.pyboy.frame_count > 50000:
                self.fail("run start not reached within the frame budget")
            # The run clock starts with the starter, after Oak's Lab.
            if h.read8("wRunTimerState") == 1 and agent.mode() == "overworld":
                break
        else:
            self.fail("run start not reached")
        self.assertEqual(autoplay.challenge_mask(h), MASK)


if __name__ == "__main__":
    unittest.main()
