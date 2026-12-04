"""Red songs keep Red's vibrato timing; Crystal songs keep Crystal's (2026-12-04).

Red's Audio*_PlayNextNote started a note without advancing vibrato, so the first
pitch change came at least `delay + 1` frames after the note began. Crystal's
HandleTrackVibrato also runs on the note frame, so its first change can come
after exactly `delay` frames. Measured against the pre-port engine on the intro and
title screen, Red songs on Crystal timing wobbled a frame early on every note
(YUME_UPSTREAM_REVIEW_2026-12-04.md). Songs below NUM_RED_TIMING_SONGS now skip the
note frame; Crystal, TCG, Stadium and composer songs keep their own timing.

Mutation check: fails on a ROM without the skip (Red song reaches `delay`), and on
one that skips it for every song (Crystal song never reaches `delay`).
"""
import unittest

from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

MUSIC = parse_rgbds_constants(REPO_ROOT / "constants/music_constants.asm")
CHANNEL_FLAGS2 = 4
CHANNEL_VIBRATO_DELAY = 27
SOUND_VIBRATO = 1 << 0
FRAMES = 1500
# NUM_RED_TIMING_SONGS is defined as the id of MUSIC_JOHTO_GAME_CORNER (the
# constant parser does not evaluate `DEF ... EQU const_value`).
assert "DEF NUM_RED_TIMING_SONGS EQU const_value\n\tconst MUSIC_JOHTO_GAME_CORNER" in (
    REPO_ROOT / "constants/music_constants.asm").read_text()


class RedVibratoTimingTest(HarnessTestCase):
    def _first_vibrato_offsets(self, song: int) -> list[tuple[int, int]]:
        """(delay, frames from note start to its first vibrato write), channels 1-2."""
        h = self.harness
        state = {"frame": 0}
        notes = {0: None, 1: None}  # channel -> [start frame, delay, first offset]
        done = []

        def on_note(_):
            c = h.read8("wCurChannel")
            if c not in notes:
                return
            if notes[c] and notes[c][2] is not None:
                done.append((notes[c][1], notes[c][2]))
            regs = h.pyboy.register_file
            bc = (regs.B << 8) | regs.C
            vibrato = h.pyboy.memory[bc + CHANNEL_FLAGS2] & SOUND_VIBRATO
            delay = h.pyboy.memory[bc + CHANNEL_VIBRATO_DELAY] if vibrato else None
            notes[c] = [state["frame"], delay, None]

        def on_vibrato(_):
            c = h.read8("wCurChannel")
            note = notes.get(c)
            if note and note[1] is not None and note[2] is None:
                note[2] = state["frame"] - note[0]

        def set_id(_):
            h.pyboy.register_file.A = song

        h.register_hook("_UpdateSound.noteover", on_note)
        h.register_hook("HandleTrackVibrato.no_carry", on_vibrato)
        h.register_hook("PlayMusic", set_id)
        try:
            h.call_routine("PlayMusic", limit=2000)
            h.unregister_hook("PlayMusic", set_id)
            for frame in range(FRAMES):
                state["frame"] = frame
                h.tick(1)
        finally:
            h.unregister_hook("_UpdateSound.noteover", on_note)
            h.unregister_hook("HandleTrackVibrato.no_carry", on_vibrato)
        self.assertFalse(h.hook_errors)
        return done

    def test_red_song_waits_a_frame_crystal_song_does_not(self):
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        self.assertLess(MUSIC["MUSIC_ROUTES1"], MUSIC["MUSIC_JOHTO_GAME_CORNER"])
        self.assertGreaterEqual(MUSIC["MUSIC_JOHTO_TRAINER_BATTLE"], MUSIC["MUSIC_JOHTO_GAME_CORNER"])

        red = self._first_vibrato_offsets(MUSIC["MUSIC_ROUTES1"])
        self.assertGreater(len(red), 10, "Routes 1 produced too few vibrato notes")
        early = [(d, o) for d, o in red if o <= d]
        self.assertEqual(early, [], "a Red song wobbled on or before its delay frame")
        self.assertIn(True, [o == d + 1 for d, o in red], "Red's earliest onset, delay + 1, never seen")

        crystal = self._first_vibrato_offsets(MUSIC["MUSIC_JOHTO_TRAINER_BATTLE"])
        self.assertGreater(len(crystal), 10, "Johto trainer battle produced too few vibrato notes")
        self.assertEqual([(d, o) for d, o in crystal if o < d], [])
        self.assertIn(True, [o == d for d, o in crystal], "a Crystal song lost Crystal's timing")


if __name__ == "__main__":
    unittest.main()
