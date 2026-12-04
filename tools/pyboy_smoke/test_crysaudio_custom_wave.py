"""A song's custom waveform survives a channel-3 sound effect (Crystal audio port).

Lavender Town loads its own waveform once (load_wave, instrument 15) before its loop
point, so it never loads it again. A sound effect on channel 7 (wave), such as Get
Item, writes its own waveform into the shared hardware wave RAM. Without a saved copy
of the song's waveform, Lavender then plays every later note with the sound effect's
timbre until the song is restarted. Fix ported from Pokemon Yume 958cd96d0: the song's
waveform is kept in WRAM and copied back on each new instrument-15 note.

Wave RAM reads $FF while channel 3 is playing (DMG hardware, and PyBoy), so the
waveform is sampled at the one point where it is readable: in
UpdateChannels.ch3_noise_sampling, right after the note's wave load and before the
channel is switched back on.
"""
import re
import unittest

from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT
from harness import RedRogueHarness
from test_smoke import ARTIFACTS

MUSIC = parse_rgbds_constants(REPO_ROOT / "constants/music_constants.asm")
WAVE_RAM = range(0xFF30, 0xFF40)
CHAN3, CHAN7 = 2, 6
# ld a, $3f / ldh [rAUD3LEN], a / xor a / ldh [rAUD3ENA], a / call .load_wave_pattern
AFTER_WAVE_LOAD = 2 + 2 + 1 + 2 + 3


def lavender_wave() -> list[int]:
    """The 16 packed bytes of Lavender's load_wave, read from the song source."""
    text = (REPO_ROOT / "crysaudio/music/RBY/lavender.asm").read_text()
    nybbles = [int(n) for n in re.search(r"load_wave\s+([\d,\s]+)", text).group(1).split(",")]
    assert len(nybbles) == 32
    return [nybbles[i] << 4 | nybbles[i + 1] for i in range(0, 32, 2)]


class CustomWaveTest(HarnessTestCase):
    def setUp(self):
        self.harness = RedRogueHarness(REPO_ROOT, ARTIFACTS, sound_emulated=True)

    def _play(self, label: str, sound_id: int) -> None:
        h = self.harness

        def set_id(_):
            h.pyboy.register_file.A = sound_id

        h.register_hook(label, set_id)
        try:
            h.call_routine(label, limit=2000)
        finally:
            h.unregister_hook(label, set_id)

    def _tick_until_note(self, notes: list, channel: int, frames: int) -> list[int] | None:
        start = len(notes)
        for _ in range(frames):
            self.harness.tick(1)
            fresh = [wave for ch, wave in notes[start:] if ch == channel]
            if fresh:
                return fresh[-1]
        return None

    def test_lavender_wave_restored_after_channel3_sfx(self):
        h = self.harness
        expected = lavender_wave()
        h.boot_fight2(seed=1)

        bank, base = h.symbols.get("UpdateChannels.ch3_noise_sampling")
        rom = h.rom_path.read_bytes()
        at = bank * 0x4000 + base + AFTER_WAVE_LOAD - 0x4000
        self.assertEqual(rom[at:at + 2], b"\x3e\x80", "hook point moved: expected ld a, $80")
        notes = []

        def sample(_):
            notes.append((h.read8("wCurChannel"),
                          [h.pyboy.memory[a] for a in WAVE_RAM]))

        h._register_at((bank, base + AFTER_WAVE_LOAD), sample)
        self._play("PlayMusic", MUSIC["MUSIC_LAVENDER"])

        # Channel 3 rests 4 x 16 rows before load_wave (~770 frames); the first
        # note after it plays with Lavender's waveform.
        for _ in range(8):
            wave = self._tick_until_note(notes, CHAN3, 400)
            if wave == expected:
                break
        self.assertEqual(wave, expected, "Lavender never played a note with its waveform")

        notes.clear()
        self._play("PlaySound", MUSIC["SFX_GET_ITEM_1"])
        for _ in range(600):
            h.tick(1)
            if not h.read8("wChannel7Flags1") & 1:
                break
        self.assertFalse(h.read8("wChannel7Flags1") & 1, "Get Item never finished")
        sfx_waves = [wave for ch, wave in notes if ch == CHAN7]
        self.assertTrue(sfx_waves and sfx_waves[-1] != expected,
                        "the SFX never replaced wave RAM, so this test proves nothing")

        # Lavender's channel 3 notes are 16 rows (192 frames) long.
        wave = self._tick_until_note(notes, CHAN3, 450)
        self.assertIsNotNone(wave, "channel 3 played no note after the SFX")
        self.assertEqual(bytes(wave).hex(), bytes(expected).hex())
        self.assertFalse(h.hook_errors)


if __name__ == "__main__":
    unittest.main()
