; Door Dice on a gym lobby: forget the old pair and roll new gyms, never the leader
; door 1 was showing (2026-12-27; a reroll could bring the same one straight back).
; With two gyms left the shown one can only move to the hidden door 2; with one left
; nothing can change. A single-door lobby (a back-to-back pair's, or the last gym)
; stays single, so a reroll never adds a door (2026-10-10).
;
; Farcalled from RogueItemUseDoorDice: the "rogue" bank is full in the Debug build.
; Latches wGymChoice, which SelectAndPatchLobbyExit then keeps. Clobbers everything.
SECTION "Door Dice Gyms", ROMX

DoorDiceRollGyms::
	ld a, [wGymChoice]
	bit BIT_GYM_CHOICE_LATCHED, a
	ret z ; a route visit: nothing latched
	call .split
	cp d ; z = a single door
	push af
	ld b, d ; b = the gym door 1 was showing
.reroll
	push bc
	xor a
	ld [wGymChoice], a
	farcall RogueLatchGymChoice
	ld hl, wObtainedBadges
	ld b, 1
	call CountSetBits
	pop bc
	ld a, [wGymChoice]
	call .split
	cp d
	jr z, .rolled ; the same gym twice: only one is left
	ld a, d
	cp b
	jr z, .reroll
	ld a, [wNumSetBits]
	cp NUM_BADGES - 2
	jr nc, .rolled ; two left (or all eight won, Debug only): door 2 may hold it
	ld a, e
	cp b
	jr z, .reroll
.rolled
	pop af
	ret nz
	ld a, d ; one door: both slots hold door 1's gym
	add a
	add a
	add a
	ASSERT GYM_CHOICE_DOOR2_SHIFT == 3
	or d
	or 1 << BIT_GYM_CHOICE_LATCHED
	ld [wGymChoice], a
	ret

; a = wGymChoice -> d = door 1's slot, a = e = door 2's.
.split
	ld e, a
	and GYM_CHOICE_DOOR1_MASK
	ld d, a
	ld a, e
	and GYM_CHOICE_DOOR2_MASK
	rrca
	rrca
	rrca
	ld e, a
	ret
