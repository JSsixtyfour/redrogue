"""Floor 2 of a deep Facility: is there a south entrance, and is every walkable
step reachable from the arrival pad? One shard: --start/--count seeds.

usage: python3 probe_facility_floor2_entrance.py [--rom NAME] [--start N] [--count N] [--walk-out]
--walk-out: on the first floor 2, arrive on the entrance and walk down.
"""
import argparse
import io
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import audit_facility_stranded_quadrants as sq  # noqa: E402
import test_facility_deep_floor as t  # noqa: E402
from harness import RedRogueHarness  # noqa: E402

ap = argparse.ArgumentParser()
ap.add_argument("--rom", default="pokeblue_debug")
ap.add_argument("--start", type=int, default=0)
ap.add_argument("--count", type=int, default=20)
ap.add_argument("--walk-out", action="store_true")
args = ap.parse_args()

h = RedRogueHarness(t.ROOT, t.ARTIFACTS, rom=args.rom)
h.allow_deep_facility_floor = True
case = t.FacilityDeepFloorTest("test_lobby_decides_and_the_default_is_ordinary")
case.h = h
blockset = sq.BLOCKSET.read_bytes()
floors = doors = armed = stranded = failed = 0
blocks = {}
try:
    h.boot_to_lobby(battle_count=11, encounter_kind=4)
    h.write8("wStageEvent", 0)
    h.write8("wStatusFlags6", h.read8("wStatusFlags6") | 0x80)   # Debug 2: every Facility is deep
    lobby = io.BytesIO()
    h.save_state(lobby)
    for n in range(args.start, args.start + args.count):
        h.load_state(lobby)
        h.seed_rng((n & 255, (n >> 8) ^ 0x5A, n * 7 & 255, 1))
        h.preload_and_enter_wild_area(t.FAC, "facility")
        h.write8("wProcFacilityWildBudget", 0)
        try:
            case.trip("down")
        except AssertionError as error:
            failed += 1
            print(f"seed {n}: descent failed: {error}")
            continue
        floors += 1
        buffer = h.read_bytes("wOverworldMap", 601)
        playable = [buffer[81 + y * 26 + x] for y in range(20) for x in range(20)]
        block = playable[19 * 20 + 9]
        blocks[block] = blocks.get(block, 0) + 1
        cells = sq.passable(blockset, playable)
        doors += (18, 39) in cells or (19, 39) in cells
        armed += h.warp_entries()[0][0] != 0xFF
        pad = h.warp_entries()[t.FIRST_PAD + case.subroom_pad()]
        lost = cells - sq.flood(cells, (pad[1], pad[0]))
        if lost:
            stranded += 1
            print(f"seed {n}: {len(lost)} walkable steps cut off: {sorted(lost)[:8]}")
        if args.walk_out and floors == 1:
            h.write8("hWarpDestinationMap", t.FAC)
            h.write8("wDestinationWarpID", 0)
            h.write8("wStatusFlags3", h.read8("wStatusFlags3") | 1 << 3)
            h.tick(400)
            print("on the entrance:", case.floor(), h.read8("wYCoord"), h.read8("wXCoord"))
            h.pyboy.button_press("down")
            h.tick(300)
            h.pyboy.button_release("down")
            print(f"walked down: map ${h.read8('hCurMap'):02x} (the Facility is ${t.FAC:02x})")
finally:
    h.close()
print(f"floors2 {floors} open-south {doors} entrance-warp-armed {armed} cut-off {stranded} failed {failed} "
      f"blocks { {hex(k): v for k, v in sorted(blocks.items())} }")
