PrepareOAMData::
; Determine OAM data for currently visible
; sprites and write it to wShadowOAM.

	ldh a, [hUpdateSpritesEnabled]
	dec a
	jr z, .updateEnabled

	cp -1
	ret nz
	ldh [hUpdateSpritesEnabled], a
	jp HideSprites

.updateEnabled
	xor a
	ldh [hOAMBufferOffset], a

.spriteLoop
	ldh [hSpriteOffset2], a

	ld d, HIGH(wSpriteStateData1)
	ldh a, [hSpriteOffset2]
	ld e, a
	ld a, [de] ; [x#SPRITESTATEDATA1_PICTUREID]
	and a
	jp z, .nextSprite

	inc e
	inc e
	ld a, [de] ; [x#SPRITESTATEDATA1_IMAGEINDEX]
	cp $ff ; off-screen (don't draw)
	jr nz, .visible

	call GetSpriteScreenXY
	jp .nextSprite

.visible
	; Every sprite is a 2x2 block of OBJs with tiles first..first+3 in reading
	; order, mirrored left to right or not, and only the bottom row can go
	; behind grass (data/sprites/facings.asm). Write that layout directly.
	ld c, a                  ; c = image index
	swap a
	and $f
	add LOW(.tileBases)
	ld l, a
	adc HIGH(.tileBases)
	sub l
	ld h, a
	ld b, [hl]               ; b = this sprite's first tile in VRAM
	ld a, c
	cp $a0 ; is the sprite unchanging like an item ball or boulder?
	jr c, .usefacing

; unchanging
	and $f
	add $10 ; skip to the second half of the table which doesn't account for facing direction
	jr .next

.usefacing
	and $f

.next
	add a                    ; two bytes per facing row
	add LOW(SpriteFacingAndAnimationTable)
	ld l, a
	adc HIGH(SpriteFacingAndAnimationTable)
	sub l
	ld h, a
	ld a, [hli]
	add b
	ld b, a                  ; b = top-left tile id
	ld c, [hl]               ; c = top row attributes (0 or OAM_XFLIP)
	bit B_OAM_XFLIP, c
	call nz, PrepareOAMNoFlip ; no-flip sheets: rows 3 and 7 drawn as is

; get sprite priority
	ASSERT HIGH(wSpriteStateData2) == HIGH(wSpriteStateData1) + 1
	ld h, d
	inc h
	ld a, e
	add $5
	ld l, a
	ld a, [hl] ; [x#SPRITESTATEDATA2_GRASSPRIORITY]
	and $80
	ldh [hSpritePriority], a ; temp store sprite priority

	call GetSpriteScreenXY   ; changes only a and e

	; h = X of the first OBJ in each row, l = X of the second
	ldh a, [hSpriteScreenX]
	add $8                   ; X=8 is left of screen (X=0 is invisible)
	ld h, a
	add $8
	ld l, a
	bit B_OAM_XFLIP, c
	jr z, .columnsSet
	ld l, h
	ld h, a
.columnsSet

	ldh a, [hOAMBufferOffset]
	ld e, a
	ld d, HIGH(wShadowOAM)

	; top row
	ldh a, [hSpriteScreenY]
	add $10                  ; Y=16 is top of screen (Y=0 is invisible)
	ld [de], a
	inc e
	ld a, h
	ld [de], a
	inc e
	ld a, b
	ld [de], a
	inc e
	inc b
	ld a, c
	ld [de], a
	inc e
	ldh a, [hSpriteScreenY]
	add $10
	ld [de], a
	inc e
	ld a, l
	ld [de], a
	inc e
	ld a, b
	ld [de], a
	inc e
	inc b
	ld a, c
	ld [de], a
	inc e

	; bottom row, behind grass when the sprite's priority bit is set
	ldh a, [hSpritePriority]
	or c
	ld c, a
	ldh a, [hSpriteScreenY]
	add $18
	ld [de], a
	inc e
	ld a, h
	ld [de], a
	inc e
	ld a, b
	ld [de], a
	inc e
	inc b
	ld a, c
	ld [de], a
	inc e
	ldh a, [hSpriteScreenY]
	add $18
	ld [de], a
	inc e
	ld a, l
	ld [de], a
	inc e
	ld a, b
	ld [de], a
	inc e
	ld a, c
	ld [de], a
	inc e

	ld a, e
	ldh [hOAMBufferOffset], a

	; Rarity-colored Poke Balls: OR this slot's cached CGB palette (0-3) into
	; the attribute bytes of the four entries just written. Their palette bits
	; are 0 here: the facing table never sets them.
	; The cache is zero off CGB (where these bits are ignored anyway) and for
	; every slot that is not a classified ball (custom_functions/ball_rarity.asm).
	ldh a, [hSpriteOffset2]
	swap a
	add LOW(wBallRarityPal)
	ld l, a
	ld h, HIGH(wBallRarityPal)
	ld a, [hl]
	and a
	jr z, .nextSprite
	ld c, a
	ld h, d ; HIGH(wShadowOAM)
	ld l, e ; just past the last entry
	ld b, 4
.rarityLoop
	dec l ; attribute byte, entry + 3
	ld a, [hl]
	or c
	ld [hl], a
	dec l
	dec l
	dec l ; entry + 0
	dec b
	jr nz, .rarityLoop

.nextSprite
	ldh a, [hSpriteOffset2]
	add $10
	cp LOW($100)
	jp nz, .spriteLoop

	; Clear unused OAM.
	ldh a, [hOAMBufferOffset]
	ld l, a
	ld h, HIGH(wShadowOAM)
	ld de, OBJ_SIZE
	ld b, SCREEN_HEIGHT_PX + OAM_Y_OFS
	ld a, [wMovementFlags]
	bit BIT_LEDGE_OR_FISHING, a
	ld a, LOW(wShadowOAMEnd)
	jr z, .clear

; Don't clear the last 4 entries because they are used for the shadow in the
; jumping down ledge animation and the rod in the fishing animation.
	ld a, LOW(wShadowOAMSprite36)

.clear
	cp l
	ret z
	ld [hl], b
	add hl, de
	jr .clear

.tileBases
	; Preserve the two legacy small slots; lobby slices use the freed base 10.
	db 0, 12, 24, 36, 48, 60, 72, 84, 96, 108, 120, 124, 108, 112

GetSpriteScreenXY:
	inc e
	inc e
	ld a, [de] ; [x#SPRITESTATEDATA1_YPIXELS]
	ldh [hSpriteScreenY], a
	inc e
	inc e
	ld a, [de] ; [x#SPRITESTATEDATA1_XPIXELS]
	ldh [hSpriteScreenX], a
	ld a, 4
	add e
	ld e, a
	ldh a, [hSpriteScreenY]
	add 4
	and $f0
	ld [de], a ; [x#SPRITESTATEDATA1_YADJUSTED]
	inc e
	ldh a, [hSpriteScreenX]
	and $f0
	ld [de], a  ; [x#SPRITESTATEDATA1_XADJUSTED]
	ret
