; Procedural overlap fallbacks (2026-12-05): no two shown objects on one tile.
;
; A 1,000-layout audit per area found three generators that, once a bounded
; retry ran out, accepted a cell another object already held:
;   - Facility: the stage-event hideout never looked at the balls, so the event
;     NPC stood on a real or fake ball in 200 of 1,000 layouts with an event.
;   - Forest: PFPickForestHideout took its last draw after 8 misses, putting the
;     event NPC on a ball in 4 of 1,000.
;   - Cave: PCPlaceWildAreaItems took its last floor cell after 80 spacing
;     misses, stacking two balls in 1 of 10,000 (seed 6787).
; The cave and forest generators share bank $3F (5 bytes free), so their parts
; live here and are farcalled. Every routine below is called with SRAM open.
SECTION "Procedural Overlap Fallbacks", ROMX, BANK[$2A]

; ============================================================
; PFPickForestHideout  (moved out of procedural_forest_gen.asm, bank $3F)
; Picks the stage-event hideout from the dead-end candidate list PFScanForBall
; just built (sProcForestGenScratch[0..candCount-1], packed col|row<<4), after
; all 4 balls are accepted and BEFORE the caller's copy overwrites offsets 0-7.
; The boss's cell is already excluded at collection time, so only the 4
; accepted ball cells (wBuffer + wPFAcceptedXY, block X/Y) need avoiding.
;
; Up to 8 random draws, exactly as before, so a forest whose hideout never hit
; a ball rolls the same numbers. If all 8 hit balls, it used to accept the last
; draw anyway. Now it takes the first candidate in list order that no ball
; holds (no Random). If every dead end holds a ball, it keeps the last draw and
; moves that ball to a free path cell instead (.keepLast): no hideout would park
; the NPC on the entrance block, which is worse.
; SRAM open (bank 0) on entry. farcall only. Clobbers a/bc/de/hl.
; ============================================================
PFPickForestHideout::
	ld a, 8
	ld [wBuffer + wPFSpaceRetry], a
.retry
	ld a, [wBuffer + wPFCandCount]
	ld c, a
	call Rangerandom                ; a = 0..candCount-1
	call .decode
	call .onBall
	jr nc, .accept
	ld hl, wBuffer + wPFSpaceRetry
	dec [hl]
	jr nz, .retry
	; Budget spent (wPFSpaceRetry is 0): scan the list in order.
	ld a, [wBuffer + wPFCurX]
	ld h, a
	ld a, [wBuffer + wPFCurY]
	ld l, a
	push hl                         ; the last draw, kept if every cell is taken
.scan
	ld a, [wBuffer + wPFSpaceRetry] ; the scan index
	ld hl, wBuffer + wPFCandCount
	cp [hl]
	jr nc, .keepLast
	call .decode
	call .onBall
	jr nc, .found
	ld hl, wBuffer + wPFSpaceRetry
	inc [hl]
	jr .scan
.found
	pop hl
	jr .accept
.keepLast
	; Every dead end holds a ball (seed 497 of the overlap audit, 1 in 1,000).
	; The hideout keeps the last draw and the ball standing there moves to the
	; first free path cell ForestBallFallback's floor pass finds (its dead-end
	; pass finds nothing: they are all taken). wPFBallIdx is 4 here, so that
	; pass avoids all four balls, the entrance, the boss and the clearing. If
	; even that finds nothing, it hands back this same cell and they stay
	; stacked, as before.
	pop hl
	push hl                         ; h/l = the hideout's block X/Y
	ld a, h
	ld [wBuffer + wPFCurX], a
	ld a, l
	ld [wBuffer + wPFCurY], a
	farcall ForestBallFallback      ; -> wPFCurX/Y
	pop de                          ; d/e = the hideout
	ld hl, wBuffer + wPFAcceptedXY
	ld b, 4
.findBall
	ld a, [hli]
	cp d
	jr nz, .notThisBall
	ld a, [hl]
	cp e
	jr nz, .notThisBall
	ld a, [wBuffer + wPFCurY]
	ld [hld], a
	ld a, [wBuffer + wPFCurX]
	ld [hl], a
	jr .ballMoved
.notThisBall
	inc hl
	dec b
	jr nz, .findBall
.ballMoved
	ld a, d
	ld [wBuffer + wPFCurX], a
	ld a, e
	ld [wBuffer + wPFCurY], a
.accept
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, [wBuffer + wPFCurX]
	ld [sStageEventHideoutX], a
	ld a, [wBuffer + wPFCurY]
	ld [sStageEventHideoutY], a
	ret

; a = candidate index -> wPFCurX/Y = its block (2*col+1, 2*row+1).
; Clobbers a/b/de/hl.
.decode
	ld e, a
	ld d, 0
	ld hl, sProcForestGenScratch
	add hl, de
	ld a, [hl]                      ; packed col|row<<4
	ld b, a
	and $0F
	add a, a
	inc a
	ld [wBuffer + wPFCurX], a
	ld a, b
	swap a
	and $0F
	add a, a
	inc a
	ld [wBuffer + wPFCurY], a
	ret

; Carry = one of the 4 accepted balls is on wPFCurX/Y. Clobbers a/b/hl.
.onBall
	ld b, 4
	ld hl, wBuffer + wPFAcceptedXY
.ballLoop
	ld a, [wBuffer + wPFCurX]
	cp [hl]
	inc hl                          ; 16-bit inc keeps the flags
	jr nz, .nextBall
	ld a, [wBuffer + wPFCurY]
	cp [hl]
	jr nz, .nextBall
	scf
	ret
.nextBall
	inc hl
	dec b
	jr nz, .ballLoop
	and a
	ret

; ============================================================
; PCBallCellTaken  (for PCPlaceWildAreaItems, bank $3F)
; Called only once the spacing budget has run out, for the candidate in
; wBuffer + wProcCaveCurX/Y, which is already known to be floor. Carry = the
; entrance, the stage-event hideout or an already-placed ball is on that exact
; cell, so the caller rolls again instead of accepting it. The boss needs no
; test: its exit cell is a ladder block, never floor. A $ff (no hideout)
; coordinate can never equal a cave cell.
; Clobbers a/bc/e/hl.
; ============================================================
PCBallCellTaken::
	ld a, [wBuffer + wProcCaveEntranceX]
	ld b, a
	ld a, [wBuffer + wProcCaveEntranceY]
	ld c, a
	call .same
	ret c
	ld a, [wBuffer + wProcCaveHideoutX]
	ld b, a
	ld a, [wBuffer + wProcCaveHideoutY]
	ld c, a
	call .same
	ret c
	ld a, [wBuffer + wProcCaveItemCounter]
	and a
	ret z                           ; no ball yet (carry clear)
	ld e, a
	ld hl, wBuffer + wProcCaveBallPos ; X, Y per placed ball
.ball
	ld a, [hli]
	ld b, a
	ld a, [hli]
	ld c, a
	call .same
	ret c
	dec e
	jr nz, .ball
	ret                             ; carry clear from .same

; Carry = wProcCaveCurX/Y is block b/c.
.same
	ld a, [wBuffer + wProcCaveCurX]
	cp b
	jr nz, .differ
	ld a, [wBuffer + wProcCaveCurY]
	cp c
	jr nz, .differ
	scf
	ret
.differ
	and a
	ret

; ============================================================
; PFacCellHoldsBall  (for PFacHideoutFindFloor, bank $2F)
; Carry = a real ball (sProcFacilityBallXY) or a fake ball
; (sProcFacilityGenScratch + 72) stands in block wBuffer + wPFacCurX/Y. Both
; tables are written before the hideout is picked and before the generic
; trainer's pick, PFacHideoutFindFloor's two callers. The pair stands in that
; block's top two tiles, so a block test covers both NPCs.
; Selects SRAM bank 1, which both callers already have selected.
; Clobbers a/b/de/hl.
; ============================================================
PFacCellHoldsBall::
	ASSERT BANK(PFacGenericClear) == BANK(@)
	ASSERT BANK(sProcFacilityBallXY) == BANK(sProcFacilityGenScratch)
	ld a, [wBuffer + wPFacCurX]
	ld d, a
	ld a, [wBuffer + wPFacCurY]
	ld e, a
	ld a, BANK(sProcFacilityBallXY)
	ld [rRAMB], a
	ld hl, sProcFacilityBallXY
	call PFacGenericClear.four      ; Z = one of the four is block d/e
	jr z, .yes
	ld hl, sProcFacilityGenScratch + 72
	call PFacGenericClear.four
	jr z, .yes
	and a
	ret
.yes
	scf
	ret
