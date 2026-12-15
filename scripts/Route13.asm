DEF ROUTE13_ALL_TRAINERS_MASK EQU (1 << (EVENT_BEAT_ROUTE_13_TRAINER_0 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_13_TRAINER_1 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_13_TRAINER_2 % 8)) \
	| (1 << (EVENT_BEAT_ROUTE_13_TRAINER_3 % 8))

Route13_Script:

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

    ld a, [wEventFlags + (EVENT_BEAT_ROUTE_13_TRAINER_0 / 8)]
    and ROUTE13_ALL_TRAINERS_MASK
    cp ROUTE13_ALL_TRAINERS_MASK
    jr nz, .afterRewardCheck

    SetEvent EVENT_ROGUE_POKEMON_OFFERED
    call Delay3
    ld a, TEXT_ROUTE13_REWARD_VENDOR_1
    ldh [hTextID], a
    call DisplayTextID
    call DisableWaitingAfterTextDisplay

    .afterRewardCheck
	call EnableAutoTextBoxDrawing
	ld hl, Route13TrainerHeaders
	ld de, Route13_ScriptPointers
	ld a, [wRoute13CurScript]
	call ExecuteCurMapScriptInTable
	ld [wRoute13CurScript], a
	ret

	RogueAutoWalkScripts Route13, PAD_LEFT, CheckFightingMapTrainers, EVENT_AUTOWALKED_INTO_ROUTE_13, TEXT_ROUTE13_NO_TURNING_BACK, SCRIPT_ROUTE13_PLAYER_IS_MOVING, wRoute13CurScript

Route13EntranceCoords:
	dbmapcoord 44, 10
	dbmapcoord 44, 11
	db -1

Route13NoCoords:
	dbmapcoord 43, 10
	dbmapcoord 43, 11
	dbmapcoord 42, 10
	dbmapcoord 42, 11
	db -1

Route13_ScriptPointers:
	def_script_pointers
	dw_const Route13DefaultScript,                  SCRIPT_ROUTE13_DEFAULT
	dw_const DisplayEnemyTrainerTextAndStartBattle, SCRIPT_ROUTE13_START_BATTLE
	dw_const EndTrainerBattle,                      SCRIPT_ROUTE13_END_BATTLE
	dw_const Route13PlayerIsMovingScript,           SCRIPT_ROUTE13_PLAYER_IS_MOVING

Route13_TextPointers:
	def_text_pointers
	dw_const Route13PaddingText,       TEXT_ROUTE13_PADDING
	dw_const Route13BirdKeeperText,    TEXT_ROUTE13_BIRD_KEEPER
	dw_const Route13BeautyText,        TEXT_ROUTE13_BEAUTY
	dw_const Route13BikerText,         TEXT_ROUTE13_BIKER
	dw_const Route13CooltrainerMText,  TEXT_ROUTE13_COOLTRAINER_M
    dw_const RandomPickUpItemText,     TEXT_ROUTE13_RANDOM
    dw_const Route13_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE13_ROGUE_REWARD_POKEBALL_1
    dw_const Route13_Rogue_Reward_Script_PokeballText_2, TEXT_ROUTE13_ROGUE_REWARD_POKEBALL_2
    dw_const Route13_Rogue_Reward_Script_PokeballText_3, TEXT_ROUTE13_ROGUE_REWARD_POKEBALL_3
    dw_const Route13_Rogue_Reward_Script_PokeballText_1, TEXT_ROUTE13_ROGUE_TRADE_NPC
    dw_const Rogue_Route13_Reward_Text, TEXT_ROUTE13_REWARD_VENDOR_1
    EXPORT TEXT_ROUTE13_REWARD_VENDOR_1 ; used by engine/events/rogue_reward_menu.asm
	dw_const Route13TrainerTips1Text,  TEXT_ROUTE13_TRAINER_TIPS1
	dw_const Route13TrainerTips2Text,  TEXT_ROUTE13_TRAINER_TIPS2
	dw_const Route13SignText,          TEXT_ROUTE13_SIGN
	dw_const Route13NoTurningBackText, TEXT_ROUTE13_NO_TURNING_BACK

Route13TrainerHeaders:
	def_trainers 2
Route13TrainerHeader0:
	trainer EVENT_BEAT_ROUTE_13_TRAINER_0, 2, Route13BirdKeeperBattleText, Route13BirdKeeperEndBattleText, Route13BirdKeeperAfterBattleText
Route13TrainerHeader1:
	trainer EVENT_BEAT_ROUTE_13_TRAINER_1, 1, Route13BeautyBattleText, Route13BeautyEndBattleText, Route13BeautyAfterBattleText
Route13TrainerHeader2:
	trainer EVENT_BEAT_ROUTE_13_TRAINER_2, 2, Route13BikerBattleText, Route13BikerEndBattleText, Route13BikerAfterBattleText
Route13TrainerHeader3:
	trainer EVENT_BEAT_ROUTE_13_TRAINER_3, 4, Route13CooltrainerMBattleText, Route13CooltrainerMEndBattleText, Route13CooltrainerMAfterBattleText
	db -1 ; end

; Slot 1's padding object: never drawn or reachable, so it says nothing.
Route13PaddingText:
	text_end

Route13BirdKeeperText:
	text_asm
	ld hl, Route13TrainerHeader0
	call TalkToTrainer
	jp TextScriptEnd

Route13BirdKeeperBattleText:
	text_far _Route13CooltrainerM1BattleText
	text_end

Route13BirdKeeperEndBattleText:
	text_far _Route13CooltrainerM1EndBattleText
	text_end

Route13BirdKeeperAfterBattleText:
	text_far _Route13CooltrainerM1AfterBattleText
	text_end

Route13BeautyText:
	text_asm
	ld hl, Route13TrainerHeader1
	call TalkToTrainer
	jp TextScriptEnd

Route13BeautyBattleText:
	text_far _Route13Beauty1BattleText
	text_end

Route13BeautyEndBattleText:
	text_far _Route13Beauty1EndBattleText
	text_end

Route13BeautyAfterBattleText:
	text_far _Route13Beauty1AfterBattleText
	text_end

Route13BikerText:
	text_asm
	ld hl, Route13TrainerHeader2
	call TalkToTrainer
	jp TextScriptEnd

Route13BikerBattleText:
	text_far _Route13BikerBattleText
	text_end

Route13BikerEndBattleText:
	text_far _Route13BikerEndBattleText
	text_end

Route13BikerAfterBattleText:
	text_far _Route13BikerAfterBattleText
	text_end

Route13CooltrainerMText:
	text_asm
	ld hl, Route13TrainerHeader3
	call TalkToTrainer
	jp TextScriptEnd

Route13CooltrainerMBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route13CooltrainerM3BattleText
	text_end
.MiniBoss
	text_far MiniBossBattleText
	text_end

Route13CooltrainerMEndBattleText:
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_ACTIVE, a
	ld hl, .Normal
	ret z
	ld hl, .MiniBoss
	ret
.Normal
	text_far _Route13CooltrainerM3EndBattleText
	text_end
.MiniBoss
	text_far MiniBossEndBattleText
	text_end

Route13CooltrainerMAfterBattleText:
	; Reward menu only once all four are beaten; otherwise (and after the
	; reward is claimed) the boss's own line, or the mini-boss's. See
	; custom_functions/rogue_boss_after_battle.asm.
	text_asm
	ld a, [wEventFlags + (EVENT_BEAT_ROUTE_13_TRAINER_0 / 8)]
	and ROUTE13_ALL_TRAINERS_MASK
	sub ROUTE13_ALL_TRAINERS_MASK
	ld e, a                       ; e = 0 iff all four beaten
	farcall RogueBossAfterBattle  ; d = 0 normal / 1 reward / 2 already printed
	dec d
	jr z, .reward
	dec d
	jr z, .done
	ld hl, Route13BossAfterText
	call PrintText
	jr .done
.reward
	ld a, TEXT_ROUTE13_REWARD_VENDOR_1
	ldh [hTextID], a
	call DisplayTextID
	call DisableWaitingAfterTextDisplay
.done
	jp TextScriptEnd

Route13TrainerTips1Text:
	text_far _Route13TrainerTips1Text
	text_end

Route13TrainerTips2Text:
	text_far _Route13TrainerTips2Text
	text_end

Route13SignText:
	text_far _Route13SignText
	text_end

Rogue_Route13_Reward_Text:
script_rogue_reward

Route13_Rogue_Reward_Script_PokeballText_1:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_1
farcall Rogue_Reward_Script_PokeballText_1
jp TextScriptEnd

Route13_Rogue_Reward_Script_PokeballText_2:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_2
farcall Rogue_Reward_Script_PokeballText_2
jp TextScriptEnd

Route13_Rogue_Reward_Script_PokeballText_3:
text_asm
ld d, TOGGLE_ROGUE_REWARD_POKEBALL_3
farcall Rogue_Reward_Script_PokeballText_3
jp TextScriptEnd

Route13BossAfterText:
	text_far _Route13CooltrainerM3AfterBattleText
	text_end

Route13NoTurningBackText:
	text_far _NoTurningBackText
	text_end
