DEF ROUTE3_ALL_TRAINERS_MASK EQU (1 << (EVENT_BEAT_ROUTE_3_TRAINER_0 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_3_TRAINER_1 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_3_TRAINER_2 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_3_TRAINER_3 % 8))

Route3_Script:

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

    ld a, [wEventFlags + (EVENT_BEAT_ROUTE_3_TRAINER_0 / 8)]
    and ROUTE3_ALL_TRAINERS_MASK
    cp ROUTE3_ALL_TRAINERS_MASK
    jr nz, .afterRewardCheck

    SetEvent EVENT_ROGUE_POKEMON_OFFERED
    call Delay3
    ld a, TEXT_ROUTE3_REWARD_VENDOR_1
    ldh [hTextID], a
    call DisplayTextID
    call DisableWaitingAfterTextDisplay

    .afterRewardCheck
	call EnableAutoTextBoxDrawing
	ld hl, Route3TrainerHeaders
	ld de, Route3_ScriptPointers
	ld a, [wRoute3CurScript]
	call ExecuteCurMapScriptInTable
	ld [wRoute3CurScript], a
	ret

	RogueAutoWalkScripts Route3, PAD_RIGHT, CheckFightingMapTrainers, EVENT_AUTOWALKED_INTO_ROUTE_3, TEXT_ROUTE3_NO_TURNING_BACK, SCRIPT_ROUTE3_PLAYER_IS_MOVING, wRoute3CurScript

Route3EntranceCoords:
	dbmapcoord 4, 9
	dbmapcoord 4, 10
	db -1

; The path is walkable from row 8 to row 11 here, so every row is covered.
Route3NoCoords:
	dbmapcoord 5, 8
	dbmapcoord 5, 9
	dbmapcoord 5, 10
	dbmapcoord 5, 11
	dbmapcoord 6, 8
	dbmapcoord 6, 9
	dbmapcoord 6, 10
	dbmapcoord 6, 11
	db -1

Route3_ScriptPointers:
	def_script_pointers
	dw_const Route3DefaultScript,                   SCRIPT_ROUTE3_DEFAULT
	dw_const DisplayEnemyTrainerTextAndStartBattle, SCRIPT_ROUTE3_START_BATTLE
	dw_const EndTrainerBattle,                      SCRIPT_ROUTE3_END_BATTLE
	dw_const Route3PlayerIsMovingScript,            SCRIPT_ROUTE3_PLAYER_IS_MOVING

Route3_TextPointers:
	def_text_pointers
	dw_const Route3PaddingText,      TEXT_ROUTE3_PADDING
	dw_const Route3LassText,         TEXT_ROUTE3_LASS
	dw_const Route3Youngster1Text,   TEXT_ROUTE3_YOUNGSTER1
	dw_const Route3Youngster2Text,   TEXT_ROUTE3_YOUNGSTER2
	dw_const Route3JrTrainerFText,   TEXT_ROUTE3_JR_TRAINER_M
    dw_const RandomPickUpItemText,    TEXT_ROUTE3_RANDOM
    dw_const Route3_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE3_ROGUE_REWARD_POKEBALL_1
    dw_const Route3_Rogue_Reward_Script_PokeballText_2, TEXT_ROUTE3_ROGUE_REWARD_POKEBALL_2
    dw_const Route3_Rogue_Reward_Script_PokeballText_3, TEXT_ROUTE3_ROGUE_REWARD_POKEBALL_3
    dw_const Route3_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE3_ROGUE_TRADE_NPC
	dw_const Route3SuperNerdText,    TEXT_ROUTE3_SUPER_NERD
    dw_const Rogue_Route3_Reward_Text, TEXT_ROUTE3_REWARD_VENDOR_1
    EXPORT TEXT_ROUTE3_REWARD_VENDOR_1 ; used by engine/events/rogue_reward_menu.asm
	dw_const Route3SignText,          TEXT_ROUTE3_SIGN
	dw_const Route3NoTurningBackText, TEXT_ROUTE3_NO_TURNING_BACK

Route3TrainerHeaders:
	def_trainers 2
Route3TrainerHeader0:
	trainer EVENT_BEAT_ROUTE_3_TRAINER_0, 2, Route3LassBattleText, Route3LassEndBattleText, Route3LassAfterBattleText
Route3TrainerHeader1:
	trainer EVENT_BEAT_ROUTE_3_TRAINER_1, 2, Route3Youngster1BattleText, Route3Youngster1EndBattleText, Route3Youngster1AfterBattleText
Route3TrainerHeader2:
	trainer EVENT_BEAT_ROUTE_3_TRAINER_2, 1, Route3Youngster2BattleText, Route3Youngster2EndBattleText, Route3Youngster2AfterBattleText
Route3TrainerHeader3:
	trainer EVENT_BEAT_ROUTE_3_TRAINER_3, 4, Route3JrTrainerFBattleText, Route3JrTrainerFEndBattleText, Route3JrTrainerFAfterBattleText
	db -1 ; end

Route3SuperNerdText:
	text_far _Route3Text1
	text_end

; Slot 1's padding object: never drawn or reachable, so it says nothing.
Route3PaddingText:
	text_end

Route3LassText:
	text_asm
	ld hl, Route3TrainerHeader0
	call TalkToTrainer
	jp TextScriptEnd

Route3LassBattleText:
	text_far _Route3CooltrainerF1BattleText
	text_end

Route3LassEndBattleText:
	text_far _Route3CooltrainerF1EndBattleText
	text_end

Route3LassAfterBattleText:
	text_far _Route3CooltrainerF1AfterBattleText
	text_end

Route3Youngster1Text:
	text_asm
	ld hl, Route3TrainerHeader1
	call TalkToTrainer
	jp TextScriptEnd

Route3Youngster1BattleText:
	text_far _Route3Youngster2BattleText
	text_end

Route3Youngster1EndBattleText:
	text_far _Route3Youngster2EndBattleText
	text_end

Route3Youngster1AfterBattleText:
	text_far _Route3Youngster2AfterBattleText
	text_end

Route3Youngster2Text:
	text_asm
	ld hl, Route3TrainerHeader2
	call TalkToTrainer
	jp TextScriptEnd

Route3Youngster2BattleText:
	text_far _Route3Youngster3BattleText
	text_end

Route3Youngster2EndBattleText:
	text_far _Route3Youngster3EndBattleText
	text_end

Route3Youngster2AfterBattleText:
	text_far _Route3Youngster3AfterBattleText
	text_end

Route3JrTrainerFText:
	text_asm
	ld hl, Route3TrainerHeader3
	call TalkToTrainer
	jp TextScriptEnd

Route3JrTrainerFBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route3CooltrainerF3BattleText
	text_end
.MiniBoss
	text_far MiniBossBattleText
	text_end

Route3JrTrainerFEndBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route3Youngster4EndBattleText
	text_end
.MiniBoss
	text_far MiniBossEndBattleText
	text_end

Route3JrTrainerFAfterBattleText:
	; Reward menu only once all four are beaten; otherwise (and after the
	; reward is claimed) the boss's own line, or the mini-boss's. See
	; custom_functions/rogue_boss_after_battle.asm.
	text_asm
	ld a, [wEventFlags + (EVENT_BEAT_ROUTE_3_TRAINER_0 / 8)]
	and ROUTE3_ALL_TRAINERS_MASK
	sub ROUTE3_ALL_TRAINERS_MASK
	ld e, a                       ; e = 0 iff all four beaten
	farcall RogueBossAfterBattle  ; d = 0 normal / 1 reward / 2 already printed
	dec d
	jr z, .reward
	dec d
	jr z, .done
	ld hl, Route3BossAfterText
	call PrintText
	jr .done
.reward
	ld a, TEXT_ROUTE3_REWARD_VENDOR_1
	ldh [hTextID], a
	call DisplayTextID
	call DisableWaitingAfterTextDisplay
.done
	jp TextScriptEnd

Route3SignText:
	text_far _Route3SignText
	text_end

Rogue_Route3_Reward_Text:
script_rogue_reward

Route3_Rogue_Reward_Script_PokeballText_1:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_1
farcall Rogue_Reward_Script_PokeballText_1
jp TextScriptEnd

Route3_Rogue_Reward_Script_PokeballText_2:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_2
farcall Rogue_Reward_Script_PokeballText_2
jp TextScriptEnd

Route3_Rogue_Reward_Script_PokeballText_3:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_3
farcall Rogue_Reward_Script_PokeballText_3
jp TextScriptEnd

Route3BossAfterText:
	text_far _Route3CooltrainerF3AfterBattleText
	text_end

Route3NoTurningBackText:
	text_far _NoTurningBackText
	text_end
