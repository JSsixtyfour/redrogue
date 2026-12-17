; custom_functions/follower_color.asm
;
; The follower wears its own battle color on CGB (FOLLOWER_COLORS_PLAN.md,
; 2026-12-16): OBJ palette 4, filled from the lead's battle palette. Form, type
; variant, ghost variant (purple) and shiny all count, because the id comes from
; the routine battle and the status screen use.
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

; DE = resolved party struct or zero for no lead. Update wFollowerColor
; and wFollowerPalRow together whenever the palette id changes.
; Clobbers af, bc, de, hl.
SetFollowerColor::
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
	ld a, [wPokedexNum]
	push af
	farcall GetFollowerPalette ; DE = source row in CGBPalettes
	pop af
	ld [wPokedexNum], a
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
	and a
	jr z, .refresh
	ld h, d
	ld l, e
	ld de, wFollowerPalRow
	ld bc, PAL_SIZE
	ld a, BANK(CGBPalettes)
	call FarCopyData2
.refresh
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
