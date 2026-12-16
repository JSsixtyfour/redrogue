; ============================================================
; Mini-boss framework (see K:\...\Red Rogue Files\MINIBOSS_FRAMEWORK.md)
;
; Lives in the "rogue" section (same object as random_stage_selection.asm), so
; it reaches _PickNextStage / _PickRandomUnvisitedStage / _StageBitInfo /
; RogueStageMapTable / PatchWarpEntry with plain calls, and
; SpecialEncounterRollAndAssign is plain-called from SelectAndPatchLobbyExit.
;
; SpecialEncounterRollAndAssign is the unified mini-boss/wild-area roll: one
; shared roll decides whether a special occurs this lobby visit, then which
; kind (mini-boss vs. wild area, see custom_functions/wild_area_selection.asm),
; drawing from a combined budget. Transient per-selection mini-boss state is
; packed in wRogueFlagsBitfield bits 4-7:
;   bits 4-5 = offered code (MINIBOSS_TYPE_MASK/SHIFT), bit 6 = which door,
;   bit 7 = active on the stage being entered; wMiniBossCount bit 7 extends the
;   code to types 4-5. Persistent counters:
;   wRoutesSinceSpecial (shared escalation), wMiniBossCount (completed bosses
;   and which), wWildAreaState (wild-area offer rotation + completed-stage count).
;
; This file is the OFFER half: who, which map, which door. What happens on the
; stage itself is custom_functions/miniboss_stage.asm.
; ============================================================

; Relative pick weights among the types that can be offered (MiniBossTypeWeight).
DEF MINIBOSS_WEIGHT_RIVAL    EQU 3
DEF MINIBOSS_WEIGHT_GIOVANNI EQU 3
DEF MINIBOSS_WEIGHT_KARATE   EQU 1
DEF MINIBOSS_WEIGHT_RED      EQU 2
DEF MINIBOSS_WEIGHT_GREEN    EQU 2

; What the picker needs, indexed by (type - 1): dw allowed-map list, db weight.
; The other half of the registry (class, sprite, team mode) is MiniBossStageTable
; in custom_functions/miniboss_stage.asm, in its own bank.
DEF MINIBOSS_PICK_ENTRY_SIZE EQU 3
MACRO miniboss_pick
	dw \1
	db \2
ENDM
MiniBossPickTable:
	miniboss_pick RivalMaps,       MINIBOSS_WEIGHT_RIVAL
	miniboss_pick GiovanniMaps,    MINIBOSS_WEIGHT_GIOVANNI
	miniboss_pick KarateMaps,      MINIBOSS_WEIGHT_KARATE
	miniboss_pick ProtagonistMaps, MINIBOSS_WEIGHT_RED
	miniboss_pick ProtagonistMaps, MINIBOSS_WEIGHT_GREEN
	ASSERT @ - MiniBossPickTable == NUM_MINIBOSS_TYPES * MINIBOSS_PICK_ENTRY_SIZE

; Allowed-map lists (-1 terminated). A mini-boss only manifests on a map whose
; stage script calls MiniBossCheckActivate (the encounter hook), so keep these
; in sync with the hooked routes as Step 6 rolls out.
RivalMaps:
	; ONLY maps whose stage script calls MiniBossApplyStageTrainer (the
	; encounter hook) belong here, so a door never promises a boss that can't
	; appear. His own list, kept as it was: Routes 5, 6, 12, 13 and 15 carry the
	; hook for Red and Green, and would serve him too.
	db ROUTE_1
	db ROUTE_3
	db ROUTE_9
	db ROUTE_25
	db DIGLETTS_CAVE
	db ROCK_TUNNEL_1F
	db POKEMON_TOWER_2F
	db POKEMON_TOWER_7F
	db POWER_PLANT
	db POKEMON_MANSION_1F
	db SEAFOAM_ISLANDS_1F
	db -1
GiovanniMaps:
	; Giovanni keeps to these dungeon maps (never in RivalMaps).
	db MT_MOON_1F
	db UNDERGROUND_PATH_WEST_EAST
	db VIRIDIAN_FOREST
	db ROCKET_HIDEOUT_B1F
	db -1
KarateMaps:
	; Not a RogueStageMapTable stage: MiniBossIsMapVisited special-cases it.
	db FIGHTING_DOJO
	db -1
ProtagonistMaps:
	; Red and Green: every RogueStageMapTable stage except Route 24 (the Nugget
	; Bridge gates its reward) and the S.S. Anne (its battles are spread over
	; several rooms).
	db ROUTE_1
	db ROUTE_3
	db ROUTE_5
	db ROUTE_6
	db ROUTE_9
	db ROUTE_12
	db ROUTE_13
	db ROUTE_15
	db UNDERGROUND_PATH_WEST_EAST
	db ROUTE_25
	db VIRIDIAN_FOREST
	db DIGLETTS_CAVE
	db MT_MOON_1F
	db ROCK_TUNNEL_1F
	db ROCKET_HIDEOUT_B1F
	db POKEMON_TOWER_2F
	db POKEMON_TOWER_7F
	db POWER_PLANT
	db POKEMON_MANSION_1F
	db SEAFOAM_ISLANDS_1F
	ASSERT @ - ProtagonistMaps == NUM_STAGE_MAPS - 2
	db -1

; ============================================================
; SpecialEncounterRollAndAssign  (was MiniBossRollAndAssign)
; Called from SelectAndPatchLobbyExit AFTER _PickNextStage set wRogueMap and copied it
; into both lobby doors. On a route-next selection past the first route, may turn the
; lobby into a special plus a normal route, a boss-versus-wild choice, or a
; mandatory single destination. No-ops on gym-next / first route. The policy
; preserves the shared escalation and budgets both half-run quotas together.
; ============================================================
SpecialEncounterRollAndAssign::
	; clear transient mini-boss bits from any prior selection
	call MiniBossClearOffer
	; Phase 7a: clear last selection's stage event. This must happen BEFORE the
	; gym-next / first-route gates below, not inside .doWildArea, because those
	; gates return early and would otherwise leave a stale event armed for a
	; stage the player is about to enter. wStageEvent sits below
	; wGameProgressFlagsEnd, so nothing else ever zeroes it.
	xor a
	ld [wStageEvent], a
	farcall StageEventClearStagedSprites
	; farcall destroys a/b/c/h/l on both sides - only d/e and the flags
	; survive. hl was pointing at wRogueFlagsBitfield and the gym-next gate
	; below still reads [hl], so it has to be reloaded. (This clear became a
	; farcall in 7d, when the stage-event support moved to its own section;
	; as a plain call it did not disturb hl.)
	ld hl, wRogueFlagsBitfield
IF DEF(_DEBUG)
	; Debug 2 choices 3/4 bypass normal eligibility and chance gates.
	ld a, [wStatusFlags6]
	bit BIT_DEBUG2_MODE, a
	jr z, .normalGates
	ld a, [wDebug2ForcedDoor1]
	and %11000000
	cp %10000000
	jr nz, .debugCheckWild
	ld e, 1
	jp .doMiniBoss
.debugCheckWild
	cp %11000000
	jr nz, .normalGates
	ld e, %00000110         ; wild area + mandatory destination
	jr .doWildArea
.normalGates
ENDC
	; gate: route-next only (gym-next has one door, no special)
	bit BIT_ROGUE_GYM_NEXT, [hl]
	ret nz
	; gate: never on the first route
	call GetRunProgress
	cp MINIBOSS_FIRST_BATTLECOUNT
	ret c
	; e: bit 0 miniboss needed, bit 1 wild needed, bit 2 mandatory,
	; bit 3 offer both. Policy owns the joint half-run quota and escalation.
	farcall SpecialEncounterPolicy
	ld a, e
	and a
	ret z
	bit 3, e
	jr nz, .doBoth
	bit 0, e
	jr z, .doWildArea
	bit 1, e
	jr z, .doMiniBoss
	push de
	ld c, 2
	call Rangerandom
	pop de
	and a
	jr nz, .doWildArea
.doMiniBoss:
	push de
	call MiniBossPickTypeAndStage
	pop de
	ret nc
	push de
	bit 2, e
	call z, MiniBossSeparateRoute ; a mandatory boss takes both doors: nothing to separate
	call MiniBossAssignDoors
	pop de
	bit 2, e
	ret z
	; Collapse to the assigned boss with door 1's displayed item prize.
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_DOOR, a
	ld a, [wLobbyDoor1StageMap]
	jr z, .collapseBoss
	ld a, [wLobbyDoor2StageMap]
.collapseBoss
	ld [wLobbyDoor1StageMap], a
	ld [wLobbyDoor2StageMap], a
	ld hl, wRogueFlagsBitfield
	res BIT_MINIBOSS_DOOR, [hl]
	ret
.doWildArea:
	bit 2, e
	jr z, .waChoosable
	scf
	jr .waAssign
.waChoosable:
	and a
.waAssign:
	call WildAreaPickAndAssign
	jp StageEventRoll
.doBoth:
	call MiniBossPickTypeAndStage
	ret nc
	call MiniBossAssignDoors      ; the wild area replaces the normal route below
	call WildAreaPickType
	call WildAreaTypeToMap
	ld b, a
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_DOOR, a
	ld a, b
	jr z, .wildDoor2
	ld [wLobbyDoor1StageMap], a
	jp StageEventRoll
.wildDoor2
	ld [wLobbyDoor2StageMap], a
	jp StageEventRoll

; OUTPUT: a = completed wild-area count this run (bits 3-4, 0-3).
; Clobbers a only.
GetWildAreaCount:
	ld a, [wWildAreaState]
	and WILD_AREA_COUNT_MASK
	srl a
	srl a
	srl a
	ret

; a = number of set bits in wObtainedBadges (0-8)
MiniBossCountBadges:
	ld a, [wObtainedBadges]
	ld b, 0
	ld c, 8
.loop
	srl a
	jr nc, .skip
	inc b
.skip
	dec c
	jr nz, .loop
	ld a, b
	ret

; Withdraws any offered mini-boss and the active mark. The count and the record
; of who was beaten stay. Clobbers a/hl.
MiniBossClearOffer:
	ld hl, wMiniBossCount
	res BIT_MINIBOSS_OFFER_EXT, [hl]
	ld hl, wRogueFlagsBitfield
	ld a, [hl]
	and ~(MINIBOSS_TYPE_MASK | 1 << BIT_MINIBOSS_DOOR | 1 << BIT_MINIBOSS_ACTIVE) & $ff
	ld [hl], a
	ret

; Picks who is offered, weighted over the types that may appear and still have an
; unvisited map. If none has one (late Endless), puts the stages back to fresh-run
; state and picks over every type that may appear, any map.
; Returns carry set with a = type, b = chosen mini-boss map; carry clear if nobody
; may appear.
MiniBossPickTypeAndStage:
IF DEF(_DEBUG)
	; Debug 2 can name the boss outright. Door 1 carries the index because a
	; mini-boss visit only ever has one special door, and the config screen's
	; list is 1-based over the ROLLABLE types, which is exactly the type id.
	; It may name one already beaten this circuit, but never the player's double.
	ld a, [wStatusFlags6]
	bit BIT_DEBUG2_MODE, a
	jr z, .noForcedType
	ld a, [wDebug2ForcedDoor1]
	and %00011111
	jr z, .noForcedType           ; 0 = random
	cp MINIBOSS_MAX_ROLLABLE_TYPE + 1
	jr nc, .noForcedType          ; out of range, or a type with no encounter hook
	ld c, a                       ; c = forced type, as .found expects
	call MiniBossIsPlayersDouble
	jr z, .noForcedType
	push bc
	ld a, c
	call BossHasUnvisitedMap
	pop bc
	ld e, 0
	jr c, .found
	inc e                         ; none left: any of its maps
	jr .found
.noForcedType
ENDC
	ld e, 0                       ; e = 0: only types with an unvisited map
	call .roll
	ret c
	farcall RecycleStagePool      ; or the boss could be beaten already on arrival
	ld e, 1                       ; e = 1: any map
.roll
	ld b, 0                       ; b = total weight
	ld c, 1                       ; c = type iterator
.sum
	call MiniBossTypeWeight
	add b
	ld b, a
	inc c
	ld a, c
	cp MINIBOSS_MAX_ROLLABLE_TYPE + 1
	jr nz, .sum
	ld a, b
	and a
	ret z                         ; carry clear: nobody
	ld c, b
	call Rangerandom              ; a = [0, total - 1]; keeps bc/de/hl
	ld d, a                       ; d = remaining roll
	ld c, 1
.walk
	call MiniBossTypeWeight       ; 0 = skipped: the subtraction below cannot borrow
	ld b, a
	ld a, d
	sub b
	jr c, .found
	ld d, a
	inc c
	jr .walk
.found
	; c = chosen type, e = 0 unvisited maps only / 1 any
	push bc
	ld a, e
	and a
	ld a, c
	jr nz, .anyMap
	call PickUnvisitedMapForBoss
	jr .gotMap
.anyMap
	call PickAnyMapForBoss
.gotMap
	ld a, b
	pop bc
	ld b, a                       ; b = map
	ld a, c                       ; a = type
	scf
	ret

; The one eligibility rule, used both to total the weights and to walk them.
; c = type, e = 0 to require an unvisited map. Returns a = its pick weight, or 0
; if it cannot be offered: the player's double, beaten this circuit, or out of
; maps. Keeps bc/de; clobbers hl.
MiniBossTypeWeight:
	push bc
	push de
	call MiniBossIsPlayersDouble
	jr z, .none
	call MiniBossDefeatedBit      ; a = its bit in wMiniBossCount
	ld hl, wMiniBossCount
	and [hl]
	jr nz, .none
	ld a, e
	and a
	jr z, .needMap
	ld a, c
	cp MINIBOSS_KARATE
	jr nz, .weight                ; the Dojo is once per circuit: never revisited
.needMap
	push bc
	ld a, c
	call BossHasUnvisitedMap
	pop bc
	jr nc, .none
.weight
	ld a, c
	call GetBossPickEntry
	inc hl
	inc hl
	ld a, [hl]
	jr .done
.none
	xor a
.done
	pop de
	pop bc
	ret

; c = type -> Z if it is the character the player looks like. Clobbers a.
; Appearance only: not the name, the follower or a run outfit.
MiniBossIsPlayersDouble:
	ld a, c
	cp MINIBOSS_RED
	ld a, [wPlayerAppearance]
	jr z, .red
	cp PLAYER_APPEARANCE_GREEN
	ret nz
	ld a, c
	cp MINIBOSS_GREEN
	ret
.red
	cp PLAYER_APPEARANCE_RED
	ret

; c = type -> a = its defeated bit in wMiniBossCount. Clobbers b.
MiniBossDefeatedBit:
	ld b, c
	ld a, 1 << (MINIBOSS_DEFEATED_SHIFT - 1)
.shift
	add a
	dec b
	jr nz, .shift
	ret

; a = boss type -> carry set if any map in its list is unvisited/eligible.
BossHasUnvisitedMap:
	call GetBossMapList     ; hl -> map list
.loop
	ld a, [hl]
	inc hl
	cp -1
	jr z, .none
	push hl
	call MiniBossIsMapVisited ; a = 1 visited/ineligible, 0 pickable
	and a
	pop hl
	jr nz, .loop
	scf                     ; found a pickable map
	ret
.none
	and a
	ret

; a = boss type -> b = a random UNVISITED map from its list (caller guarantees
; at least one exists).
PickUnvisitedMapForBoss:
	call GetBossMapList
	push hl                 ; save list start for pass 2
	ld b, 0                 ; b = unvisited count
.cnt
	ld a, [hl]
	inc hl
	cp -1
	jr z, .cntDone
	push hl
	push bc
	call MiniBossIsMapVisited
	and a
	pop bc
	pop hl
	jr nz, .cnt
	inc b
	jr .cnt
.cntDone
	ld c, b
	call Rangerandom        ; a = [0, count-1]
	ld c, a                 ; c = target
	pop hl                  ; hl -> list start
.pick
	ld a, [hl]
	inc hl
	cp -1
	ret z                   ; safety
	push hl
	push bc
	push af                 ; save candidate map (a)
	call MiniBossIsMapVisited ; input a = map -> a = 0/1
	ld d, a                 ; d = visited flag
	pop af                  ; a = candidate map
	pop bc                  ; b junk, c = target
	pop hl
	ld e, a                 ; e = candidate map
	ld a, d
	and a
	jr nz, .pick            ; visited -> skip
	ld a, c
	and a
	jr z, .chosen
	dec c
	jr .pick
.chosen
	ld b, e
	ret

; a = boss type -> b = a random map from its list, IGNORING the visited set.
PickAnyMapForBoss:
	call GetBossMapList
	push hl
	ld b, 0
.cnt
	ld a, [hl]
	inc hl
	cp -1
	jr z, .cntDone
	inc b
	jr .cnt
.cntDone
	ld c, b
	call Rangerandom        ; a = [0, count-1]
	pop hl
	ld d, 0
	ld e, a
	add hl, de
	ld b, [hl]
	ret

; a = boss type -> hl = its allowed-map list. Clobbers a/bc.
GetBossMapList:
	call GetBossPickEntry
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ret

; a = boss type (1-based) -> hl = its MiniBossPickTable entry. Clobbers a/bc.
GetBossPickEntry:
	ld hl, MiniBossPickTable - MINIBOSS_PICK_ENTRY_SIZE
	ld bc, MINIBOSS_PICK_ENTRY_SIZE
	jp AddNTimes

; a = map id -> a = 1 if that map is already visited this run OR not a stage
; map (ineligible), else a = 0. For a stage map, also hl = its byte of
; wVisitedStagesBitfield and b = its bit there. Clobbers bc/de/hl.
MiniBossIsMapVisited:
	; The Karate Master's Dojo is no RogueStageMapTable stage; its own run-zone
	; event makes it once per circuit (EndlessContinue resets it).
	cp FIGHTING_DOJO
	jr nz, .stageMap
	ld a, [wEventFlags + EVENT_FIGHTING_DOJO_VISITED / 8]
	and 1 << (EVENT_FIGHTING_DOJO_VISITED % 8)
	jr z, .unvisited
	ld a, 1
	ret
.stageMap
	ld b, a                 ; b = target map id
	ld hl, RogueStageMapTable
	ld c, 0                 ; c = stage index
.scan
	ld a, [hli]
	cp -1
	jr z, .ineligible
	cp b
	jr z, .found
	inc c
	jr .scan
.found
	call _StageBitInfo      ; hl -> byte, b = mask (uses c = stage index)
	ld a, [hl]
	and b
	jr z, .unvisited
	ld a, 1
	ret
.unvisited
	xor a
	ret
.ineligible
	ld a, 1
	ret

; b = mini-boss map. Re-picks the normal route (wRogueMap) if it is that map, or both
; doors would lead to the boss: the lobby walls off door 2, and the one door left may
; carry the normal route's sign. The boss's map counts as visited for the draw, so the
; draw cannot repeat it. If it was the last unvisited stage, the picker starts the pool
; again, one visit earlier than it would have; that draw can land on the boss's map, and
; the second pass cannot. The boss's map ends unvisited either way. Keeps a/b.
MiniBossSeparateRoute:
	push af
.check
	ld a, [wRogueMap]
	cp b
	jr nz, .done
	push bc
	call MiniBossIsMapVisited      ; hl/b = its byte and bit: wRogueMap is a stage
	ld a, [hl]
	or b
	ld [hl], a
	push hl
	push bc
	call _PickRandomUnvisitedStage ; -> wRogueMap
	pop bc
	pop hl
	ld a, b
	cpl
	and [hl]
	ld [hl], a
	pop bc
	jr .check
.done
	pop af
	ret

; a = boss type, b = mini-boss map. Randomizes which lobby door is the mini-boss; the
; other door gets the normal route (wRogueMap). The caller sees to it that the two
; differ when both are to stay open (MiniBossSeparateRoute). Writes
; wLobbyDoor1/2StageMap, bits 4-6 and the extension bit.
MiniBossAssignDoors:
	push af                 ; save type (a)
	push bc                 ; save mini-boss map (b)
	ld c, 2
	call Rangerandom        ; a = 0 (door1 = boss) or 1 (door2 = boss)
	pop bc                  ; b = mini-boss map
	pop de                  ; d = type
	ld hl, wRogueFlagsBitfield
	and a
	jr z, .door1
	set BIT_MINIBOSS_DOOR, [hl]
	ld a, [wRogueMap]
	ld [wLobbyDoor1StageMap], a
	ld a, b
	ld [wLobbyDoor2StageMap], a
	jr .setType
.door1
	res BIT_MINIBOSS_DOOR, [hl]
	ld a, b
	ld [wLobbyDoor1StageMap], a
	ld a, [wRogueMap]
	ld [wLobbyDoor2StageMap], a
.setType
	; The caller started from MiniBossClearOffer, so the code field and the
	; extension bit are both clear.
	ld a, d                 ; type (1-5)
	cp MINIBOSS_EXT_TYPE_BASE + 1
	jr c, .haveCode
	push hl
	ld hl, wMiniBossCount
	set BIT_MINIBOSS_OFFER_EXT, [hl]
	pop hl
	sub MINIBOSS_EXT_TYPE_BASE
.haveCode
	ASSERT MINIBOSS_TYPE_SHIFT == 4
	swap a                  ; code 1-3 -> bits 4-5
	or [hl]
	ld [hl], a
	ret
