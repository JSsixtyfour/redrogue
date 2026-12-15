; custom_functions/cup_lass.asm
;
; The Cup Lass (K:\...\Red Rogue Files\CUP_LASS_PLAN.md, 2026-12-13): a rare
; wild-area resident in another resident's place, who fields first- and
; middle-stage Pokemon with Pika Cup / Petit Cup movesets.
;
; She fights on the Money Match path, like every resident: a route trainer of
; the current round with wMoneyMatchState's ACTIVE and
; NO_PAYOUT bits set, class LASS. What is hers:
;   - species from her band's pool (PARTY_ROSTER.md "### CupLass"), never
;     evolved: RosterThemedDraw / RosterEvolvePoolMon below, from
;     GetRandRoster (func_enc_gen.asm, whose bank is full);
;   - moves from MIX_CUP_LASS, every slot a TIER_CUP_LASS set
;     (RogueRosterMixId, rogue_build_party.asm), the one that reaches least
;     above the mon's level and her rounds' grade (CupLassPickSet);
;   - the route's final-trainer levels and +1 AI tier (DVs, Stat Exp and play),
;     like the PokeManiac: both step overrides send LASS to FINAL_ROUTE_STEP,
;     whose BIT_ROGUE_FINAL_TRAINER AIResolveTier reads.
; A route Lass is untouched: everything keys on the resident flag as well.
;
; Pinned to $15 in layout.link; farcall-only.

SECTION "Cup Lass", ROMX

	ASSERT BIT_MONEY_MATCH_ACTIVE == 7
	ASSERT GYM_BAND_ROUNDS == 2

; Out: carry = this battle is the Cup Lass (a LASS fought as a resident).
; Clobbers a only.
CupLassActive:
	ld a, [wMoneyMatchState]
	add a                           ; BIT_MONEY_MATCH_ACTIVE -> carry
	ret nc
	ld a, [wTrainerClass]
	cp LASS
	scf
	ret z
	and a
	ret

; GetRandRoster's species draw for a trainer with a themed pool, from its
; roster loop (.rerollMon). Out: carry = drawn, wCurPartySpecies set and
; wSpawnForm 0 (a pool of species, not forms); carry clear = the caller rolls
; by rarity class as usual. Clobbers everything (the caller saves bc/de/hl).
;   - A Gambler's Paradise Gambler: the Gambler pool. A Money Match Gambler is
;     a route trainer and rolls as one (Phase M).
;   - The Cup Lass: her band's pool.
RosterThemedDraw::
	ld a, [wTrainerClass]
	cp GAMBLER
	jr nz, .cupLass
	ld a, [wMoneyMatchState]
	bit BIT_MONEY_MATCH_ACTIVE, a
	jr nz, .routeRoll
	ld e, POOL_BAND_Gambler_Fod1
	jr .draw
.cupLass
	call CupLassActive
	ret nc                          ; carry clear: a route roll
	call GetRunRoundStep            ; b = round index (HOME)
	ld a, b
	srl a                           ; 0-based band, as RogueBandIndex
	cp NUM_GYM_BANDS
	jr c, .haveBand
	ld a, NUM_GYM_BANDS - 1
.haveBand
	; Her own pools (data/trainers/cup_lass_pools.asm): a count, then species.
	add a                           ; dw per band
	ld e, a
	ld d, 0
	ld hl, CupLassBandPools
	add hl, de
	ld a, [hli]
	ld h, [hl]
	ld l, a                         ; hl -> the count
	ld c, [hl]
	inc hl
	push hl
	call Rangerandom                ; a = 0 .. count-1
	pop hl
	ld e, a
	ld d, 0
	add hl, de
	ld a, [hl]
	ld [wCurPartySpecies], a
	xor a
	ld [wSpawnForm], a
	scf
	ret
.draw
	farcall RogueDrawFromPoolFar    ; wCurPartySpecies; clobbers everything
	xor a
	ld [wSpawnForm], a
	scf
	ret
.routeRoll
	and a
	ret

; Her pool per 0-based band (the doc's band - 1). She appears in rounds 3, 5 and
; 6 only (CUP_LASS_*_ROUND): band 1 (round 3) and band 2 (rounds 5-6). Bands 0
; and 3 never spawn her; they read the nearest pool so a forced battle still has
; a team.
CupLassBandPools:
	table_width 2, CupLassBandPools
	dw CupLassPool2
	dw CupLassPool2
	dw CupLassPool3
	dw CupLassPool3
	assert_table_length NUM_GYM_BANDS

INCLUDE "data/trainers/cup_lass_pools.asm"

; How many draws a Cup Lass slot gets to find a Pokemon that has outgrown its
; stage (below). Past that the last draw stands: test_cup_lass.py measures how
; often, per difficulty.
DEF CUP_LASS_DRAW_TRIES EQU 16

; GetRandRoster's evolve step: EvolvePoolMon's contract (d = species, e = form,
; both in and out; wCurPartySpecies published), except for the Cup Lass.
;
; Hers are fielded as drawn, never evolved, AND only if they are UNDER-evolved:
; a trainer's copy at this level (wCurEnemyLevel, already rolled) would have
; evolved. A Charmander at 20 counts (a trainer fields Charmeleon there); an
; Omanyte at 25 does not (it evolves at 40). The test is EvolvePoolMon itself, so
; it is exactly the rule every other trainer's mon follows, stone and trade
; evolutions (max(35, level)) and run groups included. A draw that fails it is
; replaced by another from her pool, CUP_LASS_DRAW_TRIES in all.
;
; The kept mon gets EvolvePoolMon's side effects without its evolution:
; wPendingEeveeForm cleared (a stale one would reach this mon's creation; the
; probe can set it for an Eevee) and wCurPartySpecies = d. e is 0: her pool is
; species only (RosterThemedDraw).
RosterEvolvePoolMon::
	call CupLassActive              ; keeps de
	jr c, .cupLass
	farjp EvolvePoolMon
.cupLass
	ld c, CUP_LASS_DRAW_TRIES
.probe
	push bc
	push de
	farcall EvolvePoolMon           ; d = what a trainer's copy would be
	ld a, d
	pop de                          ; the drawn species again
	pop bc
	cp d
	jr nz, .keep                    ; it would have evolved: under-evolved
	dec c
	jr z, .keep                     ; out of draws: the last one stands
	push bc
	call RosterThemedDraw           ; same bank; her pool, wSpawnForm 0
	pop bc
	ld a, [wCurPartySpecies]
	ld d, a
	ld e, 0
	jr .probe
.keep
	xor a
	ld [wPendingEeveeForm], a
	ld a, d
	ld [wCurPartySpecies], a
	ret

; The Cup Lass's set for one mon, from PartyGenApplySetMovesetMask. Of its
; species' TIER_CUP_LASS records she takes the one that reaches least:
;   1. a set the mon is old enough for (lvl_min <= its level; lvl_max is not
;      read, an older set is fine) before any other, and failing that the set
;      whose lvl_min is nearest above;
;   2. then her station's grades, drawn alike, before any above them. The station
;      is the round's: the grades its gym leader uses and any below them, NORMAL
;      up to gym 4, NORMAL and HARD from gym 5 (GYM_BAND<n>_MIX's set_tier_mask,
;      which test_cup_lass.py compares with this). Above it, HARD, then ELITE.
;      In her last round CUP_LASS_ELITE_ODDS of her mons have ELITE alone as their
;      station: an ELITE set first, then HARD, then the rest. Levels still come first.
; Equal records are drawn evenly (the n-th tie replaces the pick 1 time in n).
; In: wPartyGenCandidates+0..3 = the species' record array (address, count, bank),
; count not 0; wCurEnemyLevel. Out: carry = the record is in
; wPartyGenCandidates+4..11; carry clear = no record of hers. Clobbers everything.
DEF CUP_LASS_SET_INDEX  EQUS "wPartyGenCandidates + 12"
DEF CUP_LASS_SET_BEST   EQUS "wPartyGenCandidates + 13" ; levels short * 4 + grade step
DEF CUP_LASS_SET_TIES   EQUS "wPartyGenCandidates + 14"
DEF CUP_LASS_SET_CHOSEN EQUS "wPartyGenCandidates + 15"
DEF CUP_LASS_STATION    EQUS "wPartyGenTMCount"         ; TIER_* bits in her station
DEF CUP_LASS_MAX_REACH  EQU 62          ; caps levels short so the score fits a byte
DEF CUP_LASS_HARD_ROUND EQU 2 * GYM_BAND_ROUNDS         ; first round index of band 3
DEF CUP_LASS_ELITE_ODDS EQU 51          ; of 256 (1 in 5), per mon, in CUP_LASS_LAST_ROUND
	ASSERT CUP_LASS_LAST_ROUND >= CUP_LASS_HARD_ROUND

CupLassPickSet::
	call GetRunRoundStep            ; b = round index (HOME)
	ld a, b
	cp CUP_LASS_HARD_ROUND
	ld a, TIER_BAD | TIER_EASY | TIER_NORMAL
	jr c, .gotStation
	ld a, b
	cp CUP_LASS_LAST_ROUND
	jr nz, .noElite
	call Random
.eliteRoll
	cp CUP_LASS_ELITE_ODDS
	ld a, TIER_ELITE
	jr c, .gotStation
.noElite
	ld a, TIER_BAD | TIER_EASY | TIER_NORMAL | TIER_HARD
.gotStation
	ld [CUP_LASS_STATION], a
	xor a
	ld [CUP_LASS_SET_INDEX], a
	dec a
	ld [CUP_LASS_SET_BEST], a       ; $ff: nothing yet, above any score
.loop
	ld a, [CUP_LASS_SET_INDEX]
	call .loadRecord
	ld a, [wPartyGenCandidates + 8] ; tier
	ld c, a
	and TIER_CUP_LASS
	jr z, .next
	ld b, 0                         ; b = grade step
	ld a, [CUP_LASS_STATION]
	and c
	jr nz, .gotGrade
	inc b
	ld a, c
	and TIER_HARD
	jr nz, .gotGrade
	inc b
.gotGrade
	ld a, [wCurEnemyLevel]
	ld c, a
	ld a, [wPartyGenCandidates + 10] ; lvl_min
	sub c
	jr nc, .gotReach
	xor a                           ; old enough
.gotReach
	cp CUP_LASS_MAX_REACH
	jr c, .reachFits
	ld a, CUP_LASS_MAX_REACH
.reachFits
	add a
	add a
	add b
	ld hl, CUP_LASS_SET_BEST
	cp [hl]
	jr z, .tie
	jr nc, .next
	ld [hl], a
	ld a, 1
	ld [CUP_LASS_SET_TIES], a
	jr .take
.tie
	ld hl, CUP_LASS_SET_TIES
	inc [hl]
	ld c, [hl]
	call Rangerandom                ; 0 .. ties-1
	and a
	jr nz, .next
.take
	ld a, [CUP_LASS_SET_INDEX]
	ld [CUP_LASS_SET_CHOSEN], a
.next
	ld hl, CUP_LASS_SET_INDEX
	inc [hl]
	ld a, [wPartyGenCandidates + 2] ; count
	cp [hl]
	jr nz, .loop
	ld a, [CUP_LASS_SET_BEST]
	inc a
	ret z                           ; none: carry clear (the cp above was equal)
	ld a, [CUP_LASS_SET_CHOSEN]
	call .loadRecord
	scf
	ret

; Record a of the array -> wPartyGenCandidates+4..11. Clobbers everything.
.loadRecord
	ASSERT MOVESET_RECORD_SIZE == 8
	ld l, a
	ld h, 0
	add hl, hl
	add hl, hl
	add hl, hl
	ld a, [wPartyGenCandidates]
	ld c, a
	ld a, [wPartyGenCandidates + 1]
	ld b, a
	add hl, bc
	ld a, [wPartyGenCandidates + 3] ; bank
	ld de, wPartyGenCandidates + 4
	ld bc, MOVESET_RECORD_SIZE
	jp FarCopyData2


; ===========================================================================
; The resident (Phase 1 step 2): she takes the Super Nerd's object, his or the
; PokeManiac's, in the Facility (and its subroom) and in the cave (its subroom,
; Cave 1's fallback spot, and a deep cave's floor 2), the gambler's in the forest
; rest house, or the Channeler's in the Cemetery, CUP_LASS_ODDS of the time
; in rounds CUP_LASS_FIRST_ROUND..CUP_LASS_LAST_ROUND. Her bit sits beside his in
; the host stage's state byte (BIT_PFAC_LASS = BIT_CAVESUB_LASS, with SUPER_NERD
; set), so his settle code (FacSuperNerdSettle) records her win too; his talk and
; prize routines hand her case to CupLassTalk / CupLassPrize below. The forest's
; and the Cemetery's bits are elsewhere (CupLassHostFlags gathers them), and
; their own after-battle scripts record the win.
;
; Every roll happens before the first InitMapSprites of the map that shows her
; (project memory: on a fresh Facility the picture patch runs before generation).
; ===========================================================================

	ASSERT BANK(sProcCaveStagingBuffer) == 0
	ASSERT BANK(sProcFacilityItemGot) == BANK(sProcFacilityStagingBuffer)

; Out: carry = this Super Nerd slot is hers: Normal difficulty or harder (user,
; 2026-12-13: not on Easy or Very Easy), a round in her window, then
; CUP_LASS_ODDS of 256. No Random when she cannot appear. Keeps c/de/hl.
	ASSERT DIFFICULTY_EASY == 1 && DIFFICULTY_VERY_EASY == 2
CupLassRollOdds:
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	dec a
	cp DIFFICULTY_VERY_EASY         ; a-1 < 2: Easy (0) or Very Easy (1)
	jr c, .no
	call GetRunRoundStep            ; b = round index; keeps c/de/hl
	ld a, b
	cp CUP_LASS_FIRST_ROUND
	jr c, .no
	cp CUP_LASS_LAST_ROUND + 1
	jr nc, .no
	call Random                     ; keeps bc/de/hl
	cp CUP_LASS_ODDS
	ret                             ; carry = under the odds
.no
	and a
	ret

; PFacPreload, every new Facility, right after it zeroed sProcFacilityItemGot;
; SRAM open on that bank, and left open. Clobbers a/b/hl.
CupLassRollFacility::
	call CupLassRollOdds
	ret nc
	ld hl, sProcFacilityItemGot
	set BIT_PFAC_LASS, [hl]
	ret

; PFinalizeForest, every new forest (and a deep one's floor 2), after the rest
; house's residents and offers: the gambler, always home, or her in his place.
; SRAM open on bank 0, and left open. Clobbers a/b/hl.
CupLassRollForest::
	ASSERT BANK(sProcForestItemGot) == 0 && BANK(sProcForestGenScratch) == 0
	xor a
	ld [PF_HOUSE_LASS_PAID], a
	ld hl, sProcForestItemGot
	res BIT_PF_CUP_LASS, [hl]
	call CupLassRollOdds            ; keeps hl
	ret nc
	set BIT_PF_CUP_LASS, [hl]
	ret

; CemChannelerRoll's tail, every new Cemetery (its preload zeroed the byte): the
; possessed Channeler, or her in his place. SRAM open on bank 0, and left open.
; Clobbers a/b/hl.
CupLassRollCemetery::
	ASSERT BANK(sProcCemeteryReady) == 0
	call CupLassRollOdds
	ret nc
	ld hl, sProcCemeteryReady
	set BIT_CEM_LASS, [hl]
	ret

; CaveSubroomPlaceLadders' resident roll. In and out: e = the CAVESUB_STATE
; resident bits. The Gambler keeps his own object; the Super Nerd's (his or the
; PokeManiac's) may become hers. Clobbers a/b.
CupLassRollCaveResident::
	bit BIT_CAVESUB_SUPER_NERD, e
	ret z
	call CupLassRollOdds            ; keeps de
	ret nc
	ld e, (1 << BIT_CAVESUB_SUPER_NERD) | (1 << BIT_CAVESUB_LASS)
	ret

; CaveDeepGenerateFloor2's tail, once per deep cave: floor 2's resident is in the
; control byte; she may take the Super Nerd's (or PokeManiac's) object there, in
; CAVE_DEEP_FLAGS, where CaveDeepPatchSprites reads her picture on every load and
; CupLassSettleFloor2 copies her into CAVESUB_STATE. SRAM open (advanced mode);
; closed here, as the FGCloseSRAM this replaces. Clobbers everything.
CupLassRollCaveFloor2::
	ld a, BANK(sProcFacilityGenScratch)
	ld [rRAMB], a
	ld hl, CAVE_DEEP_FLAGS
	res BIT_CAVE_DEEP_LASS, [hl]
	ld a, [CAVE_DEEP_CTRL]
	and CAVE_DEEP_RESIDENT_MASK
	cp CAVE_DEEP_SUPER_NERD << CAVE_DEEP_RESIDENT_SHIFT
	jr z, .nerdSlot
	cp CAVE_DEEP_MANIAC << CAVE_DEEP_RESIDENT_SHIFT
	jr nz, .close
.nerdSlot
	call CupLassRollOdds            ; keeps hl
	jr nc, .close
	set BIT_CAVE_DEEP_LASS, [hl]
.close
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ld [rRAMG], a
	ret

; CaveDeepSettleFloor2 ("Cave Deep Floor 2", this bank), right after it wrote
; floor 2's resident into CAVESUB_STATE: her bit too, from CAVE_DEEP_FLAGS.
; SRAM open, bank 0 selected, and left so. Clobbers a/l; keeps bc/de/h.
CupLassSettleFloor2::
	ld a, BANK(sProcFacilityGenScratch)
	ld [rRAMB], a
	ld a, [CAVE_DEEP_FLAGS]
	ld l, a
	xor a
	ld [rRAMB], a
	ld a, [CAVESUB_STATE]
	res BIT_CAVESUB_LASS, a
	bit BIT_CAVE_DEEP_LASS, l
	jr z, .store
	set BIT_CAVESUB_LASS, a
	res BIT_CAVESUB_MANIAC, a       ; she wins over the PokeManiac
.store
	ld [CAVESUB_STATE], a
	ret

; OptionalEncounterPatchSprite's tail, every load (before InitMapSprites) of the
; maps that host the Super Nerd's object through it: the Facility, its subroom
; and the cave subroom. Cave 1 patches his object itself (CaveFallbackPatchSprites,
; CaveDeepPatchSprites). Only a slot still showing him becomes her: 0 means he
; is not on this floor. Clobbers everything.
CupLassPatchSprites::
	ldh a, [hCurMap]
	cp PROCEDURAL_FOREST_REST_HOUSE
	jr z, .restHouse                ; ProcBossPatchStageSprite's own call
	ld hl, wSprite{d:FACILITY_SUPER_NERD}StateData1 + SPRITESTATEDATA1_PICTUREID
	cp PROCEDURAL_FACILITY
	jr z, .slot
	; data/maps/objects/ProceduralFacilitySubroom.asm: he is its first object.
	ld hl, wSprite01StateData1 + SPRITESTATEDATA1_PICTUREID
	cp PROCEDURAL_FACILITY_SUBROOM
	jr z, .slot
	ld hl, wSprite{02d:CAVESUB_SLOT_SUPER_NERD}StateData1 + SPRITESTATEDATA1_PICTUREID
	cp PROCEDURAL_CAVE_SUBROOM
	ret nz
.slot
	ld a, [hl]
	cp SPRITE_SUPER_NERD
	ret nz
.check
	push hl
	call CupLassHostFlags
	pop hl
	bit BIT_PFAC_LASS, a
	ret z
	ld [hl], SPRITE_COOLTRAINER_F   ; a Lass's own sheet (WGTClasses' Lass)
	ret
.restHouse
	ld hl, wSprite{02d:PF_HOUSE_GAMBLER_SLOT}StateData1 + SPRITESTATEDATA1_PICTUREID
	jr .check

; Out: a = the stage hosting her on this map, as the wSafariZoneGateCurScript
; value its after-battle script waits for: the forest rest house's, the
; Cemetery's, or the Super Nerd's (the Facility and the cave). Keeps the rest.
CupLassHostScript:
	ldh a, [hCurMap]
	cp PROCEDURAL_FOREST_REST_HOUSE
	jr z, .forest
	cp PROCEDURAL_CEMETERY_1
	jr z, .cemetery
	cp PROCEDURAL_CEMETERY_2
	jr z, .cemetery
	cp PROCEDURAL_CEMETERY_3
	jr z, .cemetery
	cp PROCEDURAL_CEMETERY_4
	jr z, .cemetery
	ld a, SCRIPT_SUPER_NERD_AFTER_BATTLE
	ret
.forest
	ld a, SCRIPT_PFRESTHOUSE_AFTER_MONEY_MATCH
	ret
.cemetery
	ld a, SCRIPT_CHANNELER_AFTER_BATTLE
	ret

; Out: a = her state on this map, in the Facility byte's bits (BIT_PFAC_LASS,
; BIT_PFAC_SUPER_NERD_WON, BIT_PFAC_SUPER_NERD_PAID): the byte itself in the
; Facility and the cave, gathered from the stage's own bits in the forest rest
; house and the Cemetery. SRAM closed again. Clobbers a/b/hl.
CupLassHostFlags:
	call CupLassHostScript
	cp SCRIPT_PFRESTHOUSE_AFTER_MONEY_MATCH
	jr z, .forest
	cp SCRIPT_CHANNELER_AFTER_BATTLE
	jr z, .cemetery
	call CupLassOpenHost
	ld a, [hl]
	push af
	call CupLassCloseSRAM
	pop af
	ret
.forest
	call CupLassOpenBank0
	ld b, 0
	ld a, [PF_HOUSE_LASS_PAID]
	and a
	jr z, .forestUnpaid
	set BIT_PFAC_SUPER_NERD_PAID, b
.forestUnpaid
	ld a, [sProcForestItemGot]
	bit BIT_PF_MONEY_MATCH_WON, a
	jr z, .forestLass
	set BIT_PFAC_SUPER_NERD_WON, b
.forestLass
	bit BIT_PF_CUP_LASS, a
	jr .lass
.cemetery
	call CupLassOpenBank0
	ld b, 0
	ld a, [sProcCemeteryItemGot]
	bit BIT_CEM_CHANNELER_WON, a
	jr z, .cemeteryPaid
	set BIT_PFAC_SUPER_NERD_WON, b
.cemeteryPaid
	ld a, [sProcCemeteryReady]
	bit BIT_CEM_LASS_PAID, a
	jr z, .cemeteryLass
	set BIT_PFAC_SUPER_NERD_PAID, b
.cemeteryLass
	bit BIT_CEM_LASS, a
.lass
	jr z, .gathered
	set BIT_PFAC_LASS, b
.gathered
	call CupLassCloseSRAM
	ld a, b
	ret

; Records that her prize was handed over, in this map's stage. SRAM closed
; again. Clobbers a/hl.
CupLassSetPaid:
	call CupLassHostScript
	cp SCRIPT_PFRESTHOUSE_AFTER_MONEY_MATCH
	jr z, .forest
	cp SCRIPT_CHANNELER_AFTER_BATTLE
	jr z, .cemetery
	call CupLassOpenHost
	set BIT_PFAC_SUPER_NERD_PAID, [hl]
	jr CupLassCloseSRAM
.forest
	call CupLassOpenBank0
	ld a, 1
	ld [PF_HOUSE_LASS_PAID], a
	jr CupLassCloseSRAM
.cemetery
	call CupLassOpenBank0
	ld hl, sProcCemeteryReady
	set BIT_CEM_LASS_PAID, [hl]
	jr CupLassCloseSRAM

CupLassOpenBank0:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	ld [rRAMB], a
	ret

; FacSubOpenHost's copy (that one is in $3F). Out: hl = the state byte, SRAM
; open on its bank. Clobbers a.
CupLassOpenHost:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_SUBROOM
	jr z, .cave
	cp PROCEDURAL_CAVE_1
	jr z, .cave
	ld a, BANK(sProcFacilityItemGot)
	ld [rRAMB], a
	ld hl, sProcFacilityItemGot
	ret
.cave
	xor a
	ld [rRAMB], a
	ld hl, CAVESUB_STATE
	ret

CupLassCloseSRAM:
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ld [rRAMG], a
	ret

; The forest rest house's after-battle script: out carry = the resident is her.
; Clobbers a/b/hl.
CupLassHouseIsHers::
	call CupLassHostFlags
	and 1 << BIT_PFAC_LASS          ; carry clear
	ret z
	scf
	ret

; The rest house gambler's text, first: carry = she has his place and the whole
; exchange is done (a YES armed her battle); carry clear = it is him.
; Clobbers everything.
CupLassHouseTalk::
	call CupLassHouseIsHers
	ret nc
	call CupLassTalk
	scf
	ret

; FacSuperNerdTalk and CemChannelerTalk hand her here (rfarjp), from a text_asm whose caller keeps
; bc. Offers, and on a YES arms the battle exactly as he does (the overworld
; starts it once the text closes), as a LASS. Won: her after line, or the prize
; a full bag left owed.
CupLassTalk::
	call CupLassHostFlags
	ld b, a
	bit BIT_PFAC_SUPER_NERD_WON, b
	jr z, .offer
	bit BIT_PFAC_SUPER_NERD_PAID, b
	jp z, CupLassPrize              ; owed from a full bag
	ld hl, CupLassPostBattleText
	jp PrintText
.offer
	ld hl, CupLassPreBattleText
	call PrintText
	call YesNoChoice
	ldh a, [hCurrentMenuItem]
	and a
	jr z, .accepted
	ld hl, CupLassDeclinedText      ; she stays; talking again repeats the offer
	jp PrintText
.accepted
	ld a, (1 << BIT_MONEY_MATCH_ACTIVE) | (1 << BIT_MONEY_MATCH_NO_PAYOUT)
	ld [wMoneyMatchState], a
	ld a, 1
	ldh [hNoWaitAfterText], a       ; close the box as the battle starts
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, CupLassEndBattleText
	ld de, CupLassEndBattleLoseText
	call SaveEndBattleTextPointers  ; this bank, read back after the battle
	ld a, OPP_LASS
	ld [wCurOpponent], a
	ld a, 1                         ; her party is the roster's (her pool)
	ld [wTrainerNo], a
	ld [wIsTrainerBattle], a
	call CupLassHostScript
	ld [wSafariZoneGateCurScript], a
	ret

; FacSuperNerdPrize and CemChannelerHeal hand her here (rfarjp), and CupLassTalk when it was owed:
; one item from CupLassPrizes. A full bag leaves it owed (PAID stays clear and
; talking to her again retries). Prints. Clobbers everything.
CupLassPrize::
	ld c, CupLassPrizes.end - CupLassPrizes
	call Rangerandom                ; a = 0 .. c-1
	ld e, a
	ld d, 0
	ld hl, CupLassPrizes
	add hl, de
	ld b, [hl]
	ld c, 1
	call GiveItem                   ; the name goes to wStringBuffer
	ld hl, CupLassNoRoomText
	jr nc, .say
	call CupLassSetPaid
	ld hl, CupLassGotItemText
.say
	jp PrintText

CupLassPrizes:
	db HP_UP, PROTEIN, IRON, CARBOS, CALCIUM, PP_UP
.end

; Her lines. In this bank:
; PrintText reads them while it is mapped, and SaveEndBattleTextPointers saved it
; for the battle pair.
CupLassPreBattleText:
	text "Beat my tiny"
	line "titans and I'll"
	cont "give you a"
	cont "VITAMIN."
	done

CupLassDeclinedText:
	text "Probably a smart"
	line "choice for you."
	done

CupLassPostBattleText:
	text "Evolution isn't the"
	line "only way to make"
	cont "your #MON"
	cont "strong!"
	done

CupLassGotItemText:
	text "<PLAYER> got"
	line "@"
	text_ram wStringBuffer
	text "!@"
	sound_get_item_1
	text_end

CupLassNoRoomText:
	text "Your BAG is full!"
	line "Come back for it."
	done

; In battle: she lost. Line 1 already holds "LASS: " (6 of 18).
CupLassEndBattleText:
	text "Ooooh"
	line "My cuties!"
	prompt

; In battle: she won. Same prefix.
CupLassEndBattleLoseText:
	text "Nice Try!"
	prompt
