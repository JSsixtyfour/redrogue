ChampionsRoom_Script:
	call ChampionsRoomPatchWarps
	call EnableAutoTextBoxDrawing
	ld hl, ChampionsRoom_ScriptPointers
	ld a, [wChampionsRoomCurScript]
	jp CallFunctionInTable

ChampionsRoomPatchWarps:
; Re-patches this room's south warps to match this run's shuffled Elite
; Four order (see custom_functions/final_sequence.asm) - the order is
; randomized, so the ROM-authored (vanilla, Lance-always-last) warps would
; misroute backtracking otherwise. Idempotent, safe to run on every load.
	ld hl, wCurrentMapScriptFlags
	bit BIT_CUR_MAP_LOADED_1, [hl]
	res BIT_CUR_MAP_LOADED_1, [hl]
	ret z
	farcall Elite4PatchChampionRoomWarps
	call ChampionsRoomHideUnusedChampion
	ret

; ============================================================
; ChampionsRoomHideUnusedChampion
; Exactly one of Blue/Lance/Oak-as-champion is this run's Champion
; (wRunChampion). Red, Green and Cynthia stand in Blue's object, with their own picture
; (ChampionPatchSprite, custom_functions/miniboss_stage.asm). Explicitly restore the selected champion: HideObject flags
; persist between runs, so an earlier visit may have hidden this run's choice.
; Then hide the other two. This also repairs existing saves on room entry.
; CLOBBERS: a
; ============================================================
ChampionsRoomHideUnusedChampion:
	ld a, [wRunChampion]
	cp LANCE
	jr z, .lance
	cp PROF_OAK
	jr z, .oak
.rival3
	ld a, TOGGLE_CHAMPIONS_ROOM_RIVAL
	ld [wToggleableObjectIndex], a
	predef ShowObject
	ld a, TOGGLE_CHAMPIONS_ROOM_LANCE
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_CHAMPIONS_ROOM_OAK_CHAMPION
	ld [wToggleableObjectIndex], a
	predef_jump HideObject
.lance
	ld a, TOGGLE_CHAMPIONS_ROOM_LANCE
	ld [wToggleableObjectIndex], a
	predef ShowObject
	ld a, TOGGLE_CHAMPIONS_ROOM_RIVAL
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_CHAMPIONS_ROOM_OAK_CHAMPION
	ld [wToggleableObjectIndex], a
	predef_jump HideObject
.oak
	ld a, TOGGLE_CHAMPIONS_ROOM_OAK_CHAMPION
	ld [wToggleableObjectIndex], a
	predef ShowObject
	ld a, TOGGLE_CHAMPIONS_ROOM_RIVAL
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_CHAMPIONS_ROOM_LANCE
	ld [wToggleableObjectIndex], a
	predef_jump HideObject

; ============================================================
; ChampionsRoomChampionSpriteIndex
; a = this run's Champion's own object_event index (CHAMPIONSROOM_RIVAL,
; _LANCE or _OAK_CHAMPION), read from wRunChampion. Used wherever the script
; needs to freeze/hide "whichever sprite actually fought" rather than
; assuming CHAMPIONSROOM_RIVAL.
; CLOBBERS: a
; ============================================================
ChampionsRoomChampionSpriteIndex:
	ld a, [wRunChampion]
	cp LANCE
	jr z, .lance
	cp PROF_OAK
	jr z, .oak
	ld a, CHAMPIONSROOM_RIVAL
	ret
.lance
	ld a, CHAMPIONSROOM_LANCE
	ret
.oak
	ld a, CHAMPIONSROOM_OAK_CHAMPION
	ret

; ============================================================
; ChampionsRoomOakExitSpriteAndToggle
; b = the Oak sprite object index to move/freeze for the walk to the Hall of
; Fame; c = its toggle constant to hide once he is off-screen. Oak-as-
; arriving-NPC (CHAMPIONSROOM_OAK) leads every run except when Oak himself is
; the Champion, in which case Oak-as-champion (CHAMPIONSROOM_OAK_CHAMPION,
; already on screen at the rival's tile) leads instead - there is no separate
; congratulator to walk in for that run.
; CLOBBERS: a
; ============================================================
ChampionsRoomOakExitSpriteAndToggle:
	ld a, [wRunChampion]
	cp PROF_OAK
	jr nz, .normalOak
	ld b, CHAMPIONSROOM_OAK_CHAMPION
	ld c, TOGGLE_CHAMPIONS_ROOM_OAK_CHAMPION
	ret
.normalOak
	ld b, CHAMPIONSROOM_OAK
	ld c, TOGGLE_CHAMPIONS_ROOM_OAK
	ret

ResetRivalScript:
	xor a ; SCRIPT_CHAMPIONSROOM_DEFAULT
	ldh [hJoyIgnore], a
	ld [wChampionsRoomCurScript], a
	ret

ChampionsRoom_ScriptPointers:
	def_script_pointers
	dw_const ChampionsRoomDefaultScript,                  SCRIPT_CHAMPIONSROOM_DEFAULT
	dw_const ChampionsRoomPlayerEntersScript,             SCRIPT_CHAMPIONSROOM_PLAYER_ENTERS
	EXPORT SCRIPT_CHAMPIONSROOM_PLAYER_ENTERS ; used by custom_functions/final_sequence.asm (Elite4PatchRoomWarps arms the Champion room from the "rogue" bank)
	dw_const ChampionsRoomRivalReadyToBattleScript,       SCRIPT_CHAMPIONSROOM_RIVAL_READY_TO_BATTLE
	dw_const ChampionsRoomRivalDefeatedScript,            SCRIPT_CHAMPIONSROOM_RIVAL_DEFEATED
	dw_const ChampionsRoomOakArrivesScript,               SCRIPT_CHAMPIONSROOM_OAK_ARRIVES
	dw_const ChampionsRoomOakCongratulatesPlayerScript,   SCRIPT_CHAMPIONSROOM_OAK_CONGRATULATES_PLAYER
	dw_const ChampionsRoomOakDisappointedWithRivalScript, SCRIPT_CHAMPIONSROOM_OAK_DISAPPOINTED_WITH_RIVAL
	dw_const ChampionsRoomOakChampionCongratulatesScript, SCRIPT_CHAMPIONSROOM_OAK_CHAMPION_CONGRATULATES
	dw_const ChampionsRoomOakComeWithMeScript,            SCRIPT_CHAMPIONSROOM_OAK_COME_WITH_ME
	dw_const ChampionsRoomOakExitsScript,                 SCRIPT_CHAMPIONSROOM_OAK_EXITS
	dw_const ChampionsRoomPlayerFollowsOakScript,         SCRIPT_CHAMPIONSROOM_PLAYER_FOLLOWS_OAK
	dw_const ChampionsRoomCleanupScript,                  SCRIPT_CHAMPIONSROOM_CLEANUP_SCRIPT

ChampionsRoomDefaultScript:
	ret

ChampionsRoomPlayerEntersScript:
	ld a, PAD_BUTTONS | PAD_CTRL_PAD
	ldh [hJoyIgnore], a
	ld hl, wSimulatedJoypadStatesEnd
	ld de, RivalEntrance_RLEMovement
	call DecodeRLEList
	dec a
	ldh [hSimulatedJoypadStatesIndex], a
	call StartSimulatingJoypadStates
	ld a, SCRIPT_CHAMPIONSROOM_RIVAL_READY_TO_BATTLE
	ld [wChampionsRoomCurScript], a
	ret

RivalEntrance_RLEMovement:
	db PAD_UP, 1
	db PAD_RIGHT, 1
	db PAD_UP, 3
	db -1 ; end

; ============================================================
; ChampionsRoomRivalReadyToBattleScript
; Branches on wRunChampion (rolled by RollElite4AndChampion,
; custom_functions/final_sequence.asm) to set up the correct opponent, team
; roll and end-of-battle text before starting the Champion battle. All three
; build from party specs (party roster Phase 5, data/trainers/party_specs.asm,
; pools in data/trainers/PARTY_ROSTER.md "## Champions"): RIVAL3's five
; numbers and PROF_OAK's three each reach one record, so the roll below only
; has to stay in range; LANCE takes LANCE_CHAMPION_TEAM, his Champion record
; after the Elite Four Lance's twelve.
; ============================================================
ChampionsRoomRivalReadyToBattleScript:
	ldh a, [hSimulatedJoypadStatesIndex]
	and a
	ret nz
	call Delay3
	xor a
	ldh [hJoyIgnore], a
	ld a, [wRunChampion]
	cp LANCE
	jp z, .lance
	cp PROF_OAK
	jp z, .oak
	cp RED_CHAMPION ; Red, Green and Cynthia: wRunChampion never holds CYNTHIA,
	jp nc, .protagonist ; her wild-area class, so every class from here is one

.rival3
	ld a, TEXT_CHAMPIONSROOM_RIVAL
	ldh [hTextID], a
	call DisplayTextID
	call Delay3
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, RivalDefeatedText
	ld de, RivalVictoryText
	call SaveEndBattleTextPointers
	ld a, OPP_RIVAL3
	ld [wCurOpponent], a

	; 1-5, all one record (Rival3Specs); the ace is his starter, pinned there
	ld c, 5
	call Rangerandom
	inc a
	ld [wTrainerNo], a
	jp .startBattle

.lance
	ld a, TEXT_CHAMPIONSROOM_LANCE
	ldh [hTextID], a
	call DisplayTextID
	call Delay3
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, LanceDefeatedText
	ld de, LanceVictoryText
	call SaveEndBattleTextPointers
	ld a, OPP_LANCE
	ld [wCurOpponent], a
	; His own Champion record, after the Elite Four Lance's twelve (LanceSpecs).
	ld a, LANCE_CHAMPION_TEAM
	ld [wTrainerNo], a
	jr .startBattle

.oak
	ld a, TEXT_CHAMPIONSROOM_OAK_CHAMPION
	ldh [hTextID], a
	call DisplayTextID
	call Delay3
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, OakChampionDefeatedText
	ld de, OakChampionVictoryText
	call SaveEndBattleTextPointers
	ld a, OPP_PROF_OAK
	ld [wCurOpponent], a
	ld c, 3 ; NUM_PROF_OAK_TEAMS (party_specs.asm): 3 numbers, one record
	call Rangerandom
	inc a
	ld [wTrainerNo], a
	jr .startBattle

.protagonist
	ld a, TEXT_CHAMPIONSROOM_RIVAL ; his object; the text picks the speaker
	ldh [hTextID], a
	call DisplayTextID
	call Delay3
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld a, [wRunChampion]
	cp GREEN_CHAMPION
	jr z, .green
	cp CYNTHIA_CHAMPION
	jr z, .cynthia
	ld hl, RedChampionDefeatedText
	ld de, RedChampionVictoryText
	call SaveEndBattleTextPointers
	ld a, OPP_RED_CHAMPION
	jr .protagonistClass
.green
	ld hl, GreenChampionDefeatedText
	ld de, GreenChampionVictoryText
	call SaveEndBattleTextPointers
	ld a, OPP_GREEN_CHAMPION
	jr .protagonistClass
.cynthia
	ld hl, CynthiaChampionDefeatedText
	ld de, CynthiaChampionVictoryText
	call SaveEndBattleTextPointers
	ld a, OPP_CYNTHIA_CHAMPION
.protagonistClass
	ld [wCurOpponent], a
	ld a, 1 ; one record each
	ld [wTrainerNo], a

.startBattle
	ld a, 1
	ld [wIsTrainerBattle], a

	xor a
	ldh [hJoyHeld], a
	ld a, SCRIPT_CHAMPIONSROOM_RIVAL_DEFEATED
	ld [wChampionsRoomCurScript], a
	ret

; ============================================================
; ChampionsRoomRivalDefeatedScript
; PROF_OAK skips straight to SCRIPT_CHAMPIONSROOM_OAK_CHAMPION_CONGRATULATES
; (no separate arriving Oak to walk in - see the HANDOFF spec, decision:
; Oak congratulates in place, no arrival walk, no disappointed-with-rival
; beat). RIVAL3 and LANCE both continue into the unchanged 7-script Oak
; epilogue.
; ============================================================
ChampionsRoomRivalDefeatedScript:
	ldh a, [hIsInBattle]
	cp $ff
	jp z, ResetRivalScript
	rfarcall RunTimerFinish
    xor a
	ld [wIsTrainerBattle], a
	call UpdateSprites
	SetEvent EVENT_BEAT_CHAMPION_RIVAL
	farcall RogueAwardCredits4 ; 4 (was 3 until 2026-10-10)
	ld a, PAD_CTRL_PAD
	ldh [hJoyIgnore], a

	ld a, [wRunChampion]
	cp LANCE
	jr z, .lance
	cp PROF_OAK
	jr z, .oak
	cp RED_CHAMPION ; Red, Green, Cynthia: no story event, the story is over by then
	ld a, TEXT_CHAMPIONSROOM_RIVAL
	jr nc, .display
.rival3
	SetEvent EVENT_RIVAL_CHAMPION_DEFEATED
	ld a, TEXT_CHAMPIONSROOM_RIVAL
	jr .display
.lance
	SetEvent EVENT_LANCE_CHAMPION_DEFEATED
	ld a, TEXT_CHAMPIONSROOM_LANCE
	jr .display
.oak
; No after-battle speech for Oak: his congratulations straight after carries
; it (Trainer Revamp, "Oak rambles" - the flow was 4 + 5 + 3 boxes). The
; after-battle text id still serves a re-talk.
	SetEvent EVENT_OAK_CHAMPION_DEFEATED
	jr .freezeChampion
.display
	ldh [hTextID], a
	call ChampionsRoom_DisplayTextID_AllowABSelectStart
.freezeChampion
	call ChampionsRoomChampionSpriteIndex ; a = this run's champion object index; re-derived AFTER the display call, which clobbers everything
	ldh [hSpriteIndex], a
	call SetSpriteMovementBytesToFF

	ld a, [wRunChampion]
	cp PROF_OAK
	ld a, SCRIPT_CHAMPIONSROOM_OAK_CHAMPION_CONGRATULATES
	jr z, .scriptChosen
	ld a, SCRIPT_CHAMPIONSROOM_OAK_ARRIVES
.scriptChosen
	ld [wChampionsRoomCurScript], a
	ret

ChampionsRoomOakArrivesScript:
	farcall Music_Cities1AlternateTempo
	ld a, TEXT_CHAMPIONSROOM_OAK
	ldh [hTextID], a
	call ChampionsRoom_DisplayTextID_AllowABSelectStart
	ld a, CHAMPIONSROOM_OAK
	ldh [hSpriteIndex], a
	call SetSpriteMovementBytesToFF
	ld de, OakEntranceAfterVictoryMovement
	ld a, CHAMPIONSROOM_OAK
	ldh [hSpriteIndex], a
	call MoveSprite
	ld a, TOGGLE_CHAMPIONS_ROOM_OAK
	ld [wToggleableObjectIndex], a
	predef ShowObject
	ld a, SCRIPT_CHAMPIONSROOM_OAK_CONGRATULATES_PLAYER
	ld [wChampionsRoomCurScript], a
	ret

OakEntranceAfterVictoryMovement:
	db NPC_MOVEMENT_UP
	db NPC_MOVEMENT_UP
	db NPC_MOVEMENT_UP
	db NPC_MOVEMENT_UP
	db NPC_MOVEMENT_UP
	db -1 ; end

ChampionsRoomOakCongratulatesPlayerScript:
	ld a, [wStatusFlags5]
	bit BIT_SCRIPTED_NPC_MOVEMENT, a
	ret nz
	ld a, PLAYER_DIR_LEFT
	ld [wPlayerMovingDirection], a
	; The champion who actually fought, not a hard-coded CHAMPIONSROOM_RIVAL:
	; on a Lance run that turned the HIDDEN Blue and left Lance facing down.
	call ChampionsRoomChampionSpriteIndex
	ldh [hSpriteIndex], a
	ld a, SPRITE_FACING_LEFT
	ldh [hSpriteFacingDirection], a
	call SetSpriteFacingDirectionAndDelay
	ld a, CHAMPIONSROOM_OAK
	ldh [hSpriteIndex], a
	xor a ; SPRITE_FACING_DOWN
	ldh [hSpriteFacingDirection], a
	call SetSpriteFacingDirectionAndDelay
	ld a, TEXT_CHAMPIONSROOM_OAK_CONGRATULATES_PLAYER
	ldh [hTextID], a
	call ChampionsRoom_DisplayTextID_AllowABSelectStart
	ld a, SCRIPT_CHAMPIONSROOM_OAK_DISAPPOINTED_WITH_RIVAL
	ld [wChampionsRoomCurScript], a
	ret

; RIVAL3: Oak is disappointed with the rival. LANCE: full epilogue, same beat,
; rewritten for the player instead (HANDOFF spec). It names no Champion, so Red
; and Green use it too. PROF_OAK never reaches this state.
; Only the rival beat turns Oak right toward the Champion's tile: the Lance
; text is addressed to the player, so Oak keeps facing down from the
; congratulations beat instead of turning to Lance.
ChampionsRoomOakDisappointedWithRivalScript:
	ld a, [wRunChampion]
	cp RIVAL3
	ld a, TEXT_CHAMPIONSROOM_OAK_DISAPPOINTED_WITH_LANCE
	jr nz, .textChosen
	ld a, CHAMPIONSROOM_OAK
	ldh [hSpriteIndex], a
	ld a, SPRITE_FACING_RIGHT
	ldh [hSpriteFacingDirection], a
	call SetSpriteFacingDirectionAndDelay
	ld a, TEXT_CHAMPIONSROOM_OAK_DISAPPOINTED_WITH_RIVAL
.textChosen
	ldh [hTextID], a
	call ChampionsRoom_DisplayTextID_AllowABSelectStart
	ld a, SCRIPT_CHAMPIONSROOM_OAK_COME_WITH_ME
	ld [wChampionsRoomCurScript], a
	ret

; PROF_OAK only: Oak congratulates the player in place (he is already on
; screen as the defeated Champion), then joins the same COME_WITH_ME tail
; every other Champion uses.
ChampionsRoomOakChampionCongratulatesScript:
	ld a, TEXT_CHAMPIONSROOM_OAK_CHAMPION_CONGRATULATES
	ldh [hTextID], a
	call ChampionsRoom_DisplayTextID_AllowABSelectStart
	ld a, SCRIPT_CHAMPIONSROOM_OAK_COME_WITH_ME
	ld [wChampionsRoomCurScript], a
	ret

ChampionsRoomOakComeWithMeScript:
	call ChampionsRoomOakExitSpriteAndToggle ; b = sprite, c = toggle
	ld a, b
	ldh [hSpriteIndex], a
	xor a ; SPRITE_FACING_DOWN
	ldh [hSpriteFacingDirection], a
	call SetSpriteFacingDirectionAndDelay
; Oak-as-Champion already said "Come with me!" at the end of his
; congratulations, so he only turns and walks.
	ld a, [wRunChampion]
	cp PROF_OAK
	jr z, .walk
	ld a, TEXT_CHAMPIONSROOM_OAK_COME_WITH_ME
	ldh [hTextID], a
	call ChampionsRoom_DisplayTextID_AllowABSelectStart
.walk
	call ChampionsRoomOakExitSpriteAndToggle ; re-derive: the calls above clobber b/c
	ld de, OakExitChampionsRoomMovement
	ld a, b
	ldh [hSpriteIndex], a
	call MoveSprite
	ld a, SCRIPT_CHAMPIONSROOM_OAK_EXITS
	ld [wChampionsRoomCurScript], a
	ret

; UP x2 reaches a north warp (3,0 or 4,0) from either Oak's post-arrival rest
; tile (3,2) or Oak-as-champion's tile (4,2 - the rival's own tile), so one
; table serves both paths.
OakExitChampionsRoomMovement:
	db NPC_MOVEMENT_UP
	db NPC_MOVEMENT_UP
	db -1 ; end

ChampionsRoomOakExitsScript:
	ld a, [wStatusFlags5]
	bit BIT_SCRIPTED_NPC_MOVEMENT, a
	ret nz
	call ChampionsRoomOakExitSpriteAndToggle ; c = toggle to hide
	ld a, c
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, SCRIPT_CHAMPIONSROOM_PLAYER_FOLLOWS_OAK
	ld [wChampionsRoomCurScript], a
	ret

ChampionsRoomPlayerFollowsOakScript:
	ld a, PAD_BUTTONS | PAD_CTRL_PAD
	ldh [hJoyIgnore], a
	ld hl, wSimulatedJoypadStatesEnd
	ld de, WalkToHallOfFame_RLEMovement
	call DecodeRLEList
	dec a
	ldh [hSimulatedJoypadStatesIndex], a
	call StartSimulatingJoypadStates
	ld a, SCRIPT_CHAMPIONSROOM_CLEANUP_SCRIPT
	ld [wChampionsRoomCurScript], a
	ret

WalkToHallOfFame_RLEMovement:
	db PAD_UP, 4
	db PAD_LEFT, 1
	db -1 ; end

ChampionsRoomCleanupScript:
	ldh a, [hSimulatedJoypadStatesIndex]
	and a
	ret nz
	xor a
	ldh [hJoyIgnore], a
	ld a, SCRIPT_CHAMPIONSROOM_DEFAULT
	ld [wChampionsRoomCurScript], a
	ret

ChampionsRoom_DisplayTextID_AllowABSelectStart:
	ld a, PAD_CTRL_PAD
	ldh [hJoyIgnore], a
	call DisplayTextID
	ld a, PAD_BUTTONS | PAD_CTRL_PAD
	ldh [hJoyIgnore], a
	ret

ChampionsRoom_TextPointers:
	def_text_pointers
	dw_const ChampionsRoomRivalText,                    TEXT_CHAMPIONSROOM_RIVAL
	dw_const ChampionsRoomOakText,                      TEXT_CHAMPIONSROOM_OAK
	dw_const ChampionsRoomLanceText,                    TEXT_CHAMPIONSROOM_LANCE
	dw_const ChampionsRoomOakChampionText,              TEXT_CHAMPIONSROOM_OAK_CHAMPION
	dw_const ChampionsRoomOakCongratulatesPlayerText,   TEXT_CHAMPIONSROOM_OAK_CONGRATULATES_PLAYER
	dw_const ChampionsRoomOakDisappointedWithRivalText, TEXT_CHAMPIONSROOM_OAK_DISAPPOINTED_WITH_RIVAL
	dw_const ChampionsRoomOakDisappointedWithLanceText, TEXT_CHAMPIONSROOM_OAK_DISAPPOINTED_WITH_LANCE
	dw_const ChampionsRoomOakChampionCongratulatesText, TEXT_CHAMPIONSROOM_OAK_CHAMPION_CONGRATULATES
	dw_const ChampionsRoomOakComeWithMeText,            TEXT_CHAMPIONSROOM_OAK_COME_WITH_ME

; The Rival, or Red, Green or Cynthia standing in his object. No Rival line may
; reach the other three: each has its own branch.
ChampionsRoomRivalText:
	text_asm
	ld a, [wRunChampion]
	cp RED_CHAMPION
	jr z, .red
	cp GREEN_CHAMPION
	jr z, .green
	cp CYNTHIA_CHAMPION
	jr z, .cynthia
	CheckEvent EVENT_BEAT_CHAMPION_RIVAL
	ld hl, .IntroText
	jr z, .printText
	ld hl, ChampionsRoomRivalAfterBattleText
.printText
	call PrintText
	jp TextScriptEnd
.red
	CheckEvent EVENT_BEAT_CHAMPION_RIVAL
	ld hl, .RedIntroText
	jr z, .printText
	ld hl, .RedAfterBattleText
	jr .printText
.green
	CheckEvent EVENT_BEAT_CHAMPION_RIVAL
	ld hl, .GreenIntroText
	jr z, .printText
	ld hl, .GreenAfterBattleText
	jr .printText
.cynthia
	CheckEvent EVENT_BEAT_CHAMPION_RIVAL
	ld hl, .CynthiaIntroText
	jr z, .printText
	ld hl, .CynthiaAfterBattleText
	jr .printText

.IntroText:
	text_far _ChampionsRoomRivalIntroText
	text_end

.RedIntroText:
	text_far _RedChampionIntroText
	text_end

.RedAfterBattleText:
	text_far _RedChampionAfterBattleText
	text_end

.GreenIntroText:
	text_far _GreenChampionIntroText
	text_end

.GreenAfterBattleText:
	text_far _GreenChampionAfterBattleText
	text_end

.CynthiaIntroText:
	text_far _CynthiaChampionIntroText
	text_end

.CynthiaAfterBattleText:
	text_far _CynthiaChampionAfterBattleText
	text_end

RedChampionDefeatedText:
	text_far _RedChampionDefeatedText
	text_end

RedChampionVictoryText:
	text_far _RedChampionVictoryText
	text_end

GreenChampionDefeatedText:
	text_far _GreenChampionDefeatedText
	text_end

GreenChampionVictoryText:
	text_far _GreenChampionVictoryText
	text_end

CynthiaChampionDefeatedText:
	text_far _CynthiaChampionDefeatedText
	text_end

CynthiaChampionVictoryText:
	text_far _CynthiaChampionVictoryText
	text_end

RivalDefeatedText:
	text_far _RivalDefeatedText
	text_end

RivalVictoryText:
	text_far _RivalVictoryText
	text_end

ChampionsRoomRivalAfterBattleText:
	text_far _ChampionsRoomRivalAfterBattleText
	text_end

ChampionsRoomOakText:
	text_far _ChampionsRoomOakText
	text_end

; Lance-as-Champion. Same before/after-battle shape as ChampionsRoomRivalText.
ChampionsRoomLanceText:
	text_asm
	CheckEvent EVENT_BEAT_CHAMPION_RIVAL
	ld hl, .IntroText
	jr z, .printText
	ld hl, ChampionsRoomLanceAfterBattleText
.printText
	call PrintText
	jp TextScriptEnd

.IntroText:
	text_far _ChampionsRoomLanceIntroText
	text_end

LanceDefeatedText:
	text_far _LanceDefeatedText
	text_end

LanceVictoryText:
	text_far _LanceVictoryText
	text_end

ChampionsRoomLanceAfterBattleText:
	text_far _ChampionsRoomLanceAfterBattleText
	text_end

; Oak-as-Champion. Same before/after-battle shape as ChampionsRoomRivalText.
ChampionsRoomOakChampionText:
	text_asm
	CheckEvent EVENT_BEAT_CHAMPION_RIVAL
	ld hl, .IntroText
	jr z, .printText
	call ChampionsRoomGetStarterName
	ld hl, ChampionsRoomOakChampionAfterBattleText
.printText
	call PrintText
	jp TextScriptEnd

.IntroText:
	text_far _ChampionsRoomOakChampionIntroText
	text_end

OakChampionDefeatedText:
	text_far _OakChampionDefeatedText
	text_end

OakChampionVictoryText:
	text_far _OakChampionVictoryText
	text_end

ChampionsRoomOakChampionAfterBattleText:
	text_far _ChampionsRoomOakChampionAfterBattleText
	text_end

ChampionsRoomOakCongratulatesPlayerText:
	text_asm
	call ChampionsRoomGetStarterName
	ld hl, .Text
	call PrintText
	jp TextScriptEnd

.Text:
	text_far _ChampionsRoomOakCongratulatesPlayerText
	text_end

ChampionsRoomOakDisappointedWithRivalText:
	text_far _ChampionsRoomOakDisappointedWithRivalText
	text_end

ChampionsRoomOakDisappointedWithLanceText:
	text_far _ChampionsRoomOakDisappointedWithLanceText
	text_end

ChampionsRoomOakChampionCongratulatesText:
	text_asm
	call ChampionsRoomGetStarterName
	ld hl, .Text
	call PrintText
	jp TextScriptEnd

.Text:
	text_far _ChampionsRoomOakChampionCongratulatesText
	text_end

ChampionsRoomGetStarterName:
	ld a, [wPlayerStarter]
	ld [wNamedObjectIndex], a
	ld [wFormContextSpecies], a ; name the starter as its form
	ld a, [wPlayerStarterForm]
	ld [wFormContextForm], a
	jp GetMonName

ChampionsRoomOakComeWithMeText:
	text_far _ChampionsRoomOakComeWithMeText
	text_end
