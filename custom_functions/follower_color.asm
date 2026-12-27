; custom_functions/follower_color.asm
;
; The follower wears its own battle color on CGB (FOLLOWER_COLORS_PLAN.md,
; 2026-12-16): OBJ palette 4, filled from the lead's battle palette. Form, type
; variant, ghost variant (purple) and shiny all count, because the id comes from
; the routine battle and the status screen use. One exception: base Snorlax
; walks in PAL_SNORLAX_FOLLOWER teal, not its pink battle color.
; MonSheetShading (below) picks which of the palette's colors a sheet's shades use.
;
; Nothing here runs per frame. The per-frame part is wBallRarityPal slot 15 = 4,
; which PrepareOAMData already ORs into the sprite. Palette 4 itself is built
; with the other OBJ palettes: InitCGBPalettes, _UpdateGBCPal_OBP and
; BufferAllPokeyellowColorsGBC ($1C, Enhanced Colors off), and
; BufferAllEnhancedColorsGBC.ReadMasterPals ($2C, on). They read it through rOBP0
; like the player's palette, so the shading matches.
;
; farcall-only, any bank.

SECTION "Follower Color Lookup", ROMX

; DE = resolved party struct or zero for no lead, [wMonColorScratch] = its
; SPRITE_* sheet or zero. Update wFollowerColor and the sprite slot's palette.
; Returns e = the sheet, carry = it is not zero.
; Clobbers af, bc, d, hl.
SetFollowerColor::
	ld a, [wMonColorScratch] ; GetMonColor overwrites it
	push af
	call .set
	pop af
	ld e, a
	add $ff ; carry unless zero
	ret

.set
	ldh a, [hGBC]
	and a
	ret z ; DMG and SGB: wFollowerColor stays 0
	ld a, [wFollowerColor]
	push af
	ld a, d
	or e
	jr nz, .resolve
	ld [wFollowerColor], a
	jr .resolved
.resolve
	ld a, [wMonColorScratch]
	push af
	ld a, [wPokedexNum]
	push af
	ld a, [de]
	push af
	farcall GetMonColor ; e = its PAL_*MON id
	pop af
; Base Snorlax battles in pink, which reads badly on its walking sprite, and the
; stock blue is Snowlax's (an Ice type variant). Only the plain pink result
; changes: shiny (cyan), ghost (purple) and Snowlax (blue) keep their colors.
	cp SNORLAX
	jr nz, .gotColor
	ld a, e
	cp PAL_PINKMON
	jr nz, .gotColor
	ld e, PAL_SNORLAX_FOLLOWER
.gotColor
	pop af
	ld [wPokedexNum], a
	pop af
	call AddSheetShading
	ld a, e
	ld [wFollowerColor], a
.resolved
	ld a, [wFollowerColor]
	and a
	jr z, .gotPal ; a = 0
	ld a, FOLLOWER_OBJ_PAL
.gotPal
	ld [wBallRarityPal + NUM_SPRITESTATEDATA_STRUCTS - 1], a
	pop bc ; b = the previous color
	ld a, [wFollowerColor]
	cp b
	ret z
; A new color: palette RAM still has the old one. Make the OBP caches stale, so
; the next palette update rebuilds it (every overworld frame and every text
; close runs LoadGBPal). Some callers run no palette command at all: healing,
; and NPCs that change the lead.
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ld a, 2
	ldh [rSVBK], a ; the stack is out of reach until bank 1 is back
	ldh a, [rOBP0]
	cpl
	ld [w2LastOBP0], a
	ldh a, [rOBP1]
	cpl
	ld [w2LastOBP1], a
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
; With the screen on, do it now: after a heal the follower is drawn before the
; text box closes.
	ldh a, [rLCDC]
	and LCDC_ENABLE
	ret z
	call UpdateGBCPal_OBP0
	jp UpdateGBCPal_OBP1

; a = SPRITE_* sheet, e = PAL_*MON id. Adds the sheet's shading bits to e.
; Clobbers af, b, hl.
AddSheetShading:
	ld b, a
	ld hl, MonSheetShading
.loop
	ld a, [hli]
	and a
	ret z
	cp b
	ld a, [hli]
	jr nz, .loop
	or e
	ld e, a
	ret

; A sheet's light shade is normally drawn white, which suits a sheet whose body
; is the mid shade. These differ (BIT_OWN_PAL_*, constants/sprite_constants.asm).
MonSheetShading:
	; the body is the light shade: it would walk around white
	db SPRITE_PIKACHU,    1 << BIT_OWN_PAL_LIGHT
	db SPRITE_RAICHU,     1 << BIT_OWN_PAL_LIGHT
	db SPRITE_DIGLETT,    1 << BIT_OWN_PAL_LIGHT
	db SPRITE_DUGTRIO,    1 << BIT_OWN_PAL_LIGHT
	db SPRITE_JIGGLYPUFF, 1 << BIT_OWN_PAL_LIGHT
	db SPRITE_DROWZEE,    1 << BIT_OWN_PAL_LIGHT
	db SPRITE_SHUCKLE,    1 << BIT_OWN_PAL_LIGHT
	db SPRITE_HITMONCHAN, 1 << BIT_OWN_PAL_LIGHT
	db SPRITE_LICKITUNG,  1 << BIT_OWN_PAL_LIGHT ; Lickilicky too
	db SPRITE_DRAGONITE,  1 << BIT_OWN_PAL_LIGHT
	db SPRITE_ZAPDOS,     1 << BIT_OWN_PAL_LIGHT
	db SPRITE_WOBBUFFET,  1 << BIT_OWN_PAL_LIGHT ; scenery only (map_mon_color.asm)
	; a white body is right, but the details read better darker
	db SPRITE_MEOWTH,     1 << BIT_OWN_PAL_BODY
	db SPRITE_ELECTRODE,  1 << BIT_OWN_PAL_BODY
	db SPRITE_MEWTWO,     1 << BIT_OWN_PAL_BODY
	db SPRITE_PIDGEY,     1 << BIT_OWN_PAL_BODY
	db 0
