InitBattleVariables:
	predef SingleCPUSpeed ; battle transitions have known double-speed visual faults
; ELEMENT BOY: resolve the two hot-path damage caches once per battle (see
; custom_functions/element_boy.asm). Placed here rather than in core.asm's
; InitBattleCommon because this routine is already callfar'd once per battle
; start from there, and "Battle Core" is the tightest bank in the ROM.
	farcall RogueElementBoyRefreshCache
; TURN REWIND: mark "no snapshot yet" for this battle (see
; custom_functions/turn_rewind.asm). Here for the same reason as the ELEMENT BOY
; refresh above - this routine is already callfar'd once per battle start
; from core.asm's InitBattleCommon, and "Battle Core" is the tightest bank.
	farcall TurnRewindInit
	ldh a, [hTileAnimations]
	ld [wSavedTileAnimations], a
	xor a
	ld [wSleepClauseState], a ; Sleep Clause: only this battle's sleeps count
	ld [wAITurnPlan], a ; a battle that ended mid-menu leaves no plan behind
    ld [wWasTrainerBattle], a
	ld [wActionResultOrTookBattleTurn], a
	ld [wBattleResult], a
	ld hl, wPartyAndBillsPCSavedMenuItem
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], a
	ld [wListScrollOffset], a
	ld [wCriticalHitOrOHKO], a
	ld [wBattleMonSpecies], a
	ld [wPartyGainExpFlags], a
	ld [wPlayerMonNumber], a
	ld [wEscapedFromBattle], a
	ld [wMapPalOffset], a
	ld hl, wPlayerHPBarColor
	ld [hli], a ; wPlayerHPBarColor
	ld [hl], a ; wEnemyHPBarColor
	ld hl, wCanEvolveFlags
	; FOLLOWUPS #49: deliberately preserve the established 210-byte clear.
	; These labels are in different UNION branches: -46 wraps to $D2.
	; Current span is $CCD0-$CDA1, including scratch after the battle branch.
	; Confirmed by canaries 2026-10-14; accepted behavior, not an open fix.
	; Do not shorten it or move the end label without auditing all consumers.
	ld b, wMiscBattleDataEnd - wMiscBattleData
.loop
	ld [hli], a
	dec b
	jr nz, .loop
	inc a ; POUND
	ld [wTestBattlePlayerSelectedMove], a
	ldh a, [hCurMap]
	cp SAFARI_ZONE_EAST
	jr c, .notSafariBattle
	cp PROCEDURAL_FOREST_REST_HOUSE ; first map past the Safari range (same id the Safari rest house had)
	jr nc, .notSafariBattle
	ld a, BATTLE_TYPE_SAFARI
	ld [wBattleType], a
.notSafariBattle
; A trainer's song can depend on its party (Mewtwo), which ReadTrainer hasn't
; built yet: ReadTrainerFast plays it instead (its comment has the measured
; timing cost). The debug test battle skips
; ReadTrainer (its party is injected first), so it still plays here.
	ld a, [wIsTrainerBattle]
	and a
	jr z, .playMusic
	ld a, [wStatusFlags7]
	bit BIT_TEST_BATTLE, a
	ret z
.playMusic
	call WildBossArmAI
	jpfar PlayBattleMusic

; ===========================================================================
; WildBossArmAI (2026-12-13). A wild-area stage boss chooses its moves with the
; trainer AI at BossAITierByRound's tier instead of drawing them at random.
;
; Runs once per battle, here: wMiscBattleData (and wAITier in it) was zeroed just
; above, and IsStageBossBattle's tests still hold (the Cemetery boss flag is
; cleared later, by LoadEnemyMonData; BIT_TALKED_TO_TRAINER lasts the battle).
; It stores the tier as wAITier (tier + 1), which AIGetTier then returns as
; already resolved, and which ChooseEnemyMove's wild branch reads as "this wild
; mon has AI". An ordinary wild battle leaves wAITier at 0: random moves, as
; before. Stats are untouched: the boss keeps its wild DVs and no stat exp.
; Clobbers af, bc, de, hl.
; ===========================================================================
WildBossArmAI:
	ld a, [wIsTrainerBattle]
	and a
	ret nz ; a trainer resolves its own tier (AIResolveTier)
	farcall IsStageBossBattle ; carry = a procedural stage's boss (flags survive)
	ret nc
	call WildBossAITier
	cp NO_BOSS_AI
	ret z
	inc a
	ld [wAITier], a ; cached as tier + 1, AIResolveTier's encoding
	ret

; OUT: a = this battle's wild-boss AI tier (0..AI_MAX_TIER), or NO_BOSS_AI.
; The round is AIResolveTier's: min((progress - 1) / ROUND_BATTLES, AI_MAX_ROUND),
; progress 0 staying round 0. Clobbers af, b, de, hl.
WildBossAITier::
	call GetRunProgress
	and a
	jr z, .countReady
	dec a
.countReady
	ld b, 0
.divideByRound
	cp ROUND_BATTLES
	jr c, .gotRound
	sub ROUND_BATTLES
	inc b
	jr .divideByRound
.gotRound
	ld a, b
	cp AI_MAX_ROUND + 1
	jr c, .roundInRange
	ld a, AI_MAX_ROUND
.roundInRange
	ld e, a
	ld d, 0
	ld hl, BossAITierByRound
	add hl, de
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp NUM_AI_DIFFICULTY_ROWS
	jr c, .difficultyInRange
	xor a ; a corrupt option byte reads as NORMAL, as in AIResolveTier
.difficultyInRange
	ld de, AI_MAX_ROUND + 1
.rowLoop
	and a
	jr z, .gotRow
	add hl, de
	dec a
	jr .rowLoop
.gotRow
	ld a, [hl]
	ret

; Wild-area boss AI tier by round index (the player's round - 1), one row per
; LEVELS difficulty in DIFFICULTY_* VALUE order (NORMAL=0, EASY, VERY_EASY, HARD,
; VERY_HARD), as AITierByRound. NO_BOSS_AI = the wild random draw. Wild areas
; stand in for rounds 2, 3, 5, 6 and 8 (indexes 1, 2, 4, 5, 7); the other
; columns carry the ramp through for Endless and are otherwise unread.
; Owner's ramp (2026-12-13): none on VERY EASY; up to T0 on EASY, T1 on NORMAL,
; T2 on HARD and T3 on VERY HARD, rising over the run like the trainers'.
; Measured worth over random moves (AI_TIER_VALUE_2026-12-13.md, bot player):
; T0 +2.6-4.0 levels from round 3, T1 +4.7-5.2, T2 +7.0-13.4.
DEF B_NONE EQU NO_BOSS_AI
BossAITierByRound:
;	round: 0       1       2       3       4       5       6       7       8
	db B_NONE, B_NONE, B_NONE, B_NONE, 0,      0,      0,      1,      1      ; NORMAL
	db B_NONE, B_NONE, B_NONE, B_NONE, 0,      0,      0,      0,      0      ; EASY
	db B_NONE, B_NONE, B_NONE, B_NONE, B_NONE, B_NONE, B_NONE, B_NONE, B_NONE ; VERY EASY
	db B_NONE, B_NONE, 0,      0,      1,      1,      1,      2,      2      ; HARD
	db B_NONE, B_NONE, 0,      0,      1,      2,      2,      3,      3      ; VERY HARD
	assert @ - BossAITierByRound == (AI_MAX_ROUND + 1) * NUM_AI_DIFFICULTY_ROWS, \
		"BossAITierByRound must have one row per difficulty and one entry per round"
