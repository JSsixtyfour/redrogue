; The ten PAL_*MON rows, PAL_MEWMON to PAL_GRAYMON in constant order. INCLUDEd by
; data/gfx/cgb_palettes.asm (bank $1C) and by func_enhancedcolor.asm ($2C), whose
; palette builder cannot read the other bank.
	; PAL_MEWMON	;reworked to match red/blue tones 
	RGB 31, 31, 31
	RGB 30, 17,  11
	RGB 11,  5,  14
	RGB  3,  3,  3

	; PAL_BLUEMON
	RGB 31, 31, 31
	RGB 16, 18, 31
	RGB  0,  1, 25
	RGB  3,  3,  3

	; PAL_REDMON
	RGB 31, 31, 31
	RGB 31, 17,  0
	RGB 31,  0,  0
	RGB  3,  3,  3

	; PAL_CYANMON
	RGB 31, 31, 31
	RGB 16, 26, 31
	RGB  0, 17, 31
	RGB  3,  3,  3

	; PAL_PURPLEMON
	RGB 31, 31, 31
	RGB 25, 15, 31
	RGB 19,  0, 22
	RGB  3,  3,  3

	; PAL_BROWNMON
	RGB 31, 31, 31
	RGB 29, 18, 10
	RGB 17,  9,  5
	RGB  3,  3,  3

	; PAL_GREENMON
	RGB 31, 31, 31
	RGB 17, 31, 11
	RGB  1, 22,  6
	RGB  3,  3,  3

	; PAL_PINKMON
	RGB 31, 31, 31
	RGB 31, 15, 18
	RGB 31,  0,  6
	RGB  3,  3,  3

	; PAL_YELLOWMON
	RGB 31, 31, 31
	RGB 31, 31,  0
	RGB 28, 14,  0
	RGB  3,  3,  3

	; PAL_GREYMON
	RGB 31, 31, 31
IF DEF(_YSPRITES)	;Use Yellow's version of gray if using yellow sprites
	RGB 20, 23, 10
	RGB 11, 11,  5
ELSE				;Else use the converted R/B stye of gray
	RGB 21, 14, 16	
	RGB 10,  9, 12
ENDC
	RGB  3,  3,  3

