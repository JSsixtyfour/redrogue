; The player's level cap (ENDLESS_MODE_CHECKPOINT_G.md, 2026-10-29): every
; mon the player owns, gains EXP or is given stays at or below it. 235 sits under
; the 3-byte EXP overflow (Slow growth passes 16,777,215 above level 237, Medium
; Slow above 245; CalcExperience).
DEF MAX_LEVEL EQU 235
; Enemies keep growing in Endless up to the level byte's limit. Only the enemy
; level funnel (RogueApplyDifficulty) and the party-spec level clamp read this;
; anything that GIVES the player a mon from an enemy level clamps to MAX_LEVEL.
DEF ENEMY_MAX_LEVEL EQU 255
	ASSERT MAX_LEVEL <= ENEMY_MAX_LEVEL && ENEMY_MAX_LEVEL <= 255
	ASSERT MAX_LEVEL <= 237, "the player cap must stay under the EXP overflow"
; The highest level whose Psywave cap (level * 1.5) fits in a byte. Above it,
; core.asm's PsywaveLargeDamage rolls in 16 bits instead.
DEF PSYWAVE_BYTE_MAX_LEVEL EQU 170
	ASSERT PSYWAVE_BYTE_MAX_LEVEL + PSYWAVE_BYTE_MAX_LEVEL / 2 <= 255

; Frames "<mon> used <move>!" stays up when no animation follows it. That line
; does not wait for a button, so with instant text the next message would replace
; it at once. Same wait as a missed damaging move (PlayerCheckIfFlyOrChargeEffect).
DEF MOVE_ANNOUNCE_DELAY EQU 30

; maximum moves known per mon
DEF NUM_MOVES EQU 4

; significant stat values
DEF BASE_STAT_LEVEL EQU 7
DEF MAX_STAT_LEVEL EQU 13

; VitaminStats indexes (see data/battle/stat_names.asm)
	const_def 1
	const STAT_HEALTH
	const STAT_ATTACK
	const STAT_DEFENSE
	const STAT_SPEED
	const STAT_SPECIAL
DEF NUM_STATS EQU const_value - 1

; StatModTextStrings indexes (see data/battle/stat_mod_names.asm)
	const_def
	const MOD_ATTACK
	const MOD_DEFENSE
	const MOD_SPEED
	const MOD_SPECIAL
	const MOD_ACCURACY
	const MOD_EVASION
	const_skip 2
DEF NUM_STAT_MODS EQU const_value

; Moves struct fields (see data/moves/moves.asm)
rsreset
DEF MOVE_ANIM   rb
DEF MOVE_EFFECT rb
DEF MOVE_POWER  rb
DEF MOVE_TYPE   rb
DEF MOVE_ACC    rb
DEF MOVE_PP     rb
DEF MOVE_LENGTH EQU _RS

; battle type constants (wBattleType values)
	const_def
	const BATTLE_TYPE_NORMAL  ; 0
	const BATTLE_TYPE_OLD_MAN ; 1
	const BATTLE_TYPE_SAFARI  ; 2

; damage limits before type effectiveness
DEF MIN_NEUTRAL_DAMAGE EQU 2
DEF MAX_NEUTRAL_DAMAGE EQU 999

DEF BRIDGE_STATUS_CHECK_POISON EQU 0
DEF BRIDGE_STATUS_CHECK_OTHER  EQU 1
DEF BRIDGE_STATUS_CHECK_PARALYSIS EQU 2 ; OTHER plus the Limber special form

; fixed damage constants
DEF SONICBOOM_DAMAGE   EQU 20
DEF DRAGON_RAGE_DAMAGE EQU 40

; type effectiveness factors, scaled by 10
DEF SUPER_EFFECTIVE    EQU 20
DEF MORE_EFFECTIVE     EQU 15
DEF EFFECTIVE          EQU 10
DEF NOT_VERY_EFFECTIVE EQU 05
DEF NO_EFFECT          EQU 00

; non-volatile statuses
DEF SLP_MASK EQU %111 ; 0-7 turns
	const_def 3
	const PSN ; 3
	const BRN ; 4
	const FRZ ; 5
	const PAR ; 6

; Sleep Clause (custom_functions/sleep_clause.asm): which side's party a
; clause query is about. Equal to hWhoseTurn of that side, so the target of the
; current move is side (hWhoseTurn ^ 1) and the user is side hWhoseTurn.
DEF SLEEP_CLAUSE_PLAYER_SIDE EQU 0
DEF SLEEP_CLAUSE_ENEMY_SIDE  EQU 1
; Bit 7 of wSleepClauseState: the move menu has already warned the player once
; this battle. Holder nibbles are slot + 1 (at most 6), so bits 3 and 7 are free.
DEF SLEEP_CLAUSE_WARNED_BIT  EQU 7

DEF MAX_STAT_VALUE EQU 999

; trainer dvs
DEF ATKDEFDV_TRAINER EQU $98
DEF SPDSPCDV_TRAINER EQU $88

; wDamageMultipliers
DEF BIT_STAB_DAMAGE EQU 7
DEF EFFECTIVENESS_MASK EQU %01111111

; wMoveMissed
DEF MOVE_MISSED_ACCURACY  EQU 1 ; a normal miss: accuracy roll failed
DEF MOVE_MISSED_NO_DAMAGE EQU 2 ; the move connected but damage rounded to 0

; wMoveDidntMiss bits
DEF MOVE_DIDNT_MISS_DAMAGE EQU 1 ; player attack reached direct target damage

; wPlayerBattleStatus1 or wEnemyBattleStatus1 bit flags
	const_def
	const STORING_ENERGY           ; 0 ; Bide
	const THRASHING_ABOUT          ; 1 ; Thrash, Petal Dance
	const ATTACKING_MULTIPLE_TIMES ; 2 ; e.g. Double Kick, Fury Attack
	const FLINCHED                 ; 3
	const CHARGING_UP              ; 4 ; e.g. Solar Beam, Fly
	const USING_TRAPPING_MOVE      ; 5 ; e.g. Wrap
	const INVULNERABLE             ; 6 ; charging up Fly/Dig
	const CONFUSED                 ; 7

; wPlayerBattleStatus2 or wEnemyBattleStatus2 bit flags
	const_def
	const USING_X_ACCURACY    ; 0
	const PROTECTED_BY_MIST   ; 1
	const GETTING_PUMPED      ; 2 ; Focus Energy
	const MOVING_SECOND       ; 3 ; the other side already acted this round (Disable fix, see DisableCounterFixup)
	const HAS_SUBSTITUTE_UP   ; 4
	const NEEDS_TO_RECHARGE   ; 5 ; Hyper Beam
	const USING_RAGE          ; 6
	const SEEDED              ; 7 ; Leech Seed

; wPlayerBattleStatus3 or wEnemyBattleStatus3 bit flags
	const_def
	const BADLY_POISONED      ; 0 ; Toxic
	const HAS_LIGHT_SCREEN_UP ; 1
	const HAS_REFLECT_UP      ; 2
	const TRANSFORMED         ; 3
