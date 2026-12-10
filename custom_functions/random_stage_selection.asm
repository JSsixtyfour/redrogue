; custom_functions/random_stage_selection.asm
;
; No-duplicate stage selection for the roguelike run.
; Uses a 4-byte bitfield (wVisitedStagesBitfield) where bit N
; tracks whether stage N (by index in RogueStageMapTable) has
; been visited this run.
;
; RogueStageMapTable and IsRogueStageMap live here (rogue bank) so that
; _PickRandomUnvisitedStage can read the table directly without a bank switch.
DEF NUM_STAGE_MAPS EQU 22
; GAME_CORNER is a route stand-in (Gambler's Paradise) that is deliberately not
; in this table. A change applied to every route here must be applied to
; scripts/GameCorner.asm and data/maps/objects/GameCorner.asm as well.
; The same goes for the other route-shaped stages outside this table:
; VICTORY_ROAD_1F (the fixed pre-Elite-Four stage, scripts/VictoryRoad1F.asm)
; and FIGHTING_DOJO (the Karate Master mini-boss stage, scripts/FightingDojo.asm).

RogueStageMapTable:
	db ROUTE_1
	db ROUTE_3
	db ROUTE_5
	db ROUTE_6
	db ROUTE_9
	db ROUTE_12
	db ROUTE_13
	db ROUTE_15
	db UNDERGROUND_PATH_WEST_EAST
	db ROUTE_24          ; unique: reward gated by Nugget Bridge NPC (vanilla nugget flow), not ALL_TRAINERS_MASK
	db ROUTE_25
	db VIRIDIAN_FOREST
	db DIGLETTS_CAVE
	db MT_MOON_1F
	db ROCK_TUNNEL_1F
	db ROCKET_HIDEOUT_B1F
	db POKEMON_TOWER_2F
	db POKEMON_TOWER_7F
	db SS_ANNE_B1F       ; unique: custom multi-room mechanics and EVENT_SSANNE_ALL_TRAINERS_DEFEATED gate
	db POWER_PLANT
	db POKEMON_MANSION_1F
	db SEAFOAM_ISLANDS_1F
	db -1
    
    ; VICTORY_ROAD_1F is a specialized stage only faced after 8th gym

; Badge bit → gym map. Index matches wObtainedBadges bit position (0=Boulder…7=Earth).
;
; PHASE 7: this is now only the FALLBACK, used while wRunGymLineup is still all
; zeroes. Once a lineup is rolled, _PickNextGym resolves badge bit i through
; wRunGymLineup[i] -> GymMapByLeader instead, so which eight gyms a run visits
; stops being fixed. Kept rather than deleted because an unrolled lineup is a
; real state (a save from before Phase 7, or the first lobby entry of a run
; before the roll) and the vanilla Kanto eight is the right answer there.
GymMapByBadge:
	db PEWTER_GYM      ; bit 0 – Boulder Badge
	db CERULEAN_GYM    ; bit 1 – Cascade Badge
	db VERMILION_GYM   ; bit 2 – Thunder Badge
	db CELADON_GYM     ; bit 3 – Rainbow Badge
	db FUCHSIA_GYM     ; bit 4 – Soul Badge
	db SAFFRON_GYM     ; bit 5 – Marsh Badge
	db CINNABAR_GYM    ; bit 6 – Volcano Badge
	db VIRIDIAN_GYM    ; bit 7 – Earth Badge

; ------------------------------------------------------------
; The gym-leader pool. ONE ROW PER POOL INDEX, and the index is what
; wGymsUsedMask's bits and wRunGymLineup's draw both count in.
;
; ORDER IS SIGNIFICANT twice over: the eight Kanto leaders must come first so
; the pool size alone (NUM_GYM_POOL_KANTO or NUM_GYM_POOL_ALL) expresses the
; Johto gate, and KOGA's index is named because it is the one entry whose
; OCCUPANT is not fixed.
;
; Janine is not a ninth Johto leader and has no gym of her own: she is the
; alternate occupant of FUCHSIA_GYM, toggled against Koga by a coin flip at
; roll time (scripts/FuchsiaGym.asm carries both objects). So the pool is 16
; entries, not 17, and index 4 holds KOGA or JANINE.
;
; The gym-to-leader mapping is otherwise FIXED - Pewter is always Brock. The
; lineup decides which eight gyms you visit, not who stands in them.
; ------------------------------------------------------------
; The rows are a macro so custom_functions/endless.asm (EndlessSeedGymHistory)
; expands the SAME list in its own bank instead of keeping a second copy that
; could drift from this order.
MACRO gym_leader_pool_rows
	db BROCK         ; 0   PEWTER_GYM
	db MISTY         ; 1   CERULEAN_GYM
	db LT_SURGE      ; 2   VERMILION_GYM
	db ERIKA         ; 3   CELADON_GYM
	db KOGA          ; 4   FUCHSIA_GYM   (or JANINE - see above)
	db SABRINA       ; 5   SAFFRON_GYM
	db BLAINE        ; 6   CINNABAR_GYM
	db GIOVANNI      ; 7   VIRIDIAN_GYM
	db FALKNER       ; 8   VIOLET_GYM     Johto only
	db BUGSY         ; 9   AZALEA_GYM     Johto only
	db WHITNEY       ; 10  GOLDENROD_GYM  Johto only
	db MORTY         ; 11  ECRUTEAK_GYM   Johto only
	db CHUCK         ; 12  CIANWOOD_GYM   Johto only
	db JASMINE       ; 13  OLIVINE_GYM    Johto only
	db PRYCE         ; 14  MAHOGANY_GYM   Johto only
	db CLAIR         ; 15  BLACKTHORN_GYM Johto only
ENDM
GymLeaderPool:
	gym_leader_pool_rows
DEF NUM_GYM_POOL_KANTO EQU 8
DEF NUM_GYM_POOL_ALL   EQU 16
DEF GYM_POOL_IDX_KOGA  EQU 4
ASSERT NUM_GYM_POOL_ALL <= 16, "wGymsUsedMask is 16 bits"

; Trainer class -> that leader's gym map. Seventeen rows: the sixteen pool
; entries plus JANINE, who shares Koga's pool index but is a different class
; and so needs her own row pointing at the same gym.
;
; A table scan rather than an index, because the lineup stores CLASSES and a
; class id is not a pool index. A miss answers PEWTER_GYM: not a silent
; plausible default, but a real gym with a real exit, which is what an
; unreachable-in-practice fallback should be.
GymMapByLeader:
	db BROCK,    PEWTER_GYM
	db MISTY,    CERULEAN_GYM
	db LT_SURGE, VERMILION_GYM
	db ERIKA,    CELADON_GYM
	db KOGA,     FUCHSIA_GYM
	db JANINE,   FUCHSIA_GYM    ; same gym, alternate occupant
	db SABRINA,  SAFFRON_GYM
	db BLAINE,   CINNABAR_GYM
	db GIOVANNI, VIRIDIAN_GYM
	db FALKNER,  VIOLET_GYM
	db BUGSY,    AZALEA_GYM
	db WHITNEY,  GOLDENROD_GYM
	db MORTY,    ECRUTEAK_GYM
	db CHUCK,    CIANWOOD_GYM
	db JASMINE,  OLIVINE_GYM
	db PRYCE,    MAHOGANY_GYM
	db CLAIR,    BLACKTHORN_GYM
	db -1

; ============================================================
; RogueRollGymLineup  -- farcall entry point, also called in-bank
; Draws 8 distinct leaders into wRunGymLineup and marks them in wGymsUsedMask.
;
; Two levels of no-repeat, which is the whole point of the pair:
;   WITHIN a run  - wObtainedBadges already does it. _PickNextGym picks a
;                   random UNSET badge bit, so no slot repeats until all 8 are
;                   cleared. Unchanged by this phase.
;   ACROSS runs   - wGymsUsedMask. A leader already used stays out of the next
;                   lineup, so in Johto mode two runs cover all 16 leaders
;                   before anyone repeats. When fewer than 8 candidates remain
;                   the mask is cleared and a fresh cycle starts, which in
;                   Kanto-only mode is every run (8 of 8 used) and is the
;                   correct degenerate behaviour.
;
; CLOBBERS: a, bc, de, hl
; ============================================================
; Register budget, which is why the helpers below are so careful: c holds the
; pool size for the whole routine (Rangerandom needs it in c on every draw),
; d counts the slots left, and hl is the wRunGymLineup write pointer. Every
; helper therefore preserves bc/de/hl and returns in a or the flags. There is
; no scratch WRAM byte here on purpose; the routine needs none.
RogueRollGymLineup::
	farcall RogueGetActiveGroupMaskFar  ; e = active group mask (d preserved)
	ld c, NUM_GYM_POOL_KANTO
	bit BIT_GROUP_JOHTO, e
	jr z, .poolSized
	ld c, NUM_GYM_POOL_ALL
.poolSized

	call GymLineupFreeCandidates        ; a = candidates whose mask bit is clear
	cp NUM_BADGES
	jr nc, .maskUsable
	; Fewer than eight left, so this cycle is spent. Start a fresh one rather
	; than drawing from a pool too small to ever fill the lineup - without this
	; the draw loop below would spin forever.
	xor a
	ld [wGymsUsedMask], a
	ld [wGymsUsedMask + 1], a
.maskUsable

	ld hl, wRunGymLineup
	ld d, NUM_BADGES                    ; d = slots still to fill
.slotLoop
	call Rangerandom                    ; a = 0 .. c-1; preserves bc, de, hl
	push af
	call GymPoolBitIsUsed               ; NZ = already drawn, or used last run
	jr nz, .retry
	pop af
	push af
	call GymPoolMarkUsed
	pop af

	push hl                             ; GymLeaderPool lookup needs hl
	ld hl, GymLeaderPool
	add a, l
	ld l, a
	jr nc, .noCarry
	inc h
.noCarry
	ld a, [hl]                          ; a = that candidate's class id
	pop hl
	ld [hli], a
	dec d
	jr nz, .slotLoop
	jp GymLineupApplyJanineFlip         ; c is still the pool size, which it needs
.retry
	pop af
	jr .slotLoop

; ============================================================
; GymLineupFreeCandidates  (private)
; INPUT:  c = pool size
; OUTPUT: a = how many of the first c pool entries have a clear mask bit
; CLOBBERS: a only. bc, de and hl are preserved.
; ============================================================
GymLineupFreeCandidates:
	push bc
	push de
	push hl
	ld a, [wGymsUsedMask]
	ld l, a
	ld a, [wGymsUsedMask + 1]
	ld h, a                             ; hl = the 16-bit mask
	ld b, c                             ; b = entries left to examine
	ld e, 0                             ; e = free count
.countLoop
	srl h
	rr l
	jr c, .used
	inc e
.used
	dec b
	jr nz, .countLoop
	ld a, e
	pop hl
	pop de
	pop bc
	ret

; ============================================================
; GymPoolBitIsUsed / GymPoolMarkUsed  (private)
; INPUT:  a = pool index 0-15
; OUTPUT: (IsUsed) NZ if that index is already spoken for
; CLOBBERS: a only. bc, de and hl are ALL live in the caller - hl in particular
;           is the lineup write pointer, so these must not leave it pointing at
;           the mask.
;
; One mask serves double duty: it enters the roll holding the ACROSS-RUN
; history and picks up this lineup's own draws as they happen, so distinctness
; within the lineup needs no second bitmask.
; ============================================================
GymPoolBitIsUsed:
	push hl
	call GymPoolMaskByteAndBit          ; hl = the byte, a = the bit
	and [hl]
	pop hl                              ; pop does not disturb the Z flag
	ret

GymPoolMarkUsed:
	push hl
	call GymPoolMaskByteAndBit
	or [hl]
	ld [hl], a
	pop hl
	ret

; INPUT:  a = pool index 0-15
; OUTPUT: hl = the wGymsUsedMask byte holding it, a = its bit within that byte
; CLOBBERS: a, hl  (bc and de preserved)
GymPoolMaskByteAndBit:
	push bc
	ld hl, wGymsUsedMask
	cp 8
	jr c, .lowByte
	sub 8
	inc hl
.lowByte
	inc a                               ; so index 0 exits after one dec
	ld b, a
	ld a, 1
.shift
	dec b
	jr z, .done
	add a, a
	jr .shift
.done
	pop bc
	ret

; ============================================================
; GymLineupApplyJanineFlip  (private)
; Fuchsia Gym carries both Koga and Janine as toggleable objects, and exactly
; one of them stands in it per run. Koga is the pool entry, so the flip happens
; here: half the time his slot in the drawn lineup becomes Janine instead.
;
; Kanto-only runs never flip. Janine is a Johto leader, and a Kanto-only run
; should see the Fuchsia Gym it has always seen.
;
; This also feeds the Elite Four: RollElite4AndChampion drops the Elite Four
; Koga from its pool when EITHER class appears here, so a run never contains
; both a Fuchsia Koga and an Elite Four one.
; CLOBBERS: a, bc, de, hl
; ============================================================
; INPUT: c = the pool size the lineup was drawn from
GymLineupApplyJanineFlip:
	ld a, c
	cp NUM_GYM_POOL_ALL
	ret nz                              ; Kanto-only: Koga always
	ld c, 2
	call Rangerandom
	and a
	ret z                               ; heads: Koga keeps the slot
	; Tails: find Koga in the drawn lineup, if he was drawn at all, and
	; replace him. He is in at most one slot, so this can stop on the match.
	ld hl, wRunGymLineup
	ld b, NUM_BADGES
.scan
	ld a, [hl]
	cp KOGA
	jr z, .found
	inc hl
	dec b
	jr nz, .scan
	ret                                 ; Koga was not drawn this run
.found
	ld a, JANINE
	ld [hl], a
	ret

; ============================================================
; _PickNextGym  (private)
; The gym-next lobby offers TWO unbeaten gyms (player feedback #1, 2026-10-09),
; latched in wGymChoice by RogueLatchGymChoice. Door 1's gym becomes wRogueMap,
; the stage both doors default to; SelectAndPatchLobbyExit then points door 2 at
; the second gym. wRogueCurGymBadgeMask is written here as a DEFAULT (door 1):
; RogueGymChoiceMapLoad rewrites it on the gym's map load from the gym the
; player really entered, so it always matches the door taken.
; ============================================================
_PickNextGym:
	call RogueLatchGymChoice
	ld a, [wGymChoice]
	and GYM_CHOICE_DOOR1_MASK
	ld e, a
	call RogueBadgeMaskForSlot
	ld [wRogueCurGymBadgeMask], a
	ld a, e
	call RogueSlotMap
	ldh [hWarpDestinationMap], a
	ld [wRogueMap], a
	ret

; ============================================================
; RogueLatchGymChoice  (private)
; If nothing is latched, picks door 1's gym and door 2's gym as two DISTINCT
; random unbeaten badge slots (the same slot twice when only one is left) and
; latches them, nothing revealed. Already latched: no change, so lobby
; re-entries, saves and bridge returns keep the same two gyms until a badge is
; won (RogueAwardCurrentGymBadge clears wGymChoice). With all eight won (debug
; states only) every slot counts as unbeaten, as _PickNextGym always did.
; Clobbers a/bc/de/hl.
; ============================================================
RogueLatchGymChoice:
	ld a, [wGymChoice]
	bit BIT_GYM_CHOICE_LATCHED, a
	ret nz
	ld a, [wObtainedBadges]
	cp $ff
	jr nz, .haveMask
	xor a
.haveMask
	ld d, a                     ; d = taken slots
	call .countFree             ; b = free slots, 1-8
	ld c, b
	call Rangerandom            ; a = [0, b-1]; preserves bc/de/hl
	ld c, a
	ld l, a                     ; l = door 1's index among the free slots
	call .nthFree               ; e = door 1's slot
	ld h, e                     ; h = door 1's slot
	ld a, b
	cp 2
	jr c, .single
	dec a
	ld c, a
	call Rangerandom            ; a = [0, b-2]
	cp l
	jr c, .belowFirst
	inc a                       ; skip door 1's index: distinct by construction
.belowFirst
	ld c, a
	call .nthFree               ; e = door 2's slot
	jr .store
.single
	ld e, h
.store
	ld a, e
	add a
	add a
	add a                       ; door 2's slot << GYM_CHOICE_DOOR2_SHIFT
	ASSERT GYM_CHOICE_DOOR2_SHIFT == 3
	or h
	or 1 << BIT_GYM_CHOICE_LATCHED
	ld [wGymChoice], a
	ret

; d = taken mask -> b = number of free slots. Clobbers a, e.
.countFree
	ld b, 0
	ld a, d
	ld e, NUM_BADGES
.countLoop
	srl a
	jr c, .countTaken
	inc b
.countTaken
	dec e
	jr nz, .countLoop
	ret

; d = taken mask, c = n (0-based) -> e = the n-th free slot. Clobbers a, c.
.nthFree
	ld a, d
	ld e, 0
.nthLoop
	srl a
	jr c, .nthNext              ; taken
	inc c
	dec c
	ret z                       ; the n-th free slot
	dec c
.nthNext
	inc e
	jr .nthLoop

; ============================================================
; RogueSlotMap
; INPUT:  a = badge slot (0-7)
; OUTPUT: a = that slot's gym map this run: its lineup leader's gym, or the
;         fixed Kanto gym while the lineup is unrolled.
; Preserves bc/de/hl.
; ============================================================
RogueSlotMap:
	push de
	push hl
	ld e, a
	ld d, 0
	ld hl, wRunGymLineup
	add hl, de
	ld a, [hl]
	and a
	jr z, .kanto
	call GymMapForLeader        ; preserves bc and hl
	jr .done
.kanto
	ld hl, GymMapByBadge
	add hl, de
	ld a, [hl]
.done
	pop hl
	pop de
	ret

; INPUT: e = badge slot (0-7). OUTPUT: a = 1 << e. Clobbers b.
RogueBadgeMaskForSlot:
	ld a, 1
	ld b, e
	inc b
	jr .entry
.loop
	add a
.entry
	dec b
	jr nz, .loop
	ret

; ============================================================
; RogueGymChoiceMapLoad  (farcall, from RecordStageMapLoad on every map load)
; When the map just loaded is one of the latched gyms, points
; wRogueCurGymBadgeMask at THAT gym's slot, so the badge awarded (and the gym
; statues) follow the door the player took. Any other map: no change.
; ============================================================
RogueGymChoiceMapLoad::
	ld a, [wGymChoice]
	bit BIT_GYM_CHOICE_LATCHED, a
	ret z
	ld c, a
	and GYM_CHOICE_DOOR1_MASK
	call .trySlot
	ld a, c
	and GYM_CHOICE_DOOR2_MASK
	rrca
	rrca
	rrca
	; fallthrough
; a = slot: set the mask if hCurMap is this slot's gym. Preserves c.
.trySlot
	ld e, a
	call RogueSlotMap           ; preserves bc/de
	ld b, a
	ldh a, [hCurMap]
	cp b
	ret nz
	call RogueBadgeMaskForSlot
	ld [wRogueCurGymBadgeMask], a
	ld a, e
	jp LegendaryBossEnteredSlot ; Challenge 11: wrong door breaks it; preserves c

; ============================================================
; GymMapForLeader  (private)
; INPUT:  a = trainer CLASS id of a gym leader (not an OPP_ id)
; OUTPUT: a = that leader's gym map
; CLOBBERS: a only
; ============================================================
GymMapForLeader:
	push bc
	push hl
	ld c, a
	ld hl, GymMapByLeader
.scan
	ld a, [hli]
	cp -1
	jr z, .notFound
	cp c
	ld a, [hli]                  ; the map byte; ld does not disturb cp's flags
	jr nz, .scan
	pop hl
	pop bc
	ret
.notFound
	ld a, PEWTER_GYM
	pop hl
	pop bc
	ret

; Returns: Z clear if current map is a roguelike stage, Z set if not
IsRogueStageMap::
	ldh a, [hCurMap]
	; Victory Road is a rogue route (slots 6-10 = random item / reward
	; pokeballs / trade NPC) but is intentionally kept OUT of RogueStageMapTable
	; so the random-stage roll can never pick it (it's the forced final-sequence
	; stage). Recognize it here anyway so IsObjectHidden's reward-object
	; show/hide and RandomPickUpItem's give-logic treat it like the route it
	; is. MarkCurrentStageVisited/_PickRandomUnvisitedStage scan
	; RogueStageMapTable directly (not this function), so the no-roll
	; exclusion is unaffected.
	cp VICTORY_ROAD_1F
	jr z, .isStage
	ld hl, RogueStageMapTable
.stageLoop
	ld c, [hl]
	inc hl
	inc c
	jr z, .notStage   ; c was $FF sentinel (db -1 = $FF)
	dec c
	cp c
	jr nz, .stageLoop
.isStage
	xor a
	inc a             ; Z clear = is a stage map
	ret
.notStage
	xor a             ; Z set = not a stage map
	ret

; Procedurally generated stage maps that use the 4-slot "wild area pokeball"
; random-item mechanism (TOGGLE_WILD_AREA_POKEBALL_1-4, see
; engine/overworld/toggleable_objects.asm's IsObjectHidden and
; engine/events/pick_up_item.asm's RandomPickUpItem) instead of the
; Route1-style single TOGGLE_STAGE_RANDOM_ITEM. Deliberately a SEPARATE
; table/check from RogueStageMapTable/IsRogueStageMap above - this map ID
; range (slots 1-4) would otherwise collide with Route1-style maps' existing
; slot 7-10 usage (reward pokeballs / trade NPC) if checked together.
WildAreaStageMapTable:
	db PROCEDURAL_CAVE_1
	db PROCEDURAL_FOREST   ; forest uses the same 4-pokeball-at-slots-2-5 mechanism;
	                       ; without this, RandomPickUpItem falls to .normalPickup
	                       ; and gives wRogueItem (slot 0) for EVERY ball → all items
	                       ; identical. This is THE fix for "all items are the same".
	db PROCEDURAL_FACILITY ; facility uses the same 4-pokeball mechanism too
	db -1

; Returns: Z clear if current map uses the wild-area-pokeball mechanism,
; Z set if not
IsWildAreaStageMap::
	ldh a, [hCurMap]
	ld hl, WildAreaStageMapTable
.stageLoop
	ld c, [hl]
	inc hl
	inc c
	jr z, .notStage   ; c was $FF sentinel (db -1 = $FF)
	dec c
	cp c
	jr nz, .stageLoop
	xor a
	inc a             ; Z clear = is a wild-area stage map
	ret
.notStage
	xor a             ; Z set = not a wild-area stage map
	ret

; Cache-miss half of GetCurMapStageClass (home/map_objects.asm): classify
; hCurMap with both tables above and store the result keyed by the map.
; OUTPUT: e = $80 | (1 if wild-area stage) | (2 if rogue stage). Clobbers a/c/hl.
; Both checks depend only on the map id, so a key match is always still valid.
ComputeCurMapStageClass::
	ld e, $80         ; valid
	call IsWildAreaStageMap
	jr z, .notWild
	set 0, e
.notWild
	call IsRogueStageMap
	jr z, .notRogue
	set 1, e
.notRogue
	ld a, e
	ldh [hStageClassCache], a
	ldh a, [hCurMap]
	ldh [hStageClassCacheMap], a
	ret

; ============================================================
; _StageBitInfo  (private helper)
; Converts a stage index into the byte address and bit mask
; needed to read or write that stage's visited flag.
;
; INPUT:  c = stage index (0 to NUM_STAGE_MAPS-1)
; OUTPUT: hl = address of the relevant byte in wVisitedStagesBitfield
;         b  = bit mask with only the stage's bit set (1 << (c & 7))
; CLOBBERS: a, d, e
; ============================================================
_StageBitInfo:
	; Bit position within byte = c & 7 (lower 3 bits of index)
	ld a, c
	and 7
	ld d, a
	inc d               ; loop trick: inc so first dec lands on the original value
	ld a, 1             ; start with mask = 00000001
.sbi_loop
	dec d
	jr z, .sbi_done
	rlca                ; shift mask left one position
	jr .sbi_loop
.sbi_done
	ld b, a             ; b = finished bit mask

	; Byte offset = c >> 3 (upper bits of index, i.e. which of the 4 bytes)
	ld a, c
	srl a
	srl a
	srl a
	ld hl, wVisitedStagesBitfield
	ld d, 0
	ld e, a
	add hl, de          ; hl points to the correct byte
	ret

; ============================================================
; MarkCurrentStageVisited
; Records that the current map has been played by setting its
; bit in wVisitedStagesBitfield.  Does nothing if the current
; map is not in RogueStageMapTable.
; ============================================================
MarkCurrentStageVisited::
	ldh a, [hCurMap]
	ld b, a             ; b = map ID to search for
	ld hl, RogueStageMapTable
	ld c, 0             ; c = stage index counter
.mcsv_scan
	ld a, [hli]
	cp $ff              ; end-of-table sentinel
	ret z               ; map not found — not a stage, nothing to mark
	cp b
	jr z, .mcsv_found
	inc c
	jr .mcsv_scan
.mcsv_found
	call _StageBitInfo  ; hl = byte address, b = mask
	ld a, [hl]
	or b                ; set the bit (OR forces it on without touching others)
	ld [hl], a
	ret

; Private helper: pick a random unvisited stage and store its map ID in
; hWarpDestinationMap. Does NOT set BIT_WARP_FROM_CUR_SCRIPT or wLastMap.
; Call this when patching the warp table on map entry. Exported for
; EndlessContinue (custom_functions/endless.asm), which farcalls it.
_PickRandomUnvisitedStage::
	; --- Pass 1: count how many stages are unvisited ---
	ld hl, RogueStageMapTable
	ld b, 0             ; b = running unvisited count
	ld c, 0             ; c = current stage index
.srus_cnt
	ld a, [hli]
	cp $ff
	jr z, .srus_cntDone
	push hl
	push bc
	call _StageBitInfo  ; hl = byte, b = mask for this stage index
	ld a, [hl]
	and b               ; Z flag set = bit is 0 = stage not yet visited
	pop bc              ; pop does not affect flags, so Z is still valid
	pop hl
	jr nz, .srus_cntSkip
	inc b               ; unvisited: add to count
.srus_cntSkip
	inc c
	jr .srus_cnt
.srus_cntDone
	ld a, b
	and a
	jr nz, .srus_has
	; All stages visited — reset the bitfield and start a new cycle
	ld hl, wVisitedStagesBitfield
	xor a
	ld [hli], a
	ld [hli], a
	ld [hli], a
	ld [hl], a
	; ...and put every stage back to fresh-run state, or the next pick can be a
	; map cleared earlier in this circuit (Endless only; custom_functions/endless.asm).
	farcall RecycleStagePool
	ld b, NUM_STAGE_MAPS
.srus_has
	; Pick a random number in [0, unvisited_count - 1]
	; Use Rangerandom (same rogue bank, no cross-bank issue) to pick an index
	; in [0, b-1]. Rangerandom takes c = count and returns a = result.
	ld c, b             ; c = unvisited count
	call Rangerandom    ; a = random in [0, c-1]; bc and de preserved internally
	ld c, a             ; c = which unvisited stage to pick (0-based)

	; --- Pass 2: walk the table and find the c-th unvisited stage ---
	ld hl, RogueStageMapTable
	ld e, 0             ; e = stage index
.srus_pick
	ld a, [hli]         ; read map ID, advance table pointer
	push hl
	push af             ; save map ID
	push bc             ; save target counter (c) and unvisited count (b)
	; _StageBitInfo clobbers d AND e, and e is this loop's stage index. Without
	; this push the index became the byte offset (0) after every call and the
	; `inc e` below pinned it at 1, so every entry past the first was tested
	; against ROUTE_3's bit: visited stages got picked again (the 2026-09-28
	; playtest's repeat Route 15), and with ROUTE_3 visited the walk never
	; matched and ran on forever (a lobby freeze). Measured both ways in PyBoy.
	push de
	ld c, e             ; pass stage index to _StageBitInfo
	call _StageBitInfo
	ld a, [hl]
	and b               ; 0 = unvisited, non-zero = visited
	pop de              ; e = stage index again (d is overwritten just below)
	ld d, a             ; save bit-check result — pop af below clobbers Z flag
	pop bc
	pop af              ; a = map ID
	ld b, a             ; stash map ID NOW before a gets clobbered by ld a,d below
	pop hl
	ld a, d
	and a               ; re-establish Z from saved bit check
	jr nz, .srus_pickSkip   ; non-zero = visited: skip
	ld a, c
	and a               ; is target counter 0?
	jr z, .srus_chosen  ; yes — this is the stage we want
	dec c               ; not yet — move to next unvisited
.srus_pickSkip
	inc e
	jr .srus_pick

.srus_chosen
	ld a, b             ; a = chosen stage map ID
	ld [wRogueMap], a
	ret                 ; caller sets warp flags if needed

; ============================================================
; _PickNextStage  (private)
; Decides whether the next stage should be a ROUTE or a GYM and picks it,
; based on wRogueFlagsBitfield bit 0: route scripts set this bit on entry
; ("gym is next"), and gym leader scripts clear it on badge receipt
; ("route is next"), giving the sequence route, gym, route, gym, ...
; OUTPUT: wRogueMap = picked stage's map ID
; ============================================================
_PickNextStage:
	ld a, [wRogueFlagsBitfield]
	bit 0, a
	jp z, _PickRandomUnvisitedStage ; bit clear = route next
	jp _PickNextGym                 ; bit set = gym next (sets wRogueMap)

IF DEF(_DEBUG)
; Explicit Debug 2 destinations. Preserve the original Kanto indices and add
; Johto in GymLeaderPool order. Keep Debug2GymNames aligned with this table.
Debug2GymMaps:
	db PEWTER_GYM, CERULEAN_GYM, VERMILION_GYM, CELADON_GYM
	db FUCHSIA_GYM, SAFFRON_GYM, CINNABAR_GYM, VIRIDIAN_GYM
	db VIOLET_GYM, AZALEA_GYM, GOLDENROD_GYM, ECRUTEAK_GYM
	db CIANWOOD_GYM, OLIVINE_GYM, MAHOGANY_GYM, BLACKTHORN_GYM
ASSERT @ - Debug2GymMaps == NUM_GYM_POOL_ALL

; ============================================================
; ApplyDebug2DoorForce  (debug builds only)
; If Debug 2's forced-door index (a) is non-zero, resolves it to a map (gym
; via Debug2GymMaps or route via RogueStageMapTable, per the gym-next flag)
; and overwrites the door map at hl. No-op if a == 0 (random / no override).
; Called from
; SelectAndPatchLobbyExit AFTER _PickNextStage + SpecialEncounterRollAndAssign
; have already set wLobbyDoor1/2StageMap, so a debug force always has final say
; per door, independent of the normal/mini-boss/wild-area pick.
; INPUT: a = 1-based forced index (already consumed to 0 by the caller);
;        hl = the door's StageMap byte address.
; Clobbers a/bc/de/hl.
; ============================================================
ApplyDebug2DoorForce::
	and a
	ret z
	dec a                       ; 1-based -> 0-based index
	ld e, a
	ld d, 0
	push hl                     ; save door map address
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_GYM_NEXT, a
	ld hl, RogueStageMapTable
	ld a, NUM_STAGE_MAPS
	jr z, .haveForceTable
	ld hl, Debug2GymMaps
	ld a, NUM_GYM_POOL_ALL
.haveForceTable
	; Bounds check. The index field is five bits, so it reaches 31, and BOTH
	; tables are shorter than that - the route table is 22 entries and the gym
	; table 16. Nothing checked it before, so an index past the end read whatever
	; followed the table and patched a door to a garbage map id. The config
	; screen clamps as well, but this is the last line of defence and the tables
	; are what it is actually indexing.
	cp e
	jr z, .outOfRange
	jr c, .outOfRange
	add hl, de
	ld a, [hl]
	pop hl                      ; restore door map address
	ld [hl], a
	ret
.outOfRange
	pop hl
	ret

; Debug overrides must update the slot identity as well as the warp. The signs,
; badge award and trainer card all read the latched slots, not the door maps.
; Only called after Debug 2's NORMAL overrides, while still in the lobby.
Debug2SyncGymChoice:
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_GYM_NEXT, a
	ret z
	ld a, [wGymChoice]
	ld b, a
	and GYM_CHOICE_DOOR1_MASK
	ld c, a
	ld a, b
	and GYM_CHOICE_DOOR2_MASK
	rrca
	rrca
	rrca
	cp c
	jr nz, .pair
	; With one badge slot left, keep one destination: door 1's override wins.
	ld a, [wLobbyDoor1StageMap]
	ld [wLobbyDoor2StageMap], a
.pair
	ld a, [wLobbyDoor1StageMap]
	ld [wRogueMap], a
	call .setSlot
	ld a, [wLobbyDoor1StageMap]
	ld b, a
	ld a, [wLobbyDoor2StageMap]
	cp b
	jr z, .single
	push af
	ld a, [wGymChoice]
	and GYM_CHOICE_DOOR2_MASK
	rrca
	rrca
	rrca
	ld c, a
	pop af
	jr .setSlot
.single
	; Two identical destinations are one gym, just like the ordinary last gym.
	ld a, [wGymChoice]
	and GYM_CHOICE_DOOR1_MASK
	ld b, a
	add a
	add a
	add a
	or b
	ld b, a
	ld a, [wGymChoice]
	and 1 << BIT_GYM_CHOICE_LATCHED
	or 1 << BIT_GYM_CHOICE_REVEALED ; an explicitly forced single gym is known
	or b
	ld [wGymChoice], a
	ret

; a = actual door map, c = badge slot. Swap an existing leader into the chosen
; slot rather than duplicate it. A leader outside the lineup replaces this slot.
.setSlot
	ld b, a
	ld hl, GymMapByLeader
.findLeader
	ld a, [hli]
	cp -1
	ret z
	ld d, a
	ld a, [hli]
	cp b
	jr nz, .findLeader
	; Fuchsia's occupant is authored by the run's Koga/Janine choice.
	ld a, d
	cp KOGA
	jr nz, .haveLeader
	ld hl, wRunGymLineup
	ld b, NUM_BADGES
.findJanine
	ld a, [hli]
	cp JANINE
	jr z, .janine
	dec b
	jr nz, .findJanine
	jr .haveLeader
.janine
	ld d, a
.haveLeader
	ld b, 0
	ld hl, wRunGymLineup
	add hl, bc
	ld e, [hl]
	push hl
	ld hl, wRunGymLineup
	ld b, NUM_BADGES
.findOldSlot
	ld a, [hl]
	cp d
	jr z, .swap
	inc hl
	dec b
	jr nz, .findOldSlot
	jr .assign
.swap
	ld [hl], e
.assign
	pop hl
	ld [hl], d
	ret
ENDC

; ============================================================
; SelectAndPatchLobbyExit / SelectAndPatchRewardRoomExit
; Wrappers that combine _PickNextStage + PatchWarpEntry in one
; internal call (same bank), avoiding the farcall-clobbers-b problem.
; Scripts use farcall to reach these; the internal calls use direct call.
; Both doors lead to the SAME next stage (route/gym alternating); the
; door choice only determines which item-category reward is offered.
; ============================================================
SelectAndPatchLobbyExit::
IF DEF(_DEBUG)
	; Debug 2 SEED row: reseed before this visit's first roll, once per new
	; game. Also clears the flag from door 2's bit 7 before anything below
	; reads that byte. See engine/debug/debug2_config.asm.
	farcall Debug2ConsumePendingSeed
ENDC
	; Roll this run's eight gym leaders if it has not happened yet. This is the
	; run-start hook, and it is a lazy check rather than a call from some
	; new-run routine for the same reason RogueSyncBadgeSlots is a sync rather
	; than an append: there IS no single run-start site, and a lazy check is
	; self-correcting for a save that predates the lineup.
	;
	; It sits ABOVE RogueSyncBadgeSlots deliberately. The card reads the lineup
	; to name the leader behind each badge, so rolling after the sync would
	; render one lobby visit's card against a zero lineup and fall back to the
	; Kanto identity mapping - visibly the wrong faces.
	;
	; Zero is an unambiguous "unrolled": no trainer class is 0.
	ld a, [wRunGymLineup]
	and a
	call z, RogueRollGymLineup

	; Trainer-card bookkeeping, not stage selection: record the leader behind
	; any newly-set badge bit in wBadgeSlotOrder before the next stage can set
	; another one. Every return to the lobby passes through here, so at most one
	; badge is new per call and the card's defeat order stays exact. In-bank
	; call; see custom_functions/trainer_card_slots.asm.
	call RogueSyncBadgeSlots

	; Pick two distinct random item types (HEALING=0, STAT=1, TM=2, MONEY=3).
	; Door 1: pick freely from 4.
	ld c, 4
	call Rangerandom
	ld [wRogueDoor1], a
	ld b, a                        ; b = door 1 type
	; Door 2: pick from remaining 3, then shift up past door 1 to avoid duplicate.
	ld c, 3
	call Rangerandom               ; a = 0, 1, or 2
	cp b                           ; if a >= door1 type, increment to skip it
	jr c, .door2Done
	inc a
.door2Done
	ld [wRogueDoor2], a

	; Final-sequence gate: once all 8 badges are obtained, both doors are
	; forced (Victory Road, then the shuffled Elite Four order) instead of
	; the normal route/gym alternation. See custom_functions/final_sequence.asm.
	ld a, [wObtainedBadges]
	cp $FF
	jr nz, .normalSelection
	CheckEvent EVENT_VICTORY_ROAD_CLEARED  ; clobbers a (dead here - the badge
	                                        ; compare above is already consumed)
	jr nz, .forceElite4
	call ForceVictoryRoadDoors
	jr .selectionDone
.forceElite4
	call ForceElite4Doors
	jr .selectionDone
.normalSelection
IF DEF(_DEBUG)
	; Forced mini-boss/wild choices need a route-style two-door lobby, even if
	; the entered battle count would ordinarily put Debug 2 on a gym cycle.
	ld a, [wStatusFlags6]
	bit BIT_DEBUG2_MODE, a
	jr z, .debug2EncounterReady
	ld a, [wDebug2ForcedDoor1]
	and %11000000
	cp %10000000
	jr c, .debug2EncounterReady
	ld hl, wRogueFlagsBitfield
	res BIT_ROGUE_GYM_NEXT, [hl]
.debug2EncounterReady
ENDC
	; Pick the next stage (alternates route/gym). Both doors default to it.
	call _PickNextStage
	ld a, [wRogueMap]
	ld [wLobbyDoor1StageMap], a
	ld [wLobbyDoor2StageMap], a
	; Gym choice (player feedback #1): door 2 leads to the second latched gym,
	; unless only one unbeaten gym is left (both fields hold the same slot).
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_GYM_NEXT, a
	jr z, .noGymChoice
	ld a, [wGymChoice]
	ld c, a
	and GYM_CHOICE_DOOR2_MASK
	rrca
	rrca
	rrca
	ld b, a
	ld a, c
	and GYM_CHOICE_DOOR1_MASK
	cp b
	jr z, .noGymChoice
	ld a, b
	call RogueSlotMap
	ld [wLobbyDoor2StageMap], a
.noGymChoice
	; Bridge layer (twice-per-run interlude, on TOP of everything): may turn BOTH
	; doors into two different bridge rooms and route onward to wRogueMap after the
	; gift. Only gym cycles are eligible, so no route-special slot is consumed.
	call BridgeRollAndAssign
	jr c, .selectionDone
	; Mini-boss / wild-area layer: on a route-next selection past the first route,
	; this may offer a special versus a route, both special kinds, or one
	; mandatory special. Record the type/door in wRogueFlagsBitfield
	; bits 4-6 (mini-boss) or wWildAreaState (wild area). Self-gates on gym-next /
	; first route.
	call SpecialEncounterRollAndAssign
.selectionDone
IF DEF(_DEBUG)
	; Debug 2: independently force either door's destination (gym/route index,
	; 0 = random), overriding whatever the normal pick/mini-boss roll produced
	; above. See ApplyDebug2DoorForce + Debug2ApplyRoundState (the two prompts
	; that set these). Not meaningful during the final sequence (Victory Road/
	; Elite Four aren't in RogueStageMapTable/Debug2GymMaps), so skip entirely
	; once all 8 badges are obtained.
	ld a, [wObtainedBadges]
	cp $FF
	jr z, .consumeDebug2Forces     ; finale ignores overrides but still consumes them
	ld a, [wStatusFlags6]
	bit BIT_DEBUG2_MODE, a
	jr z, .noDebug2DoorForce
	ld a, [wDebug2ForcedDoor1]
	and %11000000
	; A forced encounter (gift / mini-boss / wild area) resolves its own door
	; indices INSIDE the picker that ran above - BridgePickRoomForDoor,
	; MiniBossPickTypeAndStage and WildAreaPickType each read them. There is
	; nothing left to overwrite here, so just consume the bytes. Overwriting the
	; door map now would strand the state those pickers set up alongside it (the
	; bridge exit patch, the wild-area no-repeat mask).
	jr nz, .consumeDebug2Forces
	ld a, [wDebug2ForcedDoor1]
	and %00011111                 ; encounter selector occupies bits 6-7
	ld hl, wLobbyDoor1StageMap
	call ApplyDebug2DoorForce
	ld a, [wDebug2ForcedDoor2]
	ld hl, wLobbyDoor2StageMap
	call ApplyDebug2DoorForce
	ld a, [wDebug2ForcedDoor1]
	ld b, a
	ld a, [wDebug2ForcedDoor2]
	or b
	call nz, Debug2SyncGymChoice
.consumeDebug2Forces
	xor a
	ld [wDebug2ForcedDoor1], a
	ld [wDebug2ForcedDoor2], a
.noDebug2DoorForce
ENDC
	; Nothing to patch: the lobby's real doors are its top ROGUE_MAP warps, and
	; WarpFound2 resolves them from wLobbyDoor1/2StageMap. This used to write the
	; stage map into the bottom arrival warps (11,7)/(11,8), which turned the
	; tile the player arrives on into a hidden third door - one that took the
	; plain indoor-warp path and so never recorded the lobby in wLastMap, leaving
	; LAST_MAP stage exits (wild areas) to return to whatever map was there
	; before. Those warps are WARP_NO_RETURN now; keep them that way.
	ret

; Points both lobby exit doors at GAME_CORNER (the ROGUE_MAP doors read
; wLobbyDoor1/2StageMap when taken, so no warp entry needs patching).
; Called from PCWitchText after CHALLENGE_GAMBLERS_PARADISE is accepted,
; because SelectAndPatchLobbyExit already ran on map entry before acceptance.
PatchLobbyExitToGameCorner::
	ld a, GAME_CORNER
	ld [wRogueMap], a
	ld [wLobbyDoor1StageMap], a
	ld [wLobbyDoor2StageMap], a
	ret

SelectAndPatchRewardRoomExit::
	; Mirrors SelectAndPatchLobbyExit: the reward room is its own route+gym
	; choice hub, using its two ROGUE_MAP-dest door warps.
	; Pick two distinct random item types (HEALING=0, STAT=1, TM=2, MONEY=3).
	; Door 1: pick freely from 4.
	ld c, 4
	call Rangerandom
	ld [wRogueDoor1], a
	ld b, a                        ; b = door 1 type
	; Door 2: pick from remaining 3, then shift up past door 1 to avoid duplicate.
	ld c, 3
	call Rangerandom               ; a = 0, 1, or 2
	cp b                           ; if a >= door1 type, increment to skip it
	jr c, .door2Done
	inc a
.door2Done
	ld [wRogueDoor2], a

	; Pick the next stage (alternates route/gym) and patch both doors to it.
	call _PickNextStage
	ld a, [wRogueMap]
	ld [wLobbyDoor1StageMap], a
	ld [wLobbyDoor2StageMap], a
	; Patch door 1 (warp_event $3,$0 -> Y=0,X=3).
	ld b, 0
	ld c, $3
	call PatchWarpEntry
	; Patch door 2 (warp_event $7,$0 -> Y=0,X=7).
	ld a, [wLobbyDoor2StageMap]
	ld b, 0
	ld c, $7
	call PatchWarpEntry
	ret

; ============================================================
; PatchWarpEntry
; Patches ALL warp entries in wWarpEntries that have Y==b and X==c,
; changing their destination map ID to a.
; Call this after _PickRandomUnvisitedStage to redirect exit warps.
;
; INPUT: a = new destination map ID, b = exit tile Y, c = exit tile X
; ============================================================
PatchWarpEntry::
	ld d, a                    ; d = new map ID to write
	ld a, [wNumberOfWarps]
	ld e, a                    ; e = remaining entries to check
	ld hl, wWarpEntries
.pwe_loop
	ld a, e
	and a
	ret z                      ; exhausted all entries
	ld a, [hli]                ; read Y coord
	cp b                       ; Y match?
	jr nz, .pwe_skip
	ld a, [hli]                ; read X coord
	cp c                       ; X match?
	jr nz, .pwe_skip2
	ld [hl], 0                 ; patch warpID = 0 (0-based storage of source-level
	                           ; warp_event ID 1 - the warp_event macro compiles
	                           ; `DEST_WARP_ID - 1`, and the warp-follow code in
	                           ; home/overworld.asm reads this byte straight into
	                           ; wDestinationWarpID with no adjustment, so this must
	                           ; stay 0-based to land on the target's FIRST-listed
	                           ; warp_event entry, its entrance)
	inc hl
	ld [hl], d                 ; patch map ID
	inc hl                     ; advance past patched byte
	dec e
	jr .pwe_loop
.pwe_skip2
	inc hl                     ; skip warpID
	inc hl                     ; skip map ID
	dec e
	jr .pwe_loop
.pwe_skip
	inc hl                     ; skip X
	inc hl                     ; skip warpID
	inc hl                     ; skip map ID
	dec e
	jr .pwe_loop
