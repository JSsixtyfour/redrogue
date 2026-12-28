"""The reward menu's trade must not draw the player in front of the menu box.

The menu box covers the player, so UpdatePlayerSprite hides them. Closing the
trade's party menu runs RestoreScreenTilesAndReloadTilePatterns, whose sprite
pass used to run while wTileMap still held the party menu. The tile under the
player there is an HP-bar tile ($6B), and a text-box limit of $79 on every map
(raised for the Dorm's extended tileset) counted it as map art. The player was
shown, and stayed drawn over the restored reward menu for about 10 visible
frames until the next PrintText's sprite pass. Measured 2026-11-10: 21 frames
with the player's image index set before the fix, 0 after.
"""
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
HIDDEN = 0xFF


class RewardTradeSpriteTest(unittest.TestCase):
    def check_trade_label(self, h):
        """TRADE leaves a space after the longest name and stays inside the box."""
        tiles = h.read_bytes("wTileMap", 20 * 18)

        def row(y, first, last):
            return list(tiles[20 * y + first:20 * y + last + 1])

        space, side, top_right, bottom_right = 0x7F, 0x7C, 0x7B, 0x7E
        trade = [0x80 + ord(letter) - ord("A") for letter in "TRADE"]
        self.assertEqual(row(4, 12, 18), [space, *trade, side])  # names fill columns 2-11
        self.assertEqual(row(0, 18, 18), [top_right], "the GIVE box is not as wide as the menu")
        self.assertEqual(row(2, 18, 18), [bottom_right], "the GIVE box is not as wide as the menu")
        self.assertEqual(row(11, 18, 18), [bottom_right])

    def test_player_stays_hidden_behind_reward_menu_after_party_menu(self):
        maps = parse_map_constants(ROOT / "constants/map_constants.asm")
        events = parse_rgbds_constants(ROOT / "constants/event_constants.asm")
        h = RedRogueHarness(ROOT, ROOT / "builds/reward_trade_sprite", cgb_mode=True)
        try:
            h.boot_to_lobby(battle_count=37)
            h.enter_stage_door1(maps["ROUTE_1"], description="Route 1")
            h.tick(60)
            # Offer a trade for the lead's own species so the party menu opens.
            h.write8("wroguenpctradegive", h.read8("wPartySpecies"))
            h.write8("wroguenpctradeget", 0x24)  # Pidgey
            h.write8("wroguenpctradeform", 0)
            h.write8("wroguenpctradedialogue", 0)
            h.write8("wRogueFlagsBitfield", h.read8("wRogueFlagsBitfield") | 4)  # BIT_ROGUE_TRADE_ACTIVE
            menu = h.hook_flag("RogueRewardMenu")
            party = h.hook_flag("DisplayPartyMenu")
            restored = h.hook_flag("InGameTrade_RestoreScreen")
            for i in range(4):
                h.set_event(events[f"EVENT_BEAT_ROUTE_1_TRAINER_{i}"])
            h.wait_until(lambda: menu["count"] > 0, "the reward menu", 600)
            # Read the greeting; stop as soon as the box is up.
            for _ in range(60):
                if h.read8("wTileMap", 20 * 4 + 17) == 0x84:  # the E of TRADE
                    break
                h.tap("a", 2)
                h.tick(10)
            h.tick(30)
            self.check_trade_label(h)

            # Cursor starts on the TRADE slot: A through the offer to the party menu.
            for _ in range(60):
                if party["count"]:
                    break
                h.tap("a", 2)
                h.tick(10)
            self.assertTrue(party["count"], "the trade never opened the party menu")
            h.tick(60)
            self.assertEqual(h.read8("wSpritePlayerStateData1ImageIndex"), HIDDEN,
                             "the menu box should already hide the player")

            h.tap("a", 2)  # pick the lead, which closes the party menu
            shown = []
            for frame in range(150):
                h.tick(1)
                if h.read8("wSpritePlayerStateData1ImageIndex") != HIDDEN:
                    shown.append(frame)
            self.assertTrue(restored["count"], "the party menu never closed")
            self.assertEqual(shown, [], "player drawn over the reward menu")
            self.assertFalse(h.hook_errors, h.hook_errors)
        finally:
            h.close()


if __name__ == "__main__":
    unittest.main()
