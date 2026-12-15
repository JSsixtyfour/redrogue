; custom_functions/procedural_stage_hooks.asm
;
; Load-time procedural-stage hooks, moved OUT of home/overworld.asm's LoadMapData
; to relieve ROM0/HOME bank pressure (the inline versions overflowed ROM0). These
; are farcall'd from LoadMapData, the same pattern master uses for
; MiniBossPatchStageSprite. All four procedural Wild Areas use this dispatch.

SECTION "ProcStageHooks", ROMX

; Patch wSprite01's PICTUREID to the rolled boss's overworld-sprite category
; BEFORE InitMapSprites loads tile patterns, for the procedural cave/forest maps.
; The SPRITE_* constant was staged into SRAM by the assigned-area preload.
ProcBossPatchStageSprite::
	farcall StageEventDisarmOnOtherStage ; every map load: took the non-wild door?
	farcall MiniBossPatchStageSprite   ; chained here to save a HOME farcall; a map is
	                                   ; never both a miniboss stage and a procedural
	                                   ; stage, so order between them does not matter
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr z, .cave
	cp PROCEDURAL_FOREST
	jr z, .forest
	cp PROCEDURAL_FACILITY
	jp z, .facility
	cp SILPH_CO_DORM
	jr z, .dorm
	cp AI_LAIR
	jr z, .aiLair
	cp PROCEDURAL_CAVE_SUBROOM
	jr z, .caveSubroom
	cp PROCEDURAL_FOREST_GROTTO
	jr z, .grotto
	cp PROCEDURAL_FACILITY_SUBROOM
	jr z, .grotto                 ; only the optional encounter to patch
	cp PROCEDURAL_FOREST_REST_HOUSE
	jr z, .restHouse
	cp PROCEDURAL_CEMETERY_1
	jp z, .cemetery
	cp PROCEDURAL_CEMETERY_2
	jp z, .cemetery
	cp PROCEDURAL_CEMETERY_3
	jp z, .cemetery
	cp PROCEDURAL_CEMETERY_4
	jp z, .cemetery
	ret
.dorm
	rfarjp RoomPatchSprites
.restHouse
	rfarjp CupLassPatchSprites    ; the gambler's object, when she has it
.grotto
	rfarjp OptionalEncounterPatchSprite
.caveSubroom
	farcall CaveSubroomPatchSprites ; the lake and mountain Pokemon
	farcall OptionalEncounterPatchSprite
	ret
.aiLair
	farcall AILairPatchMirrorSprite
	ret
.cave
	; The deep floor: first, before anything reads the cave's SRAM, put the
	; floor the saved bit names into the live buffer (a reset can leave the
	; other floor there). No-op unless the cave is deep.
	farcall CaveDeepReconcile
	farcall CaveFallbackPatchSprites ; Phase 4: objects 8-9, zero unless used
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, [sProcCaveStagingBossSprite]
	ld b, a                          ; save sprite constant before closing SRAM
	jr .close
.forest
	; The Forest's deep floor, as the cave's: the saved floor's state into the
	; live copy before anything reads it. No-op unless the Forest is deep.
	farcall ForestDeepReconcile
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, [sProcForestBossSprite]
	ld b, a
	jr .close
.facility
	; The deep floor's reconcile first, then slot 13's picture (0 unless the
	; encounter stands here): custom_functions/facility_deep_floor.asm.
	farcall FacilityDeepReconcile
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sProcFacilityStagingBuffer)
	ld [rRAMB], a
	ld a, [sProcFacilityBossSprite]
	ld b, a
.close
	; Phase 7b: the stage-event NPC sprites ride along in the SAME open-SRAM
	; window as the boss sprite, read here and installed below. They live in
	; bank 0 while the Facility's boss sprite came from bank 1, so re-select
	; bank 0 before reading them rather than inheriting whichever branch ran.
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, [sStageEventSprite6]
	ld d, a
	ld a, [sStageEventSprite7]
	ld e, a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, b
	ld [wSprite01StateData1 + SPRITESTATEDATA1_PICTUREID], a

	; --- stage-event NPC slots: ONLY on maps that actually declare them -----
	; MEASURED BUG, 2026-09-17. This patch was originally unconditional, on the
	; reasoning that only one wild area is ever live so a stage without NPC
	; slots "has no object for the write to affect". That reasoning is wrong
	; twice, and both ways are real:
	;
	;   * FOREST - LoadMapHeader zeroes slots 01-15 and then loads only
	;     wNumSprites objects, so the forest's slots 6/7 are genuinely empty.
	;     Writing a PICTUREID into one does not hit a dormant object, it
	;     CREATES one. And sStageEventSprite6/7 are written only by
	;     PCPreloadCave, so after any cave visit with an armed event they still
	;     hold that event's sprites. Probed directly: entering the forest with
	;     $4b/$4c staged produced wNumSprites=5 with slots 6 and 7 holding
	;     $4b/$4c at MapX=0 - a phantom Jessie and James on a map that never
	;     declared them, costing two 12-tile VRAM slots.
	;   * FACILITY - worse, because there the write would LAND on something.
	;     Its slots 6-9 are the four fake item balls, so an unconditional patch
	;     would replace a pokeball's sprite with a villain's. That is why the
	;     Facility's own pair lives at slots 10-11 instead (see below) - it is
	;     the same reason Forest was safe to reuse slots 6-7 and Facility was
	;     not.
	;
	; So the patch is gated to the maps that own these slots, AND to the slot
	; pair each map actually declared. CONTRACT for adding another stage: it
	; needs BOTH the object slots in its object list AND a farcall to
	; StageEventStageSprites in its own preload, and only then a case here.
	; Gating on wNumSprites instead would be wrong - the Facility has nine
	; objects even before its own pair and would pass that test wrongly.
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr z, .npcSlotsCave
	cp PROCEDURAL_FOREST
	jr z, .npcSlotsForest
	cp PROCEDURAL_FACILITY
	jr z, .npcSlots1011
	ret
.npcSlotsForest
	call .npcSlots67
	; The deep Forest's floor 2 pictures (forest_deep_floor.asm), last.
	farjp ForestDeepPatchSprites
.npcSlotsCave
	call .npcSlots67
	; Then the deep floor's pictures, last: its optional encounter's slot, and
	; on floor 2 the floor-1 objects it does not use (cave_deep_floor_post.asm).
	farjp CaveDeepPatchSprites
.npcSlots67
	; 0 here is not "hide it later" but "this slot does not exist":
	; LoadMapSpriteTilePatterns skips a zero PICTUREID outright, so an unarmed
	; event costs no VRAM tile-pattern slot.
	ld a, d
	ld [wSprite06StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ld a, e
	ld [wSprite07StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ret
.npcSlots1011
	ld a, d
	ld [wSprite10StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ld a, e
	ld [wSprite11StateData1 + SPRITESTATEDATA1_PICTUREID], a
	; The deep Facility's floor 2 pictures, last.
	farjp FacilityDeepPatchSprites

.cemetery
	; The cemetery has NO overworld boss sprite - its boss is a coordinate
	; trigger (ProceduralCemetery4BossCoords) - so it must not fall into
	; .close below, which writes a boss PICTUREID into slot 1. Slot 1 here is
	; the floor's pokeball. Only the stage-event pair needs patching.
	;
	; Gated on the floor, and that gate is the whole point: the cemetery is
	; four maps and the pair is on exactly one of them, so an ungated patch
	; would create phantom NPCs on the other three - the same bug the comment
	; above records for the forest, but firing three times out of four.
	;
	; The answer comes back in e, not in a or the flags: this is a farcall,
	; and Bankswitch destroys a/b/c/h/l on the return leg.
	; Phase 4: his picture on his floor only, after the extra floors project his
	; floor and the hideout's onto this one (CemDeepPatchSprite, $28; $3C is full).
	farcall CemDeepPatchSprite
	farcall PCemStageEventNpcsHereFar   ; -> e = 1 here, 0 not here
	ld a, e
	and a
	jr z, .cemNoNpcs
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, [sStageEventSprite6]
	ld d, a
	ld a, [sStageEventSprite7]
	ld e, a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, d
	ld [wSprite02StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ld a, e
	ld [wSprite03StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ret
.cemNoNpcs
	; 0 is "this slot does not exist", not "hide it later":
	; LoadMapSpriteTilePatterns skips a zero PICTUREID outright, so the three
	; floors without the pair pay no VRAM tile-pattern slot for it.
	xor a
	ld [wSprite02StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ld [wSprite03StateData1 + SPRITESTATEDATA1_PICTUREID], a
	ret

; Procedural preload (at PALLET_TOWN entry) + per-map finalize dispatch. Runs
; after LoadTileBlockMap, before LoadTilesetTilePatternData. Uses farcall (NOT
; homecall) to reach the generators, because homecall is only valid from a HOME
; caller and this routine itself lives in ROMX.
ProcStageLoadDispatch::
	call .dispatch
	call DisarmWildAreaEntrance
	; Every map load, once sprites and any procedural contents are final and
	; before LoadMapData's SET_PAL_OVERWORLD: rebuild the rarity ball colours
	; (custom_functions/ball_rarity.asm). Battle return and Continue land here too.
	farjp RefreshBallRarityCacheAtLoad
.dispatch
	rfarcall RecordStageMapLoad  ; rst forms: this bank ($3C) is full
	rfarcall RentalRecordMapLoad
.noExitBattles
	ldh a, [hCurMap]
	cp PALLET_TOWN
	jr nz, .notPalletTown
	;farcall PCPreloadCave
	;farcall PCemGenerateMaps
	;farcall PFPreloadForest
	ret                          ; PALLET_TOWN is never also a procedural map
.notPalletTown
	cp INDIGO_PLATEAU_LOBBY
	jr nz, .notLobby
	rfarjp LobbyResidentsAtLoad  ; this visit's residents, before the screen is on
.notLobby
	; SILPH_CO_B1F's doors at (6,0)/(7,0) were a wild-area test entrance that
	; preloaded a fresh cave (and rolled a stage event) on every B1F load. They
	; lead to the Credit Exchange again as of 2026-09-28, so B1F stages nothing.
	cp SILPH_CO_DORM
	jr nz, .notDorm
	farcall RoomStampBlocks
	ret
.notDorm
	cp PROCEDURAL_CAVE_1
	jr nz, .notCave
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall PCFinalizeCave
	farcall CaveDeepAfterFinalize   ; the deep floor: decide, then per-floor fixups
	pop af
	call ProcGenerationEndDoubleSpeed
	ret
.notCave
	cp PROCEDURAL_FOREST
	jr nz, .notForest
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall PFinalizeForest
	farcall FGArmForestWarp
	farcall ForestDeepAfterFinalize ; the deep floor's per-floor fixups
	pop af
	call ProcGenerationEndDoubleSpeed
	ret
.notForest
	cp PROCEDURAL_FOREST_GROTTO
	jr nz, .notGrotto
	farcall FGLoadGrotto
	ret
.notGrotto
	cp PROCEDURAL_FOREST_REST_HOUSE
	jr nz, .notForestRestHouse
	farcall PFRestHouseLoad         ; its way out leads to this forest's door
	ret
.notForestRestHouse
	cp PROCEDURAL_CAVE_SUBROOM
	jr nz, .notCaveSubroom
	farcall CaveSubroomLoadWithSigns ; its ladders climb back onto the cave's
	farcall OptionalEncounterPlaceCave
	ret
.notCaveSubroom
	cp PROCEDURAL_FACILITY_SUBROOM
	jr nz, .notFacilitySubroom
	farcall FacSubroomLoad          ; stamps this Facility's rolled room piece
	farcall OptionalEncounterPlaceFacility
	ret
.notFacilitySubroom
	cp PROCEDURAL_FACILITY
	jr nz, .notFacility
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall PFacFinalize
	pop af
	call ProcGenerationEndDoubleSpeed
	farcall FacilityDeepAfterFinalize ; OptionalEncounterPlaceFacility, then the deep floor
	ret
.notFacility
	cp PROCEDURAL_CEMETERY_1
	jr z, .cemetery
	cp PROCEDURAL_CEMETERY_2
	jr z, .cemetery
	cp PROCEDURAL_CEMETERY_3
	jr z, .cemetery
	cp PROCEDURAL_CEMETERY_4
	ret nz
.cemetery
	call ProcGenerationBeginDoubleSpeed
	push af
	; PCemFinalizeMap, wrapped by the extra floors (cemetery_deep_floor.asm):
	; maps 2 and 3 follow the leg the player is on before the generator reads
	; them, and the two retargeted stairs are armed after it. In $28, as $3C
	; has no room for more calls.
	farcall CemDeepFinalizeMap
	pop af
	call ProcGenerationEndDoubleSpeed
	ret

; Wild Areas are one-way: every entry map's warp entry 0 (its entrance, the
; LAST_MAP warp back to the lobby) is pushed off the map on each load, so
; stepping back onto the arrival tile, or walking off the map edge beside it,
; leaves nobody. Safe here: LoadMapHeader has already placed the player from
; that entry, and the finalizers above (PFacFinalize rewrites entry 0) have
; run. Cemetery floors 2-4 keep theirs; they lead to the floor before.
DEF WILD_ENTRANCE_NONE EQU $FF ; a disarmed entrance warp's Y
DisarmWildAreaEntrance:
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr z, .disarm
	cp PROCEDURAL_FOREST
	jr z, .disarm
	cp PROCEDURAL_FACILITY
	jr z, .disarm
	cp PROCEDURAL_CEMETERY_1
	ret nz
.disarm
	ld a, WILD_ENTRANCE_NONE
	ld [wWarpEntries], a
	ret

; Called from IndigoPlateauLobby_Script right after SelectAndPatchLobbyExit, so the
; assigned wild-area map's generator runs while the player is still in the lobby (hides
; the generation latency; without this a lobby->wild-area door warp would hit
; PCFinalize* against an un-populated SRAM staging buffer). Preloads only the one
; assigned type. No-op if neither door is a wild-area entry map.
ProcPreloadAssignedWildArea::
	ld a, [wLobbyDoor1StageMap]
	call .classify           ; 1=cave 2=forest 3=cem 4=facility, 0=not wild
	and a
	jr nz, .preload
	ld a, [wLobbyDoor2StageMap]
	call .classify
	and a
	ret z
.preload:
	dec a
	jr z, .cave
	dec a
	jr z, .forest
	dec a
	jp z, .cemetery
	jr .facility
.cemetery
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall CemDeepGenerateMaps     ; PCemGenerateMaps, then the extra floors' decision (cemetery_deep_floor.asm)
	pop af
	call ProcGenerationEndDoubleSpeed
	ret
.cave:
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall PCPreloadCave
	farcall CaveDeepLobbyReset      ; a new cave: floor 1, not deep
	pop af
	call ProcGenerationEndDoubleSpeed
	ret
.forest:
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall PFPreloadForest
	pop af
	call ProcGenerationEndDoubleSpeed
	ret
.facility:
	call ProcGenerationBeginDoubleSpeed
	push af
	farcall PFacPreload
	pop af
	call ProcGenerationEndDoubleSpeed
	ret
; a = map id -> a = 1 (cave) / 2 (forest) / 3 (cemetery_1) /
; 4 (facility) / 0 (not a wild entry map).
.classify:
	cp PROCEDURAL_CAVE_1
	jr z, .isCave
	cp PROCEDURAL_FOREST
	jr z, .isForest
	cp PROCEDURAL_CEMETERY_1
	jr z, .isCem
	cp PROCEDURAL_FACILITY
	jr z, .isFacility
	xor a
	ret
.isCave:
	ld a, 1
	ret
.isForest:
	ld a, 2
	ret
.isCem:
	ld a, 3
	ret
.isFacility:
	ld a, 4
	ret

; Run active procedural generation at the speed selected by ShinRed's CGB
; 60 fps option while preserving the caller's original CPU speed. Return $ff
; when no restoration is needed (DMG or already double), or 0 when this call
; switched a CGB from normal to double speed.
ProcGenerationBeginDoubleSpeed:
	ldh a, [hGBC]
	and a
	ld a, $ff
	ret z
	ldh a, [rKEY1]
	bit 7, a
	ld a, $ff
	ret nz
	predef SetCPUSpeed
	xor a
	ret

ProcGenerationEndDoubleSpeed:
	inc a
	ret z
	predef SingleCPUSpeed
	ret
