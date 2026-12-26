; ============================================================================
; Debug 2 configuration screen (debug builds only).
;
; Replaces the five blind DisplayChooseQuantityMenu number prompts that used to
; fire in sequence during Debug 2's new-game setup: a battle count, an AI tier
; (Debug2ChooseAITier), an encounter selector and two door indices (the last
; three inside Debug2ApplyRoundState). Those prompts had no labels, no way back
; and no way to see what had already been picked.
;
; This is one screen on the shared option-page engine
; (engine/menus/options_menu.asm), so every row is labelled, reversible and
; visible at once. Every row is a CUSTOM row - numbers and context-dependent
; destination lists do not fit the engine's plain masked-enum shape - except
; UPGRADES, which calls the option screen's CHEAT routines directly so the two
; screens can never disagree about what "Timewarp + Johto" means.
;
; STATE. Every byte this screen edits already exists and is allocated in EVERY
; build, not just _DEBUG: wBattleCount, wAIDebugTierOverride and the two
; wDebug2ForcedDoor bytes. ROM may differ between builds; WRAM must not, or the
; release and debug .sym files disagree and the PyBoy harness writes the wrong
; addresses. That is the reasoning already recorded at ram/wram.asm's
; wAIDebugTierOverride.
;
; Door 1's bits 6-7 carry the encounter selector (STATUS) and its low five bits
; the destination index, exactly as before - no re-encoding was needed. Five
; bits covers the longest list (22 routes) and STATUS already said which KIND of
; destination was in play; it just was not being used to choose between lists.
;
; ORDER OF OPERATIONS. This screen runs BEFORE Debug2ApplyRoundState, which
; still derives badge count, the gym/route flag and the Victory Road state from
; wBattleCount. It no longer prompts for anything, and it must not clobber
; wDebug2ForcedDoor1, which this screen has already written.
; ============================================================================

IF DEF(_DEBUG)

; Deliberately a FRAGMENT of the option engine's section rather than a section of
; its own: the engine reaches this screen's row routines through `jp hl`, which
; cannot cross a bank. Sharing the section keeps every such pointer in-bank.
; In a release build the IF above drops the whole fragment.
SECTION FRAGMENT "Options Menu", ROMX

DEF DBG2_STATUS_MASK  EQU %11000000
DEF DBG2_STATUS_SHIFT EQU 6
DEF DBG2_DOOR_MASK    EQU %00011111
; Door 2's index needs only bits 0-4 and nothing else lives in that byte, so
; bit 7 marks a SEED waiting for the first lobby. It is set only after the
; screen closes, so the door rows never see it, and it is cleared at the top of
; SelectAndPatchLobbyExit before anything there reads door 2.
DEF DBG2_SEED_PENDING_BIT EQU 7
ASSERT DBG2_DOOR_MASK & (1 << DBG2_SEED_PENDING_BIT) == 0

DEF DBG2_STATUS_NORMAL    EQU 0
DEF DBG2_STATUS_GIFT      EQU 1
DEF DBG2_STATUS_MINIBOSS  EQU 2
DEF DBG2_STATUS_WILD_AREA EQU 3
DEF DBG2_NUM_STATUS       EQU 4

DEF DBG2_MIN_BATTLES EQU 1
DEF DBG2_MAX_BATTLES EQU 99
DEF DBG2_MAX_AI      EQU 4
; ENDLESS row: 0 OFF, 1 eligible at depth 0, n = eligible and starting at depth
; n - 1. Single digit on screen, so depth 9 is the deepest fixture.
DEF DBG2_MAX_ENDLESS EQU 10

; ----------------------------------------------------------------------------
; Entry point. Reached by farcall from PrepareNewGameDebug's Debug 2 path.
; ----------------------------------------------------------------------------
Debug2ConfigMenu::
	xor a
	ld [wItemQuantity], a ; SEED row: 0 = RANDOM, leave the RNG alone
	ld hl, Debug2PageSet
	call OptionsMenuEngine
	call Debug2ApplyEndlessDepth
	ld a, [wItemQuantity]
	and a
	ret z
	; Seed now for Debug2ApplyRoundState, which runs in this same frame and
	; can roll the Elite Four order, then flag the seed to be applied AGAIN
	; when the first lobby starts rolling (Debug2ConsumePendingSeed).
	ld hl, wDebug2ForcedDoor2
	set DBG2_SEED_PENDING_BIT, [hl]
	jr Debug2ApplySeed

; ----------------------------------------------------------------------------
; Debug2ConsumePendingSeed - farcall'd first thing in SelectAndPatchLobbyExit.
; If the SEED row was set, re-applies it (still in wItemQuantity: nothing
; between the screen and the first lobby uses that byte, measured) and clears
; the flag, so only the FIRST lobby is seeded. Clobbers af, bc, hl.
;
; Why here and not only when the screen closes: the Debug 2 path waits on a
; button press between this screen and the lobby, and VBlank draws Random once
; a frame, so a seed applied at the screen was spent on however long that wait
; took. Measured: the same seed reached the lobby's first roll after 397
; frames in one run and 394 in another, with different doors. Seeding at the
; roll itself makes the first lobby a function of the seed alone.
; ----------------------------------------------------------------------------
Debug2ConsumePendingSeed::
	ld hl, wDebug2ForcedDoor2
	bit DBG2_SEED_PENDING_BIT, [hl]
	ret z
	res DBG2_SEED_PENDING_BIT, [hl]
	ld a, [wItemQuantity]
	; fall through

; ----------------------------------------------------------------------------
; Debug2ApplySeed - a = the SEED row's value, 1-255. Expands it into the whole
; CMWC state so each value gives a distinct, reproducible stream.
; KEEP IN SYNC with DebugFight2Entry.seedRNG (engine/debug/debug_fight2.asm),
; which it copies byte for byte. Copied rather than shared so FIGHT 2, whose
; harness test is layout-sensitive, is not touched.
;
; Reproducible from the first lobby's rolls (doors, stage event, wild-area
; preload, NPC appearances, marts) until the player's first input there.
; ----------------------------------------------------------------------------
Debug2ApplySeed:
	ld b, a
	ldh [hRandomAdd], a
	xor $a5
	ldh [hRandomSub], a
	ld hl, wRandomTable
	ld a, 1
	ld [hli], a               ; wRandomIndex = 1
	xor a
	ld [hli], a               ; wRandomCarry = 0, trivially below 253
	ld a, b
	ld c, 8
.seedQ
	xor $5d
	add a, c
	ld [hli], a               ; q[1..8]
	dec c
	jr nz, .seedQ
	ret

; ============================================================================
; Rows
; ============================================================================

Debug2PageSet:
	db 1
	dw Debug2Page

; rows, box height, CANCEL Y, row table, prompt column, prompt
Debug2Page:
	optpage 8, 12, 15, Debug2Rows, 0, 0

; label, screen Y, value column, draw routine, cycle routine
Debug2Rows:
	optrow_custom Debug2BattlesLabel,  1, 17, Debug2DrawBattles,  Debug2CycleBattles
	optrow_custom Debug2AILabel,       2, 18, Debug2DrawAI,       Debug2CycleAI
	optrow_custom Debug2StatusLabel,   4,  8, Debug2DrawStatus,   Debug2CycleStatus
	optrow_custom Debug2Door1Label,    5,  8, Debug2DrawDoor1,    Debug2CycleDoor1
	optrow_custom Debug2Door2Label,    6,  8, Debug2DrawDoor2,    Debug2CycleDoor2
; Shares the option screen's CHEAT row wholesale - one implementation, two
; callers, so the two screens cannot drift apart.
	optrow_custom Debug2UpgradesLabel, 8,  9, OptDrawCheat,       OptCycleCheat
	optrow_custom Debug2SeedLabel,    10, 13, Debug2DrawSeed,     Debug2CycleSeed
	optrow_custom Debug2EndlessLabel, 12, 16, Debug2DrawEndless,  Debug2CycleEndless

; ============================================================================
; SEED - 0 (RANDOM) leaves the RNG as the boot left it; 1-255 reseeds it when
; the screen closes (Debug2ApplySeed). Held in wItemQuantity, which exists in
; every build and is otherwise only used by quantity prompts, none of which run
; between this screen opening and Debug2ApplySeed reading it.
; ============================================================================

DEF DBG2_SEED_WIDTH EQU 6 ; "RANDOM"; value column 13 ends it on column 18

Debug2DrawSeed:
; Blank the whole cell first: a 3-digit number does not cover "RANDOM", and
; PrintNumber leaves leading-zero cells untouched (see Debug2DrawBattles).
	push hl
	ld a, ' '
	ld b, DBG2_SEED_WIDTH
.blank
	ld [hli], a
	dec b
	jr nz, .blank
	pop hl
	ld a, [wItemQuantity]
	and a
	jr z, .random
	ld de, DBG2_SEED_WIDTH - 3
	add hl, de
	ld de, wItemQuantity
	lb bc, 1, 3
	jp PrintNumber
.random
	ld de, Debug2SeedRandomText
	jp PlaceString

Debug2CycleSeed:
	ld hl, wItemQuantity
	call Debug2StepValue ; a plain byte, so 255 <-> 0 wraps for free
	ld [wItemQuantity], a
	ret

; ============================================================================
; ENDLESS - offers the post-Hall-of-Fame continuation without EVENT_AI_DEFEATED,
; and optionally starts the run at an Endless depth. Held in
; wEndlessDebugOverride, which is outside every saved span: it can never reach
; a save, and Init clears it, which every route back to the title screen passes
; through, so it cannot leak into an ordinary new game. Never sets the AI event.
; ============================================================================

Debug2DrawEndless:
	ld a, [wEndlessDebugOverride]
	and a
	ld de, Debug2EndlessOffText
	jp z, PlaceString
	dec a
	ld de, Debug2EndlessOnText
	jp z, PlaceString
	ld [hl], 'D'
	inc hl
	ld [hl], ' '
	inc hl
	add '0'                        ; a = the depth, 1-9
	ld [hl], a
	ret

Debug2CycleEndless:
	ld hl, wEndlessDebugOverride
	call Debug2StepValue
	cp DBG2_MAX_ENDLESS + 1
	jr z, .wrapToBottom
	inc a ; $ff means it stepped below 0
	jr z, .wrapToTop
	dec a
	jr .store
.wrapToBottom
	xor a
	jr .store
.wrapToTop
	ld a, DBG2_MAX_ENDLESS
.store
	ld [wEndlessDebugOverride], a
	ret

; After the screen closes, and after InitPlayerData has zeroed wEndlessDepth.
Debug2ApplyEndlessDepth:
	ld a, [wEndlessDebugOverride]
	cp 2
	ret c                          ; OFF or ON: an ordinary depth-0 run
	dec a
	ld [wEndlessDepth], a
	ret

; ============================================================================
; BATTLES - a plain 1-99 count. Everything else Debug 2 derives (badge count,
; the gym/route flag, Victory Road) still comes from this one number, in
; Debug2ApplyRoundState.
; ============================================================================

; PrintNumber writes NOTHING to a leading-zero cell (see its .PrintLeadingZero)
; and the row engine does not blank a custom row's cell first, so a one-digit
; value left the previous tens digit on screen: 99 -> 1 read "91" and counting
; down from 10 read 19, 18 ... 11 before "wrapping" to 99. The stored value was
; always right (measured). Blank the cell before printing.
Debug2DrawBattles:
	ld a, ' '
	ld [hli], a
	ld [hld], a
	ld de, wBattleCount
	lb bc, 1, 2
	jp PrintNumber

Debug2CycleBattles:
	ld hl, wBattleCount
	call Debug2StepValue
	cp DBG2_MAX_BATTLES + 1
	jr z, .wrapToBottom
	cp DBG2_MIN_BATTLES - 1
	jr z, .wrapToTop
	jr .store
.wrapToBottom
	ld a, DBG2_MIN_BATTLES
	jr .store
.wrapToTop
	ld a, DBG2_MAX_BATTLES
.store
	ld [wBattleCount], a
; The door lists are keyed off the battle count as well as STATUS (it decides
; gym-next versus route-next), so a change here can shorten the list under a
; door index that is already set.
	jp Debug2ClampDoors

; ============================================================================
; AI - 0 resolves the tier normally from the battle count; 1-4 force T0-T3.
; ============================================================================

Debug2DrawAI:
; NOT PrintNumber: it documents itself as "allows 2 to 7 digits" and says to add
; the value to "0" for a single digit, which is what this is. Asking it for one
; digit writes outside the cell.
	ld a, [wAIDebugTierOverride]
	add '0'
	ld [hl], a
	ret

Debug2CycleAI:
	ld hl, wAIDebugTierOverride
	call Debug2StepValue
	cp DBG2_MAX_AI + 1
	jr z, .wrapToBottom
	inc a ; $ff means it stepped below 0
	jr z, .wrapToTop
	dec a
	jr .store
.wrapToBottom
	xor a
	jr .store
.wrapToTop
	ld a, DBG2_MAX_AI
.store
	ld [wAIDebugTierOverride], a
	ret

; ============================================================================
; STATUS - which KIND of encounter the next lobby visit is forced to. Shown
; with both the number the old prompt used and the name it stands for.
; ============================================================================

Debug2DrawStatus:
	push hl
	call Debug2GetStatus
	ld e, a
	ld d, 0
	ld hl, Debug2StatusValues
	add hl, de
	add hl, de
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld d, h
	ld e, l
	pop hl
	jp PlaceString

Debug2CycleStatus:
	call Debug2GetStatus
	ld c, a
	ldh a, [hJoy5]
	bit B_PAD_RIGHT, a
	ld a, c
	jr nz, .stepRight
	dec a
	jr .wrap
.stepRight
	inc a
.wrap
	and DBG2_NUM_STATUS - 1
	ASSERT DBG2_NUM_STATUS == 4
	; rebuild door 1 with the new status, keeping its destination index.
	; Bits 0-1 -> bits 6-7, which is two rotates RIGHT, not left.
	rrca
	rrca
	ld c, a
	ld a, [wDebug2ForcedDoor1]
	and DBG2_DOOR_MASK
	or c
	ld [wDebug2ForcedDoor1], a
; A different STATUS means a different destination list, and usually a shorter
; one: an index of 20 chosen under NORMAL would otherwise survive into MINIBOSS
; and read 17 entries past a 3-entry table.
	call Debug2ClampDoors
; STATUS owns what both door rows display, so redraw them too. The engine only
; redraws the row the cursor is on.
	ldh a, [hCurrentMenuItem]
	push af
	ld a, DBG2_ROW_DOOR1
	ldh [hCurrentMenuItem], a
	call OptDrawValue
	ld a, DBG2_ROW_DOOR2
	ldh [hCurrentMenuItem], a
	call OptDrawValue
	pop af
	ldh [hCurrentMenuItem], a
	ret

DEF DBG2_ROW_DOOR1 EQU 3
DEF DBG2_ROW_DOOR2 EQU 4

Debug2StatusValues:
	dw Debug2StatusNormalText
	dw Debug2StatusGiftText
	dw Debug2StatusMiniBossText
	dw Debug2StatusWildText

; ============================================================================
; DOOR 1 / DOOR 2 - a destination WITHIN the kind STATUS selected, or RANDOM.
;
; This is what "the doors should fluctuate depending on Special Status as well
; as battle count" means: index 3 is the third route under NORMAL, the third
; gift room under GIFT and the third wild-area type under WILD AREA. Before
; this, a door index was only ever resolved against the route or gym table, and
; SelectAndPatchLobbyExit threw the indices away entirely whenever STATUS was
; set, so bridge rooms and wild areas could not be picked at all.
; ============================================================================

Debug2DrawDoor1:
	ld de, wDebug2ForcedDoor1
	jr Debug2DrawDoor

Debug2DrawDoor2:
	ld de, wDebug2ForcedDoor2
Debug2DrawDoor:
	ld a, [de]
	and DBG2_DOOR_MASK
	jp Debug2PlaceDoorName

Debug2CycleDoor1:
	ld hl, wDebug2ForcedDoor1
	jr Debug2CycleDoor

Debug2CycleDoor2:
	ld hl, wDebug2ForcedDoor2
Debug2CycleDoor:
	push hl
	ld a, [hl]
	and DBG2_DOOR_MASK
	ld c, a
	call Debug2DoorListCount ; b = how many destinations this STATUS offers
	ldh a, [hJoy5]
	bit B_PAD_RIGHT, a
	ld a, c
	jr nz, .stepRight
	and a
	jr nz, .stepLeft
	ld a, b ; wrap past RANDOM to the last destination
	inc a
.stepLeft
	dec a
	jr .store
.stepRight
	inc a
	cp b
	jr z, .store
	jr c, .store
	xor a ; past the last destination: back to RANDOM
.store
	ld c, a
	pop hl
	ld a, [hl]
	and ~DBG2_DOOR_MASK & $ff ; keep STATUS in door 1's top bits
	or c
	ld [hl], a
	ret

; ============================================================================
; Shared helpers
; ============================================================================

; Returns a = the current STATUS, 0-3. Clobbers af.
Debug2GetStatus::
	ld a, [wDebug2ForcedDoor1]
	and DBG2_STATUS_MASK
	rlca
	rlca
	ret

; hl = a byte. Returns a = that byte stepped one in hJoy5's direction, WITHOUT
; clamping - the caller decides what its own limits are. Clobbers af.
Debug2StepValue:
	ldh a, [hJoy5]
	bit B_PAD_RIGHT, a
	ld a, [hl]
	jr nz, .up
	dec a
	ret
.up
	inc a
	ret

; Clamps both door indices into the current STATUS's list. Called whenever
; STATUS or the battle count changes, since either can shorten the list.
; Clobbers af, bc, de, hl.
Debug2ClampDoors::
	call Debug2DoorListCount ; b = destination count
	ld hl, wDebug2ForcedDoor1
	call .clampOne
	ld hl, wDebug2ForcedDoor2
.clampOne
	ld a, [hl]
	and DBG2_DOOR_MASK
	cp b
	ret c        ; below the count: in range
	ret z        ; exactly the count: the last valid 1-based index
	ld a, [hl]
	and ~DBG2_DOOR_MASK & $ff
	ld [hl], a   ; out of range: fall back to RANDOM
	ret

; Returns b = the number of selectable destinations for the current STATUS.
; Valid door values are 0 (RANDOM) through b inclusive, 1-based into the list.
; Clobbers af. Preserves de, hl.
Debug2DoorListCount::
	push hl
	call Debug2DoorList
	pop hl
	ret

; Returns b = destination count and hl = the name pointer table for the current
; STATUS (0 if that table has not been written yet). Clobbers af, de.
Debug2DoorList::
	call Debug2GetStatus
	cp DBG2_STATUS_GIFT
	jr z, .gift
	cp DBG2_STATUS_MINIBOSS
	jr z, .miniBoss
	cp DBG2_STATUS_WILD_AREA
	jr z, .wildArea
; NORMAL: routes or gyms, exactly as _PickNextStage would choose between them.
; Debug2ApplyRoundState has not run yet, so derive the same gym-next test it
; uses - round step >= FIRST_GYM_STEP - rather than reading BIT_ROGUE_GYM_NEXT.
	ld a, [wBattleCount]
.mod10
	cp ROUND_BATTLES
	jr c, .haveRemainder
	sub ROUND_BATTLES
	jr .mod10
.haveRemainder
	cp FIRST_GYM_STEP
	jr nc, .gym
	ld b, NUM_STAGE_MAPS
	ld hl, Debug2RouteNames
	ret
.gym
	ld b, NUM_GYM_POOL_ALL
	ld hl, Debug2GymNames
	ret
.gift
	ld b, NUM_BRIDGE_ROOMS
	ld hl, Debug2GiftNames
	ret
.miniBoss
; ROLLABLE, not NUM_MINIBOSS_TYPES: a boss type only manifests on a map whose
; stage script calls the encounter hook, so a type without one would be a door
; that silently does nothing. Karate's hook is the Fighting Dojo's setup block.
	ld b, MINIBOSS_MAX_ROLLABLE_TYPE
	ld hl, Debug2MiniBossNames
	ret
.wildArea
	ld b, NUM_WILD_AREA_TYPES
	ld hl, Debug2WildAreaNames
	ret

; a = a 1-based destination index (0 = RANDOM), hl = the value cell.
; Draws that destination's name, padded to DBG2_NAME_WIDTH.
DEF DBG2_NAME_WIDTH EQU 11

Debug2PlaceDoorName:
	and a
	jr z, .random
	ld c, a
	push hl
	push bc
	call Debug2DoorList ; hl = the name table
	pop bc
	ld a, h
	or l
	jr z, .noTable
	dec c ; 1-based index -> 0-based table entry
	ld b, 0
	add hl, bc
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld d, h
	ld e, l
	pop hl
	jp PlaceString
; Guards a null table (hl = 0), which every list here now populates, but a
; future STATUS added without names would hit this again. Draw a placeholder
; rather than dereferencing it; the index still drives the force, so the row
; remains usable.
.noTable
	pop hl
	ld de, Debug2UnnamedText
	jp PlaceString
.random
	ld de, Debug2RandomText
	jp PlaceString

; ============================================================================
; Text
; ============================================================================

Debug2BattlesLabel:  db "BATTLES@"
Debug2AILabel:       db "AI@"
Debug2StatusLabel:   db "STATUS@"
Debug2Door1Label:    db "DOOR 1@"
Debug2Door2Label:    db "DOOR 2@"
; 7 characters, not "UPGRADES": the CHEAT values are 10 wide, so their column
; is 9, and an 8-character label ran into it and lost its last letter.
Debug2UpgradesLabel: db "UPGRADE@"
Debug2SeedLabel:     db "SEED@"
Debug2EndlessLabel:  db "ENDLESS@"
Debug2EndlessOffText: db "OFF@"
Debug2EndlessOnText:  db " ON@"
Debug2SeedRandomText: db "RANDOM@"

; width 11, column 8. The number the old prompt used is kept alongside the name
; so an existing muscle-memory value still reads the same.
Debug2StatusNormalText:   db "   1 NORMAL@"
Debug2StatusGiftText:     db "     2 GIFT@"
Debug2StatusMiniBossText: db " 3 MINIBOSS@"
Debug2StatusWildText:     db "4 WILD AREA@"

Debug2RandomText:  db "     RANDOM@"
Debug2UnnamedText: db "- SEE INDEX@"

; ----------------------------------------------------------------------------
; Destination name tables, indexed 0-based by (door index - 1) and kept in step
; with the map table each one mirrors. Each string is DBG2_NAME_WIDTH
; characters, left-padded so short names right-align the way every other value
; on these screens does, and each table stays index-aligned with its map table
; so a door cannot name one place and open on another:
;   Debug2RouteNames  22 entries, mirroring RogueStageMapTable
;                     (custom_functions/random_stage_selection.asm)
;   Debug2GymNames    16 entries, mirroring Debug2GymMaps (same file)
;   Debug2GiftNames   14 entries, mirroring BridgeRoomMaps
;                     (custom_functions/bridge_selection.asm)
; ----------------------------------------------------------------------------

; KEEP IN SYNC with RogueStageMapTable (custom_functions/random_stage_selection.asm).
Debug2RouteNames:
	dw Debug2Route1Text
	dw Debug2Route3Text
	dw Debug2Route5Text
	dw Debug2Route6Text
	dw Debug2Route9Text
	dw Debug2Route12Text
	dw Debug2Route13Text
	dw Debug2Route15Text
	dw Debug2UndergroundText
	dw Debug2Route24Text
	dw Debug2Route25Text
	dw Debug2VirForestText
	dw Debug2DiglettsCvText
	dw Debug2MtMoon1FText
	dw Debug2RockTunnelText
	dw Debug2HideoutB1FText
	dw Debug2Tower2FText
	dw Debug2Tower7FText
	dw Debug2SSAnneB1FText
	dw Debug2PowerPlantText
	dw Debug2Mansion1FText
	dw Debug2Seafoam1FText

Debug2Route1Text:      db "    ROUTE 1@"
Debug2Route3Text:      db "    ROUTE 3@"
Debug2Route5Text:      db "    ROUTE 5@"
Debug2Route6Text:      db "    ROUTE 6@"
Debug2Route9Text:      db "    ROUTE 9@"
Debug2Route12Text:     db "   ROUTE 12@"
Debug2Route13Text:     db "   ROUTE 13@"
Debug2Route15Text:     db "   ROUTE 15@"
Debug2UndergroundText: db "UNDERGROUND@"
Debug2Route24Text:     db "   ROUTE 24@"
Debug2Route25Text:     db "   ROUTE 25@"
Debug2VirForestText:   db "VIR. FOREST@"
Debug2DiglettsCvText:  db "DIGLETTS CV@"
Debug2MtMoon1FText:    db " MT MOON 1F@"
Debug2RockTunnelText:  db "ROCK TUNNEL@"
Debug2HideoutB1FText:  db "HIDEOUT B1F@"
Debug2Tower2FText:     db "   TOWER 2F@"
Debug2Tower7FText:     db "   TOWER 7F@"
Debug2SSAnneB1FText:   db "SS ANNE B1F@"
Debug2PowerPlantText:  db "POWER PLANT@"
Debug2Mansion1FText:   db " MANSION 1F@"
Debug2Seafoam1FText:   db " SEAFOAM 1F@"

; KEEP IN SYNC with Debug2GymMaps (custom_functions/random_stage_selection.asm).
; Explicit destinations, independent of the run's randomly rolled gym lineup.
Debug2GymNames:
	dw Debug2GymPewterText
	dw Debug2GymCeruleanText
	dw Debug2GymVermilionText
	dw Debug2GymCeladonText
	dw Debug2GymFuchsiaText
	dw Debug2GymSaffronText
	dw Debug2GymCinnabarText
	dw Debug2GymViridianText
	dw Debug2GymVioletText
	dw Debug2GymAzaleaText
	dw Debug2GymGoldenrodText
	dw Debug2GymEcruteakText
	dw Debug2GymCianwoodText
	dw Debug2GymOlivineText
	dw Debug2GymMahoganyText
	dw Debug2GymBlackthornText
ASSERT (@ - Debug2GymNames) / 2 == NUM_GYM_POOL_ALL

Debug2GymPewterText:    db "     PEWTER@"
Debug2GymCeruleanText:  db "   CERULEAN@"
Debug2GymVermilionText: db "  VERMILION@"
Debug2GymCeladonText:   db "    CELADON@"
Debug2GymFuchsiaText:   db "    FUCHSIA@"
Debug2GymSaffronText:   db "    SAFFRON@"
Debug2GymCinnabarText:  db "   CINNABAR@"
Debug2GymViridianText:  db "   VIRIDIAN@"
Debug2GymVioletText:    db "     VIOLET@"
Debug2GymAzaleaText:    db "     AZALEA@"
Debug2GymGoldenrodText: db "  GOLDENROD@"
Debug2GymEcruteakText:  db "   ECRUTEAK@"
Debug2GymCianwoodText:  db "   CIANWOOD@"
Debug2GymOlivineText:   db "    OLIVINE@"
Debug2GymMahoganyText:  db "   MAHOGANY@"
Debug2GymBlackthornText: db " BLACKTHORN@"

; KEEP IN SYNC with BridgeRoomMaps (custom_functions/bridge_selection.asm).
Debug2GiftNames:
	dw Debug2GiftCopycatText
	dw Debug2GiftBillsText
	dw Debug2GiftFujiText
	dw Debug2GiftSSAnneCapText
	dw Debug2GiftFossilLabText
	dw Debug2GiftFanClubText
	dw Debug2GiftWardenText
	dw Debug2GiftVirSchoolText
	dw Debug2GiftNicknameText
	dw Debug2GiftTrashedHseText
	dw Debug2GiftRedsHouseText
	dw Debug2GiftIgaText
	dw Debug2GiftFloraText
	dw Debug2GiftOaksLabText

Debug2GiftCopycatText:    db " COPYCAT 2F@"
Debug2GiftBillsText:      db "BILLS HOUSE@"
Debug2GiftFujiText:       db "    MR FUJI@"
Debug2GiftSSAnneCapText:  db "SS ANNE CAP@"
Debug2GiftFossilLabText:  db " FOSSIL LAB@"
Debug2GiftFanClubText:    db "   FAN CLUB@"
Debug2GiftWardenText:     db "     WARDEN@"
Debug2GiftVirSchoolText:  db " VIR SCHOOL@"
Debug2GiftNicknameText:   db "   NICKNAME@"
Debug2GiftTrashedHseText: db "TRASHED HSE@"
Debug2GiftRedsHouseText:  db " REDS HOUSE@"
Debug2GiftIgaText:        db "  IGAS DOJO@"
Debug2GiftFloraText:      db "FLORAGROTTO@"
Debug2GiftOaksLabText:    db "   OAKS LAB@"

; These two are short enough to be worth writing inline.
; KEEP IN SYNC with MINIBOSS_* (constants/ram_constants.asm). The player's own
; double can be chosen here, but the lobby then rolls another boss.
Debug2MiniBossNames:
	dw Debug2MiniBossRivalText
	dw Debug2MiniBossGiovanniText
	dw Debug2MiniBossKarateText
	dw Debug2MiniBossRedText
	dw Debug2MiniBossGreenText
	ASSERT @ - Debug2MiniBossNames == NUM_MINIBOSS_TYPES * 2

Debug2MiniBossRivalText:    db "      RIVAL@"
Debug2MiniBossGiovanniText: db "   GIOVANNI@"
Debug2MiniBossKarateText:   db "     KARATE@"
Debug2MiniBossRedText:      db "        RED@"
Debug2MiniBossGreenText:    db "      GREEN@"

; KEEP IN SYNC with WildAreaTypeMaps (custom_functions/wild_area_selection.asm).
Debug2WildAreaNames:
	dw Debug2WildCaveText
	dw Debug2WildForestText
	dw Debug2WildCemeteryText
	dw Debug2WildFacilityText

Debug2WildCaveText:     db "       CAVE@"
Debug2WildForestText:   db "     FOREST@"
Debug2WildCemeteryText: db "   CEMETERY@"
Debug2WildFacilityText: db "   FACILITY@"

; ============================================================================
; Debug2ApplyRoundState  (debug builds only)
; Applies the Debug 2 new-game extras that only touch WRAM. Reached by farcall
; from PrepareNewGameDebug in bank1, which was over its size limit with this
; inline. Reads wBattleCount.
;
; Moved here from custom_functions/legendary_boss_helpers.asm on 2026-09-23. It
; sat in the "rogue" section, which had 64 bytes left - not enough for the
; forced-door hooks this phase adds to the three pickers that also live there.
; It is _DEBUG-only and reached only by farcall, so it relocates freely, and it
; belongs beside the configuration screen that now feeds it.
;   - Rival's and player's starter = Porygon (base form).
;   - Money = half of max (500000, 3-byte BCD $50 $00 $00).
;   - gyms completed = wBattleCount / ROUND_BATTLES -> wObtainedBadges = (1 << gyms) - 1
;     (clamped to 8), overriding the shared 7-badge debug default.
;   - remainder = wBattleCount mod ROUND_BATTLES -> rem >= FIRST_GYM_STEP sets BIT_ROGUE_GYM_NEXT (gym
;     next), else clears it (route next), so the lobby door matches.
Debug2ApplyRoundState::
	ld a, PORYGON
	ld [wRivalStarter], a
	ld [wPlayerStarter], a     ; matches, so Oak's champion text names Porygon
	xor a
	ld [wPlayerStarterForm], a
	ld [wRivalStarterBallSpriteIndex], a
	ld a, $50
	ld [wPlayerMoney], a
	xor a
	ld [wPlayerMoney + 1], a
	ld [wPlayerMoney + 2], a
	ld a, [wBattleCount]
	ld b, 0                    ; b = quotient = gyms completed
.div
	cp ROUND_BATTLES
	jr c, .divDone
	sub ROUND_BATTLES
	inc b
	jr .div
.divDone
	ld c, a                    ; c = remainder (0-9)
	ld a, b                    ; clamp gyms completed to the 8 badge bits
	cp 8
	jr c, .clampOk
	ld b, 8
.clampOk
	ld a, b                    ; wObtainedBadges = (1 << gyms) - 1 (0 if none)
	and a
	jr z, .writeBadges
	ld d, b
	xor a
.badgeLoop
	scf
	rla                        ; mask = (mask << 1) | 1
	dec d
	jr nz, .badgeLoop
.writeBadges
	ld [wObtainedBadges], a
	ld hl, wRogueFlagsBitfield
	ld a, c
	cp FIRST_GYM_STEP
	jr c, .routeNext
	set BIT_ROGUE_GYM_NEXT, [hl]
	jr .forcedStageDone
.routeNext
	res BIT_ROGUE_GYM_NEXT, [hl]
.forcedStageDone
	; The encounter selector and the two door indices used to be prompted for
	; here, in three more DisplayChooseQuantityMenu boxes. They are now set on
	; the Debug 2 configuration screen (engine/debug/debug2_config.asm), which
	; runs before this routine, so wDebug2ForcedDoor1/2 are ALREADY WRITTEN and
	; must be left alone - door 1's top two bits carry the encounter selector.
	;
	; Final sequence: derive BIT_VICTORY_ROAD_CLEARED from the forced battle
	; count too. Without this, forcing count >= 86 still left Victory Road
	; "not yet cleared" (the flag is normally only set by actually beating
	; the Victory Road Rival), so the Lobby gate kept sending the debug
	; jump to Victory Road instead of the Elite Four. Rolling a fresh
	; wRunElite4/wRunChampion here (only the first time this flips the bit on)
	; also means repeated debug jumps into the finale still get a shuffled
	; order, not always the same default.
	ld a, [wBattleCount]
	cp E4_FIRST_BATTLECOUNT
	jr c, .debugBeforeVictoryRoad
	; The shared `ld hl, wElite4Flags` that used to sit above the branch is
	; gone: VICTORY_ROAD_CLEARED is an event flag now, and CheckEvent would
	; clobber the carry from the `cp` before the jr could use it.
	CheckEvent EVENT_VICTORY_ROAD_CLEARED
	jr nz, .debugFinaleStateDone
	SetEvent EVENT_VICTORY_ROAD_CLEARED
	farcall RollElite4AndChampion
	jr .debugFinaleStateDone
.debugBeforeVictoryRoad
	ResetEvent EVENT_VICTORY_ROAD_CLEARED
.debugFinaleStateDone
	ret

; ----------------------------------------------------------------------------
; DebugMenuRun - farcall'd by DebugMenu. Draws the box, option list and build
; date/ID, sets up and runs the menu, and handles the MUSIC option itself
; (sound test, then back to the menu). Returns with the choice in
; hCurrentMenuItem and the pressed button in hJoy5, like HandleMenuInput.
; Lives here rather than in DebugMenu's own bank $01 (2 B free in Debug): the
; build strings sit in $3A beside this section, and the setup moved out with
; them pays for the MUSIC option's dispatch. Clobbers all registers.
; ----------------------------------------------------------------------------
DebugMenuRun::
.menu
	call ClearScreen
IF DEF(_BALL_COLORS)
; Six double-spaced options, rows 3-13; build identity remains on rows 16-17.
	hlcoord 3, 2
	ld b, 11
	ld c, 13
ELSE
	hlcoord 5, 4
	ld b, 9
	ld c, 9
ENDC
	call TextBoxBorder
IF DEF(_BALL_COLORS)
	hlcoord 5, 3
ELSE
	hlcoord 7, 5
ENDC
	ld de, DebugMenuOptions
	call PlaceString
	hlcoord 2, SCREEN_HEIGHT - 2
	ld de, BuildDateText
	call PlaceString
	hlcoord 2, SCREEN_HEIGHT - 1
	ld de, BuildIdText
	call PlaceString

	ld a, TEXT_DELAY_MEDIUM
	ld [wOptions], a
	ld a, PAD_A | PAD_B | PAD_START
	ld [wMenuWatchedKeys], a
	xor a
	ld [wMenuJoypadPollCount], a
IF DEF(_BALL_COLORS)
	ld a, 5
ELSE
	ld a, 4
ENDC
	ld [wMaxMenuItem], a
IF DEF(_BALL_COLORS)
	ld a, 3
ELSE
	ld a, 5
ENDC
	ld [wTopMenuItemY], a
IF DEF(_BALL_COLORS)
	ld a, 4
ELSE
	ld a, 6
ENDC
	ld [wTopMenuItemX], a
	xor a
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ld [wMenuWatchMovingOutOfBounds], a

	call HandleMenuInput
	bit B_PAD_B, a
	ret nz
	ldh a, [hCurrentMenuItem]
IF DEF(_BALL_COLORS)
	cp 5 ; BALL COLORS?
	jr nz, .notBallColors
	rfarcall DebugBallColors
	jr .menu
.notBallColors
ENDC
	cp 4 ; MUSIC?
	ret nz
	farcall DebugSoundTest
	jr .menu

DebugMenuOptions:
	db   "FIGHT"
	next "FIGHT 2"
	next "DEBUG"
	next "DEBUG 2"
IF DEF(_BALL_COLORS)
	next "MUSIC"
	next "BALL COLORS@"
ELSE
	next "MUSIC@"
ENDC

; ----------------------------------------------------------------------------
; DebugSoundTest - plays every song id in the Music table, in the real engine
; with the real song data. LEFT/RIGHT = -1/+1, DOWN/UP = -10/+10, A = replay,
; B = stop and back. The current id lives in wItemQuantity (scratch; nothing
; else is running at the debug menu). Songs added after the original 47 are
; named from DebugSongNames, starting at MUSIC_MEET_JESSIE_JAMES; ids past the
; end of that list show "NEW SONG", so importing more songs never breaks this.
; Its own section, reached by farcall from DebugMenuRun: $3A has no room for
; a name per import. It calls only HOME and keeps its strings with it.
; PUSHS/POPS so the section does not carry into the next included file.
; ----------------------------------------------------------------------------
	PUSHS
SECTION "Debug Sound Test", ROMX
DebugSoundTest:
	ld a, 1
	ld [wItemQuantity], a
.play
	call ClearScreen
	hlcoord 1, 1
	ld de, DebugSoundTestTitle
	call PlaceString
	hlcoord 1, 3
	ld de, DebugSoundTestLabel
	call PlaceString
	hlcoord 6, 3
	ld de, wItemQuantity
	lb bc, 1, 3
	call PrintNumber
	ld a, [wItemQuantity]
	sub MUSIC_MEET_JESSIE_JAMES
	ld de, DebugSoundOriginal
	jr c, .name
	cp (DebugSongNames.end - DebugSongNames) / 2
	ld de, DebugSoundNew
	jr nc, .name
	add a
	ld e, a
	ld d, 0
	ld hl, DebugSongNames
	add hl, de
	ld a, [hli]
	ld d, [hl]
	ld e, a
.name
	hlcoord 1, 5
	call PlaceString
	hlcoord 1, 9
	ld de, DebugSoundHelp
	call PlaceString
	ld a, [wItemQuantity]
	call PlayMusic
.input
	call DelayFrame
	call JoypadLowSensitivity
	ldh a, [hJoy5]
	ld b, a
	ld a, [wItemQuantity]
	bit B_PAD_B, b
	jr nz, .exit
	bit B_PAD_A, b
	jp nz, .play
	bit B_PAD_RIGHT, b
	jr z, .notRight
	inc a
	cp NUM_MUSIC_SONGS
	jr c, .store
	ld a, 1
	jr .store
.notRight
	bit B_PAD_LEFT, b
	jr z, .notLeft
	dec a
	jr nz, .store
	ld a, NUM_MUSIC_SONGS - 1
	jr .store
.notLeft
	bit B_PAD_UP, b
	jr z, .notUp
	add 10
	cp NUM_MUSIC_SONGS
	jr c, .store
	ld a, 1
	jr .store
.notUp
	bit B_PAD_DOWN, b
	jr z, .input
	sub 10
	jr z, .wrapLow
	jr nc, .store
.wrapLow
	ld a, NUM_MUSIC_SONGS - 1
.store
	ld [wItemQuantity], a
	jp .play
.exit
	xor a ; song 0 stops the music
	jp PlayMusic

DebugSoundTestTitle: db "SOUND TEST@"
DebugSoundTestLabel: db "SONG@"
DebugSoundOriginal:  db "ORIGINAL SONG@"
DebugSoundNew:       db "NEW SONG@"
DebugSoundHelp:
	db   "LEFT RIGHT: 1"
	next "UP DOWN: 10"
	next "A: REPLAY"
	next "B: BACK@"

; In MUSIC_* order from MUSIC_MEET_JESSIE_JAMES (constants/music_constants.asm).
ASSERT MUSIC_JOHTO_GYM_BATTLE == MUSIC_MEET_JESSIE_JAMES + 2
ASSERT MUSIC_DPPT_GYM == MUSIC_MEET_JESSIE_JAMES + 3
ASSERT MUSIC_CYNTHIA_BATTLE == MUSIC_MEET_JESSIE_JAMES + 4
ASSERT MUSIC_SUICUNE_BATTLE == MUSIC_MEET_JESSIE_JAMES + 8
ASSERT MUSIC_LOOK_ROCKET == MUSIC_MEET_JESSIE_JAMES + 9
ASSERT MUSIC_MEWTWO_BATTLE == MUSIC_MEET_JESSIE_JAMES + 10
ASSERT MUSIC_HO_OH_BATTLE == MUSIC_MEET_JESSIE_JAMES + 11
ASSERT MUSIC_PIKA_CUP_BATTLE == MUSIC_MEET_JESSIE_JAMES + 14
ASSERT MUSIC_PRIME_CUP_BATTLE == MUSIC_MEET_JESSIE_JAMES + 15
ASSERT MUSIC_MAGIKARP == MUSIC_MEET_JESSIE_JAMES + 16
ASSERT MUSIC_POKE_CUP13_BATTLE == MUSIC_MEET_JESSIE_JAMES + 17
ASSERT MUSIC_DPPT_FRONTIER_BRAIN == MUSIC_MEET_JESSIE_JAMES + 18
DebugSongNames:
	dw .jessieJames, .johtoGameCorner, .johtoGym, .dpptGym, .cynthia
	dw .johtoTrainer, .champion, .rocket, .suicune, .lookRocket
	dw .mewtwo, .hoOh, .pokeCup, .petitCup, .pikaCup
	dw .primeCup, .magikarp, .pokeCup13, .dpptFrontier
.end:
.jessieJames:  db "MEET JESSIE JAMES@"
.johtoGameCorner:  db "JOHTO GAME CORNER@"
.johtoGym:     db "JOHTO GYM LEADER@"
.dpptGym:      db "DPPT GYM@"
.cynthia:      db "CYNTHIA BATTLE@"
.johtoTrainer: db "JOHTO TRAINER@"
.champion:     db "CHAMPION BATTLE@"
.rocket:       db "ROCKET BATTLE@"
.suicune:      db "SUICUNE BATTLE@"
.lookRocket:   db "LOOK ROCKET@"
.mewtwo:       db "BATTLE WITH MEWTWO@"
.hoOh:         db "BATTLE! HO-OH@"
.pokeCup:      db "POKE CUP 4-6@"
.petitCup:     db "PETIT CUP 1-3@"
.pikaCup:      db "PIKA CUP 1-3@"
.primeCup:     db "PRIME CUP 1-3@"
.magikarp:     db   "POKEMON STADIUM"
               next "KIDS CLUB MEDLEY@"
.pokeCup13:    db "POKE CUP 1-3@"
.dpptFrontier: db "FRONTIER BRAIN@"
	POPS

ENDC
