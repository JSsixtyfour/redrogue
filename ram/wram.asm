SECTION "Audio RAM", WRAM0

; Crystal audio engine state (pokered-crysaudio 9753183a, ram/wram.asm "Audio RAM").
; Field order is the donor's; its four unused `ds` pads (1 + 1 + 5 + 1 B) are removed
; (CRYSTAL_AUDIO_PHASE0_CHECKPOINT_2026-10-28.md 5a/5e). No engine code walks a pointer
; across them, and the MusicEE jump-condition index is masked to the four music channels.
; Channels 5-8 live in "Audio SFX Channels" below: unsaved, unlike the donor (5b).

; nonzero if playing
wMusicPlaying:: db

wAudio::
wChannel1:: channel_struct wChannel1
wChannel2:: channel_struct wChannel2
wChannel3:: channel_struct wChannel3
wChannel4:: channel_struct wChannel4

wCurTrackDuty:: db
wCurTrackVolumeEnvelope:: db
wCurTrackFrequency:: dw
wUnusedBCDNumber:: db ; BCD value, dummied out
wCurNoteDuration:: db ; used in MusicE0 and LoadNote

wCurMusicByte:: db
wCurChannel:: db
wVolume::
; corresponds to rAUDVOL
; Channel control / ON-OFF / Volume (R/W)
;   bit 7 - Vin->SO2 ON/OFF
;   bit 6-4 - SO2 output level (volume) (# 0-7)
;   bit 3 - Vin->SO1 ON/OFF
;   bit 2-0 - SO1 output level (volume) (# 0-7)
	db
wSoundOutput::
; corresponds to rAUDTERM
; bit 4-7: ch1-4 so2 on/off
; bit 0-3: ch1-4 so1 on/off
	db
wPitchSweep::
; corresponds to rAUD1SWEEP
; bit 7:   unused
; bit 4-6: sweep time
; bit 3:   sweep direction
; but 0-2: sweep shift
	db

wMusicID:: dw
wMusicBank:: db
wNoiseSampleAddress:: dw
wNoiseSampleDelay:: db
wMusicNoiseSampleSet:: db
wSFXNoiseSampleSet:: db

wLowHealthAlarm::
; bit 7: on/off
; bit 4: pitch
; bit 0-3: counter
	db

wMusicFade::
; fades volume over x frames
; bit 7: fade in/out
; bit 0-5: number of frames for each volume level
; $00 = none (default)
	db
wMusicFadeCount:: db
wMusicFadeID:: dw

wCryPitch:: dw
wCryLength:: dw

wLastVolume:: db
wUnusedMusicF9Flag:: db

wSFXPriority::
; if nonzero, turn off music when playing sfx
	db

wChannel1JumpCondition:: db
wChannel2JumpCondition:: db
wChannel3JumpCondition:: db
wChannel4JumpCondition:: db

wStereoPanningMask:: db

wCryTracks::
; plays only in left or right track depending on what side the monster is on
; both tracks active outside of battle
	db

wSFXDuration:: db
wCurSFX::
; id of sfx currently playing
	db

wSFXDontWait:: ds 1

wAudioEnd::

	; Red Rogue tenants of this pinned silo (unchanged from before the port; WRAM_BIBLE §D4).
	; Pocket-list builder scratch, relocated OUT of the enemy/wild UNION (bottom of
	; this file) so it can never overlap wGrassRate. Free WRAM0 tail padding
	; (WRAM_BIBLE §D4). 3 named bytes + ds 10 = 13 bytes total, so all following
	; addresses are unchanged.
	wPocketListWritePtr:: dw   ; scratch write-pointer for pocket list builders
	wPocketListCount::    db   ; scratch iteration counter for pocket list builders

	; Low-HP alarm tone-pair counter (Shin Red import Phase 2.10, WRAM_BIBLE.md
	; §D4 lever). Bit 7 = alarm active, bits 0-6 = tone-pairs remaining before
	; Music_DoLowHealthAlarm force-disables itself. Battle-transient scratch,
	; not saved, so this unsaved/non-union pad is the correct (and cheapest)
	; home for it - do NOT use the wMiscBattleData ds 13 pad a few hundred
	; lines below, that span is reserved for AI_OVERHAUL_PLAN.md.
	wLowHealthTonePairs:: db

	; EXP bar persistent state (Shin Red import Phase 9.1). Battle-transient and
	; unsaved, which is exactly what this pad is for (WRAM_BIBLE.md §D4). The 9
	; bytes of arithmetic scratch that go with these two live in the separate
	; unsaved gap after wMiscFlags - see there.
	wEXPBarPixelLength::  db ; 0-64, pixels of bar currently drawn
	wEXPBarKeepFullFlag:: db ; bit 0: force the next CalcEXPBarPixelLength to 64

	; Debug/test AI skill-tier override (AI_OVERHAUL_PLAN.md Phase 1).
	; 0 = resolve the tier normally from wBattleCount; otherwise tier+1, so 1
	; forces T0 and 4 forces T3. Deliberately lives HERE and not in the
	; wMiscBattleData AI block, because that span is zeroed at battle start and
	; this has to be set beforehand. Allocated in every build (not _DEBUG-gated)
	; so the release and debug WRAM layouts stay identical and the .sym files
	; agree - the PyBoy harness writes this by symbol name.
	wAIDebugTierOverride:: db

	; Transient CalcStats flags for bridge derived-stat effects. Effect IDs are
	; used as bit positions so compatible effects can be applied together. This claims one byte
	; from the existing unsaved WRAM0 tail padding, so no later address or save
	; layout moves. Cleared automatically by _CalcStats after every calculation.
	wBridgeCalcEffectFlags:: db

	; RogueBuildParty's pre-rolled ace (banded gym leaders, 2026-09-29): the last
	; slot's pool is drawn BEFORE the other slots so NO_DUPES can steer the
	; fodder away from it, then built last. 0 = none this build. The form byte is
	; the pool entry's form SPEC (POOL_FORM_KEEP intact). Written and read inside
	; one RogueBuildParty call; taken from this pad so no address moves.
	wPartyGenAceSpecies:: db
	wPartyGenAceForm::    db

	; FOLLOWUPS #48 (2026-09-30): checksums of the inputs behind the AI's
	; one-decision caches, so TrainerAI can keep them across the player's move
	; (AIRevalidateDecisionCaches): the player's damage to us, our HP excluded
	; (AIThreatStateKey), and ours to the player (AIEstimateStateKey, 8-bit).
	; Garbage at power-on is harmless: the caches they guard are battle-zeroed,
	; so a false match only keeps "empty". Takes this pad's last 3 bytes, so no
	; address moves.
	wAIThreatStateKey::   dw
	wAIEstimateStateKey:: db


SECTION "Sprite State Data", WRAM0

wSpriteDataStart::

; data for all sprites on the current map
; holds info for 16 sprites with $10 bytes each
wSpriteStateData1::
; struct fields:
; - 0: picture ID (fixed, loaded at map init)
; - 1: movement status (0: uninitialized, 1: ready, 2: delayed, 3: moving)
; - 2: sprite image index (changed on update, $ff if off screen, includes facing direction, progress in walking animation and a sprite-specific offset)
; - 3: Y screen position delta (-1,0 or 1; added to Y pixels on each walking animation update)
; - 4: Y screen position (in pixels, always 4 pixels above grid which makes sprites appear to be in the center of a tile)
; - 5: X screen position delta (-1,0 or 1; added to field X pixels on each walking animation update)
; - 6: X screen position (in pixels, snaps to grid if not currently walking)
; - 7: intra-animation-frame counter (counting upwards to 4 until animation frame counter is incremented)
; - 8: animation frame counter (increased every 4 updates, hold four states (totalling to 16 walking frames)
; - 9: facing direction ($0: down, $4: up, $8: left, $c: right)
; - A: adjusted Y coordinate
; - B: adjusted X coordinate
; - C: direction of collision
; - D
; - E
; - F
wSpritePlayerStateData1::  spritestatedata1 wSpritePlayerStateData1 ; player is struct 0
; wSprite01StateData1 - wSprite15StateData1
FOR n, 1, NUM_SPRITESTATEDATA_STRUCTS
wSprite{02d:n}StateData1:: spritestatedata1 wSprite{02d:n}StateData1
ENDR

; more data for all sprites on the current map
; holds info for 16 sprites with $10 bytes each
wSpriteStateData2::
; struct fields:
; - 0: walk animation counter (counting from $10 backwards when moving)
; - 1:
; - 2: Y displacement (initialized at 8, supposed to keep moving sprites from moving too far, but bugged)
; - 3: X displacement (initialized at 8, supposed to keep moving sprites from moving too far, but bugged)
; - 4: Y position (in 2x2 tile grid steps, topmost 2x2 tile has value 4)
; - 5: X position (in 2x2 tile grid steps, leftmost 2x2 tile has value 4)
; - 6: movement byte 1 (determines whether a sprite can move, $ff:not moving, $fe:random movements, others unknown)
; - 7: (?) (set to $80 when in grass, else $0; may be used to draw grass above the sprite)
; - 8: delay until next movement (counted downwards, movement status is set to ready if reached 0)
; - 9: original facing direction (backed up by DisplayTextIDInit, restored by CloseTextDisplay)
; - A
; - B
; - C
; - D: picture ID
; - E: sprite image base offset (in video ram, player always has value 1, used to compute sprite image index)
; - F
wSpritePlayerStateData2::  spritestatedata2 wSpritePlayerStateData2 ; player is struct 0
; wSprite01StateData2 - wSprite15StateData2
FOR n, 1, NUM_SPRITESTATEDATA_STRUCTS
wSprite{02d:n}StateData2:: spritestatedata2 wSprite{02d:n}StateData2
ENDR

; The high byte of a pointer to anywhere within wSpriteStateData1 can be incremented
; to reach within wSpriteStateData2, and vice-versa for decrementing.
ASSERT HIGH(wSpriteStateData1) + 1 == HIGH(wSpriteStateData2)
ASSERT LOW(wSpriteStateData1) == 0 && LOW(wSpriteStateData2) == 0

wSpriteDataEnd::


SECTION "OAM Buffer", WRAM0

; buffer for OAM data. Copied to OAM by DMA
wShadowOAM::
; wShadowOAMSprite00 - wShadowOAMSprite39
FOR n, OAM_COUNT
wShadowOAMSprite{02d:n}:: sprite_oam_struct wShadowOAMSprite{02d:n}
ENDR
wShadowOAMEnd::


SECTION "Tilemap", WRAM0

; buffer for tiles that are visible on screen (20 columns by 18 rows)
wTileMap:: ds SCREEN_AREA

; This union spans 480 bytes.
UNION
; buffer for temporarily saving and restoring current screen's tiles
; (e.g. if menus are drawn on top)
wTileMapBackup:: ds SCREEN_AREA

NEXTU
; buffer for the blocks surrounding the player (6 columns by 5 rows of 4x4-tile blocks)
wSurroundingTiles:: ds SURROUNDING_WIDTH * SURROUNDING_HEIGHT

NEXTU
; buffer for temporarily saving and restoring shadow OAM
wShadowOAMBackup::
; wShadowOAMBackupSprite00 - wShadowOAMBackupSprite39
FOR n, OAM_COUNT
wShadowOAMBackupSprite{02d:n}:: sprite_oam_struct wShadowOAMBackupSprite{02d:n}
ENDR
wShadowOAMBackupEnd::

NEXTU
; list of indexes to patch with SERIAL_NO_DATA_BYTE after transfer
wSerialPartyMonsPatchList:: ;ds 200



; list of indexes to patch with SERIAL_NO_DATA_BYTE after transfer
wSerialEnemyMonsPatchList:: ;ds 200
ENDU


SECTION "Overworld Map", WRAM0

UNION
wOverworldMap:: ds 1300
wOverworldMapEnd::

NEXTU
wTempPic:: ds PIC_SIZE tiles
ENDU


SECTION "WRAM", WRAM0

; the tiles of the row or column to be redrawn by RedrawRowOrColumn
wRedrawRowOrColumnSrcTiles:: ds SCREEN_WIDTH * 2

; coordinates of the position of the cursor for the top menu item (id 0)
wTopMenuItemY:: db
wTopMenuItemX:: db

; the tile that was behind the menu cursor's current location
wTileBehindCursor:: db

; id of the bottom menu item
wMaxMenuItem:: db

; bit mask of keys that the menu will respond to
wMenuWatchedKeys:: db

; id of previously selected menu item
wLastMenuItem:: db

; It is mainly used by the party menu to remember the cursor position while the
; menu isn't active.
; It is also used to remember the cursor position of mon lists (for the
; withdraw/deposit/release actions) in Bill's PC so that it doesn't get lost
; when you choose a mon from the list and a sub-menu is shown. It's reset when
; you return to the main Bill's PC menu.
wPartyAndBillsPCSavedMenuItem:: db

; It is used by the bag list to remember the cursor position while the menu
; isn't active.
wBagSavedMenuItem:: db

; It is used by the start menu to remember the cursor position while the menu
; isn't active.
; The battle menu uses it so that the cursor position doesn't get lost when
; a sub-menu is shown. It's reset at the start of each battle.
wBattleAndStartSavedMenuItem:: db

wPlayerMoveListIndex:: db

; index in party of currently battling mon
wPlayerMonNumber:: db

; the address of the menu cursor's current location within wTileMap
wMenuCursorLocation:: dw

; Unsaved. Set only across the start-menu bag's build and blocking list call.
wFieldBagListActive:: db
; Unsaved. RUN_CH_TURN_LIMIT's turns left this battle, counting down from
; 6 + round (WitchInitTurnLimit); the drain starts at 0. Its own byte because
; the witch's limit/count pair shares a UNION with her other challenges, and a
; run challenge can be on at the same time as any of them.
wRunTurnsLeft:: db

; how many times should HandleMenuInput poll the joypad state before it returns?
wMenuJoypadPollCount:: db

; id of menu item selected for swapping (counts from 1) (0 means that no menu item has been selected for swapping)
wMenuItemToSwap:: db

; offset of the current top menu item from the beginning of the list
; keeps track of what section of the list is on screen
wListScrollOffset:: db

; If non-zero, then when wrapping is disabled and the player tries to go past
; the top or bottom of the menu, return from HandleMenuInput. This is useful for
; menus that have too many items to display at once on the screen because it
; allows the caller to scroll the entire menu up or down when this happens.
wMenuWatchMovingOutOfBounds:: db

wTradeCenterPointerTableIndex:: db

; Phase 4b: which base palette set the enhanced-colour engine reads its 8 BG
; registers from, resolved ONCE per palette command by
; ResolveEnhancedBasePalSet (custom_functions/func_enhancedcolor.asm) and read
; 64 times per rebuild by that file's .ReadMasterPals. It is an index into
; EnhBasePalSetPointers, never a pointer, so a garbage value cannot produce a
; garbage pointer - the resolver range-checks before it ever gets here.
;
; PLACED IN THE EXISTING ANONYMOUS `ds 1` PADDING SLOT that sat here, never
; appended: appending would shift every later WRAM0 address and drift the smoke
; suite's seeded RNG for a byte that is pure derived state. Unsaved (line 302 is
; well below wMainDataStart at ~2054), which is correct - it is recomputed on
; every SetPal_Overworld, so it must not participate in save/load at all.
wEnhBasePalSet:: db

; destination pointer for text output
; this variable is written to, but is never read from
wTextDest:: dw

UNION
; the received menu selection is stored twice
wLinkMenuSelectionReceiveBuffer:: dw
	ds 3
; the menu selection byte is stored twice before sending
wLinkMenuSelectionSendBuffer:: dw
	ds 3
wEnteringCableClub::
wLinkTimeoutCounter:: db

NEXTU
; temporary nybble used by Serial_ExchangeNybble
wSerialExchangeNybbleTempReceiveData::
; the final received nybble is stored here by Serial_SyncAndExchangeNybble
wSerialSyncAndExchangeNybbleReceiveData:: ;db
; the final received nybble is stored here by Serial_ExchangeNybble
wSerialExchangeNybbleReceiveData:: ;db
	;ds 3
; this nybble is sent when using Serial_SyncAndExchangeNybble or Serial_ExchangeNybble
wSerialExchangeNybbleSendData:: ;db
;	ds 4
wUnknownSerialCounter:: ;dw
ENDU

; $00 = player mons
; $01 = enemy mons
wWhichTradeMonSelectionMenu::
; 0 = player's party
; 1 = enemy party
; 2 = current box
; 3 = daycare
; 4 = in-battle mon
;
; AddPartyMon uses it slightly differently.
; If the lower nybble is 0, the mon is added to the player's party, else the enemy's.
; If the entire value is 0, then the player is allowed to name the mon.
wMonDataLocation:: db

; set to 1 if you can go from the bottom to the top or top to bottom of a menu
; set to 0 if you can't go past the top or bottom of the menu
wMenuWrappingEnabled:: db

; whether to check for 180-degree turn (0 = don't, 1 = do)
wCheckFor180DegreeTurn:: db

	ds 1

wToggleableObjectIndex:: db

wPredefID:: db
wPredefHL:: dw
wPredefDE:: dw
wPredefBC:: dw

wTrainerHeaderFlagBit:: db

	ds 1

; which NPC movement script pointer is being used
; 0 if an NPC movement script is not running
wNPCMovementScriptPointerTableNum:: db

; ROM bank of current NPC movement script
wNPCMovementScriptBank:: db

	ds 2

; This union spans 180 bytes.
UNION
wVermilionDockTileMapBuffer:: ds 5 * TILEMAP_WIDTH + SCREEN_WIDTH
wVermilionDockTileMapBufferEnd::

NEXTU
wOaksAideRewardItemName:: ds ITEM_NAME_LENGTH

NEXTU
wElevatorWarpMaps:: ds 11 * 2

NEXTU
; List of bag items that has been filtered to a certain type of items,
; such as drinks or fossils.
wFilteredBagItems:: ds 4

NEXTU
; Saved copy of OAM for the first frame of the animation to make it easy to
; flip back from the second frame.
wMonPartySpritesSavedOAM:: ds OBJ_SIZE * 4 * PARTY_LENGTH

NEXTU
wTrainerCardBlkPacket:: ds $40

NEXTU
wHallOfFame:: ds HOF_TEAM

NEXTU

wTileMapBackup3:: ; partial tilemap backup for saving a portion of the screen's contents.
ds 160 

NEXTU
wNPCMovementDirections:: ds 180

NEXTU
; 16-bit big-endian collection totals (base + forms), written by
; DexCountCollection (dex_forms.asm) for Oak's rating, the Hall of Fame and the
; Continue/save screens; printed straight away. 2026-11-03: widened from db.
; This member is far below the union's 180-byte maximum: Actual 0 B.
wDexRatingNumMonsSeen:: dw
wDexRatingNumMonsOwned:: dw
wDexRatingText:: db

NEXTU
; If a random number greater than this value is generated, then the player is
; allowed to have three 7 symbols or bar symbols line up.
; So, this value is actually the chance of NOT entering that mode.
; If the slot is lucky, it equals 250, giving a 5/256 (~2%) chance.
; Otherwise, it equals 253, giving a 2/256 (~0.8%) chance.
wSlotMachineSevenAndBarModeChance:: db
	ds 2
; ROM back to return to when the player is done with the slot machine
wSlotMachineSavedROMBank:: db
;ds 166
; removed ds stack here for move relearner
; Move Buffer stuff for Mateo's code
wTextBoxBuffer::
wMoveBuffer::
wRelearnableMoves::
	ds 164
; Current static data needs at most 14 bytes: count, 12 relearnable moves, and
; the $ff terminator. Keep a compile-time floor so future layout edits cannot
; silently shrink the shared list buffer below the proven requirement.
ASSERT wLuckySlotHiddenEventIndex - wMoveBuffer >= 14
; Try not to use this stack. 
; A good amount of space is needed to store data for the move relearner.
; If it's like, 2, it'll lag like crazy and show garbage from elsewhere
wLuckySlotHiddenEventIndex:: db

NEXTU
; values between 0-6. Shake screen horizontally, shake screen vertically, blink Pokemon...
wAnimationType:: db
	ds 29
wAnimPalette:: db

NEXTU
	ds 60
; temporary buffer when swapping party mon data
wSwitchPartyMonTempBuffer:: ds PARTYMON_STRUCT_LENGTH

NEXTU
	ds 120
; this is the end of the joypad states
; the list starts above this address and extends downwards in memory until here
; overloaded with below labels
wSimulatedJoypadStatesEnd::

NEXTU
wUnusedFlag::
wBoostExpByExpAll:: db

	ds 59

wNPCMovementDirections2:: ds 10
; used in Pallet Town scripted movement
wNumStepsToTake:: db

	ds 48

wRLEByteCount:: db

wParentMenuItem::
; 0 = not added
; 1 = added
wAddedToParty::
; 1 flag for each party member indicating whether it can evolve
; The purpose of these flags is to track which mons levelled up during the
; current battle at the end of the battle when evolution occurs.
; Other methods of evolution simply set it by calling TryEvolvingMon.
; FOLLOWUPS #49 CLOSED: InitBattleVariables deliberately retains its established
; 210-byte clear from here ($CCD0-$CDA1 in the 2026-10-14 build). The end label
; below is in a DIFFERENT UNION branch; its negative difference wraps to $D2.
; State anywhere in that swept span must tolerate battle-start zeroing.
; Do not narrow the clear or relocate its end label as a cleanup. See the
; accepted-behavior note in WRAM_BIBLE.md and FOLLOWUPS.md #49.
wMiscBattleData::
wCanEvolveFlags:: db

wForceEvolution:: db

; if [wAILayer2Encouragement] != 1, the second AI layer is not applied
wAILayer2Encouragement:: db

; CHALLENGE_SAME_MOVE_PENALTY: the move the player's mon used on its previous
; turn, and which party slot used it. Carved from this block's spare ds 1, so
; it costs ZERO WRAM0 (which has exactly 1 free byte - see WRAM_BIBLE.md).
; Battle-scoped: inside wMiscBattleData..wMiscBattleDataEnd, which
; InitBattleVariables bulk-zeroes at battle start, so both correctly read
; "nothing used yet" every battle without any explicit init.
; The slot is stored alongside the move so that switching mons breaks the
; streak: wPlayerUsedMove alone would let a fresh mon inherit the outgoing
; mon's last move and take the penalty on its first turn.
wWitchPrevPlayerMove:: db

; current HP of player and enemy substitutes
wPlayerSubstituteHP:: db
wEnemySubstituteHP:: db

; used for TestBattle (unused in non-debug builds)
wTestBattlePlayerSelectedMove:: db

; Temporary current-action state: 0=no move, 1=new move, 2=repeat.
wBridgeRepeatState:: db

; 0=regular, 1=mimic, 2=above message box (relearn, heal pp..)
wMoveMenuType:: db

wPlayerSelectedMove:: db
wEnemySelectedMove:: db

wLinkBattleRandomNumberListIndex:: db

; number of times remaining that AI action can occur
wAICount:: db

; Output of the AI damage/KO simulator (Phase 3). Carved from this block's
; in-branch ds 2 so it lands inside the span InitBattleVariables zeroes.
wAIDamageEstimate:: dw

wEnemyMoveListIndex:: db

; The enemy mon's HP when it was switched in or when the current player mon
; was switched in, which was more recent.
; It's used to determine the message to print when switching out the player mon.
wLastSwitchInEnemyMonHP:: dw

; total amount of money made using Pay Day during the current battle
wTotalPayDayMoney:: ds 3

wSafariEscapeFactor:: db
wSafariBaitFactor:: db

	ds 1

wTransformedEnemyMonOriginalDVs:: dw

wMonIsDisobedient:: db

wPlayerDisabledMoveNumber:: db
wEnemyDisabledMoveNumber:: db

; When running in the scope of HandlePlayerMonFainted, it equals 1.
; When running in the scope of HandleEnemyMonFainted, it equals 0.
wInHandlePlayerMonFainted:: db

wPlayerUsedMove:: db
wEnemyUsedMove:: db

wEnemyMonMinimized:: db

wMoveDidntMiss:: db

; flags that indicate which party members have fought the current enemy mon
wPartyFoughtCurrentEnemyFlags:: flag_array PARTY_LENGTH

; Whether the low health alarm has been disabled due to the player winning the
; battle.
wLowHealthAlarmDisabled:: db

wPlayerMonMinimized:: db

; --- Trainer AI battle state (AI_OVERHAUL_PLAN.md) ---
; Carved out of this block's reserved ds 13 pad. Everything here is
; battle-scoped: wMiscBattleData..wMiscBattleDataEnd is bulk-zeroed at battle
; start by InitBattleVariables and is NOT saved, so these cost zero WRAM0 and
; are initialised for free every battle.
;
; wAITier holds tier+1, so the zeroing above naturally reads as "unresolved"
; and AIGetTier resolves lazily on first use. That removes any dependency on
; call ordering during battle init.
wAITier:: db            ; 0 = unresolved, else resolved tier + 1
wAILastMovePower:: db   ; power of the enemy's previous move (anti-spam)
wAILastMoveNum:: db     ; the enemy's previous move id (repeated-move fatigue)
wAISameMoveCount:: db   ; consecutive uses of that same move
; Battle-scoped randomized soft profile: 0 = unresolved, otherwise personality id + 1.
; Cached once for the trainer battle so enemy switches retain the same strategy.
wAIRandomPersonality:: db
wAISwitchedFlags:: db   ; bit per party slot: switch-loop guard
wAIPlan:: db            ; active strategy plan id (0 = none)
wAIPlanStep:: db        ; progress within that plan

; Revealed-move memory: one bit per (player party slot, move slot), 24 bits.
; Byte = party slot / 2; odd party slots use the high nibble; bit n of the
; nibble = move slot n. Keyed by party member so a revealed move never follows
; the player onto a different mon after a switch (2026-09-29 review F6: the old
; slot-indexed move-id buffer did exactly that). Zero = nothing revealed, which
; the battle-start zeroing gives us - hence it MUST live in this branch. Same
; 4-byte footprint as the buffer it replaced, so no later address moved.
wAISeenPlayerMoveMask:: ds (PARTY_LENGTH * NUM_MOVES) / 8
; AIPlayerWouldKO's answer for the CURRENT decision (AI_KO_CACHE_*). Took the
; spare byte the old 4-byte revealed-move buffer left, so no address moved.
; Cleared at the start of move selection and of TrainerAI (see
; AIPlayerWouldKO); battle-start zeroing also reads as "not computed".
wAIPlayerKOCache:: db

; Party slot that used wWitchPrevPlayerMove (see its comment above). Same deal:
; carved from this branch's spare ds 1, zero WRAM0 cost, auto-zeroed per battle.
wWitchPrevPlayerSlot:: db

; FOLLOWUPS #48 (2026-09-30): AIEstimateDamage's one-hit maximum for each enemy
; move slot, for the CURRENT decision only (big-endian; bit 7 of the high byte =
; valid, which a real estimate <= 999 never sets). Zero reads as empty. Cleared by
; AIClearDecisionCaches wherever wAIPlayerKOCache is. Costs 0 WRAM: this branch
; ended 10 bytes short of the union's largest member (wNPCMovementDirections,
; 180), and the ASSERT below keeps it that way.
wAIEnemyEstimateCache:: ds NUM_MOVES * 2
; FOLLOWUPS #48 player-first half (2026-09-30): the largest believed player
; move's POSSIBLE delivered damage (Super Fang excluded, since it scales with our
; HP), as last found by AIPlayerWouldKO. Big-endian; bit 7 of the high byte =
; valid, bit 6 = the scan stopped early at a KO (a lower bound). Independent of
; our HP, so AIRevalidateDecisionCaches can re-answer the KO question after the
; player's move without re-running the scan. Must directly follow the estimate
; cache: AIClearDecisionCaches clears both in one loop. Takes the branch's last
; 2 spare bytes.
wAIPlayerKOMaxDamage:: dw
ASSERT @ - wNPCMovementDirections <= 180, \
	"the AI block outgrew its union: every later WRAM address would move"

NEXTU

wAllSpecies::
ds $40

	; Was wEnemyBideAccumulatedDamage/wEnemyNumHits. When the 2026-05-11 NEXTU above
	; cut the battle branch in two, they slid down to $cc98, under the fifth mon's
	; entry in wMonPartySpritesSavedOAM: opening the party menu with 5+ mons wrote
	; OAM over the Bide tally. Kept as padding so wMiscBattleDataEnd does not move.
	ds 2

	; NOTE: this pad is in the wAllSpecies union branch, which is NOT the branch
	; InitBattleVariables zeroes, and it aliases wNPCMovementDirections2. It is
	; therefore NOT usable for battle-scoped AI state - see AI_OVERHAUL_PLAN.md.
	ds 8
; Historical name, NOT the end of the wMiscBattleData branch. FOLLOWUPS #49 is
; closed as accepted behavior: keep this placement and the resulting wide clear
; unless a separate battle-init change audits every affected consumer.
wMiscBattleDataEnd::
ENDU

; This union spans 39 bytes.
UNION
wInGameTradeGiveMonSpecies:: db
wInGameTradeTextPointerTablePointer:: dw
wInGameTradeTextPointerTableIndex:: db
wInGameTradeGiveMonName:: ds NAME_LENGTH
wInGameTradeReceiveMonName:: ds NAME_LENGTH
wInGameTradeMonNick:: ds NAME_LENGTH
wInGameTradeReceiveMonSpecies:: db

NEXTU
wPlayerMonUnmodifiedLevel:: db
wPlayerMonUnmodifiedMaxHP:: dw
wPlayerMonUnmodifiedAttack:: dw
wPlayerMonUnmodifiedDefense:: dw
wPlayerMonUnmodifiedSpeed:: dw
wPlayerMonUnmodifiedSpecial:: dw

; stat modifiers for the player's current pokemon
; value can range from 1 - 13 ($1 to $D)
; 7 is normal
wPlayerMonStatMods::
wPlayerMonAttackMod:: db
wPlayerMonDefenseMod:: db
wPlayerMonSpeedMod:: db
wPlayerMonSpecialMod:: db
wPlayerMonAccuracyMod:: db
wPlayerMonEvasionMod:: db
	ds 2
wPlayerMonStatModsEnd::

	ds 1

wEnemyMonUnmodifiedLevel:: db
wEnemyMonUnmodifiedMaxHP:: dw
wEnemyMonUnmodifiedAttack:: dw
wEnemyMonUnmodifiedDefense:: dw
wEnemyMonUnmodifiedSpeed:: dw
wEnemyMonUnmodifiedSpecial:: dw

; stat modifiers for the enemy's current pokemon
; value can range from 1 - 13 ($1 to $D)
; 7 is normal
wEnemyMonStatMods::
wEnemyMonAttackMod:: db
wEnemyMonDefenseMod:: db
wEnemyMonSpeedMod:: db
wEnemyMonSpecialMod:: db
wEnemyMonAccuracyMod:: db
wEnemyMonEvasionMod:: db
	ds 2
wEnemyMonStatModsEnd::

NEXTU
	ds 30
wEngagedTrainerClass:: db
wEngagedTrainerSet:: db
ENDU

	ds 1

wNPCMovementDirections2Index::
wUnusedLinkMenuByte::
; number of items in wFilteredBagItems list
wFilteredBagItemsCount:: db

; mask indicating which real button presses can override simulated ones
; XXX is it ever not 0?
wOverrideSimulatedJoypadStatesMask:: db

	ds 1

; This union spans 30 bytes.
UNION
wTradedPlayerMonSpecies:: db
wTradedEnemyMonSpecies:: db
; Forms (0 = base) of the two traded mons, so the trade animation's pics,
; palettes and names show A-MEOWTH rather than MEOWTH on BOTH sides. Set by
; InGameTrade_PrepareTradeData (zeroed by the cable club). Carved in place from
; vanilla's `ds 2` pad: no address moves.
wTradedPlayerMonForm:: db
wTradedEnemyMonForm:: db
wTradedPlayerMonOT:: ds NAME_LENGTH
wTradedPlayerMonOTID:: dw
wTradedEnemyMonOT:: ds NAME_LENGTH
wTradedEnemyMonOTID:: dw

NEXTU
wTradingWhichPlayerMon:: db
wTradingWhichEnemyMon:: db
wNameOfPlayerMonToBeTraded:: ds NAME_LENGTH

NEXTU
; one byte for each falling object
wFallingObjectsMovementData:: ds 20

NEXTU
; array of the number of mons in each box
wBoxMonCounts:: ds NUM_BOXES

NEXTU
wPriceTemp:: ds 3 ; BCD

NEXTU
; the current mon's field moves
wFieldMoves:: ds NUM_MOVES
wNumFieldMoves:: db
wFieldMovesLeftmostXCoord:: db
NEXTU
wBoxNumString:: ds 3

NEXTU
; 0 = upper half (Y < 9)
; 1 = lower half (Y >= 9)
wBattleTransitionCircleScreenQuadrantY:: db
wBattleTransitionCircleScreenQuadrantX:: db

NEXTU
; after 1 row/column has been copied, the offset to the next one to copy from
wBattleTransitionCopyTilesOffset:: dw

NEXTU
; counts down from 7 so that every time 7 more tiles of the spiral have been
; placed, the tile map buffer is copied to VRAM so that progress is visible
wInwardSpiralUpdateScreenCounter:: db
	ds 9
; 0 = outward, 1 = inward
wBattleTransitionSpiralDirection:: db

NEXTU
; multiplied by 16 to get the number of times to go right by 2 pixels
wSSAnneSmokeDriftAmount:: db
; 0 = left half (X < 10)
; 1 = right half (X >= 10)
wSSAnneSmokeX:: db

NEXTU
wHoFMonSpecies::
wHoFTeamIndex:: db
wHoFPartyMonIndex:: db
wHoFMonLevel:: db
; 0 = mon, 1 = player
wHoFMonOrPlayer:: db
wHoFTeamIndex2:: db
wHoFTeamNo:: db

; NOTE: wRivalStarterTemp / wRivalStarterBallSpriteIndex used to be a member of
; this union. That was a live bug: the Oak's Lab starter sequence has to hold
; the rival's pick across several FRAMES (RivalPickStarter writes it, then
; OaksLabRivalChoosesStarterScript reads it once his walk finishes), but offsets
; 0-1 of this union are constantly rewritten by other scratch users, so the
; values decayed to garbage (rival "received" species $02 / walked to the wrong
; ball). The ball index now lives in stable WRAM next to wRivalStarter, and the
; species is written straight to wRivalStarter - no union, no temp.

NEXTU
wFlyAnimUsingCoordList:: db
; $ff sentinel values at each end
wFlyLocationsList:: ds NUM_CITY_MAPS + 2

NEXTU
wWhichTownMapLocation:: db
wFlyAnimCounter:: db
wFlyAnimBirdSpriteImageIndex:: db

NEXTU
	ds 1
; difference in X between the next ball and the current one
wHUDPokeballGfxOffsetX:: db
wHUDGraphicsTiles::
wHUDUnusedTopTile:: db
wHUDCornerTile:: db
wHUDTriangleTile:: db
wHUDGraphicsTilesEnd::

NEXTU
; the level of the mon at the time it entered day care
wDayCareStartLevel:: db
wDayCareNumLevelsGrown:: db
wDayCareTotalCost:: dw ; first two bytes of the BCD fee
wDayCarePerLevelCost:: dw ; final byte of the BCD fee, then spare scratch

NEXTU
; the level of the mon at the time it entered day care
wDayCareStartLevel2:: db
wDayCareNumLevelsGrown2:: db
wDayCareTotalCost2:: dw ; first two bytes of the BCD fee
wDayCarePerLevelCost2:: dw ; final byte of the BCD fee, then spare scratch
; The deposit battle counts used to sit at the end of these two members. Sibling
; members of a union share offsets, so slot 1's and slot 2's count were ONE byte:
; depositing at one daycare reset the other's "battles since drop-off" to 0. The
; union is also unsaved scratch that the fly list and others overwrite. Both
; counts now live in saved WRAM next to wCurMapScript.

NEXTU
; which wheel the player is trying to stop
; 0 = none, 1 = wheel 1, 2 = wheel 2, 3 or greater = wheel 3
wStoppingWhichSlotMachineWheel:: db
wSlotMachineWheel1Offset:: db
wSlotMachineWheel2Offset:: db
wSlotMachineWheel3Offset:: db
; the OAM tile number of the upper left corner of the winning symbol minus 2
wSlotMachineWinningSymbol::
wSlotMachineWheel1BottomTile:: db
wSlotMachineWheel1MiddleTile:: db
wSlotMachineWheel1TopTile:: db
wSlotMachineWheel2BottomTile:: db
wSlotMachineWheel2MiddleTile:: db
wSlotMachineWheel2TopTile:: db
wSlotMachineWheel3BottomTile:: db
wSlotMachineWheel3MiddleTile:: db
wSlotMachineWheel3TopTile:: db
wPayoutCoins:: dw
; These flags are set randomly and control when the wheels stop.
; bit 6: allow the player to win in general
; bit 7: allow the player to win with 7 or bar (plus the effect of bit 6)
wSlotMachineFlags:: db
; wheel 1 can "slip" while this is non-zero
wSlotMachineWheel1SlipCounter:: db
; wheel 2 can "slip" while this is non-zero
wSlotMachineWheel2SlipCounter:: db
; The remaining number of times wheel 3 will roll down a symbol until a match is
; found, when winning is enabled. It's initialized to 4 each bet.
wSlotMachineRerollCounter:: db
; how many coins the player bet on the slot machine (1 to 3)
wSlotMachineBet:: db

NEXTU
wCanPlaySlots:: db
	ds 8
; temporary variable used to add payout amount to the player's coins
wTempCoins1:: dw
	ds 2
; temporary variable used to subtract the bet amount from the player's coins
wTempCoins2:: dw

NEXTU
wHiddenEventFunctionArgument:: db
wHiddenEventFunctionRomBank:: db
wHiddenEventIndex:: db
wHiddenEventY:: db
wHiddenItemOrCoinsIndex::
wHiddenEventX:: db

NEXTU
wPlayerSpinInPlaceAnimFrameDelay:: db
wPlayerSpinInPlaceAnimFrameDelayDelta:: db
wPlayerSpinInPlaceAnimFrameDelayEndValue:: db
wPlayerSpinInPlaceAnimSoundID:: db
	ds 6
	db ; temporary space used when wFacingDirectionList is rotated
; used when spinning the player's sprite
wFacingDirectionList:: ds 4
	ds 3
wSavedPlayerScreenY:: db
wSavedPlayerFacingDirection:: db

NEXTU
wPlayerSpinWhileMovingUpOrDownAnimDeltaY:: db
wPlayerSpinWhileMovingUpOrDownAnimMaxY:: db
wPlayerSpinWhileMovingUpOrDownAnimFrameDelay:: db

NEXTU
wTrainerSpriteOffset:: db
wTrainerEngageDistance:: db
wTrainerFacingDirection:: db
wTrainerScreenY:: db
wTrainerScreenX:: db

NEXTU
wTrainerInfoTextBoxWidthPlus1:: db
wTrainerInfoTextBoxWidth:: db
wTrainerInfoTextBoxNextRowOffset:: db

NEXTU
; Option / Debug page engine state (engine/menus/options_menu.asm).
; Deliberately kept at the same 4 bytes as the four cursor-X coordinates it
; replaced, so no address downstream of this union shifts.
wOptionsMenuRow:: db ; cursor row index within the current page
wOptionsMenuPage:: db ; index into the active page set
wOptionsMenuPageSet:: dw ; the page set currently being displayed

NEXTU
; tile ID of the badge number being drawn
wBadgeNumberTile:: db
; first tile ID of the name being drawn
wBadgeNameTile:: db
; a list of the first tile IDs of each badge or face (depending on whether the
; badge is owned) to be drawn on the trainer screen
; the byte after the list gets read when shifting back one byte
wBadgeOrFaceTiles:: ds NUM_BADGES + 1
	ds 1
; temporary list created when displaying the badges on the trainer screen
; one byte for each badge; 0 = not obtained, 1 = obtained
wTempObtainedBadgesBooleans:: ds NUM_BADGES

NEXTU
; the number of credits mons that have been displayed so far
wNumCreditsMonsDisplayed:: db
; credits roll input state, bit CREDITS_* (engine/movie/credits.asm). Must stay
; after wNumCreditsMonsDisplayed, which PewterPokecenter reads as
; wJigglypuffFacingDirections - 1.
wCreditsFlags:: db

NEXTU
	ds 1
	db ; temporary space used when wJigglypuffFacingDirections is rotated
wJigglypuffFacingDirections:: ds 4

NEXTU
	ds 16
; $3d = tree tile, $52 = grass tile
wCutTile:: db
	ds 2
; 0 = cut animation, 1 = boulder dust animation
wWhichAnimationOffsets:: db

NEXTU
	ds 18
; the index of the sprite the emotion bubble is to be displayed above
wEmotionBubbleSpriteIndex:: db
wWhichEmotionBubble:: db

NEXTU
wChangeBoxSavedMapTextPointer:: dw

NEXTU
wSavedY::
wTempSCX::
; which entry from TradeMons to select
; Shares $CD37 with wTradedPlayerMonSpecies (trade animation data): InGameTrade_PrepareTradeData
; reads it before its first store there, and InGameTrade_DoTrade restores it after the
; animation. Nothing between those two points may read it.
wWhichTrade::
wDexMaxSeenMon::
wPPRestoreItem::
wWereAnyMonsAsleep::
wNumShakes::
wWhichBadge::
wTitleMonSpecies::
wPlayerCharacterOAMTile::
; the number of small stars OAM entries to move down
wMoveDownSmallStarsOAMCount::
wChargeMoveNum::
wCoordIndex::
wSwappedMenuItem::
; 0 = no bite
; 1 = bite
; 2 = no fish on map
wRodResponse::
	db

NEXTU
; Gym-leader expansion Phase 2: RogueBuildParty's working set.
;
; ZERO WRAM COST. This union's span is 30 bytes, set by its unique-largest
; member wTraded* (the link/in-game trade animation). Anything up to 30 bytes
; added here is free, per the rule at the top of WRAM_BIBLE.md. WRAM0 had only
; 186 bytes free, so a dedicated allocation was the wrong answer.
;
; LIVENESS PROOF (the cost a union member actually carries). This scratch is
; live only INSIDE RogueBuildParty, which runs entirely inside ReadTrainer,
; which battle init reaches at engine/battle/core.asm's
; `callfar ReadTrainer` - and nothing here is touched by an interrupt. So the
; only way to break is a sibling member holding a value written BEFORE
; ReadTrainer and read AFTER it. Audited by read site, not by intuition:
;
;   - Battle transition members (wBattleTransitionCircleScreenQuadrant*,
;     wBattleTransitionCopyTilesOffset, wInwardSpiralUpdateScreenCounter,
;     wBattleTransitionSpiralDirection) are safe because of the ORDER, which is
;     the opposite of what it looks like: InitBattleCommon runs
;     `callfar ReadTrainer` and only THEN
;     `call DoBattleTransitionAndInitBattleVariables`. The transition is written
;     after this scratch is already dead, so the two clobber each other in a
;     direction that cannot matter.
;   - Trainer sight (wTrainerSpriteOffset, wTrainerEngageDistance,
;     wTrainerFacingDirection, wTrainerScreenY/X): all 30 read sites are in
;     engine/overworld/trainer_sight.asm and home/trainers.asm, inside the
;     overworld scan-and-engage window. home/trainers.asm writes
;     wTrainerSpriteOffset, calls `predef TrainerEngage`, and reads it back
;     immediately; the battle starts frames later. Nothing survives into battle.
;   - The three battle-ish bytes of the multiplexed block below
;     (wWereAnyMonsAsleep, wChargeMoveNum, wNumShakes) are each written AND read
;     inside one mid-battle routine (item_effects_pokeflute.asm,
;     effects.asm:1005-1012, animations.asm), all after init.
;   - Every other member is menu, cutscene, day care, slots, Hall of Fame, fly,
;     town map, trainer card or box state, none of which is live at battle init.
;
; ~93% confident, from a complete read-site audit rather than a spot check. The
; one thing that would invalidate it is a future member with a lifetime that
; SPANS battle init; if you add one, this member needs a new home.
wPartyGenScratch::
; MSRC_* assigned to each party slot. Filled once up front: slot overrides claim
; their slots first, then the mix quotas are shuffled across whatever is left.
wPartyGenSlotSource:: ds PARTY_LENGTH
; Level-up move candidates for the mon being built. 16 bytes, sized from the
; measured worst case of 15 (11 = the longest learnset in evos_moves.asm,
; Vaporeon, plus NUM_MOVES level-1 moves from the base-stats row). TM/HM
; candidates are enumerated straight from wMonHLearnset instead of being
; buffered here, which is what keeps this at 16 bytes rather than 71.
wPartyGenCandidates:: ds PARTY_GEN_MAX_CANDIDATES
wPartyGenCandidateCount:: db
; popcount(wMonHLearnset), cached so each rejection-sampling draw does not
; recount the bitfield.
wPartyGenTMCount:: db
; TM-ONLY moves taken by this slot so far, checked against the mix row's
; tm_cap. A move that is both level-learnable and a TM does not count here.
wPartyGenTMUsed:: db
; The MSRC_* the BIT_PSPEC_ACE_LAST rule claimed for the last slot, or $FF if
; that rule did not fire. Exists because the ace spends one unit of that
; source's quota, and the quota lives in ROM: decrementing it in place would be
; a write to $4000-$5FFF, which on MBC3 is the RAM-bank select register rather
; than a store. So the spend is charged here instead.
wPartyGenAceSource:: db
wPartyGenSlot:: db          ; party slot being built, 0-based
; How many slots this build covers, clamped to PARTY_LENGTH once on entry.
;
; Held here rather than re-read from the spec header because Phase 5's
; RogueApplyMixToParty has NO spec header worth reading: it re-uses this
; machinery on a party some other path already built (GetRandRoster),
; driving it from a mix-only pseudo-spec whose every field
; but the mix id is zero. Its count is wEnemyPartyCount - a measurement of a
; party that already exists, not an instruction - so it has to come from
; somewhere other than ROM.
;
; This is the one byte that took wPartyGenScratch from 30 to 31 and so made it
; the union's unique largest member. See WRAM_BIBLE.md section V: it is the
; only byte of WRAM0 the whole of Phase 5 spends.
wPartyGenNMons:: db
; The MSRC_* actually in force for the slot being built. Distinct from
; wPartyGenSlotSource[slot] because MSRC_SET degrades to its mix row's fallback
; source here without rewriting the slot's assignment.
wPartyGenSource:: db
; The spec record itself. Held instead of the six unpacked header fields
; (n_mons, base level, level step, pool, mix, flags) because re-reading them
; from ROM is a 3-cycle in-bank [hl] read, and holding them would cost 6 of the
; 30 bytes this union member is allowed.
wPartyGenSpecPtr:: dw
wPartyGenScratchEnd::
ENDU

; Keeps the zero-cost property honest. If the scratch ever outgrows the union's
; span it stops being free and silently widens the union for all 33 members, so
; fail the build instead and make the size increase a deliberate decision.
; Was <= 30, the union's original span, which made this member zero-cost. Phase
; 5 widened it to 31 for wPartyGenNMons and it is now the unique largest member,
; so every further byte costs a real byte of WRAM0. Keep the assert tight: it
; exists to make a size increase a deliberate, measured decision rather than a
; silent widening of a union with 33 members.
ASSERT wPartyGenScratchEnd - wPartyGenScratch <= 31, \
       "wPartyGenScratch is now the largest member of its union, so every byte \
past 31 costs a byte of WRAM0; see WRAM_BIBLE.md section V before widening it"

; 0 = neither
; 1 = warp pad
; 2 = hole
wStandingOnWarpPadOrHole::
wOAMBaseTile::
wGymTrashCanIndex:: db

wSymmetricSpriteOAMAttributes:: db

wMonPartySpriteSpecies:: db

; in the trade animation, the mon that leaves the left gameboy
wLeftGBMonSpecies:: db

; in the trade animation, the mon that leaves the right gameboy
wRightGBMonSpecies:: db

wMiscFlags:: db

	; CalcEXPBarPixelLength scratch (Shin Red import Phase 9.1). Pure
	; intra-routine scratch: written and consumed inside one call, before any
	; DelayFrame, so nothing can land between the write and the read. Unsaved
	; padding, so this costs zero real WRAM0 and does not move the save format
	; (WRAM_BIBLE.md §D2). wMiscFlags above is only ever accessed by name as a
	; single byte - no hl-walk runs into this gap.
	wEXPBarBaseEXP::   ds 3 ; exp needed for the mon's CURRENT level
	wEXPBarCurEXP::    ds 3 ; current exp, minus base
	wEXPBarNeededEXP:: ds 3 ; exp needed for the NEXT level, minus base

; This has overlapping related uses.
; When the player tries to use an item or use certain field moves, 0 is stored
; when the attempt fails and 1 is stored when the attempt succeeds.
; In addition, some items store 2 for certain types of failures, but this
; cannot happen in battle.
; In battle, a non-zero value indicates the player has taken their turn using
; something other than a move (e.g. using an item or switching pokemon).
; So, when an item is successfully used in battle, this value becomes non-zero
; and the player is not allowed to make a move and the two uses are compatible.
wActionResultOrTookBattleTurn:: db

; size of downscaled mon pic used in pokeball entering/exiting animation
; $00 = 5×5
; $01 = 3×3
wDownscaledMonSize::
; FormatMovesString stores the number of moves minus one here
wNumMovesMinusOne:: db

; This union spans 20 bytes.
UNION
; storage buffer for various name strings
wNameBuffer:: ds NAME_BUFFER_LENGTH

NEXTU
; data copied from Moves for one move
wMoveData:: ds MOVE_LENGTH
wPPUpCountAndMaxPP:: db

NEXTU
; amount of money made from one use of Pay Day
wPayDayMoney:: ds 3

NEXTU
; evolution data for one mon
wEvoDataBuffer:: ds NUM_EVOS_IN_BUFFER * 4 + 1 ; enough for Eevee's three 4-byte evolutions and 0 terminator
wEvoDataBufferEnd::

NEXTU
wBattleMenuCurrentPP:: db
	ds 3
wStatusScreenCurrentPP:: db
	ds 6
; list of normal max PP (without PP up) values
wNormalMaxPPList:: ds NUM_MOVES
ENDU

UNION
; buffer for transferring the random number list generated by the other gameboy
wSerialOtherGameboyRandomNumberListBlock:: ;ds $11
NEXTU
; second buffer for temporarily saving and restoring current screen's tiles (e.g. if menus are drawn on top)
wTileMapBackup2:: ds SCREEN_AREA
ENDU

; This union spans 30 bytes.
UNION
; Temporary storage area
wBuffer:: ds 30

NEXTU
wEvoOldSpecies:: db
wEvoNewSpecies:: db
wEvoMonTileOffset:: db
wEvoCancelled:: db
; Form (0..3) the evolving mon will have, so the animation and its palette show
; A-Ninetales / Espeon rather than the base species. Set by
; Evolution_PartyMonLoop just before EvolveMon; the old form is still readable
; from wLoadedMon. Inside wBuffer's 30 bytes: costs nothing.
; ⚠ LIFETIME: written before `callfar EvolveMon` and read twice inside it (the
; new pic at the start, the palette at the end), so nothing may write offset +4
; of this union during the animation. Checked 2026-10-07: the other members
; covering +4 (wHPBarNewHP, wTownMapCoords..., raw wBuffer users) do not run
; there. FarCopyData only hits wBuffer+0. If a form evolution ever ends in the
; wrong palette or sprite, suspect this byte first.
wEvoNewForm:: db

NEXTU
wNamingScreenNameLength:: db
; non-zero when the player has chosen to submit the name
wNamingScreenSubmitName:: db
; 0 = upper case
; 1 = lower case
wAlphabetCase:: db
	ds 1
wNamingScreenLetter:: db

NEXTU
wChangeMonPicEnemyTurnSpecies:: db
wChangeMonPicPlayerTurnSpecies:: db

NEXTU
wHPBarMaxHP:: dw
wHPBarOldHP:: dw
wHPBarNewHP:: dw
wHPBarDelta:: db
wHPBarTempHP:: dw
	ds 11
wHPBarHPDifference:: dw

NEXTU
; lower nybble is x, upper nybble is y
wTownMapCoords::
; whether WriteMonMoves is being used to make a mon learn moves from day care
; non-zero if so
wLearningMovesFromDayCare::
	db

	ds 27

; the item that the AI used
wAIItem:: db
wUsedItemOnWhichPokemon:: db
ENDU

; sound ID during battle animations
wAnimSoundID:: db

; used as a storage value for the bank to return to after a BankswitchHome (bankswitch in homebank)
wBankswitchHomeSavedROMBank:: db

; used as a temp storage value for the bank to switch to
wBankswitchHomeTemp:: db

; The mart BUY list's cursor row, kept across purchases so the cursor stays on
; the item just bought instead of jumping back to the top (added
; 2026-09-28). Zeroed on entering BUY. This byte was vanilla's
; wBoughtOrSoldItemInMart, which nothing ever read.
wMartBuyCursor:: db

; $00 - win
; $01 - lose
; $02 - draw
wBattleResult:: db

; bit 0: if set, prevents DisplayTextID from automatically drawing a text box
wAutoTextBoxDrawingControl:: db

; used in some overworld scripts to vary scripted movement
wSavedCoordIndex::
wOakWalkedToPlayer::
wNextSafariZoneGateScript:: db

; used in CheckForTilePairCollisions2 to store the tile the player is on
wTilePlayerStandingOn:: db

wNPCNumScriptedSteps:: db

; which script function within the pointer table indicated by
; wNPCMovementScriptPointerTableNum
wNPCMovementScriptFunctionNum:: db

; bit 0: set when printing a text predef so that DisplayTextID doesn't switch
;        to the current map's bank
wTextPredefFlag:: db

wPredefParentBank:: db

	ds 1 ; former sprite movement scratch, now hCurSpriteMovement2

	ds 2

; sprite offset of sprite being controlled by NPC movement script
wNPCMovementScriptSpriteOffset:: db

wScriptedNPCWalkCounter:: db

	ds 1

; always 0 since full CGB support was not implemented
wOnCGB:: db

; if running on SGB, it's 1, else it's 0
wOnSGB:: db

wDefaultPaletteCommand:: db

UNION
wPlayerHPBarColor:: db
wEnemyHPBarColor:: db

NEXTU
; species of the mon whose palette is used for the whole screen
wWholeScreenPaletteMonSpecies:: db
; and its form (0 = base), for GetFormPalette. Shares wEnemyHPBarColor's byte
; the same way the species shares the player's: whole-screen palettes are only
; used outside battle, and InitBattleVariables zeroes both colors on entry.
; Reshaped union, same addresses: costs nothing.
wWholeScreenPaletteMonForm:: db
ENDU

; 0: green
; 1: yellow
; 2: red
wPartyMenuHPBarColors:: ds PARTY_LENGTH

wStatusScreenHPBarColor:: db

; Phase 11 (M.GENE/M.TOME): 2 B taken from this pad to fund wStatItemCounts
; growing 12->14. Phase - spinner speedup fix: 1 more B taken for
; wSpinnerTileFrameCount (WRAM_BIBLE.md D2 gap, unsaved, below wMainDataStart).
wSpinnerTileFrameCount:: db
; 1 more B from this pad (2026-09-25): EvolveMonByLevel's Eevee branch pick,
; handed to the next RogueRollFormForSpecies. Transient, so unsaved is correct.
; Bit 7 = pending, bits 0-1 = form. Bit 6 clear (Eevee): bits 2-3 = species -
; FLAREON. Bit 6 set: a base list's FORM entry (Cubone -> Alolan Marowak); the
; form belongs to whatever species EvolveMonByLevel chose.
wPendingEeveeForm:: db
	ds 3

wCopyingSGBTileData::
wWhichPartyMenuHPBar::
wPalPacket::
	db

; This union spans 49 bytes.
UNION
wPartyMenuBlkPacket:: ds $30

NEXTU
	ds 29
; storage buffer for various strings
wStringBuffer:: ds NAME_BUFFER_LENGTH

NEXTU
	ds 29
; the total amount of exp a mon gained
wExpAmountGained:: dw
wGainBoostedExp:: db
ENDU

wGymCityName:: ds GYM_CITY_LENGTH

wGymLeaderName:: ds NAME_LENGTH

wItemList:: ds 16

wListPointer:: dw

wItemPrices:: dw

; !! ALIAS HAZARD - READ BEFORE WRITING TO ANY OF THESE THREE !!
; These are THREE NAMES FOR ONE BYTE, not three variables. Writing wCurItem
; overwrites wCurPartySpecies and vice versa. This is vanilla pokered layout and
; is safe in vanilla, because item code and species code never run interleaved
; there. Red Rogue breaks that assumption constantly: the key-item system
; (custom_functions/key_item_pocket.asm) is queried via `ld [wCurItem], a` +
; GetKeyItemPower/IsKeyItemActive from inside battle start, damage calc,
; experience, mon creation and the random species/item rollers - all places where
; a caller may have a LIVE species sitting in this byte.
;
; Two real bugs this has already caused, both hard to find:
;   1. _AddPartyMon (engine/pokemon/add_mon.asm) - DV_BOOSTER/SHINY_CHARM lookups
;      corrupted the species before it escaped to callers.
;   2. RogueElementBoyRefreshCache (custom_functions/element_boy.asm) - runs at EVERY
;      battle start and left ELEMENT_BOY ($70) here. The battle intro's pic load
;      reads wCurSpecies for the pic POINTER (GetMonHeader, home/pokemon.asm) but
;      wCurPartySpecies for the pic BANK (UncompressMonSprite, home/pics.asm), so
;      the enemy sprite was drawn from the wrong bank -> scrambled tiles. It only
;      glitched for species whose pic is NOT in BANK("Pics 3"), which made it look
;      intermittent/random.
;
; RULE: if you set wCurItem in code that can run while a species is live (battle,
; pic loading, party/box writes, species rolls), save this byte first and restore
; it before returning. See RogueElementBoyRefreshCache for the wrapper pattern.
wCurPartySpecies::
wCurItem::
wCurListMenuItem::
	db

; if non-zero, then print item prices when displaying lists
wPrintItemPrices:: db

; type of HP bar
; $00 = enemy HUD in battle
; $01 = player HUD in battle / status screen
; $02 = party menu
wHPBarType::
; ID used by DisplayListMenuID
wListMenuID:: db

; if non-zero, RemovePokemon will remove the mon from the current box,
; else it will remove the mon from the party
wRemoveMonFromBox::
; 0 = move from box to party
; 1 = move from party to box
; 2 = move from daycare to party
; 3 = move from party to daycare
wMoveMonType:: db

wItemQuantity:: db

wMaxItemQuantity:: db

; LoadMonData copies mon data here
wLoadedMon:: party_struct wLoadedMon

; bit 0: The space in VRAM that is used to store walk animation tile patterns
;        for the player and NPCs is in use for font tile patterns.
;        This means that NPC movement must be disabled.
; The other bits are unused.
wFontLoaded:: db

; walk animation counter
wWalkCounter:: db

; background tile number in front of the player (either 1 or 2 steps ahead)
wTileInFrontOfPlayer:: db

; The desired fade counter reload value is stored here prior to calling
; PlaySound in order to cause the current music to fade out before the new
; music begins playing. Storing 0 causes no fade out to occur and the new music
; to begin immediately.
; This variable has another use related to fade-out, as well. PlaySound stores
; the sound ID of the music that should be played after the fade-out is finished
; in this variable. FadeOutAudio checks if it's non-zero every V-Blank and
; fades out the current audio if it is. Once it has finished fading out the
; audio, it zeroes this variable and starts playing the sound ID stored in it.
wAudioFadeOutControl:: db

wAudioFadeOutCounterReloadValue:: db

wAudioFadeOutCounter:: db

; This is used to determine whether the default music is already playing when
; attempting to play the default music (in order to avoid restarting the same
; music) and whether the music has already been stopped when attempting to
; fade out the current music (so that the new music can be begin immediately
; instead of waiting).
; It sometimes contains the sound ID of the last music played, but it may also
; contain $ff (if the music has been stopped) or 0 (because some routines zero
; it in order to prevent assumptions from being made about the current state of
; the music).
wLastMusicSoundID:: db

wEnemyMoveNum:: db
wEnemyMoveEffect:: db
wEnemyMovePower:: db
wEnemyMoveType:: db
wEnemyMoveAccuracy:: db
wEnemyMoveMaxPP:: db
wPlayerMoveNum:: db
wPlayerMoveEffect:: db
wPlayerMovePower:: db
wPlayerMoveType:: db
wPlayerMoveAccuracy:: db
wPlayerMoveMaxPP:: db

wEnemyMonSpecies2:: db
wBattleMonSpecies2:: db

wEnemyMonNick:: ds NAME_LENGTH

wEnemyMon:: battle_struct wEnemyMon



wEnemyMonBaseStats:: ds NUM_STATS
wEnemyMonActualCatchRate:: db
wEnemyMonBaseExp:: db



wBattleMonNick:: ds NAME_LENGTH
wBattleMon:: battle_struct wBattleMon

wTrainerClass:: db

	ds 1

wTrainerPicPointer:: dw
; ROM bank of the pic wTrainerPicPointer points at, copied out of
; TrainerPicAndMoneyPointers by GetTrainerInformation (home/trainers2.asm).
;
; Claimed from the `ds 1` that already sat here - a WRAM_BIBLE.md D2 gap,
; unsaved (below wMainDataStart) - so this byte costs ZERO WRAM0 and shifts
; nothing: `dw` + `db` is the same 3 bytes as `dw` + `ds 1`. Safe to name
; because the pointer is only ever touched through the explicit
; `wTrainerPicPointer` / `wTrainerPicPointer + 1` pairs in GetTrainerInformation
; and _LoadTrainerPic; no `hli` walk runs into it (~98% confident, all four
; references audited).
;
; Why it exists: _LoadTrainerPic used to pick the pic's bank with
; `cp JESSIE_JAMES`, hardcoding the only two banks a trainer pic could live in
; ("Trainer Pics" and JessieJamesPic's). That bank has 85 bytes free and cannot
; hold another 56x56 pic, so the gym-leader expansion's new leader pics must be
; free to live anywhere. The bank now travels in the table beside the pointer.
;
; NOT written on the link-battle path: GetTrainerInformation's .linkBattle
; branch sets only the pointer, and _LoadTrainerPic supplies BANK(RedPicFront)
; itself for that case.
wTrainerPicBank:: db

UNION
wTempMoveNameBuffer:: ds MOVE_NAME_LENGTH

NEXTU
; The name of the mon that is learning a move.
wLearnMoveMonName:: ds NAME_LENGTH
ENDU

	ds 2

; money received after battle = base money × level of last enemy mon
wTrainerBaseMoney:: ds 3 ; BCD

wToggleableObjectCounter:: db

	ds 1

; 13 bytes for the letters of the opposing trainer
; the name is terminated with $50 with possible
; unused trailing letters
wTrainerName:: ds 13

; flags that indicate which party members should be be given exp when GainExperience is called
wPartyGainExpFlags:: flag_array PARTY_LENGTH

; in a wild battle, this is the species of pokemon
; in a trainer battle, this is the trainer class + OPP_ID_OFFSET
wCurOpponent:: db

; in normal battle, this is 0
; in old man battle, this is 1
; in safari battle, this is 2
wBattleType:: db

; bits 0-6: Effectiveness
   ;  $0 = immune
   ;  $5 = not very effective
   ;  $a = neutral
   ; $14 = super-effective
; bit 7: STAB
wDamageMultipliers:: db

; which entry in LoneAttacks to use
; it's actually the same thing as ^
wLoneAttackNo::
wGymLeaderNo:: db
; which instance of [youngster, lass, etc] is this?
wTrainerNo:: db

; Phase 2R increment 8c: nonzero when the trainer party currently being read uses
; the TRAINERPARTY_FORMS ($fe) layout, whose entries are
; <level, species, form> instead of <level, species>.
;
; A flag rather than a register because ReadTrainer's per-mon loop calls
; AddPartyMon and three farcalls, none of which preserve a working register
; across the iteration.
;
; Deliberately in "WRAM" and NOT "Main Data": it is scratch that lives only for
; the duration of one ReadTrainer call, so it must not join the saved block and
; shift every field after it in the save layout - the wRoguePokemonForm1..3
; addition earlier in this increment already cost one save break.
wTrainerPartyFormMode:: db

; $00 = normal attack
; $01 = critical hit
; $02 = successful OHKO
; $ff = failed OHKO
wCriticalHitOrOHKO:: db

wMoveMissed:: db

wBattleStatusData::
; always 0
wPlayerStatsToDouble:: db
; always 0
wPlayerStatsToHalve:: db

wPlayerBattleStatus1:: db
wPlayerBattleStatus2:: db
wPlayerBattleStatus3:: db

; always 0
wEnemyStatsToDouble:: db
; always 0
wEnemyStatsToHalve:: db

wEnemyBattleStatus1:: db
wEnemyBattleStatus2:: db
wEnemyBattleStatus3:: db

; when the player is attacking multiple times, the number of attacks left
wPlayerNumAttacksLeft:: db

wPlayerConfusedCounter:: db

wPlayerToxicCounter:: db

; high nibble: which move is disabled (1-4)
; low nibble: disable turns left
wPlayerDisabledMove:: db

	ds 1

; when the enemy is attacking multiple times, the number of attacks left
wEnemyNumAttacksLeft:: db

wEnemyConfusedCounter:: db

wEnemyToxicCounter:: db

; high nibble: which move is disabled (1-4)
; low nibble: disable turns left
wEnemyDisabledMove:: db

	ds 1

UNION
; the amount of damage accumulated by the player while biding
wPlayerBideAccumulatedDamage:: dw

NEXTU
wUnknownSerialCounter2:: dw

NEXTU
; number of hits by player in attacks like Double Slap, etc.
wPlayerNumHits:: db
ENDU

UNION
; the amount of damage accumulated by the enemy while biding. Must survive menus:
; keep it out of the scratch union holding wMonPartySpritesSavedOAM.
wEnemyBideAccumulatedDamage:: dw

NEXTU
; number of hits by enemy in attacks like Double Slap, etc.
wEnemyNumHits:: db
ENDU
wBattleStatusDataEnd::

; non-zero when an item or move that allows escape from battle was used
wEscapedFromBattle:: db

UNION
wAmountMoneyWon:: ds 3 ; BCD

NEXTU
wObjectToHide:: db
wObjectToShow:: db

NEXTU
; loop counters for PPTonicRecovery; safe to alias here because by the time
; EndOfBattle reaches PPTonicRecovery, wAmountMoneyWon has already been
; printed (PickUpPayDayMoneyText) and wObjectToHide/wObjectToShow are only
; used by Seafoam Islands boulder scripts, never during battle
wPPTonicMonsLeft:: db
wPPTonicMovesLeft:: db
ENDU

; the map you will start at when the debug bit is set
wDefaultMap::
wMenuItemOffset::
; ID number of the current battle animation
wAnimationID:: db

wNamingScreenType::
wPartyMenuTypeOrMessageID::
; temporary storage for the number of tiles in a tileset
wTempTilesetNumTiles:: db

; used by the pokemart code to save the existing value of wListScrollOffset
; so that it can be restored when the player is done with the pokemart NPC
wSavedListScrollOffset:: db

	ds 2

; base coordinates of frame block
wBaseCoordX:: db
wBaseCoordY:: db

; Was wLowHealthAlarmOrig, unused since the Crystal audio port (the engine
; keeps wLowHealthAlarm). Reused 2026-12-20 for Cynthia's Time Warp preference:
; 0, or a SPECIES_GROUP_* + 1 whose direct-pick count RogueGetTierBaseCount
; multiplies by CYNTHIA_WARP_WEIGHT. CynthiaDraw (protagonist_team.asm) sets it
; for exactly one GetRandMonFar and clears it after; nothing else writes it. Not
; saved and in no UNION, so a stray clear can only turn the weighting off.
wRoguePreferGroup:: db

; counts how many tiles of the current frame block have been drawn
wFBTileCounter:: db

wMovingBGTilesCounter2:: db

; duration of each frame of the current subanimation in terms of screen refreshes
wSubAnimFrameDelay:: db
; counts the number of subentries left in the current subanimation
wSubAnimCounter:: db

; 1 = no save file or save file is corrupted
; 2 = save file exists and no corruption has been detected
wSaveFileStatus:: db

; number of tiles in current battle animation frame block
wNumFBTiles:: db

UNION
wSpiralBallsBaseY:: db
wSpiralBallsBaseX:: db

NEXTU
; bits 0-6: index into FallingObjects_DeltaXs array (0 - 8)
; bit 7: direction; 0 = right, 1 = left
wFallingObjectMovementByte:: db
wNumFallingObjects:: db

NEXTU
wFlashScreenLongCounter::
wNumShootingBalls::
; $01 if mon is moving from left gameboy to right gameboy; $00 if vice versa
wTradedMonMovingRight::
wOptionsInitialized::
wNewSlotMachineBallTile::
; how much to add to the X/Y coord
wCoordAdjustmentAmount::
wUnusedWaterDropletsByte::
	db

wSlideMonDelay::
; generic counter variable for various animations
wAnimCounter::
; controls what transformations are applied to the subanimation
; 01: flip horizontally and vertically
; 02: flip horizontally and translate downwards 40 pixels
; 03: translate base coordinates of frame blocks, but don't change their internal coordinates or flip their tiles
; 04: reverse the subanimation
wSubAnimTransform::
	db
ENDU

wEndBattleWinTextPointer:: dw
wEndBattleLoseTextPointer:: dw
	ds 2
wEndBattleTextRomBank:: db

	ds 1

; the address _of the address_ of the current subanimation entry
wSubAnimAddrPtr:: dw

UNION
; the address of the current subentry of the current subanimation
wSubAnimSubEntryAddr:: dw

NEXTU
; If non-zero, the allow matches flag is always set.
; There is a 1/256 (~0.4%) chance that this value will be set to 60, which is
; the only way it can increase. Winning certain payout amounts will decrement it
; or zero it.
wSlotMachineAllowMatchesCounter:: db
ENDU

	ds 2

wOutwardSpiralTileMapPointer:: db

wPartyMenuAnimMonEnabled::
; non-zero when enabled. causes nest locations to blink on and off.
; the town selection cursor will blink regardless of what this value is
wTownMapSpriteBlinkingEnabled:: db

; current destination address in OAM for frame blocks (big endian)
wFBDestAddr:: dw

; controls how the frame blocks are put together to form frames
; specifically, after finishing drawing the frame block, the frame block's mode determines what happens
; 00: clean OAM buffer and delay
; 02: move onto the next frame block with no delay and no cleaning OAM buffer
; 03: delay, but don't clean OAM buffer
; 04: delay, without cleaning OAM buffer, and do not advance [wFBDestAddr], so that the next frame block will overwrite this one
wFBMode:: db

; 0 = small
; 1 = big
wLinkCableAnimBulgeToggle::
wIntroNidorinoBaseTile::
wOutwardSpiralCurrentDirection::
wDropletTile::
wNewTileBlockID::
wWhichBattleAnimTileset::
; 0 = left
; 1 = right
wSquishMonCurrentDirection::
; the tile ID of the leftmost tile in the bottom row in AnimationSlideMonUp_
wSlideMonUpBottomRowLeftTile::
	db

wDisableVBlankWYUpdate:: db ; if non-zero, don't update WY during V-blank

wSpriteCurPosX:: db
wSpriteCurPosY:: db
wSpriteWidth:: db
wSpriteHeight:: db
; Was wSpriteInputCurByte, dead since the LZ pic switch (2026-10-07); reused in
; place so no address moves. The enemy's turn plan (AI_TURN_* bits): written by
; AIPlanEnemyTurn before every battle menu, read at commit and by TrainerAI.
; Zeroed by InitBattleVariables. Unsaved (below wMainDataStart).
wAITurnPlan:: db
; Was wSpriteInputBitCounter, dead since the LZ pic switch (2026-10-07); reused
; in place so no address moves. Sleep Clause (custom_functions/sleep_clause.asm):
; low nibble = the player's mon the ENEMY put to sleep, high nibble = the
; enemy's mon the PLAYER put to sleep, each as party slot + 1 (0 = none). Rest
; never sets it. Zeroed by InitBattleVariables. Unsaved (below wMainDataStart).
wSleepClauseState:: db

; Was wSpriteOutputBitOffset, dead since the LZ pic switch (2026-10-07); reused
; in place so no address moves. Money Match (PROCEDURAL_SUBROOMS_PLAN Phase M):
; bit 7 = this battle is a Money Match, bit 6 = no bet (the Facility Super
; Nerd), bits 0-5 = player actions so far (BIT_MONEY_MATCH_ACTIVE /
; BIT_MONEY_MATCH_NO_PAYOUT / MONEY_MATCH_TURNS_MASK). Set on YES by
; MoneyMatchHouseTalk / FacSuperNerdTalk, zeroed by EndOfBattle. Unsaved (below wMainDataStart).
wMoneyMatchState:: db

; Was wSpriteLoadFlags, dead since the LZ pic switch (2026-10-07); reused in
; place so no address moves. Challenge 11: the legendary the gym leader's ace
; was swapped to (RollLegendaryBossAce), read by the post-battle trade because
; wGymLeaderNo is zeroed by then. 0 = none. Cleared at every lobby entry.
; Unsaved (below wMainDataStart).
wLegendaryBossSpecies:: db
; Was wSpriteUnpackMode, dead since the LZ pic switch (2026-10-07); reused in
; place so no address moves (FOLLOWUPS #55). Nonzero when AI_DAMAGE found a
; RELIABLE kill this decision; AILayerPlan then issues no directive. Cleared by
; AIClearDecisionCaches at every decision, so it is never read stale.
wAIReliableKOFound:: db
wSpriteFlipped:: db

; pointer to next input byte
wSpriteInputPtr:: dw
; pointer to current output byte
; LZ pics (2026-10-07): the old bit-stream decoder that used wSpriteOutputPtr
; and the scratch around it is gone. Decompress (home/uncompress.asm) keeps the
; output start here instead; a label alias, so no WRAM address moves.
wLZAddress::
wSpriteOutputPtr:: dw
; used to revert pointer for different bit offsets
wSpriteOutputPtrCached:: dw
; pointer to differential decoding table (assuming initial value 0)
wSpriteDecodeTable0Ptr:: dw
; pointer to differential decoding table (assuming initial value 1)
wSpriteDecodeTable1Ptr:: dw

; input for GetMonHeader
wCurSpecies::
; input for GetName
wNameListIndex:: db
wNameListType:: db

wPredefBank:: db

wMonHeader::
; In the ROM base stats data structure, this is the dex number, but it is
; overwritten with the internal index number after the header is copied to WRAM.
wMonHIndex:: db
wMonHBaseStats::
wMonHBaseHP:: db
wMonHBaseAttack:: db
wMonHBaseDefense:: db
wMonHBaseSpeed:: db
wMonHBaseSpecial:: db
wMonHTypes::
wMonHType1:: db
wMonHType2:: db
wMonHCatchRate:: db
wMonHBaseEXP:: db
wMonHSpriteDim:: db
wMonHFrontSprite:: dw
wMonHBackSprite:: dw
wMonHMoves:: ds NUM_MOVES
wMonHGrowthRate:: db
wMonHLearnset:: flag_array NUM_TMS + NUM_HMS
; ROM bank holding this species' front/back pics (BASE_PIC_BANK). Was an unnamed
; `ds 1` mirroring the struct's trailing pad byte, so naming it costs nothing.
; UncompressMonSprite reads it instead of deriving the bank from a hardcoded
; species-index compare chain - see constants/pokemon_data_constants.asm.
wMonHPicBank:: db
wMonHeaderEnd::

; --- Species Groups Phase 2R: form plumbing (3 bytes) ---------------------
; A form clone is <species> + a 2-bit form index stored in the mon's own
; MON_CATCH_RATE (bits 5-6). The problem these three bytes solve: GetMonHeader
; and GetMonName are handed a bare SPECIES, never a mon, so neither can see that
; form byte on its own. Threading a form alongside the species was measured and
; rejected - wCurSpecies has 66 write sites and wCurPartySpecies has 84.
;
; Instead the ~20 call sites that DO already hold a struct pointer publish a
; one-shot context here just before calling, and GetMonHeader CONSUMES it.
;
; Consume-on-read is load-bearing, not tidiness. The species guard alone is not
; enough because the dangerous collision is a SAME-species one: two Meowths in a
; party, one Alolan, is an ordinary party, and a menu walk that sets the context
; for slot 1 but not slot 2 would render slot 2's vanilla Meowth as Alolan.
; Zeroing on read means an un-edited call site always sees "no form" and the
; failure mode becomes a form silently dropped rather than an unrelated mon
; being restatted or renamed.
wFormContextSpecies:: db ; species the pending form applies to; 0 = no context
wFormContextForm::    db ; form index 1..NUM_FORM_SLOTS; 0 = base species
; The form GetMonHeader actually applied. Exists because five sites
; (status_view.asm x4, status_screen.asm x1) re-derive wCurSpecies from
; wMonHIndex to reload a header they already had; without this they would
; silently drop the form on the second load. Restoring the context from here is
; one instruction pair instead of five threading edits.
wMonHForm::           db
; The SPECIES wMonHForm belongs to.
;
; This exists because wMonHIndex CANNOT serve the purpose, which is not obvious:
; wMonHIndex is wMonHeader + 0, the same byte, and GetMonHeader's base-stats
; CopyData overwrites it with the ROM row's BASE_DEX_NO *before* the form hook
; runs. GetMonHeader only writes the species index back over it AFTER the hook
; returns. So inside ApplyFormOverride, wMonHIndex holds a DEX NUMBER, and an
; earlier version of the refresh guard compared it against a species index -
; $33 against $76 for Dugtrio - so the guard could essentially never fire.
; Found on hardware 2026-09-09 by breaking on the second GetMonHeader of a
; status-screen open.
wMonHFormSpecies::    db
; The form to give the NEXT mon that gets created. Set by whatever spawns the
; mon (reward roll, wild encounter, debug poke); consumed by _AddPartyMon.
;
; Distinct from wFormContextForm on purpose. The context is a one-shot hint to
; the very next GetMonHeader/GetMonName; this is the durable "what am I about to
; make" input that survives across the several header loads and the naming
; screen that mon creation performs. Zeroed once the mon exists so it can never
; leak into the following one.
wSpawnForm::          db

; saved at the start of a battle and then written back at the end of the battle
wSavedTileAnimations:: db

; Companion to wSpawnForm: 1-3 = give the next player mon the stored DVs of
; reward offer slot N (GetRogueOfferDVs) instead of rolling; 0 = roll. Consumed
; and zeroed by _AddPartyMon / SendNewMonToBox exactly like wSpawnForm.
; CARVED IN PLACE from the `ds 2` pad that sat here (unsaved, not in a UNION):
; no address moves (project_wram_take_padding_not_append).
wSpawnDVSlot:: db

; 1-3 while ShowRewardOfferInfo has the Pokedex page up for that reward offer
; slot, 0 otherwise. Turns on ShowPokedexDataInternal's preview hooks (offer's
; form, page 2 always, DVs). Carved from the same pad, which is now used up.
; $80 | DEX_FORM_* id while the Pokedex Forms page (form_dex.asm) is up: only
; RewardInfoFormPalette reads that value (the form's palette). 2026-11-03.
wRewardInfoSlot:: db

wDamage:: dw

; Companion to wSpawnForm: bit 7 (BIT_SPAWN_SHINY_DECIDED) set = the next player
; mon's shininess is BIT_SHINY of this byte; 0 = roll it (custom_functions/
; shiny_rolls.asm). Zeroed with wSpawnForm by whatever makes the mon. Carved in
; place from the `ds 2` pad here (unsaved, not in a UNION), so nothing moves.
wSpawnShiny:: db

	ds 1

wRepelRemainingSteps:: db

; list of moves for FormatMovesString
wMoves:: ds NUM_MOVES

wMoveNum:: db

; concatenated move name list where intermediate '@' are replaced with '<NEXT>'
wMovesString:: ds NUM_MOVES * MOVE_NAME_LENGTH


; wWalkBikeSurfState is sometimes copied here, but it doesn't seem to be used for anything
wWalkBikeSurfStateCopy:: db

; the type of list for InitList to init
wInitListType:: db

; 0 if no mon was captured
wCapturedMonSpecies:: db

; Non-zero when the first player mon and enemy mon haven't been sent out yet.
; It prevents the game from asking if the player wants to choose another mon
; when the enemy sends out their first mon and suppresses the "no will to fight"
; message when the game searches for the first non-fainted mon in the party,
; which will be the first mon sent out.
wFirstMonsNotOutYet:: db

wNamedObjectIndex::
wTempByteValue::
wNumSetBits::
wTypeEffectiveness::
wMoveType::
wPokedexNum::
wTempTMHM::
wUsingPPUp::
wMaxPP::
wMoveGrammar::
; 0 for player, non-zero for enemy
wCalculateWhoseStats::
wPokeBallCaptureCalcTemp::
; lower nybble: number of shakes
; upper nybble: number of animations to play
wPokeBallAnimData::
	db

; When this value is non-zero, the player isn't allowed to exit the party menu
; by pressing B and not choosing a mon.
wForcePlayerToChooseMon:: db

; number of times the player has tried to run from battle
wNumRunAttempts:: db

wEvolutionOccurred:: db

wVBlankSavedROMBank:: db

	ds 1

wIsKeyItem:: db

wTextBoxID:: db

; bit 5: set when maps first load; can be reset to re-run a script
; bit 6: set when maps first load; can be reset to re-run a script (used less often than bit 5)
; bit 7: set when using an elevator map's menu; triggers the shaking animation
wCurrentMapScriptFlags:: db

wCurEnemyLevel:: db

; pointer to list of items terminated by $FF
wItemListPointer:: dw

; number of entries in a list
wListCount:: db

wLinkState:: db

wTwoOptionMenuID:: db

; the id of the menu item the player ultimately chose
wChosenMenuItem::
; non-zero when the whole party has fainted due to out-of-battle poison damage
wOutOfBattleBlackout:: db

; the way the user exited a menu
; for list menus and the buy/sell/quit menu:
; $01 = the user pressed A to choose a menu item
; $02 = the user pressed B to cancel
; for two-option menus:
; $01 = the user pressed A with the first menu item selected
; $02 = the user pressed B or pressed A with the second menu item selected
wMenuExitMethod:: db

; the size is always 6, so they didn't need a variable in RAM for this
wDungeonWarpDataEntrySize::
; 0 = museum guy
; 1 = gym guy
wWhichPewterGuy::
; there are 3 windows, from 0 to 2
wWhichPrizeWindow::
; a horizontal or vertical gate block
wGymGateTileBlock:: db

wSavedSpriteScreenY:: db
wSavedSpriteScreenX:: db
wSavedSpriteMapY:: db
wSavedSpriteMapX:: db

	ds 5

wWhichPrize:: db

; counts downward each frame
; when it hits 0, BIT_DISABLE_JOYPAD of wStatusFlags5 is reset
wIgnoreInputCounter:: db

; counts down once every step
wStepCounter:: db

; after a battle, you have at least 3 steps before a random battle can occur
wNumberOfNoRandomBattleStepsLeft:: db

wPrize1:: db
wPrize2:: db
wPrize3:: db

	ds 1

UNION
wSerialRandomNumberListBlock:: ds $11

NEXTU
wPrize1Price:: dw
wPrize2Price:: dw
wPrize3Price:: dw

	ds 1

; shared list of 9 random numbers, indexed by wLinkBattleRandomNumberListIndex
wLinkBattleRandomNumberList:: ds 10
ENDU

wSerialPlayerDataBlock:: ; ds $1a8

; When a real item is being used, this is 0.
; When a move is acting as an item, this is the ID of the item it's acting as.
; For example, out-of-battle Dig is executed using a fake Escape Rope item. In
; that case, this would be ESCAPE_ROPE.
wPseudoItemID:: db

wIsTrainerBattle:: db

wWasTrainerBattle:: db

wEvoStoneItemID:: db

wSavedNPCMovementDirections2Index:: db

wPlayerName:: ds NAME_LENGTH


SECTION "Party Data", WRAM0

wPartyDataStart::

wPartyCount:: db
wPartySpecies:: ds PARTY_LENGTH + 1

wPartyMons::
; wPartyMon1 - wPartyMon6
FOR n, 1, PARTY_LENGTH + 1
wPartyMon{d:n}:: party_struct wPartyMon{d:n}
ENDR

wPartyMonOT::
; wPartyMon1OT - wPartyMon6OT
FOR n, 1, PARTY_LENGTH + 1
wPartyMon{d:n}OT:: ds NAME_LENGTH
ENDR

wPartyMonNicks::
; wPartyMon1Nick - wPartyMon6Nick
FOR n, 1, PARTY_LENGTH + 1
wPartyMon{d:n}Nick:: ds NAME_LENGTH
ENDR
wPartyMonNicksEnd::

wPartyDataEnd::
ASSERT wPartyDataEnd - wPartyDataStart == 404


SECTION "Main Data", WRAM0

wMainDataStart::

wPokedexOwned:: flag_array NUM_POKEMON
wPokedexOwnedEnd::

wPokedexSeen:: flag_array NUM_POKEMON
wPokedexSeenEnd::

; Form collection flags (2026-11-03, schema 18): one bit per DEX_FORM_* identity
; (data/pokemon/dex_forms.asm), exact form only, never base-species credit. They
; sit right after the base arrays so SavePartyAndDexData's single contiguous copy
; (wPokedexOwned..wPokedexDataEnd) saves them too. Funded by deleting 15 B of
; dead vanilla padding later in this head region (net -1 B).
wPokedexFormOwned:: flag_array NUM_DEX_FORM_SLOTS
wPokedexFormSeen:: flag_array NUM_DEX_FORM_SLOTS
wPokedexDataEnd::

; Recovery pocket — one count byte per item type (0=none, N=have N).
; Display order matches RecoveryItemTable in custom_functions/pocket_items.asm.
; Each array has spare slots past its table (*_SLOTS vs NUM_*, ram_constants.asm),
; so appending an item to a table does not move the save layout. The three arrays
; are cleared as one ITEM_COUNT_SLOTS run (InitPlayerData, RogueOnBlackout), so
; keep them adjacent and in this order.
wRecoveryItemCounts:: ds RECOVERY_ITEM_SLOTS  ; 21 items used

; Stat pocket — evolution stones, vitamins, Rare Candy, PP Up, M.Gene, M.Tome.
wStatItemCounts:: ds STAT_ITEM_SLOTS          ; 18 items used

; Valuable pocket — sell-only items (Nugget, Pearl, etc.).
wValuableItemCounts:: ds VALUABLE_ITEM_SLOTS  ; 4 items used
wItemCountsEnd::
ASSERT wItemCountsEnd - wRecoveryItemCounts == ITEM_COUNT_SLOTS

; Key items pocket is pure bitfield in sKeyItemsBitfield (SRAM), no WRAM needed.
; The display list is built on demand by BuildKeyItemPocketList (ROMX).

; The legacy vanilla bag (wNumBagItems, wBagItems, wNumBagKeyItems, 8 bytes) sat
; here until 2026-10-03; it was deleted with every routine that touched it.
; Items in no pocket have no use in Red Rogue and are not stored
; (BAG_SYSTEM_OVERVIEW_2026-10-03.md, step 4; save schema 3).

; bits related to bag pockets (see ram_constants.asm) ; marcelnote - new for bag pockets
wBagPocketsFlags:: db

wPlayerMoney:: ds 3 ; BCD

wRivalName:: ds NAME_LENGTH

wOptions:: db

wObtainedBadges:: flag_array NUM_BADGES

wLetterPrintingDelayFlags:: db

wPlayerID:: dw

wMapMusicSoundID:: db
wMapMusicROMBank:: db

; offset subtracted from FadePal4 to get the background and object palettes for the current map
; normally, it is 0. it is 6 when Flash is needed, causing FadePal2 to be used instead of FadePal4
wMapPalOffset:: db

; pointer to the upper left corner of the current view in the tile block map
wCurrentTileBlockMapViewPointer:: dw

; player's position on the current map
wYCoord:: db
wXCoord:: db

; player's position (by block)
wYBlockCoord:: db
wXBlockCoord:: db

wLastMap:: db

wCurMapHeader::
wCurMapTileset:: db
wCurMapHeight:: db
wCurMapWidth:: db
wCurMapDataPtr:: dw
wCurMapTextPtr:: dw
wCurMapScriptPtr:: dw
wCurMapConnections:: db
wCurMapHeaderEnd::

wNorthConnectionHeader:: map_connection_struct wNorth
wSouthConnectionHeader:: map_connection_struct wSouth
wWestConnectionHeader::  map_connection_struct wWest
wEastConnectionHeader::  map_connection_struct wEast

; sprite set for the current map (11 sprite picture ID's)
wSpriteSet:: ds SPRITE_SET_LENGTH
; sprite set ID for the current map
wSpriteSetID:: db

wObjectDataPointerTemp:: dw
; (dead vanilla ds 2 removed 2026-11-03 to fund wPokedexFormOwned/Seen)

; the tile shown outside the boundaries of the map
wMapBackgroundTile:: db

; number of warps in current map (up to MAX_WARP_EVENTS)
wNumberOfWarps:: db

; current map warp entries
wWarpEntries:: ds MAX_WARP_EVENTS * 4 ; Y, X, warp ID, map ID

; if $ff, the player's coordinates are not updated when entering the map
wDestinationWarpID:: db

wFollowerDataStart::
; Fixed-Pikachu Yellow follower test slice. The command-buffer size is the
; last occupied index: $ff means empty, 0 means the one lag command remains.
wFollowerCommandBufferSize:: db
wFollowerCommandBuffer:: ds 16
; Yellow wPikachuSpawnState. Ordinary indoor warps use 0 (overlap), while
; connected-map transitions use 2 (one tile behind the player).
wFollowerSpawnState:: db
; Yellow wPikachuOverworldStateFlags bit 6. HandleLedges reaches the accepted
; step seam twice; the first call queues a two-tile command and the second
; clears this latch without queuing another command.
wFollowerLedgeLatch:: db
; Optional encounter owns seven formerly unused saved bytes. Follower accesses
; stop at wFollowerLedgeLatch; the reservation and every later address stay put.
wOptionalEncounterSpecies:: db
wOptionalEncounterPackage:: db ; 1 Pink; 2 cold+Mist; 3 cold+Haze; NOT form index
wOptionalEncounterLevel:: db
wOptionalEncounterState:: db ; bit 0 auto offer shown, bit 1 defeated, bit 2 resolved
wOptionalEncounterMap:: db
wOptionalEncounterScript:: db
wOptionalEncounterBattle:: db ; one-shot enemy creation request, guarded at consumer
ASSERT wOptionalEncounterBattle - wOptionalEncounterSpecies == 6
; The wild areas' generic route trainer's defeat flags (forest_generic_trainer.asm,
; GENERIC_TRAINER_ALL_AREAS_SPEC.md), one of the reservation's two spare saved
; bytes. Bit = his object slot mod 8 (the trainer header's flag bit): Forest 9 ->
; 1, cave 11 -> 3, Cemetery 6 and Facility 14 -> 6. One wild area is live at a
; time and each area's roll clears the byte, so the areas share it. Not an event:
; the event table is full (gen_event_constants.py: 520 bits needed of 512).
wWildGenericBeaten:: db
; Run challenges 16-23 (schema 27), the reservation's last spare saved byte:
; wRunChallenges is full and its neighbours are taken. Same rules as
; wRunChallenges: editable only between runs, not cleared by the run reset, read
; with the run_challenge macro. custom_functions/run_challenges.asm.
wRunChallengesExt:: db
wFollowerDataEnd::
ASSERT wFollowerDataEnd - wFollowerDataStart == 28

; number of signs in the current map (up to MAX_BG_EVENTS)
wNumSigns:: db

wSignCoords:: ds MAX_BG_EVENTS * 2 ; Y, X
wSignTextIDs:: ds MAX_BG_EVENTS

; number of sprites on the current map (up to MAX_OBJECT_EVENTS)
wNumSprites:: db

; these two variables track the X and Y offset in blocks from the last special warp used
; they don't seem to be used for anything
wYOffsetSinceLastSpecialWarp:: db
wXOffsetSinceLastSpecialWarp:: db

wMapSpriteData:: ds MAX_OBJECT_EVENTS * 2 ; movement byte 2, text ID
wMapSpriteExtraData:: ds MAX_OBJECT_EVENTS * 2 ; trainer class/item ID, trainer set ID

; map height in 2x2 meta-tiles
wCurrentMapHeight2:: db

; map width in 2x2 meta-tiles
wCurrentMapWidth2:: db

; the address of the upper left corner of the visible portion of the BG tile map in VRAM
wMapViewVRAMPointer:: dw

; In the comments for the player direction variables below, "moving" refers to
; both walking and changing facing direction without taking a step.

; if the player is moving, the current direction
; if the player is not moving, zero
; map scripts write to this in order to change the player's facing direction
wPlayerMovingDirection:: db

; the direction in which the player was moving before the player last stopped
wPlayerLastStopDirection:: db

; if the player is moving, the current direction
; if the player is not moving, the last the direction in which the player moved
wPlayerDirection:: db

wTilesetBank:: db

; maps blocks (4x4 tiles) to tiles
wTilesetBlocksPtr:: dw

wTilesetGfxPtr:: dw

; list of all walkable tiles
wTilesetCollisionPtr:: dw

wTilesetTalkingOverTiles:: ds 3

; LoadTilesetHeader copies exactly wTilesetBank..wGrassTile (11 B). The dead
; vanilla ds 4 after it was removed 2026-11-03 (form Dex flags).
wGrassTile:: db

; The vanilla PC item box (wNumBoxItems, wBoxItems: 102 bytes) sat here until
; 2026-10-03. Nothing deposited into it any more; deleted with the legacy bag
; (save schema 3).

; bits 0-6: box number
; bit 7: whether the player has changed boxes before
wCurrentBoxNum:: db

; number of HOF teams
wNumHoFTeams:: db

wPlayerCoins:: dw ; BCD

; bit array of toggleable objects; bit set = toggled off
wToggleableObjectFlags:: flag_array $100
wToggleableObjectFlagsEnd::
; (dead vanilla ds 7 removed 2026-11-03 to fund wPokedexFormOwned/Seen)

; saved copy of SPRITESTATEDATA1_IMAGEINDEX (used for sprite facing/anim)
wSavedSpriteImageIndex:: db

; each entry consists of 2 bytes
; * the sprite ID (depending on the current map)
; * the toggleable object index (global, used for wToggleableObjectFlags)
; terminated with $FF
; Max 9 toggleable objects on any one map today (PROCEDURAL_CAVE_1).
wToggleableObjectList:: ds 16 * 2 + 1

wGameProgressFlags::
; EndlessContinue (custom_functions/endless.asm) zeroes wGameProgressFlags
; through wRogueMap at a circuit boundary, keeping only wTurnRewindUsages,
; wFusionSecondaryForm and wFallenCount. A new NON-script field placed in this
; span must be added to that keep list or it is wiped every circuit.
wOaksLabCurScript:: db
wPalletTownCurScript:: db
wAzaleaGymCurScript:: db
wBluesHouseCurScript:: db
wViridianCityCurScript:: db
; TURN REWIND rewinds left this run: 2 + its tier, refilled with KO DEFIANCE's
; charges by ApplyKeyItemTierEffects (engine/events/credit_mart.asm) and seeded
; on first purchase. Spent by BattleKeyItemGate (battle_menu_extras.asm).
; Takes the first byte of the `ds 2` that sat here, never appended
; (project_wram_take_padding_not_append): saved, and zeroed at run boundaries
; with the rest of wGameProgressFlags. Net WRAM0 cost: 0 bytes.
wTurnRewindUsages:: db
; Legacy save slot. Live stage cache is entirely in HRAM.
wStageClassCacheMap:: db
wPewterCityCurScript:: db
wRoute3CurScript:: db
wRoute4CurScript:: db
wGoldenrodGymCurScript:: db
wViridianGymCurScript:: db
wPewterGymCurScript:: db
wCeruleanGymCurScript:: db
wVermilionGymCurScript:: db
wCeladonGymCurScript:: db
wRoute6CurScript:: db
wRoute8CurScript:: db
wRoute24CurScript:: db
wRoute25CurScript:: db
wRoute9CurScript:: db
wRoute10CurScript:: db
wMtMoon1FCurScript:: db
wMtMoonB2FCurScript:: db
wSSAnne1FRoomsCurScript:: db
wSSAnne2FRoomsCurScript:: db
wRoute22CurScript:: db
wEcruteakGymCurScript:: db
wRedsHouse2FCurScript:: db
wSilphCoB1FCurScript:: db
wRoute22GateCurScript:: db
wCeruleanCityCurScript:: db
	; ds 7 will this cause an issue? Probably not
wSSAnneBowCurScript:: db
wViridianForestCurScript:: db
wMuseum1FCurScript:: db
wRoute13CurScript:: db
wRoute14CurScript:: db
wRoute17CurScript:: db
wRoute19CurScript:: db
wRoute21CurScript:: db
wSafariZoneGateCurScript:: db
wRockTunnelB1FCurScript:: db
wRockTunnel1FCurScript:: db
wCianwoodGymCurScript:: db
wRoute11CurScript:: db
wRoute12CurScript:: db
wRoute15CurScript:: db
wRoute16CurScript:: db
wRoute18CurScript:: db
wRoute20CurScript:: db
wSSAnneB1FRoomsCurScript:: db
wVermilionCityCurScript:: db
wPokemonTower2FCurScript:: db
wPokemonTower3FCurScript:: db
wPokemonTower4FCurScript:: db
wPokemonTower5FCurScript:: db
wPokemonTower6FCurScript:: db
wPokemonTower7FCurScript:: db
wRocketHideoutB1FCurScript:: db
wRocketHideoutB2FCurScript:: db
wRocketHideoutB3FCurScript:: db
wRocketHideoutB4FCurScript:: db
wOlivineGymCurScript:: db
wRoute6GateCurScript:: db
wRoute8GateCurScript:: db
wMahoganyGymCurScript:: db
wCinnabarIslandCurScript:: db
wPokemonMansion1FCurScript:: db
wBlackthornGymCurScript:: db
wPokemonMansion2FCurScript:: db
wPokemonMansion3FCurScript:: db
wPokemonMansionB1FCurScript:: db
wVictoryRoad2FCurScript:: db
wVictoryRoad3FCurScript:: db
; Which badge the gym the player is currently headed into / standing in will
; award, as a PRE-SHIFTED MASK (1 << bit), not a bit index. Written by
; _PickNextGym at .gym_chosen, where register e already holds the badge bit it
; selected; read by RogueAwardCurrentGymBadge (predef) on gym victory and by
; GymStatues for its flavour text.
;
; A mask rather than an index specifically so that ZERO IS A SENTINEL. Bit index
; 0 is a legitimate value (Boulder) and would be indistinguishable from "never
; set"; mask 0 cannot be a real badge. It matters because this byte lives inside
; wGameProgressFlags and so is auto-zeroed on new game, and because a debug-menu
; warp can drop the player into a gym without ever passing through _PickNextGym.
; Consumers must handle 0: the predef falls back to the lowest unset badge bit,
; GymStatues shows the "don't have it" text.
;
; Inside wGameProgressFlags so it is SAVED - the player can save inside a gym
; between the warp that sets this and the victory that reads it.
;
; PLACED IN AN EXISTING `ds 1` PADDING SLOT, deliberately, rather than appended
; before wGameProgressFlagsEnd. Appending shifts every WRAM address after it by
; one, and this suite is sensitive to that: doing so drifted the procedural
; forest generator's RNG into a seed where the boss lands on a pokeball cell,
; failing test_procedural_forest_generation. Consuming a gap keeps every
; subsequent address byte-identical. See GYM_LEADER_EXPANSION_PLAN.md Phase 6.
wRogueCurGymBadgeMask:: db
wFightingDojoCurScript:: db
wSilphCo2FCurScript:: db
wSilphCo3FCurScript:: db
wSilphCo4FCurScript:: db
wSilphCo5FCurScript:: db
wSilphCo6FCurScript:: db
wSilphCo7FCurScript:: db
wSilphCo8FCurScript:: db
wSilphCo9FCurScript:: db
wHallOfFameCurScript:: db
wChampionsRoomCurScript:: db
wLoreleisRoomCurScript:: db
wBrunosRoomCurScript:: db
wAgathasRoomCurScript:: db
wCeruleanCaveB1FCurScript:: db
wVictoryRoad1FCurScript:: db
; Legacy save slot. Live stage cache is entirely in HRAM.
wStageClassCache:: db
wLancesRoomCurScript:: db
; Phase 7 Elite Four room script bytes. Same rule as the Phase 6 gyms: these
; CONSUME the `ds 4` that sat here rather than appending, so every WRAM address
; below is byte-identical and the smoke suite's RNG does not drift
; (project_wram_take_padding_not_append). The one byte that was left of that
; gap is now spent on wFusionSecondaryForm below.
; HallOfFame.asm zeroes these three alongside the other Elite Four room bytes
; on run completion.
wKogasRoomCurScript:: db
wWillsRoomCurScript:: db
wKarensRoomCurScript:: db
; The fusion secondary's form index 0-3, already shifted down out of
; MON_CATCH_RATE bits 5-6. CreateFusion RELEASES the secondary from the party,
; so its own form bits vanish with it and this byte becomes the ONLY surviving
; record of the form - every later consumer (base stats, front pic, back pic)
; publishes from here instead of from a live struct. See func_fusion.asm.
;
; PLACED IN THE EXISTING `ds 1` PADDING SLOT that sat here, never appended:
; appending shifts every WRAM address below it by one and drifts the smoke
; suite's RNG (project_wram_take_padding_not_append). Net WRAM0 cost: 0 bytes.
; Inside wGameProgressFlags, which buys both properties this needs for free -
; SAVED (a fusion persists across saves, so its form must too) and zeroed by
; the new-game / run-boundary FillMemory over wGameProgressFlags..End (see
; custom_functions/credit_popup.asm, which already lists the other fusion bytes).
wFusionSecondaryForm:: db
wSilphCo10FCurScript:: db
wSilphCo11FCurScript:: db
; Phase 6 Johto gym script bytes CONSUME EXISTING `ds` PADDING, never append.
; Appending shifts every later WRAM address and drifts the smoke suite; this one
; replaced the `ds 1` that sat here, so every address below is unchanged. There
; are ~16 bytes of padding left in this region against the 8 gyms Phase 6 needs.
; See GYM_LEADER_EXPANSION_PLAN.md Phase 6.
wVioletGymCurScript:: db
wFuchsiaGymCurScript:: db
wSaffronGymCurScript:: db
; Ironman fallen log: how many sFallenLog entries (SRAM) are valid THIS RUN.
; Took the `ds 1` padding slot that sat here, never appended. Inside
; wGameProgressFlags, so new game and RogueResetRunState both zero it, and it
; is saved with the game: SRAM entries at or past this count are garbage, so a
; soft reset without saving can never leave a mon both in the party and in the
; log. See custom_functions/ironman.asm.
wFallenCount:: db
wCinnabarGymCurScript:: db
wGameCornerCurScript:: db
wRoute16Gate1FCurScript:: db
wBillsHouseCurScript:: db
wRoute5GateCurScript:: db
wPowerPlantCurScript:: ; overload
wRoute7GateCurScript:: db
	;ds 1
wSSAnne2FCurScript:: db
wSeafoamIslandsB3FCurScript:: db
wRoute23CurScript:: db
wSeafoamIslandsB4FCurScript:: db
wRoute18Gate1FCurScript:: db
	;ds 78  I REMOVED THIS, COULD BE AN ISSUE
; Rogue stage map script (added for rogue stages that lacked trainers and such in the past)
wDiglettsCaveCurScript:: db
wSeafoamIslands1FCurScript:: db
wSilphCo1FCurScript:: db
wSSAnneB1FCurScript:: db
wRoute1CurScript:: db
wRoute5CurScript:: db
wUndergroundPathRoute5CurScript:: db
wProceduralCave1CurScript:: db ; also reused by the procedural facility script
                               ; (scripts/ProceduralFacility.asm) - WRAM0 is full,
                               ; and cave/facility are never loaded concurrently, so
                               ; they share this map-script-index byte
wProceduralCemetery4CurScript:: db
wProceduralForestCurScript:: db
wRoguePokemon1:: db
wRoguePokemon2:: db
wRoguePokemon3:: db
; Phase 2R increment 8: the form index for each reward offer, parallel to the
; three species bytes above and in the same order.
;
; These exist because wSpawnForm CANNOT serve the purpose, which is not obvious:
; it is a single byte meaning "the form of the next mon to be created", but the
; reward screen names all three offers in ONE draw pass (RogueDrawRewardSlots)
; before any of them is created. A single global can only ever hold the last
; roll, so slots 1 and 2 would both be labelled with slot 3's form. The three
; offers are rolled together and picked from later, so the form has to be stored
; per offer and only copied into wSpawnForm once the player has chosen.
;
; In "Main Data" on purpose - the offers must survive a save-and-reload while
; the player is standing in the reward room, exactly like the species bytes.
wRoguePokemonForm1:: db
wRoguePokemonForm2:: db
wRoguePokemonForm3:: db
wRogueMap:: db

; scratch for GetRewardMonLevel's cross-bank table read - must NOT be wEvoDataBuffer
; or any other union member, since some callers (e.g. Daycare's withdraw text) still
; need wNameBuffer intact after calling GetRewardMonLevel
; POTENTIAL CUT if WRAM gets tight: only 2 bytes, but FarCopyData needs a real
; addressable WRAM destination (can't target registers/stack), so reclaiming
; this would mean pointing it at some other existing scratch buffer instead -
; safe only if that buffer is never live across GetRewardMonLevel's callers
; (re-review the note above before doing that, to avoid reintroducing the same
; union-clobbering bug class that caused the Mr. Mime name glitch)
wRewardLevelDataBuffer:: ds 2

; 32-bit bitfield: bit N = stage N visited this run (by index in RogueStageMapTable)
wVisitedStagesBitfield:: ds 4
; Bit constants: constants/ram_constants.asm BIT_ROGUE_* / BIT_WITCH_ACCEPTED / BIT_MINIBOSS_*.
;   bit 0 (BIT_ROGUE_GYM_NEXT)      - set on route entry, cleared on badge receipt;
;                                     route is next after this gym / gym is next after this route
;   bit 1 (BIT_ROGUE_FINAL_TRAINER) - set by GetRandRoster when the current trainer is the
;                                     final (5th route / 9th gym) trainer of the tier, signalling
;                                     GetRandRosterLoop to apply the level bonus and rarer class
;                                     distribution from trainer_difficulty_settings
;   bit 2 (BIT_ROGUE_TRADE_ACTIVE)  - trade offer is live for this RogueRewardMenu batch
;   bit 3 (BIT_WITCH_ACCEPTED)      - player accepted the active witch challenge
;   bits 4-5 (MINIBOSS_TYPE_MASK)   - offered mini-boss type, 2-bit field (see MINIBOSS_TYPE_SHIFT)
;   bit 6 (BIT_MINIBOSS_DOOR)       - which lobby door holds the mini-boss (0 = door 1, 1 = door 2)
;   bit 7 (BIT_MINIBOSS_ACTIVE)     - a mini-boss is active on the stage being entered
; All 8 bits are allocated - there is no free bit here for new state.
wRogueFlagsBitfield:: db
wRogueItem:: dw
; Random_Item_Selection's TM-ownership retry (AllTMCheck) recurses via jp on a
; hit; if every item in the forced class is already owned (e.g. Debug 2's
; all-TMs default forcing a gym's TM-only roll), it would retry forever with
; no way out. This caps the retries; past MAX_ITEM_SELECTION_RETRIES it just
; accepts the (possibly-owned) item instead of looping.
wItemSelectionRetryCount:: db
wRogueItem2:: dw  ; wild area pokeball 2-4 (custom_functions/procedural_cave_gen.asm) -
wRogueItem3:: dw  ; same single-byte-in-practice convention as wRogueItem above,
wRogueItem4:: db  ; nothing reads/writes the high byte of any of these, so item4's
; high byte is reclaimed below. The wild-area code indexes these by a 2-byte stride
; off wRogueItem (offsets 0,2,4,6) and only ever touches the low bytes, so keeping
; item4 at the same address with a db + db preserves that stride.
; Cemetery generator debug selector (poke via emulator, default 0):
; 0 = normal (dense fill), 1/4 = force procedural (dense fill),
; 2 = force procedural sparse plots, 3 = force prefab. Any other value
; behaves as normal. See CEMETERY_DESIGN_LAPTOP.md Section 5i. Reclaimed
; from item4's dead high byte, so WRAM0 does not grow; relies on the boot
; WRAM clear for its default of 0.
wProcCemDebugMode:: db
; Lobby door sign data: map IDs of the two staged stages currently behind each door
wLobbyDoor1StageMap:: db  ; door 1 (Y=7,X=11) — option 1 stage map ID
wLobbyDoor2StageMap:: db  ; door 2 (Y=8,X=11) — option 2 stage map ID
wRogueDoor1:: db
wRogueDoor2:: db
wRogueDoorSelection:: db
wBattleCount:: db
; Mini-boss framework run-state (see MINIBOSS_FRAMEWORK.md). Both live inside
; wGameProgressFlags so they are zeroed on new game (fresh run starts at 0) and
; saved. The 2 bytes are offset by shrinking the ds 40 padding below
; wGameProgressFlagsEnd (ds 40 -> ds 38) so WRAM0 stays net-zero. Transient
; per-selection state (offered type, which door, active-this-stage) lives in
; wRogueFlagsBitfield bits 4-7 at zero byte cost.
wRoutesSinceSpecial:: db ; non-special routes since the last special (miniboss OR wild area); drives the escalating chance
wMiniBossCount:: db       ; packed: count, which bosses are beaten, offer extension (MINIBOSS_COUNT_MASK
                    ; etc., ram_constants.asm). Never read or compare it unmasked
wWildAreaState:: db ; bits 0-2 and 7 = cave/forest/cemetery/facility cycle mask;
                    ; bits 3-4 = saturating wild-area offered-count (0-3) for the
                    ; >=2-per-run guarantee. Run-scoped: zeroed by FillMemory on new
                    ; game (inside wGameProgressFlags). See WILD_AREA_* in ram_constants.
wProcCemBossBattle:: db ; 1 = the next enemy-mon load is the cemetery ghost boss.
                    ; Set by ProceduralCemetery4's boss trigger, checked+cleared in
                    ; LoadEnemyMonData (PCemMaybeApplyGhostBoss) so only the boss mon
                    ; gets the ghost variant + move, not floor-4 wild encounters.
; Bridge System run-state (twice-per-run gift-room interludes; see
; custom_functions/bridge_selection.asm). Run-scoped (inside wGameProgressFlags:
; zeroed on new game, saved), offset by the ds below to stay net-zero WRAM0.
wBridgeOfferedLo:: db ; offered-this-run bitmask for bridge room indices 0-7
wBridgeState:: db ; bits 0-5 = offered-this-run mask for bridge room indices 8-13;
                  ; bits 6-7 = saturating bridge count (0-3) for the 2-per-run guarantee.
                  ; Packs to exactly 14 rooms; if the roster grows past 14, split the
                  ; count out to its own byte (shrink the ds below by 1 more).
                    ; Zeroed on new game (must default 0 - it gates every enemy load).
; Debug 2 only: low 5 bits hold a 1-based gym (1-8) or route (1-22) index
; to force onto each lobby door independently; 0 = random. Door 1 bits 6-7
; hold the one-shot encounter selector (0 normal, 1 bridge, 2 mini-boss,
; 3 wild area). Consumed after one lobby visit. See SelectAndPatchLobbyExit /
; Debug2ApplyRoundState.
wDebug2ForcedDoor1:: db
wDebug2ForcedDoor2:: db
; LEFTOVERS fraction level: heals 1/(16-level) of each mon's max HP.
; Level 0 = 1/16 ... level 15 = 1/1 (full heal). Increment to "upgrade" the item.
wHealAllItemLevel:: db

; PP_TONIC fraction level: restores 1/(16-level) of max PP for every move.
; Level 0 = 1/16 ... level 15 = 1/1 (full restore). Increment to "upgrade" the item.
wRestorePPItemLevel:: db

; KO_DEFIANCE remaining activations. 0 = exhausted (item stays in bag but does
; nothing). Does not auto-replenish; only increased by future upgrades.
wKODefianceUsages:: db

wroguenpctradegive:: db
wroguenpctradeget:: db
wroguenpctradedialogue:: db
wroguenpctradename:: ds NAME_LENGTH

wroguenpcsell:: db
; Phase 2R increment 8j: the salesman's offer needs its own form byte because its
; species lives in wroguenpcsell, NOT in wRoguePokemon1 - so it cannot share
; wRoguePokemonForm1 with the reward/trade/gift/boss paths. The offer persists in
; the lobby while the player does other things, so this is a deferred path and
; the form must be stored rather than left in wSpawnForm.
wroguenpcsellform:: db
wroguenpcclass:: db

wItemBonusRarity:: db

UNION
PCClerkText1::
	db ;TX_SCRIPT_MART
    db ;$9
PCClerkText1Items::
    db
    db
    db
    db
    db
    db
    db
    db
    db
    db
    db ;-1 ; end

PCClerkText2::
	db ;TX_SCRIPT_MART
    db ;$9
PCClerkText2Items::
    db
    db
    db
    db
    db
    db
    db
    db
    db
    db
    db ;-1 ; end
    
NEXTU

wProcCaveWildBudget::

NEXTU

wProcCemWildBudget::  ; per-floor wild battle budget for cemetery (same mechanic as cave)

NEXTU

wProcForestWildBudget:: ; forest wild battle budget (same mechanic as cave); never
                        ; concurrent with cave/cemetery, safe to share this byte

NEXTU

wProcFacilityWildBudget:: ; facility wild battle budget (same mechanic as cave); never
                          ; concurrent with cave/cemetery/forest, safe to share this byte
                          
NEXTU
wCurrentGiftGiver:: db
wGift1:: db
wGift2:: db
wGift3:: db

ENDU

; Lobby witch challenge/prize state. wWitchChallenge/wWitchPrize are re-rolled
; (or zeroed) every lobby entry; wWitchAccepted lives in wRogueFlagsBitfield
; (BIT_WITCH_ACCEPTED) since it's a plain flag, not a value.
;
; Challenge effect parameters share a union: only one challenge is ever
; active at a time, so only one of these interpretations is ever live.
; Prize effect parameters do NOT share a union: challenges vary in how long
; they last (some end with the current map, some linger for the rest of the
; run), so it's possible to complete more than one over a run and have more
; than one prize permanently active simultaneously - each needs its own byte.
wWitchChallenge:: db      ; 0 = no witch/challenge this lobby visit, 1-NUM_WITCH_CHALLENGES = challenge id
wWitchPrize:: db          ; 0 = none, 1-NUM_WITCH_PRIZES = prize id, rolled independently of the challenge

; --- Run-scoped earned state. NOT events: these are ordinary run state, so they
; --- live here rather than being aliased onto dead event bits.
; Both sit inside wGameProgressFlags, so they are saved AND zeroed on new game.
; Current WRAM headroom covers these fields without changing any Pokémon
; structure. The selected-Pokémon registry below is intentionally sparse:
; BRIDGE_PER_RUN is two, so it costs only two owner/effect pairs (4 bytes).
; Both are wiped on blackout by RogueOnBlackout (custom_functions/credit_popup.asm).

; Which of the four 1.125x stat boosts the player has earned this run. Replaces
; wObtainedBadges as the source for ApplyEarnedStatBoosts / ApplySingleEarnedStatBoost -
; BADGES NO LONGER GRANT THESE. The witch's PRIZE_SPECIAL_BOOST grants SPECIAL;
; the planned bridge work grants ATTACK/DEFENSE/SPEED.
; Bits MUST stay contiguous and in wBattleMonAttack..Special order: the boost
; loop reads this byte once and shifts through bits 0-3.
;   bit 0 attack, bit 1 defense, bit 2 speed, bit 3 special (bits 4-7 spare)
wEarnedStatBoosts:: db

; Bridge bonuses owned for the current run. Saved with Main Data, cleared by
; both new-game initialization and RogueResetRunState's blanket clear.
; Individual mechanics test these through BridgeHasGlobalEffect. The three
; badge-style rewards are also mirrored into wEarnedStatBoosts when granted.
wBridgeGlobalEffects:: flag_array NUM_BRIDGE_GLOBAL_EFFECTS
wBridgeGlobalEffectsEnd::
ASSERT wBridgeGlobalEffectsEnd - wBridgeGlobalEffects == BRIDGE_GLOBAL_EFFECT_BYTES

; Sparse selected-Pokémon bridge effects. Each pair is [owner, effect]. Owner 0
; means the slot is empty. Party and box owners are stable across box changes;
; transfer/swap/removal hooks maintain the owner when a mon moves or compacts.
; No party_struct or box_struct bytes are added. See
; custom_functions/bridge_selected_effects.asm.
wBridgeSelectedEffects::
wBridgeSelectedEffectOwner1:: db
wBridgeSelectedEffect1::      db
wBridgeSelectedEffectOwner2:: db
wBridgeSelectedEffect2::      db
; Records 3-4 (schema 23, 2026-11-19): Endless and the resurrection NPC need
; more than BRIDGE_PER_RUN. Inserted here so the array stays contiguous; every
; later saved field moved up 4 (migration bridgeRecordsAdded).
wBridgeSelectedEffectOwner3:: db
wBridgeSelectedEffect3::      db
wBridgeSelectedEffectOwner4:: db
wBridgeSelectedEffect4::      db
wBridgeSelectedEffectsEnd::
ASSERT wBridgeSelectedEffectsEnd - wBridgeSelectedEffects == BRIDGE_SELECTED_RECORD_SIZE * BRIDGE_SELECTED_RECORD_COUNT

; Which permanent witch prizes have been earned this run, one bit per prize id:
; bit (PRIZE_x - 1), so prizes 1-10 occupy bits 0-9 across these two bytes and
; bit 10 records a completed legendary trade; bits 11-15 are spare.
; Every permanent prize's effect hook tests THIS, never
; wWitchPrize - that byte only says which prize is on OFFER this lobby visit.
wWitchPrizesEarned:: dw

UNION
wWitchLevelBonus:: db     ; CHALLENGE_INCREASED_LEVELS: added to enemy levels;
                         ; CHALLENGE_LEGENDARY_BOSS: cached eligible-door mask
NEXTU
wPartyLimit:: db          ; CHALLENGE_PARTY_LIMIT: max party size (default PARTY_LENGTH)
NEXTU
wBattleTurnLimit:: db     ; CHALLENGE_TURN_LIMIT: turns before HP drain begins
wBattleTurnCount:: db     ; CHALLENGE_TURN_LIMIT: current turn count this battle
ENDU

wRewardClassBonus:: db    ; prize a: added to reward mon class arg
wItemClassBonus:: db      ; prize b: added to item tier
wMoneyMultiplier:: db     ; prize c: multiplier for wAmountMoneyWon
wPrizeExpBoost:: db       ; prize d: extra BoostExp pass in GainExperience
; wPrizeCritBoost/wPrizeAccBoost (prizes e/f reserved magnitude bytes) were
; declared but never read - both prizes use fixed magnitudes directly in code
; (matching the same precedent already set by prizes c/d, see
; project-witch-challenge-plan memory), so these 2 bytes were deleted and
; reused below for Phase 2 fusion scratch (WRAM0 is nearly full).

wFusionSecondarySpecies:: db  ; 0 = no fusion active this run; else = secondary mon's species ID
; Dynamic max-base fusion stats (Phase 2). Transient scratch: PrepareFusionCalcStats
; sets it immediately before CalcStats, and _CalcStats auto-clears byte 0 when
; the recalc finishes. Read only by _CalcStat during that one call.
; SAVED: yes - this sits inside the wGameProgressFlags / wMainData region, so it
; IS written to SRAM (5 wasted save bytes). Intentional: staying in that block
; guarantees it's ZEROED on new game, which the sentinel below depends on, and
; WRAM0/HRAM had no spare unsaved-but-zeroed byte to relocate it to. At save time
; byte 0 is always 0 (auto-cleared after every recalc), so the loaded value is a
; harmless 0 = "not active" - no correctness cost, just the wasted save bytes.
; SENTINEL: byte 0 (HP) doubles as the "is this CalcStats call for the fusion
; mon" flag - 0 is impossible for any real species' base HP, so 0 safely means
; "not active" (no spare byte existed for a dedicated flag). The zero-on-new-game
; guarantee above is what makes byte 0 reliably 0 for any CalcStats caller that
; ISN'T wrapped with PrepareFusionCalcStats (enemy mons, single-stat CalcStat,
; etc.); wrapped callers set it, _CalcStats clears it right after.
wFusionSecondaryBaseStats:: ds NUM_STATS  ; secondary's BASE_HP..BASE_SPC only
                               ; (index 0=HP..4=SPC - NOTE this is offset by
                               ; one from wMonHeader's own 1=HP..5=SPC
                               ; convention; _CalcStat's hook accounts for
                               ; this, see calc_stats.asm), pre-cached via
                               ; CacheFusionSecondaryBaseStats so _CalcStat
                               ; never needs to call GetMonHeader mid-read

; Credits currency (see CREDITS_SYSTEM_PLAN_PC.md). Credits themselves live in
; wPlayerCoins; these are run-scoped state, above wGameProgressFlagsEnd so they
; zero on new game.
wCreditsEarnedThisRun:: db   ; tally for the respawn popup; nonzero IS "popup pending"
; The two gym doors of a gym-next lobby (player feedback #1, 2026-10-09), latched
; on the first gym-next lobby visit and kept across re-entries and saves until a
; badge is won (RogueAwardCurrentGymBadge clears it). Bit layout: GYM_CHOICE_*
; (constants/ram_constants.asm). Door 1 is revealed, door 2 hidden until the
; Psychic is paid; with one unbeaten gym left both fields hold the same slot and
; that single door starts hidden. Took the `ds 1` left by wExpAllLevel (retired
; 2026-09-28), so no address moved; save schema 7 zero-fills it for old saves.
wGymChoice:: db

; General-purpose second rogue-run bitfield: wRogueFlagsBitfield (above) has
; zero free bits (see its own comment), so new run-scoped flags land here
; instead of on that byte. As of 2026-09-11 this byte is FULL: bits 0-1 below,
; bits 2-6 imported from Shin Red's hFlagsFFFA, bit 7 taken by Phase 4b. (The
; note that used to sit here claiming "6 of its 8 bits are still free" was
; stale - the hFlagsFFFA bits documented right below it were already live in
; engine/gfx/palettes.asm and custom_functions/func_gamma.asm.) The next
; run-scoped flag needs a new byte; see WRAM_BIBLE.md §0/§K for headroom.
; Document every bit here as it's claimed; do not add a bit without a comment.
;   bits 0-1: Credit Exchange slot pulls USED this run (0-3, see
;             engine/slots/slot_machine.asm MainSlotMachineLoop and
;             custom_functions/credit_popup.asm RogueOnBlackout, which
;             clears them on the next blackout - i.e. bits, not "remaining",
;             so an untouched/new-game byte already means "3 available")
; the below is from hFlagsFFFA from Shinred
;bit 2 - When set, the CopyData function will only copy when safe to do so for VRAM
;bit 3 - When set, the enhanced GBC overworld BG Map Attributes are being used, was bit 4 in Shinred hFlagsFFFA
;bit 4 - When set, enhanced GBC overworld BG Map Attributes should not be done during RunDefaultPaletteCommand
;bit 5 - DMARoutine will not run in Vblank while this bit is set, was bit 0 in Shinred hFlagsFFFA
;bit 6 - BGmap update functions will not run in Vblank while this bit is set
;   bit 7: BIT_ROGUE_DEEP_FLOOR (2026-11-17): the player is on the cave's deep
;          floor (custom_functions/cave_deep_floor.asm). Was BIT_ROGUE_PREDICT_BADGES
;          until 2026-10-09 (the trainer card's badge-slot reveal, now in
;          wGymChoice), then unused and never set.
wRogueFlagsBitfield2:: db

; Key Item Effects (see KEY_ITEM_EFFECTS_PLAN_PC.md). Run-scoped state, above
; wGameProgressFlagsEnd so it zeroes on new game. sElementBoyType/
; sKeyItemTiers (SRAM) are the source of truth; the two ELEMENT BOY bytes here are
; caches resolved once at battle start (see ApplyKeyItemTierEffects /
; RogueOnBlackout), not general-purpose mirrors - see the plan doc for why a
; full WRAM mirror of the SRAM tier/active bits was rejected.
wElementBoyType::        db   ; cached ELEMENT BOY type, $FF = none/inactive
wElementBoyDamageBonus:: db   ; cached percent bonus, 0 = no boost this battle
; Dice charges remaining (not "used", unlike wRogueFlagsBitfield2's slot-pull
; bits) - a fresh/new-game byte reading 0 correctly means "own no dice yet".
; bits 0-1 = DOOR_DICE, bits 2-3 = MON_DICE, bits 4-5 = ITEM_DICE (0-3 each).
; Refilled to 1+tier per die by RogueOnBlackout (custom_functions/credit_popup.asm).
wDiceCharges::      db
wStatExpPasses::    db   ; scratch: STAT_BOOSTER pass count, set once per GainExperience call
; ELEMENT BOY encounter-bias retry budget, set once per Random_Pokemon_Selection
; call (1 normally, 16 during starter selection) and spent by
; RogueElementBoyShouldRerollSpecies. Scratch, not persistent state.
wElementBoyRerollsLeft:: db

; ============================================================================
; Gym-leader expansion run state (GYM_LEADER_EXPANSION_PLAN.md, Phase 0d).
;
; Placed ABOVE wGameProgressFlagsEnd deliberately, which buys both properties
; this block needs:
;   - saved, because it is inside wMainData, and a run spans play sessions;
;   - bulk-zeroed on new game by init_player_data.asm's FillMemory, so an
;     all-zero read is a correct "no lineup rolled yet" and no field needs a
;     sentinel. (Below the boundary it would be saved but NOT zeroed - see the
;     wElite4Order comment just past the label for a field that accepts that.)
;
; 23 bytes taken from WRAM0's free span, NOT from the `ds` below the boundary:
; that padding well is down to `ds 5` and cannot fund this, while WRAM0 itself
; had 209 free bytes as of the 2026-09-10 build (one span, $de2f-$deff, all
; three ROMs). This does shift saved offsets, i.e. it invalidates older .sav
; files - accepted per WRAM_BIBLE.md's project decision on save-breaking.
;
; INERT until Phase 7 wires the rollers and Phase 4 the trainer card. Declared
; now so Phases 2/4/6/7 can be written against fixed addresses, and so the
; save/load path can be proven before anything depends on it.
;
; PHASE 7 LANDED: wRunElite4 and wRunChampion are live, rolled by
; RollElite4AndChampion (custom_functions/final_sequence.asm) when the Victory
; Road Rival falls. wElite4Order, the 0-23 permutation index this block replaced,
; is retired to padding just below the boundary.

; Which gym leader fills each of the 8 badge slots this run, as a trainer class
; id (not an OPP_ id - add OPP_ID_OFFSET when writing wCurOpponent). Rolled once
; at run start from the 8 Kanto leaders, plus the 8 Johto leaders when the Johto
; species group is enabled. 0 = slot unrolled.
wRunGymLineup::   ds 8

; The same leaders in DEFEAT order, appended one per gym victory at index
; popcount(wObtainedBadges) BEFORE the new badge bit is set. This is what the
; trainer card renders, so beating Sabrina first puts her badge in slot 1.
wBadgeSlotOrder:: ds 8

; The four Elite Four members drawn for this run, as trainer class ids, in room
; order. Replaced wElite4Order's 0-23 index into Elite4OrderTable in Phase 7.
; Drawn from Lorelei/Bruno/Agatha/Lance, plus Koga/Will/Karen when the Johto
; species group is enabled, minus Koga if he or Janine stood in a gym this run.
wRunElite4::      ds 4

; This run's Champion, as a trainer class id: RIVAL3, LANCE (Johto, and only if
; he missed the Elite Four draw), PROF_OAK (Kanto Time Warp), or RED_CHAMPION or
; GREEN_CHAMPION (the AI beaten).
wRunChampion::    db

; One bit per pool leader (16 leaders, bit = pool index) marking leaders already
; used, so an exhausted lineup re-rolls from the unused half rather than
; repeating. Distinct from wObtainedBadges, which tracks progress WITHIN a run;
; this tracks which leaders a player has already faced ACROSS lineups.
wGymsUsedMask::   dw

wGameProgressFlagsEnd::

; RETIRED in Phase 7. This was wElite4Order, a 0-23 index into the 24-row
; Elite4OrderTable; both are gone, replaced by wRunElite4 above (four trainer
; class ids in room order) and RollElite4AndChampion in final_sequence.asm.
;
; The byte is kept as padding rather than deleted ON PURPOSE. Removing it would
; shift every saved address below this point, which invalidates save files for
; no benefit and drifts the smoke suite's RNG - the same reason new bytes are
; taken from `ds` gaps rather than appended (project_wram_take_padding_not_append).
; CLAIMED 2026-09-16 by wStageEvent below - this slot was the one advertised
; here as "available for the next field that needs a saved-but-not-auto-zeroed
; byte", and consuming it in place costs zero WRAM0 bytes and shifts nothing.

; Procedural stage event for the wild area currently offered by the lobby
; (Phase 7). Type in bits 0-2, lifecycle phase in bits 3-4, "stole an item
; rather than a mon" in bit 5 - see the STAGE_EVENT_* block in
; constants/ram_constants.asm for the full layout.
;
; Rolled by StageEventRoll (custom_functions/wild_area_selection.asm) and
; cleared at the top of SpecialEncounterRollAndAssign, so it is rewritten on
; EVERY lobby selection, including the gym-next and first-route ones that
; return before rolling anything. That explicit clear is load-bearing: this
; byte sits BELOW wGameProgressFlagsEnd, so the run-reset FillMemory over
; wGameProgressFlags..wGameProgressFlagsEnd does NOT sweep it, and it is
; inside wMainData so a Continue restores whatever the save held.
; Also disarmed on loading a lobby door's NON-wild-area destination
; (StageEventDisarmOnOtherStage, 2026-10-06), so taking the other door does
; not carry an armed event through that stage.
wStageEvent:: db

; Second options byte, for the extra options menu (SELECT on the OPTION screen).
; Deliberately NOT extra bits on wOptions: bits 0-3 of that byte are consumed by
; home/print_text.asm:17 (`and $f`, four bits, not the three TEXT_DELAY_MASK
; suggests), and SetCursorPositionsFromOptions does `and $3f` then IsInArray over
; TextSpeedOptionData, so any nonzero value in bits 3-5 runs past the table
; terminator. A separate byte avoids both hazards entirely.
; Inside wMainData so it is saved, but BELOW wGameProgressFlagsEnd so it is NOT
; auto-zeroed on new game - InitOptions writes it explicitly instead, the same
; way it already seeds wOptions.
;   bits 0-2: DIFFICULTY_MASK - enemy level difficulty (LEVELS row, extra options menu).
;   bit 3: unused.
;   bits 4-5: SOUND_MASK2 - sound mode (Shin Red import Phase 2.11).
;             0=MONO, 1=EARPHONE1, 2=EARPHONE2, 3=EARPHONE3. Read by
;             Audio1_ApplyMonoStereo (audio/engine_1.asm), set by the AUDIO
;             row in the extra options menu (engine/menus/extra_options.asm).
;   bit 6: enhanced CGB overworld colors (default on)
;   bit 7: ShinRed 60 FPS/double-speed mode (default on)
wOptions2:: db

wRGB:: ds 3
; former hRGB in shinred

; Phase 7e scratch: the party slot StageEventRebuildStolenMon is filling. It
; has to survive three CopyData calls, an AddNTimes and a farcall, all of which
; clobber every register pair, so it cannot live in one.
;
; CARVED IN PLACE from the dead pad below (ds 5 -> ds 4), which is why it costs
; ZERO WRAM0 bytes and shifts NO later address - the pad absorbs it and nothing
; sits between the two. Same discipline as wStageEvent above
; (project_wram_take_padding_not_append). Transient within a single routine, so
; it needs no clear anywhere.
wStageEventScratch:: db

; Third saved options byte (Ironman mode). CARVED IN PLACE from the dead pad
; below (ds 4 -> ds 3): zero WRAM0 cost, no later address shifts. Same lifecycle
; as wOptions2 above: saved, NOT auto-zeroed on new game, seeded by InitOptions_
; and carried across PrepareOakSpeech's fill.
;   bit 0: BIT_IRONMAN - any party mon that faints is released (custom_functions/ironman.asm)
;   bits 1-2: BATTLE_SPEED_MASK; bit 3: BIT_EXP_SHARE
;   bit 4: BIT_REDUCED_ANIM - no screen shakes/waves/flashes (see constant)
;   bit 5: BIT_GBC_GAMMA - Enhanced Colors runs GBCGamma (ENH GAMMA option)
;   bit 6: BIT_BAG_SORT_ALPHA - field bag ordering preference
;   bits 6-7: unused.
wOptions3:: db

; Form of the species in wroguenpctradeget, for every TRADE_FOR_RANDOM caller of
; RogueDoInGameTradeDialogue: the reward trade roll, the lobby/forest-rest-house
; trader (PCTraderSuperNerdSetup) and the legendary trade (always 0). Each one
; writes it alongside the rest of the wroguenpctrade* block; the trade reads it
; for the offer's name and the received mon (engine/events/in_game_trades.asm).
; It cannot sit in that block, which is a streamed 14-byte TradeMons record.
; CARVED IN PLACE from the dead pad below (ds 3 -> ds 2): zero WRAM0 cost, no
; later address shifts (2026-10-13).
wroguenpctradeform:: db

; Endless mode (ENDLESS_MODE_CHECKPOINT_A.md). CARVED IN PLACE from the last two
; bytes of the dead pad below (ds 2 -> ds 0): zero WRAM0 cost, no later address
; shifts, so loss_recovery.asm's region ASSERTs still hold (schema 14,
; 2026-10-28). Saved, but BELOW wGameProgressFlagsEnd, so the run-reset and
; new-game FillMemory do NOT sweep them: RogueResetRunState and InitPlayerData
; each zero both explicitly.
; Circuits completed beyond the first this run. 0 = the ordinary run, and every
; non-Endless path behaves exactly as before; nonzero IS "Endless active".
; Saturates at $ff rather than wrapping.
wEndlessDepth:: db
; Reserved for Endless checkpoints C-E; all bits unused and zero. (A planned
; "arrival pending" bit was dropped: accepting the continuation does not save
; in the Hall of Fame, so no Continue routing ever needs one.)
wEndlessFlags:: db

	; was ds 2; both bytes carved in place for wEndlessDepth/wEndlessFlags above.
	; was ds 3; 1 byte carved in place for wroguenpctradeform above.
	      ; was ds 4; 1 byte carved in place for wOptions3 above.
	      ; was ds 5; 1 byte carved in place for wStageEventScratch above.
	      ; was ds 36 on master. Shrunk by 10 to offset the procedural-cave merge's
	      ; net WRAM0 growth (3 CurScript bytes minus 1 reclaimed ds, wRogueItem2-4 +
	      ; wProcCemDebugMode, wProcCavePreloadReady, +1 wEventFlags byte from the
	      ; relocated EVENT_BEAT_PC_BOSS). This ds is dead padding below
	      ; wGameProgressFlagsEnd (unnamed, never read/written), so shrinking only
	      ; shifts saved offsets (save-break, acceptable per WRAM_BIBLE.md) with zero
	      ; runtime effect. Tune this number if the linker reports a WRAM0 overflow.
	      ; -3 more for wCreditsEarnedThisRun + wRogueFlagsBitfield2 + wExpAllLevel (Credits system), still net-zero WRAM0
	      ; -1 more for wWildAreaState (wild-area door integration), still net-zero WRAM0
	      ; -1 more for wProcCemBossBattle (cemetery ghost boss flag), still net-zero WRAM0
	      ; -2 more for wBridgeOfferedLo + wBridgeState (Bridge System), still net-zero WRAM0
	      ; -4 more for wElementBoyType + wElementBoyDamageBonus + wDiceCharges + wStatExpPasses
	      ;   (Key Item Effects), still net-zero WRAM0
	      ; -1 more for wElementBoyRerollsLeft (ELEMENT BOY encounter bias), still net-zero WRAM0
	      ; -1 more for wEventFlags growing by 13 bits / 1 byte (ELEMENT BOY one-time
	      ;   grant messages, constants/event_constants.asm), still net-zero WRAM0
	      ; -1 more for wPlayerAppearance (selectable player character), still net-zero WRAM0
	      ; -1 more for wOptions2 (extra options menu, Shin Red import Phase 0), still net-zero WRAM0
          ; -3 for wRGB
          ; -3 more for wEarnedStatBoosts + wWitchPrizesEarned (witch permanent
          ;   prizes / earned stat boosts), still net-zero WRAM0
          ; +264 RECLAIMED: wEventFlags compaction (WRAM_BIBLE.md B2). NUM_EVENTS
          ;   went 2623 -> a pinned 512, so the flag_array went 328 -> 64 bytes.
          ;   That ended the net-zero bookkeeping this ds existed for: WRAM0 went
          ;   from 1 free byte to 265 ($0109 TOTAL EMPTY). New variables can now
          ;   just be declared; there is no longer any need to shrink this pad to
          ;   pay for them. constants/event_constants.asm is generated - see
          ;   tools/gen_event_constants.py.

; Which trainer class the player looks like: index into PlayerAppearanceTable
; (data/player/appearance.asm). 0 = PLAYER_APPEARANCE_RED, so the zero-fill in
; PrepareOakSpeech (wPlayerName..wBoxDataEnd covers this address) already gives a
; valid default on every new game, including the debug .skipSpeech path.
wPlayerAppearance:: db

wObtainedHiddenItemsFlags:: flag_array MAX_HIDDEN_ITEMS

wObtainedHiddenCoinsFlags:: flag_array MAX_HIDDEN_COINS

; $00 = walking
; $01 = biking
; $02 = surfing
wWalkBikeSurfState:: db

; Permanent run records, carved from saved padding. First three HH:MM:SS
; entries here, last two after wTrainerHeaderPtr. Outside the run reset.
wRunRecordCount:: db
wRunRecordsFirst:: ds 9

wTownVisitedFlag:: flag_array NUM_CITY_MAPS

; starts at 502
wSafariSteps:: dw

; item given to cinnabar lab
wFossilItem:: db
; mon that will result from the item
wFossilMon:: db

; Form (0 = base) of the starter the player took in Oak's Lab, the partner of
; wPlayerStarter's species. Both are written by RivalPickStarter; Oak's champion
; text publishes them as the form context before naming the starter. Carved
; from the ds 2 pad here (saved; schema 5).
wPlayerStarterForm:: db

; Highest heat of any Hall of Fame clear (schema 21, carved from this saved
; pad): the run challenges' weights plus Ironman and difficulty, set by
; RunChallengesCommitClear. Kept for life. custom_functions/run_challenges.asm.
wBestHeat:: db

; trainer classes start at OPP_ID_OFFSET
wEnemyMonOrTrainerClass:: db

wPlayerJumpingYScreenCoordsIndex:: db

wRivalStarter:: db

; Low nibble: which ball (ROGUE_STARTER_POKEBALL_1/2/3) the rival picked.
; High nibble: its form index (older saves used only 1..3, hence base form). Must live in
; stable WRAM, NOT a union: it has to survive the frames between the pick and
; the rival's walk finishing. Claimed from the anonymous ds 1 padding that used
; to sit here, so WRAM0 usage is unchanged.
wRivalStarterBallSpriteIndex:: db

wPlayerStarter:: db

; sprite index of the boulder the player is trying to push
wBoulderSpriteIndex:: db

wLastBlackoutMap:: db

; destination map (for certain types of special warps, not ordinary walking)
wDestinationMap:: db


; used to store the tile in front of the boulder when trying to push a boulder
; also used to store the result of the collision check ($ff for a collision and $00 for no collision)
wTileInFrontOfBoulderAndBoulderCollisionResult:: db

; destination map for dungeon warps
wDungeonWarpDestinationMap:: db

; which dungeon warp within the source map was used
wWhichDungeonWarp:: db

; Permanent furthest-run table (schema 19), carved from saved padding: five
; (wEndlessDepth, wBattleCount) pairs, best first, all zero = unused. First four
; here, the fifth after wCompletedInGameTradeFlags. Outside the run reset and in
; the loss record's tail, like wRunRecordsFirst. custom_functions/run_records.asm.
wFurthestRunsFirst:: ds 8

wStatusFlags1:: db
; Run challenge badges (schema 21): bit RUN_CH_* set once a run is cleared at
; the Hall of Fame with that challenge on. RUN_CH_ 0-7 here, 8-15 in
; wChallengeBadgesHi; the extras (no toggle, or combinations) in
; wChallengeBadges2. Three single saved vanilla pads between the status flags,
; kept for life. custom_functions/run_challenges.asm.
wChallengeBadges:: db
wStatusFlags2:: db
wCableClubDestinationMap::
wStatusFlags3:: db
wStatusFlags4:: db
wChallengeBadgesHi:: db ; see wChallengeBadges
wStatusFlags5:: db
wChallengeBadges2:: db ; BIT_CHBADGE_*; see wChallengeBadges
wStatusFlags6:: db
wStatusFlags7:: db
wElite4Flags:: db
; This run's broken run-challenge badge conditions (schema 21, carved from the
; saved pad here): bits BIT_CHBADGE_IRONMAN/SET_STYLE, plus the lowest
; difficulty heat seen + 1 in bits 6-7. Cleared at run start, not by the reset.
; custom_functions/run_challenges.asm.
wRunChallengeBroken:: db
wMovementFlags:: db

wCompletedInGameTradeFlags:: dw

wFurthestRunsLast:: ds 2 ; the fifth entry; see wFurthestRunsFirst

wWarpedFromWhichWarp:: db
wWarpedFromWhichMap:: db

; Special collection flags (schema 19), one bit per SPECIAL_* identity: owned
; only, kept for life. Carved from saved padding: 16 slots, 14 in use.
wSpecialCollected:: ds 2

wCardKeyDoorY:: db
wCardKeyDoorX:: db

; The run challenges chosen at the Dorm PC (schema 21), bit RUN_CH_*, read with
; the run_challenge macro. Editable only between runs; NOT cleared by the run
; reset, so the next run starts with the same choice. Carved from saved padding
; (ClearVariablesOnEnterMap zeroes only the two card key bytes above).
wRunChallenges:: ds 2

wFirstLockTrashCanIndex:: db
wSecondLockTrashCanIndex:: db

wEventFlags:: flag_array NUM_EVENTS


UNION
wGrassRate:: db
wGrassMons:: ds WILDDATA_LENGTH - 1

	ds 8

wWaterRate:: db
wWaterMons:: ds WILDDATA_LENGTH - 1

NEXTU
; linked game's trainer name
wLinkEnemyTrainerName:: ds NAME_LENGTH

	ds 1

wSerialEnemyDataBlock:: ; ds $1a8

	ds 9

wEnemyPartyCount:: db
wEnemyPartySpecies:: ds PARTY_LENGTH + 1

wEnemyMons::
; wEnemyMon1 - wEnemyMon6
FOR n, 1, PARTY_LENGTH + 1
wEnemyMon{d:n}:: party_struct wEnemyMon{d:n}
ENDR

wEnemyMonOT::
; wEnemyMon1OT - wEnemyMon6OT
FOR n, 1, PARTY_LENGTH + 1
wEnemyMon{d:n}OT:: ds NAME_LENGTH
ENDR

wEnemyMonNicks::
; wEnemyMon1Nick - wEnemyMon6Nick
FOR n, 1, PARTY_LENGTH + 1
wEnemyMon{d:n}Nick:: ds NAME_LENGTH
ENDR

NEXTU
; Bag pocket display buffers — mutually exclusive with enemy/wild/link data above.
; OVERWORLD ONLY: the field bag, the mart's sell list, the key-item PC and the
; Credit Exchange. The enemy party (member B) is dead there. Nothing that is on
; screen during a battle may be built here: the battle ITEM list has its own
; wBattleItemList for exactly that reason (bug B4, BAG_SYSTEM_OVERVIEW_2026-10-03.md).
; Zero net WRAM cost.
;
; Format: count + {item_id, qty} pairs + $FF, for every pocket including TMs
; (qty 1, its display suppressed by BIT_TM_POCKET in PrintListMenuEntries).
	; 73-byte pad so the pocket buffers start at wEnemyMon2's offset (union base+73).
	; This clears BOTH overworld-live and wild-battle-live state of the other two
	; union members:
	;   - member A wild data: wGrassRate/wGrassMons/wWaterRate/wWaterMons = base+0..49
	;     (read every overworld step). Building a pocket in the field must not touch it.
	;   - member B wEnemyMon1 = base+29..72, the only enemy mon live in a WILD battle.
	; Buffers therefore land in wEnemyMon2..6 / OT / nicks (base+73+), which are dead
	; in the overworld and unused in wild battles, so the bag can never corrupt the
	; field's wild data or the active wild mon. Zero WRAM cost: member C stays smaller
	; than the 425-byte enemy member that sets the union size. (The trainer-battle
	; overlap with benched mons wEnemyMon2..6 is gone: the battle list moved out.)
	; The ASSERT after ENDU guards this invariant at build time.
	; wPocketListWritePtr/wPocketListCount no longer live here — they were moved to
	; free WRAM0 (the wTempoModifier tail near the top of this file) to fix a separate
	; wGrassRate-aliasing bug.
	ds 73
wTMPocketBuf::      ds 128  ; 1 + 55×2 + 1 = 113 bytes; 128 for slack
; WRAM tightening options if space is ever needed:
;   A) Switch to 1-byte-per-entry (no qty) + PRICEDITEMLISTMENU format → 57 bytes.
;      Requires fixing PrintListMenuEntries advance (currently assumes 2 bytes/entry)
;      and .switchBagPocket ITEMLISTMENU check. See custom_functions/tm_bag.asm.
;   B) Custom display function reading sTMBitfield directly → 0 bytes (no buffer).
; Sized for 15 key items (the Credits system adds 11 to the existing 4).
; BuildKeyItemPCWithdrawList (custom_functions/key_item_pocket.asm:343) lists
; every OWNED item, so the old ds 10 would overrun into wRecoveryPocketBuf.
wKeyItemPocketBuf:: ds 34   ; 1 + 15×2 + 1 = 32 bytes, 34 for slack
; count byte + {item, qty} per table entry + $ff. Sized from the tables, not the
; saved slots: only owned table entries are ever listed.
wRecoveryPocketBuf:: ds 1 + NUM_RECOVERY_ITEMS * 2 + 1  ; 44
wStatPocketBuf::    ds 1 + NUM_STAT_ITEMS * 2 + 1       ; 38 (was 32 while the constant said 15)
wValuablePocketBuf:: ds 1 + NUM_VALUABLE_ITEMS * 2 + 1  ; 10
; Credit Exchange vendor stock (engine/events/credit_mart.asm): count + up to
; 15 one-byte item ids + $ff terminator. Cannot share wItemList (ds 16) - the
; upgrade vendor lists every owned key item, which overflows it at 15 owned.
; Lives here because this union is shadowed by the 425-byte enemy party, so it
; costs zero real WRAM0; the vendor only ever runs in the overworld, where the
; enemy party and wild-encounter data are both dead.
wCreditItemList::   ds 18
ENDU

; The pocket buffers share this union with the wild-encounter data (member A) and
; the enemy party (member B). Building a pocket in the field must not touch the
; wild data, and building it in a wild battle must not touch the active enemy mon
; (wEnemyMon1). Both hold iff the buffers start at or after wEnemyMon2. See the
; ds 73 pad comment above.
ASSERT wTMPocketBuf >= wEnemyMon2, "pocket buffers must start past wEnemyMon1 (overworld + wild-battle safety)"


wTrainerHeaderPtr:: dw

wRunRecordsLast:: ds 6 ; last two HH:MM:SS entries, formerly saved padding

; the trainer the player must face after getting a wrong answer in the Cinnabar
; gym quiz
wOpponentAfterWrongAnswer:: db

; index of current map script, mostly used as index for function pointer array
; mostly copied from map-specific map script pointer and written back later
wCurMapScript:: db

; wBattleCount snapshot at deposit time, one per daycare slot (gentleman = 1,
; lobby lady = 2). Carved from the pad that followed (was ds 7): must outlive
; the conversation, a save and a power cycle, so not union scratch.
wDayCareDepositBattleCount:: db
wDayCareDepositBattleCount2:: db

; Independent per-run clock in saved padding. 0=idle, 1=running, 2=won.
wRunTimerState:: db
wRunTimerHours:: db
wRunTimerMinutes:: db
wRunTimerSeconds:: db
wRunTimerFrames:: db

wPlayTimeHours:: db
wPlayTimeMaxed:: db
wPlayTimeMinutes:: db
wPlayTimeSeconds:: db
wPlayTimeFrames:: db

wSafariZoneGameOver:: db

wNumSafariBalls:: db


; 0 if no pokemon is in the daycare
; 1 if pokemon is in the daycare
wDayCareInUse:: db

wDayCareMonName:: ds NAME_LENGTH
wDayCareMonOT::   ds NAME_LENGTH

wDayCareMon:: box_struct wDayCareMon

wDayCareInUse2:: db

wDayCareMonName2:: ds NAME_LENGTH
wDayCareMonOT2::   ds NAME_LENGTH

wDayCareMon2:: box_struct wDayCareMon2


; Raw stage-event theft SRAM is live state, not the battery-save transaction.
; SaveMainData captures it here; LoadMainData restores it only after checksum
; validation. Keep the entire holder, including its validity tag and names.
wStolenSaveSnapshot:: ds 57

; Dedicated rental record, saved with the Pokemon and theft snapshot.
; Explicitly cleared on true new game and at run reset (outside run flags).
wRentalRecord::
ASSERT wRentalRecord - wStolenSaveSnapshot == sStolenRecordEnd - sStolenRecord
wRentalState:: db
wRentalOwner:: db
wRentalZone:: db
wRentalFlags:: db
wRentalOfferSpecies:: db
wRentalOfferForm:: db
wRentalOfferClass:: db
wRentalOfferLevel:: db
wRentalOfferSource:: db
wRentalOfferMoves:: ds NUM_MOVES
wRentalOfferDVs:: ds 2
wRentalOfferFlags:: db
wMainDataEnd::
ASSERT wMainDataEnd - wRentalRecord == 16

; Unsaved identity sidecar for an archived fusion loaded as the final AI's
; party. The party record itself carries the fusion bit, form, moves, types,
; stats and DVs; only the released secondary's identity is absent from it.
SECTION "Final AI Fusion State", WRAM0
wFinalAISecondarySpecies:: db
wFinalAISecondaryForm:: db

; Unsaved. AIGetCritThreshold's one-entry cache of the attacker's base Speed,
; keyed on species and MON_CATCH_RATE's form bits (the only inputs the header
; row depends on), so a repeat lookup skips PublishFormContext + GetMonHeader.
; Species 0 = empty; AIClearDecisionCaches empties it once per decision.
SECTION "AI Crit Cache", WRAM0
wAICritCacheSpecies:: db
wAICritCacheForm:: db
wAICritCacheSpeed:: db


SECTION "Current Box Data", WRAM0

wBoxDataStart::

wBoxCount:: db
wBoxSpecies:: ds MONS_PER_BOX + 1

wBoxMons::
; wBoxMon1 - wBoxMon20
FOR n, 1, MONS_PER_BOX + 1
wBoxMon{d:n}:: box_struct wBoxMon{d:n}
ENDR

wBoxMonOT::
; wBoxMon1OT - wBoxMon20OT
FOR n, 1, MONS_PER_BOX + 1
wBoxMon{d:n}OT:: ds NAME_LENGTH
ENDR

wBoxMonNicks::
; wBoxMon1Nick - wBoxMon20Nick
FOR n, 1, MONS_PER_BOX + 1
wBoxMon{d:n}Nick:: ds NAME_LENGTH
ENDR
wBoxMonNicksEnd::

wBoxDataEnd::


SECTION "Random State", WRAM0, ALIGN[4] ; 10 B, must not cross a page

; Patrik Rak's 8-bit CMWC PRNG state - see engine/math/random.asm.
;   wRandomIndex  lag index. 1..8 while running; 0 is Init's fresh state, which
;                 the generator walks out of by itself (there is no absorbing
;                 state, which is why this replaced the xor-shift).
;   wRandomCarry  multiply-with-carry carry. INVARIANT: always < 253. The
;                 generator maintains this; nothing else may write an arbitrary
;                 byte here. Seeding code perturbs wRandomQ instead.
;   wRandomQ      the 8 lag bytes, q[1..8]. Any byte value is legal.
;
; The generator indexes this with `inc l` and `add a, l`, never carrying into h,
; so all ten bytes MUST sit inside one 256-byte page. The ASSERT below is the
; guard; it is a link-time check, so a future WRAM reshuffle that straddles a
; page boundary fails the build instead of silently corrupting the stream.
wRandomTable::
wRandomIndex:: db
wRandomCarry:: db
wRandomQ:: ds 8
wRandomTableEnd::

ASSERT HIGH(wRandomTable) == HIGH(wRandomTableEnd - 1), "the whole CMWC table must be within a single 256-byte block"


; Original generated Challenge 11 moves, live until its post-battle trade.
; Unsaved like wLegendaryBossSpecies; that byte gates every consumer.
SECTION "Legendary Boss Moves", WRAM0
wLegendaryBossMoves:: ds NUM_MOVES

; The current song's load_wave waveform (32 packed 4-bit samples), restored
; into wave RAM on each instrument-$f note after a channel-7 SFX borrows it
; (crysaudio/engine.asm .load_wave_pattern). Its own floating section because
; the pinned "Audio RAM" silo is full (WRAM_BIBLE.md §U). Unsaved: every song
; that uses instrument $f runs load_wave before its first such note.
SECTION "Music Custom Wave", WRAM0
wMusicCustomWave:: ds AUD3WAVE_SIZE

SECTION "Endless Debug State", WRAM0
; Outside every saved span, so it can never reach a save file or survive a
; power cycle (Init clears all WRAM0). Debug 2's Endless eligibility override:
; nonzero offers the post-Hall-of-Fame continuation without EVENT_AI_DEFEATED.
; Declared in all three ROMs so their maps stay identical; only Debug 2 sets it.
; Declared BEFORE ProcCaveReadyFlag on purpose: of two same-size floating
; sections the later one is placed first, and declared after it this byte took
; the Audio RAM silo's last free byte ($c0ff) and pushed wProcCavePreloadReady
; out of it (measured 2026-10-28). Here, no existing address moves.
wEndlessDebugOverride:: db

SECTION "ProcCaveReadyFlag", WRAM0

; 1 = SRAM preload is ready in sProcCaveStagingBuffer; 0 = not ready.
; WRAM (not SRAM) so PyBoy test scripts can poll it without SRAM enabled.
wProcCavePreloadReady:: db


SECTION "Enemy Move Origins", WRAM0

; Per enemy party slot: where that mon's moveset came from, as a
; LossOriginLabels index (constants/party_spec_constants.asm LOSS_ORIGIN_*, or a
; curated set's origin_id). Written while ReadTrainer builds the party, read by
; PrintLossOrigin for the blackout "You were defeated by" line. Unsaved.
wEnemyMoveOrigins:: ds PARTY_LENGTH


SECTION "Follower Color", WRAM0

; Overworld Pokemon that wear their own CGB battle color. Unsaved: every map load
; sets them again. Each is a PAL_*MON id, 0 = that OBJ palette is an ordinary one.
; The palette builders read these with WRAM bank 2 selected, where $d000-$dfff is a
; different bank.
; wOwnObjPals (constants/sprite_constants.asm) names the first three as one array.
wFollowerColor:: db       ; OBJ 4 (custom_functions/follower_color.asm)
wMapMonColors:: ds NUM_MAP_MON_OBJ_PALS      ; OBJ 5-6 (custom_functions/map_mon_color.asm)
	ASSERT @ - wFollowerColor == NUM_OWN_OBJ_PALS
	ds 1                  ; always 0: OBJ 7 has no own color (OwnObjPalette reads it)
wFollowerColorLive:: db   ; nonzero while the plain (not Enhanced) overworld palette command is in force
wMonColorScratch:: db     ; GetMonColor's working byte
	ds 4                  ; spare. Kept so nothing after this moves: 4 B shorter, wBattleItemList
	                      ; slides up to end at $c100, where the saved sprite data starts
wFollowerColorEnd::
ASSERT wFollowerColorEnd <= $d000, "the CGB palette builders read this with WRAM bank 2 selected"


SECTION "Ball Rarity Cache", WRAM0, ALIGN[4] ; 16 B, must not cross a page

; Per sprite slot (0-15): the CGB OBJ palette (0 = standard, 1 Great, 2 Ultra,
; 3 Master) PrepareOAMData ORs into that sprite's four OAM attribute bytes.
; Derived, never authoritative: RefreshBallRarityCache (custom_functions/
; ball_rarity.asm) rebuilds it from the ball's real contents on every map load
; and after every reward roll. Unsaved, and Init's WRAM0 wipe zeroes it, so it
; reads as all-standard until the first build. The renderer indexes it with an
; 8-bit add, hence the page ASSERT.
wBallRarityPal:: ds NUM_SPRITESTATEDATA_STRUCTS
ASSERT HIGH(wBallRarityPal) == HIGH(wBallRarityPal + NUM_SPRITESTATEDATA_STRUCTS - 1), \
	"wBallRarityPal must not cross a page: PrepareOAMData indexes it with add LOW()"


SECTION "Battle Item List", WRAM0

; The battle menu's ITEM list (BuildBattleItemList, custom_functions/
; battle_menu_extras.asm): count, {item, 1} for each ACTIVE key item and POKE
; FLUTE, $ff. Its own bytes because it is the one bag list shown while the enemy
; party is live, and every pocket buffer sits in the enemy-party UNION: the old
; build into wKeyItemPocketBuf overwrote wEnemyMon4's stats and most of
; wEnemyMon5 (BAG_SYSTEM_OVERVIEW_2026-10-03.md, bug B4). No other union is
; dead for a whole battle (enemy OT/nick blocks are read on send-out and when a
; stolen mon is won back). Unsaved.
wBattleItemList:: ds 1 + (KEY_ITEM_MAX_ACTIVE + 1) * 2 + 1
wBattleItemListEnd::


SECTION "Loss Recovery State", WRAM0
; Outside saved Name/Main/Sprite/Party/Box spans. Init clears all of these.
wLossRecoveryPending:: db
wLossRecoveryHeader:: ds 16
wLossRecoveryCRC:: ds 4

SECTION "Stack", WRAM0

; the stack grows downward
	ds $100 - 1
wStack:: db

ENDSECTION


SECTION "Audio SFX Channels", WRAM0

; Crystal audio channels 5-8 (sound effects and cries). The donor kept these in saved
; Main Data; here they are unsaved so LoadMainData, LossRecoveryRestore and the new-game
; clear can never overwrite live channel state (CRYSTAL_AUDIO_PHASE0_CHECKPOINT_2026-10-28.md 5b).
; _InitSound clears 5-6 and 7-8 as two contiguous pairs, so they stay in this order.
wChannel5:: channel_struct wChannel5
wChannel6:: channel_struct wChannel6
wChannel7:: channel_struct wChannel7
wChannel8:: channel_struct wChannel8
ASSERT wChannel7 - wChannel5 == 2 * (wChannel6 - wChannel5), "channels 5-8 must stay contiguous pairs"
