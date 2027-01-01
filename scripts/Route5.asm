DEF ROUTE5_ALL_TRAINERS_MASK EQU (1 << (EVENT_BEAT_ROUTE_5_TRAINER_0 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_5_TRAINER_1 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_5_TRAINER_2 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_5_TRAINER_3 % 8))

Route5_Script:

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

    ld a, [wEventFlags + (EVENT_BEAT_ROUTE_5_TRAINER_0 / 8)]
    and ROUTE5_ALL_TRAINERS_MASK
    cp ROUTE5_ALL_TRAINERS_MASK
    jr nz, .afterRewardCheck

    SetEvent EVENT_ROGUE_POKEMON_OFFERED
    call Delay3
    ld a, TEXT_ROUTE5_REWARD_VENDOR_1
    ldh [hTextID], a
    call DisplayTextID
    call DisableWaitingAfterTextDisplay

    .afterRewardCheck
	call EnableAutoTextBoxDrawing
	ld hl, Route5TrainerHeaders
	ld de, Route5_ScriptPointers
	ld a, [wRoute5CurScript]
	call ExecuteCurMapScriptInTable
	ld [wRoute5CurScript], a
	ret

	RogueAutoWalkScripts Route5, PAD_DOWN, CheckFightingMapTrainers, EVENT_AUTOWALKED_INTO_ROUTE_5, TEXT_ROUTE5_NO_TURNING_BACK, SCRIPT_ROUTE5_PLAYER_IS_MOVING, wRoute5CurScript

Route5EntranceCoords:
	dbmapcoord 2, 2
	dbmapcoord 3, 2
	db -1

; The path is walkable from column 1 to column 4 here, so every column is covered.
Route5NoCoords:
	dbmapcoord 1, 3
	dbmapcoord 2, 3
	dbmapcoord 3, 3
	dbmapcoord 4, 3
	dbmapcoord 1, 4
	dbmapcoord 2, 4
	dbmapcoord 3, 4
	dbmapcoord 4, 4
	db -1

Route5_ScriptPointers:
	def_script_pointers
	dw_const Route5DefaultScript,                   SCRIPT_ROUTE5_DEFAULT
	dw_const DisplayEnemyTrainerTextAndStartBattle, SCRIPT_ROUTE5_START_BATTLE
	dw_const EndTrainerBattle,                      SCRIPT_ROUTE5_END_BATTLE
	dw_const Route5PlayerIsMovingScript,            SCRIPT_ROUTE5_PLAYER_IS_MOVING

Route5_TextPointers:
	def_text_pointers
	dw_const Route5PaddingText,     TEXT_ROUTE5_PADDING
	dw_const Route5Youngster1Text,  TEXT_ROUTE5_YOUNGSTER1
	dw_const Route5Youngster2Text,  TEXT_ROUTE5_YOUNGSTER2
	dw_const Route5Lass2Text,       TEXT_ROUTE5_LASS2
	dw_const Route5JrTrainerFText,  TEXT_ROUTE5_JR_TRAINER_F
    dw_const RandomPickUpItemText, TEXT_ROUTE5_RANDOM
    dw_const Route5_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE5_ROGUE_REWARD_POKEBALL_1
    dw_const Route5_Rogue_Reward_Script_PokeballText_2, TEXT_ROUTE5_ROGUE_REWARD_POKEBALL_2
    dw_const Route5_Rogue_Reward_Script_PokeballText_3, TEXT_ROUTE5_ROGUE_REWARD_POKEBALL_3
    dw_const Route5_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE5_ROGUE_TRADE_NPC
    dw_const Rogue_Route5_Reward_Text, TEXT_ROUTE5_REWARD_VENDOR_1
    EXPORT TEXT_ROUTE5_REWARD_VENDOR_1 ; used by engine/events/rogue_reward_menu.asm
	dw_const Route5UndergroundPathSignText, TEXT_ROUTE5_UNDERGROUND_PATH_SIGN
	dw_const Route5NoTurningBackText, TEXT_ROUTE5_NO_TURNING_BACK

Route5TrainerHeaders:
	def_trainers 2
Route5TrainerHeader0:
	trainer EVENT_BEAT_ROUTE_5_TRAINER_0, 3, Route5Youngster1BattleText, Route5Youngster1EndBattleText, Route5Youngster1AfterBattleText
Route5TrainerHeader1:
	trainer EVENT_BEAT_ROUTE_5_TRAINER_1, 3, Route5Youngster2BattleText, Route5Youngster2EndBattleText, Route5Youngster2AfterBattleText
Route5TrainerHeader2:
	trainer EVENT_BEAT_ROUTE_5_TRAINER_2, 3, Route5Lass2BattleText, Route5Lass2EndBattleText, Route5Lass2AfterBattleText
Route5TrainerHeader3:
	trainer EVENT_BEAT_ROUTE_5_TRAINER_3, 3, Route5JrTrainerFBattleText, Route5JrTrainerFEndBattleText, Route5JrTrainerFAfterBattleText
	db -1 ; end

; Slot 1's padding object: never drawn or reachable, so it says nothing.
Route5PaddingText:
	text_end

Route5Youngster1Text:
	text_asm
	ld hl, Route5TrainerHeader0
	call TalkToTrainer
	jp TextScriptEnd

Route5Youngster1BattleText:
	text_far _Route5Youngster1BattleText
	text_end

Route5Youngster1EndBattleText:
	text_far _Route5Youngster1EndBattleText
	text_end

Route5Youngster1AfterBattleText:
	text_far _Route5Youngster1AfterBattleText
	text_end

Route5Youngster2Text:
	text_asm
	ld hl, Route5TrainerHeader1
	call TalkToTrainer
	jp TextScriptEnd

Route5Youngster2BattleText:
	text_far _Route5Youngster2BattleText
	text_end

Route5Youngster2EndBattleText:
	text_far _Route5Youngster2EndBattleText
	text_end

Route5Youngster2AfterBattleText:
	text_far _Route5Youngster2AfterBattleText
	text_end

Route5Lass2Text:
	text_asm
	ld hl, Route5TrainerHeader2
	call TalkToTrainer
	jp TextScriptEnd

Route5Lass2BattleText:
	text_far _Route5Lass2BattleText
	text_end

Route5Lass2EndBattleText:
	text_far _Route5Lass2EndBattleText
	text_end

Route5Lass2AfterBattleText:
	text_far _Route5Lass2AfterBattleText
	text_end

Route5JrTrainerFText:
	text_asm
	ld hl, Route5TrainerHeader3
	call TalkToTrainer
	jp TextScriptEnd

Route5JrTrainerFBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route5JrTrainerFBattleText
	text_end
.MiniBoss
	text_far MiniBossBattleText
	text_end

Route5JrTrainerFEndBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route5JrTrainerFEndBattleText
	text_end
.MiniBoss
	text_far MiniBossEndBattleText
	text_end

Route5JrTrainerFAfterBattleText:
	; Reward menu only once all four are beaten; otherwise (and after the
	; reward is claimed) the boss's own line, or the mini-boss's. See
	; custom_functions/rogue_boss_after_battle.asm.
	text_asm
	ld a, [wEventFlags + (EVENT_BEAT_ROUTE_5_TRAINER_0 / 8)]
	and ROUTE5_ALL_TRAINERS_MASK
	sub ROUTE5_ALL_TRAINERS_MASK
	ld e, a                       ; e = 0 iff all four beaten
	farcall RogueBossAfterBattle  ; d = 0 normal / 1 reward / 2 already printed
	dec d
	jr z, .reward
	dec d
	jr z, .done
	ld hl, Route5BossAfterText
	call PrintText
	jr .done
.reward
	ld a, TEXT_ROUTE5_REWARD_VENDOR_1
	ldh [hTextID], a
	call DisplayTextID
	call DisableWaitingAfterTextDisplay
.done
	jp TextScriptEnd

Route5UndergroundPathSignText:
	text_far _Route5UndergroundPathSignText
	text_end

Rogue_Route5_Reward_Text:
script_rogue_reward

Route5_Rogue_Reward_Script_PokeballText_1:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_1
farcall Rogue_Reward_Script_PokeballText_1
jp TextScriptEnd

Route5_Rogue_Reward_Script_PokeballText_2:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_2
farcall Rogue_Reward_Script_PokeballText_2
jp TextScriptEnd

Route5_Rogue_Reward_Script_PokeballText_3:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_3
farcall Rogue_Reward_Script_PokeballText_3
jp TextScriptEnd

Route5BossAfterText:
	text_far _Route5JrTrainerFAfterBattleText
	text_end

Route5NoTurningBackText:
	text_far _NoTurningBackText
	text_end
