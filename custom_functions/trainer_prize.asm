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
	ld b, a

; AMULET COIN: inflate the BCD-add loop count below by the key item's tier
; percentage. Money is base x level (b iterations of the same BCD add), so
; extra iterations are extra money with no BCD arithmetic of our own - see
; KEY_ITEM_EFFECTS_PLAN_PC.md.
;
; Register care needed here: Multiply's wrapper (home/math.asm) does NOT
; preserve de (only Divide's does), and de is live below as the accumulator
; write cursor .LastLoop's AddBCDPredef uses - so de is pushed across the
; whole block. c is loaded with a redundant copy of the level: Divide needs
; b set to 2 (its byte-count input), and its wrapper preserves bc as a PAIR
; at call time, so b comes back as 2, not the level, without a copy saved
; somewhere else first. farcall also clobbers b, hence the copy is taken
; before it, not after.
;
; The LEVELS setting's prize bonus (DIFF_PRIZE_BONUS_PCT_*, player feedback #6)
; rides the same loop: its percent is ADDED to the Amulet Coin's, so both are
; percents of base x level. Worst case 100 * (111 + 20) = 13,100 fits the 16-bit
; product, and level + 131% of 100 = 231 still fits b.
	push de
	ld c, b                        ; c = level, safe across the b=2 clobber below
	push bc
	ld a, AMULET_COIN
	ld [wCurItem], a
	farcall GetKeyItemPowerInE     ; e = 0 (not active) or 1-3 (displayed tier)
	ld a, e                        ; not a: Bankswitch returns the caller's bank in a
	pop bc
	ld d, 0                        ; d = Amulet Coin percent
	and a
	jr z, .gotAmuletPct
	dec a
	ld hl, .AmuletCoinPctTable
	ld e, a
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
	jr z, .noAmuletCoin
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ldh [hMultiplicand + 1], a
	ld a, b
	ldh [hMultiplicand + 2], a
	call Multiply                  ; level * pct always fits in 16 bits
	                                ; (max 100*131=13100), so hProduct+2/+3 hold it
	ldh a, [hProduct + 2]
	ldh [hDividend], a
	ldh a, [hProduct + 3]
	ldh [hDividend + 1], a
	ld a, 100
	ldh [hDivisor], a
	ld b, 2
	call Divide
	ldh a, [hQuotient + 3]         ; a = extra loop iterations
	add c                          ; c = original level, saved above
	ld b, a                        ; b = level + extra, still fits a byte (max 231)
.noAmuletCoin
	pop de

.LastLoop
; update wAmountMoneyWon addresses (money to win) based on enemy's level
	ld hl, wTrainerBaseMoney + 2
	ld c, 3 ; wAmountMoneyWon is a 3-byte number
	push bc
	predef AddBCDPredef
	pop bc
	inc de
	inc de
    inc de ; increment de one more time to prevent the previous memory address (wEscapedFromBattle) from being affected
	dec b
	jr nz, .LastLoop ; repeat wCurEnemyLevel (+ AMULET COIN bonus) times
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
; Keeps de, the caller's money cursor (a farcall and the modifiers both do).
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
