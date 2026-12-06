"""PFPlaceHouse's fallback: with no free door spot, a ball may stand on the door front.

Measured 2026-12-06: about 3 forests in 10,000 had no house, because every
site's wall block had been braided open or sat beside a ball or the hideout.
The fallback pass lets a ball stand on the front cell: the player picks it up
from beside it, and the door is clear from then on.

Forced here, since it is too rare to meet by seed: every site the first pass
accepts is turned away, and in the second pass only a site with a ball on its
front cell is let through. The forest must then stand its house on such a site,
with the ball reachable from beside it and its door warp armed.
"""
import random
import unittest

from audit_forest_clearings import ENTRANCE_TILE, fc, flood, walkable_cells
from audit_forest_house import FIRST_HOUSE_WARP, HOUSE, SITE_MASK, house_sites
from harness import RedRogueHarness
from source_constants import parse_map_constants
from audit_forest_house import REPO_ROOT, ARTIFACTS

FLAG = 20  # wPFHouseAnyBall (= wPFBallIdx) in wBuffer
SEEDS = range(40)


class ForestHouseBallFallbackTest(unittest.TestCase):
    def forest(self, seed):
        """Generate one forest with the fallback forced. Returns (harness
        results) or None when this seed has no site a ball could rescue."""
        h = RedRogueHarness(REPO_ROOT, ARTIFACTS)
        passes = {"first_yes": 0, "second_offered": 0}
        try:
            h.boot_to_lobby()
            rng = random.Random(seed)
            base = h.address("wRandomTable")
            for offset in range(10):
                h.pyboy.memory[base + offset] = rng.randrange(1, 256)
            scratch = h.address("sProcForestGenScratch")   # SRAM bank 0 is open here
            reject = h.address("PFHouseSiteValid.no")
            flag = h.address("wBuffer") + FLAG

            def yes(_context):
                rf = h.pyboy.register_file
                memory = h.pyboy.memory
                if memory[flag] == 0:
                    passes["first_yes"] += 1
                    rf.PC = reject
                    return
                balls = [(memory[scratch + 2 * i], memory[scratch + 2 * i + 1]) for i in range(4)]
                if (rf.B, rf.C) in balls:            # c is the front cell's row here
                    passes["second_offered"] += 1
                else:
                    rf.PC = reject

            h.register_hook("PFHouseSiteValid.yes", yes)
            forest = parse_map_constants(REPO_ROOT / "constants/map_constants.asm")["PROCEDURAL_FOREST"]
            h.preload_and_enter_wild_area(forest, "Procedural Forest")
            h.unregister_hook("PFHouseSiteValid.yes", yes)
            got = h.read_sram_bytes("sProcForestItemGot", 1, bank=0)[0]
            buf = h.read_bytes("wOverworldMap", 601)
            balls = h.read_sram_bytes("sProcForestBallXY", 8, bank=0)
            return {"passes": passes, "got": got,
                    "playable": tuple(buf[81 + r * 26 + c] for r in range(20) for c in range(20)),
                    "ball_tiles": [(balls[2 * i + 1] - 4, balls[2 * i] - 4) for i in range(4)],
                    "warps": h.warp_entries()}
        finally:
            h.close()

    def test_a_ball_on_the_door_front_rescues_a_forest_with_no_free_spot(self):
        sites = house_sites()
        blockset, walk_tiles = fc.BLOCKSET.read_bytes(), fc.walkable_tiles()
        checked = []
        for seed in SEEDS:
            result = self.forest(seed)
            passes = result["passes"]
            if passes["second_offered"] == 0:
                # Nothing a ball could rescue: the forest stands no house.
                self.assertEqual(result["got"] & SITE_MASK, 0, f"seed {seed}: a house with no spot offered")
                continue
            with self.subTest(seed=seed):
                self.assertGreater(passes["first_yes"], 0, "the first pass was not forced empty")
                site = (result["got"] & SITE_MASK) - 1
                self.assertGreaterEqual(site, 0, "the fallback offered a spot but placed no house")
                x, y = sites[site]
                playable = result["playable"]
                self.assertEqual((playable[y * 20 + x], playable[y * 20 + x + 1]), HOUSE)
                front = (2 * x + 1, 2 * y + 2)
                cells = walkable_cells(playable, blockset, walk_tiles)
                for tile in result["ball_tiles"]:
                    cells.pop(tile, None)
                reach = flood(cells, ENTRANCE_TILE)
                front_cell = {(2 * x + 1 + dx, 2 * y + 2 + dy) for dx in (-1, 0) for dy in (0, 1)}
                on_front = [t for t in result["ball_tiles"] if t in front_cell]
                self.assertTrue(on_front, "the chosen site has no ball on its front cell")
                for tile in on_front:
                    self.assertTrue(any((tile[0] + dx, tile[1] + dy) in reach
                                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))),
                                    f"the ball at {tile} cannot be picked up")
                self.assertNotEqual(result["warps"][FIRST_HOUSE_WARP + site][0], 0xFF,
                                    "the house's door warp is not armed")
                checked.append(seed)
            if len(checked) >= 3:
                break
        self.assertTrue(checked, f"no seed in {SEEDS} had a site a ball could rescue")


if __name__ == "__main__":
    unittest.main(verbosity=2)
