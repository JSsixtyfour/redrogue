; custom_functions/procedural_forest_gen.asm
;
; Procedural forest maze generator for PROCEDURAL_FOREST ($F2).
;
; SRAM: uses sProcForestStagingBuffer (dedicated 400-byte buffer, separate
; from cave's sProcCaveStagingBuffer). sProcForestBaked controls fast re-entry.
; The buffer is COMPACT (row after row, no wOverworldMap stride padding) and
; sits at $BE00, above the EverDrive X7 page reserved at $BD00 (2026-10-08).
;
; Map layout: identical to cave — 20x20 blocks with MAP_BORDER=3 border pad.
;   wOverworldMap + PC_BASE + x + y*PC_STRIDE (PC_BASE=81, PC_STRIDE=26)
;
; Maze cell grid: 9x9 cells. Cell (i,j) → block (2i+1, 2j+1).
; Wall between adjacent cells = block halfway between them.
; Top-row exit: block 88 at logical (2*exitI+1, 0), warp fires at that block.
; Entrance: cell (4,8) = block (9,17) = static warp_event tile (19,34).
;
; Algorithm: Sidewinder (guaranteed connectivity by construction, ~5-10 frames).
; Generation happens lazily at warp-in if not yet baked.
; PFPreloadForest (called at Pallet Town entry) resets bake flag for fresh run.

SECTION "ProceduralForestGen", ROMX

DEF PF_SIZE    EQU 20
DEF PF_STRIDE  EQU 26
DEF PF_BASE    EQU 81

DEF PF_CELL_W  EQU 9
DEF PF_CELL_H  EQU 9

DEF PF_TREE    EQU 2   ; base tree block
DEF PF_EXIT_N  EQU 88  ; north-edge exit block (FOREST tileset, recognized warp)
DEF PF_EXIT_W  EQU 86  ; west-edge exit block (opening graphic on the LEFT edge)
DEF PF_EXIT_E  EQU 87  ; east-edge exit block (opening graphic on the RIGHT edge)
; River (sProcForestAlgoForce=6). Provisional body value stamped during the
; carve + maze phases; PFAutotileRiver (Stage 2) later rewrites each river
; block to a directional edge variant (81 N, 90 W, 91 E, 82 NE, 92 NW, 45 body).
; 45 is water = impassable, so it never appears in any non-river mode (floor
; is 1/27/41/$20-$25, tree is 2) — the river-guard check for it is safe in all modes.
DEF PF_RIVER_BODY EQU 45

; Item placement (PFScanForBall) — mirrors cave's PCPlaceWildAreaItems spacing
; and dedup logic, adapted to the maze's sparse dead-end cells instead of
; cave's dense floor-block scan.
DEF PF_ITEM_MIN_DIST EQU 2   ; min Chebyshev distance (CELL units) between balls
DEF PF_MAX_DEADENDS  EQU 32  ; candidate list cap — fits in sProcForestGenScratch
; Phase F clearings: see PFPlaceClearing near the end of this file.
DEF PF_CLEAR_STRIDE EQU 6
DEF PF_CLEAR_CHANCE EQU 128          ; of 256: a forest gets a clearing
DEF PF_CLEAR_TRIES  EQU 8            ; position rolls before giving up
DEF PF_CLEAR_KEY    EQUS "sProcForestGenScratch + 72" ; piece index | $80, 0 = none
DEF PF_CLEAR_X      EQUS "sProcForestGenScratch + 73" ; top-left block
DEF PF_CLEAR_Y      EQUS "sProcForestGenScratch + 74"
DEF PF_CLEAR_W      EQUS "sProcForestGenScratch + 75"
DEF PF_CLEAR_H      EQUS "sProcForestGenScratch + 76"
DEF PF_CLEAR_BALLX  EQUS "sProcForestGenScratch + 77" ; ball block, absolute
DEF PF_CLEAR_BALLY  EQUS "sProcForestGenScratch + 78"
DEF PF_CLEAR_LEFT   EQUS "sProcForestGenScratch + 79" ; position rolls left
DEF PF_CLEAR_LIVE   EQU $80
ASSERT PF_MAX_DEADENDS <= 72

; wBuffer scratch offsets (18 bytes; safe — forest never runs concurrently with
; cave/cemetery gen which also uses wBuffer)
DEF wPFTargetBaseLo EQU 0
DEF wPFTargetBaseHi EQU 1
DEF wPFCurX         EQU 2   ; block-space X for PFWriteBlock/PFReadBlock
DEF wPFCurY         EQU 3   ; block-space Y
DEF wPFRowJ         EQU 4   ; Sidewinder: outer row counter (0-8)
DEF wPFRunStart     EQU 5   ; Sidewinder: current run start col
DEF wPFCellI        EQU 6   ; BinaryTree: cell index 0-80
DEF wPFStackPtr     EQU 7   ; Backtracker: stack pointer into wOverworldMap[0..80]
DEF wPFCellCol      EQU 8   ; Backtracker/HuntAndKill: current cell col (0-8)
DEF wPFCellRow      EQU 9   ; Backtracker/HuntAndKill: current cell row (0-8)
DEF wPFNeighborCnt  EQU 10  ; Backtracker/HuntAndKill: count of unvisited neighbors
DEF wPFNeighbors    EQU 11  ; 4 bytes: packed neighbor list (col | row<<4)
DEF wPFNCol         EQU 15  ; chosen neighbor col
DEF wPFNRow         EQU 16  ; chosen neighbor row
DEF wPFAlgoForce    EQU 17  ; saved from sProcForestAlgoForce (read while SRAM open)
DEF wPFPassCount    EQU 18  ; braid pass: passage count for current cell
DEF wPFBraidCol     EQU 19  ; braid pass: column counter (0-8)
DEF wPFHuntRow      EQU 19  ; reuses wPFBraidCol (braid/ball passes set it before
                            ; use, after the maze): PFHuntAndKill's first row that
                            ; may still hold an unvisited cell
DEF wPFBallIdx      EQU 20  ; PFScanForBall Phase 2: current ball index (0-3)
; PFScanForBall Phase 2 scratch — all alias offsets confirmed UNTOUCHED by
; PFScanWallPassOnly during Phase 1's per-cell scan (verified: that function
; only reads/writes wPFCellCol/Row, wPFCurX/Y, wPFPassCount), so reusing them
; here is safe with no risk of Phase-1/Phase-2 collision within a single call.
DEF wPFCandCount    EQU 5   ; reuses wPFRunStart (Sidewinder-only, dead by now)
DEF wPFSpaceRetry   EQU 6   ; reuses wPFCellI (BinaryTree-only)
DEF wPFItemRetry    EQU 7   ; reuses wPFStackPtr (Backtracker-only)
DEF wPFAcceptedXY   EQU 10  ; 8 contiguous bytes (10-17): 4x(blockX,blockY) for
                            ; balls accepted so far, reuses wPFNeighborCnt/
                            ; Neighbors/NCol/NRow/AlgoForce (all dead by Phase 2)
DEF wPFItemTemp     EQU 21  ; 4 bytes (21-24): rolled item IDs before dedup-write
; PFScanForBall Phase 1: the boss's own cell, packed (col | row<<4), or $FF when
; the boss stands somewhere that is not a cell centre at all (east exit - see
; PFRollExitIndex). Aliases wPFRoomCount, which is dead here: it only has to
; survive from PFPlaceRooms to PFConnectRooms, both INSIDE
; PFGenerateRoomsDungeon, which has already returned by the time .algosDone
; calls PFScanForBall.
DEF wPFBossCell     EQU 25

; --- Rooms/Dungeon scratch (sProcForestAlgoForce=5) ---
; col/row/w/h alias the Sidewinder/BinaryTree/Backtracker-only offsets
; (4,5,6,7): always dead during the Rooms path since PFHuntAndKill is the
; only maze engine used here and it never touches offsets 4-7.
DEF wPFRoomCol      EQU 4   ; candidate/current room top-left col (0-8)
DEF wPFRoomRow      EQU 5   ; candidate/current room top-left row (0-8)
DEF wPFRoomW        EQU 6   ; candidate/current room width in cells (2-3)
DEF wPFRoomH        EQU 7   ; candidate/current room height in cells (2-3)
; New offsets (25-29, previously unused).
DEF wPFRoomCount    EQU 25  ; accepted room count. MUST survive the
                            ; PFHuntAndKill call between PFPlaceRooms and
                            ; PFConnectRooms — do not alias this one.
DEF wPFRoomTries    EQU 26  ; PFPlaceRooms: candidate-attempt counter (0-7)
DEF wPFRoomIdx      EQU 27  ; PFConnectRooms: room loop index (0..count-1)
DEF wPFScanColLo    EQU 27  ; alias: PFPlaceRooms overlap-scan col lower
                            ; bound (dead before PFConnectRooms starts)
DEF wPFDoorCount    EQU 28  ; PFConnectRooms: doorways carved for the
                            ; current room (capped at 2)
DEF wPFScanColHi    EQU 28  ; alias: PFPlaceRooms overlap-scan col upper
                            ; bound / carve-loop column count (dead before
                            ; PFConnectRooms starts)
DEF wPFSideBound    EQU 29  ; PFConnectRooms: current side's index upper
                            ; bound
DEF wPFScanRowHi    EQU 29  ; alias: PFPlaceRooms overlap-scan row upper
                            ; bound / carve-loop row count (dead before
                            ; PFConnectRooms starts)

; --- River scratch (sProcForestAlgoForce=6) ---
; 0 = vertical river (flows N-S, 2 wide in X), non-zero = horizontal (E-W, 2
; wide in Y). Read every step of the carve; aliases wPFPassCount (braid/scan
; only, dead during the carve which runs before any maze/braid pass).
DEF wPFRivDir       EQU 18

; --- wBuffer bounds ---
; wBuffer is 30 bytes (ram/wram.asm). This overlay is EXACTLY full: it uses
; offsets 0-29 inclusive, so there is no spare byte for a future DEF. Anything
; added past 29 spills out of the arena and into the next member of wBuffer's
; UNION (wEvoOldSpecies/wEvoNewSpecies/wEvoMonTileOffset/wEvoCancelled), which
; assembles clean and corrupts at runtime - the exact failure mode the
; PFScanWall/PFBinaryTree bugs hit. Every new DEF added above needs a line
; here too, at least for the offset it lands on.
ASSERT wPFRoomCount      < 30, "forest wBuffer overlay overflows the 30-byte arena"
ASSERT wPFRoomTries      < 30, "forest wBuffer overlay overflows the 30-byte arena"
ASSERT wPFRoomIdx        < 30, "forest wBuffer overlay overflows the 30-byte arena"
ASSERT wPFDoorCount      < 30, "forest wBuffer overlay overflows the 30-byte arena"
ASSERT wPFSideBound      < 30, "forest wBuffer overlay overflows the 30-byte arena"
ASSERT wPFAcceptedXY + 8 <= 30, "wPFAcceptedXY (8 bytes) runs past wBuffer"
ASSERT wPFItemTemp + 4   <= 30, "wPFItemTemp (4 bytes) runs past wBuffer"
ASSERT wPFNeighbors + 4  <= 30, "wPFNeighbors (4 bytes) runs past wBuffer"

; ============================================================
; PFRowOffsetTable
; Byte offset for each row in the 20-row logical map space.
; Duplicated from PCRowOffsetTable — cross-bank call is a known
; silent landmine (see cross_bank_calls project note).
; ============================================================
PFRowOffsetTable:
    FOR pf_row, PF_SIZE
    dw pf_row * PF_STRIDE
    ENDR

; ============================================================
; PFWriteBlock
; INPUT: a = block ID; [wBuffer+wPFCurX/Y] = logical coords (0-19)
; Writes block a to the forest staging target (SRAM or wOverworldMap).
; ============================================================
PFWriteBlock:
    push af
    push bc         ; preserve B (Sidewinder uses B as column loop counter)
    ld a, [wBuffer + wPFTargetBaseLo]
    ld l, a
    ld a, [wBuffer + wPFTargetBaseHi]
    ld h, a
    push hl
    ld a, [wBuffer + wPFCurY]
    add a, a
    ld c, a
    ld b, 0
    ld hl, PFRowOffsetTable
    add hl, bc
    ld a, [hli]
    ld e, a
    ld a, [hl]
    ld d, a
    pop hl
    add hl, de
    ld a, [wBuffer + wPFCurX]
    add a, l
    ld l, a
    jr nc, .noCarry
    inc h
.noCarry
    pop bc          ; push order was af,bc,hl — pop hl above, then bc, then af
    pop af          ; A = original block ID
    ld [hl], a
    ret

; ============================================================
; PFReadBlock
; INPUT: [wBuffer+wPFCurX/Y] = logical coords. OUTPUT: a = block value.
; Preserves BC.
; ============================================================
PFReadBlock:
    push bc
    ld a, [wBuffer + wPFTargetBaseLo]
    ld l, a
    ld a, [wBuffer + wPFTargetBaseHi]
    ld h, a
    push hl
    ld a, [wBuffer + wPFCurY]
    add a, a
    ld c, a
    ld b, 0
    ld hl, PFRowOffsetTable
    add hl, bc
    ld a, [hli]
    ld e, a
    ld a, [hl]
    ld d, a
    pop hl
    add hl, de
    ld a, [wBuffer + wPFCurX]
    add a, l
    ld l, a
    jr nc, .noCarry
    inc h
.noCarry
    ld a, [hl]
    pop bc
    ret

; ============================================================
; PFPickFloor
; OUTPUT: a = random floor block: 75% chance of tile 1 (path/grass base),
; 25% chance of a random pick from PFFloorAltTable (visual variety tiles).
; ============================================================
PFPickFloor:
    ld c, 4
    call Rangerandom        ; a = 0..3
    and a
    jr nz, .floor1          ; 3/4 (75%): plain floor
    ld c, PFFloorAltCount
    call Rangerandom        ; a = 0..PFFloorAltCount-1
    ld hl, PFFloorAltTable
    ld e, a
    ld d, 0
    add hl, de
    ld a, [hl]
    ret
.floor1
    ld a, 1
    ret

PFFloorAltTable:
    db 41, 27, $20, $22, $23, $24, $25
DEF PFFloorAltCount EQU 7

; ============================================================
; PFSidewinder
; Carves a perfect maze into the staging buffer using the Sidewinder
; algorithm over the 9x9 cell grid.
;
; Top row (j=0): all cells carved, all east walls carved → full corridor.
; Other rows (j=1..8): for each cell, 50% extend east OR close run.
;   Close run: pick random k in [run_start..i], carve north wall above k.
;
; Every cell (i,j) gets floor at block (2i+1, 2j+1).
; East walls carved at block (2i+2, 2j+1).
; North walls carved at block (2k+1, 2j).
; ============================================================
PFSidewinder:
    xor a
    ld [wBuffer + wPFRowJ], a       ; j = 0

.rowLoop
    xor a
    ld [wBuffer + wPFRunStart], a   ; run_start = 0
    ld b, 0                         ; b = i (column counter)

.colLoop
    ; --- Carve cell (i, j): floor at block (2i+1, 2j+1) ---
    ld a, b                         ; i
    add a, a                        ; 2i
    inc a                           ; 2i+1
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFRowJ]       ; j
    add a, a                        ; 2j
    inc a                           ; 2j+1
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock

    ; --- Decide: extend east or close run? ---
    ld a, [wBuffer + wPFRowJ]
    and a
    jr z, .topRowCol                ; j == 0: always extend east

    ; j > 0: force close on last col, else 50% coin flip
    ld a, b
    cp PF_CELL_W - 1                ; i == 8?
    jr z, .closeRun
    call Random                     ; 0-255
    and $01                         ; bit 0: 0=close, 1=extend
    jr z, .closeRun

.extendEast
    ; Carve east wall between (i,j) and (i+1,j): block at (2i+2, 2j+1)
    ld a, b                         ; i
    add a, a                        ; 2i
    add a, 2                        ; 2i+2
    ld [wBuffer + wPFCurX], a
    ; wPFCurY already holds 2j+1
    call PFPickFloor
    call PFWriteBlock
    jr .nextCol

.topRowCol
    ; Top row: always extend east (until last column)
    ld a, b
    cp PF_CELL_W - 1
    jr z, .nextCol
    ld a, b
    add a, a
    add a, 2                        ; 2i+2
    ld [wBuffer + wPFCurX], a
    ; wPFCurY already holds 2*0+1 = 1
    call PFPickFloor
    call PFWriteBlock
    jr .nextCol

.closeRun
    ; k = run_start + Rangerandom(i - run_start + 1)
    ; range = i - run_start + 1
    ld a, [wBuffer + wPFRunStart]   ; a = run_start
    ld d, a                         ; d = run_start (may be clobbered by Rangerandom's Multiply)
    ld a, b                         ; a = i (B preserved across Rangerandom via push bc)
    sub d                           ; a = i - run_start
    inc a                           ; a = range
    ld c, a                         ; c = range (Rangerandom input)
    call Rangerandom                ; a = 0..range-1; BC restored (push bc/pop bc)
    ; After call: b = i (restored), a = random offset, d = POSSIBLY CLOBBERED
    ld e, a                         ; e = random offset
    ld a, [wBuffer + wPFRunStart]   ; re-read run_start (d may be stale)
    add a, e                        ; k = run_start + offset
    ; Carve north wall at (k, j): block (2k+1, 2j)
    add a, a                        ; 2k
    inc a                           ; 2k+1
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFRowJ]       ; j
    add a, a                        ; 2j (wall is BETWEEN cell j and cell j-1)
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock
    ; run_start = i + 1
    ld a, b                         ; b = i (preserved by Rangerandom)
    inc a
    ld [wBuffer + wPFRunStart], a

.nextCol
    inc b                           ; i++
    ld a, b
    cp PF_CELL_W                    ; done all 9 cols?
    jr nz, .colLoop

    ld a, [wBuffer + wPFRowJ]
    inc a                           ; j++
    ld [wBuffer + wPFRowJ], a
    cp PF_CELL_H
    jp nz, .rowLoop

    ret


; ============================================================
; PFBinaryTree
; For each cell (col,row) in row-major order: carve cell, then randomly
; carve North wall (if row>0) OR East wall (if col<8). Top row always
; East-only; right column always North-only. Guarantees connectivity.
; ============================================================
PFBinaryTree:
    xor a
    ld [wBuffer + wPFCellI], a

.btCellLoop
    ld a, [wBuffer + wPFCellI]
    cp 81
    jp nc, .btDone

    ; Divide cell index by 9: col = i%9, row = i/9
    ld b, a
    ld c, 0
.btDiv
    sub 9
    jr c, .btDivDone
    inc c
    jr .btDiv
.btDivDone
    ; BUG FIX: the loop does `sub 9` THEN checks carry, so on the final
    ; (carrying) iteration it over-subtracts by 9 — a holds remainder-9
    ; (wrapped), NOT the remainder. Add 9 back to recover col = i%9.
    ; Without this, cell 0 gave col=$F7 (247), scattering floor writes to
    ; garbage map cells → BinaryTree crash / "items in odd spaces".
    ; c (quotient/row) is correct as-is (inc c is skipped on the carrying pass).
    add a, 9
    ; a = col (i%9), c = row (i/9)
    ld d, a     ; d = col
    ld e, c     ; e = row

    ; Carve cell at block (2*col+1, 2*row+1)
    ld a, d
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, e
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock   ; D,E clobbered — reload after

    ld a, [wBuffer + wPFCellI]
    ld b, a
    ld c, 0
.btDiv2
    sub 9
    jr c, .btDiv2Done
    inc c
    jr .btDiv2
.btDiv2Done
    add a, 9    ; same over-subtraction fix as .btDivDone above (recover i%9)
    ld d, a     ; d = col
    ld e, c     ; e = row

    ; Determine which walls we can carve
    ld a, e
    and a           ; row == 0?
    jr z, .btOnlyEast
    ld a, d
    cp 8            ; col == 8?
    jr z, .btOnlyNorth
    ; Both possible: flip coin
    call Random
    and 1
    jr z, .btDoNorth

.btDoEast
    ; East wall at (2*col+2, 2*row+1)
    ld a, d
    add a, a
    add a, 2
    ld [wBuffer + wPFCurX], a
    ld a, e
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock
    jr .btNext

.btOnlyNorth
.btDoNorth
    ; North wall at (2*col+1, 2*row)
    ld a, d
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, e
    add a, a
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock
    jr .btNext

.btOnlyEast
    ld a, d
    cp 8
    jr z, .btNext   ; top-right corner: no wall to carve
    ld a, d
    add a, a
    add a, 2
    ld [wBuffer + wPFCurX], a
    ld a, 1         ; row=0 → 2*0+1=1
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock

.btNext
    ld a, [wBuffer + wPFCellI]
    inc a
    ld [wBuffer + wPFCellI], a
    jp .btCellLoop

.btDone
    ret

; ============================================================
; PFCheckUnvisited
; INPUT: B=neighbor row (0-8), C=neighbor col (0-8).
; If cell (C,B) is unvisited (still PF_TREE), appends packed (C|B<<4)
; to wBuffer+wPFNeighbors list and increments wPFNeighborCnt.
; Preserves B, C.
; ============================================================
PFCheckUnvisited:
    ; River guard: never offer a neighbor whose connecting wall is a river
    ; block — that would carve a crossing through the (uncrossable) river.
    ; Wall between current cell (wPFCellCol/Row) and neighbor (C,B) is block
    ; (curCol+C+1, curRow+B+1). Harmless in non-river modes: no block is
    ; PF_RIVER_BODY there, so this never rejects. PFReadBlock preserves BC.
    ld a, [wBuffer + wPFCellCol]
    add a, c
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFCellRow]
    add a, b
    inc a
    ld [wBuffer + wPFCurY], a
    call PFReadBlock
    cp PF_RIVER_BODY
    ret z                   ; wall is river — reject this neighbor
    ; Set block coords: (2*C+1, 2*B+1)
    ld a, c
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, b
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    call PFReadBlock        ; A = block; BC preserved
    cp PF_TREE
    ret nz                  ; already visited
    ; Append packed neighbor: C | (B<<4)
    ld a, [wBuffer + wPFNeighborCnt]
    ld e, a
    inc a
    ld [wBuffer + wPFNeighborCnt], a
    ld a, b
    swap a              ; B (row) into high nibble
    or c                ; OR with col (low nibble)
    ld d, 0
    ld hl, wBuffer + wPFNeighbors
    add hl, de
    ld [hl], a
    ret

; ============================================================
; PFCarveToNeighbor
; Pick random entry from wPFNeighbors list, carve the wall between
; current cell (wPFCellCol/Row) and neighbor, carve neighbor cell.
; Updates wPFCellCol/Row to the neighbor.
; Requires: wPFNeighborCnt > 0.
; ============================================================
PFCarveToNeighbor:
    ld a, [wBuffer + wPFNeighborCnt]
    ld c, a
    call Rangerandom        ; a = 0..count-1
    ld e, a
    ld d, 0
    ld hl, wBuffer + wPFNeighbors
    add hl, de
    ld a, [hl]              ; packed neighbor
    ld b, a
    and $0F
    ld [wBuffer + wPFNCol], a
    ld a, b
    swap a
    and $0F
    ld [wBuffer + wPFNRow], a

    ; Carve wall block: coords = (curCol+nCol+1, curRow+nRow+1)
    ld a, [wBuffer + wPFCellCol]
    ld b, a
    ld a, [wBuffer + wPFNCol]
    add a, b
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFCellRow]
    ld b, a
    ld a, [wBuffer + wPFNRow]
    add a, b
    inc a
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock

    ; Carve neighbor cell: (2*nCol+1, 2*nRow+1)
    ld a, [wBuffer + wPFNCol]
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFNRow]
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock

    ; Advance current cell
    ld a, [wBuffer + wPFNCol]
    ld [wBuffer + wPFCellCol], a
    ld a, [wBuffer + wPFNRow]
    ld [wBuffer + wPFCellRow], a
    ret

; ============================================================
; PFBacktracker
; Iterative recursive backtracker. Stack at sProcForestGenScratch (SRAM —
; NEVER wOverworldMap; that's the live map's border padding and corrupting it
; caused trainer-! on pokeballs and hardware/emulator crashes). SRAM must
; already be open (RAMG_SRAM_ENABLE, bank 0) when this is called.
; Each stack entry: packed (col | row<<4). Visited = block != PF_TREE.
; ============================================================
PFBacktracker:
    ; Push entrance cell (col=4, row=8) → packed 0x84
    xor a
    ld [wBuffer + wPFStackPtr], a
    ld a, (4 | (8 << 4))
    ld hl, sProcForestGenScratch
    ld [hl], a
    ld a, 1
    ld [wBuffer + wPFStackPtr], a

    ; Carve entrance cell at block (9, 17)
    ld a, 9
    ld [wBuffer + wPFCurX], a
    ld a, 17
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock

.bkLoop
    ld a, [wBuffer + wPFStackPtr]
    and a
    ret z

    ; Peek top: sProcForestGenScratch[sp-1]
    dec a
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, [hl]
    ld b, a
    and $0F
    ld [wBuffer + wPFCellCol], a
    ld a, b
    swap a
    and $0F
    ld [wBuffer + wPFCellRow], a

    ; Find unvisited neighbors
    xor a
    ld [wBuffer + wPFNeighborCnt], a
    ld a, [wBuffer + wPFCellRow]
    ld b, a
    ld a, [wBuffer + wPFCellCol]
    ld c, a

    ld a, b
    and a
    jr z, .bkSkipN
    dec b
    call PFCheckUnvisited
    inc b
.bkSkipN
    ld a, b
    cp 8
    jr nc, .bkSkipS
    inc b
    call PFCheckUnvisited
    dec b
.bkSkipS
    ld a, c
    and a
    jr z, .bkSkipW
    dec c
    call PFCheckUnvisited
    inc c
.bkSkipW
    ld a, c
    cp 8
    jr nc, .bkSkipE
    inc c
    call PFCheckUnvisited
    dec c
.bkSkipE

    ld a, [wBuffer + wPFNeighborCnt]
    and a
    jr z, .bkPop

    ; Carve to random neighbor (updates wPFCellCol/Row)
    call PFCarveToNeighbor

    ; Push new cell to stack
    ld a, [wBuffer + wPFStackPtr]
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, [wBuffer + wPFCellRow]
    swap a
    ld b, a
    ld a, [wBuffer + wPFCellCol]
    or b
    ld [hl], a
    ld a, [wBuffer + wPFStackPtr]
    inc a
    ld [wBuffer + wPFStackPtr], a
    jp .bkLoop

.bkPop
    ld a, [wBuffer + wPFStackPtr]
    dec a
    ld [wBuffer + wPFStackPtr], a
    jp .bkLoop

; ============================================================
; PFHuntAndKill
; Walk randomly from entrance, carving unvisited neighbors.
; When stuck: scan all cells for a visited cell that has at least
; one unvisited neighbor, connect to it, resume walk.
; No stack needed. Visited = block != PF_TREE.
; ============================================================
PFHuntAndKill:
    xor a
    ld [wBuffer + wPFHuntRow], a
    ld a, 4
    ld [wBuffer + wPFCellCol], a
    ld a, 8
    ld [wBuffer + wPFCellRow], a
    ld a, 9
    ld [wBuffer + wPFCurX], a
    ld a, 17
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock

.hkWalk
    xor a
    ld [wBuffer + wPFNeighborCnt], a
    ld a, [wBuffer + wPFCellRow]
    ld b, a
    ld a, [wBuffer + wPFCellCol]
    ld c, a
    ld a, b
    and a
    jr z, .hkSkipN
    dec b
    call PFCheckUnvisited
    inc b
.hkSkipN
    ld a, b
    cp 8
    jr nc, .hkSkipS
    inc b
    call PFCheckUnvisited
    dec b
.hkSkipS
    ld a, c
    and a
    jr z, .hkSkipW
    dec c
    call PFCheckUnvisited
    inc c
.hkSkipW
    ld a, c
    cp 8
    jr nc, .hkSkipE
    inc c
    call PFCheckUnvisited
    dec c
.hkSkipE
    ld a, [wBuffer + wPFNeighborCnt]
    and a
    jr z, .hkHunt
    call PFCarveToNeighbor
    jp .hkWalk

.hkHunt
    ; Scan row-major for a visited cell with an unvisited neighbor, starting
    ; at the row above the first one that still holds an unvisited cell
    ; (2026-11-03, PROCEDURAL_REVIEW item 6). Every row above that is fully
    ; visited, so no cell there can border an unvisited one; the order is
    ; unchanged, so the hunt finds the same cell it always did. It used to
    ; rescan from row 0 after every dead end (19-25 frames per forest).
    call PFHuntAdvanceRow
    ld a, [wBuffer + wPFHuntRow]
    and a
    jr z, .hkHuntStart
    dec a
.hkHuntStart
    ld [wBuffer + wPFCellRow], a
.hkHuntRow
    xor a
    ld [wBuffer + wPFCellCol], a
.hkHuntCol
    ; Check if visited
    ld a, [wBuffer + wPFCellCol]
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFCellRow]
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    call PFReadBlock
    cp PF_TREE
    jr z, .hkHuntNext   ; unvisited: skip

    ; Check its neighbors
    xor a
    ld [wBuffer + wPFNeighborCnt], a
    ld a, [wBuffer + wPFCellRow]
    ld b, a
    ld a, [wBuffer + wPFCellCol]
    ld c, a
    ld a, b
    and a
    jr z, .hkHSkipN
    dec b
    call PFCheckUnvisited
    inc b
.hkHSkipN
    ld a, b
    cp 8
    jr nc, .hkHSkipS
    inc b
    call PFCheckUnvisited
    dec b
.hkHSkipS
    ld a, c
    and a
    jr z, .hkHSkipW
    dec c
    call PFCheckUnvisited
    inc c
.hkHSkipW
    ld a, c
    cp 8
    jr nc, .hkHSkipE
    inc c
    call PFCheckUnvisited
    dec c
.hkHSkipE
    ld a, [wBuffer + wPFNeighborCnt]
    and a
    jr nz, .hkHuntFound

.hkHuntNext
    ld a, [wBuffer + wPFCellCol]
    inc a
    ld [wBuffer + wPFCellCol], a
    cp 9
    jr c, .hkHuntCol
    ld a, [wBuffer + wPFCellRow]
    inc a
    ld [wBuffer + wPFCellRow], a
    cp 9
    jr c, .hkHuntRow
    ret                     ; all done

.hkHuntFound
    call PFCarveToNeighbor
    jp .hkWalk

; Moves wPFHuntRow past every row whose 9 cells are all visited (not PF_TREE,
; the hunt's own unvisited test). Monotonic: a visited cell never reverts.
; Clobbers a/c/de/hl and wPFCurX/Y.
PFHuntAdvanceRow:
    ld a, [wBuffer + wPFHuntRow]
    cp PF_CELL_H
    ret nc
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    ld c, 0
.col
    ld a, c
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    call PFReadBlock                ; keeps bc
    cp PF_TREE
    ret z                           ; this row still holds an unvisited cell
    inc c
    ld a, c
    cp PF_CELL_W
    jr c, .col
    ld a, [wBuffer + wPFHuntRow]
    inc a
    ld [wBuffer + wPFHuntRow], a
    jr PFHuntAdvanceRow

; ============================================================
; PFPlaceRooms
; Places up to 8 candidate rectangular rooms (2-3 cells per side) into
; the all-tree map BEFORE PFHuntAndKill runs. Accepted rooms are stored
; as (col,row,w,h) — 4 bytes each — in sProcForestGenScratch (up to 8
; rooms = 32 bytes), with the count in wBuffer+wPFRoomCount.
; PFHuntAndKill later reads carved room cells as "visited" (block !=
; PF_TREE) and fills every remaining cell with corridor around them.
; ============================================================
PFPlaceRooms:
    xor a
    ld [wBuffer + wPFRoomCount], a
    ld [wBuffer + wPFRoomTries], a

.prTryLoop
    ld a, [wBuffer + wPFRoomTries]
    cp 8
    ret nc                          ; tried 8 candidates — done

    ; --- Roll a candidate: col,row in 0-8; w,h in 2-3 ---
    ld c, PF_CELL_W
    call Rangerandom                ; a = 0..8
    ld [wBuffer + wPFRoomCol], a
    ld c, PF_CELL_H
    call Rangerandom
    ld [wBuffer + wPFRoomRow], a
    ld c, 2
    call Rangerandom                ; a = 0..1
    add a, 2                        ; 2 or 3
    ld [wBuffer + wPFRoomW], a
    ld c, 2
    call Rangerandom
    add a, 2
    ld [wBuffer + wPFRoomH], a

    ; --- Clip: col+w > 9 or row+h > 9 -> reject ---
    ld a, [wBuffer + wPFRoomCol]
    ld b, a
    ld a, [wBuffer + wPFRoomW]
    add a, b                        ; col+w
    cp PF_CELL_W + 1
    jp nc, .prNextTry                ; col+w > 9
    ld a, [wBuffer + wPFRoomRow]
    ld b, a
    ld a, [wBuffer + wPFRoomH]
    add a, b                        ; row+h
    cp PF_CELL_H + 1
    jp nc, .prNextTry                ; row+h > 9

    ; --- Overlap check: scan cell centres of the rect expanded by a
    ; 1-cell margin (clamped to the grid); reject if any is already floor.
    ld a, [wBuffer + wPFRoomCol]
    and a
    jr z, .prColLoZero
    dec a
    jr .prColLoDone
.prColLoZero
    xor a
.prColLoDone
    ld [wBuffer + wPFScanColLo], a

    ld a, [wBuffer + wPFRoomCol]
    ld b, a
    ld a, [wBuffer + wPFRoomW]
    add a, b                        ; col+w
    cp PF_CELL_W
    jr c, .prColHiDone
    ld a, PF_CELL_W - 1
.prColHiDone
    ld [wBuffer + wPFScanColHi], a

    ld a, [wBuffer + wPFRoomRow]
    and a
    jr z, .prRowLoZero
    dec a
    jr .prRowLoDone
.prRowLoZero
    xor a
.prRowLoDone
    ld b, a                          ; b = scan row iterator, init to rowLo

    ld a, [wBuffer + wPFRoomRow]
    ld c, a
    ld a, [wBuffer + wPFRoomH]
    add a, c                        ; row+h
    cp PF_CELL_H
    jr c, .prRowHiDone
    ld a, PF_CELL_H - 1
.prRowHiDone
    push af                         ; stash rowHi across the scan (b is live)
.prScanRowLoop
    pop af
    push af
    ld c, a                          ; c = rowHi, reloaded each row pass
    ld a, [wBuffer + wPFScanColLo]
    ld d, a                          ; d = colLo (reloaded each row pass)
    ld e, d                          ; e = current scan col iterator

.prScanColLoop
    ld a, e
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, b
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    push bc
    push de
    call PFReadBlock                 ; A = block; BC/DE clobbered internally
                                      ; but we saved our own copies above
    pop de
    pop bc
    cp PF_TREE
    jp nz, .prRejectPopAF             ; already floor -> overlap, reject

    ld a, [wBuffer + wPFScanColHi]
    cp e
    jr z, .prScanColDone
    inc e
    jr .prScanColLoop
.prScanColDone
    ld a, c                          ; rowHi
    cp b
    jr z, .prScanRowDone
    inc b
    jr .prScanRowLoop
.prScanRowDone
    pop af                          ; discard stashed rowHi

    ; --- Accepted: carve the whole room block span to floor ---
    ; Block X range: 2*col+1 .. 2*(col+w-1)+1 ; block Y range likewise.
    ld a, [wBuffer + wPFRoomW]
    add a, a
    dec a
    ld [wBuffer + wPFScanColHi], a   ; colCount = 2*w-1 (overlap scan is over)
    ld a, [wBuffer + wPFRoomH]
    add a, a
    dec a
    ld [wBuffer + wPFScanRowHi], a   ; rowCount = 2*h-1

    ld a, [wBuffer + wPFRoomRow]
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a        ; starting blockY = 2*row+1

.prCarveRowLoop
    ld a, [wBuffer + wPFRoomCol]
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a        ; starting blockX = 2*col+1

    ld a, [wBuffer + wPFScanColHi]   ; colCount
    ld b, a                          ; b = inner col counter (survives
                                     ; PFPickFloor/PFWriteBlock — both
                                     ; preserve B, matching existing usage
                                     ; elsewhere in this file)
.prCarveColLoop
    call PFPickFloor
    call PFWriteBlock
    ld a, [wBuffer + wPFCurX]
    inc a
    ld [wBuffer + wPFCurX], a
    dec b
    jr nz, .prCarveColLoop

    ld a, [wBuffer + wPFCurY]
    inc a
    ld [wBuffer + wPFCurY], a
    ld a, [wBuffer + wPFScanRowHi]
    dec a
    ld [wBuffer + wPFScanRowHi], a
    jr nz, .prCarveRowLoop

    ; --- Append accepted room to sProcForestGenScratch[count*4..+3] ---
    ld a, [wBuffer + wPFRoomCount]
    add a, a
    add a, a                        ; a = count*4
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, [wBuffer + wPFRoomCol]
    ld [hli], a
    ld a, [wBuffer + wPFRoomRow]
    ld [hli], a
    ld a, [wBuffer + wPFRoomW]
    ld [hli], a
    ld a, [wBuffer + wPFRoomH]
    ld [hl], a

    ld a, [wBuffer + wPFRoomCount]
    inc a
    ld [wBuffer + wPFRoomCount], a
    jr .prNextTry

.prRejectPopAF
    pop af                          ; discard stashed rowHi from the scan

.prNextTry
    ld a, [wBuffer + wPFRoomTries]
    inc a
    ld [wBuffer + wPFRoomTries], a
    jp .prTryLoop

; ============================================================
; PFConnectRooms
; For each room stored by PFPlaceRooms, carves 1-2 doorways through the
; wall between the room and a bordering corridor cell. Scans each of
; the room's 4 sides independently (a side only exists if that edge
; isn't on the grid boundary). Guaranteed to find >=1 candidate per
; room because PFHuntAndKill fills every non-room cell with corridor,
; and it never carves a wall bordering an already-visited (room) cell.
; ============================================================
PFConnectRooms:
    xor a
    ld [wBuffer + wPFRoomIdx], a

.pcrRoomLoop
    ld a, [wBuffer + wPFRoomIdx]
    ld hl, wBuffer + wPFRoomCount
    cp [hl]
    ret nc                          ; idx >= count -> done

    ; Load room i's col,row,w,h
    ld a, [wBuffer + wPFRoomIdx]
    add a, a
    add a, a                        ; idx*4
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, [hli]
    ld [wBuffer + wPFRoomCol], a
    ld a, [hli]
    ld [wBuffer + wPFRoomRow], a
    ld a, [hli]
    ld [wBuffer + wPFRoomW], a
    ld a, [hl]
    ld [wBuffer + wPFRoomH], a

    xor a
    ld [wBuffer + wPFDoorCount], a

    ; --- North side (row > 0) ---
    ld a, [wBuffer + wPFRoomRow]
    and a
    jr z, .pcrNoNorth
    ld a, [wBuffer + wPFDoorCount]
    cp 2
    jr nc, .pcrNoNorth

    ld a, [wBuffer + wPFRoomCol]
    ld b, a
    ld c, a
    ld a, [wBuffer + wPFRoomW]
    dec a
    add a, c
    ld [wBuffer + wPFSideBound], a   ; roomCol+w-1

.pcrNorthLoop
    ld a, b
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a        ; wall/outside X = 2*b+1
    ld a, [wBuffer + wPFRoomRow]
    add a, a
    ld [wBuffer + wPFCurY], a        ; wall Y = 2*roomRow
    call PFReadBlock
    cp PF_TREE
    jr nz, .pcrNorthNext

    ld a, [wBuffer + wPFCurY]
    dec a
    ld [wBuffer + wPFCurY], a        ; outside Y = wallY-1
    call PFReadBlock
    cp PF_TREE
    jr z, .pcrNorthNext

    ld a, [wBuffer + wPFCurY]
    inc a
    ld [wBuffer + wPFCurY], a        ; back to wall Y
    call PFPickFloor
    call PFWriteBlock
    ld a, [wBuffer + wPFDoorCount]
    inc a
    ld [wBuffer + wPFDoorCount], a
    cp 2
    jr nc, .pcrNoNorth

.pcrNorthNext
    ld a, [wBuffer + wPFSideBound]
    cp b
    jr z, .pcrNoNorth
    inc b
    jr .pcrNorthLoop
.pcrNoNorth

    ; --- South side (row+h < 9) ---
    ld a, [wBuffer + wPFRoomRow]
    ld c, a
    ld a, [wBuffer + wPFRoomH]
    add a, c                        ; roomRow+h
    cp PF_CELL_H
    jr nc, .pcrNoSouth
    ld a, [wBuffer + wPFDoorCount]
    cp 2
    jr nc, .pcrNoSouth

    ld a, [wBuffer + wPFRoomCol]
    ld b, a
    ld c, a
    ld a, [wBuffer + wPFRoomW]
    dec a
    add a, c
    ld [wBuffer + wPFSideBound], a   ; roomCol+w-1

.pcrSouthLoop
    ld a, b
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFRoomRow]
    ld c, a
    ld a, [wBuffer + wPFRoomH]
    add a, c
    add a, a
    ld [wBuffer + wPFCurY], a        ; wall Y = 2*(roomRow+h)
    call PFReadBlock
    cp PF_TREE
    jr nz, .pcrSouthNext

    ld a, [wBuffer + wPFCurY]
    inc a
    ld [wBuffer + wPFCurY], a        ; outside Y = wallY+1
    call PFReadBlock
    cp PF_TREE
    jr z, .pcrSouthNext

    ld a, [wBuffer + wPFCurY]
    dec a
    ld [wBuffer + wPFCurY], a
    call PFPickFloor
    call PFWriteBlock
    ld a, [wBuffer + wPFDoorCount]
    inc a
    ld [wBuffer + wPFDoorCount], a
    cp 2
    jr nc, .pcrNoSouth

.pcrSouthNext
    ld a, [wBuffer + wPFSideBound]
    cp b
    jr z, .pcrNoSouth
    inc b
    jr .pcrSouthLoop
.pcrNoSouth

    ; --- West side (col > 0) ---
    ld a, [wBuffer + wPFRoomCol]
    and a
    jr z, .pcrNoWest
    ld a, [wBuffer + wPFDoorCount]
    cp 2
    jr nc, .pcrNoWest

    ld a, [wBuffer + wPFRoomRow]
    ld b, a
    ld c, a
    ld a, [wBuffer + wPFRoomH]
    dec a
    add a, c
    ld [wBuffer + wPFSideBound], a   ; roomRow+h-1

.pcrWestLoop
    ld a, b
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a        ; wall/outside Y = 2*b+1
    ld a, [wBuffer + wPFRoomCol]
    add a, a
    ld [wBuffer + wPFCurX], a        ; wall X = 2*roomCol
    call PFReadBlock
    cp PF_TREE
    jr nz, .pcrWestNext

    ld a, [wBuffer + wPFCurX]
    dec a
    ld [wBuffer + wPFCurX], a        ; outside X = wallX-1
    call PFReadBlock
    cp PF_TREE
    jr z, .pcrWestNext

    ld a, [wBuffer + wPFCurX]
    inc a
    ld [wBuffer + wPFCurX], a
    call PFPickFloor
    call PFWriteBlock
    ld a, [wBuffer + wPFDoorCount]
    inc a
    ld [wBuffer + wPFDoorCount], a
    cp 2
    jr nc, .pcrNoWest

.pcrWestNext
    ld a, [wBuffer + wPFSideBound]
    cp b
    jr z, .pcrNoWest
    inc b
    jr .pcrWestLoop
.pcrNoWest

    ; --- East side (col+w < 9) ---
    ld a, [wBuffer + wPFRoomCol]
    ld c, a
    ld a, [wBuffer + wPFRoomW]
    add a, c                        ; roomCol+w
    cp PF_CELL_W
    jr nc, .pcrNoEast
    ld a, [wBuffer + wPFDoorCount]
    cp 2
    jr nc, .pcrNoEast

    ld a, [wBuffer + wPFRoomRow]
    ld b, a
    ld c, a
    ld a, [wBuffer + wPFRoomH]
    dec a
    add a, c
    ld [wBuffer + wPFSideBound], a   ; roomRow+h-1

.pcrEastLoop
    ld a, b
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a
    ld a, [wBuffer + wPFRoomCol]
    ld c, a
    ld a, [wBuffer + wPFRoomW]
    add a, c
    add a, a
    ld [wBuffer + wPFCurX], a        ; wall X = 2*(roomCol+w)
    call PFReadBlock
    cp PF_TREE
    jr nz, .pcrEastNext

    ld a, [wBuffer + wPFCurX]
    inc a
    ld [wBuffer + wPFCurX], a        ; outside X = wallX+1
    call PFReadBlock
    cp PF_TREE
    jr z, .pcrEastNext

    ld a, [wBuffer + wPFCurX]
    dec a
    ld [wBuffer + wPFCurX], a
    call PFPickFloor
    call PFWriteBlock
    ld a, [wBuffer + wPFDoorCount]
    inc a
    ld [wBuffer + wPFDoorCount], a
    cp 2
    jr nc, .pcrNoEast

.pcrEastNext
    ld a, [wBuffer + wPFSideBound]
    cp b
    jr z, .pcrNoEast
    inc b
    jr .pcrEastLoop
.pcrNoEast

    ld a, [wBuffer + wPFRoomIdx]
    inc a
    ld [wBuffer + wPFRoomIdx], a
    jp .pcrRoomLoop

; ============================================================
; PFGenerateRoomsDungeon
; Orchestrator for the Rooms/Dungeon layout (sProcForestAlgoForce=5):
; place rooms, run PFHuntAndKill to fill everything else with corridor,
; then guarantee every room is reachable via PFConnectRooms. Caller
; continues with the normal PFScanForBall/PFBraidPass/exit passes.
; ============================================================
PFGenerateRoomsDungeon:
    call PFPlaceRooms
    call PFHuntAndKill
    call PFConnectRooms
    ret

; ============================================================
; PFStampRiver
; Stamps PF_RIVER_BODY 2 blocks wide at (wPFCurX, wPFCurY): the width axis is
; perpendicular to flow (vertical river -> +1 in X; horizontal river -> +1 in
; Y). Restores wPFCurX/Y. PFWriteBlock preserves BC.
; ============================================================
PFStampRiver:
    ld a, PF_RIVER_BODY
    call PFWriteBlock                ; stamp (CurX, CurY)
    ld a, [wBuffer + wPFRivDir]
    and a
    jr nz, .horiz
    ; vertical: also stamp (CurX+1, CurY)
    ld a, [wBuffer + wPFCurX]
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, PF_RIVER_BODY
    call PFWriteBlock
    ld a, [wBuffer + wPFCurX]
    dec a
    ld [wBuffer + wPFCurX], a
    ret
.horiz
    ; horizontal: also stamp (CurX, CurY+1)
    ld a, [wBuffer + wPFCurY]
    inc a
    ld [wBuffer + wPFCurY], a
    ld a, PF_RIVER_BODY
    call PFWriteBlock
    ld a, [wBuffer + wPFCurY]
    dec a
    ld [wBuffer + wPFCurY], a
    ret

; ============================================================
; PFCarveRiver
; Wandering 2-wide vertical river across the maze interior, stamped as
; PF_RIVER_BODY. Starts at a random offset near the bottom (block Y=17) and
; biased-walks north: ~70% advance along Y, ~30% wobble one step on X. The
; entrance is at block X=9, so the river is clamped to stay entirely on ONE
; side of that column (rolled here, 0=left/1=right, saved to
; sProcForestRiverSide) and PFinalizeForest places the exit on the OPPOSITE
; side, keeping entrance and exit connected while the river walls off the
; far strip. Y is monotonic (only ever advances), so the walk always
; terminates.
; Runs FIRST, on the all-tree map, before the maze. No target-seeking
; machinery (leaner than the cave's PCCarveRiver, which is why nothing is
; ported here).
; ============================================================
PFCarveRiver:
    xor a
    ld [wBuffer + wPFRivDir], a      ; always vertical (PFStampRiver still
                                      ; stamps the +1-in-X second block)

    ld c, 2
    call Rangerandom                 ; 0 = left, 1 = right
    ld [sProcForestRiverSide], a
    and a
    jr nz, .rightStart

.leftStart
    ld a, 17
    ld [wBuffer + wPFCurY], a        ; start at bottom of interior
    ld c, 5
    call Rangerandom
    add a, 2                         ; start X = 2..6
    ld [wBuffer + wPFCurX], a
.leftLoop
    call PFStampRiver
    ld a, [wBuffer + wPFCurY]
    cp 2
    ret c                            ; reached top (Y<2) -> done
    ld c, 10
    call Rangerandom
    cp 7
    jr nc, .leftWobble
    ld a, [wBuffer + wPFCurY]
    dec a                            ; advance north
    ld [wBuffer + wPFCurY], a
    jr .leftLoop
.leftWobble
    ld c, 2
    call Rangerandom
    and a
    jr z, .leftXdec
    ld a, [wBuffer + wPFCurX]
    cp 7
    jr nc, .leftLoop                 ; clamp X<=7 (stays clear of entrance X=9)
    inc a
    ld [wBuffer + wPFCurX], a
    jr .leftLoop
.leftXdec
    ld a, [wBuffer + wPFCurX]
    cp 2
    jr c, .leftLoop                  ; clamp X>=1
    dec a
    ld [wBuffer + wPFCurX], a
    jr .leftLoop

.rightStart
    ld a, 17
    ld [wBuffer + wPFCurY], a        ; start at bottom of interior
    ld c, 6
    call Rangerandom
    add a, 10                        ; start X = 10..15
    ld [wBuffer + wPFCurX], a
.rightLoop
    call PFStampRiver
    ld a, [wBuffer + wPFCurY]
    cp 2
    ret c                            ; reached top (Y<2) -> done
    ld c, 10
    call Rangerandom
    cp 7
    jr nc, .rightWobble
    ld a, [wBuffer + wPFCurY]
    dec a                            ; advance north
    ld [wBuffer + wPFCurY], a
    jr .rightLoop
.rightWobble
    ld c, 2
    call Rangerandom
    and a
    jr z, .rightXdec
    ld a, [wBuffer + wPFCurX]
    cp 16
    jr nc, .rightLoop                ; clamp X<=16
    inc a
    ld [wBuffer + wPFCurX], a
    jr .rightLoop
.rightXdec
    ld a, [wBuffer + wPFCurX]
    cp 11
    jr c, .rightLoop                 ; clamp X>=10 (stays clear of entrance X=9)
    dec a
    ld [wBuffer + wPFCurX], a
    jr .rightLoop

; ============================================================
; PFGenerateRiverMaze (sProcForestAlgoForce=6)
; Stage 1: carve the river, then run HuntAndKill. The river-guard in
; PFCheckUnvisited keeps the maze from ever carving across the river, so the
; two banks fill independently (uncrossable, per design). Stage 2 will add
; PFAutotileRiver here to give the river its directional bank/corner blocks.
; ============================================================
PFGenerateRiverMaze:
    call PFCarveRiver
    call PFHuntAndKill
    ret

; ============================================================
; PFScanWall
; INPUT: B=neighbor row (0-8), C=neighbor col (0-8).
;        wPFCellCol/Row = current cell.
; If the wall between current cell and (C,B) is PF_TREE:
;   appends packed (C | B<<4) to wPFNeighbors, increments wPFNeighborCnt.
; If the wall is a passage (not PF_TREE):
;   increments wPFPassCount.
; Preserves B, C.
; ============================================================
PFScanWall:
    push bc
    ; wall coords = (curCol + nCol + 1, curRow + nRow + 1)
    ld a, [wBuffer + wPFCellCol]
    add a, c
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFCellRow]
    add a, b
    inc a
    ld [wBuffer + wPFCurY], a
    call PFReadBlock        ; A = wall block; BC restored via push/pop bc
    pop bc                  ; B=nRow, C=nCol restored
    cp PF_TREE
    jr z, .treeWall
    ; Passage exists — count it
    ld a, [wBuffer + wPFPassCount]
    inc a
    ld [wBuffer + wPFPassCount], a
    ret
.treeWall
    ; No passage — braidable neighbor, add to list
    ld a, b
    swap a                  ; row → high nibble
    or c                    ; | col → packed = col | (row<<4)
    push af                 ; stash packed value - d/e below need to hold the
                             ; neighbor COUNT (the array index), not this value
    ld a, [wBuffer + wPFNeighborCnt]
    ld e, a
    ld d, 0
    ld hl, wBuffer + wPFNeighbors
    add hl, de
    pop af
    ld [hl], a
    ld a, [wBuffer + wPFNeighborCnt]
    inc a
    ld [wBuffer + wPFNeighborCnt], a
    ret

; ============================================================
; PFScanWallPassOnly
; Lightweight variant of PFScanWall: only counts passages (does NOT
; populate the braidable-neighbor list). Used by PFScanForBall.
; INPUT: B=neighbor row (0-8), C=neighbor col (0-8).
;        wPFCellCol/Row = current cell.
; Preserves B, C.
; ============================================================
PFScanWallPassOnly:
    push bc
    ld a, [wBuffer + wPFCellCol]
    add a, c
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, [wBuffer + wPFCellRow]
    add a, b
    inc a
    ld [wBuffer + wPFCurY], a
    call PFReadBlock
    pop bc
    cp PF_TREE
    ret z                   ; tree wall = no passage
    ld a, [wBuffer + wPFPassCount]
    inc a
    ld [wBuffer + wPFPassCount], a
    ret

; ============================================================
; PFScanCellWalls
; Shared helper: scans all 4 walls of cell (wPFBraidCol, wPFRowJ),
; sets wPFCellCol/Row, resets wPFPassCount and wPFNeighborCnt,
; and calls PFScanWall for each direction.
; After return: wPFPassCount = passage count, wPFNeighborCnt/wPFNeighbors
; = braidable tree-wall neighbors.
; ============================================================
PFScanCellWalls:
    ld a, [wBuffer + wPFBraidCol]
    ld [wBuffer + wPFCellCol], a
    ld a, [wBuffer + wPFRowJ]
    ld [wBuffer + wPFCellRow], a
    xor a
    ld [wBuffer + wPFNeighborCnt], a
    ld [wBuffer + wPFPassCount], a
    ; North (j > 0): B=j-1, C=i
    ld a, [wBuffer + wPFRowJ]
    and a
    jr z, .scwNoN
    dec a
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    ld c, a
    call PFScanWall
.scwNoN
    ; South (j < 8): B=j+1, C=i
    ld a, [wBuffer + wPFRowJ]
    cp 8
    jr nc, .scwNoS
    inc a
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    ld c, a
    call PFScanWall
.scwNoS
    ; West (i > 0): B=j, C=i-1
    ld a, [wBuffer + wPFBraidCol]
    and a
    jr z, .scwNoW
    ld a, [wBuffer + wPFRowJ]
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    dec a
    ld c, a
    call PFScanWall
.scwNoW
    ; East (i < 8): B=j, C=i+1
    ld a, [wBuffer + wPFBraidCol]
    cp 8
    jr nc, .scwNoE
    ld a, [wBuffer + wPFRowJ]
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    inc a
    ld c, a
    call PFScanWall
.scwNoE
    ret

; ============================================================
; PFBraidPass
; Post-maze pass: carve extra passages through dead-end cells to
; create loops (hybrid braid). Dead end = exactly 1 passage.
; Braid rate controlled by the cp value (38 = ~15%, 0 = 100%).
; ============================================================
PFBraidPass:
    xor a
    ld [wBuffer + wPFRowJ], a

.bpRowLoop
    xor a
    ld [wBuffer + wPFBraidCol], a

.bpColLoop
    call PFScanCellWalls            ; sets pass/neighbor counts for this cell

    ld a, [wBuffer + wPFPassCount]
    cp 1
    jr nz, .bpNext
    ld a, [wBuffer + wPFNeighborCnt]
    and a
    jr z, .bpNext

    ; 100% braid rate for testing — restore "call Random / cp 38 / jr nc, .bpNext" for live 15%
    call PFCarveToNeighbor
    ; Restore wPFCellCol/Row (PFCarveToNeighbor advances them)
    ld a, [wBuffer + wPFBraidCol]
    ld [wBuffer + wPFCellCol], a
    ld a, [wBuffer + wPFRowJ]
    ld [wBuffer + wPFCellRow], a

.bpNext
    ld a, [wBuffer + wPFBraidCol]
    inc a
    ld [wBuffer + wPFBraidCol], a
    cp PF_CELL_W
    jp nz, .bpColLoop

    ld a, [wBuffer + wPFRowJ]
    inc a
    ld [wBuffer + wPFRowJ], a
    cp PF_CELL_H
    jp nz, .bpRowLoop
    ret

; ============================================================
; PFAbs
; Duplicate of cave's PCAbs (custom_functions/procedural_cave_gen.asm) —
; too tiny to justify a farcall. INPUT/OUTPUT: a = |a| (signed byte).
; ============================================================
PFAbs:
    bit 7, a
    ret z
    cpl
    inc a
    ret

; ============================================================
; PFScanForBall
; Places 4 pokeballs in distinct, well-spaced dead-end cells, mirroring
; cave's PCPlaceWildAreaItems (spacing + item-dedup with bounded retry).
; Adapted to the maze's sparse dead-end cells instead of cave's dense
; floor-block scan:
;   Phase 1: scan all 81 cells, collect up to PF_MAX_DEADENDS dead-end
;            (exactly 1 passage) cell coords into sProcForestGenScratch.
;   Phase 2: pick 4 candidates from that list, retrying (bounded budget)
;            on spacing failure (Chebyshev < PF_ITEM_MIN_DIST in CELL
;            units) or exact item-ID duplicate, exactly as cave does.
; Final ball block coords are copied to sProcForestGenScratch[0..7]
; (Y,X... no — X,Y interleaved, matching the bake step's existing read)
; so they SURVIVE the PFBraidPass call that follows (which never touches
; sProcForestGenScratch), and rolled items are written to wRogueItem/2/3/4.
; Must be called BEFORE PFBraidPass (braid removes dead ends, shrinking
; the candidate pool available here).
; ============================================================
; PFRollExitIndex
; Rolls the exit's index along whichever edge sProcForestExitEdge selects and
; stores it in sProcForestExitI. Split out of PFinalizeForest's exit block and
; hoisted to run BEFORE PFScanForBall, so the ball scan can see where the boss
; is going to stand.
;
; Why the roll moved but the exit BLOCK-WRITE did not: the write has to happen
; after PFBraidPass, which carves through walls and would otherwise erase the
; opening. The roll itself depends only on sProcForestExitEdge and
; sProcForestRiverSide, both fixed at preload, so it is free to move.
;
; The boss is placed one cell inward from the exit, at the exit's own row or
; column - so the exit index IS the boss's cell index, and a ball allowed to
; spawn there lands on exactly the boss's tile (north and west; the east boss
; sits on the block-18 connector, which is not a cell centre and so can never
; collide). That overlap was a real, RNG-dependent bug.
;
; SRAM is open for the whole first-visit path, so this writes straight through.
; Clobbers a/c; Rangerandom preserves de/hl.
; ============================================================
PFRollExitIndex:
    ld a, [sProcForestExitEdge]
    and a
    jr nz, .vertical

    ; North: the river variant (dormant/debug) forces the exit onto the half
    ; opposite the river so entrance and exit stay connected.
    ld a, [sProcForestRiverSide]
    cp $FF
    jr z, .unconstrained
    cp 1
    jr z, .riverRight
    ; river on the left -> exit on the right half: exitI = 4 + Rangerandom(5)
    ld c, 5
    call Rangerandom
    add a, 4
    jr .store
.riverRight
    ; river on the right -> exit on the left half: exitI = Rangerandom(4)
    ld c, 4
    call Rangerandom
    jr .store
.unconstrained
    ld c, PF_CELL_W
    call Rangerandom        ; a = 0..8
    jr .store
.vertical
    ; West/East: the roll picks a ROW (j) instead of a column.
    ld c, PF_CELL_H
    call Rangerandom        ; a = 0..8
.store
    ld [sProcForestExitI], a
    ret

; ============================================================
PFScanForBall:
    ; --- Phase 0: where is the boss going to stand? ---
    ; Packed as (col | row<<4) to match the candidate list's own encoding, so
    ; the Phase 1 filter below is a single byte compare. North: cell
    ; (exitI, 0). West: cell (0, exitJ). East: the boss stands on the block-18
    ; floor connector, which is not a cell centre, so no candidate can ever
    ; match - $FF is unreachable as a packed value (both nibbles are <= 8).
    ld a, [sProcForestExitEdge]
    cp 2
    jr z, .sfbBossNone
    and a                      ; flags from the EDGE; `ld a, [nn]` below
    ld a, [sProcForestExitI]   ; does not disturb them
    jr z, .sfbBossStore        ; north -> packed = exitI (row 0)
    swap a                     ; west  -> packed = exitJ<<4 (col 0)
    jr .sfbBossStore
.sfbBossNone
    ld a, $FF
.sfbBossStore
    ld [wBuffer + wPFBossCell], a

    ; --- Phase 1: collect dead-end candidates ---
    xor a
    ld [wBuffer + wPFCandCount], a
    ld [wBuffer + wPFRowJ], a

.sfbRow
    xor a
    ld [wBuffer + wPFBraidCol], a

.sfbCol
    ld a, [wBuffer + wPFBraidCol]
    ld [wBuffer + wPFCellCol], a
    ld a, [wBuffer + wPFRowJ]
    ld [wBuffer + wPFCellRow], a
    xor a
    ld [wBuffer + wPFPassCount], a

    ; Scan N/S/W/E passage counts (PFScanWallPassOnly only touches
    ; wPFCellCol/Row, wPFCurX/Y, wPFPassCount — confirmed safe alongside
    ; the wPFCandCount/SpaceRetry/ItemRetry/AcceptedXY aliases below)
    ld a, [wBuffer + wPFRowJ]
    and a
    jr z, .sfbNoN
    dec a
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    ld c, a
    call PFScanWallPassOnly
.sfbNoN
    ld a, [wBuffer + wPFRowJ]
    cp 8
    jr nc, .sfbNoS
    inc a
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    ld c, a
    call PFScanWallPassOnly
.sfbNoS
    ld a, [wBuffer + wPFBraidCol]
    and a
    jr z, .sfbNoW
    ld a, [wBuffer + wPFRowJ]
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    dec a
    ld c, a
    call PFScanWallPassOnly
.sfbNoW
    ld a, [wBuffer + wPFBraidCol]
    cp 8
    jr nc, .sfbNoE
    ld a, [wBuffer + wPFRowJ]
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    inc a
    ld c, a
    call PFScanWallPassOnly
.sfbNoE

    ld a, [wBuffer + wPFPassCount]
    cp 1
    jr nz, .sfbCollectNext     ; not a dead end
    call PFCellInClearing      ; Phase F: a clearing cell is not a dead end
    jr c, .sfbCollectNext      ; (its walls are the piece's art, not the maze's)

    ; Dead end — store if the candidate list still has room
    ld a, [wBuffer + wPFCandCount]
    cp PF_MAX_DEADENDS
    jr nc, .sfbCollectNext    ; list full — skip (mild bias, list is generous)
    ; Pack first, so the boss's cell can be rejected before it ever enters the
    ; candidate list. Filtering HERE rather than in Phase 2's spacing loop is
    ; deliberate: that loop's retry budget ends in "accept the last candidate
    ; anyway", which would have let the boss cell back in at low probability.
    ; A cell that is never collected can never be picked.
    ld a, [wBuffer + wPFRowJ]
    swap a
    ld b, a
    ld a, [wBuffer + wPFBraidCol]
    or b                       ; a = packed col | row<<4
    ld b, a                    ; b = packed candidate
    ld a, [wBuffer + wPFBossCell]
    cp b
    jr z, .sfbCollectNext      ; the boss stands here — never a ball cell
    ; The ENTRANCE cell, rejected here for the same reason and in the same
    ; place. Since 2026-09-17 the stage-event pair stands on the entrance
    ; BLOCK's two top quadrants while the player stands on its bottom-left,
    ; and a ball is placed on its block's top-LEFT quadrant - which is
    ; exactly slot 6's tile. Measured before the fix: 4 of 6 layouts put a
    ; ball there, which the generation contract catches as two objects on
    ; one cell. The entrance is a legitimate dead end - PFBacktracker
    ; starts there and the walk may never come back - so it has to be
    ; rejected by name rather than falling out of the dead-end test.
    ld a, (4 | (8 << 4))       ; the entrance cell, PFBacktracker's own literal
    cp b
    jr z, .sfbCollectNext
    ld a, [wBuffer + wPFCandCount]
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, b
    ld [hl], a                 ; packed col | row<<4
    ld a, [wBuffer + wPFCandCount]
    inc a
    ld [wBuffer + wPFCandCount], a

.sfbCollectNext
    ld a, [wBuffer + wPFBraidCol]
    inc a
    ld [wBuffer + wPFBraidCol], a
    cp PF_CELL_W
    jp nz, .sfbCol

    ld a, [wBuffer + wPFRowJ]
    inc a
    ld [wBuffer + wPFRowJ], a
    cp PF_CELL_H
    jp nz, .sfbRow

    ; --- Phase 2: pick 4 balls with spacing + item-dedup ---
    ld a, [wBuffer + wPFCandCount]
    and a
    jp z, .sfbAllFallback      ; no dead ends at all (very unlikely on an
                               ; 81-cell maze) — default every ball to entrance

    xor a
    ld [wBuffer + wPFBallIdx], a

.sfbPickBall
    ; Phase F: ball 0 is the clearing's, on its own block; balls 1-3 then keep
    ; their PF_ITEM_MIN_DIST spacing from it through the usual check.
    ld a, [wBuffer + wPFBallIdx]
    and a
    jr nz, .sfbNotClearingBall
    ld a, [PF_CLEAR_KEY]
    bit 7, a
    jr z, .sfbNotClearingBall
    ld a, [PF_CLEAR_BALLX]
    ld [wBuffer + wPFCurX], a
    ld a, [PF_CLEAR_BALLY]
    ld [wBuffer + wPFCurY], a
    jp .sfbAcceptPos
.sfbNotClearingBall
    ld a, 20
    ld [wBuffer + wPFSpaceRetry], a

.sfbSpaceRetry
    ; Pick a random candidate, decode to block (X,Y), stash in wPFCurX/Y.
    ld a, [wBuffer + wPFCandCount]
    ld c, a
    call Rangerandom           ; a = 0..candCount-1
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, [hl]                 ; packed col|row<<4
    ld b, a
    and $0F                    ; col
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a  ; candidate block X = 2*col+1
    ld a, b
    swap a
    and $0F                    ; row
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a  ; candidate block Y = 2*row+1

    ; Spacing check (Chebyshev, CELL units == /2 of block distance, but
    ; comparing raw block deltas against PF_ITEM_MIN_DIST in cell-equivalent
    ; block units is fine since dead-end cells are always odd block coords
    ; 2 apart at minimum anyway — PF_ITEM_MIN_DIST is tuned in cell units).
    ld a, [wBuffer + wPFBallIdx]
    and a
    jr z, .sfbSpaceOK          ; ball 0 — nothing to compare against yet
    ld b, a                    ; b = number of earlier balls to check
    ld hl, wBuffer + wPFAcceptedXY
.sfbSpaceCheckLoop
    ld a, [wBuffer + wPFCurX]
    sub [hl]
    call PFAbs
    ld c, a                    ; c = |dx| (block units)
    inc hl
    ld a, [wBuffer + wPFCurY]
    sub [hl]
    call PFAbs                 ; a = |dy|
    inc hl
    cp c
    jr nc, .sfbHaveMax
    ld a, c
.sfbHaveMax
    ; convert block-unit Chebyshev to cell units (/2) for the PF_ITEM_MIN_DIST
    ; comparison — cells are 2 blocks apart, so block-delta/2 == cell-delta
    srl a
    cp PF_ITEM_MIN_DIST
    jr c, .sfbSpaceFail
    dec b
    jr nz, .sfbSpaceCheckLoop
.sfbSpaceOK
    jr .sfbAcceptPos
.sfbSpaceFail
    ld a, [wBuffer + wPFSpaceRetry]
    dec a
    ld [wBuffer + wPFSpaceRetry], a
    jr nz, .sfbSpaceRetry
    ; budget exhausted, so never on an earlier ball's cell: the first free dead
    ; end, else a plain path cell (ForestBallFallback, bank $1A; $3F is full)
    farcall ForestBallFallback
.sfbAcceptPos
    ld a, [wBuffer + wPFBallIdx]
    add a, a
    ld e, a
    ld d, 0
    ld hl, wBuffer + wPFAcceptedXY
    add hl, de
    ld a, [wBuffer + wPFCurX]
    ld [hli], a
    ld a, [wBuffer + wPFCurY]
    ld [hl], a

    ; --- Roll this ball's item, rejecting an exact duplicate of any
    ; already-placed ball's item (same retry-then-accept shape as cave). ---
    ld a, 8
    ld [wBuffer + wPFItemRetry], a
.sfbRollItem
    ld c, 4
    call Rangerandom
    ld [wRogueDoorSelection], a
    farcall Random_Item_Selection   ; result -> wRogueItem
    ; RARE LENS routes through GetKeyItemPower (key_item_pocket.asm), which
    ; selects SRAM bank 1 and disables SRAM on return without restoring bank 0.
    ; PFinalizeForest's header comment claims SRAM survives every farcall in
    ; this function ("only touches rROMB") - that assumption predates RARE
    ; LENS/SCOPE and is now false. Everything downstream that touches SRAM
    ; (sProcForestGenScratch in PFBraidPass, the ball-save/bake block) would
    ; silently read/write open bus without this. Same bug as PCRollBoss/
    ; PFRollBoss; re-assert here at the earliest exposure point.
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld a, [wBuffer + wPFBallIdx]
    and a
    jr z, .sfbItemOK           ; ball 0 — nothing to compare against
    ld b, a
    ld hl, wBuffer + wPFItemTemp
    ld a, [wRogueItem]
    ld c, a
.sfbItemDupCheck
    ld a, [hli]
    cp c
    jr z, .sfbItemDup
    dec b
    jr nz, .sfbItemDupCheck
    jr .sfbItemOK
.sfbItemDup
    ld a, [wBuffer + wPFItemRetry]
    dec a
    ld [wBuffer + wPFItemRetry], a
    jr nz, .sfbRollItem
    ; budget exhausted — accept the duplicate rather than loop forever
.sfbItemOK
    ld a, [wBuffer + wPFBallIdx]
    ld c, a
    ld b, 0
    ld hl, wBuffer + wPFItemTemp
    add hl, bc
    ld a, [wRogueItem]
    ld [hl], a                 ; itemTemp[ball_idx] = candidate

    ld a, [wBuffer + wPFBallIdx]
    inc a
    ld [wBuffer + wPFBallIdx], a
    cp 4
    jp nz, .sfbPickBall

    ; Phase 7 rollout: pick the stage-event hideout from the SAME candidate
    ; list, while it is still intact - the copy two blocks below destroys
    ; offsets 0-7. Must run here, not earlier: it needs the full set of 4
    ; accepted ball cells (wPFAcceptedXY) to reject a collision, and not
    ; later, because that copy is about to overwrite the packed candidates
    ; this reads. The boss's own cell is already excluded (Phase 1, above),
    ; so this only has to avoid the 4 balls.
    call PFPickForestHideout
    ; The generic trainer's dead end, from the same intact list, clear of the
    ; balls and the hideout (forest_generic_trainer.asm). Draws no Random.
    farcall ForestGenericPick

    ; All 4 picked — copy accepted (X,Y) pairs into sProcForestGenScratch[0..7]
    ; (the candidate list there is no longer needed) so they survive the
    ; upcoming PFBraidPass call untouched, and write items to wRogueItem/2/3/4.
    ld hl, wBuffer + wPFAcceptedXY
    ld de, sProcForestGenScratch
    ld b, 8
.sfbCopyXY
    ld a, [hli]
    ld [de], a
    inc de
    dec b
    jr nz, .sfbCopyXY
    jr .sfbWriteItems

.sfbAllFallback
    ; No dead ends found at all - there is nowhere for a hideout either.
    ; Disarming here (rather than leaving whatever the previous forest wrote)
    ; is required, not defensive: this SRAM field is shared across all four
    ; procedural stages and a stale hideout from the last cave/facility visit
    ; would otherwise leak into this forest's stage event.
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld a, STAGE_EVENT_NO_HIDEOUT
    ld [sStageEventHideoutX], a
    ld [sStageEventHideoutY], a
    ; No BMODE/RAMG restore here - the very next instructions re-enter the
    ; item-roll loop below, which re-asserts RAMG_SRAM_ENABLE + bank 0 itself
    ; before its first farcall, exactly like .sfbRollItem does on the normal
    ; path.
    ; No dead ends found at all — default all 4 balls to the entrance block.
    ld hl, sProcForestGenScratch
    ld b, 4
.sfbFallbackLoop
    ld a, 9
    ld [hli], a
    ld a, 17
    ld [hli], a
    dec b
    jr nz, .sfbFallbackLoop
    ; Roll 4 items with the same dedup logic, no position spacing needed.
    xor a
    ld [wBuffer + wPFBallIdx], a
.sfbFallbackItemLoop
    ld a, 8
    ld [wBuffer + wPFItemRetry], a
.sfbFallbackRollItem
    ld c, 4
    call Rangerandom
    ld [wRogueDoorSelection], a
    farcall Random_Item_Selection
    ; Same RARE LENS / GetKeyItemPower SRAM-disable exposure as .sfbRollItem
    ; above - re-assert before anything downstream touches SRAM.
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld a, [wBuffer + wPFBallIdx]
    and a
    jr z, .sfbFallbackItemOK
    ld b, a
    ld hl, wBuffer + wPFItemTemp
    ld a, [wRogueItem]
    ld c, a
.sfbFallbackDupCheck
    ld a, [hli]
    cp c
    jr z, .sfbFallbackDup
    dec b
    jr nz, .sfbFallbackDupCheck
    jr .sfbFallbackItemOK
.sfbFallbackDup
    ld a, [wBuffer + wPFItemRetry]
    dec a
    ld [wBuffer + wPFItemRetry], a
    jr nz, .sfbFallbackRollItem
.sfbFallbackItemOK
    ld a, [wBuffer + wPFBallIdx]
    ld c, a
    ld b, 0
    ld hl, wBuffer + wPFItemTemp
    add hl, bc
    ld a, [wRogueItem]
    ld [hl], a
    ld a, [wBuffer + wPFBallIdx]
    inc a
    ld [wBuffer + wPFBallIdx], a
    cp 4
    jr nz, .sfbFallbackItemLoop

.sfbWriteItems
    ld hl, wBuffer + wPFItemTemp
    ld de, wRogueItem
    ld b, 4
.sfbWriteItemsLoop
    ld a, [hli]
    ld [de], a
    inc de
    inc de                     ; skip high byte of each dw slot
    dec b
    jr nz, .sfbWriteItemsLoop
    ret

; ============================================================
; PFPickForestHideout  (Phase 7 rollout)
; Picks the stage-event hideout from the dead-end candidate list
; PFScanForBall just built (sProcForestGenScratch[0..candCount-1], packed
; col|row<<4), called right after all 4 balls are accepted and BEFORE the
; caller's own copy overwrites offsets 0-7 with their block-XY pairs.
;
; The boss's own cell is already excluded at collection time (Phase 1), so
; this only has to avoid the 4 accepted ball cells, which live in
; wBuffer + wPFAcceptedXY in the same block-XY format this routine's own
; decode produces - a plain byte-pair compare, no further conversion needed.
;
; Bounded retry, same shape as the ball spacing/item-dedup loops above:
; accept the last draw anyway once the budget is spent, rather than spin.
; wPFCurX/Y/wPFSpaceRetry are dead by this point (the ball-picking loop that
; owns them has already finished), so this reuses them rather than costing
; new wBuffer bytes - the overlay is fully allocated, 0-29 (see the ASSERTs
; at this file's top).
;
; SRAM is assumed open (RAMG_SRAM_ENABLE, bank 0) on entry - true here
; because .sfbRollItem's own re-assert (immediately before this is called)
; leaves it that way - and is re-asserted defensively before the write
; anyway, matching this file's own established paranoia about RARE LENS/
; GetKeyItemPower silently disabling SRAM.
; Clobbers a/bc/de/hl.
; ============================================================
PFPickForestHideout:
    ld a, 8
    ld [wBuffer + wPFSpaceRetry], a
.pfhRetry
    ld a, [wBuffer + wPFCandCount]
    ld c, a
    call Rangerandom           ; a = 0..candCount-1
    ld e, a
    ld d, 0
    ld hl, sProcForestGenScratch
    add hl, de
    ld a, [hl]                 ; packed col|row<<4
    ld b, a
    and $0F
    add a, a
    inc a
    ld [wBuffer + wPFCurX], a  ; candidate block X = 2*col+1
    ld a, b
    swap a
    and $0F
    add a, a
    inc a
    ld [wBuffer + wPFCurY], a  ; candidate block Y = 2*row+1

    ; reject if it matches any of the 4 accepted ball cells
    ld b, 4
    ld hl, wBuffer + wPFAcceptedXY
.pfhCheckLoop
    ld a, [hl]                 ; ball X
    ld c, a
    inc hl
    ld a, [hl]                 ; ball Y
    ld d, a
    inc hl
    ld a, [wBuffer + wPFCurX]
    cp c
    jr nz, .pfhCheckNext
    ld a, [wBuffer + wPFCurY]
    cp d
    jr z, .pfhCollision
.pfhCheckNext
    dec b
    jr nz, .pfhCheckLoop
    jr .pfhAccept
.pfhCollision
    ld a, [wBuffer + wPFSpaceRetry]
    dec a
    ld [wBuffer + wPFSpaceRetry], a
    jr nz, .pfhRetry
    ; budget exhausted — accept anyway (established pattern in this file)
.pfhAccept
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

; ============================================================
; PFRollBoss
; Mirrors PCRollBoss (cave). Rolls the forest boss species + overworld
; sprite category, stores both to SRAM. Called from PFPreloadForest at
; Pallet Town entry while SRAM is open.
;
; farcall return-value rules (all bank 7, learned the hard way):
;   PCGetBossLevel    → returns via wCurEnemyLevel (memory). farcall-safe.
;   Random_Pokemon_Selection → returns species in D. Bankswitch preserves
;                       D/E/H/L, so D survives. farcall-safe.
;   PCGetBossOWSprite → returns in A. farcall CLOBBERS A with the restored
;                       bank number → NOT farcall-safe. Use the bank-7
;                       wrapper PFStoreBossOWSpriteToSRAM (writes SRAM itself).
;   PCRollBossClassFar → class out in E, since b/c cannot cross a farcall.
;                       Replaced a same-bank duplicate.
; ============================================================
PFRollBoss:
    farcall PCGetBossLevel           ; sets wCurEnemyLevel (mirrors cave's order)
    farcall PCRollBossClassFar       ; e = class 1-4 or BOSS_CLASS_UBER, matches cave's PCRollBoss
    farcall Random_Boss_Selection_Far ; -> d = species (d survives farcall)
    ; Random_Pokemon_Selection routes through GetKeyItemPower (RARE SCOPE), which
    ; selects SRAM bank 1 and then DISABLES SRAM on return without restoring bank
    ; 0 - see custom_functions/key_item_pocket.asm. Without re-asserting, the
    ; sProcForest* writes below (and inside PFStoreBossOWSpriteToSRAM) hit open
    ; bus. Same bug/fix as PCRollBoss (procedural_cave_gen.asm) and PCemRollItem.
    ; Preserves d (the rolled species), consumed by the next instruction.
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld a, d
    ld [wRoguePokemon1], a
    ld [sProcForestBossSpecies], a
    ld a, e                          ; increment 8f: e = the form the roll picked
    ld [wRoguePokemonForm1], a       ; e survives the SRAM re-assert above
    ; Store the OW sprite category. Must NOT `farcall PCGetBossOWSprite` —
    ; that returns the sprite in A, and farcall's Bankswitch clobbers A with
    ; the restored bank number on return (was the "boss = gentleman" bug).
    ; The bank-7 wrapper stores it straight to SRAM, avoiding any A-return.
    farcall PFStoreBossOWSpriteToSRAM
    ret

; ============================================================
; PFPreloadForest
; Called at Pallet Town entry. Resets sProcForestBaked so the next
; forest visit generates a fresh maze instead of fast-blitting the
; previous run's layout.
; ============================================================
PFPreloadForest::
    farcall OptionalForestResetEncounter
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld [sProcForestBaked], a        ; 0 = needs fresh generation
    ld [sProcForestItemGot], a      ; clear all ball-collected bits
    ld [sProcForestAlgoForce], a    ; 0 = random; set in BGB after this runs to force an algo
    ld c, 3
    call Rangerandom              ; uniform N/W/E, latched once for this stage
    ld [sProcForestExitEdge], a    ; 0=N, 1=W, 2=E; never the south entrance wall
    ld a, $FF
    ld [sProcForestRiverSide], a    ; sentinel: no river carved yet this run

    ; Roll the forest's OWN boss (previously this read wRoguePokemon1 as if
    ; PCRollBoss — the CAVE's roller — had already set it for the forest;
    ; that was a bug: it grabbed the cave's leftover species/sprite instead
    ; of an independent roll).
    call PFRollBoss

    ; roll sign variant (0=items text, 1=boss text) while SRAM is open —
    ; same mechanism as cave's PCPreloadCave (sProcCaveSignVariant)
    call Random
    and 1
    ld [sProcForestSignVariant], a

    ; 2B (2026-09-22): the forest's palette variant, spring (0), fall (1) or
    ; the ordinary green forest (2, added 2026-10-09), rolled once here and
    ; stable for the whole visit, same mechanism as the sign variant roll just
    ; above. PROC_FOREST_PAL_COUNT is what both colour paths range-check
    ; against - see ProcForestPalSets in func_enhancedcolor.asm and
    ; ProcForestOverworldPalette in engine/gfx/palettes.asm. Rejection sampling
    ; keeps all four variants equally likely (winter appended as 3).
.rollPalette
    call Random
    and 3
    cp PROC_FOREST_PAL_COUNT
    jr nc, .rollPalette
    ld [sProcForestPalette], a
    farcall OptionalForestAssignEncounter ; SRAM0 remains open

    ; Reset run events so sprites re-appear on next visit. Reuses the cave's
    ; EVENT_PC_BUDGET_ENDED/EVENT_PC_CALMED_SHOWN/EVENT_BEAT_PC_BOSS for the
    ; forest's own systems (calmed message, boss-defeated) — safe because
    ; cave/cemetery/forest never run concurrently and this preload always
    ; resets them fresh before any of the three stages could read them.
    ; EVENT_BEAT_PC_BOSS in particular MUST be reused (not a new forest-only
    ; event) since the trainer battle system requires it bit-aligned to
    ; %8==1 for a slot-1 trainer, and that alignment was already spent here.
    ResetEvent EVENT_PF_ITEM_GOT
    ResetEvent EVENT_BEAT_PC_BOSS
    ; The offer text is the forest's ONLY HideObject for the boss, so a stale
    ; OFFERED (any earlier wild-area boss, even last run's) skipped it and left
    ; a beaten boss standing: talk = name + cry, no battle, flank guard off.
    ; Cave and Facility already reset this in their own preloads.
    ResetEvent EVENT_PC_BOSS_OFFERED
    ; Phase 7: the stage-event NPCs need the same per-preload reset the boss
    ; gets. They are run-scoped events, so without this a run whose SECOND
    ; wild area also rolls an event would find the flag already set by the
    ; first, and that villain could never be engaged.
    ResetEvent EVENT_BEAT_STAGE_EVENT_NPC_1
    ResetEvent EVENT_BEAT_STAGE_EVENT_NPC_2
    ResetEvent EVENT_BEAT_FACILITY_STAGE_NPC_1
    ResetEvent EVENT_BEAT_FACILITY_STAGE_NPC_2
    ResetEvent EVENT_PC_BUDGET_ENDED
    ResetEvent EVENT_PC_CALMED_SHOWN

    ; Phase 7 rollout: publish the stage-event NPC sprites for this
    ; assignment, same reason and same timing as the cave's own preload -
    ; ProcBossPatchStageSprite reads these between LoadMapHeader and
    ; InitMapSprites on the FIRST load, too early for anything rolled at
    ; finalize. Re-asserts SRAM bank 0 itself and deliberately leaves the
    ; window open, since this routine owns it and closes it below.
    ;
    ; The forest picks its hideout at finalize, so the hideout bytes here are
    ; whatever the PREVIOUS stage left. A stale STAGE_EVENT_NO_HIDEOUT made
    ; StageEventStageSprites stage nothing while wStageEvent stayed armed: the
    ; invisible Jessie and James ambush. Claim a pending hideout instead, so
    ; the sprites load with the map. The first finalize always generates
    ; (sProcForestBaked was cleared above) and overwrites it with the real
    ; cell, or with NO_HIDEOUT, which PFRestageEventSprites then disarms.
    ; Measured 2026-10-08: 0/150 layouts reached NO_HIDEOUT (min 6 dead ends).
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld a, 9                         ; the entrance block, never read: see above
    ld [sStageEventHideoutX], a
    ld a, 17
    ld [sStageEventHideoutY], a
    farcall StageEventStageSprites

    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a
    ret

; ============================================================
; PFinalizeForest
; Called at PROCEDURAL_FOREST warp-in (home/overworld.asm hook).
;
; First visit (sProcForestBaked=0):
;   LoadTileBlockMap has already filled wOverworldMap with all trees (block 2)
;   from ProceduralForest.blk — no manual fill needed. Generate directly into
;   wOverworldMap, then bake to sProcForestStagingBuffer.
;
; Re-entry (sProcForestBaked=1):
;   Fast-blit SRAM staging buffer → wOverworldMap.
;
; Both paths: patch wWarpEntries[1] with the exit tile coords.
; ============================================================
PFinalizeForest::
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a

    ; Save algo-force byte to wBuffer while SRAM is open
    ld a, [sProcForestAlgoForce]
    ld [wBuffer + wPFAlgoForce], a

    ld a, [sProcForestBaked]
    and a
    jp nz, .fastBlit

    ; === First visit: generate directly into wOverworldMap ===
    ; (LoadTileBlockMap already filled it with all trees)
    ;
    ; SRAM is left OPEN through the entire generation phase (algorithm, ball
    ; scan, braid) on purpose: RAMG/BMODE/RAMB only gate $A000-$BFFF, they have
    ; ZERO effect on WRAM ($C000-$DFFF) reads/writes, so wOverworldMap and
    ; wBuffer work identically whether SRAM is open or not. Keeping it open
    ; lets PFBacktracker and PFScanForBall use sProcForestGenScratch (SRAM)
    ; directly instead of clobbering wOverworldMap's live border padding
    ; (confirmed corruption hazard — see their header comments).
    ;
    ; CORRECTION (2026-08-13): the claim this used to make here - "farcall/
    ; Bankswitch only touches rROMB, so this is safe across the farcall
    ; Random_Item_Selection / farcall PCGetBossLevel calls later in this
    ; function" - is FALSE as of RARE LENS/RARE SCOPE (key_item_pocket.asm's
    ; GetKeyItemPower, reached from inside Random_Item_Selection/
    ; Random_Pokemon_Selection). GetKeyItemPower selects SRAM bank 1 and
    ; disables SRAM on return without restoring bank 0. Every item-roll farcall
    ; in this function (PFScanForBall's two, and this function's own ball-item
    ; roll near the bake) now re-asserts SRAM enable + bank 0 immediately after
    ; the farcall - see the comments at those sites. Do not remove those
    ; re-asserts on the assumption that this "SRAM stays open" note makes them
    ; redundant; it does not.

    ; Point PFWriteBlock at wOverworldMap
    ld a, LOW(wOverworldMap + PF_BASE)
    ld [wBuffer + wPFTargetBaseLo], a
    ld a, HIGH(wOverworldMap + PF_BASE)
    ld [wBuffer + wPFTargetBaseHi], a

    ; Algorithm selection. sProcForestAlgoForce (SRAM): 0=random, 1-4=force.
    ; Debug: set sProcForestAlgoForce in debugger to lock an algorithm.
    ld a, [wBuffer + wPFAlgoForce]
    and a
    jr nz, .algoForced
    ld c, 4
    call Rangerandom        ; a = 0..3
    jr .algoDispatch
.algoForced
    dec a                   ; 1→0, 2→1, 3→2, 4→3
    cp 4
    jr z, .useRooms          ; algoForce 5 -> dec -> 4 = Rooms/Dungeon
    jr c, .algoDispatch
    xor a                   ; retired river force 6 (and invalid values): Sidewinder
.algoDispatch
    and 3                   ; clamp
    jr z, .useAlgoA
    cp 1
    jr z, .useAlgoB
    cp 2
    jr z, .useAlgoC
.useAlgoD
    call PFHuntAndKill
    jr .algosDone
.useAlgoA
    call PFSidewinder
    jr .algosDone
.useAlgoB
    call PFBinaryTree
    jr .algosDone
.useAlgoC
    call PFBacktracker
    jr .algosDone
.useRooms
    call PFGenerateRoomsDungeon
.algosDone

    ; Roll the exit index BEFORE the ball scan, so PFScanForBall can exclude
    ; the boss's cell from the candidate list. The exit BLOCK is still written
    ; further down, after PFBraidPass — only the roll moved. See
    ; PFRollExitIndex's header.
    call PFRollExitIndex

    ; Phase F: maybe stamp a clearing over an aligned patch of the maze. After
    ; the exit roll (it avoids the boss cell), before the ball scan (which
    ; leaves clearing cells out and gives the clearing's ball slot 0).
    call PFPlaceClearing

    ; Phase 4: scan for a dead-end cell to place the pokeball (BEFORE braid
    ; removes dead ends). Stores block coords in wBuffer+wPFBallX/Y,
    ; rolls item into wRogueItem.
    call PFScanForBall

    ; Phase 3: braid dead ends to add loops
    call PFBraidPass

    ; Sign: the tile in front of the (north-facing) entrance spawn is block
    ; (9,16), the entrance cell's north wall. Read it AFTER braid (which can
    ; carve this wall): still tree -> sign-on-tree (21); opened into a path ->
    ; sign-on-floor (22), so the sign matches the ground and (22 being
    ; walkable) doesn't wall the entrance off. Baked with the rest of the map.
    ld a, 9
    ld [wBuffer + wPFCurX], a
    ld a, 16
    ld [wBuffer + wPFCurY], a
    call PFReadBlock
    cp PF_TREE
    ld a, 21                ; front tile is tree -> sign-on-tree
    jr z, .signWrite
    ld a, 22                ; front tile is floor/path -> sign-on-floor
.signWrite
    call PFWriteBlock

    ; Roll exit position (0-8 along whichever edge sProcForestExitEdge
    ; selects), write the exit block, save the index in B for later.
    ; B is preserved by PFWriteBlock (push/pop bc). E is NOT preserved — it
    ; gets clobbered by the row-offset load inside PFWriteBlock.
    ld a, [sProcForestExitEdge]
    and a
    jr nz, .exitNotNorth

.exitNorth
    ; The index was already rolled by PFRollExitIndex, before PFScanForBall —
    ; including the river-side constraint that used to live here. Only the
    ; block write stays at this point in the pipeline, because PFBraidPass
    ; would carve over an opening written any earlier.
    ld a, [sProcForestExitI]
    ld b, a                 ; b = i (B preserved by PFWriteBlock)
    add a, a                ; 2i
    inc a                   ; 2i+1
    ld [wBuffer + wPFCurX], a
    xor a                   ; block Y = 0
    ld [wBuffer + wPFCurY], a
    jr .exitWriteBlock

.exitNotNorth
    ; West/East: exit is on a vertical edge, so the roll picks a ROW (j,
    ; 0-8) instead of a column. Block X is fixed at the actual map edge:
    ; 0=west (block 0, the edge, adjacent to cell col 0 at block 1),
    ; PF_SIZE-1=19=east (block 19, the edge; a floor connector is dropped at
    ; block 18 since the outermost east cell is at block 17). block Y = 2*j+1
    ; (same cell-center formula as every other cell position here). The
    ; river-side constraint above doesn't apply — river mode is north-only
    ; and dormant. Index already rolled by PFRollExitIndex (see .exitNorth).
    ld a, [sProcForestExitI]
    ld b, a                 ; b = j (B preserved by PFWriteBlock)
    add a, a                ; 2j
    inc a                   ; 2j+1
    ld [wBuffer + wPFCurY], a
    ld a, [sProcForestExitEdge]
    cp 2
    jr z, .exitEastX
    xor a
    ld [wBuffer + wPFCurX], a  ; west edge: block X = 0
    jr .exitWriteBlock
.exitEastX
    ld a, PF_SIZE - 1           ; east edge: block X = 19 (the actual east map edge, where warps fire)
    ld [wBuffer + wPFCurX], a

.exitWriteBlock
    ; Opening graphic depends on edge: 88 (top opening) N, 86 (left) W,
    ; 87 (right) E. The warp itself is coordinate-based, not tied to this
    ; block ID (confirmed: none of 86/87/88 contain a warp-recognized tile,
    ; yet the north exit works) — this only makes the opening face the right
    ; way. SRAM is still open here.
    ld a, [sProcForestExitEdge]
    and a
    jr z, .exitBlockN
    cp 1
    jr z, .exitBlockW
    ld a, PF_EXIT_E
    jr .exitBlockGo
.exitBlockW
    ld a, PF_EXIT_W
    jr .exitBlockGo
.exitBlockN
    ld a, PF_EXIT_N
.exitBlockGo
    call PFWriteBlock       ; B = i/j preserved via push bc / pop bc ✓
    ; East only: the opening now sits at the map edge (block 19), one block
    ; past the outermost cell (col 8 = block 17). Block 18 between them is
    ; otherwise a tree wall, which made the edge exit unreachable AND look
    ; detached. Drop a plain floor connector (27) there so the player can walk
    ; cell -> connector -> edge opening -> off the east edge (where the warp
    ; fires). West needs none (block 0 is both the edge AND adjacent to its
    ; cell). wPFCurY still holds the exit row (2j+1) from just above.
    ld a, [sProcForestExitEdge]
    cp 2
    jr nz, .exitConnDone
    ld a, PF_SIZE - 2           ; connector block X = 18
    ld [wBuffer + wPFCurX], a
    ld a, 27                    ; standard walkable floor
    call PFWriteBlock
.exitConnDone

    ; Phase F: restamp the clearing so the passes since it was placed cannot
    ; have changed its art (see PFStampClearing). B IS LIVE HERE: it carries
    ; the exit index into the ld [sProcForestExitI] below. Without the push,
    ; the stamp loop's counter landed there (measured: exit index 0, boss
    ; inside a clearing at (1,1)).
    push bc
    call PFStampClearing
    ; Phase 4: the rest house, judged on the final blocks (see PFPlaceHouse).
    call PFPlaceHouse
    pop bc
    ; === Bake: copy wOverworldMap → sProcForestStagingBuffer, then mark baked ===
    ; SRAM is already open (kept open since the top of the first-visit path).

    ; Save exit column and boss exit I (B preserved from Rangerandom earlier)
    ld a, b
    ld [sProcForestExitI], a

    ; Save 4 ball positions (from sProcForestGenScratch[0..7], block X,Y pairs)
    ; as tile coords (block*2+4) in Y,X order to match sProcForestBallXY/
    ; sProcCaveBallXY's Y0,X0,Y1,X1,... layout.
    ld hl, sProcForestBallXY
    ld de, sProcForestGenScratch  ; [0]=X0,[1]=Y0,[2]=X1,[3]=Y1...
    ld b, 4
.pfbBallSave
    ld a, [de]                  ; block X
    inc de
    add a, a
    add a, 4                    ; tile X = block*2+4
    ld c, a                     ; save tile X for after Y is written
    ld a, [de]                  ; block Y
    inc de
    add a, a
    add a, 4                    ; tile Y = block*2+4
    ld [hli], a                 ; store tile Y first
    ld a, c
    ld [hli], a                 ; then tile X
    dec b
    jr nz, .pfbBallSave

    ; Roll 4 items into sProcForestBallItems
    ; (mirrors PCPlaceWildAreaItems' temp-buffer approach: roll 4, write after)
    ld hl, wBuffer + wPFBraidCol ; reuse wBuffer temp space [19..22]
    ld b, 4
.pfbItemRoll
    ld c, 4
    push hl
    push bc
    call Rangerandom
    ld [wRogueDoorSelection], a
    farcall Random_Item_Selection
    pop bc
    pop hl
    ld a, [wRogueItem]
    ld [hli], a                 ; wBuffer[19], [20], [21], [22]
    dec b
    jr nz, .pfbItemRoll
    ; RARE LENS (GetKeyItemPower, reached via the farcall above) disables SRAM
    ; and leaves bank 1 selected without restoring bank 0 - same exposure as
    ; PFScanForBall's item rolls. Re-assert before the sProcForestBallItems
    ; write below and the wOverworldMap->sProcForestStagingBuffer bake that
    ; immediately follows it.
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ; Copy from wBuffer[19..22] to sProcForestBallItems
    ld de, sProcForestBallItems
    ld hl, wBuffer + wPFBraidCol
    ld b, 4
.pfbItemCopy
    ld a, [hli]
    ld [de], a
    inc de
    dec b
    jr nz, .pfbItemCopy

    ; Encounter-gated geometry, after placement/items and before bake.
    ; Helper returns with SRAM still open on bank 0, no wBuffer/RNG use.
    farcall FGCarveOpening

    ; The SRAM copy is COMPACT (20x20 = 400 bytes, row after row), while
    ; wOverworldMap keeps its 26-byte stride. Until 2026-10-08 the SRAM copy
    ; mirrored the stride (600 bytes, 200 of them never-written $FF padding) and
    ; ran $BC41-$BE98 - straight through $BD00-$BDFF, the page the EverDrive X7
    ; covers in every SRAM bank once its in-game menu opens (until power-off).
    ; After any X7 menu use the next battle return blitted the X7's bytes into
    ; the forest. Compact, the copy fits at $BE00 above that page; layout.link
    ; reserves the page itself. See PFOREST_X7_INVESTIGATION.md / FOLLOWUPS #58.
    ASSERT BANK(sProcForestStagingBuffer) == 0
    ASSERT SIZEOF("Procedural Forest Staging") == PF_SIZE * PF_SIZE
    ld hl, wOverworldMap + PF_BASE
    ld de, sProcForestStagingBuffer
    ld b, PF_SIZE
.bakeRowLoop
    push bc
    ld c, PF_SIZE
.bakeColLoop
    ld a, [hli]
    ld [de], a
    inc de
    dec c
    jr nz, .bakeColLoop
    ld a, l                         ; skip wOverworldMap's border; de stays packed
    add a, PF_STRIDE - PF_SIZE
    ld l, a
    jr nc, .bakeNoCarryHL
    inc h
.bakeNoCarryHL
    pop bc
    dec b
    jr nz, .bakeRowLoop

    ; Phase 4: who is home in this forest's rest house (toggles, WRAM).
    call PFRestHouseRollResidents
    call PFRestHouseRollOffers          ; leaves SRAM open on bank 0

    ; Fresh entry only. The lobby clerk header occupies this byte until we leave.
    call GetRunProgress
    ld b, 0
.budgetDivLoop
    cp WILD_BUDGET_DIVISOR
    jr c, .budgetGotQuotient
    sub WILD_BUDGET_DIVISOR
    inc b
    jr .budgetDivLoop
.budgetGotQuotient
    ld a, b
    add a, WILD_BUDGET_BASE
    cp WILD_BUDGET_MAX + 1
    jr c, .budgetNoClamp
    ld a, WILD_BUDGET_MAX
.budgetNoClamp
    ld [wProcForestWildBudget], a

    ld a, 1
    ld [sProcForestBaked], a

    ; Read exit column/row and edge, then close SRAM before patching WRAM
    ld a, [sProcForestExitI]
    ld b, a
    ld a, [sProcForestExitEdge]
    ld d, a                         ; d = edge, carried into .patchWarp (SRAM closes next)
    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a
    jr .patchWarp

.fastBlit
    ; === Re-entry: blit SRAM staging buffer → wOverworldMap ===
    ; The SRAM copy is compact (see the bake above): read it straight through
    ; and only skip wOverworldMap's stride padding on the destination side.
    ld hl, sProcForestStagingBuffer
    ld de, wOverworldMap + PF_BASE
    ld b, PF_SIZE
.blitRowLoop
    push bc
    ld c, PF_SIZE
.blitColLoop
    ld a, [hli]
    ld [de], a
    inc de
    dec c
    jr nz, .blitColLoop
    ld a, e
    add a, PF_STRIDE - PF_SIZE
    ld e, a
    jr nc, .blitNoCarryDE
    inc d
.blitNoCarryDE
    pop bc
    dec b
    jr nz, .blitRowLoop

    ld a, [sProcForestExitI]
    ld b, a
    ld a, [sProcForestExitEdge]
    ld d, a                         ; d = edge, carried into .patchWarp (SRAM closes next)
    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a

.patchWarp
    ld a, d                         ; exit edge (0=N/1=W/2=E), preserved from before SRAM closed
    and a
    jr nz, .patchWarpNotNorth

.patchWarpNorth
    ; Patch exit warp entries 1 and 2 (left/right tiles of exit block).
    ld a, b                         ; exitI (saved before SRAM closed)
    add a, a                        ; 2*exitI
    add a, a                        ; 4*exitI
    add a, 2                        ; 4*exitI+2 = left tile X
    ld c, a
    ld hl, wWarpEntries + 4
    xor a
    ld [hli], a                     ; entry1 Y = 0
    ld a, c
    ld [hli], a                     ; entry1 X = 4*exitI+2
    inc hl
    inc hl
    xor a
    ld [hli], a                     ; entry2 Y = 0
    ld a, c
    inc a
    ld [hl], a                      ; entry2 X = 4*exitI+3
    jr .patchWarpDone

.patchWarpNotNorth
    ; West/East: exit is 2 tiles TALL instead of 2 wide (b = exitJ, the row).
    ; Fixed tile X = the outermost half-block in the exit direction (where the
    ; opening graphic is): west = left half of block 0 = 2*0 = 0; east = right
    ; half of block 18 = 2*18+1 = 37. Mirrors how the north exit puts its warp
    ; on the top half-block (2*block_Y) of its exit block.
    ld a, b                         ; exitJ
    add a, a                        ; 2*exitJ
    add a, a                        ; 4*exitJ
    add a, 2                        ; 4*exitJ+2 = top tile Y
    ld c, a
    ld a, d                         ; edge (1=W/2=E)
    cp 2
    jr z, .patchWarpEastX
    xor a                           ; west: left half of block 0 -> X = 2*0 = 0
    jr .patchWarpFixedX
.patchWarpEastX
    ld a, (PF_SIZE-1)*2+1            ; east: right half of edge block 19 = 2*19+1 = 39
.patchWarpFixedX
    ld e, a                         ; e = fixed tile X for both entries
    ld hl, wWarpEntries + 4
    ld a, c
    ld [hli], a                     ; entry1 Y = 4*exitJ+2 (top)
    ld a, e
    ld [hli], a                     ; entry1 X = fixed
    inc hl
    inc hl
    ld a, c
    inc a
    ld [hli], a                     ; entry2 Y = 4*exitJ+3 (bottom)
    ld a, e
    ld [hl], a                      ; entry2 X = fixed (same)

.patchWarpDone
    ; Re-open SRAM to read ball positions, boss species, item-got mask
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    xor a
    ld [rRAMB], a

    ; Restore wRoguePokemon1 (may have been clobbered since Pallet Town)
    ld a, [sProcForestBossSpecies]
    ld [wRoguePokemon1], a

    ; Boss sprite: slot 1 = wSprite01. Positioned one cell inward from
    ; whichever edge the exit is on, at the exit's own row/column, facing
    ; into the map. tile = block*2+4 (cave's PCPlaceBoss formula) — the X
    ; axis separately bakes in a +1 for boundary-relative positions (matches
    ; the entrance's own calibrated block 9 -> tile 19); Y does not.
    ld a, [sProcForestExitEdge]
    ld c, a                         ; c = edge, preserved across the branch
    ld a, [sProcForestExitI]
    ld b, a                         ; b = exitI/J (reload; B may have changed)
    ld a, c
    and a
    jr nz, .bossNotNorth

.bossNorth
    ld a, b
    add a, a                        ; 2*exitI
    add a, a                        ; 4*exitI
    add a, 2                        ; 4*exitI+2
    add a, 4                        ; +4 = tile X (block*2+4 formula)
    ld [wSprite01StateData2MapX], a
    ld a, 1*2+4                     ; exit cell block_y=1 → 1*2+4=6
    ld [wSprite01StateData2MapY], a
    jr .bossPosDone

.bossNotNorth
    ; West/East: boss sits one cell inward (cell col 0 for west, col 8 for
    ; east) at the exit's own row (b = exitJ). Y uses the same cell-row
    ; formula north uses for X; X is fixed at one cell inward from the edge.
    ld a, b
    add a, a                        ; 2*exitJ
    add a, a                        ; 4*exitJ
    add a, 2                        ; 4*exitJ+2
    add a, 4                        ; +4 = tile Y (block*2+4 formula)
    ld [wSprite01StateData2MapY], a
    ld a, c                         ; edge (1=W/2=E)
    cp 2
    ld a, 1*2+4                     ; west: boss block_X=1 (cell col 0) -> 6
    jr nz, .bossFixedX
    ld a, PF_SIZE*2                 ; east: measured +2 from the prior value (40)
.bossFixedX
    ld [wSprite01StateData2MapX], a

.bossPosDone
    ; Facing: DOWN (north exit), RIGHT (west exit, faces into the map), or
    ; LEFT (east exit, faces into the map).
    ld a, [sProcForestExitEdge]
    and a
    jr z, .bossFaceDown
    cp 1
    jr z, .bossFaceRight
.bossFaceLeft
    ld bc, (LEFT << 8) | SPRITE_FACING_LEFT
    jr .bossFacingSet
.bossFaceRight
    ld bc, (RIGHT << 8) | SPRITE_FACING_RIGHT
    jr .bossFacingSet
.bossFaceDown
    ld bc, (DOWN << 8) | SPRITE_FACING_DOWN
.bossFacingSet
    ; c = the facing byte, b = the object's movement byte 2. Writing the facing
    ; byte alone does not hold: UpdateNPCSprite re-reads movement byte 2 out of
    ; wMapSpriteData every tick, and for a STAY sprite .determineDirection falls
    ; into .moveDown/.moveUp/.moveLeft/.moveRight, whose TryWalking rewrites
    ; SPRITESTATEDATA1_FACINGDIRECTION from that constant BEFORE it tests
    ; whether the step is even legal. The authored object direction is DOWN.
    ; Slot 1's entry is wMapSpriteData + (slot - 1) * 2 = offset 0.
    ;
    ; Preserve both representations for all three normally rolled walls.
    ; Before wall randomization, only the debug W/E paths exercised this:
    ; a west boss used to snap back to DOWN on its first visible frame.
    ; Same two-write fix the Facility carries at its .bossFacing.
    ld a, c
    ld [wSprite01StateData1FacingDirection], a
    ld a, b
    ld [wMapSpriteData], a

    ; Set boss species/level in wMapSpriteExtraData (slot 1 = offset 0)
    farcall PCGetBossLevel          ; bank 7 — must farcall from bank 6
    ld hl, wMapSpriteExtraData + 0
    ld a, [wRoguePokemon1]
    ld [hli], a
    ld a, [wCurEnemyLevel]
    set 7, a                        ; OW_POKEMON bit
    ld [hl], a

    ; Pokeballs: slots 2-5 = wSprite01StateData2MapY + 16*slot
    ; Restore from sProcForestBallXY (Y0,X0,Y1,X1,...) and items
    ld hl, sProcForestBallXY
    ld de, wSprite01StateData2MapY + 16
    ld b, 4
.pfbRestoreXY
    ld a, [hli]                     ; tile Y
    ld [de], a
    inc de
    ld a, [hli]                     ; tile X
    ld [de], a
    ld a, e
    add a, 15                       ; advance by 15 → next slot MapY (+16 total)
    ld e, a
    jr nc, .pfbNoCarryXY
    inc d
.pfbNoCarryXY
    dec b
    jr nz, .pfbRestoreXY

    ; Restore ball items to wRogueItem..+6 (2 bytes/slot, low = ID)
    ld hl, sProcForestBallItems
    ld de, wRogueItem
    ld b, 4
.pfbRestoreItem
    ld a, [hli]
    ld [de], a
    inc de
    inc de
    dec b
    jr nz, .pfbRestoreItem

    ; Close SRAM. Ball/boss hide state is now owned entirely by the toggle
    ; system (ShowObject/HideObject + wToggleableObjectFlags via the shared
    ; TOGGLE_WILD_AREA_BOSS/POKEBALL_1-4 constants, matching cave — see
    ; scripts/ProceduralForest.asm). sProcForestItemGot is dead: nothing sets
    ; it anymore, so its old hide-check here always read 0 and never actually
    ; hid anything — removed to avoid confusing future debugging.

    ; Sign: the block at (9,16) is 21 (sign-on-tree, graphic bottom-left) or
    ; 22 (sign-on-floor, top-left). bg_events are compile-time static, so patch
    ; the already-loaded wSignCoords to the tile matching the placed block. All
    ; WRAM, so SRAM state is irrelevant. wOverworldMap holds the final map on
    ; both paths here (generated then baked, or blitted from staging).
    ; Address of block (9,16): wOverworldMap + PF_BASE + col + row*PF_STRIDE.
    ld a, [wOverworldMap + PF_BASE + 9 + 16*PF_STRIDE]
    cp 22
    ld a, $20               ; block 22 (top-left sign) -> Y = $20
    jr z, .signSetY
    ld a, $21               ; block 21 (bottom-left sign) -> Y = $21
.signSetY
    ld [wSignCoords], a      ; sign 0 Y
    ld a, $12
    ld [wSignCoords + 1], a  ; sign 0 X (same for both blocks)

    ; Phase 4: only this forest's rest house door may warp.
    call PFArmHouseDoor

    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a

    call PFRestageEventSprites

    ; Phase 7 rollout: stage-event NPC slots 6-7. ONE call site, not two like
    ; the cave's - Forest's slow and fast paths already reconverge at
    ; .patchWarp, well before this point, so there is nowhere for a
    ; fast-re-entry-only gap to hide.
    call PFPlaceStageEventNpcs
    call PFApplyStageEventTrainers
    ret

; ============================================================
; PFRestageEventSprites
; The forest resolves its hideout at finalize, AFTER LoadMapData has already
; loaded sprite tiles from the bytes PFPreloadForest staged. Recompute what the
; slot 6/7 sprites should be now that the hideout is real, and touch VRAM only
; when the answer changed:
;   * normal play: preload claimed a pending hideout, so the answer matches
;     and this costs one SRAM compare - no second InitMapSprites (~0.7 frame).
;   * NO_HIDEOUT (no dead ends at all; 0/150 measured): disarm, because an
;     event with nowhere to vanish to must not manifest.
;   * a save made on a build where the preload staged nothing (the invisible
;     Jessie and James): republish, so the event becomes visible.
; In both changed cases slots 6/7 get the new picture ids and InitMapSprites
; rebuilds the tile assignments; LoadMapData still has the LCD off here.
; An event that ends with no sprite is disarmed even if nothing changed, so an
; armed wStageEvent can never run its arrival script without a body.
; Clobbers a/bc/de/hl.
; ============================================================
PFRestageEventSprites:
    ld a, [wSprite06StateData1PictureID]
    ld d, a
    ld a, [wSprite07StateData1PictureID]
    ld e, a                         ; de = what LoadMapData loaded (survives farcall)
    farcall StageEventStageSprites  ; re-asserts bank 0, leaves SRAM open
    ld a, [sStageEventSprite6]
    ld b, a
    and a
    jr nz, .haveSprite
    ld [wStageEvent], a             ; no body: the arrival script must not run
.haveSprite
    ld a, [sStageEventSprite7]
    ld c, a
    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a
    ld a, b
    cp d
    jr nz, .reloadStageSprites
    ld a, c
    cp e
    ret z                           ; already loaded with the map
.reloadStageSprites
    ld a, b
    ld [wSprite06StateData1PictureID], a
    ld a, c
    ld [wSprite07StateData1PictureID], a
    farcall InitMapSprites
    ret

; ============================================================
; PFPlaceStageEventNpcs  (Phase 7 rollout)
; Forest's counterpart to the cave's PCPlaceStageEventNpcs. Positions object
; slots 6-7 for this forest: slot 6 on the hideout, slot 7 one cell inward
; from it (paired events only), or both in front of the player if the event
; is still in phase WAITING.
;
; UNLIKE THE CAVE, the player's warp-in position needs no SRAM read at all:
; the forest's entrance is a FIXED block, (9,17) - see this file's own header
; ("Entrance: cell (4,8) = block (9,17) = static warp_event tile (19,34)")
; and PFScanForBall's ball-fallback default, which uses the same two literals.
; Positioning unconditionally, armed event or not, matches the cave's own
; reasoning: every object on the map must occupy a distinct cell, and a slot
; left at the object list's placeholder (10,10) would collide with itself.
; Clobbers a/bc/de/hl.
; ============================================================
PFPlaceStageEventNpcs:
    ; Battle return keeps the trainer's approached position and movement state.
    ld a, [wStatusFlags4]
    bit BIT_BATTLE_OVER_OR_BLACKOUT, a
    ret nz
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ASSERT BANK("Sprite Buffers") == 0
    xor a
    ld [rRAMB], a
    ld a, [sStageEventHideoutX]
    ld b, a                         ; b = hideout block X
    ld a, [sStageEventHideoutY]
    ld c, a                         ; c = hideout block Y
    ld a, b
    cp STAGE_EVENT_NO_HIDEOUT
    jr nz, .haveHideout
    ld b, 9                         ; no hideout - park on the entrance block
    ld c, 17
.haveHideout
    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a

    ; A GOOD NPC HAS NO ARRIVAL, in any phase. Joy and Jenny are found, not
    ; met: the map script settles them without a greeting, so without this
    ; test the WAITING branch below would stand them in front of the player
    ; for the one frame before that script runs, and they would then never
    ; move - the vanish that repositions a villain is exactly what they skip.
    ; Testing TYPE before PHASE is the whole fix.
    ld a, [wStageEvent]
    and STAGE_EVENT_TYPE_MASK
    cp STAGE_EVENT_JOY
    jr nc, .atHideout
    ; --- phase WAITING puts them in front of the player instead ---------
    ld a, [wStageEvent]
    and STAGE_EVENT_PHASE_MASK
    jr nz, .atHideout               ; HIDING or SETTLED - use the hideout below
    ld d, 9
    ld e, 17
    call PFPlaceStageEventArrival
    jr .syncPixels
.atHideout

    ; --- slot 6 on the hideout itself ---
    ld hl, wSprite06StateData2MapY
    ld a, c
    add a, a
    add a, 4                        ; sprite position is block*2 + 4 everywhere
    ld [hli], a
    ld a, b
    add a, a
    add a, 4
    ld [hl], a

    ; --- slot 7 one STEP right, in the same block's top-right quadrant ---
    ; This used to step a whole CELL inward - 2 blocks, because forest cells
    ; are 2 blocks apart - which put the pair FOUR tiles apart, and on a top
    ; or bottom edge it stepped VERTICALLY, so Jessie and James were not even
    ; on the same row. A block is two steps wide, so +1 on the sprite's MapX
    ; is all the "never stack" guarantee needs, and it keeps the partner
    ; inside the block the hideout already proved walkable instead of
    ; gambling on a neighbour. Same shape as the cave and the cemetery. Safe
    ; at the right edge: dead ends sit at odd block coords 1..17, so the
    ; worst case is b = 17, MapX 39 = tile 35, well inside the map.
    ld hl, wSprite07StateData2MapY
    ld a, c
    add a, a
    add a, 4
    ld [hli], a
    ld a, b
    add a, a
    add a, 5
    ld [hl], a

.syncPixels
    ; Both slots moved in MAP space; their SCREEN PIXEL copies are now stale.
    ; See StageEventSyncPairScreenPos for why that is not self-healing.
    ld d, 6
    farcall StageEventSyncPairScreenPos
    ret

; ============================================================
; PFPlaceStageEventArrival  (Phase 7 rollout)
; Forest's counterpart to the cave's PCPlaceStageEventArrival. Byte-for-byte
; the same coordinate math - the only difference is the entrance is a fixed
; literal here instead of an SRAM-staged value, since the forest only ever
; has one entrance position.
;
; The coordinate chain, since it crosses three units: the entrance is a
; BLOCK, a block is 2x2 STEPS, and a sprite's MapX/MapY field is STEP + 4.
; The player warps to the block's BOTTOM-LEFT quadrant (warp_event 18,35),
; so slot 6 takes the TOP-LEFT quadrant and slot 7 the TOP-RIGHT - both in
; the player's own block, which is walkable by definition because the
; player is standing in it.
;
; THIS WAS WRONG UNTIL 2026-09-17, the same block-vs-step confusion the
; cave had: blockY*2 + 3 is one step above the BLOCK, not above the
; player-in-the-block, so slot 6 landed in block (9,16) and slot 7 in
; (10,16) - neither of them carved.
; INPUT: d = entrance block X, e = entrance block Y. SRAM already closed.
; Clobbers a/hl.
; ============================================================
PFPlaceStageEventArrival:
    ld hl, wSprite06StateData2MapY
    ld a, e
    add a, a
    add a, 4                        ; blockY*2 + 4 = the block's TOP row
    ld [hli], a
    ld a, d
    add a, a
    add a, 4                        ; blockX*2 + 4 = top-LEFT, above the player
    ld [hl], a
    ld hl, wSprite07StateData2MapY
    ld a, e
    add a, a
    add a, 4                        ; same row as its partner
    ld [hli], a
    ld a, d
    add a, a
    add a, 5                        ; one STEP right: the same block's top-right
    ld [hl], a
    ret

; ============================================================
; PFApplyStageEventTrainers  (Phase 7 rollout)
; Thin shim so PFinalizeForest reaches the generic trainer patch in the
; "Stage Events" section, with d set to this map's base NPC slot (6, same as
; the cave - Forest and Cave are the only two stages using slots 6-7).
; ============================================================
PFApplyStageEventTrainers:
    ld d, 6
    farcall StageEventApplyTrainers
    ret

; ============================================================
; PFStageEventVanish  (Phase 7 rollout)
; Forest's counterpart to the cave's PCStageEventVanish - byte-for-byte the
; same dark-flash idiom, just calling PFPlaceStageEventNpcs (this file's own
; placement routine) instead of the cave's. See that routine's header for the
; full reasoning (lifted from Giovanni's disappear idiom, ordering is load
; bearing: the phase advances to HIDING BEFORE the reposition).
; Clobbers a/bc/de/hl.
; ============================================================
PFStageEventVanish::
    call GBFadeOutToBlack
    ld a, [wStageEvent]
    and ~STAGE_EVENT_PHASE_MASK & $ff
    or STAGE_EVENT_PHASE_HIDING << STAGE_EVENT_PHASE_SHIFT
    ld [wStageEvent], a
    call PFPlaceStageEventNpcs      ; now takes the hideout branch
    call UpdateSprites
    call Delay3
    ; End the ambush theme StageEventDoTheft started, while the screen is dark.
    ld a, [wStageEvent]
    and STAGE_EVENT_TYPE_MASK
    cp STAGE_EVENT_JESSIE_JAMES
    call z, PlayDefaultMusic
    call GBFadeInFromBlack
    ret

; ============================================================
; Clearings (PROCEDURAL_SUBROOMS_PLAN Phase F)
; ============================================================
; Hand-drawn pieces (data/maps/forest_clearings/*.clear, proven and generated
; by tools/forest_clearings.py) stamped over an aligned patch of the maze. The
; maze is a spanning tree and every piece's edge is proven internally connected
; with an open outer side on every edge block, so any patch keeps every path
; connected; the only cells to avoid are the entrance (and its sign) and the
; boss. Runs after PFRollExitIndex (the boss cell is known) and before
; PFScanForBall, which leaves clearing cells out of the dead-end list (so no
; ball, and no stage-event hideout, lands in a pond or a tree) and gives the
; clearing's ball the ball-0 slot.
;
; Generation-only state in sProcForestGenScratch bytes 72-79 (free once the
; maze algorithm's stack is dead; later passes use bytes 0-31). No new SRAM.
; (PF_CLEAR_* constants are defined at the top of this file: the ball scan
; above uses them, and EQUS aliases must exist before first use.)

INCLUDE "data/maps/forest_clearing_pieces.asm"

; SRAM open on bank 0 (the first-visit generation window). Clobbers a/bc/de/hl.
PFPlaceClearing:
	xor a
	ld [PF_CLEAR_KEY], a
IF NUM_FOREST_CLEARINGS > 0
	call Random
	cp PF_CLEAR_CHANCE
	ret nc
	ld c, NUM_FOREST_CLEARINGS
	call Rangerandom
	ld [PF_CLEAR_KEY], a             ; piece index, not live yet
	call PFClearingDescAddr
	ld a, [hli]
	ld [PF_CLEAR_W], a
	ld a, [hl]
	ld [PF_CLEAR_H], a
	ld a, PF_CLEAR_TRIES
	ld [PF_CLEAR_LEFT], a
.roll
	; Odd top-left so the piece starts on a cell; the far edge stays <= 17
	; (the last cell row/column), so (19 - size) / 2 positions per axis.
	ld a, [PF_CLEAR_W]
	ld b, a
	ld a, 19
	sub b
	srl a
	ld c, a
	call Rangerandom
	add a, a
	inc a
	ld [PF_CLEAR_X], a
	ld a, [PF_CLEAR_H]
	ld b, a
	ld a, 19
	sub b
	srl a
	ld c, a
	call Rangerandom
	add a, a
	inc a
	ld [PF_CLEAR_Y], a
	; Keep the entrance block, the sign in front of it and the boss clear.
	lb de, 9, 17
	call .covers
	jr c, .retry
	lb de, 9, 16
	call .covers
	jr c, .retry
	call .bossBlock                  ; d/e = boss block, or carry clear if none in range
	jr nc, .place
	call .covers
	jr nc, .place
.retry
	ld hl, PF_CLEAR_LEFT
	dec [hl]
	jr nz, .roll
	xor a
	ld [PF_CLEAR_KEY], a             ; no legal spot: no clearing this forest
	ret

.place
	ld a, [PF_CLEAR_KEY]
	call PFClearingDescAddr
	inc hl
	inc hl
	ld a, [PF_CLEAR_X]
	add [hl]
	ld [PF_CLEAR_BALLX], a
	inc hl
	ld a, [PF_CLEAR_Y]
	add [hl]
	ld [PF_CLEAR_BALLY], a
	ld a, [PF_CLEAR_KEY]
	or PF_CLEAR_LIVE
	ld [PF_CLEAR_KEY], a
	jp PFStampClearing

; In: d/e = a block. Out: carry set when the piece's rect covers it.
.covers
	ld a, [PF_CLEAR_X]
	ld b, a
	ld a, d
	sub b
	jr c, .no                        ; left of the piece
	ld b, a
	ld a, [PF_CLEAR_W]
	dec a
	cp b                             ; carry when W - 1 < d - X: right of it
	jr c, .no
	ld a, [PF_CLEAR_Y]
	ld b, a
	ld a, e
	sub b
	jr c, .no
	ld b, a
	ld a, [PF_CLEAR_H]
	dec a
	cp b
	jr c, .no
	scf
	ret
.no
	and a
	ret

; Out: carry set and d/e = the boss's block when it is a cell a piece could
; cover (north: (2 * exitI + 1, 1); west: (1, 2 * exitJ + 1)); carry clear for
; the east edge, where the boss stands on block 18, outside every piece.
.bossBlock
	ld a, [sProcForestExitI]
	add a, a
	inc a
	ld b, a
	ld a, [sProcForestExitEdge]
	and a
	jr z, .bossNorth
	dec a
	jr nz, .no
	lb de, 1, 0
	ld e, b
	scf
	ret
.bossNorth
	ld d, b
	ld e, 1
	scf
	ret
ENDC
	ret

; Writes the live clearing's piece over its rect (PF_CLEAR_*). Called twice:
; when the clearing is placed, and again right before the bake, because the
; passes in between (braid carving, floor and stump decor) write into maze
; cells, and the piece's cells are cells too. Measured before the second
; stamp: 11 of 69 clearings had a block changed (floor variants, a carved
; trunk, a $1B stump). Restamping ships exactly the art the tool proved.
; SRAM open on bank 0. Clobbers a/bc/de/hl.
PFStampClearing:
	ld a, [PF_CLEAR_KEY]
	bit 7, a
	ret z
	call PFClearingDescAddr
	inc hl
	inc hl
	inc hl
	inc hl
	ld a, [hli]
	ld h, [hl]
	ld l, a                          ; payload, row-major
	ld a, [PF_CLEAR_Y]
	ld [wBuffer + wPFCurY], a
	ld a, [PF_CLEAR_H]
	ld c, a
.row
	ld a, [PF_CLEAR_X]
	ld [wBuffer + wPFCurX], a
	ld a, [PF_CLEAR_W]
	ld b, a
.col
	ld a, [hli]
	push hl
	call PFWriteBlock                ; keeps a/bc, clobbers de/hl
	pop hl
	ld a, [wBuffer + wPFCurX]
	inc a
	ld [wBuffer + wPFCurX], a
	dec b
	jr nz, .col
	ld a, [wBuffer + wPFCurY]
	inc a
	ld [wBuffer + wPFCurY], a
	dec c
	jr nz, .row
	ret

; In: a = piece index (bit 7 ignored). Out: hl -> its descriptor. Keeps bc/de.
PFClearingDescAddr:
	push de
	and ~PF_CLEAR_LIVE & $FF
	ld l, a
	ld h, 0
	add hl, hl
	ld d, h
	ld e, l
	add hl, hl
	add hl, de                       ; * 6
	ASSERT PF_CLEAR_STRIDE == 6
	ld de, PFClearingPieces
	add hl, de
	pop de
	ret

; From PFScanForBall's dead-end collection. In: wPFCellCol/Row = the cell.
; Out: carry set when that cell's block lies in the clearing. Clobbers a/b/de.
PFCellInClearing:
	ld a, [PF_CLEAR_KEY]
	bit 7, a
	jr z, .no
	ld a, [wBuffer + wPFCellCol]
	add a, a
	inc a
	ld d, a
	ld a, [PF_CLEAR_X]
	ld b, a
	ld a, d
	sub b
	jr c, .no
	ld b, a
	ld a, [PF_CLEAR_W]
	dec a
	cp b
	jr c, .no
	ld a, [wBuffer + wPFCellRow]
	add a, a
	inc a
	ld d, a
	ld a, [PF_CLEAR_Y]
	ld b, a
	ld a, d
	sub b
	jr c, .no
	ld b, a
	ld a, [PF_CLEAR_H]
	dec a
	cp b
	jr c, .no
	scf
	ret
.no
	and a
	ret

; ============================================================
; Rest house (PROCEDURAL_SUBROOMS_PLAN Phase 4)
; ============================================================
; Every forest gets one rest house on a free door spot (all 28 taken is never
; seen; then the forest simply has none). The house stands over two TREE
; blocks (constants/forest_house_site_constants.asm), so it cuts no path.
; sProcForestItemGot - zeroed by PFPreloadForest, otherwise unused since the
; toggles took over ball hiding - keeps the spot as index + 1 in bits 0-4;
; scripts/ProceduralForest.asm owns bit 7. No new SRAM.

DEF PF_HOUSE_SITE_MASK EQU %00011111
	; The deep floor removes a house from the floor the coin did not pick
	; (custom_functions/forest_deep_floor.asm) with its own copies of these.
	ASSERT PF_HOUSE_SITE_MASK == FOREST_DEEP_HOUSE_MASK && PF_TREE == FOREST_DEEP_TREE
; Valid spots while PFPlaceHouse runs. Generation-only: bytes 0-31 hold the
; balls and dead ends, 72-79 the clearing.
DEF PF_HOUSE_LIST EQUS "sProcForestGenScratch + 32"
	ASSERT NUM_FOREST_HOUSE_SITES <= 40
	; The spot is kept as index + 1 in sProcForestItemGot bits 0-4.
	ASSERT NUM_FOREST_HOUSE_SITES <= PF_HOUSE_SITE_MASK

PFHouseSiteTable:
FOR n, NUM_FOREST_HOUSE_SITES
    db FOREST_HOUSE_SITE_{d:n}_X, FOREST_HOUSE_SITE_{d:n}_Y
ENDR

; The front cell must be one of these (all four quadrants walkable): walking
; out of the house steps the player down into its top-right quadrant.
PFHouseFrontFloors:
    db 1, 41, 27, $20, $22, $23, $24, $25, -1

; In: a = site index. Out: b = block x, c = block y. Keeps de.
PFHouseSiteXY:
    add a, a
    ld c, a
    ld b, 0
    ld hl, PFHouseSiteTable
    add hl, bc
    ld a, [hli]
    ld b, a
    ld c, [hl]
    ret

; PFPlaceHouse
; First visit, SRAM open on bank 0. Runs after every pass that changes blocks
; (braid, sign, exit, clearing restamp), so it judges the final map, and
; before the bake. Collects every valid spot, picks one uniformly, stamps the
; house and records the spot. Clobbers a/bc/de/hl.
PFPlaceHouse:
    ld a, [sProcForestItemGot]
    and ~PF_HOUSE_SITE_MASK
    ld [sProcForestItemGot], a
    ld de, PF_HOUSE_LIST
    ld c, 0                     ; site index
.site
    ld a, c
    cp FOREST_GROTTO_RESERVED_HOUSE_SITE
    jr z, .next                ; reserve one old door slot, without renumbering saves
    push bc
    push de
    ld a, c
    call PFHouseSiteXY
    call PFHouseSiteValid
    pop de
    pop bc
    jr nc, .next
    ld a, c
    ld [de], a
    inc de
.next
    inc c
    ld a, c
    cp NUM_FOREST_HOUSE_SITES
    jr c, .site
    ld a, e
    sub LOW(PF_HOUSE_LIST)      ; count (mod 256, so a page crossing is fine)
    ret z                       ; no free spot: no house in this forest
    ld c, a
    call Rangerandom            ; a = 0..count-1
    ld e, a
    ld d, 0
    ld hl, PF_HOUSE_LIST
    add hl, de
    ld a, [hl]                  ; the chosen site
    ld e, a
    inc a
    ld b, a
    ld a, [sProcForestItemGot]
    or b
    ld [sProcForestItemGot], a
    ld a, e
    call PFHouseSiteXY
    ld a, b
    ld [wBuffer + wPFCurX], a
    ld a, c
    ld [wBuffer + wPFCurY], a
    ld a, FOREST_HOUSE_LEFT_BLOCK
    call PFWriteBlock
    ld a, [wBuffer + wPFCurX]
    inc a
    ld [wBuffer + wPFCurX], a
    ld a, FOREST_HOUSE_RIGHT_BLOCK
    jp PFWriteBlock

; In: b = block x, c = block y of the house's left half. Out: carry = the
; house may stand here: both blocks are plain trees, the cell below is plain
; floor, and nothing stands in that cell (a ball, the boss) or within one cell
; of the stage-event hideout (its NPC pair). Clobbers a/de/hl.
PFHouseSiteValid:
    ld a, b
    ld [wBuffer + wPFCurX], a
    ld a, c
    ld [wBuffer + wPFCurY], a
    call PFReadBlock            ; keeps bc
    cp PF_TREE
    jr nz, .no
    ld a, b
    inc a
    ld [wBuffer + wPFCurX], a
    call PFReadBlock
    cp PF_TREE
    jr nz, .no
    ld a, b
    ld [wBuffer + wPFCurX], a
    inc c                       ; c = the front cell's row
    ld a, c
    ld [wBuffer + wPFCurY], a
    call PFReadBlock
    ld d, a
    ld hl, PFHouseFrontFloors
.floor
    ld a, [hli]
    cp -1
    jr z, .no
    cp d
    jr nz, .floor
    ; The four balls, still block X,Y pairs in scratch 0-7 before the bake.
    ld hl, sProcForestGenScratch
    ld d, 4
.ball
    ld a, [hli]
    cp b
    ld a, [hli]
    jr nz, .nextBall
    cp c
    jr z, .no
.nextBall
    dec d
    jr nz, .ball
    call PFBossCell
    ld a, d
    cp b
    jr nz, .notBoss
    ld a, e
    cp c
    jr z, .no
.notBoss
    ld a, [sStageEventHideoutX]
    sub b
    jr nc, .dxPositive
    cpl
    inc a
.dxPositive
    cp 3
    jr nc, .yes
    ld a, [sStageEventHideoutY]
    sub c
    jr nc, .dyPositive
    cpl
    inc a
.dyPositive
    cp 3
    jr c, .no
.yes
    scf
    ret
.no
    and a
    ret

; Out: d = block x, e = block y of the boss's cell (one cell inward from the
; exit; see PFinalizeForest's .bossNorth/.bossNotNorth). Keeps bc.
PFBossCell:
    ld a, [sProcForestExitI]
    add a, a
    inc a                       ; 2i+1
    ld e, a
    ld a, [sProcForestExitEdge]
    and a
    jr nz, .side
    ld d, e
    ld e, 1
    ret
.side
    cp 1
    ld d, 1
    ret z
    ld d, 17
    ret

; PFArmHouseDoor
; Every load, SRAM open on bank 0, after LoadMapHeader filled wWarpEntries from
; ROM. Disarms every door warp but this forest's (no house: all of them).
; Clobbers a/bc/de/hl.
PFArmHouseDoor:
    ; Re-select bank 0: the boss-level farcall sits between the caller's SRAM
    ; open and here (RARE LENS lesson, see the top of PFinalizeForest).
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    xor a
    ld [rRAMB], a
    ld a, [sProcForestItemGot]
    and PF_HOUSE_SITE_MASK
    ld c, a                     ; site + 1, 0 = no house
    ld hl, wWarpEntries + FOREST_FIRST_HOUSE_WARP * 4
    ld de, 4
    ld b, 1
.loop
    ld a, b
    cp c
    jr z, .keep
    ld [hl], FOREST_HOUSE_NONE  ; Y off the map
.keep
    add hl, de
    inc b
    ld a, b
    cp NUM_FOREST_HOUSE_SITES + 1
    jr c, .loop
    ret

; PFRestHouseRollResidents
; Once per forest, at generation: who is home in this forest's rest house.
; Toggle flags persist across warps, so this holds until the next forest. Each
; resident is in on PF_REST_HOUSE_CHANCE (the lobby's ~1/3), every one in
; Debug mode, like LobbyRollNPC. (6,6) is one spot for two residents, the
; rental official and the healing clerk: when both roll in, a coin decides.
; The Money Match gambler is always in. Clobbers a/bc/de/hl.
DEF PF_REST_HOUSE_CHANCE EQU 85
PFRestHouseRollResidents:
    ld a, TOGGLE_PFRESTHOUSE_CLERK_STOCK
    call .roll
    ld a, TOGGLE_PFRESTHOUSE_MOVE_TUTOR
    call .roll
    ld a, TOGGLE_PFRESTHOUSE_TRADER
    call .roll
    ld a, TOGGLE_PFRESTHOUSE_SALESMAN
    call .roll
    ld a, TOGGLE_PFRESTHOUSE_GAMBLER
    ld b, $FF
    call .set
    call .chance
    sbc a                       ; $FF = rolled in
    ld d, a                     ; d = rental official
    call .chance
    sbc a
    ld e, a                     ; e = healing clerk
    and d
    jr z, .apply
    call Random
    rrca
    jr c, .keepRental
    ld d, 0
    jr .apply
.keepRental
    ld e, 0
.apply
    ld a, TOGGLE_PFRESTHOUSE_RENTAL_OFFICIAL
    ld b, d
    call .set
    ld a, TOGGLE_PFRESTHOUSE_CLERK_HEALING
    ld b, e
    jr .set

; Out: carry = in this forest.
.chance
    ld a, [wStatusFlags6]
    bit BIT_DEBUG_MODE, a
    scf
    ret nz
    call Random
    cp PF_REST_HOUSE_CHANCE
    ret

; In: a = toggle.
.roll
    push af
    call .chance
    sbc a
    ld b, a
    pop af
    ; fall through
; In: a = toggle, b = $FF in (shown), 0 out (hidden). Keeps de.
.set
    push de
    ld c, a
    ld a, b
    and a
    ld b, FLAG_RESET            ; flag clear = shown
    jr nz, .write
    ld b, FLAG_SET
.write
    ld hl, wToggleableObjectFlags
    predef FlagActionPredef
    pop de
    ret

; PFRestHouseLoad
; ProcStageLoadDispatch, every load of the rest house: point its way out at
; this forest's door. With no house recorded the ROM default (the forest's
; entrance) stands.
PFRestHouseLoad::
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    xor a
    ld [rRAMB], a
    ld a, [sProcForestItemGot]
    and PF_HOUSE_SITE_MASK
    ld b, a
    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a
    ld a, b
    and a
    ret z
    add FOREST_FIRST_HOUSE_WARP - 1 ; warp index of site b - 1 (0-based)
    ld [wWarpEntries + 2], a
    ld [wWarpEntries + 4 + 2], a
    ret

; Offers, rolled once per forest like the lobby rolls them once per visit. The
; salesman and the trader use the lobby's own WRAM (wroguenpc*), which the
; lobby re-rolls on every entry, and the only way out of a forest is back to
; the lobby. The clerks' lists go in the forest's generation scratch, which
; nothing reads between the bake and the next forest's generation: the
; lobby's mart buffers share a UNION with wProcForestWildBudget, so a list
; built there would cost the forest its wild budget.
DEF PF_HOUSE_MART_LEN EQU 12        ; count, 10 items, $FF (LoadItemList's format)
DEF PF_HOUSE_MART_HEALING EQUS "sProcForestGenScratch + 40"
DEF PF_HOUSE_MART_STOCK   EQUS "sProcForestGenScratch + 52"
	ASSERT 52 + PF_HOUSE_MART_LEN <= 72, "house marts must stay below the clearing record (72-79)"

; PFRestHouseRollOffers
; First visit, after the bake. Leaves SRAM open on bank 0 (the caller writes
; sProcForestBaked next). Clobbers everything.
PFRestHouseRollOffers:
    ld c, TRADE_FOR_RANDOM
    ld b, FLAG_RESET
    ld hl, wCompletedInGameTradeFlags
    predef FlagActionPredef
    ResetEvent EVENT_BOUGHT_POKEMON
    farcall PCPokemonSalesmanSetup
    ; Both setups use wroguenpctradename as scratch; the trader goes last so
    ; its offer owns the trade nickname (the lobby's own order).
    farcall PCTraderSuperNerdSetup
    ld de, wItemList + 1
    farcall Random_Healing_Mart_Selection
    ld de, PF_HOUSE_MART_HEALING
    call .store
    ld de, wItemList + 1
    farcall Random_StatTM_Mart_Selection
    ld de, PF_HOUSE_MART_STOCK
.store
    ; The item rolls can leave SRAM closed on bank 1 (RARE LENS).
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    xor a
    ld [rRAMB], a
    ld a, PF_HOUSE_MART_LEN - 2     ; 10 items
    ld [de], a
    inc de
    ld hl, wItemList + 1
    ld bc, PF_HOUSE_MART_LEN - 1
    jp CopyData

; PFRestHouseRunMart
; A house clerk's mart, from its text_asm. In: e = 0 healing list, 1 stock
; list. LoadItemList copies the list into wItemList and the mart works from
; that copy only, so the list can come straight out of SRAM. What
; DisplayPokemartDialogue does, minus its jump to AfterDisplayingTextID: the
; caller ends the text with TextScriptEnd.
PFRestHouseRunMart::
    push de
    ld hl, PokemartGreetingText
    call PrintText
    pop de
    ld hl, PF_HOUSE_MART_HEALING
    ld a, e
    and a
    jr z, .open
    ld hl, PF_HOUSE_MART_STOCK
.open
    ld a, RAMG_SRAM_ENABLE
    ld [rRAMG], a
    ld a, BMODE_ADVANCED
    ld [rBMODE], a
    xor a
    ld [rRAMB], a
    ld a, [hl]
    cp PF_HOUSE_MART_LEN - 2
    call z, LoadItemList            ; anything else: never rolled (a save from before the house)
    ld a, BMODE_SIMPLE
    ld [rBMODE], a
    ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
    ld [rRAMG], a
    ret nz
    ld a, PRICEDITEMLISTMENU
    ld [wListMenuID], a
    farcall DisplayPokemartDialogue_
    ret
