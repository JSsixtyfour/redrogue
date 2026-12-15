; ============================================================
; The last step of InitOutsideMapSprites (bank $05): change the fixed sprite set
; in wSpriteSet for what this visit adds to the map, then give the tile loader
; the result. Outdoor maps can only draw sheets that are in the set, and the
; lookup there has no end check, so a picture that is missing runs off the set.
;   1. The follower takes entry 0 (image base 2).
;   2. The boss slot's picture takes an entry that nothing on the map uses. Red
;      and Green are in no outdoor set, and Giovanni could join them.
; Moved out of $05 (2 bytes free) on 2026-12-15. Farcall-only. WRAM only.
; ============================================================
SECTION "Outside Sprite Set", ROMX

DEF NUM_WALKING_SET_ENTRIES EQU 9 ; the last two of a set are 4-tile sprites

AdjustOutsideSpriteSet::
	ld a, [wSprite15StateData1 + SPRITESTATEDATA1_PICTUREID]
	and a
	call nz, InsertFollowerIntoSpriteSet
	call InsertBossIntoSpriteSet
	; fallthrough

; The tile loader consumes the synthetic picture IDs in slots 1..11. Rebuild them
; from the adjusted set so every sheet's lookup agrees with the base it loads at.
RebuildLoaderPictures:
	ld hl, wSprite01StateData2PictureID
	ld de, wSpriteSet
	ld b, SPRITE_SET_LENGTH
.copyAdjustedSet
	ld a, [de]
	inc de
	ld [hl], a
	ld a, SPRITESTATEDATA2_LENGTH
	add l
	ld l, a
	dec b
	jr nz, .copyAdjustedSet
	ret

; If the boss slot's picture is not in the set, put it in a walking entry that no
; object uses. A boss in his own picture is always found, so this needs no check
; that a mini-boss is active. The choice depends only on the map's objects and the
; follower, so a text-close reload picks the same entry as the map load did.
InsertBossIntoSpriteSet:
	call MiniBossSlotForCurMap
	and a
	ret z
	ASSERT SPRITESTATEDATA1_LENGTH == 16
	swap a
	add LOW(wSpriteStateData1 + SPRITESTATEDATA1_PICTUREID)
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	ld a, [hl]
	and a
	ret z
	ld e, a                         ; e = the boss's picture
	ld hl, wSpriteSet
	ld c, SPRITE_SET_LENGTH
.find
	ld a, [hli]
	cp e
	ret z
	dec c
	jr nz, .find
	call FindUnusedWalkingEntry     ; hl -> entry
	ret nc                          ; every ordinary map has a spare one
	ld [hl], e
	; The set no longer matches its ID: never let another map reuse it as is.
	xor a
	ld [wSpriteSetID], a
	ret

; -> carry, hl -> the first of the walking entries whose picture no object of this
; map has (the follower counts as one), c = its index. No carry if there is none.
; Keeps e; clobbers a/b/d.
FindUnusedWalkingEntry:
	ld c, 0
.entry
	ld hl, wSpriteSet
	ld a, c
	add l
	ld l, a
	ld d, [hl]
	ld a, [wSprite15StateData1 + SPRITESTATEDATA1_PICTUREID]
	cp d
	jr z, .used
	ld a, [wNumSprites]
	ld b, a
	ld hl, wSprite01StateData1 + SPRITESTATEDATA1_PICTUREID
.object
	ld a, b
	and a
	jr z, .unused
	ld a, [hl]
	cp d
	jr z, .used
	ld a, SPRITESTATEDATA1_LENGTH
	add l
	ld l, a
	dec b
	jr .object
.used
	inc c
	ld a, c
	cp NUM_WALKING_SET_ENTRIES
	jr c, .entry
	and a
	ret
.unused
	ld hl, wSpriteSet
	ld a, c
	add l
	ld l, a
	scf
	ret

	ASSERT HIGH(wSpriteSet) == HIGH(wSpriteSet + SPRITE_SET_LENGTH - 1)

InsertFollowerIntoSpriteSet:
	; Yellow gives fixed-set entry 0/base 2 to the follower and retains eight
	; authored walking sheets. If the resolved follower sheet is already one of
	; those nine, remove that duplicate first. Otherwise find one the current map
	; does not author, including either live half of split maps. Keeping the
	; adjusted walking entries unique is required because the graphics loader
	; deduplicates sheets before map objects derive their bases from wSpriteSet.
	ld d, a
	ld hl, wSpriteSet
	ld c, 0
.findExistingFollowerEntry
	ld a, [hli]
	cp d
	jr z, .haveDropIndex
	inc c
	ld a, c
	cp NUM_WALKING_SET_ENTRIES
	jr c, .findExistingFollowerEntry
	call FindUnusedWalkingEntry
	jr c, .haveDropIndex
	; Static coverage requires every ordinary outside map to have a spare sheet.
	; Suppress safely if future object data violates that contract.
	xor a
	ld [wSprite15StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ld [wSprite15StateData2 + SPRITESTATEDATA2_PICTUREID], a
	ret
.haveDropIndex
	; Move the entries below the dropped one up by one, then take entry 0.
	ld a, c
	and a
	jr z, .store
	ld hl, wSpriteSet - 1
	add l
	ld l, a                         ; hl -> entry c - 1
	ld d, h
	ld e, l
	inc de                          ; de -> entry c
.shift
	ld a, [hld]
	ld [de], a
	dec de
	dec c
	jr nz, .shift
.store
	ld a, [wSprite15StateData1 + SPRITESTATEDATA1_PICTUREID]
	ld [wSpriteSet], a
	ret
	ASSERT HIGH(wSpriteSet - 1) == HIGH(wSpriteSet + SPRITE_SET_LENGTH - 1)
