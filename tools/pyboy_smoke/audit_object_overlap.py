"""Audit: do two shown objects share a tile on a fresh procedural floor?

audit_boss_ball_overlap.py checks the boss and the four balls on the forest and
the cave. This checks every object that is shown (has a picture and is not
hidden) on all four procedural areas, which is how three more cases were found
on 2026-12-05, each from a bounded retry that accepted an occupied cell once it
ran out:
  - Facility: the stage-event NPC stood on a real or fake ball in 200 of 1,000
    layouts (the hideout was picked after the balls and never checked them).
  - Forest: the event NPC stood on a ball in 4 of 1,000.
  - Cave: two balls on one cell in 1 of 10,000.
custom_functions/procedural_overlap_fallbacks.asm fixed all three.

"Hidden" is IsObjectHidden's answer (engine/overworld/toggleable_objects.asm),
re-read from RAM: on cave, forest and Facility (WildAreaStageMapTable) slots 1-5
are the boss and ball toggles, Facility slots 6-9 its fake balls, cave and forest
slots 6-7 the event pair; every other slot, and every cemetery slot, uses the
map's own list. The lobby boot arms a stage event, so the event NPCs are shown.

Each layout is a fresh boot with the CMWC state scrambled from the seed, as in
audit_boss_ball_overlap.py, so a seed names the same layout on every run of the
same ROM. The seeds that failed before the fix run first on every invocation.

Usage:
    python3 tools/pyboy_smoke/audit_object_overlap.py [--layouts N] [--stage S] [--root DIR]

Exits non-zero if any layout has two shown objects on one tile.
"""

from __future__ import annotations

import argparse
import json
import random
import sys
import time
from pathlib import Path

STAGES = {
    "cave": ("PROCEDURAL_CAVE_1", "Procedural Cave"),
    "forest": ("PROCEDURAL_FOREST", "Procedural Forest"),
    "facility": ("PROCEDURAL_FACILITY", "Procedural Facility"),
    "cemetery": ("PROCEDURAL_CEMETERY_1", "Procedural Cemetery"),
}

# Measured on b36bd83f (2026-12-05) with this audit's own boot: the forest's four
# layouts and the Facility's first three.
REGRESSION_SEEDS = {"forest": [168, 497, 568, 956], "facility": [0, 4, 9]}

FIXED_TOGGLES = {1: "TOGGLE_WILD_AREA_BOSS", 2: "TOGGLE_WILD_AREA_POKEBALL_1",
                 3: "TOGGLE_WILD_AREA_POKEBALL_2", 4: "TOGGLE_WILD_AREA_POKEBALL_3",
                 5: "TOGGLE_WILD_AREA_POKEBALL_4"}


def hidden(h, toggles, stage, slot):
    name = None
    if stage != "cemetery":
        name = FIXED_TOGGLES.get(slot)
        if name is None and stage == "facility" and 6 <= slot <= 9:
            name = f"TOGGLE_FACILITY_FAKE_BALL_{slot - 5}"
        if name is None and stage != "facility" and slot in (6, 7):
            name = f"TOGGLE_WILD_AREA_NPC_{slot - 5}"
    if name is None:
        at = h.address("wToggleableObjectList")
        while True:
            listed, bit = h.pyboy.memory[at], h.pyboy.memory[at + 1]
            if listed == 0xFF:
                return False
            if listed == slot:
                break
            at += 2
    else:
        bit = toggles[name]
    return bool(h.read8("wToggleableObjectFlags", bit // 8) >> (bit % 8) & 1)


def sample(root, toggles, stage, map_id, description, seed):
    from harness import RedRogueHarness

    h = RedRogueHarness(root, root / "tools/pyboy_smoke/artifacts")
    try:
        h.boot_to_lobby(encounter_kind=4, wild_type=stage)
        rng = random.Random(seed)
        base = h.address("wRandomTable")
        # Never an all-zero CMWC state: zero is absorbing for this generator.
        for offset in range(10):
            h.pyboy.memory[base + offset] = rng.randrange(1, 256)
        h.preload_and_enter_wild_area(map_id, description)
        count = h.read8("wNumSprites")
        pictures = h.read_bytes("wSprite01StateData1", count * 16)[::16]
        positions = h.sprite_positions(count)
        return [(slot + 1, pictures[slot], tuple(positions[slot]), hidden(h, toggles, stage, slot + 1))
                for slot in range(count)]
    finally:
        try:
            h.close()
        except Exception:
            pass


def audit_stage(root, stage, layouts):
    from source_constants import parse_map_constants, parse_rgbds_constants

    toggles = parse_rgbds_constants(root / "constants/toggle_constants.asm")
    map_name, description = STAGES[stage]
    map_id = parse_map_constants(root / "constants/map_constants.asm")[map_name]
    seeds = REGRESSION_SEEDS.get(stage, []) + [s for s in range(layouts) if s not in REGRESSION_SEEDS.get(stage, [])]
    collisions = errors = 0
    started = time.time()
    for seed in seeds:
        try:
            objects = sample(root, toggles, stage, map_id, description, seed)
        except Exception as exc:
            errors += 1
            print(f"  seed {seed}: {type(exc).__name__}: {exc}", flush=True)
            continue
        by_tile = {}
        for slot, picture, position, is_hidden in objects:
            if picture and not is_hidden:
                by_tile.setdefault(position, []).append(slot)
        shared = {str(position): slots for position, slots in by_tile.items() if len(slots) > 1}
        if shared:
            collisions += 1
            print(f"  COLLISION {json.dumps({'seed': seed, 'shared': shared, 'objects': objects})}", flush=True)
    print(f"{description}: {len(seeds)} layouts, {collisions} with a shared tile, {errors} harness errors, "
          f"{time.time() - started:.0f}s", flush=True)
    return collisions, errors


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--layouts", type=int, default=100, help="random layouts per area, after the regression seeds")
    parser.add_argument("--stage", choices=[*STAGES, "all"], default="all")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parents[2],
                        help="tree whose ROM and constants to use (default: this one)")
    args = parser.parse_args()
    root = args.root.resolve()
    sys.path.insert(0, str(root / "tools" / "pyboy_smoke"))
    total = errors = 0
    for stage in (STAGES if args.stage == "all" else [args.stage]):
        found, failed = audit_stage(root, stage, args.layouts)
        total += found
        errors += failed
    print(f"RESULT: {'FAIL' if total or errors else 'PASS'} ({total} collisions, {errors} harness errors)")
    return 1 if total or errors else 0


if __name__ == "__main__":
    sys.exit(main())
