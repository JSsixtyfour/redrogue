"""Ordinary START close does not reapply SGB palettes after recovery revert."""
from pathlib import Path
import unittest

from harness import RedRogueHarness

ROOT = Path(__file__).resolve().parents[2]


class StartMenuSGBPaletteTest(unittest.TestCase):
    def check_close(self, *, sgb=False, cgb=False, button='b'):
        h = RedRogueHarness(ROOT, ROOT/'builds/sgb_palette_recovery_20261027/tests', cgb_mode=cgb)
        try:
            h.boot_to_lobby(battle_count=37)
            if sgb:
                # Exercise GB-side packet production. PyBoy does not emulate
                # the SNES palette state or the EverDrive menu.
                h.write8('wOnSGB', 1)
                h.write8('wDefaultPaletteCommand', 9)  # SET_PAL_OVERWORLD
                h.write8('wLastMap', 0x0c)  # ROUTE_1
            h.tick(60)
            packets = []
            def sent(_):
                ptr = h.pyboy.register_file.HL
                packets.append(list(h.pyboy.memory[ptr:ptr+16]))
            h.register_hook('SendSGBPacket', sent)
            refresh = h.hook_flag('RunDefaultPaletteCommand')
            party = h.hook_flag('StartMenu_Pokemon')
            h.tap('start', 4)
            h.tick(30)
            self.assertEqual(packets, [])
            refresh_before = refresh['count']
            h.tap(button, 4)
            h.tick(60)
            self.assertEqual(h.read8('hWY'), 144)
            self.assertEqual(party['count'], 0)
            self.assertEqual(refresh['count'], refresh_before)
            self.assertEqual(packets, [])
            # Compare the restored overworld tilemap with the full wrapped
            # physical BG map after ordinary menu close.
            sx, sy = h.read8('hSCX')//8, h.read8('hSCY')//8
            actual = [h.pyboy.memory[0x9800+((sy+y)%32)*32+(sx+x)%32]
                      for y in range(18) for x in range(20)]
            self.assertEqual(actual, h.read_bytes('wTileMap', 360))
        finally:
            h.close()

    def test_sgb_b_close_skips_palette_refresh(self):
        self.check_close(sgb=True)

    def test_sgb_start_close_skips_palette_refresh(self):
        self.check_close(sgb=True, button='start')

    def test_dmg_close_skips_refresh(self):
        self.check_close()


    def test_text_close_ignores_stale_cgb_flag(self):
        for sgb in (False, True):
            with self.subTest(sgb=sgb):
                check_text_close(self, cgb=False, sgb=sgb, enhanced=True)


def check_text_close(test, *, cgb, sgb, enhanced):
    """A CGB save can carry the overworld palette flag onto a DMG."""
    h = RedRogueHarness(ROOT, ROOT/'tools/pyboy_smoke/artifacts', cgb_mode=cgb)
    try:
        h.boot_to_lobby()
        h.write8('wOnSGB', int(sgb))
        h.write8('wOptions2', (h.read8('wOptions2') & ~0x40) | (int(enhanced) << 6))
        h.write8('wRogueFlagsBitfield2', h.read8('wRogueFlagsBitfield2') | 8)
        party = h.read_bytes('wPartyCount', 8)
        builder = h.hook_flag('MakeOverworldBGMapAttributes.jump_in')
        h.call_routine('MakeAndTransferOverworldBGMapAttributes_CloseText')
        test.assertEqual(h.read_bytes('wPartyCount', 8), party)
        test.assertEqual(builder['count'], int(cgb and enhanced))
        test.assertFalse(h.hook_errors)
    finally:
        h.close()
