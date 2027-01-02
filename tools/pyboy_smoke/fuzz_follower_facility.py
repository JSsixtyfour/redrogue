"""Seeded pad reversals. Run directly with Python, outside the smoke suite."""
import argparse
from collections import Counter
import io
import random

import test_facility_deep_floor as deep
from harness import RedRogueHarness


def run(speed, seed, trials):
    rng = random.Random(seed)
    t = deep.FacilityDeepFloorTest()
    h = t.h = RedRogueHarness(deep.ROOT, deep.ARTIFACTS, cgb_mode=True)
    h.allow_deep_facility_floor = True
    stats = Counter()
    directions = ("up", "down", "left", "right")
    try:
        t.deep_facility()
        h.write8("wOptions2", (h.read8("wOptions2") & 127) | (128 if speed == 60 else 0))
        h.tick(60)
        for floor in (1, 2):
            if floor == 2:
                t.trip("descend")
            t.pad_hop("seed initial pad")
            state = io.BytesIO()
            h.save_state(state)
            sprite_count = h.read8("wNumSprites")
            warps = h.hook_flag("WarpFound2")
            steps = h.hook_flag("FollowerQueuePlayerStep")
            blocks = h.hook_flag("OverworldLoopLessDelay.stuckLand",
                                 lambda: stats.update(["blocked passes"]) if h.read8("hTextID") == 15 else None)
            joy = h.hook_flag("JoypadOverworld")
            for trial in range(trials):
                h.load_state(state)
                trace = []
                awaiting_step = False
                direction = trial % 4
                try:
                    for i in range(12):
                        if i:
                            direction = direction ^ 1 if rng.random() < .55 else rng.randrange(4)
                        hold = rng.choice([1, 3, 7, 15, 17, 21, 32]) if i else 20
                        buttons = [directions[direction]]
                        if rng.random() < .25:
                            buttons.append("b")
                        if rng.random() < .15:
                            buttons.append(directions[(direction + 2) % 4])
                        trace.append((buttons, hold))
                        before = warps["count"]
                        previous_steps = steps["count"]
                        for key in buttons:
                            h.pyboy.button_press(key)
                        h.tick(hold)
                        for key in buttons:
                            h.pyboy.button_release(key)
                        h.tick(40)
                        old = joy["count"]
                        h.wait_until(lambda: joy["count"] >= old + 3 and not h.read8("hJoyIgnore")
                                     and not h.read8("wWalkCounter"), "control after release", 1500)
                        if awaiting_step and steps["count"] > previous_steps:
                            stats["walked after warp"] += 1
                            awaiting_step = False
                        if warps["count"] != before:
                            stats["input warps"] += warps["count"] - before
                            awaiting_step = True
                        h.write8("wProcFacilityWildBudget", 0)
                        assert h.read8("hCurMap") == deep.FAC
                        if t.floor() != floor:
                            assert warps["count"] > before
                            t.on_own_pad("natural floor change")
                            stats["floor changes"] += 1
                            break
                        assert h.read8("wNumSprites") == sprite_count
                        assert not h.read8("wMiscFlags") & 4
                        assert h.read8("wFollowerCommandBufferSize") in (*range(16), 255)
                        assert h.read8("wSprite15StateData1PictureID")
                        assert bool(h.pyboy.memory[0xFF4D] & 128) == (speed == 60)
                        stats["inputs"] += 1
                except Exception:
                    print(speed, seed, floor, trial, trace, h.diagnostic_state(), flush=True)
                    raise
            stats["steps"] += steps["count"]
            h.load_state(state)
            for label, hook in zip(("WarpFound2", "FollowerQueuePlayerStep",
                                    "OverworldLoopLessDelay.stuckLand", "JoypadOverworld"),
                                   (warps, steps, blocks, joy)):
                h.unhook_flag(label, hook)
            print(speed, seed, "through floor", floor, stats, flush=True)
        assert stats["walked after warp"] and stats["steps"] and stats["blocked passes"]
    finally:
        h.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--seed", type=int, default=641)
    parser.add_argument("--trials", type=int, default=24)
    args = parser.parse_args()
    for fps in (30, 60):
        run(fps, args.seed, args.trials)
