; custom_functions/trainer_prize.asm
;
; The prize money a trainer battle will pay, worked out as the party is built.
; It was the tail of ReadTrainer ($39) until 2026-12-15.

SECTION "Trainer Prize", ROMX

; ComputeTrainerPrize  -- farcall entry point, from ReadTrainer.FinishUp.
; In: wTrainerBaseMoney, wTrainerClass, wCurEnemyLevel = the last mon's level.
; Out: wAmountMoneyWon = base x level, plus the Amulet Coin and LEVELS percents.
; Clobbers everything.
ComputeTrainerPrize::
; clear wAmountMoneyWon addresses
	xor a
	ld de, wAmountMoneyWon
	ld [de], a
	inc de
	ld [de], a
	inc de
	ld [de], a
	call TrainerPrizeLevel
	and a
	ret z                          ; no level, no prize

; Save the level across the item lookup. Multiply and Divide preserve c.
	ld c, a
	push bc
	ld a, AMULET_COIN
	ld [wCurItem], a
	farcall GetKeyItemPowerInE     ; e = 0 (not active) or 1-3 (displayed tier)
	ld a, e                        ; not a: Bankswitch returns the caller's bank in a
	pop bc
	ld d, 0                        ; d = Amulet Coin percent
	and a
	jr z, .gotAmuletPct
	ld hl, .AmuletCoinPctTable - 1 ; e is the displayed tier (1-3)
	add hl, de                     ; d is 0 here
	ld d, [hl]                     ; 10/15/20
.gotAmuletPct
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp NUM_AI_DIFFICULTY_ROWS
	jr c, .difficultyInRange
	xor a                          ; corrupt option byte: NORMAL, as AIResolveTier does
.difficultyInRange
	ld e, a
	ld a, d
	ld d, 0
	ld hl, .PrizeBonusPctTable
	add hl, de
	add [hl]                       ; a = Amulet Coin % + difficulty %
	ld b, 0                        ; bc = unmodified level
	jr z, .addBase
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ldh [hMultiplicand + 1], a
	ld a, c
	ldh [hMultiplicand + 2], a
	call Multiply
	assert hProduct == hDividend   ; divide the full product in place
	ld a, 100
	ldh [hDivisor], a
	ld b, 4
	call Divide

; bc = level + floor(level * combined percent / 100). At level 255
; with Very Easy and a tier 3 Amulet Coin this takes 502 additions.
	ldh a, [hQuotient + 3]
	add c
	ld c, a
	ldh a, [hQuotient + 2]
	adc 0
	ld b, a
.addBase
	push bc
	ld de, wAmountMoneyWon + 2
	ld hl, wTrainerBaseMoney + 2
	ld c, 3
	predef AddBCDPredef
	pop bc
	dec bc
	ld a, b
	or c
	jr nz, .addBase
	ret

.AmuletCoinPctTable:
	db 10, 15, 20

; Per stored DIFFICULTY_* value (balance_constants.asm).
.PrizeBonusPctTable:
	db DIFF_PRIZE_BONUS_PCT_NORMAL
	db DIFF_PRIZE_BONUS_PCT_EASY
	db DIFF_PRIZE_BONUS_PCT_VERY_EASY
	db DIFF_PRIZE_BONUS_PCT_HARD
	db DIFF_PRIZE_BONUS_PCT_VERY_HARD
	assert @ - .PrizeBonusPctTable == NUM_AI_DIFFICULTY_ROWS, \
		"PrizeBonusPctTable must have one entry per difficulty"

; Out: a = the level this trainer pays for: the last mon's, the vanilla rule.
; Red's mini-boss is the exception. His Pikachu stands above the round's curve,
; and all five mini-bosses pay the same, so he pays for the level an ordinary
; mini-boss ace has here, through the same modifiers. wCurEnemyLevel is kept.
; Clobbers bc/hl.
TrainerPrizeLevel:
	ld a, [wTrainerClass]
	cp RED_MINIBOSS
	ld a, [wCurEnemyLevel]
	ret nz
	push af
	call GetRunRoundStep          ; b = round index 0-8
	ld c, b
	ld b, 0
	ld hl, .aceLevels
	add hl, bc
	ld a, [hl]
	ld [wCurEnemyLevel], a
	farcall RogueApplyTrainerLevelModifiers
	ld a, [wCurEnemyLevel]
	ld b, a
	pop af
	ld [wCurEnemyLevel], a
	ld a, b
	ret

; The round's last mini-boss slot, before any modifier.
.aceLevels
	FOR r, 1, NUM_MINIBOSS_TIERS + 1
	db MINIBOSS_R{d:r}_BASE + (MINIBOSS_R{d:r}_MONS - 1) * MINIBOSS_R{d:r}_STEP
	ENDR
