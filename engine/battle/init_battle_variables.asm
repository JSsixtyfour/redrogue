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
	ld hl, BossAITierByRound
	; fall through
; WildBossRoundLookup: hl = a table laid out as BossAITierByRound (one row per
; difficulty, one entry per round index); OUT: a = this battle's entry.
; Clobbers af, b, de, hl.
WildBossRoundLookup:
	push hl
	call GetRunProgress
	pop hl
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

; ===========================================================================
; WildBossApplyStatStage (2026-12-22). An armed wild-area boss (nonzero wAITier
; in a wild battle, set by WildBossArmAI above) starts the battle with the stat
; stages BossStatStageByRound gives its round and difficulty, then says so.
; Farcalled from PrintBeginningBattleText right after "Wild X appeared!", so
; LoadEnemyMonData has already reset the stat mods to 7 and copied the
; unmodified stats. A stage is applied exactly as a stat-up move does in Gen 1:
; the mod byte + 1 and the stat recomputed as unmodified x 15/10, capped at 999.
; Measured (BALANCE_ASSESSMENT_2026-12-22.md, paired fights, HARD, bot player):
; best stat +1 makes rounds 5/6/8 +6.5/+3.5/+12.5 pts of bot losses; best + Speed
; +9.5/+5.0/+21.0; Speed alone ~0. Clobbers everything.
; ===========================================================================
DEF BOSS_STAGE_BEST  EQU 1 ; +1 to the higher of unmodified Attack and Special
DEF BOSS_STAGE_SPEED EQU 2 ; +1 Speed
WildBossApplyStatStage::
	call WildBossStatStage
	ret z
	ld hl, .radiatingText
	jp PrintText

.radiatingText
	text_ram wEnemyMonNick
	text " is"
	line "radiating power!"
	prompt

; The stages alone, no text (test_wild_boss_stat_stage calls it directly).
; OUT: Z = nothing applied, NZ = at least one stage applied.
WildBossStatStage::
	ldh a, [hIsInBattle]
	cp 1
	jr nz, .none ; trainers never
	ld a, [wAITier]
	and a
	ret z ; an ordinary wild mon, or an unarmed boss
	ld hl, BossStatStageByRound
	call WildBossRoundLookup
	and a
	ret z
	push af
	and BOSS_STAGE_BEST
	jr z, .speed
	; carry = unmodified Attack < unmodified Special (both big-endian)
	ld a, [wEnemyMonUnmodifiedAttack + 1]
	ld hl, wEnemyMonUnmodifiedSpecial + 1
	sub [hl]
	ld a, [wEnemyMonUnmodifiedAttack]
	dec hl
	sbc [hl]
	ld c, 0 ; Attack
	jr nc, .raiseBest
	ld c, 3 ; Special
.raiseBest
	call .raise
.speed
	pop af
	and BOSS_STAGE_SPEED
	jr z, .applied
	ld c, 2 ; Speed
	call .raise
.applied
	ld a, 1
	and a ; NZ
	ret
.none
	xor a ; Z
	ret

; c = stat index (0 Attack, 1 Defense, 2 Speed, 3 Special). Clobbers af, bc, de, hl.
.raise
	ld b, 0
	ld hl, wEnemyMonStatMods
	add hl, bc
	inc [hl] ; 7 -> 8: the mods were reset when the boss was loaded
	ld hl, wEnemyMonUnmodifiedAttack
	add hl, bc
	add hl, bc
	ld a, [hli]
	ld e, [hl]
	ld d, a
	ld h, d
	ld l, e
	srl d
	rr e
	add hl, de ; unmodified x 3/2 = x 15/10, rounded down; at most 1498
	ld a, l
	sub LOW(MAX_STAT_VALUE + 1)
	ld a, h
	sbc HIGH(MAX_STAT_VALUE + 1)
	jr c, .store
	ld hl, MAX_STAT_VALUE
.store
	ld d, h
	ld e, l
	ld hl, wEnemyMonAttack
	add hl, bc
	add hl, bc
	ld a, d
	ld [hli], a
	ld [hl], e
	ret

; Stage flags by round index, laid out as BossAITierByRound (wild areas at
; indexes 1, 2, 4, 5, 7; the rest carry the ramp for Endless). Rounds 5-6
; bosses (indexes 4-5) played nearly free (bot lost 4-6%), so they take the
; most; round 8's (index 7) already plays hardest with its T2 AI, so it takes
; less. Levels are unchanged, so the boss's gap rule still holds.
DEF S_B  EQU BOSS_STAGE_BEST
DEF S_BS EQU BOSS_STAGE_BEST | BOSS_STAGE_SPEED
BossStatStageByRound:
;	round: 0  1  2  3  4     5     6     7    8
	db     0, 0, 0, 0, S_B,  S_B,  S_B,  S_B, S_B  ; NORMAL
	db     0, 0, 0, 0, 0,    0,    0,    0,   0    ; EASY
	db     0, 0, 0, 0, 0,    0,    0,    0,   0    ; VERY EASY
	db     0, 0, 0, 0, S_BS, S_BS, S_BS, S_B, S_B  ; HARD
	db     0, 0, 0, 0, S_BS, S_BS, S_BS, S_B, S_B  ; VERY HARD
	assert @ - BossStatStageByRound == (AI_MAX_ROUND + 1) * NUM_AI_DIFFICULTY_ROWS, \
		"BossStatStageByRound must have one row per difficulty and one entry per round"
