; custom_functions/facility_subroom.asm
;
; The Facility's subroom (PROCEDURAL_SUBROOMS_PLAN Phase 4). The map
; (PROCEDURAL_FACILITY_SUBROOM) is black void; each Facility rolls one of the
; generator's own full-room pieces, and every load stamps it, centred, puts the
; pad on that piece's landing spot and stands the residents on the tiles
; tools/facility_subroom.py proved for it.
;
; Opens its own section, pinned to $3F in layout.link; farcall-only.

SECTION "Facility Subroom", ROMX

INCLUDE "data/maps/facility_subroom_pieces.asm"

; The rolled piece and the Facility pad site leading here. sProcFacilityGenScratch's
; bytes 0-7 held the ball coordinates until PFacFinalize's .ballSave; the pads
; keep 0-1 and the spinner 2-5, and 6-7 (FACSUB_SCRATCH_*) are free from there on.

DEF FACSUB_STRIDE_BLOCKS EQU FACSUB_MAP_W + 6 ; wOverworldMap row, border included

; One piece record (FACSUB_PIECE_STRIDE bytes), copied to wBuffer + 1 by
; FacSubroomLoad: wBuffer + 0 is FarCopyData's bank byte.
RSRESET
DEF FACSUB_REC_PAYLOAD RW 1
DEF FACSUB_REC_W       RB 1
DEF FACSUB_REC_H       RB 1
DEF FACSUB_REC_X       RB 1
DEF FACSUB_REC_Y       RB 1
DEF FACSUB_REC_LANDING RB 1
DEF FACSUB_REC_NERD_X  RB 1
DEF FACSUB_REC_NERD_Y  RB 1
DEF FACSUB_REC_BALL_X  RB 1
DEF FACSUB_REC_BALL_Y  RB 1
ASSERT _RS == FACSUB_PIECE_STRIDE
DEF wFacSubRec EQUS "(wBuffer + 1)"
DEF wFacSubPad EQUS "(wBuffer + 1 + FACSUB_PIECE_STRIDE)" ; the pad site, during the load

; PFacFinalize's first visit, after the pads and before the bake. SRAM bank 1 is
; open and stays open. Clobbers a/bc/de/hl.
FacSubroomGenerate::
	ld a, [FacSubroomPicks]
	ld c, a
	call Rangerandom
	ld e, a
	ld d, 0
	ld hl, FacSubroomPicks + 1
	add hl, de
	ld a, [hl]
	ld [sProcFacilityGenScratch + FACSUB_SCRATCH_PIECE], a
	; Rarely the PokeManiac takes the Super Nerd's place (and his object), in the
	; subroom or the fallback alike. PFacPreload zeroed the byte.
	call Random
	cp FAC_MANIAC_ODDS
	jr nc, .nerd
	ASSERT BANK(sProcFacilityItemGot) == BANK(sProcFacilityGenScratch)
	ld hl, sProcFacilityItemGot
	bit BIT_PFAC_LASS, [hl]         ; the Cup Lass has his object (PFacPreload)
	jr nz, .nerd
	set BIT_PFAC_MANIAC, [hl]
.nerd
	jp FacSuperNerdFallbackGenerate  ; no subroom pad: he stands in the Facility

; PFacArmPads, every Facility load, SRAM bank 1 open (and left open).
; Out: e = the rolled piece's landing, its 0-based warp in the subroom.
; Clobbers a/hl (d = 0).
FacSubroomLanding::
	ld a, [sProcFacilityGenScratch + FACSUB_SCRATCH_PIECE]
	call FacSubroomPieceRecord
	ld de, FACSUB_REC_LANDING
	add hl, de
	ld e, [hl]
	ret

; In: a = the stored piece. Out: hl = its row in FacSubroomPieces. A value that
; was never rolled (an older save) means the first piece. Clobbers a/de.
FacSubroomPieceRecord:
	cp FACSUB_NUM_PIECES
	jr c, .pieceOK
	xor a
.pieceOK
	ASSERT FACSUB_PIECE_STRIDE == 11
	ld l, a
	ld h, 0
	ld d, h
	ld e, l
	add hl, hl
	add hl, hl
	add hl, de                      ; 5a
	add hl, hl                      ; 10a
	add hl, de                      ; 11a
	ld de, FacSubroomPieces
	add hl, de
	ret

; ProcStageLoadDispatch, every load of the subroom: after LoadTileBlockMap filled
; wOverworldMap from the void .blk, before the view is drawn.
FacSubroomLoad::
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sProcFacilityGenScratch)
	ld [rRAMB], a
	ld a, [sProcFacilityGenScratch + FACSUB_SCRATCH_PAD]
	ld [wFacSubPad], a
	ld a, [sProcFacilityGenScratch + FACSUB_SCRATCH_PIECE]
	ld b, a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, b
	call FacSubroomPieceRecord
	ld de, wFacSubRec
	ld bc, FACSUB_PIECE_STRIDE
	call CopyData

	; The Super Nerd (object slot 1) and the ball (slot 2) on their proven tiles.
	ld a, [wFacSubRec + FACSUB_REC_NERD_Y]
	add 4
	ld [wSprite01StateData2MapY], a
	ld a, [wFacSubRec + FACSUB_REC_NERD_X]
	add 4
	ld [wSprite01StateData2MapX], a
	ld a, [wFacSubRec + FACSUB_REC_BALL_Y]
	add 4
	ld [wSprite02StateData2MapY], a
	ld a, [wFacSubRec + FACSUB_REC_BALL_X]
	add 4
	ld [wSprite02StateData2MapX], a

	; The piece, row by row from its own bank.
	ld a, [wFacSubRec + FACSUB_REC_Y]
	ld c, a
	ld a, [wFacSubRec + FACSUB_REC_X]
	call .blockAddr
	ld d, h
	ld e, l
	ld hl, wFacSubRec + FACSUB_REC_PAYLOAD
	ld a, [hli]
	ld h, [hl]
	ld l, a
.row
	; FarCopyData leaves hl on the next payload row; de steps a whole map row.
	push de
	ld a, [wFacSubRec + FACSUB_REC_W]
	ld c, a
	ld b, 0
	ld a, BANK(PFacRoomDescriptors)
	call FarCopyData
	pop de
	ld a, e
	add FACSUB_STRIDE_BLOCKS
	ld e, a
	jr nc, .noCarry
	inc d
.noCarry
	ld a, [wFacSubRec + FACSUB_REC_H]
	dec a
	ld [wFacSubRec + FACSUB_REC_H], a
	jr nz, .row

	; The pad on this piece's landing spot.
	ld a, [wFacSubRec + FACSUB_REC_LANDING]
	add a
	ld e, a
	ld d, 0
	ld hl, FacSubroomLandings
	add hl, de
	ld a, [hli]
	ld c, [hl]
	call .blockAddr
	ld [hl], FACSUB_PAD_BLOCK

	; Only that landing's warp leaves: the others sit on plain floor, and a
	; departure Y of $FF can never match the player. Their arrival tiles stay
	; (the ROM warp table), which is what lets one map serve every piece. The
	; one kept leads back onto the Facility pad that led here, as a pad pair
	; does (its ROM destination, the Facility entrance, stays if there is none).
	ASSERT FACSUB_NUM_LANDINGS <= 32
	ld hl, wWarpEntries
	ld a, [wFacSubRec + FACSUB_REC_LANDING]
	ld c, a
	ld b, 0
.disarm
	ld a, b
	cp c
	jr z, .keep
	ld [hl], $ff                    ; departure Y
	jr .next
.keep
	ld a, [wFacSubPad]
	cp NUM_FACILITY_PAD_SITES
	jr nc, .next
	add FACILITY_FIRST_PAD_WARP
	inc hl
	inc hl
	ld [hld], a                     ; destination warp (0-based): that pad site
	dec hl
.next
	ld de, 4
	add hl, de
	inc b
	ld a, b
	cp FACSUB_NUM_LANDINGS
	jr nz, .disarm
	ret

; a = block x, c = block y -> hl = its wOverworldMap byte. Clobbers b.
.blockAddr
	add 3
	push af
	ld a, c
	add 3
	ld l, a
	ld h, 0
	ld c, a
	ld b, h
	ASSERT FACSUB_STRIDE_BLOCKS == 17
	add hl, hl
	add hl, hl
	add hl, hl
	add hl, hl
	add hl, bc
	pop af
	ld c, a
	add hl, bc
	ld bc, wOverworldMap
	add hl, bc
	ret


; ============================================================
; The Super Nerd (Phase 4 step 3). A plain object, like the forest house's
; Money Match Gambler; he lives in the subroom, or, when a Facility got no
; subroom pad, in the Facility itself (the fallback, object slot
; FACILITY_SUPER_NERD). Both maps' texts farcall FacSuperNerdTalk, which
; starts the battle on a YES. He fights as the Gambler does, a route trainer at
; MONEY_MATCH_STEP with the ordinary AI, but it is no bet:
; BIT_MONEY_MATCH_NO_PAYOUT keeps the prize money normal. Beating him gives one
; random item, rolled the way the Facility's balls are; he stays and says his
; after line. Per Facility, in sProcFacilityItemGot (PFacPreload zeroes it;
; bit 7 is BIT_PFAC_OBJECTS_SHOWN): won, and the prize handed over (a full bag
; leaves it owed, and talking to him again retries).
; ============================================================
DEF BIT_PFAC_SUPER_NERD_WON  EQU 0
DEF BIT_PFAC_SUPER_NERD_PAID EQU 1
; The PokeManiac (2026-10-14): a rarer resident in the Super Nerd's place
; and object. He fights as the route's last trainer (FINAL_ROUTE_STEP; the step
; override keys on his class), no bet, and his prize is one of his Pokemon
; (FacManiacPrize). Losing to him is an ordinary blackout.
DEF BIT_PFAC_MANIAC          EQU 3
DEF FAC_MANIAC_ODDS          EQU 51 ; out of 256: 20%, as in the cave
; The Cup Lass (custom_functions/cup_lass.asm), rolled at PFacPreload so her
; picture is known before the first InitMapSprites. Wins over MANIAC.
DEF BIT_PFAC_LASS            EQU 4
; The cave's subroom keeps the same bits in its own state byte.
ASSERT BIT_CAVESUB_RESIDENT_WON == BIT_PFAC_SUPER_NERD_WON
ASSERT BIT_CAVESUB_PRIZE_PAID == BIT_PFAC_SUPER_NERD_PAID
ASSERT BIT_CAVESUB_MANIAC == BIT_PFAC_MANIAC
ASSERT BIT_CAVESUB_LASS == BIT_PFAC_LASS

; From a text_asm (the caller keeps bc). Offers, and on a YES arms the battle:
; the overworld starts it once the text closes.
FacSuperNerdTalk::
	call FacSuperNerdFlags
	bit BIT_PFAC_LASS, a
	jr z, .notLass
	rfarjp CupLassTalk              ; custom_functions/cup_lass.asm
.notLass
	ld b, a
	bit BIT_PFAC_SUPER_NERD_WON, b
	jr z, .offer
	bit BIT_PFAC_MANIAC, b
	ld hl, FacManiacAfterText       ; his prize was settled at once
	jp nz, PrintText
	bit BIT_PFAC_SUPER_NERD_PAID, b
	jp z, FacSuperNerdPrize         ; owed from a full bag
	ld hl, FacSuperNerdAfterText
	jp PrintText
.offer
	ld hl, FacSuperNerdOfferText
	bit BIT_PFAC_MANIAC, b
	jr z, .gotOffer
	ld hl, FacManiacOfferText
.gotOffer
	push bc
	call PrintText
	call YesNoChoice
	pop bc
	ldh a, [hCurrentMenuItem]
	and a
	jr z, .accepted
	ld hl, FacSuperNerdDeclinedText ; he stays; talking again repeats the offer
	bit BIT_PFAC_MANIAC, b
	jp z, PrintText
	ld hl, FacManiacDeclinedText
	jp PrintText
.accepted
	ld a, (1 << BIT_MONEY_MATCH_ACTIVE) | (1 << BIT_MONEY_MATCH_NO_PAYOUT)
	ld [wMoneyMatchState], a
	; Nothing more to read: close the box as the battle starts. Without this
	; DisplayTextID waits for one more A on the offer (BGB 2026-10-14).
	ld a, 1
	ldh [hNoWaitAfterText], a
	; Started here, the way AILair starts its fight: a map trainer would need
	; an event flag to remember the win, and the event array is full.
	ld hl, wStatusFlags3
	set BIT_TALKED_TO_TRAINER, [hl]
	set BIT_PRINT_END_BATTLE_TEXT, [hl]
	ld hl, FacSuperNerdBeatenText
	ld de, FacSuperNerdWonText
	ld c, OPP_SUPER_NERD
	bit BIT_PFAC_MANIAC, b
	jr z, .gotFoe
	ld hl, FacManiacBeatenText
	ld de, FacManiacWonText
	ld c, OPP_POKEMANIAC
.gotFoe
	push bc
	call SaveEndBattleTextPointers  ; this bank, read back after the battle
	pop bc
	ld a, c
	ld [wCurOpponent], a
	ld a, 1                         ; his party is the roster's (the step override)
	ld [wTrainerNo], a
	ld [wIsTrainerBattle], a
	ld a, SCRIPT_SUPER_NERD_AFTER_BATTLE
	ld [wSafariZoneGateCurScript], a
	ret

; Every frame of the map script that hosts him. Out: carry = the battle just
; ended in a win (recorded): the caller shows its prize text. Clobbers a/hl.
FacSuperNerdSettle::
	ld a, [wSafariZoneGateCurScript]
	cp SCRIPT_SUPER_NERD_AFTER_BATTLE
	jr nz, .no
	; The overworld starts the battle on the frame wCurOpponent is set; until
	; it has run (the battle zeroes wCurOpponent) there is nothing to settle.
	ld a, [wCurOpponent]
	and a
	jr nz, .no
	xor a
	ld [wSafariZoneGateCurScript], a
	ld [wIsTrainerBattle], a
	ld hl, wStatusFlags3
	res BIT_PRINT_END_BATTLE_TEXT, [hl]
	; The overworld runs this once with $ff after an all-faint loss: the
	; blackout takes it from there.
	ldh a, [hIsInBattle]
	inc a
	jr z, .no
	call FacSubOpenHost
	set BIT_PFAC_SUPER_NERD_WON, [hl]
	call FacSubCloseSRAM
	; Accepting the fight set this to close the offer box, and it outlives the
	; battle: without the clear the prize box closes by itself.
	xor a
	ldh [hNoWaitAfterText], a
	scf
	ret
.no
	and a
	ret

; Rolls the prize the way PFacPlaceItems rolls a ball's, and gives it; the
; PokeManiac's is one of his Pokemon. Prints. Clobbers everything.
FacSuperNerdPrize::
	call FacSuperNerdFlags
	bit BIT_PFAC_LASS, a
	jr z, .notLass
	rfarjp CupLassPrize             ; custom_functions/cup_lass.asm
.notLass
	bit BIT_PFAC_MANIAC, a
	jp nz, FacManiacPrize
	call FacSubRollItem
	ld c, 1
	call GiveItem                   ; the name goes to wStringBuffer
	ld hl, FacSuperNerdNoRoomText
	jr nc, .say
	call FacSubOpenHost
	set BIT_PFAC_SUPER_NERD_PAID, [hl]
	call FacSubCloseSRAM
	ld hl, FacSuperNerdGotItemText
.say
	jp PrintText

; The PokeManiac's prize: the Pokemon MoneyMatchApplyPayout set aside in
; wEnemyMon6's slot when his battle was won, as it was in his party: species,
; level, form, shiny, DVs, moves, stat experience. It comes healed and cured,
; with the player as its OT, named by its species and form. With the party full
; it goes to the BOX through GivePokemon and is then made the same
; (FacManiacBoxPrize). Marked paid either way, even with the BOX full too: the
; set-aside copy does not outlive the next battle, so there is nothing to owe.
; Prints. Clobbers everything.
FacManiacPrize:
	call FacSubOpenHost
	set BIT_PFAC_SUPER_NERD_PAID, [hl]
	call FacSubCloseSRAM
	ld hl, wEnemyMon6
	ld de, wLoadedMon
	ld bc, PARTYMON_STRUCT_LENGTH
	call CopyData
	ld a, [wLoadedMonSpecies]
	and a
	ld hl, FacManiacNoRoomText      ; nothing set aside: never a glitch Pokemon
	jp z, PrintText
	ld a, [wLoadedMonMaxHP]
	ld [wLoadedMonHP], a
	ld a, [wLoadedMonMaxHP + 1]
	ld [wLoadedMonHP + 1], a
	xor a
	ld [wLoadedMonStatus], a
	ld hl, wLoadedMonCatchRate
	res 1, [hl]                     ; never a fusion: its partner did not come along
	ld a, [wPlayerID]
	ld [wLoadedMonOTID], a
	ld a, [wPlayerID + 1]
	ld [wLoadedMonOTID + 1], a
	; Its name, by species and form (names are baked into the nickname).
	call .form
	ld [wFormContextForm], a
	ld a, [wLoadedMonSpecies]
	ld [wFormContextSpecies], a
	ld [wNamedObjectIndex], a
	ld [wCurPartySpecies], a
	call GetMonName
	ld hl, wNameBuffer
	ld de, wStringBuffer
	ld bc, NAME_LENGTH
	call CopyData
	; An Endless enemy can be above the player's cap (ENEMY_MAX_LEVEL); its
	; copied struct (stats, EXP) would be too. Give a fresh mon at MAX_LEVEL
	; instead (ENDLESS_MODE_CHECKPOINT_G.md step 4).
	ld a, [wLoadedMonLevel]
	cp MAX_LEVEL + 1
	jr nc, .overCap
	ld a, [wPartyCount]
	cp PARTY_LENGTH
	jr nc, .box
	ld a, PARTY_LENGTH - 1          ; its OT and name are written over below
	ldh [hWhichPokemon], a
	farcall _AddEnemyMonToPlayerParty ; wLoadedMon to the party's end, dex flags
	ld a, [wPartyCount]
	dec a
	ld hl, wPartyMonOT
	call SkipFixedLengthTextEntries
	ld d, h
	ld e, l
	ld hl, wPlayerName
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, FacManiacGotMonText
	call PrintText
	; The nickname question, as for any gift; NO writes its species' name.
	; The naming screen names it by the form in wSpawnForm.
	call .form
	ld [wSpawnForm], a
	ld [wFormContextForm], a
	ld a, [wLoadedMonSpecies]
	ld [wFormContextSpecies], a
	ld [wCurPartySpecies], a
	ld a, NAME_MON_SCREEN
	ld [wNamingScreenType], a
	ld a, [wPartyCount]
	dec a
	ld hl, wPartyMonNicks
	call SkipFixedLengthTextEntries
	predef AskName
	xor a
	ld [wSpawnForm], a              ; nothing is created here to consume it
	inc a
	ldh [hNoWaitAfterText], a       ; the answer closes the box (_GivePokemon)
	ret
.overCap
	ld a, MAX_LEVEL
	ld [wLoadedMonLevel], a
	ld a, [wPartyCount]
	cp PARTY_LENGTH
	jr c, .giveFresh                ; party room: GivePokemon puts it there
.box
	ld a, [wBoxCount]
	cp MONS_PER_BOX
	ld hl, FacManiacNoRoomText
	jp nc, PrintText
.giveFresh
	call .form
	ld [wSpawnForm], a
	ld a, [wLoadedMonSpecies]
	ld b, a
	ld a, [wLoadedMonLevel]
	ld c, a
	ld a, [wLoadedMonCatchRate]
	and 1 << BIT_SHINY
	or 1 << BIT_SPAWN_SHINY_DECIDED
	ld [wSpawnShiny], a
	call GivePokemon                ; prints that he gave it, and where it went
	ret nc
	farjp FacManiacBoxPrize         ; in the box: his Pokemon, not a fresh one

; Out: a = wLoadedMon's form index (0 = base).
.form
	ld a, [wLoadedMonCatchRate]
	and FORM_MASK
	ASSERT FORM_SHIFT == 5
	swap a
	rrca
	ret

; Out: b = one item, rolled the way PFacPlaceItems rolls a ball's. Leaves
; wRogueItem and wRogueDoorSelection as they were: Random_Item_Selection writes
; its result to wRogueItem, which is the stage's ball 1 slot (an in-Facility
; Super Nerd would otherwise hand ball 1's pickup his prize), and the next
; route's item roll reads the lobby door's wRogueDoorSelection.
; Clobbers everything else.
FacSubRollItem:
	ld a, [wRogueDoorSelection]
	push af
	ld a, [wRogueItem]
	push af
	ld c, 4
	call Rangerandom
	ld [wRogueDoorSelection], a
	farcall Random_Item_Selection
	ld a, [wRogueItem]
	ld b, a
	pop af
	ld [wRogueItem], a
	pop af
	ld [wRogueDoorSelection], a
	ret

; Out: a = this stage's resident state byte (FacSubOpenHost). Clobbers hl.
FacSuperNerdFlags:
	call FacSubOpenHost
	ld a, [hl]
	ld l, a
	call FacSubCloseSRAM
	ld a, l
	ret

; Opens SRAM on the bank of the state byte the stage hosting the resident keeps
; (the Facility and its subroom: sProcFacilityItemGot; the cave and its
; subroom: CAVESUB_STATE, same WON/PAID bits). Out: hl = that byte. Clobbers a.
FacSubOpenHost:
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_SUBROOM
	jr z, .cave
	cp PROCEDURAL_CAVE_1
	jr z, .cave
	call FacSubOpenSRAM
	ld hl, sProcFacilityItemGot
	ret
.cave
	call FacSubOpenSRAM
	ASSERT BANK(sProcCaveStagingBuffer) == 0
	xor a
	ld [rRAMB], a
	ld hl, CAVESUB_STATE
	ret

FacSubOpenSRAM:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sProcFacilityItemGot)
	ld [rRAMB], a
	ret

FacSubCloseSRAM:
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; ------------------------------------------------------------
; The fallback: no subroom pad this Facility, so he stands in the Facility, on a
; block picked uniformly from every block that passes the pad rule
; (PFacPadBlockValid): plain floor, nothing within a block, not in the exit or a
; spinner room, and its bottom-right quadrant blocks no path. He stands on that
; quadrant, exactly where a pad's warp tile would be, and is talked to from the
; floor below it. The block is stored in the two scratch bytes the subroom
; would have used: byte 6 = FACSUB_FALLBACK | X, byte 7 = FACSUB_FALLBACK_ROW | Y.
; Byte 7 at or above NUM_FACILITY_PAD_SITES already means "no subroom pad" to
; every reader; $FF in both means no spot at all.
; ------------------------------------------------------------
ASSERT FACSUB_FALLBACK_ROW >= NUM_FACILITY_PAD_SITES

; FacSubroomGenerate's tail, SRAM bank 1 open (and left open).
FacSuperNerdFallbackGenerate:
	ld a, [sProcFacilityGenScratch + FACSUB_SCRATCH_PAD]
	cp NUM_FACILITY_PAD_SITES
	ret c                           ; a subroom pad: he lives in the subroom
	ld a, $ff
	ld [sProcFacilityGenScratch + FACSUB_SCRATCH_PIECE], a
	ld [sProcFacilityGenScratch + FACSUB_SCRATCH_PAD], a
	call FacSuperNerdScan           ; b = how many valid blocks
	ld a, b
	and a
	ret z                           ; nowhere: no Super Nerd this time
	ld c, a
	call Rangerandom
	inc a                           ; the 1-based ordinal to stop at
	ld b, a
	call FacSuperNerdScan.from      ; d/e = that block
	ld a, d
	or FACSUB_FALLBACK
	ld [sProcFacilityGenScratch + FACSUB_SCRATCH_PIECE], a
	ld a, e
	or FACSUB_FALLBACK_ROW
	ld [sProcFacilityGenScratch + FACSUB_SCRATCH_PAD], a
	ret

; Walks the candidate blocks in row order. Counting: out b = how many pass.
; .from, b = k >= 1: stops on the k-th, d/e = its block. Clobbers a/c/hl.
FacSuperNerdScan:
	ld b, $ff                       ; never reached: at most 16 x 18 blocks pass
.from
	ld e, FACSUB_FALLBACK_TOP
	ld c, 0                         ; passes so far
.row
	ld d, 1
.block
	push bc
	push de
	farcall PFacPadBlockValid       ; carry = it passes; keeps d/e
	pop de
	pop bc
	jr nc, .next
	inc c
	ld a, c
	cp b
	ret z                           ; the k-th: d/e
.next
	inc d
	ld a, d
	cp FACSUB_FALLBACK_MAX + 1
	jr c, .block
	inc e
	ld a, e
	cp FACSUB_FALLBACK_MAX + 1
	jr c, .row
	ld b, c                         ; counted them all
	ret

; PFacArmPads, every Facility load without a subroom pad; SRAM bank 1 open (and
; left open). Stands him on his tile; FacSubroomStageObjects shows him.
FacSuperNerdFallbackLoad::
	call FacSuperNerdSpot
	ret nc
	ld a, e
	add a
	add 4 + 1                       ; bottom-right quadrant, map border included
	ld [wSprite{d:FACILITY_SUPER_NERD}StateData2MapY], a
	ld a, d
	add a
	add 4 + 1
	ld [wSprite{d:FACILITY_SUPER_NERD}StateData2MapX], a
	ret

; SRAM bank 1 open. Out: carry = there is a fallback spot, d/e = its block.
; Clobbers a.
FacSuperNerdSpot:
	ld a, [sProcFacilityGenScratch + FACSUB_SCRATCH_PIECE]
	cp FACSUB_FALLBACK
	ccf
	ret nc                          ; a room piece, not a spot
	cp FACSUB_FALLBACK | (FACSUB_FALLBACK_MAX + 1)
	ret nc
	and ~FACSUB_FALLBACK & $ff
	ld d, a
	ld a, [sProcFacilityGenScratch + FACSUB_SCRATCH_PAD]
	sub FACSUB_FALLBACK_ROW
	ccf
	ret nc
	cp FACSUB_FALLBACK_MAX + 1
	ret nc
	ld e, a
	ret                             ; carry from the cp: in range

; The Facility's once-per-stage show block. The subroom's ball comes back for
; the new stage (its map is not loaded, so the flag is written directly). The
; Super Nerd is shown with a fallback spot and hidden otherwise: toggle bits
; outlive the stage, so one shown in the last Facility would stay.
; Clobbers everything.
FacSubroomStageObjects::
	ld c, TOGGLE_FACSUBROOM_BALL
	ld b, FLAG_RESET
	ld hl, wToggleableObjectFlags
	predef FlagActionPredef
	call FacSubOpenSRAM
	call FacSuperNerdSpot
	push af
	call FacSubCloseSRAM
	ld a, TOGGLE_FACILITY_SUPER_NERD
	ld [wToggleableObjectIndex], a
	pop af
	jr nc, .hide
	predef_jump ShowObject
.hide
	predef_jump HideObject

; The subroom's ball, from its text_asm (the caller keeps bc). Rolls its item
; the way PFacPlaceItems rolls a Facility ball's, gives it and hides the ball; a
; full bag leaves it there. Prints. Clobbers everything.
FacSubroomPickUpBall::
	call FacSubRollItem
	ld c, 1
	call GiveItem                   ; the name goes to wStringBuffer
	ld hl, FacSuperNerdNoRoomText
	jp nc, PrintText
	; The cave's subroom has a ball of its own (same roll, its own flag).
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_SUBROOM
	ld a, TOGGLE_CAVESUB_BALL
	jr z, .hide
	ld a, TOGGLE_FACSUBROOM_BALL
.hide
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld hl, FacSubroomFoundItemText
	jp PrintText

FacSubroomFoundItemText:
	text "<PLAYER> found"
	line "@"
	text_ram wStringBuffer
	text "!@"
	sound_get_item_1
	text_end

; Placeholder lines (2026-10-14). The bodies are in text/FacilityResidents.asm
; (moved 2026-12-13 to free this bank for the Cup Lass, CUP_LASS_PLAN.md); the
; in-battle pair stays reachable through SaveEndBattleTextPointers, which saves
; this bank with these stubs.
FacSuperNerdOfferText:
	text_far _FacSuperNerdOfferText
	text_end

FacSuperNerdDeclinedText:
	text_far _FacSuperNerdDeclinedText
	text_end

FacSuperNerdAfterText:
	text_far _FacSuperNerdAfterText
	text_end

FacSuperNerdGotItemText:
	text_far _FacSuperNerdGotItemText
	text_end

FacSuperNerdNoRoomText:
	text_far _FacSuperNerdNoRoomText
	text_end

FacSuperNerdBeatenText:
	text_far _FacSuperNerdBeatenText
	text_end

FacSuperNerdWonText:
	text_far _FacSuperNerdWonText
	text_end

FacManiacOfferText:
	text_far _FacManiacOfferText
	text_end

FacManiacDeclinedText:
	text_far _FacManiacDeclinedText
	text_end

FacManiacAfterText:
	text_far _FacManiacAfterText
	text_end

FacManiacGotMonText:
	text_far _FacManiacGotMonText
	text_end

FacManiacNoRoomText:
	text_far _FacManiacNoRoomText
	text_end

FacManiacBeatenText:
	text_far _FacManiacBeatenText
	text_end

FacManiacWonText:
	text_far _FacManiacWonText
	text_end
