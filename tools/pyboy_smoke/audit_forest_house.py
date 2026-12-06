#!/usr/bin/env python3
"""Audit: every generated forest stands its rest house, reachable and armed.

PROCEDURAL_SUBROOMS_PLAN Phase 4. PFPlaceHouse puts a two-block house over
trees on one of the door spots in constants/forest_house_site_constants.asm.
For each forest (real warp-in, one fresh boot each, like
audit_forest_clearings.py) this checks:

  * a house was placed (the spot is in sProcForestItemGot bits 0-4) and both
    of its blocks are in the map;
  * exactly that spot's door warp is armed;
  * the cell in front of the door is reachable from the entrance under the
    full collision model (walkable quadrants plus FOREST's elevation pairs),
    and no object stands on the tile the player steps out onto, except a ball
    put there by PFPlaceHouse's fallback, which must be reachable to pick up;
  * at most 1 forest in 1,000 has no house (no site free even for the fallback);
  * every ball and the exit are still reachable (the house cut nothing).

Usage:
    python3 tools/pyboy_smoke/audit_forest_house.py [--seeds 200]
"""

from __future__ import annotations

import argparse
import random
import re
from collections import Counter
from pathlib import Path

from audit_forest_clearings import ENTRANCE_TILE, fc, flood, walkable_cells, exit_event_tiles
from harness import RedRogueHarness
from source_constants import parse_map_constants

REPO_ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"
SITE_MASK = 0x1F
HOUSE = (0x19, 0x1C)
FIRST_HOUSE_WARP = 3


def house_sites() -> list[tuple[int, int]]:
    text = (REPO_ROOT / "constants/forest_house_site_constants.asm").read_text(encoding="utf-8")
    return [(int(x), int(y)) for x, y in re.findall(r"^\s*house_site\s+(\d+),\s*(\d+)", text, re.M)]


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--seeds", type=int, default=200)
    args = parser.parse_args()

    sites = house_sites()
    blockset, walk_tiles = fc.BLOCKSET.read_bytes(), fc.walkable_tiles()
    forest = parse_map_constants(REPO_ROOT / "constants" / "map_constants.asm")["PROCEDURAL_FOREST"]
    used: Counter = Counter()
    problems = errors_run = fallback_houses = 0
    for seed in range(args.seeds):
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS)
        try:
            h.boot_to_lobby()
            rng = random.Random(seed)
            base = h.address("wRandomTable")
            for offset in range(10):
                h.pyboy.memory[base + offset] = rng.randrange(1, 256)
            h.preload_and_enter_wild_area(forest, "Procedural Forest")
        except Exception as exc:
            errors_run += 1
            print(f"seed {seed}: harness {type(exc).__name__}: {exc}")
            h.close()
            continue
        buf = h.read_bytes("wOverworldMap", 601)
        playable = tuple(buf[81 + r * 26 + c] for r in range(20) for c in range(20))
        got = h.read_sram_bytes("sProcForestItemGot", 1, bank=0)[0]
        balls = h.read_sram_bytes("sProcForestBallXY", 8, bank=0)
        exit_i = h.read_sram_bytes("sProcForestExitI", 1, bank=0)[0]
        exit_edge = h.read_sram_bytes('sProcForestExitEdge',1,bank=0)[0]
        warps = h.warp_entries()
        objects = set()
        for slot in range(1, 16):
            objects.add((h.read8("wSprite01StateData2MapX", offset=16 * (slot - 1)) - 4,
                         h.read8("wSprite01StateData2MapY", offset=16 * (slot - 1)) - 4))
        h.close()

        found = []
        ball_tiles = [(balls[2 * i + 1] - 4, balls[2 * i] - 4) for i in range(4)]
        cells = walkable_cells(playable, blockset, walk_tiles)
        for tile in ball_tiles:
            cells.pop(tile, None)
        reach = flood(cells, ENTRANCE_TILE)

        site = (got & SITE_MASK) - 1
        if site < 0:
            used["(none)"] += 1
            print(f"seed {seed}: no house")
        else:
            used[site] += 1
            x, y = sites[site]
            if (playable[y * 20 + x], playable[y * 20 + x + 1]) != HOUSE:
                found.append(f"site {site} {(x, y)} holds {playable[y * 20 + x]:02X} {playable[y * 20 + x + 1]:02X}")
            front = (2 * x + 1, 2 * y + 2)
            # PFPlaceHouse's fallback (2026-12-06) may put a ball on the front:
            # picked up from beside it, it leaves the door clear for good.
            ball_front = front in ball_tiles
            if ball_front:
                fallback_houses += 1
                if not any((front[0] + dx, front[1] + dy) in reach
                           for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                    found.append(f"the ball on door front {front} cannot be picked up")
            elif front not in reach:
                found.append(f"door front {front} unreachable")
            if front in objects and not ball_front:
                found.append(f"an object stands on the door front {front}")
        for n in range(len(sites)):
            armed = warps[FIRST_HOUSE_WARP + n][0] != 0xFF
            if n == 0 and warps[31][0] != 0xFF:
                top=warps[31]
                expected=[top[0]+(top[0]!=0),top[1]+(top[0]==0),top[2]+1,top[3]]
                if warps[FIRST_HOUSE_WARP] != expected:
                    found.append('reserved house slot does not match the grotto bottom row')
                continue
            if armed != (n == site):
                found.append(f"door warp {n} armed={armed}")
        for i, (bx, by) in enumerate(ball_tiles):
            if not any((bx + dx, by + dy) in reach for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                found.append(f"ball {i} at {(bx, by)} unreachable")
        exit_tiles = exit_event_tiles(exit_edge,exit_i)
        if not exit_tiles & reach:
            found.append("exit unreachable")
        for line in found:
            print(f"seed {seed}: {line}")
        problems += len(found)

    housed = args.seeds - errors_run - used["(none)"]
    # A forest with every door spot taken has no house, by design (PFPlaceHouse).
    # Measured 2026-12-06: 3 in 10,000 (seeds 2950, 3907, 6339). Allow 1 in 1,000.
    allowed = max(1, args.seeds // 1000)
    if used["(none)"] > allowed:
        print(f"PROBLEM {used['(none)']} forests without a house, over the {allowed} allowed")
        problems += 1
    print(f"forests {args.seeds}: with a house {housed} ({fallback_houses} with a ball on the door front), "
          f"problems {problems}, harness errors {errors_run}")
    print(f"sites used {len([k for k in used if k != '(none)'])}/{len(sites)}:",
          dict(sorted((k, v) for k, v in used.items() if k != "(none)")))
    return 1 if problems or errors_run else 0


if __name__ == "__main__":
    raise SystemExit(main())
