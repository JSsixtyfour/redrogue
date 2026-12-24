; B17's first term, a stalemate breaker (AI_T4_REGRET_PLAN, 2026-11-17). Carry SET
; if the active mon has NOTHING it is willing to do that deals damage this turn:
; no move with PP, not disabled, whose estimate in wAIEnemyEstimateCache (filled
; by AI_DAMAGE this decision, T2+) is above zero, except Self-Destruct/Explosion
; that the AI did not choose (the Explosion veto refused the trade). Measured:
; seed 288's Weezing (Amnesia / Self-Destruct / Haze / Explosion) against a 27-HP
; Ekans looped Amnesia and Haze ~30 turns, each costing +0.22 of party HP, while a
; switch won; a plain "every estimate is 0" test misses it, Explosion's is 999.
; Out of bank $10 since 2026-11-24 (debug had 3 B free): WRAM reads and FarCopyData
; only, reached by farcall, so any bank with room would do.
; No register inputs; clobbers af, bc, de, hl.
AIActiveCanDoNothing::
	xor a ; any damage at all counts as doing something
.start ; a = 0, or nonzero to ask for 1/8 of the player's current HP (AIWalledSwitchTarget)
	push af ; .usable reads it back; both exits pop it
; While the player takes residual damage every turn (poisoned, badly poisoned,
; burned, or Leech Seeded), stalling IS progress: the poison or seed is doing the
; damage, so any staller (Toxic then Double Team / Rest / Reflect, or any other
; moveset) stays in while it ticks.
	ld a, [wBattleMonStatus]
	and (1 << PSN) | (1 << BRN)
	jp nz, .canAct
	ld a, [wPlayerBattleStatus2]
	bit SEEDED, a
	jp nz, .canAct
; A status move the AI CHOSE is progress, not a stalemate: sleep, paralysis,
; poison or confusion on the player changes the board even though it deals no
; damage, so a status user keeps using it, IF it can still land (2026-11-24, seed
; 9008: a mon out of Psywave PP spent ~70 turns on Poison Gas into a paralyzed
; target, with a healthy reserve).
; Boosts, Haze and screens are not on the list: against a foe we cannot damage
; they buy nothing, which is exactly seed 288's Amnesia/Haze loop.
	ld a, [wEnemySelectedMove]
	and a
	jr z, .scan
	cp NUM_ATTACKS + 1 ; $ff means the enemy could not select a move
	jr nc, .scan
	ld b, a
	ld e, MOVE_EFFECT
	call .moveByte
	ld hl, .progressEffects
.progressLoop
	cp [hl]
	jr z, .chosenStatus
	inc hl
	ld c, a
	ld a, [hl]
	inc a ; $ff ends the table
	ld a, c
	jr nz, .progressLoop
.scan
	ld c, 0 ; c = slot
.slot
	ld hl, wEnemyMonMoves
	call .index
	ld a, [hl]
	and a
	jr z, .next
	ld b, a ; b = move id
	ld hl, wEnemyMonPP
	call .index
	ld a, [hl]
	and PP_MASK
	jr z, .next
	ld a, [wEnemyDisabledMoveNumber]
	cp b
	jr z, .next
	ld a, b
	cp DREAM_EATER ; needs a sleeper, which neither the estimate nor its power shows
	jr nz, .usable
	ld a, [wBattleMonStatus]
	and SLP_MASK
	jr z, .next
.usable
	ld hl, wAIEnemyEstimateCache
	call .index
	call .index ; two bytes per slot
	ld a, [hli]
	bit AI_ESTIMATE_VALID_BIT, a
	jr z, .unestimated
	and ~(1 << AI_ESTIMATE_VALID_BIT)
	ld d, a
	ld e, [hl] ; de = the one-hit estimate
	or e
	jr z, .next ; estimated at zero (an immunity)
	ld hl, sp + 1
	ld a, [hl] ; the a pushed at .start
	and a
	jr z, .hurts
	call .underAnEighth
	jr c, .next
.hurts
	ld a, b
	cp SELFDESTRUCT
	jr z, .selfKO
	cp EXPLOSION
	jr nz, .canAct
.selfKO
	ld a, [wEnemyMoveListIndex]
	cp c
	jr z, .canAct ; it chose the trade: let it go through
.next
	inc c
	ld a, c
	cp NUM_MOVES
	jr c, .slot
	pop af
	scf
	ret
.canAct
	pop af
	and a
	ret
; No estimate this decision. AI_DAMAGE (T2+) estimates every damaging move it
; can use, so in play this is a status move; but do not depend on that: read the
; move's power from ROM, and count a damaging move with no estimate as usable
; (never call a stalemate on missing data).
.unestimated
	ld e, MOVE_POWER
	call .moveByte
	and a
	jr z, .next ; a status move: not a way to deal damage
	jr .canAct
; a = the chosen status move's effect. Can it still land? A major status needs a
; target without one; Leech Seed's target is not seeded here (checked above).
.chosenStatus
	cp LEECH_SEED_EFFECT
	jr z, .canAct
	cp CONFUSION_EFFECT
	jr z, .confusion
	cp DISABLE_EFFECT
	jr z, .disable
	ld a, [wBattleMonStatus]
	and a
	jr .statusVerdict
.confusion
	ld a, [wPlayerBattleStatus1]
	and 1 << CONFUSED
	jr .statusVerdict
.disable
	ld a, [wPlayerDisabledMove]
	and a
.statusVerdict
	jr z, .canAct
	jp .scan
; a = one byte of move b's ROM row: field offset e (MOVE_EFFECT, MOVE_POWER...).
; Preserves bc; clobbers de, hl.
.moveByte
	push bc
	ld a, b
	dec a
	ld hl, Moves
	ld d, 0
	add hl, de
	ld bc, MOVE_LENGTH
	call AddNTimes ; hl = that byte, in BANK(Moves)
	push af ; two bytes of stack scratch: the copy lands where a pops from
	ld d, h
	ld e, l
	ld hl, sp + 1
	ld b, h
	ld c, l
	ld h, d
	ld l, e
	ld d, b
	ld e, c
	ld bc, 1
	ld a, BANK(Moves)
	call FarCopyData
	pop af
	pop bc
	ret
; Carry SET if one use of move b takes less than 1/8 of the player's current HP.
; INPUT de = its one-hit estimate. A 2 to 5 hit move counts as 3 hits, a two-hit move
; as 2. The estimate is capped at 999, so hits * 8 fits. Preserves bc.
.underAnEighth
	push de
	ld e, MOVE_EFFECT
	call .moveByte
	pop de
	ld h, d
	ld l, e
	cp TWO_TO_FIVE_ATTACKS_EFFECT
	jr z, .threeHits
	cp ATTACK_TWICE_EFFECT
	jr z, .twoHits
	cp TWINEEDLE_EFFECT
	jr z, .twoHits
	jr .oneHit
.threeHits
	add hl, de
.twoHits
	add hl, de
.oneHit
	add hl, hl
	add hl, hl
	add hl, hl
	ld a, [wBattleMonHP]
	ld d, a
	ld a, [wBattleMonHP + 1]
	ld e, a
	ld a, l
	sub e
	ld a, h
	sbc d
	ret
.progressEffects
	db SLEEP_EFFECT, POISON_EFFECT, PARALYZE_EFFECT, CONFUSION_EFFECT
	db LEECH_SEED_EFFECT, DISABLE_EFFECT, $ff
.index ; hl += c
	ld a, l
	add c
	ld l, a
	ret nc
	inc h
	ret

; Walled (AI_BACKLOG B33, 2026-12-24). Carry SET if no usable attack takes even 1/8 of
; the player's current HP and a reserve survives the entry hit and can reply;
; AI_BUF_BESTPARTYSLOT = that reserve. The stalemate test above with a higher limit, so
; it has the same exceptions: residual damage on the player, and a chosen status move
; that can still land. Asked AFTER the super effective and raised stat vetoes, unlike the
; stalemate: here the active mon does deal damage, so a boost is still worth keeping.
; Study 3's Koffing used Acid on a Geodude for 1, 2 and 2 damage and fainted with Horsea
; in reserve. Measured on 116 / 120 boards where it fires (T2 / T3): +0.096 / +0.048 of
; party HP. Also asking for a reserve that takes 1/4 of the player's HP was no stronger.
; No register inputs; clobbers af, bc, de, hl.
AIWalledSwitchTarget::
	ld a, 1
	call AIActiveCanDoNothing.start
	ret nc
	farcall AIRankPushOutTarget ; carry survives the return
	ret
