; PAL_SNORLAX_FOLLOWER: base Snorlax's overworld follower. INCLUDEd by
; data/gfx/cgb_palettes.asm (bank $1C, plain colors) and by
; func_enhancedcolor.asm ($2C, Enhanced Colors), whose palette builder cannot
; read the other bank. The follower shows only the second color (white, this,
; black), so that one is the body color.
	RGB 31, 31, 31
	RGB  9, 18, 19
	RGB  2,  9, 10
	RGB  3,  3,  3
