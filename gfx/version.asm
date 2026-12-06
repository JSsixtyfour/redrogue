; "REDROGUE" title-screen version graphic: 13x3 tiles, 2bpp, row-major.
; DMG shows it in the source grays; SGB/CGB colour it with PAL_LOGO1
; (BlkPacket_Titlescreen gives it rows 7-9).
SECTION "Title Version GFX", ROMX, BANK[$2E]

Version_GFX:
	INCBIN "gfx/title/red_rogue_version.2bpp" ; 39 tiles (13x3)
Version_GFXEnd:
