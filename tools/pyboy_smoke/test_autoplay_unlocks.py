"""autoplay --time-warp and --key-items: the state they write is the game's own.
The active species groups, the Champion draw and the key item uses are read back
through the game's routines, on both boot paths."""
import argparse
import unittest

import autoplay
import run_autoplay
from source_constants import parse_trainer_class_indexes
from test_smoke import HarnessTestCase

KIT = autoplay.key_items_arg("LEFTOVERS:3,TURN_REWIND:2,DOOR_DICE:3,MON_DICE:2,PP_TONIC,KO_DEFIANCE:3")
USES = ("wHealAllItemLevel", "wRestorePPItemLevel", "wKODefianceUsages", "wTurnRewindUsages")


class KeyItemsArgTest(unittest.TestCase):
    def test_tiers_are_the_ones_on_screen_and_three_are_active(self):
        self.assertEqual(autoplay.key_items_arg("leftovers,rare_lens:3,mon_dice:2,shiny_charm"),
                         (("LEFTOVERS", 0, True), ("RARE_LENS", 2, True), ("MON_DICE", 1, True),
                          ("SHINY_CHARM", 0, False)))
        for bad in ("LEFTOVER", "LEFTOVERS:4", "LEFTOVERS:0", "EXP_ALL", "LEFTOVERS,LEFTOVERS"):
            with self.subTest(bad=bad), self.assertRaises(argparse.ArgumentTypeError):
                autoplay.key_items_arg(bad)


class ReplayFlagsTest(unittest.TestCase):
    def test_a_replay_command_parses_back_to_the_same_game(self):
        given = run_autoplay.build_parser().parse_args(
            ["--new-game", "--rom", "pokered", "--difficulty", "VERY_EASY", "--challenges", "0x21",
             "--time-warp", "cleared", "--key-items", "leftovers:3,rare_lens", "--appearance", "25"])
        replay = autoplay.build_parser().parse_args(run_autoplay.replay_flags(given).split())
        for name in ("new_game", "rom", "difficulty", "challenges", "time_warp", "key_items", "appearance",
                     "runs", "vary", "cgb", "player", "errands", "max_frames"):
            self.assertEqual(getattr(replay, name), getattr(given, name), name)
        self.assertEqual(run_autoplay.replay_flags(run_autoplay.build_parser().parse_args([])), "")


class UnlocksTest(HarnessTestCase):
    def groups(self) -> int:
        return self.harness.call_routine("RogueGetActiveGroupMaskFar",
                                         capture=lambda h: h.pyboy.register_file.E)

    def champions(self, draws: int) -> set[str]:
        """The Champions the game's own roll picks, over `draws` rolls."""
        h = self.harness
        names = {value: name for name, value in
                 parse_trainer_class_indexes(autoplay.ROOT / "constants/trainer_constants.asm").items()}
        seen = set()
        for seed in range(draws):
            h.seed_rng([1, 2, 3, seed])
            seen.add(names[h.call_routine("RollElite4AndChampion",
                                          capture=lambda h: h.read8("wRunChampion"))])
        return seen

    def test_without_the_switch_a_new_game_has_kanto_alone(self):
        self.start_new_game(None)
        self.assertEqual(self.groups(), 0b001)

    def test_fresh_opens_both_groups_and_oak_is_still_owed(self):
        self.start_new_game(autoplay.Unlocks(time_warp="fresh"))
        self.assertEqual(self.groups(), 0b111)
        self.assertEqual(self.champions(12), {"PROF_OAK"})

    def test_cleared_lets_the_champion_be_cynthia(self):
        self.start_new_game(autoplay.Unlocks(time_warp="cleared"))
        self.assertEqual(self.groups(), 0b111)
        self.assertLessEqual({"PROF_OAK", "CYNTHIA_CHAMPION", "RIVAL3"}, self.champions(40))

    def test_key_items_have_their_first_run_uses(self):
        h = self.harness
        autoplay.boot(h, seed=1, unlocks=autoplay.Unlocks(key_items=KIT))
        written = {name: h.read8(name) for name in USES}
        self.assertEqual(h.read8("wDiceCharges"), 3 | 2 << 2 | 1 << 4)  # 1 + tier each, 2 bits a die
        for name in USES:
            h.write8(name, 0xEE)
        h.call_routine("ApplyKeyItemTierEffects")
        self.assertEqual(written, {name: h.read8(name) for name in USES})
        bits = autoplay.key_item_bits()
        stored = int.from_bytes(bytes(h.read_sram_bytes("sKeyItemsBitfield", 4)), "little")
        self.assertEqual({name: stored >> bit & 3 for name, bit in bits.items() if stored >> bit & 3},
                         {name: 3 if active else 1 for name, _tier, active in KIT})

    def test_the_kit_keeps_its_uses_past_the_intro_gift(self):
        h = self.harness
        autoplay.boot_new_game(h, seed=1, unlocks=autoplay.Unlocks(key_items=KIT))
        agent = autoplay.AutoplayAgent(h, seed=1)
        entered = None
        for _ in range(20000):
            agent.step()
            if agent.current_map == agent.oaks_lab:
                entered = h.pyboy.frame_count if entered is None else entered
                if agent.last_overworld_frame > entered:
                    break
        else:
            self.fail("Oak's Lab was not reached")
        self.assertEqual(h.read8("wKODefianceUsages"), 3)
        self.assertEqual(h.read8("wDiceCharges"), 3 | 2 << 2 | 1 << 4)

    def start_new_game(self, unlocks):
        """NEW GAME up to the first overworld frame, where the switch writes."""
        h = self.harness
        autoplay.boot_new_game(h, seed=1, unlocks=unlocks)
        agent = autoplay.AutoplayAgent(h, seed=1)
        for _ in range(5000):
            agent.step()
            if agent.last_overworld_frame >= 0:
                h.park_before_hijack(idle=True)
                return
        self.fail("the overworld was not reached")


if __name__ == "__main__":
    unittest.main()
