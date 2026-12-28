UpdateSprites::
	ldh a, [hUpdateSpritesEnabled]
	dec a
	ret nz
	homecall _UpdateSprites
	ret

; predef LearnMove for a caller with the map on screen: the forget-move box then
; hides the sprites it covers (see BIT_LEARN_MOVE_HIDES_SPRITES in LearnMove).
; OUT: b = 1 if the move was learned. Clobbers everything else.
LearnMoveOverMap::
	ld hl, wStatusFlags7
	set BIT_LEARN_MOVE_HIDES_SPRITES, [hl]
	predef LearnMove
	ld hl, wStatusFlags7
	res BIT_LEARN_MOVE_HIDES_SPRITES, [hl]
	ret

; PrepareOAMData calls this only for a facing row that mirrors (c has
; OAM_XFLIP), with hl = that row's attribute byte in
; SpriteFacingAndAnimationTable. A no-flip sheet draws its walk down and walk up
; frames symmetric, so rows 3 and 7 (walk step 3, which mirrors the step 1 pose)
; are drawn as is: the down cycle is 1 4 1 4 instead of 1 4 1 mirrored-4.
; Facing right still mirrors the left frames.
; Clobbers a and hl; keeps b, c (apart from the flip bit), d and e.
PrepareOAMNoFlip::
	ld a, l
	sub LOW(SpriteFacingAndAnimationTable + 3 * 2 + 1) ; row 3 -> 0, row 7 -> 8
	and ~8 ; rows 12-15, the other mirrored rows, stay nonzero
	ret nz
	ldh a, [hSpriteOffset2]
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	ld a, [hl] ; [x#SPRITESTATEDATA1_PICTUREID]
	cp SPRITE_DRATINI
	jr z, .noFlip
	cp SPRITE_DRAGONAIR
	jr z, .noFlip
	cp SPRITE_MAGIKARP
	jr z, .noFlip
	cp SPRITE_MUK ; 2026-12-14
	jr z, .noFlip
	cp SPRITE_HYPNO ; 2026-12-16
	jr z, .noFlip
	cp SPRITE_GENERIC_GHOST ; 2026-12-16
	jr z, .noFlip
	cp SPRITE_MEW ; 2026-12-17
	jr z, .noFlip
	cp SPRITE_SHUCKLE ; 2026-12-17
	jr z, .noFlip
	cp SPRITE_DUGTRIO ; 2026-12-20
	jr z, .noFlip
	; The crabs face sideways when walking up or down.
	cp SPRITE_KRABBY
	jr z, .noFlip
	cp SPRITE_KINGLER
	ret nz
.noFlip
	res B_OAM_XFLIP, c
	ret
