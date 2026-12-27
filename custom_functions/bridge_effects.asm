; Run-global bridge effect storage interface.
;
; Public routines accept a BRIDGE_EFFECT_* index in e so callers may use
; farcall without losing the argument to Bankswitch. Both routines clobber
; af, bc, de, and hl. BridgeHasGlobalEffect returns carry set when owned.

BridgeGrantGlobalEffect::
	ld a, e
	cp NUM_BRIDGE_GLOBAL_EFFECTS
	ret nc
	call BridgeGlobalEffectAddressAndMask
	ld a, [hl]
	or d
	ld [hl], a

	; The witch expansion already owns the generalized 1.125x stat path.
	; Mirror the three bridge stat rewards into that field instead of creating
	; a second battle arithmetic implementation.
	ld a, e
	cp BRIDGE_EFFECT_ATTACK_BOOST
	jr z, .attack
	cp BRIDGE_EFFECT_DEFENSE_BOOST
	jr z, .defense
	cp BRIDGE_EFFECT_SPEED_BOOST
	ret nz
	ld hl, wEarnedStatBoosts
	set BIT_STAT_BOOST_SPEED, [hl]
	ret
.defense
	ld hl, wEarnedStatBoosts
	set BIT_STAT_BOOST_DEFENSE, [hl]
	ret
.attack
	ld hl, wEarnedStatBoosts
	set BIT_STAT_BOOST_ATTACK, [hl]
	ret

BridgeHasGlobalEffect::
	ld a, e
	cp NUM_BRIDGE_GLOBAL_EFFECTS
	ret nc
	call BridgeGlobalEffectAddressAndMask
	ld a, [hl]
	and d
	ret z
	scf
	ret

; Increase the player's calculated critical-hit damage by 20 percent. Called
; after CalculateDamage and before type, STAB, and random damage modifiers, so
; fixed-damage and zero-power moves remain excluded by their existing bypass.
BridgeApplyCriticalDamageBoost::
	ld a, [wCriticalHitOrOHKO]
	cp 1
	ret nz
	ld e, BRIDGE_EFFECT_CRITICAL_DAMAGE
	call BridgeHasGlobalEffect
	ret nc
	jp BridgeScaleDamage120

BridgeApplyStabDamageBoost::
	ldh a, [hWhoseTurn]
	and a
	ret nz
	; AdjustDamageForMoveType normally bypasses fixed-damage moves, but OHKO
	; effects return through its type-adjustment path with the OHKO flag set.
	; Do not scale that sentinel damage as ordinary STAB damage.
	ld a, [wCriticalHitOrOHKO]
	cp 2
	ret z
	ld a, [wPlayerMoveNum]
	cp COUNTER
	ret z
	ld e, BRIDGE_EFFECT_STAB_DAMAGE
	call BridgeHasGlobalEffect
	ret nc
	ld a, 110
	jp BridgeScaleDamage

; In/out: e = critical-hit threshold. Apply the two player-only run bonuses in
; their established order: Witch relative scaling, then Captain flat points.
BridgeAdjustCriticalThreshold::
	ldh a, [hWhoseTurn]
	and a
	ret nz
	ld a, [wWitchPrizesEarned]
	and 1 << (PRIZE_CRIT_BOOST - 1)
	jr z, .captain
	ld a, e
	srl a
	srl a
	add e
	jr nc, .storeWitch
	ld a, $ff
.storeWitch
	ld e, a
.captain
	push de
	ld e, BRIDGE_SELECTED_EFFECT_CRITICAL_RATE
	call BridgeActiveMonHasSelectedEffect
	pop de
	ret nc
	ld a, e
	add 25 percent + 1
	jr nc, .storeCaptain
	ld a, $ff
.storeCaptain
	ld e, a
	ret

; In/out: e = the move's ordinary flinch threshold.
BridgeAdjustFlinchThreshold::
	ldh a, [hWhoseTurn]
	and a
	ret nz
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret z
	push de
	ld e, BRIDGE_SELECTED_EFFECT_FLINCH
	call BridgeActiveMonHasSelectedEffect
	pop de
	ret nc
	ld a, e
	add 20 percent + 1
	jr nc, .store
	ld a, $ff
.store
	ld e, a
	ret

BridgeApplyCuteDamageBoost::
	; Player-only. The sole caller already branches away on the enemy's turn,
	; but every check below reads the player's move fields, so a caller that
	; reached this on the enemy's turn would boost the wrong move.
	ldh a, [hWhoseTurn]
	and a
	ret nz
	; The ordinary path already excludes status, Super Fang, and special fixed
	; damage before reaching AdjustDamageForMoveType. Keep the explicit guards
	; here as well for OHKO and AI/direct callers, whose base power is 1.
	ld a, [wCriticalHitOrOHKO]
	cp 2
	ret z
	ld a, [wPlayerMoveEffect]
	cp OHKO_EFFECT
	ret z
	cp SUPER_FANG_EFFECT
	ret z
	cp SPECIAL_DAMAGE_EFFECT
	ret z
	ld a, [wPlayerMoveNum]
	cp COUNTER
	ret z
	ld a, [wPlayerMovePower]
	and a
	ret z
	cp 60
	ret nc
	ld e, BRIDGE_EFFECT_CUTE_BOOST
	call BridgeHasGlobalEffect
	ret nc
	ld a, 150
	jp BridgeScaleDamage

; Every boost to the player's damage after type effectiveness, in the order they
; apply: each one scales wDamage as the one before it left it.
; In: e = complete dual-type effectiveness multiplier from TypeEffectiveness.
BridgeApplyDamageBoosts::
	call BridgeApplySuperEffectiveDamageBoost
	call BridgeApplyCuteDamageBoost
	call BridgeApplyRepeatDamageBoost
	call BridgeApplyLifeOrbDamageBoost
	call BridgeApplyCriticalDamageBoost
	jp RogueElementBoyDamageBoost

; In: e = complete dual-type effectiveness multiplier from TypeEffectiveness.
BridgeApplySuperEffectiveDamageBoost::
	ld a, [wCriticalHitOrOHKO]
	cp 2
	ret z
	ld a, [wPlayerMoveNum]
	cp COUNTER
	ret z
	ld a, e
	cp SUPER_EFFECTIVE * 2
	ret c
	ld e, BRIDGE_EFFECT_SUPER_EFFECTIVE
	call BridgeHasGlobalEffect
	ret nc
	jp BridgeScaleDamage120

; MainInBattleLoop's .selectEnemyMove seam: the player's action for this turn is
; locked in (a chosen move, an item, a switch, a failed run, or a forced
; recharge/sleep/trap turn), and it is reached exactly once per turn. A Money
; Match counts its turns here (PROCEDURAL_SUBROOMS_PLAN Phase M). KO turns
; count too, which is what "enemy party size + 1 free turns" assumes; the witch
; turn limit's count skips them, so it could not be reused. Folded into this
; existing farcall so Battle Core ($0F) pays nothing. Falls through.
BattleTurnCommitted::
	predef BattleRoundStartFixups ; Rage/Thrash accuracy, MOVING_SECOND reset
	ld hl, wMoneyMatchState
	bit BIT_MONEY_MATCH_ACTIVE, [hl]
	jr z, BridgeBeginRepeatAction
	ld a, [hl]
	and MONEY_MATCH_TURNS_MASK
	cp MONEY_MATCH_TURNS_MASK
	jr z, BridgeBeginRepeatAction   ; saturated: the payout floor is long reached
	inc [hl]
	; fallthrough

; Reset the current-action Repeat result. The previous successful move remains
; live until execution either publishes the actual move or the post-move hook
; confirms that no move occurred.
BridgeBeginRepeatAction::
	xor a
	ld [wBridgeRepeatState], a
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret nz
	jr BridgeClearRepeatTracking

; Publish the actual move after disobedience has resolved it. Metronome and
; Mirror Move reach this seam first as wrapper moves and then again with their
; generated/copied move, so defer tracking on the wrapper pass.
BridgePrepareRepeatAction::
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr z, BridgeClearRepeatTracking
	ld a, [wPlayerMoveEffect]
	cp METRONOME_EFFECT
	ret z
	cp MIRROR_MOVE_EFFECT
	ret z
	ld a, [wPlayerSelectedMove]
	and a
	jr z, BridgeClearRepeatTracking
	ld b, a                      ; actual move
	ld c, 1                      ; valid non-repeating move
	ld a, [wWitchPrevPlayerMove]
	cp b
	jr nz, .record
	ld a, [wWitchPrevPlayerSlot]
	ld d, a
	ld a, [wPlayerMonNumber]
	cp d
	jr nz, .record
	inc c                         ; same move and same party member
.record
	ld a, b
	ld [wWitchPrevPlayerMove], a
	ld a, [wPlayerMonNumber]
	ld [wWitchPrevPlayerSlot], a
	ld a, c
	ld [wBridgeRepeatState], a
	ret

BridgeClearRepeatTracking::
	xor a
	ld [wWitchPrevPlayerMove], a
	ld [wBridgeRepeatState], a
	ret

BridgeApplyRepeatDamageBoost::
	ld a, [wBridgeRepeatState]
	cp 2
	ret nz
	ld a, [wCriticalHitOrOHKO]
	cp 2
	ret z
	ld a, [wPlayerMovePower]
	and a
	ret z
	ld e, BRIDGE_EFFECT_REPEAT
	call BridgeHasGlobalEffect
	ret nc
	ld a, 115
	jr BridgeScaleDamage

BridgeApplyLifeOrbDamageBoost::
	ldh a, [hWhoseTurn]
	and a
	ret nz
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret z
	ld a, [wCriticalHitOrOHKO]
	cp 2
	ret z
	ld a, [wPlayerMovePower]
	and a
	ret z
	ld e, BRIDGE_SELECTED_EFFECT_LIFE_ORB
	call BridgeActiveMonHasSelectedEffect
	ret nc
	ld a, 130
	jr BridgeScaleDamage

BridgeScaleDamage120::
	ld a, 120
BridgeScaleDamage:
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ld hl, wDamage
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hld]
	ldh [hMultiplicand + 2], a
	call Multiply
	ld a, 100
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hQuotient + 2]
	ld [hli], a
	ldh a, [hQuotient + 3]
	ld [hl], a
	ret

; e = BRIDGE_EFFECT_* index
; Returns hl = owning byte, d = bit mask. Preserves e.
BridgeGlobalEffectAddressAndMask:
	ld a, e
	and 7
	ld c, a
	ld d, 1
	jr z, .haveMask
.shiftMask
	sla d
	dec c
	jr nz, .shiftMask
.haveMask
	ld a, e
	srl a
	srl a
	srl a
	ld c, a
	ld b, 0
	ld hl, wBridgeGlobalEffects
	add hl, bc
	ret

; A mon given mid-run starts with level squared times 3 in every stat.
; The starter (no battle won yet) keeps zero. Endless levels past 147 get $ffff.
; In: wAddedToParty, right after _GivePokemon or a trade made the mon (last party
; slot, or wBoxMon1). Box records store current HP but no calculated stats.
; Clobbers everything.
DEF NEW_MON_STAT_EXP_MULT EQU 3
DEF NEW_MON_STAT_EXP_FULL_LEVEL EQU 148
	ASSERT (NEW_MON_STAT_EXP_FULL_LEVEL - 1) ** 2 * NEW_MON_STAT_EXP_MULT <= $ffff
	ASSERT NEW_MON_STAT_EXP_FULL_LEVEL ** 2 * NEW_MON_STAT_EXP_MULT > $ffff
GiveNewMonStatExp::
	ld a, [wBattleCount]
	and a
	ret z
	ld a, [wAddedToParty]
	and a
	ld de, wBoxMon1
	ld a, [wBoxMon1BoxLevel]
	jr z, .gotMon
	ld a, [wPartyCount]
	dec a
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld bc, MON_LEVEL
	add hl, bc
	ld a, [hl]
.gotMon
	ld [wCurEnemyLevel], a
	push de
	ld bc, $ffff
	cp NEW_MON_STAT_EXP_FULL_LEVEL
	jr nc, .gotStatExp
	inc b                        ; b = 0
	ld c, a
	ld h, b
	ld l, b
.square
REPT NEW_MON_STAT_EXP_MULT
	add hl, bc
ENDR
	dec a
	jr nz, .square
	ld b, h
	ld c, l
.gotStatExp                      ; bc = stat exp
	ld hl, MON_HP_EXP
	add hl, de
	ld d, NUM_STATS
.fill
	ld a, b
	ld [hli], a
	ld a, c
	ld [hli], a
	dec d
	jr nz, .fill
	pop de
	ld a, [wAddedToParty]
	and a
	jr nz, BridgeRecalcStatsFar
	; Refill only this new gift. Withdrawal must preserve existing injuries.
	call BridgeLoadGiftHeader
	ld hl, wBoxMon1HPExp - 1
	lb bc, 1, 1
	call CalcStat
	ld hl, wBoxMon1HP
	ldh a, [hMultiplicand+1]
	ld [hli], a
	ldh a, [hMultiplicand+2]
	ld [hl], a
	ret

BridgeLoadGiftHeader:
	ld h, d
	ld l, e
	push hl
	ld a, [hl]
	ld [wCurSpecies], a
	; this mon's own form, or CalcStats below rebuilt a form from its base
	; species' stats whenever another header was held (G-MEOWTH Speed 41 -> 81)
	call PublishFormContext
	call GetMonHeader
	pop hl
	ret

; In: de = party struct base. Recomputes stats and refills HP.
BridgeRecalcStatsFar::
	call BridgeLoadGiftHeader
	push hl
	ld bc, MON_LEVEL
	add hl, bc
	ld a, [hl]
	ld [wCurEnemyLevel], a
	pop hl
	push hl
	ld bc, MON_STATS
	add hl, bc
	ld d, h
	ld e, l
	pop hl
	push hl
	ld bc, MON_HP_EXP - 1
	add hl, bc
	ld b, 1
	push bc
	push hl
	call PrepareFusionAndBridgeRayCalcStats
	pop hl
	pop bc
	call CalcStats
	pop hl
	push hl
	ld bc, MON_STATS
	add hl, bc
	ld a, [hli]
	ld b, a
	ld c, [hl]
	pop hl
	ld de, MON_HP
	add hl, de
	ld [hl], b
	inc hl
	ld [hl], c
	ret

; Recalculate a just-selected ray target without refilling it. hWhichPokemon
; identifies the party slot and a is the selected ray effect. Growth scales
; current HP by the same 1.125 multiplier as maximum HP, preserving its health
; percentage without granting a full heal.
BridgeRecalculateGrantedRayMon::
	push af
	ldh a, [hWhichPokemon]
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	pop af
	cp BRIDGE_SELECTED_EFFECT_GROWTH_RAY
	jr nz, .currentHPReady
	push de
	call .boostCurrentHP
	pop de
.currentHPReady
	ld a, [de]
	ld [wCurSpecies], a
	ld h, d
	ld l, e
	call PublishFormContext          ; this mon's own form, as in BridgeRecalcStatsFar
	call GetMonHeader                ; keeps de and hl
	ld bc, MON_LEVEL
	add hl, bc
	ld a, [hl]
	ld [wCurEnemyLevel], a
	ld h, d
	ld l, e
	ld bc, MON_STATS
	add hl, bc
	ld d, h
	ld e, l
	ld bc, (MON_HP_EXP - 1) - MON_STATS
	add hl, bc
	ld b, 1
	push bc
	push hl
	call PrepareFusionAndBridgeRayCalcStats
	pop hl
	pop bc
	jp CalcStats
.boostCurrentHP
	ld h, d
	ld l, e
	ld bc, MON_HP
	add hl, bc
	ld a, [hli]
	ld b, a
	ld c, [hl]
	ld d, b
	ld e, c
	srl d
	rr e
	srl d
	rr e
	srl d
	rr e
	ld a, c
	add e
	ld c, a
	ld a, b
	adc d
	ld b, a
	ld a, c
	sub LOW(MAX_STAT_VALUE + 1)
	ld a, b
	sbc HIGH(MAX_STAT_VALUE + 1)
	jr c, .storeHP
	ld bc, MAX_STAT_VALUE
.storeHP
	ld [hl], c
	dec hl
	ld [hl], b
	ret

; Apply the persistent attributes for a just-delivered level-resolved bridge
; Pokemon. In: e = BRIDGE_MON_FINALIZE_* id. GivePokemon front-inserts boxed
; gifts at wBoxMon1, while party gifts occupy the final party slot.
BridgeFinalizeGiftMonFar::
	ld b, e
	ld a, [wAddedToParty]
	and a
	jr z, .boxed
	ld a, [wPartyCount]
	dec a
	ld hl, wPartyMons
	ld de, PARTYMON_STRUCT_LENGTH
.partyLoop
	and a
	jr z, .haveStruct
	add hl, de
	dec a
	jr .partyLoop
.boxed
	ld hl, wBoxMon1
.haveStruct
	ld d, h
	ld e, l
	ld a, b
	and a
	ret z
	push bc                    ; finalizer id must survive the banked grant
	farcall ApplySpecialForm
	pop bc
	ld a, b
	cp BRIDGE_MON_FINALIZE_SPECIAL
	ret z
	cp BRIDGE_MON_FINALIZE_FARFETCHD
	jr z, .perfect
	cp BRIDGE_MON_FINALIZE_QUICK_CLAW
	ret z                         ; marker + species family supplies C6 behavior
	cp BRIDGE_MON_FINALIZE_INTIMIDATE
	jr z, .intimidate
	cp BRIDGE_MON_FINALIZE_SUPER_FANG
	ld a, SUPER_FANG
	jr z, .move
	ld a, b
	cp BRIDGE_MON_FINALIZE_SPORE
	ld a, SPORE
	jr z, .move
	ld a, b
	cp BRIDGE_MON_FINALIZE_EARTHQUAKE
	ld a, EARTHQUAKE
	jr z, .move
	ld a, b
	cp BRIDGE_MON_FINALIZE_AMNESIA
	ld a, AMNESIA
	jr z, .move
	; Dragon Charmander family: preserve Fire as type 1 and store Dragon as
	; type 2. BIT_TYPE_VARIANT gives the existing display/battle read paths a
	; persistent indication that the stored secondary type is intentional.
	ld hl, MON_CATCH_RATE
	add hl, de
	set BIT_TYPE_VARIANT, [hl]
	ld hl, MON_TYPE1
	add hl, de
	ld [hl], FIRE
	inc hl
	ld [hl], DRAGON
	ret

.intimidate
	call .perfectDVs
	call BridgeGiftMaxStatExp
	ld a, QUICK_ATTACK
	call BridgeGiftAddMove
	ld a, LICK
	call BridgeGiftAddMove
	jr .recalcIfParty
.perfect
	call .perfectDVs
.recalcIfParty
	ld a, [wAddedToParty]
	and a
	ret z
	jp BridgeRecalcStatsFar
.move
	jp BridgeGiftAddMove

.perfectDVs
	push de
	ld h, d
	ld l, e
	ld bc, MON_DVS
	add hl, bc
	ld a, $ff
	ld [hli], a
	ld [hl], a
	pop de
	ret

; Oak's Expert Training. Max every party mon's five stat-experience words and
; recalculate its stored stats. HP is restored to approximately the same
; proportion using the engine's established 48-pixel HP-bar ratio; a fainted
; mon remains at zero HP.
BridgeOakExpertTrainingFar::
	ld a, [wPartyCount]
	and a
	ret z
	ld b, a
	ld de, wPartyMon1
.loop
	push bc
	push de
	call .trainOne
	pop de
	ld hl, PARTYMON_STRUCT_LENGTH
	add hl, de
	ld d, h
	ld e, l
	pop bc
	dec b
	jr nz, .loop
	ret

.trainOne
	push de                      ; preserve struct base
	ld h, d
	ld l, e
	ld bc, MON_HP
	add hl, bc
	ld a, [hli]
	ld b, a
	ld c, [hl]                   ; bc = old current HP
	ld a, b
	or c
	jr z, .fainted
	ld h, d
	ld l, e
	ld de, MON_MAXHP
	add hl, de
	ld d, [hl]
	inc hl
	ld e, [hl]                   ; de = old maximum HP
	call .hpRatio                ; e = old HP proportion, 1..48
	ld a, e
	jr .haveRatio
.fainted
	xor a
.haveRatio
	pop de                       ; struct base
	push af                      ; saved HP ratio
	push de
	call BridgeGiftMaxStatExp
	call BridgeRecalcStatsFar
	pop de
	pop af
	and a
	jr z, .storeZero
	ldh [hMultiplier], a
	ld h, d
	ld l, e
	ld bc, MON_MAXHP
	add hl, bc
	xor a
	ldh [hMultiplicand], a
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hl]
	ldh [hMultiplicand + 2], a
	call Multiply
	ld a, 48
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ld h, d
	ld l, e
	ld bc, MON_HP
	add hl, bc
	ldh a, [hQuotient + 2]
	ld [hli], a
	ldh a, [hQuotient + 3]
	ld [hl], a
	ret
.storeZero
	ld h, d
	ld l, e
	ld bc, MON_HP
	add hl, bc
	xor a
	ld [hli], a
	ld [hl], a
	ret

; Established GetHPBarLength arithmetic, kept local because that routine is
; ROMX bank $03 and bc/de cannot cross a farcall. In: bc=current, de=maximum.
; Out: e=ratio in forty-eighths, with nonzero HP clamped to at least one.
.hpRatio
	push hl
	xor a
	ld hl, hMultiplicand
	ld [hli], a
	ld a, b
	ld [hli], a
	ld a, c
	ld [hli], a
	ld [hl], 48
	call Multiply
	ld a, d
	and a
	jr z, .ratioMaxFitsByte
	srl d
	rr e
	srl d
	rr e
	ldh a, [hMultiplicand + 1]
	ld b, a
	ldh a, [hMultiplicand + 2]
	srl b
	rr a
	srl b
	rr a
	ldh [hMultiplicand + 2], a
	ld a, b
	ldh [hMultiplicand + 1], a
.ratioMaxFitsByte
	ld a, e
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hMultiplicand + 2]
	ld e, a
	pop hl
	and a
	ret nz
	ld e, 1
	ret

BridgeGiftMaxStatExp:
	push de
	ld h, d
	ld l, e
	ld bc, MON_HP_EXP
	add hl, bc
	ld b, 10
	ld a, $ff
.statLoop
	ld [hli], a
	dec b
	jr nz, .statLoop
	pop de
	ret

; In: a = move, de = shared party/box struct base. Teach the move without
; overwriting the level-up moveset: nothing if it is already known, else the
; first empty slot, else (four moves already) shift up and append in slot 4,
; as WriteMonMoves does, so successive gift moves don't evict each other.
; Reloads PP for the complete resulting moveset while preserving the struct
; pointer.
; Relocatable if "rogue" needs space: it touches only the struct and
; predef LoadMovePPs (bank-agnostic). Its only callers are .intimidate and
; .move above, so they would become farcalls, and since farcall destroys a,
; the move id would have to travel in another register or WRAM byte.
BridgeGiftAddMove:
	push de
	ld h, d
	ld l, e
	ld bc, MON_MOVES
	add hl, bc
	push hl                       ; moves base
	ld c, a
	ld b, NUM_MOVES
.find
	ld a, [hl]
	cp c
	jr z, .known
	and a
	jr z, .store                  ; first empty slot
	inc hl
	dec b
	jr nz, .find
	pop hl                        ; moveset full: drop slot 1, shift up
	push hl
	ld b, NUM_MOVES - 1
.shift
	inc hl
	ld a, [hld]
	ld [hli], a
	dec b
	jr nz, .shift                 ; ends with hl = slot 4
.store
	ld [hl], c
	ld h, d
	ld l, e
	ld bc, MON_PP - 1
	add hl, bc
	ld d, h
	ld e, l
	pop hl                        ; moves base
	predef LoadMovePPs
	pop de
	ret
.known
	pop hl
	pop de
	ret

; MistStoneChooseEvolution moved to engine/pokemon/mist_stone_chooser.asm
; (bank $31, beside the evolution lists it walks) on 2026-10-17 to free this bank.
