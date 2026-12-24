"""A CGB color fade step is one frame and one music tick, at both CPU speeds.

Until 2026-12-17 the loop covered 128 colors where the palette buffer holds 64, so a step
took two frames. Extra audio code made up for the lost tick; with one frame a step, that
code would play the music at double speed.
"""
from pathlib import Path
import unittest

from harness import RedRogueHarness

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).parent / "artifacts"
FRAME = 70224


class FadeStepTest(unittest.TestCase):
    def steps(self, double_speed: bool) -> list[tuple[float, int]]:
        """(frames, audio ticks) for every color fade step on the way into the lobby."""
        h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=True)
        events = []
        clock = h.pyboy._cycles
        frame = FRAME * (2 if double_speed else 1)  # PyBoy counts CPU cycles

        def set_speed(_):
            h.write8("wOptions2", h.read8("wOptions2") & 0x7F | (0x80 if double_speed else 0))
            events.append(("fade", clock()))

        try:
            for label in ("GBCFadeOutToBlack", "GBCFadeOutToWhite", "GBCFadeInFromWhite", "GBCFadeInFromBlack"):
                h.register_hook(label, set_speed)
            for label in ("IncrementAllColorsGBC_improved", "DecrementAllColorsGBC_improved"):
                h.register_hook(label, lambda _: events.append(("step", clock())))
            h.register_hook("_UpdateSound", lambda _: events.append(("tick", clock())))
            h.boot_to_lobby(battle_count=11)
            self.assertEqual(h.hook_errors, [])
        finally:
            h.close()
        found, start, ticks, first = [], None, 0, False
        for kind, at in events:
            if kind == "tick":
                ticks += 1
                continue
            if kind == "step" and start is not None:
                # A fade's first step starts at any scanline, so its length says nothing.
                found.append((1.0 if first else round((at - start) / frame, 2), ticks))
            first = start is None
            start, ticks = (at if kind == "step" else None), 0
        return found

    def test_a_step_is_one_frame_and_one_music_tick_at_both_speeds(self):
        for double_speed in (False, True):
            with self.subTest(double_speed=double_speed):
                steps = self.steps(double_speed)
                self.assertGreater(len(steps), 30)
                self.assertEqual([s for s in steps if s[1] != 1], [])
                # The lobby's own work can stretch one or two steps, up to 1.65 frames,
                # depending on the frame the player leaves the setup screen (measured
                # over 16 frames, 2026-12-23). The old bug made every step 2 frames.
                slow = [s for s in steps if s[0] > 1.2]
                self.assertLessEqual(len(slow), 2, slow)
                self.assertLess(max(s[0] for s in steps), 1.9)


if __name__ == "__main__":
    unittest.main()
