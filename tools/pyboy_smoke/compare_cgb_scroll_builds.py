"""Compare CGB background colour attributes while scrolling, between two ROM/sym sets.

Written for the 2026-12-09 VBlank change (ROM_PERFORMANCE Phase 4), which now
switches banks directly to call GBCEnhancedRedrawRowOrColumn, the routine that
colours each new row or column as the screen scrolls. With enhanced colours on,
each build takes the same deterministic 80-step wander from the Viridian City door (no trainers, whose sight text would freeze the walk). Every time the
player stands on a tile, the tool records the position, the scroll registers,
and both background maps with their VRAM bank 1 attribute maps. NPC movement
uses the RNG and may differ between builds, so positions are compared, not
frames: every position both builds stood on must show identical maps.

Measured 2026-12-09, pre-change build (ebec8fbb) vs b072ddc3: 37 positions in
two maps (a Viridian City building and the city), all identical, 150 redraw calls
on each build. Control: a copy of the new ROM with VBlank's
`call GBCEnhancedRedrawRowOrColumn` NOPed out differs at most positions and
records 0 redraws.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
BIT_ENHANCED_COLORS = 6
DIRECTIONS = ["up", "left", "down", "right"]
STEPS = 80


def vram(h, bank, start, length):
    # PyBoy rejects banked VRAM slices that reach $A000; read per address.
    return bytes(h.pyboy.memory[bank, addr] for addr in range(start, start + length))


def run(root: Path):
    h = RedRogueHarness(root, root, cgb_mode=True)
    seen = {}
    redraws = {"n": 0}
    try:
        h.boot_to_lobby()
        h.write8("wOptions2", h.read8("wOptions2") | 1 << BIT_ENHANCED_COLORS)
        h.enter_stage_door1(MAPS["VIRIDIAN_CITY"], description="viridian")
        h.register_hook("GBCEnhancedRedrawRowOrColumn", lambda _: redraws.__setitem__("n", redraws["n"] + 1))
        h.tick(10)
        def where():
            return (h.read8("hCurMap"), h.read8("wXCoord"), h.read8("wYCoord"))

        def record():
            key = where()
            if key not in seen:
                h.tick(4)  # let this tile's redraw reach VRAM
                seen[key] = (h.read8("hSCX"), h.read8("hSCY"),
                             hashlib.sha256(vram(h, 0, 0x9800, 0x800)).hexdigest(),
                             hashlib.sha256(vram(h, 1, 0x9800, 0x800)).hexdigest())

        # Deterministic wander: each step tries the directions in a rotating
        # order and keeps the first that moves the player one tile.
        record()
        for step in range(STEPS):
            order = DIRECTIONS[step // 6 % 4:] + DIRECTIONS[:step // 6 % 4]
            for direction in order:
                before = where()
                h.pyboy.button_press(direction)
                h.tick(18)
                h.pyboy.button_release(direction)
                h.wait_until(lambda: h.read8("wWalkCounter") == 0, "step finished", 60)
                if where() != before:
                    break
            record()
        assert not h.hook_errors, h.hook_errors
    finally:
        h.close()
    return seen, redraws["n"]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("before", type=Path)
    p.add_argument("after", type=Path)
    p.add_argument("--output", type=Path, required=True)
    args = p.parse_args()
    a, ra = run(args.before.resolve())
    b, rb = run(args.after.resolve())
    common = sorted(set(a) & set(b))
    differing = [k for k in common if a[k] != b[k]]
    result = {"positions_before": len(a), "positions_after": len(b), "common": len(common),
              "differing": [list(k) for k in differing[:10]], "redraws": [ra, rb]}
    print(result, flush=True)
    args.output.write_text(json.dumps(result, indent=2) + "\n")
    if differing:
        raise SystemExit("background maps or colour attributes differ at the same position")
    assert len(common) >= 20 and min(ra, rb) > 0, "too little scrolling or no redraws: the walk did not cover the path"


if __name__ == "__main__":
    main()
