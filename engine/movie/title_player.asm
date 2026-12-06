; The trainer on the title screen: the player character of the save on the
; cartridge. Reached by farcall from DisplayTitleScreen with the LCD off, on
; every entry (B from the main menu comes back through it too).
;
; RED, and every case with no usable save, keeps the original 40x56 title art
; in 8x8 objects with the Poke Ball in his hand. Any other appearance is its
; 56x56 battle front pic, unchanged, in 8x16 objects (7 columns x 4 rows = 28
; objects, 7 per line), standing still with no ball. The LCDC object size is
; the only record of which is showing: TitleScreenAnimateBallIfStarterOut reads
; it, and the title's exit puts 8x8 back before anything else runs.

DEF TITLE_PORTRAIT_X EQU 82 ; screen pixels: Red's left edge, overlapping the mon as he does
DEF TITLE_PORTRAIT_Y EQU 80 ; the same top line as Red's title art
DEF TITLE_PORTRAIT_ROWS EQU 4 ; 8x16 objects per column: 56 lines + 8 blank
DEF TITLE_PORTRAIT_PALETTE EQU 2 ; CGB object palette, as Red's title art
	ASSERT TITLE_PORTRAIT_ROWS * 16 >= PIC_HEIGHT * TILE_1BPP_SIZE
	ASSERT TITLE_PORTRAIT_X + PIC_WIDTH * TILE_1BPP_SIZE <= SCREEN_WIDTH_PX

DrawTitlePlayerCharacter::
; On CGB at single speed, draw at double speed and switch back: the save check
; and the pic decode are all CPU, so the blank screen before the title halves.
	ldh a, [hGBC]
	and a
	jr z, .draw
	ldh a, [rKEY1]
	bit 7, a ; already double (the 60 FPS option)
	jr nz, .draw
	farcall ToggleCPUSpeed
	call .draw
	farcall ToggleCPUSpeed
	ret

.draw
	farcall GetSavedTitleAppearance ; e
	ld a, e
	ASSERT PLAYER_APPEARANCE_RED == 0
	and a
	jr nz, .portrait
	ldh a, [rLCDC]
	res B_LCDC_OBJ_SIZE, a
	ldh [rLCDC], a
	call DrawPlayerCharacter
; put a pokeball in the player's hand
	ld a, $74
	ld [wShadowOAMSprite10YCoord], a
	ret

.portrait
	call GetPlayerFrontPicForIndex ; de
	xor a
	ld [wSpriteFlipped], a
	ld a, BANK(RedPicFront)
	call UncompressSpriteFromDE ; leaves SRAM open on bank 0

; The planes are column-major, one byte per pixel line: column x, line y is
; byte x * 56 + y. Interleave them straight into tiles, so each column is
; seven 2bpp tiles, then a blank one to fill the last 8x16 object.
; One tile per pass, counters on the stack (every register is a pointer).
	ld hl, vSprites
	ld de, sSpriteBuffer1
	ld bc, sSpriteBuffer2
	ld a, PIC_WIDTH
.column
	push af
	ld a, PIC_HEIGHT
.tile
	push af
	REPT TILE_1BPP_SIZE
	ld a, [de] ; low plane
	inc de
	ld [hli], a
	ld a, [bc] ; high plane
	inc bc
	ld [hli], a
	ENDR
	pop af
	dec a
	jr nz, .tile
	REPT TILE_SIZE ; a = 0
	ld [hli], a
	ENDR
	pop af
	dec a
	jr nz, .column
	ASSERT RAMG_SRAM_DISABLE == 0
	ld [rRAMG], a

; Column x, row y uses tiles 8x + 2y and 8x + 2y + 1.
	call ClearSprites
	ld hl, wShadowOAM
	ld e, TITLE_PORTRAIT_X + OAM_X_OFS
	ld b, 0 ; tile
.oamColumn
	ld d, TITLE_PORTRAIT_Y + OAM_Y_OFS
	ld c, TITLE_PORTRAIT_ROWS
.oamRow
	ld a, d
	ld [hli], a ; Y
	add 16
	ld d, a
	ld a, e
	ld [hli], a ; X
	ld a, b
	ld [hli], a ; tile
	add 2
	ld b, a
	ld a, TITLE_PORTRAIT_PALETTE
	ld [hli], a ; attributes
	dec c
	jr nz, .oamRow
	ld a, e
	add 8
	ld e, a
	ld a, b
	cp PIC_WIDTH * TITLE_PORTRAIT_ROWS * 2
	jr nz, .oamColumn

	ldh a, [rLCDC]
	set B_LCDC_OBJ_SIZE, a
	ldh [rLCDC], a
	ret

; Red's title art, also drawn by the diploma (by farcall).
DrawPlayerCharacter::
	ld hl, PlayerCharacterTitleGraphics
	ld de, vSprites
	ld bc, PlayerCharacterTitleGraphicsEnd - PlayerCharacterTitleGraphics
	ld a, BANK(PlayerCharacterTitleGraphics)
	call FarCopyData2
	call ClearSprites
	xor a
	ld [wPlayerCharacterOAMTile], a
	ld hl, wShadowOAM
	lb de, $60, $5a
	ld b, 7
.loop
	push de
	ld c, 5
.innerLoop
	ld a, d
	ld [hli], a ; Y
	ld a, e
	ld [hli], a ; X
	add 8
	ld e, a
	ld a, [wPlayerCharacterOAMTile]
	ld [hli], a ; tile
    ;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;gbcnote - set the palette for the player tiles
;These bits only work on the GBC
	push af
	ld a, [hl]	;Attributes/Flags
	and %11111000
	or  %00000010
	ld [hl], a
	pop af
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
	inc a
	ld [wPlayerCharacterOAMTile], a
	inc hl
	dec c
	jr nz, .innerLoop
	pop de
	ld a, 8
	add d
	ld d, a
	dec b
	jr nz, .loop
	ret
