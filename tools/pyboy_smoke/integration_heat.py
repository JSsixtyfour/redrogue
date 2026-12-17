"""Heat and challenge badges from a Champion clear to a cold CONTINUE.

Configured: the starting lobby's arrival warp leads to the Hall of Fame, and the run's
starter routine is called once, since Debug 2 skips Oak's Lab. The Hall of Fame, its save,
the credits, the title screen and CONTINUE are the game's own, with real input.
"""
from pathlib import Path
import unittest

import autoplay
from harness import RedRogueHarness
from integration_endless_journey import EVENTS, JourneyAgent, MAPS, ROOT
import save_reload
from source_constants import parse_rgbds_constants

OUTPUT = Path(__file__).parent / "artifacts/heat"
RAM = parse_rgbds_constants(ROOT / "constants/ram_constants.asm")
RECORD = ("wBestHeat", "wChallengeBadges", "wChallengeBadgesHi", "wChallengeBadges2")


class HeatIntegrationTest(unittest.TestCase):
    cgb = False

    def record(self, h) -> list[int]:
        return [h.read8(label) for label in RECORD]

    def clear(self, *, best_before: int) -> tuple[list[int], list[int]]:
        OUTPUT.mkdir(parents=True, exist_ok=True)
        h = RedRogueHarness(ROOT, OUTPUT, cgb_mode=self.cgb)
        self.addCleanup(h.close)
        chosen = [RAM["RUN_CH_" + name] for name in ("RARER_FOES", "NO_HEALING", "JOEY")]  # all three mask bytes
        autoplay.boot(h, 31, battle_count=73, difficulty="HARD", ironman=True,
                      challenges=sum(1 << i for i in chosen))
        h.set_event(EVENTS["EVENT_AI_DEFEATED"])
        for label in RECORD:
            h.write8(label, 0)
        h.write8("wBestHeat", best_before)
        h.write8("wOptions", h.read8("wOptions") & ~(1 << RAM["BIT_BATTLE_SHIFT"]))  # SHIFT: no SET STYLE badge
        agent = JourneyAgent(h, accept=False)
        h.park_before_hijack()
        h.call_routine("RunChallengesStartRun")  # the checks' own record of the run starts here too
        self.assertIsNotNone(agent.checks.heat.run)
        h.write8("wWarpEntries", 0, offset=2)
        h.write8("wWarpEntries", MAPS["HALL_OF_FAME"], offset=3)
        agent.walk("up")
        agent.walk("down")
        start = h.pyboy.frame_count
        while h.pyboy.frame_count - start < 120_000:
            agent.step()
            agent.checks.after_step()
            self.assertIsNone(agent.checks.crash)
            self.assertEqual(h.hook_errors, [])
            if agent.declined and h.read8("hCurMap") == MAPS["SILPH_CO_DORM"] and agent.mode() == "overworld":
                break
        else:
            self.fail("never came back to the Dorm after the credits")
        self.assertEqual([c["checked"] for c in agent.checks.heat.commits], [True], "the clear was not checked")
        self.assertEqual(agent.checks.anomalies, [])
        live = self.record(h)

        reboot = save_reload.Reboot(save_reload.sram_image(h), cgb_mode=self.cgb)
        self.addCleanup(reboot.close)
        reboot.load()
        self.assertTrue(reboot.overworld, "CONTINUE did not reach the overworld")
        return live, self.record(reboot.h)

    def test_clear_saves_heat_and_badges(self):
        badges2 = sum(1 << RAM["BIT_CHBADGE_" + name] for name in ("IRONMAN", "THREE", "JOEY"))
        low, high = 1 << RAM["RUN_CH_RARER_FOES"], 1 << RAM["RUN_CH_NO_HEALING"] - 8
        # 2 + 2 + 1 for the challenges, 3 for Ironman, 1 for HARD.
        for best_before, best in ((0, 9), (20, 20)):
            with self.subTest(best_before=best_before):
                live, reloaded = self.clear(best_before=best_before)
                self.assertEqual(live, [best, low, high, badges2])
                self.assertEqual(reloaded, live, "CONTINUE lost part of the record")


class CGBHeatIntegrationTest(HeatIntegrationTest):
    cgb = True


if __name__ == "__main__":
    unittest.main(verbosity=2)
