; Dorm doll and PC helpers that do not need to share a bank with "Room" / "Room PC"
; ($2D is nearly full).

DEF NUM_DORM_DOLLS EQU 8

; Room PC log-off, after RoomPatchSprites has written the new map positions:
; put every doll on its new spot at once, then draw the sprites.
; A sprite's screen position is otherwise only recomputed when its idle delay
; (1-128 ticks, random) runs out, so a doll already in the room stood inside new
; furniture for up to several seconds. A doll in a slot that was empty also
; needs its status set: UpdateSprites would spend its first pass on that.
; Must run with the player standing still.
DormSettleDolls::
	ld a, NUM_DORM_DOLLS * SPRITESTATEDATA1_LENGTH
.loop
	ldh [hCurrentSpriteOffset], a
	ld h, HIGH(wSpriteStateData1)
	ld l, a
	ld a, [hli]                 ; PICTUREID
	and a
	jr z, .next                 ; empty slot
	ld [hl], 1                  ; MOVEMENTSTATUS = ready
	farcall InitializeSpriteScreenPosition
.next
	ldh a, [hCurrentSpriteOffset]
	sub SPRITESTATEDATA1_LENGTH
	jr nz, .loop                ; slot 0 is the player
	jp UpdateSprites

; The LONG DESK is two steps deep and its dolls stand on the back step, so no
; cell the player can reach is next to them. Checking the desk's front step,
; from below or from the side, talks to the doll behind it.
; wHiddenEventFunctionArgument = the doll's object slot (7 or 8).
; With no doll on the back step (the plain DESK, or an empty spot) it reports
; the cell empty, see home/hidden_events.asm: the plain DESK's own doll stands
; at (1,1), where the ordinary sprite check finds it.
DormDeskDollHiddenEvent::
	ld a, [wHiddenEventFunctionArgument]
	ld c, a
	swap a
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	ld a, [hli]                 ; PICTUREID
	and a
	jr z, .noDoll
	inc h
	ld a, l
	add SPRITESTATEDATA2_MAPY - SPRITESTATEDATA1_MOVEMENTSTATUS
	ld l, a
	ld a, [hl]
	cp 0 + 4                    ; map row 0, plus the 4 every MAPY carries
	jr nz, .noDoll
	ld a, c
	ldh [hTextID], a
	call DisplayTextID
	xor a
	jr .done
.noDoll
	ld a, $ff
.done
	ldh [hItemAlreadyFound], a
	ret

; The Dorm PC is a bg_event, which answers from every side. Like
; OpenPokemonCenterPC, respond only to a player facing up: from the side this
; returns with the event found, so nothing opens. From the front it reports the
; cell empty (see home/hidden_events.asm) and the bg_event opens the PC.
DormPCHiddenEvent::
	ld a, [wSpritePlayerStateData1FacingDirection]
	cp SPRITE_FACING_UP
	ret nz
	ld a, $ff
	ldh [hItemAlreadyFound], a
	ret

; For LoadMapSpriteTilePatterns ($05 is full): does the sprite in [hVRAMSlot]
; have walking frames to load? OUT: carry = yes. Dorm dolls never step, so
; theirs are skipped, which also shortens every menu and text close there.
; Image base 2 is the follower, which does walk. Slots 11+ hold 4-tile sprites.
SpriteNeedsWalkFrames::
	ldh a, [hVRAMSlot]
	cp 11
	ret nc
	cp 2
	scf
	ret z
	ldh a, [hCurMap]
	cp SILPH_CO_DORM
	scf
	ret nz
	and a
	ret
