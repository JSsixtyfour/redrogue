DEF DIGLETTS_CAVE_ALL_TRAINERS_MASK EQU (1 << (EVENT_BEAT_DIGLETTS_CAVE_TRAINER_0 % 8)) \
	| (1 << (EVENT_BEAT_DIGLETTS_CAVE_TRAINER_1 % 8)) \
	| (1 << (EVENT_BEAT_DIGLETTS_CAVE_TRAINER_2 % 8)) \
	| (1 << (EVENT_BEAT_DIGLETTS_CAVE_TRAINER_3 % 8))

DiglettsCave_Script:

    CheckEvent EVENT_ENTER_ROOM
    jr nz, .normal

    SetEvent EVENT_ENTER_ROOM
    ld hl, wRogueFlagsBitfield
    set 0, [hl]                 ; gym is next after this route

    ResetEvent EVENT_GOT_ROGUE_POKEMON
    ResetEvent EVENT_ROGUE_POKEMON_OFFERED

    farcall rogue_pokemon_randomized_batch
    farcall Random_Item_Selection
    farcall RogueRefresh

    ; Mini-boss framework (see MINIBOSS_FRAMEWORK.md): if this stage was chosen
    ; as the mini-boss door's stage, swap its boss trainer (slot from
    ; MiniBossStageSlots) in place to the rolled boss + team. No-op otherwise.
    farcall MiniBossApplyStageTrainer

    .normal
    CheckEvent EVENT_ROGUE_POKEMON_OFFERED
    jr nz, .afterRewardCheck
    ld a, [wStatusFlags3]
    bit BIT_PRINT_END_BATTLE_TEXT, a
    jr nz, .afterRewardCheck
    ld a, [wEventFlags + (EVENT_BEAT_DIGLETTS_CAVE_TRAINER_0 / 8)]
    and DIGLETTS_CAVE_ALL_TRAINERS_MASK
    cp DIGLETTS_CAVE_ALL_TRAINERS_MASK
    jr nz, .afterRewardCheck
    SetEvent EVENT_ROGUE_POKEMON_OFFERED
    call Delay3
    ld a, TEXT_DIGLETTSCAVE_REWARD_VENDOR_1
    ldh [hTextID], a
    call DisplayTextID
    call DisableWaitingAfterTextDisplay
    .afterRewardCheck
	call EnableAutoTextBoxDrawing
	ld hl, DiglettsCaveTrainerHeaders
	ld de, DiglettsCave_ScriptPointers
	ld a, [wDiglettsCaveCurScript]
	call ExecuteCurMapScriptInTable
	ld [wDiglettsCaveCurScript], a
	ret

	RogueAutoWalkScripts DiglettsCave, PAD_LEFT, CheckFightingMapTrainers, EVENT_AUTOWALKED_INTO_DIGLETTS_CAVE, TEXT_DIGLETTSCAVE_NO_TURNING_BACK, SCRIPT_DIGLETTSCAVE_PLAYER_IS_MOVING, wDiglettsCaveCurScript

; Entry is the WARP_NO_RETURN ladder at (37,31); (5,5) is the lobby exit.
; The passage in front of the ladder is four rows tall (30-33), so the two
; columns before it are listed on every row. Listing only row 31 let the
; player walk around the trigger.
DiglettsCaveEntranceCoords:
	dbmapcoord 37, 31
	db -1

DiglettsCaveNoCoords:
	dbmapcoord 36, 30
	dbmapcoord 35, 30
	dbmapcoord 36, 31
	dbmapcoord 35, 31
	dbmapcoord 36, 32
	dbmapcoord 35, 32
	dbmapcoord 36, 33
	dbmapcoord 35, 33
	db -1

DiglettsCave_ScriptPointers:
	def_script_pointers
	dw_const DiglettsCaveDefaultScript,             SCRIPT_DIGLETTSCAVE_DEFAULT
	dw_const DisplayEnemyTrainerTextAndStartBattle, SCRIPT_DIGLETTSCAVE_START_BATTLE
	dw_const EndTrainerBattle,                      SCRIPT_DIGLETTSCAVE_END_BATTLE
	dw_const DiglettsCavePlayerIsMovingScript,      SCRIPT_DIGLETTSCAVE_PLAYER_IS_MOVING

DiglettsCave_TextPointers:
	def_text_pointers
	dw_const DiglettsCavePaddingText,     TEXT_DIGLETTSCAVE_PADDING
	dw_const DiglettsCaveHikerText,       TEXT_DIGLETTSCAVE_HIKER
	dw_const DiglettsCaveYoungsterText,   TEXT_DIGLETTSCAVE_YOUNGSTER
	dw_const DiglettsCaveEngineerText,    TEXT_DIGLETTSCAVE_ENGINEER
	dw_const DiglettsCaveCooltrainerFText,TEXT_DIGLETTSCAVE_COOLTRAINER_F
    dw_const RandomPickUpItemText,        TEXT_DIGLETTSCAVE_RANDOM
    dw_const DiglettsCave_Rogue_Reward_Script_PokeballText_1, TEXT_DIGLETTSCAVE_ROGUE_REWARD_POKEBALL_1
    dw_const DiglettsCave_Rogue_Reward_Script_PokeballText_2, TEXT_DIGLETTSCAVE_ROGUE_REWARD_POKEBALL_2
    dw_const DiglettsCave_Rogue_Reward_Script_PokeballText_3, TEXT_DIGLETTSCAVE_ROGUE_REWARD_POKEBALL_3
    dw_const DiglettsCave_Rogue_Reward_Script_PokeballText_1, TEXT_DIGLETTSCAVE_ROGUE_TRADE_NPC
    dw_const Rogue_DiglettsCave_Reward_Text, TEXT_DIGLETTSCAVE_REWARD_VENDOR_1
    EXPORT TEXT_DIGLETTSCAVE_REWARD_VENDOR_1 ; used by engine/events/rogue_reward_menu.asm
	dw_const DiglettsCaveNoTurningBackText, TEXT_DIGLETTSCAVE_NO_TURNING_BACK

DiglettsCaveTrainerHeaders:
	def_trainers 2
DiglettsCaveTrainerHeader0:
	trainer EVENT_BEAT_DIGLETTS_CAVE_TRAINER_0, 1, DiglettsCaveHikerBattleText, DiglettsCaveHikerEndBattleText, DiglettsCaveHikerAfterBattleText
DiglettsCaveTrainerHeader1:
	trainer EVENT_BEAT_DIGLETTS_CAVE_TRAINER_1, 3, DiglettsCaveYoungsterBattleText, DiglettsCaveYoungsterEndBattleText, DiglettsCaveYoungsterAfterBattleText
DiglettsCaveTrainerHeader2:
	trainer EVENT_BEAT_DIGLETTS_CAVE_TRAINER_2, 1, DiglettsCaveEngineerBattleText, DiglettsCaveEngineerEndBattleText, DiglettsCaveEngineerAfterBattleText
DiglettsCaveTrainerHeader3:
	trainer EVENT_BEAT_DIGLETTS_CAVE_TRAINER_3, 4, DiglettsCaveCooltrainerFBattleText, DiglettsCaveCooltrainerFEndBattleText, DiglettsCaveCooltrainerFAfterBattleText
	db -1 ; end

; Slot 1's padding object: never drawn or reachable, so it says nothing.
DiglettsCavePaddingText:
	text_end

DiglettsCaveHikerText:
	text_asm
	ld hl, DiglettsCaveTrainerHeader0
	call TalkToTrainer
	jp TextScriptEnd

DiglettsCaveHikerBattleText:
	text_far _DiglettsCaveHikerBattleText
	text_end

DiglettsCaveHikerEndBattleText:
	text_far _DiglettsCaveHikerEndBattleText
	text_end

DiglettsCaveHikerAfterBattleText:
	text_far _DiglettsCaveHikerAfterBattleText
	text_end

DiglettsCaveYoungsterText:
	text_asm
	ld hl, DiglettsCaveTrainerHeader1
	call TalkToTrainer
	jp TextScriptEnd

DiglettsCaveYoungsterBattleText:
	text_far _DiglettsCaveBugCatcher1BattleText
	text_end

DiglettsCaveYoungsterEndBattleText:
	text_far _DiglettsCaveBugCatcher1EndBattleText
	text_end

DiglettsCaveYoungsterAfterBattleText:
	text_far _DiglettsCaveBugCatcher1AfterBattleText
	text_end

DiglettsCaveEngineerText:
	text_asm
	ld hl, DiglettsCaveTrainerHeader2
	call TalkToTrainer
	jp TextScriptEnd

DiglettsCaveEngineerBattleText:
	text_far _DiglettsCaveSuperNerdBattleText
	text_end

DiglettsCaveEngineerEndBattleText:
	text_far _DiglettsCaveSuperNerdEndBattleText
	text_end

DiglettsCaveEngineerAfterBattleText:
	text_far _DiglettsCaveSuperNerdAfterBattleText
	text_end

DiglettsCaveCooltrainerFText:
	text_asm
	ld hl, DiglettsCaveTrainerHeader3
	call TalkToTrainer
	jp TextScriptEnd

DiglettsCaveCooltrainerFBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _DiglettsCaveCoolTrainerFBattleText
	text_end
.MiniBoss
	text_far MiniBossBattleText
	text_end

DiglettsCaveCooltrainerFEndBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _DiglettsCaveCoolTrainerFEndBattleText
	text_end
.MiniBoss
	text_far MiniBossEndBattleText
	text_end

DiglettsCaveCooltrainerFAfterBattleText:
	; Reward menu only once all four are beaten; otherwise (and after the
	; reward is claimed) the boss's own line, or the mini-boss's. See
	; custom_functions/rogue_boss_after_battle.asm.
	text_asm
	ld a, [wEventFlags + (EVENT_BEAT_DIGLETTS_CAVE_TRAINER_0 / 8)]
	and DIGLETTS_CAVE_ALL_TRAINERS_MASK
	sub DIGLETTS_CAVE_ALL_TRAINERS_MASK
	ld e, a                       ; e = 0 iff all four beaten
	farcall RogueBossAfterBattle  ; d = 0 normal / 1 reward / 2 already printed
	dec d
	jr z, .reward
	dec d
	jr z, .done
	ld hl, DiglettsCaveBossAfterText
	call PrintText
	jr .done
.reward
	ld a, TEXT_DIGLETTSCAVE_REWARD_VENDOR_1
	ldh [hTextID], a
	call DisplayTextID
	call DisableWaitingAfterTextDisplay
.done
	jp TextScriptEnd

Rogue_DiglettsCave_Reward_Text:
script_rogue_reward

DiglettsCave_Rogue_Reward_Script_PokeballText_1:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_1
farcall Rogue_Reward_Script_PokeballText_1
jp TextScriptEnd

DiglettsCave_Rogue_Reward_Script_PokeballText_2:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_2
farcall Rogue_Reward_Script_PokeballText_2
jp TextScriptEnd

DiglettsCave_Rogue_Reward_Script_PokeballText_3:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_3
farcall Rogue_Reward_Script_PokeballText_3
jp TextScriptEnd

DiglettsCaveNoTurningBackText:
	text_far _NoTurningBackText
	text_end

DiglettsCaveBossAfterText:
	text_far _DiglettsCaveCoolTrainerFAfterBattleText
	text_end
