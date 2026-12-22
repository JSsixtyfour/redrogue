"""Cave floor-probe exhaustion must still finish all four item records."""
import unittest

import save_reload
import test_cave_deep_floor as cave
from harness import RedRogueHarness


class CaveBallFallbackTest(unittest.TestCase):
    def exercise(self, seed, fail_slots, no_floor=False):
        h = RedRogueHarness(cave.ROOT, cave.ARTIFACTS)
        self.addCleanup(h.close)
        h.allow_deep_cave_floor = True
        h.boot_to_lobby(battle_count=33, encounter_kind=4)
        h.write8("wStatusFlags6", h.read8("wStatusFlags6") & 127)
        h.write8("wStageEvent", 0)
        h.write8("wObtainedBadges", 15)
        h.seed_rng([seed & 255, seed >> 8, 13, 1])
        attempts = [0] * 4
        placed = h.hook_flag("PCPlaceWildAreaItems.accept")
        fallback = h.hook_flag("PCFindFreeBallCell")

        def reject(_):
            slot = placed["count"]
            if slot in fail_slots:
                attempts[slot] += 1
                h.pyboy.register_file.A = 0

        # Override only the floor comparison, leaving the map, RNG, retry
        # counter and placement code intact. Check the instruction first.
        def reject_floor(label, offset):
            bank, addr = h.symbols.get(label)
            addr += offset
            self.assertEqual(list(h.pyboy.memory[bank, addr:addr + 2]), [0xfe, 1])
            h._register_at((bank, addr), reject)

        reject_floor("PCPlaceWildAreaItems.floorRetry", 20)
        if no_floor:
            reject_floor("PCFindFreeBallCell.cell", 3)
        h.preload_and_enter_wild_area(cave.CAVE, "cave")
        self.assertTrue(save_reload.settle(h))
        self.assertEqual(placed["count"], 4)
        self.assertEqual(fallback["count"], len(fail_slots))
        for i in fail_slots:
            self.assertEqual(attempts[i], 600 if no_floor else 200)
        items = h.read_bytes("wRogueItem", 8)[::2]
        self.assertTrue(all(items), items)
        self.assertEqual(h.read_sram_bytes("sProcCaveBallItems", 4, bank=0), items)
        self.assertEqual(h.read_sram_bytes("sProcCaveBallsStaged", 1, bank=0), [1])
        positions = h.sprite_positions(5)[1:]
        self.assertEqual(len(set(map(tuple, positions))), 4)
        self.assertEqual(h.read_sram_bytes("sProcCaveBallXY", 8, bank=0),
                         [v + 4 for pair in positions for v in pair])
        for i, pair in enumerate(positions):
            self.assertEqual(all(0 <= v < 40 for v in pair), not (no_floor and i in fail_slots))
        self.assertFalse(h.hook_errors)
        h.park_before_hijack()
        save_reload.save_now(h)
        boot = save_reload.Reboot(save_reload.sram_image(h))
        self.addCleanup(boot.close)
        g = boot.h
        g.allow_deep_cave_floor = True
        boot.load()
        self.assertTrue(boot.overworld and save_reload.settle(g))
        self.assertEqual(g.sprite_positions(5)[1:], positions)
        self.assertEqual(g.read_bytes("wRogueItem", 8)[::2], items)
        self.assertFalse(g.hook_errors)
        return g

    def test_all_random_searches_exhausted(self):
        h = self.exercise(63001, range(4))
        h.write8("wProcCaveWildBudget", 0)
        walker = cave.CaveDeepFloorTest()
        walker.h = h
        seen = []
        h.register_hook("TryPickUpItem", lambda _: seen.append(h.pyboy.register_file.A))
        item = h.read8("wRogueItem")
        # The lobby's pockets can already hold 99 of the rolled item, and a full
        # stack leaves the ball on the floor by design (TryPickUpItem): the roll
        # gave Rare Candy at 99 on 2026-12-22. Make room for this item only, so
        # the pickup is what is checked. GetPocketItemCount.read: hl = the
        # pocket's count array, c = the item's index in it.
        def make_room(_):
            if h.read8("wCurItem") == item:
                count = h.pyboy.register_file.HL + h.pyboy.register_file.C
                h.pyboy.memory[count] = min(h.pyboy.memory[count], 98)
        h.register_hook("GetPocketItemCount.read", make_room)
        y, x = h.sprite_positions(2)[1]
        walker.face_and_press_a((x, y), avoid_warps=True)
        for _ in range(120):
            h.tap("a", 4)
            h.tick(6)
            if seen and save_reload.settle(h):
                break
        self.assertEqual(seen, [item])
        self.assertTrue(save_reload.settle(h))
        self.assertTrue(h.read8("wToggleableObjectFlags", cave.BALL1 // 8) & (1 << (cave.BALL1 % 8)))
        self.assertFalse(h.hook_errors)

    def test_late_exhaustion(self):
        self.exercise(63106, [3])

    def test_no_cell_keeps_other_slots_valid(self):
        self.exercise(63004, [1], no_floor=True)
