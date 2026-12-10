"""Compare IsObjectHidden's answers between two ROM/sym sets over identical inputs.

Explicit isolated calls, not a player choreography. Each ROM boots to the lobby
once; every case reloads that state, writes the same map, sprite slot, toggle
list, toggle flags and lobby key-swap inputs, invalidates the stage-class cache,
and calls the real IsObjectHidden from wherever that build placed it. Compared:
hIsToggleableObjectOff, the returned SP, and that the flag array is unchanged.

Maps cover the lobby service roster and key-swap attendant, wild-area stages
(cave, forest, cemetery), the Facility's fake balls, rogue stage maps, the
Fighting Dojo reward balls, SS Anne B1F and plain maps. Written for the
2026-12-09 move of IsObjectHidden from bank $03 to $01.
"""
import argparse
import hashlib
import io
import json
import random
from pathlib import Path

from harness import RedRogueHarness
from source_constants import parse_map_constants

ROOT = Path(__file__).resolve().parents[2]
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
CASE_MAPS = ("INDIGO_PLATEAU_LOBBY", "ROUTE_1", "ROUTE_22", "VIRIDIAN_CITY", "CERULEAN_GYM",
             "PROCEDURAL_CAVE_1", "PROCEDURAL_FOREST", "PROCEDURAL_FACILITY",
             "PROCEDURAL_CEMETERY_1", "FIGHTING_DOJO", "SS_ANNE_B1F", "PALLET_TOWN")
FROM_MAPS = ("REWARD_ROOM", "VICTORY_ROAD_1F", "ROUTE_1")


def make_cases(seed, count):
    rng = random.Random(seed)
    cases = []
    for i in range(count):
        list_len = rng.randrange(0, 9)
        cases.append({
            "map": MAPS[CASE_MAPS[i % len(CASE_MAPS)]],
            "slot": rng.randrange(0, 16),
            "list": [(rng.randrange(1, 16), rng.randrange(256)) for _ in range(list_len)],
            "flags": [rng.randrange(256) if rng.random() < 0.7 else 0 for _ in range(32)],
            "from": MAPS[rng.choice(FROM_MAPS)],
            "badges": rng.choice((0xFF, 0x7F, 0x00)),
        })
    return cases


def run(root, cgb, cases):
    h = RedRogueHarness(root, root, cgb_mode=cgb)
    outputs = []
    done = {}
    try:
        h.boot_to_lobby()
        h.tick(120)
        state = io.BytesIO()
        h.save_state(state)
        armed = [False]

        def returned(_):
            if not armed[0]:
                return
            armed[0] = False
            done.update(hidden=h.read8("hIsToggleableObjectOff"),
                        flags=list(h.read_bytes("wToggleableObjectFlags", 32)),
                        sp=h.pyboy.register_file.SP)
            h.pyboy.register_file.PC = h.address("DelayFrame.halt")

        h.register_hook("DelayFrame", returned)
        bank, addr = h.symbols.get("IsObjectHidden")
        for case in cases:
            state.seek(0)
            h.load_state(state)
            h.pyboy.memory[0xFFFF] = 0  # no interrupts: one isolated call
            h.write8("hCurMap", case["map"])
            h.write8("hCurrentSpriteOffset", case["slot"] << 4)
            h.write8("hIsToggleableObjectOff", 0x5A)
            h.write8("wWarpedFromWhichMap", case["from"])
            h.write8("wObtainedBadges", case["badges"])
            prefix = "h" if "hStageClassCache" in h.symbols._symbols else "w"
            h.write8(prefix + "StageClassCache", 0)  # bit 7 clear: recompute for this map
            h.write8(prefix + "StageClassCacheMap", 0xFF)
            base = h.address("wToggleableObjectList")
            for j, (slot, index) in enumerate(case["list"]):
                h.pyboy.memory[base + 2 * j] = slot
                h.pyboy.memory[base + 2 * j + 1] = index
            h.pyboy.memory[base + 2 * len(case["list"])] = 0xFF
            flags = h.address("wToggleableObjectFlags")
            h.pyboy.memory[flags:flags + 32] = case["flags"]
            sp = 0xDFF0
            target = h.address("DelayFrame")
            h.pyboy.memory[sp:sp + 2] = [target & 0xFF, target >> 8]
            h.pyboy.memory[0x2000] = bank
            h.write8("hLoadedROMBank", bank)
            h.pyboy.register_file.SP = sp
            h.pyboy.register_file.PC = addr
            done.clear()
            armed[0] = True
            h.wait_until(lambda: bool(done), "isolated IsObjectHidden return", 4)
            assert done["sp"] == sp + 2, done
            assert done["flags"] == case["flags"], "IsObjectHidden changed the flag array"
            outputs.append(done["hidden"])
        assert not h.hook_errors, h.hook_errors
    finally:
        h.close()
    return outputs


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("before", type=Path)
    p.add_argument("after", type=Path)
    p.add_argument("--output", type=Path, required=True)
    p.add_argument("--cases", type=int, default=1500)
    p.add_argument("--seed", type=int, default=0x0B1D)
    args = p.parse_args()
    cases = make_cases(args.seed, args.cases)
    results = []
    for cgb in (False, True):
        before = run(args.before.resolve(), cgb, cases)
        after = run(args.after.resolve(), cgb, cases)
        diffs = [i for i, (a, b) in enumerate(zip(before, after)) if a != b]
        hidden = sum(1 for x in before if x)
        result = {"mode": "CGB" if cgb else "DMG", "cases": len(cases), "hidden_before": hidden,
                  "differing": len(diffs), "first_differing": [dict(cases[i], before=before[i], after=after[i])
                                                               for i in diffs[:5]],
                  "sha256": hashlib.sha256(json.dumps(before).encode()).hexdigest()}
        results.append(result)
        print({k: v for k, v in result.items() if k != "first_differing"}, flush=True)
        for d in result["first_differing"]:
            print("  differs:", d, flush=True)
    args.output.write_text(json.dumps(results, indent=2) + "\n")
    if any(r["differing"] for r in results):
        raise SystemExit("IsObjectHidden differs between builds")
    # Coverage: the comparison must see both answers.
    assert all(0 < r["hidden_before"] < r["cases"] for r in results), results


if __name__ == "__main__":
    main()
