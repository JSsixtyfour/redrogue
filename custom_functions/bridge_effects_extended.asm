; Bridge effects added after the original rogue section approached capacity.
; Every public entry is a farcall-safe leaf or restores the caller-visible
; result through de, the established Bankswitch-preserved register pair.

; Accuracy modifiers share one entry point and one section. The intrinsic
; special-form multiplier runs for either side, then player-only flat bonuses.
; In/out: e = the already-scaled move accuracy threshold.
BridgeAdjustAccuracyThreshold::
	call AdjustPinkButterfreeAccuracy
	ldh a, [hWhoseTurn]
	and a
	ret nz
	ld a, [wWitchPrizesEarned]
	and 1 << (PRIZE_ACC_BOOST - 1)
	jr z, .bridge
	call .addTenPoints
.bridge
	push de
	ld e, BRIDGE_EFFECT_ACCURACY
	farcall BridgeHasGlobalEffect
	pop de
	ret nc
.addTenPoints
	ld a, e
	add 26
	jr nc, .store
	ld a, $ff
.store
	ld e, a
.done
	ret

; In/out: e = post-accuracy/evasion threshold. Species-keyed bit-3 capability,
; on either attacking side, before the existing player-only flat bonuses.
AdjustPinkButterfreeAccuracy::
	push de
	ldh a, [hWhoseTurn]
	and a
	ld de, wBattleMon
	jr z, .attacker
	ld de, wEnemyMon
.attacker
	farcall GetSpecialFormCaps2
	bit SF2_ACCURACY_BOOST, e
	pop de
	ret z
	ld a, e
	srl a
	srl a
	ld c, a
	srl a
	srl a
	add c
	add e
	jr nc, .store
	ld a, $ff
.store
	ld e, a
	ret

; In/out: e = an ordinary major-status side-effect threshold.
; Spiked Drink increases player-inflicted status chances by 20 percent
; relatively, saturating at $ff.
BridgeAdjustStatusChanceThreshold::
	ldh a, [hWhoseTurn]
	and a
	ret nz
	push de
	ld e, BRIDGE_EFFECT_STATUS_CHANCE
	farcall BridgeHasGlobalEffect
	pop de
	ret nc
	ld a, 6
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ldh [hMultiplicand + 1], a
	ld a, e
	ldh [hMultiplicand + 2], a
	call Multiply
	ld a, 5
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hQuotient + 2]
	and a
	jr nz, .cap
	ldh a, [hQuotient + 3]
	ld e, a
.done
	ret
.cap
	ld e, $ff
	jr .done

; Apply poison to the current target. Direct Toxic and the player's Deadly
; Venom gift produce bad poison; enemy ordinary poison remains unchanged.
; Out: e = 1 for bad poison, 0 for ordinary poison.
BridgeInflictPoisonStatus::
	ldh a, [hWhoseTurn]
	and a
	jr nz, .enemy
	ld hl, wEnemyMonStatus
	set PSN, [hl]
	ld a, [wPlayerMoveNum]
	cp TOXIC
	jr z, .playerToxic
	ld e, BRIDGE_EFFECT_TOXIC_POISON
	farcall BridgeHasGlobalEffect
	jr nc, .ordinary
.playerToxic
	ld hl, wEnemyBattleStatus3
	ld de, wEnemyToxicCounter
	jr .toxic
.enemy
	ld hl, wBattleMonStatus
	set PSN, [hl]
	ld a, [wEnemyMoveNum]
	cp TOXIC
	jr nz, .ordinary
	ld hl, wPlayerBattleStatus3
	ld de, wPlayerToxicCounter
.toxic
	set BADLY_POISONED, [hl]
	xor a
	ld [de], a
	inc a
	ld e, a
	ret
.ordinary
	xor a
	ld e, a
	ret

; In: e = BRIDGE_STATUS_CHECK_*. Carry is set when the status attempt on the
; defending mon must be blocked. Bridge selected effects only guard the player's
; mon (enemy turn). PARALYSIS also checks the SF2_NO_PARALYSIS special form
; (Limber Hitmonlee) on whichever side is defending: enemies carry special
; forms too (GetEnemyCatchRateByte).
BridgePlayerTargetBlocksStatus::
	ld d, e
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr z, .allowed
	ldh a, [hWhoseTurn]
	and a
	jr z, .playerAttacking
	push de
	ld e, BRIDGE_SELECTED_EFFECT_STATUS_IMMUNITY
	farcall BridgeActiveMonHasSelectedEffect
	pop de
	jr c, .blocked
	ld a, d
	cp BRIDGE_STATUS_CHECK_PARALYSIS
	jr z, .paralysis
	and a
	jr nz, .allowed
	ld e, BRIDGE_SELECTED_EFFECT_POISON_IMMUNITY
	farcall BridgeActiveMonHasSelectedEffect
	jr c, .blocked
	jr .allowed
.playerAttacking
	ld a, d
	cp BRIDGE_STATUS_CHECK_PARALYSIS
	jr nz, .allowed
	ld de, wEnemyMon
	jr .checkLimber
.paralysis
	; Limber (Karate Dojo Hitmonlee): a special form, not a selected effect
	ld de, wBattleMon
.checkLimber
	farcall GetSpecialFormCaps2   ; e = SF2_* caps
	bit SF2_NO_PARALYSIS, e
	jr nz, .blocked
.allowed
	and a
	ret
.blocked
	scf
	ret

; Rest targets its user rather than the opposing mon, so it needs a separate
; player-side predicate from BridgePlayerTargetBlocksStatus.
BridgePlayerRestIsBlocked::
	ldh a, [hWhoseTurn]
	and a
	ret nz
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr z, .allowed
	ld e, BRIDGE_SELECTED_EFFECT_STATUS_IMMUNITY
	farcall BridgeActiveMonHasSelectedEffect
	ret
.allowed
	and a
	ret

; In/out: de = healing amount. Nurturing Care applies to player healing moves,
; recovery items, draining, and Leech Seed, but not full-party service healing.
BridgeScalePlayerHealingMoveAmount::
	ldh a, [hWhoseTurn]
	and a
	ret nz
BridgeScaleGeneralHealingAmount::
	ld a, [wBridgeGlobalEffects + (BRIDGE_EFFECT_HEALING / 8)]
	bit BRIDGE_EFFECT_HEALING % 8, a
	ret z
	ld a, 110
	jr BridgeScaleHealingDE

; In/out: de = drain/Leech Seed healing amount. Verdant Drain and Nurturing
; Care stack multiplicatively in that order.
BridgeScaleDrainHealingAmount::
	ld a, [wBridgeGlobalEffects + (BRIDGE_EFFECT_DRAINING / 8)]
	bit BRIDGE_EFFECT_DRAINING % 8, a
	jr z, .nurturing
	ld a, 130
	call BridgeScaleHealingDE
.nurturing
	jp BridgeScaleGeneralHealingAmount

; In: a = percentage multiplier, de = 16-bit amount. Out: de = scaled amount.
BridgeScaleHealingDE:
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ld a, d
	ldh [hMultiplicand + 1], a
	ld a, e
	ldh [hMultiplicand + 2], a
	call Multiply
	ld a, 100
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hQuotient + 2]
	ld d, a
	ldh a, [hQuotient + 3]
	ld e, a
.done
	ret

; Adds Leech Seed's bc healing amount to the opposing battler. This complete
; routine moved out of Battle Core to make room for its bank-aware call seam.
; Its sole caller preserves the live victim-HP pointer around the farcall.
; In: de = healing amount. Bankswitch does not preserve bc.
HandlePoisonBurnLeechSeed_IncreaseEnemyHP::
	ldh a, [hWhoseTurn]
	and a
	jr z, .healAmountReady
	call BridgeScaleDrainHealingAmount
.healAmountReady
	ld b, d
	ld c, e
	ld hl, wEnemyMonMaxHP
	ldh a, [hWhoseTurn]
	and a
	jr z, .playersTurn
	ld hl, wBattleMonMaxHP
.playersTurn
	ld a, [hli]
	ld [wHPBarMaxHP + 1], a
	ld a, [hl]
	ld [wHPBarMaxHP], a
	ld de, wBattleMonHP - wBattleMonMaxHP
	add hl, de
	ld a, [hl]
	ld [wHPBarOldHP], a
	add c
	ld [hld], a
	ld [wHPBarNewHP], a
	ld a, [hl]
	ld [wHPBarOldHP + 1], a
	adc b
	ld [hli], a
	ld [wHPBarNewHP + 1], a
	ld a, [wHPBarMaxHP]
	ld c, a
	ld a, [hld]
	sub c
	ld a, [wHPBarMaxHP + 1]
	ld b, a
	ld a, [hl]
	sbc b
	jr c, .noOverfullHeal
	ld a, b
	ld [hli], a
	ld [wHPBarNewHP + 1], a
	ld a, c
	ld [hl], a
	ld [wHPBarNewHP], a
.noOverfullHeal
	ldh a, [hWhoseTurn]
	xor 1
	ldh [hWhoseTurn], a
	farcall UpdateCurMonHPBar
	ldh a, [hWhoseTurn]
	xor 1
	ldh [hWhoseTurn], a
	ret

; Mom's SECOND CHANCE restores KO Defiance's single charge, but only while
; that key item is in the active loadout and its charge has been spent.
BridgeMomSecondChanceFar::
	call BridgeMomSecondChanceEligibleFar
	ret nc
	ld a, 1
	ld [wKODefianceUsages], a
	scf
	ret

; Out: carry set only when KO Defiance is active and has zero charges.
; Preserve wCurItem because it aliases wCurPartySpecies.
BridgeMomSecondChanceEligibleFar::
	ld a, [wKODefianceUsages]
	and a
	ret nz
	ld a, [wCurItem]
	push af
	ld a, KO_DEFIANCE
	ld [wCurItem], a
	farcall IsKeyItemActive
	jr z, .inactive
	pop af
	ld [wCurItem], a
	scf
	ret
.inactive
	pop af
	ld [wCurItem], a
	and a
	ret

; ---------------------------------------------------------------------------
; Enemy-side catch-rate flags. LoadEnemyMonData rebuilds a trainer mon from its
; species header and zeroes wEnemyMonCatchRate, so these two routines carry the
; party struct's whole flag byte across (ghost, fusion, type variant, special
; form, shiny, form). _AddPartyMon builds that byte from scratch, so it never
; holds a raw species catch rate. A ghost/type variant's type lives in the
; struct's own MON_TYPE2 and is copied over the header's type 2.
; Lives here, not beside GetSpecialFormCaps in "rogue": that bank is nearly
; full, and both routines are reached by farcall anyway.
; ---------------------------------------------------------------------------
	ASSERT MON_TYPE2 + 1 == MON_CATCH_RATE

; LoadEnemyMonData .copyTypes (TOUCH 2), after both types are written.
; OUTPUT: e = the byte to store at wEnemyMonCatchRate. For a variant, also
;         restores both stored types. Ghost retains its existing type-2 priority.
; CLOBBERS: af, bc, hl, e  (d preserved)
GetEnemyCatchRateByte::
	ldh a, [hIsInBattle]
	cp 2                   ; trainer battle?
	jr nz, .wild
	ld hl, wEnemyMon1CatchRate
	ldh a, [hWhichPokemon] ; not wEnemyMonPartyPos: see GetEnemySpawnForm
	ld bc, wEnemyMon2 - wEnemyMon1
	call AddNTimes
	ld a, [hl]
	ld e, a
	bit BIT_TYPE_VARIANT, a
	jr z, .primaryReady
	push hl
	dec hl                 ; stored MON_TYPE2
	ld a, [hld]
	ld [wEnemyMonType2], a
	ld a, [hl]             ; stored MON_TYPE1
	ld [wEnemyMonType1], a
	pop hl
.primaryReady
	ld a, e
	bit BIT_GHOST_VARIANT, a
	ld a, GHOST
	jr nz, .storeVariantType ; repair old evolved ghosts from the flag
	ld a, e
	and (1 << BIT_GHOST_VARIANT) | (1 << BIT_TYPE_VARIANT)
	jr z, .done
	dec hl                 ; MON_TYPE2
	ld a, [hl]
.storeVariantType
	ld [wEnemyMonType2], a
	jr .done
.wild
	ld a, [wSpawnForm]     ; a wild mon has no struct: its form and its shiny roll
	and NUM_FORM_SLOTS
	rrca                   ; 0-3 -> bits 5-6
	rrca
	rrca
	ld e, a
	call WildMonAddShiny   ; same section (shiny_rolls.asm)
.done                      ; single exit (test_karate_dojo_forms hooks it)
	farcall OptionalEncounterEnemyFlags
	ret

; LoadEnemyMonData TOUCH 1: the usual form publish, then arm _CalcStats'
; Mystic swap from the trainer mon's party struct, for the CalcStats a few
; lines later in .calcEnemyStats (nothing between them runs CalcStats, and
; _CalcStats clears the flag byte when it finishes).
; CLOBBERS: all
PublishEnemyFormAndStatContext::
	farcall PublishEnemyFormContext
	ldh a, [hIsInBattle]
	cp 2
	ret nz
	ld hl, wEnemyMons
	ldh a, [hWhichPokemon]
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	farcall GetSpecialFormCaps2   ; e = SF2_* caps
	bit SF2_SWAP_ATK_SPC, e
	ret z
	ld hl, wBridgeCalcEffectFlags
	set BRIDGE_CALC_SWAP_ATK_SPC, [hl]
	ret

; Grant a species-keyed bit-3 special form to the completed party/box struct.
; Authored type packages follow Dragon Charizard: bit 2 plus both stored types.
; In: de = struct. Preserves a, bc and de; clobbers f, hl.
ApplySpecialForm::
	push af
	push bc
	ld hl, MON_CATCH_RATE
	add hl, de
	set BIT_SPECIAL_FORM, [hl]
	ld a, [de]
	ld b, a
	ld hl, SpecialFormTypeOverrides
.loop
	ld a, [hli]
	and a
	jr z, .done
	cp b
	jr z, .types
	inc hl
	inc hl
	jr .loop
.types
	ld a, [hli]
	ld c, [hl]
	ld hl, MON_CATCH_RATE
	add hl, de
	set BIT_TYPE_VARIANT, [hl]
	dec hl
	dec hl ; MON_TYPE1, following the Dragon gift's flag-then-pair order
	ld [hli], a
	ld [hl], c
.done
	; Every authored gift comes through here once delivered, so this credits the
	; special collection. wEnemyMon is an optional encounter's mon, only met so
	; far: DexRegisterCaught credits it if the ball works.
	ld a, d
	cp HIGH(wEnemyMon)
	jr nz, .credit
	ld a, e
	cp LOW(wEnemyMon)
	jr z, .credited
.credit
	push de
	farcall SpecialCreditStruct
	pop de
.credited
	pop bc
	pop af
	ret

SpecialFormTypeOverrides:
	db ONIX, ICE, GROUND
	db SNORLAX, ICE, ICE
	db PSYDUCK, WATER, PSYCHIC_TYPE
	db GOLDUCK, WATER, PSYCHIC_TYPE
	db 0

; The Warden's DETOX, reached through BridgeGrantSelectedEffect with the party
; picker already answered. A second POISON type goes; the mon keeps its first.
; Bit 2 makes the stored monotype outlive evolution and every header reload, and
; IsPoisonStrippedMon keeps that bit from recolouring it. Out: carry = stripped.
BridgeStripPoisonFar::
	ldh a, [hWhichPokemon]
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld bc, MON_TYPE1
	add hl, bc
	ld a, [hli]
	cp POISON
	jr z, .reject                  ; pure POISON, or POISON first: not a second type
	ld c, a
	ld a, [hl]
	cp POISON
	jr nz, .reject
	ld [hl], c                     ; MON_TYPE2 = MON_TYPE1
	inc hl                         ; MON_CATCH_RATE
	set BIT_TYPE_VARIANT, [hl]
	ldh a, [hWhichPokemon]
	ld hl, wPartyMonNicks
	call GetPartyMonName
	ld hl, .strippedText
	call PrintText
	scf
	ret
.reject
	ld hl, .rejectText
	call PrintText
	and a
	ret
.strippedText
	text "@"
	text_ram wNameBuffer
	text " lost"
	line "its POISON type!"
	prompt
.rejectText
	text "That #MON has"
	line "no secondary"
	cont "POISON type!"
	prompt

; Restore an owned type variant's complete type pair after a species-header
; reload. Same-species guard matches the loaded instance; no new RAM context.
ApplyStoredTypeVariantToHeader::
	ld a, [wLoadedMonSpecies]
	ld hl, wCurSpecies
	cp [hl]
	ret nz
	ld a, [wLoadedMon + MON_CATCH_RATE]
	bit BIT_TYPE_VARIANT, a
	ret z
	ld a, [wLoadedMon + MON_TYPE1]
	ld [wMonHType1], a
	ld a, [wLoadedMon + MON_TYPE2]
	ld [wMonHType2], a
	ret

; ---------------------------------------------------------------------------
; GetTypeVariantPalette
; INPUT:  de = struct base
; OUTPUT: e = 0 if NOT a type variant; otherwise the palette id to use,
;         derived from the stored MON_TYPE2 (WATER->blue, ROCK->gray,
;         DRAGON->black, PSYCHIC->pink, anything else defaults to blue).
;         A poison-stripped mon returns 0 too, though it is a variant: it keeps
;         its own colours (IsPoisonStrippedMon).
;         Returned in E, not a (farcall clobbers a on entry/exit - see
;         GetSpecialFormCaps). Callers test `ld a, e / and a / jr z` to skip.
; CLOBBERS: af, hl, e  (bc, d preserved)
; ---------------------------------------------------------------------------
GetTypeVariantPalette::
	ld hl, MON_CATCH_RATE
	add hl, de
	bit BIT_TYPE_VARIANT, [hl]
	jr z, .none
	call IsPoisonStrippedMon
	jr nz, .variant
.none
	ld e, 0
	ret
.variant
	ld hl, MON_TYPE2
	add hl, de
	ld a, [hl]
	cp ROCK
	jr z, .rock
	cp DRAGON
	jr z, .dragon
	cp PSYCHIC_TYPE
	jr z, .psychic
	ld e, PAL_BLUEMON ; WATER and any future secondary type -> blue
	ret
.psychic
	ld e, PAL_PINKMON
	ret
.rock
	ld e, PAL_GRAYMON
	ret
.dragon
	ld e, PAL_BLACK
	ret

; A type variant holding one type twice lost its second type to the Warden's
; DETOX, so bit 2 is only keeping its types and nothing should show. Ice is the
; exception: Ice Snorlax is an authored monotype and stays blue. No poison family
; has an Ice first type (a fusion can; it just turns blue, its types still right).
; INPUT: de = struct of a mon with BIT_TYPE_VARIANT set
; OUTPUT: Z = stripped. CLOBBERS: af, hl
IsPoisonStrippedMon:
	ld hl, MON_TYPE1
	add hl, de
	ld a, [hli]
	cp [hl]
	ret nz
	cp ICE
	jr z, .authored
	xor a
	ret
.authored
	or a                ; ICE is nonzero: NZ
	ret

; Draw the single per-instance marker cell on the battle HUD. Type variants
; have priority over Ghost, Ghost over Light Ball Pikachu, and that over shiny. This matches
; the project's one-visible-variant rule while retaining a generic fallback
; for future type variants.
; INPUT: e = 1 for enemy HUD, -1 for player HUD (from PlaceHUDTiles)
; CLOBBERS: af, bc, de, hl
DrawBattleVariantMarker::
	ld a, e
	cp 1
	jr z, .enemy
	ld de, wBattleMon
	hlcoord 13, 8
	jr .classify
.enemy
	ld de, wEnemyMon
	hlcoord 9, 1
.classify
	push hl
	ld hl, MON_CATCH_RATE
	add hl, de
	ld a, [hl]
	bit BIT_TYPE_VARIANT, a
	jr nz, .typeVariant
	bit BIT_GHOST_VARIANT, a
	jr nz, .ghost
	bit BIT_SPECIAL_FORM, a
	jr z, .notLightBall
	ld a, [de]                    ; species
	cp PIKACHU
	ld c, '<HUD_LIGHT_BALL>'
	jr z, .draw
	ld a, [hl]                    ; the flags again
.notLightBall
	bit BIT_SHINY, a
	jr nz, .shiny
	pop hl
	ret
.typeVariant
	call IsPoisonStrippedMon
	jr nz, .recoloured
	ld hl, MON_CATCH_RATE         ; stripped: no type mark, but it can be shiny
	add hl, de
	bit BIT_SHINY, [hl]
	jr nz, .shiny
	pop hl
	ret
.recoloured
	ld hl, MON_TYPE2
	add hl, de
	ld a, [hl]
	ld c, '<HUD_WATER>'
	cp WATER
	jr z, .draw
	ld c, '<HUD_ROCK>'
	cp ROCK
	jr z, .draw
	ld c, '<HUD_DRAGON>'
	cp DRAGON
	jr z, .draw
	ld c, '<HUD_ICE>'
	cp ICE
	jr z, .draw
	ld c, '<HUD_PSYCHIC>'
	cp PSYCHIC_TYPE
	jr z, .draw
	ld c, '<HUD_VARIANT>'
	jr .draw
.ghost
	ld c, '<HUD_GHOST>'
	jr .draw
.shiny
	ld c, '<HUD_SHINY>'
.draw
	pop hl
	ld [hl], c
	ret
