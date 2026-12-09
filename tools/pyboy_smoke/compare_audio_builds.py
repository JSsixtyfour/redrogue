"""Compare the sound engine frame by frame between two ROM/sym sets.

Written for the 2026-12-09 VBlank change (ROM_PERFORMANCE Phase 4), which
switched banks directly around _UpdateSound instead of going through the
UpdateSound wrapper. Each build boots to the lobby, then its main loop is
replaced by a two-instruction stub in RAM (`ei / jr @`), so VBlank keeps
running the sound engine every frame and nothing else starts a sound. The same
scripted events are injected at the same VBlank counts:

  music start, a sound effect, a music fade to another song, the low-HP alarm
  (bar red, three tone pairs), and a cry.

At every VBlank exit (its reti) the tool snapshots the whole Crystal engine
state (wMusicPlaying .. $C0EF, channels 5-8), the sound registers $FF10-$FF26
and wave RAM. The two builds must produce identical snapshot sequences.

Measured 2026-12-09, pre-change build (ebec8fbb) vs b072ddc3: 900 frames identical
on DMG and CGB, the state changing on 899 of them. Controls: the same build with
SFX_SWITCH in place of SFX_PRESS_AB differs first at frame 120 (183 frames in
all). A copy with VBlank's `call _UpdateSound` NOPed out cannot even boot to the
lobby (the game waits for sounds that never finish).
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
STUB = 0xDFFC          # ei / jr @ (the loop is STUB + 1)
STACK = 0xDFF0
FRAMES = 900


def schedule():
    music = parse_rgbds_constants(ROOT / "constants/music_constants.asm")
    return [
        (0, "call", "PlayMusic", {"A": 0}),  # MUSIC_NONE: _InitSound clears every channel
        (2, "call", "PlayMusic", {"A": music["MUSIC_CITIES1"]}),
        (120, "call", "PlaySound", {"A": music["SFX_PRESS_AB"]}),
        (240, "fade", music["MUSIC_ROUTES1"], 8),
        (420, "alarm", None, None),
        (700, "call", "PlayCry", {"A": 0x99}),
    ]


def run(root: Path, cgb: bool):
    h = RedRogueHarness(root, root, cgb_mode=cgb)
    frames = []
    try:
        h.boot_to_lobby()
        h.tick(30)
        m = h.pyboy.memory
        rf = h.pyboy.register_file
        start, end = h.symbols.routine_range("VBlank")[1:]
        rom = (root / "pokeblue_debug.gbc").read_bytes()
        reti = next(a for a in range(start, end) if rom[a] == 0xD9)
        channels58 = h.address("wChannel5")
        length = h.address("wChannel2") - h.address("wChannel1")

        events = schedule()

        def snapshot(_):
            frames.append(bytes(m[0xC000:0xC0F0]) + bytes(m[channels58:channels58 + 4 * length])
                          + bytes(m[0xFF10:0xFF27]) + bytes(m[0xFF30:0xFF40]))
            # Inject due events here, at VBlank's reti: VBlank has restored the
            # registers, and [SP] is the stub address it is about to return to.
            sp = rf.SP
            if not events or len(frames) < events[0][0] or (m[sp] | m[sp + 1] << 8) != STUB + 1:
                return
            _, kind, arg, extra = events.pop(0)
            if kind == "call":
                # reti now "returns" into the routine, whose own ret lands in the stub.
                rf.SP = sp - 2
                target = h.address(arg)
                m[sp - 2:sp] = [target & 0xFF, target >> 8]
                for name, value in extra.items():
                    setattr(rf, name, value)
            elif kind == "fade":
                h.write8("wMusicFade", extra)
                h.write8("wMusicFadeID", arg)
                h.write8("wMusicFadeID", 0, offset=1)
            elif kind == "alarm":
                h.write8("wPlayerHPBarColor", 2)
                h.write8("wLowHealthTonePairs", 3 + 1)
                h.write8("wLowHealthAlarm", 0x80)

        # Park in the stub: everything the lobby was doing is abandoned.
        m[STUB:STUB + 3] = [0xFB, 0x18, 0xFE]
        rf.SP = STACK
        rf.PC = STUB
        h.tick(1)
        h._register_at((0, reti), snapshot)
        while len(frames) < FRAMES:
            h.tick(1)
        assert not events, f"events never injected: {events}"
        assert not h.hook_errors, h.hook_errors
    finally:
        h.close()
    return frames[:FRAMES]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("before", type=Path)
    p.add_argument("after", type=Path)
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    results = []
    for cgb in (False, True):
        a, b = run(args.before.resolve(), cgb), run(args.after.resolve(), cgb)
        # Frame 0 still holds each build's own lobby music; compare from the reset on.
        first = next((i for i, (x, y) in enumerate(zip(a, b)) if i >= 1 and x != y), None)
        changing = sum(1 for x, y in zip(a, a[1:]) if x != y)
        result = {"mode": "CGB" if cgb else "DMG", "frames": len(a), "first_difference": first,
                  "frames_where_state_changed": changing,
                  "sha256": hashlib.sha256(b"".join(a)).hexdigest()}
        if first is not None:
            diff = [i for i in range(len(a[first])) if a[first][i] != b[first][i]]
            result["differing_offsets"] = diff[:20]
        results.append(result)
        print(result, flush=True)
    args.output.write_text(json.dumps(results, indent=2) + "\n")
    if any(r["first_difference"] is not None for r in results):
        raise SystemExit("sound engine state differs between builds")
    assert all(r["frames_where_state_changed"] > 300 for r in results), "audio barely moved: check the script"


if __name__ == "__main__":
    main()
