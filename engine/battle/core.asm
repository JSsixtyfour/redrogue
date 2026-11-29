BattleCore:

INCLUDE "data/battle/residual_effects_1.asm"
INCLUDE "data/battle/set_damage_effects.asm"
INCLUDE "data/battle/residual_effects_2.asm"
INCLUDE "data/battle/always_happen_effects.asm"
INCLUDE "data/battle/special_effects.asm"

SlidePlayerAndEnemySilhouettesOnScreen:
	call LoadPlayerBackPic
	ld a, MESSAGE_BOX ; the usual text box at the bottom of the screen
	ld [wTextBoxID], a
	call DisplayTextBoxID
	hlcoord 1, 5
	lb bc, 3, 7
	call ClearScreenArea
	call DisableLCD
	call LoadFontTilePatterns
	call LoadHudAndHpBarAndStatusTilePatterns
	ld hl, vBGMap0
	ld bc, TILEMAP_AREA
.clearBackgroundLoop
	ld a, ' '
	ld [hli], a
	dec bc
	ld a, b
	or c
	jr nz, .clearBackgroundLoop
; copy the work RAM tile map to VRAM
	hlcoord 0, 0
	ld de, vBGMap0
	ld b, SCREEN_HEIGHT
.copyRowLoop
	ld c, SCREEN_WIDTH
.copyColumnLoop
	ld a, [hli]
	ld [de], a
	inc e
	dec c
	jr nz, .copyColumnLoop
	ld a, 12 ; number of off screen tiles to the right of screen in VRAM
	add e ; skip the off screen tiles
	ld e, a
	jr nc, .noCarry
	inc d
.noCarry
	dec b
	jr nz, .copyRowLoop
	call EnableLCD
	ld a, $90
	ldh [hWY], a
	ldh [rWY], a
	xor a
	ldh [hTileAnimations], a
	ldh [hSCY], a
	dec a
	ldh [hUpdateSpritesEnabled], a
	call Delay3
	xor a
	ldh [hAutoBGTransferEnabled], a
	ld b, $70
	ld c, $90
	ld a, c
	ldh [hSCX], a
	call DelayFrame
	ld a, %11100100 ; inverted palette for silhouette effect
	ldh [rBGP], a
	ldh [rOBP0], a
	ldh [rOBP1], a
    call UpdateGBCPal_OBP0
	call UpdateGBCPal_OBP1
.slideSilhouettesLoop ; slide silhouettes of the player's pic and the enemy's pic onto the screen
	ld h, b
	ld l, $40
	call SetScrollXForSlidingPlayerBodyLeft ; begin background scrolling on line $40
	inc b
	inc b
	ld h, $0
	ld l, $60
	call SetScrollXForSlidingPlayerBodyLeft ; end background scrolling on line $60
    
    ;gbcnote - update BGP here so screen isn't revealed when scrolling is out of place
	push af
	ld a, b
	cp $72
	call z, UpdateGBCPal_BGP
	pop af
    
	call SlidePlayerHeadLeft
	ld a, c
	ldh [hSCX], a
	dec c
	dec c
	jr nz, .slideSilhouettesLoop
	ld a, $1
	ldh [hAutoBGTransferEnabled], a
	ld a, $31
	ldh [hStartTileID], a
	hlcoord 1, 5
	predef CopyUncompressedPicToTilemap
	xor a
	ldh [hWY], a
	ldh [rWY], a
	inc a
	ldh [hAutoBGTransferEnabled], a
	call Delay3
	ld b, SET_PAL_BATTLE
	call RunPaletteCommand
	call HideSprites
	jpfar PrintBeginningBattleText

; when a battle is starting, silhouettes of the player's pic and the enemy's pic are slid onto the screen
; the lower of the player's pic (his body) is part of the background, but his head is a sprite
; the reason for this is that it shares Y coordinates with the lower part of the enemy pic, so background scrolling wouldn't work for both pics
; instead, the enemy pic is part of the background and uses the scroll register, while the player's head is a sprite and is slid by changing its X coordinates in a loop
SlidePlayerHeadLeft:
	push bc
	ld hl, wShadowOAMSprite00XCoord
	ld c, 7 * 3 ; number of OAM entries
	ld de, OBJ_SIZE
.loop
	dec [hl] ; decrement X
	dec [hl] ; decrement X
	add hl, de ; next OAM entry
	dec c
	jr nz, .loop
	pop bc
	ret

SetScrollXForSlidingPlayerBodyLeft:
	ldh a, [rLY]
	cp l
	jr nz, SetScrollXForSlidingPlayerBodyLeft
	ld a, h
	ldh [rSCX], a
.loop
	ldh a, [rLY]
	cp h
	jr z, .loop
	ret

StartBattle:
	; CHALLENGE_TURN_LIMIT init lives in custom_functions/witch_battle_effects.asm
	farcall WitchInitTurnLimit
	xor a
	ld [wPartyGainExpFlags], a
	ld [wPartyFoughtCurrentEnemyFlags], a
	ld [wActionResultOrTookBattleTurn], a
	inc a
	ld [wFirstMonsNotOutYet], a
	ld hl, wEnemyMon1HP
	ld bc, PARTYMON_STRUCT_LENGTH - 1
	ld d, $3
.findFirstAliveEnemyMonLoop
	inc d
	ld a, [hli]
	or [hl]
	jr nz, .foundFirstAliveEnemyMon
	add hl, bc
	jr .findFirstAliveEnemyMonLoop
.foundFirstAliveEnemyMon
	ld a, d
	ld [wSerialExchangeNybbleReceiveData], a
	ldh a, [hIsInBattle]
	dec a ; is it a trainer battle?
	call nz, EnemySendOutFirstMon ; if it is a trainer battle, send out enemy mon
	ld c, 40
	call DelayFrames
	call SaveScreenTilesToBuffer1
.checkAnyPartyAlive
	call AnyPartyAlive
	ld a, d
	and a
	jp z, HandlePlayerBlackOut ; jump if no mon is alive
	call LoadScreenTilesFromBuffer1
	ld a, [wBattleType]
	and a ; is it a normal battle?
	jp z, .playerSendOutFirstMon ; if so, send out player mon
; safari zone battle
.displaySafariZoneBattleMenu
	call DisplayBattleMenu
	ret c ; return if the player ran from battle
	ld a, [wActionResultOrTookBattleTurn]
	and a ; was the item used successfully?
	jr z, .displaySafariZoneBattleMenu ; if not, display the menu again; XXX does this ever jump?
	ld a, [wNumSafariBalls]
	and a
	jr nz, .notOutOfSafariBalls
	call LoadScreenTilesFromBuffer1
	ld hl, .outOfSafariBallsText
	jp PrintText
.notOutOfSafariBalls
	callfar PrintSafariZoneBattleText
	ld a, [wEnemyMonSpeed + 1]
	add a
	ld b, a ; init b (which is later compared with random value) to (enemy speed % 256) * 2
	jp c, EnemyRan ; if (enemy speed % 256) > 127, the enemy runs
	ld a, [wSafariBaitFactor]
	and a ; is bait factor 0?
	jr z, .checkEscapeFactor
; bait factor is not 0
; divide b by 4 (making the mon less likely to run)
	srl b
	srl b
.checkEscapeFactor
	ld a, [wSafariEscapeFactor]
	and a ; is escape factor 0?
	jr z, .compareWithRandomValue
; escape factor is not 0
; multiply b by 2 (making the mon more likely to run)
	sla b
	jr nc, .compareWithRandomValue
; cap b at 255
	ld b, $ff
.compareWithRandomValue
	call Random
	cp b
	jr nc, .checkAnyPartyAlive
	jr EnemyRan ; if b was greater than the random value, the enemy runs

.outOfSafariBallsText
	text_far _OutOfSafariBallsText
	text_end

.playerSendOutFirstMon
	xor a
	ldh [hWhichPokemon], a
.findFirstAliveMonLoop
	call HasMonFainted
	jr nz, .foundFirstAliveMon
; fainted, go to the next one
	ld hl, hWhichPokemon
	inc [hl]
	jr .findFirstAliveMonLoop
.foundFirstAliveMon
	ldh a, [hWhichPokemon]
	ld [wPlayerMonNumber], a
	inc a
	ld hl, wPartySpecies - 1
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl] ; species
	ld [wCurPartySpecies], a
	ld [wBattleMonSpecies2], a
	call LoadScreenTilesFromBuffer1
	hlcoord 1, 5
	ld a, $9
	call SlideTrainerPicOffScreen
	call SaveScreenTilesToBuffer1
	ldh a, [hWhichPokemon]
	ld c, a
	ld b, FLAG_SET
	push bc
	ld hl, wPartyGainExpFlags
	predef FlagActionPredef
	ld hl, wPartyFoughtCurrentEnemyFlags
	pop bc
	predef FlagActionPredef
	call LoadBattleMonFromParty
	call LoadScreenTilesFromBuffer1
	call SendOutMon
	jr MainInBattleLoop

; wild mon or link battle enemy ran from battle
EnemyRan:
	call LoadScreenTilesFromBuffer1
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ld hl, WildRanText
	jr nz, .printText
; link battle
	xor a
	ld [wBattleResult], a
	ld hl, EnemyRanText
.printText
	call PrintText
	ld a, SFX_RUN
	call PlaySoundWaitForCurrent
	xor a
	ldh [hWhoseTurn], a
	jpfar AnimationSlideEnemyMonOff

WildRanText:
	text_far _WildRanText
	text_end

EnemyRanText:
	text_far _EnemyRanText
	text_end

MainInBattleLoop:
; Last round's damage is stale: Counter reflected it onto a mon that just switched in.
; A trapping move keeps it, since its continuation turns deal the same damage again.
	ld a, [wEnemyBattleStatus1]
	ld hl, wPlayerBattleStatus1
	or [hl]
	bit USING_TRAPPING_MOVE, a
	call z, ZeroLastDamage
	call ReadPlayerMonCurHPAndStatus
	ld hl, wBattleMonHP
	ld a, [hli]
	or [hl] ; is battle mon HP 0?
	jr nz, .mainLoopPlayerAlive
	call TryKODefiance
	jr z, .mainLoopPlayerAlive
	jp HandlePlayerMonFainted  ; if battle mon HP is 0 and defiance didn't save it, jump
.mainLoopPlayerAlive
	ld hl, wEnemyMonHP
	ld a, [hli]
	or [hl] ; is enemy mon HP 0?
	jp z, HandleEnemyMonFainted ; if enemy mon HP is 0, jump
	call SaveScreenTilesToBuffer1
	xor a
	ld [wFirstMonsNotOutYet], a
	ld a, [wPlayerBattleStatus2]
	and (1 << NEEDS_TO_RECHARGE) | (1 << USING_RAGE) ; check if the player is using Rage or needs to recharge
	jr nz, .selectEnemyMove
; the player is not using Rage and doesn't need to recharge
	ld hl, wEnemyBattleStatus1
	res FLINCHED, [hl] ; reset flinch bit
	ld hl, wPlayerBattleStatus1
	res FLINCHED, [hl] ; reset flinch bit
	ld a, [hl]
	and (1 << THRASHING_ABOUT) | (1 << CHARGING_UP) ; check if the player is thrashing about or charging for an attack
	jr nz, .selectEnemyMove ; if so, jump
; the player is neither thrashing about nor charging for an attack
; The enemy decides its turn now, from what the player can also see: a switch
; or item picked in the menu below cannot inform it (ai_turn_plan.asm).
	farcall AIPlanEnemyTurn
.battleMenu ; a cancelled move menu comes back here: the plan stands
	call DisplayBattleMenu ; show battle menu
	ret c ; return if player ran from battle
	ld a, [wEscapedFromBattle]
	and a
	ret nz ; return if pokedoll was used to escape from battle
	; A frozen mon still picks a move, as in Shin Pokemon Red: an enemy's Fire move can
	; thaw it before its turn, and it then acts on what is selected here. Skipping the
	; menu left the move 0 in a battle's first turn, which read before the move table,
	; as code, and crashed the battle. Staying frozen still ends the turn before any PP.
	ld a, [wBattleMonStatus]
	and SLP_MASK
	jr nz, .selectEnemyMove ; if so, jump
	ld a, [wPlayerBattleStatus1]
	and (1 << STORING_ENERGY) | (1 << USING_TRAPPING_MOVE) ; check player is using Bide or using a multi-turn attack like wrap
	jr nz, .selectEnemyMove ; if so, jump
	ld a, [wEnemyBattleStatus1]
	bit USING_TRAPPING_MOVE, a ; check if enemy is using a multi-turn attack like wrap
	jr z, .selectPlayerMove ; if not, jump
; enemy is using a multi-turn attack like wrap, so player is trapped and cannot execute a move
	ld a, CANNOT_MOVE
	ld [wPlayerSelectedMove], a
	jr .selectEnemyMove
.selectPlayerMove
	ld a, [wActionResultOrTookBattleTurn]
	and a ; has the player already used the turn (e.g. by using an item, trying to run or switching pokemon)
	jr nz, .selectEnemyMove
	ld [wMoveMenuType], a
	inc a
	ld [wAnimationID], a
	xor a
	ld [wMenuItemToSwap], a
	call MoveSelectionMenu
	push af
	call LoadScreenTilesFromBuffer1
	call DrawHUDsAndHPBars
	pop af
	jr nz, .battleMenu ; if the player didn't select a move, jump
.selectEnemyMove
	farcall BattleTurnCommitted ; Money Match turn count, then BridgeBeginRepeatAction
; TURN REWIND: snapshot at move-commit time, before this turn's outcome is
; resolved. Every path reaching this label (freely chosen, or forced by
; sleep/freeze/trapping/recharge) means "the player's action for this turn is
; locked in", which is exactly the seam the reduced-scope design needs - the
; state here is still "start of turn N", so restoring it during turn N+1's
; menu undoes turn N. Snapshotting at the TOP of MainInBattleLoop would not
; work: that loop is re-entered mid-turn when move selection is cancelled.
; No-ops internally if the item isn't active. See
; KEY_ITEM_EFFECTS_PLAN_PC.md §5 and custom_functions/turn_rewind.asm.
	farcall TurnRewindSnapshot
; The enemy's move (unless planned before the menu), then its trainer switch or
; item, which goes before every move, as in Gen 2.
	farcall AICommitEnemyTurn ; carry = the enemy spent its turn on it
	jp c, .AIActionUsedEnemyFirst
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .noLinkBattle
; link battle
	ld a, [wSerialExchangeNybbleReceiveData]
	cp LINKBATTLE_RUN
	jp z, EnemyRan
	cp LINKBATTLE_STRUGGLE
	jr z, .noLinkBattle
	cp LINKBATTLE_NO_ACTION
	jr z, .noLinkBattle
	sub 4
	jr c, .noLinkBattle
; the link battle enemy has switched mons
	ld a, [wPlayerBattleStatus1]
	bit USING_TRAPPING_MOVE, a ; check if using multi-turn move like Wrap
	jr z, .specialMoveNotUsed
	ld a, [wPlayerMoveListIndex]
	ld hl, wBattleMonMoves
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	cp METRONOME ; a MIRROR MOVE check is missing, might lead to a desync in link battles
	             ; when combined with multi-turn moves
	jr nz, .specialMoveNotUsed
	ld [wPlayerSelectedMove], a
.specialMoveNotUsed
	callfar SwitchEnemyMon
.noLinkBattle
	ld a, [wPlayerSelectedMove]
	cp QUICK_ATTACK
	jr nz, .playerDidNotUseQuickAttack
	ld a, [wEnemySelectedMove]
	cp QUICK_ATTACK
	jr z, .compareSpeed  ; if both used Quick Attack
	jp .playerMovesFirst ; if player used Quick Attack and enemy didn't
.playerDidNotUseQuickAttack
	ld a, [wEnemySelectedMove]
	cp QUICK_ATTACK
	jr z, .enemyMovesFirst ; if enemy used Quick Attack and player didn't
	ld a, [wPlayerSelectedMove]
	cp COUNTER
	jr nz, .playerDidNotUseCounter
	ld a, [wEnemySelectedMove]
	cp COUNTER
	jr z, .compareSpeed ; if both used Counter
	jr .enemyMovesFirst ; if player used Counter and enemy didn't
.playerDidNotUseCounter
	ld a, [wEnemySelectedMove]
	cp COUNTER
	jp z, .playerMovesFirst ; if enemy used Counter and player didn't
	; Bridge special Nidoran female line: 25% Quick-Claw-style priority.
	; Ordinary Quick Attack and Counter priority above always takes precedence.
	farcall BridgeTryQuickClaw
	jp c, .playerMovesFirst
.compareSpeed
	ld de, wBattleMonSpeed ; player speed value
	ld hl, wEnemyMonSpeed ; enemy speed value
	ld c, $2
	call StringCmp ; compare speed values
	jr z, .speedEqual
	jp nc, .playerMovesFirst ; if player is faster
	jr .enemyMovesFirst ; if enemy is faster
.speedEqual ; 50/50 chance for both players
	ldh a, [hSerialConnectionStatus]
	cp USING_INTERNAL_CLOCK
	jr z, .invertOutcome
	call BattleRandom
	cp 50 percent + 1
	jp c, .playerMovesFirst
	jr .enemyMovesFirst
.invertOutcome
	call BattleRandom
	cp 50 percent + 1
	jp nc, .playerMovesFirst ; else fall through: enemy first
.enemyMovesFirst
	ld a, $1
	ldh [hWhoseTurn], a
	call ExecuteEnemyMove
	ld a, [wEscapedFromBattle]
	and a ; was Teleport, Roar, or Whirlwind used to escape from battle?
	ret nz ; if so, return
	ld a, b
	and a
	jr nz, .AIActionUsedEnemyFirst
	call TryKODefiance
	jr z, .AIActionUsedEnemyFirst
	jp HandlePlayerMonFainted
.AIActionUsedEnemyFirst
	call HandlePoisonBurnLeechSeed
	jp z, HandleEnemyMonFainted
	call DrawHUDsAndHPBars
	ld hl, wPlayerBattleStatus2 ; the enemy has acted, so the player moves second
	set MOVING_SECOND, [hl]     ; (cleared each round by BattleRoundStartFixups)
	call ExecutePlayerMove
	ld a, [wEscapedFromBattle]
	and a ; was Teleport, Roar, or Whirlwind used to escape from battle?
	ret nz ; if so, return
; The witch's post-move penalties (recoil 12/16/17, same-move 14) run BEFORE the
; enemy-faint check, so a killing blow still costs you - which is how vanilla
; recoil already behaves, since RecoilEffect_ fires inside move execution. The
; enemy faint keeps priority afterwards, also matching vanilla: if both sides go
; down, HandleEnemyMonFainted is the one that copes with a dead player mon
; (it calls ChooseNextMon, or blacks out via AnyPartyAlive/TryKODefiance).
	ld a, b
	and a
	push af ; Z = the enemy fainted to this move
	farcall HandlePostPlayerMoveWitchEffects ; Z = the penalty took our mon to 0
	jr nz, .enemyFirstRecoilAlive
	call TryKODefiance
	jr z, .enemyFirstRecoilAlive
	pop af
	jp z, HandleEnemyMonFainted
	jp HandlePlayerMonFainted
.enemyFirstRecoilAlive
	pop af
	jp z, HandleEnemyMonFainted
	call HandlePoisonBurnLeechSeed
	jr nz, .enemyFirstPoisonPlayerAlive
	call TryKODefiance
	jr z, .enemyFirstPoisonPlayerAlive
	jp HandlePlayerMonFainted
.enemyFirstPoisonPlayerAlive
	call DrawHUDsAndHPBars
	call CheckNumAttacksLeft
	farcall HandleTurnLimitDrain
	jr nz, .enemyFirstNoTurnLimitFaint
	call TryKODefiance
	jr z, .enemyFirstNoTurnLimitFaint
	jp HandlePlayerMonFainted
.enemyFirstNoTurnLimitFaint
	jp MainInBattleLoop
.playerMovesFirst
	call ExecutePlayerMove
	ld a, [wEscapedFromBattle]
	and a ; was Teleport, Roar, or Whirlwind used to escape from battle?
	ret nz ; if so, return
; Same restructure as the enemy-first path above - see the note there.
	ld a, b
	and a
	push af ; Z = the enemy fainted to this move
	farcall HandlePostPlayerMoveWitchEffects ; Z = the penalty took our mon to 0
	jr nz, .playerFirstRecoilAlive
	call TryKODefiance
	jr z, .playerFirstRecoilAlive
	pop af
	jp z, HandleEnemyMonFainted
	jp HandlePlayerMonFainted
.playerFirstRecoilAlive
	pop af
	jp z, HandleEnemyMonFainted
	call HandlePoisonBurnLeechSeed
	jr nz, .playerFirstPoisonPlayerAlive
	call TryKODefiance
	jr z, .playerFirstPoisonPlayerAlive
	jp HandlePlayerMonFainted
.playerFirstPoisonPlayerAlive
	call DrawHUDsAndHPBars
	ld a, $1
	ldh [hWhoseTurn], a
	ld hl, wEnemyBattleStatus2 ; the player has acted, so the enemy moves second
	set MOVING_SECOND, [hl]    ; (cleared each round by BattleRoundStartFixups)
	call ExecuteEnemyMove
	ld a, [wEscapedFromBattle]
	and a ; was Teleport, Roar, or Whirlwind used to escape from battle?
	ret nz ; if so, return
	ld a, b
	and a
	jr nz, .AIActionUsedPlayerFirst
	call TryKODefiance
	jr z, .AIActionUsedPlayerFirst
	jp HandlePlayerMonFainted
.AIActionUsedPlayerFirst
	call HandlePoisonBurnLeechSeed
	jp z, HandleEnemyMonFainted
	call DrawHUDsAndHPBars
	call CheckNumAttacksLeft
	farcall HandleTurnLimitDrain
	jr nz, .playerFirstNoTurnLimitFaint
	call TryKODefiance
	jr z, .playerFirstNoTurnLimitFaint
	jp HandlePlayerMonFainted
.playerFirstNoTurnLimitFaint
	jp MainInBattleLoop

HandlePoisonBurnLeechSeed:
	ld hl, wBattleMonHP
	ld de, wBattleMonStatus
	ldh a, [hWhoseTurn]
	and a
	jr z, .playersTurn
	ld hl, wEnemyMonHP
	ld de, wEnemyMonStatus
.playersTurn
	ld a, [de]
	and (1 << BRN) | (1 << PSN)
	jr z, .notBurnedOrPoisoned
	push hl
	ld hl, HurtByPoisonText
	ld a, [de]
	and 1 << BRN
	jr z, .poisoned
	ld hl, HurtByBurnText
.poisoned
	call PrintText
	xor a
	ld [wAnimationType], a
	ld a, BURN_PSN_ANIM
	call PlayMoveAnimation   ; play burn/poison animation
	pop hl
	call HandlePoisonBurnLeechSeed_DecreaseOwnHP
.notBurnedOrPoisoned
	ld de, wPlayerBattleStatus2
	ldh a, [hWhoseTurn]
	and a
	jr z, .playersTurn2
	ld de, wEnemyBattleStatus2
.playersTurn2
	ld a, [de]
	add a
	jr nc, .notLeechSeeded
	push hl
	ldh a, [hWhoseTurn]
	push af
	xor $1
	ldh [hWhoseTurn], a
	xor a
	ld [wAnimationType], a
	ld a, ABSORB
	call PlayMoveAnimation ; play leech seed animation (from opposing mon)
	pop af
	ldh [hWhoseTurn], a
	pop hl
	call HandlePoisonBurnLeechSeed_DecreaseOwnHP
	push hl
	ld d, b
	ld e, c
	farcall HandlePoisonBurnLeechSeed_IncreaseEnemyHP
	pop hl
	push hl
	ld hl, HurtByLeechSeedText
	call PrintText
	pop hl
.notLeechSeeded
	ld a, [hli]
	or [hl]
	ret nz          ; test if fainted
	call DrawHUDsAndHPBars
	ld c, 20
	call DelayFrames
	xor a
	ret

HurtByPoisonText:
	text_far _HurtByPoisonText
	text_end

HurtByBurnText:
	text_far _HurtByBurnText
	text_end

HurtByLeechSeedText:
	text_far _HurtByLeechSeedText
	text_end

; decreases the mon's current HP by 1/16 of the Max HP (multiplied by number of toxic ticks if active)
; note that the toxic ticks are considered even if the damage is not poison (hence the Leech Seed glitch)
; hl: HP pointer
; bc (out): total damage
HandlePoisonBurnLeechSeed_DecreaseOwnHP:
	push hl
	push hl
	ld bc, $e      ; skip to max HP
	add hl, bc
	ld a, [hli]    ; load max HP
	ld [wHPBarMaxHP+1], a
	ld b, a
	ld a, [hl]
	ld [wHPBarMaxHP], a
	ld c, a
	srl b
	rr c
	srl b
	rr c
	srl c
	srl c         ; c = max HP/16 (assumption: HP < 1024)
	ld a, c
	and a
	jr nz, .nonZeroDamage
	inc c         ; damage is at least 1
.nonZeroDamage
	ld hl, wPlayerBattleStatus3
	ld de, wPlayerToxicCounter
	ldh a, [hWhoseTurn]
	and a
	jr z, .playersTurn
	ld hl, wEnemyBattleStatus3
	ld de, wEnemyToxicCounter
.playersTurn
	bit BADLY_POISONED, [hl]
	jr z, .noToxic
	ld a, [de]    ; increment toxic counter
	inc a
	ld [de], a
	ld hl, 0
.toxicTicksLoop
	add hl, bc
	dec a
	jr nz, .toxicTicksLoop
	ld b, h       ; bc = damage * toxic counter
	ld c, l
.noToxic
	pop hl
	inc hl
	ld a, [hl]    ; subtract total damage from current HP
	ld [wHPBarOldHP], a
	sub c
	ld [hld], a
	ld [wHPBarNewHP], a
	ld a, [hl]
	ld [wHPBarOldHP+1], a
	sbc b
	ld [hl], a
	ld [wHPBarNewHP+1], a
	jr nc, .noOverkill
	xor a         ; overkill: zero HP
	ld [hli], a
	ld [hl], a
	ld [wHPBarNewHP], a
	ld [wHPBarNewHP+1], a
.noOverkill
	call UpdateCurMonHPBar
	pop hl
	ret

UpdateCurMonHPBar:
	hlcoord 10, 9    ; tile pointer to player HP bar
	ldh a, [hWhoseTurn]
	and a
	ld a, $1
	jr z, .playersTurn
	hlcoord 2, 2    ; tile pointer to enemy HP bar
	xor a
.playersTurn
	push bc
	ld [wHPBarType], a
	predef UpdateHPBar2
	pop bc
	ret

CheckNumAttacksLeft:
	ld a, [wPlayerNumAttacksLeft]
	and a
	jr nz, .checkEnemy
; player has 0 attacks left
	ld hl, wPlayerBattleStatus1
	res USING_TRAPPING_MOVE, [hl] ; player not using multi-turn attack like wrap any more
.checkEnemy
	ld a, [wEnemyNumAttacksLeft]
	and a
	ret nz
; enemy has 0 attacks left
	ld hl, wEnemyBattleStatus1
	res USING_TRAPPING_MOVE, [hl] ; enemy not using multi-turn attack like wrap any more
	ret

HandleEnemyMonFainted:
	xor a
	ld [wInHandlePlayerMonFainted], a
	call FaintEnemyPokemon
	call AnyPartyAlive
	ld a, d
	and a
	jr nz, .someoneAlive
	call TryKODefiance
	jp nz, HandlePlayerBlackOut ; if no party mons are alive (and defiance didn't save us), the player blacks out
.someoneAlive
	ld hl, wBattleMonHP
	ld a, [hli]
	or [hl] ; is battle mon HP zero?
	call nz, DrawPlayerHUDAndHPBar ; if battle mon HP is not zero, draw player HD and HP bar
	ldh a, [hIsInBattle]
	dec a
	ret z ; return if it's a wild battle
	call AnyEnemyPokemonAliveCheck
	jp z, TrainerBattleVictory
	ld hl, wBattleMonHP
	ld a, [hli]
	or [hl] ; does battle mon have 0 HP?
	jr nz, .skipReplacingBattleMon ; if not, skip replacing battle mon
	call DoUseNextMonDialogue ; this call is useless in a trainer battle. it shouldn't be here
	ret c
	call ChooseNextMon
.skipReplacingBattleMon
	ld a, $1
	ld [wActionResultOrTookBattleTurn], a
	call ReplaceFaintedEnemyMon
	jp z, EnemyRan
	xor a
	ld [wActionResultOrTookBattleTurn], a
	jp MainInBattleLoop

FaintEnemyPokemon:
	call ReadPlayerMonCurHPAndStatus
	ldh a, [hIsInBattle]
	dec a
	jr z, .wild
	ld a, [wEnemyMonPartyPos]
	ld hl, wEnemyMon1HP
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	xor a
	ld [hli], a
	ld [hl], a
.wild
	ld hl, wPlayerBattleStatus1
	res ATTACKING_MULTIPLE_TIMES, [hl]
; Bug. This only zeroes the high byte of the player's accumulated damage,
; setting the accumulated damage to itself mod 256 instead of 0 as was probably
; intended. That alone is problematic, but this mistake has another more severe
; effect. This function's counterpart for when the player mon faints,
; RemoveFaintedPlayerMon, zeroes both the high byte and the low byte. In a link
; battle, the other player's Game Boy will call that function in response to
; the enemy mon (the player mon from the other side's perspective) fainting,
; and the states of the two Game Boys will go out of sync unless the damage
; was congruent to 0 modulo 256.
	xor a
	ld [wPlayerBideAccumulatedDamage], a
	ld hl, wEnemyStatsToDouble ; clear enemy statuses
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], a
	ld [wEnemyDisabledMove], a
	ld [wEnemyDisabledMoveNumber], a
	ld [wEnemyMonMinimized], a
	ld hl, wPlayerUsedMove
	ld [hli], a
	ld [hl], a
	hlcoord 12, 5
	decoord 12, 6
	call SlideDownFaintedMonPic
	hlcoord 0, 0
	lb bc, 4, 11
	call ClearScreenArea
	ldh a, [hIsInBattle]
	dec a
	jr z, .wild_win
	call WaitForSoundToFinish
	ld bc, $00
	ld de, $80
	ld a, SFX_FAINT_FALL
	call PlayBattleSound
	call WaitForSoundToFinish
	ld a, SFX_FAINT_THUD
	call PlaySound
	call WaitForSoundToFinish
	jr .sfxplayed
.wild_win
	call EndLowHealthAlarm
	call AnyPartyAlive
	ld a, d
	and a
	jr z, .sfxplayed
	ld a, MUSIC_DEFEATED_WILD_MON
	call PlayBattleVictoryMusic
.sfxplayed
; bug: win sfx is played for wild battles before checking for player mon HP
; this can lead to odd scenarios where both player and enemy faint, as the win sfx plays yet the player never won the battle
	ld hl, wBattleMonHP
	ld a, [hli]
	or [hl]
	jr nz, .playermonnotfaint
	ld a, [wInHandlePlayerMonFainted]
	and a ; was this called by HandlePlayerMonFainted?
	jr nz, .playermonnotfaint ; if so, don't call RemoveFaintedPlayerMon twice
	call RemoveFaintedPlayerMon
.playermonnotfaint
	call AnyPartyAlive
	ld a, d
	and a
	ret z
	ld hl, EnemyMonFaintedText
	call PrintText
	call PrintEmptyString
	call SaveScreenTilesToBuffer1
	xor a
	ld [wBattleResult], a
	; EXP Share is an option now (wOptions3), not the EXP_ALL key item.
.expShareGate
	ld a, [wOptions3]
	bit BIT_EXP_SHARE, a
	jr nz, .expShare

; EXP Share off: the mons that fought get the full exp (no split between them)
	xor a
	ld [wBoostExpByExpAll], a
	callfar GainExperience
	jr .tryMidBattleEvo

; EXP Share on: an equal share. Every party mon, the fighter included, gets
; 68.75% of a KO in one pass (62.5% until 2026-10-10: Curve G, the L8 start and
; two fewer routes, BALANCE_FEEDBACK_PHASE0); the fighter gets no separate award of its own
; (BALANCE_PHASE5_PLAN.md C, chosen 2026-09-28 at 50%; raised to 62.5% on
; 2026-10-02, BALANCE_LEVEL_SPIKE.md: at 50% a rolled starter fell 5-7 levels
; behind every leader). Scale the values that determine exp gain: the enemy mon
; base stats are added to stat exp, and the base exp is the same span, so both
; are scaled together. 68.75% = half (rounding up) + an eighth + a sixteenth;
; at most 128 + 31 + 15 = 174, no overflow.
.expShare
	ld hl, wEnemyMonBaseStats
	ld b, NUM_STATS + 2
.expShareHalveLoop
	ld a, [hl]
	srl a
	ld c, a                    ; c = value >> 1
	ld a, [hl]
	sub c
	ld c, a                    ; c = value - value >> 1
	ld a, [hl]
	srl a
	srl a
	srl a                      ; value >> 3
	ld d, a
	srl a                      ; value >> 4
	add d
	add c
	ld [hli], a
	dec b
	jr nz, .expShareHalveLoop

; set the gain exp flag for every party member
	ld a, TRUE
	ld [wBoostExpByExpAll], a
	ld a, [wPartyCount]
	ld b, 0
.gainExpFlagsLoop
	scf
	rl b
	dec a
	jr nz, .gainExpFlagsLoop
	ld a, b
	ld [wPartyGainExpFlags], a
	callfar GainExperience
.tryMidBattleEvo
	farcall RogueTryMidBattleEvolution
	ret

EnemyMonFaintedText:
	text_far _EnemyMonFaintedText
	text_end

EndLowHealthAlarm:
; This function is called when the player has the won the battle. It turns off
; the low health alarm and prevents it from reactivating until the next battle.
	xor a
	ld [wLowHealthAlarm], a ; turn off low health alarm
	inc a
	ld [wLowHealthAlarmDisabled], a ; prevent it from reactivating
	ret

AnyEnemyPokemonAliveCheck:
	ld a, [wEnemyPartyCount]
	ld b, a
	xor a
	ld hl, wEnemyMon1HP
	ld de, PARTYMON_STRUCT_LENGTH
.nextPokemon
	or [hl]
	inc hl
	or [hl]
	dec hl
	add hl, de
	dec b
	jr nz, .nextPokemon
	and a
	ret

; stores whether enemy ran in Z flag
ReplaceFaintedEnemyMon:
	ld hl, wEnemyHPBarColor
	ld e, $30
	call GetBattleHealthBarColor
    
    ldpal a, SHADE_BLACK, SHADE_DARK, SHADE_LIGHT, SHADE_WHITE
	ld [rOBP0], a
	ld [rOBP1], a
	call UpdateGBCPal_OBP0
	call UpdateGBCPal_OBP1
    
	callfar DrawEnemyPokeballs
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .notLinkBattle
; link battle
	call LinkBattleExchangeData
	ld a, [wSerialExchangeNybbleReceiveData]
	cp LINKBATTLE_RUN
	ret z
	call LoadScreenTilesFromBuffer1
.notLinkBattle
	call EnemySendOut
	xor a
	ld [wEnemyMoveNum], a
	ld [wActionResultOrTookBattleTurn], a
	ld [wAILayer2Encouragement], a
	inc a ; reset Z flag
	ret

TrainerBattleVictory:
	; --- Phase 7e: procedural-map trainer victories are FREE -----------------
	; A trainer-class victory on a procedural map can only be a
	; stage-event NPC, and those must not advance the run: no wBattleCount, no
	; credits. They are a side encounter the player did not choose, and the
	; count drives enemy levels, AI tier and reward tiers for everything after.
	; A Jessie & James pair would otherwise have cost +2 on its own.
	;
	; THE OLD .wildAreaBossCredits BRANCH WAS DEAD CODE AND IS GONE. It tested
	; these same three maps and claimed the wild-area boss was "the only
	; trainer-class battle" on them. The boss is declared OW_POKEMON, so
	; EngageMapTrainer takes its .pokemon branch, wIsTrainerBattle stays 0, and
	; the fight runs through InitWildBattle with hIsInBattle = 1 - which both
	; call sites of this routine `ret z` on, well before here. So the branch
	; was unreachable from the day it was written, and wild-area bosses have
	; NEVER awarded credits. Removing it is what pays for this guard: the
	; restructure is a net ~10 bytes SMALLER in a bank with 33 free.
	; ⚠ If boss credits are actually wanted, they need a hook on the WILD
	; victory path; adding the branch back here cannot work.
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr z, .creditsDone
	cp PROCEDURAL_FOREST
	jr z, .creditsDone
	cp PROCEDURAL_FACILITY
	jr z, .creditsDone
	cp PROCEDURAL_CEMETERY_1
	jr z, .creditsDone
	cp PROCEDURAL_CEMETERY_2
	jr z, .creditsDone
	cp PROCEDURAL_CEMETERY_3
	jr z, .creditsDone
	cp PROCEDURAL_CEMETERY_4
	jr z, .creditsDone
	cp PROCEDURAL_FOREST_REST_HOUSE ; the Money Match gambler: part of the forest
	jr z, .creditsDone
	cp PROCEDURAL_FACILITY_SUBROOM  ; the Super Nerd: part of the Facility
	jr z, .creditsDone
	cp PROCEDURAL_CAVE_SUBROOM      ; its Gambler or Super Nerd: part of the cave
	jr z, .creditsDone
	farcall RecordMiniBossVictory
    ld hl, wBattleCount
    inc [hl]            ; increase battle count to have a measure of difficulty for future opponents
	; Credits award (see custom_functions/credit_award.asm): exactly one of the
	; two branches below fires per victory - gym leader, or the route's final
	; trainer (step FINAL_ROUTE_STEP in constants/round_constants.asm, the same
	; step GetRandRoster gives the level bonus). Mutually exclusive by
	; construction - gym trainers and anything else get no award.
	ld a, [wGymLeaderNo]
	and a
	; A gym leader's credits and ELEMENT BOY grant come after the prize money
	; (RogueGymLeaderVictory, below), so its announcement follows the
	; "defeated" and money boxes and sits just before the badge speech.
	jr nz, .creditsDone
.checkFifthTrainerCredits
	ld a, [wBattleCount]
.modLoop
	cp ROUND_BATTLES
	jr c, .gotRemainder
	sub ROUND_BATTLES
	jr .modLoop
.gotRemainder
	; The count was already incremented above, so the final route trainer
	; (FINAL_ROUTE_STEP, the one GetRandRoster gives the level bonus) reads one
	; higher here. Comparing against FINAL_ROUTE_STEP itself paid the trainer
	; BEFORE it (measured 2026-09-28, BALANCE_PHASE5_PLAN.md A2).
	cp FINAL_ROUTE_STEP + 1
	jr nz, .creditsDone
	farcall RogueAwardCredits2 ; a route: 2 (was 1 until 2026-10-10)
.creditsDone
	call EndLowHealthAlarm
	ld b, MUSIC_DEFEATED_GYM_LEADER
	ld a, [wGymLeaderNo]
	and a
	jr nz, .gymleader
	ld b, MUSIC_DEFEATED_TRAINER
.gymleader
	ld a, [wTrainerClass]
	cp RIVAL3 ; final battle against rival
	jr nz, .notrival
	ld b, MUSIC_DEFEATED_GYM_LEADER
	ld hl, wStatusFlags7
	set BIT_NO_MAP_MUSIC, [hl]
.notrival
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ld a, b
	call nz, PlayBattleVictoryMusic
	ld hl, TrainerDefeatedText
	call PrintText
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret z
	call ScrollTrainerPicAfterBattle
	ld c, 40
	call DelayFrames
	call PrintEndBattleText
; win money
	farcall WitchApplyMoneyEffects ; witch no-money challenge / double-money prize
	ld hl, MoneyForWinningText
	call PrintText

    xor a
	ld [wIsTrainerBattle], a
	inc a
	ld [wWasTrainerBattle], a

	ld de, wPlayerMoney + 2
	ld hl, wAmountMoneyWon + 2
	ld c, $3
	predef AddBCDPredef
	; RogueGymLeaderVictory = RogueAwardCredits2 + the first-defeat ELEMENT BOY
	; grant (custom_functions/element_boy.asm). Not folded into
	; RogueAwardCredits2 itself - the Elite Four scripts call that too, and the
	; ELEMENT BOY is a gym-leader grant only. Its text ends in `prompt`, so it
	; waits for A here, after the money boxes; the badge speech follows the
	; battle. Runs after AddBCDPredef on purpose: wAmountMoneyWon sits in a
	; UNION (wObjectToHide/Show), so nothing may run between the prize text
	; and the add.
	ld a, [wGymLeaderNo]
	and a
	ret z
	farjp RogueGymLeaderVictory

MoneyForWinningText:
	text_far _MoneyForWinningText
	text_end

TrainerDefeatedText:
	text_far _TrainerDefeatedText
	text_end

PlayBattleVictoryMusic:
	push af
	ld a, SFX_STOP_ALL_MUSIC
	call PlaySoundWaitForCurrent
	ld c, 0
	pop af
	call PlayMusic
	jp Delay3

HandlePlayerMonFainted:
	ld a, 1
	ld [wInHandlePlayerMonFainted], a
	call RemoveFaintedPlayerMon
	call AnyPartyAlive     ; test if any more mons are alive
	ld a, d
	and a
	jp z, HandlePlayerBlackOut ; KO Defiance is checked upstream, before this function is ever reached
	ld hl, wEnemyMonHP
	ld a, [hli]
	or [hl] ; is enemy mon's HP 0?
	jr nz, .doUseNextMonDialogue ; if not, jump
; the enemy mon has 0 HP
	call FaintEnemyPokemon
	ldh a, [hIsInBattle]
	dec a
	ret z            ; if wild encounter, battle is over
	call AnyEnemyPokemonAliveCheck
	jp z, TrainerBattleVictory
.doUseNextMonDialogue
	call DoUseNextMonDialogue
	ret c ; return if the player ran from battle
	call ChooseNextMon
	jp nz, MainInBattleLoop ; if the enemy mon has more than 0 HP, go back to battle loop
; the enemy mon has 0 HP
	ld a, $1
	ld [wActionResultOrTookBattleTurn], a
	call ReplaceFaintedEnemyMon
	jp z, EnemyRan ; if enemy ran from battle rather than sending out another mon, jump
	xor a
	ld [wActionResultOrTookBattleTurn], a
	jp MainInBattleLoop

; resets flags, slides mon's pic down, plays cry, and prints fainted message
RemoveFaintedPlayerMon:
	ld a, [wPlayerMonNumber]
	ld c, a
	ld hl, wPartyGainExpFlags
	ld b, FLAG_RESET
	predef FlagActionPredef ; clear gain exp flag for fainted mon
	ld hl, wEnemyBattleStatus1
	res ATTACKING_MULTIPLE_TIMES, [hl]
	ld a, [wLowHealthAlarm]
	bit BIT_LOW_HEALTH_ALARM, a
	jr z, .skipWaitForSound
	ld a, DISABLE_LOW_HEALTH_ALARM
	ld [wLowHealthAlarm], a
	call WaitForSoundToFinish
.skipWaitForSound
; a is 0, so this zeroes the enemy's accumulated damage.
	ld hl, wEnemyBideAccumulatedDamage
	ld [hli], a
	ld [hl], a
	ld [wBattleMonStatus], a
	call ReadPlayerMonCurHPAndStatus
	hlcoord 9, 7
	lb bc, 5, 11
	call ClearScreenArea
	hlcoord 1, 10
	decoord 1, 11
	call SlideDownFaintedMonPic
	ld a, $1
	ld [wBattleResult], a

; When the player mon and enemy mon faint at the same time and the fact that the
; enemy mon has fainted is detected first (e.g. when the player mon knocks out
; the enemy mon using a move with recoil and faints due to the recoil), don't
; play the player mon's cry or show the "[player mon] fainted!" message.
	ld a, [wInHandlePlayerMonFainted]
	and a ; was this called by HandleEnemyMonFainted?
	ret z ; if so, return

	ld a, [wBattleMonSpecies]
	call PlayCry
	ld hl, PlayerMonFaintedText
	jp PrintText

PlayerMonFaintedText:
	text_far _PlayerMonFaintedText
	text_end

; asks if you want to use next mon
; stores whether you ran in C flag
DoUseNextMonDialogue:
	call PrintEmptyString
	call SaveScreenTilesToBuffer1
	ldh a, [hIsInBattle]
	and a
	dec a
	ret nz ; return if it's a trainer battle
	ld hl, UseNextMonText
	call PrintText
.displayYesNoBox
	hlcoord 13, 9
	lb bc, 10, 14
	ld a, TWO_OPTION_MENU
	ld [wTextBoxID], a
	call DisplayTextBoxID
	ld a, [wMenuExitMethod]
	cp CHOSE_SECOND_ITEM ; did the player choose NO?
	jr z, .tryRunning ; if the player chose NO, try running
	and a ; reset carry
	ret
.tryRunning
	ldh a, [hCurrentMenuItem]
	and a
	jr z, .displayYesNoBox ; xxx when does this happen?
	ld hl, wPartyMon1Speed
	ld de, wEnemyMonSpeed
	jp TryRunningFromBattle

UseNextMonText:
	text_far _UseNextMonText
	text_end

; choose next player mon to send out
; stores whether enemy mon has no HP left in Z flag
ChooseNextMon:
	ld a, BATTLE_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	call DisplayPartyMenu
.checkIfMonChosen
	jr nc, .monChosen
.goBackToPartyMenu
	call GoBackToPartyMenu
	jr .checkIfMonChosen
.monChosen
	call HasMonFainted
	jr z, .goBackToPartyMenu ; if mon fainted, you have to choose another
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .notLinkBattle
	inc a ; 1
	ld [wActionResultOrTookBattleTurn], a
	call LinkBattleExchangeData
.notLinkBattle
	xor a
	ld [wActionResultOrTookBattleTurn], a
	call ClearSprites
	ldh a, [hWhichPokemon]
	ld [wPlayerMonNumber], a
	ld c, a
	ld hl, wPartyGainExpFlags
	ld b, FLAG_SET
	push bc
	predef FlagActionPredef
	pop bc
	ld hl, wPartyFoughtCurrentEnemyFlags
	predef FlagActionPredef
	call LoadBattleMonFromParty
	call GBPalWhiteOut
	call LoadHudTilePatterns
	callfar CalcAndLoadExpBarDynamicTile ; Shin Red import Phase 9.1
	call LoadScreenTilesFromBuffer1
	call RunDefaultPaletteCommand
	call GBPalNormal
	call SendOutMon
	ld hl, wEnemyMonHP
	ld a, [hli]
	or [hl]
	ret

; ============================================================
; TryKODefiance
; Called as soon as the player's active mon's HP is detected at 0, BEFORE
; any fainting visuals/text play (RemoveFaintedPlayerMon's slide-down etc.).
; Self-contained: syncs wBattleMonHP to the party array, then checks whether
; this is actually the last conscious mon. If some other party mon still has
; HP, this isn't a defiance situation at all (the normal single-mon-fainted
; flow should run), so it returns with the zero flag CLEAR.
; If this IS the last mon and KO_DEFIANCE is in the bag with uses remaining
; (and it's not a link battle), revives wPlayerMonNumber's mon at half max
; HP, clears its status, and returns with the zero flag SET so the caller
; can fall through to its normal "mon is fine, continue" path as if HP had
; never reached 0 in the first place, no faint animation ever plays.
; If defiance isn't available, returns with the zero flag CLEAR (caller
; should proceed to the normal fainted/blackout handling).
; ============================================================
TryKODefiance::
	call ReadPlayerMonCurHPAndStatus ; commit wBattleMonHP to the party array before checking
	call AnyPartyAlive
	ld a, d
	and a
	jp nz, .noDefiance        ; someone else is still alive - this isn't a defiance situation
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jp z, .noDefiance        ; skip in link battles
	ldh a, [hCurMap]
	cp OAKS_LAB
	jp z, .noDefiance        ; skip during the first rival fight (Oak's Lab, right after starter pick) - meant to be losable
	; Check if KO_DEFIANCE is in the active carry loadout (not just owned)
	ld a, KO_DEFIANCE
	ld [wCurItem], a
	farcall HasKeyPocketItem     ; NZ = carrying it
	jp z, .noDefiance
	ld a, [wKODefianceUsages]
	and a
	jp z, .noDefiance
	dec a
	ld [wKODefianceUsages], a

	; half HP, status and stat stages cleared, and a mon revived asleep does not
	; act on a move it never chose (custom_functions/ko_defiance_revive.asm)
	farcall KODefianceRevive

	; sync the same HP/status to the party slot. Half of a Super Transform
	; borrowed max HP can exceed the party mon's own max HP; the shared
	; write-back caps it.
	call ReadPlayerMonCurHPAndStatus

	ld a, SFX_HEAL_HP
	call PlaySoundWaitForCurrent

	; animate the HP bar filling from empty up to the revival HP, same predef
	; Recover/Revive/etc. use for their bar fills. Read back from the mon: the
	; stat reset used b, which zeroed the high byte here until 2026-11-24.
	xor a
	ld [wHPBarOldHP], a
	ld [wHPBarOldHP + 1], a
	ld hl, wBattleMonHP
	ld a, [hli]
	ld [wHPBarNewHP + 1], a
	ld a, [hl]
	ld [wHPBarNewHP], a
	ld hl, wBattleMonMaxHP
	ld a, [hli]
	ld [wHPBarMaxHP + 1], a
	ld a, [hl]
	ld [wHPBarMaxHP], a
	hlcoord 10, 9    ; tile pointer to player HP bar
	ld a, 1
	ld [wHPBarType], a
	predef UpdateHPBar2

	; TODO: a short sprite-blink (à la SE_BLINK_MON) on the revived mon could
	; sell the "clutch save" moment further. Not wired up yet - AnimationBlinkMon
	; lives in a different bank (engine/battle/animations.asm) and always
	; targets whichever mon hWhoseTurn currently points at, so it needs the
	; turn forced to the player and a real farcall (requires exporting
	; AnimationBlinkMon::) before this is safe to enable.
;	ldh a, [hWhoseTurn]
;	push af
;	xor a
;	ldh [hWhoseTurn], a
;	farcall AnimationBlinkMon
;	pop af
;	ldh [hWhoseTurn], a

	; the KO can land mid multi-hit (Double Kick etc.) - ExecuteEnemyMove
	; returns as soon as our HP hits 0, leaving the enemy's hit loop armed so
	; its NEXT move would repeat too. RemoveFaintedPlayerMon clears this (and
	; the enemy's Bide tally) on a real faint; mirror it for the revival.
	ld hl, wEnemyBattleStatus1
	res ATTACKING_MULTIPLE_TIMES, [hl]
	xor a
	ld hl, wEnemyBideAccumulatedDamage
	ld [hli], a
	ld [hl], a

	; Redraw just the HUD - don't restore the turn-start screen buffer. That
	; snapshot predates this turn's moves, so it brought back stale mon pics:
	; a Dig/Fly user that had landed vanished again (it was underground at
	; turn start), and an enemy that fainted on the same turn reappeared.
	call DrawPlayerHUDAndHPBar
	; explicitly clear this in case something earlier in the same turn left it
	; set - otherwise this text closes immediately with no wait, same bug
	; class as the reward pokeball/reward menu text-cutoff fixes this session
	xor a
	ldh [hNoWaitAfterText], a
	ld hl, KODefianceActivatedText
	call PrintText
	xor a
	ret
.noDefiance
	ld a, 1
	and a
	ret

KODefianceActivatedText:
	text_far _KODefianceActivatedText
	text_end

; HandleRecoilChallenge lived here until 2026-08-07, and HandleTurnLimitDrain
; until 2026-09-02. Both were relocated to custom_functions/witch_battle_effects.asm
; (rogue bank) to reclaim space in this bank, which keeps running out and
; blocking new battle hooks - ~117 bytes for the first move, ~105 for the
; second. Their four call sites above are now farcalls and consume only the
; returned Z flag, which Bankswitch preserves. HandleTurnLimitDrain's one
; same-bank dependency, the non-exported local UpdateCurMonHPBar, is inlined
; at its new home rather than exported. See that file's header and
; KEY_ITEM_EFFECTS_PLAN_PC.md §3i.

; called when player is out of usable mons.
; prints appropriate lose message, sets carry flag if player blacked out (special case for initial rival fight)
HandlePlayerBlackOut:
    xor a
	ld [wIsTrainerBattle], a
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr z, .notRival1Battle
	ld a, [wCurOpponent]
	cp OPP_RIVAL1
	jr nz, .notRival1Battle
	hlcoord 0, 0  ; rival 1 battle
	lb bc, 8, 21
	call ClearScreenArea
	call ScrollTrainerPicAfterBattle
	ld c, 40
	call DelayFrames
	ld hl, Rival1WinText
	call PrintText
	ldh a, [hCurMap]
	cp OAKS_LAB
	jr nz, .notRival1Battle
	ld hl, wBattleCount
	inc [hl]
	ret              ; starter battle in oak's lab: don't black out
.notRival1Battle
	ld b, SET_PAL_BATTLE_BLACK
	call RunPaletteCommand
	farcall PrintLossOrigin      ; "You were defeated by <moveset source>"; no-op in link battles
	ld hl, PlayerBlackedOutText2
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .noLinkBattle
	ld hl, LinkBattleLostText
.noLinkBattle
	call PrintText
	ld a, [wStatusFlags6]
	res BIT_ALWAYS_ON_BIKE, a
	ld [wStatusFlags6], a
	call ClearScreen
	scf
	ret

Rival1WinText:
; Red Rogue: the OPP_RIVAL1 fight is the Oak's Lab starter battle, so use the
; rival's own gloat line rather than the vanilla generic one.
	text_far _OaksLabRivalAmIGreatOrWhatText
	text_end

PlayerBlackedOutText2:
	text_far _PlayerBlackedOutText2
	text_end

LinkBattleLostText:
	text_far _LinkBattleLostText
	text_end

; slides pic of fainted mon downwards until it disappears
; Shin Red import Phase 6: hAutoBGTransferEnabled is non-zero when this is called, so
; the BG transfer could fire partway through a row shuffle and tear. It is now disabled
; around the row loop and re-enabled for the DelayFrames below.
SlideDownFaintedMonPic:
	ld a, [wStatusFlags5]
	push af
	set BIT_NO_TEXT_DELAY, a
	ld [wStatusFlags5], a
	ld b, PIC_HEIGHT ; number of times to slide
.slideStepLoop ; each iteration, the mon is slid down one row
	push bc
	push de
	push hl
	ld b, PIC_HEIGHT - 1 ; number of rows
	xor a
	ldh [hAutoBGTransferEnabled], a ; no BG transfer while the rows are being shuffled
.rowLoop
	push bc
	push hl
	push de
	ld bc, PIC_WIDTH
	call CopyData
	pop de
	pop hl
	ld bc, -SCREEN_WIDTH
	add hl, bc
	push hl
	ld h, d
	ld l, e
	add hl, bc
	ld d, h
	ld e, l
	pop hl
	pop bc
	dec b
	jr nz, .rowLoop
	ld bc, SCREEN_WIDTH
	add hl, bc
	ld de, SevenSpacesText
	call PlaceString
	ld a, 1
	ldh [hAutoBGTransferEnabled], a ; rows are done, let DelayFrames push the frame
	ld c, 2
	call DelayFrames
	pop hl
	pop de
	pop bc
	dec b
	jr nz, .slideStepLoop
	pop af
	ld [wStatusFlags5], a
	ret

SevenSpacesText:
	ds PIC_WIDTH, ' '
	db "@"

; slides the player or enemy trainer off screen
; a is the number of tiles to slide it horizontally (always 9 for the player trainer or 8 for the enemy trainer)
; if a is 8, the slide is to the right, else it is to the left
; Shin Red import Phase 6: same hAutoBGTransferEnabled tearing fix as
; SlideDownFaintedMonPic above.
SlideTrainerPicOffScreen:
	ldh [hSlideAmount], a
	ld c, a
.slideStepLoop ; each iteration, the trainer pic is slid one tile left/right
	push bc
	push hl
	ld b, PIC_HEIGHT ; number of rows
	xor a
	ldh [hAutoBGTransferEnabled], a ; no BG transfer while the rows are being shuffled
.rowLoop
	push hl
	ldh a, [hSlideAmount]
	ld c, a
.columnLoop
	ldh a, [hSlideAmount]
	cp 8
	jr z, .slideRight
; slide player sprite left off screen
	ld a, [hld]
	ld [hli], a
	inc hl
	jr .nextColumn
.slideRight ; slide enemy trainer sprite off screen
	ld a, [hli]
	ld [hld], a
	dec hl
.nextColumn
	dec c
	jr nz, .columnLoop
	pop hl
	ld de, SCREEN_WIDTH
	add hl, de
	dec b
	jr nz, .rowLoop
	ld a, 1
	ldh [hAutoBGTransferEnabled], a ; rows are done, let DelayFrames push the frame
	ld c, 2
	call DelayFrames
	pop hl
	pop bc
	dec c
	jr nz, .slideStepLoop
	ret

; send out a trainer's mon
EnemySendOut:
	ld hl, wPartyGainExpFlags
	xor a
	ld [hl], a
	ld a, [wPlayerMonNumber]
	ld c, a
	ld b, FLAG_SET
	push bc
	predef FlagActionPredef
	ld hl, wPartyFoughtCurrentEnemyFlags
	xor a
	ld [hl], a
	pop bc
	predef FlagActionPredef

; don't change wPartyGainExpFlags or wPartyFoughtCurrentEnemyFlags
EnemySendOutFirstMon:
	xor a
	ld hl, wEnemyStatsToDouble ; clear enemy statuses
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], a
	ld [wEnemyDisabledMove], a
	ld [wEnemyDisabledMoveNumber], a
	ld [wEnemyMonMinimized], a
	ld hl, wPlayerUsedMove
	ld [hli], a
	ld [hl], a
	dec a
	ld [wAICount], a
	ld hl, wPlayerBattleStatus1
	res USING_TRAPPING_MOVE, [hl]
	hlcoord 18, 0
	ld a, 8
	call SlideTrainerPicOffScreen
	call PrintEmptyString
	call SaveScreenTilesToBuffer1
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .next
	ld a, [wSerialExchangeNybbleReceiveData]
	sub 4
	ldh [hWhichPokemon], a
	jr .next3
.next
; AI Overhaul Phase 4: this was an inline scan that simply took the FIRST living
; party mon that was not the one already out. AISelectSendOut replaces it with a
; scored choice (see engine/battle/ai/ai_switching.asm) and writes the same
; hWhichPokemon the code below reads, so control falls straight through to
; .next3 exactly as before.
;
; This is a NET SAVING in Battle Core, not a cost: the ~30-byte scan became an
; 8-byte farcall, which is the only reason a phase that adds an entire switching
; engine could touch this bank at all (it had 31 bytes free across all three
; targets - see ROM_BIBLE.md's 2026-08-25 entries).
	farcall AISelectSendOut
.next3
	ldh a, [hWhichPokemon]
	ld hl, wEnemyMon1Level
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [hl]
	ld [wCurEnemyLevel], a
	ldh a, [hWhichPokemon]
	inc a
	ld hl, wEnemyPartyCount
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	ld [wEnemyMonSpecies2], a
	ld [wCurPartySpecies], a
	call LoadEnemyMonData
	ld hl, wEnemyMonHP
	ld a, [hli]
	ld [wLastSwitchInEnemyMonHP], a
	ld a, [hl]
	ld [wLastSwitchInEnemyMonHP + 1], a
	ld a, 1
	ldh [hCurrentMenuItem], a
	ld a, [wFirstMonsNotOutYet]
	dec a
	jr z, .next4
	ld a, [wPartyCount]
	dec a
	jr z, .next4
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr z, .next4
	ld a, [wOptions]
	bit BIT_BATTLE_SHIFT, a
	jr nz, .next4
	ld hl, TrainerAboutToUseText
	call PrintText
	hlcoord 0, 7
	lb bc, 8, 1
	ld a, TWO_OPTION_MENU
	ld [wTextBoxID], a
	call DisplayTextBoxID
	ldh a, [hCurrentMenuItem]
	and a
	jr nz, .next4
	ld a, BATTLE_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	call DisplayPartyMenu
.next9
	ld a, 1
	ldh [hCurrentMenuItem], a
	jr c, .next7
	ld hl, wPlayerMonNumber
	ldh a, [hWhichPokemon]
	cp [hl]
	jr nz, .next6
	ld hl, AlreadyOutText
	call PrintText
.next8
	call GoBackToPartyMenu
	jr .next9
.next6
	call HasMonFainted
	jr z, .next8
	xor a
	ldh [hCurrentMenuItem], a
.next7
	call GBPalWhiteOut
	call LoadHudTilePatterns
	callfar CalcAndLoadExpBarDynamicTile ; Shin Red import Phase 9.1
	call LoadScreenTilesFromBuffer1
.next4
	call ClearSprites
	hlcoord 0, 0
	lb bc, 4, 11
	call ClearScreenArea
	ld b, SET_PAL_BATTLE
	call RunPaletteCommand
	call GBPalNormal
	ld hl, TrainerSentOutText
	call PrintText
	ld a, [wEnemyMonSpecies2]
	ld [wCurPartySpecies], a
	ld [wCurSpecies], a
	; Keep the form for the pic. LoadEnemyMonData's publish is one-shot and was
	; spent on its own header, so this reload got the base species' pic: Erika's
	; Toedscruel came out as a Tentacruel (measured 2026-10-20: form context 0
	; and TentacruelPicFront at LoadMonFrontSprite). Same fix as the party-menu
	; reload in this file.
	ld hl, wEnemyMon
	call PublishFormContext
	call GetMonHeader
	ld de, vFrontPic
	rfarcall LoadEnemyFrontSprite
	ld a, -$31
	ldh [hStartTileID], a
	farcall RogueAnimateEnemySendOut ; the grow-in, or a ghost variant's fade-in
	ld a, [wEnemyMonSpecies2]
	call PlayCry
	farcall PlayEnemyVariantEntranceAnim
	call DrawEnemyHUDAndHPBar
	ldh a, [hCurrentMenuItem]
	and a
	ret nz
	xor a
	ld [wPartyGainExpFlags], a
	ld [wPartyFoughtCurrentEnemyFlags], a
	call SaveScreenTilesToBuffer1
	jp SwitchPlayerMon

TrainerAboutToUseText:
	text_far _TrainerAboutToUseText
	text_end

TrainerSentOutText:
	text_far _TrainerSentOutText
	text_end

; tests if the player has any pokemon that are not fainted
; sets d = 0 if all fainted, d != 0 if some mons are still alive
AnyPartyAlive::
	ld a, [wPartyCount]
	ld e, a
	xor a
	ld hl, wPartyMon1HP
	ld bc, PARTYMON_STRUCT_LENGTH - 1
.partyMonsLoop
	or [hl]
	inc hl
	or [hl]
	add hl, bc
	dec e
	jr nz, .partyMonsLoop
	ld d, a
	ret

; Shin Red import Phase 6: the party side menu is left on screen when one of the
; battle party-menu messages below is printed, because those messages are drawn from
; the saved screen buffers rather than a fresh redraw. Redrawing the party menu with
; BLANK_PARTY_MENU (an empty message box, added to PartyMenuMessagePointers this same
; phase) first erases it. wPartyMenuTypeOrMessageID is saved and restored so the
; caller's menu type is untouched.
RefreshPartyMenu:
	ld a, [wPartyMenuTypeOrMessageID]
	push af
	ld a, BLANK_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	call RedrawPartyMenu
	pop af
	ld [wPartyMenuTypeOrMessageID], a
	ret

; tests if player mon has fainted
; stores whether mon has fainted in Z flag
HasMonFainted:
	ldh a, [hWhichPokemon]
	ld hl, wPartyMon1HP
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [hli]
	or [hl]
	ret nz
	ld a, [wFirstMonsNotOutYet]
	and a
	jr nz, .done
	call RefreshPartyMenu ; Shin Red import Phase 6: erase the leftover side menu
	ld hl, NoWillText
	call PrintText
.done
	xor a
	ret

NoWillText:
	text_far _NoWillText
	text_end

; try to run from battle (hl = player speed, de = enemy speed)
; stores whether the attempt was successful in carry flag
TryRunningFromBattle:
	call IsGhostBattle
	jp z, .canEscape ; jump if it's a ghost battle
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jp z, .canEscape ; jump if it's a safari battle
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jp z, .canEscape
	ldh a, [hIsInBattle]
	dec a
	jp nz, .trainerBattle ; jump if it's a trainer battle
	ldh a, [hCurMap]      ; procedural areas: wild battles can't run
	cp PROCEDURAL_FOREST_GROTTO
	jp z, .procBattle
	cp PROCEDURAL_CAVE_SUBROOM
	jp z, .procBattle
	cp PROCEDURAL_CAVE_1
	jp z, .procBattle
	cp PROCEDURAL_FOREST
	jp z, .procBattle
	cp PROCEDURAL_FACILITY
	jp z, .procBattle
	cp PROCEDURAL_CEMETERY_1     ; cemetery floors are wild areas too - no running
	jp z, .procBattle
	cp PROCEDURAL_CEMETERY_2
	jp z, .procBattle
	cp PROCEDURAL_CEMETERY_3
	jp z, .procBattle
	cp PROCEDURAL_CEMETERY_4
	jp z, .procBattle
	ld a, [wNumRunAttempts]
	inc a
	ld [wNumRunAttempts], a
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hl]
	ldh [hMultiplicand + 2], a
	ld a, [de]
	ldh [hEnemySpeed], a
	inc de
	ld a, [de]
	ldh [hEnemySpeed + 1], a
	call LoadScreenTilesFromBuffer1
	ld de, hMultiplicand + 1
	ld hl, hEnemySpeed
	ld c, 2
	call StringCmp
	jr nc, .canEscape ; jump if player speed greater than enemy speed
	xor a
	ldh [hMultiplicand], a
	ld a, 32
	ldh [hMultiplier], a
	call Multiply ; multiply player speed by 32
	ldh a, [hProduct + 2]
	ldh [hDividend], a
	ldh a, [hProduct + 3]
	ldh [hDividend + 1], a
	ldh a, [hEnemySpeed]
	ld b, a
	ldh a, [hEnemySpeed + 1]
; divide enemy speed by 4
	srl b
	rr a
	srl b
	rr a
	and a
	jr z, .canEscape ; jump if enemy speed divided by 4, mod 256 is 0
	ldh [hDivisor], a ; ((enemy speed / 4) % 256)
	ld b, $2
	call Divide ; divide (player speed * 32) by ((enemy speed / 4) % 256)
	ldh a, [hQuotient + 2]
	and a ; is the quotient greater than 256?
	jr nz, .canEscape ; if so, the player can escape
	ld a, [wNumRunAttempts]
	ld c, a
; add 30 to the quotient for each run attempt
.loop
	dec c
	jr z, .compareWithRandomValue
	ld b, 30
	ldh a, [hQuotient + 3]
	add b
	ldh [hQuotient + 3], a
	jr c, .canEscape
	jr .loop
.compareWithRandomValue
	call BattleRandom
	ld b, a
	ldh a, [hQuotient + 3]
	cp b
	jr nc, .canEscape ; if the random value was less than or equal to the quotient
	                  ; plus 30 times the number of attempts, the player can escape
; can't escape
	ld a, $1
	ld [wActionResultOrTookBattleTurn], a ; you lose your turn when you can't escape
	ld hl, CantEscapeText
	jr .printCantEscapeOrNoRunningText
.trainerBattle
	ld a, [wStatusFlags6]
	bit BIT_DEBUG_MODE, a
	jr z, .normalTrainerBattle
	call TrainerBattleVictory ; plays victory fanfare + awards prize money, then returns here
	scf                        ; signal battle over to BattleMenu_RunWasSelected
	ret
.procBattle
	; A procedural wild area blocks running exactly the way a trainer battle
	; does, sharing this path rather than owning a parallel one.
	;
	; Two things change against the old .procNoRun. It shows the trainer text
	; instead of a generic one, and - the real fix - it no longer sets
	; wActionResultOrTookBattleTurn, so choosing RUN here costs the player a
	; turn no more than it does in a real trainer battle. That asymmetry was
	; never intended; it just fell out of .procNoRun being written next to the
	; wild "can't escape" case, which DOES cost a turn.
	ld a, [wStatusFlags6]
	bit BIT_DEBUG_MODE, a
	jr z, .normalTrainerBattle
	; Debug quick-win, deliberately MINIMAL - it must NOT reach
	; TrainerBattleVictory the way .trainerBattle does. That would inc
	; wBattleCount, fire RogueAwardCredits1 (its wild-area-boss branch matches
	; all three procedural map ids, so every wild mon would pay out), and run
	; ScrollTrainerPicAfterBattle + MoneyForWinningText against a battle that
	; has no trainer pic to scroll.
	;
	; Ending the battle is the whole job: InitBattleVariables already zeroed
	; wBattleResult, and 0 IS "win", so there is nothing to write.
	scf                        ; signal battle over to BattleMenu_RunWasSelected
	ret
.normalTrainerBattle
	ld hl, NoRunningText
	; falls through - .procNoRun used to sit between these two
.printCantEscapeOrNoRunningText
	call PrintText
	ld a, 1
	ld [wForcePlayerToChooseMon], a
	call SaveScreenTilesToBuffer1
	and a ; reset carry
	ret
.canEscape
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ld a, $2
	jr nz, .playSound
; link battle
	call SaveScreenTilesToBuffer1
	xor a
	ld [wActionResultOrTookBattleTurn], a
	ld a, LINKBATTLE_RUN
	ld [wPlayerMoveListIndex], a
	call LinkBattleExchangeData
	call LoadScreenTilesFromBuffer1
	ld a, [wSerialExchangeNybbleReceiveData]
	cp LINKBATTLE_RUN
	ld a, $2
	jr z, .playSound
	dec a
.playSound
	ld [wBattleResult], a
	ld a, SFX_RUN
	call PlaySoundWaitForCurrent
	ld hl, GotAwayText
	call PrintText
	call WaitForSoundToFinish
	call SaveScreenTilesToBuffer1
	scf ; set carry
	ret

CantEscapeText:
	text_far _CantEscapeText
	text_end

NoRunningText:
	text_far _NoRunningText
	text_end

GotAwayText:
	text_far _GotAwayText
	text_end

; copies from party data to battle mon data when sending out a new player mon
LoadBattleMonFromParty:
	ldh a, [hWhichPokemon]
	ld bc, PARTYMON_STRUCT_LENGTH
	ld hl, wPartyMon1Species
	call AddNTimes
	ld de, wBattleMonSpecies
	ld bc, wBattleMonDVs - wBattleMonSpecies
	call CopyData
	ld bc, MON_DVS - MON_OTID
	add hl, bc
	ld de, wBattleMonDVs
	ld bc, MON_PP - MON_DVS
	call CopyData
	ld de, wBattleMonPP
	ld bc, NUM_MOVES
	call CopyData
	ld de, wBattleMonLevel
	ld bc, wBattleMonPP - wBattleMonLevel
	call CopyData
	ld a, [wBattleMonSpecies2]
	ld [wCurSpecies], a
	; Repair Ghost variants from saves made before evolution preserved the type.
	ld hl, wBattleMonCatchRate
	bit BIT_GHOST_VARIANT, [hl]
	jr z, .ghostTypeRestored
	ld a, GHOST
	ld [wBattleMonType2], a
.ghostTypeRestored
	; Phase 2R: wBattleMon already holds the switched-in mon (copied just above),
	; so its form bits are live here. Publish before the header load or a formed
	; player mon fights with its BASE species' stats, types and sprite.
	ld hl, wBattleMon
	call PublishFormContext
	call GetMonHeader
	ld hl, wPartyMonNicks
	ld a, [wPlayerMonNumber]
	call SkipFixedLengthTextEntries
	ld de, wBattleMonNick
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, wBattleMonLevel
	ld de, wPlayerMonUnmodifiedLevel ; block of memory used for unmodified stats
	ld bc, 1 + NUM_STATS * 2
	call CopyData
	call ApplyBurnAndParalysisPenaltiesToPlayer
	call ApplyEarnedStatBoosts
	ld a, $7 ; default stat modifier
	ld b, NUM_STAT_MODS
	ld hl, wPlayerMonAttackMod
.statModLoop
	ld [hli], a
	dec b
	jr nz, .statModLoop
	farcall BridgeApplyShrinkRayEvasion
	ret

; copies from enemy party data to current enemy mon data when sending out a new enemy mon
LoadEnemyMonFromParty:
	ldh a, [hWhichPokemon]
	ld bc, PARTYMON_STRUCT_LENGTH
	ld hl, wEnemyMons
	call AddNTimes
	ld de, wEnemyMonSpecies
	ld bc, wEnemyMonDVs - wEnemyMonSpecies
	call CopyData
	ld bc, MON_DVS - MON_OTID
	add hl, bc
	ld de, wEnemyMonDVs
	ld bc, MON_PP - MON_DVS
	call CopyData
	ld de, wEnemyMonPP
	ld bc, NUM_MOVES
	call CopyData
	ld de, wEnemyMonLevel
	ld bc, wEnemyMonPP - wEnemyMonLevel
	call CopyData
	ld a, [wEnemyMonSpecies]
	ld [wCurSpecies], a
	ld hl, wEnemyMonCatchRate
	bit BIT_GHOST_VARIANT, [hl]
	jr z, .ghostTypeRestored
	ld a, GHOST
	ld [wEnemyMonType2], a
.ghostTypeRestored
	ld hl, wEnemyMon ; Phase 2R: form bits arrived with the struct copy above
	call PublishFormContext
	call GetMonHeader
	ld hl, wEnemyMonNicks
	ldh a, [hWhichPokemon]
	call SkipFixedLengthTextEntries
	ld de, wEnemyMonNick
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, wEnemyMonLevel
	ld de, wEnemyMonUnmodifiedLevel ; block of memory used for unmodified stats
	ld bc, 1 + NUM_STATS * 2
	call CopyData
	call ApplyBurnAndParalysisPenaltiesToEnemy
	ld hl, wMonHBaseStats
	ld de, wEnemyMonBaseStats
	ld b, NUM_STATS
.copyBaseStatsLoop
	ld a, [hli]
	ld [de], a
	inc de
	dec b
	jr nz, .copyBaseStatsLoop
	ld a, $7 ; default stat modifier
	ld b, NUM_STAT_MODS
	ld hl, wEnemyMonStatMods
.statModLoop
	ld [hli], a
	dec b
	jr nz, .statModLoop
	ldh a, [hWhichPokemon]
	ld [wEnemyMonPartyPos], a
	ret

SendOutMon:
	callfar PrintSendOutMonMessage
	ld hl, wEnemyMonHP
	ld a, [hli]
	or [hl] ; is enemy mon HP zero?
	jp z, .skipDrawingEnemyHUDAndHPBar ; if HP is zero, skip drawing the HUD and HP bar
	call DrawEnemyHUDAndHPBar
.skipDrawingEnemyHUDAndHPBar
	call DrawPlayerHUDAndHPBar
	predef LoadMonBackPic
	; Fusion (Phase 4c): overlay the secondary's back-pic tiles as a lower-right
	; diagonal in vBackPic before AnimateSendingOutMon animates it in.
	ldh a, [hLoadedROMBank]
	push af
	ld a, [wPlayerMonNumber]
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes            ; hl = active party mon struct base
	ld d, h
	ld e, l                   ; de = struct base (IsFusionMon input)
	farcall IsFusionMon
	jr z, .notFusionBackPic
	farcall MergeFusionBackPic
.notFusionBackPic
	pop af
	ldh [hLoadedROMBank], a
	ld [rROMB], a
	xor a
	ldh [hStartTileID], a
	ld hl, wBattleAndStartSavedMenuItem
	ld [hli], a
	ld [hl], a
	ld [wBoostExpByExpAll], a
	ld [wDamageMultipliers], a
	ld [wPlayerMoveNum], a
	ld hl, wPlayerUsedMove
	ld [hli], a
	ld [hl], a
	ld hl, wPlayerStatsToDouble
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], a
	ld [wPlayerDisabledMove], a
	ld [wPlayerDisabledMoveNumber], a
	ld [wPlayerMonMinimized], a
	ld b, SET_PAL_BATTLE
	call RunPaletteCommand
	ld hl, wEnemyBattleStatus1
	res USING_TRAPPING_MOVE, [hl]
	ld a, $1
	ldh [hWhoseTurn], a
	ld a, POOF_ANIM
	call PlayMoveAnimation
	farcall RogueAnimatePlayerSendOut ; the grow-in, or a ghost variant's fade-in
	ld a, [wCurPartySpecies]
	call PlayCry
	call PrintEmptyString
	farcall PlayVariantEntranceAnim ; shiny send-out sparkle (Phase 9.2)
	farcall BridgeTryIntimidate
	jp SaveScreenTilesToBuffer1

; Farcall-safe recalculation for Intimidating Presence. In: e = stat index.
; The helper currently passes Attack (0). Enemy burn is restored after the
; stat-stage calculation without reapplying paralysis to Speed.
BridgeRecalculateEnemyStat::
	ld a, 1
	ld [wCalculateWhoseStats], a
	ld c, e
	call CalculateModifiedStat
	ld a, [wEnemyMonStatus]
	and 1 << BRN
	ret z
	ld hl, wEnemyMonAttack
	ld a, [hli]
	ld d, a
	ld e, [hl]
	srl d
	rr e
	ld a, e
	or d
	jr nz, .store
	inc e
.store
	ld [hl], e
	dec hl
	ld [hl], d
	ret

; show 2 stages of the player mon getting smaller before disappearing
AnimateRetreatingPlayerMon:
	hlcoord 1, 5
	lb bc, 7, 7
	call ClearScreenArea
	hlcoord 3, 7
	lb bc, 5, 5
	xor a
	ld [wDownscaledMonSize], a
	ldh [hBaseTileID], a
	predef CopyDownscaledMonTiles
	ld c, 4
	call DelayFrames
	call .clearScreenArea
	hlcoord 4, 9
	lb bc, 3, 3
	ld a, 1
	ld [wDownscaledMonSize], a
	xor a
	ldh [hBaseTileID], a
	predef CopyDownscaledMonTiles
	call Delay3
	call .clearScreenArea
	ld a, $4c
	ldcoord_a 5, 11
.clearScreenArea
	hlcoord 1, 5
	lb bc, 7, 7
	jp ClearScreenArea

; Copies player's current pokemon's current HP, party pos, and status into the party
; struct data so it stays after battle or switching. The HP is capped at the
; party mon's own max HP, which Super Transform's borrowed HP pool can exceed.
ReadPlayerMonCurHPAndStatus:
	ld a, [wPlayerMonNumber]
	ld hl, wPartyMon1HP
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, wBattleMonHP
	ld bc, MON_STATUS + 1 - MON_HP ; also copies party pos in-between HP and status
	call CopyData
	rfarjp ClampPartyMonHPToMax ; de = party struct + MON_STATUS + 1

DrawHUDsAndHPBars:
	call DrawPlayerHUDAndHPBar
	jp DrawEnemyHUDAndHPBar

DrawPlayerHUDAndHPBar:
	xor a
	ldh [hAutoBGTransferEnabled], a
	hlcoord 9, 7
	lb bc, 5, 11
	call ClearScreenArea
	callfar PlacePlayerHUDTiles
	; Party-ball borders also use PlaceHUDTiles, before active mons are loaded.
	farcall DrawBattleOwnershipMarkers ; e = -1 from PlacePlayerHUDTiles
	hlcoord 18, 9
	ld [hl], $73
	ld de, wBattleMonNick
	hlcoord 10, 7
	call CenterMonName
	call PlaceString
	callfar PrintEXPBar ; Shin Red import Phase 9.1
	ld hl, wBattleMonSpecies
	ld de, wLoadedMon
	ld bc, wBattleMonDVs - wBattleMonSpecies
	call CopyData
	ld hl, wBattleMonLevel
	ld de, wLoadedMonLevel
	ld bc, wBattleMonPP - wBattleMonLevel
	call CopyData
	hlcoord 14, 8
	push hl
	inc hl
	ld de, wLoadedMonStatus
	call PrintStatusConditionNotFainted
	pop hl
	jr nz, .doNotPrintLevel
	call PrintLevel
.doNotPrintLevel
	ld a, [wLoadedMonSpecies]
	ld [wCurPartySpecies], a
	hlcoord 10, 9
	predef DrawHP
	ld a, $1
	ldh [hAutoBGTransferEnabled], a
	ld hl, wPlayerHPBarColor
	call GetBattleHealthBarColor
	ld hl, wBattleMonHP
	ld a, [hli]
	or [hl]
	jr z, .fainted
	ld a, [wLowHealthAlarmDisabled]
	and a ; has the alarm been disabled because the player has already won?
	ret nz ; if so, return
	ld a, [wPlayerHPBarColor]
	cp HP_BAR_RED
	jr z, .setLowHealthAlarm
.fainted
	ld hl, wLowHealthAlarm
	bit BIT_LOW_HEALTH_ALARM, [hl]
	ld [hl], 0
	ret
.setLowHealthAlarm
	ld hl, wLowHealthAlarm
	set BIT_LOW_HEALTH_ALARM, [hl]
	ret

DrawEnemyHUDAndHPBar:
	xor a
	ldh [hAutoBGTransferEnabled], a
	hlcoord 0, 0
	lb bc, 4, 12
	call ClearScreenArea
	callfar PlaceEnemyHUDTiles
	farcall DrawBattleOwnershipMarkers ; e = 1 from PlaceEnemyHUDTiles
	ld de, wEnemyMonNick
	hlcoord 1, 0
	call CenterMonName
	call PlaceString
	hlcoord 4, 1
	push hl
	inc hl
	ld de, wEnemyMonStatus
	call PrintStatusConditionNotFainted
	pop hl
	jr nz, .skipPrintLevel ; if the mon has a status condition, skip printing the level
	ld a, [wEnemyMonLevel]
	ld [wLoadedMonLevel], a
	call PrintLevel
.skipPrintLevel
	ld hl, wEnemyMonHP
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hld]
	ldh [hMultiplicand + 2], a
	or [hl] ; is current HP zero?
	jr nz, .hpNonzero
; current HP is 0
; set variables for DrawHPBar
	ld c, a
	ld e, a
	ld d, $6
	jp .drawHPBar
.hpNonzero
	xor a
	ldh [hMultiplicand], a
	ld a, 48
	ldh [hMultiplier], a
	call Multiply ; multiply current HP by 48
	ld hl, wEnemyMonMaxHP
	ld a, [hli]
	ld b, a
	ld a, [hl]
	ldh [hDivisor], a
	ld a, b
	and a ; is max HP > 255?
	jr z, .doDivide
; if max HP > 255, scale both (current HP * 48) and max HP by dividing by 4 so that max HP fits in one byte
; (it needs to be one byte so it can be used as the divisor for the Divide function)
	ldh a, [hDivisor]
	srl b
	rr a
	srl b
	rr a
	ldh [hDivisor], a
	ldh a, [hProduct + 2]
	ld b, a
	srl b
	ldh a, [hProduct + 3]
	rr a
	srl b
	rr a
	ldh [hProduct + 3], a
	ld a, b
	ldh [hProduct + 2], a
.doDivide
	ldh a, [hProduct + 2]
	ldh [hDividend], a
	ldh a, [hProduct + 3]
	ldh [hDividend + 1], a
	ld a, $2
	ld b, a
	call Divide ; divide (current HP * 48) by max HP
	ldh a, [hQuotient + 3]
; set variables for DrawHPBar
	ld e, a
	ld a, $6
	ld d, a
	ld c, a
.drawHPBar
	xor a
	ld [wHPBarType], a
	hlcoord 2, 2
	call DrawHPBar
	ld a, $1
	ldh [hAutoBGTransferEnabled], a
	ld hl, wEnemyHPBarColor

GetBattleHealthBarColor:
	ld b, [hl]
	call GetHealthBarColor
	ld a, [hl]
	cp b
	ret z
	ld b, SET_PAL_BATTLE
	jp RunPaletteCommand

; center's mon's name on the battle screen
; if the name is 1 or 2 letters long, it is printed 2 spaces more to the right than usual
; (i.e. for names longer than 4 letters)
; if the name is 3 or 4 letters long, it is printed 1 space more to the right than usual
; (i.e. for names longer than 4 letters)
CenterMonName:
	push de
	inc hl
	inc hl
	ld b, $2
.loop
	inc de
	ld a, [de]
	cp '@'
	jr z, .done
	inc de
	ld a, [de]
	cp '@'
	jr z, .done
	dec hl
	dec b
	jr nz, .loop
.done
	pop de
	ret

DisplayBattleMenu::
	call LoadScreenTilesFromBuffer1 ; restore saved screen
	ld a, [wBattleType]
	and a
	jr nz, .nonstandardbattle
	call DrawHUDsAndHPBars
	call PrintEmptyString
	call SaveScreenTilesToBuffer1
.nonstandardbattle
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	ld a, BATTLE_MENU_TEMPLATE
	jr nz, .menuselected
	ld a, SAFARI_BATTLE_MENU_TEMPLATE
.menuselected
	ld [wTextBoxID], a
	call DisplayTextBoxID
 ; handle menu input if it's not the old man tutorial
	ld a, [wBattleType]
	ASSERT BATTLE_TYPE_OLD_MAN == 1
	dec a
	jp nz, .handleBattleMenuInput
; the following happens for the old man tutorial
	; Temporarily save the player name in wLinkEnemyTrainerName.
	; Since wLinkEnemyTrainerName == wGrassRate, this affects wild encounters.
	; The wGrassRate byte and following wGrassMons buffer are supposed
	; to get overwritten when entering a map with wild Pokémon,
	; but an oversight prevents this in Cinnabar and Route 21,
	; so the infamous MissingNo. glitch can show up.
	ld hl, wPlayerName
	ld de, wLinkEnemyTrainerName
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, .oldManName
	ld de, wPlayerName
	ld bc, NAME_LENGTH
	call CopyData
; the following simulates the keystrokes by drawing menus on screen
	hlcoord 9, 14
	ld [hl], '▶'
	ld c, 80
	call DelayFrames
	ld [hl], ' '
	hlcoord 9, 16
	ld [hl], '▶'
	ld c, 50
	call DelayFrames
	ld [hl], '▷'
	ld a, $2 ; select the "ITEM" menu
	jp .upperLeftMenuItemWasNotSelected
.oldManName
	db "OLD MAN@"
.handleBattleMenuInput
	ld a, [wBattleAndStartSavedMenuItem]
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	sub 2 ; check if the cursor is in the left column
	jr c, .leftColumn
; cursor is in the right column
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	jr .rightColumn
.leftColumn ; put cursor in left column of menu
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	ld a, ' '
	jr z, .safariLeftColumn
; put cursor in left column for normal battle menu (i.e. when it's not a Safari battle)
	ldcoord_a 15, 14 ; clear upper cursor position in right column
	ldcoord_a 15, 16 ; clear lower cursor position in right column
	ld b, $9 ; top menu item X
	jr .leftColumn_WaitForInput
.safariLeftColumn
	ldcoord_a 13, 14
	ldcoord_a 13, 16
	hlcoord 7, 14
	ld de, wNumSafariBalls
	lb bc, 1, 2
	call PrintNumber
	ld b, $1 ; top menu item X
.leftColumn_WaitForInput
	ld hl, wTopMenuItemY
	ld a, $e
	ld [hli], a ; wTopMenuItemY
	ld a, b
	ld [hli], a ; wTopMenuItemX
	inc hl ; wTileBehindCursor
	ld a, $1
	ld [hli], a ; wMaxMenuItem
	ld [hl], PAD_RIGHT | PAD_A ; wMenuWatchedKeys
	call HandleMenuInput
	bit B_PAD_RIGHT, a
	jr nz, .rightColumn
	jr .AButtonPressed ; the A button was pressed
.rightColumn ; put cursor in right column of menu
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	ld a, ' '
	jr z, .safariRightColumn
; put cursor in right column for normal battle menu (i.e. when it's not a Safari battle)
	ldcoord_a 9, 14 ; clear upper cursor position in left column
	ldcoord_a 9, 16 ; clear lower cursor position in left column
	ld b, $f ; top menu item X
	jr .rightColumn_WaitForInput
.safariRightColumn
	ldcoord_a 1, 14 ; clear upper cursor position in left column
	ldcoord_a 1, 16 ; clear lower cursor position in left column
	hlcoord 7, 14
	ld de, wNumSafariBalls
	lb bc, 1, 2
	call PrintNumber
	ld b, $d ; top menu item X
.rightColumn_WaitForInput
	ld hl, wTopMenuItemY
	ld a, $e
	ld [hli], a ; wTopMenuItemY
	ld a, b
	ld [hli], a ; wTopMenuItemX
	inc hl ; wTileBehindCursor
	ld a, $1
	ld [hli], a ; wMaxMenuItem
	ld a, PAD_LEFT | PAD_A
	ld [hli], a ; wMenuWatchedKeys
	call HandleMenuInput
	bit B_PAD_LEFT, a
	jr nz, .leftColumn ; if left was pressed, jump
	ldh a, [hCurrentMenuItem]
	add $2 ; if we're in the right column, the actual id is +2
	ldh [hCurrentMenuItem], a
.AButtonPressed
	call PlaceUnfilledArrowMenuCursor
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	ldh a, [hCurrentMenuItem]
	ld [wBattleAndStartSavedMenuItem], a
	jr z, .handleMenuSelection
; not Safari battle
; swap the IDs of the item menu and party menu (this is probably because they swapped the positions
; of these menu items in first generation English versions)
	cp $1 ; was the item menu selected?
	jr nz, .notItemMenu
; item menu was selected
	inc a ; increment a to 2
	jr .handleMenuSelection
.notItemMenu
	cp $2 ; was the party menu selected?
	jr nz, .handleMenuSelection
; party menu selected
	dec a ; decrement a to 1
.handleMenuSelection
	and a
	jr nz, .upperLeftMenuItemWasNotSelected
; the upper left menu item was selected
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jr z, .throwSafariBallWasSelected
; the "FIGHT" menu was selected
	xor a
	ld [wNumRunAttempts], a
	jp LoadScreenTilesFromBuffer1 ; restore saved screen and return
.throwSafariBallWasSelected
	ld a, SAFARI_BALL
	ld [wCurItem], a
	jp UseBagItem   ; I don't think this should cause an issue

.upperLeftMenuItemWasNotSelected ; a menu item other than the upper left item was selected
	cp $2
	jp nz, PartyMenuOrRockOrRun

; either the bag (normal battle) or bait (safari battle) was selected
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .notLinkBattle

; can't use items in link battles
	ld hl, ItemsCantBeUsedHereText
	call PrintText
	jp DisplayBattleMenu

.notLinkBattle
	call SaveScreenTilesToBuffer2
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jr nz, BagWasSelected

; bait was selected
	ld a, SAFARI_BAIT
	ld [wCurItem], a
	jp UseBagItem

BagWasSelected:
	call LoadScreenTilesFromBuffer1
	ld a, [wBattleType]
	and a ; is it a normal battle?
	jr nz, .next

; normal battle
	call DrawHUDsAndHPBars
.next
	ld a, [wBattleType]
	dec a ; is it the old man tutorial?
	jr nz, DisplayPlayerBag ; no, it is a normal battle
	ld hl, OldManItemList
	ld a, l
	ld [wListPointer], a
	ld a, h
	ld [wListPointer + 1], a
	jr DisplayBagMenu

OldManItemList:
	db 1 ; # items
	db POKE_BALL, 50
	db -1 ; end

DisplayPlayerBag:
	; A normal battle's ITEM list is not the bag: only the active key items plus
	; POKE FLUTE, with no pocket switching (custom_functions/battle_menu_extras.asm).
	farcall BuildBattleItemList
	ld hl, wBattleItemList ; not a pocket buffer: those overlap the live enemy party
	; fallthrough

DisplayBagMenu:
    ld a, l
	ld [wListPointer], a
	ld a, h
	ld [wListPointer + 1], a
	xor a
	ld [wPrintItemPrices], a
    ;;;;;;;;;; marcelnote - display bag info box, new for bag pockets
	ld hl, wBagPocketsFlags
	set BIT_PRINT_INFO_BOX, [hl] ; set bit before displaying list
	ld a, BAG_INFO_BOX
	ld [wTextBoxID], a
	call DisplayTextBoxID
	;;;;;;;;;;
	ld a, ITEMLISTMENU
	ld [wListMenuID], a
	ld a, [wBagSavedMenuItem]
	ldh [hCurrentMenuItem], a
	call DisplayListMenuID
	ldh a, [hCurrentMenuItem]
	ld [wBagSavedMenuItem], a
	ld a, $0
	ld [wMenuWatchMovingOutOfBounds], a
	ld [wMenuItemToSwap], a
    ;;;;;;;;;; marcelnote - display bag info box, new for bag pockets
	ld hl, wBagPocketsFlags
	res BIT_PRINT_INFO_BOX, [hl] ; reset bit when using item or exiting menu
	res BIT_BATTLE_ITEM_LIST, [hl] ; res leaves carry alone for the jp below
	;;;;;;;;;;
	jp c, DisplayBattleMenu ; go back to battle menu if an item was not selected

UseBagItem:
	; either use an item from the bag or use a safari zone item
	ld a, [wCurItem]
	ld [wNamedObjectIndex], a
	call GetItemName
	call CopyToStringBuffer
	xor a
	ld [wPseudoItemID], a
	call UseItem
	call LoadHudTilePatterns
	callfar CalcAndLoadExpBarDynamicTile ; Shin Red import Phase 9.1
	call ClearSprites
	xor a
	ldh [hCurrentMenuItem], a
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jr z, .checkIfMonCaptured

	ld a, [wActionResultOrTookBattleTurn]
	and a ; was the item used successfully?
	jp z, BagWasSelected ; if not, go back to the bag menu

	ld a, [wPlayerBattleStatus1]
	bit USING_TRAPPING_MOVE, a ; is the player using a multi-turn move like wrap?
	jr z, .checkIfMonCaptured
	ld hl, wPlayerNumAttacksLeft
	dec [hl]
	jr nz, .checkIfMonCaptured
	ld hl, wPlayerBattleStatus1
	res USING_TRAPPING_MOVE, [hl] ; not using multi-turn move any more

.checkIfMonCaptured
	ld a, [wCapturedMonSpecies]
	and a ; was the enemy mon captured with a ball?
	jr nz, .returnAfterCapturingMon

	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jr z, .returnAfterUsingItem_NoCapture
; not a safari battle
	call LoadScreenTilesFromBuffer1
	call DrawHUDsAndHPBars
	call Delay3
.returnAfterUsingItem_NoCapture

	call GBPalNormal
	and a ; reset carry
	ret

.returnAfterCapturingMon
	call GBPalNormal
	xor a
	ld [wCapturedMonSpecies], a
	ld a, $2
	ld [wBattleResult], a
	scf ; set carry
	ret

ItemsCantBeUsedHereText:
	text_far _ItemsCantBeUsedHereText
	text_end

PartyMenuOrRockOrRun:
	dec a ; was Run selected?
	jp nz, BattleMenu_RunWasSelected
; party menu or rock was selected
	call SaveScreenTilesToBuffer2
	ld a, [wBattleType]
	cp BATTLE_TYPE_SAFARI
	jr nz, .partyMenuWasSelected
; safari battle
	ld a, SAFARI_ROCK
	ld [wCurItem], a
	jp UseBagItem
.partyMenuWasSelected
	call LoadScreenTilesFromBuffer1
	xor a ; NORMAL_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	ld [wMenuItemToSwap], a
	call DisplayPartyMenu
.checkIfPartyMonWasSelected
	jp nc, .partyMonWasSelected ; if a party mon was selected, jump, else we quit the party menu
.quitPartyMenu
	call ClearSprites
	call GBPalWhiteOut
	call LoadHudTilePatterns
	; Deviation from Yume (which only hooks two of these five sites): this path
	; restores the battle screen from Buffer2 with no HUD redraw afterward, so
	; skipping the reload here would leave the "<to>"/"<BOLD_P>" glyphs sitting
	; in the EXP bar row instead of bar tiles. Idempotent and cheap either way.
	callfar CalcAndLoadExpBarDynamicTile ; Shin Red import Phase 9.1
	call LoadScreenTilesFromBuffer2
	call RunDefaultPaletteCommand
	call GBPalNormal
	jp DisplayBattleMenu
.partyMonDeselected
	hlcoord 11, 11
	ld bc, 6 * SCREEN_WIDTH + 9
	ld a, ' '
	call FillMemory
	xor a ; NORMAL_PARTY_MENU
	ld [wPartyMenuTypeOrMessageID], a
	call GoBackToPartyMenu
	jr .checkIfPartyMonWasSelected
.partyMonWasSelected
	ld a, SWITCH_STATS_CANCEL_MENU_TEMPLATE
	ld [wTextBoxID], a
	call DisplayTextBoxID
	xor a
	ldh [hCurrentMenuItem], a
	ld hl, wTopMenuItemY
	ld a, $c
	ld [hli], a ; wTopMenuItemY
	ld [hli], a ; wTopMenuItemX
	inc hl ; wTileBehindCursor
	ld a, $2
	ld [hli], a ; wMaxMenuItem
	ld a, PAD_B | PAD_A
	ld [hli], a ; wMenuWatchedKeys
	xor a
	ld [hl], a ; wLastMenuItem
	call HandleMenuInput
	bit B_PAD_B, a
	jr nz, .partyMonDeselected ; if B was pressed, jump
; A was pressed
	call PlaceUnfilledArrowMenuCursor
	ldh a, [hCurrentMenuItem]
	cp $2 ; was Cancel selected?
	jr z, .quitPartyMenu ; if so, quit the party menu entirely
	and a ; was Switch selected?
	jr z, .switchMon ; if so, jump
; Stats was selected
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	ld hl, wPartyMon1
	call ClearSprites
; display the two status screens (Up/Down steps through the party)
	farcall StatusScreenCycle
; now we need to reload the enemy mon pic
; Shin Red import Phase 6 (kep-hack placement): the status screen leaves hWhoseTurn
; on the player, so the substitute and minimize animations below redraw over the
; PLAYER's pic instead of the enemy's. Forced here at the top of the reload block so
; all three branches (substitute, minimize, plain front sprite) are covered.
	ld a, 1
	ldh [hWhoseTurn], a
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a ; does the enemy mon have a substitute?
	ld hl, AnimationSubstitute
	jr nz, .doEnemyMonAnimation
; enemy mon doesn't have substitute
	ld a, [wEnemyMonMinimized]
	and a ; has the enemy mon used Minimize?
	ld hl, AnimationMinimizeMon
	jr nz, .doEnemyMonAnimation
; enemy mon is not minimized
	ld a, [wEnemyMonSpecies]
	ld [wCurPartySpecies], a
	ld [wCurSpecies], a
	ld hl, wEnemyMon ; Phase 2R: keep the form on a mid-battle pic reload
	call PublishFormContext
	call GetMonHeader
	ld de, vFrontPic
	rfarcall LoadEnemyFrontSprite
	jr .enemyMonPicReloaded
.doEnemyMonAnimation
	ld b, BANK(AnimationSubstitute) ; BANK(AnimationMinimizeMon)
	call Bankswitch
.enemyMonPicReloaded ; enemy mon pic has been reloaded, so return to the party menu
	jp .partyMenuWasSelected
.switchMon
	ld a, [wPlayerMonNumber]
	ld d, a
	ldh a, [hWhichPokemon]
	cp d ; check if the mon to switch to is already out
	jr nz, .notAlreadyOut
; mon is already out
	call RefreshPartyMenu ; Shin Red import Phase 6: erase the leftover side menu
	ld hl, AlreadyOutText
	call PrintText
	jp .partyMonDeselected
.notAlreadyOut
	call HasMonFainted
	jp z, .partyMonDeselected ; can't switch to fainted mon
	ld a, $1
	ld [wActionResultOrTookBattleTurn], a
	call GBPalWhiteOut
	call ClearSprites
	call LoadHudTilePatterns
	callfar CalcAndLoadExpBarDynamicTile ; Shin Red import Phase 9.1
	call LoadScreenTilesFromBuffer1
	call RunDefaultPaletteCommand
	call GBPalNormal
; fall through to SwitchPlayerMon

SwitchPlayerMon:
	callfar RetreatMon
	ld c, 50
	call DelayFrames
	call AnimateRetreatingPlayerMon
	ldh a, [hWhichPokemon]
	ld [wPlayerMonNumber], a
	ld c, a
	ld b, FLAG_SET
	push bc
	ld hl, wPartyGainExpFlags
	predef FlagActionPredef
	pop bc
	ld hl, wPartyFoughtCurrentEnemyFlags
	predef FlagActionPredef
	call LoadBattleMonFromParty
	call SendOutMon
	call SaveScreenTilesToBuffer1
	ld a, $2
	ldh [hCurrentMenuItem], a
	and a
	ret

AlreadyOutText:
	text_far _AlreadyOutText
	text_end

BattleMenu_RunWasSelected:
	call LoadScreenTilesFromBuffer1
; The menu reads END: confirm, then forfeit the run as a blackout (logic in
; custom_functions/battle_menu_extras.asm). Debug keeps the old RUN body below,
; which auto-wins trainer and procedural battles.
	ld a, [wStatusFlags6]
	bit BIT_DEBUG_MODE, a
	jr nz, .debugRun
	farcall RogueConfirmEndBattle ; carry = confirmed; flags survive Bankswitch
	jp nc, DisplayBattleMenu
	jp HandlePlayerBlackOut       ; returns carry: the battle ends as a loss
.debugRun
	ld a, $3
	ldh [hCurrentMenuItem], a
	ld hl, wBattleMonSpeed
	ld de, wEnemyMonSpeed
	call TryRunningFromBattle
	ld a, 0
	ld [wForcePlayerToChooseMon], a
	ret c
	ld a, [wActionResultOrTookBattleTurn]
	and a
	ret nz ; return if the player couldn't escape
	jp DisplayBattleMenu

MoveSelectionMenu:
	ld a, [wMoveMenuType]
	dec a
	jr z, .mimicmenu
	dec a
	jr z, .relearnmenu
	jr .regularmenu

.loadmoves
	ld de, wMoves
	ld bc, NUM_MOVES
	call CopyData
	callfar FormatMovesString
	ret

.writemoves
	ld de, wMovesString
	ldh a, [hUILayoutFlags]
	set BIT_SINGLE_SPACED_LINES, a
	ldh [hUILayoutFlags], a
	call PlaceString
	ldh a, [hUILayoutFlags]
	res BIT_SINGLE_SPACED_LINES, a
	ldh [hUILayoutFlags], a
	ret

.regularmenu
	call AnyMoveToSelect
	ret z
	ld hl, wBattleMonMoves
	call .loadmoves
	hlcoord 4, 12
	ld b, 4
	ld c, 14
	di ; out of pure coincidence, it is possible for vblank to occur between the di and ei
	   ; so it is necessary to put the di ei block to not cause tearing
	call TextBoxBorder
	hlcoord 4, 12
	ld [hl], '─'
	hlcoord 10, 12
	ld [hl], '┘'
	ei
	hlcoord 6, 13
	call .writemoves
	ld b, $5
	ld a, $c
	jr .menuset
.mimicmenu
	ld hl, wEnemyMonMoves
	call .loadmoves
	hlcoord 0, 7
	ld b, 4
	ld c, 14
	call TextBoxBorder
	hlcoord 2, 8
	call .writemoves
	ld b, $1
	ld a, $7
	jr .menuset
.relearnmenu
	ldh a, [hWhichPokemon]
	ld hl, wPartyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	call .loadmoves
	hlcoord 4, 7
	ld b, 4
	ld c, 14
	call TextBoxBorder
	hlcoord 6, 8
	call .writemoves
	ld b, $5
	ld a, $7
.menuset
	ld hl, wTopMenuItemY
	ld [hli], a ; wTopMenuItemY
	ld a, b
	ld [hli], a ; wTopMenuItemX
	ld a, [wMoveMenuType]
	cp $1
	jr z, .selectedmoveknown
	ld a, $1
	jr nc, .selectedmoveknown
	ld a, [wPlayerMoveListIndex]
	inc a
.selectedmoveknown
	ldh [hCurrentMenuItem], a
	inc hl ; wTileBehindCursor untouched
	ld a, [wNumMovesMinusOne]
	inc a
	inc a
	ld [hli], a ; wMaxMenuItem
	ld a, [wMoveMenuType]
	dec a
	ld b, PAD_UP | PAD_DOWN | PAD_A
	jr z, .matchedkeyspicked
	dec a
	ld b, PAD_UP | PAD_DOWN | PAD_A | PAD_B
	jr z, .matchedkeyspicked
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr z, .matchedkeyspicked
	; Disable left, right, and START buttons in regular battles.
	ld a, [wStatusFlags7]
	bit BIT_TEST_BATTLE, a
	ld b, ~(PAD_LEFT | PAD_RIGHT | PAD_START)
	jr z, .matchedkeyspicked
	ld b, PAD_CTRL_PAD | PAD_BUTTONS
.matchedkeyspicked
	ld a, b
	ld [hli], a ; wMenuWatchedKeys
	ld a, [wMoveMenuType]
	cp $1
	jr z, .movelistindex1
	ld a, [wPlayerMoveListIndex]
	inc a
.movelistindex1
	ld [hl], a
; fallthrough

SelectMenuItem:
	ld a, [wMoveMenuType]
	and a
	jr z, .battleselect
	dec a
	jr nz, .select
	hlcoord 1, 14
	ld de, WhichTechniqueString
	call PlaceString
	jr .select
.battleselect
	; Hide move swap cursor in TestBattle.
	ld a, [wStatusFlags7]
	bit BIT_TEST_BATTLE, a
	; This causes PrintMenuItem to not run in TestBattle.
	; MoveSelectionMenu still draws part of its window, an issue
	; which did not seem to exist in the Japanese versions.
	jr nz, .select
	farcall PrintMenuItem
	ld a, [wMenuItemToSwap]
	and a
	jr z, .select
	hlcoord 5, 13
	dec a
	ld bc, SCREEN_WIDTH
	call AddNTimes
	ld [hl], '▷'
.select
	ld hl, hUILayoutFlags
	set BIT_DOUBLE_SPACED_MENU, [hl]
	call HandleMenuInput
	ld hl, hUILayoutFlags
	res BIT_DOUBLE_SPACED_MENU, [hl]
	bit B_PAD_UP, a
	jp nz, SelectMenuItem_CursorUp
	bit B_PAD_DOWN, a
	jp nz, SelectMenuItem_CursorDown
	bit B_PAD_SELECT, a
	jp nz, SwapMovesInMenu
	bit B_PAD_B, a
	push af
	xor a
	ld [wMenuItemToSwap], a
	ldh a, [hCurrentMenuItem]
	dec a
	ldh [hCurrentMenuItem], a
	ld b, a
	ld a, [wMoveMenuType]
	dec a ; if not mimic
	jr nz, .notB
	pop af
	ret
.notB
	dec a
	ld a, b
	ld [wPlayerMoveListIndex], a
	jr nz, .moveselected
	pop af
	ret
.moveselected
	pop af
	ret nz
	ld hl, wBattleMonPP
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld b, $0
	add hl, bc
	ld a, [hl]
	and PP_MASK
	jr z, .noPP
	ld a, [wPlayerDisabledMove]
	swap a
	and $f
	dec a
	cp c
	jr z, .disabled
	ld a, [wPlayerBattleStatus3]
	bit TRANSFORMED, a
	jr nz, .transformedMoveSelected
.transformedMoveSelected ; pointless
	; Allow moves copied by Transform to be used.
	ldh a, [hCurrentMenuItem]
	ld hl, wBattleMonMoves
	ld c, a
	ld b, $0
	add hl, bc
	ld a, [hl]
	ld [wPlayerSelectedMove], a
	; Test battles normally source their move from the host-controlled byte.
	; Mirror a real menu choice so FIGHT 2 remains playable by a human too.
	ld [wTestBattlePlayerSelectedMove], a
	; GetCurrentMove picks a side by hWhoseTurn, and at the move menu that can
	; still be 1 (enemy send-out animation, or the enemy moved last). It then
	; loaded the ENEMY's move, so Body Armor checked a stale wPlayerMovePower;
	; and with wEnemySelectedMove = 0 (fresh boot) its dec a -> 255 sent GetName
	; 255 names past MoveNames and CopyString wiped all of WRAM with $7F.
	; Force the player side for this check only, then restore hWhoseTurn.
	ldh a, [hWhoseTurn]
	push af
	xor a
	ldh [hWhoseTurn], a
	call GetCurrentMove
	farcall BattleMenuRefusesSelectedMove ; carry = blocked (Body Armor, Sleep Clause warning)
	pop bc                      ; b = saved hWhoseTurn; pop bc leaves F intact
	ld a, b
	ldh [hWhoseTurn], a         ; ldh leaves carry intact
	jp c, MoveSelectionMenu
.moveAccepted
	xor a
	ret
.disabled
	ld hl, MoveDisabledText
	jr .print
.noPP
	ld hl, MoveNoPPText
.print
	call PrintText
	call LoadScreenTilesFromBuffer1
	jp MoveSelectionMenu

MoveNoPPText:
	text_far _MoveNoPPText
	text_end

MoveDisabledText:
	text_far _MoveDisabledText
	text_end

WhichTechniqueString:
	db "WHICH TECHNIQUE?@"

SelectMenuItem_CursorUp:
	ldh a, [hCurrentMenuItem]
	and a
	jp nz, SelectMenuItem
	call EraseMenuCursor
	ld a, [wNumMovesMinusOne]
	inc a
	ldh [hCurrentMenuItem], a
	jp SelectMenuItem

SelectMenuItem_CursorDown:
	ldh a, [hCurrentMenuItem]
	ld b, a
	ld a, [wNumMovesMinusOne]
	inc a
	inc a
	cp b
	jp nz, SelectMenuItem
	call EraseMenuCursor
	ld a, $1
	ldh [hCurrentMenuItem], a
	jp SelectMenuItem

AnyMoveToSelect:
; return z and Struggle as the selected move if all moves have 0 PP and/or are disabled
	ld a, STRUGGLE
	ld [wPlayerSelectedMove], a
	ld a, [wPlayerDisabledMove]
	and a
	ld hl, wBattleMonPP
	jr nz, .handleDisabledMove
	ld a, [hli]
	or [hl]
	inc hl
	or [hl]
	inc hl
	or [hl]
	and PP_MASK
	ret nz
	jr .noMovesLeft
.handleDisabledMove
	swap a
	and $f ; get disabled move
	ld b, a
	ld d, NUM_MOVES + 1
	xor a
.handleDisabledMovePPLoop
	dec d
	jr z, .allMovesChecked
	ld c, [hl] ; get move PP
	inc hl
	dec b ; is this the disabled move?
	jr z, .handleDisabledMovePPLoop ; if so, ignore its PP value
	or c
	jr .handleDisabledMovePPLoop
.allMovesChecked
	; Shin Red import Phase 13.1: mask off the PP Up bits as the no-Disable path
	; above does. Plain `and a` counted a 0-PP move with PP Ups as having PP, so
	; Struggle never triggered and the player was left with nothing selectable.
	and PP_MASK ; any PP left?
	ret nz ; return if a move has PP left
.noMovesLeft
	ld hl, NoMovesLeftText
	call PrintText
	ld c, 60
	call DelayFrames
	xor a
	ret

NoMovesLeftText:
	text_far _NoMovesLeftText
	text_end

SwapMovesInMenu:
	ld a, [wMenuItemToSwap]
	and a
	jr z, .noMenuItemSelected
	ld hl, wBattleMonMoves
	call .swapBytes ; swap moves
	ld hl, wBattleMonPP
	call .swapBytes ; swap move PP
; update the index of the disabled move if necessary
	ld hl, wPlayerDisabledMove
	ld a, [hl]
	swap a
	and $f
	ld b, a
	ldh a, [hCurrentMenuItem]
	cp b
	jr nz, .next
	ld a, [hl]
	and $f
	ld b, a
	ld a, [wMenuItemToSwap]
	swap a
	add b
	ld [hl], a
	jr .swapMovesInPartyMon
.next
	ld a, [wMenuItemToSwap]
	cp b
	jr nz, .swapMovesInPartyMon
	ld a, [hl]
	and $f
	ld b, a
	ldh a, [hCurrentMenuItem]
	swap a
	add b
	ld [hl], a
.swapMovesInPartyMon
	ld hl, wPartyMon1Moves
	ld a, [wPlayerMonNumber]
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	push hl
	call .swapBytes ; swap moves
	pop hl
	ld bc, MON_PP - MON_MOVES
	add hl, bc
	call .swapBytes ; swap move PP
	farcall AISwapRevealedMoveSlots ; the AI's revealed-move bits follow the moves
	xor a
	ld [wMenuItemToSwap], a ; deselect the item
	jp MoveSelectionMenu
.swapBytes
	push hl
	ld a, [wMenuItemToSwap]
	dec a
	ld c, a
	ld b, 0
	add hl, bc
	ld d, h
	ld e, l
	pop hl
	ldh a, [hCurrentMenuItem]
	dec a
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [de]
	ld b, [hl]
	ld [hl], a
	ld a, b
	ld [de], a
	ret
.noMenuItemSelected
	ldh a, [hCurrentMenuItem]
	ld [wMenuItemToSwap], a ; select the current menu item for swapping
	jp MoveSelectionMenu

SelectEnemyMove:
	ld a, [wLinkState]
	sub LINK_STATE_BATTLING
	jr nz, .noLinkBattle
; link battle
	call SaveScreenTilesToBuffer1
	call LinkBattleExchangeData
	call LoadScreenTilesFromBuffer1
	ld a, [wSerialExchangeNybbleReceiveData]
	cp LINKBATTLE_STRUGGLE
	jp z, .linkedOpponentUsedStruggle
	cp LINKBATTLE_NO_ACTION
	jr z, .unableToSelectMove
	cp 4
	ret nc
	ld [wEnemyMoveListIndex], a
	ld c, a
	ld hl, wEnemyMonMoves
	ld b, 0
	add hl, bc
	ld a, [hl]
	jr .done
.noLinkBattle
	ld a, [wEnemyBattleStatus2]
	and (1 << NEEDS_TO_RECHARGE) | (1 << USING_RAGE) ; need to recharge or using rage
	ret nz
	ld hl, wEnemyBattleStatus1
	ld a, [hl]
	and (1 << CHARGING_UP) | (1 << THRASHING_ABOUT) ; using a charging move or thrash/petal dance
	ret nz
	ld a, [wEnemyMonStatus]
	and SLP_MASK ; a faster Fire move can thaw the enemy before execution
	ret nz
	ld a, [wEnemyBattleStatus1]
	and (1 << USING_TRAPPING_MOVE) | (1 << STORING_ENERGY) ; using a trapping move like wrap or bide
	ret nz
	ld a, [wPlayerBattleStatus1]
	bit USING_TRAPPING_MOVE, a ; caught in player's trapping move (e.g. wrap)
	jr z, .canSelectMove
.unableToSelectMove
	ld a, $ff
	jr .done
.canSelectMove
	; Struggle with no PP left, else the AI's (or a wild mon's random) choice
	; among moves with PP: enemies spend PP since 2026-10-20. In bank $2C
	; (enemy_move_pp.asm) because Battle Core is full; it also covers a mon with
	; no moves at all (the moveless-Ditto freeze), which has no PP either.
	farcall ChooseEnemyMove
	ld a, [wEnemySelectedMove] ; through .done, which the harness hooks
.done
	ld [wEnemySelectedMove], a
	ret
.linkedOpponentUsedStruggle
	ld a, STRUGGLE
	jr .done

; this appears to exchange data with the other gameboy during link battles
LinkBattleExchangeData:
	ld a, $ff
	ld [wSerialExchangeNybbleReceiveData], a
	ld a, [wPlayerMoveListIndex]
	cp LINKBATTLE_RUN ; is the player running from battle?
	jr z, .doExchange
	ld a, [wActionResultOrTookBattleTurn]
	and a ; is the player switching in another mon?
	jr nz, .switching
; the player used a move
	ld a, [wPlayerSelectedMove]
	cp STRUGGLE
	ld b, LINKBATTLE_STRUGGLE
	jr z, .next
	dec b ; LINKBATTLE_NO_ACTION
	ASSERT CANNOT_MOVE == $ff
	inc a
	jr z, .next
	ld a, [wPlayerMoveListIndex]
	jr .doExchange
.switching
	ldh a, [hWhichPokemon]
	add 4
	ld b, a
.next
	ld a, b
.doExchange
	ld [wSerialExchangeNybbleSendData], a
	vc_hook Wireless_start_exchange
	callfar PrintWaitingText
.syncLoop1
	call Serial_ExchangeNybble
	call DelayFrame
	ld a, [wSerialExchangeNybbleReceiveData]
	inc a
	jr z, .syncLoop1
	vc_hook Wireless_end_exchange
	vc_patch Wireless_net_delay_1
IF DEF(_RED_VC) || DEF(_BLUE_VC)
	ld b, 26
ELSE
	ld b, 10
ENDC
	vc_patch_end
.syncLoop2
	call DelayFrame
	call Serial_ExchangeNybble
	dec b
	jr nz, .syncLoop2
	vc_hook Wireless_start_send_zero_bytes
	vc_patch Wireless_net_delay_2
IF DEF(_RED_VC) || DEF(_BLUE_VC)
	ld b, 26
ELSE
	ld b, 10
ENDC
	vc_patch_end
.syncLoop3
	call DelayFrame
	call Serial_SendZeroByte
	dec b
	jr nz, .syncLoop3
	vc_hook Wireless_end_send_zero_bytes
	ret

ExecutePlayerMove:
	xor a
	ld [wMoveDidntMiss], a ; clear both hit bits even if the player cannot act
	ldh [hWhoseTurn], a ; set player's turn
	ld a, [wPlayerSelectedMove]
	ASSERT CANNOT_MOVE == $ff
	inc a
	jp z, ExecutePlayerMoveDone ; if the player cannot move, skip most of their turn
	xor a
	ld [wMoveMissed], a
	ld [wMonIsDisobedient], a
	ld a, EFFECTIVE
	ld [wDamageMultipliers], a
	ld a, [wActionResultOrTookBattleTurn]
	and a ; has the player already used the turn (e.g. by using an item, trying to run or switching pokemon)
	jp nz, ExecutePlayerMoveDone
	call PrintGhostText
	jp z, ExecutePlayerMoveDone
	call CheckPlayerStatusConditions
	jr nz, .playerHasNoSpecialCondition
	jp hl
.playerHasNoSpecialCondition
	call GetCurrentMove
	ld hl, wPlayerBattleStatus1
	bit CHARGING_UP, [hl] ; charging up for attack
	jr nz, PlayerCanExecuteChargingMove
	call CheckForDisobedience
	jp z, ExecutePlayerMoveDone

CheckIfPlayerNeedsToChargeUp:
	ld a, [wPlayerMoveEffect]
	cp CHARGE_EFFECT
	jp z, JumpMoveEffect
	cp FLY_EFFECT
	jp z, JumpMoveEffect
	jr PlayerCanExecuteMove

; in-battle stuff
PlayerCanExecuteChargingMove:
	ld hl, wPlayerBattleStatus1
	res CHARGING_UP, [hl] ; reset charging up and invulnerability statuses if mon was charging up for an attack
	                    ; being fully paralyzed or hurting oneself in confusion removes charging up status
	                    ; resulting in the Pokemon being invulnerable for the whole battle
	res INVULNERABLE, [hl]
PlayerCanExecuteMove:
	farcall BridgePrepareRepeatAction
	call DisplayUsedMoveText
	farcall AITrackSeenPlayerMove ; AI Overhaul Phase 7: record this move as
	                              ; revealed for fair-play tiers. No args in
	                              ; or out - see ai_fairplay.asm.
	ld hl, DecrementPP
	ld de, wPlayerSelectedMove ; pointer to the move just used
	ld b, BANK(DecrementPP)
	call Bankswitch
	ld a, [wPlayerMoveEffect] ; effect of the move just used
	ld hl, ResidualEffects1
	ld de, 1
	call IsInArray
	jp c, JumpMoveEffect ; ResidualEffects1 moves skip damage calculation and accuracy tests
	                    ; unless executed as part of their exclusive effect functions
	ld a, [wPlayerMoveEffect]
	ld hl, SpecialEffectsCont
	ld de, 1
	call IsInArray
	call c, JumpMoveEffect ; execute the effects of SpecialEffectsCont moves (e.g. Wrap, Thrash) but don't skip anything
PlayerCalcMoveDamage:
	ld a, [wPlayerMoveEffect]
	ld hl, SetDamageEffects
	ld de, 1
	call IsInArray
	jp c, .moveHitTest ; SetDamageEffects moves (e.g. Seismic Toss and Super Fang) skip damage calculation
	; Shin Red import Phase 4 (4.24): this jump also skips AdjustDamageForMoveType
	; below, so fixed-damage moves ignore type immunities - Seismic Toss (NORMAL)
	; damages GHOSTs and Night Shade (GHOST) damages NORMALs. shinpokered fixes
	; this by removing the bypass entirely and routing these moves through the
	; normal pipeline. DELIBERATELY NOT IMPORTED (2026-08-18): it
	; is a balance nerf rather than a bug, and shinred's shape is a large
	; restructure of this routine. The other three fixed-damage items on that
	; plan line were all measured N/A here - see ShinRed_Tracker.md item 4.24.
	call CriticalHitTest
	call HandleCounterMove
	jr z, HandleIfPlayerMoveMissed
	call GetDamageVarsForPlayerAttack
	call CalculateDamage
	jp z, PlayerCheckIfFlyOrChargeEffect ; for moves with 0 BP, skip any further damage calculation and, for now, skip MoveHitTest
	               ; for these moves, accuracy tests will only occur if they are called as part of the effect itself
	call AdjustDamageForMoveType
	call RandomizeDamage
.moveHitTest
	call MoveHitTest
HandleIfPlayerMoveMissed:
	ld a, [wMoveMissed]
	and a
	jr z, GetPlayerAnimationType
	ld a, [wPlayerMoveEffect]
	sub EXPLODE_EFFECT
	jr z, PlayPlayerMoveAnimation ; don't play any animation if the move missed, unless it was EXPLODE_EFFECT
	jr PlayerCheckIfFlyOrChargeEffect
GetPlayerAnimationType:
	ld a, [wPlayerMoveEffect]
	and a
	ld a, ANIMATIONTYPE_BLINK_ENEMY_MON_SPRITE ; move has no effect other than dealing damage
	jr z, PlayPlayerMoveAnimation
	ld a, ANIMATIONTYPE_SHAKE_SCREEN_HORIZONTALLY_LIGHT ; move has effect
PlayPlayerMoveAnimation:
	push af
	ld a, [wPlayerBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	ld hl, HideSubstituteShowMonAnim
	ld b, BANK(HideSubstituteShowMonAnim)
	call nz, Bankswitch
	pop af
	ld [wAnimationType], a
	ld a, [wPlayerMoveNum]
	call PlayMoveAnimation
	call HandleExplodingAnimation
	call DrawPlayerHUDAndHPBar
	ld a, [wPlayerBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	ld hl, ReshowSubstituteAnim
	ld b, BANK(ReshowSubstituteAnim)
	call nz, Bankswitch
	jr MirrorMoveCheck
PlayerCheckIfFlyOrChargeEffect:
	ld c, 30
	call DelayFrames
	ld a, [wPlayerMoveEffect]
	cp FLY_EFFECT
	jr z, .playAnim
	cp CHARGE_EFFECT
	jr z, .playAnim
	jr MirrorMoveCheck
.playAnim
	xor a
	ld [wAnimationType], a
	ld a, STATUS_AFFECTED_ANIM
	call PlayMoveAnimation
MirrorMoveCheck:
	ld a, [wPlayerMoveEffect]
	cp MIRROR_MOVE_EFFECT
	jr nz, .metronomeCheck
	call MirrorMoveCopyMove
	jp z, ExecutePlayerMoveDone
	xor a
	ld [wMonIsDisobedient], a
	jp CheckIfPlayerNeedsToChargeUp ; if Mirror Move was successful go back to damage calculation for copied move
.metronomeCheck
	cp METRONOME_EFFECT
	jr nz, .next
	call MetronomePickMove
	jp CheckIfPlayerNeedsToChargeUp ; Go back to damage calculation for the move picked by Metronome
.next
	ld a, [wPlayerMoveEffect]
	ld hl, ResidualEffects2
	ld de, 1
	call IsInArray
	jp c, JumpMoveEffect ; done here after executing effects of ResidualEffects2
	ld a, [wMoveMissed]
	and a
	jr z, .moveDidNotMiss
	call PrintMoveFailureText
	ld a, [wPlayerMoveEffect]
	cp EXPLODE_EFFECT ; even if Explosion or Selfdestruct missed, its effect still needs to be activated
	jr z, .notDone
	jp ExecutePlayerMoveDone ; otherwise, we're done if the move missed
.moveDidNotMiss
	call ApplyAttackToEnemyPokemon
	call PrintCriticalOHKOText
	callfar DisplayEffectiveness
	ld hl, wMoveDidntMiss
	set 0, [hl] ; a hit includes damage absorbed by Substitute
.notDone
	ld a, [wPlayerMoveEffect]
	ld hl, AlwaysHappenSideEffects
	ld de, 1
	call IsInArray
	call c, JumpMoveEffect ; not done after executing effects of AlwaysHappenSideEffects
	ld hl, wEnemyMonHP
	ld a, [hli]
	ld b, [hl]
	or b
	ret z ; don't do anything else if the enemy fainted
	call HandleBuildingRage

	ld hl, wPlayerBattleStatus1
	bit ATTACKING_MULTIPLE_TIMES, [hl]
	jr z, .executeOtherEffects
	ld a, [wPlayerNumAttacksLeft]
	dec a
	ld [wPlayerNumAttacksLeft], a
	jp nz, GetPlayerAnimationType ; for multi-hit moves, apply attack until PlayerNumAttacksLeft hits 0 or the enemy faints.
	                             ; damage calculation and accuracy tests only happen for the first hit
	res ATTACKING_MULTIPLE_TIMES, [hl] ; clear attacking multiple times status when all attacks are over
	ld hl, MultiHitText
	call PrintText
	xor a
	ld [wPlayerNumHits], a
.executeOtherEffects
	ld a, [wPlayerMoveEffect]
	and a
	jp z, ExecutePlayerMoveDone
	ld hl, SpecialEffects
	ld de, 1
	call IsInArray
	call nc, JumpMoveEffect ; move effects not included in SpecialEffects or in either of the ResidualEffect arrays,
	; which are the effects not covered yet. Rage effect will be executed for a second time (though it's irrelevant).
	; Includes side effects that only need to be called if the target didn't faint.
	; Responsible for executing Twineedle's second side effect (poison).
	jp ExecutePlayerMoveDone

MultiHitText:
	text_far _MultiHitText
	text_end

ExecutePlayerMoveDone:
	xor a
	ld [wActionResultOrTookBattleTurn], a
	ld b, 1
	ret

PrintGhostText:
; print the ghost battle messages
	call IsGhostBattle
	ret nz
	ldh a, [hWhoseTurn]
	and a
	jr nz, .Ghost
	ld a, [wBattleMonStatus] ; player's turn
	and (1 << FRZ) | SLP_MASK
	ret nz
	ld hl, ScaredText
	call PrintText
	xor a
	ret
.Ghost ; ghost's turn
	ld hl, GetOutText
	call PrintText
	xor a
	ret

ScaredText:
	text_far _ScaredText
	text_end

GetOutText:
	text_far _GetOutText
	text_end

IsGhostBattle:
; Always reports "not a ghost battle". The vanilla unidentified-ghost gimmick
; was removed 2026-09-03: it is of no use to Red Rogue, and its MON_GHOST
; pseudo-species was reclaimed as a real species index.
;
; The routine is kept rather than deleted because three callers test its Z flag
; (TryRunningFromBattle and PrintGhostText here, plus the Poke Ball capture path
; in engine/items/item_effects.asm); returning NZ makes every one of them take
; its ordinary non-ghost branch with no further edits.
;
; Worth knowing if this is ever revisited: the gimmick was effectively always-on
; in Red Rogue anyway. It gated on the player lacking a SILPH_SCOPE, and the
; only Silph Scope in the game is the Rocket Hideout B4F ball, which
; data/maps/toggleable_objects.asm ships toggled OFF.
	ld a, 1
	and a
	ret

; checks for various status conditions affecting the player mon
; stores whether the mon cannot use a move this turn in Z flag
CheckPlayerStatusConditions:
	ld hl, wBattleMonStatus
	ld a, [hl]
	and SLP_MASK
	jr z, .FrozenCheck
; sleeping
	dec a
	ld [wBattleMonStatus], a ; decrement number of turns left
	and a
	jr z, .WakeUp ; if the number of turns hit 0, wake up
; fast asleep
	xor a
	ld [wAnimationType], a
	ld a, SLP_PLAYER_ANIM
	call PlayMoveAnimation
	ld hl, FastAsleepText
	call PrintText
	jr .sleepDone
.WakeUp
	ld hl, WokeUpText
	call PrintText
.sleepDone
	xor a
	ld [wPlayerUsedMove], a
	ld hl, ExecutePlayerMoveDone ; player can't move this turn
	jp .returnToHL

.FrozenCheck
	bit FRZ, [hl] ; frozen?
	jr z, .HeldInPlaceCheck
	ld hl, IsFrozenText
	call PrintText
	xor a
	ld [wPlayerUsedMove], a
	ld hl, ExecutePlayerMoveDone ; player can't move this turn
	jp .returnToHL

.HeldInPlaceCheck
	ld a, [wEnemyBattleStatus1]
	bit USING_TRAPPING_MOVE, a ; is enemy using a multi-turn move like wrap?
	jp z, .FlinchedCheck
	ld hl, CantMoveText
	call PrintText
	ld hl, ExecutePlayerMoveDone ; player can't move this turn
	jp .returnToHL

.FlinchedCheck
	ld hl, wPlayerBattleStatus1
	bit FLINCHED, [hl]
	jp z, .HyperBeamCheck
	res FLINCHED, [hl] ; reset player's flinch status
	ld hl, FlinchedText
	call PrintText
	ld hl, ExecutePlayerMoveDone ; player can't move this turn
	jp .returnToHL

.HyperBeamCheck
	ld hl, wPlayerBattleStatus2
	bit NEEDS_TO_RECHARGE, [hl]
	jr z, .AnyMoveDisabledCheck
	res NEEDS_TO_RECHARGE, [hl] ; reset player's recharge status
	ld hl, MustRechargeText
	call PrintText
	ld hl, ExecutePlayerMoveDone ; player can't move this turn
	jp .returnToHL

.AnyMoveDisabledCheck
	ld hl, wPlayerDisabledMove
	ld a, [hl]
	and a
	jr z, .ConfusedCheck
	predef DisableCounterFixup ; Shin Red import Phase 13.7; returns hl intact
	ld a, [hl]
	dec a
	ld [hl], a
	and $f ; did Disable counter hit 0?
	jr nz, .ConfusedCheck
	ld [hl], a
	ld [wPlayerDisabledMoveNumber], a
	ld hl, DisabledNoMoreText
	call PrintText

.ConfusedCheck
	ld a, [wPlayerBattleStatus1]
	add a ; is player confused?
	jr nc, .TriedToUseDisabledMoveCheck
	ld hl, wPlayerConfusedCounter
	dec [hl]
	jr nz, .IsConfused
	ld hl, wPlayerBattleStatus1
	res CONFUSED, [hl] ; if confused counter hit 0, reset confusion status
	ld hl, ConfusedNoMoreText
	call PrintText
	jr .TriedToUseDisabledMoveCheck
.IsConfused
	ld hl, IsConfusedText
	call PrintText
	xor a
	ld [wAnimationType], a
	ld a, CONF_PLAYER_ANIM
	call PlayMoveAnimation
	call BattleRandom
	cp 50 percent + 1 ; chance to hurt itself
	jr c, .TriedToUseDisabledMoveCheck
	ld hl, wPlayerBattleStatus1
	ld a, [hl]
	and 1 << CONFUSED ; if mon hurts itself, clear every other status from wPlayerBattleStatus1
	ld [hl], a
	call HandleSelfConfusionDamage
	jr .MonHurtItselfOrFullyParalysed

.TriedToUseDisabledMoveCheck
; prevents a disabled move that was selected before being disabled from being used
	ld a, [wPlayerDisabledMoveNumber]
	and a
	jr z, .ParalysisCheck
	ld hl, wPlayerSelectedMove
	cp [hl]
	jr nz, .ParalysisCheck
	call PrintMoveIsDisabledText
	ld hl, ExecutePlayerMoveDone ; if a disabled move was somehow selected, player can't move this turn
	jp .returnToHL

.ParalysisCheck
	ld hl, wBattleMonStatus
	bit PAR, [hl]
	jr z, .BideCheck
	call BattleRandom
	cp 25 percent ; chance to be fully paralyzed
	jr nc, .BideCheck
	ld hl, FullyParalyzedText
	call PrintText

.MonHurtItselfOrFullyParalysed
	ld hl, wPlayerBattleStatus1
	ld a, [hl]
	; clear bide, thrashing, charging up, and trapping moves such as warp (already cleared for confusion damage)
	and ~((1 << STORING_ENERGY) | (1 << THRASHING_ABOUT) | (1 << CHARGING_UP) | (1 << USING_TRAPPING_MOVE) | (1 << INVULNERABLE))
	ld [hl], a
	ld a, [wPlayerMoveEffect]
	cp FLY_EFFECT
	jr z, .FlyOrChargeEffect
	cp CHARGE_EFFECT
	jr z, .FlyOrChargeEffect
	jr .NotFlyOrChargeEffect

.FlyOrChargeEffect
	xor a
	ld [wAnimationType], a
	ld a, STATUS_AFFECTED_ANIM
	call PlayMoveAnimation
.NotFlyOrChargeEffect
	ld hl, ExecutePlayerMoveDone
	jp .returnToHL ; if using a two-turn move, we need to recharge the first turn

.BideCheck
	ld hl, wPlayerBattleStatus1
	bit STORING_ENERGY, [hl] ; is mon using bide?
	jr z, .ThrashingAboutCheck
	xor a
	ld [wPlayerMoveNum], a
	; damage taken is accumulated as each hit lands (BideStoreDamage)
	ld hl, wPlayerNumAttacksLeft
	dec [hl] ; did Bide counter hit 0?
	jr z, .UnleashEnergy
	ld hl, ExecutePlayerMoveDone
	jp .returnToHL ; unless mon unleashes energy, can't move this turn
.UnleashEnergy
	ld hl, wPlayerBattleStatus1
	res STORING_ENERGY, [hl] ; not using bide any more
	ld hl, UnleashedEnergyText
	call PrintText
	ld a, 1
	ld [wPlayerMovePower], a
	ld hl, wPlayerBideAccumulatedDamage + 1
	ld a, [hld]
	add a
	ld b, a
	ld [wDamage + 1], a
	ld a, [hl]
	rl a ; double the damage
	ld [wDamage], a
	or b
	jr nz, .next
	ld a, 1
	ld [wMoveMissed], a
.next
	xor a
	ld [hli], a
	ld [hl], a
	ld a, BIDE
	ld [wPlayerMoveNum], a
	ld hl, HandleIfPlayerMoveMissed ; skip damage calculation, DecrementPP and MoveHitTest
	jp .returnToHL

.ThrashingAboutCheck
	bit THRASHING_ABOUT, [hl] ; is mon using thrash or petal dance?
	jr z, .MultiturnMoveCheck
	ld a, THRASH
	ld [wPlayerMoveNum], a
	ld hl, ThrashingAboutText
	call PrintText
	ld hl, wPlayerNumAttacksLeft
	dec [hl] ; did Thrashing About counter hit 0?
	ld hl, PlayerCalcMoveDamage ; skip DecrementPP
	jp nz, .returnToHL
	push hl
	ld hl, wPlayerBattleStatus1
	res THRASHING_ABOUT, [hl] ; no longer thrashing about
	set CONFUSED, [hl] ; confused
	call BattleRandom
	and 3
	inc a
	inc a ; confused for 2-5 turns
	ld [wPlayerConfusedCounter], a
	pop hl ; skip DecrementPP
	jp .returnToHL

.MultiturnMoveCheck
	bit USING_TRAPPING_MOVE, [hl] ; is mon using multi-turn move?
	jp z, .RageCheck
	ld hl, AttackContinuesText
	call PrintText
	ld a, [wPlayerNumAttacksLeft]
	dec a
	ld [wPlayerNumAttacksLeft], a
	ld hl, GetPlayerAnimationType ; skip damage calculation (deal damage equal to last hit),
	                              ; DecrementPP and MoveHitTest
	jp nz, .returnToHL  ; redundant leftover code, the case wEnemyNumAttacksLeft == 0
						; is handled within CheckNumAttacksLeft
	jp .returnToHL

.RageCheck
	ld a, [wPlayerBattleStatus2]
	bit USING_RAGE, a ; is mon using rage?
	jp z, .checkPlayerStatusConditionsDone ; if we made it this far, mon can move normally this turn
	ld a, RAGE
	ld [wNamedObjectIndex], a
	call GetMoveName
	call CopyToStringBuffer
	xor a
	ld [wPlayerMoveEffect], a
	ld hl, PlayerCanExecuteMove
	jp .returnToHL

.returnToHL
	xor a
	ret

.checkPlayerStatusConditionsDone
	ld a, $1
	and a
	ret

FastAsleepText:
	text_far _FastAsleepText
	text_end

WokeUpText:
	text_far _WokeUpText
	text_end

IsFrozenText:
	text_far _IsFrozenText
	text_end

FullyParalyzedText:
	text_far _FullyParalyzedText
	text_end

FlinchedText:
	text_far _FlinchedText
	text_end

MustRechargeText:
	text_far _MustRechargeText
	text_end

DisabledNoMoreText:
	text_far _DisabledNoMoreText
	text_end

IsConfusedText:
	text_far _IsConfusedText
	text_end

HurtItselfText:
	text_far _HurtItselfText
	text_end

ConfusedNoMoreText:
	text_far _ConfusedNoMoreText
	text_end

UnleashedEnergyText:
	text_far _UnleashedEnergyText
	text_end

ThrashingAboutText:
	text_far _ThrashingAboutText
	text_end

AttackContinuesText:
	text_far _AttackContinuesText
	text_end

CantMoveText:
	text_far _CantMoveText
	text_end

PrintMoveIsDisabledText:
	ld hl, wPlayerSelectedMove
	ld de, wPlayerBattleStatus1
	ldh a, [hWhoseTurn]
	and a
	jr z, .removeChargingUp
	inc hl
	ld de, wEnemyBattleStatus1
.removeChargingUp
	ld a, [de]
	res CHARGING_UP, a ; end the pokemon's
	ld [de], a
	ld a, [hl]
	ld [wNamedObjectIndex], a
	call GetMoveName
	ld hl, MoveIsDisabledText
	jp PrintText

MoveIsDisabledText:
	text_far _MoveIsDisabledText
	text_end

HandleSelfConfusionDamage:
	ld hl, HurtItselfText
	call PrintText
	ld hl, wEnemyMonDefense
	ld a, [hli]
	push af
	ld a, [hld]
	push af
	ld a, [wBattleMonDefense]
	ld [hli], a
	ld a, [wBattleMonDefense + 1]
	ld [hl], a
	ld hl, wPlayerMoveEffect
	push hl
	ld a, [hl]
	push af
	xor a
	ld [hli], a
	ld [wCriticalHitOrOHKO], a ; self-inflicted confusion damage can't be a Critical Hit
	ld a, 40 ; 40 base power
	ld [hli], a
	xor a
	ld [hl], a
	call GetDamageVarsForPlayerAttack
	call CalculateDamage ; ignores AdjustDamageForMoveType (type-less damage), RandomizeDamage,
	                     ; and MoveHitTest (always hits)
	pop af
	pop hl
	ld [hl], a
	ld hl, wEnemyMonDefense + 1
	pop af
	ld [hld], a
	pop af
	ld [hl], a
	xor a
	ld [wAnimationType], a
	inc a
	ldh [hWhoseTurn], a
	call PlayMoveAnimation
	call DrawPlayerHUDAndHPBar
	xor a
	ldh [hWhoseTurn], a
	call ApplyDamageToPlayerPokemon.directDamage
	jp ZeroLastDamage

INCLUDE "engine/battle/used_move_text.asm"

PrintMoveFailureText:
	ld de, wPlayerMoveEffect
	ldh a, [hWhoseTurn]
	and a
	jr z, .playersTurn
	ld de, wEnemyMoveEffect
.playersTurn
	ld hl, DoesntAffectMonText
	ld a, [wDamageMultipliers]
	and EFFECTIVENESS_MASK
	jr z, .gotTextToPrint
	ld hl, AttackMissedText
; WIP: NoScratchText miss-text feature, paused - overflows the _DEBUG build's
; Battle Core bank by 1 byte with no further room to trim (see ROM_BIBLE.md,
; 2026-09-02 entry). Cheapest thing to cut if this bank ever needs a byte back.
IF 0
	ld a, [wMoveMissed]
	cp MOVE_MISSED_NO_DAMAGE
	jr nz, .checkFailedOHKO
	ld hl, NoScratchText
	jr .gotTextToPrint
.checkFailedOHKO
ENDC
	ld a, [wCriticalHitOrOHKO]
	cp $ff
	jr nz, .gotTextToPrint
	ld hl, UnaffectedText
.gotTextToPrint
	push de
	call PrintText
	xor a
	ld [wCriticalHitOrOHKO], a
	pop de
	ld a, [de]
	cp JUMP_KICK_EFFECT
	ret nz

	; if you get here, the mon used jump kick or hi jump kick and missed
	ld hl, wDamage ; since the move missed, wDamage will always contain 0 at this point.
	                ; Thus, recoil damage will always be equal to 1
	                ; even if it was intended to be potential damage/8.
	ld a, [hli]
	ld b, [hl]
	srl a
	rr b
	srl a
	rr b
	srl a
	rr b
	ld [hl], b
	dec hl
	ld [hli], a
	or b
	jr nz, .applyRecoil
	inc a
	ld [hl], a
.applyRecoil
	ld hl, KeptGoingAndCrashedText
	call PrintText
	ld b, $4
	predef PredefShakeScreenHorizontally
	ldh a, [hWhoseTurn]
	and a
	jr nz, .enemyTurn
	call ApplyDamageToPlayerPokemon.directDamage
	jr ZeroLastDamage
.enemyTurn
	call ApplyDamageToEnemyPokemon.directDamage
	; fallthrough
; Damage a mon does to itself, or dealt in an earlier round, is not for Counter to reflect.
ZeroLastDamage:
	xor a
	ld [wDamage], a
	ld [wDamage + 1], a
	ret

AttackMissedText:
	text_far _AttackMissedText
	text_end

IF 0 ; WIP: NoScratchText miss-text feature, paused - see ROM_BIBLE.md 2026-09-02 entry.
NoScratchText:
	text_far _NoScratchText
	text_end
ENDC

KeptGoingAndCrashedText:
	text_far _KeptGoingAndCrashedText
	text_end

UnaffectedText:
	text_far _UnaffectedText
	text_end

PrintDoesntAffectText:
	ld hl, DoesntAffectMonText
	jp PrintText

DoesntAffectMonText:
	text_far _DoesntAffectMonText
	text_end

; if there was a critical hit or an OHKO was successful, print the corresponding text
PrintCriticalOHKOText:
	ld a, [wCriticalHitOrOHKO]
	and a
	jr z, .done ; do nothing if there was no critical hit or successful OHKO
	dec a
	add a
	ld hl, CriticalOHKOTextPointers
	ld b, $0
	ld c, a
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	call PrintText
	xor a
	ld [wCriticalHitOrOHKO], a
.done
	ld c, 20
	jp DelayFrames

CriticalOHKOTextPointers:
	dw CriticalHitText
	dw OHKOText

CriticalHitText:
	text_far _CriticalHitText
	text_end

OHKOText:
	text_far _OHKOText
	text_end

; checks if a traded mon will disobey due to lack of badges
; stores whether the mon will use a move in Z flag
CheckForDisobedience:
	xor a
	ld [wMonIsDisobedient], a
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .checkIfMonIsTraded
	ld a, $1
	and a
	ret
; compare the mon's original trainer ID with the player's ID to see if it was traded
.checkIfMonIsTraded
	ld hl, wPartyMon1OTID
	ld bc, PARTYMON_STRUCT_LENGTH
	ld a, [wPlayerMonNumber]
	call AddNTimes
	ld a, [wPlayerID]
	cp [hl]
	jr nz, .monIsTraded
	inc hl
	ld a, [wPlayerID + 1]
	cp [hl]
	jp z, .canUseMove
; it was traded
.monIsTraded
; what level might disobey? Every badge count answers "none at or below the
; player's level cap" (MAX_LEVEL + 1; was 101 when the cap was 100).
	ld hl, wObtainedBadges
	bit BIT_EARTHBADGE, [hl]
	ld a, MAX_LEVEL + 1
	jr nz, .next
	bit BIT_MARSHBADGE, [hl]
	ld a, MAX_LEVEL + 1
	jr nz, .next
	bit BIT_RAINBOWBADGE, [hl]
	ld a, MAX_LEVEL + 1
	jr nz, .next
	bit BIT_CASCADEBADGE, [hl]
	ld a, MAX_LEVEL + 1
	jr nz, .next
	ld a, MAX_LEVEL + 1
.next
	ld b, a
	ld c, a
	ld a, [wBattleMonLevel]
	ld d, a
	add b
	ld b, a
	jr nc, .noCarry
	ld b, $ff ; cap b at $ff
.noCarry
	ld a, c
	cp d
	jp nc, .canUseMove
.loop1
	call BattleRandom
	swap a
	cp b
	jr nc, .loop1
	cp c
	jp c, .canUseMove
.loop2
	call BattleRandom
	cp b
	jr nc, .loop2
	cp c
	jr c, .useRandomMove
	ld a, d
	sub c
	ld b, a
	call BattleRandom
	swap a
	sub b
	jr c, .monNaps
	cp b
	jr nc, .monDoesNothing
	ld hl, WontObeyText
	call PrintText
	call HandleSelfConfusionDamage
	jp .cannotUseMove
.monNaps
	call BattleRandom
	add a
	swap a
	and SLP_MASK
	jr z, .monNaps ; keep trying until we get at least 1 turn of sleep
	ld [wBattleMonStatus], a
	ld hl, BeganToNapText
	jr .printText
.monDoesNothing
	call BattleRandom
	and $3
	ld hl, LoafingAroundText
	and a
	jr z, .printText
	ld hl, WontObeyText
	dec a
	jr z, .printText
	ld hl, TurnedAwayText
	dec a
	jr z, .printText
	ld hl, IgnoredOrdersText
.printText
	call PrintText
	jr .cannotUseMove
.useRandomMove
	ld a, [wBattleMonMoves + 1]
	and a ; is the second move slot empty?
	jr z, .monDoesNothing ; mon will not use move if it only knows one move
	ld a, [wPlayerDisabledMoveNumber]
	and a
	jr nz, .monDoesNothing
	ld a, [wPlayerSelectedMove]
	cp STRUGGLE
	jr z, .monDoesNothing ; mon will not use move if struggling
; check if only one move has remaining PP
	ld hl, wBattleMonPP
	push hl
	ld a, [hli]
	and PP_MASK
	ld b, a
	ld a, [hli]
	and PP_MASK
	add b
	ld b, a
	ld a, [hli]
	and PP_MASK
	add b
	ld b, a
	ld a, [hl]
	and PP_MASK
	add b
	pop hl
	push af
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld b, $0
	add hl, bc
	ld a, [hl]
	and PP_MASK
	ld b, a
	pop af
	cp b
	jr z, .monDoesNothing ; mon will not use move if only one move has remaining PP
	ld a, $1
	ld [wMonIsDisobedient], a
	ld a, [wMaxMenuItem]
	ld b, a
	ldh a, [hCurrentMenuItem]
	ld c, a
.chooseMove
	call BattleRandom
	and $3
	cp b
	jr nc, .chooseMove ; if the random number is greater than the move count, choose another
	cp c
	jr z, .chooseMove ; if the random number matches the move the player selected, choose another
	ldh [hCurrentMenuItem], a
	ld hl, wBattleMonPP
	ld e, a
	ld d, $0
	add hl, de
	ld a, [hl]
	and a ; does the move have any PP left?
	jr z, .chooseMove ; if the move has no PP left, choose another
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld b, $0
	ld hl, wBattleMonMoves
	add hl, bc
	ld a, [hl]
	ld [wPlayerSelectedMove], a
	call GetCurrentMove
.canUseMove
	ld a, $1
	and a ; clear Z flag
	ret
.cannotUseMove
	xor a ; set Z flag
	ret

LoafingAroundText:
	text_far _LoafingAroundText
	text_end

BeganToNapText:
	text_far _BeganToNapText
	text_end

WontObeyText:
	text_far _WontObeyText
	text_end

TurnedAwayText:
	text_far _TurnedAwayText
	text_end

IgnoredOrdersText:
	text_far _IgnoredOrdersText
	text_end

; sets b, c, d, and e for the CalculateDamage routine in the case of an attack by the player mon
GetDamageVarsForPlayerAttack:
	xor a
	ld hl, wDamage ; damage to eventually inflict, initialise to zero
	ld [hli], a
	ld [hl], a
	ld hl, wPlayerMovePower
	ld a, [hli]
	and a
	ld d, a ; d = move power
	ret z ; return if move power is zero
	ld a, [hl] ; a = [wPlayerMoveType]
	cp SPECIAL ; types >= SPECIAL are all special
	jr nc, .specialAttack
; physical attack
	ld hl, wEnemyMonDefense
	ld a, [hli]
	ld b, a
	ld c, [hl] ; bc = enemy defense
	ld a, [wEnemyBattleStatus3]
	bit HAS_REFLECT_UP, a ; check for Reflect
	jr z, .physicalAttackCritCheck
; if the enemy has used Reflect, double the enemy's defense
	sla c
	rl b
.physicalAttackCritCheck
	ld hl, wBattleMonAttack
	ld a, [wCriticalHitOrOHKO]
	and a ; check for critical hit
	jr z, .scaleStats
; in the case of a critical hit, reset the player's attack and the enemy's defense to their base values
	ld c, STAT_DEFENSE
	call GetEnemyMonStat
	ldh a, [hProduct + 2]
	ld b, a
	ldh a, [hProduct + 3]
	ld c, a
	ld hl, wPlayerMonUnmodifiedAttack
	jr .scaleStats
.specialAttack
	ld hl, wEnemyMonSpecial
	ld a, [hli]
	ld b, a
	ld c, [hl] ; bc = enemy special
	ld a, [wEnemyBattleStatus3]
	bit HAS_LIGHT_SCREEN_UP, a ; check for Light Screen
	jr z, .specialAttackCritCheck
; if the enemy has used Light Screen, double the enemy's special
	sla c
	rl b
; reflect and light screen boosts do not cap the stat at MAX_STAT_VALUE, so weird things will happen during stats scaling
; if a Pokemon with 512 or more Defense has used Reflect, or if a Pokemon with 512 or more Special has used Light Screen
.specialAttackCritCheck
	ld hl, wBattleMonSpecial
	ld a, [wCriticalHitOrOHKO]
	and a ; check for critical hit
	jr z, .scaleStats
; in the case of a critical hit, reset the player's and enemy's specials to their base values
	ld c, STAT_SPECIAL
	call GetEnemyMonStat
	ldh a, [hProduct + 2]
	ld b, a
	ldh a, [hProduct + 3]
	ld c, a
	ld hl, wPlayerMonUnmodifiedSpecial
; if either the offensive or defensive stat is too large to store in a byte, scale both stats by dividing them by 4
; this allows values with up to 10 bits (values up to 1023) to be handled
; anything larger will wrap around
.scaleStats
	; Shin Red import Phase 4 (4.16): cap the DEFENSIVE stat (bc) at 999 before
	; the /4 scaling below. Reflect/Light Screen double it with no cap, so a
	; ~999 stat becomes ~1998; the /4 then leaves a nonzero high byte in b that
	; `ld b, l` overwrites further down, silently truncating the divisor to its
	; low byte and collapsing the defender's effective defense. Capping here
	; rather than at each of the four sla c/rl b sites covers the Reflect and
	; Light Screen paths at once - they converge on this label. On a critical
	; hit bc already holds the unmodified base stat (<= 999), so this is a no-op.
	call CapDefensiveStatAt999
	ld a, [hli]
	ld l, [hl]
	ld h, a ; hl = player's offensive stat
	; Special form (func_special_form.asm): double the attacker's offensive
	; stat before the >255 scaling step below, so the existing scale-by-4 path
	; absorbs any overflow. SF_DOUBLE_ATK for physical moves (Thick Club),
	; SF_DOUBLE_SPC for special moves (Light Ball). Attacker = wBattleMon.
	; NOTE: d holds the move's base power (set at the top of this routine) and
	; CalculateDamage requires it intact on return, so de MUST be saved across
	; the `ld de, wBattleMon` below. Without this, every move in the game is
	; computed with base power HIGH(wBattleMon) = $D0 = 208.
	push hl
	push bc
	push de                       ; preserve d = move base power
	ld de, wBattleMon
	farcall GetSpecialFormCaps    ; e = caps
	ld a, e                       ; stash caps before restoring de
	pop de                        ; d = move base power again
	ld e, a                       ; caps back into e (e is dead here - it is
	                              ; reloaded with the level further below)
	pop bc
	pop hl
	ld a, e
	and a
	jr z, .noOffensiveBoost
	ld a, [wPlayerMoveType]
	cp SPECIAL
	jr nc, .offensiveBoostSpecial
	bit SF_DOUBLE_ATK, e
	jr .offensiveBoostApply
.offensiveBoostSpecial
	bit SF_DOUBLE_SPC, e
.offensiveBoostApply
	jr z, .noOffensiveBoost
	sla l
	rl h
	; The doubling happens before the /4 scaling below, which only handles
	; values up to 1023 (`ld b, l` at .next takes the low byte only). Clamp so
	; a boosted special-form attacker can never wrap to a tiny attack stat.
	ld a, h
	cp 4                          ; hl >= 1024?
	jr c, .noOffensiveBoost
	ld hl, 1023
.noOffensiveBoost
	ld a, h
	or b ; is either high byte nonzero?
	jr z, .next ; if not, we don't need to scale
; bc /= 4 (scale enemy's defensive stat)
	srl b
	rr c
	srl b
	rr c
; defensive stat can actually end up as 0, leading to a division by 0 freeze during damage calculation
; hl /= 4 (scale player's offensive stat)
	srl h
	rr l
	srl h
	rr l
	ld a, l
	or h ; is the player's offensive stat 0?
	jr nz, .next
	inc l ; if the player's offensive stat is 0, bump it up to 1
.next
	; Shin Red import Phase 4 (4.2): the offensive stat gets the zero-guard
	; above, but the defensive stat (bc) never did. A defense stat below 4
	; scales to 0 here, and CalculateDamage divides by it - a real hang, not
	; a balance issue. Reachable more easily in this fork than in vanilla:
	; the SF_DOUBLE_ATK/SF_DOUBLE_SPC special-form doubling above pushes the
	; offensive stat past 256 (entering this /4 branch) far more often.
	ld a, c
	or b ; is the enemy's defensive stat 0?
	jr nz, .defenseNonZero
	inc c ; if the enemy's defensive stat is 0, bump it up to 1
.defenseNonZero
	ld b, l ; b = player's offensive stat (possibly scaled)
	        ; (c already contains enemy's defensive stat (possibly scaled))
	ld a, [wBattleMonLevel]
	ld e, a ; e = level (CalculateDamage doubles it for a critical hit)
.done ; b/c/d/e are final here (test_smoke hooks this)
	ld a, 1
	and a
	ret

; sets b, c, d, and e for the CalculateDamage routine in the case of an attack by the enemy mon
GetDamageVarsForEnemyAttack:
	ld hl, wDamage ; damage to eventually inflict, initialise to zero
	xor a
	ld [hli], a
	ld [hl], a
	ld hl, wEnemyMovePower
	ld a, [hli]
	ld d, a ; d = move power
	and a
	ret z ; return if move power is zero
	ld a, [hl] ; a = [wEnemyMoveType]
	cp SPECIAL ; types >= SPECIAL are all special
	jr nc, .specialAttack
; physical attack
	ld hl, wBattleMonDefense
	ld a, [hli]
	ld b, a
	ld c, [hl] ; bc = player defense
	ld a, [wPlayerBattleStatus3]
	bit HAS_REFLECT_UP, a ; check for Reflect
	jr z, .physicalAttackCritCheck
; if the player has used Reflect, double the player's defense
	sla c
	rl b
.physicalAttackCritCheck
	ld hl, wEnemyMonAttack
	ld a, [wCriticalHitOrOHKO]
	and a ; check for critical hit
	jr z, .scaleStats
; in the case of a critical hit, reset the player's defense and the enemy's attack to their base values
	ld hl, wPlayerMonUnmodifiedDefense
	ld a, [hli]
	ld b, a
	ld c, [hl]
	push bc
	ld c, STAT_ATTACK
	call GetEnemyMonStat
	ld hl, hProduct + 2
	pop bc
	jr .scaleStats
.specialAttack
	ld hl, wBattleMonSpecial
	ld a, [hli]
	ld b, a
	ld c, [hl]
	ld a, [wPlayerBattleStatus3]
	bit HAS_LIGHT_SCREEN_UP, a ; check for Light Screen
	jr z, .specialAttackCritCheck
; if the player has used Light Screen, double the player's special
	sla c
	rl b
; reflect and light screen boosts do not cap the stat at MAX_STAT_VALUE, so weird things will happen during stats scaling
; if a Pokemon with 512 or more Defense has used Reflect, or if a Pokemon with 512 or more Special has used Light Screen
.specialAttackCritCheck
	ld hl, wEnemyMonSpecial
	ld a, [wCriticalHitOrOHKO]
	and a ; check for critical hit
	jr z, .scaleStats
; in the case of a critical hit, reset the player's and enemy's specials to their base values
	ld hl, wPlayerMonUnmodifiedSpecial
	ld a, [hli]
	ld b, a
	ld c, [hl]
	push bc
	ld c, STAT_SPECIAL
	call GetEnemyMonStat
	ld hl, hProduct + 2
	pop bc
; if either the offensive or defensive stat is too large to store in a byte, scale both stats by dividing them by 4
; this allows values with up to 10 bits (values up to 1023) to be handled
; anything larger will wrap around
.scaleStats
	; Shin Red import Phase 4 (4.16): same 999 cap as GetDamageVarsForPlayerAttack
	; above - see the comment there.
	call CapDefensiveStatAt999
	ld a, [hli]
	ld l, [hl]
	ld h, a ; hl = enemy's offensive stat
	; Special form (func_special_form.asm): double the attacker's offensive
	; stat before scaling (see the matching block in GetDamageVarsForPlayerAttack).
	; Attacker = wEnemyMon.
	; NOTE: live for trainer mons whose party struct carries bit 3 (a stolen
	; player mon today). LoadEnemyMonData's .copyTypes copies the party
	; struct's flag bits via GetEnemyCatchRateByte. Wild mons never have it.
	; See MON_CATCH_RATE_BITFIELD_PC.md.
	; NOTE: d holds the move's base power and CalculateDamage requires it intact
	; on return, so de MUST be saved across the `ld de, wEnemyMon` below.
	; Without this, every enemy move is computed with base power
	; HIGH(wEnemyMon) = $CF = 207.
	push hl
	push bc
	push de                       ; preserve d = move base power
	ld de, wEnemyMon
	farcall GetSpecialFormCaps    ; e = caps
	ld a, e                       ; stash caps before restoring de
	pop de                        ; d = move base power again
	ld e, a                       ; caps back into e (e is dead here - it is
	                              ; reloaded with the level further below)
	pop bc
	pop hl
	ld a, e
	and a
	jr z, .noOffensiveBoost
	ld a, [wEnemyMoveType]
	cp SPECIAL
	jr nc, .offensiveBoostSpecial
	bit SF_DOUBLE_ATK, e
	jr .offensiveBoostApply
.offensiveBoostSpecial
	bit SF_DOUBLE_SPC, e
.offensiveBoostApply
	jr z, .noOffensiveBoost
	sla l
	rl h
	; The doubling happens before the /4 scaling below, which only handles
	; values up to 1023 (`ld b, l` at .next takes the low byte only). Clamp so
	; a boosted special-form attacker can never wrap to a tiny attack stat.
	ld a, h
	cp 4                          ; hl >= 1024?
	jr c, .noOffensiveBoost
	ld hl, 1023
.noOffensiveBoost
	ld a, h
	or b ; is either high byte nonzero?
	jr z, .next ; if not, we don't need to scale
; bc /= 4 (scale player's defensive stat)
	srl b
	rr c
	srl b
	rr c
; defensive stat can actually end up as 0, leading to a division by 0 freeze during damage calculation
; hl /= 4 (scale enemy's offensive stat)
	srl h
	rr l
	srl h
	rr l
	ld a, l
	or h ; is the enemy's offensive stat 0?
	jr nz, .next
	inc l ; if the enemy's offensive stat is 0, bump it up to 1
.next
	; Shin Red import Phase 4 (4.2): same defense-scaling hang fix as
	; GetDamageVarsForPlayerAttack above - see the comment there.
	ld a, c
	or b ; is the player's defensive stat 0?
	jr nz, .defenseNonZero
	inc c ; if the player's defensive stat is 0, bump it up to 1
.defenseNonZero
	ld b, l ; b = enemy's offensive stat (possibly scaled)
	        ; (c already contains player's defensive stat (possibly scaled))
	ld a, [wEnemyMonLevel]
	ld e, a ; e = level (CalculateDamage doubles it for a critical hit)
.done ; b/c/d/e are final here (test_smoke hooks this)
	ld a, $1
	and a
	ret

; get stat c of enemy mon
; c: stat to get (STAT_* constant)
GetEnemyMonStat:
	; Transform copies the target's unmodified stats as well as its stages.
	; Recalculating at the user's level/DVs would lose those copied stats.
	ld a, [wEnemyBattleStatus3]
	bit TRANSFORMED, a
	jr z, .originalStats
	push bc
	ld hl, wEnemyMonUnmodifiedMaxHP
	dec c
	sla c
	ld b, 0
	add hl, bc
	ld a, [hli]
	ldh [hProduct + 2], a
	ld a, [hl]
	ldh [hProduct + 3], a
	pop bc
	ret
.originalStats
	push de
	push bc
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .notLinkBattle
	ld hl, wEnemyMon1Stats
	dec c
	sla c
	ld b, $0
	add hl, bc
	ld a, [wEnemyMonPartyPos]
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hl]
	ldh [hMultiplicand + 2], a
	pop bc
	pop de
	ret
.notLinkBattle
	ld a, [wEnemyMonLevel]
	ld [wCurEnemyLevel], a
	ld a, [wEnemyMonSpecies]
	ld [wCurSpecies], a
	ld hl, wEnemyMon ; Phase 2R: form-correct base stats for the DV/stat calc
	call PublishFormContext
	call GetMonHeader
	ld hl, wEnemyMonDVs
	ld de, wLoadedMonSpeedExp
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
	pop bc
	ld b, $0
	ld hl, wLoadedMonSpeedExp - $b ; this base address makes CalcStat look in [wLoadedMonSpeedExp] for DVs
	call CalcStat
	pop de
	ret

; Shin Red import Phase 4 (4.16). Clamps bc to MAX_STAT_VALUE (999).
; Called from .scaleStats in GetDamageVarsForPlayerAttack / ...ForEnemyAttack,
; where bc holds the defender's (possibly Reflect/Light-Screen-doubled) stat.
; Must be a plain in-bank `call`, NOT a farcall: Bankswitch clobbers bc (it does
; `ld bc, .Return`) and the farcall macro sets b itself, which would destroy the
; very value being capped.
; Preserves hl and de; clobbers a.
CapDefensiveStatAt999:
	ld a, b
	cp HIGH(MAX_STAT_VALUE)
	ret c ; high byte below 3 -> bc < 768, definitely under the cap
	jr nz, .clamp ; high byte above 3 -> definitely over
	ld a, c
	cp LOW(MAX_STAT_VALUE) + 1
	ret c
.clamp
	ld bc, MAX_STAT_VALUE
	ret

CalculateDamage:
; input:
;   b: attack
;   c: opponent defense
;   d: base power
;   e: level

	ldh a, [hWhoseTurn] ; whose turn?
	and a
	ld a, [wPlayerMoveEffect]
	jr z, .effect
	ld a, [wEnemyMoveEffect]
.effect

; EXPLODE_EFFECT halves defense.
	cp EXPLODE_EFFECT
	jr nz, .ok
	srl c
	jr nz, .ok
	inc c ; ...with a minimum value of 1 (used as a divisor later on)
.ok

; Multi-hit attacks may or may not have 0 bp.
	cp TWO_TO_FIVE_ATTACKS_EFFECT
	jr z, .skipbp
	cp EFFECT_1E
	jr z, .skipbp

; Calculate OHKO damage based on remaining HP.
	cp OHKO_EFFECT
	jp z, JumpToOHKOMoveEffect

; Don't calculate damage for moves that don't do any.
	ld a, d ; base power
	and a
	ret z
.skipbp

	xor a
	ld hl, hDividend
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], e ; level, as a 16-bit value in hDividend+2/+3

; Multiply level by 2, and by 2 again for a critical hit. The crit used to
; double e itself before the call (`sla e`), which wraps once Endless levels pass
; 127: a level-150 crit hit as level 44 (ENDLESS_MODE_CHECKPOINT_G.md B1). Every
; caller sets wCriticalHitOrOHKO before its GetDamageVarsFor*Attack, and the
; non-crit paths (confusion, the AI's estimate) zero it, so this reads the same
; flag those routines used to read.
	ld a, [wCriticalHitOrOHKO]
	and a
	ld a, 1
	jr z, .double
	inc a
.double
	sla [hl]
	dec hl
	rl [hl]
	inc hl
	dec a
	jr nz, .double

; Divide by 5
	inc hl
	ld a, 5
	ld [hld], a
	push bc
	ld b, 4
	call Divide
	pop bc

; Add 2
	inc [hl]
	inc [hl]

	inc hl ; multiplier

; Multiply by attack base power
	ld [hl], d
	call Multiply

; Multiply by attack stat
	ld [hl], b
	call Multiply

; Divide by defender's defense stat
	ld [hl], c
	ld b, 4
	call Divide

; Divide by 50
	ld [hl], 50
	ld b, 4
	call Divide

; Update wCurDamage.
; Capped at MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE: 999 - 2 = 997.
	ld hl, wDamage
	ld b, [hl]
	ldh a, [hQuotient + 3]
	add b
	ldh [hQuotient + 3], a
	jr nc, .dont_cap_1

	ldh a, [hQuotient + 2]
	inc a
	ldh [hQuotient + 2], a
	and a
	jr z, .cap

.dont_cap_1
	ldh a, [hQuotient]
	ld b, a
	ldh a, [hQuotient + 1]
	or a
	jr nz, .cap

	ldh a, [hQuotient + 2]
	cp HIGH(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE + 1)
	jr c, .dont_cap_2

	cp HIGH(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE + 1) + 1
	jr nc, .cap

	ldh a, [hQuotient + 3]
	cp LOW(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE + 1)
	jr nc, .cap

.dont_cap_2
	inc hl

	ldh a, [hQuotient + 3]
	ld b, [hl]
	add b
	ld [hld], a

	ldh a, [hQuotient + 2]
	ld b, [hl]
	adc b
	ld [hl], a
	jr c, .cap

	ld a, [hl]
	cp HIGH(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE + 1)
	jr c, .dont_cap_3

	cp HIGH(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE + 1) + 1
	jr nc, .cap

	inc hl
	ld a, [hld]
	cp LOW(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE + 1)
	jr c, .dont_cap_3

.cap
	ld a, HIGH(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE)
	ld [hli], a
	ld a, LOW(MAX_NEUTRAL_DAMAGE - MIN_NEUTRAL_DAMAGE)
	ld [hld], a

.dont_cap_3
; Add back MIN_NEUTRAL_DAMAGE (capping at 999).
	inc hl
	ld a, [hl]
	add MIN_NEUTRAL_DAMAGE
	ld [hld], a
	jr nc, .dont_floor
	inc [hl]
.dont_floor

; Returns nz and nc.
	ld a, 1
	and a
	ret

JumpToOHKOMoveEffect:
	call JumpMoveEffect
	ld a, [wMoveMissed]
	dec a
	ret

INCLUDE "data/battle/unused_critical_hit_moves.asm"

; determines if attack is a critical hit
; Azure Heights claims "the fastest pokémon (who are, not coincidentally,
; among the most popular) tend to CH about 20 to 25% of the time."
;
; Returns the final crit threshold in e.  Z is set when the selected move has
; no power, and C is set when the attacker's special form guarantees a crit.
; The latter is distinct from b=$ff, which is also a valid capped threshold.
CalcCritRate:: ; exported 2026-09-01 for AIScaleDamageForCrit (ai_predicates.asm, bank $0E)
	ldh a, [hWhoseTurn]
	and a
	ld hl, wEnemyMon
	jr nz, .handleAttacker
	ld hl, wBattleMon
.handleAttacker
	ld a, [hl]                   ; species is the struct's first byte
	ld [wCurSpecies], a
	; the attacker's OWN form: without it this read whichever header was held
	; last, and an enemy G-MEOWTH crit at plain Meowth's base Speed (measured
	; 2026-10-17). hl is reloaded below.
	call PublishFormContext
	call GetMonHeader
	ld a, [wMonHBaseSpeed]
	ld d, a
; AIGetCritThreshold's cache hit enters here with d = the attacker's base Speed,
; skipping the header load (and leaving wCurSpecies, the form context and the
; header untouched). hWhoseTurn must name the attacker, as for CalcCritRate.
CalcCritRateWithBaseSpeed::
	ld b, d
	srl b                        ; (effective (base speed/2))
	ldh a, [hWhoseTurn]
	and a
	ld hl, wPlayerMovePower
	ld de, wPlayerBattleStatus2
	jr z, .calcCriticalHitProbability
	ld hl, wEnemyMovePower
	ld de, wEnemyBattleStatus2
.calcCriticalHitProbability
	ld a, [hld]                  ; read base power from RAM
	and a
	ret z                        ; status moves cannot crit
	dec hl
	ld c, [hl]                   ; read move id
	ld a, [de]
	bit GETTING_PUMPED, a        ; test for focus energy
	jr nz, .focusEnergyUsed
	sla b                        ; (effective (base speed/2)*2)
	jr nc, .noFocusEnergyUsed
	ld b, $ff                    ; cap at 255/256
	jr .noFocusEnergyUsed
.focusEnergyUsed
; AI Overhaul Phase 0: Focus Energy is meant to QUADRUPLE the crit rate.
; Vanilla shifted right ("srl b") where it should have shifted left, giving
; 1/4 the normal rate instead of 4x - a 16x error.
	sla b
	jr c, .focusEnergyCap
	sla b
	jr c, .focusEnergyCap
	sla b
	jr nc, .noFocusEnergyUsed
.focusEnergyCap
	ld b, $ff                    ; cap at 255/256
.noFocusEnergyUsed
	ld hl, HighCriticalMoves     ; table of high critical hit moves
.Loop
	ld a, [hli]                  ; read move from move table
	cp c                         ; does it match the move about to be used?
	jr z, .HighCritical          ; if so, the move about to be used is a high critical hit move
	inc a                        ; move on to the next move, FF terminates loop
	jr nz, .Loop                 ; check the next move in HighCriticalMoves
	srl b                        ; /2 for regular move (effective (base speed / 2))
	jr .SkipHighCritical         ; continue as a normal move
.HighCritical
	sla b                        ; *2 for high critical hit moves
	jr nc, .noCarry
	ld b, $ff                    ; cap at 255/256
.noCarry
	sla b                        ; *4 for high critical move (effective (base speed/2)*8)
	jr nc, .SkipHighCritical
	ld b, $ff
.SkipHighCritical
	ld e, b
	farcall BridgeAdjustCriticalThreshold
	ld b, e
	; Special form (func_special_form.asm): SF_ALWAYS_CRIT (Farfetch'd) forces
	; the crit for the attacker. Preserve b across the caps lookup, which
	; farcalls through Bankswitch and clobbers b.
	push bc
	call GetAttackerSpecialFormCaps
	bit SF_ALWAYS_CRIT, a
	pop bc
	jr z, .notAlwaysCrit
	ld b, $ff
	ld e, b
	ld a, 1
	and a                        ; nonzero result, with carry clear
	scf                           ; carry distinguishes guaranteed crit
	ret
.notAlwaysCrit
	ld e, b
	ld a, 1
	and a                        ; nonzero result, with carry clear
	ret

; determines if attack is a critical hit
CriticalHitTest:
	xor a
	ld [wCriticalHitOrOHKO], a
	call CalcCritRate
	ret z
	jr c, .alwaysCrit
	ld b, e                         ; copy the farcall-safe threshold for RNG
.rollCrit
	call BattleRandom            ; generates a random value, in "a"
	rlc a
	rlc a
	rlc a
	cp b                         ; check a against calculated crit rate
	ret nc                       ; no critical hit if no borrow
	ld a, $1
	ld [wCriticalHitOrOHKO], a   ; set critical hit flag
	ret
.alwaysCrit
	ld a, $1
	ld [wCriticalHitOrOHKO], a
	ret

INCLUDE "data/battle/critical_hit_moves.asm"

; function to determine if Counter hits and if so, how much damage it does
HandleCounterMove:
; The variables checked by Counter are updated whenever the cursor points to a new move in the battle selection menu.
; This is irrelevant for the opponent's side outside of link battles, since the move selection is controlled by the AI.
; However, in the scenario where the player switches out and the opponent uses Counter,
; the outcome may be affected by the player's actions in the move selection menu prior to switching the Pokemon.
; This might also lead to desync glitches in link battles.

	ldh a, [hWhoseTurn] ; whose turn
	and a
; player's turn
	ld hl, wEnemySelectedMove
	ld de, wEnemyMovePower
	ld a, [wPlayerSelectedMove]
	jr z, .next
; enemy's turn
	ld hl, wPlayerSelectedMove
	ld de, wPlayerMovePower
	ld a, [wEnemySelectedMove]
.next
	cp COUNTER
	ret nz ; return if not using Counter
	ld a, $01
	ld [wMoveMissed], a ; initialize the move missed variable to true (it is set to false below if the move hits)
	ld a, [hl]
	cp COUNTER
	ret z ; miss if the opponent's last selected move is Counter.
	ld a, [de]
	and a
	ret z ; miss if the opponent's last selected move's Base Power is 0.
; check if the move the target last selected was Normal, Fighting or TYPELESS
	inc de
	ld a, [de]
	and a ; normal type
	jr z, .counterableType
	cp FIGHTING
	jr z, .counterableType
	; Shin Red import Phase 4 (4.23): BIRD is our TYPELESS type, and item 4.22
	; retyped STRUGGLE from NORMAL to BIRD to stop it being NO_EFFECT against
	; GHOSTs. Without this arm, that retype silently made Struggle damage
	; un-counterable - so this is a required companion to 4.22, not optional.
	cp BIRD
	jr z, .counterableType
; if the move wasn't a counterable type, miss
	xor a
	ret
.counterableType
	ld hl, wDamage
	ld a, [hli]
	or [hl]
	ret z ; If we made it here, Counter still misses if the last move used in battle did no damage to its target.
	      ; wDamage is shared by both players, so Counter may strike back damage dealt by the Counter user itself
	      ; if the conditions meet, even though 99% of the times damage will come from the target.
; if it did damage, double it
	ld a, [hl]
	add a
	ld [hld], a
	ld a, [hl]
	adc a
	ld [hl], a
	jr nc, .noCarry
; damage is capped at 0xFFFF
	ld a, $ff
	ld [hli], a
	ld [hl], a
.noCarry
	xor a
	ld [wMoveMissed], a
	call MoveHitTest ; do the normal move hit test in addition to Counter's special rules
	xor a
	ret

ApplyAttackToEnemyPokemon:
	ld a, [wPlayerMoveEffect]
	cp OHKO_EFFECT
	jr z, ApplyDamageToEnemyPokemon
	cp SUPER_FANG_EFFECT
	jr z, .superFangEffect
	cp SPECIAL_DAMAGE_EFFECT
	jr z, .specialDamage
	cp TRAPPING_EFFECT ; Shin Red import Phase 4 (4.13): clear the target's hyper
	call z, ClearHyperBeam ; beam recharge only when the trapping move actually hits
	ld a, [wPlayerMovePower]
	and a
	jp z, ApplyAttackToEnemyPokemonDone ; no attack to apply if base power is 0
	jr ApplyDamageToEnemyPokemon
.superFangEffect
; set the damage to half the target's HP
	ld hl, wEnemyMonHP
	ld de, wDamage
	ld a, [hli]
	srl a
	ld [de], a
	inc de
	ld b, a
	ld a, [hl]
	rr a
	ld [de], a
	or b
	jr nz, ApplyDamageToEnemyPokemon
; make sure Super Fang's damage is always at least 1
	ld a, $01
	ld [de], a
	jr ApplyDamageToEnemyPokemon
.specialDamage
	ld hl, wBattleMonLevel
	ld a, [hl]
	ld b, a ; Seismic Toss deals damage equal to the user's level
	ld a, [wPlayerMoveNum]
	cp SEISMIC_TOSS
	jr z, .storeDamage
	cp NIGHT_SHADE
	jr z, .storeDamage
	ld b, SONICBOOM_DAMAGE ; 20
	cp SONICBOOM
	jr z, .storeDamage
	ld b, DRAGON_RAGE_DAMAGE ; 40
	cp DRAGON_RAGE
	jr z, .storeDamage
; Psywave
	ld a, [hl]
	cp PSYWAVE_BYTE_MAX_LEVEL + 1
	jr c, .bytePsywave
	call PsywaveLargeDamage ; level * 1.5 no longer fits a byte (Endless)
	jr ApplyDamageToEnemyPokemon
.bytePsywave
	ld b, a
	srl a
	add b
	ld b, a ; b = level * 1.5
; loop until a random number in the range [1, b) is found
.loop
	call BattleRandom
	and a
	jr z, .loop
	cp b
	jr nc, .loop
	ld b, a
.storeDamage ; store damage value at b
	ld hl, wDamage
	xor a
	ld [hli], a
	ld a, b
	ld [hl], a

ApplyDamageToEnemyPokemon:
	ld hl, wDamage
	ld a, [hli]
	ld b, a
	ld a, [hl]
	or b
	jr z, ApplyAttackToEnemyPokemonDone ; we're done if damage is 0
	ld c, [hl] ; bc = damage
	ld a, [wEnemyBattleStatus1]
	ASSERT STORING_ENERGY == 0
	rrca
	ld hl, wEnemyBideAccumulatedDamage + 1
	call c, BideStoreDamage
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a ; does the enemy have a substitute?
	jp nz, AttackSubstitute
	ld hl, wMoveDidntMiss
	set MOVE_DIDNT_MISS_DAMAGE, [hl] ; at least one hit reached the target itself
.directDamage
; Confusion self-hits and Jump Kick crashes bypass both Substitutes.
	ld hl, wDamage + 1
; subtract the damage from the pokemon's current HP
; also, save the current HP at wHPBarOldHP
	ld a, [hld]
	ld b, a
	ld a, [wEnemyMonHP + 1]
	ld [wHPBarOldHP], a
	sub b
	ld [wEnemyMonHP + 1], a
	ld a, [hl]
	ld b, a
	ld a, [wEnemyMonHP]
	ld [wHPBarOldHP+1], a
	sbc b
	ld [wEnemyMonHP], a
	jr nc, .animateHpBar
; if more damage was done than the current HP, zero the HP and set the damage (wDamage)
; equal to how much HP the pokemon had before the attack
	ld a, [wHPBarOldHP+1]
	ld [hli], a
	ld a, [wHPBarOldHP]
	ld [hl], a
	xor a
	ld hl, wEnemyMonHP
	ld [hli], a
	ld [hl], a
.animateHpBar
	ld hl, wEnemyMonMaxHP
	ld a, [hli]
	ld [wHPBarMaxHP+1], a
	ld a, [hl]
	ld [wHPBarMaxHP], a
	ld hl, wEnemyMonHP
	ld a, [hli]
	ld [wHPBarNewHP+1], a
	ld a, [hl]
	ld [wHPBarNewHP], a
	hlcoord 2, 2
	xor a
	ld [wHPBarType], a
	predef UpdateHPBar2 ; animate the HP bar shortening
ApplyAttackToEnemyPokemonDone:
	jp DrawHUDsAndHPBars

ApplyAttackToPlayerPokemon:
	ld a, [wEnemyMoveEffect]
	cp OHKO_EFFECT
	jr z, ApplyDamageToPlayerPokemon
	cp SUPER_FANG_EFFECT
	jr z, .superFangEffect
	cp SPECIAL_DAMAGE_EFFECT
	jr z, .specialDamage
	cp TRAPPING_EFFECT ; Shin Red import Phase 4 (4.13): clear the target's hyper
	call z, ClearHyperBeam ; beam recharge only when the trapping move actually hits
	ld a, [wEnemyMovePower]
	and a
	jp z, ApplyAttackToPlayerPokemonDone
	jr ApplyDamageToPlayerPokemon
.superFangEffect
; set the damage to half the target's HP
	ld hl, wBattleMonHP
	ld de, wDamage
	ld a, [hli]
	srl a
	ld [de], a
	inc de
	ld b, a
	ld a, [hl]
	rr a
	ld [de], a
	or b
	jr nz, ApplyDamageToPlayerPokemon
; make sure Super Fang's damage is always at least 1
	ld a, $01
	ld [de], a
	jr ApplyDamageToPlayerPokemon
.specialDamage
	ld hl, wEnemyMonLevel
	ld a, [hl]
	ld b, a
	ld a, [wEnemyMoveNum]
	cp SEISMIC_TOSS
	jr z, .storeDamage
	cp NIGHT_SHADE
	jr z, .storeDamage
	ld b, SONICBOOM_DAMAGE
	cp SONICBOOM
	jr z, .storeDamage
	ld b, DRAGON_RAGE_DAMAGE
	cp DRAGON_RAGE
	jr z, .storeDamage
; Psywave
	ld a, [hl]
	cp PSYWAVE_BYTE_MAX_LEVEL + 1
	jr c, .bytePsywave
	call PsywaveLargeDamage ; level * 1.5 no longer fits a byte (Endless)
	jr ApplyDamageToPlayerPokemon
.bytePsywave
	ld b, a
	srl a
	add b
	ld b, a ; b = attacker's level * 1.5
; loop until a random number in the range [1, b) is found
; vanilla allowed 0 here (enemy-only 0-damage Psywave); now matches the player's roll
.loop
	call BattleRandom
	and a
	jr z, .loop
	cp b
	jr nc, .loop
	ld b, a
.storeDamage
	ld hl, wDamage
	xor a
	ld [hli], a
	ld a, b
	ld [hl], a

ApplyDamageToPlayerPokemon:
	ld hl, wDamage
	ld a, [hli]
	ld b, a
	ld a, [hl]
	or b
	jr z, ApplyAttackToPlayerPokemonDone ; we're done if damage is 0
	ld c, [hl] ; bc = damage
	ld a, [wPlayerBattleStatus1]
	ASSERT STORING_ENERGY == 0
	rrca
	ld hl, wPlayerBideAccumulatedDamage + 1
	call c, BideStoreDamage
	ld a, [wPlayerBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a ; does the player have a substitute?
	jp nz, AttackSubstitute
.directDamage
; Confusion self-hits and Jump Kick crashes bypass both Substitutes.
	ld hl, wDamage + 1
; subtract the damage from the pokemon's current HP
; also, save the current HP at wHPBarOldHP and the new HP at wHPBarNewHP
	ld a, [hld]
	ld b, a
	ld a, [wBattleMonHP + 1]
	ld [wHPBarOldHP], a
	sub b
	ld [wBattleMonHP + 1], a
	ld [wHPBarNewHP], a
	ld b, [hl]
	ld a, [wBattleMonHP]
	ld [wHPBarOldHP+1], a
	sbc b
	ld [wBattleMonHP], a
	ld [wHPBarNewHP+1], a
	jr nc, .animateHpBar
; if more damage was done than the current HP, zero the HP and set the damage (wDamage)
; equal to how much HP the pokemon had before the attack
	ld a, [wHPBarOldHP+1]
	ld [hli], a
	ld a, [wHPBarOldHP]
	ld [hl], a
	xor a
	ld hl, wBattleMonHP
	ld [hli], a
	ld [hl], a
	ld hl, wHPBarNewHP
	ld [hli], a
	ld [hl], a
.animateHpBar
	ld hl, wBattleMonMaxHP
	ld a, [hli]
	ld [wHPBarMaxHP+1], a
	ld a, [hl]
	ld [wHPBarMaxHP], a
	hlcoord 10, 9
	ld a, $01
	ld [wHPBarType], a
	predef UpdateHPBar2 ; animate the HP bar shortening
ApplyAttackToPlayerPokemonDone:
	jp DrawHUDsAndHPBars

; Add this hit (bc) to the Bide tally whose low byte is at hl. Adding wDamage once per
; turn instead, as vanilla did, counted a hit again on any turn nobody attacked.
BideStoreDamage:
	ld a, [hl]
	add c
	ld [hld], a
	ld a, [hl]
	adc b
	ld [hl], a
	ret

AttackSubstitute:
; Unlike the two ApplyAttackToPokemon functions, Attack Substitute is shared by player and enemy.
; Self-damage uses the directDamage entries above and never reaches this path.

	ld hl, SubstituteTookDamageText
	call PrintText
; values for player turn
	ld de, wEnemySubstituteHP
	ld bc, wEnemyBattleStatus2
	ldh a, [hWhoseTurn]
	and a
	jr z, .applyDamageToSubstitute
; values for enemy turn
	ld de, wPlayerSubstituteHP
	ld bc, wPlayerBattleStatus2
.applyDamageToSubstitute
	ld hl, wDamage
	ld a, [hli]
	and a
	jr nz, .substituteBroke ; damage > 0xFF always breaks substitutes
; subtract damage from HP of substitute
	ld a, [de]
	sub [hl]
	ld [de], a
	jr z, .substituteBroke ; exact damage also destroys the shield
	ret nc
.substituteBroke
; If the target's Substitute breaks, wDamage isn't updated with the amount of HP
; the Substitute had before being attacked.
	ld h, b
	ld l, c
	res HAS_SUBSTITUTE_UP, [hl] ; unset the substitute bit
	ld hl, SubstituteBrokeText
	call PrintText
; flip whose turn it is for the next function call
	ldh a, [hWhoseTurn]
	xor $01
	ldh [hWhoseTurn], a
	callfar HideSubstituteShowMonAnim ; animate the substitute breaking
; flip the turn back to the way it was
	ldh a, [hWhoseTurn]
	xor $01
	ldh [hWhoseTurn], a
	ld hl, wPlayerMoveEffect ; value for player's turn
	and a
	jr z, .nullifyEffect
	ld hl, wEnemyMoveEffect ; value for enemy's turn
.nullifyEffect
; Multi-hit moves keep their effect when a hit breaks Substitute. The normal
; post-damage dispatcher initializes or retains the hit count, so remaining
; hits continue into the now-exposed Pokemon. Explosion/Selfdestruct and recoil
; also keep theirs (Shin Red import Phase 13.5): vanilla let an exploder survive
; and skipped recoil whenever the hit broke a Substitute. Hyper Beam still loses
; its recharge here, Gen 1 style (optional, FOLLOWUPS.md #77).
; Other effects keep Gen 1's existing break-time suppression.
	ld a, [hl]
	cp EXPLODE_EFFECT
	jr z, .keepEffect
	cp RECOIL_EFFECT
	jr z, .keepEffect
	cp TWO_TO_FIVE_ATTACKS_EFFECT
	jr z, .keepEffect
	cp EFFECT_1E
	jr z, .keepEffect
	cp ATTACK_TWICE_EFFECT
	jr z, .keepEffect
	cp TWINEEDLE_EFFECT
	jr z, .keepEffect
	xor a
	ld [hl], a ; zero every non-multi-hit effect
.keepEffect
	jp DrawHUDsAndHPBars

SubstituteTookDamageText:
	text_far _SubstituteTookDamageText
	text_end

SubstituteBrokeText:
	text_far _SubstituteBrokeText
	text_end

; this function raises the attack modifier of a pokemon using Rage when that pokemon is attacked
HandleBuildingRage:
; values for the player turn
	ld hl, wEnemyBattleStatus2
	ld de, wEnemyMonStatMods
	ld bc, wEnemyMoveNum
	ldh a, [hWhoseTurn]
	and a
	jr z, .next
; values for the enemy turn
	ld hl, wPlayerBattleStatus2
	ld de, wPlayerMonStatMods
	ld bc, wPlayerMoveNum
.next
	bit USING_RAGE, [hl] ; is the pokemon being attacked under the effect of Rage?
	ret z ; return if not
	ld a, [de]
	cp $0d ; maximum stat modifier value
	ret z ; return if attack modifier is already maxed
	ldh a, [hWhoseTurn]
	xor $01 ; flip turn for the stat modifier raising function
	ldh [hWhoseTurn], a
; temporarily change the target pokemon's move to $00 and the effect to the one
; that causes the attack modifier to go up one stage
	ld h, b
	ld l, c
	ld [hl], $00 ; null move number
	inc hl
	ld [hl], ATTACK_UP1_EFFECT
	push hl
	ld hl, BuildingRageText
	call PrintText
	call StatModifierUpEffect ; stat modifier raising function
	pop hl
	xor a
	ld [hld], a ; null move effect
	ld a, RAGE
	ld [hl], a ; restore the target pokemon's move number to Rage
	ldh a, [hWhoseTurn]
	xor $01 ; flip turn back to the way it was
	ldh [hWhoseTurn], a
	ret

BuildingRageText:
	text_far _BuildingRageText
	text_end

; copy last move for Mirror Move
; sets zero flag on failure and unsets zero flag on success
MirrorMoveCopyMove:
; Mirror Move makes use of wPlayerUsedMove and wEnemyUsedMove,
; which are mainly used to print the "[Pokemon] used [Move]" text.
; Both are set to 0 whenever a new Pokemon is sent out
; wPlayerUsedMove is also set to 0 whenever the player is fast asleep or frozen solid.
; wEnemyUsedMove is also set to 0 whenever the enemy is fast asleep or frozen solid.

	ldh a, [hWhoseTurn]
	and a
; values for player turn
	ld a, [wEnemyUsedMove]
	ld hl, wPlayerSelectedMove
	ld de, wPlayerMoveNum
	jr z, .next
; values for enemy turn
	ld a, [wPlayerUsedMove]
	ld de, wEnemyMoveNum
	ld hl, wEnemySelectedMove
.next
	ld [hl], a
	cp MIRROR_MOVE ; did the target Pokemon last use Mirror Move, and miss?
	jr z, .mirrorMoveFailed
	and a ; has the target selected any move yet?
	jr nz, ReloadMoveData
.mirrorMoveFailed
	ld hl, MirrorMoveFailedText
	call PrintText
	xor a
	ret

MirrorMoveFailedText:
	text_far _MirrorMoveFailedText
	text_end

; function used to reload move data for moves like Mirror Move and Metronome
ReloadMoveData:
	ld [wNamedObjectIndex], a
	dec a
	ld hl, Moves
	ld bc, MOVE_LENGTH
	call AddNTimes
	ld a, BANK(Moves)
	call FarCopyData ; copy the move's stats
	call IncrementMovePP
; the follow two function calls are used to reload the move name
	call GetMoveName
	call CopyToStringBuffer
	ld a, $01
	and a
	ret

; function that picks a random move for metronome
MetronomePickMove:
	xor a
	ld [wAnimationType], a
	ld a, METRONOME
	call PlayMoveAnimation ; play Metronome's animation
; values for player turn
	ld de, wPlayerMoveNum
	ld hl, wPlayerSelectedMove
	ldh a, [hWhoseTurn]
	and a
	jr z, .pickMoveLoop
; values for enemy turn
	ld de, wEnemyMoveNum
	ld hl, wEnemySelectedMove
; loop to pick a random number in the range of valid moves used by Metronome
.pickMoveLoop
	call BattleRandom
	and a
	jr z, .pickMoveLoop
	cp STRUGGLE
	ASSERT NUM_ATTACKS == STRUGGLE ; random numbers greater than STRUGGLE are not moves
	jr nc, .pickMoveLoop
	cp METRONOME
	jr z, .pickMoveLoop
	cp SUPER_TRANSFORM ; gift-mon-exclusive move; don't let Metronome grant it
	jr z, .pickMoveLoop
	; WHIRLWIND and TELEPORT are unobtainable in Red Rogue - neither appears in
	; any learnset, TM/HM list, starting moveset or trainer moveset, and ROAR's
	; slot was repurposed as SUPER_TRANSFORM. Metronome was the ONLY remaining
	; way to execute SWITCH_AND_TELEPORT_EFFECT, so it is excluded here and the
	; effect routine itself has been deleted (engine/battle/effects.asm).
	; If either move is ever made obtainable, that routine must be restored
	; FIRST - see ShinRed_Tracker.md.
	cp WHIRLWIND
	jr z, .pickMoveLoop
	cp TELEPORT
	jr z, .pickMoveLoop
	ld [hl], a
	jr ReloadMoveData

; this function increments the current move's PP
; it's used to prevent moves that run another move within the same turn
; (like Mirror Move and Metronome) from losing 2 PP
IncrementMovePP:
	; Shin Red import Phase 4 (4.20): a transformed mon must not have its PP
	; incremented. This routine writes the REAL party-struct PP as well as the
	; battle scratch copy, but DecrementPP already skips the party write while
	; transformed (engine/battle/decrement_pp.asm) - so without this guard the
	; party PP only ever climbs, eventually carrying into the PP-Up bits and
	; corrupting the stored PP-Up count. NOTE: shinpokered claims this also
	; prevents a Disable-related freeze; that claim was investigated and could
	; NOT be substantiated, so this is taken purely as a data-integrity fix.
	ldh a, [hWhoseTurn]
	and a
	ld a, [wPlayerBattleStatus3]
	jr z, .gotTransformStatus
	ld a, [wEnemyBattleStatus3]
.gotTransformStatus
	bit TRANSFORMED, a
	ret nz
	ldh a, [hWhoseTurn]
	and a
; values for player turn
	ld hl, wBattleMonPP
	ld de, wPartyMon1PP
	ld a, [wPlayerMoveListIndex]
	jr z, .next
; values for enemy turn
	ld hl, wEnemyMonPP
	ld de, wEnemyMon1PP
	ld a, [wEnemyMoveListIndex]
.next
	ld b, $00
	ld c, a
	add hl, bc
	inc [hl] ; increment PP in the currently battling pokemon memory location
	ld h, d
	ld l, e
	add hl, bc
	ldh a, [hWhoseTurn]
	and a
	ld a, [wPlayerMonNumber] ; value for player turn
	jr z, .updatePP
	ldh a, [hIsInBattle]
	dec a
	ret z ; wild: wEnemyMonPartyPos is stale, no party struct to write
	ld a, [wEnemyMonPartyPos] ; value for enemy turn
.updatePP
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	inc [hl] ; increment PP in the party memory location
	ret

; function to adjust the base damage of an attack to account for type effectiveness
AdjustDamageForMoveType:
; values for player turn
	ld hl, wBattleMonType
	ld a, [hli]
	ld b, a    ; b = type 1 of attacker
	ld c, [hl] ; c = type 2 of attacker
	ld hl, wEnemyMonType
	ld a, [hli]
	ld d, a    ; d = type 1 of defender
	ld e, [hl] ; e = type 2 of defender
	ld a, [wPlayerMoveType]
	ld [wMoveType], a
	ldh a, [hWhoseTurn]
	and a
	jr z, .next
; values for enemy turn
	ld hl, wEnemyMonType
	ld a, [hli]
	ld b, a    ; b = type 1 of attacker
	ld c, [hl] ; c = type 2 of attacker
	ld hl, wBattleMonType
	ld a, [hli]
	ld d, a    ; d = type 1 of defender
	ld e, [hl] ; e = type 2 of defender
	ld a, [wEnemyMoveType]
	ld [wMoveType], a
.next
	ld a, [wMoveType]
	cp b ; does the move type match type 1 of the attacker?
	jr z, .sameTypeAttackBonus
	cp c ; does the move type match type 2 of the attacker?
	jr z, .sameTypeAttackBonus
	jr .skipSameTypeAttackBonus
.sameTypeAttackBonus
; if the move type matches one of the attacker's types
	ld hl, wDamage + 1
	ld a, [hld]
	ld h, [hl]
	ld l, a    ; hl = damage
	ld b, h
	ld c, l    ; bc = damage
	srl b
	rr c      ; bc = floor(0.5 * damage)
	add hl, bc ; hl = floor(1.5 * damage)
; store damage
	ld a, h
	ld [wDamage], a
	ld a, l
	ld [wDamage + 1], a
	ld hl, wDamageMultipliers
	set BIT_STAB_DAMAGE, [hl]
	; d/e still hold the defender's two types for the TypeEffects scan below.
	; The bridge helper uses both as scratch even when no STAB gift is active.
	push de
	farcall BridgeApplyStabDamageBoost
	pop de
.skipSameTypeAttackBonus
; Combine BOTH defender types into one multiplier first, then apply it once
; (Shin Red's fix). Vanilla multiplied per matching chart row but OVERWROTE
; wDamageMultipliers each time, so the "super effective"/"not very effective"
; text and hit sound reflected only the LAST matching row: Earthquake on
; Bulbasaur read "super effective", Fighting on Spearow "not very effective",
; though both deal neutral damage. One combined multiply also stops a 2x/0.5x
; pair from truncating odd damage down by 1.
	ld a, [wMoveType]
	ld b, a
	ld c, EFFECTIVE * 2 ; d/e still hold the defender's two types
	call TypeMatchupScan ; c = 0, 5, 10, 20, 40 or 80 (twentieths)
	ld a, c
	srl a ; -> tenths: 0, 2, 5, 10, 20, 40
	ld b, a
	ld a, [wDamageMultipliers]
	and 1 << BIT_STAB_DAMAGE
	or b
	ld [wDamageMultipliers], a
	ld a, c
	cp EFFECTIVE * 2
	jr z, .done ; neutral - leave damage untouched
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ld hl, wDamage
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hld]
	ldh [hMultiplicand + 2], a
	call Multiply
	ld a, EFFECTIVE * 2
	ldh [hDivisor], a
	ld b, 4
	call Divide
	ldh a, [hQuotient + 2]
	ld [hli], a
	ld b, a
	ldh a, [hQuotient + 3]
	ld [hl], a
	or b ; is damage 0?
	jr nz, .done
; if damage is 0, make the move miss
; this only occurs on an immunity, or if a move that would do 2 or 3 damage is 0.25x effective against the target
; WIP: NoScratchText miss-text feature, paused - see ROM_BIBLE.md 2026-09-02 entry.
; Resume by swapping this back to `ld a, MOVE_MISSED_NO_DAMAGE` once a byte is free.
	inc a
	ld [wMoveMissed], a
.done
; Two damage scalers share this single exit, split by whose turn it is. Hooked
; here rather than at the two call sites - one hook instead of two, and safe
; because both callers follow immediately with `call RandomizeDamage`, which
; takes no register inputs, so nothing of theirs is live across this return
; (farcall destroys b/h/l regardless of what the callee preserves). Both run
; before RandomizeDamage, i.e. the same stage of the pipeline as STAB and type
; effectiveness above.
;   PLAYER's turn -> ELEMENT BOY boost (custom_functions/element_boy.asm),
;                    if the move matches the equipped ELEMENT BOY's type.
;   ENEMY's turn  -> witch PRIZE_RESIST_SUPER, which softens super-effective
;                    hits. It stays in this bank because it scans TypeEffects,
;                    which is bank $0F data - see its header.
; The whose-turn test used to live at the top of RogueElementBoyDamageBoost as a
; `ret nz`; it moved here so the enemy-turn path has somewhere to go.
	ldh a, [hWhoseTurn]
	and a
	jp nz, RogueWitchResistSuperEffective
	call BridgeTrySuperEffectiveDamageBoost
	farcall BridgeApplyCuteDamageBoost
	farcall BridgeApplyRepeatDamageBoost
	farcall BridgeApplyLifeOrbDamageBoost
	farcall BridgeApplyCriticalDamageBoost
	farcall RogueElementBoyDamageBoost
	ret

; Apply School Type Expert only when the complete dual-type matchup remains
; genuinely super-effective after resistances and immunities are combined.
BridgeTrySuperEffectiveDamageBoost:
	ld a, EFFECTIVE * 2
	ld c, a
	ld a, [wEnemyMonType]
	ld d, a
	ld a, [wEnemyMonType + 1]
	ld e, a
	ld a, [wPlayerMoveType]
	ld b, a
	call TypeMatchupScan
	ld e, c
	farcall BridgeApplySuperEffectiveDamageBoost
	ret

; Read-only player move matchup preview.  This deliberately does not reuse
; AIGetTypeEffectiveness below: that routine is enemy-attacks-player only
; and reports in tenths rather than twentieths.  It also does not include
; RogueElementBoyDamageBoost.  That hook scales damage, not type effectiveness, so
; leaving it out of this readout is correct.
; Keep the accumulator in twentieths so two half-resistances remain x1/4
; instead of truncating 5 * 5 / 10 to an incorrect x0.2.
; Returns the accumulated type multiplier in e (0, 5, 10, 20, 40, or 80).
PreviewTypeMatchup:
	ld a, EFFECTIVE * 2
	ld c, a                    ; accumulated multiplier in twentieths, x1
	ld a, [wEnemyMonType]
	ld d, a                    ; defender type 1
	ld a, [wEnemyMonType + 1]
	ld e, a                    ; defender type 2
	ld a, [wPlayerMoveType]
	ld b, a                    ; attacking move type
	call TypeMatchupScan
	ld e, c
	ret

; ------------------------------------------------------------
; TypeMatchupScan
; The dual-type-aware TypeEffects walk, factored out of PreviewTypeMatchup so
; RogueWitchResistSuperEffective below can share it instead of carrying a second
; copy (~42 bytes saved in this bank, which is chronically tight).
; Stays in bank $0F because TypeEffects is bank $0F data - a caller in another
; bank must farcall in, never copy this loop.
; INPUT:  b = attacking move type, d/e = defender's two types,
;         c = accumulator seed (EFFECTIVE * 2 for a neutral start)
; OUTPUT: c = accumulated multiplier in twentieths (0, 5, 10, 20, 40, 80)
; Clobbers a, b, hl (every caller reads only c).
; Kept in twentieths so two half-resistances land on x1/4 rather than
; truncating 5 * 5 / 10 to an incorrect x0.2.
; TypeEffects is grouped by attacking type (data/types/type_matchups.asm):
; <attacker, row count, count x <defender, multiplier>>, $ff-terminated. Other
; attackers' groups are skipped whole, so a lookup reads ~15 group headers plus
; one group's rows instead of all 82 rows (2026-09-29, AI review option 2).
; ------------------------------------------------------------
TypeMatchupScan:
	ld hl, TypeEffects
.nextGroup
	ld a, [hli]                 ; this group's attacking type
	cp $ff
	ret z                       ; no group for this attacker: c is unchanged
	cp b
	ld a, [hli]                 ; its row count; ld keeps the cp flags
	jr z, .scanGroup
	add a                       ; two bytes per row
	add l
	ld l, a
	jr nc, .nextGroup
	inc h
	jr .nextGroup
.scanGroup
	ld b, a                     ; b = rows left; the attacker is found, and each
	                            ; attacker has exactly one group
.loop
	ld a, [hli]                 ; defending type of this row
	cp d
	jr z, .matchingPair
	cp e
	jr z, .matchingPair
	inc hl                      ; skip the multiplier
	jr .nextRow
.matchingPair
	ld a, [hli]                 ; multiplier for this type pair
	cp NO_EFFECT
	jr z, .zero
	cp NOT_VERY_EFFECTIVE
	jr z, .half
	cp SUPER_EFFECTIVE
	jr nz, .nextRow             ; EFFECTIVE leaves the accumulated value unchanged
	sla c
	jr .nextRow
.half
	srl c
.nextRow
	dec b
	jr nz, .loop
	ret
.zero
	xor a
	ld c, a
	ret

; ============================================================
; RogueWitchResistSuperEffective
; Witch PRIZE_RESIST_SUPER (permanent, earned once per run): incoming
; SUPER-EFFECTIVE damage is scaled to 3/4. Reached from AdjustDamageForMoveType's
; single exit on the ENEMY's turn, where RogueElementBoyDamageBoost (a player-only
; boost) used to simply `ret nz`.
;
; WHY THIS LIVES IN BANK $0F AND NOT IN THE ROGUE BANK WITH THE OTHER WITCH CODE:
; it has to scan TypeEffects, which is bank $0F data. A `ld hl, TypeEffects` /
; `[hli]` loop running from bank $2F would read whatever happens to be mapped at
; that address instead - the cross-bank read bug this project keeps hitting. The
; plan for this prize assumed a $2F home and "zero Battle Core cost"; the bank
; layout forbids it, so it costs ~65 bytes of the 199 the Phase 1 relocation
; freed.
;
; The effectiveness test deliberately does NOT read wDamageMultipliers, even
; though AdjustDamageForMoveType just computed it: that variable is overwritten
; per matching type pair, so for a dual type it holds only the LAST pair's
; multiplier and reads 0.5x for a 2x/0.5x mon. This accumulates across both
; defender types in twentieths,
; exactly like PreviewTypeMatchup above, so 2x/0.5x correctly cancels to neutral
; and 2x/2x correctly reads as 4x.
; ============================================================
RogueWitchResistSuperEffective:
	ld a, [wWitchPrizesEarned]
	and 1 << (PRIZE_RESIST_SUPER - 1)
	ret z                       ; prize not earned this run
	ld a, EFFECTIVE * 2
	ld c, a                     ; accumulated multiplier in twentieths, x1
	ld a, [wBattleMonType]
	ld d, a                     ; defender (the player) type 1
	ld a, [wBattleMonType + 1]
	ld e, a                     ; defender type 2
	ld a, [wEnemyMoveType]
	ld b, a                     ; attacking move type
	call TypeMatchupScan        ; shared with PreviewTypeMatchup above
	ld a, c
	cp EFFECTIVE * 2 + 1
	ret c                       ; neutral, resisted, or immune (c = 0) - this
	                            ; prize only softens genuinely super-effective hits
; wDamage -= wDamage / 4, i.e. x3/4 via shifts rather than Multiply + Divide.
; Two fewer HOME calls, ~12 fewer bytes, and it keeps hMultiplicand/hProduct
; untouched. Truncation differs from (damage * 3) / 4 by at most 1 and always in
; the player's favour (10 -> 8 here, 7 there), which is the right direction for a
; damage-reduction prize.
	ld hl, wDamage
	ld a, [hli]
	ld d, a
	ld e, [hl]                  ; de = damage (big-endian); hl = wDamage + 1
	ld b, d
	ld c, e
	srl b
	rr c
	srl b
	rr c                        ; bc = damage / 4
	ld a, e
	sub c
	ld e, a
	ld a, d
	sbc b
	ld d, a                     ; de = damage - damage/4
	ld [hl], e                  ; low byte
	dec hl
	ld [hl], d                  ; high byte
	ret

; How effective the enemy's move type is on the player's current pokemon,
; stored in [wTypeEffectiveness]. Shin Red's fix: both defender types now
; combine (0 immune, 2 = x1/4, 5 = x1/2, EFFECTIVE = neutral, 20 = x2, 40 = x4)
; and neutral is EFFECTIVE (10), not vanilla's $10. Vanilla stopped at the FIRST
; matching chart row, so the AI saw Earthquake vs Bulbasaur as resisted and
; Ice vs Articuno as resisted, while the real hit was neutral.
; Clobbers af, bc, de, hl.
AIGetTypeEffectiveness:
	ld a, [wEnemyMoveType]
	ld b, a                    ; b = type of enemy move
	ld hl, wBattleMonType
	ld a, [hli]
	ld d, a                    ; d = type 1 of player's pokemon
	ld e, [hl]                 ; e = type 2 of player's pokemon
	ld c, EFFECTIVE * 2
	call TypeMatchupScan
	srl c                      ; twentieths -> tenths
	ld a, c
	ld [wTypeEffectiveness], a
	ret

; ============================================================
; AI damage simulator (AI_OVERHAUL_PLAN.md Phase 3).
;
; Estimates what the enemy's currently-loaded move (the wEnemyMove* block, as
; left by the caller's ReadMove) would do to the player this turn, and stores
; the result in wAIDamageEstimate (16-bit, high byte first, same convention as
; wDamage). Deliberately reports the MAXIMUM roll - RandomizeDamage is never
; called - so the AI reasons about a deterministic upper bound rather than a
; distribution. This is pokecrystal's AIDamageCalc trick, and it is why the KO
; predicates built on top of this can be exact instead of probabilistic.
;
; WHY THIS LIVES HERE AND NOT WITH THE AI LAYERS IN BANK $0E:
; GetDamageVarsForEnemyAttack returns the damage inputs in b/c/d/e, and
; CalculateDamage consumes b/c/d/e. Those two calls must therefore be
; back-to-back PLAIN SAME-BANK calls. A farcall between them would destroy bc,
; because Bankswitch's own return bookkeeping does `ld bc, .Return` - the same
; class of constraint documented in ai_score_helpers.asm, reached from the
; opposite direction. Splitting this routine across banks is impossible without
; reimplementing the damage formula, so it stays beside the formula and the AI
; layers reach it with a single farcall per move.
;
; WHY IT CALLS AdjustDamageForMoveType RATHER THAN ITS OWN TYPE MATH:
; that routine already applies STAB and FULL dual-type stacking (it multiplies
; through every matching row of the chart, so 4x and 0.25x both come out right),
; which is exactly what the plan originally specced a new AIDualTypeEffectiveness
; to do. Using the real one is engine-exact by construction and cannot drift
; from what the move will actually do. It also makes BIRD resolve to neutral for
; free, since BIRD has no rows in the chart at all.
;
; SAFETY - the reason this routine is mostly save/restore:
; it runs during MOVE SELECTION, before the real turn executes, and every
; routine it calls writes real battle state. hWhoseTurn in particular is
; inherited: SelectEnemyMove never sets it, and both CalculateDamage and
; AdjustDamageForMoveType branch on it. Forging it to "enemy's turn" is
; load-bearing rather than cosmetic - it is also what makes
; AdjustDamageForMoveType's RogueElementBoyDamageBoost farcall self-cancel, since
; that boost returns immediately on any turn but the player's.
;
; ALIAS WARNING: wMoveType is the SAME BYTE as wTypeEffectiveness (and
; wPokedexNum, wMaxPP, wNumSetBits and several more - see the shared union in
; ram/wram.asm). It is saved and restored below, but do not read anything into
; that: AI_TYPES calls AIGetTypeEffectiveness on its own pass, which writes its
; own result into the same byte, so the value visibly changes across a full
; AI cycle no matter what this routine does. Verified by tier: it drifts at T1
; with the Phase 3 layers switched off, and does not drift at T0. Any future
; code that wants a wMoveType or wTypeEffectiveness value to survive an AI call
; must keep its own copy.
;
; CLOBBERS: af, bc, de, hl. All output is in WRAM.
; ============================================================
AIEstimateDamage::
; Entry point A: what the ENEMY's currently-loaded move would do to the player.
	ld bc, $0100
	jr _AIEstimateForTurn

; The same two directions as a CRITICAL hit (AI review CP2, 2026-11-12), for a
; move whose crit is near-certain (ai_crit.asm decides). The engine's own crit
; path does the work: unmodified stats on both sides (stages and screens
; ignored), doubled level. Its GetEnemyMonStat rebuilds the enemy's stat from
; species, level and DVs, writing wCurSpecies, wCurEnemyLevel, the mon header,
; wLoadedMonSpeedExp and the form context: the caller saves what it needs
; (AIEstimateMoveDamageCritAware does).
AIEstimateDamageCrit::
	ld bc, $0101
	jr _AIEstimateForTurn

AIEstimatePlayerDamageCrit::
	ld bc, $0001
	jr _AIEstimateForTurn

AIEstimatePlayerDamage::
; Entry point B: what the PLAYER's currently-loaded move would do to the enemy.
; The caller must have populated the wPlayerMove* block first (and is
; responsible for restoring it). This is the "am I about to die" half of Phase 3
; Step 2, consumed via AIDamageWouldKOEnemy.
	ld bc, $0000

_AIEstimateForTurn:
; b = the hWhoseTurn value to run under, and the ONLY thing that differs between
; the two directions - which is why they share one body rather than existing as
; two near-identical routines. That sharing is not just tidiness: Battle Core
; had ~171 bytes free when this was written, and a second copy would not fit.
; c = the wCriticalHitOrOHKO value to estimate under (0 = ordinary hit).
; bc survives the save block below (which touches only af and hl) and is dead by
; the time GetDamageVars* overwrites it with the attack stat.
;
; Save every byte the damage path below writes. Restored at .done in exactly
; reverse order; the guard branches jump there with the stack already balanced.
	ldh a, [hWhoseTurn]
	push af
	ld a, [wCriticalHitOrOHKO]
	push af
	ld a, [wMoveMissed]
	push af
	ld a, [wDamageMultipliers]
	push af
	ld a, [wMoveType]
	push af
	ld hl, wDamage
	ld a, [hli]
	push af
	ld a, [hl]
	push af
; Bridge Repeat (x1.15, BridgeApplyRepeatDamageBoost) reads wBridgeRepeatState,
; the CURRENT action's result: 0 at move selection and whatever the player's
; last move left afterwards. Predict it for the move being estimated instead,
; exactly as BridgePrepareRepeatAction will: 2 if it repeats wWitchPrevPlayerMove
; from the same party slot (AI_BACKLOG L4, 2026-09-30). Restored at .done.
	ld a, [wBridgeRepeatState]
	push af
	ld a, b
	and a
	jr nz, .repeatStaged ; the enemy's turn never reads it
	ld a, [wWitchPrevPlayerSlot]
	ld e, a ; e, not c: c carries the crit flag
	ld a, [wPlayerMonNumber]
	cp e
	ld a, 0
	jr nz, .stageRepeat
	ld a, [wWitchPrevPlayerMove]
	ld e, a
	ld a, [wPlayerMoveNum]
	cp e
	ld a, 0
	jr nz, .stageRepeat
	ld a, 2
.stageRepeat
	ld [wBridgeRepeatState], a
.repeatStaged

	ld a, b
	ldh [hWhoseTurn], a ; whichever side this entry point selected
	ld a, c
	ld [wCriticalHitOrOHKO], a ; 0 for the ordinary case, which also keeps
	                           ; GetDamageVarsFor*Attack off its crit branch and
	                           ; so off GetEnemyMonStat -> GetMonHeader and the
	                           ; wCurSpecies / wCurEnemyLevel / wLoadedMon* writes.
	                           ; Only the *Crit entries take that branch.
	xor a
	ld [wAIDamageEstimate], a
	ld [wAIDamageEstimate + 1], a

; Two move classes must never reach CalculateDamage from here. Read them from
; whichever move block this direction is attacking with.
	ld hl, wEnemyMoveEffect
	ld a, b
	and a
	jr nz, .gotMoveBlock
	ld hl, wPlayerMoveEffect
.gotMoveBlock
	ld a, [hli] ; effect; hl now points at that same block's power byte
	cp SUPER_FANG_EFFECT
	jr z, .superFang
	cp SPECIAL_DAMAGE_EFFECT
	jr z, .specialDamage
	cp OHKO_EFFECT
	jp z, .done ; CalculateDamage dispatches OHKO_EFFECT straight into
	            ; JumpToOHKOMoveEffect, which CALLS JumpMoveEffect - i.e. it
	            ; executes the real move effect. Running that here would fire a
	            ; move in the middle of scoring. OHKO legality is already owned
	            ; by AIRedundant_OHKO (speed; Gen 1 has no level rule), so report
	            ; zero and leave the scoring to it.
	ld a, [hl]
	and a
	jr z, .done ; status move: nothing to estimate

	ld a, b
	and a
	jr z, .playerAttacks
	call GetDamageVarsForEnemyAttack ; b = attack, c = defense, d = power, e = level
	jr .calculate
.playerAttacks
	call GetDamageVarsForPlayerAttack
.calculate
	call CalculateDamage             ; -> wDamage, before STAB and type
	call AdjustDamageForMoveType     ; STAB + dual-type, engine-exact
	ld hl, wDamage
	ld a, [hli]
	ld [wAIDamageEstimate], a
	ld a, [hl]
	ld [wAIDamageEstimate + 1], a
	jr .done

; --- Fixed-damage moves -----------------------------------------------------
; These bypass the damage formula completely, so the ordinary path above would
; value them off their base power - which the move table stores as 1, or 0 for
; Night Shade. That is why they are dispatched BEFORE the zero-power guard:
; without this, Night Shade is discarded as a status move and Seismic Toss is
; estimated at about 2 instead of the attacker's level.
;
; AdjustDamageForMoveType is deliberately NOT applied to any of them. In this
; engine fixed-damage moves ignore type immunity and effectiveness entirely
; (AI_OVERHAUL_PLAN.md follow-up F1), so scaling by the type chart would be
; wrong, not merely redundant - a Seismic Toss into a Ghost really does connect.
;
; Values verified against ApplyAttackToPlayerPokemon's .specialDamage and
; .superFangEffect, not recalled.
.superFang
; Super Fang sets damage to half the DEFENDER's current HP, so its value scales
; with how healthy the target is. Execution clamps to 1, including at 1 HP.
	ld hl, wBattleMonHP ; b = 1: enemy attacks, so the player defends
	ld a, b
	and a
	jr nz, .gotDefenderHP
	ld hl, wEnemyMonHP
.gotDefenderHP
	ld a, [hli]
	ld d, a
	ld e, [hl] ; de = defender's current HP
	srl d
	rr e       ; de = half of it
	ld a, d
	or e
	jr nz, .storeFixed
	inc e ; match both real Super Fang effect paths' minimum damage
	jr .storeFixed

.specialDamage
	ld hl, wEnemyMonLevel ; the ATTACKER's level, so this follows b as well
	ld a, b
	and a
	jr nz, .gotLevel
	ld hl, wBattleMonLevel
.gotLevel
	ld a, [hl]
	ld e, a
	ld d, 0 ; de = attacker level, which is already the answer for two of these
	ld a, [wEnemyMoveNum]
	bit 0, b
	jr nz, .gotMoveNum
	ld a, [wPlayerMoveNum]
.gotMoveNum
	cp SEISMIC_TOSS
	jr z, .storeFixed
	cp NIGHT_SHADE
	jr z, .storeFixed
	cp SONICBOOM
	jr z, .sonicBoom
	cp DRAGON_RAGE
	jr z, .dragonRage
; Psywave rolls uniformly in [1, level * 1.5), so its EXPECTED value is three
; quarters of the level. The expectation is used rather than a roll on purpose:
; the simulator has to stay deterministic or every scenario built on it turns
; flaky. Computed as level - level/4 to avoid a multiply.
	ld a, e
	srl a
	srl a
	ld d, a
	ld a, e
	sub d
	ld e, a
	ld d, 0
	jr .storeFixed
.sonicBoom
	ld de, SONICBOOM_DAMAGE
	jr .storeFixed
.dragonRage
	ld de, DRAGON_RAGE_DAMAGE
.storeFixed
	ld a, d
	ld [wAIDamageEstimate], a
	ld a, e
	ld [wAIDamageEstimate + 1], a
.done
	pop af
	ld [wBridgeRepeatState], a
	ld hl, wDamage + 1
	pop af
	ld [hld], a
	pop af
	ld [hl], a
	pop af
	ld [wMoveType], a
	pop af
	ld [wDamageMultipliers], a
	pop af
	ld [wMoveMissed], a
	pop af
	ld [wCriticalHitOrOHKO], a
	pop af
	ldh [hWhoseTurn], a
	ret

; Carry SET if the move id in e appears in HighCriticalMoves (Karate Chop,
; Razor Leaf, Crabhammer, Slash - the vanilla high-crit-rate moves). Farcalled
; from ai_risky.asm: bank $0E cannot read this bank's DATA directly any more
; than it can call this bank's CODE - same rule as AIEstimateDamage's
; placement, just for a table lookup instead of a routine.
;
; INPUT IN e, NOT a: Bankswitch's first instruction (`ldh a, [hLoadedROMBank]`)
; clobbers a before this routine ever runs, so an argument cannot travel in a
; across a farcall - only de survives the trip in both directions. Same rule
; documented on AIGetPlayerMoveN's move to bank $0E, from the opposite angle:
; that routine had to move IN-bank because its `a` argument made a farcall
; impossible; this one instead changes its OWN contract to use de, since (unlike
; the accessor seam) nothing else needs this table read from bank $0E's hot path.
; Clobbers af, hl.
AIIsHighCritMove::
	ld hl, HighCriticalMoves
.loop
	ld a, [hli]
	cp $ff
	jr z, .no
	cp e
	jr nz, .loop
	scf
	ret
.no
	and a
	ret

INCLUDE "data/types/type_matchups.asm"

; some tests that need to pass for a move to hit
; Special form (func_special_form.asm) caps for the attacking / defending mon
; this turn, chosen by hWhoseTurn. Returns a = capability bitfield (0 if none).
; GetSpecialFormCaps returns in e (a can't survive its farcall); these are
; plain same-bank calls, so `ld a, e` converts back to a for their callers.
; CLOBBERS: af, bc, de, hl (all callers below account for this).
GetAttackerSpecialFormCaps:
	ldh a, [hWhoseTurn]
	and a
	ld de, wBattleMon
	jr z, .go
	ld de, wEnemyMon
.go
	farcall GetSpecialFormCaps
	ld a, e
	ret

GetTargetSpecialFormCaps:
	ldh a, [hWhoseTurn]
	and a
	ld de, wEnemyMon
	jr z, .go
	ld de, wBattleMon
.go
	farcall GetSpecialFormCaps
	ld a, e
	ret

MoveHitTest:
; player's turn
	ld hl, wEnemyBattleStatus1
	ld de, wPlayerMoveEffect
	ld bc, wEnemyMonStatus
	ldh a, [hWhoseTurn]
	and a
	jr z, .dreamEaterCheck
; enemy's turn
	ld hl, wPlayerBattleStatus1
	ld de, wEnemyMoveEffect
	ld bc, wBattleMonStatus
.dreamEaterCheck
	ld a, [de]
	cp DREAM_EATER_EFFECT
	jr nz, .swiftCheck
	ld a, [bc]
	and SLP_MASK
	jp z, .moveMissed
.swiftCheck
	ld a, [de]
	cp SWIFT_EFFECT
	ret z ; Swift never misses (this was fixed from the Japanese versions)
	call CheckTargetSubstitute ; substitute check (note that this overwrites a)
	jr z, .checkForDigOrFlyStatus
; Ordinary drain attacks damage the doll; DrainHPEffect_ suppresses healing.
; Dream Eater and Leech Seed retain their existing Substitute protection.
	ld a, [de]
	cp DREAM_EATER_EFFECT
	jp z, .moveMissed
	; LEECH_SEED is NOT vanilla intent - it is shinpokered's own addition and a
	; deliberate balance call (approved 2026-08-18). Note it interacts with the
	; AI overhaul's Leech/Toxic stall plans.
	cp LEECH_SEED_EFFECT
	jp z, .moveMissed
.checkForDigOrFlyStatus
; Validate Mist before No Guard, which only bypasses accuracy/invulnerability.
	ldh a, [hWhoseTurn]
	and a
	jr nz, .enemyTurn
; player's turn
; this checks if the move effect is disallowed by mist
	ld a, [wPlayerMoveEffect]
	cp ATTACK_DOWN1_EFFECT
	jr c, .skipEnemyMistCheck
	cp HAZE_EFFECT + 1
	jr c, .enemyMistCheck
	cp ATTACK_DOWN2_EFFECT
	jr c, .skipEnemyMistCheck
	cp REFLECT_EFFECT + 1
	jr c, .enemyMistCheck
	jr .skipEnemyMistCheck
.enemyMistCheck
; if move effect is from $12 to $19 inclusive or $3a to $41 inclusive
; i.e. the following moves
; GROWL, TAIL WHIP, LEER, STRING SHOT, SAND-ATTACK, SMOKESCREEN, KINESIS,
; FLASH, CONVERSION*, HAZE*, SCREECH, LIGHT SCREEN*, REFLECT*
; the moves that are marked with an asterisk are not affected since this
; function is not called when those moves are used
	ld a, [wEnemyBattleStatus2]
	bit PROTECTED_BY_MIST, a ; is mon protected by mist?
	jp nz, .moveMissed
.skipEnemyMistCheck
	ld a, [wPlayerBattleStatus2]
	jr .checkNoGuard
.enemyTurn
	ld a, [wEnemyMoveEffect]
	cp ATTACK_DOWN1_EFFECT
	jr c, .skipPlayerMistCheck
	cp HAZE_EFFECT + 1
	jr c, .playerMistCheck
	cp ATTACK_DOWN2_EFFECT
	jr c, .skipPlayerMistCheck
	cp REFLECT_EFFECT + 1
	jr c, .playerMistCheck
	jr .skipPlayerMistCheck
.playerMistCheck
; similar to enemy mist check
	ld a, [wPlayerBattleStatus2]
	bit PROTECTED_BY_MIST, a ; is mon protected by mist?
	jp nz, .moveMissed
.skipPlayerMistCheck
	ld a, [wEnemyBattleStatus2]
.checkNoGuard
; Dream Eater's sleep requirement, Substitute and Mist have already passed.
; Preserve the target status1 pointer and the attacker's X Accuracy byte.
	push af
	push hl
	call GetAttackerSpecialFormCaps
	bit SF_NEVER_MISS, a
	jr nz, .noGuardChecked
	call GetTargetSpecialFormCaps
	bit SF_ALWAYS_HIT, a
.noGuardChecked
	pop hl
	pop bc ; b = attacker status2; pops preserve the No Guard test flags
	ret nz
	bit INVULNERABLE, [hl]
	jp nz, .moveMissed
	bit USING_X_ACCURACY, b ; X Accuracy still cannot bypass Fly/Dig
	ret nz ; if so, always hit regardless of accuracy/evasion
.calcHitChance
	call CalcHitChance ; scale the move accuracy according to attacker's accuracy and target's evasion
	ld a, [wPlayerMoveAccuracy]
	ld b, a
	ldh a, [hWhoseTurn]
	and a
	jr z, .doAccuracyCheck
	ld a, [wEnemyMoveAccuracy]
	ld b, a
.doAccuracyCheck
; A move hits when the random byte is at most the final accuracy threshold.
; Vanilla required a strictly lower roll. Accepting equality adds one hit
; out of 256 at every threshold and makes a threshold of 255 a guaranteed hit.
; Base thresholds are floor(255 * listed percent / 100). At neutral stages
; with no bonuses, accepting equality brings all listed accuracies in Moves
; closer to their stated percentages. It's an overall very small increase in accuracy(adds 0.390625 percentage points)
; A listed 90% move goes from 89.4531% to 89.8438%
; originally ported from Pokemon Shin Red
	ld e, b
	farcall BridgeAdjustAccuracyThreshold
	ld b, e
	call BattleRandom
	cp b
	jr z, .move_hit
	jr nc, .moveMissed
.move_hit
	ret
.moveMissed
	xor a
	ld hl, wDamage ; zero the damage
	ld [hli], a
	ld [hl], a
	inc a
	ld [wMoveMissed], a
	ldh a, [hWhoseTurn]
	and a
	jr z, .playerTurn
; enemy's turn
	ld hl, wEnemyBattleStatus1
	res USING_TRAPPING_MOVE, [hl] ; end multi-turn attack e.g. wrap
	ret
.playerTurn
	ld hl, wPlayerBattleStatus1
	res USING_TRAPPING_MOVE, [hl] ; end multi-turn attack e.g. wrap
	ret

; values for player turn
CalcHitChance:
	ld hl, wPlayerMoveAccuracy
	ldh a, [hWhoseTurn]
	and a
	ld a, [wPlayerMonAccuracyMod]
	ld b, a
	ld a, [wEnemyMonEvasionMod]
	ld c, a
	jr z, .next
; values for enemy turn
	ld hl, wEnemyMoveAccuracy
	ld a, [wEnemyMonAccuracyMod]
	ld b, a
	ld a, [wPlayerMonEvasionMod]
	ld c, a
.next
	ld a, $0e
	sub c
	ld c, a ; c = 14 - EVASIONMOD (this "reflects" the value over 7, so that an increase in the target's evasion
	       ; decreases the hit chance instead of increasing the hit chance)
; zero the high bytes of the multiplicand
	xor a
	ldh [hMultiplicand], a
	ldh [hMultiplicand + 1], a
	ld a, [hl]
	ldh [hMultiplicand + 2], a ; set multiplicand to move accuracy
	push hl
	ld d, $02 ; loop has two iterations
; loop to do the calculations, the first iteration multiplies by the accuracy ratio and
; the second iteration multiplies by the evasion ratio
.loop
	push bc
	ld hl, StatModifierRatios  ; stat modifier ratios
	dec b
	sla b
	ld c, b
	ld b, $00
	add hl, bc ; hl = address of stat modifier ratio
	pop bc
	ld a, [hli]
	ldh [hMultiplier], a ; set multiplier to the numerator of the ratio
	call Multiply
	ld a, [hl]
	ldh [hDivisor], a ; set divisor to the the denominator of the ratio
	                 ; (the dividend is the product of the previous multiplication)
	ld b, $04 ; number of bytes in the dividend
	call Divide
	ldh a, [hQuotient + 3]
	ld b, a
	ldh a, [hQuotient + 2]
	or b
	jp nz, .nextCalculation
; make sure the result is always at least one
	ldh [hQuotient + 2], a
	ld a, $01
	ldh [hQuotient + 3], a
.nextCalculation
	ld b, c
	dec d
	jr nz, .loop
	ldh a, [hQuotient + 2]
	and a ; is the calculated hit chance over 0xFF?
	ldh a, [hQuotient + 3]
	jr z, .storeAccuracy
; if calculated hit chance over 0xFF
	ld a, $ff ; set the hit chance to 0xFF
.storeAccuracy
	pop hl
	ld [hl], a ; store the hit chance in the move accuracy variable
	ret

; multiplies damage by a random percentage from ~85% to 100%
RandomizeDamage:
	ld hl, wDamage
	ld a, [hli]
	and a
	jr nz, .DamageGreaterThanOne
	ld a, [hl]
	cp 2
	ret c ; return if damage is equal to 0 or 1
.DamageGreaterThanOne
	xor a
	ldh [hMultiplicand], a
	dec hl
	ld a, [hli]
	ldh [hMultiplicand + 1], a
	ld a, [hl]
	ldh [hMultiplicand + 2], a
; loop until a random number greater than or equal to 217 is generated
.loop
	call BattleRandom
	rrca
	cp 85 percent + 1
	jr c, .loop
	ldh [hMultiplier], a
	call Multiply ; multiply damage by the random number, which is in the range [217, 255]
	ld a, 255
	ldh [hDivisor], a
	ld b, $4
	call Divide ; divide the result by 255
; store the modified damage
	ldh a, [hQuotient + 2]
	ld hl, wDamage
	ld [hli], a
	ldh a, [hQuotient + 3]
	ld [hl], a
	ret

; for more detailed commentary, see equivalent function for player side (ExecutePlayerMove)
ExecuteEnemyMove:
	ld a, [wEnemySelectedMove]
	ASSERT CANNOT_MOVE == $ff
	inc a
	jp z, ExecuteEnemyMoveDone
	call PrintGhostText
	jp z, ExecuteEnemyMoveDone
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .executeEnemyMove
	ld b, $1
	ld a, [wSerialExchangeNybbleReceiveData]
	cp LINKBATTLE_STRUGGLE
	jr z, .executeEnemyMove
	cp 4
	ret nc
.executeEnemyMove
	ld hl, wAILayer2Encouragement
	inc [hl]
	xor a
	ld [wMoveMissed], a
	ld [wMoveDidntMiss], a
	ld a, EFFECTIVE
	ld [wDamageMultipliers], a
	call CheckEnemyStatusConditions
	jr nz, .enemyHasNoSpecialConditions
	jp hl
.enemyHasNoSpecialConditions
	ld hl, wEnemyBattleStatus1
	bit CHARGING_UP, [hl] ; is the enemy charging up for attack?
	jr nz, EnemyCanExecuteChargingMove ; if so, jump
	call GetCurrentMove

CheckIfEnemyNeedsToChargeUp:
	ld a, [wEnemyMoveEffect]
	cp CHARGE_EFFECT
	jp z, JumpMoveEffect
	cp FLY_EFFECT
	jp z, JumpMoveEffect
	jr EnemyCanExecuteMove
EnemyCanExecuteChargingMove:
	ld hl, wEnemyBattleStatus1
	res CHARGING_UP, [hl] ; no longer charging up for attack
	res INVULNERABLE, [hl] ; no longer invulnerable to typical attacks
	ld a, [wEnemyMoveNum]
	ld [wNameListIndex], a
	ld a, BANK(MoveNames)
	ld [wPredefBank], a
	ld a, MOVE_NAME
	ld [wNameListType], a
	call GetName
	ld de, wNameBuffer
	call CopyToStringBuffer
EnemyCanExecuteMove:
	xor a
	ld [wMonIsDisobedient], a
	call DisplayUsedMoveText
	farcall EnemyMoveExecuted ; AI_BACKLOG L1 move history (AITrackExecutedEnemyMove),
	                          ; then DecrementPP: enemies spend PP. No args -
	                          ; see enemy_move_pp.asm.
	ld a, [wEnemyMoveEffect]
	ld hl, ResidualEffects1
	ld de, $1
	call IsInArray
	jp c, JumpMoveEffect
	ld a, [wEnemyMoveEffect]
	ld hl, SpecialEffectsCont
	ld de, $1
	call IsInArray
	call c, JumpMoveEffect
EnemyCalcMoveDamage:
	call SwapPlayerAndEnemyLevels
	ld a, [wEnemyMoveEffect]
	ld hl, SetDamageEffects
	ld de, $1
	call IsInArray
	jp c, EnemyMoveHitTest
	call CriticalHitTest
	call HandleCounterMove
	jr z, HandleIfEnemyMoveMissed
	call SwapPlayerAndEnemyLevels
	call GetDamageVarsForEnemyAttack
	call SwapPlayerAndEnemyLevels
	call CalculateDamage
	jp z, EnemyCheckIfFlyOrChargeEffect
	call AdjustDamageForMoveType
	call RandomizeDamage

EnemyMoveHitTest:
	call MoveHitTest
HandleIfEnemyMoveMissed:
	ld a, [wMoveMissed]
	and a
	jr z, .moveDidNotMiss
	ld a, [wEnemyMoveEffect]
	cp EXPLODE_EFFECT
	jr z, HandleExplosionMiss
	jr EnemyCheckIfFlyOrChargeEffect
.moveDidNotMiss
	call SwapPlayerAndEnemyLevels

GetEnemyAnimationType:
	ld a, [wEnemyMoveEffect]
	and a
	ld a, ANIMATIONTYPE_SHAKE_SCREEN_VERTICALLY
	jr z, PlayEnemyMoveAnimation
	ld a, ANIMATIONTYPE_SHAKE_SCREEN_HORIZONTALLY_HEAVY
	jr PlayEnemyMoveAnimation
HandleExplosionMiss:
	call SwapPlayerAndEnemyLevels
	xor a
PlayEnemyMoveAnimation:
	push af
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a ; does mon have a substitute?
	ld hl, HideSubstituteShowMonAnim
	ld b, BANK(HideSubstituteShowMonAnim)
	call nz, Bankswitch
	pop af
	ld [wAnimationType], a
	ld a, [wEnemyMoveNum]
	call PlayMoveAnimation
	call HandleExplodingAnimation
	call DrawEnemyHUDAndHPBar
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a ; does mon have a substitute?
	ld hl, ReshowSubstituteAnim
	ld b, BANK(ReshowSubstituteAnim)
	call nz, Bankswitch ; slide the substitute's sprite out
	jr EnemyCheckIfMirrorMoveEffect

EnemyCheckIfFlyOrChargeEffect:
	call SwapPlayerAndEnemyLevels
	ld c, 30
	call DelayFrames
	ld a, [wEnemyMoveEffect]
	cp FLY_EFFECT
	jr z, .playAnim
	cp CHARGE_EFFECT
	jr z, .playAnim
	jr EnemyCheckIfMirrorMoveEffect
.playAnim
	xor a
	ld [wAnimationType], a
	ld a, STATUS_AFFECTED_ANIM
	call PlayMoveAnimation
EnemyCheckIfMirrorMoveEffect:
	ld a, [wEnemyMoveEffect]
	cp MIRROR_MOVE_EFFECT
	jr nz, .notMirrorMoveEffect
	call MirrorMoveCopyMove
	jp z, ExecuteEnemyMoveDone
	jp CheckIfEnemyNeedsToChargeUp
.notMirrorMoveEffect
	cp METRONOME_EFFECT
	jr nz, .notMetronomeEffect
	call MetronomePickMove
	jp CheckIfEnemyNeedsToChargeUp
.notMetronomeEffect
	ld a, [wEnemyMoveEffect]
	ld hl, ResidualEffects2
	ld de, $1
	call IsInArray
	jp c, JumpMoveEffect
	ld a, [wMoveMissed]
	and a
	jr z, .moveDidNotMiss
	call PrintMoveFailureText
	ld a, [wEnemyMoveEffect]
	cp EXPLODE_EFFECT
	jr z, .handleExplosionMiss
	jp ExecuteEnemyMoveDone
.moveDidNotMiss
	call ApplyAttackToPlayerPokemon
	call PrintCriticalOHKOText
	callfar DisplayEffectiveness
	ld a, 1
	ld [wMoveDidntMiss], a
.handleExplosionMiss
	ld a, [wEnemyMoveEffect]
	ld hl, AlwaysHappenSideEffects
	ld de, $1
	call IsInArray
	call c, JumpMoveEffect
	ld hl, wBattleMonHP
	ld a, [hli]
	ld b, [hl]
	or b
	ret z
	call HandleBuildingRage
	ld hl, wEnemyBattleStatus1
	bit ATTACKING_MULTIPLE_TIMES, [hl] ; is mon hitting multiple times? (example: double kick)
	jr z, .notMultiHitMove
	push hl
	ld hl, wEnemyNumAttacksLeft
	dec [hl]
	pop hl
	jp nz, GetEnemyAnimationType
	res ATTACKING_MULTIPLE_TIMES, [hl] ; mon is no longer hitting multiple times
	ld hl, HitXTimesText
	call PrintText
	xor a
	ld [wEnemyNumHits], a
.notMultiHitMove
	ld a, [wEnemyMoveEffect]
	and a
	jr z, ExecuteEnemyMoveDone
	ld hl, SpecialEffects
	ld de, $1
	call IsInArray
	call nc, JumpMoveEffect
	jr ExecuteEnemyMoveDone

HitXTimesText:
	text_far _HitXTimesText
	text_end

ExecuteEnemyMoveDone:
	ld b, $1
	ret

; checks for various status conditions affecting the enemy mon
; stores whether the mon cannot use a move this turn in Z flag
CheckEnemyStatusConditions:
	ld hl, wEnemyMonStatus
	ld a, [hl]
	and SLP_MASK
	jr z, .checkIfFrozen
	dec a ; decrement number of turns left
	ld [wEnemyMonStatus], a
	and a
	jr z, .wokeUp ; if the number of turns hit 0, wake up
	ld hl, FastAsleepText
	call PrintText
	xor a
	ld [wAnimationType], a
	ld a, SLP_ANIM
	call PlayMoveAnimation
	jr .sleepDone
.wokeUp
	ld hl, WokeUpText
	call PrintText
.sleepDone
	xor a
	ld [wEnemyUsedMove], a
	ld hl, ExecuteEnemyMoveDone ; enemy can't move this turn
	jp .enemyReturnToHL
.checkIfFrozen
	bit FRZ, [hl]
	jr z, .checkIfTrapped
	ld hl, IsFrozenText
	call PrintText
	xor a
	ld [wEnemyUsedMove], a
	ld hl, ExecuteEnemyMoveDone ; enemy can't move this turn
	jp .enemyReturnToHL
.checkIfTrapped
	ld a, [wPlayerBattleStatus1]
	bit USING_TRAPPING_MOVE, a ; is the player using a multi-turn attack like warp
	jp z, .checkIfFlinched
	ld hl, CantMoveText
	call PrintText
	ld hl, ExecuteEnemyMoveDone ; enemy can't move this turn
	jp .enemyReturnToHL
.checkIfFlinched
	ld hl, wEnemyBattleStatus1
	bit FLINCHED, [hl] ; check if enemy mon flinched
	jp z, .checkIfMustRecharge
	res FLINCHED, [hl]
	ld hl, FlinchedText
	call PrintText
	ld hl, ExecuteEnemyMoveDone ; enemy can't move this turn
	jp .enemyReturnToHL
.checkIfMustRecharge
	ld hl, wEnemyBattleStatus2
	bit NEEDS_TO_RECHARGE, [hl] ; check if enemy mon has to recharge after using a move
	jr z, .checkIfAnyMoveDisabled
	res NEEDS_TO_RECHARGE, [hl]
	ld hl, MustRechargeText
	call PrintText
	ld hl, ExecuteEnemyMoveDone ; enemy can't move this turn
	jp .enemyReturnToHL
.checkIfAnyMoveDisabled
	ld hl, wEnemyDisabledMove
	ld a, [hl]
	and a
	jr z, .checkIfConfused
	predef DisableCounterFixup ; Shin Red import Phase 13.7; returns hl intact
	ld a, [hl]
	dec a ; decrement disable counter
	ld [hl], a
	and $f ; did disable counter hit 0?
	jr nz, .checkIfConfused
	ld [hl], a
	ld [wEnemyDisabledMoveNumber], a
	ld hl, DisabledNoMoreText
	call PrintText
.checkIfConfused
	ld a, [wEnemyBattleStatus1]
	add a ; check if enemy mon is confused
	jp nc, .checkIfTriedToUseDisabledMove
	ld hl, wEnemyConfusedCounter
	dec [hl]
	jr nz, .isConfused
	ld hl, wEnemyBattleStatus1
	res CONFUSED, [hl] ; if confused counter hit 0, reset confusion status
	ld hl, ConfusedNoMoreText
	call PrintText
	jp .checkIfTriedToUseDisabledMove
.isConfused
	ld hl, IsConfusedText
	call PrintText
	xor a
	ld [wAnimationType], a
	ld a, CONF_ANIM
	call PlayMoveAnimation
	call BattleRandom
	cp $80
	jr c, .checkIfTriedToUseDisabledMove
	ld hl, wEnemyBattleStatus1
	ld a, [hl]
	and 1 << CONFUSED ; if mon hurts itself, clear every other status from wEnemyBattleStatus1
	ld [hl], a
	ld hl, HurtItselfText
	call PrintText
	ld hl, wBattleMonDefense
	ld a, [hli]
	push af
	ld a, [hld]
	push af
	ld a, [wEnemyMonDefense]
	ld [hli], a
	ld a, [wEnemyMonDefense + 1]
	ld [hl], a
	ld hl, wEnemyMoveEffect
	push hl
	ld a, [hl]
	push af
	xor a
	ld [hli], a
	ld [wCriticalHitOrOHKO], a
	ld a, 40
	ld [hli], a
	xor a
	ld [hl], a
	call GetDamageVarsForEnemyAttack
	call CalculateDamage
	pop af
	pop hl
	ld [hl], a
	ld hl, wBattleMonDefense + 1
	pop af
	ld [hld], a
	pop af
	ld [hl], a
	xor a
	ld [wAnimationType], a
	ldh [hWhoseTurn], a
	ld a, POUND
	call PlayMoveAnimation
	ld a, $1
	ldh [hWhoseTurn], a
	call ApplyDamageToEnemyPokemon.directDamage
	call ZeroLastDamage
	jr .monHurtItselfOrFullyParalysed
.checkIfTriedToUseDisabledMove
; prevents a disabled move that was selected before being disabled from being used
	ld a, [wEnemyDisabledMoveNumber]
	and a
	jr z, .checkIfParalysed
	ld hl, wEnemySelectedMove
	cp [hl]
	jr nz, .checkIfParalysed
	call PrintMoveIsDisabledText
	ld hl, ExecuteEnemyMoveDone ; if a disabled move was somehow selected, player can't move this turn
	jp .enemyReturnToHL
.checkIfParalysed
	ld hl, wEnemyMonStatus
	bit PAR, [hl]
	jr z, .checkIfUsingBide
	call BattleRandom
	cp 25 percent ; chance to be fully paralysed
	jr nc, .checkIfUsingBide
	ld hl, FullyParalyzedText
	call PrintText
.monHurtItselfOrFullyParalysed
	ld hl, wEnemyBattleStatus1
	ld a, [hl]
	; clear bide, thrashing about, charging up, and multi-turn moves such as warp
	and ~((1 << STORING_ENERGY) | (1 << THRASHING_ABOUT) | (1 << CHARGING_UP) | (1 << USING_TRAPPING_MOVE) | (1 << INVULNERABLE))
	ld [hl], a
	ld a, [wEnemyMoveEffect]
	cp FLY_EFFECT
	jr z, .flyOrChargeEffect
	cp CHARGE_EFFECT
	jr z, .flyOrChargeEffect
	jr .notFlyOrChargeEffect
.flyOrChargeEffect
	xor a
	ld [wAnimationType], a
	ld a, STATUS_AFFECTED_ANIM
	call PlayMoveAnimation
.notFlyOrChargeEffect
	ld hl, ExecuteEnemyMoveDone
	jp .enemyReturnToHL ; if using a two-turn move, enemy needs to recharge the first turn
.checkIfUsingBide
	ld hl, wEnemyBattleStatus1
	bit STORING_ENERGY, [hl] ; is mon using bide?
	jr z, .checkIfThrashingAbout
	xor a
	ld [wEnemyMoveNum], a
	; damage taken is accumulated as each hit lands (BideStoreDamage)
	ld hl, wEnemyNumAttacksLeft
	dec [hl] ; did Bide counter hit 0?
	jr z, .unleashEnergy
	ld hl, ExecuteEnemyMoveDone
	jp .enemyReturnToHL ; unless mon unleashes energy, can't move this turn
.unleashEnergy
	ld hl, wEnemyBattleStatus1
	res STORING_ENERGY, [hl] ; not using bide any more
	ld hl, UnleashedEnergyText
	call PrintText
	ld a, $1
	ld [wEnemyMovePower], a
	ld hl, wEnemyBideAccumulatedDamage + 1
	ld a, [hld]
	add a
	ld b, a
	ld [wDamage + 1], a
	ld a, [hl]
	rl a ; double the damage
	ld [wDamage], a
	or b
	jr nz, .next
	ld a, $1
	ld [wMoveMissed], a
.next
	xor a
	ld [hli], a
	ld [hl], a
	ld a, BIDE
	ld [wEnemyMoveNum], a
	call SwapPlayerAndEnemyLevels
	ld hl, HandleIfEnemyMoveMissed ; skip damage calculation, DecrementPP and MoveHitTest
	jp .enemyReturnToHL
.checkIfThrashingAbout
	bit THRASHING_ABOUT, [hl] ; is mon using thrash or petal dance?
	jr z, .checkIfUsingMultiturnMove
	ld a, THRASH
	ld [wEnemyMoveNum], a
	ld hl, ThrashingAboutText
	call PrintText
	ld hl, wEnemyNumAttacksLeft
	dec [hl] ; did Thrashing About counter hit 0?
	ld hl, EnemyCalcMoveDamage ; skip DecrementPP
	jp nz, .enemyReturnToHL
	push hl
	ld hl, wEnemyBattleStatus1
	res THRASHING_ABOUT, [hl] ; mon is no longer using thrash or petal dance
	set CONFUSED, [hl] ; mon is now confused
	call BattleRandom
	and $3
	inc a
	inc a ; confused for 2-5 turns
	ld [wEnemyConfusedCounter], a
	pop hl ; skip DecrementPP
	jp .enemyReturnToHL
.checkIfUsingMultiturnMove
	bit USING_TRAPPING_MOVE, [hl] ; is mon using multi-turn move?
	jp z, .checkIfUsingRage
	ld hl, AttackContinuesText
	call PrintText
	ld hl, wEnemyNumAttacksLeft
	dec [hl]
	ld hl, GetEnemyAnimationType ; skip damage calculation (deal damage equal to last hit),
	                             ; DecrementPP and MoveHitTest
	jp nz, .enemyReturnToHL ; redundant leftover code, the case wEnemyNumAttacksLeft == 0
							; is handled within CheckNumAttacksLeft
	jp .enemyReturnToHL
.checkIfUsingRage
	ld a, [wEnemyBattleStatus2]
	bit USING_RAGE, a ; is mon using rage?
	jp z, .checkEnemyStatusConditionsDone ; if we made it this far, mon can move normally this turn
	ld a, RAGE
	ld [wNamedObjectIndex], a
	call GetMoveName
	call CopyToStringBuffer
	xor a
	ld [wEnemyMoveEffect], a
	ld hl, EnemyCanExecuteMove
	jp .enemyReturnToHL
.enemyReturnToHL
	xor a ; set Z flag
	ret
.checkEnemyStatusConditionsDone
	ld a, $1
	and a ; clear Z flag
	ret

GetCurrentMove:
	ldh a, [hWhoseTurn]
	and a
	jp z, .player
	ld de, wEnemyMoveNum
	ld a, [wEnemySelectedMove]
	jr .selected
.player
	ld de, wPlayerMoveNum
	; Apply InitBattleVariables to TestBattle.
	ld a, [wStatusFlags7]
	bit BIT_TEST_BATTLE, a
	ld a, [wTestBattlePlayerSelectedMove]
	jr nz, .selected
	ld a, [wPlayerSelectedMove]
.selected
	ld [wNameListIndex], a
	dec a
	ld hl, Moves
	ld bc, MOVE_LENGTH
	call AddNTimes
	ld a, BANK(Moves)
	call FarCopyData

	ld a, BANK(MoveNames)
	ld [wPredefBank], a
	ld a, MOVE_NAME
	ld [wNameListType], a
	call GetName
	ld de, wNameBuffer
	jp CopyToStringBuffer

LoadEnemyMonData:
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jp z, LoadEnemyMonFromParty
; FINAL_AI fields an archived PLAYER team: its structs already hold the real
; stats (fusion/Bridge bonuses included), baked types and flag bits, so load it
; exactly like a link opponent. hIsInBattle first: InitWildBattle calls this
; before it zeroes wTrainerClass.
	ldh a, [hIsInBattle]
	cp 2
	jr nz, .notFinalAI
	ld a, [wTrainerClass]
	cp FINAL_AI
	jp z, LoadEnemyMonFromParty
.notFinalAI
	ld a, [wEnemyMonSpecies2]
	ld [wEnemyMonSpecies], a
	ld [wCurSpecies], a
; Phase 2R, TOUCH 1 of 2 (see SPECIES_GROUPS_PLAN.md 2R.8c). The form has to be
; known HERE, because this header load decides the enemy's stats, types and
; sprite, and .copyTypes below copies wMonHBaseStats straight into
; wEnemyMonBaseStats. Publishing at the tail of this routine - the seam the
; cemetery ghost boss uses - would be far too late for all three.
; Increment 8c: a trainer mon's form comes from its OWN party struct, not the
; global - see GetEnemySpawnForm above. Wild mons are unaffected.
	; Publish the form and arm any special-form or stolen-gift stat modifiers
	; for .calcEnemyStats.
	farcall StageEventPublishEnemyStatContext
	call GetMonHeader
	ld a, [wEnemyBattleStatus3]
	bit TRANSFORMED, a ; is enemy mon transformed?
	ld hl, wTransformedEnemyMonOriginalDVs ; original DVs before transforming
	ld a, [hli]
	ld b, [hl]
	jr nz, .storeDVs
	ldh a, [hIsInBattle]
	cp $2 ; is it a trainer battle?
	jr nz, .wildDVs
; AI Overhaul Phase 6: a trainer mon's DVs are no longer forced to the fixed
; ATKDEFDV_TRAINER/SPDSPCDV_TRAINER pair here. _AddPartyMon owns them now (it
; rolls them once at roster-build time), so this reads back what it stored.
; Index by hWhichPokemon, NOT wEnemyMonPartyPos: the latter is not written
; until .copyHPAndStatusFromPartyData, further down this same routine.
	ld hl, wEnemyMon1DVs
	ldh a, [hWhichPokemon]
	ld bc, wEnemyMon2 - wEnemyMon1
	call AddNTimes
	ld a, [hli]
	ld b, [hl]
	jr .storeDVs
.wildDVs
; Reward offer sent to the box (party full): use the slot's stored DVs, with
; the DV Booster floor applied here because this path never had one, so the box
; mon matches its INFO screen. de/hl are reloaded at .storeDVs.
	ld a, [wSpawnDVSlot]
	and a
	jr z, .randomWildDVs
	ld e, a
	farcall GetRogueOfferDVsFloored ; h = Spd/Spc, l = Atk/Def
	ld b, h
	ld a, l
	jr .storeDVs
.randomWildDVs
; random DVs for wild mon
	call BattleRandom
	ld b, a
	call BattleRandom
.storeDVs
	ld hl, wEnemyMonDVs
	ld [hli], a
	ld [hl], b
	ld de, wEnemyMonLevel
	ld a, [wCurEnemyLevel]
	ld [de], a
	inc de
	ld b, $0
	ld hl, wEnemyMonHP
	ldh a, [hIsInBattle]
	cp $2 ; is it a trainer battle?
	jr nz, .calcEnemyStats
; AI Overhaul Phase 6: a trainer mon carries stat exp from its roster entry, so
; point CalcStats at that mon's stat-exp block instead of at wEnemyMonHP.
; hl must land on wEnemyMon<x>HPExp - 1: CalcStat reads stat c from
; [hl + 2*c - 1] and [hl + 2*c], so the block is addressed one byte early
; (contract documented at home/move_mon.asm CalcStat). b = 1 opts in.
;
; This edit is deliberately TIER-NEUTRAL on its own: _AddPartyMon's .writeEVsLoop
; zeroes every stat-exp field, so until the roster roll writes nonzero values
; this computes byte-identical stats to the b = 0 path it replaces.
;
; de (CalcStats' write destination) survives AddNTimes, and _CalcStats sets its
; own c, so clobbering c here is harmless.
	ld hl, wEnemyMon1HPExp - 1
	ldh a, [hWhichPokemon]
	ld bc, wEnemyMon2 - wEnemyMon1
	call AddNTimes
	ld b, $1
.calcEnemyStats
	push hl
	call CalcStats
	pop hl
	ldh a, [hIsInBattle]
	cp $2 ; is it a trainer battle?
	jr z, .copyHPAndStatusFromPartyData
	ld a, [wEnemyBattleStatus3]
	bit TRANSFORMED, a ; is enemy mon transformed?
	jr nz, .copyTypes ; if transformed, jump
; if it's a wild mon and not transformed, init the current HP to max HP and the status to 0
	ld a, [wEnemyMonMaxHP]
	ld [hli], a
	ld a, [wEnemyMonMaxHP+1]
	ld [hli], a
	xor a
	inc hl
	ld [hl], a ; init status to 0
	jr .copyTypes
; if it's a trainer mon, copy the HP and status from the enemy party data
.copyHPAndStatusFromPartyData
	ld hl, wEnemyMon1HP
	ldh a, [hWhichPokemon]
	ld bc, wEnemyMon2 - wEnemyMon1
	call AddNTimes
	ld a, [hli]
	ld [wEnemyMonHP], a
	ld a, [hli]
	ld [wEnemyMonHP + 1], a
	ldh a, [hWhichPokemon]
	ld [wEnemyMonPartyPos], a
	inc hl
	ld a, [hl]
	ld [wEnemyMonStatus], a
	jr .copyTypes
.copyTypes
	ld hl, wMonHTypes
	ld de, wEnemyMonType
	ld a, [hli]            ; copy type 1
	ld [de], a
	inc de
	ld a, [hli]            ; copy type 2
	ld [de], a
	inc de
	ld a, [hli]            ; copy catch rate
	; This is wEnemyMonCatchRate, the actual struct field that SendNewMonToBox
	; copies verbatim into a boxed mon (give_pokemon.asm, party-full gift path).
	; Bits 0-3 are flags (ghost/fusion/type-variant/special-form - see
	; func_ghost_variant.asm / func_fusion.asm / func_special_form.asm). Without
	; clearing them here, any species whose catch rate has those bits set (e.g.
	; Paras = 190 = %10111110, bit 1) gets boxed pre-flagged as a fusion -> bogus
	; stats + a crash loading the fusion sprite on the summary screen. Zero the
	; WHOLE byte, not just bits 0-3: catch rates occupy both nibbles, so a
	; partial clear only protects the bits currently in use and silently breaks
	; the next flag added to bits 4-7 (see MON_CATCH_RATE_BITFIELD_PC.md). The
	; AddPartyMon path already clears these (add_mon.asm); the existing clear
	; further below writes the base-stats scratch copy, NOT this struct field,
	; so it does not cover the box path.
	; GetEnemyCatchRateByte's store just below is that whole-byte write. It reads the
	; old byte first: a captured wild mon is rebuilt here and keeps its shiny flag
	; (WildMonAddShiny).
; Phase 2R, TOUCH 2 of 2. That store is load-bearing and must stay unconditional
; (MON_CATCH_RATE_BITFIELD_PC.md explains why), so the form is part of it.
;
; This has to happen BEFORE the species name is baked into wEnemyMonNick at the
; tail of this routine, or a formed wild mon announces itself by its base
; species' name. de still points at wEnemyMonCatchRate here, so the write is a
; single store and every other bit stays cleared exactly as intended.
; Increment 8c: same source as TOUCH 1. For a trainer mon this reads the stored
; bits and writes them straight back, which is what makes the form SURVIVE the
; unconditional clear above rather than being wiped to the base species.
; Enemy catch-rate flags: a trainer mon now keeps its party struct's whole flag
; byte (special form, variants, shiny, fusion), not just the form. GetEnemyCatchRateByte
; returns the byte to store and fixes up wEnemyMonType2 for a variant.
	push de                ; de is on wEnemyMonCatchRate and e is the return slot
	farcall GetEnemyCatchRateByte
	ld a, e
	pop de
	ld [de], a
	inc de
	ldh a, [hIsInBattle]
	cp $2 ; is it a trainer battle?
	jr nz, .copyStandardMoves
; if it's a trainer battle, copy moves from enemy party data
	ld hl, wEnemyMon1Moves
	ldh a, [hWhichPokemon]
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld bc, NUM_MOVES
	call CopyData
	jr .loadMovePPs
.copyStandardMoves
; for a wild mon, first copy default moves from the mon header
	ld hl, wMonHMoves
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
	dec de
	dec de
	dec de
	xor a
	ld [wLearningMovesFromDayCare], a
	predef WriteMonMoves ; get moves based on current level
.loadMovePPs
	farcall LoadEnemyMonPP ; a trainer's mon keeps its party PP; enemy_move_pp.asm
	ld hl, wMonHBaseStats
	ld de, wEnemyMonBaseStats
	ld b, NUM_STATS
.copyBaseStatsLoop
	ld a, [hli]
	ld [de], a
	inc de
	dec b
	jr nz, .copyBaseStatsLoop
	ld hl, wMonHCatchRate
	ld a, [hli]
; NOTE: de does NOT point at the wEnemyMon struct here - it has walked past
; wEnemyMonBaseStats + NUM_STATS, so this writes wEnemyMonActualCatchRate
; (ram/wram.asm), the live gameplay catch rate read by ItemUseBall
; (engine/items/item_effects.asm). This is NOT the flag clear; that is the
; separate write to wEnemyMonCatchRate further above in .copyTypes.
; Zeroing it means every non-Master ball fails outside the Safari Zone
; (engine/battle/safari_zone.asm re-populates the value for Safari use).
; That is intentional: catching is not a Red Rogue mechanic - see the
; writeup in custom_functions/func_ghost_variant.asm.
	xor a
	ld [de], a
	inc de
	ld a, [hl]     ; base exp
	ld [de], a
	ld a, [wEnemyMonSpecies2]
	ld [wNamedObjectIndex], a
; Phase 2R: this is bake site #2 from 2R.2 - the ONE place every enemy mon's
; name is written, wild and trainer alike. Publish so a formed enemy is
; announced as "A-DUGTRIO" rather than "DUGTRIO"; the stored nick is what every
; battle message reads from afterwards.
;
; Increment 8c, TOUCH 3: same source as the other two. Reading wSpawnForm here
; was the reason a forced Alolan Grimer rendered the ALOLAN SPRITE but announced
; itself as plain "GRIMER" - the header load had already been fixed to read the
; stored bits while this one still read a global that _AddPartyMon had zeroed at
; roster-build time. Three sites, one source; miss one and the mon is half a form.
;
; de and hl are both reloaded immediately below, so nothing needs saving here.
	farcall PublishEnemyFormContext
	call GetMonName
	ld hl, wNameBuffer
	ld de, wEnemyMonNick
	ld bc, NAME_LENGTH
	call CopyData
	farcall DexRegisterEnemySeen ; mark this mon's exact identity seen (dex_forms.asm)
	ld hl, wEnemyMonLevel
	ld de, wEnemyMonUnmodifiedLevel
	ld bc, 1 + NUM_STATS * 2
	call CopyData
	ld a, $7 ; default stat mod
	ld b, NUM_STAT_MODS ; number of stat mods
	ld hl, wEnemyMonStatMods
.statModLoop
	ld [hli], a
	dec b
	jr nz, .statModLoop
	; Scripted special packages: preserve the cemetery hook first, then finish
	; the optional encounter's package after ordinary moves and PP are loaded.
	farcall OptionalEncounterAfterEnemyLoad ; includes original cemetery hook first
	ret

; calls BattleTransition to show the battle transition animation and initializes some battle variables
DoBattleTransitionAndInitBattleVariables:
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jr nz, .next
; link battle
	xor a
	ld [wMenuJoypadPollCount], a
	callfar DisplayLinkBattleVersusTextBox
	ld a, $1
	ldh [hUpdateSpritesEnabled], a
	call ClearScreen
.next
	call DelayFrame
	predef BattleTransition
	callfar LoadHudAndHpBarAndStatusTilePatterns
	ld a, $1
	ldh [hAutoBGTransferEnabled], a
	ld a, $ff
	ldh [hUpdateSpritesEnabled], a
	call ClearSprites
	call ClearScreen
	xor a
	ldh [hAutoBGTransferEnabled], a
	ldh [hWY], a
	ldh [rWY], a
	ldh [hTileAnimations], a
	ld hl, wPlayerStatsToDouble
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], a
	ld [wPlayerDisabledMove], a
	ret

; swaps the level values of the BattleMon and EnemyMon structs
SwapPlayerAndEnemyLevels:
	push bc
	ld a, [wBattleMonLevel]
	ld b, a
	ld a, [wEnemyMonLevel]
	ld [wBattleMonLevel], a
	ld a, b
	ld [wEnemyMonLevel], a
	pop bc
	ret

; loads either red back pic or old man back pic
; also writes OAM data and loads tile patterns for the Red or Old Man back sprite's head
; (for use when scrolling the player sprite and enemy's silhouettes on screen)
LoadPlayerBackPic:
	ld a, [wBattleType]
	dec a ; is it the old man tutorial?
	jr nz, .playerBackPic
	ld de, OldManPicBack
	jr .next
.playerBackPic
; Which back pic the player has is part of their appearance. Most classes fall
; back to Red's or Green's; classes with a dedicated back use their table entry.
; farcall clobbers a and bc — a is reloaded immediately below, bc is not live.
	farcall GetPlayerBackPic ; -> de
.next
	ld a, BANK(RedPicBack)
	ASSERT BANK(RedPicBack) == BANK(OldManPicBack)
	ASSERT BANK(RedPicBack) == BANK(GreenPicBack)
	call UncompressSpriteFromDE
	predef ScaleSpriteByTwo
	ld hl, wShadowOAM
	xor a
	ldh [hOAMTile], a ; initial tile number
	ld b, $7 ; 7 columns
	ld e, $a0 ; X for the left-most column
.loop ; each loop iteration writes 3 OAM entries in a vertical column
	ld c, $3 ; 3 tiles per column
	ld d, $38 ; Y for the top of each column
.innerLoop ; each loop iteration writes 1 OAM entry in the column
	ld [hl], d ; OAM Y
	inc hl
	ld [hl], e ; OAM X
	ld a, TILE_HEIGHT
	add d ; increase Y by height of tile
	ld d, a
	inc hl
	ldh a, [hOAMTile]
	ld [hli], a ; OAM tile number
	inc a ; increment tile number
	ldh [hOAMTile], a
    ;gbcnote - load correct palette for hat object
	ld [hl], $2
	inc hl
	dec c
	jr nz, .innerLoop
	ldh a, [hOAMTile]
	add $4 ; increase tile number by 4
	ldh [hOAMTile], a
	ld a, TILE_WIDTH
	add e ; increase X by width of tile
	ld e, a
	dec b
	jr nz, .loop
	ld de, vBackPic
	call InterlaceMergeSpriteBuffers
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	xor a
	ld [rRAMB], a
	ld hl, vSprites
	ld de, sSpriteBuffer1
	ldh a, [hLoadedROMBank]
	ld b, a
	ld c, PIC_SIZE
	call CopyVideoData
	xor a
	ld [rRAMG], a
	ld a, $31
	ldh [hStartTileID], a
	hlcoord 1, 5
	predef_jump CopyUncompressedPicToTilemap

; does nothing since no stats are ever selected (barring glitches)
DoubleOrHalveSelectedStats:
	;callfar DoubleSelectedStats
	;jpfar HalveSelectedStats

ScrollTrainerPicAfterBattle:
	jpfar _ScrollTrainerPicAfterBattle

ApplyBurnAndParalysisPenaltiesToPlayer:
	ld a, $1
	jr ApplyBurnAndParalysisPenalties

ApplyBurnAndParalysisPenaltiesToEnemy::
	xor a

ApplyBurnAndParalysisPenalties:
	ldh [hWhoseTurn], a
	call QuarterSpeedDueToParalysis
	jp HalveAttackDueToBurn

QuarterSpeedDueToParalysis:: ; exported for the Shin Red import Phase 4 (4.7) farcall in custom_functions/apply_self_stat_penalty.asm
	ldh a, [hWhoseTurn]
	and a
	jr z, .playerTurn
; enemy's turn, quarter the player's speed
	ld a, [wBattleMonStatus]
	and 1 << PAR
	ret z ; return if player not paralysed
	ld hl, wBattleMonSpeed + 1
	ld a, [hld]
	ld b, a
	ld a, [hl]
	srl a
	rr b
	srl a
	rr b
	ld [hli], a
	or b
	jr nz, .storePlayerSpeed
	ld b, 1 ; give the player a minimum of at least one speed point
.storePlayerSpeed
	ld [hl], b
	ret
.playerTurn ; quarter the enemy's speed
	ld a, [wEnemyMonStatus]
	and 1 << PAR
	ret z ; return if enemy not paralysed
	ld hl, wEnemyMonSpeed + 1
	ld a, [hld]
	ld b, a
	ld a, [hl]
	srl a
	rr b
	srl a
	rr b
	ld [hli], a
	or b
	jr nz, .storeEnemySpeed
	ld b, 1 ; give the enemy a minimum of at least one speed point
.storeEnemySpeed
	ld [hl], b
	ret

HalveAttackDueToBurn:: ; exported for the Shin Red import Phase 4 (4.7) farcall in custom_functions/apply_self_stat_penalty.asm
	ldh a, [hWhoseTurn]
	and a
	jr z, .playerTurn
; enemy's turn, halve the player's attack
	ld a, [wBattleMonStatus]
	and 1 << BRN
	ret z ; return if player not burnt
	ld hl, wBattleMonAttack + 1
	ld a, [hld]
	ld b, a
	ld a, [hl]
	srl a
	rr b
	ld [hli], a
	or b
	jr nz, .storePlayerAttack
	ld b, 1 ; give the player a minimum of at least one attack point
.storePlayerAttack
	ld [hl], b
	ret
.playerTurn ; halve the enemy's attack
	ld a, [wEnemyMonStatus]
	and 1 << BRN
	ret z ; return if enemy not burnt
	ld hl, wEnemyMonAttack + 1
	ld a, [hld]
	ld b, a
	ld a, [hl]
	srl a
	rr b
	ld [hli], a
	or b
	jr nz, .storeEnemyAttack
	ld b, 1 ; give the enemy a minimum of at least one attack point
.storeEnemyAttack
	ld [hl], b
	ret

CalculateModifiedStats:
	ld c, 0
.loop
	call CalculateModifiedStat
	inc c
	ld a, c
	cp NUM_STATS - 1
	jr nz, .loop
	ret

; calculate modified stat for stat c (0 = attack, 1 = defense, 2 = speed, 3 = special)
CalculateModifiedStat:
	push bc
	push bc
	ld a, [wCalculateWhoseStats]
	and a
	ld a, c
	ld hl, wBattleMonAttack
	ld de, wPlayerMonUnmodifiedAttack
	ld bc, wPlayerMonStatMods
	jr z, .next
	ld hl, wEnemyMonAttack
	ld de, wEnemyMonUnmodifiedAttack
	ld bc, wEnemyMonStatMods
.next
	add c
	ld c, a
	jr nc, .noCarry1
	inc b
.noCarry1
	ld a, [bc]
	pop bc
	ld b, a
	push bc
	sla c
	ld b, 0
	add hl, bc
	ld a, c
	add e
	ld e, a
	jr nc, .noCarry2
	inc d
.noCarry2
	pop bc
	push hl
	ld hl, StatModifierRatios
	dec b
	sla b
	ld c, b
	ld b, 0
	add hl, bc
	xor a
	ldh [hMultiplicand], a
	ld a, [de]
	ldh [hMultiplicand + 1], a
	inc de
	ld a, [de]
	ldh [hMultiplicand + 2], a
	ld a, [hli]
	ldh [hMultiplier], a
	call Multiply
	ld a, [hl]
	ldh [hDivisor], a
	ld b, $4
	call Divide
	pop hl
	ldh a, [hDividend + 3]
	sub LOW(MAX_STAT_VALUE)
	ldh a, [hDividend + 2]
	sbc HIGH(MAX_STAT_VALUE)
	jp c, .storeNewStatValue
; cap the stat at MAX_STAT_VALUE (999)
	ld a, HIGH(MAX_STAT_VALUE)
	ldh [hDividend + 2], a
	ld a, LOW(MAX_STAT_VALUE)
	ldh [hDividend + 3], a
.storeNewStatValue
	ldh a, [hDividend + 2]
	ld [hli], a
	ld b, a
	ldh a, [hDividend + 3]
	ld [hl], a
	or b
	jr nz, .done
	inc [hl] ; if the stat is 0, bump it up to 1
.done
	pop bc
	ret

ApplyEarnedStatBoosts:
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret z ; return if link battle
; BADGES NO LONGER GRANT THIS BOOST. The source used to be wObtainedBadges with
; the boost applied for EVEN bit positions (Boulder 0 = attack, Thunder 2 =
; defense, Soul 4 = speed, Volcano 6 = special). It is now the earned-boost
; bitfield in ROGUE_RUN_EVENTS (constants/event_constants.asm), where the four
; stats are CONTIGUOUS bits 0-3 in the order they are laid out in RAM:
;   bit 0 attack, bit 1 defense, bit 2 speed, bit 3 special
; The witch's PRIZE_SPECIAL_BOOST grants bit 3; the planned bridge work grants
; 0-2. Contiguous bits also let the loop drop its second `srl b`.
; Bits 4-7 of that byte are the permanent witch prize flags - never reached
; here, because the loop runs exactly 4 times.
	ld a, [wEarnedStatBoosts]
	ld b, a
	ld hl, wBattleMonAttack
	ld c, $4
.loop
	srl b
	call c, .applyBoostToStat
	inc hl
	inc hl
	dec c
	jr nz, .loop
	; Witch challenge 8 rides on every full stat load that reaches this point
	; (switch-in, level-up, evolution), right after the paralysis penalty.
	farjp HalvePlayerSpeedIfSluggish

; multiply stat at hl by 1.125
; cap stat at MAX_STAT_VALUE
.applyBoostToStat
	ld a, [hli]
	ld d, a
	ld e, [hl]
	srl d
	rr e
	srl d
	rr e
	srl d
	rr e
	ld a, [hl]
	add e
	ld [hld], a
	ld a, [hl]
	adc d
	ld [hli], a
	ld a, [hld]
	sub LOW(MAX_STAT_VALUE)
	ld a, [hl]
	sbc HIGH(MAX_STAT_VALUE)
	ret c
	ld a, HIGH(MAX_STAT_VALUE)
	ld [hli], a
	ld a, LOW(MAX_STAT_VALUE)
	ld [hld], a
	ret

LoadHudAndHpBarAndStatusTilePatterns:
	call LoadHpBarAndStatusTilePatterns

LoadHudTilePatterns:
	ldh a, [rLCDC]
	add a ; is LCD disabled?
	jr c, .lcdEnabled
; LCD disabled
	ld hl, BattleHudTiles1
	ld de, vChars2 tile $6d
	ld bc, BattleHudTiles1End - BattleHudTiles1
	ld a, BANK(BattleHudTiles1)
	call FarCopyDataDouble
	ld hl, BattleHudTiles2
	ld de, vChars2 tile $73
	ld bc, BattleHudTiles3End - BattleHudTiles2
	ld a, BANK(BattleHudTiles2)
	jp FarCopyDataDouble
.lcdEnabled
	ld de, BattleHudTiles1
	ld hl, vChars2 tile $6d
	lb bc, BANK(BattleHudTiles1), (BattleHudTiles1End - BattleHudTiles1) / TILE_1BPP_SIZE
	call CopyVideoDataDouble
	ld de, BattleHudTiles2
	ld hl, vChars2 tile $73
	lb bc, BANK(BattleHudTiles2), (BattleHudTiles3End - BattleHudTiles2) / TILE_1BPP_SIZE
	jp CopyVideoDataDouble

PrintEmptyString:
	ld hl, .emptyString
	jp PrintText

.emptyString
	db "@"

; Psywave for a user above PSYWAVE_BYTE_MAX_LEVEL, where level * 1.5 wraps a byte:
; at 171 the byte cap was 0 and at 172 it was 1, and the "random in [1, cap)"
; loop above never found a number, hanging the game (ENDLESS_MODE_CHECKPOINT_G.md
; B2). Shin Red's overflow-safe roll (its PsywaveDamage / PsywaveEnhanced,
; WITHOUT its best-of-several reroll): r uniform in [0, level], damage =
; max(1, r + r/2) as 16 bits, the same 0.75 x level mean the AI estimate uses.
; In: a = the user's level. Out: wDamage. Clobbers a, b, de, hl.
PsywaveLargeDamage:
	ld b, a
.roll
	call BattleRandom
	cp b
	jr z, .rolled
	jr nc, .roll
.rolled
	ld l, a
	ld h, 0
	srl a
	ld e, a
	ld d, 0
	add hl, de
	ld a, h
	or l
	jr nz, .store
	inc l
.store
	ld a, h
	ld [wDamage], a
	ld a, l
	ld [wDamage + 1], a
	ret


BattleRandom:
; Link battles use a shared PRNG.

	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	jp nz, Random

	push hl
	push bc
	ld a, [wLinkBattleRandomNumberListIndex]
	ld c, a
	ld b, 0
	ld hl, wLinkBattleRandomNumberList
	add hl, bc
	inc a
	ld [wLinkBattleRandomNumberListIndex], a
	cp SERIAL_RNS_LENGTH - 1
	ld a, [hl]
	pop bc
	pop hl
	vc_hook Unknown_BattleRandom_ret_c
	vc_patch BattleRandom_ret
IF DEF(_RED_VC) || DEF(_BLUE_VC)
	ret
ELSE
	ret c
ENDC
	vc_patch_end

; if we picked the last seed, we need to recalculate the nine seeds
	push hl
	push bc
	push af

; point to seed 0 so we pick the first number the next time
	xor a
	ld [wLinkBattleRandomNumberListIndex], a

	ld hl, wLinkBattleRandomNumberList
	ld b, SERIAL_RNS_LENGTH - 1
.loop
	ld a, [hl]
	ld c, a
; multiply by 5
	add a
	add a
	add c
; add 1
	inc a
	ld [hli], a
	dec b
	jr nz, .loop

	pop af
	pop bc
	pop hl
	ret


HandleExplodingAnimation:
	ldh a, [hWhoseTurn]
	and a
	ld hl, wEnemyMonType1
	ld de, wEnemyBattleStatus1
	ld a, [wPlayerMoveNum]
	jr z, .player
	ld hl, wBattleMonType1
	ld de, wEnemyBattleStatus1
	ld a, [wEnemyMoveNum]
.player
	cp SELFDESTRUCT
	jr z, .isExplodingMove
	cp EXPLOSION
	ret nz
.isExplodingMove
	ld a, [de]
	bit INVULNERABLE, a ; fly/dig
	ret nz
	ld a, [hli]
	cp GHOST
	ret z
	ld a, [hl]
	cp GHOST
	ret z
	ld a, [wMoveMissed]
	and a
	ret nz
	ld a, ANIMATIONTYPE_SHAKE_SCREEN_HORIZONTALLY_LIGHT
	ld [wAnimationType], a
	ASSERT ANIMATIONTYPE_SHAKE_SCREEN_HORIZONTALLY_LIGHT == MEGA_PUNCH
	; ld a, MEGA_PUNCH
; fallthrough
PlayMoveAnimation:
	ld [wAnimationID], a
	vc_hook_red Reduce_move_anim_flashing_Confusion
	call Delay3
	vc_hook_red Reduce_move_anim_flashing_Psychic
	predef_jump MoveAnimation

; PlaySelectedAnimation (Shin Red import Phase 9.2 prerequisite)
; Ported from shinpokered's core.asm - this fork had PlayMoveAnimation (above)
; but not the small wrapper shinpokered's shiny animation calls to play an
; animation on an arbitrary side without disturbing whichever side's turn is
; really in progress. Needed by custom_functions/func_shiny.asm's
; PlayVariantEntranceAnim (called with farcall, hence the "::").
; INPUT: d = side to animate (0 = player, 1 = enemy), e = animation ID
; CLOBBERS: af (uses the same registers PlayMoveAnimation does)
PlaySelectedAnimation::
	ldh a, [hWhoseTurn]
	push af
	ld a, d
	ldh [hWhoseTurn], a
	xor a
	ld [wAnimationType], a
	ld a, e
	call PlayMoveAnimation
	pop af
	ldh [hWhoseTurn], a
	ret

InitBattle::
	ld a, [wCurOpponent]
	and a
	jr z, DetermineWildOpponent

InitOpponent:
	ld a, [wCurOpponent]
	ld [wCurPartySpecies], a
	ld [wEnemyMonSpecies2], a
	jr InitBattleCommon

DetermineWildOpponent:
	ld a, [wStatusFlags6]
	bit BIT_DEBUG_MODE, a
	jr z, .notDebugMode
	ldh a, [hJoyHeld]
	bit B_PAD_B, a ; disable wild encounters
	ret nz
.notDebugMode
	ld a, [wNumberOfNoRandomBattleStepsLeft]
	and a
	ret nz
	callfar TryDoWildEncounter
	ret nz
InitBattleCommon:
	ld a, [wMapPalOffset]
	push af
	ld hl, wLetterPrintingDelayFlags
	ld a, [hl]
	push af
	res BIT_TEXT_DELAY, [hl] ; no delay
	callfar InitBattleVariables
    ld a, [wIsTrainerBattle]
	and a
	jp z, InitWildBattle
	ld a, [wEnemyMonSpecies2]
	sub OPP_ID_OFFSET
	ld [wTrainerClass], a
	call GetTrainerInformation
	IF DEF(_DEBUG)
	ld a, [wStatusFlags7]
	bit BIT_TEST_BATTLE, a
	jr nz, .trainerPartyReady
	ENDC
	callfar ReadTrainerFast ; ReadTrainer, run at the player's CGB speed setting
.trainerPartyReady
	call DoBattleTransitionAndInitBattleVariables
	call _LoadTrainerPic
	xor a
	ld [wEnemyMonSpecies2], a
	ldh [hStartTileID], a
	dec a
	ld [wAICount], a
	hlcoord 12, 0
	predef CopyUncompressedPicToTilemap
	ld a, $ff
	ld [wEnemyMonPartyPos], a
	ld a, $2
	ldh [hIsInBattle], a
	jp _InitBattleCommon

InitWildBattle:
	ld a, $1
	ldh [hIsInBattle], a
	call LoadEnemyMonData
	call DoBattleTransitionAndInitBattleVariables
	; The vanilla unidentified-ghost rendering was removed 2026-09-03 - it is of
	; no use to Red Rogue, and its MON_GHOST pseudo-species was reclaimed as a
	; real species index. Tower encounters now show the actual mon.
	ld de, vFrontPic
	call LoadMonFrontSprite ; load mon sprite
.spriteLoaded
	xor a
	ld [wTrainerClass], a
	ldh [hStartTileID], a
	; the pic at (12,0), or nothing yet for a ghost variant, which fades in once
	; the slide is over (custom_functions/battle_menu_extras.asm)
	farcall RogueDrawWildEnemyPic

; common code that executes after init battle code specific to trainer or wild battles
_InitBattleCommon:
	ld b, SET_PAL_BATTLE_BLACK
	call RunPaletteCommand
	call SlidePlayerAndEnemySilhouettesOnScreen
	xor a
	ldh [hAutoBGTransferEnabled], a
	ld hl, .emptyString
	call PrintText
	call SaveScreenTilesToBuffer1
	call ClearScreen
	ld a, HIGH(vBGMap0)
	ldh [hAutoBGTransferDest + 1], a
	ld a, $1
	ldh [hAutoBGTransferEnabled], a
	call Delay3
	ld a, HIGH(vBGMap1)
	ldh [hAutoBGTransferDest + 1], a
	call LoadScreenTilesFromBuffer1
	hlcoord 9, 7
	lb bc, 5, 10
	call ClearScreenArea
	hlcoord 1, 0
	lb bc, 4, 10
	call ClearScreenArea
	call ClearSprites
	ldh a, [hIsInBattle]
	dec a ; is it a wild battle?
	call z, DrawEnemyHUDAndHPBar ; draw enemy HUD and HP bar if it's a wild battle
	call StartBattle
	callfar EndOfBattle
	pop af
	ld [wLetterPrintingDelayFlags], a
	pop af
	ld [wMapPalOffset], a
	ld a, [wSavedTileAnimations]
	ldh [hTileAnimations], a
	scf
	ret
.emptyString
	db "@"

_LoadTrainerPic:
	ld a, [wTrainerPicPointer]
	ld e, a
	ld a, [wTrainerPicPointer + 1]
	ld d, a ; de contains pointer to trainer pic
; The bank now comes from the pic table via wTrainerPicBank (set by
; GetTrainerInformation), replacing a `cp JESSIE_JAMES` that hardcoded the only
; two banks a trainer pic could live in. Any pic may now live in any bank, which
; is what the gym-leader expansion needs: "Trainer Pics" has 85 bytes free and
; cannot fit another 56x56 pic.
;
; The link path is still special-cased, because GetTrainerInformation's
; .linkBattle branch sets only the pointer and never the bank.
	ld a, [wLinkState]
	and a
	ld a, BANK(RedPicFront)
	jr nz, .loadSprite
	ld a, [wTrainerPicBank]
.loadSprite
	call UncompressSpriteFromDE
	ld de, vFrontPic
	ld a, $77
	ld c, a
	jp LoadUncompressedSpriteData
