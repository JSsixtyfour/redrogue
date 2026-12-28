; Counter (2026-12-27, AI_BACKLOG B37). T2/T3, after every scoring layer.
;
; No layer knows what Counter answers: its estimate is a plain 1-power hit, so it sat at
; the neutral score and tied with real attacks. Two narrow corrections:
;   1. Nothing the player is believed to have (shown, or guessed from its types) can be
;      countered this turn, or it cannot attack at all: Counter goes one behind the best
;      other move. Not if every other move is as good as useless: then it stays a gamble.
;   2. The player is locked into Thrash, Razor Wind or Skull Bash and moves first, we can
;      survive it, nothing of ours is a sure KO, and double the hit beats our best other
;      attack: Counter goes one ahead of the best other move.
; INCLUDEd into "Battle Engine 7" (bank $0E). Clobbers af, bc, de, hl.

DEF AI_COUNTER_USELESS EQU AI_SCORE_BASE + AI_HEAVY ; another move scored here is no better

AICounterRule:
	ld a, [wAITier]
	cp AI_TIER_SKILLED + 1
	ret c
	call AIIsThemedGambler ; clobbers only a
	ret z
	ld b, 1
.find
	ld hl, wEnemyMonMoves - 1
	call AIIndexLiveSlot
	ld a, [hl]
	cp COUNTER
	jr z, .found
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .find
	ret
.found
	call AIEnemySlotIsLive ; preserves bc, de, hl
	ret z
	ld c, b ; c = Counter's slot, 1-4
	lb de, $ff, 1 ; d = the best score of the other live moves
.best
	ld b, e
	ld a, b
	cp c
	jr z, .nextBest
	call AIEnemySlotIsLive
	jr z, .nextBest
	ld hl, wBuffer - 1
	call AIIndexLiveSlot
	ld a, [hl]
	cp d
	jr nc, .nextBest
	ld d, a
.nextBest
	inc e
	ld a, e
	cp NUM_MOVES + 1
	jr nz, .best
	ld a, d
	inc a
	ret z ; Counter is the only move left
	push bc
	push de
	call .playerCanBeCountered
	pop de
	pop bc
	jr c, .encourage

; 1. It would fail.
	ld a, d
	cp AI_COUNTER_USELESS
	ret nc
	call .counterScore
	ld a, d
	inc a
	cp [hl]
	ret c ; already worse
	ld [hl], a
	ret

; 2. A known Normal attack is coming before we act.
.encourage
	call AIPlayerLockedMove ; clobbers only af
	ret nc
	cp THRASH
	jr z, .locked
	cp RAZOR_WIND
	jr z, .locked
	cp SKULL_BASH
	ret nz
.locked
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	ret nz
	ld a, [wAIReliableKOFound]
	and a
	ret nz ; also a possible KO that would win the battle (bit 7)
	push bc
	push de
	call AIEnemyIsFaster
	jr c, .popRet
	call AIPlayerWouldKO ; cached; the locked move is the only one it weighs
	ld a, [wAIPlayerKOMaxDamage]
	and ~((1 << AI_KO_MAX_VALID_BIT) | (1 << AI_KO_MAX_PARTIAL_BIT)) & $ff
	ld h, a
	ld a, [wAIPlayerKOMaxDamage + 1]
	ld l, a ; hl = its largest hit
	or h
	jr z, .popRet ; it cannot hurt us, so there is nothing to return
; Its lowest roll is 85% of that; 7/8 is close enough and errs on the safe side.
	ld d, h
	ld e, l
	srl d
	rr e
	srl d
	rr e
	srl d
	rr e
	ld a, l
	sub e
	ld e, a
	ld a, h
	sbc d
	ld d, a
	ld a, [wEnemyMonHP + 1]
	ld c, a
	ld a, [wEnemyMonHP]
	ld b, a
	ld a, e
	sub c
	ld a, d
	sbc b
	jr nc, .popRet ; even a low roll KOs us
	add hl, hl
	ld d, h
	ld e, l ; de = what Counter would return
	ld b, 1
.hit
	call AIEnemySlotIsLive
	jr z, .nextHit
	ld hl, wEnemyMonMoves - 1
	call AIIndexLiveSlot
	ld a, [hl]
	call ReadMove ; preserves bc, de, hl
	ld a, [wEnemyMoveEffect]
	call AICachedLiveHit ; skips Counter itself
	jr z, .nextHit
	ld a, e
	sub l
	ld a, d
	sbc h
	jr c, .popRet ; an ordinary attack takes more
.nextHit
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .hit
	pop de
	pop bc
	call .counterScore
	ld a, d
	dec a
	ret z ; the best is already at AI_SCORE_MIN
	cp [hl]
	ret nc ; already better
	ld [hl], a
	ret
.popRet
	pop de
	pop bc
	ret

; hl = Counter's score. c = its slot. Clobbers a, b.
.counterScore
	ld b, c
	ld hl, wBuffer - 1
	jp AIIndexLiveSlot

; Carry if a move the player may use this turn is one Counter answers (HandleCounterMove):
; it has power, and is Normal, Fighting or typeless. Never another Counter.
.playerCanBeCountered
	ld a, [wBattleMonStatus]
	and SLP_MASK | (1 << FRZ)
	ret nz ; carry clear
	ld a, [wPlayerBattleStatus2]
	bit NEEDS_TO_RECHARGE, a
	ret nz
	ld e, 0
.slot
	push de
	ld a, e
	call AIGetPlayerThreatMoveN ; only the locked move while it is locked
	pop de
	cp COUNTER
	jr z, .nextSlot
	call AIMoveDamagingType ; preserves bc, de; 0 = an empty slot, no damage
	ASSERT NORMAL == 0 && FIGHTING == 1
	cp FIGHTING + 1
	ret c
	cp BIRD
	jr z, .yes
.nextSlot
	inc e
	ld a, e
	cp NUM_MOVES
	jr nz, .slot
	and a
	ret
.yes
	scf
	ret
