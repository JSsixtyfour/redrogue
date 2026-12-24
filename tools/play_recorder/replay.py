"""Play recorded sessions again, without a window, and check that they match. See README.md."""
from __future__ import annotations

import argparse
import json
import sys
import time
from collections.abc import Callable
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import core


def load(directory: Path) -> dict:
    info = json.loads((directory / "session.json").read_text(encoding="utf-8"))
    rows = core.read_jsonl(directory / "inputs.jsonl")
    checks = core.read_jsonl(directory / "checks.jsonl")
    rom = directory.parent.parent / "roms" / info["rom_sha256"][:12] / info["rom"]
    return {"info": info, "rom": rom, "save": (directory / "start.sav").read_bytes(), "checks": checks,
            "presses": [row for row in rows if row[1] != "mark"],
            "marks": [row for row in rows if row[1] == "mark"]}


def drive(pyboy, session: dict, on_check: Callable[[int, str, str], bool]) -> None:
    """Feed a session's presses to an emulator. on_check(frame, recorded, replayed) returns False to stop."""
    presses, at, frame = session["presses"], 0, 0
    for check_frame, recorded in session["checks"]:
        while frame < check_frame:
            while at < len(presses) and presses[at][0] == frame:
                _, name, pressed = presses[at]
                (pyboy.button_press if pressed else pyboy.button_release)(name)
                at += 1
            pyboy.tick(1, False, False)
            frame += 1
        if not on_check(frame, recorded, core.ram_hash(pyboy)):
            return


def verify(directory: Path) -> tuple[str, bool]:
    session = load(directory)
    info = session["info"]
    pyboy = core.make_emulator(session["rom"].read_bytes(), core.load_symbols(session["rom"].with_suffix(".sym")),
                               session["save"], cgb=info["cgb"], sound=False)
    good, bad = [0], []

    def on_check(frame: int, recorded: str, replayed: str) -> bool:
        if recorded != replayed:
            bad.append(frame)
            return False
        good[0] += 1
        return True

    begun = time.perf_counter()
    drive(pyboy, session, on_check)
    seconds = time.perf_counter() - begun
    pyboy.stop(save=False)
    frames = session["checks"][-1][0] if session["checks"] else 0
    text = f"{directory.name}: {good[0]} of {len(session['checks'])} checks match, {frames / 3600:.1f} min of play"
    text += f", {len(session['marks'])} marked, replayed in {seconds:.1f} s"
    text += "" if info["finished"] else ", recording was cut short"
    text += f". FIRST DIFFERENCE by frame {bad[0]}" if bad else ""
    return text, not bad and bool(session["checks"])


def main() -> int:
    parser = argparse.ArgumentParser(description="Replay recorded sessions and check that they match.")
    parser.add_argument("sessions", type=Path, nargs="*", help="session folders (default: all)")
    parser.add_argument("--jobs", type=int, default=4)
    args = parser.parse_args()
    sessions = args.sessions or sorted(path.parent for path in core.HOME.glob("sessions/*/session.json"))
    if not sessions:
        print("No sessions found.")
        return 1
    with ProcessPoolExecutor(min(args.jobs, len(sessions))) as pool:
        results = list(pool.map(verify, sessions))
    for text, _ in results:
        print(text)
    return 0 if all(ok for _, ok in results) else 1


if __name__ == "__main__":
    sys.exit(main())
