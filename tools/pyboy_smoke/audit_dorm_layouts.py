#!/usr/bin/env python3
"""Every Dorm furniture layout can be lived in: 10 TOP x 6 MIDDLE x 3 BOTTOM x 2 PC.

Each layout is loaded by the game's own LoadMapData with a doll in all 8 spots (random,
repeats allowed) and again with none. The two on the LONG DESK stand behind it, against
the wall, so they can be seen but not talked to. From the bed the player must be able to reach the
PC, both exits and a tile beside every doll, and no doll may stand on another, in a wall
it can never be reached from, or on the PC, the exits or the spawn.

    audit_dorm_layouts.py [--cgb] [--shots DIR]
"""

from __future__ import annotations

import argparse
import io
from itertools import product
from pathlib import Path
import random
import re

from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
SPAWN, PC, EXITS = (1, 7), (0, 1), ((4, 7), (5, 7))
DOLLS = 45
DIRECTIONS = ((1, 0), (-1, 0), (0, 1), (0, -1))


def names(label: str) -> list[str]:
    """The menu's own option names, for readable findings."""
    source = (ROOT / "custom_functions/room_pc.asm").read_text(encoding="utf-8")
    body = source.split(f"\n{label}:", 1)[1].split("\n\n", 1)[0]
    return re.findall(r'db "([^@"]*)@"', body)


def walkable(blocks: list[int], blockset: bytes, passable: set[int]) -> set[tuple[int, int]]:
    tiles = set()
    for by, bx in product(range(4), range(4)):
        block = blocks[by * 4 + bx]
        for qy, qx in product(range(2), range(2)):  # collision is the lower left tile of a step
            if blockset[block * 16 + (qy * 2 + 1) * 4 + qx * 2] in passable:
                tiles.add((bx * 2 + qx, by * 2 + qy))
    return tiles


def flood(free: set[tuple[int, int]], start: tuple[int, int]) -> set[tuple[int, int]]:
    seen, todo = {start}, [start]
    while todo:
        x, y = todo.pop()
        for dx, dy in DIRECTIONS:
            step = (x + dx, y + dy)
            if step in free and step not in seen:
                seen.add(step)
                todo.append(step)
    return seen


def check(blocks, dolls, blockset, passable, behind_desk=()) -> list[str]:
    """dolls: {slot: (x, y)}. behind_desk: spots only to look at."""
    floor = walkable(blocks, blockset, passable)
    found = []
    if SPAWN not in floor:
        found.append("the bed spawn is not walkable")
    spots = list(dolls.values())
    if len(set(spots)) != len(spots):
        found.append(f"two dolls on one tile: {spots}")
    reach = flood(floor - set(spots), SPAWN)
    for slot, spot in dolls.items():
        if spot in (PC, SPAWN, *EXITS):
            found.append(f"doll {slot} stands on {spot}")
        if slot not in behind_desk and not any((spot[0] + dx, spot[1] + dy) in reach for dx, dy in DIRECTIONS):
            found.append(f"doll {slot} at {spot} cannot be reached")
    if (PC[0], PC[1] + 1) not in reach:
        found.append("the PC cannot be reached from below")
    for spot in EXITS:
        if spot not in reach:
            found.append(f"the exit {spot} cannot be reached")
    return found


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--cgb", action="store_true")
    parser.add_argument("--shots", type=Path, help="save a picture of every option, dolls out")
    args = parser.parse_args()
    maps = parse_map_constants(ROOT / "constants/map_constants.asm")
    blockset = (ROOT / "gfx/blocksets/dorm.bst").read_bytes()
    source = (ROOT / "data/tilesets/collision_tile_ids.asm").read_text(encoding="utf-8")
    line = re.search(r"\nDorm_Coll::\s*\n\s*coll_tiles ([^\n]*)", source).group(1)
    passable = {int(v.strip().lstrip("$"), 16) for v in line.split(",")}
    tops, middles = names("RoomTopNameTable"), names("RoomMiddleNameTable")
    rng = random.Random(1)

    h = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=args.cgb)
    problems = checked = 0
    try:
        h.boot_debug1(maps["SILPH_CO_DORM"])
        h.park_before_hijack()
        base = io.BytesIO()
        h.save_state(base)
        for top, middle, bottom, pc in product(range(10), range(6), range(3), range(2)):
            for filled in (True, False):
                h.load_state(base)
                furniture = [top | middle << 4 | (bottom > 0) << 7, pc | (bottom == 2) << 1]
                slots = [rng.randrange(1, DOLLS + 1) if filled else 0 for _ in range(8)]
                h.write_sram_bytes("sRoomFurniture", furniture)
                h.write_sram_bytes("sRoomDecorSlots", slots)
                h.call_routine("LoadMapData")
                blocks = [h.read8("wOverworldMap", 33 + 10 * y + x) for y in range(4) for x in range(4)]
                dolls = {}
                for slot in range(1, 9):
                    if h.read8(f"wSprite{slot:02d}StateData1"):
                        y = h.read8(f"wSprite{slot:02d}StateData2MapY") - 4
                        x = h.read8(f"wSprite{slot:02d}StateData2MapX") - 4
                        dolls[slot] = (x, y)
                live = {1, 2, 3, 4, 7} | ({5, 6} if middle in (2, 3) else {5} if middle == 5 else set()) | (
                    {8} if pc else set())
                found = check(blocks, dolls, blockset, passable, (7, 8) if pc else ())
                if set(dolls) != (live if filled else set()):
                    found.append(f"dolls shown in spots {sorted(dolls)}, expected {sorted(live) if filled else []}")
                h.tick(4)
                if h.read_sram_bytes("sRoomFurniture", 2) != furniture or h.read_sram_bytes("sRoomDecorSlots", 8) != slots:
                    found.append("loading the room changed its saved furniture")
                checked += 1
                for text in found:
                    problems += 1
                    print(f"TOP {tops[top] if top < len(tops) else top}, MIDDLE {middles[middle]}, BOTTOM {bottom}, "
                          f"PC {pc}, dolls {filled}: {text}")
                if args.shots and filled and (bottom, pc) == (top % 3, top % 2) and middle == top % 6:
                    args.shots.mkdir(parents=True, exist_ok=True)
                    h.tick(40, render=True)
                    h.pyboy.screen.image.convert("RGB").save(args.shots / f"dorm_{top}.png")
    finally:
        h.close()
    print(f"{checked} rooms checked ({'CGB' if args.cgb else 'DMG'}), {problems} problems")
    return 1 if problems or checked != 720 else 0


if __name__ == "__main__":
    raise SystemExit(main())
