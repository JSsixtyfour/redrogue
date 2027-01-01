; The Dorm TV: a two-frame full-screen picture (gfx/fullscreen/dorm_tv.png),
; shown when the player checks a TV placed with the room furniture system
; (custom_functions/room_decor.asm).
;
; CUTTABLE if ROM space is needed: decoration only, nothing else depends on it,
; and it touches no save data. Frees 3,716 B here, 28 B in "Hidden Events Core"
; and 4 B of HOME. The TV furniture stays and simply does nothing when checked.
; Remove:
; - this file, gfx/fullscreen/dorm_tv.png, and the "Dorm TV" section in main.asm
;   and layout.link
; - the SILPH_CO_DORM map row and its events in data/events/hidden_events.asm
; - DormTVText in data/text_predef_pointers.asm
; - DORM_TV_* and ROOM_*_TV* in constants/misc_constants.asm
; - the hItemAlreadyFound check at .returnAddress in home/hidden_events.asm (back
;   to `xor a` / `jr .done`), unless another hidden event uses it by then
; - tools/pyboy_smoke/test_dorm_tv.py and test_cgb_dorm_tv.py
;
; Three furniture choices put a TV in the room, at two places, so the hidden
; events in SilphCoDorm cover every cell a TV or its console can occupy and
; DormTVHiddenEvent asks the saved furniture whether one is really there. With
; no TV on that cell it reports the cell empty (hItemAlreadyFound, see
; home/hidden_events.asm), because other furniture puts decoration sprites on
; some of the same cells: the couch at (5,1) and the spaceship at (3,4)/(3,5).
; It does the same unless the player faces up, since the screen can only be seen
; from the front.
;
; Everything lives in one section: DormTVText is a text predef (raw dw in
; data/text_predef_pointers.asm), which DisplayTextID resolves in the caller's
; bank, so it must share a bank with DormTVHiddenEvent, its only caller.
;
; Display (DormTVShow), modelled on DisplayDiploma with the trainer card's
; restore. Both frames' tiles are loaded at once. Frame 1 is drawn through
; wTileMap to vBGMap1, where the open text window reads, and frame 2 is written
; straight into the top-left 20x18 of vBGMap0 while the LCD is off; the frames
; alternate by switching the window's tilemap (LCDC bit 6) during VBlank.
; Rewriting wTileMap instead was measured to show a mixed picture for 2 frames
; per swap, because the auto transfer moves wTileMap a third at a time. The
; overworld background lives in vBGMap0 and is never redrawn by ReloadMapData,
; so the region frame 2 covers is saved in wTileMapBackup2 and put back on exit.
; The tiles overwrite vChars2 (tileset and text box tiles)
; and, past DORM_TV_VCHARS2_TILES, the start of vChars1 (font and NPC walking
; frames), so the exit reloads the font, the text box tiles and the tileset
; (including the Dorm's extended $60-$78 art, which LoadTextBoxTilePatterns
; restores on this map), and CloseTextDisplay, reached through TextScriptEnd,
; rebuilds the map view, the CGB attributes and the sprites.

DEF DORM_TV_VCHARS2_TILES EQU $80 ; tile IDs $00-$7F address vChars2

DormTVHiddenEvent::
; wHiddenEventFunctionArgument = DORM_TV_* (which cell was checked)
	ld a, [wSpritePlayerStateData1FacingDirection]
	cp SPRITE_FACING_UP
	jr nz, .noTV                ; beside or behind the TV

	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [sRoomFurniture]
	ld b, a                     ; bits 0-3 TOP, bits 4-6 MIDDLE
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (room_decor.asm header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a

	ld a, [wHiddenEventFunctionArgument]
	cp DORM_TV_ON_TABLE
	jr z, .table
	ld c, a
	ld a, b
	and %00001111
	cp ROOM_TOP_TV_GAME
	jr z, .show                 ; both the TV and its console are there
	cp ROOM_TOP_TV
	jr nz, .noTV
	ld a, c
	cp DORM_TV_ON_WALL
	jr z, .show                 ; plain TV: the cell below it is floor
.noTV
	ld a, $ff
	ldh [hItemAlreadyFound], a
	ret

.table
	ld a, b
	and %01110000
	cp ROOM_MIDDLE_TV_GAME << 4
	jr nz, .noTV

.show
	; No text box: the picture is the whole response, so DisplayTextID should
	; only set up the open-text state and run DormTVText's asm.
	call DisableAutoTextBoxDrawing
	tx_pre_jump DormTVText

DormTVText::
	text_asm
	call DormTVShow
	ld a, TRUE
	ldh [hNoWaitAfterText], a
	jp TextScriptEnd

; The picture data comes before DormTVShow so its size is a constant there.
DormTVTiles:
	INCBIN "gfx/fullscreen/dorm_tv.2bpp"
DormTVTilesEnd:
	ASSERT DormTVTilesEnd - DormTVTiles <= $100 * TILE_SIZE, \
		"Dorm TV picture needs more than 256 tiles"

DormTVTilemap:
	INCBIN "gfx/fullscreen/dorm_tv.tilemap"
DormTVTilemapEnd:
	ASSERT DormTVTilemapEnd - DormTVTilemap == 2 * SCREEN_AREA, \
		"Dorm TV tilemap must hold exactly two full-screen frames"

DormTVShow:
	ldh a, [hTileAnimations]
	push af
	; Animated water and flower tiles are written into vChars2 from VBlank,
	; which would draw over the picture's tiles at those IDs.
	xor a
	ldh [hTileAnimations], a
	ldh [hUpdateSpritesEnabled], a
	call GBPalWhiteOutWithDelay3
	call ClearSprites
	call DisableLCD
	ld hl, DormTVTiles
	ld de, vChars2
IF DormTVTilesEnd - DormTVTiles > DORM_TV_VCHARS2_TILES * TILE_SIZE
	ld bc, DORM_TV_VCHARS2_TILES * TILE_SIZE
	call CopyData
	ld hl, DormTVTiles + DORM_TV_VCHARS2_TILES * TILE_SIZE
	ld de, vChars1
	ld bc, DormTVTilesEnd - (DormTVTiles + DORM_TV_VCHARS2_TILES * TILE_SIZE)
ELSE
	ld bc, DormTVTilesEnd - DormTVTiles
ENDC
	call CopyData
	ld hl, DormTVTilemap
	ld de, wTileMap
	ld bc, SCREEN_AREA
	call CopyData
	ld hl, vBGMap0
	ld de, wTileMapBackup2
	call DormTVSaveBGRegion
	ld hl, DormTVTilemap + SCREEN_AREA
	ld de, vBGMap0
	call DormTVLoadBGRegion
	call EnableLCD

	; One palette for the whole screen. Ditto's whole-screen palette is
	; PAL_GRAYMON, the closest existing palette to a four-shade grey picture,
	; and this command path needs no room in the palette bank ($1C).
	ld a, DITTO
	ld [wWholeScreenPaletteMonSpecies], a
	xor a
	ld [wWholeScreenPaletteMonForm], a
	lb bc, SET_PAL_POKEMON_WHOLE_SCREEN, 0
	call RunPaletteCommand
	call Delay3 ; wTileMap reaches VRAM in thirds; reveal it whole
	call DormTVLoadGreyPalette
	call GBPalNormal

	; Drop any press made while the picture loaded. A button still held from
	; opening the TV is not a new press, so it neither closes the picture nor
	; holds up the animation.
	call Joypad

.nextFrame
	ld d, DORM_TV_TICKS_PER_FRAME
.tick
	push de
	call DelayFrame
	call Joypad ; a farcall underneath, so keep d safe
	pop de
	ldh a, [hJoyPressed]
	and PAD_A | PAD_B
	jr nz, .exit
	dec d
	jr nz, .tick
	call DormTVSwapFrame
	jr .nextFrame

.exit
	call GBPalWhiteOutWithDelay3
	ldh a, [rLCDC]
	set B_LCDC_WIN_MAP, a       ; the window reads vBGMap1 everywhere else
	ldh [rLCDC], a
	call DisableLCD
	ld hl, wTileMapBackup2
	ld de, vBGMap0
	call DormTVLoadBGRegion
	call EnableLCD
	call LoadFontTilePatterns
	call ReloadMapData ; text box tiles, map view, tileset
	call Delay3        ; let the map view reach VRAM before any colour returns
	pop af
	ldh [hTileAnimations], a
	ld a, 1
	ldh [hUpdateSpritesEnabled], a
	jp RunDefaultPaletteCommand

DormTVSwapFrame:
; Switch the window between frame 1 (vBGMap1) and frame 2 (vBGMap0) inside
; VBlank, so no frame is drawn half from each. Interrupts are off while
; waiting: a VBlank handler that ran past line 153 would otherwise hide every
; VBlank from this loop.
	di
.waitVBlank
	ldh a, [rLY]
	cp LY_VBLANK
	jr c, .waitVBlank
	ldh a, [rLCDC]
	xor LCDC_WIN_MAP
	ldh [rLCDC], a
	ei
	ret

DormTVLoadGreyPalette:
; CGB only. PAL_GRAYMON is a mauve grey on CGB, so BG palette 0 is set to the
; four shades in neutral grey instead, at VBlank. wLastBGP then records the
; normal BGP, so the GBPalNormal that follows leaves this palette alone, and
; the white-out on exit, a different BGP, rebuilds every palette as usual.
	ldh a, [hGBC]
	and a
	ret z
	di
.waitVBlank
	ldh a, [rLY]
	cp LY_VBLANK
	jr c, .waitVBlank
	ld a, BGPI_AUTOINC
	ldh [rBGPI], a
	ld hl, DormTVGreyPalette
	ld c, PAL_SIZE
.copy
	ld a, [hli]
	ldh [rBGPD], a
	dec c
	jr nz, .copy
	; Same WRAM bank 2 access as UpdateGBCPal_BGP_: interrupts off, and back
	; in bank 1 before popping, because the stack is in the banked window.
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	ld a, %11100100 ; GBPalNormal's BGP
	ld [wLastBGP], a
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	ei
	ret

DormTVGreyPalette:
	RGB 31, 31, 31
	RGB 21, 21, 21
	RGB 10, 10, 10
	RGB  3,  3,  3

DormTVSaveBGRegion:
; hl = the top-left of a BG map, de = SCREEN_AREA bytes. LCD off.
	ld b, SCREEN_HEIGHT
.row
	ld c, SCREEN_WIDTH
.col
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .col
	push bc
	ld bc, TILEMAP_WIDTH - SCREEN_WIDTH
	add hl, bc
	pop bc
	dec b
	jr nz, .row
	ret

DormTVLoadBGRegion:
; hl = SCREEN_AREA bytes, de = the top-left of a BG map. LCD off.
	ld b, SCREEN_HEIGHT
.row
	ld c, SCREEN_WIDTH
.col
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .col
	ld a, TILEMAP_WIDTH - SCREEN_WIDTH
	add e
	ld e, a
	adc d
	sub e
	ld d, a
	dec b
	jr nz, .row
	ret
