"""Records sessions through the real loop with real SDL key events, then replays them. See README.md to run.

SDL runs with its dummy drivers, so no window opens and no sound plays.
"""
from __future__ import annotations

import io
import json
import os
import random
import sys
import tempfile
import unittest
from pathlib import Path

os.environ.setdefault("SDL_VIDEODRIVER", "dummy")
os.environ.setdefault("SDL_AUDIODRIVER", "dummy")
sys.path.insert(0, str(Path(__file__).resolve().parent))

import sdl2  # noqa: E402

import core  # noqa: E402
import record  # noqa: E402
import replay  # noqa: E402

ROM = Path(os.environ.get("REDROGUE_TEST_ROM", record.REPO / "pokered.gbc"))
KEY = {"a": sdl2.SDLK_s, "b": sdl2.SDLK_a, "start": sdl2.SDLK_RETURN, "up": sdl2.SDLK_UP, "down": sdl2.SDLK_DOWN,
       "left": sdl2.SDLK_LEFT, "right": sdl2.SDLK_RIGHT, "fast": sdl2.SDLK_KP_PLUS, "mark": sdl2.SDLK_F1}


def push(name: str, pressed: bool) -> None:
    event = sdl2.SDL_Event()
    event.type = sdl2.SDL_KEYDOWN if pressed else sdl2.SDL_KEYUP
    event.key.keysym.sym = KEY[name]
    sdl2.SDL_PushEvent(event)


def random_player(seed: int, frames: int):
    """Presses keys at random, fast-forwarding except for frames 300-420 (so both speeds are recorded)."""
    rng, held, state = random.Random(seed), {}, {"next": 30}

    def on_frame(frame: int) -> bool:
        if frame in (0, 420):
            push("fast", True)
        if frame == 300:
            push("fast", False)
        if frame == 350:
            push("mark", True)
        for name in [n for n, until in held.items() if until <= frame]:
            push(name, False)
            del held[name]
        if frame >= state["next"]:
            name = rng.choice(["a", "a", "a", "a", "start", "b", "up", "down", "left", "right"])
            if name not in held:
                push(name, True)
                held[name] = frame + rng.choice([0, 3, 8, 20])
            state["next"] = frame + rng.randint(4, 30)
        return frame >= frames

    return on_frame


class ButtonsTest(unittest.TestCase):
    def test_tap_within_one_frame_reaches_the_game(self):
        buttons = record.Buttons()
        buttons.change("a", 1, True)
        buttons.change("a", 1, False)
        self.assertEqual([buttons.frame(), buttons.frame(), buttons.frame()], [[("a", 1)], [("a", 0)], []])

    def test_two_sources_release_once(self):
        buttons = record.Buttons()
        buttons.change("a", "key", True)
        buttons.change("a", "pad", True)
        self.assertEqual(buttons.frame(), [("a", 1)])
        buttons.change("a", "key", False)
        self.assertEqual(buttons.frame(), [])
        buttons.change("a", "pad", False)
        self.assertEqual(buttons.frame(), [("a", 0)])


class RecordReplayTest(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.home = Path(temporary.name)

    def record(self, seed: int, frames: int, *, cgb: bool = True) -> Path:
        window = record.Window(1, 0)
        keys = record.load_keys(self.home / "keys.json")
        session = record.Session(self.home, ROM, cgb=cgb, new_save=False, import_save=None)
        record.play(session, window, keys, random_player(seed, frames))
        window.close()
        return session.dir

    def check_matches(self, directory: Path) -> None:
        text, ok = replay.verify(directory)
        self.assertTrue(ok, text)

    def test_color_session_replays(self):
        directory = self.record(1, 9000)
        session = replay.load(directory)
        self.assertGreater(len(session["presses"]), 300)
        self.assertEqual(len(session["marks"]), 1)
        self.assertTrue(session["info"]["finished"])
        self.check_matches(directory)

    def test_original_game_boy_session_replays(self):
        self.check_matches(self.record(2, 6000, cgb=False))

    def test_changed_input_is_noticed(self):
        directory = self.record(3, 3000)
        path = directory / "inputs.jsonl"
        rows = [row for row in core.read_jsonl(path) if row[1] not in ("a", "start")]
        path.write_text("".join(json.dumps(row) + "\n" for row in rows), encoding="utf-8")
        self.assertFalse(replay.verify(directory)[1])

    def test_cut_short_session_still_replays(self):
        directory = self.record(4, 3000)
        info = json.loads((directory / "session.json").read_text())
        (directory / "session.json").write_text(json.dumps({**info, "finished": False, "frames": 0}))
        with (directory / "inputs.jsonl").open("a") as file:
            file.write('[2999,"a"')
        self.check_matches(directory)

    def test_save_carries_over(self):
        """The save read from memory is the cartridge's, and the next session starts from it."""
        save = random.Random(5).randbytes(core.SRAM_SIZE)
        pyboy = core.make_emulator(ROM.read_bytes(), core.load_symbols(ROM.with_suffix(".sym")), save,
                                   cgb=True, sound=False)
        self.assertEqual(core.read_save(pyboy), save)
        pyboy.tick(600, False, False)
        read, stopped = core.read_save(pyboy), io.BytesIO()
        pyboy.stop(ram_file=stopped)
        self.assertEqual(read, stopped.getvalue())
        kept = self.home / "saves" / f"{ROM.stem}.sav"
        kept.parent.mkdir()
        kept.write_bytes(save)
        first = self.record(6, 1300)
        self.assertEqual((first / "start.sav").read_bytes(), save)
        end = (first / "end.sav").read_bytes()
        self.assertEqual(kept.read_bytes(), end)
        second = record.Session(self.home, ROM, cgb=True, new_save=False, import_save=None)
        second.close()
        self.assertEqual(second.save, end)


if __name__ == "__main__":
    unittest.main()
