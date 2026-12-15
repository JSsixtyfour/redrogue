; stores hl in [wTrainerHeaderPtr]
StoreTrainerHeaderPointer::
	ld a, h
	ld [wTrainerHeaderPtr], a
	ld a, l
	ld [wTrainerHeaderPtr+1], a
	ret

; executes the current map script from the function pointer array provided in de.
; a: map script index to execute (unless overridden by [wStatusFlags7] BIT_USE_CUR_MAP_SCRIPT)
; hl: trainer header pointer
ExecuteCurMapScriptInTable::
	push af
	push de
	call StoreTrainerHeaderPointer
	pop hl
	pop af
	push hl
	ld hl, wStatusFlags7
	bit BIT_USE_CUR_MAP_SCRIPT, [hl]
	res BIT_USE_CUR_MAP_SCRIPT, [hl]
	jr z, .useProvidedIndex ; test if map script index was overridden manually
	ld a, [wCurMapScript]
.useProvidedIndex
	pop hl
	ld [wCurMapScript], a
	call CallFunctionInTable
	ld a, [wCurMapScript]
	ret

LoadGymLeaderAndCityName::
	push de
	ld de, wGymCityName
	ld bc, GYM_CITY_LENGTH
	call CopyData ; load city name
	pop hl
	ld de, wGymLeaderName
	ld bc, NAME_LENGTH
	jp CopyData   ; load gym leader name

; reads specific information from trainer header (pointed to at wTrainerHeaderPtr)
; a: offset in header data
;    0 -> flag's bit (into wTrainerHeaderFlagBit)
;    2 -> flag's byte ptr (into hl)
;    4 -> before battle text (into hl)
;    6 -> after battle text (into hl)
;    8 -> end battle text (into hl)
ReadTrainerHeaderInfo::
	push de
	push af
	ld d, $0
	ld e, a
	ld hl, wTrainerHeaderPtr
	ld a, [hli]
	ld l, [hl]
	ld h, a
	add hl, de
	pop af
	and a
	jr nz, .nonZeroOffset
	ld a, [hl]
	ld [wTrainerHeaderFlagBit], a  ; store flag's bit
	jr .done
.nonZeroOffset
	cp $2
	jr z, .readPointer ; read flag's byte ptr
	cp $4
	jr z, .readPointer ; read before battle text
	cp $6
	jr z, .readPointer ; read after battle text
	cp $8
	jr z, .readPointer ; read end battle text
	cp $a
	jr nz, .done
.readPointer
	ld a, [hli]
	ld h, [hl]
	ld l, a
.done
	pop de
	ret

TrainerFlagAction::
	predef_jump FlagActionPredef

TalkToTrainer::
	call StoreTrainerHeaderPointer
	xor a
	call ReadTrainerHeaderInfo     ; read flag's bit
	ld a, $2
	call ReadTrainerHeaderInfo     ; read flag's byte ptr
	ld a, [wTrainerHeaderFlagBit]
	ld c, a
	ld b, FLAG_TEST
	call TrainerFlagAction      ; read trainer's flag
	ld a, c
	and a
	jr z, .trainerNotYetFought     ; test trainer's flag
	ld a, $6
	call ReadTrainerHeaderInfo     ; print after battle text
	jp PrintText
.trainerNotYetFought
	ld a, $4
	call ReadTrainerHeaderInfo     ; print before battle text
	call PrintText
	ld a, $a
	call ReadTrainerHeaderInfo     ; read end battle text (2)
	push hl
	ld a, $8
	call ReadTrainerHeaderInfo     ; read end battle text
	pop de
	call SaveEndBattleTextPointers
	ld hl, wStatusFlags7
	set BIT_USE_CUR_MAP_SCRIPT, [hl] ; activate map script index override (index is set below)
	ld hl, wMiscFlags
	bit BIT_SEEN_BY_TRAINER, [hl]  ; test if player is already engaging the trainer (because the trainer saw the player)
	ret nz
; if the player talked to the trainer of his own volition
	call EngageMapTrainer
	ld hl, wCurMapScript
	inc [hl]      ; increment map script index before StartTrainerBattle increments it again (next script function is usually EndTrainerBattle)
	jp StartTrainerBattle

; checks if any trainers are seeing the player and wanting to fight
CheckFightingMapTrainers::
IF DEF(_DEBUG)
	call DebugPressedOrHeldB
	jr nz, .trainerNotEngaging
ENDC
	call CheckForEngagingTrainers
	ldh a, [hActiveSpriteIndex]
	cp $ff
	jr nz, .trainerEngaging
IF DEF(_DEBUG)
.trainerNotEngaging
ENDC
	xor a
	ldh [hActiveSpriteIndex], a
	ld [wTrainerHeaderFlagBit], a
	ret
.trainerEngaging
	ld hl, wStatusFlags7
	set BIT_TRAINER_BATTLE, [hl]
	; Face the player toward the trainer who spotted them. The four facing
	; constants are arranged in opposite pairs that differ by bit 2.
	ld a, [wTrainerFacingDirection]
	xor SPRITE_FACING_UP
	ld [wSpritePlayerStateData1FacingDirection], a
	rrca
	rrca
	ld e, a
	ld d, 0
	ld hl, .playerMovingDirections
	add hl, de
	ld a, [hl]
	ld [wPlayerMovingDirection], a
	ldh a, [hActiveSpriteIndex]
	ld [wEmotionBubbleSpriteIndex], a
	xor a ; EXCLAMATION_BUBBLE
	ld [wWhichEmotionBubble], a
	predef EmotionBubble
	ld a, PAD_CTRL_PAD
	ldh [hJoyIgnore], a
	xor a
	ldh [hJoyHeld], a
	call TrainerWalkUpToPlayer_Bank0
	ld hl, wCurMapScript
	inc [hl] ; increment map script index (next script function is usually DisplayEnemyTrainerTextAndStartBattle)
	ret

.playerMovingDirections
	db PLAYER_DIR_DOWN, PLAYER_DIR_UP, PLAYER_DIR_LEFT, PLAYER_DIR_RIGHT

; display the before battle text after the enemy trainer has walked up to the player's sprite
DisplayEnemyTrainerTextAndStartBattle::
	ld a, [wStatusFlags5]
	and 1 << BIT_SCRIPTED_NPC_MOVEMENT
	ret nz ; return if the enemy trainer hasn't finished walking to the player's sprite
	ldh [hJoyIgnore], a
	ldh a, [hActiveSpriteIndex]
	ldh [hSpriteIndex], a
	call DisplayTextID
	; fall through

StartTrainerBattle::
	xor a
	ldh [hJoyIgnore], a
	call InitBattleEnemyParameters
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, wCurMapScript
	inc [hl] ; increment map script index (next script function is usually EndTrainerBattle)
	ret

; Script state 2 for PROCEDURAL_CAVE_1 boss. Sets wWasTrainerBattle=1 so
; EndTrainerBattle skips HideObject - PCBossOffer controls boss visibility
; after the player yes/no's the join offer. Must be bank 0 (CallFunctionInTable
; uses jp hl with no bank switch).
;PCEndBossNoHide::
;	ld a, 1
;	ld [wWasTrainerBattle], a
;	jp EndTrainerBattle

EndTrainerBattle::
	ld hl, wCurrentMapScriptFlags
	set BIT_CUR_MAP_LOADED_1, [hl]
	set BIT_CUR_MAP_LOADED_2, [hl]
	ld hl, wStatusFlags3
	res BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, wMiscFlags
	res BIT_SEEN_BY_TRAINER, [hl] ; player is no longer engaged by any trainer
	ldh a, [hIsInBattle]
	cp $ff
	jr z, EndTrainerBattleWhiteout
	ld a, $2
	call ReadTrainerHeaderInfo
	ld a, [wTrainerHeaderFlagBit]
	ld c, a
	ld b, FLAG_SET
	call TrainerFlagAction   ; flag trainer as fought
	ld a, [wWasTrainerBattle]
	and a
	jr nz, .skipRemoveSprite ; test if trainer was fought (in that case skip removing the corresponding sprite)
	; Which sprites survive being beaten is a per-map, per-slot question, and
	; the answer table does not belong in HOME. It used to be an inline chain
	; of map compares here; 1C (2026-09-22) added the stage-event NPC pair to
	; the exemption - they now STAY so the player can come back for a
	; hand-over that had no room - which would have meant per-map SLOT lists
	; in the tightest bank in the ROM. The whole decision is one farcall now,
	; and this costs HOME less than the chain it replaced.
	;
	; POKEMON_TOWER_7F moved in there too: its two scripts call
	; EndTrainerBattle manually after wIsTrainerBattle has been unset.
	rfarcall StageEventKeepSpriteOnDefeat
	jr c, .skipRemoveSprite
.removeSprite
	ld hl, wToggleableObjectList
	ld de, $2
	ldh a, [hActiveSpriteIndex]
	call IsInArray ; search for sprite ID
	inc hl
	ld a, [hl]
	ld [wToggleableObjectIndex], a ; load corresponding toggleable object index and remove it
	predef HideObject
.skipRemoveSprite
    xor a
	ld [wWasTrainerBattle], a
	ld hl, wStatusFlags5
	bit BIT_UNKNOWN_5_4, [hl]
	res BIT_UNKNOWN_5_4, [hl]
	ret nz

EndTrainerBattleWhiteout::
	xor a
    ld [wIsTrainerBattle], a
	ld [wWasTrainerBattle], a
	ldh [hJoyIgnore], a
	ldh [hJoyHeld], a
	ldh [hJoyPressed], a
	ldh [hJoyReleased], a
	ld [wCurMapScript], a               ; reset battle status
	ret

; calls TrainerWalkUpToPlayer
TrainerWalkUpToPlayer_Bank0::
	rfarjp TrainerWalkUpToPlayer

; sets opponent type and mon set/lvl based on the engaging trainer data
InitBattleEnemyParameters::
	ld a, [wEngagedTrainerClass]
	ld [wCurOpponent], a
	ld [wEnemyMonOrTrainerClass], a
	ld a, [wIsTrainerBattle]
	and a
	ld a, [wEngagedTrainerSet]
	jr z, .noTrainer
	ld [wTrainerNo], a
	ret
.noTrainer
	ld [wCurEnemyLevel], a
	ret

GetSpritePosition1::
	ld hl, _GetSpritePosition1
	jr SpritePositionBankswitch

GetSpritePosition2::
	ld hl, _GetSpritePosition2
	jr SpritePositionBankswitch

SetSpritePosition1::
	ld hl, _SetSpritePosition1
	jr SpritePositionBankswitch

SetSpritePosition2::
	ld hl, _SetSpritePosition2
SpritePositionBankswitch::
	ld b, BANK("Trainer Sight")
	jp Bankswitch ; indirect jump to one of the four functions

CheckForEngagingTrainers::
	xor a
	call ReadTrainerHeaderInfo       ; read trainer flag's bit (unused)
	ld d, h                          ; store trainer header address in de
	ld e, l
.trainerLoop
	call StoreTrainerHeaderPointer   ; set trainer header pointer to current trainer
	ld a, [de]
	ldh [hActiveSpriteIndex], a             ; store trainer flag's bit
	ld [wTrainerHeaderFlagBit], a
	cp -1
	ret z
	; Pre-filter: TrainerEngage can only engage a trainer that is on screen and
	; lined up with the player (screen Y $3c or X $40), and tests exactly that
	; first. Skip the flag predef, header reads and TrainerEngage predef for the
	; rest: this loop runs every overworld pass while the player stands still, and
	; those cost ~3.3k cycles per trainer (26.9k per pass in the Facility on DMG,
	; measured 2026-12-08). The skipped path leaves nothing another routine reads.
	ASSERT LOW(wSpriteStateData1) == 0
	ASSERT SPRITESTATEDATA1_YPIXELS == SPRITESTATEDATA1_IMAGEINDEX + 2
	ASSERT SPRITESTATEDATA1_XPIXELS == SPRITESTATEDATA1_YPIXELS + 2
	swap a                           ; a = sprite index from the header
	add SPRITESTATEDATA1_IMAGEINDEX
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	ld a, [hl]
	inc a
	jr z, .continue                  ; off screen ($ff): never engages
	inc l
	inc l
	ld a, [hl]                       ; x#SPRITESTATEDATA1_YPIXELS
	cp $3c
	jr z, .linedUp
	inc l
	inc l
	ld a, [hl]                       ; x#SPRITESTATEDATA1_XPIXELS
	cp $40
	jr nz, .continue                 ; in neither the player's row nor column
.linedUp
	ld a, $2
	call ReadTrainerHeaderInfo       ; read trainer flag's byte ptr
	ld b, FLAG_TEST
	ld a, [wTrainerHeaderFlagBit]
	ld c, a
	call TrainerFlagAction           ; read trainer flag
	ld a, c
	and a ; has the trainer already been defeated?
	jr nz, .continue
	push hl
	push de
	push hl
	xor a
	call ReadTrainerHeaderInfo       ; get trainer header pointer
	inc hl
	ld a, [hl]                       ; read trainer engage distance
	pop hl
	ld [wTrainerEngageDistance], a
	ldh a, [hActiveSpriteIndex]
	swap a
	ld [wTrainerSpriteOffset], a
	predef TrainerEngage
	pop de
	pop hl
	ld a, [wTrainerSpriteOffset]
	and a
	ret nz ; break if the trainer is engaging
.continue
	ld hl, $c
	add hl, de
	ld d, h
	ld e, l
	jr .trainerLoop

; hl = text if the player wins
; de = text if the player loses
SaveEndBattleTextPointers::
	ldh a, [hLoadedROMBank]
	ld [wEndBattleTextRomBank], a
	ld a, h
	ld [wEndBattleWinTextPointer], a
	ld a, l
	ld [wEndBattleWinTextPointer + 1], a
	ld a, d
	ld [wEndBattleLoseTextPointer], a
	ld a, e
	ld [wEndBattleLoseTextPointer + 1], a
	ret

; loads data of some trainer on the current map and plays pre-battle music
; [hActiveSpriteIndex]: sprite ID of trainer who is engaged
EngageMapTrainer::
	ld hl, wMapSpriteExtraData
	ld d, $0
	ldh a, [hActiveSpriteIndex]
	dec a
	add a
	ld e, a
	add hl, de     ; seek to engaged trainer data
	ld a, [hli]    ; load trainer class
	ld [wEngagedTrainerClass], a
	ld a, [hl]     ; load trainer mon set
	bit 7, a
	jr nz, .pokemon
	ld [wEngagedTrainerSet], a
	ld a, 1
	ld [wIsTrainerBattle], a
	jp PlayTrainerMusic
.pokemon
	and $7F
	ld [wEngagedTrainerSet], a
	xor a
	ld [wIsTrainerBattle], a
; Phase 2R increment 8f: republish the staged boss's form. 17 bytes of HOME.
	farcall OptionalEncounterEngage
	jp c, PlayTrainerMusic
;
; The procedural boss is rolled at PRELOAD and not built until the player walks
; into its sprite, so wSpawnForm has long since been overwritten by whatever wild
; encounters happened in between. This is the one moment that knows a specific
; overworld mon is engaging, so it is where the form has to be restored from the
; byte that travels with wRoguePokemon1.
;
; Guarded on the species so an ordinary scripted overworld mon - Mewtwo in
; Cerulean Cave, say - cannot pick up a stale boss form, and set to 0 when it
; does not match so it cannot inherit the last wild encounter's form either.
;
; `ld a, 0` not `xor a`: the flags from `cp [hl]` have to survive to the jr.
; hl is free here - the caller is done with it and PlayTrainerMusic reloads it.
	ld a, [wEngagedTrainerClass]
	ld hl, wRoguePokemon1
	cp [hl]
	ld a, 0
	jr nz, .noBossForm
	; The staged boss: bit 7 of its level byte is the OW_POKEMON flag, so above
	; 127 (Endless) the masked level is wrong; put the real one back.
	push bc
	farcall PCBossEngageLevel
	pop bc
	ld a, [wRoguePokemonForm1]
.noBossForm
	ld [wSpawnForm], a
	jp PlayTrainerMusic

PrintEndBattleText::
	push hl
	ld hl, wStatusFlags3
	bit BIT_PRINT_END_BATTLE_TEXT, [hl]
	res BIT_PRINT_END_BATTLE_TEXT, [hl]
	pop hl
	ret z
	ldh a, [hLoadedROMBank]
	push af
	ld a, [wEndBattleTextRomBank]
	ldh [hLoadedROMBank], a
	ld [rROMB], a
	push hl
	rfarcall SaveTrainerName
	ld hl, TrainerEndBattleText
	call PrintText
	pop hl
	pop af
	ldh [hLoadedROMBank], a
	ld [rROMB], a
	rfarcall SetEnemyTrainerToStayAndFaceAnyDirection
	jp WaitForSoundToFinish

GetSavedEndBattleTextPointer::
	ld a, [wBattleResult]
	and a
	jr nz, .lostBattle
; won battle
	ld a, [wEndBattleWinTextPointer]
	ld h, a
	ld a, [wEndBattleWinTextPointer + 1]
	ld l, a
	ret
.lostBattle
	ld a, [wEndBattleLoseTextPointer]
	ld h, a
	ld a, [wEndBattleLoseTextPointer + 1]
	ld l, a
	ret

TrainerEndBattleText::
	text_far _TrainerNameText
	text_asm
	call GetSavedEndBattleTextPointer
	call TextCommandProcessor
	jp TextScriptEnd

; only engage with the trainer if the player is not already
; engaged with another trainer
; XXX unused?
; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;CheckIfAlreadyEngaged::
;	ld a, [wMiscFlags]
;	bit BIT_SEEN_BY_TRAINER, a
;	ret nz
;	call EngageMapTrainer
;	xor a
;	ret

PlayTrainerMusic::
	ld a, [wEngagedTrainerClass]
	cp OPP_RIVAL1
	ret z
	cp OPP_RIVAL2
	ret z
	cp OPP_RIVAL3
	ret z
	ld a, [wGymLeaderNo]
	and a
	ret nz
	xor a
	ld [wMusicFade], a
	ld a, SFX_STOP_ALL_MUSIC
	call PlaySound
	ld a, [wEngagedTrainerClass]
    cp OPP_RIVAL_MINIBOSS
	jr z, .miniBossRival ; the mini-boss rival has no overworld script to play its
	                     ; entry music (unlike RIVAL1/2/3, which are always
	                     ; scripted encounters - see Route22.asm), so play it
	                     ; here on engage instead, through PlayMusic like every
	                     ; other trainer theme.
	cp OPP_RED_MINIBOSS
	jr z, .miniBossRival ; Red and Green share his
	cp OPP_GREEN_MINIBOSS
	jr z, .miniBossRival
	cp OPP_JESSIE_JAMES
	jr z, .jessieJames   ; own theme; the Wild Area ambush plays it too
	cp OPP_ROCKET
	jr z, .rocket        ; Johto mode: Crystal's Rocket encounter theme
	ld b, a
	ld hl, EvilTrainerList
.evilTrainerListLoop
	ld a, [hli]
	cp $ff
	jr z, .noEvilTrainer
	cp b
	jr nz, .evilTrainerListLoop
	ld a, MUSIC_MEET_EVIL_TRAINER
	jr .PlaySound
.noEvilTrainer
	ld hl, FemaleTrainerList
.femaleTrainerListLoop
	ld a, [hli]
	cp $ff
	jr z, .maleTrainer
	cp b
	jr nz, .femaleTrainerListLoop
	ld a, MUSIC_MEET_FEMALE_TRAINER
	jr .PlaySound
.maleTrainer
	ld a, MUSIC_MEET_MALE_TRAINER
.PlaySound
	jp PlayMusic
.jessieJames
	ld a, MUSIC_MEET_JESSIE_JAMES
	jr .PlaySound
.rocket
; A Rocket grunt spotting you plays Crystal's Rocket encounter theme in Johto
; mode, as his battle plays Crystal's Rocket battle theme (play_battle_music.asm);
; otherwise the evil-trainer theme, as before. Giovanni's classes stay evil-trainer.
	CheckEvent EVENT_JOHTO_ACTIVATED
	ld a, MUSIC_LOOK_ROCKET
	jr nz, .PlaySound
	ld a, MUSIC_MEET_EVIL_TRAINER
	jr .PlaySound
.miniBossRival
	ld a, MUSIC_MEET_RIVAL
	jr .PlaySound

INCLUDE "data/trainers/encounter_types.asm"
