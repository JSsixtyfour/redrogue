DEF ROUTE6_ALL_TRAINERS_MASK EQU (1 << (EVENT_BEAT_ROUTE_6_TRAINER_0 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_6_TRAINER_1 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_6_TRAINER_2 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_6_TRAINER_3 % 8))

Route6_Script:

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

    ld a, [wEventFlags + (EVENT_BEAT_ROUTE_6_TRAINER_0 / 8)]
    and ROUTE6_ALL_TRAINERS_MASK
    cp ROUTE6_ALL_TRAINERS_MASK
    jr nz, .afterRewardCheck

    SetEvent EVENT_ROGUE_POKEMON_OFFERED
    call Delay3
    ld a, TEXT_ROUTE6_REWARD_VENDOR_1
    ldh [hTextID], a
    call DisplayTextID
    call DisableWaitingAfterTextDisplay

    .afterRewardCheck
	call EnableAutoTextBoxDrawing
	ld hl, Route6TrainerHeaders
	ld de, Route6_ScriptPointers
	ld a, [wRoute6CurScript]
	call ExecuteCurMapScriptInTable
	ld [wRoute6CurScript], a
	ret

	RogueAutoWalkScripts Route6, PAD_UP, CheckFightingMapTrainers, EVENT_AUTOWALKED_INTO_ROUTE_6, TEXT_ROUTE6_NO_TURNING_BACK, SCRIPT_ROUTE6_PLAYER_IS_MOVING, wRoute6CurScript

; Entry is the WARP_NO_RETURN pair at (8-9,34); push up.
Route6EntranceCoords:
	dbmapcoord 8, 34
	dbmapcoord 9, 34
	db -1

Route6NoCoords:
	dbmapcoord 8, 33
	dbmapcoord 9, 33
	dbmapcoord 8, 32
	dbmapcoord 9, 32
	db -1

Route6_ScriptPointers:
	def_script_pointers
	dw_const Route6DefaultScript,                   SCRIPT_ROUTE6_DEFAULT
	dw_const DisplayEnemyTrainerTextAndStartBattle, SCRIPT_ROUTE6_START_BATTLE
	dw_const EndTrainerBattle,                      SCRIPT_ROUTE6_END_BATTLE
	dw_const Route6PlayerIsMovingScript,            SCRIPT_ROUTE6_PLAYER_IS_MOVING

Route6_TextPointers:
	def_text_pointers
	dw_const Route6PaddingText,            TEXT_ROUTE6_PADDING
	dw_const Route6JrTrainerM1Text,       TEXT_ROUTE6_JR_TRAINER_M1
	dw_const Route6JrTrainerF1Text,       TEXT_ROUTE6_JR_TRAINER_F1
	dw_const Route6BugCatcherText,          TEXT_ROUTE6_BUG_CATCHER
	dw_const Route6JrTrainerF2Text,       TEXT_ROUTE6_JR_TRAINER_F2
    dw_const RandomPickUpItemText,          TEXT_ROUTE6_RANDOM
    dw_const Route6_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE6_ROGUE_REWARD_POKEBALL_1
    dw_const Route6_Rogue_Reward_Script_PokeballText_2, TEXT_ROUTE6_ROGUE_REWARD_POKEBALL_2
    dw_const Route6_Rogue_Reward_Script_PokeballText_3, TEXT_ROUTE6_ROGUE_REWARD_POKEBALL_3
    dw_const Route6_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE6_ROGUE_TRADE_NPC
    dw_const Rogue_Route6_Reward_Text,      TEXT_ROUTE6_REWARD_VENDOR_1
    EXPORT TEXT_ROUTE6_REWARD_VENDOR_1 ; used by engine/events/rogue_reward_menu.asm
	dw_const Route6UndergroundPathSignText, TEXT_ROUTE6_UNDERGROUND_PATH_SIGN
	dw_const Route6NoTurningBackText, TEXT_ROUTE6_NO_TURNING_BACK

Route6TrainerHeaders:
	def_trainers 2
Route6TrainerHeader0:
	trainer EVENT_BEAT_ROUTE_6_TRAINER_0, 1, Route6JrTrainerM1BattleText, Route6JrTrainerM1EndBattleText, Route6JrTrainerAfterBattleText
Route6TrainerHeader1:
	trainer EVENT_BEAT_ROUTE_6_TRAINER_1, 1, Route6JrTrainerF1BattleText, Route6JrTrainerF1EndBattleText, Route6JrTrainerAfterBattleText
Route6TrainerHeader2:
	trainer EVENT_BEAT_ROUTE_6_TRAINER_2, 1, Route6BugCatcherBattleText, Route6BugCatcherEndBattleText, Route6BugCatcherAfterBattleText
Route6TrainerHeader3:
	trainer EVENT_BEAT_ROUTE_6_TRAINER_3, 1, Route6JrTrainerF2BattleText, Route6JrTrainerF2EndBattleText, Route6JrTrainerF2AfterBattleText
	db -1 ; end

; Slot 1's padding object: never drawn or reachable, so it says nothing.
Route6PaddingText:
	text_end

Route6JrTrainerM1Text:
	text_asm
	ld hl, Route6TrainerHeader0
	call TalkToTrainer
	jp TextScriptEnd

Route6JrTrainerM1BattleText:
	text_far _Route6JrTrainerM1BattleText
	text_end

Route6JrTrainerM1EndBattleText:
	text_far _Route6JrTrainerM1EndBattleText
	text_end

Route6JrTrainerAfterBattleText: ; used by both COOLTRAINER_M1 and COOLTRAINER_F1
	text_far _Route6JrTrainerAfterBattleText
	text_end

Route6JrTrainerF1Text:
	text_asm
	ld hl, Route6TrainerHeader1
	call TalkToTrainer
	jp TextScriptEnd

Route6JrTrainerF1BattleText:
	text_far _Route6JrTrainerF1BattleText
	text_end

Route6JrTrainerF1EndBattleText:
	text_far _Route6JrTrainerF1EndBattleText
	text_end

Route6BugCatcherText:
	text_asm
	ld hl, Route6TrainerHeader2
	call TalkToTrainer
	jp TextScriptEnd

Route6BugCatcherBattleText:
	text_far _Route6BugCatcherBattleText
	text_end

Route6BugCatcherEndBattleText:
	text_far _Route6BugCatcherEndBattleText
	text_end

Route6BugCatcherAfterBattleText:
	text_far _Route6BugCatcherAfterBattleText
	text_end

Route6JrTrainerF2Text:
	text_asm
	ld hl, Route6TrainerHeader3
	call TalkToTrainer
	jp TextScriptEnd

Route6JrTrainerF2BattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route6JrTrainerF2BattleText
	text_end
.MiniBoss
	text_far MiniBossBattleText
	text_end

Route6JrTrainerF2EndBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route6JrTrainerF2EndBattleText
	text_end
.MiniBoss
	text_far MiniBossEndBattleText
	text_end

Route6JrTrainerF2AfterBattleText:
	; Reward menu only once all four are beaten; otherwise (and after the
	; reward is claimed) the boss's own line, or the mini-boss's. See
	; custom_functions/rogue_boss_after_battle.asm.
	text_asm
	ld a, [wEventFlags + (EVENT_BEAT_ROUTE_6_TRAINER_0 / 8)]
	and ROUTE6_ALL_TRAINERS_MASK
	sub ROUTE6_ALL_TRAINERS_MASK
	ld e, a                       ; e = 0 iff all four beaten
	farcall RogueBossAfterBattle  ; d = 0 normal / 1 reward / 2 already printed
	dec d
	jr z, .reward
	dec d
	jr z, .done
	ld hl, Route6BossAfterText
	call PrintText
	jr .done
.reward
	ld a, TEXT_ROUTE6_REWARD_VENDOR_1
	ldh [hTextID], a
	call DisplayTextID
	call DisableWaitingAfterTextDisplay
.done
	jp TextScriptEnd

Route6UndergroundPathSignText:
	text_far _Route6UndergroundPathSignText
	text_end

Rogue_Route6_Reward_Text:
script_rogue_reward

Route6_Rogue_Reward_Script_PokeballText_1:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_1
farcall Rogue_Reward_Script_PokeballText_1
jp TextScriptEnd

Route6_Rogue_Reward_Script_PokeballText_2:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_2
farcall Rogue_Reward_Script_PokeballText_2
jp TextScriptEnd

Route6_Rogue_Reward_Script_PokeballText_3:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_3
farcall Rogue_Reward_Script_PokeballText_3
jp TextScriptEnd

Route6NoTurningBackText:
	text_far _NoTurningBackText
	text_end

Route6BossAfterText:
	text_far _Route6JrTrainerF2AfterBattleText
	text_end
