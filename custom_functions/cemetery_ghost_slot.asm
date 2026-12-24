; Which move the cemetery ghost boss's ghost move replaces when it already knows
; four (PCemApplyGhostBoss, procedural_cemetery_gen.asm, whose bank is full).
; Pinned to $28 beside the other cemetery events; farcall-only.
SECTION "Cemetery Ghost Slot", ROMX, BANK[$28]

; INPUT: de = the mon's struct base (kept). OUTPUT: hl = the slot to overwrite;
; both survive the farcall return. Clobbers af, bc.
; Slot 4, unless that is the mon's only attack: then slot 3. An L27 MR.MIME lost
; DOUBLESLAP to CONFUSE_RAY and was left with nothing that deals damage
; (2026-12-24).
PCemGhostMoveSlot::
	ld hl, MON_MOVES
	add hl, de
	ld b, NUM_MOVES - 1
.loop
	ld a, [hli]
	call .dealsDamage
	jr c, .lastSlot                ; another attack stays: slot 4 can go
	dec b
	jr nz, .loop
	ld a, [hl]                     ; slot 4
	call .dealsDamage
	ret nc                         ; not an attack either
	dec hl
	ret
.lastSlot
	ld hl, MON_MOVES + NUM_MOVES - 1
	add hl, de
	ret

; a = move id, nonzero. Carry = it deals damage by itself: Dream Eater, which
; needs a sleeping target, does not count. Preserves bc, de, hl.
.dealsDamage
	cp DREAM_EATER
	ret z                          ; carry clear
	push bc
	push de
	push hl
	ld e, a
	farcall AIMoveIdDealsDamage    ; carry survives the return
	pop hl
	pop de
	pop bc
	ret
