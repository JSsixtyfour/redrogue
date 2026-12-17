; TryKODefiance (core.asm) revive the active mon: 60% of max HP
; (at least 1), major status cleared, stat stages reset as LoadBattleMonFromParty does for
; a fresh send-out. Out of Battle Core because that bank is full; farcall only, uses HOME Divide and
; standard arithmetic scratch, so any bank with room would do. Clobbers af, bc, hl.
KODefianceRevive::
	ld hl, wBattleMonMaxHP
	ld a, [hli]
	ld b, a
	ld c, [hl]
; Floor(max HP * 3 / 5). Triple the in-game HP in 16 bits.
	ld h, b
	ld l, c
	add hl, hl
	add hl, bc
	xor a
	ldh [hDividend], a
	ldh [hDividend + 1], a
	ld a, h
	ldh [hDividend + 2], a
	ld a, l
	ldh [hDividend + 3], a
	ld a, 5
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hQuotient + 2]
	ld b, a
	ldh a, [hQuotient + 3]
	ld c, a
	ld a, b
	or c
	jr nz, .haveRevivalHP
	ld c, 1
.haveRevivalHP
	ld hl, wBattleMonHP
	ld a, b
	ld [hli], a
	ld [hl], c
; A sleeping mon skipped move selection this round, so its selected move is stale (the
; fainted mon's, or 0 at battle start). If the enemy moved first, the revived mon's own
; action is still to come and, awake now, would use it: CANNOT_MOVE stops that, as in
; HazeEffect_. A mon locked into a move keeps it. A frozen mon chose a real move.
	ld a, [wBattleMonStatus]
	and SLP_MASK
	jr z, .moveSettled
	ld a, [wPlayerBattleStatus1]
	and (1 << STORING_ENERGY) | (1 << THRASHING_ABOUT) | (1 << CHARGING_UP) | (1 << USING_TRAPPING_MOVE)
	jr nz, .moveSettled
	ld a, [wPlayerBattleStatus2]
	and (1 << NEEDS_TO_RECHARGE) | (1 << USING_RAGE)
	jr nz, .moveSettled
	ld a, CANNOT_MOVE
	ld [wPlayerSelectedMove], a
.moveSettled
	xor a
	ld [wBattleMonStatus], a
	ld a, $7 ; default stat modifier
	ld b, NUM_STAT_MODS
	ld hl, wPlayerMonStatMods
.statModResetLoop
	ld [hli], a
	dec b
	jr nz, .statModResetLoop
.revived
	ret
