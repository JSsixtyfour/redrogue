"""Play Red Rogue in a window and record the session. See README.md.

Only button presses are recorded. There are no save states and no rewind, because a session has to be
one unbroken line of play. The game's own SAVE works and carries over to the next session.
"""
from __future__ import annotations

import argparse
import ctypes
import hashlib
import json
import shutil
import sys
import time
from datetime import datetime
from pathlib import Path

import numpy as np
import sdl2

import core

REPO = Path(__file__).resolve().parents[2]
WIDTH, HEIGHT = 160, 144
RATE = 48000
QUEUE_TARGET = 4 * 800  # samples of sound kept waiting (about 67 ms)
FAST_FORWARD = 10
DEFAULT_KEYS = {  # SDL key names; the same layout as BGB's defaults
    "a": ["S"], "b": ["A"], "select": ["Left Shift", "Right Shift"], "start": ["Return"],
    "up": ["Up"], "down": ["Down"], "left": ["Left"], "right": ["Right"],
    "fast": ["Keypad +", "Space"], "pause": ["P"], "mark": ["F1"], "fullscreen": ["F11"],
}
PAD = {  # by position: the right face button is A, the bottom one is B
    sdl2.SDL_CONTROLLER_BUTTON_B: "a", sdl2.SDL_CONTROLLER_BUTTON_A: "b",
    sdl2.SDL_CONTROLLER_BUTTON_BACK: "select", sdl2.SDL_CONTROLLER_BUTTON_START: "start",
    sdl2.SDL_CONTROLLER_BUTTON_DPAD_UP: "up", sdl2.SDL_CONTROLLER_BUTTON_DPAD_DOWN: "down",
    sdl2.SDL_CONTROLLER_BUTTON_DPAD_LEFT: "left", sdl2.SDL_CONTROLLER_BUTTON_DPAD_RIGHT: "right",
    sdl2.SDL_CONTROLLER_BUTTON_RIGHTSHOULDER: "fast", sdl2.SDL_CONTROLLER_BUTTON_LEFTSHOULDER: "mark",
}


def load_keys(path: Path) -> dict[int, str]:
    if not path.exists():
        path.write_text(json.dumps(DEFAULT_KEYS, indent=1) + "\n", encoding="utf-8")
    names = {**DEFAULT_KEYS, **json.loads(path.read_text(encoding="utf-8"))}
    keys = {}
    for action, wanted in names.items():
        for name in wanted:
            code = sdl2.SDL_GetKeyFromName(name.encode())
            if not code:
                raise SystemExit(f"{path}: SDL has no key called {name!r}")
            keys[code] = action
    return keys


class Session:
    """The files of one recording. Written as play goes on, so a crash loses at most the last seconds."""

    def __init__(self, home: Path, rom_path: Path, *, cgb: bool, new_save: bool, import_save: Path | None):
        sym_path = rom_path.with_suffix(".sym")
        self.rom, sym = rom_path.read_bytes(), sym_path.read_bytes()
        self.symbols = core.load_symbols(sym_path)
        sha = hashlib.sha256(self.rom).hexdigest()
        store = home / "roms" / sha[:12]
        store.mkdir(parents=True, exist_ok=True)
        for name, data in ((sym_path.name, sym), (rom_path.name, self.rom)):
            if not (store / name).exists():
                core.write_atomic(store / name, data)
        self.save_path = home / "saves" / f"{rom_path.stem}.sav"
        self.save_path.parent.mkdir(exist_ok=True)
        stamp = datetime.now().strftime("%Y-%m-%d_%H%M%S")
        imported = import_save.read_bytes() if import_save else None
        if self.save_path.exists() and (new_save or import_save):
            shutil.move(self.save_path, self.save_path.with_name(f"{rom_path.stem}_before_{stamp}.sav"))
        if imported is not None:
            core.write_atomic(self.save_path, imported)
        self.save = self.save_path.read_bytes() if self.save_path.exists() else bytes(core.SRAM_SIZE)
        if len(self.save) < core.SRAM_SIZE:
            raise SystemExit(f"{self.save_path} is {len(self.save)} bytes, not a 32 KB save")
        self.save = self.save[:core.SRAM_SIZE]
        self.dir = home / "sessions" / f"{stamp}_{rom_path.stem}"
        self.dir.mkdir(parents=True)
        (self.dir / "start.sav").write_bytes(self.save)
        self.info = {"format": 1, "rom": rom_path.name, "rom_sha256": sha, "cgb": cgb,
                     "started": stamp, "finished": False, "frames": 0}
        self.write_info()
        self.inputs = (self.dir / "inputs.jsonl").open("a", encoding="utf-8")
        self.checks = (self.dir / "checks.jsonl").open("a", encoding="utf-8")

    def write_info(self) -> None:
        core.write_atomic(self.dir / "session.json", (json.dumps(self.info, indent=1) + "\n").encode())

    def log(self, file, row: list) -> None:
        file.write(json.dumps(row, separators=(",", ":")) + "\n")
        file.flush()

    def keep_save(self, data: bytes) -> None:
        if data != self.save:
            self.save = data
            core.write_atomic(self.save_path, data)

    def close(self) -> None:
        self.inputs.close()
        self.checks.close()

    def finish(self, frames: int, pyboy, stats: dict) -> None:
        self.log(self.checks, [frames, core.ram_hash(pyboy)])
        self.keep_save(core.read_save(pyboy))
        (self.dir / "end.sav").write_bytes(self.save)
        self.info.update(finished=True, frames=frames, **stats)
        self.write_info()
        self.close()


class Buttons:
    """Turns key events into at most one change per button per frame: a tap shorter than a frame
    still reaches the game, and holding a key and a pad button together releases once."""

    def __init__(self):
        self.sources: dict[str, set] = {name: set() for name in core.BUTTONS}
        self.down: set[str] = set()
        self.tapped: set[str] = set()

    def change(self, name: str, source, pressed: bool) -> None:
        if pressed:
            self.sources[name].add(source)
            self.tapped.add(name)
        else:
            self.sources[name].discard(source)

    def frame(self) -> list[tuple[str, int]]:
        changes = []
        for name in core.BUTTONS:
            want = bool(self.sources[name]) or name in self.tapped
            if want != (name in self.down):
                changes.append((name, int(want)))
                (self.down.add if want else self.down.discard)(name)
        self.tapped.clear()
        return changes


class Window:
    def __init__(self, scale: int, volume: int, hidden: bool = False):
        if sdl2.SDL_Init(sdl2.SDL_INIT_VIDEO | sdl2.SDL_INIT_AUDIO | sdl2.SDL_INIT_GAMECONTROLLER) < 0:
            raise SystemExit("SDL could not start: " + sdl2.SDL_GetError().decode())
        flags = sdl2.SDL_WINDOW_RESIZABLE | (sdl2.SDL_WINDOW_HIDDEN if hidden else 0)
        centre = sdl2.SDL_WINDOWPOS_CENTERED
        self.window = sdl2.SDL_CreateWindow(b"Red Rogue", centre, centre, WIDTH * scale, HEIGHT * scale, flags)
        self.renderer = sdl2.SDL_CreateRenderer(self.window, -1, 0)
        sdl2.SDL_RenderSetLogicalSize(self.renderer, WIDTH, HEIGHT)
        self.texture = sdl2.SDL_CreateTexture(self.renderer, sdl2.SDL_PIXELFORMAT_ABGR8888,
                                              sdl2.SDL_TEXTUREACCESS_STREAMING, WIDTH, HEIGHT)
        want = sdl2.SDL_AudioSpec(RATE, sdl2.AUDIO_S16SYS, 2, 512)
        self.audio = sdl2.SDL_OpenAudioDevice(None, 0, want, sdl2.SDL_AudioSpec(0, 0, 0, 0), 0)
        self.gain = volume * 256 // 100
        self.started = False
        self.fullscreen = False
        self.pads: dict[int, object] = {}

    def draw(self, picture: np.ndarray) -> None:
        picture = np.ascontiguousarray(picture)
        sdl2.SDL_UpdateTexture(self.texture, None, picture.ctypes.data_as(ctypes.c_void_p), WIDTH * 4)
        sdl2.SDL_RenderClear(self.renderer)
        sdl2.SDL_RenderCopy(self.renderer, self.texture, None, None)
        sdl2.SDL_RenderPresent(self.renderer)

    def queued(self) -> int:
        return sdl2.SDL_GetQueuedAudioSize(self.audio) // 4 if self.audio else 0

    def play(self, samples: np.ndarray) -> None:
        if not self.audio or self.queued() > 3 * QUEUE_TARGET:
            return
        data = np.clip(samples.astype(np.int32) * self.gain, -32768, 32767).astype(np.int16).tobytes()
        sdl2.SDL_QueueAudio(self.audio, data, len(data))
        if not self.started and self.queued() >= QUEUE_TARGET:
            sdl2.SDL_PauseAudioDevice(self.audio, 0)
            self.started = True

    def silence(self) -> None:
        """Before a pause or fast forward: drop waiting sound and fill up again afterwards."""
        if self.audio:
            sdl2.SDL_PauseAudioDevice(self.audio, 1)
            sdl2.SDL_ClearQueuedAudio(self.audio)
            self.started = False

    def title(self, text: str) -> None:
        sdl2.SDL_SetWindowTitle(self.window, text.encode())

    def toggle_fullscreen(self) -> None:
        self.fullscreen = not self.fullscreen
        sdl2.SDL_SetWindowFullscreen(self.window, sdl2.SDL_WINDOW_FULLSCREEN_DESKTOP if self.fullscreen else 0)

    def close(self) -> None:
        if self.audio:
            sdl2.SDL_CloseAudioDevice(self.audio)
        sdl2.SDL_DestroyWindow(self.window)
        sdl2.SDL_Quit()


def events():
    event = sdl2.SDL_Event()
    while sdl2.SDL_PollEvent(ctypes.byref(event)):
        yield event


def play(session: Session, window: Window, keys: dict[int, str], on_frame=None) -> dict:
    """The main loop. on_frame(frame) is for tests: it may push SDL events, or return True to quit."""
    pyboy = core.make_emulator(session.rom, session.symbols, session.save, cgb=session.info["cgb"], sound=True)
    buttons, frame, marks = Buttons(), 0, 0
    fast, paused, running = False, False, True
    late = gaps = timed = 0
    due = time.perf_counter()
    try:
        while running:
            if on_frame and on_frame(frame):
                break
            for event in events():
                action, source, pressed = None, None, False
                if event.type == sdl2.SDL_QUIT:
                    running = False
                elif event.type in (sdl2.SDL_KEYDOWN, sdl2.SDL_KEYUP) and not event.key.repeat:
                    source = event.key.keysym.sym
                    action, pressed = keys.get(source), event.type == sdl2.SDL_KEYDOWN
                elif event.type in (sdl2.SDL_CONTROLLERBUTTONDOWN, sdl2.SDL_CONTROLLERBUTTONUP):
                    source = ("pad", event.cbutton.which, event.cbutton.button)
                    action, pressed = PAD.get(event.cbutton.button), event.type == sdl2.SDL_CONTROLLERBUTTONDOWN
                elif event.type == sdl2.SDL_CONTROLLERDEVICEADDED:
                    pad = sdl2.SDL_GameControllerOpen(event.cdevice.which)
                    window.pads[sdl2.SDL_JoystickInstanceID(sdl2.SDL_GameControllerGetJoystick(pad))] = pad
                elif event.type == sdl2.SDL_CONTROLLERDEVICEREMOVED:
                    pad = window.pads.pop(event.cdevice.which, None)
                    if pad:
                        sdl2.SDL_GameControllerClose(pad)
                    for held in buttons.sources.values():
                        held -= {s for s in held if isinstance(s, tuple) and s[1] == event.cdevice.which}
                if action in core.BUTTONS:
                    buttons.change(action, source, pressed)
                elif action == "fast":
                    fast = pressed
                    window.silence()
                    due = time.perf_counter()
                elif pressed and action == "pause":
                    paused = not paused
                    window.silence()
                    window.title("Red Rogue - PAUSED" if paused else "Red Rogue - recording")
                elif pressed and action == "mark":
                    marks += 1
                    session.log(session.inputs, [frame, "mark", marks])
                    window.title(f"Red Rogue - moment {marks} marked")
                elif pressed and action == "fullscreen":
                    window.toggle_fullscreen()
            if paused:
                time.sleep(0.02)
                due = time.perf_counter()
                continue

            for name, pressed in buttons.frame():
                session.log(session.inputs, [frame, name, pressed])
                (pyboy.button_press if pressed else pyboy.button_release)(name)
            show = not fast or frame % FAST_FORWARD == 0
            pyboy.tick(1, show, True)
            frame += 1
            samples = pyboy.sound.raw_buffer_head // 2
            if show:
                window.draw(pyboy.screen.ndarray)
            if not fast:
                timed += 1
                gaps += window.started and window.queued() == 0
                window.play(pyboy.sound.raw_ndarray[:samples])
            if frame % core.CHECK_EVERY == 0:
                session.log(session.checks, [frame, core.ram_hash(pyboy)])
                session.keep_save(core.read_save(pyboy))
                clock = f"{frame // 216000}:{frame // 3600 % 60:02}:{frame // 60 % 60:02}"
                window.title(f"Red Rogue - recording {clock}" + (f", {marks} marked" if marks else ""))

            # Pace by the length of sound this frame made, nudged to keep the sound queue steady.
            due += samples / RATE / (FAST_FORWARD if fast else 1)
            if not fast and window.started:
                due += 0.0003 if window.queued() > QUEUE_TARGET else -0.0003
            wait = due - time.perf_counter()
            if wait > 0:
                time.sleep(wait)
            elif wait < -0.008:
                late += not fast
                if wait < -0.1:
                    due = time.perf_counter()
    except KeyboardInterrupt:
        pass
    finally:
        stats = {"marks": marks, "normal_speed_frames": timed, "late_frames": late, "sound_gaps": int(gaps)}
        session.finish(frame, pyboy, stats)
        pyboy.stop(save=False)
    return stats


def main() -> int:
    parser = argparse.ArgumentParser(description="Play Red Rogue and record the session.")
    parser.add_argument("--rom", type=Path, default=REPO / "pokered.gbc", help="a .gbc with its .sym beside it")
    parser.add_argument("--dmg", action="store_true", help="play as an original Game Boy instead of a Game Boy Color")
    parser.add_argument("--new-save", action="store_true", help="start without a save (the old one is kept, renamed)")
    parser.add_argument("--import-save", type=Path, help="start from a copy of this 32 KB .sav, e.g. BGB's")
    parser.add_argument("--scale", type=int, default=4)
    parser.add_argument("--volume", type=int, default=60)
    args = parser.parse_args()
    core.HOME.mkdir(parents=True, exist_ok=True)
    window = Window(args.scale, args.volume)
    keys = load_keys(core.HOME / "keys.json")
    session = Session(core.HOME, args.rom.resolve(), cgb=not args.dmg, new_save=args.new_save,
                      import_save=args.import_save)
    print(f"Recording to {session.dir}\nClose the window to stop.")
    stats = play(session, window, keys)
    window.close()
    seconds = session.info["frames"] // 60
    print(f"Saved {seconds // 60} min {seconds % 60} s of play, {stats['marks']} marked moments.")
    print(f"Smoothness: {stats['late_frames']} late frames and {stats['sound_gaps']} sound gaps "
          f"in {stats['normal_speed_frames']} frames.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
