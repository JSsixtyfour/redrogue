; KO Defiance's revival, called by TryKODefiance (core.asm): the active mon returns at
; 60% of max HP (at least 1). Whatever hurts it goes: major status, Toxic, Leech Seed,
; confusion, Disable and lowered stat stages. Whatever helps it stays: raised stages,
; Focus Energy, Mist, screens, Substitute. Out of Battle Core because that bank is full;
; farcall only, uses HOME Divide and standard arithmetic scratch, so any bank with
; room would do. Clobbers af, bc, de, hl.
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
	ld [wPlayerToxicCounter], a
	ld [wPlayerDisabledMove], a
	ld [wPlayerDisabledMoveNumber], a
	ld hl, wPlayerBattleStatus1
	res CONFUSED, [hl]
	inc hl ; wPlayerBattleStatus2
	res SEEDED, [hl]
	inc hl ; wPlayerBattleStatus3
	res BADLY_POISONED, [hl] ; left set, it multiplied every later poison, burn and seed hit
	ld b, NUM_STAT_MODS
	ld hl, wPlayerMonStatMods
.statModLoop
	ld a, [hl]
	cp 7 ; neutral
	jr nc, .keepMod
	ld [hl], 7
.keepMod
	inc hl
	dec b
	jr nz, .statModLoop
; Rebuild the stats themselves from the true ones, as a level-up in battle does. This
; drops the burn and paralysis penalties, which live only in wBattleMon's stats.
	xor a ; battle mon
	ld [wCalculateWhoseStats], a
	callfar CalculateModifiedStats
	callfar ApplyEarnedStatBoosts
.revived
	ret
