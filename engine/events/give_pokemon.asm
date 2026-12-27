_GivePokemon::
; returns success in carry
; and whether the mon was added to the party in [wAddedToParty]
	call EnableAutoTextBoxDrawing
	xor a
	ld [wAddedToParty], a
	ld a, [wPartyCount]
	cp PARTY_LENGTH
	jr c, .addToParty
	ld a, [wBoxCount]
	cp MONS_PER_BOX
	jr nc, .boxFull
; add to box
	xor a
	ld [wEnemyBattleStatus3], a
	ld a, [wCurPartySpecies]
	ld [wEnemyMonSpecies2], a
	callfar LoadEnemyMonData
	call SetPokedexOwnedFlag
	callfar SendNewMonToBox
	ld hl, wStringBuffer
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	cp 9
	jr c, .singleDigitBoxNum
	sub 9
	ld [hl], '1'
	inc hl
	add '0'
	jr .next
.singleDigitBoxNum
	add '1'
.next
	ld [hli], a
	ld [hl], '@'
	ld hl, SentToBoxText
	call PrintText
	jr .given
.boxFull
; Nothing was created, so nothing consumed the spawn requests: drop them here,
; or they would attach to the next mon made (e.g. the next wild encounter).
	xor a
	ld [wSpawnForm], a
	ld [wSpawnDVSlot], a
	ld [wSpawnShiny], a
	ld hl, BoxIsFullText
	call PrintText
	and a
	ret
.addToParty
	call SetPokedexOwnedFlag
	call AddPartyMon
	ld a, 1
	ldh [hNoWaitAfterText], a
	ld [wAddedToParty], a
.given
	farcall GiveNewMonStatExp
	scf
	ret

SetPokedexOwnedFlag:
; Exact identity, owned + seen (seen too: a gift sent straight to the box used to
; leave the base species owned-but-unseen). wSpawnForm is unconsumed here.
	ld a, [wCurPartySpecies]
	push af
	ld d, a
	ld a, [wSpawnForm]
	and NUM_FORM_SLOTS
	rrca                    ; 0..3 -> bits 5-6
	rrca
	rrca
	or DEX_REG_BOTH
	ld e, a
	farcall DexRegisterMon
	pop af
	ld [wNamedObjectIndex], a
; Phase 2R: name the mon by its FORM for the "You got X!" line. This routine
; runs BEFORE AddPartyMon / SendNewMonToBox, which is what makes it safe to read
; wSpawnForm here - neither has consumed it yet. Both the party and the box path
; reach this, so one publish covers the message in either case.
	ld a, [wSpawnForm]
	ld [wFormContextForm], a
	ld a, [wNamedObjectIndex]
	ld [wFormContextSpecies], a
	call GetMonName
	ld hl, GotMonText
	jp PrintText

GotMonText:
	text_far _GotMonText
	sound_get_item_1
	text_end

SentToBoxText:
	text_far _SentToBoxText
	text_end

BoxIsFullText:
	text_far _BoxIsFullText
	text_end
