; DV floors for Pokemon the player receives: DV BOOSTER (by tier) and M.GENE.
;
; One copy for every caller. AddPartyMon, M.GENE, the reward offers (INFO
; screen and box gifts) and rentals each used to carry their own nibble-floor
; routine, and none of them raised the HP DV.
;
; The HP DV is not stored. _CalcStat (engine/pokemon/calc_stats.asm, .getHpIV)
; builds it from the low bit of each stored DV: Atk = 8, Def = 4, Spd = 2,
; Spc = 1. Flooring the four stored nibbles leaves those bits wherever the roll
; put them, so HP could be anything from 0 to 15. FloorDVPairHL raises the four
; nibbles first, then chooses the lowest HP at or above the floor that keeps
; all existing low bits. Setting a bit turns an even DV into the odd value above it,
; so no stored DV goes down, none goes past 15, and every one stays at or above
; the floor.
;
; Farcall contract: the pair goes in through de and comes back in hl, the only
; registers Bankswitch carries through in both directions.

; IN:  d = Spd/Spc byte (MON_DVS + 1), e = Atk/Def byte (MON_DVS + 0).
; OUT: h = Spd/Spc, l = Atk/Def, every DV (HP included) at least DV BOOSTER's
;      floor for its tier. Unchanged when DV BOOSTER is not active.
; Clobbers a, bc, de. Preserves wCurPartySpecies: wCurItem is the same byte.
FloorDVsByBooster::
	push de
	ld a, [wCurPartySpecies]
	push af
	ld a, DV_BOOSTER
	ld [wCurItem], a
	farcall GetKeyItemPowerInE ; e = 0 (not active) or 1-4 (tier)
	pop af
	ld [wCurPartySpecies], a
	ld a, e
	pop hl                     ; h = Spd/Spc, l = Atk/Def
	and a
	ret z
	dec a
	ld c, a
	ld b, 0
	push hl
	ld hl, DVBoosterFloorTable
	add hl, bc
	ld e, [hl]                 ; e = floor
	pop hl
	jr FloorDVPairHL

; IN/OUT: as FloorDVsByBooster, with M.GENE's fixed floor (DV BOOSTER's top
; tier) instead of the item's.
FloorDVsMGene::
	ld h, d
	ld l, e
	ld a, [DVBoosterFloorTable + 2]
	ld e, a
	; fall through

; IN:  h = Spd/Spc, l = Atk/Def, e = floor (1-15).
; OUT: h, l with all four stored DVs and the HP DV at least e.
; Clobbers a, bc, d.
FloorDVPairHL:
	ld a, h
	call .floorNibbles
	ld h, a
	ld a, l
	call .floorNibbles
	ld l, a
; HP DV the bytes give now.
	xor a
	bit 4, l ; Atk
	jr z, .noAtk
	or 8
.noAtk
	bit 0, l ; Def
	jr z, .noDef
	or 4
.noDef
	bit 4, h ; Spd
	jr z, .noSpd
	or 2
.noSpd
	bit 0, h ; Spc
	jr z, .noSpc
	or 1
.noSpc
	ld d, a  ; d = bits already set
; Smallest value at or above the floor that keeps every bit already set. 15
; keeps them all and is at least any floor, so the search always ends.
.search
	cp e
	jr nc, .found
.next
	inc a
	ld c, a
	and d
	cp d
	ld a, c
	jr nz, .next
	jr .search
.found
	xor d    ; a = the low bits to set
	bit 3, a
	jr z, .keepAtk
	set 4, l
.keepAtk
	bit 2, a
	jr z, .keepDef
	set 0, l
.keepDef
	bit 1, a
	jr z, .keepSpd
	set 4, h
.keepSpd
	bit 0, a
	ret z
	set 0, h
	ret

; IN: a = two packed DVs, e = floor. OUT: a with both raised to at least e.
; Clobbers d.
.floorNibbles
	push af
	and $0f
	cp e
	jr nc, .lowOk
	ld a, e
.lowOk
	ld d, a
	pop af
	swap a
	and $0f
	cp e
	jr nc, .highOk
	ld a, e
.highOk
	swap a
	or d
	ret

DVBoosterFloorTable:
	db 6, 10, 13
	; GetKeyItemPower can return 4 from a stale 2-bit tier in an old save (live
	; play caps at 3). Without this row that read the next code byte as a floor.
	db 13
	ASSERT @ - DVBoosterFloorTable == 4

; M.GENE rerolls rather than upgrading the old pair. If max HP fell,
; limit current HP without healing or reviving. DE = party struct base.
CapMGeneHP::
	ld hl, MON_MAXHP
	add hl, de
	ld a, [hli]
	ld b, a
	ld c, [hl]
	ld hl, MON_HP + 1
	add hl, de
	ld a, c
	sub [hl]
	dec hl
	ld a, b
	sbc [hl]
	ret nc
	ld [hl], b
	inc hl
	ld [hl], c
	ret
