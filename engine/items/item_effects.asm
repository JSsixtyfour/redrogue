UseItem_::
	ld a, 1
	ld [wActionResultOrTookBattleTurn], a ; initialise to success value
	; In a normal battle, key items never take the turn and TURN REWIND runs here
	; (custom_functions/battle_menu_extras.asm). carry = handled; flags survive.
	farcall BattleKeyItemGate
	ret c
	ld a, [wCurItem]
	cp LEFTOVERS ; outside ItemUsePtrTable's range (added after the elevator floors)
	jp z, ItemUseLeftovers
	cp PEARL ; outside ItemUsePtrTable's range (added after the elevator floors)
	jp z, UnusableItem
	cp PP_TONIC ; outside ItemUsePtrTable's range (added after the elevator floors)
	jp z, ItemUsePPTonic
	cp KO_DEFIANCE ; outside ItemUsePtrTable's range (added after the elevator floors)
	jp z, ItemUseKODefiance
	; EXP_ALL is an option now (BIT_EXP_SHARE), so it can't be used from the bag.
	;cp EXP_ALL ; outside ItemUsePtrTable's range
	;jp z, ItemUseExpAll
	cp SHINY_CHARM ; outside ItemUsePtrTable's range
	jp z, ItemUseShinyCharm
	cp AMULET_COIN ; outside ItemUsePtrTable's range
	jp z, ItemUseAmuletCoin
	cp TURN_REWIND ; outside ItemUsePtrTable's range
	jp z, ItemUseTurnRewind
	cp RARE_SCOPE ; outside ItemUsePtrTable's range
	jp z, ItemUseRareScope
	cp RARE_LENS ; outside ItemUsePtrTable's range
	jp z, ItemUseRareLens
	cp DV_BOOSTER ; outside ItemUsePtrTable's range
	jp z, ItemUseDVBooster
	cp STAT_BOOSTER ; outside ItemUsePtrTable's range
	jp z, ItemUseStatBooster
	cp DOOR_DICE ; outside ItemUsePtrTable's range
	jp z, ItemUseDoorDice
	cp MON_DICE ; outside ItemUsePtrTable's range
	jp z, ItemUseMonDice
	cp ITEM_DICE ; outside ItemUsePtrTable's range
	jp z, ItemUseItemDice
	cp ELEMENT_BOY ; outside ItemUsePtrTable's range
	jp z, ItemUseElementBoy
	cp M_GENE ; outside ItemUsePtrTable's range
	jp z, ItemUseMGene
	cp M_TOME ; outside ItemUsePtrTable's range
	jp z, ItemUseMTome
	; The three added evolution stones. They sit above ItemUsePtrTable's range
	; like the custom items above, so they dispatch here rather than from the
	; table - but they route to the same vanilla ItemUseEvoStone handler.
	cp SUN_STONE ; outside ItemUsePtrTable's range
	jp z, ItemUseEvoStone
	cp DUSK_STONE ; outside ItemUsePtrTable's range
	jp z, ItemUseEvoStone
	cp ICE_STONE ; outside ItemUsePtrTable's range
	jp z, ItemUseEvoStone
	cp MIST_STONE ; outside ItemUsePtrTable's range
	jp z, ItemUseEvoStone
	cp HM01
	jp nc, ItemUseTMHM
	ld hl, ItemUsePtrTable
	dec a
	add a
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	jp hl

ItemUsePtrTable:
; entries correspond to item ids
	dw ItemUseBall       ; MASTER_BALL
	dw ItemUseBall       ; ULTRA_BALL
	dw ItemUseBall       ; GREAT_BALL
	dw ItemUseBall       ; POKE_BALL
	dw ItemUseTownMap    ; TOWN_MAP
	dw ItemUseBicycle    ; BICYCLE
	dw ItemUseSurfboard  ; SURFBOARD
	dw ItemUseBall       ; SAFARI_BALL
	dw ItemUsePokedex    ; POKEDEX
	dw ItemUseEvoStone   ; MOON_STONE
	dw ItemUseMedicine   ; ANTIDOTE
	dw ItemUseMedicine   ; BURN_HEAL
	dw ItemUseMedicine   ; ICE_HEAL
	dw ItemUseMedicine   ; AWAKENING
	dw ItemUseMedicine   ; PARLYZ_HEAL
	dw ItemUseMedicine   ; FULL_RESTORE
	dw ItemUseMedicine   ; MAX_POTION
	dw ItemUseMedicine   ; HYPER_POTION
	dw ItemUseMedicine   ; SUPER_POTION
	dw ItemUseMedicine   ; POTION
	dw ItemUseBait       ; BOULDERBADGE
	dw ItemUseRock       ; CASCADEBADGE
	dw UnusableItem      ; THUNDERBADGE
	dw UnusableItem      ; RAINBOWBADGE
	dw UnusableItem      ; SOULBADGE
	dw UnusableItem      ; MARSHBADGE
	dw UnusableItem      ; VOLCANOBADGE
	dw UnusableItem      ; EARTHBADGE
	dw ItemUseEscapeRope ; ESCAPE_ROPE
	dw ItemUseRepel      ; REPEL
	dw UnusableItem      ; OLD_AMBER
	dw ItemUseEvoStone   ; FIRE_STONE
	dw ItemUseEvoStone   ; THUNDER_STONE
	dw ItemUseEvoStone   ; WATER_STONE
	dw ItemUseVitamin    ; HP_UP
	dw ItemUseVitamin    ; PROTEIN
	dw ItemUseVitamin    ; IRON
	dw ItemUseVitamin    ; CARBOS
	dw ItemUseVitamin    ; CALCIUM
	dw ItemUseVitamin    ; RARE_CANDY
	dw UnusableItem      ; DOME_FOSSIL
	dw UnusableItem      ; HELIX_FOSSIL
	dw UnusableItem      ; SECRET_KEY
	dw UnusableItem      ; ITEM_2C, BIG PEARL
	dw UnusableItem      ; BIKE_VOUCHER
	dw ItemUseXAccuracy  ; X_ACCURACY
	dw ItemUseEvoStone   ; LEAF_STONE
	dw UnusableItem      ; CARD_KEY
	dw UnusableItem      ; NUGGET
	dw UnusableItem      ; BIG NUGGET
	dw ItemUsePokeDoll   ; POKE_DOLL
	dw ItemUseMedicine   ; FULL_HEAL
	dw ItemUseMedicine   ; REVIVE
	dw ItemUseMedicine   ; MAX_REVIVE
	dw ItemUseGuardSpec  ; GUARD_SPEC
	dw ItemUseSuperRepel ; SUPER_REPEL
	dw ItemUseMaxRepel   ; MAX_REPEL
	dw ItemUseDireHit    ; DIRE_HIT
	dw UnusableItem      ; COIN
	dw ItemUseMedicine   ; FRESH_WATER
	dw ItemUseMedicine   ; SODA_POP
	dw ItemUseMedicine   ; LEMONADE
	dw UnusableItem      ; S_S_TICKET
	dw UnusableItem      ; GOLD_TEETH
	dw ItemUseXStat      ; X_ATTACK
	dw ItemUseXStat      ; X_DEFEND
	dw ItemUseXStat      ; X_SPEED
	dw ItemUseXStat      ; X_SPECIAL
	dw ItemUseCoinCase   ; COIN_CASE
	dw ItemUseOaksParcel ; OAKS_PARCEL
	dw ItemUseItemfinder ; ITEMFINDER
	dw UnusableItem      ; SILPH_SCOPE
	dw ItemUsePokeFlute  ; POKE_FLUTE
	dw UnusableItem      ; LIFT_KEY
	dw UnusableItem      ; EXP_ALL
	dw ItemUseOldRod     ; OLD_ROD
	dw ItemUseGoodRod    ; GOOD_ROD
	dw ItemUseSuperRod   ; SUPER_ROD
	dw ItemUsePPUp       ; PP_UP
	dw ItemUsePPRestore  ; ETHER
	dw ItemUsePPRestore  ; MAX_ETHER
	dw ItemUsePPRestore  ; ELIXER
	dw ItemUsePPRestore  ; MAX_ELIXER

ItemUseBall:

; Balls can't be used out of battle.
	ldh a, [hIsInBattle]
	and a
	jp z, ItemUseNotTime

; Balls can't catch trainers' Pokémon.
	dec a
	jp nz, ThrowBallAtTrainerMon

; If this is for the old man battle, skip checking if the party & box are full.
	ld a, [wBattleType]
	dec a
	jr z, .canUseBall

	ld a, [wPartyCount] ; is party full?
	cp PARTY_LENGTH
	jr nz, .canUseBall
	ld a, [wBoxCount] ; is box full?
	cp MONS_PER_BOX
	jp z, BoxFullCannotThrowBall

.canUseBall
	xor a
	ld [wCapturedMonSpecies], a

	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jr nz, .skipSafariZoneCode

.safariZone
	ld hl, wNumSafariBalls
	dec [hl] ; remove a Safari Ball

.skipSafariZoneCode
	call RunDefaultPaletteCommand

	ld a, $43 ; successful capture value
	ld [wPokeBallAnimData], a

	call LoadScreenTilesFromBuffer1
	ld hl, ItemUseText00
	call PrintText

; The unidentified-ghost uncatchable check was removed 2026-09-03 with the rest
; of that gimmick (IsGhostBattle now always reports a normal battle).
	ld a, [wBattleType]
	dec a
	jr nz, .notOldManBattle

; Old Man battle
	ld hl, wGrassRate
	ld de, wPlayerName
	ld bc, NAME_LENGTH
	call CopyData ; save the player's name in the Wild Monster data (part of the Cinnabar Island Missingno. glitch)
	jp .captured

.notOldManBattle
; The ghost-Marowak uncatchable check was removed 2026-09-03 with the rest of
; the ghost gimmick; the Tower Marowak is now an ordinary catchable encounter.

; Get the first random number. Let it be called Rand1.
; Rand1 must be within a certain range according the kind of ball being thrown.
; The ranges are as follows.
; Poké Ball:         [0, 255]
; Great Ball:        [0, 200]
; Ultra/Safari Ball: [0, 150]
; Loop until an acceptable number is found.

.loop
	call Random
	ld b, a

; Get the item ID.
	ld hl, wCurItem
	ld a, [hl]

; The Master Ball always succeeds.
	cp MASTER_BALL
	jp z, .captured

; Anything will do for the basic Poké Ball.
	cp POKE_BALL
	jr z, .checkForAilments

; If it's a Great/Ultra/Safari Ball and Rand1 is greater than 200, try again.
	ld a, 200
	cp b
	jr c, .loop

; Less than or equal to 200 is good enough for a Great Ball.
	ld a, [hl]
	cp GREAT_BALL
	jr z, .checkForAilments

; If it's an Ultra/Safari Ball and Rand1 is greater than 150, try again.
	ld a, 150
	cp b
	jr c, .loop

.checkForAilments
; Pokémon can be caught more easily with a status ailment.
; Depending on the status ailment, a certain value will be subtracted from
; Rand1. Let this value be called Status.
; The larger Status is, the more easily the Pokémon can be caught.
; no status ailment:     Status = 0
; Burn/Paralysis/Poison: Status = 12
; Freeze/Sleep:          Status = 25
; If Status is greater than Rand1, the Pokémon will be caught for sure.
	ld a, [wEnemyMonStatus]
	and a
	jr z, .skipAilmentValueSubtraction ; no ailments
	and (1 << FRZ) | SLP_MASK
	ld c, 12
	jr z, .notFrozenOrAsleep
	ld c, 25
.notFrozenOrAsleep
	ld a, b
	sub c
	jp c, .captured
	ld b, a

.skipAilmentValueSubtraction
	push bc ; save (Rand1 - Status)

; Calculate MaxHP * 255.
	xor a
	ldh [hMultiplicand], a
	ld hl, wEnemyMonMaxHP
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hl]
	ldh [hMultiplicand + 2], a
	ld a, 255
	ldh [hMultiplier], a
	call Multiply

; Determine BallFactor. It's 8 for Great Balls and 12 for the others.
	ld a, [wCurItem]
	cp GREAT_BALL
	ld a, 12
	jr nz, .skip1
	ld a, 8

.skip1
; Note that the results of all division operations are floored.

; Calculate (MaxHP * 255) / BallFactor.
	ldh [hDivisor], a
	ld b, 4 ; number of bytes in dividend
	call Divide

; Divide the enemy's current HP by 4. HP is not supposed to exceed 999 so
; the result should fit in a. If the division results in a quotient of 0,
; change it to 1.
	ld hl, wEnemyMonHP
	ld a, [hli]
	ld b, a
	ld a, [hl]
	srl b
	rr a
	srl b
	rr a
	and a
	jr nz, .skip2
	inc a

.skip2
; Let W = ((MaxHP * 255) / BallFactor) / max(HP / 4, 1). Calculate W.
	ldh [hDivisor], a
	ld b, 4
	call Divide

; If W > 255, store 255 in [hQuotient + 3].
; Let X = min(W, 255) = [hQuotient + 3].
	ldh a, [hQuotient + 2]
	and a
	jr z, .skip3
	ld a, 255
	ldh [hQuotient + 3], a

.skip3
	pop bc ; b = Rand1 - Status

; If Rand1 - Status > CatchRate, the ball fails to capture the Pokémon.
	ld a, [wEnemyMonActualCatchRate]
	cp b
	jr c, .failedToCapture

; If W > 255, the ball captures the Pokémon.
	ldh a, [hQuotient + 2]
	and a
	jr nz, .captured

	call Random ; Let this random number be called Rand2.

; If Rand2 > X, the ball fails to capture the Pokémon.
	ld b, a
	ldh a, [hQuotient + 3]
	cp b
	jr c, .failedToCapture

.captured
	jr .skipShakeCalculations

.failedToCapture
	ldh a, [hQuotient + 3]
	ld [wPokeBallCaptureCalcTemp], a ; Save X.

; Calculate CatchRate * 100.
	xor a
	ldh [hMultiplicand], a
	ldh [hMultiplicand + 1], a
	ld a, [wEnemyMonActualCatchRate]
	ldh [hMultiplicand + 2], a
	ld a, 100
	ldh [hMultiplier], a
	call Multiply

; Determine BallFactor2.
; Poké Ball:         BallFactor2 = 255
; Great Ball:        BallFactor2 = 200
; Ultra/Safari Ball: BallFactor2 = 150
	ld a, [wCurItem]
	ld b, 255
	cp POKE_BALL
	jr z, .skip4
	ld b, 200
	cp GREAT_BALL
	jr z, .skip4
	ld b, 150
	cp ULTRA_BALL
	jr z, .skip4

.skip4
; Let Y = (CatchRate * 100) / BallFactor2. Calculate Y.
	ld a, b
	ldh [hDivisor], a
	ld b, 4
	call Divide

; If Y > 255, there are 3 shakes.
; Note that this shouldn't be possible.
; The maximum value of Y is (255 * 100) / 150 = 170.
	ldh a, [hQuotient + 2]
	and a
	ld b, $63 ; 3 shakes
	jr nz, .setAnimData

; Calculate X * Y.
	ld a, [wPokeBallCaptureCalcTemp]
	ldh [hMultiplier], a
	call Multiply

; Calculate (X * Y) / 255.
	ld a, 255
	ldh [hDivisor], a
	ld b, 4
	call Divide

; Determine Status2.
; no status ailment:     Status2 = 0
; Burn/Paralysis/Poison: Status2 = 5
; Freeze/Sleep:          Status2 = 10
	ld a, [wEnemyMonStatus]
	and a
	jr z, .skip5
	and (1 << FRZ) | SLP_MASK
	ld b, 5
	jr z, .addAilmentValue
	ld b, 10

.addAilmentValue
; If the Pokémon has a status ailment, add Status2.
	ldh a, [hQuotient + 3]
	add b
	ldh [hQuotient + 3], a

.skip5
; Finally determine the number of shakes.
; Let Z = ((X * Y) / 255) + Status2 = [hQuotient + 3].
; The number of shakes depend on the range Z is in.
; 0  ≤ Z < 10: 0 shakes (the ball misses)
; 10 ≤ Z < 30: 1 shake
; 30 ≤ Z < 70: 2 shakes
; 70 ≤ Z:      3 shakes
	ldh a, [hQuotient + 3]
	cp 10
	ld b, $20
	jr c, .setAnimData
	cp 30
	ld b, $61
	jr c, .setAnimData
	cp 70
	ld b, $62
	jr c, .setAnimData
	ld b, $63

.setAnimData
	ld a, b
	ld [wPokeBallAnimData], a

.skipShakeCalculations
	ld c, 20
	call DelayFrames

; Do the animation.
	ld a, TOSS_ANIM
	ld [wAnimationID], a
	xor a
	ldh [hWhoseTurn], a
	ld [wAnimationType], a
	ld [wDamageMultipliers], a
	ldh a, [hWhichPokemon]
	push af
	ld a, [wCurItem]
	push af
	predef MoveAnimation
	pop af
	ld [wCurItem], a
	pop af
	ldh [hWhichPokemon], a

; Determine the message to display from the animation.
	ld a, [wPokeBallAnimData]
	cp $10
	ld hl, ItemUseBallText00
	jp z, .printMessage
	cp $20
	ld hl, ItemUseBallText01
	jp z, .printMessage
	cp $61
	ld hl, ItemUseBallText02
	jp z, .printMessage
	cp $62
	ld hl, ItemUseBallText03
	jp z, .printMessage
	cp $63
	ld hl, ItemUseBallText04
	jp z, .printMessage

; Save current HP.
	ld hl, wEnemyMonHP
	ld a, [hli]
	push af
	ld a, [hli]
	push af

; Save status ailment.
	inc hl
	ld a, [hl]
	push af

	push hl

; Preserve wEnemyMonSpecies2, the original species, when catching a transformed Pokémon.
	ld hl, wEnemyBattleStatus3
	bit TRANSFORMED, [hl]
	jr z, .notTransformed
	jr .skip6

.notTransformed
; If the Pokémon is not transformed, set the transformed bit and copy the
; DVs to wTransformedEnemyMonOriginalDVs so that LoadEnemyMonData won't generate
; new DVs.
	set TRANSFORMED, [hl]
	ld hl, wTransformedEnemyMonOriginalDVs
	ld a, [wEnemyMonDVs]
	ld [hli], a
	ld a, [wEnemyMonDVs + 1]
	ld [hl], a

.skip6
	ld a, [wCurPartySpecies]
	push af
	ld a, [wEnemyMonSpecies2]
	ld [wCurPartySpecies], a
	ld a, [wEnemyMonLevel]
	ld [wCurEnemyLevel], a
	callfar LoadEnemyMonData
	pop af
	ld [wCurPartySpecies], a
	pop hl
	pop af
	ld [hld], a
	dec hl
	pop af
	ld [hld], a
	pop af
	ld [hl], a
	ld a, [wEnemyMonSpecies]
	ld [wCapturedMonSpecies], a
	ld [wCurPartySpecies], a
	ld [wPokedexNum], a
	ld a, [wBattleType]
	dec a ; is this the old man battle?
	jr z, .oldManCaughtMon ; if so, don't give the player the caught Pokémon

	ld hl, ItemUseBallText05
	call PrintText

; Add the caught Pokémon's exact identity to the Pokédex (dex_forms.asm).
; e = 0 only for a new BASE species; a new form reports $80|id and, until the
; Forms page exists, skips the page rather than show the base entry for it.
	farcall DexRegisterCaught
	ld a, e
	and a ; new base species?
	jr nz, .skipShowingPokedexData ; if not, don't show the Pokédex data

	ld hl, ItemUseBallText06
	call PrintText
	call ClearSprites
	ld a, [wEnemyMonSpecies]
	ld [wPokedexNum], a
	predef ShowPokedexData

.skipShowingPokedexData
	ld a, [wPartyCount]
	cp PARTY_LENGTH ; is party full?
	jr z, .sendToBox
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	call ClearSprites
	call AddPartyMon
	jr .done

.sendToBox
	call ClearSprites
	call SendNewMonToBox
	ld hl, ItemUseBallText07
	CheckEvent EVENT_MET_BILL
	jr nz, .printTransferredToPCText
	ld hl, ItemUseBallText08
.printTransferredToPCText
	call PrintText
	; A full-box reminder is capture-only. Keep the larger helper out of bank3.
	farcall BridgeMaybePrintBoxFullReminder
	jr .done

.oldManCaughtMon
	ld hl, ItemUseBallText05

.printMessage
	call PrintText
	call ClearSprites

.done
	ld a, [wBattleType]
	and a ; is this the old man battle?
	ret nz ; if so, don't remove a ball from the bag

; Vanilla removed the ball here with RemoveItemFromInventory on wNumBagItems,
; which indexes by hWhichPokemon rather than searching by id. Balls sit in no
; pocket, so no bag list can select one and there is nothing to remove; that
; call could only decrement whichever saved byte the index pointed at. See
; RemoveUsedItem. If balls ever join a pocket, remove them with
; RemovePocketItem, keyed on the ball's id.
	ret

ItemUseBallText00:
;"It dodged the thrown ball!"
;"This pokemon can't be caught"
	text_far _ItemUseBallText00
	text_end
ItemUseBallText01:
;"You missed the pokemon!"
	text_far _ItemUseBallText01
	text_end
ItemUseBallText02:
;"Darn! The pokemon broke free!"
	text_far _ItemUseBallText02
	text_end
ItemUseBallText03:
;"Aww! It appeared to be caught!"
	text_far _ItemUseBallText03
	text_end
ItemUseBallText04:
;"Shoot! It was so close too!"
	text_far _ItemUseBallText04
	text_end
ItemUseBallText05:
;"All right! {MonName} was caught!"
;play sound
	text_far _ItemUseBallText05
	sound_caught_mon
	text_promptbutton
	text_end
ItemUseBallText07:
;"X was transferred to Bill's PC"
	text_far _ItemUseBallText07
	text_end
ItemUseBallText08:
;"X was transferred to someone's PC"
	text_far _ItemUseBallText08
	text_end

ItemUseBallText06:
;"New DEX data will be added..."
;play sound
	text_far _ItemUseBallText06
	sound_dex_page_added
	text_promptbutton
	text_end

ItemUseTownMap:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	farjp DisplayTownMap

ItemUseBicycle:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	ld a, [wWalkBikeSurfState]
	ld [wWalkBikeSurfStateCopy], a
	cp 2 ; is the player surfing?
	jp z, ItemUseNotTime
	dec a ; is player already bicycling?
	jr nz, .tryToGetOnBike
; get off bike
	call ItemUseReloadOverworldData
	xor a
	ld [wWalkBikeSurfState], a ; change player state to walking
	call PlayDefaultMusic ; play walking music
	ld hl, GotOffBicycleText
	jr .printText
.tryToGetOnBike
	call IsBikeRidingAllowed
	jp nc, NoCyclingAllowedHere
	call ItemUseReloadOverworldData
	xor a ; no keys pressed
	ldh [hJoyHeld], a ; current joypad state
	inc a
	ld [wWalkBikeSurfState], a ; change player state to bicycling
	ld hl, GotOnBicycleText
	call PlayDefaultMusic ; play bike riding music
.printText
	jp PrintText

; Retain the legacy item slot, but no item can start field surfing.
ItemUseSurfboard:
	jp ItemUseNotTime

ItemUsePokedex:
	predef_jump ShowPokedexMenu

ItemUseEvoStone:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	ldh a, [hWhichPokemon]
	push af
	ld a, [wCurItem]
	ld [wEvoStoneItemID], a
	push af
	ld a, EVO_STONE_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	ld a, $ff
	ldh [hUpdateSpritesEnabled], a
	call DisplayPartyMenu
	pop bc
	jr c, .canceledItemUse
	ld a, b
	ld [wCurPartySpecies], a
	; Special form (func_special_form.asm): a NO_EVOLVE mon (Light Ball
	; Pikachu) refuses the stone, Pokemon Yellow style - show a protest and
	; leave the stone unused. Keyed on the cap, not the species.
	ldh a, [hWhichPokemon]
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	farcall GetSpecialFormCaps    ; caps in e (a doesn't survive the farcall)
	bit SF_NO_EVOLVE, e
	jr z, .willEvolve
	ld hl, EvoStoneRefusedText
	call PrintText
	jr .canceledItemUse
.willEvolve
	ld a, [wEvoStoneItemID]
	cp MIST_STONE
	jr nz, .chosenEvolution
	farcall MistStoneChooseEvolution
	jr nc, .canceledItemUse
	ld a, MIST_STONE ; the chooser rewrote wEvoStoneItemID; consume the Mist Stone
.chosenEvolution
	; Carry the stone to consume on the stack: TryEvolvingMon zeroes
	; wEvoStoneItemID on exit, and wCurItem aliases wCurPartySpecies.
	push af
	ld a, TRUE
	ld [wForceEvolution], a
	ld a, SFX_HEAL_AILMENT
	call PlaySoundWaitForCurrent
	call WaitForSoundToFinish
	callfar TryEvolvingMon ; try to evolve pokemon
	ld a, [wEvolutionOccurred]
	and a
	pop bc ; b = stone (pop leaves flags alone)
	jr z, .noEffect
	pop af
	ldh [hWhichPokemon], a
	; Stones live in the Stat pocket (wStatItemCounts), so the old bare
	; wNumBagItems removal never touched the real count. RemoveUsedItem
	; routes through the pockets and keys on wCurItem.
	ld a, b
	ld [wCurItem], a
	jp RemoveUsedItem
.noEffect
	call ItemUseNoEffect
.canceledItemUse
	xor a
	ld [wActionResultOrTookBattleTurn], a ; item not used
	pop af
	ret

EvoStoneRefusedText:
	text_far _EvoStoneRefusedText
	text_end

; M.GENE / M.TOME (Phase 11): one-shot consumables that fix a mon you already
; have, as opposed to DV_BOOSTER/STAT_BOOSTER's passive effect on newly added
; mons. Both share ItemUseMedicine's party-mon-picker front end, exactly like
; ItemUseVitamin below, and branch off in .checkItemType.
ItemUseMGene:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	jr ItemUseMedicine

ItemUseMTome:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	jr ItemUseMedicine

ItemUseVitamin:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime

ItemUseMedicine:
	; CHALLENGE_NO_HEALING: medicine (potions, revives, status healers - anything
	; dispatching here) is refused outside battle only. In-battle items, healing
	; moves, and the lobby nurse are untouched.
	farcall RogueWitchBlockHealing
	jr c, .witchBlockedHealing
	ld a, [wPartyCount]
	and a
	jp z, .emptyParty
	ldh a, [hWhichPokemon]
	push af
	ld a, [wCurItem]
	push af
	ld a, USE_ITEM_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	ld a, $ff
	ldh [hUpdateSpritesEnabled], a
	ld a, [wPseudoItemID]
	and a ; using Softboiled?
	jr z, .notUsingSoftboiled
; if using softboiled
	call GoBackToPartyMenu
	jr .getPartyMonDataAddress
.witchBlockedHealing
	ld hl, .noHealingText
	xor a
	ld [wActionResultOrTookBattleTurn], a ; item use failed
	jp PrintText
.noHealingText
	text_far _NoHealingChallengeText
	text_end
.emptyParty
	ld hl, .emptyPartyText
	xor a
	ld [wActionResultOrTookBattleTurn], a ; item use failed
	jp PrintText
.emptyPartyText
	text "You don't have"
	line "any #MON!"
	prompt
.notUsingSoftboiled
	call DisplayPartyMenu
.getPartyMonDataAddress
	jp c, .canceledItemUse
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	ldh a, [hWhichPokemon]
	call AddNTimes
	ldh a, [hWhichPokemon]
	ld [wUsedItemOnWhichPokemon], a
	ld d, a
	ld a, [wCurPartySpecies]
	ld e, a
	ld [wCurSpecies], a
	pop af
	ld [wCurItem], a
	pop af
	ldh [hWhichPokemon], a
	ld a, [wPseudoItemID]
	and a ; using Softboiled?
	jr z, .checkItemType
; if using softboiled
	ldh a, [hWhichPokemon]
	cp d ; is the pokemon trying to use softboiled on itself?
	jp z, ItemUseMedicine ; if so, force another choice
.checkItemType
	ld a, [wCurItem]
	cp M_GENE
	jp z, .useMGene
	cp M_TOME
	jp z, .useMTome
	cp REVIVE
	jr nc, .healHP ; if it's a Revive or Max Revive
	cp FULL_HEAL
	jr z, .cureStatusAilment ; if it's a Full Heal
	cp HP_UP
	jp nc, .useVitamin ; if it's a vitamin or Rare Candy
	cp FULL_RESTORE
	jr nc, .healHP ; if it's a Full Restore or one of the potions
; fall through if it's one of the status-specific healing items
.cureStatusAilment
	ld bc, MON_STATUS
	add hl, bc ; hl now points to status
	ld a, [wCurItem]
	lb bc, ANTIDOTE_MSG, 1 << PSN
	cp ANTIDOTE
	jr z, .checkMonStatus
	lb bc, BURN_HEAL_MSG, 1 << BRN
	cp BURN_HEAL
	jr z, .checkMonStatus
	lb bc, ICE_HEAL_MSG, 1 << FRZ
	cp ICE_HEAL
	jr z, .checkMonStatus
	lb bc, AWAKENING_MSG, SLP_MASK
	cp AWAKENING
	jr z, .checkMonStatus
	lb bc, PARALYZ_HEAL_MSG, 1 << PAR
	cp PARLYZ_HEAL
	jr z, .checkMonStatus
	lb bc, FULL_HEAL_MSG, $ff ; Full Heal
.checkMonStatus
	ld a, [hl] ; pokemon's status
	and c ; does the pokemon have a status ailment the item can cure?
	jp z, .healingItemNoEffect
; if the pokemon has a status the item can heal
	xor a
	ld [hl], a ; remove the status ailment in the party data
	ld a, b
	ld [wPartyMenuTypeOrMessageID], a ; the message to display for the item used
	ld a, [wPlayerMonNumber]
	cp d ; is pokemon the item was used on active in battle?
	jp nz, .doneHealing
; if it is active in battle
	; Shin Red import Phase 5: undo the burn/paralysis stat penalty (if any)
	; BEFORE wBattleMonStatus is cleared below, since UndoBurnParStats reads
	; it to decide what to undo. Replaces the old CopyData +
	; DoubleOrHalveSelectedStats stat rebuild, which wiped every stat-stage
	; modifier, not just the burn/paralysis penalty. bc and de are dead here
	; (nothing before .doneHealing reads them again); only hl survives, since
	; RemoveUsedItem's caller further down expects it intact.
	push hl
	farcall UndoBurnParStatsForPlayer
	pop hl
	xor a
	ld [wBattleMonStatus], a ; remove the status ailment in the in-battle pokemon data
	push hl
	ld hl, wPlayerBattleStatus3
	res BADLY_POISONED, [hl] ; heal Toxic status
	pop hl
	jp .doneHealing
.healHP
	inc hl ; hl = address of current HP
	ld a, [hli]
	ld b, a
	ld [wHPBarOldHP+1], a
	ld a, [hl]
	ld c, a
	ld [wHPBarOldHP], a ; current HP stored at wHPBarOldHP (2 bytes, big-endian)
	or b
	jr nz, .notFainted
; fainted
	ld a, [wCurItem]
	cp REVIVE
	jr z, .updateInBattleFaintedData
	cp MAX_REVIVE
	jr z, .updateInBattleFaintedData
	jp .healingItemNoEffect
.updateInBattleFaintedData
	ldh a, [hIsInBattle]
	and a
	jr z, .compareCurrentHPToMaxHP
	push hl
	push de
	push bc
	ld a, [wUsedItemOnWhichPokemon]
	ld c, a
	ld hl, wPartyFoughtCurrentEnemyFlags
	ld b, FLAG_TEST
	predef FlagActionPredef
	ld a, c
	and a
	jr z, .next
	ld a, [wUsedItemOnWhichPokemon]
	ld c, a
	ld hl, wPartyGainExpFlags
	ld b, FLAG_SET
	predef FlagActionPredef
.next
	pop bc
	pop de
	pop hl
	jr .compareCurrentHPToMaxHP
.notFainted
	ld a, [wCurItem]
	cp REVIVE
	jp z, .healingItemNoEffect
	cp MAX_REVIVE
	jp z, .healingItemNoEffect
.compareCurrentHPToMaxHP
	push hl
	push bc
	ld bc, MON_MAXHP - (MON_HP + 1)
	add hl, bc ; hl now points to max HP
	pop bc
	ld a, [hli]
	cp b
	jr nz, .skipComparingLSB ; no need to compare the LSB's if the MSB's don't match
	ld a, [hl]
	cp c
.skipComparingLSB
	pop hl
	jr nz, .notFullHP
; if the pokemon's current HP equals its max HP
	ld a, [wCurItem]
	cp FULL_RESTORE
	jp nz, .healingItemNoEffect
	inc hl
	inc hl
	ld a, [hld] ; status ailment
	and a ; does the pokemon have a status ailment?
	jp z, .healingItemNoEffect
	; The status handler's default mask already cures every ailment.
	; Keep FULL_RESTORE as the item ID so consumption removes the right item.
	dec hl
	dec hl
	dec hl
	jp .cureStatusAilment
.notFullHP ; if the pokemon's current HP doesn't equal its max HP
	xor a
	ld [wLowHealthAlarm], a ;disable low health alarm
	push hl
	push de
	ld bc, MON_MAXHP - (MON_HP + 1)
	add hl, bc ; hl now points to max HP
	ld a, [hli]
	ld [wHPBarMaxHP+1], a
	ld a, [hl]
	ld [wHPBarMaxHP], a ; max HP stored at wHPBarMaxHP (2 bytes, big-endian)
	ld a, [wPseudoItemID]
	and a ; using Softboiled?
	jp z, .notUsingSoftboiled2
; if using softboiled
	ld hl, wHPBarMaxHP
	ld a, [hli]
	push af
	ld a, [hli]
	push af
	ld a, [hli]
	push af
	ld a, [hl]
	push af
	ld hl, wPartyMon1MaxHP
	ldh a, [hWhichPokemon]
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [hli]
	ld [wHPBarMaxHP + 1], a
	ldh [hDividend], a
	ld a, [hl]
	ld [wHPBarMaxHP], a
	ldh [hDividend + 1], a
	ld a, 5
	ldh [hDivisor], a
	ld b, 2 ; number of bytes
	call Divide ; get 1/5 of max HP of pokemon that used Softboiled
	ld bc, (MON_HP + 1) - (MON_MAXHP + 1)
	add hl, bc ; hl now points to LSB of current HP of pokemon that used Softboiled
; subtract 1/5 of max HP from current HP of pokemon that used Softboiled
	ldh a, [hQuotient + 3]
	push af
	ld b, a
	ld a, [hl]
	ld [wHPBarOldHP], a
	sub b
	ld [hld], a
	ld [wHPBarNewHP], a
	ldh a, [hQuotient + 2]
	ld b, a
	ld a, [hl]
	ld [wHPBarOldHP+1], a
	sbc b
	ld [hl], a
	ld [wHPBarNewHP+1], a
	hlcoord 4, 1
	ldh a, [hWhichPokemon]
	ld bc, 2 * SCREEN_WIDTH
	call AddNTimes ; calculate coordinates of HP bar of pokemon that used Softboiled
	ld a, SFX_HEAL_HP
	call PlaySoundWaitForCurrent
	ldh a, [hUILayoutFlags]
	set BIT_PARTY_MENU_HP_BAR, a
	ldh [hUILayoutFlags], a
	ld a, $02
	ld [wHPBarType], a
	predef UpdateHPBar2 ; animate HP bar decrease of pokemon that used Softboiled
	ldh a, [hUILayoutFlags]
	res BIT_PARTY_MENU_HP_BAR, a
	ldh [hUILayoutFlags], a
	pop af
	ld b, a ; store heal amount (1/5 of max HP)
	ld hl, wHPBarOldHP + 1
	pop af
	ld [hld], a
	pop af
	ld [hld], a
	pop af
	ld [hld], a
	pop af
	ld [hl], a
	jr .addHealAmount
.notUsingSoftboiled2
	ld a, [wCurItem]
	cp SODA_POP
	ld b, 60 ; Soda Pop heal amount
	jr z, .addHealAmount
	ld b, 80 ; Lemonade heal amount
	jr nc, .addHealAmount
	cp FRESH_WATER
	ld b, 50 ; Fresh Water heal amount
	jr z, .addHealAmount
	cp SUPER_POTION
	ld b, 200 ; Hyper Potion heal amount
	jr c, .addHealAmount
	ld b, 50 ; Super Potion heal amount
	jr z, .addHealAmount
	ld b, 20 ; Potion heal amount
.addHealAmount
	ld d, 0
	ld e, b
	farcall BridgeScaleGeneralHealingAmount
	ld b, e
	pop de
	pop hl
	ld a, [hl]
	add b
	ld [hld], a
	ld [wHPBarNewHP], a
	ld a, [hl]
	ld [wHPBarNewHP+1], a
	jr nc, .noCarry
	inc [hl]
	ld a, [hl]
	ld [wHPBarNewHP + 1], a
.noCarry
	push de
	inc hl
	ld d, h
	ld e, l ; de now points to current HP
	ld hl, (MON_MAXHP + 1) - (MON_HP + 1)
	add hl, de ; hl now points to max HP
	ld a, [wCurItem]
	cp REVIVE
	jr z, .setCurrentHPToHalfMaxHP
	ld a, [hld]
	ld b, a
	ld a, [de]
	sub b
	dec de
	ld b, [hl]
	ld a, [de]
	sbc b
	jr nc, .setCurrentHPToMaxHp ; if current HP exceeds max HP after healing
	ld a, [wCurItem]
	cp HYPER_POTION
	jr c, .setCurrentHPToMaxHp ; if using a Full Restore or Max Potion
	cp MAX_REVIVE
	jr z, .setCurrentHPToMaxHp ; if using a Max Revive
	jr .updateInBattleData
.setCurrentHPToHalfMaxHP
	dec hl
	dec de
	ld a, [hli]
	srl a
	ld [de], a
	ld [wHPBarNewHP+1], a
	ld a, [hl]
	rr a
	inc de
	ld [de], a
	ld [wHPBarNewHP], a
	dec de
	jr .doneHealingPartyHP
.setCurrentHPToMaxHp
	ld a, [hli]
	ld [de], a
	ld [wHPBarNewHP+1], a
	inc de
	ld a, [hl]
	ld [de], a
	ld [wHPBarNewHP], a
	dec de
.doneHealingPartyHP ; done updating the pokemon's current HP in the party data structure
	ld a, [wCurItem]
	cp FULL_RESTORE
	jr nz, .updateInBattleData
	ld bc, MON_STATUS - (MON_MAXHP + 1)
	add hl, bc
	xor a
	ld [hl], a ; remove the status ailment in the party data
.updateInBattleData
	ld h, d
	ld l, e
	pop de
	ld a, [wPlayerMonNumber]
	cp d ; is pokemon the item was used on active in battle?
	jr nz, .calculateHPBarCoords
; copy party HP to in-battle HP
	ld a, [hli]
	ld [wBattleMonHP], a
	ld a, [hld]
	ld [wBattleMonHP + 1], a
	ld a, [wCurItem]
	cp FULL_RESTORE
	jr nz, .calculateHPBarCoords
	; Shin Red import Phase 5: same undo as the .cureStatusAilment site above,
	; run before the status clear below removes the evidence it needs to read.
	; d is live across this call (.calculateHPBarCoords uses it as a loop
	; counter right after); hl is dead - hlcoord overwrites it unconditionally
	; the instant we fall into .calculateHPBarCoords - and bc is dead too.
	push de
	farcall UndoBurnParStatsForPlayer
	pop de
	xor a
	ld [wBattleMonStatus], a ; remove the status ailment in the in-battle pokemon data
.calculateHPBarCoords
	hlcoord 4, -1
	ld bc, 2 * SCREEN_WIDTH
	inc d
.calculateHPBarCoordsLoop
	add hl, bc
	dec d
	jr nz, .calculateHPBarCoordsLoop
	jr .doneHealing
.healingItemNoEffect
	call ItemUseNoEffect
	jp .done
.doneHealing
	ld a, [wPseudoItemID]
	and a ; using Softboiled?
	jr nz, .skipRemovingItem ; no item to remove if using Softboiled
	push hl
	call RemoveUsedItem
	pop hl
.skipRemovingItem
	; A full-HP Full Restore took the status-only path, with no HP-bar coords.
	ld a, [wPartyMenuTypeOrMessageID]
	cp FULL_HEAL_MSG
	jr z, .playStatusAilmentCuringSound
	ld a, [wCurItem]
	cp FULL_RESTORE
	jr c, .playStatusAilmentCuringSound
	cp FULL_HEAL
	jr z, .playStatusAilmentCuringSound
	ld a, SFX_HEAL_HP
	call PlaySoundWaitForCurrent
	ldh a, [hUILayoutFlags]
	set BIT_PARTY_MENU_HP_BAR, a
	ldh [hUILayoutFlags], a
	ld a, $02
	ld [wHPBarType], a
	predef UpdateHPBar2 ; animate the HP bar lengthening
	ldh a, [hUILayoutFlags]
	res BIT_PARTY_MENU_HP_BAR, a
	ldh [hUILayoutFlags], a
	ld a, REVIVE_MSG
	ld [wPartyMenuTypeOrMessageID], a
	ld a, [wCurItem]
	cp REVIVE
	jr z, .showHealingItemMessage
	cp MAX_REVIVE
	jr z, .showHealingItemMessage
	ld a, POTION_MSG
	ld [wPartyMenuTypeOrMessageID], a
	jr .showHealingItemMessage
.playStatusAilmentCuringSound
	ld a, SFX_HEAL_AILMENT
	call PlaySoundWaitForCurrent
.showHealingItemMessage
	xor a
	ldh [hAutoBGTransferEnabled], a
	call ClearScreen
	dec a
	ldh [hUpdateSpritesEnabled], a
	call RedrawPartyMenu ; redraws the party menu and displays the message
	ld a, 1
	ldh [hAutoBGTransferEnabled], a
	ld c, 50
	call DelayFrames
	call WaitForTextScrollButtonPress
	jr .done
.canceledItemUse
	xor a
	ld [wActionResultOrTookBattleTurn], a ; item use failed
	pop af
	pop af
.done
	ld a, [wPseudoItemID]
	and a ; using Softboiled?
	ret nz ; if so, return
	call GBPalWhiteOut
	call z, RunDefaultPaletteCommand
	ldh a, [hIsInBattle]
	and a
	ret nz
	jp ReloadMapData
.useVitamin
	push hl
	ld a, [hl]
	ld [wCurSpecies], a
	ld [wPokedexNum], a
	call PublishFormContext ; Phase 2R: hl is still the struct base here
	ld bc, MON_LEVEL
	add hl, bc ; hl now points to level
	ld a, [hl] ; a = level
	ld [wCurEnemyLevel], a ; store level
	call GetMonHeader
	push de
	ld a, d
	ld hl, wPartyMonNicks
	call GetPartyMonName
	pop de
	pop hl
	ld a, [wCurItem]
	cp RARE_CANDY
	jp z, .useRareCandy
	push hl
	sub HP_UP
	add a
	ld bc, MON_HP_EXP
	add hl, bc
	add l
	ld l, a
	jr nc, .noCarry2
	inc h
.noCarry2
	; hl = MSB of the stat's stat experience. Vitamins add 2560 (10 * 256) up
	; to the true $ffff ceiling (from Pokemon Yume 1fbb8a926); vanilla refused
	; at 25600. Only an exact $ffff refuses, and the dose that would overflow
	; caps both bytes at $ff.
	ld a, [hli]
	and [hl]
	inc a ; both stat experience bytes $ff?
	jr z, .vitaminNoEffect ; then there's nothing left to add
	dec hl
	ld a, [hl]
	add 10 ; add 2560 (10 * 256) stat experience
	jr nc, .noCarry3
	ld a, $ff ; cap at $ffff on overflow
	inc hl
	ld [hld], a
.noCarry3
	ld [hl], a
	pop hl
	call .recalculateStats
	ld hl, VitaminStats
	ld a, [wCurItem]
	sub HP_UP - 1
	ld c, a
.statNameLoop ; loop to get the address of the name of the stat the vitamin increases
	dec c
	jr z, .gotStatName
.statNameInnerLoop
	ld a, [hli]
	ld b, a
	ld a, '@'
	cp b
	jr nz, .statNameInnerLoop
	jr .statNameLoop
.gotStatName
	ld de, wStringBuffer
	ld bc, STAT_NAME_LENGTH
	call CopyData ; copy the stat's name to wStringBuffer
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	ld hl, VitaminStatRoseText
	call PrintText
	jp RemoveUsedItem
.vitaminNoEffect
	pop hl
	ld hl, VitaminNoEffectText
	call PrintText
	jp GBPalWhiteOut
.recalculateStats
	ld bc, MON_STATS
	add hl, bc
	ld d, h
	ld e, l ; de now points to stats
	ld bc, (MON_EXP + 2) - MON_STATS
	add hl, bc ; hl now points to LSB of experience
	ld b, 1
	; Fusion (Phase 2): a rare candy / vitamin on a fusion would otherwise
	; recompute its stats WITHOUT the max-base bonus and store the result,
	; wiping it. de = MON_STATS here, so PrepareFusionCalcStats re-arms the
	; sentinel (and reloads wMonHeader) first; _CalcStats auto-clears it after.
	push bc
	push hl
	farcall PrepareFusionAndBridgeRayCalcStats
	pop hl
	pop bc
	jp CalcStats ; recalculate stats

; M.GENE: reroll a party mon's DVs to above-average values. Reuses
; ApplyDVFloor/DVFloorTable (engine/pokemon/add_mon.asm) rather than
; reimplementing the floor logic - see the note on those labels for why de is
; dangerous as scratch around a live struct pointer, avoided here by using
; the same push-hl/pop-hl idiom as .useVitamin above instead.
.useMGene
	push hl
	ld a, [hl]
	ld [wCurSpecies], a
	ld [wPokedexNum], a
	call PublishFormContext ; Phase 2R: hl is still the struct base here
	ld bc, MON_LEVEL
	add hl, bc ; hl now points to level
	ld a, [hl] ; a = level
	ld [wCurEnemyLevel], a ; store level
	call GetMonHeader
	push de
	ld a, d
	ld hl, wPartyMonNicks
	call GetPartyMonName
	pop de
	pop hl ; hl = struct base
	push hl
	call Random
	ld b, a ; b = first roll (-> MON_DVS byte1: Spd/Spc)
	call Random
	ld c, a ; c = second roll (-> MON_DVS byte0: Atk/Def)
	ld hl, DVFloorTable + 2 ; highest DV_BOOSTER tier (13) = "above average"
	ld e, [hl]
	ld a, b
	call ApplyDVFloor
	ld b, a
	ld a, c
	call ApplyDVFloor
	ld c, a
	pop hl ; hl = struct base
	push hl
	ld de, MON_DVS
	add hl, de
	ld [hl], c ; MON_DVS byte0 = Atk/Def
	inc hl
	ld [hl], b ; MON_DVS byte1 = Spd/Spc
	pop hl ; hl = struct base
	call .recalculateStats
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	ld hl, MGeneUsedText
	call PrintText
	jp RemoveUsedItem

; M.TOME: max out all five stat exp fields to the TRUE ceiling ($ffff) at once.
; Vitamins now reach $ffff too, one stat at a time. _CalcStat
; (engine/pokemon/calc_stats.asm) adds ceil(sqrt(stat exp))/4, clamped at 63,
; and the clamp is reached above 63001 (251^2), so 25 vitamin doses from zero
; already give the full bonus. The check below counts only MSB $ff as maxed.
; If every stat is already at the true max, max the DVs instead so the item is
; never wasted.
.useMTome
	push hl
	ld a, [hl]
	ld [wCurSpecies], a
	ld [wPokedexNum], a
	call PublishFormContext ; Phase 2R: hl is still the struct base here
	ld bc, MON_LEVEL
	add hl, bc ; hl now points to level
	ld a, [hl] ; a = level
	ld [wCurEnemyLevel], a ; store level
	call GetMonHeader
	push de
	ld a, d
	ld hl, wPartyMonNicks
	call GetPartyMonName
	pop de
	pop hl ; hl = struct base
	push hl ; kept for the maxed-out check below
	ld bc, MON_HP_EXP
	add hl, bc ; hl -> first stat exp word (MSB)
	ld b, NUM_STATS
	xor a
	ld c, a ; c = 0: assume every stat is already maxed
.checkStatExpMaxedLoop
	ld a, [hl]
	cp $ff ; MSB $ff means stat exp >= 65280, whose ceil(sqrt) already clamps
	jr nc, .thisStatMaxed ; to 255 in _CalcStat - i.e. the bonus is truly maxed
	ld c, 1 ; found one that isn't
.thisStatMaxed
	inc hl
	inc hl
	dec b
	jr nz, .checkStatExpMaxedLoop
	pop hl ; hl = struct base
	ld a, c
	and a
	jr nz, .maxStatExp
	jr .maxDVsInstead
.maxStatExp
	push hl
	ld bc, MON_HP_EXP
	add hl, bc ; hl -> first stat exp word
	ld b, NUM_STATS
.maxStatExpLoop
	ld a, $ff
	ld [hli], a
	ld [hli], a
	dec b
	jr nz, .maxStatExpLoop
	pop hl ; hl = struct base
	call .recalculateStats
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	ld hl, MTomeStatMaxedText
	call PrintText
	jp RemoveUsedItem
.maxDVsInstead
	push hl
	ld bc, MON_DVS
	add hl, bc ; hl -> MON_DVS byte0
	ld a, $ff
	ld [hli], a
	ld [hl], a ; both DV bytes = $ff -> every nibble maxed
	pop hl ; hl = struct base
	call .recalculateStats
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	ld hl, MTomeDVMaxedText
	call PrintText
	jp RemoveUsedItem

.useRareCandy
	push hl
	ld bc, MON_LEVEL
	add hl, bc ; hl now points to level
	ld a, [hl] ; a = level
	cp MAX_LEVEL
	jp z, .vitaminNoEffect ; can't raise level above 100
	inc a
	ld [hl], a ; store incremented level
	ld [wCurEnemyLevel], a
	push hl
	push de
	ld d, a
	callfar CalcExperience ; calculate experience for next level and store it at hExperience
	pop de
	pop hl
	ld bc, MON_EXP - MON_LEVEL
	add hl, bc ; hl now points to MSB of experience
; update experience to minimum for new level
	ldh a, [hExperience]
	ld [hli], a
	ldh a, [hExperience + 1]
	ld [hli], a
	ldh a, [hExperience + 2]
	ld [hl], a
	pop hl
	ldh a, [hWhichPokemon]
	push af
	ld a, [wCurItem]
	push af
	push de
	push hl
	ld bc, MON_MAXHP
	add hl, bc ; hl now points to MSB of max HP
	ld a, [hli]
	ld b, a
	ld c, [hl]
	pop hl
	push bc
	push hl
	call .recalculateStats
	pop hl
	ld bc, (MON_MAXHP + 1)
	add hl, bc ; hl now points to LSB of max HP
	pop bc
	ld a, [hld]
	sub c
	ld c, a
	ld a, [hl]
	sbc b
	ld b, a ; bc = the amount of max HP gained from leveling up
; add the amount gained to the current HP
	ld de, (MON_HP + 1) - MON_MAXHP
	add hl, de ; hl now points to LSB of current HP
	ld a, [hl]
	add c
	ld [hld], a
	ld a, [hl]
	adc b
	ld [hl], a
	ld a, RARE_CANDY_MSG
	ld [wPartyMenuTypeOrMessageID], a
	call RedrawPartyMenu
	pop de
	ld a, d
	ldh [hWhichPokemon], a
	ld a, e
	ld [wPokedexNum], a
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	call LoadMonData
	ld d, LEVEL_UP_STATS_BOX
	callfar PrintStatsBox
	call WaitForTextScrollButtonPress
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	predef LearnMoveFromLevelUp
	; Fusion (Phase 5b): rare-candy level-up also learns the SECONDARY species'
	; moves for the level just reached (same as the battle level-up hook in
	; engine/battle/experience.asm). Forward-only. de = struct base is
	; IsFusionMon's input (de, NOT hl - farcall clobbers hl).
	ldh a, [hWhichPokemon]
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	farcall IsFusionMon
	jr z, .notFusionCandyMoves
	ld a, [wCurPartySpecies]
	push af                          ; save the primary's species
	ld a, [wFusionSecondarySpecies]
	ld [wPokedexNum], a
	xor a
	ld [wMonDataLocation], a
	predef LearnMoveFromLevelUp      ; secondary's moves (dedup is automatic)
	pop af
	ld [wCurPartySpecies], a
	ld [wPokedexNum], a              ; restore the primary into both
.notFusionCandyMoves
	xor a
	ld [wForceEvolution], a
	callfar TryEvolvingMon
	ld a, $01
	ldh [hUpdateSpritesEnabled], a
	pop af
	ld [wCurItem], a
	pop af
	ldh [hWhichPokemon], a
	jp RemoveUsedItem

VitaminStatRoseText:
	text_far _VitaminStatRoseText
	text_end

VitaminNoEffectText:
	text_far _VitaminNoEffectText
	text_end

MGeneUsedText:
	text_far _MGeneUsedText
	text_end

MTomeStatMaxedText:
	text_far _MTomeStatMaxedText
	text_end

MTomeDVMaxedText:
	text_far _MTomeDVMaxedText
	text_end

INCLUDE "data/battle/stat_names.asm"

; for BOULDERBADGE when used from the
; ITEM window, which corresponds to
; SAFARI_BAIT during Safari Game encounters
ItemUseBait:
	ld hl, ThrewBaitText
	call PrintText
	ld hl, wEnemyMonActualCatchRate
	srl [hl] ; halve catch rate
	ld a, BAIT_ANIM
	ld hl, wSafariBaitFactor
	ld de, wSafariEscapeFactor
	jr BaitRockCommon

; for CASCADEBADGE when used from the
; ITEM window, which corresponds to
; SAFARI_ROCK during Safari Game encounters
ItemUseRock:
	ld hl, ThrewRockText
	call PrintText
	ld hl, wEnemyMonActualCatchRate
	ld a, [hl]
	add a ; double catch rate
	jr nc, .noCarry
	ld a, $ff
.noCarry
	ld [hl], a
	ld a, ROCK_ANIM
	ld hl, wSafariEscapeFactor
	ld de, wSafariBaitFactor

BaitRockCommon:
	ld [wAnimationID], a
	xor a
	ld [wAnimationType], a
	ldh [hWhoseTurn], a
	ld [de], a ; zero escape factor (for bait), zero bait factor (for rock)
.randomLoop ; loop until a random number less than 5 is generated
	call Random
	and 7
	cp 5
	jr nc, .randomLoop
	inc a ; increment the random number, giving a range from 1 to 5 inclusive
	ld b, a
	ld a, [hl]
	add b ; increase bait factor (for bait), increase escape factor (for rock)
	jr nc, .noCarry
	ld a, $ff
.noCarry
	ld [hl], a
	predef MoveAnimation ; do animation
	ld c, 70
	jp DelayFrames

ThrewBaitText:
	text_far _ThrewBaitText
	text_end

ThrewRockText:
	text_far _ThrewRockText
	text_end

; indirectly used by DIG in StartMenu_Pokemon.dig
ItemUseEscapeRope:
	ldh a, [hIsInBattle]
	and a
	jr nz, .notUsable
	ldh a, [hCurMap]
	cp AGATHAS_ROOM
	jr z, .notUsable
	ld a, [wCurMapTileset]
	ld b, a
	ld hl, EscapeRopeTilesets
.loop
	ld a, [hli]
	cp $ff
	jr z, .notUsable
	cp b
	jr nz, .loop
	ld hl, wStatusFlags6
	set BIT_FLY_WARP, [hl]
	set BIT_ESCAPE_WARP, [hl]
	ld hl, wStatusFlags4
	res BIT_NO_BATTLES, [hl]
	ResetEvent EVENT_IN_SAFARI_ZONE
	xor a
	ld [wNumSafariBalls], a
	ld [wSafariZoneGateCurScript], a ; SCRIPT_SAFARIZONEGATE_DEFAULT
	inc a
	ld [wEscapedFromBattle], a
	ld [wActionResultOrTookBattleTurn], a ; item used
	ld a, [wPseudoItemID]
	and a ; using Dig?
	ret nz ; if so, return
	call ItemUseReloadOverworldData
	ld c, 30
	call DelayFrames
	jp RemoveUsedItem
.notUsable
	jp ItemUseNotTime

INCLUDE "data/tilesets/escape_rope_tilesets.asm"

ItemUseRepel:
	ld b, 100

ItemUseRepelCommon:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	ld a, b
	ld [wRepelRemainingSteps], a
	jp PrintItemUseTextAndRemoveItem

; handles X Accuracy item
ItemUseXAccuracy:
	ldh a, [hIsInBattle]
	and a
	jp z, ItemUseNotTime
	ld hl, wPlayerBattleStatus2
	set USING_X_ACCURACY, [hl] ; X Accuracy bit
	jp PrintItemUseTextAndRemoveItem

ItemUsePokeDoll:
	ldh a, [hIsInBattle]
	dec a
	jp nz, ItemUseNotTime
	ld a, $01
	ld [wEscapedFromBattle], a
	jp PrintItemUseTextAndRemoveItem

ItemUseGuardSpec:
	ldh a, [hIsInBattle]
	and a
	jp z, ItemUseNotTime
	ld hl, wPlayerBattleStatus2
	set PROTECTED_BY_MIST, [hl] ; Mist bit
	jp PrintItemUseTextAndRemoveItem

ItemUseSuperRepel:
	ld b, 200
	jp ItemUseRepelCommon

ItemUseMaxRepel:
	ld b, 250
	jp ItemUseRepelCommon

ItemUseDireHit:
	ldh a, [hIsInBattle]
	and a
	jp z, ItemUseNotTime
	ld hl, wPlayerBattleStatus2
	set GETTING_PUMPED, [hl] ; Focus Energy bit
	jp PrintItemUseTextAndRemoveItem

ItemUseXStat:
	ldh a, [hIsInBattle]
	and a
	jr nz, .inBattle
	call ItemUseNotTime
	ld a, 2
	ld [wActionResultOrTookBattleTurn], a ; item not used
	ret
.inBattle
	ld hl, wPlayerMoveNum
	ld a, [hli]
	push af ; save [wPlayerMoveNum]
	ld a, [hl]
	push af ; save [wPlayerMoveEffect]
	push hl
	ld a, [wCurItem]
	sub X_ATTACK - ATTACK_UP1_EFFECT
	ld [hl], a ; store player move effect
	call PrintItemUseTextAndRemoveItem
	ld a, XSTATITEM_ANIM ; X stat item animation ID
	ld [wPlayerMoveNum], a
	call LoadScreenTilesFromBuffer1 ; restore saved screen
	call Delay3
	xor a
	ldh [hWhoseTurn], a ; set turn to player's turn
	farcall StatModifierUpEffect ; do stat increase move
	pop hl
	pop af
	ld [hld], a ; restore [wPlayerMoveEffect]
	pop af
	ld [hl], a ; restore [wPlayerMoveNum]
	ret

ItemUsePokeFlute:
	; Shin Red import Phase 5: relocated to its own floating section - "bank3"
	; measured at exactly 0 free bytes before this phase's item fixes, and
	; this routine's only entry point is the dispatch table above. The wild-
	; battle wake-flag fix lives with the relocated body now; see
	; engine/items/item_effects_pokeflute.asm.
	farjp ItemUsePokeFlute_Real

ItemUseCoinCase:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	ld hl, CoinCaseNumCoinsText
	jp PrintText

CoinCaseNumCoinsText:
	text_far _CoinCaseNumCoinsText
	text_end

ItemUseOldRod:
	call FishingInit
	jp c, ItemUseNotTime
	lb bc, 5, MAGIKARP
	ld a, $1 ; set bite
	jr RodResponse

ItemUseGoodRod:
	call FishingInit
	jp c, ItemUseNotTime
.RandomLoop
	call Random
	srl a
	jr c, .SetBite
	and %11
	cp 2
	jr nc, .RandomLoop
	; choose which monster appears
	ld hl, GoodRodMons
	add a
	ld c, a
	ld b, 0
	add hl, bc
	ld b, [hl]
	inc hl
	ld c, [hl]
	and a
.SetBite
	ld a, 0
	rla
	xor 1
	jr RodResponse

INCLUDE "data/wild/good_rod.asm"

ItemUseSuperRod:
	call FishingInit
	jp c, ItemUseNotTime
	call ReadSuperRodData
	ld a, e
RodResponse:
	ld [wRodResponse], a

	dec a ; is there a bite?
	jr nz, .next
	; if yes, store level and species data
	ld a, 1
	ld [wMoveMissed], a
	ld a, b ; level
	ld [wCurEnemyLevel], a
	ld a, c ; species
	ld [wCurOpponent], a

.next
	ld hl, wWalkBikeSurfState
	ld a, [hl] ; store the value in a
	push af
	push hl
	ld [hl], 0
	farcall FishingAnim
	pop hl
	pop af
	ld [hl], a
	ret

; checks if fishing is possible and if so, runs initialization code common to all rods
; unsets carry if fishing is possible, sets carry if not
FishingInit:
	ldh a, [hIsInBattle]
	and a
	jr z, .notInBattle
	scf ; can't fish during battle
	ret
.notInBattle
	call IsNextTileShoreOrWater
	ret c
	ld a, [wWalkBikeSurfState]
	cp 2 ; Surfing?
	jr z, .surfing
	call ItemUseReloadOverworldData
	ld hl, ItemUseText00
	call PrintText
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	ld c, 80
	call DelayFrames
	and a
	ret
.surfing
	scf ; can't fish when surfing
	ret

ItemUseOaksParcel:
	jp ItemUseNotYoursToUse

ItemUseItemfinder:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	call ItemUseReloadOverworldData
	farcall HiddenItemNear ; check for hidden items
	ld hl, ItemfinderFoundNothingText
	jr nc, .printText ; if no hidden items
	ld c, 4
.loop
	ld a, SFX_HEALING_MACHINE
	call PlaySoundWaitForCurrent
	ld a, SFX_PURCHASE
	call PlaySoundWaitForCurrent
	dec c
	jr nz, .loop
	ld hl, ItemfinderFoundItemText
.printText
	jp PrintText

ItemfinderFoundItemText:
	text_far _ItemfinderFoundItemText
	text_end

ItemfinderFoundNothingText:
	text_far _ItemfinderFoundNothingText
	text_end

ItemUsePPUp:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime

ItemUsePPRestore:
	ldh a, [hWhichPokemon]
	push af
	ld a, [wCurItem]
	; Party selection overwrites wCurItem (alias wCurPartySpecies), and
	; .useElixir converts wPPRestoreItem to an Ether ID. Keep the original.
	push af
	ld [wPPRestoreItem], a
.chooseMon
	xor a
	ldh [hUpdateSpritesEnabled], a
	ld a, USE_ITEM_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	call DisplayPartyMenu
	jr nc, .chooseMove
	jp .itemNotUsed
.chooseMove
	ld a, [wPPRestoreItem]
	cp ELIXER
	jp nc, .useElixir ; if Elixir or Max Elixir
	ld a, $02
	ld [wMoveMenuType], a
	ld hl, RaisePPWhichTechniqueText
	ld a, [wPPRestoreItem]
	cp ETHER ; is it a PP Up?
	jr c, .printWhichTechniqueMessage ; if so, print the raise PP message
	ld hl, RestorePPWhichTechniqueText ; otherwise, print the restore PP message
.printWhichTechniqueMessage
	call PrintText
	xor a
	ld [wPlayerMoveListIndex], a
	callfar MoveSelectionMenu ; move selection menu
	ld a, 0
	ld [wPlayerMoveListIndex], a
	jr nz, .chooseMon
	ld hl, wPartyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	call GetSelectedMoveOffset
	push hl
	ld a, [hl]
	ld [wNamedObjectIndex], a
	call GetMoveName
	call CopyToStringBuffer
	pop hl
	ld a, [wPPRestoreItem]
	cp ETHER
	jr nc, .useEther ; if Ether or Max Ether
; use PP Up
	ld bc, MON_PP - MON_MOVES
	add hl, bc
	ld a, [hl] ; move PP
	cp 3 << 6 ; have 3 PP Ups already been used?
	jr c, .PPNotMaxedOut
	ld hl, PPMaxedOutText
	call PrintText
	jr .chooseMove
.PPNotMaxedOut
	ld a, [hl]
	add 1 << 6 ; increase PP Up count by 1
	ld [hl], a
	ld a, 1 ; 1 PP Up used
	ld [wUsingPPUp], a
	call RestoreBonusPP ; add the bonus PP to current PP
	ld hl, PPIncreasedText
	call PrintText
.done
	call GBPalWhiteOut
	call RunDefaultPaletteCommand
	pop af
	ld [wCurItem], a
	pop af
	ldh [hWhichPokemon], a
	jp RemoveUsedItem
.afterRestoringPP ; after using a (Max) Ether/Elixir
	ldh a, [hWhichPokemon]
	ld b, a
	ld a, [wPlayerMonNumber]
	cp b ; is the pokemon whose PP was restored active in battle?
	jr nz, .skipUpdatingInBattleData
	; Shin Red import Phase 5: while Transformed, wBattleMonPP belongs to the
	; copied target's moveset, not the party's own moves .restorePP just
	; healed above. Copying party PP over it here would stomp the transformed
	; mon's real current PP with values for entirely different moves.
	ld a, [wPlayerBattleStatus3]
	bit TRANSFORMED, a
	jr nz, .skipUpdatingInBattleData
	ld hl, wPartyMon1PP
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld de, wBattleMonPP
	ld bc, NUM_MOVES
	call CopyData ; copy party data to in-battle data
.skipUpdatingInBattleData
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	ld hl, PPRestoredText
	call PrintText
	jr .done
.useEther
	call .restorePP
	jr nz, .afterRestoringPP
	jp .noEffect
; unsets zero flag if PP was restored, sets zero flag if not
; however, this is bugged for Max Ethers and Max Elixirs (see below)
.restorePP
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	call GetMaxPP
	ld hl, wPartyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	call GetSelectedMoveOffset
	ld bc, MON_PP - MON_MOVES
	add hl, bc ; hl now points to move's PP
	ld a, [wMaxPP]
	ld b, a
	ld a, [wPPRestoreItem]
	cp MAX_ETHER
	jr z, .fullyRestorePP
	ld a, [hl] ; move PP
	and PP_MASK
	cp b ; does current PP equal max PP?
	ret z ; if so, return
	add 10 ; increase current PP by 10
; b holds the max PP amount and b will hold the new PP amount.
; So, if the new amount meets or exceeds the max amount,
; cap the amount to the max amount by leaving b unchanged.
; Otherwise, store the new amount in b.
	cp b ; does the new amount meet or exceed the maximum?
	jr nc, .storeNewAmount
	ld b, a
.storeNewAmount
	ld a, [hl] ; move PP
	and PP_UP_MASK
	add b
	ld [hl], a
	ret
.fullyRestorePP
	ld a, [hl] ; move PP
; Shin Red import Phase 5: was missing "and PP_MASK" here, so the PP-Up count
; bits (the top two bits) leaked into the comparison below. A move with any
; PP Ups used could never read as already-full to a Max Ether/Max Elixir,
; since max PP (b, from GetMaxPP) never carries those bits.
	and PP_MASK
	cp b ; does current PP equal max PP?
	ret z
	jr .storeNewAmount
.useElixir
; decrement the item ID so that ELIXER becomes ETHER and MAX_ELIXER becomes MAX_ETHER
	ld hl, wPPRestoreItem
	dec [hl]
	dec [hl]
	xor a
	ldh [hCurrentMenuItem], a
	ld [wTileBehindCursor], a ; zero the counter for number of moves that had their PP restored
	ld b, 4
; loop through each move and restore PP
.elixirLoop
	push bc
	ld hl, wPartyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	call GetSelectedMoveOffset
	ld a, [hl]
	and a ; does the current slot have a move?
	jr z, .nextMove
	call .restorePP
	jr z, .nextMove
; if some PP was restored
	ld hl, wTileBehindCursor ; counter for number of moves that had their PP restored
	inc [hl]
.nextMove
	ld hl, hCurrentMenuItem
	inc [hl]
	pop bc
	dec b
	jr nz, .elixirLoop
	ld a, [wTileBehindCursor]
	and a ; did any moves have their PP restored?
	jp nz, .afterRestoringPP
.noEffect
	call ItemUseNoEffect
.itemNotUsed
	call GBPalWhiteOut
	call RunDefaultPaletteCommand
	pop af ; discard the saved item ID on cancellation or no effect
	pop af
	xor a
	ld [wActionResultOrTookBattleTurn], a ; item use failed
	ret

RaisePPWhichTechniqueText:
	text_far _RaisePPWhichTechniqueText
	text_end

RestorePPWhichTechniqueText:
	text_far _RestorePPWhichTechniqueText
	text_end

PPMaxedOutText:
	text_far _PPMaxedOutText
	text_end

PPIncreasedText:
	text_far _PPIncreasedText
	text_end

PPRestoredText:
	text_far _PPRestoredText
	text_end

; for items that can't be used from the Item menu
UnusableItem:
	jp ItemUseNotTime

ItemUseTMHM:
	ldh a, [hIsInBattle]
	and a
	jp nz, ItemUseNotTime
	ld a, [wCurItem]
	sub TM01 ; underflows below 0 for HM items (before TM items)
	push af
	jr nc, .skipAdding
	add NUM_TMS + NUM_HMS ; adjust HM IDs to come after TM IDs
.skipAdding
	inc a
	ld [wTempTMHM], a
	predef TMToMove ; get move ID from TM/HM ID
	ld a, [wTempTMHM]
	ld [wMoveNum], a
	call GetMoveName
	call CopyToStringBuffer
	pop af
	ld hl, BootedUpTMText
	jr nc, .printBootedUpMachineText
	ld hl, BootedUpHMText
.printBootedUpMachineText
	call PrintText
	ld hl, TeachMachineMoveText
	call PrintText
	hlcoord 14, 7
	lb bc, 8, 15
	ld a, TWO_OPTION_MENU
	ld [wTextBoxID], a
	call DisplayTextBoxID ; yes/no menu
	ldh a, [hCurrentMenuItem]
	and a
	jr z, .useMachine
	ld a, 2
	ld [wActionResultOrTookBattleTurn], a ; item not used
	ret
.useMachine
	ldh a, [hWhichPokemon]
	push af
	ld a, [wCurItem]
	push af
.chooseMon
	ld hl, wStringBuffer
	ld de, wTempMoveNameBuffer
	ld bc, MOVE_NAME_LENGTH
	call CopyData ; save the move name because DisplayPartyMenu will overwrite it
	ld a, $ff
	ldh [hUpdateSpritesEnabled], a
	ld a, TMHM_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	call DisplayPartyMenu
	push af
	ld hl, wTempMoveNameBuffer
	ld de, wStringBuffer
	ld bc, MOVE_NAME_LENGTH
	call CopyData
	pop af
	jr nc, .checkIfAbleToLearnMove
; if the player canceled teaching the move
	pop af
	pop af
	call GBPalWhiteOutWithDelay3
	call ClearSprites
	call RunDefaultPaletteCommand
	jp LoadScreenTilesFromBuffer1 ; restore saved screen
.checkIfAbleToLearnMove
	predef CanLearnTM ; check if the pokemon can learn the move
	push bc
	ldh a, [hWhichPokemon]
	ld hl, wPartyMonNicks
	call GetPartyMonName
	pop bc
	ld a, c
	and a ; can the pokemon learn the move?
	jr nz, .checkIfAlreadyLearnedMove
; if the pokemon can't learn the move
	ld a, SFX_DENIED
	call PlaySoundWaitForCurrent
	ld hl, MonCannotLearnMachineMoveText
	call PrintText
	jr .chooseMon
.checkIfAlreadyLearnedMove
	callfar CheckIfMoveIsKnown ; check if the pokemon already knows the move
	jr c, .chooseMon
	predef LearnMove ; teach move
	pop af
	ld [wCurItem], a
	pop af
	ldh [hWhichPokemon], a
	ret

BootedUpTMText:
	text_far _BootedUpTMText
	text_end

BootedUpHMText:
	text_far _BootedUpHMText
	text_end

TeachMachineMoveText:
	text_far _TeachMachineMoveText
	text_end

MonCannotLearnMachineMoveText:
	text_far _MonCannotLearnMachineMoveText
	text_end

PrintItemUseTextAndRemoveItem:
	ld hl, ItemUseText00
	call PrintText
	ld a, SFX_HEAL_AILMENT
	call PlaySound
	call WaitForTextScrollButtonPress ; wait for button press

RemoveUsedItem:
	; Route to the correct count array for the new pocket system.
	; wCurItem must be set by the caller (item use code sets it before use).
	ld a, 1
	ld [wItemQuantity], a
	farcall RemovePocketItem    ; handles Recovery/Stat/Valuable/Poke Flute
	; No legacy wBagItems removal. It used to `jp RemoveItemFromInventory` with
	; hl = wNumBagItems, but that routine removes by SLOT, taking the slot from
	; hWhichPokemon, which here is the item's position in its POCKET list. So
	; every consumed item decremented the saved byte at wBagItems+1+2*index:
	; index 3 hit wBagPocketsFlags, 4 money, 11 badges, 18-20 the current map's
	; tileset/width/data pointer (BAG_SYSTEM_OVERVIEW_2026-10-03.md, bug B1).
	; Legacy-only items are in no pocket, so no bag list can select them anyway.
	ret

ItemUseNoEffect:
	ld hl, ItemUseNoEffectText
	jr ItemUseFailed

ItemUseNotTime:
	ld hl, ItemUseNotTimeText
	jr ItemUseFailed

ItemUseNotYoursToUse:
	ld hl, ItemUseNotYoursToUseText
	jr ItemUseFailed

ThrowBallAtTrainerMon:
	call RunDefaultPaletteCommand
	call LoadScreenTilesFromBuffer1 ; restore saved screen
	call Delay3
	ld a, TOSS_ANIM
	ld [wAnimationID], a
	predef MoveAnimation ; do animation
	ld hl, ThrowBallAtTrainerMonText1
	call PrintText
	ld hl, ThrowBallAtTrainerMonText2
	call PrintText
	jr RemoveUsedItem

NoCyclingAllowedHere:
	ld hl, NoCyclingAllowedHereText
	jr ItemUseFailed

BoxFullCannotThrowBall:
	ld hl, BoxFullCannotThrowBallText
	jr ItemUseFailed

; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;SurfingAttemptFailed:
;	ld hl, NoSurfingHereText

ItemUseFailed:
	xor a
	ld [wActionResultOrTookBattleTurn], a ; item use failed
	jp PrintText

ItemUseNotTimeText:
	text_far _ItemUseNotTimeText
	text_end

ItemUseNotYoursToUseText:
	text_far _ItemUseNotYoursToUseText
	text_end

ItemUseNoEffectText:
	text_far _ItemUseNoEffectText
	text_end

ThrowBallAtTrainerMonText1:
	text_far _ThrowBallAtTrainerMonText1
	text_end

ThrowBallAtTrainerMonText2:
	text_far _ThrowBallAtTrainerMonText2
	text_end

NoCyclingAllowedHereText:
	text_far _NoCyclingAllowedHereText
	text_end

; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;NoSurfingHereText:
;	text_far _NoSurfingHereText
;	text_end

BoxFullCannotThrowBallText:
	text_far _BoxFullCannotThrowBallText
	text_end

ItemUseText00:
	text_far _ItemUseText001
	text_low
	text_far _ItemUseText002
	text_end

GotOnBicycleText:
	text_far _GotOnBicycleText1
	text_low
	text_far _GotOnBicycleText2
	text_end

GotOffBicycleText:
	text_far _GotOffBicycleText1
	text_low
	text_far _GotOffBicycleText2
	text_end

; restores bonus PP (from PP Ups) when healing at a pokemon center
; also, when a PP Up is used, it increases the current PP by one PP Up bonus
; INPUT:
; [hWhichPokemon] = index of pokemon in party
; [hCurrentMenuItem] = index of move (when using a PP Up)
RestoreBonusPP:
	ld hl, wPartyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	ldh a, [hWhichPokemon]
	call AddNTimes
	push hl
	ld de, wNormalMaxPPList - 1
	predef LoadMovePPs ; loads the normal max PP of each of the pokemon's moves to wNormalMaxPPList
	pop hl
	ld c, MON_PP - MON_MOVES
	ld b, 0
	add hl, bc ; hl now points to move 1 PP
	ld de, wNormalMaxPPList
	ld b, 0 ; initialize move counter to zero
; loop through the pokemon's moves
.loop
	inc b
	ld a, b
	cp 5 ; reached the end of the pokemon's moves?
	ret z ; if so, return
	ld a, [wUsingPPUp]
	dec a ; using a PP Up?
	jr nz, .skipMenuItemIDCheck
; if using a PP Up, check if this is the move it's being used on
	ldh a, [hCurrentMenuItem]
	inc a
	cp b
	jr nz, .nextMove
.skipMenuItemIDCheck
	ld a, [hl]
	and PP_UP_MASK
	call nz, AddBonusPP ; if so, add bonus PP
.nextMove
	inc hl
	inc de
	jr .loop

; adds bonus PP from PP Ups to current PP
; 1/5 of normal max PP (capped at 7) is added for each PP Up
; INPUT:
; [de] = normal max PP
; [hl] = move PP
AddBonusPP:
	push bc
	ld a, [de] ; normal max PP of move
	ldh [hDividend + 3], a
	xor a
	ldh [hDividend], a
	ldh [hDividend + 1], a
	ldh [hDividend + 2], a
	ld a, 5
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ld a, [hl] ; move PP
	ld b, a
	swap a
	and %00001111
	srl a
	srl a
	ld c, a ; c = number of PP Ups used
.loop
	ldh a, [hQuotient + 3]
	cp 8 ; is the amount greater than or equal to 8?
	jr c, .addAmount
	ld a, 7 ; cap the amount at 7
.addAmount
	add b
	ld b, a
	ld a, [wUsingPPUp]
	dec a ; is the player using a PP Up right now?
	jr z, .done ; if so, only add the bonus once
	dec c
	jr nz, .loop
.done
	ld [hl], b
	pop bc
	ret

; gets max PP of a pokemon's move (including PP from PP Ups)
; INPUT:
; [hWhichPokemon] = index of pokemon within party/box
; [wMonDataLocation] = pokemon source
; 00: player's party
; 01: enemy's party
; 02: current box
; 03: daycare
; 04: player's in-battle pokemon
; [hCurrentMenuItem] = move index
; OUTPUT:
; [wMaxPP] = max PP
GetMaxPP:
	ld a, [wMonDataLocation]
	and a
	ld hl, wPartyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	jr z, .sourceWithMultipleMon
	ld hl, wEnemyMon1Moves
	dec a
	jr z, .sourceWithMultipleMon
	ld hl, wBoxMon1Moves
	ld bc, BOXMON_STRUCT_LENGTH
	dec a
	jr z, .sourceWithMultipleMon
	ld hl, wDayCareMonMoves
	dec a
	jr z, .sourceWithOneMon
	ld hl, wBattleMonMoves ; player's in-battle pokemon
.sourceWithOneMon
	call GetSelectedMoveOffset2
	jr .next
.sourceWithMultipleMon
	call GetSelectedMoveOffset
.next
	ld a, [hl]
	dec a
	push hl
	ld hl, Moves
	ld bc, MOVE_LENGTH
	call AddNTimes
	ld de, wMoveData
	ld a, BANK(Moves)
	call FarCopyData
	ld de, wMoveData + MOVE_PP
	ld a, [de]
	ld b, a ; b = normal max PP
	pop hl
	push bc
	ld bc, MON_PP - MON_MOVES ; PP offset if not player's in-battle pokemon data
	ld a, [wMonDataLocation]
	cp 4 ; player's in-battle pokemon?
	jr nz, .addPPOffset
	ld bc, wBattleMonPP - wBattleMonMoves ; PP offset if player's in-battle pokemon data
.addPPOffset
	add hl, bc
	ld a, [hl] ; a = current PP
	and PP_UP_MASK
	pop bc
	or b ; place normal max PP in 6 lower bits of a
	ASSERT wMoveData + MOVE_PP + 1 == wPPUpCountAndMaxPP
	ld h, d
	ld l, e
	inc hl ; hl = wPPUpCountAndMaxPP
	ld [hl], a
	xor a ; add the bonus for the existing PP Up count
	ld [wUsingPPUp], a
	call AddBonusPP ; add bonus PP from PP Ups
	ld a, [hl]
	and PP_MASK
	ld [wMaxPP], a ; store max PP
	ret

GetSelectedMoveOffset:
	ldh a, [hWhichPokemon]
	call AddNTimes

GetSelectedMoveOffset2:
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld b, 0
	add hl, bc
	ret

; TossItem_ (vanilla toss of a list-inventory slot) was removed with the legacy
; bag, 2026-10-03; the field bag tosses count-pocket items itself
; (StartMenu_Item.tossItem -> RemovePocketItem).

; ============================================================
; ItemUseLeftovers
; LEFTOVERS is a key item: using it from the bag just shows a description.
; The actual healing happens in LeftoversRecovery, called from EndOfBattle.
; ============================================================
ItemUseLeftovers:
	ld hl, LeftoversDescriptionText
	jp PrintText

; ============================================================
; LeftoversRecovery
; Heals every party mon by maxHP / (16 - wHealAllItemLevel), capped at maxHP.
; wHealAllItemLevel 0 = 1/16 of max HP, 15 = 1/1 (full heal). Incrementing
; wHealAllItemLevel "upgrades" the item without touching this routine.
; Displayed TIER 1/2/3 set level 0/4/8 = 1/16, 1/12, 1/8 (LeftoversHealLevels).
; Always heals at least 1 HP to a living, damaged mon.
; Called from EndOfBattle if the player has LEFTOVERS in their bag.
; ============================================================
LeftoversRecovery::
	ld hl, wPartySpecies
	ld de, wPartyMon1HP
.healLoop
	ld a, [hli]
	cp -1
	jr z, .done
	push hl                        ; save species-list pointer

	push de                        ; save &MON_HP (clobbered by the divide below)
	ld hl, MON_MAXHP - MON_HP
	add hl, de
	ld a, [hl]
	inc hl
	ld b, a                        ; b = maxHP high byte
	ld a, [hl]                     ; a = maxHP low byte
	ld h, b
	ld l, a                        ; hl = maxHP
	push hl                         ; stash maxHP

	; divide hl (maxHP) by (16 - level) -> hl = heal amount
	; The divisor is re-read for every mon: bc is reused below for the heal
	; amount and new HP, so a divisor held in c only survived the first mon.
	ld a, [wHealAllItemLevel]
	ld e, a
	ld a, 16
	sub e
	ld e, a                         ; e = heal divisor (16 - level), 1-16
	ld d, 16                        ; iteration counter
	xor a                           ; clear to function as hl remainder accumulator
.divLoop
	add hl, hl                      ; double max hp, moving bits left one
	rla                             ; using hl and a as one 24 bit register, moves carry bit from hl into a
	cp e                            ; compare a to heal divisor
	jr c, .noSub                    ; if divisor bigger than remainder, don't subtract
	sub e                           ; subtract divisor from remainder
	inc l                           ; increase doubled max hp by 1
.noSub
	dec d                           ; decrease iteration counter
	jr nz, .divLoop                 ; if not past 16 loops, keep going

	ld a, h
	or l
	jr nz, .haveHeal
	inc l                           ; heal at least 1 HP; the maxHP cap below stops it overhealing
.haveHeal
	push hl                         ; stash heal amount
	pop bc                          ; bc = heal amount
	pop de                          ; de = maxHP
	pop hl                          ; hl = &MON_HP

	; skip fainted pokemon — don't heal if both HP bytes are zero
	ld a, [hl]                      ; HP high byte
	inc hl                          ; hl = HP low address
	or [hl]                         ; nonzero if alive
	jr z, .skipFainted
	ld a, [hl]                      ; current HP low
	add c                           ; + heal amount low
	ld c, a
	dec hl
	ld a, [hl]                      ; current HP high
	adc b                           ; + heal amount high (+ carry)
	ld b, a                         ; bc = new HP

	; cap bc (new HP) at de (maxHP)
	ld a, b
	cp d
	jr c, .noCap
	jr nz, .cap
	ld a, c
	cp e
	jr c, .noCap
.cap
	ld b, d
	ld c, e
.noCap
	ld a, b
	ld [hl], a                      ; write back HP high
	inc hl
	ld a, c
	ld [hl], a                      ; write back HP low

	ld de, PARTYMON_STRUCT_LENGTH - 1
	add hl, de                      ; hl = next mon's &MON_HP
	ld d, h
	ld e, l                         ; de = next mon's &MON_HP
	pop hl                          ; hl = species-list pointer
	jr .healLoop

.skipFainted
	; hl = HP low of fainted mon; advance de to next mon without healing
	ld de, PARTYMON_STRUCT_LENGTH - 1
	add hl, de
	ld d, h
	ld e, l
	pop hl
	jr .healLoop

.done
	ret

LeftoversDescriptionText:
	text_far _LeftoversDescriptionText
	text_end

; ============================================================
; ItemUseKODefiance
; KO_DEFIANCE is a key item: using it from the bag just shows a description.
; The actual revival happens in TryKODefiance, called from the battle engine.
; ============================================================
ItemUseKODefiance:
	ld hl, KODefianceDescriptionText
	jp PrintText

KODefianceDescriptionText:
	text_far _KODefianceDescriptionText
	text_end

; ============================================================
; ItemUseExpAll
; EXP_ALL is a key item: using it from the bag shows a description.
; The actual effect is applied in GainExperience when active.
; ============================================================
;ItemUseExpAll:
;	ld hl, ExpAllDescriptionText
;	jp PrintText
;
;ExpAllDescriptionText:
;	text_far _ExpAllDescriptionText
;	text_end

; ============================================================
; ItemUsePPTonic
; PP_TONIC is a key item: using it from the bag just shows a description.
; The actual restoration happens in PPTonicRecovery, called from EndOfBattle.
; ============================================================
ItemUsePPTonic:
	ld hl, PPTonicDescriptionText
	jp PrintText

ItemUseShinyCharm::
	ld hl, ShinyCharmDescriptionText
	jp PrintText

ShinyCharmDescriptionText:
	text_far _ShinyCharmDescriptionText
	text_end

ItemUseAmuletCoin::
	ld hl, AmuletCoinDescriptionText
	jp PrintText

AmuletCoinDescriptionText:
	text_far _AmuletCoinDescriptionText
	text_end

ItemUseTurnRewind::
	ld hl, TurnRewindDescriptionText
	jp PrintText

TurnRewindDescriptionText:
	text_far _TurnRewindDescriptionText
	text_end

ItemUseRareScope::
	ld hl, RareScopeDescriptionText
	jp PrintText

RareScopeDescriptionText:
	text_far _RareScopeDescriptionText
	text_end

ItemUseRareLens::
	ld hl, RareLensDescriptionText
	jp PrintText

RareLensDescriptionText:
	text_far _RareLensDescriptionText
	text_end

ItemUseDVBooster::
	ld hl, DVBoosterDescriptionText
	jp PrintText

DVBoosterDescriptionText:
	text_far _DVBoosterDescriptionText
	text_end

ItemUseStatBooster::
	ld hl, StatBoosterDescriptionText
	jp PrintText

StatBoosterDescriptionText:
	text_far _StatBoosterDescriptionText
	text_end

; ============================================================
; DOOR_DICE / MON_DICE / ITEM_DICE (see KEY_ITEM_EFFECTS_PLAN_PC.md §3f-3h).
; Full logic lives in custom_functions/dice_items.asm ("rogue" bank), not
; here - every reroll action these items trigger already lives in that bank,
; and this bank ("bank3") had no room left for the inline version (a
; "Section bank3 grew too big" link error). These are thin farcall stubs.
; ============================================================

ItemUseDoorDice::
	farcall RogueItemUseDoorDice
	ret

ItemUseMonDice::
	farcall RogueItemUseMonDice
	ret

ItemUseItemDice::
	farcall RogueItemUseItemDice
	ret

; Read-only status check: reports which CARTRIDGE is installed. Swapping is
; done at the PC (engine/menus/players_pc.asm), so the bag never changes it.
; Logic lives in custom_functions/element_boy.asm ("rogue" bank), same as
; the dice items above and for the same reason: this bank has no room.
ItemUseElementBoy::
	farcall RogueElementBoyShowEquipped
	ret

; ============================================================
; PPTonicRecovery
; Restores maxPP / (16 - wRestorePPItemLevel) PP to every move of every party
; mon, capped at that move's max PP (base PP plus PP Up bonus). Level 0 = 1/16
; of max PP, 15 = 1/1 (full restore). Incrementing wRestorePPItemLevel
; "upgrades" the item without touching this routine.
; Called from EndOfBattle if the player has PP_TONIC in their bag.
; ============================================================
PPTonicRecovery::
	ld a, [wPartyCount]
	ld [wPPTonicMonsLeft], a        ; mons remaining

	ld hl, wPartyMon1Moves
.monLoop
	ld a, NUM_MOVES
	ld [wPPTonicMovesLeft], a       ; moves remaining for this mon
.moveLoop
	ld a, [hl]                      ; move id
	and a                           ; confirm not 0
	jr z, .nextMove                 ; jump if 0

	push hl                         ; save move-id ptr
	dec a                           ; a = move index (0-based)
	ld hl, Moves                    ; table with move data
	ld bc, MOVE_LENGTH
	call AddNTimes
	ld de, wMoveData
	ld a, BANK(Moves)
	call FarCopyData                ; wMoveData = this move's data 

	pop hl                          ; hl = move-id ptr
	push hl                         ; keep for the write-back below
	ld bc, MON_PP - MON_MOVES
	add hl, bc                      ; hl = pp byte addr
	ld a, [hl]
	and PP_UP_MASK
	ld b, a                         ; b = ppup bits, isolated
	ld a, [wMoveData + MOVE_PP]
	or b
	ld [wMoveData + MOVE_PP + 1], a ; (ppup bits | base pp)
	xor a
	ld [wUsingPPUp], a
	ld de, wMoveData + MOVE_PP
	ld hl, wMoveData + MOVE_PP + 1
	call AddBonusPP                 ; [hl] += bonus per PP Up, once per PP Up
	ld a, [hl]
	and PP_MASK
	ld d, a                          ; d = max PP

	; restore = max PP / (16 - wRestorePPItemLevel)
	xor a
	ldh [hDividend], a
	ldh [hDividend + 1], a
	ldh [hDividend + 2], a
	ld a, d
	ldh [hDividend + 3], a
	ld a, [wRestorePPItemLevel]
	ld e, a
	ld a, 16
	sub e
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hQuotient + 3]            ; a = restore amount

	pop hl                            ; hl = move-id ptr
	push hl
	ld bc, MON_PP - MON_MOVES
	add hl, bc                        ; hl = pp byte addr
	ld b, a                           ; b = restore amount
	ld a, [hl]
	ld c, a
	and PP_UP_MASK
	ld e, a                           ; e = ppup bits

	; restore at least 1 PP if the division rounded down to 0 and the move
	; isn't already at max PP
	ld a, c
	and PP_MASK                       ; a = current PP
	cp d
	jr nc, .skipMinPP                  ; already at (or above) max PP
	ld a, b
	and a
	jr nz, .skipMinPP                  ; restore amount already nonzero
	ld b, 1
.skipMinPP

	ld a, c
	and PP_MASK
	add b                              ; current PP + restore
	cp d
	jr c, .noCapPP
	ld a, d                            ; cap at max PP
.noCapPP
	or e
	ld [hl], a

	pop hl                             ; hl = move-id ptr

.nextMove
	inc hl
	ld a, [wPPTonicMovesLeft]
	dec a
	ld [wPPTonicMovesLeft], a
	jr nz, .moveLoop

	ld bc, PARTYMON_STRUCT_LENGTH - NUM_MOVES
	add hl, bc                         ; hl = next mon's MON_MOVES
	ld a, [wPPTonicMonsLeft]
	dec a
	ld [wPPTonicMonsLeft], a
	jp nz, .monLoop

	ret

PPTonicDescriptionText:
	text_far _PPTonicDescriptionText
	text_end

; checks if an item is a key item
; INPUT:
; [wCurItem] = item ID
; OUTPUT:
; [wIsKeyItem] = result
; 00: item is not key item
; 01: item is key item
IsKeyItem_::
	ld a, $01
	ld [wIsKeyItem], a
	ld a, [wCurItem]
	cp LEFTOVERS ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; LEFTOVERS is a key item: can't be tossed, heals the party after battles
	cp PP_TONIC ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; PP_TONIC is a key item: can't be tossed, restores PP after battles
	cp KO_DEFIANCE ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; KO_DEFIANCE is a key item: can't be tossed, revives your last mon once
	cp SHINY_CHARM ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; SHINY_CHARM is a key item: can't be tossed
	cp AMULET_COIN ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; AMULET_COIN is a key item: can't be tossed
	cp TURN_REWIND ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; TURN_REWIND is a key item: can't be tossed
	cp RARE_SCOPE ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; RARE_SCOPE is a key item: can't be tossed
	cp RARE_LENS ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; RARE_LENS is a key item: can't be tossed
	cp DV_BOOSTER ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; DV_BOOSTER is a key item: can't be tossed
	cp STAT_BOOSTER ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; STAT_BOOSTER is a key item: can't be tossed
	cp DOOR_DICE ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; DOOR_DICE is a key item: can't be tossed
	cp MON_DICE ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; MON_DICE is a key item: can't be tossed
	cp ITEM_DICE ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; ITEM_DICE is a key item: can't be tossed
	cp ELEMENT_BOY ; outside KeyItemFlags' range (added after the elevator floors)
	ret z ; ELEMENT_BOY is a key item: can't be tossed
.notLeftovers
	cp MIST_STONE ; outside KeyItemFlags' range, but it is a consumable stat item
	jr z, .notKeyItem
	cp PEARL ; outside KeyItemFlags' range (added after the elevator floors)
	jr nz, .notPearl
.notKeyItem
	xor a
	ld [wIsKeyItem], a
	ret
.notPearl
	; Anything past KeyItemFlags' range that the explicit list above did not
	; claim is an ordinary item. The flag test below copies 15 bytes, and bytes
	; past the table are code, so SUN/DUSK/ICE STONE and M.GENE/M.TOME used to
	; read layout-dependent garbage bits (DUSK, ICE and M.TOME came out "key").
	; Also covers TMs/HMs, since HM01 > NUM_ITEMS.
	cp NUM_ITEMS + 1
	jr nc, .checkIfItemIsHM
; if the item is not an HM or TM
	push af
	ld hl, KeyItemFlags
	ld de, wBuffer
	ld bc, 15 ; only 11 bytes are actually used
	ASSERT 15 >= (NUM_ITEMS + 7) / 8
	call CopyData
	pop af
	dec a
	ld c, a
	ld hl, wBuffer
	ld b, FLAG_TEST
	predef FlagActionPredef
	ld a, c
	and a
	ret nz
.checkIfItemIsHM
	; TMs and HMs share ordinary machine-item classification.
	xor a
	ld [wIsKeyItem], a
	ret

INCLUDE "data/items/key_items.asm"

; store the new mon in the first slot, shifting all existing box data down
SendNewMonToBox:
	ld de, wBoxCount
	ld a, [de]
	inc a
	ld [de], a

	ld a, [wCurPartySpecies]
	ld [wCurSpecies], a
	ld c, a
.shiftSpeciesLoop
	inc de
	ld a, [de]
	ld b, a
	ld a, c
	ld c, b
	ld [de], a
	cp -1
	jr nz, .shiftSpeciesLoop

	; Phase 2R: publish the pending form so this boxed mon is built from the
	; FORM's base stats, not its base species'.
	ld a, [wSpawnForm]
	ld [wFormContextForm], a
	ld a, [wCurSpecies]
	ld [wFormContextSpecies], a
	call GetMonHeader
	ld hl, wBoxMonOT
	ld bc, NAME_LENGTH
	ld a, [wBoxCount]
	dec a
	jr z, .skipOTshift ; if the box was empty, there is nothing to shift

	dec a
	call AddNTimes
	push hl
	ld bc, NAME_LENGTH
	add hl, bc
	ld d, h
	ld e, l
	pop hl
	ld a, [wBoxCount]
	dec a
	ld b, a
.shiftMonOTLoop
	push bc
	push hl
	ld bc, NAME_LENGTH
	call CopyData
	pop hl
	ld d, h
	ld e, l
	ld bc, -NAME_LENGTH
	add hl, bc
	pop bc
	dec b
	jr nz, .shiftMonOTLoop

.skipOTshift
	ld hl, wPlayerName
	ld de, wBoxMon1OT
	ld bc, NAME_LENGTH
	call CopyData

	ld a, [wBoxCount]
	dec a
	jr z, .skipNickShift

	ld hl, wBoxMonNicks
	ld bc, NAME_LENGTH
	dec a
	call AddNTimes
	push hl
	ld bc, NAME_LENGTH
	add hl, bc
	ld d, h
	ld e, l
	pop hl
	ld a, [wBoxCount]
	dec a
	ld b, a
.shiftNickLoop
	push bc
	push hl
	ld bc, NAME_LENGTH
	call CopyData
	pop hl
	ld d, h
	ld e, l
	ld bc, -NAME_LENGTH
	add hl, bc
	pop bc
	dec b
	jr nz, .shiftNickLoop

.skipNickShift
	ld hl, wBoxMon1Nick
	ld a, NAME_MON_SCREEN
	ld [wNamingScreenType], a
	; Phase 2R: and again for the NAME, which AskName bakes into wBoxMonNicks
	; once and for good. Republished because GetMonHeader above consumed it.
	ld a, [wSpawnForm]
	ld [wFormContextForm], a
	ld a, [wCurPartySpecies]
	ld [wFormContextSpecies], a
	predef AskName

	ld a, [wBoxCount]
	dec a
	jr z, .skipMonDataShift

	ld hl, wBoxMons
	ld bc, BOXMON_STRUCT_LENGTH
	dec a
	call AddNTimes
	push hl
	ld bc, BOXMON_STRUCT_LENGTH
	add hl, bc
	ld d, h
	ld e, l
	pop hl
	ld a, [wBoxCount]
	dec a
	ld b, a
.shiftMonDataLoop
	push bc
	push hl
	ld bc, BOXMON_STRUCT_LENGTH
	call CopyData
	pop hl
	ld d, h
	ld e, l
	ld bc, -BOXMON_STRUCT_LENGTH
	add hl, bc
	pop bc
	dec b
	jr nz, .shiftMonDataLoop

.skipMonDataShift
; Phase 2R: fold the pending form into wEnemyMon's flag byte BEFORE the copy
; below. That copy spans MON_CATCH_RATE (it runs species..moves), so this is what
; makes the form stick to the boxed mon and survive withdrawal - box mons do not
; store stats, so a withdrawn form recalculates from its own base stats for free.
;
; b is free here: the shift loop above has finished with it and bc is reloaded
; for the CopyData two lines down.
	ld a, [wSpawnForm]
	and NUM_FORM_SLOTS
	rrca                      ; 0-3 -> bits 5-6
	rrca
	rrca
	ld b, a
	ld a, [wEnemyMonCatchRate]
	or b
	ld [wEnemyMonCatchRate], a
	ld a, [wEnemyMonLevel]
	ld [wEnemyMonBoxLevel], a
	ld hl, wEnemyMon
	ld de, wBoxMon1
	ld bc, wEnemyMonDVs - wEnemyMon
	call CopyData
	ld hl, wPlayerID
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
	inc de
	push de
	ld a, [wCurEnemyLevel]
	ld d, a
	callfar CalcExperience
	pop de
	ldh a, [hExperience]
	ld [de], a
	inc de
	ldh a, [hExperience + 1]
	ld [de], a
	inc de
	ldh a, [hExperience + 2]
	ld [de], a
	inc de
	xor a
	ld b, NUM_STATS * 2
.statLoop
	ld [de], a
	inc de
	dec b
	jr nz, .statLoop

	ld hl, wEnemyMonDVs
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hli]
	ld [de], a
	ld hl, wEnemyMonPP
	ld b, NUM_MOVES
.movePPLoop
	ld a, [hli]
	inc de
	ld [de], a
	dec b
	jr nz, .movePPLoop
	; This routine front-inserts the new mon at current-box slot 0. Keep
	; location-owned bridge effects attached to the existing records as they
	; shift one slot toward the tail.
	farcall BridgeTrackSendNewMonToBox
; Phase 2R: consume the spawn request, same contract as _AddPartyMon's .done.
; Leaving it set would give the form to the next mon created as well.
	xor a
	ld [wSpawnForm], a
	ld [wSpawnDVSlot], a ; same contract (reward offer DVs)
	ld [wSpawnShiny], a
	ret

; checks if the tile in front of the player is a shore or water tile
; used for surfing and fishing
; unsets carry if it is, sets carry if not
IsNextTileShoreOrWater:
	ld a, [wCurMapTileset]
	ld hl, WaterTilesets
	ld de, 1
	call IsInArray
	jr nc, .notShoreOrWater
	ld a, [wCurMapTileset]
	cp SHIP_PORT ; Vermilion Dock tileset
	ld a, [wTileInFrontOfPlayer] ; tile in front of player
	jr z, .skipShoreTiles ; if it's the Vermilion Dock tileset
	cp $48 ; eastern shore tile in Safari Zone
	jr z, .shoreOrWater
	cp $32 ; usual eastern shore tile
	jr z, .shoreOrWater
.skipShoreTiles
	cp $14 ; water tile
	jr z, .shoreOrWater
.notShoreOrWater
	scf
	ret
.shoreOrWater
	and a
	ret

INCLUDE "data/tilesets/water_tilesets.asm"

ReadSuperRodData:
; return e = 2 if no fish on this map
; return e = 1 if a bite, bc = level,species
; return e = 0 if no bite
	ldh a, [hCurMap]
	ld de, 3 ; each fishing group is three bytes wide
	ld hl, SuperRodData
	call IsInArray
	jr c, .ReadFishingGroup
	ld e, $2 ; $2 if no fishing groups found
	ret

.ReadFishingGroup
; hl points to the fishing group entry in the index
	inc hl ; skip map id

	; read fishing group address
	ld a, [hli]
	ld h, [hl]
	ld l, a

	ld b, [hl] ; how many mons in group
	inc hl ; point to data
	ld e, $0 ; no bite yet

.RandomLoop
	call Random
	srl a
	ret c ; 50% chance of no battle

	and %11 ; 2-bit random number
	cp b
	jr nc, .RandomLoop ; if a is greater than the number of mons, regenerate

	; get the mon
	add a
	ld c, a
	ld b, $0
	add hl, bc
	ld b, [hl] ; level
	inc hl
	ld c, [hl] ; species
	ld e, $1 ; $1 if there's a bite
	ret

INCLUDE "data/wild/super_rod.asm"

; reloads map view and processes sprite data
; for items that cause the overworld to be displayed
ItemUseReloadOverworldData:
	call LoadCurrentMapView
    
    ;GBCNote - for enhanced GBC color
;makes it so that the vBGMap1 space gets updated for the side menu going away
	call DelayFrame
	callfar MakeAndTransferOverworldBGMapAttributes_OpenText
    
	jp UpdateSprites

; creates a list at wBuffer of maps where the mon in [wPokedexNum] can be found.
; this is used by the pokedex to display locations the mon can be found on the map.
FindWildLocationsOfMon:
	ld hl, WildDataPointers
	ld de, wBuffer
	ld c, $0
.loop
	inc hl
	ld a, [hld]
	inc a
	jr z, .done
	push hl
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld a, [hli]
	and a
	call nz, CheckMapForMon ; land
	ld a, [hli]
	and a
	call nz, CheckMapForMon ; water
	pop hl
	inc hl
	inc hl
	inc c
	jr .loop
.done
	ld a, $ff ; list terminator
	ld [de], a
	ret

CheckMapForMon:
	inc hl
	ld b, NUM_WILDMONS
.loop
	ld a, [wPokedexNum]
	cp [hl]
	jr nz, .nextEntry
	ld a, c
	ld [de], a
	inc de
.nextEntry
	inc hl
	inc hl
	dec b
	jr nz, .loop
	dec hl
	ret
