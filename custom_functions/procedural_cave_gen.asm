; custom_functions/procedural_cave_gen.asm
;
; Runtime procedural cave generator for ProceduralCave1.
;
; Called once per map load via homecall from LoadMapData (home/overworld.asm,
; verified bank 00/HOME), right after LoadTileBlockMap has copied the static
; 20x20 template (Prototype B border kit + top_level_fill interior, see
; maps/ProceduralCave1.blk) into wOverworldMap, and before LoadCurrentMapView
; converts wOverworldMap into the visible VRAM tilemap.
;
; wOverworldMap stores one byte per block, row-major, with a MAP_BORDER=3
; block pad on every side (see home/overworld.asm LoadTileBlockMap). So cell
; (x,y) for this fixed 20x20 map lives at:
;   wOverworldMap + MAP_BORDER + x + (y + MAP_BORDER) * (PC_SIZE + MAP_BORDER*2)
;   = wOverworldMap + 3 + x + (y+3)*26 = wOverworldMap + 81 + x + y*26
;
; Design (see Red Rogue Files/cavern-blockset-classification.md for the full
; block catalog this draws from):
;   - entrance: random point on one of the 4 edges
;   - 5 target points on the other 3 edges; exactly one is the exit
;   - decorate interior fill cells with obstacle blocks before carving, so
;     carving always overwrites any obstacle that lands on the path
;   - wobble-walk from entrance to each target, carving floor as it goes
;   - entrance/exit get a boundary opening + their wWarpEntries Y/X patched;
;     the other 4 targets dead-end against the inside face of the wall

SECTION "ProceduralCaveGen", ROMX

DEF PC_SIZE    EQU 20  ; map width/height in blocks
DEF PC_STRIDE  EQU 26  ; PC_SIZE + MAP_BORDER*2
DEF PC_BASE    EQU 81  ; MAP_BORDER + MAP_BORDER*PC_STRIDE

DEF PC_BLOCK_FLOOR    EQU 1
DEF PC_BLOCK_ENTRANCE EQU 36  ; distinct floor variant used for the entrance cell only
DEF PC_BLOCK_SIGN     EQU 42  ; the entrance sign, always at block (9,17)
DEF PC_COLD_CAVE_PERCENT EQU 33 ; exact percent, not rounded one-third
ASSERT PC_COLD_CAVE_PERCENT >= 0 && PC_COLD_CAVE_PERCENT <= 100
DEF PC_BLOCK_WATER    EQU 118 ; river obstacle (PCCarveRiver) - confirmed impassable
                               ; (raw tile $14, not in Cavern_Coll) via direct .bst
                               ; decode, see PCCarveRiver's header comment
; Temporary sentinel used ONLY during PCAutotilePass's peninsula fix (see
; the comment there) - confirmed via a real before/after memory dump
; (2026-06-25) that writing PC_BLOCK_FLOOR directly during the main sweep
; let later-scanned cells mistake a JUST-converted cell for genuine
; pre-existing floor, cascading false peninsula triggers down a row. This
; value is never floor-like to PCClassifyCell during the main sweep, so it
; can't cascade; a cleanup pass at the end converts every leftover sentinel
; to real floor once the whole sweep (which can no longer see it) is done.
DEF PC_BLOCK_PENDING_FLOOR EQU 255

DEF PC_EDGE_TOP    EQU 0    ; procedural cave edge top of map, ect
DEF PC_EDGE_BOTTOM EQU 1
DEF PC_EDGE_LEFT   EQU 2
DEF PC_EDGE_RIGHT  EQU 3

DEF NUM_PC_OBSTACLES EQU 2  ; PCObstacleTable - 117 moved to its own pass, see PCDecorateLast
DEF NUM_PC_ROCKS     EQU 7  ; PCRockTable - stray-corner fallback decoration
DEF NUM_PC_LADDER_IDS EQU 3 ; PCLadderTable - exit warp ladder tile, 35 deliberately excluded

DEF PC_RIVER_START_TRIES EQU 8 ; PCCarveRiver start-point rolls before giving up

; Scratch storage: WRAM0 has no free bytes left for a new dedicated section
; (confirmed via the linker map), so this borrows wBuffer (ram/wram.asm,
; generic 30-byte scratch already reused by many unrelated one-off systems).
; Safe here because the whole generator runs as one atomic, non-reentrant
; pass between LoadTileBlockMap and LoadCurrentMapView - nothing else touches
; wBuffer during that window.
;
; WATCH ITEM: if something unrelated misbehaves right after a map load (a
; naming screen, trade animation, or anything else that also borrows
; wBuffer), suspect this reuse first. These are plain numeric offsets, NOT
; addresses - every use site below references them as [wBuffer + offset],
; since wBuffer's actual address isn't known until link time and DEF/EQU
; can't fold a cross-file link-time symbol into a constant.
DEF wProcCaveEntranceX    EQU 0
DEF wProcCaveEntranceY    EQU 1
DEF wProcCaveEntranceEdge EQU 2
DEF wProcCaveExitX        EQU 3
DEF wProcCaveExitY        EQU 4
DEF wProcCaveExitIndex    EQU 5
DEF wProcCaveTargetX      EQU 6
DEF wProcCaveTargetY      EQU 7
; PCRecheckNeighbors reuses these same two offsets (6/7) as its own
; save-slot for "which cell just got escalated to floor" - safe because
; by the time PCAutotilePass's Pass B runs, carving (the only other user
; of TargetX/Y) is long finished, and nothing after Pass B reads
; TargetX/Y again (confirmed: PCPlaceWildAreaItems was redesigned to
; sample fresh floor cells instead of using these). NOT safe to also
; reuse DX/DY here, despite them looking "free" the same way - PCRecheck-
; Neighbors calls PCClassifyCell/PCVerifyCorner per neighbor, and BOTH of
; those use DX/DY as THEIR OWN scratch, which would clobber an outer
; loop's saved position if it also lived in DX/DY.
DEF wProcCaveRecheckX     EQU 6
DEF wProcCaveRecheckY     EQU 7
DEF wProcCaveCurX         EQU 8
DEF wProcCaveCurY         EQU 9
DEF wProcCaveMaxSteps     EQU 10
DEF wProcCaveEdge         EQU 11
DEF wProcCaveOffset       EQU 12
; PCCarveRiver's walk reuses those same two bytes as its previous-cell save
; slots. Safe, and checked rather than assumed: Edge/Offset exist only to feed
; PCEdgePoint, PCCarveRiver has already called it for both endpoints before the
; walk starts, and nothing the walk calls (PCStep, PCNearClaimed, PCReadCell,
; PCWriteCell, PCIsClaimedCarry) reads or writes offset 11 or 12. They are NOT
; free generally - PCPlaceDropIn aliases the same bytes for its own scratch,
; which is fine because it runs much later. wBuffer is fully allocated (0-29),
; so a dedicated pair was not an option.
DEF wProcCaveRiverPrevX   EQU wProcCaveEdge
DEF wProcCaveRiverPrevY   EQU wProcCaveOffset
DEF wProcCaveDX           EQU 13
DEF wProcCaveDY           EQU 14
DEF wProcCaveLoopI        EQU 15
DEF wProcCaveLoopX        EQU 16
DEF wProcCaveLoopY        EQU 17
; 1E: the exit-distance re-roll budget, live only inside the target loop's
; exit iteration - between PCRollTargetPoint and PCBossFarEnough, neither of
; which touches offset 16. LoopX's own users are all in PCAutotilePass's Pass
; C (line 3800-odd), which runs after every walk is carved, so this is the
; same write-before-read donor argument the river's bounding box uses.
DEF wProcCaveBossDistRetry EQU wProcCaveLoopX
; offsets 19/20/21 (SaveY, BulgeX/Y) were used by an earlier live-during-
; carving autotiling design, now removed - see the note above
; PCAutotilePass for why. Free again; reuse before adding new offsets.
DEF wProcCaveLadderOffset EQU 19  ; 0 or 1 - sub-tile remainder for the exit ladder's
                                  ; wWarpEntries position, set by PCPlaceExitLadder
                                  ; based on which ID got picked - see that function.
DEF wProcCaveItemCounter  EQU 20  ; PCPlaceWildAreaItems: 0-3, which of the 4 wild
                                  ; area pokeballs (sprite slots 1-4, wRogueItem/2/3/4)
                                  ; is currently being placed.
DEF wProcCaveItemTemp     EQU 3   ; PCPlaceWildAreaItems: 4 bytes (3-6), each ball's
                                  ; rolled item ID. All 4 are written out to
                                  ; wRogueItem/2/3/4 together AFTER the loop - rolling
                                  ; into wRogueItem directly per ball is broken because
                                  ; Random_Item_Selection always writes wRogueItem (=
                                  ; slot 0's storage), clobbering earlier balls. Reuses
                                  ; Exit/Target scratch (3-6), already consumed by the
                                  ; warp patch + boss position before items run.
DEF wProcCaveItemRetry    EQU 7   ; PCPlaceWildAreaItems: dedup re-roll budget (offset 7
                                  ; = TargetY, free during item placement).
; PCPlaceWildAreaItems: the exit cell, where the boss stands, snapshotted so a
; candidate ball can be rejected for landing on top of it.
;
; It CANNOT just read wProcCaveExitX/Y: wProcCaveItemTemp aliases offsets 3-6
; and starts filling them with rolled item IDs from ball 0's accept onward, so
; from ball 1 those two bytes hold item data, not coordinates. Snapshotted from
; the SRAM mirror instead, before this routine closes SRAM.
;
; Offsets 21 and 29 are the only two bytes in the cave's overlay allocated to
; nothing at all - both are disabled margin experiments (see the commented-out
; DEFs below).
DEF wProcCaveBossX        EQU 21
DEF wProcCaveBossY        EQU 29
; PCCarveRiver's bounding box, consumed by PCAutotileRiverEdges (2026-09-16,
; Phase 6). The walk records the min/max X/Y of every cell it actually writes;
; the edge pass then sweeps that rectangle grown by 2 instead of the whole
; 400-cell grid. See PCAutotileRiverEdges' header for the measurements and for
; why 2 is the right margin.
;
; ALIASING, checked rather than assumed. wBuffer is fully allocated (0-29), so
; these had to come from somewhere. All four donors belong to phases that run
; strictly AFTER the river, and all four are write-before-read there:
;   19 wProcCaveLadderOffset - written by PCPlaceExitLadder, the very next call
;   20 wProcCaveItemCounter  - PCPlaceWildAreaItems, later still
;   21 wProcCaveBossX        - same routine
;   29 wProcCaveBossY        - same routine
; Nothing between PCCarveRiver's entry and PCAutotileRiverEdges' return reads
; any of them (grepped: every use site is at line 1192 or beyond, inside those
; two routines). The reverse direction is safe too - this pass is finished with
; the box before PCPlaceExitLadder's first write to offset 19.
;
; PCFinalizeCaveFast is NOT a concern: it replays an already-baked map and
; never calls PCCarveRiver or PCAutotileRiverEdges at all, so the box can never
; be read uninitialised. It does write offset 19 (the staged ladder offset),
; which is exactly the donor-phase use above.
DEF wProcCaveRiverMinX    EQU wProcCaveLadderOffset
DEF wProcCaveRiverMaxX    EQU wProcCaveItemCounter
DEF wProcCaveRiverMinY    EQU wProcCaveBossX
DEF wProcCaveRiverMaxY    EQU wProcCaveBossY
; MinX/MinY hold this while no water has been written yet. Real coordinates are
; 0-19, so it can never collide with one, and PCAutotileRiverEdges returns
; immediately when it sees it - a cave whose river never carved anything now
; skips three full sweeps instead of running them over a grid with no water in
; it. PCCarveRiver can genuinely end that way: it gives up after
; PC_RIVER_START_TRIES rejected start rolls.
DEF PC_RIVER_NO_BOX       EQU $ff
; --- Pass C position list (2026-09-16, Phase 6 follow-up) ---
; PCAutotilePass's Pass C used to re-sweep all 400 cells to put cosmetic edges
; around PCRockTable boulders. Measured: 10.91 frames, 29% of PCAutotilePass and
; 20% of the whole cave finalize, to change 7.1 cells - nine times worse per cell
; than Pass B. Pass B now records each position Pass C could possibly react to,
; and Pass C walks the 3x3 around each one instead of the grid.
;
; TWO KINDS OF POSITION, and the second one is the whole reason this is a list
; rather than the river's cheap bounding box:
;   1. Rocks, written by PCVerifyCorner's stray-corner fallback. 98.5% of the
;      work, and the advertised job.
;   2. Cells Pass B escalates to floor mid-sweep (the PCRecheckNeighbors call
;      site). These are why Pass C is ALSO, undocumented until now, repairing
;      Pass B's own order-dependent output: a straight edge classified before
;      the floor beside it existed is a real corner by the time Pass C runs, and
;      Pass C silently upgrades it. Measured 7 times in 64 caves. Dropping that
;      repair leaves a visible notch in the wall trim where a corridor turns, so
;      it is tracked, not discarded.
; tools/pyboy_smoke/audit_cave_passc_locality.py is the contract: 470
; conversions over 64 caves, 463 next to a rock, 7 next to an escalation, ZERO
; next to neither.
;
; Chebyshev 1, not the river's 2, because Pass C cannot cascade: it writes only
; edge/corner IDs and PCIsFloorLike does not count those as floor-like, so no
; conversion it makes can change another cell's classification. That also makes
; it order-independent and idempotent, which is what lets neighbouring entries'
; 3x3 windows overlap and revisit a cell without changing the result.
;
; STORAGE: the first 50 bytes of sProcCaveStagingBuffer, which is dead for the
; whole of finalize. PCPreloadCave fills all 600 bytes with plain fill (25), but
; both the blit (PCFinalizeCave) and the bake (end of the same routine) work at
; +PC_BASE only, so offsets 0-80 are written once at preload and never read -
; 81 bytes, exactly the size of the Forest's and Facility's gen scratch. Nothing
; reads them back here, and off-grid classification reads land in wOverworldMap's
; border pad, not this buffer, because wProcCaveTargetBase points at wOverworldMap
; throughout finalize. SRAM is closed during PCAutotilePass, so every access
; below opens and closes it around itself.
DEF PC_PASSC_CAP          EQU 24  ; entries; measured max is 14 (rocks + escalations)
DEF PC_PASSC_LIST         EQU 0   ; PC_PASSC_CAP * 2 bytes, X,Y interleaved
DEF PC_PASSC_COUNT        EQU PC_PASSC_LIST + PC_PASSC_CAP * 2
DEF PC_PASSC_OVERFLOW     EQU PC_PASSC_COUNT + 1  ; non-zero = list full, Pass C
                                                  ; falls back to the full sweep
                                                  ; so an unusual cave can only
                                                  ; ever cost time, never a tile
ASSERT PC_PASSC_OVERFLOW < PC_BASE, "Pass C list runs into the staged map area"
; Pass C's own scratch, all free while PCAutotilePass runs: offset 5 is
; wProcCaveExitIndex (written and read only inside PCPreloadCave), 10 and 11 are
; the river's MaxSteps/Edge, and the river runs after PCAutotilePass returns.
; None of them is touched by PCClassifyCell (DX/DY/Flags), PCVerifyCorner (the
; same) or PCCountFloorNeighbors (Count/CountX/CountY).
DEF wProcCavePassCIdx     EQU 5
DEF wProcCavePassCAnchorX EQU 10
DEF wProcCavePassCAnchorY EQU 11
DEF wProcCaveBallPos      EQU 10  ; PCPlaceWildAreaItems: 8 bytes, X/Y interleaved for
                                  ; each of the 4 already-placed balls (offset+i*2 = X,
                                  ; +i*2+1 = Y) - used to reject new candidates that
                                  ; land too close to one already placed. Reuses
                                  ; MaxSteps/Edge/Offset/DX/DY/LoopI/LoopX/LoopY
                                  ; (offsets 10-17) - all carving-phase-only scratch,
                                  ; long finished by the time this runs (last thing
                                  ; GenerateProceduralCave does).
DEF PC_ITEM_MIN_DIST      EQU 4   ; PCPlaceWildAreaItems: minimum Chebyshev distance
                                  ; (max(|dx|,|dy|)) a candidate must keep from the
                                  ; entrance and from every already-placed ball.

; --- the boss must not be next door (1E, 2026-09-22) ----------------------
; The boss is not placed by a search at all: it stands on the EXIT ladder
; (PCPlaceBoss snapshots sProcCaveStagingExitX/Y), so constraining the exit is
; what constrains the boss. Until now the only thing keeping it away was
; PCOtherEdgesTable excluding the entrance's own edge, which still allowed the
; near corners.
;
; The candidate set is exactly 3 edges x 18 offsets = 54, and the entrance is
; pinned at block (9,19) on the BOTTOM edge, so every distance is known:
;   TOP   (y=0),  x=1..18: |x-9| + 19  -> 19..28
;   LEFT  (x=0),  y=1..18: 9 + (19-y)  -> 10..27
;   RIGHT (x=19), y=1..18: 10 + (19-y) -> 11..28
; The old minimum was 10, at the left/right near corners. A floor of 20 keeps
; 34 of the 54: 17 TOP (every x but 9), 8 LEFT (y<=8), 9 RIGHT (y<=9). The
; maximum achievable is 28, so a floor above that would be unsatisfiable.
DEF PC_BOSS_MIN_DIST      EQU 20  ; minimum Manhattan distance, entrance to exit

; Re-roll budget, NOT a spin. 34/54 of candidates pass, so a single roll
; succeeds ~63% of the time and eight consecutive failures are about one cave
; in 2,800; on that cave the last candidate is accepted as-is. PCPreloadCave
; runs inside a double-speed window during LoadMapData, so an unbounded retry
; is not an option - this is the same budget-then-accept idiom
; PCPlaceWildAreaItems uses for its ball spacing.
DEF PC_BOSS_DIST_TRIES    EQU 8
DEF wProcCaveIncludeRocks EQU 18  ; toggle read by PCClassifyCell's floor-check -
                                  ; see PCIsFloorLike. 0 (default) = only real
                                  ; floor/entrance count; set to 1 only during
                                  ; PCAutotilePass's Pass C, which treats
                                  ; PCRockTable IDs as floor-like too, purely
                                  ; for cosmetic edge placement around rocks -
                                  ; rocks are NOT passable, so this must never
                                  ; be allowed to trigger the peninsula rule's
                                  ; floor escalation (Pass C's caller guards
                                  ; against that explicitly, see its comment).
                                  ; ALSO reused (long after autotiling is done) by
                                  ; PCPlaceWildAreaItems as a spacing-retry budget -
                                  ; counts down attempts to find a well-spaced
                                  ; candidate before giving up and accepting a
                                  ; closer-than-ideal (but still real-floor) one.
DEF wProcCaveFlags        EQU 22  ; PCClassifyCell's own scratch - must NOT reuse
                                  ; LoopI, which is live across PCCarveOne in the
                                  ; outer target loop in GenerateProceduralCave.
                                  ; ALSO safely reused by PCVerifyCorner (called
                                  ; only after PCClassifyCell has fully returned).
DEF wProcCaveIncludeWater EQU 26  ; toggle read by PCIsFloorLike, same pattern as
                                  ; wProcCaveIncludeRocks but for PC_BLOCK_WATER -
                                  ; 0 (default) = water never counts as floor-like;
                                  ; set to 1 only during PCAutotileRiverEdges, which
                                  ; gives water the same edge/corner treatment
                                  ; PCAutotilePass gives floor, reusing the exact
                                  ; same IDs (21/24/26/29/22/20/30/28) per the
                                  ; explicit instruction.
DEF wProcCaveCount        EQU 23  ; PCCountFloorNeighbors' running tally
DEF wProcCaveCountX       EQU 24  ; PCCountFloorNeighbors' own save slots - must
DEF wProcCaveCountY       EQU 25  ; NOT reuse DX/DY, which PCVerifyCorner (its
                                  ; only caller) is using for its OWN save at the
                                  ; same time

; PCPlaceWildAreaItems: the stage-event hideout cell, snapshotted from SRAM in
; the same open-SRAM window as wProcCaveBossX/Y above, so a candidate ball can
; be rejected for landing on top of the villain.
;
; WHY THIS EXISTS. The item placer rejects candidates near the entrance, near
; the exit/boss and near each other, but knew nothing about the hideout.
; Measured with audit_cave_hideout.py over 400 caves: 20 caves (5.0%) put a
; pokeball on the villain's exact cell. Same exact-overlap class as the forest
; ball/boss bug Phase 1 fixed, and far more frequent than it was.
;
; ALIASING, checked rather than assumed, in this file's usual style. Both
; donors belong to the AUTOTILE phase, which is completely finished before item
; placement begins (see PCPlaceWildAreaItems' header: it runs last, after
; carving, autotiling, decoration and the exit ladder have all permanently
; settled):
;   22 wProcCaveFlags  - PCClassifyCell / PCVerifyCorner
;   23 wProcCaveCount  - PCCountFloorNeighbors' running tally
; Neither routine is reachable from anything PCPlaceWildAreaItems calls
; (Rangerandom, PCReadCell, PCFloorTouchesWater, PCItemTooClose, PCAbs,
; Random_Item_Selection). PCPlaceDropIn, the one phase that runs later, aliases
; offsets 0-15 and never reaches up here.
;
; Verified by measurement and not only by that reading: the collision count has
; to drop to 0/400. If either byte were being clobbered mid-loop the rejection
; would silently stop working and the count would sit near 20.
DEF wProcCaveHideoutX     EQU wProcCaveFlags
DEF wProcCaveHideoutY     EQU wProcCaveCount

; PCPlaceDropIn scratch - runs absolute LAST in GenerateProceduralCave, so
; every offset below is long finished with by every earlier phase; freely
; reuses EntranceX/Y/Edge/ExitX/Y/Index/TargetX/Y (0-7) and Edge/Offset/DX/
; DY/LoopI (11-15), same "reuse, don't grow" discipline as wProcCaveBallPos.
DEF wProcCaveDropInIdx        EQU 0
DEF wProcCaveDropInW          EQU 1
DEF wProcCaveDropInH          EQU 2
DEF wProcCaveDropInBG         EQU 3
DEF wProcCaveDropInBuf        EQU 4
DEF wProcCaveDropInTotalW     EQU 5
DEF wProcCaveDropInTotalH     EQU 6
DEF wProcCaveDropInMaxOXRange EQU 7
DEF wProcCaveDropInMaxOYRange EQU 11
DEF wProcCaveDropInOX         EQU 12
DEF wProcCaveDropInOY         EQU 13
DEF wProcCaveDropInRow        EQU 14
DEF wProcCaveDropInCol        EQU 15
; PRELOAD PROTOTYPE 2026-06-27: dedicated, NEVER-reused-mid-generation
; slot (unlike almost everything else in this scratch area) - every
; single PCReadCell/PCWriteCell call depends on this holding the correct
; target base for the cell's WHOLE duration, whether that's the real
; wOverworldMap (direct generation) or the temporary WRAM staging buffer
; (preload prototype - see wProcCaveStagingBuffer in ram/wram.asm).
; DEF wProcCaveWidthMargin EQU 21  ; EXPERIMENT (disabled): random X right-margin
; DEF wProcCaveTopMargin   EQU 29  ; EXPERIMENT (disabled): random Y north-margin
; See Red Rogue Files/size-randomization-notes.md for findings and next steps.
DEF wProcCaveTargetBase       EQU 27 ; 2 bytes (27,28) - low,high

; --- wBuffer bounds ---
; wBuffer is 30 bytes (ram/wram.asm). This overlay is EXACTLY full: it uses
; offsets 0-29 inclusive, so there is no spare byte for a future DEF. Anything
; added past 29 spills out of the arena and into the next member of wBuffer's
; UNION (wEvoOldSpecies/wEvoNewSpecies/wEvoMonTileOffset/wEvoCancelled), which
; assembles clean and corrupts at runtime. Every new DEF added above needs a
; line here too, at least for the offset it lands on.
ASSERT wProcCaveBossY          < 30, "cave wBuffer overlay overflows the 30-byte arena"
ASSERT wProcCaveCountY         < 30, "cave wBuffer overlay overflows the 30-byte arena"
ASSERT wProcCaveIncludeWater   < 30, "cave wBuffer overlay overflows the 30-byte arena"
ASSERT wProcCaveRiverMaxY      < 30, "cave wBuffer overlay overflows the 30-byte arena"
ASSERT wProcCaveBallPos + 8    <= 30, "wProcCaveBallPos (8 bytes) runs past wBuffer"
ASSERT wProcCaveItemTemp + 4   <= 30, "wProcCaveItemTemp (4 bytes) runs past wBuffer"
ASSERT wProcCaveTargetBase + 2 <= 30, "wProcCaveTargetBase (2 bytes) runs past wBuffer"

; ============================================================
; GenerateProceduralCave
; Entry point. See header comment for the hook site and call convention.
; ============================================================
; ============================================================
; PCPreloadCave (PRELOAD PROTOTYPE 2026-06-27, renamed from
; GenerateProceduralCave - see PCFinalizeCave further down for the half
; that was split out)
; The "safe to preload" half of cave generation - runs while the player
; may still be standing in Pallet Town (see home/overworld.asm's
; LoadMapData hook), so touches ONLY the staging buffer/metadata
; (wProcCaveStagingBuffer and friends, ram/wram.asm) and dedicated,
; not-currently-shared scratch (wBuffer, wRoguePokemon1, wRogueItem) -
; NEVER wOverworldMap, wWarpEntries, wSprite01StateData2MapY, or
; wMapSpriteExtraData directly, all of which are live, shared engine
; state for whatever map is actually loaded right now (Pallet Town's
; own warps/NPCs while the player is standing in it). PCFinalizeCave
; applies everything deferred here, at actual warp-in time.
;
; KNOWN SIMPLIFICATION, deliberate for this prototype: assumes a preload
; always completes before the player reaches the warp - no fallback path
; (e.g. direct generation) if they somehow reach it first. Fine for the
; controlled test scenario this was built for; revisit before any real
; use.
; ============================================================
PCPreloadCave::
	; enable SRAM (bank 0, "Sprite Buffers") for the duration of preload -
	; all PCReadCell/PCWriteCell calls go through wProcCaveTargetBase, which
	; we point at the SRAM staging buffer below, so SRAM must stay open until
	; we're fully done writing (including staging the metadata at the end).
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a                          ; SRAM bank 0
	ld [rRAMB], a

	ld a, LOW(sProcCaveStagingBuffer + PC_BASE)
	ld [wBuffer + wProcCaveTargetBase], a
	ld a, HIGH(sProcCaveStagingBuffer + PC_BASE)
	ld [wBuffer + wProcCaveTargetBase + 1], a

	; SRAM is raw uninitialized storage - it has no template fill (unlike the
	; real wOverworldMap path, which gets "25 everywhere" from LoadTileBlockMap
	; copying the static .blk before we run). Fill manually with plain-fill (25)
	; so every untouched cell reads correctly when PCFinalizeCave blits it out.
	ld hl, sProcCaveStagingBuffer
	ld bc, 600
	ld d, 25                ; keep the fill value out of a's way - the
	                        ; loop-condition check below needs a too
.fillLoop
	ld a, d
	ld [hli], a
	dec bc
	ld a, c
	or b
	jr nz, .fillLoop

	; --- entrance: PINNED to a hardcoded interior block for now (2026-06-25) ---
	; Was: random edge + offset via two Rangerandom calls (see git history /
	; the [[redrogue-procedural-cave]] memory for the exact original lines -
	; not reproduced here since this is a bigger structural change than the
	; earlier pin, not a simple value swap).
	;
	; Earlier pin attempts (top edge, then bottom edge) kept the ENTIRE
	; runtime-patching approach: dynamically computing wYCoord/wXCoord,
	; wSpritePlayerStateData2MapY/MapX, and wCurrentTileBlockMapViewPointer
	; from a generator-chosen block position, mirroring the build tool's
	; own event_displacement formula by hand. Bottom edge (block Y=19, the
	; map's last row) broke badly (camera showed nothing but the border-fill
	; block everywhere, player couldn't move at all) and top edge worked
	; only for collision/logical-position - a separate parity-bit cache
	; (wYBlockCoord/wXBlockCoord, see engine/overworld/tilesets.asm) gets
	; derived from wYCoord/wXCoord BEFORE this generator runs and was never
	; re-synced by any of the hand-rolled patches, which may also explain
	; some of the inconsistent behavior. Rather than keep hand-mirroring
	; (and debugging) the engine's own position-setup logic, the entrance is
	; now a genuinely static warp_event (data/maps/objects/ProceduralCave1.asm,
	; tile coords 36,76 = block (9,19) - on the bottom boundary row itself,
	; same spot as the broken bottom-edge attempt, but now via the SAME
	; build-time mechanism already proven correct for every vanilla warp in
	; the game (confirmed via the Red's House 1F live test this session),
	; which computes wYCoord/wXCoord, the sprite-state pair, the view-
	; pointer, AND the parity-bit pair correctly with zero runtime patching.
	; If this position still doesn't work, that's real evidence the last
	; row specifically has some other issue (insufficient padding margin?
	; not yet root-caused), since this rules out a hand-rolled-formula bug
	; as the cause. Only the EXIT still needs a runtime wWarpEntries patch
	; below, since its position is still chosen by the generator.
	;
	; wProcCaveEntranceEdge is set to PC_EDGE_BOTTOM since the entrance
	; really is on the bottom edge again - PCOtherEdgesTable picks the 3
	; OTHER edges for targets, same as the original random-entrance design.
	; EXPERIMENT (tabled): randomized entrance — see size-randomization-notes.md.
	; Left/right spawn inside fill even 1 block in. Needs further investigation.
	;ld c, 4
	;call Random
	;and 3
	;add a, a
	;add a, a
	;ld c, a
	;ld b, 0
	;ld hl, PCEntranceTable
	;add hl, bc
	;ld a, [hli]
	;ld [wBuffer + wProcCaveEntranceX], a
	;ld a, [hli]
	;ld [wBuffer + wProcCaveEntranceY], a
	;ld a, [hli]
	;ld [wBuffer + wProcCaveEntranceEdge], a
	;ld a, [hl]
	;ld [sProcCaveEntranceWarpID], a
	;ld hl, wWarpEntries + 4 + 2
	;ld [hl], a
	ld a, PC_EDGE_BOTTOM
	ld [wBuffer + wProcCaveEntranceEdge], a
	ld a, 9
	ld [wBuffer + wProcCaveEntranceX], a
	ld a, 19
	ld [wBuffer + wProcCaveEntranceY], a

	; --- EXPERIMENT (disabled): random cave size margins ---
	; See size-randomization-notes.md. Disabled because right-side floor
	; still appeared beyond the clamp bound; root cause not yet found.
	;ld c, 5
	;call Rangerandom           ; 0-4 -- X right margin
	;ld [wBuffer + 21], a       ; wProcCaveWidthMargin
	;ld c, 5
	;call Rangerandom           ; 0-4 -- Y north margin
	;ld [wBuffer + 29], a       ; wProcCaveTopMargin

	; --- which of the 5 targets is the exit ---
	ld c, 5
	call Rangerandom
	ld [wBuffer + wProcCaveExitIndex], a

	; --- stamp the entrance cell with its own distinct floor variant ---
	ld a, [wBuffer + wProcCaveEntranceX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveEntranceY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, PC_BLOCK_ENTRANCE
	call PCWriteCell

	; --- 5 target points, each walked from the entrance ---
	xor a
	ld [wBuffer + wProcCaveLoopI], a
.targetLoop
	; IS THIS THE EXIT? Asked BEFORE the roll now (1E), not after it. The exit
	; is where the boss ends up standing, and it is the one target that can be
	; REJECTED and rolled again, so the branch has to come first. Every other
	; target is rolled exactly once and accepted, exactly as before - re-rolling
	; a non-exit index would break PCStageHideoutCapture's reasoning, which
	; takes targets (exit+1) mod 5 and (exit+2) mod 5 and documents them as
	; independently rolled and identically distributed.
	ld a, [wBuffer + wProcCaveExitIndex]
	ld b, a
	ld a, [wBuffer + wProcCaveLoopI]
	cp b
	jr z, .exitTarget

	call PCRollTargetPoint
	jr .haveTarget

.exitTarget
	ld a, PC_BOSS_DIST_TRIES
	ld [wBuffer + wProcCaveBossDistRetry], a
.exitRoll
	call PCRollTargetPoint
	call PCBossFarEnough            ; carry set = far enough from the entrance
	jr c, .exitAccepted
	ld hl, wBuffer + wProcCaveBossDistRetry
	dec [hl]
	jr nz, .exitRoll
	; Budget exhausted. Fall through and take the last candidate rather than
	; spin: a boss that is closer than intended is a worse cave, a generator
	; that never returns is a hung game.
.exitAccepted
	ld a, [wBuffer + wProcCaveTargetX]
	ld [wBuffer + wProcCaveExitX], a
	ld a, [wBuffer + wProcCaveTargetY]
	ld [wBuffer + wProcCaveExitY], a
	ld a, [wBuffer + wProcCaveTargetX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveTargetY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell                ; punch the exit boundary opening
.haveTarget

	call PCStageHideoutCapture      ; Phase 7b: mirror the hideout target to SRAM
	call PCCarveOne

	ld a, [wBuffer + wProcCaveLoopI]
	inc a
	ld [wBuffer + wProcCaveLoopI], a
	cp 5
	jp nz, .targetLoop  ; jr out of range now that the loop body is bigger

	; Phase 7b: both hideout candidates and the exit cell are final now, so the
	; exact-overlap check can run without caring which was rolled first.
	call PCStageHideoutResolve

	; --- re-stamp the entrance: every walk above starts by resetting to the
	; entrance position and immediately overwrites it with plain floor on
	; its first loop iteration, so PC_BLOCK_ENTRANCE never survives carving
	; without this - just set it again now that all carving is done ---
	ld a, [wBuffer + wProcCaveEntranceX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveEntranceY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, PC_BLOCK_ENTRANCE
	call PCWriteCell

	; ASYMMETRIC SPLIT 2026-06-27: PCPreloadCave used to also run
	; autotiling/decoration/river/ladder/items/boss/floor-decor/dropin
	; here - moved to PCFinalizeCave instead, after measuring that doing
	; the FULL generation during preload just relocates the entire ~1.7s
	; cost to Pallet-Town-entry rather than reducing it anywhere (the
	; "robbing Peter to pay Paul" assessment, confirmed by the
	; numbers). Carving alone is ~29 of the total ~101 frames - preloading
	; ONLY this keeps the Pallet-Town-entry hit small (~0.5s) while still
	; cutting the warp-in hit for real (~1.7s -> ~1.2s), instead of just
	; moving the whole block around.
	;
	; Only wProcCaveEntranceX/Y and wProcCaveExitX/Y need to survive to
	; PCFinalizeCave (everything else either gets consumed within this
	; same call, like wProcCaveTargetX/Y/ExitIndex during the loop above,
	; or gets decided fresh at finalize time now, like item/boss rolls and
	; the ladder ID) - staged explicitly here rather than left sitting in
	; wBuffer, since wBuffer is generic, frequently-reused scratch and the
	; player may do an arbitrary amount of unrelated stuff in Pallet Town
	; between this call returning and PCFinalizeCave eventually running.
	ld a, [wBuffer + wProcCaveEntranceY]
	ld [sProcCaveStagingEntranceY], a
	ld a, [wBuffer + wProcCaveEntranceX]
	ld [sProcCaveStagingEntranceX], a
	ld a, [wBuffer + wProcCaveExitY]
	ld [sProcCaveStagingExitY], a
	ld a, [wBuffer + wProcCaveExitX]
	ld [sProcCaveStagingExitX], a

	; roll exit ladder and boss species while SRAM is still open
	call PCRollExitLadder
	call PCRollBoss
	; Phase 7b: publish the stage-event NPC sprites for this assignment. Must
	; happen at PRELOAD, not finalize: ProcBossPatchStageSprite reads these
	; between LoadMapHeader and InitMapSprites on the FIRST load of the map,
	; which is already too late to roll anything. The routine re-asserts SRAM
	; bank 0 itself and deliberately leaves the window open, since this routine
	; owns it and closes it a few lines below.
	farcall StageEventStageSprites

	; close SRAM before setting the ready flag - the flag itself is WRAM
	; so PyBoy scripts can poll it without SRAM enabled
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a

	ld a, 1
	ld [wProcCavePreloadReady], a
	ret

; ============================================================
; PCRollExitLadder
; Rolls the exit ladder ID and offset during PCPreloadCave (SRAM open).
; Stores sProcCaveStagingLadderID/Offset so PCPlaceExitLadder can read
; the same values on every cave entry instead of re-rolling each time.
; ============================================================
PCRollExitLadder:
	ld c, NUM_PC_LADDER_IDS
	call Rangerandom        ; 0-2 in a
	ld [sProcCaveStagingLadderID], a
	ld hl, PCLadderOffsetTable
	ld e, a
	ld d, 0
	add hl, de
	ld a, [hl]              ; 0 or 1 sub-tile offset for this ladder ID
	ld [sProcCaveStagingLadderOffset], a
	ret

; ============================================================
; PCRollBoss
; Rolls boss species/level (called during PCPreloadCave while SRAM is
; open). Stages the resulting SPRITE_* constant in sProcCaveStagingBossSprite
; so overworld.asm can patch wSprite01StateData1.PICTUREID before
; farcall InitMapSprites loads the wrong sprite tiles.
; Sets wRoguePokemon1 = species (used by PCPlaceBoss in PCFinalizeCave).
; ============================================================
PCRollBoss:
	call PCGetBossLevel             ; sets wCurEnemyLevel (before species pick)
	call PCRollBossClass            ; c = rarity class, biased by run progress; Uber in Endless
	ld e, c                         ; the class can only cross a farcall in e
	farcall Random_Boss_Selection_Far ; → d = species (never Ditto)
	; Random_Pokemon_Selection routes through GetKeyItemPower for the RARE SCOPE
	; rarity bonus (custom_functions/key_item_pocket.asm). IsKeyItemActive /
	; GetKeyItemTierForCurItem both select SRAM bank 1 for sKeyItem* and then
	; unconditionally DISABLE SRAM on the way out ("never leave SRAM enabled
	; across a return") without restoring bank 0. So on return every sProcCave*
	; write below would hit open bus - most damagingly [sProcCaveBaked], which
	; then keeps its stale non-zero value and sends the next PCFinalizeCave down
	; the PCFinalizeCaveFast path: the carve-only staging buffer gets blitted with
	; no autotiling, decoration, river, items or boss. Re-assert enable + bank 0.
	; Identical bug and identical fix to PCemRollItem (procedural_cemetery_gen.asm).
	; Preserves d (the rolled species), which the next instruction consumes.
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, d
	ld [wRoguePokemon1], a
; Phase 2R increment 8f: bank the boss's form alongside its species. This costs
; nothing to obtain - Random_Pokemon_Selection returns d = species AND e = form,
; and e survives the SRAM re-assert above (it only touches a).
;
; wRoguePokemonForm1 is the right home because the boss species already lives in
; wRoguePokemon1; storing the form anywhere else would leave the two able to
; drift apart. This also closes the aliasing hole where every generator wrote
; wRoguePokemon1 while the parallel form byte kept a stale reward value.
	ld a, e
	ld [wRoguePokemonForm1], a
IF FORCE_BOSS_FORM_TEST
; ⚠ TEMPORARY - see FORCE_BOSS_FORM_TEST in pokemon_data_constants.asm.
; d is overwritten too, so the sprite lookup below matches the forced species.
	ld d, GRIMER                    ; <- species to force
	ld a, d
	ld [wRoguePokemon1], a
	ld a, 1                         ; <- form (agrimer.asm is form_record GRIMER, 1)
	ld [wRoguePokemonForm1], a
ENDC
	ld a, d                         ; PCGetBossOWSprite wants the species in a
	; look up the matching SPRITE_* for this species
	call PCGetBossOWSprite          ; a = species → a = SPRITE_* constant
	ld [sProcCaveStagingBossSprite], a
	; roll sign variant (0=items text, 1=boss text) while SRAM is open
	call Random
	and 1
	ld [sProcCaveSignVariant], a
	; Phase 4a: roll the palette variant, also while SRAM is open.
	;   0 default  67%
	;   1 cold     33%   blue cavern, reuses the Seafoam base set
	; Cold also selects the optional B1F encounter table after this roll.
	; OptionalCaveOutcome uses33 bins:10 Onix,5 Snowlax,18 neither.
	; With cold rate C%, overall selection isC*10/33% andC*5/33%.
	; At33% this is10%/5%, before accepted zero-ladder availability losses.
	; Retune PC_COLD_CAVE_PERCENT. To add a variant, see ProcCavePalSets in
	; custom_functions/func_enhancedcolor.asm - the value written here must stay
	; below PROC_CAVE_PAL_COUNT, which is what both colour paths range-check.
	ld c, 100
	call Rangerandom
.paletteRolled
	ld b, 0
	cp 100 - PC_COLD_CAVE_PERCENT
	jr c, .palVariantSet
	inc b
.palVariantSet
	ld a, b
	ld [sProcCavePalette], a
	farcall OptionalCaveAssignEncounter ; SRAM0 remains open; production roll/Debug2 fixture
	; new cave preloaded: invalidate ball staging AND the baked-tiles flag so
	; the first entry re-runs the full pipeline and re-rolls item positions.
	; Also clear boss events so the new cave's boss actually appears.
	xor a
	ld [sProcCaveBallsStaged], a
	ld [sProcCaveBaked], a
	ResetEvent EVENT_BEAT_PC_BOSS
	; Phase 7: the stage-event NPCs need the same per-preload reset the boss
	; gets. They are run-scoped events, so without this a run whose SECOND
	; wild area also rolls an event would find the flag already set by the
	; first, and that villain could never be engaged.
	ResetEvent EVENT_BEAT_STAGE_EVENT_NPC_1
	ResetEvent EVENT_BEAT_STAGE_EVENT_NPC_2
	ResetEvent EVENT_BEAT_FACILITY_STAGE_NPC_1
	ResetEvent EVENT_BEAT_FACILITY_STAGE_NPC_2
	ResetEvent EVENT_PC_BOSS_OFFERED
	ResetEvent EVENT_PC_BUDGET_ENDED
	ResetEvent EVENT_PC_CALMED_SHOWN
	ret

; ============================================================
; PCGetBossOWSprite
; INPUT:  wRoguePokemon1 = species (1-based internal ID)
; OUTPUT: a = SPRITE_* constant for the boss's overworld sprite
; Uses the same nibble-packed table as the follower branch.
; ============================================================
PCGetBossOWSprite::
	; Returns the sprite in A. The CAVE calls this with a plain in-bank `call`
	; (A survives). It is NOT safe to `farcall` from another bank: farcall's
	; Bankswitch trampoline restores the ROM bank into A on return, DESTROYING
	; this function's A return value (was the "boss appears as gentleman" bug —
	; the forest stored bank number 7, a gentleman-type SPRITE constant, as the
	; boss sprite). Cross-bank callers must use PFStoreBossOWSpriteToSRAM below.
	ld a, [wRoguePokemon1]
	ld e, a
	ld a, [wRoguePokemonForm1]
	ld d, a
	call PCGetSpeciesOWSprite
	ld a, e
	ret

; ============================================================
; PCGetSpeciesOWSprite
; INPUT:  E = valid species, D = form (PCGetDedicatedPokemonSprite's encoding;
;         0 = base appearance)
; OUTPUT: E = the SPRITE_* constant a standing overworld Pokemon of that species
;         shows: its dedicated sheet when one exists, else its category's sheet
; CLOBBERS: a, b, d, hl
; Farcall-safe (the result is in E). Every static overworld Pokemon that is
; not a follower resolves here: the cave/forest/facility bosses and the
; optional encounters, so a new dedicated sheet reaches all of them at once.
; ============================================================
PCGetSpeciesOWSprite::
	call PCGetDedicatedPokemonSprite
	ret c
	call PCGetPokemonSpriteCategory
	ld a, e
	; a = neutral Pokemon sprite category -> boss SPRITE_* constant
	ld hl, PCBossSpriteCategoryTable
	add a, l
	ld l, a
	jr nc, .noCarry
	inc h
.noCarry
	ld e, [hl]
	ret

; ============================================================
; PCGetDedicatedPokemonSprite
; INPUT:  E = valid base species; D = 0 for base appearance, 1..NUM_FORM_SLOTS
;         for a form index (wRoguePokemonForm1's encoding), anything else
;         (fusion/special form) to force the existing category fallback.
;         A form resolves through .formSprites, then through .anyFormSprites
;         (species whose sheet stands for every form, fusions and special
;         forms included); every other form falls back.
; OUTPUT: carry set and E = dedicated SPRITE_* picture ID when supported;
;         carry clear and E unchanged otherwise
; CLOBBERS: a, b, hl
; The E return and carry flag both survive the project's farcall trampoline.
; ============================================================
PCGetDedicatedPokemonSprite::
	ld a, d
	and a
	jr z, .baseAppearance
	ld hl, .formSprites
	ld b, (.formSpritesEnd - .formSprites) / 3
.formScan
	ld a, [hli]
	cp e
	ld a, [hli]                  ; flags still from cp e
	jr nz, .formNext
	cp d
	jr z, .found
.formNext
	inc hl
	dec b
	jr nz, .formScan
	ld a, e
	ld hl, .anyFormSprites
	ld b, (.speciesSpritesEnd - .anyFormSprites) / 2
	jr .scan
.baseAppearance
	ld a, e
	ld hl, .speciesSprites
	ld b, (.speciesSpritesEnd - .speciesSprites) / 2
.scan
	cp [hl]
	inc hl
	jr z, .found
	inc hl
	dec b
	jr nz, .scan
.fallback
	and a
	ret
.found
	ld e, [hl]
	scf
	ret

.speciesSprites
	db DODUO, SPRITE_DODUO
	db DODRIO, SPRITE_DODUO
	db PSYDUCK, SPRITE_PSYDUCK
	db NIDORINO, SPRITE_NIDORINO
	db KABUTO, SPRITE_KABUTO
	db SPEAROW, SPRITE_SPEAROW
	db CUBONE, SPRITE_CUBONE
	db ARTICUNO, SPRITE_ARTICUNO
	db ZAPDOS, SPRITE_ZAPDOS
	db MOLTRES, SPRITE_MOLTRES
	db MR_MIME, SPRITE_MR_MIME   ; full walking sheet since 2026-10-27
	db MR_RIME, SPRITE_MR_MIME   ; family share
	; Yellow Legacy batch 2: full walking sheets only. The standing-only and
	; one-pose sheets (VAPOREON ... WIGGLYTUFF) have no walk frames, so they are
	; room dolls and never resolve here for a follower or a boss.
	db FEAROW, SPRITE_FEAROW
	db KANGASKHAN, SPRITE_KANGASKHAN
	db LAPRAS, SPRITE_LAPRAS
	db MACHOP, SPRITE_MACHOP
	db NIDORAN_M, SPRITE_NIDORINO ; family share, like DODRIO above
	db NIDORAN_F, SPRITE_NIDORAN_F
	db NIDORINA, SPRITE_NIDORAN_F
	db PIDGEY, SPRITE_PIDGEY
	db PIDGEOTTO, SPRITE_PIDGEY    ; family share 2026-12-26 (Pidgeot has its own)
	db SLOWPOKE, SPRITE_SLOWPOKE
	db PORYGON, SPRITE_PORYGON
	db PORYGON2, SPRITE_PORYGON
	db PORYGON_Z, SPRITE_PORYGON
	db DROWZEE, SPRITE_DROWZEE   ; 2026-11-03 own walking sheets (were category fallbacks)
	db GENGAR, SPRITE_GENGAR
	db BUTTERFREE, SPRITE_BUTTERFREE
	db HITMONLEE, SPRITE_HITMONLEE
	db HITMONCHAN, SPRITE_HITMONCHAN
	db DRAGONITE, SPRITE_DRAGONITE
	db DRATINI, SPRITE_DRATINI     ; 2026-12-09 no-flip walking sheets
	db DRAGONAIR, SPRITE_DRAGONAIR
	db MAGIKARP, SPRITE_MAGIKARP
	db EEVEE, SPRITE_EEVEE         ; 2026-12-14 Overworlds_Batch1
	db SCYTHER, SPRITE_SCYTHER
	db SCIZOR, SPRITE_SCYTHER      ; family share
	db KLEAVOR, SPRITE_SCYTHER     ; family share
	db EXEGGUTOR, SPRITE_EXEGGUTOR ; base only: Alolan Exeggutor's long neck keeps its category
	db HYPNO, SPRITE_HYPNO         ; 2026-12-16
	db LICKITUNG, SPRITE_LICKITUNG ; 2026-12-16
	db LICKILICKY, SPRITE_LICKITUNG ; family share
	; Every form of these uses the base sheet (base lookups reach them too).
.anyFormSprites
	db RATTATA, SPRITE_RATTATA     ; 2026-11-30
	db RATICATE, SPRITE_RATICATE   ; 2026-11-27
	db SANDSHREW, SPRITE_SANDSHREW ; 2026-12-07
	db SANDSLASH, SPRITE_SANDSLASH ; 2026-12-07
	db CHARIZARD, SPRITE_CHARIZARD ; 2026-12-07
	db CLEFAIRY, SPRITE_CLEFAIRY   ; 2026-12-07
	db RAICHU, SPRITE_RAICHU       ; 2026-12-13
	db GRIMER, SPRITE_GRIMER       ; 2026-12-14, Alolan included
	db MUK, SPRITE_MUK             ; 2026-12-14, Alolan included
	db MEWTWO, SPRITE_MEWTWO       ; 2026-12-15 walking sheet, Armored included
	db MEW, SPRITE_MEW             ; 2026-12-17 (was a party pose, so the mongoose category)
	db JIGGLYPUFF, SPRITE_JIGGLYPUFF ; 2026-12-17, Scream Tail included
	db SHUCKLE, SPRITE_SHUCKLE     ; 2026-12-17
	db KABUTOPS, SPRITE_KABUTOPS   ; 2026-12-18 (a ghost-variant follower uses SPRITE_FOSSIL_KABUTOPS)
	db HAUNTER, SPRITE_HAUNTER     ; 2026-12-18 (native Ghost: never a ghost variant)
	db DIGLETT, SPRITE_DIGLETT     ; 2026-12-20, Alolan and Wiglett included
	db DUGTRIO, SPRITE_DUGTRIO     ; 2026-12-20, Alolan and Wugtrio included
	db GASTLY, SPRITE_GASTLY       ; 2026-12-22 (was SPRITE_GENERIC_GHOST)
	db LUGIA, SPRITE_LUGIA         ; 2026-12-22 (was the bird category)
	; 2026-12-22, Hisuian included. Map Voltorbs posing as items name
	; SPRITE_POKE_BALL in their object_event and never resolve here.
	db VOLTORB, SPRITE_VOLTORB
	db ELECTRODE, SPRITE_ELECTRODE
	db MEOWTH, SPRITE_MEOWTH       ; 2026-12-22, Alolan and Galarian included (was the mongoose)
	db MAGNEMITE, SPRITE_MAGNEMITE ; 2026-12-22 (was the Poke Ball)
	db MAGNETON, SPRITE_MAGNETON   ; 2026-12-22, Sandy Shocks included (was the Poke Ball)
	db PARASECT, SPRITE_PARASECT   ; 2026-12-22
	db MAGNEZONE, SPRITE_MAGNETON  ; family share 2026-12-22 (was the Poke Ball)
	db JYNX, SPRITE_JYNX           ; 2026-12-22
	db BULBASAUR, SPRITE_BULBASAUR ; 2026-12-22, one sheet for the line (was the generic plant)
	db IVYSAUR, SPRITE_BULBASAUR
	db VENUSAUR, SPRITE_BULBASAUR
	db ODDISH, SPRITE_ODDISH       ; 2026-12-22, one sheet for the line (was the generic plant)
	db GLOOM, SPRITE_ODDISH
	db VILEPLUME, SPRITE_ODDISH
	db BELLOSSOM, SPRITE_ODDISH
	db BELLSPROUT, SPRITE_BELLSPROUT ; 2026-12-23, not Weepinbell or Victreebel (was the generic plant)
	db PINSIR, SPRITE_PINSIR       ; 2026-12-23
	db POLIWAG, SPRITE_POLIWAG     ; 2026-12-23, shared by Poliwhirl and Politoed (Poliwrath has its own)
	db POLIWHIRL, SPRITE_POLIWAG
	db POLITOED, SPRITE_POLIWAG
	db POLIWRATH, SPRITE_POLIWRATH ; 2026-12-26 (was the generic monster)
	db CHARMANDER, SPRITE_CHARMANDER ; 2026-12-24, shared by Charmeleon (Charizard has its own)
	db CHARMELEON, SPRITE_CHARMANDER
	db SQUIRTLE, SPRITE_SQUIRTLE   ; 2026-12-26, one sheet for the line (was the generic monster)
	db WARTORTLE, SPRITE_SQUIRTLE
	db BLASTOISE, SPRITE_SQUIRTLE
	db MACHOKE, SPRITE_MACHOKE     ; 2026-12-26, shared by Machamp (Machop has its own)
	db MACHAMP, SPRITE_MACHOKE
	db PIDGEOT, SPRITE_PIDGEOT     ; 2026-12-26 (was the generic bird)
	db KRABBY, SPRITE_KRABBY       ; 2026-12-27 (was the generic monster)
	db KINGLER, SPRITE_KINGLER     ; 2026-12-27 (was the generic monster)
	; Chansey and Blissey reach SPRITE_CHANSEY through their own category.
	; 2026-12-16: every native Ghost type without its own sheet (Gengar, Haunter
	; and Gastly have one).
	; Listed here because the category nybble is full, and fusions of them should
	; keep the ghost like any other category sheet.
	db MISDREAVUS, SPRITE_GENERIC_GHOST
	db MISMAGIUS, SPRITE_GENERIC_GHOST
	db ANNIHILAPE, SPRITE_GENERIC_GHOST
.speciesSpritesEnd

; Forms that share an overworld sheet: db species, form index, SPRITE_*.
; A form can also name a different stand-in than its base species' category.
; Only SPRITE_MONSTER, SPRITE_BIRD, SPRITE_SEEL, SPRITE_FAIRY and the
; SPRITE_GENERIC_* sheets may be used
; that way: they are the same sheet for followers and bosses, while the
; Poke Ball and Fossil categories map to different sheets per consumer.
.formSprites
	db MR_MIME, 1, SPRITE_MR_MIME  ; Galarian Mr. Mime
	db SLOWPOKE, 1, SPRITE_SLOWPOKE ; Galarian Slowpoke
	db TENTACOOL, 1, SPRITE_MONSTER ; Toedscool (Tentacool is Seel)
	db TENTACRUEL, 1, SPRITE_MONSTER ; Toedscruel (Tentacruel is Seel)
	db PERSIAN, 2, SPRITE_GENERIC_MONGOOSE ; Perrserker stands upright (Persian is Quad2)
	db URSARING, 1, SPRITE_GENERIC_QUAD ; Ursaluna walks on all fours (Ursaring is Mongoose)
	db MAROWAK, 1, SPRITE_GENERIC_GHOST ; Alolan Marowak is Fire/Ghost (Marowak is Monster)
.formSpritesEnd

; ============================================================
; PCGetPokemonSpriteCategory
; INPUT:  e = valid species (1-based internal ID, $01-$BE)
; OUTPUT: e = MON_SPRITE_CATEGORY_* value
; CLOBBERS: a, b, hl
; DE is used so callers can retain the result across the project's farcall
; bank trampoline. Callers must reject empty or invalid species first.
; ============================================================
PCGetPokemonSpriteCategory::
	ld a, e
	dec a                        ; 0-based index
	ld b, a                      ; save
	srl a                        ; byte offset into table
	ld hl, PokemonSpriteCategoryTable
	add a, l
	ld l, a
	jr nc, .noCarry
	inc h
.noCarry
	ld a, [hl]                   ; packed nibble byte
	bit 0, b                     ; odd/even check
	jr z, .even
	and $0F                      ; odd: low nibble
	jr .gotCategory
.even
	swap a
	and $0F                      ; even: high nibble
.gotCategory
	ld e, a
	ret

; ============================================================
; PFStoreBossOWSpriteToSRAM
; Bank-7 wrapper for cross-bank (forest) callers. Computes the boss
; overworld sprite via the in-bank call (A preserved) and stores it
; straight to SRAM, so no A-return needs to survive the farcall.
; SRAM must already be open (RAMG_SRAM_ENABLE, bank 0) — PFPreloadForest
; has it open when it farcalls this.
; ============================================================
PFStoreBossOWSpriteToSRAM::
	call PCGetBossOWSprite       ; in-bank call, A = sprite (survives)
	ld [sProcForestBossSprite], a
	ret

; ============================================================
; PFacStoreBossOWSpriteToSRAM
; Same wrapper for the procedural FACILITY - computes the boss overworld
; sprite via the in-bank call (A preserved) and stores it to
; sProcFacilityBossSprite, so no A-return needs to survive the farcall.
; SRAM must already be open. Called via farcall from PFacRollBoss (bank $10).
; ============================================================
PFacStoreBossOWSpriteToSRAM::
	call PCGetBossOWSprite       ; in-bank call, A = sprite (survives)
	ld [sProcFacilityBossSprite], a
	ret

PCBossSpriteCategoryTable:
	db SPRITE_MONSTER   ; MON_SPRITE_CATEGORY_MONSTER
	db SPRITE_BIRD      ; MON_SPRITE_CATEGORY_BIRD
	db SPRITE_SEEL      ; MON_SPRITE_CATEGORY_SEEL
	db SPRITE_FAIRY     ; MON_SPRITE_CATEGORY_FAIRY
	db SPRITE_POKE_BALL ; MON_SPRITE_CATEGORY_POKE_BALL
	db SPRITE_SNORLAX_DECO ; MON_SPRITE_CATEGORY_SNORLAX: the walking sheet (2026-12-17)
	db SPRITE_FOSSIL    ; MON_SPRITE_CATEGORY_FOSSIL
	db SPRITE_PIKACHU   ; MON_SPRITE_CATEGORY_PIKACHU
	db SPRITE_CHANSEY   ; MON_SPRITE_CATEGORY_CHANSEY
	db SPRITE_GENERIC_BUG   ; MON_SPRITE_CATEGORY_BUG
	db SPRITE_GENERIC_PLANT ; MON_SPRITE_CATEGORY_PLANT
	db SPRITE_GENERIC_QUAD  ; MON_SPRITE_CATEGORY_QUAD
	db SPRITE_GENERIC_QUAD2 ; MON_SPRITE_CATEGORY_QUAD2
	db SPRITE_GENERIC_BAT      ; MON_SPRITE_CATEGORY_BAT
	db SPRITE_GENERIC_SERPENT  ; MON_SPRITE_CATEGORY_SERPENT
	db SPRITE_GENERIC_MONGOOSE ; MON_SPRITE_CATEGORY_MONGOOSE
	assert @ - PCBossSpriteCategoryTable == NUM_MON_SPRITE_CATEGORIES

; 95-byte nibble-packed species -> neutral overworld sprite category table.
; High nibble = FIRST species named in each row's comment (odd internal ID),
; low nibble = second (even internal ID). e.g. $01 ; XATU,KINGLER makes KINGLER
; the bird, not XATU - this exact swap gave eight rows the wrong sprite.
; M=MONSTER(0) B=BIRD(1) S=SEEL(2) F=FAIRY(3) P=POKEBALL(4) N=SNORLAX(5) O=FOSSIL(6) K=PIKACHU(7) C=CHANSEY(8)
; G=BUG(9) L=PLANT(A) Q=QUAD(B): since 2026-12-09 every species whose party icon
; is the bug, grass or quadruped category (vanilla pret's icons for 1-151, whose
; party icons are now species-unique) and that has no dedicated sheet, except
; the Hoppip line, which keeps the fairy sheet by choice.
; C=QUAD2(C): since 2026-12-14 canid/feline quadrupeds without a dedicated sheet
; (Vulpix, Growlithe and Houndour lines, Persian, the Eevee line, the beasts).
; Since 2026-12-15, for species without a dedicated sheet: BAT(D) is the Zubat line
; and Gligar, SERPENT(E) the snake party icon species, MONGOOSE(F) bipedal mammals.
; All 16 nybble values are now used.
PokemonSpriteCategoryTable:
	db $00 ; $01,$02 RHYDON,KANGASKHAN
	db $03 ; $03,$04 NIDORAN_M,CLEFAIRY
	db $14 ; $05,$06 SPEAROW,VOLTORB
	db $00 ; $07,$08 NIDOKING,SLOWBRO
	db $AA ; $09,$0A IVYSAUR,EXEGGUTOR
	db $0A ; $0B,$0C LICKITUNG,EXEGGCUTE
	db $00 ; $0D,$0E GRIMER,GENGAR
	db $00 ; $0F,$10 NIDORAN_F,NIDOQUEEN
	db $0B ; $11,$12 CUBONE,RHYHORN
	db $2C ; $13,$14 LAPRAS,ARCANINE
	db $FE ; $15,$16 MEW,GYARADOS
	db $62 ; $17,$18 SHELLDER,TENTACOOL
	db $09 ; $19,$1A GASTLY,SCYTHER
	db $60 ; $1B,$1C STARYU,BLASTOISE
	db $9A ; $1D,$1E PINSIR,TANGELA
	db $0A ; $1F,$20 skip,CHIKORITA(M)
	db $CE ; $21,$22 GROWLITHE,ONIX
	db $11 ; $23,$24 FEAROW,PIDGEY
	db $20 ; $25,$26 SLOWPOKE,KADABRA
	db $08 ; $27,$28 GRAVELER,CHANSEY
	db $00 ; $29,$2A MACHOKE,MR_MIME
	db $00 ; $2B,$2C HITMONLEE,HITMONCHAN
	db $E9 ; $2D,$2E ARBOK,PARASECT
	db $2F ; $2F,$30 PSYDUCK,DROWZEE
	db $0B ; $31,$32 GOLEM,BAYLEEF(M)
	db $0B ; $33,$34 MAGMAR,MEGANIUM(M)
	db $F4 ; $35,$36 ELECTABUZZ,MAGNETON
	db $0F ; $37,$38 KOFFING,CYNDAQUIL
	db $F2 ; $39,$3A MANKEY,SEEL
	db $0B ; $3B,$3C DIGLETT,TAUROS
	db $FF ; $3D,$3E QUILAVA,TYPHLOSION
	db $01 ; $3F,$40 TOTODILE,FARFETCHD (bird sprite for Farfetch'd)
	db $90 ; $41,$42 VENONAT,DRAGONITE
	db $00 ; $43,$44 CROCONAW,FERALIGATR
	db $F0 ; $45,$46 SENTRET,DODUO
	db $00 ; $47,$48 POLIWAG,JYNX
	db $11 ; $49,$4A MOLTRES,ARTICUNO
	db $10 ; $4B,$4C ZAPDOS,DITTO
	db $F0 ; $4D,$4E MEOWTH,KRABBY
	db $F1 ; $4F,$50 FURRET,HOOTHOOT (bird sprite for Hoothoot, matches Pidgey/Fearow)
	db $1C ; $51,$52 NOCTOWL,VULPIX (bird sprite for Noctowl)
	db $C7 ; $53,$54 NINETALES,PIKACHU
	db $09 ; $55,$56 RAICHU,LEDYBA
	db $90 ; $57,$58 LEDIAN,DRATINI
	db $06 ; $59,$5A DRAGONAIR,KABUTO
	db $02 ; $5B,$5C KABUTOPS,HORSEA
	db $29 ; $5D,$5E SEADRA,SPINARAK (Seel sprite for Seadra)
	db $90 ; $5F,$60 ARIADOS,SANDSHREW
	db $06 ; $61,$62 SANDSLASH,OMANYTE
	db $63 ; $63,$64 OMASTAR,JIGGLYPUFF
	db $3C ; $65,$66 WIGGLYTUFF,EEVEE
	db $CC ; $67,$68 FLAREON,JOLTEON
	db $C0 ; $69,$6A VAPOREON,MACHOP
	db $DE ; $6B,$6C ZUBAT,EKANS
	db $90 ; $6D,$6E PARAS,POLIWHIRL
	db $09 ; $6F,$70 POLIWRATH,WEEDLE
	db $99 ; $71,$72 KAKUNA,BEEDRILL
	db $D0 ; $73,$74 CROBAT,DODRIO
	db $F0 ; $75,$76 PRIMEAPE,DUGTRIO
	db $92 ; $77,$78 VENOMOTH,DEWGONG
	db $22 ; $79,$7A CHINCHOU,LANTURN
	db $99 ; $7B,$7C CATERPIE,METAPOD
	db $00 ; $7D,$7E BUTTERFREE,MACHAMP
	db $30 ; $7F,$80 TOGEPI,GOLDUCK (fairy sprite for Togepi)
	db $0D ; $81,$82 HYPNO,GOLBAT
	db $05 ; $83,$84 MEWTWO,SNORLAX
	db $23 ; $85,$86 MAGIKARP,TOGETIC
	db $10 ; $87,$88 NATU,MUK (bird sprite for Natu)
	db $10 ; $89,$8A XATU,KINGLER (bird sprite for Xatu)
	db $0B ; $8B,$8C CLOYSTER,MAREEP
	db $43 ; $8D,$8E ELECTRODE,CLEFABLE
	db $0C ; $8F,$90 WEEZING,PERSIAN
	db $0F ; $91,$92 MAROWAK,FLAAFFY
	db $00 ; $93,$94 HAUNTER,ABRA
	db $01 ; $95,$96 ALAKAZAM,PIDGEOTTO
	db $16 ; $97,$98 PIDGEOT,STARMIE
	db $AA ; $99,$9A BULBASAUR,VENUSAUR
	db $2F ; $9B,$9C TENTACRUEL,AMPHAROS (Seel sprite for Tentacruel)
	db $22 ; $9D,$9E GOLDEEN,SEAKING
	db $A3 ; $9F,$A0 BELLOSSOM,MARILL (fairy sprite for Marill)
	db $30 ; $A1,$A2 AZUMARILL,SUDOWOODO (fairy sprite for Azumarill)
	db $BB ; $A3,$A4 PONYTA,RAPIDASH
	db $00 ; $A5,$A6 RATTATA,RATICATE
	db $00 ; $A7,$A8 NIDORINO,NIDORINA
	db $00 ; $A9,$AA GEODUDE,PORYGON
	db $00 ; $AB,$AC AERODACTYL,POLITOED
	db $43 ; $AD,$AE MAGNEMITE,HOPPIP (Poke Ball, fairy)
	db $30 ; $AF,$B0 SKIPLOOM,CHARMANDER (fairy sprite for Skiploom)
	db $00 ; $B1,$B2 SQUIRTLE,CHARMELEON
	db $00 ; $B3,$B4 WARTORTLE,CHARIZARD
	db $3F ; $B5,$B6 JUMPLUFF,AIPOM (fairy sprite for Jumpluff)
	db $AA ; $B7,$B8 SUNKERN,SUNFLORA (was: free hole, MON_GHOST)
	db $AA ; $B9,$BA ODDISH,GLOOM
	db $AA ; $BB,$BC VILEPLUME,BELLSPROUT
	db $AA ; $BD,$BE WEEPINBELL,VICTREEBEL
	db $0B ; $BF,$C0 WEAVILE,MAMOSWINE
	; $C1 MISMAGIUS (odd, no even partner yet) shares this byte with whatever
	; species is next assigned internal id $C2 (an even index).
	; EDIT this line's high nybble in place when that species is added - do NOT
	; append a new db line, or every following pair shifts by one nybble and the
	; table desyncs from PokemonSpriteCategoryTableEnd's own assert.
	db $09 ; $C1,$C2 MISMAGIUS,YANMA
	db $00 ; $C3,$C4 WOOPER,QUAGSIRE
	db $10 ; $C5,$C6 MURKROW,SLOWKING (bird sprite for Murkrow)
	db $0B ; $C7,$C8 MISDREAVUS,GIRAFARIG
	db $00 ; $C9,$CA PINECO,FORRETRESS
	db $ED ; $CB,$CC DUNSPARCE,GLIGAR
	db $EF ; $CD,$CE STEELIX,SNUBBULL
	db $F2 ; $CF,$D0 GRANBULL,QWILFISH (Seel sprite for Qwilfish)
	db $90 ; $D1,$D2 SCIZOR,SHUCKLE
	db $90 ; $D3,$D4 HERACROSS,SNEASEL
	db $FF ; $D5,$D6 TEDDIURSA,URSARING
	db $E0 ; $D7,$D8 SLUGMA,MAGCARGO
	db $BB ; $D9,$DA SWINUB,PILOSWINE
	db $22 ; $DB,$DC CORSOLA,REMORAID
	db $02 ; $DD,$DE OCTILLERY,MANTINE (Seel sprite for Mantine)
	db $1C ; $DF,$E0 SKARMORY,HOUNDOUR (bird sprite for Skarmory)
	db $C2 ; $E1,$E2 HOUNDOOM,KINGDRA (Seel sprite for Kingdra)
	db $BB ; $E3,$E4 PHANPY,DONPHAN
	db $0B ; $E5,$E6 PORYGON2,STANTLER
	db $0F ; $E7,$E8 HITMONTOP,MILTANK
	db $8C ; $E9,$EA BLISSEY,RAIKOU (Chansey sprite for Blissey)
	db $CC ; $EB,$EC ENTEI,SUICUNE
	db $00 ; $ED,$EE LARVITAR,PUPITAR
	db $01 ; $EF,$F0 TYRANITAR,LUGIA (bird sprite for Lugia)
	db $13 ; $F1,$F2 HO_OH,CELEBI (bird sprite for Ho-oh, fairy for Celebi)
	db $F0 ; $F3,$F4 ANNIHILAPE,LICKILICKY
	db $14 ; $F5,$F6 SIRFETCHD,MAGNEZONE (bird sprite for Sirfetch'd, Poke Ball for Magnezone)
	db $A0 ; $F7,$F8 TANGROWTH,RHYPERIOR
	db $90 ; $F9,$FA KLEAVOR,MR_RIME
	db $F0 ; $FB,$FC ELECTIVIRE,MAGMORTAR
; $FD PORYGON_Z (odd, the final species in the roster) shares this byte's
; high nybble with $FE, the one spare internal id that no species ever
; uses - see the SPECIES_IMPORT_SPEC.md roster note. High nybble left at
; its default (0) since $FE names nothing.
	db $00 ; $FD,$FE PORYGON_Z,(unused)
PokemonSpriteCategoryTableEnd:
	assert PokemonSpriteCategoryTableEnd - PokemonSpriteCategoryTable == (NUM_POKEMON_INDEXES + 1) / 2

; ============================================================
; PCFinalizeCave (PRELOAD PROTOTYPE 2026-06-27)
; Runs at actual warp-in time (the real ProceduralCave1 hook in
; home/overworld.asm's LoadMapData) - blits the staged grid into the
; real wOverworldMap and applies everything PCPreloadCave deferred: the
; exit warp patch and the item/boss sprite positioning.
; ============================================================
PCFinalizeCave::
	; open SRAM bank 0 to read the staged carve data
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a

	; Fast re-entry: if the finished tiles were already baked into the staging
	; buffer on a previous entry, skip the whole pipeline (see PCFinalizeCaveFast).
	ld a, [sProcCaveBaked]
	and a
	jp nz, PCFinalizeCaveFast

	; blit: identical PC_BASE/PC_STRIDE layout on both sides, so this is a
	; straight PC_SIZE-bytes-per-row copy, PC_SIZE rows, skipping the border
	; padding gap on both pointers between rows.
	ld hl, sProcCaveStagingBuffer + PC_BASE
	ld de, wOverworldMap + PC_BASE
	ld b, PC_SIZE
.blitRowLoop
	push bc
	ld c, PC_SIZE
.blitColLoop
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .blitColLoop
	ld a, l
	add a, PC_STRIDE - PC_SIZE
	ld l, a
	jr nc, .blitNoCarryHL
	inc h
.blitNoCarryHL
	ld a, e
	add a, PC_STRIDE - PC_SIZE
	ld e, a
	jr nc, .blitNoCarryDE
	inc d
.blitNoCarryDE
	pop bc
	dec b
	jr nz, .blitRowLoop

	; read staged entrance/exit coords from SRAM while it's still open
	ld a, [sProcCaveStagingEntranceY]
	ld [wBuffer + wProcCaveEntranceY], a
	ld a, [sProcCaveStagingEntranceX]
	ld [wBuffer + wProcCaveEntranceX], a
	ld a, [sProcCaveStagingExitY]
	ld [wBuffer + wProcCaveExitY], a
	ld a, [sProcCaveStagingExitX]
	ld [wBuffer + wProcCaveExitX], a

	; close SRAM - everything after this works only against WRAM/live state
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a

	; re-target PCReadCell/PCWriteCell at the real, now-blitted wOverworldMap
	ld a, LOW(wOverworldMap + PC_BASE)
	ld [wBuffer + wProcCaveTargetBase], a
	ld a, HIGH(wOverworldMap + PC_BASE)
	ld [wBuffer + wProcCaveTargetBase + 1], a

	; --- one final autotiling sweep over the whole map, now that all floor
	; is in its final position - see PCAutotilePass. Doing this once at the
	; end instead of live during carving avoids redundant re-classification
	; (the same wall cell could get reclassified repeatedly as different
	; walks/bulges carve floor near it over time) and removes the need for
	; the early-termination ambiguity that broke reachability - see
	; [[redrogue-procedural-cave]] memory for the full story. ---
	call PCAutotilePass

	; --- decoration, now that the cave's final shape is fully settled ---
	; Moved to run here (after carving + autotiling) instead of before
	; carving, on purpose: placing decoration BEFORE the cave's shape was
	; known meant a decoration could end up on the carved path (overwritten,
	; harmless) or immediately adjacent to it (NOT harmless - it would get
	; swept into the autotile pass's floor-adjacency rules like any other
	; fill cell, which is how a decoration like 117 ended up only ever
	; making visual sense as a north-wall edge in one observed case). Doing
	; it last means 60/61 only ever land on cells PCAutotilePass left alone
	; entirely (genuinely zero real floor neighbors - guaranteed isolated),
	; and 117 is reframed as a rare decorative variant of an ALREADY-PLACED
	; 21, never placed as loose fill at all. See PCDecorateLast below.
	call PCDecorateLast

	; --- river: impassable water obstacle, connectivity-safe by
	; construction (see PCCarveRiver's header comment) since it never
	; overwrites real floor.
	;
	; ROLLED AT 50% (2026-09-16). This was called unconditionally as a testing
	; override from 2026-06-26 until now; Phase 5a kept it at 100% on purpose so
	; the river could be reviewed on hardware after the two bugs that had stopped
	; it carving anything at all were fixed. That review has happened, and the
	; decision is 50%, not the ~25% the original design note proposed.
	;
	; The roll covers BOTH calls. Skipping only the carve would leave
	; PCAutotileRiverEdges sweeping for water that was never written - harmless
	; now that it early-outs on PCCarveRiver's PC_RIVER_NO_BOX sentinel, but it
	; would be relying on the sentinel to paper over a wrong jump target, and the
	; sentinel exists for the case where the carve RUNS and gives up.
	;
	; Costs one Rangerandom per cave, which shifts the seeded stream for
	; everything downstream - expect golden-test rebaselines from this line, not
	; from the scoping work around it.
	ld c, 2
	call Rangerandom
	and a
	jr nz, .skipRiver
	call PCCarveRiver
	call PCAutotileRiverEdges
.skipRiver

	; --- exit ladder tile: pick BEFORE patching wWarpEntries, since which ID
	; gets picked determines the sub-tile remainder needed below ---
	ld a, [wBuffer + wProcCaveExitX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveExitY]
	ld [wBuffer + wProcCaveCurY], a
	call PCPlaceExitLadder

	; --- patch the exit warp (wWarpEntries entry 1) to its chosen position ---
	; The entrance is now a genuinely static warp_event (see the comment at
	; the top of PCPreloadCave), so it needs no runtime patching at all -
	; wWarpEntries entry 0, wYCoord/wXCoord, the sprite-state pair, the
	; view-pointer, and the parity-bit pair are all set correctly by the
	; normal map-load process before this generator even runs. Only the
	; exit's position is still chosen at carve time, and only its
	; wWarpEntries entry needs patching - the player never initially lands
	; on it, so none of the position-cache machinery above applies to it.
	;
	; wWarpEntries stores TILE coordinates (same units as wYCoord/wXCoord) -
	; convert block -> tile by *2, NOT *4. A PC block is 4x4 RAW tiles for
	; rendering (PC_BASE/PC_STRIDE addressing into wOverworldMap, confirmed
	; correct against the real .blk file), but wYCoord/wXCoord's "tile" unit
	; is a 2x2-raw-tile movement step, i.e. a PC block = exactly 2x2
	; movement-tile units. *4 was the same mistake the entrance's position
	; made early on (tried tile=block*4, e.g. (36,76) for block (9,19) -
	; wrong, see [[redrogue-procedural-cave]]) before being corrected to
	; ~block*2 (19,38) by hand. Confirmed against EVERY real warp_event in
	; data/maps/objects/SeafoamIslandsB1F.asm cross-referenced against
	; maps/SeafoamIslandsB1F.blk: tile = block*2 lands exactly on a sensible
	; ladder-style block ID for all 7 real warps; tile = block*4 lands on
	; garbage (border/plain floor) for all 7. Not in doubt.
	;
	; PLUS a per-ID sub-tile remainder (0 or 1, SAME value added to both axes -
	; confirmed not independent per-axis below) - the engine's warp-tile-
	; recognition check (CheckWarpsNoCollision -> ExtraWarpCheck ->
	; IsWarpTileInFrontOfPlayer, home/overworld.asm + engine/overworld/
	; player_state.asm) requires either the player's resting raw tile or the
	; tile ahead of them (depending on approach direction) to match a
	; recognized ID for the Cavern tileset - a bare position match alone is
	; NOT enough (verified: every reachable approach direction at a plain
	; block*2 position fired nothing). Checking all 7 real SeafoamIslandsB1F
	; warps' (tile%2) against their block IDs showed block 39 always uses
	; remainder (0,0), while blocks 40/60/62/124 always use remainder (1,1) -
	; tied to which corner each block's distinctive icon graphic sits in
	; (39's icon is top-left; 40/60/62/124's is bottom-right).
	; PCPlaceExitLadder sets wProcCaveLadderOffset to the correct value (0 or
	; 1) for whichever ID it just picked - apply it here.
	ld hl, wWarpEntries + 4
	ld a, [wBuffer + wProcCaveExitY]
	add a, a            ; double tile to get object placement address
	ld b, a             ; move object y to b
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hli], a
	ld a, [wBuffer + wProcCaveExitX]
	add a, a
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hl], a

	; --- boss sprite position: place on the exit ladder tile ---
	; Slot 1 = wSprite01StateData2MapY + 0*$10 = wSprite01StateData2MapY.
	; Same block->tile formula as pokeballs (block*2+4), same sub-tile
	; remainder (wProcCaveLadderOffset) so boss stands on recognized tile.
	ld hl, wSprite01StateData2MapY
	ld a, [wBuffer + wProcCaveExitY]
	add a, a
	add a, 4
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hli], a
	ld a, [wBuffer + wProcCaveExitX]
	add a, a
	add a, 4
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hl], a

	; --- wild area pokeballs: 4 independent items, placed LAST, after
	; everything else (carving/autotile/decoration/exit ladder) has
	; permanently settled. Originally tried positioning these at each
	; dead-end target's walk endpoint, but that needed careful bookkeeping
	; for a case that turned out not to matter - just pick straight from
	; the real, final floor layout instead. See PCPlaceWildAreaItems.
	call PCPlaceWildAreaItems
	call PCPlaceBoss
	call PCSprinkleFloorDecor
	call PCPlaceDropIn
	; The stage-event NPCs AFTER the decor (2026-11-18): a decal (blocks 12-19,
	; one rock corner each) can land on the hideout, which is still plain floor
	; to the sprinkle, and PCPlaceStageEventNpcs picks its row from the block it
	; reads. Placed before, it read floor and stood an NPC in the decal's rock
	; (audit_cave_hideout.py, 4 of 200 caves). Neither call uses the RNG, so
	; the layouts are unchanged; the fast path already reads the final map.
	call PCPlaceStageEventNpcs       ; Phase 7b: stage-event NPC slots 6-7
	call PCApplyStageEventTrainers   ; Phase 7e: their OPP class and team
	; Phase 4: the subroom's ladders, after every block-changing pass so the
	; bake keeps them.
	farcall CaveSubroomPlaceLadders

	; --- BAKE: copy the now-finished tiles back into the staging buffer, so
	; every subsequent entry (returning from a battle, mainly) can skip this
	; whole pipeline and just blit. Also stops the RNG-driven decoration and
	; river from re-rolling (and visibly changing) on every reload. ---
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	ld [rRAMB], a
	ld hl, wOverworldMap + PC_BASE
	ld de, sProcCaveStagingBuffer + PC_BASE
	ld b, PC_SIZE
.bakeRowLoop
	push bc
	ld c, PC_SIZE
.bakeColLoop
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .bakeColLoop
	ld a, l
	add a, PC_STRIDE - PC_SIZE
	ld l, a
	jr nc, .bakeNoCarryHL
	inc h
.bakeNoCarryHL
	ld a, e
	add a, PC_STRIDE - PC_SIZE
	ld e, a
	jr nc, .bakeNoCarryDE
	inc d
.bakeNoCarryDE
	pop bc
	dec b
	jr nz, .bakeRowLoop
	ld a, 1
	ld [sProcCaveBaked], a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	farcall CaveSubroomArm           ; Phase 4: the ladders into the subroom

	; Fresh entry only (slow path): set the wild-battle budget for this visit
	; (the cap less what the area's trainers cost; wild_area_budget.asm).
	rfarcall SetWildAreaBudget

	; clear the ready flag in SRAM so a stale preload isn't mistaken for a
	; fresh one if the player somehow re-enters Pallet Town before warping in
	xor a
	ld [wProcCavePreloadReady], a   ; mark consumed (WRAM, no SRAM needed)
	ret

; ============================================================
; PCFinalizeCaveFast
; Re-entry path (SRAM already open, bank 0). The staging buffer already
; holds the FINISHED tiles (baked at the end of the first PCFinalizeCave),
; so skip autotile/decoration/river/ladder entirely - just blit the tiles
; and re-apply the live engine state that LoadMapData wiped: the exit warp
; entry and the boss/item sprite positions.
; ============================================================
PCFinalizeCaveFast:
	; blit finished tiles: staging -> wOverworldMap (same layout, straight copy)
	ld hl, sProcCaveStagingBuffer + PC_BASE
	ld de, wOverworldMap + PC_BASE
	ld b, PC_SIZE
.blitRowLoop
	push bc
	ld c, PC_SIZE
.blitColLoop
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .blitColLoop
	ld a, l
	add a, PC_STRIDE - PC_SIZE
	ld l, a
	jr nc, .blitNoCarryHL
	inc h
.blitNoCarryHL
	ld a, e
	add a, PC_STRIDE - PC_SIZE
	ld e, a
	jr nc, .blitNoCarryDE
	inc d
.blitNoCarryDE
	pop bc
	dec b
	jr nz, .blitRowLoop

	; exit coords + ladder offset (for the warp entry + boss position below)
	ld a, [sProcCaveStagingExitY]
	ld [wBuffer + wProcCaveExitY], a
	ld a, [sProcCaveStagingExitX]
	ld [wBuffer + wProcCaveExitX], a
	ld a, [sProcCaveStagingLadderOffset]
	ld [wBuffer + wProcCaveLadderOffset], a

	; close SRAM
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a

	; --- re-apply exit warp entry (wWarpEntries entry 1) ---
	ld hl, wWarpEntries + 4
	ld a, [wBuffer + wProcCaveExitY]
	add a, a
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hli], a
	ld a, [wBuffer + wProcCaveExitX]
	add a, a
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hl], a

	; --- boss sprite position (slot 1 = wSprite01StateData2MapY) ---
	ld hl, wSprite01StateData2MapY
	ld a, [wBuffer + wProcCaveExitY]
	add a, a
	add a, 4
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hli], a
	ld a, [wBuffer + wProcCaveExitX]
	add a, a
	add a, 4
	ld b, a
	ld a, [wBuffer + wProcCaveLadderOffset]
	add a, b
	ld [hl], a

	call PCPlaceWildAreaItems        ; restores positions/items from SRAM
	call PCPlaceBoss                 ; species/level into wMapSpriteExtraData
	call PCPlaceStageEventNpcs       ; Phase 7b: stage-event NPC slots 6-7
	call PCApplyStageEventTrainers   ; Phase 7e: their OPP class and team
	farcall CaveSubroomArm           ; Phase 4: the ladders into the subroom

	xor a
	ld [wProcCavePreloadReady], a
	ret

; ============================================================
; PCPlaceBoss (reverted 2026-06-27 to its original, single-phase form -
; the lighter "carve-only" preload split no longer needs this staged,
; since it now runs entirely during PCFinalizeCave, directly against
; live state, same as before any of this preload work existed)
; Rolls a random species (reusing the EXISTING reward-pokemon machinery -
; GetRewardMonLevel + Random_Pokemon_Selection, same calls
; rogue_pokemon_randomized_batch already makes for wRoguePokemon1-3 - and
; reusing wRoguePokemon1 itself as scratch, by explicit choice,
; rather than adding a new WRAM variable) and patches it into the boss
; object_event's compiled data (data/maps/objects/ProceduralCave1.asm,
; the 5th declared object - sprite slot 5). No position patch needed -
; the boss is declared at a fixed tile (18,38), right in front of the
; static entrance warp, same reasoning as why the entrance itself needs
; no runtime position patch. See that object_event's comment for the
; OW_POKEMON/EngageMapTrainer mechanism this relies on.
; ============================================================
; ============================================================
; PCGetBossLevel
; Sets wCurEnemyLevel to the boss's level based on wBattleCount,
; using a separate table with higher levels than GetRewardMonLevel
; (which caps reward pokemon at 50 - boss should be notably stronger).
; ============================================================
PCGetBossLevel::
	call GetRunProgress
	cp LAST_ROUND_BATTLECOUNT + 1
	jr c, .noClamp
	ld a, LAST_ROUND_BATTLECOUNT
.noClamp
	ld b, 0
.getRound
	cp ROUND_BATTLES
	jr c, .gotRound
	sub ROUND_BATTLES
	inc b
	jr .getRound
.gotRound
	ld hl, PCBossLevelTable
	ld c, b
	ld b, 0
	add hl, bc
	ld a, [hl]
	ld [wCurEnemyLevel], a
; The LEVELS setting applies to wild areas too (2026-10-09): without it the boss
; stayed at full level while the easier settings' players ran lower, so on VERY
; EASY it sat ~7 levels over the starter, the hardest fight of its round.
; Endless growth first, through the same wild-area funnel.
	farcall RogueApplyWildLevelModifiers ; preserves bc/de/hl
; A wild-area boss stops at the PLAYER's cap, not ENEMY_MAX_LEVEL: beating it
; offers it as a gift at this same level, and it must not drop levels on the
; way into the party (2026-10-29; ENDLESS_MODE_CHECKPOINT_G.md).
	ld a, [wCurEnemyLevel]
	cp MAX_LEVEL + 1
	ret c
	ld a, MAX_LEVEL
	ld [wCurEnemyLevel], a
	ret

; ============================================================
; PCBossEngageLevel  -- farcalled from EngageMapTrainer (HOME) when an
; OW_POKEMON whose species is the staged boss engages.
; The boss's map object stores its level with OW_POKEMON in bit 7, so the engage
; path keeps only bits 0-6: an Endless boss above 127 would fight at its level
; minus 128. Recompute the real level (PCGetBossLevel is deterministic) and put
; it back, but only when its low 7 bits match the stored ones, so an ordinary
; overworld mon of the same species keeps its own level.
; Clobbers a/bc/hl and wCurEnemyLevel (InitBattleEnemyParameters rewrites it).
; ============================================================
PCBossEngageLevel::
	call PCGetBossLevel
	ld a, [wCurEnemyLevel]
	ld b, a
	and $7f
	ld c, a
	ld a, [wEngagedTrainerSet]
	cp c
	ret nz
	ld a, b
	ld [wEngagedTrainerSet], a
	ret

; Entrance table for randomized entrance experiment.
; 4 bytes per entry: EntranceX, EntranceY, EntranceEdge, warp_id
; warp_id matches the warp_event index in ProceduralCave1_Object (1-based):
;   1=bottom(9,19), 3=top(9,0), 4=left(0,9), 5=right(19,9)
PCEntranceTable:
	db  9, 19, PC_EDGE_BOTTOM, 1  ; bottom (confirmed working, block 9,19)
	db  1,  9, PC_EDGE_LEFT,   4  ; left  (1 block inside border, block 1,9)
	db 18,  9, PC_EDGE_RIGHT,  5  ; right (1 block inside border, block 18,9)
	db  1,  9, PC_EDGE_LEFT,   4  ; left repeated (top dropped: view ptr in border at Y=0)

INCLUDE "data/balance/wild_boss_levels.asm"

; ============================================================
; PCRollMonClass
; Rolls a Random_Pokemon_Selection class (1=pokeball .. 4=masterball),
; biased toward rarer tiers as wBattleCount rises. Reuses the existing
; reward-pool class system instead of a bespoke species table.
; INPUT:  b = extra rarity bump (0 = wild baseline, higher = rarer, e.g. boss)
; OUTPUT: c = class 1-4, d = round index, e = raw roll. Clobbers a, b, hl.
; Exported (::) so procedural_CEMETERY_gen.asm can farcall it (cross-bank -
; see PCemAvoidGhostBoss) rather than duplicating this formula.
; ============================================================
PCRollMonClass::
	; round = clamp(wBattleCount, 0, 89) / 10  → 0-8
	call GetRunProgress
	cp LAST_ROUND_BATTLECOUNT + 1
	jr c, PCRollMonClassAtProgress
	ld a, LAST_ROUND_BATTLECOUNT
; a = progress (unclamped from PCRollBossClass in Endless), b = bump.
PCRollMonClassAtProgress:
	ld d, 0
.divLoop
	cp ROUND_BATTLES
	jr c, .gotRound
	sub ROUND_BATTLES
	inc d
	jr .divLoop
.gotRound
	; bonus = round * WILD_CLASS_ROUND_STEP + bump (saturating at 255)
	ld a, d
	ASSERT WILD_CLASS_ROUND_STEP == 8
	add a, a
	add a, a
	add a, a
	add a, b
	jr nc, .noBonusClamp
	ld a, 255
.noBonusClamp
	ld b, a
	call Random         ; a = 0-255
.rolled
	ld e, a
	push de             ; keep the round and roll for the campaign boss cap
	ld hl, PCWildClassWidths
	call RollSpreadClass ; c = class 1-4
	pop de
	ret

; pokeball 205 / great 38 / ultra 10 / master 3, the pre-spread odds
PCWildClassWidths:
	db 3, 205, 205 + 38, 205 + 38 + 10, 0

; ============================================================
; PCRollBossClass / PCRollBossClassFar
; The one class roll every wild-area boss uses (cave, cemetery and its ghost
; reroll, facility, forest): PCRollMonClass with WILD_BOSS_RARITY_BUMP.
; Endless (depth >= 1) changes two things, both bosses only
; (ENDLESS_MODE_CHECKPOINT_E.md section 3, answers Q1 and step 3):
;   - the round is NOT clamped at LAST_ROUND, so the bonus keeps climbing and
;     saturates at 255 by round 20;
;   - a Master roll gets EndlessUberStep, which may turn it into BOSS_CLASS_UBER.
; Campaign Master rolls outside the round's cap become Ultra.
; OUTPUT: c (PCRollBossClass) / e (Far) = class 1-4, or BOSS_CLASS_UBER.
; Clobbers a, bc, d, hl (and e for the plain entry).
;
; The Far face returns in e: Bankswitch overwrites bc on the way back, so a
; class in c cannot cross a farcall (procedural_cemetery_gen.asm once handed
; PCRollMonClass its own bank number as the bump that way).
; ============================================================
PCRollBossClassFar::
	call PCRollBossClass
	ld e, c
	ret

PCRollBossClass:
	ld b, WILD_BOSS_RARITY_BUMP
	ld a, [wEndlessDepth]
	and a
	jr z, .campaign
	call GetRunProgress           ; unclamped; preserves b
	call PCRollMonClassAtProgress ; c = class 1-4
	ld a, c
	cp RARITY_TIER_MASTERBALL + 1 ; class ids are 1-based
	ret nz
	farcall EndlessUberStep       ; carry = Uber; bc does not survive
	ld c, RARITY_TIER_MASTERBALL + 1
	ret nc
	ld c, BOSS_CLASS_UBER
	ret
.campaign
	call PCRollMonClass
	ld a, c
	cp RARITY_TIER_MASTERBALL + 1
	ret nz
	ld hl, PCBossMasterWidths
	ld a, e
	ld e, d
	ld d, 0
	add hl, de
	add [hl]                      ; carry if the roll is in the capped Master band
	ret c
	dec c
	ret

; ============================================================
; PCGetWildLevel / PCRollWildEncounter
; Wild encounter substitution for the procedural cave. Level scales with
; wBattleCount (lower than the boss table); species come from the rarity-
; class pool, biased by wBattleCount. Called from the wild-encounter hijack
; in engine/battle/wild_encounters.asm.
; ============================================================
PCGetWildLevel:
	call GetRunProgress
	cp LAST_ROUND_BATTLECOUNT + 1
	jr c, .noClamp
	ld a, LAST_ROUND_BATTLECOUNT
.noClamp
	ld b, 0
.getRound
	cp ROUND_BATTLES
	jr c, .gotRound
	sub ROUND_BATTLES
	inc b
	jr .getRound
.gotRound
	ld hl, PCWildLevelTable
	ld c, b
	ld b, 0
	add hl, bc
	ld a, [hl]          ; base level (minimum for this round)
	push af
	ld c, 3
	call Rangerandom    ; 0, 1, or 2
	pop bc              ; b = base level
	add a, b            ; base + rand(3)
	ld [wCurEnemyLevel], a
	farcall RogueApplyWildLevelModifiers ; Endless growth + LEVELS, as on the boss above
	ret

INCLUDE "data/balance/wild_levels.asm"

PCRollWildEncounter::
	call PCGetWildLevel                  ; wCurEnemyLevel (set before species pick)
	ld b, 0                              ; no extra bump - wild is the baseline
	call PCRollMonClass                  ; c = rarity class biased by wBattleCount
	ld e, c                              ; the class can only cross a farcall in e
	farcall Random_Wild_Selection_Far ; → d = species, NO ownership check; master gated by round
	ld a, d
	ld [wCurPartySpecies], a
	ld [wEnemyMonSpecies2], a
	ret

PCPlaceBoss:
	; Species already rolled by PCRollBoss during PCPreloadCave and stored
	; in wRoguePokemon1. Re-rolling here would draw different RNG values
	; and produce a different species than the sprite that was loaded.
	; Level is re-derived (deterministic from wBattleCount, same result).
	call PCGetBossLevel             ; sets wCurEnemyLevel

	; wMapSpriteExtraData is 2 bytes/slot, (slot-1)*2 offset - slot 1
	; (the boss, 1st declared object_event) = offset 0
	ld hl, wMapSpriteExtraData + 0
	ld a, [wRoguePokemon1]          ; species from PCRollBoss in PCPreloadCave
	ld [hli], a                     ; "trainer class" slot = species
	ld a, [wCurEnemyLevel]
	set 7, a                        ; OW_POKEMON ($80) - confirmed this is
	ld [hl], a                      ; the bit EngageMapTrainer checks to
	ret                             ; treat this as a wild mon, not a trainer

; ============================================================
; PCPlaceWildAreaItems (reverted 2026-06-27 to its original, single-
; phase form - the lighter "carve-only" preload split no longer needs
; this staged, since it now runs entirely during PCFinalizeCave,
; directly against live state, same as before any of this preload work
; existed)
; Places the 4 wild area pokeballs by picking straight from the cave's
; REAL, FINAL floor layout - not by tracking any particular carve walk's
; endpoint. Each candidate must (a) be real floor (PC_BLOCK_FLOOR) right
; now, and (b) keep at least PC_ITEM_MIN_DIST (Chebyshev) away from the
; entrance and from every already-placed ball, with a bounded retry
; budget that gives up on (b) - never on (a) - if the map doesn't have
; enough room to satisfy it. Run LAST in GenerateProceduralCave, after
; carving/autotiling/decoration/exit-ladder have all permanently settled,
; so "is this cell floor" can never go stale afterward.
; ============================================================
; ============================================================
; PCItemTooClose
; Chebyshev spacing test for a pokeball candidate against one fixed point.
; INPUT:  b = point block X, c = point block Y; the candidate is read from
;         wProcCaveCurX / wProcCaveCurY.
; OUTPUT: carry SET = closer than PC_ITEM_MIN_DIST, i.e. reject.
; Clobbers a/d. Preserves b/c/e/hl (PCAbs touches only a).
;
; Factored out of PCPlaceWildAreaItems' entrance and exit checks, which were
; the same sixteen instructions twice. Bank #5 has almost no slack left, so the
; boss check pays for itself instead of duplicating the block a third time.
; ============================================================
PCItemTooClose:
	ld a, [wBuffer + wProcCaveCurX]
	sub b
	call PCAbs
	ld d, a                       ; d = |dx|
	ld a, [wBuffer + wProcCaveCurY]
	sub c
	call PCAbs                    ; a = |dy|
	cp d
	jr nc, .haveMax
	ld a, d
.haveMax
	cp PC_ITEM_MIN_DIST           ; carry set when the Chebyshev distance is short
	ret

PCPlaceWildAreaItems:
	; On re-entry, restore positions/items from SRAM instead of re-rolling.
	; (Re-rolling moves the balls every time the player enters the cave.)
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	ld [rRAMB], a
	ld a, [sProcCaveBallsStaged]
	and a
	jr z, .pcbFreshRoll
	; --- restore: SRAM XY → sprite MapY/MapX, SRAM items → wRogueItem/2/3/4 ---
	; XY layout in SRAM: Y0,X0,Y1,X1,Y2,X2,Y3,X3 (already *2+4 transformed)
	; Sprite layout: wSprite01StateData2MapY + 16*(ball+1) for balls 0-3
	ld hl, sProcCaveBallXY
	ld de, wSprite01StateData2MapY + 16 ; slot 2 = first pokeball
	ld b, 4
.pcbRestoreXY
	ld a, [hli]                    ; tile Y
	ld [de], a
	inc de
	ld a, [hli]                    ; tile X
	ld [de], a
	ld a, e                        ; advance DE by 15 → next slot's MapY (+16 total)
	add a, 15
	ld e, a
	jr nc, .pcbNoCarryRXY
	inc d
.pcbNoCarryRXY
	dec b
	jr nz, .pcbRestoreXY
	; restore items: HL now = sProcCaveBallXY+8 = sProcCaveBallItems
	ld hl, sProcCaveBallItems
	ld de, wRogueItem
	ld b, 4
.pcbRestoreItem
	ld a, [hli]
	ld [de], a                     ; low byte of each dw slot
	inc de
	inc de                         ; skip high byte
	dec b
	jr nz, .pcbRestoreItem
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ld [rRAMG], a
	ret
.pcbFreshRoll
	; Snapshot the exit (= boss) cell while SRAM is still open. See
	; wProcCaveBossX's declaration for why wProcCaveExitX/Y is not readable
	; from this routine.
	ld a, [sProcCaveStagingExitX]
	ld [wBuffer + wProcCaveBossX], a
	ld a, [sProcCaveStagingExitY]
	ld [wBuffer + wProcCaveBossY], a
	; Phase 7b: snapshot the stage-event hideout in the same open-SRAM window,
	; for the rejection test below. Taken unconditionally, even with no event
	; armed - the cell is a real dead end either way, and branching on
	; wStageEvent here would make ball layout depend on whether an event was
	; rolled, which is a gratuitous extra way for two builds to diverge.
	ld a, [sStageEventHideoutX]
	ld [wBuffer + wProcCaveHideoutX], a
	ld a, [sStageEventHideoutY]
	ld [wBuffer + wProcCaveHideoutY], a
	; first entry: close SRAM and run the placement algorithm
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ld [rRAMG], a
	xor a
	ld [wBuffer + wProcCaveItemCounter], a
.placeLoop
	ld a, 80
	ld [wBuffer + wProcCaveIncludeRocks], a   ; spacing-retry budget
.spacingRetry
	; --- find ANY real floor cell first ---
	ld b, 200
.floorRetry
	ld c, PC_SIZE
	call Rangerandom
	ld [wBuffer + wProcCaveCurX], a
	ld c, PC_SIZE
	call Rangerandom
	ld [wBuffer + wProcCaveCurY], a
	push bc
	call PCReadCell
	cp PC_BLOCK_FLOOR
	jr nz, .notFloor
	; Reject floor that touches water: that is a peninsula island the river's
	; autotile pass minted inside itself, and a ball there is unreachable.
	; See PCFloorTouchesWater's header for the measurement behind this.
	call PCFloorTouchesWater
	jr c, .notFloor
	pop bc
	jr .gotFloor
.notFloor
	pop bc
	dec b
	jr nz, .floorRetry
	; Never return with the authored balls still stacked and no item IDs.
	; As on spacing exhaustion, relax distance but never share a cell.
	call PCFindFreeBallCell
	jp .accept
.gotFloor
	; --- must be far enough from the entrance ---
	ld a, [wBuffer + wProcCaveEntranceX]
	ld b, a
	ld a, [wBuffer + wProcCaveEntranceY]
	ld c, a
	call PCItemTooClose
	jr c, .spaceFail
	; --- must be far enough from the exit, where the boss stands ---
	; Exact overlap is already impossible: PCPlaceExitLadder has overwritten the
	; exit cell with a ladder block by now, and the candidate test above only
	; accepts PC_BLOCK_FLOOR. What this rejects is a ball sitting immediately
	; NEXT to the boss, which nothing else here was checking. The boss's own
	; sub-tile ladder offset is ignored; it is well under one block.
	ld a, [wBuffer + wProcCaveBossX]
	ld b, a
	ld a, [wBuffer + wProcCaveBossY]
	ld c, a
	call PCItemTooClose
	jr c, .spaceFail
	; --- must be far enough from the stage-event hideout (Phase 7b) ---
	; Unlike the boss, exact overlap here is NOT already impossible: the
	; hideout is left as plain PC_BLOCK_FLOOR, which is exactly what the
	; candidate test accepts, so a ball can and did land right on the villain
	; (measured 5.0% of caves before this check existed).
	;
	; The STAGE_EVENT_NO_HIDEOUT sentinel MUST be skipped explicitly rather
	; than left to fall through the distance test. It is tempting to assume
	; $ff is simply "very far away", but PCAbs is negate-if-bit-7, not a true
	; absolute value over a wider type: cur - $ff wraps to cur + 1, so a
	; sentinel hideout reads as a distance of 1-20 and would spuriously reject
	; every candidate near the top-left corner.
	ld a, [wBuffer + wProcCaveHideoutX]
	cp STAGE_EVENT_NO_HIDEOUT
	jr z, .hideoutOK
	ld b, a
	ld a, [wBuffer + wProcCaveHideoutY]
	ld c, a
	call PCItemTooClose
	jr c, .spaceFail
.hideoutOK
	; --- must be far enough from each already-placed ball ---
	ld a, [wBuffer + wProcCaveItemCounter]
	and a
	jr z, .distOK
	ld b, a
	ld hl, wBuffer + wProcCaveBallPos
.checkBallLoop
	ld a, [wBuffer + wProcCaveCurX]
	ld c, a
	ld a, [hli]
	sub c
	call PCAbs
	ld c, a
	ld a, [wBuffer + wProcCaveCurY]
	ld e, a
	ld a, [hli]
	sub e
	call PCAbs
	cp c
	jr nc, .haveMaxBall
	ld a, c
.haveMaxBall
	cp PC_ITEM_MIN_DIST
	jr c, .spaceFail
	dec b
	jr nz, .checkBallLoop
.distOK
	jr .accept
.spaceFail
	ld a, [wBuffer + wProcCaveIncludeRocks]
	dec a
	ld [wBuffer + wProcCaveIncludeRocks], a
	jp nz, .spacingRetry   ; jp: the exit-distance check above pushed this past jr range
	; Budget spent: spacing is waived, an exact overlap is not. Rolling again
	; from 0 wraps the budget to 255, a fresh round (procedural_overlap_fallbacks.asm).
	farcall PCBallCellTaken
	jp c, .spacingRetry
.accept
	; record position for future spacing checks
	ld a, [wBuffer + wProcCaveItemCounter]
	add a, a
	ld c, a
	ld b, 0
	ld hl, wBuffer + wProcCaveBallPos
	add hl, bc
	ld a, [wBuffer + wProcCaveCurX]
	ld [hli], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [hl], a

	; position the matching sprite slot (itemCounter+2 - boss is slot 1,
	; pokeballs start at slot 2, see data/maps/objects/ProceduralCave1.asm)
	ld a, [wBuffer + wProcCaveItemCounter]
	inc a                          ; +1: item 0->slot 2, item 1->slot 3, etc.
	add a, a
	add a, a
	add a, a
	add a, a                       ; *16
	ld hl, wSprite01StateData2MapY
	add a, l
	ld l, a
	jr nc, .noCarrySpriteSlot
	inc h
.noCarrySpriteSlot
	ld a, [wBuffer + wProcCaveCurY]
	add a, a                       ; block -> tile (*2) + 4 fixed offset to
	add a, 4                       ; match the object_event coordinate origin
	ld [hli], a                    ; (block 0,0 = event location 4,4 in the
	ld a, [wBuffer + wProcCaveCurX] ; engine's sprite table convention, confirmed
	add a, a                       ; by measurement - warp coords don't need
	add a, 4                       ; this because warps use a different origin)
	ld [hl], a

	; Roll a random item, rejecting an exact duplicate of any already-placed
	; ball (same item class is fine, same exact item ID is not). Store into
	; a per-ball temp slot; all 4 are written to wRogueItem/2/3/4 together
	; after the loop.
	ld a, 8
	ld [wBuffer + wProcCaveItemRetry], a
.pcbRollItem
	ld c, 4
	call Rangerandom
	ld [wRogueDoorSelection], a
	farcall Random_Item_Selection   ; result → wRogueItem
	ld a, [wBuffer + wProcCaveItemCounter]
	and a
	jr z, .pcbItemOK                ; first ball - nothing to compare against
	ld b, a                         ; b = number of earlier balls
	ld hl, wBuffer + wProcCaveItemTemp
	ld a, [wRogueItem]
	ld c, a                         ; c = candidate item ID
.pcbDupCheck
	ld a, [hli]
	cp c
	jr z, .pcbDup
	dec b
	jr nz, .pcbDupCheck
	jr .pcbItemOK
.pcbDup
	ld a, [wBuffer + wProcCaveItemRetry]
	dec a
	ld [wBuffer + wProcCaveItemRetry], a
	jr nz, .pcbRollItem             ; re-roll
	; budget exhausted - accept the duplicate rather than loop forever
.pcbItemOK
	ld a, [wBuffer + wProcCaveItemCounter]
	ld c, a
	ld b, 0
	ld hl, wBuffer + wProcCaveItemTemp
	add hl, bc
	ld a, [wRogueItem]
	ld [hl], a                      ; temp[counter] = candidate

	ld a, [wBuffer + wProcCaveItemCounter]
	inc a
	ld [wBuffer + wProcCaveItemCounter], a
	cp 4
	jp nz, .placeLoop
	; all 4 rolled - write the temp items out to wRogueItem/2/3/4 (dw low bytes)
	ld hl, wBuffer + wProcCaveItemTemp
	ld de, wRogueItem
	ld b, 4
.pcbWriteItems
	ld a, [hli]
	ld [de], a
	inc de
	inc de
	dec b
	jr nz, .pcbWriteItems
	; all 4 balls placed - save positions and items to SRAM for future entries
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	ld [rRAMB], a
	ld hl, sProcCaveBallXY
	ld de, wSprite01StateData2MapY + 16
	ld b, 4
.pcbSaveXY
	ld a, [de]                     ; tile Y already in sprite table
	ld [hli], a
	inc de
	ld a, [de]                     ; tile X
	ld [hli], a
	ld a, e
	add a, 15
	ld e, a
	jr nc, .pcbNoCarrySXY
	inc d
.pcbNoCarrySXY
	dec b
	jr nz, .pcbSaveXY
	ld hl, sProcCaveBallItems
	ld de, wRogueItem
	ld b, 4
.pcbSaveItem
	ld a, [de]
	ld [hli], a
	inc de
	inc de
	dec b
	jr nz, .pcbSaveItem
	ld a, 1
	ld [sProcCaveBallsStaged], a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ld [rRAMG], a
	ret

; Space emergency: this guard can be cut for 64 B in $3F. Remove this
; helper and replace its call + jp .accept above with ret. That restores
; the extremely rare zero-item pickup crash if all 200 probes fail.
; See test_cave_ball_fallback.py and the ROM Bible before cutting.
; Exhausted the 200 random floor probes for one ball. Scan each block
; once without drawing more RNG or borrowing the earlier balls' scratch.
; PCBallCellTaken excludes the entrance, hideout and all prior balls.
; The boss stands on a ladder, not PC_BLOCK_FLOOR.
PCFindFreeBallCell:
	xor a
	ld [wBuffer + wProcCaveCurY], a
.row
	xor a
	ld [wBuffer + wProcCaveCurX], a
.cell
	call PCReadCell
	cp PC_BLOCK_FLOOR
	jr nz, .next
	call PCFloorTouchesWater
	jr c, .next
	farcall PCBallCellTaken
	ret nc
.next
	ld hl, wBuffer + wProcCaveCurX
	inc [hl]
	ld a, [hl]
	cp PC_SIZE
	jr c, .cell
	ld hl, wBuffer + wProcCaveCurY
	inc [hl]
	ld a, [hl]
	cp PC_SIZE
	jr c, .row
	; No legal floor at all. Park this slot well outside the viewport.
	; .accept still rolls its item and saves its position for re-entry.
	ld a, [wBuffer + wProcCaveItemCounter]
	add a, PC_SIZE * 2
	ld [wBuffer + wProcCaveCurX], a
	ld [wBuffer + wProcCaveCurY], a
	ret

; ============================================================
; PCSprinkleFloorDecor
; Places NUM_PC_FLOOR_DECOR floor-obstacle decals (IDs 12-19 - 4 distinct
; corner-decal motifs, each duplicated under two IDs, confirmed via
; direct .bst decode: every one of the 8 is 12/16 raw tiles
; Cavern_Coll-passable, with the other 4 forming a single 2x2
; impassable corner in a different corner per ID) onto random
; already-real-floor cells (PC_BLOCK_FLOOR, never the entrance/exit/
; item cells - those no longer read as plain floor by this point).
;
; A single decal alone can never block its own cell - it only takes one
; of the cell's 4 movement-tile quadrants, leaving the other 3 open, and
; every direction crosses via 2 parallel tiles so removing 1 still
; leaves the other available. BUT two decals on ADJACENT cells CAN
; combine into a real, total blockage if they block DIFFERENT rows/
; columns on their facing sides ("crossed" alignment) - e.g. one cell
; blocking its bottom-right while its north neighbor blocks its
; top-right: the top crossing fails because the north cell's side is
; blocked, AND the bottom crossing fails because the south cell's side
; is blocked - neither of the 2 parallel routes has both ends open.
; Confirmed for real with a labeled debug screenshot: ID 17 directly
; north of ID 18 is exactly this case (17 blocks its own bottom-left,
; 18 blocks its own top-right) and is genuinely impassable - not a
; theoretical worry, an actual case found and verified in testing.
; PCNearFloorDecor below rejects any candidate adjacent to an existing
; decal, which fully prevents this (a lone decal is always safe per the
; first paragraph, so "never adjacent to another decal" is sufficient,
; not just risk-reducing).
; ============================================================
DEF NUM_PC_FLOOR_DECOR EQU 3
DEF wProcCaveFloorDecorCount EQU 0  ; reused offset, same numeric slot
                                    ; PCPlaceDropIn later reuses for its
                                    ; own counter - this function always
                                    ; finishes before that one starts

PCFloorDecorTable:
	db 12, 13, 14, 15, 16, 17, 18, 19

; ============================================================
; PCNearFloorDecor
; INPUT: wProcCaveCurX/Y = cell to check. OUTPUT: carry SET if any of
; the 4 orthogonal neighbors already holds a placed floor-decor ID
; (12-19) - see PCSprinkleFloorDecor's header comment for why two
; adjacent decals (even though each is individually harmless alone) can
; combine into a real blockage, and must never be allowed to be
; neighbors. Same save/restore-DX/DY structure as PCNearClaimed - safe
; here for the identical reason (long past the carving phase).
; ============================================================
PCNearFloorDecor:
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveDY], a

	dec a
	ld [wBuffer + wProcCaveCurY], a
	call PCReadCell
	call PCIsFloorDecorCarry
	jr c, .restore

	ld a, [wBuffer + wProcCaveDY]
	inc a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	call PCIsFloorDecorCarry
	jr c, .restore

	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveDX]
	dec a
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	call PCIsFloorDecorCarry
	jr c, .restore

	ld a, [wBuffer + wProcCaveDX]
	inc a
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	call PCIsFloorDecorCarry
.restore
	push af
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	pop af
	ret

; INPUT: a = a cell's current block ID. OUTPUT: carry SET if it's in
; the floor-decor ID range (12-19 inclusive), or is the entrance sign. The sign
; blocks its block's bottom-right quadrant, so a decal directly below it that
; blocks the top-left closes a one-block corridor just like two decals do, and
; that corridor is the only way out of the entrance (1 cave in 10,000).
PCIsFloorDecorCarry:
	cp PC_BLOCK_SIGN
	jr z, .yes
	cp 12
	jr c, .no
	cp 20
	jr nc, .no
.yes
	scf
	ret
.no
	and a
	ret

PCSprinkleFloorDecor:
	xor a
	ld [wBuffer + wProcCaveFloorDecorCount], a
.sprinkleLoop
	ld b, 200
.retry
	ld c, PC_SIZE
	call Rangerandom
	ld [wBuffer + wProcCaveCurX], a
	ld c, PC_SIZE
	call Rangerandom
	ld [wBuffer + wProcCaveCurY], a
	push bc
	call PCReadCell                ; clobbers b - preserve our retry counter
	pop bc
	cp PC_BLOCK_FLOOR
	jr nz, .notFloor
	push bc
	call PCNearFloorDecor           ; reject anything next to an existing
	pop bc                          ; decal - see header comment for why
	jr nc, .gotFloor
.notFloor
	dec b
	jr nz, .retry
	ret                             ; couldn't find a valid cell - bail out, harmless
.gotFloor
	ld c, 8
	call Rangerandom
	ld c, a
	ld hl, PCFloorDecorTable
	ld b, 0
	add hl, bc
	ld a, [hl]
	call PCWriteCell

	ld a, [wBuffer + wProcCaveFloorDecorCount]
	inc a
	ld [wBuffer + wProcCaveFloorDecorCount], a
	cp NUM_PC_FLOOR_DECOR
	jr nz, .sprinkleLoop
	ret

; ============================================================
; Drop-in stamps (DRAFT 5, IMPLEMENTED 2026-06-26): small hand-authored
; .blk files, dropped onto a verified-clear rectangle of the finished
; cave. Hand-authored, not extracted from existing maps. Two backing
; types. The old filenames encoded which type by a "1tile"/"25tile"
; prefix; the files are now named by footprint (`<W>x<H>`, matching the
; Facility's convention) instead, so that distinction is documented here
; and by the PC_DROPIN_BUF_* comment on each PCDropInTable row below:
; - floor-backed (PC_BLOCK_FLOOR, PC_DROPIN_BUF_FLOOR): the file holds
;   ONLY the stamp's own interior (confirmed by decoding the old
;   1tilepooldrop.blk - 4 bytes, all raw value 96, no edge variation at
;   all - floor needs no edge transition, matching PCSprinkleFloorDecor's
;   same reasoning). Needs a SEPARATE, runtime-checked-but-never-written
;   1-cell buffer ring of real floor around its own footprint, so nothing
;   else (an item, the boss, floor decor, another stamp) ends up jammed
;   directly against it. Matches the reference example exactly: "for the
;   2x2 pool a 4x4 space would be required to drop in" - 2x2 footprint +
;   1-cell buffer on all 4 sides = 4x4 checked, only the inner 2x2
;   actually written.
; - fill-backed (background 25, PC_DROPIN_BUF_FILL): backed by plain fill
;   (25, the same "untouched" cells PCDecorateLast targets). The file
;   BAKES ITS OWN buffer/edge-ring directly into its data (confirmed by
;   decoding ProceduralCave_4x4_pool_decor.blk - a 4x4 block whose outer
;   ring is real autotile edge IDs, 21/24/26/29, the exact same N/S/E/W-
;   alone IDs PCAutotilePass itself uses, framing a 2x2 pool-texture
;   interior - not generic fill). So the file's own declared width/height
;   IS the full required space already; no extra runtime buffer on top of
;   it (PC_DROPIN_BUF_FILL = 0).
;
; Picks one random stamp, rejection-samples a valid top-left corner for
; its full checked rectangle (footprint + 2*buffer on each axis), then
; writes only the stamp's own inner W x H bytes - the buffer ring (if
; any) is read-only, never modified. Gives up gracefully (no stamp this
; generation) if no valid spot is found in budget - same idiom as
; PCPlaceWildAreaItems's spacing retry.
; ============================================================
DEF PC_DROPIN_BUF_FLOOR EQU 1   ; 1-tile runtime-checked buffer, floor-backed
DEF PC_DROPIN_BUF_FILL  EQU 0   ; fill-backed stamps bake their own buffer/edges
DEF NUM_PC_DROPINS      EQU 3
; maps/1tilepooldrop.blk (a 2x2 plain-96 pool patch) axed 2026-06-27 -
; decided after seeing it in actual play: "doesn't work
; visually." The file itself is left in maps/, still under its old name
; since it is comment-only now, in case it's revisited later; it is just
; no longer wired into the table below.

PCDropIn1x3TallRockData: INCBIN "maps/ProceduralCave_1x3_tallrock_decor.blk"
PCDropIn3x1WideRockData: INCBIN "maps/ProceduralCave_3x1_widerock_decor.blk"
PCDropIn4x4PoolData:     INCBIN "maps/ProceduralCave_4x4_pool_decor.blk"

; one row per stamp: width, height, background value, buffer
PCDropInTable:
	db 1, 3, PC_BLOCK_FLOOR, PC_DROPIN_BUF_FLOOR  ; 1x3 tall rock, floor-backed
	db 3, 1, PC_BLOCK_FLOOR, PC_DROPIN_BUF_FLOOR  ; 3x1 wide rock, floor-backed
	db 4, 4, 25,             PC_DROPIN_BUF_FILL   ; 4x4 pool, fill-backed (bakes its own edge ring)
PCDropInPtrTable:
	dw PCDropIn1x3TallRockData
	dw PCDropIn3x1WideRockData
	dw PCDropIn4x4PoolData

; ============================================================
; PCDropInCheckRect
; Checks whether the wProcCaveDropInTotalW x TotalH rectangle starting
; at (DropInOX, DropInOY) is ENTIRELY background value DropInBG.
; OUTPUT: carry SET if so.
; ============================================================
PCDropInCheckRect:
	xor a
	ld [wBuffer + wProcCaveDropInRow], a
.rowLoop
	xor a
	ld [wBuffer + wProcCaveDropInCol], a
.colLoop
	ld a, [wBuffer + wProcCaveDropInOX]
	ld b, a
	ld a, [wBuffer + wProcCaveDropInCol]
	add a, b
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDropInOY]
	ld b, a
	ld a, [wBuffer + wProcCaveDropInRow]
	add a, b
	ld [wBuffer + wProcCaveCurY], a
	call PCReadCell
	ld b, a
	ld a, [wBuffer + wProcCaveDropInBG]
	cp b
	jr nz, .fail

	ld a, [wBuffer + wProcCaveDropInCol]
	inc a
	ld [wBuffer + wProcCaveDropInCol], a
	ld b, a
	ld a, [wBuffer + wProcCaveDropInTotalW]
	cp b
	jr nz, .colLoop

	ld a, [wBuffer + wProcCaveDropInRow]
	inc a
	ld [wBuffer + wProcCaveDropInRow], a
	ld b, a
	ld a, [wBuffer + wProcCaveDropInTotalH]
	cp b
	jr nz, .rowLoop

	scf
	ret
.fail
	and a       ; clear carry
	ret

; ============================================================
; PCDropInWriteRect
; Writes the chosen stamp's own W x H bytes - INPUT: de = stamp data
; pointer - starting at (DropInOX+DropInBuf, DropInOY+DropInBuf). The
; buffer ring, if any, is left completely untouched.
; ============================================================
PCDropInWriteRect:
	xor a
	ld [wBuffer + wProcCaveDropInRow], a
.rowLoop
	xor a
	ld [wBuffer + wProcCaveDropInCol], a
.colLoop
	ld a, [wBuffer + wProcCaveDropInOX]
	ld b, a
	ld a, [wBuffer + wProcCaveDropInBuf]
	add a, b
	ld b, a
	ld a, [wBuffer + wProcCaveDropInCol]
	add a, b
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDropInOY]
	ld b, a
	ld a, [wBuffer + wProcCaveDropInBuf]
	add a, b
	ld b, a
	ld a, [wBuffer + wProcCaveDropInRow]
	add a, b
	ld [wBuffer + wProcCaveCurY], a

	ld a, [de]
	inc de
	push de                ; PERFORMANCE FIX 2026-06-26 regression: PCWriteCell
	call PCWriteCell        ; now clobbers de too (used for its computed write
	pop de                  ; address) - this relied on de surviving as the
	                        ; running stamp-data pointer across each iteration.

	ld a, [wBuffer + wProcCaveDropInCol]
	inc a
	ld [wBuffer + wProcCaveDropInCol], a
	ld b, a
	ld a, [wBuffer + wProcCaveDropInW]
	cp b
	jr nz, .colLoop

	ld a, [wBuffer + wProcCaveDropInRow]
	inc a
	ld [wBuffer + wProcCaveDropInRow], a
	ld b, a
	ld a, [wBuffer + wProcCaveDropInH]
	cp b
	jr nz, .rowLoop
	ret

; ============================================================
; PCDropInOverlapsSprite
; Checks the 4 wild-area-item sprite slots (1-4) and the boss (slot 5)
; against the FULL checked rectangle [DropInOX, DropInOX+DropInTotalW) x
; [DropInOY, DropInOY+DropInTotalH) - not just the inner write rectangle,
; to stay safely clear of the buffer too. OUTPUT: carry SET if any
; sprite's block position falls inside that rectangle.
;
; Found via real testing: PCPlaceDropIn ran with zero awareness of where
; PCPlaceWildAreaItems/PCPlaceBoss had already positioned their sprites,
; so a stamp could (and did, in a real run) land directly on top of an
; already-placed item, overwriting its floor tile underneath it.
; ============================================================
; PRELOAD PROTOTYPE 2026-06-27: used to read the LIVE wSprite01StateData2MapY
; table directly - but during preload, items 1-4 haven't been positioned
; there yet (that's deferred to finalize time, since that table is live,
; shared engine state for whatever map is actually loaded - Pallet Town's
; own NPCs while the player is standing in it, not yet our cave's). Reads
; the STAGED tile-coord metadata for items instead, and the boss's fixed,
; build-time-declared tile position (18,38 - data/maps/objects/
; ProceduralCave1.asm - never runtime-patched, so no staging needed for it).
; Reverted 2026-06-27 to reading the LIVE wSprite01StateData2MapY table
; directly - the lighter "carve-only" preload split runs this entirely
; during PCFinalizeCave, AFTER PCPlaceWildAreaItems/PCPlaceBoss have
; already positioned items/boss for real, so the live table is correct
; and current by the time this runs (no staging needed).
PCDropInOverlapsSprite:
	ld c, 0                         ; slot index 0 = boss (slot 1), 1-4 = pokeballs (slots 2-5)
.slotLoop
	ld a, c
	add a, a
	add a, a
	add a, a
	add a, a                        ; *16
	ld hl, wSprite01StateData2MapY
	add a, l
	ld l, a
	jr nc, .noCarrySlot
	inc h
.noCarrySlot
	ld a, [hli]                     ; tile Y (stored as block*2+4, see PCPlaceWildAreaItems)
	sub 4                           ; undo the fixed origin offset before /2
	srl a                           ; tile -> block
	ld b, a                         ; b = sprite's block Y
	ld a, [hl]                      ; tile X
	sub 4
	srl a
	ld d, a                         ; d = sprite's block X

	ld a, b
	ld e, a
	ld a, [wBuffer + wProcCaveDropInOY]
	ld b, a
	ld a, e
	sub b                           ; a = spriteBlockY - OY (wraps if negative)
	ld b, a
	ld a, [wBuffer + wProcCaveDropInTotalH]
	cp b
	jr c, .next                     ; TotalH <= b -> outside this axis
	jr z, .next

	ld a, d
	ld e, a
	ld a, [wBuffer + wProcCaveDropInOX]
	ld b, a
	ld a, e
	sub b
	ld b, a
	ld a, [wBuffer + wProcCaveDropInTotalW]
	cp b
	jr c, .next
	jr z, .next

	scf                              ; inside on both axes - overlap
	ret
.next
	inc c
	ld a, c
	cp 5
	jr nz, .slotLoop
	and a
	ret

PCPlaceDropIn:
	ld c, NUM_PC_DROPINS
	call Rangerandom
	ld [wBuffer + wProcCaveDropInIdx], a

	; row = idx*4 into PCDropInTable (W,H,BG,Buf per stamp)
	add a, a
	add a, a
	ld c, a
	ld b, 0
	ld hl, PCDropInTable
	add hl, bc
	ld a, [hli]
	ld [wBuffer + wProcCaveDropInW], a
	ld a, [hli]
	ld [wBuffer + wProcCaveDropInH], a
	ld a, [hli]
	ld [wBuffer + wProcCaveDropInBG], a
	ld a, [hl]
	ld [wBuffer + wProcCaveDropInBuf], a

	; totalW/H = W/H + 2*Buf
	ld a, [wBuffer + wProcCaveDropInBuf]
	add a, a
	ld b, a
	ld a, [wBuffer + wProcCaveDropInW]
	add a, b
	ld [wBuffer + wProcCaveDropInTotalW], a
	ld a, [wBuffer + wProcCaveDropInBuf]
	add a, a
	ld b, a
	ld a, [wBuffer + wProcCaveDropInH]
	add a, b
	ld [wBuffer + wProcCaveDropInTotalH], a

	; valid OX/OY range size = PC_SIZE - totalW/H + 1 (assumes
	; totalW/H <= PC_SIZE - true for every stamp currently authored;
	; not defended against a hypothetically oversized future stamp)
	ld a, [wBuffer + wProcCaveDropInTotalW]
	ld b, a
	ld a, PC_SIZE
	sub b
	inc a
	ld [wBuffer + wProcCaveDropInMaxOXRange], a
	ld a, [wBuffer + wProcCaveDropInTotalH]
	ld b, a
	ld a, PC_SIZE
	sub b
	inc a
	ld [wBuffer + wProcCaveDropInMaxOYRange], a

	ld b, 100
.retry
	ld a, [wBuffer + wProcCaveDropInMaxOXRange]
	ld c, a
	call Rangerandom
	ld [wBuffer + wProcCaveDropInOX], a
	ld a, [wBuffer + wProcCaveDropInMaxOYRange]
	ld c, a
	call Rangerandom
	ld [wBuffer + wProcCaveDropInOY], a

	push bc
	call PCDropInCheckRect
	pop bc
	jr nc, .failed
	push bc
	call PCDropInOverlapsSprite     ; don't land on an already-placed item/boss
	pop bc
	jr c, .failed
	jr .found
.failed
	dec b
	jr nz, .retry
	ret                              ; gave up - no drop-in this generation
.found
	ld a, [wBuffer + wProcCaveDropInIdx]
	add a, a
	ld c, a
	ld b, 0
	ld hl, PCDropInPtrTable
	add hl, bc
	ld e, [hl]
	inc hl
	ld d, [hl]
	call PCDropInWriteRect
	ret

; ============================================================
; PCPlaceExitLadder
; Stamps a random ladder-pool tile onto the exit's block position
; (wProcCaveCurX/Y must already be set to the exit position by the caller).
; No neighbor/direction logic needed - confirmed safe to place on any
; floor tile. Pool is {40, 39, 62}; 35 deliberately excluded ("to be
; safe"), 98 dropped after decoding gfx/blocksets/
; cavern.bst: 98 is 15/16 impassable raw tiles (almost entirely a wall
; graphic), unlike 39/40/62 which are mostly open floor with the ladder
; icon tucked into just one corner - confirmed via real PyBoy collision
; test that 98 specifically blocked movement, see
; [[redrogue-procedural-cave]].
; ============================================================
PCLadderTable:
	db 40, 39, 62
; Parallel table (same index) - sub-tile remainder needed for that ID's
; wWarpEntries position to land on its recognized raw tile, see the long
; comment above the wWarpEntries patch in GenerateProceduralCave. Derived
; from every real warp_event in SeafoamIslandsB1F: 39 always uses
; remainder 0 (icon is top-left), 40/62 always use remainder 1 (icon is
; bottom-right).
PCLadderOffsetTable:
	db 1, 0, 1

PCPlaceExitLadder:
	; read staged ladder ID from SRAM (rolled during PCPreloadCave so it
	; stays consistent across all cave entries in the same session)
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	ld [rRAMB], a
	ld a, [sProcCaveStagingLadderID]
	ld [wBuffer + wProcCaveLadderOffset], a ; temp: reuse slot to pass id
	ld a, [sProcCaveStagingLadderOffset]
	push af                                 ; save offset for later
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, [wBuffer + wProcCaveLadderOffset]
	ld c, a                                 ; c = ladder table index
	ld hl, PCLadderTable
	ld b, 0
	add hl, bc
	ld a, [hl]
	push bc                ; PERFORMANCE FIX 2026-06-26 regression: PCWriteCell
	call PCWriteCell        ; now clobbers c too (used for its row-table index) -
	pop bc                  ; this relied on c surviving across the call to
	                        ; reuse the SAME ladder index into PCLadderOffsetTable
	                        ; right after. Confirmed via a real A/B test (random
	                        ; wWarpEntries garbage appeared only with the new
	                        ; PCWriteCell, disappeared when temporarily reverted).
	; use staged offset (pushed at start of this function) instead of
	; re-reading PCLadderOffsetTable, which would require the same c value
	; and risks getting the wrong offset if c was clobbered
	pop af                  ; restore staged ladder offset
	ld [wBuffer + wProcCaveLadderOffset], a
	ret

; ============================================================
; PCEdgePoint
; INPUT: wProcCaveEdge (0-3), wProcCaveOffset (1-18)
; OUTPUT: wProcCaveCurX, wProcCaveCurY
; ============================================================
PCEdgePoint:
	ld a, [wBuffer + wProcCaveEdge]
	and a
	jr z, .top
	dec a
	jr z, .bottom
	dec a
	jr z, .left
	; right
	ld a, PC_SIZE - 1
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveOffset]
	ld [wBuffer + wProcCaveCurY], a
	ret
.left
	xor a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveOffset]
	ld [wBuffer + wProcCaveCurY], a
	ret
.bottom
	ld a, [wBuffer + wProcCaveOffset]
	ld [wBuffer + wProcCaveCurX], a
	ld a, PC_SIZE - 1
	ld [wBuffer + wProcCaveCurY], a
	ret
.top
	ld a, [wBuffer + wProcCaveOffset]
	ld [wBuffer + wProcCaveCurX], a
	xor a
	ld [wBuffer + wProcCaveCurY], a
	ret

; ============================================================
; PCRollTargetPoint  (1E, 2026-09-22)
; One roll of a carve target: a random edge that is not the entrance's, then a
; random offset 1-18 along it.
;
; Factored out of GenerateProceduralCave's target loop when the exit gained a
; re-roll. The instruction sequence is unchanged, so a non-exit target draws
; exactly the same two Rangerandom values in the same order it always did.
;
; OUTPUT: wProcCaveTargetX/Y, and wProcCaveCurX/Y left on the same point.
; Clobbers a/bc/hl.
; ============================================================
PCRollTargetPoint:
	; pick target edge: one of the 3 NOT equal to the entrance edge
	ld c, 3
	call Rangerandom
	ld b, a                        ; b = sub-index 0-2 (Rangerandom preserves b)
	ld a, [wBuffer + wProcCaveEntranceEdge]
	ld c, a
	add a, a                       ; a = edge*2
	add a, c                       ; a = edge*3
	add a, b                       ; + sub-index = table row*3 + col
	ld hl, PCOtherEdgesTable
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	ld [wBuffer + wProcCaveEdge], a

	ld c, 18
	call Rangerandom
	inc a
	ld [wBuffer + wProcCaveOffset], a
	call PCEdgePoint
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveTargetX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveTargetY], a
	ret

; ============================================================
; PCBossFarEnough  (1E, 2026-09-22)
; Is the rolled target at least PC_BOSS_MIN_DIST (Manhattan) from the
; entrance? The exit cell is where PCPlaceBoss stands the boss, so this is the
; boss's distance.
;
; PCManhattan measures target-to-CURRENT, so the current point is moved to the
; entrance first. It is deliberately LEFT there: PCCarveOne's first act is to
; set wProcCaveCurX/Y to the entrance anyway, so there is nothing to restore
; and no state for a restore to get wrong.
;
; PCManhattan also writes wProcCaveDX/DY, which is harmless here - PCCarveOne
; recomputes both through its own PCManhattan call, and PCStep recomputes them
; every step after that.
;
; OUTPUT: carry SET = accept. Clobbers a/bc/hl.
; ============================================================
PCBossFarEnough:
	ld a, [wBuffer + wProcCaveEntranceX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveEntranceY]
	ld [wBuffer + wProcCaveCurY], a
	call PCManhattan                ; a = |target - entrance|
	cp PC_BOSS_MIN_DIST             ; carry set when the distance is too SHORT
	ccf                             ; so invert it: carry set = far enough
	ret

PCOtherEdgesTable:
	db PC_EDGE_BOTTOM, PC_EDGE_LEFT,   PC_EDGE_RIGHT  ; entrance = TOP
	db PC_EDGE_TOP,    PC_EDGE_LEFT,   PC_EDGE_RIGHT  ; entrance = BOTTOM
	db PC_EDGE_TOP,    PC_EDGE_BOTTOM, PC_EDGE_RIGHT  ; entrance = LEFT
	db PC_EDGE_TOP,    PC_EDGE_BOTTOM, PC_EDGE_LEFT   ; entrance = RIGHT

; ============================================================
; PCStageHideoutCapture  (Phase 7b)
; Called once per iteration of PCPreloadCave's 5-target loop, after TargetX/Y
; are set. If this iteration's target is the stage-event hideout, mirrors it
; into sStageEventHideoutX/Y (BLOCK coords).
;
; WHY THE HIDEOUT IS ONE OF THE 4 UNUSED TARGETS. The loop rolls 5 edge points
; and promotes the one at wProcCaveExitIndex to the exit, and therefore to the
; boss's cell. The other four are carved to and then used for nothing. Taking
; one of them gives, by construction rather than by any search or distance
; math:
;   - reachable: PCCarveOne walks a corridor to every target, and its
;     deterministic L-connector writes floor onto the target cell itself, so
;     the hideout is never an isolated island
;   - never the boss's cell: a different index from wProcCaveExitIndex
;   - a dead end, on an edge that is not the entrance's (PCOtherEdgesTable),
;     which is exactly "hidden"
;
; WHY (exit + 1) mod 5 AND NOT A SECOND Rangerandom. The plan called for a
; second roll held in a spare wBuffer byte, citing offsets 21 and 29 as dead
; experiment slots. That went stale the same day: Phase 6 aliased both as the
; river's bounding box (wProcCaveRiverMinY/MaxY), and the overlay is now fully
; allocated, 0-29. Deriving the index instead costs no wBuffer byte AND no RNG
; draw, and loses nothing: all 5 targets get an independently rolled edge and
; offset, so "the target after the exit" is distributed identically to "a
; uniformly random target that is not the exit". Only the two INDICES are
; correlated, and no index is ever observable in play.
;
; SRAM is already open on bank 0 for the whole of PCPreloadCave (that is where
; the staging buffer lives and where every PCWriteCell in this loop is going),
; so this writes straight through with no enable/bank dance.
;
; WHY TWO CANDIDATES AND A SEPARATE RESOLVE STEP. A different INDEX is not a
; different CELL. Each target rolls its edge (1 of 3) and its offset (1 of 18)
; independently, so any two targets land on the same cell about 1 time in 54,
; and a hideout on the exit cell puts the villain inside the boss. That is not
; a hypothetical: measured with audit_cave_hideout.py, 1 collision in 200
; caves (seed 119, block (19,6)), which is the same exact-overlap class as the
; forest ball/boss bug Phase 1 fixed. So this captures candidates at BOTH
; (exit+1) mod 5 and (exit+2) mod 5, and PCStageHideoutResolve picks between
; them after the loop.
;
; Comparing after the loop rather than inside it is the whole trick. The exit
; cell is only known from iteration wProcCaveExitIndex onward, and the hideout
; candidate can be rolled either before or after that (index 0 comes before
; index 4), so an in-loop comparison would be right 4 times in 5 and silently
; wrong the fifth. Post-loop, both cells are always known and ordering stops
; mattering at all.
;
; Runs unconditionally, whether or not a stage event is armed: it is two byte
; writes, and keeping it out of the conditional means the value can never be
; left over from a previous cave.
; Clobbers a/b.
; ============================================================
PCStageHideoutCapture:
	ld a, [wBuffer + wProcCaveExitIndex]
	inc a
	cp 5                            ; same literal target count the loop uses
	jr c, .haveA
	xor a                           ; wrap 5 -> 0
.haveA
	ld b, a                         ; b = candidate A's target index
	ld a, [wBuffer + wProcCaveLoopI]
	cp b
	jr nz, .tryB
	ld a, [wBuffer + wProcCaveTargetX]
	ld [sStageEventHideoutX], a
	ld a, [wBuffer + wProcCaveTargetY]
	ld [sStageEventHideoutY], a
	ret
.tryB
	ld a, b
	inc a
	cp 5
	jr c, .haveB
	xor a
.haveB
	ld b, a                         ; b = candidate B's target index
	ld a, [wBuffer + wProcCaveLoopI]
	cp b
	ret nz                          ; this iteration is neither candidate
	ld a, [wBuffer + wProcCaveTargetX]
	ld [sStageEventHideoutAltX], a
	ld a, [wBuffer + wProcCaveTargetY]
	ld [sStageEventHideoutAltY], a
	ret

; ============================================================
; PCStageHideoutResolve  (Phase 7b)
; Called once, after PCPreloadCave's target loop, with SRAM still open on bank
; 0 and wProcCaveExitX/Y final. Promotes candidate B over candidate A if A
; landed on the exit cell, and disarms the hideout entirely if both did.
;
; Both colliding needs two independent 1-in-54 coincidences (~1 in 2,900
; caves). The response is STAGE_EVENT_NO_HIDEOUT rather than a third candidate
; or a nudge onto a neighbouring cell: at that point every carved dead end the
; generator produced is the boss's own, so there is genuinely nowhere hidden
; left to stand, and no event is a better answer than one stacked on the boss.
; $ff is also what unwritten SRAM reads, so consumers need one check, not two.
; Clobbers a/b.
; ============================================================
; ============================================================
; PCPlaceStageEventNpcs  (Phase 7b)
; Positions the stage-event NPC objects (map object slots 6-7) for this cave.
; Called at the end of PCFinalizeCave, after the map is final, which is the
; same ordering rule PCPlaceWildAreaItems documents: "is this cell floor" must
; be a settled question by the time anything is placed on it.
;
; Slot 6 stands on the left quadrant of one of the hideout block's rows, the
; top row unless it holds rock (then the bottom one; see .atHideout). Slot 7
; exists only for the two-NPC events (Jessie & James) and stands one STEP
; right, on the same row.
;
; IT USED TO STEP A WHOLE CELL INWARD, which is a BLOCK, which is two steps -
; so the pair stood two tiles apart with floor between them, and on a top or
; bottom edge the step was vertical and they were not even on the same row.
; That is the reported "Jesse and James should stand side by side". A block
; is 2x2 steps, so +1 on the sprite's MapX is the entire "never stack"
; requirement. MEASURED after the change (audit_stage_hideout_partner.py,
; 2026-09-17): 40 of 40 caves put that exact tile inside the player's reachable
; set. "Inside a block already known walkable" was wrong for edge pieces,
; though: 2 of 64 later failed (2026-11-18), fixed by the row choice.
;
; The old scheme's own measurement is kept because its LESSON still applies:
; by block id those 400 caves read only 96.2% PC_BLOCK_FLOOR, because the
; autotile pass rewrites 15 of them to floor-edge and corner variants that
; are perfectly walkable. Judging a cell by `== PC_BLOCK_FLOOR` would have
; condemned a placement that is
; in fact always fine.
;
; VISIBILITY IS NOT THIS ROUTINE'S JOB, and the separation is deliberate. Both
; slots are positioned on EVERY cave, armed event or not. Whether either is
; actually on screen is decided twice over elsewhere, and both of those are
; hard gates: ProcBossPatchStageSprite writes PICTUREID 0 for an unused slot
; (so the object does not exist and costs no VRAM), and ToggleableObjectStates
; defaults both to OFF. Positioning unconditionally costs four byte writes and
; buys a real invariant - every object on the map occupies a distinct cell -
; which the generation smoke contract asserts and which a slot parked on the
; object list's placeholder (10,10) would break, since BOTH would sit there.
;
; With no hideout (STAGE_EVENT_NO_HIDEOUT, when PCStageHideoutResolve found
; every candidate on the boss) the pair is parked on the ENTRANCE instead. That
; keeps the invariant intact: the ball placer already holds PC_ITEM_MIN_DIST
; away from the entrance, and the boss is on the exit, which is never the
; entrance.
; Clobbers a/bc/de/hl.
; ============================================================
PCPlaceStageEventNpcs:
	; Battle return keeps the trainer's approached position and movement state.
	ld a, [wStatusFlags4]
	bit BIT_BATTLE_OVER_OR_BLACKOUT, a
	ret nz
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld a, [sStageEventHideoutX]
	ld b, a                         ; b = hideout block X
	ld a, [sStageEventHideoutY]
	ld c, a                         ; c = hideout block Y
	; The no-hideout parking spot comes from SRAM too, NOT from
	; wBuffer + wProcCaveEntranceX. This routine is called from both finalize
	; paths, and the fast re-entry path never repopulates that wBuffer overlay
	; (it replays a baked map and skips the whole carve), so the wBuffer copy
	; can be stale there. The SRAM staging copy is written at preload and is
	; correct on both paths.
	ld a, b
	cp STAGE_EVENT_NO_HIDEOUT
	jr nz, .haveHideout
	ld a, [sProcCaveStagingEntranceX]
	ld b, a
	ld a, [sProcCaveStagingEntranceY]
	ld c, a
.haveHideout
	ld a, [sProcCaveStagingEntranceX]
	ld d, a                         ; d = entrance block X (arrival placement)
	ld a, [sProcCaveStagingEntranceY]
	ld e, a                         ; e = entrance block Y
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
	call PCPlaceStageEventArrival
	jr .syncPixels
.atHideout

	; --- which ROW of the hideout block the pair stands on ---
	; Slot 6 takes the row's left quadrant, slot 7 one STEP right of it (a whole
	; BLOCK used to put the pair two tiles apart, and on a top or bottom edge on
	; different rows). A block is "walkable" only as a whole: the autotile pass
	; turns dead-end cells into edge/corner pieces with rock in one quadrant.
	; MEASURED 2026-11-18 (audit_cave_hideout.py): block 15 (TR rock) put slot 7
	; in rock in 2 of 64 caves, and block 19 (TL rock) puts slot 6 there. So
	; take the top row when both its quadrants are walkable, else the bottom.
	; CavernQuadWalkMasks bits: 0 TL, 1 TR, 2 BL, 3 BR. The no-hideout parking
	; block (the entrance, block 36) is walkable everywhere, so it stays on top.
	ASSERT BANK(@) == BANK(CaveQuadMask) && BANK(@) == BANK(CaveLadderBlockAddr)
	ld d, b
	ld e, c
	call CaveLadderBlockAddr        ; hl = the hideout block in wOverworldMap
	ld a, [hl]
	call CaveQuadMask
	ld e, 0                         ; e = row: 0 top, 1 bottom
	and %0011
	cp %0011
	jr z, .row
	inc e
.row
	ld a, c
	add a, a
	add a, 4                        ; sprite position is block*2 + 4 everywhere
	add a, e
	ld hl, wSprite06StateData2MapY
	ld [hli], a
	ld [wSprite07StateData2MapY], a
	ld a, b
	add a, a
	add a, 4
	ld [hl], a
	inc a                           ; slot 7: b = 19 gives 43 = tile 39, the last column
	ld [wSprite07StateData2MapX], a

.syncPixels
	; Both slots moved in MAP space; their SCREEN PIXEL copies are now stale.
	; See StageEventSyncPairScreenPos for why that is not self-healing.
	ld d, 6
	farcall StageEventSyncPairScreenPos
	ret

; ============================================================
; PCPlaceStageEventArrival  (Phase 7c)
; Tail of PCPlaceStageEventNpcs for phase STAGE_EVENT_PHASE_WAITING: put the
; NPCs where the player will see them the instant the map fades in.
; INPUT: d = entrance block X, e = entrance block Y. SRAM already closed.
;
; THE PLACEMENT NEEDS NO FLOOR CHECK, and that is the whole reason it is done
; this way. The cell is derived from the ENTRANCE, i.e. from the block the
; player is standing in, so it is walkable by definition - the player is on it.
; Every other candidate cell in this generator has to be tested or measured;
; this one cannot be wrong.
;
; The coordinate chain, since it crosses three units and getting it wrong is
; silent:
;   entrance is a BLOCK (9,19) for the cave's pinned bottom-edge entrance
;   a block is 2x2 STEPS, so it has four quadrants:
;     top-left  = (blockX*2,     blockY*2)
;     top-right = (blockX*2 + 1, blockY*2)
;     bot-left  = (blockX*2,     blockY*2 + 1)   <- the player, per warp_event
;     bot-right = (blockX*2 + 1, blockY*2 + 1)
;   a sprite's MapX/MapY field is STEP + 4          - the border offset every
;     other placement here applies as `block*2 + 4`
; so slot 6 takes the block's top-left quadrant (MapX = blockX*2 + 4,
; MapY = blockY*2 + 4) and slot 7 the top-right (MapX = blockX*2 + 5).
;
; THIS WAS WRONG UNTIL 2026-09-17 and the doc above it was wrong with it. The
; old literals were blockY*2 + 3 / blockX*2 + 5 and + 6, which is one step
; above the BLOCK, not above the player-in-the-block: slot 6 landed in block
; (9,18) and slot 7 in block (10,18). The "verified live: NPCs at (19,37) and
; (20,37)" note was a check of raw tile numbers that never converted them back
; to blocks. The `+ 6` is the same block-vs-step confusion the hideout
; placement had.
;
; Slot 7 is only meaningful for the paired events (Jessie & James, Joy +
; Jenny); for a single villain that slot's sprite is 0, so the object does not
; exist and the position is inert. It is still written, to keep the
; every-object-on-a-distinct-cell invariant the smoke contract asserts.
; Clobbers a/hl.
; ============================================================
PCPlaceStageEventArrival:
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
; PCApplyStageEventTrainers  (Phase 7e)
; Thin shim so PCFinalizeCave reaches the generic trainer patch in the
; "Stage Events" section. Separate from PCPlaceStageEventNpcs because that
; routine is also called from inside PCStageEventVanish's fade, where
; re-patching the trainer data would be pointless work at a timing-sensitive
; moment.
; ============================================================
PCApplyStageEventTrainers:
	ld d, 6                         ; Phase 7f: base NPC slot, shared with Forest
	farcall StageEventApplyTrainers
	ret

; ============================================================
; PCStageEventVanish  (Phase 7c)
; The dark flash: the villains blink out of the player's face and reappear at
; the hideout. Farcalled from ProceduralCave1_Script immediately after the
; arrival text has been displayed.
;
; Lifted from Giovanni's disappear idiom at scripts/ViridianGym.asm - fade to
; black, change the world, UpdateSprites, Delay3, fade back in - rather than
; the scripted walk the plan originally specified. There is no MoveSprite_
; drive, no wNPCMovementDirections2, and no script-pointer state machine,
; because procedural maps have none of that infrastructure.
;
; ORDER IS LOAD BEARING. The phase is advanced to HIDING *before* the
; reposition, so that PCPlaceStageEventNpcs takes its hideout branch. That also
; means the single placement routine serves both the arrival and the
; relocation, instead of this routine carrying a second copy of the hideout
; arithmetic that could drift out of step with it.
;
; The reposition happens entirely inside the fade, so the sprites are never
; seen moving - they are simply somewhere else when the screen comes back.
; Clobbers a/bc/de/hl.
; ============================================================
PCStageEventVanish::
	call GBFadeOutToBlack
	; advance WAITING -> HIDING, preserving type and the stole-an-item bit
	ld a, [wStageEvent]
	and ~STAGE_EVENT_PHASE_MASK & $ff
	or STAGE_EVENT_PHASE_HIDING << STAGE_EVENT_PHASE_SHIFT
	ld [wStageEvent], a
	call PCPlaceStageEventNpcs      ; now takes the hideout branch
	call UpdateSprites
	call Delay3
	; End the ambush theme StageEventDoTheft started, while the screen is dark.
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	cp STAGE_EVENT_JESSIE_JAMES
	call z, PlayDefaultMusic
	call GBFadeInFromBlack
	ret

PCStageHideoutResolve:
	ld a, [sStageEventHideoutX]
	ld b, a
	ld a, [wBuffer + wProcCaveExitX]
	cp b
	ret nz                          ; A differs from the exit in X - keep it
	ld a, [sStageEventHideoutY]
	ld b, a
	ld a, [wBuffer + wProcCaveExitY]
	cp b
	ret nz                          ; A differs in Y - keep it
	; A IS the exit cell: promote B.
	ld a, [sStageEventHideoutAltX]
	ld [sStageEventHideoutX], a
	ld a, [sStageEventHideoutAltY]
	ld [sStageEventHideoutY], a
	ld b, a                         ; b = B's Y
	ld a, [wBuffer + wProcCaveExitY]
	cp b
	ret nz                          ; B differs from the exit in Y - keep it
	ld a, [sStageEventHideoutAltX]
	ld b, a
	ld a, [wBuffer + wProcCaveExitX]
	cp b
	ret nz                          ; B differs in X - keep it
	; Both candidates sit on the boss. Disarm.
	ld a, STAGE_EVENT_NO_HIDEOUT
	ld [sStageEventHideoutX], a
	ld [sStageEventHideoutY], a
	ret

; ============================================================
; PCWriteCell
; INPUT: a = block ID to write, wProcCaveCurX/Y = cell coords (0-19)
; ============================================================
; Row-base lookup table for PCReadCell/PCWriteCell - PERFORMANCE FIX
; 2026-06-26: these used to recompute the row offset from scratch on
; EVERY call via a loop that added PC_STRIDE once per row of Y (0-19,
; average ~9.5 iterations) - an O(Y) cost paid on every single read/
; write, called many hundreds of times across PCAutotilePass alone.
; This table turns it into an O(1) lookup + 2 adds, no loop. Each entry
; is the absolute address of column 0 of that row, computed at link
; time (row*PC_STRIDE is a pure assemble-time constant, so this reduces
; to the same "label + constant" relocatable expression already used
; everywhere else in this file, e.g. `ld hl, wOverworldMap + PC_BASE`).
; See Red Rogue Files/procedural-cave-performance-plan.md for the
; measured before/after - this was the plan's recommended first step.
; Row-offset table (relative, no base baked in - see wProcCaveTargetBase).
; PRELOAD PROTOTYPE 2026-06-27: was a table of ABSOLUTE wOverworldMap
; addresses, but the preload prototype needs PCReadCell/PCWriteCell to
; sometimes target the temporary WRAM staging buffer instead - so the
; base address now lives in wProcCaveTargetBase (set once per generation
; run, by whichever entry point is running) and this table holds just
; the per-row BYTE OFFSET (still a pure assemble-time constant, still
; O(1) - one extra 16-bit add per call versus the single-target version,
; not a return to the old O(Y) loop).
PCRowOffsetTable:
	FOR row, PC_SIZE
	dw row * PC_STRIDE
	ENDR

PCWriteCell:
	push af
	call PCCellAddr
	pop af
	ld [hl], a
	ret

; OUTPUT: hl = the target buffer's cell (0, 0) (row offset 0). Clobbers a.
PCTargetBase:
	ld a, [wBuffer + wProcCaveTargetBase]
	ld l, a
	ld a, [wBuffer + wProcCaveTargetBase + 1]
	ld h, a
	ret

; ============================================================
; PCCellAddr
; OUTPUT: hl = the target buffer address of cell wProcCaveCurX/Y (the address
; PCReadCell/PCWriteCell use). Clobbers a/bc/de. Lets PCClassifyCell reach the
; four neighbours as hl -/+ PC_STRIDE and hl -/+ 1 (2026-11-03, review item 4).
; ============================================================
PCCellAddr:
	ld a, [wBuffer + wProcCaveTargetBase]
	ld l, a
	ld a, [wBuffer + wProcCaveTargetBase + 1]
	ld h, a                 ; hl = target base
	push hl
	ld a, [wBuffer + wProcCaveCurY]
	add a, a                ; *2, table is 2 bytes/entry
	ld c, a
	ld b, 0
	ld hl, PCRowOffsetTable
	add hl, bc
	ld a, [hli]
	ld e, a
	ld a, [hl]
	ld d, a                 ; de = this row's byte offset
	pop hl                   ; hl = target base again
	add hl, de               ; hl = target base + row offset
	ld a, [wBuffer + wProcCaveCurX]
	add a, l
	ld l, a
	ret nc
	inc h
	ret

; ============================================================
; PCReadCell
; Read-only mirror of PCWriteCell, same addressing.
; INPUT: wProcCaveCurX/Y = cell coords (0-19). OUTPUT: a = current block ID.
; ============================================================
PCReadCell:
	ld a, [wBuffer + wProcCaveTargetBase]
	ld l, a
	ld a, [wBuffer + wProcCaveTargetBase + 1]
	ld h, a
	push hl
	ld a, [wBuffer + wProcCaveCurY]
	add a, a
	ld c, a
	ld b, 0
	ld hl, PCRowOffsetTable
	add hl, bc
	ld a, [hli]
	ld e, a
	ld a, [hl]
	ld d, a
	pop hl
	add hl, de
	ld a, [wBuffer + wProcCaveCurX]
	add a, l
	ld l, a
	jr nc, .noCarryX
	inc h
.noCarryX
	ld a, [hl]
	ret

; ============================================================
; PCIsConvertible
; INPUT: a = a cell's current block ID.
; OUTPUT: carry SET if this is fill/decoration/a straight edge (eligible to
;   be (re)classified by PCClassifyCell); carry CLEAR for floor, entrance,
;   an already-finalized corner, or anything else (e.g. the border-fill
;   block, though that never appears inside the 0-19 range anyway).
; Edge IDs (21/29/26/24) are included so a cell already classified as a
; straight edge can later be upgraded to a corner once a second floor
; neighbor appears - see PCRecomputeNeighbors.
; ============================================================
PCIsConvertible:
	cp 25
	jr z, .yes
	cp 60
	jr z, .yes
	cp 61
	jr z, .yes
	cp 117
	jr z, .yes
	cp 21
	jr z, .yes
	cp 29
	jr z, .yes
	cp 26
	jr z, .yes
	cp 24
	jr z, .yes
	and a
	ret
.yes
	scf
	ret

; ============================================================
; PCIsFloorLike
; INPUT: a = a cell's current block ID.
; OUTPUT: carry SET if floor-like for adjacency purposes - always true for
;   PC_BLOCK_FLOOR/PC_BLOCK_ENTRANCE. ALSO true for any PCRockTable ID, but
;   ONLY when wProcCaveIncludeRocks is set (see that flag's comment - this
;   must stay off except during PCAutotilePass's Pass C, since rocks are
;   not passable and must never be allowed to trigger the peninsula rule's
;   floor escalation in PCClassifyCell).
; ============================================================
PCIsFloorLike:
	cp PC_BLOCK_FLOOR
	jr z, .yes
	cp PC_BLOCK_ENTRANCE
	jr z, .yes
	ld b, a
	ld a, [wBuffer + wProcCaveIncludeWater]
	and a
	ld a, b
	jr z, .checkRocks
	cp PC_BLOCK_WATER
	jr z, .yes
.checkRocks
	ld b, a
	ld a, [wBuffer + wProcCaveIncludeRocks]
	and a
	ld a, b
	jr z, .no
	cp 2
	jr z, .yes
	cp 77
	jr z, .yes
	cp 78
	jr z, .yes
	cp 79
	jr z, .yes
	cp 81
	jr z, .yes
	cp 82
	jr z, .yes
	cp 83
	jr z, .yes
.no
	and a
	ret
.yes
	scf
	ret

; ============================================================
; PCClassifyCell
; INPUT: wProcCaveCurX/Y = the cell to classify (must not itself be floor).
; OUTPUT: if at least one orthogonal neighbor is floor-like (PC_BLOCK_FLOOR
;   or PC_BLOCK_ENTRANCE), carry SET and a = the correct block ID for this
;   cell (a corner if two adjacent sides are floor, else a straight edge).
;   If no neighbor is floor-like, carry CLEAR and a is undefined - caller
;   must leave the cell untouched.
; wProcCaveCurX/Y is restored to its input value before returning.
; Clobbers: wProcCaveDX/DY (used as save slots), wProcCaveFlags (used as a
;   4-bit neighbor-floor flags byte: bit0=north,1=south,2=east,3=west), b.
; Deliberately does NOT touch wProcCaveLoopI - that's the live target-loop
; counter in GenerateProceduralCave, which calls PCCarveOne (and so this,
; transitively) before re-reading it.
; ============================================================
PCClassifyCell:
	; The neighbours are read straight off the cell's address (PCCellAddr):
	; north/south are -/+ PC_STRIDE, west/east -/+ 1, exactly the cells the old
	; per-neighbour PCReadCell calls computed from CurX/CurY (2026-11-03, review
	; item 4: those calls were half of PCAutotilePass). CurX/CurY are never
	; changed, so they still end as they began; DX/DY and Flags are still
	; written as before. e = the flags while reading (PCIsFloorLike uses a/b).
	call PCCellAddr                 ; hl = this cell (reads CurX/CurY only)
; PCClassifyCell.at: the same with hl = this cell already (the Pass A/B sweeps
; carry it; 2026-11-03, review item 4b).
.at
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveDY], a
	; d = nonzero when PCIsFloorLike's optional cases (water, rocks) are live.
	; Read, never assumed: wProcCaveIncludeRocks shares its byte with the item
	; spacing-retry budget. Neither flag changes inside this routine.
	ld a, [wBuffer + wProcCaveIncludeWater]
	ld d, a
	ld a, [wBuffer + wProcCaveIncludeRocks]
	or d
	ld d, a
	ld e, 0

	; north (y-1)
	ld a, [wBuffer + wProcCaveDY]
	and a
	jr z, .skipNorth
	push hl
	ld bc, -PC_STRIDE
	add hl, bc
	ld a, [hl]
	pop hl
	call .floorLike
	jr nc, .skipNorth
	set 0, e
.skipNorth
	; south (y+1)
	ld a, [wBuffer + wProcCaveDY]
	cp PC_SIZE - 1
	jr z, .skipSouth
	push hl
	ld bc, PC_STRIDE
	add hl, bc
	ld a, [hl]
	pop hl
	call .floorLike
	jr nc, .skipSouth
	set 1, e
.skipSouth
	; east (x+1)
	ld a, [wBuffer + wProcCaveDX]
	cp PC_SIZE - 1
	jr z, .skipEast
	inc hl
	ld a, [hld]
	call .floorLike
	jr nc, .skipEast
	set 2, e
.skipEast
	; west (x-1)
	ld a, [wBuffer + wProcCaveDX]
	and a
	jr z, .skipWest
	dec hl
	ld a, [hli]
	call .floorLike
	jr nc, .skipWest
	set 3, e
.skipWest

	ld a, e
	ld [wBuffer + wProcCaveFlags], a
	and a
	jr z, .noFloorNeighbor
	ld b, a

	; if 3 or 4 sides are floor, this cell is almost surrounded already -
	; no 2-sided corner ID can represent that correctly (the priority check
	; below only ever looks at 2 of the 4 bits, so a 3rd floor side was
	; silently ignored before this check existed, leaving a "peninsula" of
	; solid material poking into open floor - confirmed by an actual
	; in-game screenshot, e.g. a 22/20 with floor ALSO to its south, or a
	; 28/30 with floor ALSO to its north). Just make it floor too.
	xor a
	ld c, a
	bit 0, b
	jr z, .skipCountN
	inc c
.skipCountN
	bit 1, b
	jr z, .skipCountS
	inc c
.skipCountS
	bit 2, b
	jr z, .skipCountE
	inc c
.skipCountE
	bit 3, b
	jr z, .skipCountW
	inc c
.skipCountW
	ld a, c
	cp 3
	jr c, .twoOrFewerSides
	; PC_BLOCK_PENDING_FLOOR, NOT PC_BLOCK_FLOOR - see the constant's comment.
	; Writing real floor here would let a cell scanned moments later mistake
	; this just-converted cell for genuine pre-existing floor, cascading
	; false peninsula triggers down a row - confirmed via a real before/after
	; memory dump, not theorized. PCAutotilePass's cleanup pass converts this
	; to real floor only after the whole sweep (which can't see it) is done.
	ld a, PC_BLOCK_PENDING_FLOOR
	scf
	ret
.twoOrFewerSides

	; opposite-sides exception: floor on both north+south, or both east+west
	; (a wall cell sandwiched between two parallel corridors) isn't a corner
	; pattern either - no 2-sided corner ID represents "open on two opposite
	; sides", and picking one side via the priority chain below would hide
	; the other (confirmed by an actual report: a "24" with floor genuinely
	; on its east too). Resolve it the same way as the 3+ case: just open
	; it into floor, merging the two corridors at that point - a wider
	; merge point reads as a natural cave feature, and it needs no tile a
	; clean 9-slice kit doesn't have. Same PC_BLOCK_PENDING_FLOOR sentinel,
	; same reasoning, so this is automatically cascade-safe too.
	ld a, b
	cp %0011                ; exactly north+south, nothing else
	jr z, .openOppositeSides
	cp %1100                ; exactly east+west, nothing else
	jr nz, .notOppositeSides
.openOppositeSides
	ld a, PC_BLOCK_PENDING_FLOOR
	scf
	ret
.notOppositeSides

	; IDs confirmed 2026-06-25 against the hand-drawn Polished Map
	; intersection reference (ground truth - the static border template
	; used for the EARLIER, wrong derivation has no actual carved floor
	; anywhere, so it couldn't prove a real floor-adjacency rule). Every
	; single direction is mirrored from the previous attempt: north<->south
	; AND east<->west both flipped, so corners flip too.
	ld a, b
	and %0101              ; north+east
	cp %0101
	jr nz, .notNE
	ld a, 22
	jr .haveResult
.notNE
	ld a, b
	and %1001              ; north+west
	cp %1001
	jr nz, .notNW
	ld a, 20
	jr .haveResult
.notNW
	ld a, b
	and %0110              ; south+east
	cp %0110
	jr nz, .notSE
	ld a, 30
	jr .haveResult
.notSE
	ld a, b
	and %1010              ; south+west
	cp %1010
	jr nz, .notSW
	ld a, 28
	jr .haveResult
.notSW
	bit 0, b                ; north
	jr z, .notN2
	ld a, 21
	jr .haveResult
.notN2
	bit 1, b                ; south
	jr z, .notS2
	ld a, 29
	jr .haveResult
.notS2
	bit 3, b                ; west
	jr z, .notW2
	ld a, 24
	jr .haveResult
.notW2
	ld a, 26                ; only east left
.haveResult
	scf
	ret
.noFloorNeighbor
	and a
	ret

; PCIsFloorLike for the classify above, with the flag reads hoisted into d:
; floor and entrance are floor-like always; with both optional flags off
; nothing else is, so only then is the full routine skipped. In: a = block.
; Out: carry = floor-like. Clobbers b. Keeps de/hl.
.floorLike
	cp PC_BLOCK_FLOOR
	jr z, .floorLikeYes
	cp PC_BLOCK_ENTRANCE
	jr z, .floorLikeYes
	ld b, a
	ld a, d
	and a                           ; carry clear
	ld a, b
	ret z
	jp PCIsFloorLike
.floorLikeYes
	scf
	ret

; ============================================================
; PCCountFloorNeighbors
; INPUT: wProcCaveCurX/Y = a cell (typically a known floor cell).
; OUTPUT: a = count of its orthogonal neighbors that are floor-like (0-4).
; wProcCaveCurX/Y restored to its input value before returning.
; Clobbers: wProcCaveCount/CountX/CountY. Deliberately does NOT use DX/DY -
;   PCVerifyCorner (its only caller) needs those to survive across this call.
; ============================================================
PCCountFloorNeighbors:
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveCountX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveCountY], a
	xor a
	ld [wBuffer + wProcCaveCount], a

	; north
	ld a, [wBuffer + wProcCaveCountY]
	and a
	jr z, .skipN
	dec a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveCountX]
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	cp PC_BLOCK_FLOOR
	jr z, .nFloor
	cp PC_BLOCK_ENTRANCE
	jr nz, .skipN
.nFloor
	ld a, [wBuffer + wProcCaveCount]
	inc a
	ld [wBuffer + wProcCaveCount], a
.skipN
	; south
	ld a, [wBuffer + wProcCaveCountY]
	cp PC_SIZE - 1
	jr z, .skipS
	inc a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveCountX]
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	cp PC_BLOCK_FLOOR
	jr z, .sFloor
	cp PC_BLOCK_ENTRANCE
	jr nz, .skipS
.sFloor
	ld a, [wBuffer + wProcCaveCount]
	inc a
	ld [wBuffer + wProcCaveCount], a
.skipS
	; east
	ld a, [wBuffer + wProcCaveCountX]
	cp PC_SIZE - 1
	jr z, .skipE
	inc a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveCountY]
	ld [wBuffer + wProcCaveCurY], a
	call PCReadCell
	cp PC_BLOCK_FLOOR
	jr z, .eFloor
	cp PC_BLOCK_ENTRANCE
	jr nz, .skipE
.eFloor
	ld a, [wBuffer + wProcCaveCount]
	inc a
	ld [wBuffer + wProcCaveCount], a
.skipE
	; west
	ld a, [wBuffer + wProcCaveCountX]
	and a
	jr z, .skipW
	dec a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveCountY]
	ld [wBuffer + wProcCaveCurY], a
	call PCReadCell
	cp PC_BLOCK_FLOOR
	jr z, .wFloor
	cp PC_BLOCK_ENTRANCE
	jr nz, .skipW
.wFloor
	ld a, [wBuffer + wProcCaveCount]
	inc a
	ld [wBuffer + wProcCaveCount], a
.skipW
	ld a, [wBuffer + wProcCaveCountX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveCountY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveCount]
	ret

; ============================================================
; PCVerifyCorner
; INPUT: a = a proposed corner ID (22/20/30/28), wProcCaveCurX/Y = the wall
;   cell that would receive it.
; OUTPUT: a = the SAME corner ID if both contributing floor neighbors have
;   2+ floor neighbors of their own (a genuine corridor turn); otherwise a
;   randomly-picked PCRockTable ID instead. A corner caused by two dead-end
;   nubs (most likely a PCBulge poke, which by construction has exactly 1
;   floor neighbor) coincidentally meeting at a right angle isn't a real
;   turn and shouldn't be drawn like one.
; wProcCaveCurX/Y restored to its input value before returning. Safe to
; reuse wProcCaveDX/DY and wProcCaveFlags here - PCClassifyCell (their only
; other owner) has always already returned by the time this runs.
; ============================================================
PCVerifyCorner:
	ld [wBuffer + wProcCaveFlags], a      ; stash the proposed ID
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveDY], a

	; first contributing neighbor: north for 22/20, south for 30/28
	ld a, [wBuffer + wProcCaveFlags]
	cp 22
	jr z, .firstIsNorth
	cp 20
	jr z, .firstIsNorth
	ld a, [wBuffer + wProcCaveDY]
	inc a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	jr .haveFirst
.firstIsNorth
	ld a, [wBuffer + wProcCaveDY]
	dec a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
.haveFirst
	call PCCountFloorNeighbors
	cp 2
	jr c, .notReal

	; second contributing neighbor: east for 22/30, west for 20/28
	ld a, [wBuffer + wProcCaveFlags]
	cp 22
	jr z, .secondIsEast
	cp 30
	jr z, .secondIsEast
	ld a, [wBuffer + wProcCaveDX]
	dec a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	jr .haveSecond
.secondIsEast
	ld a, [wBuffer + wProcCaveDX]
	inc a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
.haveSecond
	call PCCountFloorNeighbors
	cp 2
	jr c, .notReal

	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveFlags]
	ret
.notReal
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	; Record the cell for Pass C before rolling the rock ID. CurX/CurY have just
	; been restored to the cell the caller is about to write, and the caller
	; ALWAYS writes whatever this returns (Pass B's .haveValue -> PCWriteCell),
	; so one append here is exactly one rock on the grid.
	call PCPassCTrack
	ld c, NUM_PC_ROCKS
	call Rangerandom
	ld hl, PCRockTable
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	ret

; stray-corner fallback decoration - generic rocks/boulders that look fine
; regardless of orientation, used in place of a directional corner piece
; when PCVerifyCorner determines the "corner" is just two dead-end nubs
; (almost always a PCBulge poke) meeting by coincidence, not a real turn.
PCRockTable:
	db 2, 77, 78, 79, 81, 82, 83

; ============================================================
; NOTE ON AN EARLIER, ABANDONED APPROACH (2026-06-25)
;
; PCAutotilePass below replaced a live/during-carving design: every floor
; write (in GenerateProceduralCave's entrance stamp and exit punch, and in
; PCCarveOne's walk loop/done-stamp, and in PCBulge) was immediately
; followed by a call to a PCRecomputeNeighbors routine, which reclassified
; the 4 orthogonal neighbors of whatever cell had just become floor via
; PCClassifyCell (same classify logic that still exists below) and a
; PCRecomputeOne helper that gated the write on PCIsConvertible.
;
; Two real problems killed it, both confirmed by an actual test, not
; theorized:
; 1. CPU cost: the same wall/edge cell can get reclassified many times
;    over the course of generation, once per nearby floor write from any
;    walk or bulge - redundant work that scales with how much gets carved,
;    not with the fixed size of the map.
; 2. Correctness: it came with an early-termination feature (stop a walk
;    early if it stepped onto a cell some OTHER walk had already carved,
;    so paths could branch into each other). But all 5 walks start from
;    the SAME entrance, so "touched already-floor" couldn't distinguish a
;    genuine connection to a distant walk from just touching the shared
;    starting area near the entrance - walks 2-5 could (and did, in
;    testing) terminate within their first couple of steps, never
;    reaching their actual targets. The test screenshot showed exactly
;    this: most of the map never got carved at all.
;
; PCAutotilePass fixes both: one pass, fixed cost, no live connectivity
; detection needed (and so no early-termination ambiguity), since by the
; time it runs every walk has already unconditionally reached its own
; target the simple way (like before any of this existed).
;
; If live-during-carving ever comes back (e.g. for some effect a one-shot
; final pass genuinely can't do), the early-termination design needs a way
; to tell "this walk's own already-carved cells" apart from "a different
; walk's" - a per-cell "which walk carved this" tag, or a minimum-step
; count before allowing termination, would both need building first; don't
; just resurrect the old call sites as-is.
; ============================================================
; PCAutotilePass
; One full sweep over every cell in the map (0-19 x 0-19, boundary ring
; included), run once after all carving (all 5 walks, plus the entrance
; re-stamp) is finished. For each cell still convertible (plain fill or a
; decoration obstacle - never a cell carving already turned to floor),
; classify it from its neighbors' CURRENT (final) floor state and write
; the result. Since all floor placement is already final by the time this
; runs, a single pass is enough - no need to revisit a cell once it's been
; classified, unlike a live-during-carving approach would.
; ============================================================
; ============================================================
; PCAutotilePass
; Two genuinely separate passes over the whole map, not one combined sweep.
;
; Pass A resolves ALL peninsula-driven floor first (a cell with 3+ real
; floor neighbors becomes floor itself), using the same pending-sentinel
; trick to stop false cascades WITHIN this pass. Only after Pass A's own
; cleanup runs is the floor layout for the WHOLE map fully and finally
; settled - both originally-carved floor AND peninsula-created floor.
;
; Pass B then does edge/corner classification using that complete, final
; floor layout. This is necessary, not just tidier: even with Pass A's
; anti-cascade fix, a single combined sweep can still legitimately produce
; a cell that becomes new floor via the peninsula rule (using only ITS OWN
; real original neighbors - not a cascade, a perfectly correct conversion)
; AFTER an EARLIER-SCANNED neighbor has already been finalized as a plain
; edge. That earlier neighbor never gets a chance to learn it now also
; borders real floor. Confirmed via real before/after dumps: a `26` cell
; with floor genuinely to its south too (which should have made it a `30`
; corner) - the south neighbor only became floor moments later in the
; same sweep, after the `26` was already written and never revisited.
; Splitting into two passes removes the order-dependency entirely instead
; of patching around it - by the time Pass B runs, ALL floor is fixed, so
; it doesn't matter what order Pass B itself visits cells in.
; ============================================================

; ============================================================
; PCRecheckNeighbors / PCRecheckOne
; See the long comment inside Pass B (below) at the one call site for
; the full story - Pass B's own rare "shouldn't happen" floor-escalation
; fallback has the exact same cascade bug Pass A already had, just one
; level deeper. This re-examines the 4 immediate neighbors of
; wProcCaveCurX/Y (which must already BE the just-escalated floor cell,
; already written) and corrects any that need it - including
; OVERWRITING an already-finalized edge/corner, which nothing else in
; this file ever does (PCIsConvertible deliberately excludes them
; everywhere else). Only one level deep, not recursive - see the call
; site for why that's an acceptable, deliberate tradeoff and what the
; more thorough (more expensive) alternative would look like.
;
; REMAINING KNOWN RISK, confirmed via real automated scanning (not just
; theorized): this cuts real violations from ~8 per 100 generations down
; to ~1 per 100 - a big improvement, but NOT a full fix. A genuine
; second-order cascade (a neighbor-of-a-neighbor needing escalation,
; one hop past what this one-level recheck reaches) can still produce
; an occasional awkward/wrong edge or corner tile somewhere on the map.
; Deliberate call: this residual rate is acceptable, given the cost
; of fully closing it (see the more-extreme-alternative note above).
; Revisit only if real testing shows this is more common or more
; visually disruptive than this scan suggested.
; ============================================================
PCRecheckNeighbors:
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveRecheckX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveRecheckY], a

	; north
	ld a, [wBuffer + wProcCaveRecheckY]
	and a
	jr z, .skipN
	dec a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveRecheckX]
	ld [wBuffer + wProcCaveCurX], a
	call PCRecheckOne
.skipN
	; south
	ld a, [wBuffer + wProcCaveRecheckY]
	cp PC_SIZE - 1
	jr z, .skipS
	inc a
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveRecheckX]
	ld [wBuffer + wProcCaveCurX], a
	call PCRecheckOne
.skipS
	; east
	ld a, [wBuffer + wProcCaveRecheckX]
	cp PC_SIZE - 1
	jr z, .skipE
	inc a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveRecheckY]
	ld [wBuffer + wProcCaveCurY], a
	call PCRecheckOne
.skipE
	; west
	ld a, [wBuffer + wProcCaveRecheckX]
	and a
	jr z, .skipW
	dec a
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveRecheckY]
	ld [wBuffer + wProcCaveCurY], a
	call PCRecheckOne
.skipW
	ld a, [wBuffer + wProcCaveRecheckX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveRecheckY]
	ld [wBuffer + wProcCaveCurY], a
	ret

; INPUT: wProcCaveCurX/Y = neighbor to recheck.
PCRecheckOne:
	call PCReadCell
	cp PC_BLOCK_FLOOR
	ret z                   ; already real floor - nothing to upgrade
	cp PC_BLOCK_ENTRANCE
	ret z
	call PCClassifyCell
	ret nc                  ; no floor-like neighbor at all - leave as is
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .notPendingRecheck
	ld a, PC_BLOCK_FLOOR
	jr .writeRecheck
.notPendingRecheck
	cp 22
	jr z, .cornerRecheck
	cp 20
	jr z, .cornerRecheck
	cp 30
	jr z, .cornerRecheck
	cp 28
	jr z, .cornerRecheck
	jr .writeRecheck
.cornerRecheck
	call PCVerifyCorner
.writeRecheck
	call PCWriteCell
	ret

; ============================================================
; PCPassCOpenSRAM / PCPassCCloseSRAM
; The Pass C position list lives in sProcCaveStagingBuffer, and SRAM is CLOSED
; for the whole of PCAutotilePass (PCFinalizeCave shuts it right after the blit,
; deliberately, so everything from there on works against live WRAM only). These
; two reopen and reshut it around each access, using exactly the sequence
; PCFinalizeCave itself uses, including the explicit bank-0 select - leaving
; rRAMB on another bank is how a bank-0 write ends up inside sGameData.
; Clobbers a. Cheap enough not to matter: at most 15 open/close pairs in Pass B
; (measured max 14 tracked entries) plus one spanning Pass C.
; ============================================================
PCPassCOpenSRAM:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ret

PCPassCCloseSRAM:
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; ============================================================
; PCPassCReset
; Empties the position list. Called at the top of PCAutotilePass, which is the
; only caller of the whole mechanism (one call site, in PCFinalizeCave's slow
; path; PCFinalizeCaveFast replays a baked map and never runs any of this).
; Clobbers a.
; ============================================================
PCPassCReset:
	call PCPassCOpenSRAM
	xor a
	ld [sProcCaveStagingBuffer + PC_PASSC_COUNT], a
	ld [sProcCaveStagingBuffer + PC_PASSC_OVERFLOW], a
	jp PCPassCCloseSRAM

; ============================================================
; PCPassCTrack
; Appends wProcCaveCurX/Y to the Pass C position list. Called from Pass B at the
; two places that create something Pass C can react to: PCVerifyCorner's
; stray-corner fallback (a rock is about to be written at this cell) and the
; floor-escalation site (PCRecheckNeighbors' call).
;
; Preserves every register, because both call sites sit mid-routine inside
; PCVerifyCorner and Pass B respectively, and neither was written expecting a
; call there. At 14 appends per cave the pushes cost nothing.
;
; On overflow it sets the flag and drops the entry, and Pass C then does the old
; full-grid sweep. That is what keeps the optimisation from ever being a
; correctness risk: an unusual cave costs the time it used to cost, and still
; gets every tile it used to get.
; ============================================================
PCPassCTrack:
	push af
	push bc
	push de
	push hl
	call PCPassCOpenSRAM
	ld a, [sProcCaveStagingBuffer + PC_PASSC_COUNT]
	cp PC_PASSC_CAP
	jr c, .haveRoom
	ld a, 1
	ld [sProcCaveStagingBuffer + PC_PASSC_OVERFLOW], a
	jr .done
.haveRoom
	ld b, a
	inc a
	ld [sProcCaveStagingBuffer + PC_PASSC_COUNT], a
	ld a, b
	add a, a                 ; entry index -> byte offset
	ld c, a
	ld b, 0
	ld hl, sProcCaveStagingBuffer + PC_PASSC_LIST
	add hl, bc
	ld a, [wBuffer + wProcCaveCurX]
	ld [hli], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [hl], a
.done
	call PCPassCCloseSRAM
	pop hl
	pop de
	pop bc
	pop af
	ret

; ============================================================
; PCPassCCell
; One cell of Pass C, operating on wProcCaveLoopX/Y. Factored out so the
; list-driven walk and the overflow fallback run byte-for-byte the same body -
; the fallback exists to be a safety net, and a safety net that has drifted from
; what it backs up is worse than none.
;
; Eligibility is plain fill (25) AND any already-placed straight edge
; (21/29/26/24), but NOT existing corners (22/20/30/28), which are already the
; maximal 2-sided representation with no further upgrade path.
;
; A PC_BLOCK_PENDING_FLOOR result is deliberately discarded (the cell keeps
; whatever it had, 25 or a prior edge ID) rather than written: rocks are NOT
; passable, so rock-adjacency must never open a cell into real floor the way a
; genuine 3-real-floor-sides peninsula does.
; ============================================================
PCPassCCell:
	ld a, [wBuffer + wProcCaveLoopX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveLoopY]
	ld [wBuffer + wProcCaveCurY], a

	call PCReadCell
	cp 25
	jr z, .eligible
	cp 21
	jr z, .eligible
	cp 29
	jr z, .eligible
	cp 26
	jr z, .eligible
	cp 24
	ret nz
.eligible
	call PCClassifyCell
	ret nc
	cp PC_BLOCK_PENDING_FLOOR
	ret z
	jp PCWriteCell

PCAutotilePass:
	call PCPassCReset

	; --- Pass A: peninsula resolution only ---
	; The current cell's address rides on the stack (top) across the body and
	; steps +1 per cell, +(PC_STRIDE - PC_SIZE) per row: the address
	; PCReadCell/PCWriteCell would compute from CurX/CurY, which are still kept
	; in step for the routines the body calls (2026-11-03, review item 4b).
	xor a
	ld [wBuffer + wProcCaveLoopY], a
	call PCTargetBase               ; hl = cell (0, 0)
	push hl
.aYLoop
	xor a
	ld [wBuffer + wProcCaveLoopX], a
.aXLoop
	ld a, [wBuffer + wProcCaveLoopX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveLoopY]
	ld [wBuffer + wProcCaveCurY], a

	pop hl
	push hl
	ld a, [hl]
	call PCIsConvertible
	jr nc, .aSkipCell
	call PCClassifyCell.at          ; hl = this cell
	jr nc, .aSkipCell
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .aSkipCell           ; an edge/corner result - leave it for Pass B
	pop hl
	push hl
	ld [hl], a                  ; PCWriteCell's store, same address
.aSkipCell
	pop hl
	inc hl
	push hl
	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	cp PC_SIZE
	jr nz, .aXLoop
	pop hl
	ld de, PC_STRIDE - PC_SIZE
	add hl, de
	push hl
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	cp PC_SIZE
	jr nz, .aYLoop
	pop hl

	; Pass A cleanup: convert this pass's own pending-floor sentinels to
	; real floor now that Pass A's own sweep is fully finished. A pointer walk
	; over the same 20x20 cells (row r is base + r * PC_STRIDE, as in
	; PCRowOffsetTable) with the same single write; it used to call
	; PCReadCell per cell (2026-11-03, review item 4). Pass B resets the loop
	; and cell coordinates before it reads them.
.cleanYLoop
	ld a, [wBuffer + wProcCaveTargetBase]
	ld l, a
	ld a, [wBuffer + wProcCaveTargetBase + 1]
	ld h, a
	ld de, PC_STRIDE - PC_SIZE
	ld c, PC_SIZE
.cleanRow
	ld b, PC_SIZE
.cleanCol
	ld a, [hl]
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .cleanSkip
	ld [hl], PC_BLOCK_FLOOR
.cleanSkip
	inc hl
	dec b
	jr nz, .cleanCol
	add hl, de
	dec c
	jr nz, .cleanRow

	; --- Pass B: edge/corner classification, floor layout now fully fixed ---
	; Same stacked cell pointer as Pass A for the read and the classify. The
	; rare writes below (escalation, corners) still go through PCWriteCell on
	; CurX/CurY, so PCRecheckNeighbors' mid-sweep rewrites are untouched; the
	; pointer only ever addresses the current cell, which does not move.
	xor a
	ld [wBuffer + wProcCaveLoopY], a
	call PCTargetBase               ; hl = cell (0, 0)
	push hl
.yLoop
	xor a
	ld [wBuffer + wProcCaveLoopX], a
.xLoop
	ld a, [wBuffer + wProcCaveLoopX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveLoopY]
	ld [wBuffer + wProcCaveCurY], a

	pop hl
	push hl
	ld a, [hl]
	call PCIsConvertible
	jr nc, .skipCell
	call PCClassifyCell.at          ; hl = this cell
	jr nc, .skipCell

	; CORRECTED 2026-06-26: this WAS commented "no cascade risk: this is
	; the last pass, nothing left to read it as a false signal" - that was
	; wrong, confirmed via real before/after dumps (same methodology that
	; found the original Pass A/B cascade bugs). Pass B can ALSO create
	; new real floor mid-sweep (this exact fallback), and a neighbor
	; scanned EARLIER in this SAME Pass B sweep can already have been
	; permanently finalized as an edge/corner using stale, pre-escalation
	; neighbor data - and since corners/edges are excluded from
	; PCIsConvertible, nothing would ever revisit and fix it. Confirmed
	; for real: a "20" corner with ALL 4 neighbors genuinely real floor,
	; traced via phase-boundary breakpoints to appearing exactly here,
	; inside Pass B's own sweep.
	;
	; Fix: after writing this escalation, immediately recheck just this
	; cell's 4 immediate neighbors (PCRecheckNeighbors below) and correct
	; any that need it - including overwriting an already-finalized edge/
	; corner, which nothing else in this file ever does. Deliberately only
	; one level deep, not a recursive worklist - this fallback firing at
	; all is already rare, so a second-order cascade from it is rarer
	; still, and one-level recheck is enough to fix every case found so
	; far. The MORE EXTREME alternative - give this whole pass the same
	; sentinel+cleanup treatment as Pass A, then run a full additional
	; reclassification sweep willing to revisit existing corners too -
	; would be more rigorous (catches multi-level cascades) but costs a
	; full extra pass or two over all 400 cells (~15-25 more frames on
	; top of this function's already-dominant load-time share, see
	; Red Rogue Files/procedural-cave-performance-plan.md) for a benefit
	; that's only theoretical until real testing shows the scoped
	; one-level version actually missing something.
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .notPending
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell
	; This cell has just become floor mid-sweep, which is what leaves already-
	; classified straight edges beside it stale - see the Pass C list's header.
	; Tracked BEFORE PCRecheckNeighbors, while CurX/CurY still hold the escalated
	; cell rather than whatever that routine is walking.
	call PCPassCTrack
	call PCRecheckNeighbors
	jr .skipCell
.notPending
	; if the result is a corner, verify it's a real turn and not just two
	; dead-end nubs (almost always a PCBulge poke) meeting by coincidence
	cp 22
	jr z, .checkCorner
	cp 20
	jr z, .checkCorner
	cp 30
	jr z, .checkCorner
	cp 28
	jr z, .checkCorner
	jr .haveValue
.checkCorner
	call PCVerifyCorner
.haveValue
	call PCWriteCell
.skipCell
	pop hl
	inc hl
	push hl

	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	cp PC_SIZE
	jr nz, .xLoop

	pop hl
	ld de, PC_STRIDE - PC_SIZE
	add hl, de
	push hl
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	cp PC_SIZE
	jr nz, .yLoop
	pop hl

	; --- Pass C: cosmetic edges around rocks ---
	; Rocks (PCRockTable) only exist after Pass B places them, so this has
	; to run as its own pass afterward - same order-dependency reasoning as
	; the Pass A/B split. wProcCaveIncludeRocks makes PCIsFloorLike (used
	; inside PCClassifyCell) treat rocks as floor-like for this pass only.
	;
	; Touches plain fill (25) AND any already-placed straight edge
	; (21/29/26/24) - NOT existing corners (22/20/30/28), which are already
	; the maximal 2-sided representation and have no further upgrade path.
	; Revisiting straight edges matters: Pass B classifies purely from real
	; floor, so an edge that's ALSO rock-adjacent on a second, adjacent side
	; (e.g. a "26" with a rock to its north) was finalized before Pass C
	; could ever see the rock - confirmed via an actual report ("26 north
	; of a 2"). Reclassifying it here can upgrade it to the correct corner.
	;
	; A PC_BLOCK_PENDING_FLOOR result is deliberately discarded (cell is
	; left exactly as it was, whether that's 25 or its prior edge ID), not
	; written - rocks are NOT passable, so rock-adjacency must never open a
	; cell into real floor, unlike a genuine 3-real-floor-sides peninsula.
	; Corners produced here skip PCVerifyCorner too - that check is about
	; real-path continuity, which doesn't apply when triggered by
	; rock-adjacency.
	; SCOPED TO A TRACKED POSITION LIST (2026-09-16, Phase 6 follow-up). This
	; used to be a fourth full 400-cell sweep and measured 10.91 frames, 29% of
	; PCAutotilePass and 20% of the entire cave finalize, to change 7.1 cells.
	; Pass B now records every position this pass can react to - see the Pass C
	; list's header at the top of this file - and the walk below visits only the
	; 3x3 around each one. Chebyshev 1 is sufficient AND exact, because this pass
	; cannot cascade: it writes only edge/corner IDs and PCIsFloorLike does not
	; count those as floor-like, so nothing it does changes another cell's
	; classification. That also makes it order-independent and idempotent, which
	; is what lets adjacent entries' windows overlap harmlessly.
.passCStart
	; Deliberate, otherwise-unused label. Pass C's entry used to be hookable as
	; .cYLoop, and tools/pyboy_smoke/audit_cave_passc_locality.py snapshots the
	; grid there to diff what this pass converts. The scoping below replaced that
	; loop with two path-dependent ones (.cEntryLoop and .cFullSweep), so the
	; audit needs one stable marker that means "Pass C is about to start,
	; whichever path it takes". Labels cost no bytes.
	ld a, 1
	ld [wBuffer + wProcCaveIncludeRocks], a

	call PCPassCOpenSRAM
	ld a, [sProcCaveStagingBuffer + PC_PASSC_OVERFLOW]
	and a
	jp nz, .cFullSweep          ; more positions than the list holds: do it the
	                            ; old way rather than lose a tile. jp, not jr:
	                            ; both of these clear the whole entry loop
	ld a, [sProcCaveStagingBuffer + PC_PASSC_COUNT]
	and a
	jp z, .cFinish              ; no rocks and no escalations: nothing here can
	                            ; convert anything, so skip the pass entirely
	xor a
	ld [wBuffer + wProcCavePassCIdx], a

.cEntryLoop
	ld a, [wBuffer + wProcCavePassCIdx]
	add a, a                    ; entry index -> byte offset
	ld c, a
	ld b, 0
	ld hl, sProcCaveStagingBuffer + PC_PASSC_LIST
	add hl, bc
	ld a, [hli]
	ld [wBuffer + wProcCavePassCAnchorX], a
	ld a, [hl]
	ld [wBuffer + wProcCavePassCAnchorY], a

	; Rows anchorY-1 .. anchorY+1. An anchor on row 0 underflows to $ff, which
	; the PC_SIZE test below rejects exactly like an overflow past 19, so the
	; grid edges need no special case in either direction.
	ld a, [wBuffer + wProcCavePassCAnchorY]
	dec a
	ld [wBuffer + wProcCaveLoopY], a
.cRowLoop
	ld a, [wBuffer + wProcCaveLoopY]
	cp PC_SIZE
	jr nc, .cRowNext
	ld a, [wBuffer + wProcCavePassCAnchorX]
	dec a
	ld [wBuffer + wProcCaveLoopX], a
.cColLoop
	ld a, [wBuffer + wProcCaveLoopX]
	cp PC_SIZE
	jr nc, .cColNext
	call PCPassCCell
.cColNext
	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	ld b, a
	ld a, [wBuffer + wProcCavePassCAnchorX]
	inc a
	cp b
	jr nc, .cColLoop
.cRowNext
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	ld b, a
	ld a, [wBuffer + wProcCavePassCAnchorY]
	inc a
	cp b
	jr nc, .cRowLoop

	ld a, [wBuffer + wProcCavePassCIdx]
	inc a
	ld [wBuffer + wProcCavePassCIdx], a
	ld b, a
	ld a, [sProcCaveStagingBuffer + PC_PASSC_COUNT]
	cp b
	jp nz, .cEntryLoop          ; jp, not jr: the entry body is 133 bytes
	jr .cFinish

.cFullSweep
	xor a
	ld [wBuffer + wProcCaveLoopY], a
.cFullYLoop
	xor a
	ld [wBuffer + wProcCaveLoopX], a
.cFullXLoop
	call PCPassCCell
	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	cp PC_SIZE
	jr nz, .cFullXLoop
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	cp PC_SIZE
	jr nz, .cFullYLoop

.cFinish
	call PCPassCCloseSRAM
	xor a
	ld [wBuffer + wProcCaveIncludeRocks], a
	ret

; ============================================================
; PCAbs
; INPUT: a = signed byte. OUTPUT: a = absolute value. Only touches a/flags.
; ============================================================
PCAbs:
	bit 7, a
	ret z
	cpl
	inc a
	ret

; ============================================================
; PCDecorateLast
; Two decoration passes over the 18x18 interior, run AFTER carving and the
; full PCAutotilePass sweep (see the call site comment in
; GenerateProceduralCave for why this moved here instead of running
; before carving, like the original PCDecorate did).
;
; Pass 1: 60/61 (~1-in-40 chance) on any cell STILL plain fill (25) at this
; point. PCAutotilePass would already have converted anything with a real
; floor to its N/E/S/W, but a 25 can still touch floor diagonally, inside a
; cliff corner. The southeast one is skipped: the decoration's ladder would
; stand in that corner looking like a real one (player report, 2026-12-23).
;
; Pass 2: 117 (~1-in-40 chance) replacing an ALREADY-PLACED 21. Reframed as
; a decorative variant of that one wall type specifically, never placed as
; loose fill - 117 only ever made visual sense in a 21-adjacent context
; (confirmed by an actual in-game screenshot report).
; ============================================================
PCDecorateLast:
	; Place entrance sign at fixed block (9,17) — two blocks directly north
	; of the hardcoded entrance at (9,19). Scatter loop skips 3x3 around it.
	ld a, 9
	ld [wBuffer + wProcCaveCurX], a
	ld a, 17
	ld [wBuffer + wProcCaveCurY], a
	ld a, PC_BLOCK_SIGN
	call PCWriteCell

	; Both passes walk the interior (1-18, 1-18) in reading order by pointer,
	; testing the block id in place (2026-11-21: was PCReadCell per cell, about
	; 374,000 cycles a cave, nearly all on rejected cells). Same cells, same
	; Rangerandom draws in the same order, same writes; Random and Rangerandom
	; keep bc/de/hl. d = Y, e = X.
	call PCTargetBase
	ld bc, PC_STRIDE + 1
	add hl, bc                          ; cell (1, 1)
	ld d, 1
.fillYLoop
	ld e, 1
.fillXLoop
	ld a, [hl]
	cp 25
	jr nz, .fillSkipCell
	; skip the 3x3 area around the sign at block (9,17)
	ld a, e
	sub 8
	cp 3
	jr nc, .fillNotNearSign
	ld a, d
	sub 16
	cp 3
	jr c, .fillSkipCell
.fillNotNearSign

	ld c, 40
	call Rangerandom
	and a
	jr nz, .fillSkipCell

	ld c, NUM_PC_OBSTACLES
	call Rangerandom
	push hl
	ld hl, PCObstacleTable
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	pop hl
	; The ladder is the block's bottom-right quadrant: when the block to the
	; southeast is not plain fill, it would sit wedged into a cliff corner.
	; Checked after both draws, so the seeded stream is unchanged.
	push hl
	ld bc, PC_STRIDE + 1
	add hl, bc
	ld b, a
	ld a, [hl]
	pop hl
	cp 25
	jr nz, .fillSkipCell
	ld [hl], b
.fillSkipCell
	inc hl
	inc e
	ld a, e
	cp PC_SIZE - 1
	jr nz, .fillXLoop
	ld bc, PC_STRIDE - (PC_SIZE - 2)
	add hl, bc                          ; the next row's X 1
	inc d
	ld a, d
	cp PC_SIZE - 1
	jr nz, .fillYLoop

	; Pass 2: 117 as a rare decorative variant of existing 21s
	call PCTargetBase
	ld bc, PC_STRIDE + 1
	add hl, bc
	ld d, PC_SIZE - 2                   ; rows
.wallYLoop
	ld e, PC_SIZE - 2                   ; columns
.wallXLoop
	ld a, [hl]
	cp 21
	jr nz, .wallSkipCell

	ld c, 40
	call Rangerandom
	and a
	jr nz, .wallSkipCell

	ld [hl], 117
.wallSkipCell
	inc hl
	dec e
	jr nz, .wallXLoop
	ld bc, PC_STRIDE - (PC_SIZE - 2)
	add hl, bc
	dec d
	jr nz, .wallYLoop
	; The loop variables as the coordinate loops left them.
	ld a, PC_SIZE - 2
	ld [wBuffer + wProcCaveCurX], a
	ld [wBuffer + wProcCaveCurY], a
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	ld [wBuffer + wProcCaveLoopY], a
	ret

; obstacle block IDs for PCDecorateLast's fill pass. 60/61 are classified as
; warp_ladder in the catalog, but confirmed safe here - warp behavior is
; driven entirely by wWarpEntries entries, not tile ID, and nothing ever
; creates a warp_event at a random decoration position, so these are
; purely cosmetic when sprinkled. 117 is handled separately (see
; PCDecorateLast's second pass), not part of this table anymore.
PCObstacleTable:
	db 60, 61

; ============================================================
; PCCarveOne
; Wobble-walks from the entrance to wProcCaveTargetX/Y, writing floor along
; the way. CORRECTED 2026-06-26/27: this comment used to claim the final
; force-stamp of the target cell alone "guarantees the breach/dead-end
; point is always connected" - it didn't. It only guaranteed the target
; CELL became floor, not that anything actually led to it. Confirmed via
; a player-submitted WRAM dump of a real, reproduced soft-lock: the exit
; ladder ended up fully surrounded by wall/rock on every side, with the
; nearest real floor several cells away - the wobble-walk had exhausted
; its step budget well short of the target, and the old final stamp just
; planted an isolated floor island with nothing leading to it. Once
; PCDecorateLast later sprinkled rocks onto the untouched fill cells in
; the gap, the exit became fully unreachable.
;
; Fix: once the wobble-walk stops (reached the target OR ran out of
; budget), walk a straight, deterministic L-shaped connector from
; wherever it actually is back to the target, writing floor the whole
; way, before the final stamp - same idea as the wobble-walk, just
; guaranteed instead of probabilistic, so it can never fall short.
; ============================================================
PCCarveOne:
	ld a, [wBuffer + wProcCaveEntranceX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveEntranceY]
	ld [wBuffer + wProcCaveCurY], a

	call PCManhattan          ; a = manhattan distance, entrance to target
	ld b, a
	add a, b
	add a, b                 ; a = distance * 3
	and a
	jr nz, .haveMax
	inc a                     ; avoid a zero step budget if already on target
.haveMax
	ld [wBuffer + wProcCaveMaxSteps], a

.walkLoop
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell

	ld c, 20
	call Rangerandom
	cp 3
	call c, PCBulge            ; ~15% chance: also carve one random neighbor

	ld a, [wBuffer + wProcCaveCurX]
	ld b, a
	ld a, [wBuffer + wProcCaveTargetX]
	cp b
	jr nz, .notAtTarget
	ld a, [wBuffer + wProcCaveCurY]
	ld b, a
	ld a, [wBuffer + wProcCaveTargetY]
	cp b
	jr z, .done
.notAtTarget
	ld a, [wBuffer + wProcCaveMaxSteps]
	and a
	jr z, .done
	dec a
	ld [wBuffer + wProcCaveMaxSteps], a

	call PCStep
	jr .walkLoop

.done
.connectXLoop
	ld a, [wBuffer + wProcCaveCurX]
	ld b, a
	ld a, [wBuffer + wProcCaveTargetX]
	cp b
	jr z, .connectYLoop
	jr nc, .connectXInc
	dec b
	jr .connectXStore
.connectXInc
	inc b
.connectXStore
	ld a, b
	ld [wBuffer + wProcCaveCurX], a
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell
	jr .connectXLoop
.connectYLoop
	ld a, [wBuffer + wProcCaveCurY]
	ld b, a
	ld a, [wBuffer + wProcCaveTargetY]
	cp b
	jr z, .connectDone
	jr nc, .connectYInc
	dec b
	jr .connectYStore
.connectYInc
	inc b
.connectYStore
	ld a, b
	ld [wBuffer + wProcCaveCurY], a
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell
	jr .connectYLoop
.connectDone
	ret

; ============================================================
; PCManhattan
; OUTPUT: a = |targetX-curX| + |targetY-curY|
; ============================================================
PCManhattan:
	ld a, [wBuffer + wProcCaveTargetX]
	ld b, a
	ld a, [wBuffer + wProcCaveCurX]
	ld c, a
	ld a, b
	sub c
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveTargetY]
	ld b, a
	ld a, [wBuffer + wProcCaveCurY]
	ld c, a
	ld a, b
	sub c
	ld [wBuffer + wProcCaveDY], a

	ld a, [wBuffer + wProcCaveDX]
	call PCAbs
	ld b, a
	ld a, [wBuffer + wProcCaveDY]
	call PCAbs
	add a, b
	ret

; ============================================================
; PCStep
; Moves wProcCaveCurX/Y one step toward wProcCaveTargetX/Y: 70% along
; whichever axis has the larger remaining distance, 30% a random nudge on
; the other axis. Clamped to the 1-18 interior (never steps onto the
; boundary ring itself; the exact target cell is force-stamped separately).
; ============================================================
PCStep:
	ld a, [wBuffer + wProcCaveTargetX]
	ld b, a
	ld a, [wBuffer + wProcCaveCurX]
	ld c, a
	ld a, b
	sub c
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveTargetY]
	ld b, a
	ld a, [wBuffer + wProcCaveCurY]
	ld c, a
	ld a, b
	sub c
	ld [wBuffer + wProcCaveDY], a

	ld a, [wBuffer + wProcCaveDX]
	call PCAbs
	ld b, a
	ld a, [wBuffer + wProcCaveDY]
	call PCAbs
	ld c, a
	ld a, b
	cp c
	jr c, .yDominant

.xDominant
	ld c, 10
	call Rangerandom
	cp 7
	jr nc, .wobbleY
	ld a, [wBuffer + wProcCaveDX]
	bit 7, a
	jr nz, .moveXDec
	jr .moveXInc

.yDominant
	ld c, 10
	call Rangerandom
	cp 7
	jr nc, .wobbleX
	ld a, [wBuffer + wProcCaveDY]
	bit 7, a
	jr nz, .moveYDec
	jr .moveYInc

.wobbleY
	ld c, 2
	call Rangerandom
	and a
	jr z, .moveYDec
	jr .moveYInc

.wobbleX
	ld c, 2
	call Rangerandom
	and a
	jr z, .moveXDec
	jr .moveXInc

; NOTE: these clamps use >=/<= checks (cp + ret nc/ret c), not exact-match
; (cp + ret z). The entrance is hardcoded on the boundary ring (Y=19), so a
; walk can legitimately START at 19 - one off from PC_SIZE-2's exact-match
; check, which only blocked incrementing FROM exactly 18, not from 19 or
; beyond. The wobble mechanic picks a direction independent of the target,
; so it could roll "increment Y" while still sitting at 19 and push to 20 -
; carving directly into the border-fill padding ring (block 46) and
; corrupting it, confirmed by an actual in-game crash when walking into the
; resulting hole. Exact-match clamps are only safe if the starting position
; is already known to be within range; >=/<= clamps are safe regardless.
.moveXInc
	ld a, [wBuffer + wProcCaveCurX]
	cp PC_SIZE - 2
	ret nc
	inc a
	ld [wBuffer + wProcCaveCurX], a
	ret
.moveXDec
	ld a, [wBuffer + wProcCaveCurX]
	cp 2
	ret c
	dec a
	ld [wBuffer + wProcCaveCurX], a
	ret
.moveYInc
	ld a, [wBuffer + wProcCaveCurY]
	cp PC_SIZE - 2
	ret nc
	inc a
	ld [wBuffer + wProcCaveCurY], a
	ret
.moveYDec
	ld a, [wBuffer + wProcCaveCurY]
	cp 2
	ret c
	dec a
	ld [wBuffer + wProcCaveCurY], a
	ret

; ============================================================
; PCBulge
; Carves one random orthogonal neighbor of the current cell, clamped to the
; 1-18 interior. Saves and restores wProcCaveCurX/Y around the write.
; ============================================================
PCBulge:
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveDY], a

	; same >=/<= clamp fix as PCStep - exact-match (cp+jr z) checks are only
	; safe if the starting position is known in-range; the entrance starts
	; AT the boundary (Y=19), so this must tolerate an out-of-the-usual-
	; range starting value too, not just block the one exact value below it
	ld c, 4
	call Rangerandom
	and a
	jr nz, .notN
	ld a, [wBuffer + wProcCaveCurY]
	cp 2
	jr c, .skip
	dec a
	ld [wBuffer + wProcCaveCurY], a
	jr .doWrite
.notN
	cp 1
	jr nz, .notS
	ld a, [wBuffer + wProcCaveCurY]
	cp PC_SIZE - 2
	jr nc, .skip
	inc a
	ld [wBuffer + wProcCaveCurY], a
	jr .doWrite
.notS
	cp 2
	jr nz, .isW
	ld a, [wBuffer + wProcCaveCurX]
	cp PC_SIZE - 2
	jr nc, .skip
	inc a
	ld [wBuffer + wProcCaveCurX], a
	jr .doWrite
.isW
	ld a, [wBuffer + wProcCaveCurX]
	cp 2
	jr c, .skip
	dec a
	ld [wBuffer + wProcCaveCurX], a
.doWrite
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell
.skip
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	ret

; ============================================================================
; DRAFT SKETCHES, 2026-06-25/26 - NOT WIRED IN, NOT TESTED, NOT ACTIVE.
;
; Everything below is commented out and not called from anywhere. Priority
; order for implementing these (explicit order): exit warp ladder
; tile [IMPLEMENTED 2026-06-26, see PCPlaceExitLadder above] -> random
; items in dead-ends -> rivers -> floor decor -> copy/paste feature
; stamps. Pick up each one at a time, build+test before starting the
; next - that discipline is what got the autotiling system working after
; several rounds of "fixed it" that weren't.
; ============================================================================

; ----------------------------------------------------------------------
; DRAFT 2: random items in the 4 non-exit dead-ends
; [IMPLEMENTED 2026-06-26] - see the "wild area pokeball" block inside
; GenerateProceduralCave's target loop (.notExit branch, above), plus:
; - ram/wram.asm: wRogueItem2/3/4 (3 new dw's, consecutive after wRogueItem)
; - constants/toggle_constants.asm: TOGGLE_WILD_AREA_POKEBALL_1-4
; - custom_functions/random_stage_selection.asm: WildAreaStageMapTable /
;   IsWildAreaStageMap (deliberately SEPARATE from RogueStageMapTable /
;   IsRogueStageMap, to avoid colliding with Route1-style maps' existing
;   slot 6-10 usage - reward pokeballs / trade NPC)
; - engine/overworld/toggleable_objects.asm: IsObjectHidden extended for
;   slots 1-4 on wild-area maps
; - engine/events/pick_up_item.asm: RandomPickUpItem extended for slots 1-4
;   on wild-area maps (indexes wRogueItem/2/3/4 and the 4 toggle consts
;   arithmetically, not via branching - both are 4 consecutive
;   words/consts)
; - data/maps/objects/ProceduralCave1.asm: 4 placeholder object_events
;   (SPRITE_POKE_BALL), become sprite slots 1-4
; - scripts/ProceduralCave1.asm: EVENT_ENTER_ROOM-gated ShowObject reset
;   for all 4 (toggle flags are persistent WRAM state, need resetting to
;   visible on every fresh entry, same reasoning as Route1's RogueRefresh)
; Object position patching uses wSprite01StateData2MapY (and the 3 slots
; after it, 16 bytes apart - confirmed via .sym) - this table is the
; proven analogue to wWarpEntries for object_events specifically, traced
; this session (see [[redrogue-procedural-cave]]). No sub-tile remainder
; needed here (unlike the exit ladder) - that was specifically about
; satisfying the warp-tile-recognition check, irrelevant to plain
; object/NPC collision.

; ----------------------------------------------------------------------
; DRAFT 3: rivers [ACTIVATED 2026-06-26 for in-game testing, called at
; 100% instead of the eventual ~25% - see the call site comment above
; PCCarveRiver's call in GenerateProceduralCave]
; CHECKED, NOT GUESSED (2026-06-26): decoded block 118 directly from
; gfx/blocksets/cavern.bst - all 16 raw tiles are $14, uniformly. $14 is
; NOT in Cavern_Coll's passable set ({5,15,18,1a,20,21,22,2a,2d,30}, see
; data/tilesets/collision_tile_ids.asm). So 118 is CURRENTLY IMPASSABLE -
; the original "would function like a floor 1" assumption was wrong. This
; is a real design decision to make before activating this draft, not
; just an implementation detail:
;   (a) keep 118 impassable and treat rivers as a routing OBSTACLE (valid,
;       common Pokemon pattern - "you need Surf/another way around");
;   (b) find/author a different water-style block ID that IS in
;       Cavern_Coll, or add $14 to Cavern_Coll if that's acceptable
;       (global, affects EVERY map using Cavern, not just ours - check
;       whether anything else relies on $14 staying solid before doing
;       this).
; Sketch below assumes (a) (impassable obstacle) since it requires zero
; engine-side changes - swap to (b) by adding $14 to Cavern_Coll once a
; choice is made, no carving-logic change needed either way.
;
; Run AFTER the main 5-target carving + autotile + decoration are fully
; done (PCAutotilePass/PCDecorateLast don't know about 118 at all - 118
; isn't in PCIsConvertible's eligible set, so running rivers first would
; just get silently skipped by every later pass, which is actually fine
; and arguably the safer order: river tiles land on TOP of whatever
; autotiling decided, never the reverse).
;
; CONNECTIVITY GUARANTEE (an explicit design concern - confirmed safe by
; construction, not just hoped): rivers run LAST, after the entrance,
; exit, and all 4 dead-end items' cells are already permanently real
; floor (1/36). The walk below NEVER overwrites a cell that reads as real
; floor at the moment it steps onto it - it just skips past, leaving that
; cell exactly as it was. Since every tile on every already-carved path
; (entrance to exit, entrance to each item) is real floor, and floor cells
; are categorically never touched by this pass, the floor-to-floor
; adjacency graph - which is ALL that "is there a path" depends on - is
; completely unchanged by adding a river anywhere. A river can run directly
; alongside a corridor, or cross it (effectively "tunnel under" that one
; tile, since the floor tile itself is skipped, not paved over) without
; ever being able to disconnect anything. This only fails if some LATER
; pass were added that runs AFTER rivers and overwrites floor cells with
; something river-blind - don't add such a pass without re-checking this.
;
; Rough shape: pick a random start edge point (reuse PCEdgePoint) and a
; random end edge point on a DIFFERENT edge (reuse PCOtherEdgesTable, same
; selection style as the main target loop), wobble-walk between them
; similar to PCCarveOne/PCStep but writing 118 instead of PC_BLOCK_FLOOR,
; and SKIP the write (move on without overwriting) whenever the current
; cell already reads as real floor (1/36) or the entrance (36 again, same
; check) - "doesn't interfere with paths," guaranteed per above. Needs its
; own visual-transition
; consideration too - does water need its own edge/corner kit where it
; meets plain fill, the way floor does via PCAutotilePass? Not researched -
; the sketch below just stamps plain 118 with no edge variants, which will
; likely look like a hard-edged rectangle/blob rather than a natural
; shoreline; revisit once the impassable-vs-passable decision above is
; made, since that affects whether a shoreline transition even matters
; gameplay-wise (purely cosmetic for an obstacle; matters more if walkable).
;
; ACTIVATED 2026-06-26 for in-game testing - called unconditionally from
; GenerateProceduralCave right now (100%) instead of the eventual ~25%
; chance, see the call site comment there.
;
; ============================================================
; PCNearClaimed
; INPUT: wProcCaveCurX/Y = cell to check (the cell itself is NOT checked -
; callers already handle that separately)
; OUTPUT: carry SET if any of the 4 orthogonal neighbors is "claimed" -
; anything other than still-plain-fill (25) or already-placed water
; (PC_BLOCK_WATER). This is deliberately NOT "is this real floor" - real
; floor's own edge tile (21/24/26/29 etc, placed by the main
; PCAutotilePass long before the river runs) is ALSO claimed, and so are
; rocks/decorations. Correction: a floor/rock area and a
; river each need their OWN edge tile, which means TWO full cells of
; separation from real floor, not one - one cell for the floor/rock's
; existing edge tile (already non-25, so automatically caught by this
; check), and a SECOND cell that's still plain fill at this point, so
; PCAutotileRiverEdges has a real, unclaimed cell left to convert into
; the river's own facing edge afterward. The old, narrower "real floor
; only" version of this check let water land directly against an
; existing floor-edge tile with zero cells of plain fill left for the
; river's own edge to be carved into - confirmed from a real screenshot
; of exactly this happening.
; Reuses DX/DY as save/restore scratch - safe here, PCCarveRiver's walk
; loop (this function's only caller) never needs DX/DY once walking starts.
;
; BOUNDS (fixed 2026-09-16, measured - this made the whole river feature
; dead code from the day it was written):
; The four probes below used to run with NO bounds check. PCCarveRiver
; always starts its walk on a map EDGE (PCEdgePoint only ever yields x=0,
; x=19, y=0 or y=19), so on the very first cell exactly one probe is
; always off the grid:
;   y=0  -> north reads CurY=255, which indexes PCRowOffsetTable at row
;           255, i.e. 510 bytes past the end of a 40-byte table, and uses
;           whatever ROM bytes are there as a row offset.
;   x=0  -> west reads CurX=255, i.e. 255 bytes further along
;           wOverworldMap: a real but completely unrelated cell.
;   x=19 / y=19 -> the mirror of those, off the far edge.
; Whatever comes back is essentially never 25 or PC_BLOCK_WATER, so it
; read as claimed and killed the walk before it wrote a single block.
; MEASURED over 24 generated caves (harness trace of every
; PCIsClaimedCarry / PCNearClaimed call inside the river window): the
; walk died on its START cell in 24 of 24, with 0 writes. In 12 of those
; the start cell and all three IN-BOUNDS neighbours were plain fill, so
; the off-grid probe was the only thing that could have set carry.
; Off-grid now counts as NOT claimed, which is also the right answer on
; the merits: outside the 20x20 playable area is the MAP_BORDER pad, not
; something that needs a cell of separation, and the river is SUPPOSED to
; touch the edge - that is where both of its endpoints are.
; ============================================================
PCNearClaimed:
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveDX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveDY], a

	; Each probe is bounds-checked with `cp PC_SIZE` before it is taken, and
	; an off-grid neighbour counts as NOT claimed - see the BOUNDS block in
	; this routine's header for why that is both required and correct.
	; `cp PC_SIZE` catches a coordinate of 255 (a dec that wrapped past 0)
	; and 20 (an inc past the last column/row) in one test, since both are
	; >= PC_SIZE unsigned. Skipping a probe also skips its CurX/CurY store,
	; which is safe: every following block reloads the coordinate it needs
	; from DX/DY rather than assuming what the previous block left behind.

	; north
	dec a
	cp PC_SIZE
	jr nc, .skipNorth
	ld [wBuffer + wProcCaveCurY], a
	call PCReadCell
	call PCIsClaimedCarry
	jr c, .restore
.skipNorth

	; south
	ld a, [wBuffer + wProcCaveDY]
	inc a
	cp PC_SIZE
	jr nc, .skipSouth
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	call PCIsClaimedCarry
	jr c, .restore
.skipSouth

	; west
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	ld a, [wBuffer + wProcCaveDX]
	dec a
	cp PC_SIZE
	jr nc, .skipWest
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	call PCIsClaimedCarry
	jr c, .restore
.skipWest

	; east
	ld a, [wBuffer + wProcCaveDX]
	inc a
	cp PC_SIZE
	jr nc, .restore     ; carry is already CLEAR here (that is what `jr nc`
	                    ; tested), so falling into .restore reports "not
	                    ; claimed", which is the answer we want
	ld [wBuffer + wProcCaveCurX], a
	call PCReadCell
	call PCIsClaimedCarry
.restore
	push af
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	pop af
	ret

; ============================================================
; PCFloorTouchesWater
; INPUT: wProcCaveCurX/Y = the cell to test.
; OUTPUT: carry SET if any of its 4 orthogonal neighbours is PC_BLOCK_WATER.
; Clobbers a, de, hl. Leaves wProcCaveCurX/Y and every wBuffer byte alone.
;
; WHY THIS EXISTS (2026-09-16, found by measurement, not by review).
; PCAutotileRiverEdges' Pass A' resolves peninsulas: a plain-fill cell with
; three or more floor-like neighbours becomes real floor, and during that pass
; water counts as floor-like (wProcCaveIncludeWater). So a cell the river
; wrapped around on three sides is CONVERTED TO PC_BLOCK_FLOOR - a one-cell
; island of floor sitting inside the water.
; PCPlaceWildAreaItems then rolls random coordinates until one reads
; PC_BLOCK_FLOOR, with no reachability test of any kind, so it will happily
; drop a pokeball on that island, where the player cannot get to it. Measured:
; 1 stranded ball in 64 caves (audit_cave_water_stranding.py, seed 13) once
; PCCarveRiver started producing water at all.
; None of this could happen before, because the river had never carved a
; single block in its life - see PCNearClaimed's BOUNDS note.
;
; A floor cell orthogonally adjacent to water is ALWAYS one of these islands:
; PCCarveRiver refuses any cell within one step of a claimed cell, and floor
; is claimed, so genuine corridor floor is never closer than two cells to
; water. Rejecting "floor that touches water" therefore rejects exactly the
; minted islands and nothing the player could reach anyway.
;
; Reads the neighbours through hl arithmetic rather than four PCReadCell
; calls with CurX/CurY save/restore (the way PCNearClaimed does it) because
; its only caller, PCPlaceWildAreaItems, aliases wProcCaveBallPos over wBuffer
; offsets 10-17 - which includes DX/DY. There is no scratch pair free here.
; Reading one cell off the 0-19 grid lands in the MAP_BORDER pad, which never
; contains PC_BLOCK_WATER, so the edges need no special case.
; ============================================================
PCFloorTouchesWater:
	call PCReadCell         ; PCReadCell's last act is `ld a, [hl]`, so hl comes
	                        ; back pointing at the cell itself
	dec hl
	ld a, [hl]              ; west
	cp PC_BLOCK_WATER
	jr z, .yes
	inc hl
	inc hl
	ld a, [hl]              ; east
	cp PC_BLOCK_WATER
	jr z, .yes
	dec hl                  ; back to the cell
	push hl
	ld de, PC_STRIDE
	add hl, de
	ld a, [hl]              ; south
	cp PC_BLOCK_WATER
	jr z, .yesPop
	pop hl
	ld de, -PC_STRIDE
	add hl, de
	ld a, [hl]              ; north
	cp PC_BLOCK_WATER
	jr z, .yes
	and a                   ; clear carry: no water beside this cell
	ret
.yesPop
	pop hl
.yes
	scf
	ret

; INPUT: a = a cell's current block ID. OUTPUT: carry SET if it's
; "claimed" (anything other than plain fill 25 or PC_BLOCK_WATER).
PCIsClaimedCarry:
	cp 25
	jr z, .no
	cp PC_BLOCK_WATER
	jr z, .no
	scf
	ret
.no
	and a       ; clears carry
	ret

PCCarveRiver:
	; Reset the bounding box FIRST, before the start-roll loop, so that the
	; give-up `ret` below (all PC_RIVER_START_TRIES rolls rejected) still
	; leaves PCAutotileRiverEdges a well-formed "no water anywhere" answer
	; rather than last cave's box.
	ld a, PC_RIVER_NO_BOX
	ld [wBuffer + wProcCaveRiverMinX], a
	ld [wBuffer + wProcCaveRiverMinY], a
	xor a
	ld [wBuffer + wProcCaveRiverMaxX], a
	ld [wBuffer + wProcCaveRiverMaxY], a

	; Pick a start point on any edge, RETRYING if it is unusable.
	;
	; This used to be a single roll with no retry, which was the second of
	; the two reasons no river ever appeared (the first is the bounds bug in
	; PCNearClaimed's header). MEASURED over 24 caves: 8 of 24 start rolls
	; landed straight onto an already-claimed cell - a carved corridor, its
	; autotiled edge, or a decoration, all of which sit on the edge ring
	; because the entrance, the exit and four dead-end items are all placed
	; against it. One roll, one chance, and a third of caves lost the river
	; before the walk began.
	;
	; PC_RIVER_START_TRIES rolls is a compromise, not a search: with roughly
	; two thirds of edge cells usable it makes a wasted river very unlikely,
	; while keeping the worst case bounded at preload time. Giving up
	; silently (ret with nothing carved) stays a legal outcome - a cave with
	; no river is the same cave this code produced for its whole life so far.
	ld b, PC_RIVER_START_TRIES
.pickStart
	push bc
	ld c, 4
	call Rangerandom
	ld [wBuffer + wProcCaveEdge], a
	ld c, 18
	call Rangerandom
	inc a
	ld [wBuffer + wProcCaveOffset], a
	call PCEdgePoint
	call PCReadCell
	call PCIsClaimedCarry
	jr c, .startRejected
	call PCNearClaimed          ; same 2-cell rule the walk itself uses, so a
	jr nc, .startAccepted       ; start that the first walk step would reject
.startRejected                  ; is rejected here instead of wasting the roll
	pop bc
	dec b
	jr nz, .pickStart
	ret
.startAccepted
	pop bc

	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveDX], a   ; reuse DX/DY as start-point save slots
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveDY], a

	; pick end point on one of the 3 OTHER edges (same table/pattern the
	; main target loop uses for entrance-vs-target edge selection)
	ld c, 3
	call Rangerandom
	ld b, a
	ld a, [wBuffer + wProcCaveEdge]
	ld c, a
	add a, a
	add a, c
	add a, b
	ld hl, PCOtherEdgesTable
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	ld [wBuffer + wProcCaveEdge], a
	ld c, 18
	call Rangerandom
	inc a
	ld [wBuffer + wProcCaveOffset], a
	call PCEdgePoint
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveTargetX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveTargetY], a

	; restore start point into CurX/Y, walk toward TargetX/Y
	ld a, [wBuffer + wProcCaveDX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveDY]
	ld [wBuffer + wProcCaveCurY], a
	call PCManhattan
	ld b, a
	add a, b
	add a, b
	and a
	jr nz, .haveMax
	inc a
.haveMax
	ld [wBuffer + wProcCaveMaxSteps], a
	; The walk's first cell has no previous cell to back up to, so seed the
	; save slots with the start itself. A deflection there simply re-steps
	; from the start, which is what we want.
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveRiverPrevX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveRiverPrevY], a
.walkLoop
	call PCReadCell
	; Refuse any cell that is, or sits next to, something already claimed
	; (real floor, an existing floor/rock edge tile, a decoration, etc.) -
	; not just real floor itself. See PCNearClaimed's header comment for why
	; this needs to be a full 2-cell buffer (one cell for whatever is already
	; there to own its edge tile, one more left over, still plain fill, for
	; the river's own edge tile to be carved into afterward) rather than just
	; "don't touch real floor."
	;
	; DEFLECTION (2026-09-16). This used to `ret` outright on a refusal. The
	; original objection to continuing was that skipping the blocked cell and
	; wobbling on from THERE leaves a gap, fragmenting the river into
	; disconnected blobs - which is true, so that is not what this does.
	; It backs up to the last accepted cell and takes a different step from
	; it, so every written cell stays orthogonally adjacent to the one before
	; and the river stays a single connected run. Measured effect over 64
	; caves: mean river length 5.1 -> see the ROM_BIBLE entry for the after
	; figures. Each deflection spends one MaxSteps decrement, which is what
	; bounds the work: wBuffer is fully allocated (0-29, no free byte), so a
	; dedicated retry counter would have cost real WRAM for no extra safety.
	call PCIsClaimedCarry
	jr c, .deflect
	call PCNearClaimed
	jr c, .deflect
	ld a, PC_BLOCK_WATER
	call PCWriteCell
	call PCRiverTrackCell     ; grow the bounding box to include this cell
	ld a, [wBuffer + wProcCaveCurX]
	ld [wBuffer + wProcCaveRiverPrevX], a
	ld a, [wBuffer + wProcCaveCurY]
	ld [wBuffer + wProcCaveRiverPrevY], a
	ld a, [wBuffer + wProcCaveCurX]
	ld b, a
	ld a, [wBuffer + wProcCaveTargetX]
	cp b
	jr nz, .notAtTarget
	ld a, [wBuffer + wProcCaveCurY]
	ld b, a
	ld a, [wBuffer + wProcCaveTargetY]
	cp b
	jr z, .done
.notAtTarget
	ld a, [wBuffer + wProcCaveMaxSteps]
	and a
	jr z, .done
	dec a
	ld [wBuffer + wProcCaveMaxSteps], a
	call PCStep               ; same wobble-walk helper PCCarveOne uses
	jr .walkLoop

.deflect
	; Back up to the last accepted cell and take a different step from it.
	; Spending a MaxSteps decrement here is what stops a river wedged in a
	; pocket with no free neighbour from spinning: worst case it burns the
	; remaining budget on PCNearClaimed probes and stops, which is bounded at
	; 3x the start-to-target Manhattan distance and is cheap next to
	; PCAutotilePass's own 400-cell sweep.
	ld a, [wBuffer + wProcCaveMaxSteps]
	and a
	jr z, .done
	dec a
	ld [wBuffer + wProcCaveMaxSteps], a
	ld a, [wBuffer + wProcCaveRiverPrevX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveRiverPrevY]
	ld [wBuffer + wProcCaveCurY], a
	call PCStep
	jr .walkLoop
.done
	ret

; ============================================================
; PCRiverTrackCell
; Grows the river's bounding box to include wProcCaveCurX/Y. Called by
; PCCarveRiver once per cell it actually writes - never for a cell it
; considered and rejected, so the box covers exactly the water that exists.
; Clobbers a and b; touches no wBuffer offset except the four box bytes.
; Safe at its one call site: it runs immediately after `call PCWriteCell`,
; where nothing is live in registers (the next instruction reloads CurX from
; wBuffer anyway).
;
; The PC_RIVER_NO_BOX/0 seeding makes the first call fall out correctly with
; no special case: MinX starts at $ff so any real 0-19 coordinate is smaller,
; and MaxX starts at 0 so any real coordinate is >= it.
; ============================================================
PCRiverTrackCell:
	ld a, [wBuffer + wProcCaveCurX]
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMinX]
	cp b
	jr c, .minXKept              ; MinX < CurX already
	ld a, b
	ld [wBuffer + wProcCaveRiverMinX], a
.minXKept
	ld a, [wBuffer + wProcCaveRiverMaxX]
	cp b
	jr nc, .maxXKept             ; MaxX >= CurX already
	ld a, b
	ld [wBuffer + wProcCaveRiverMaxX], a
.maxXKept
	ld a, [wBuffer + wProcCaveCurY]
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMinY]
	cp b
	jr c, .minYKept
	ld a, b
	ld [wBuffer + wProcCaveRiverMinY], a
.minYKept
	ld a, [wBuffer + wProcCaveRiverMaxY]
	cp b
	ret nc                       ; MaxY >= CurY already
	ld a, b
	ld [wBuffer + wProcCaveRiverMaxY], a
	ret

; ============================================================
; PCAutotileRiverEdges
; Runs right after PCCarveRiver. Gives water (118) the SAME edge/corner
; treatment PCAutotilePass already gives floor, reusing the exact same
; ID convention (21/24/26/29 straight edges, 22/20/30/28 corners) - per
; the explicit design rule: "Rivers can use the exact same edges
; that the floors do." Only touches cells still reading as plain fill
; (25); an already-classified floor edge/corner that's ALSO water-
; adjacent on another side is left untouched in this version (no mixed
; floor+water corner upgrade yet - would need re-running something
; closer to the full PCAutotilePass rather than this scoped pass).
;
; Same two-phase anti-cascade structure as PCAutotilePass's Pass A/B,
; for the identical reason: a fill cell that becomes "peninsula floor"
; via 3+ water-adjacent sides must not be mistaken for genuine
; pre-existing floor by a neighbor scanned later in the SAME sweep.
; Toggles wProcCaveIncludeWater so PCIsFloorLike (used inside
; PCClassifyCell) treats water as floor-like for this pass only.
;
; Deliberately does NOT call PCVerifyCorner (unlike PCAutotilePass's
; Pass B) - that check validates corner legitimacy via
; PCCountFloorNeighbors, which hardcodes PC_BLOCK_FLOOR/PC_BLOCK_ENTRANCE
; directly (not PCIsFloorLike), so it's blind to water entirely and
; would reject every real water corner as a false "dead-end nub".
;
; SCOPED TO THE RIVER'S BOUNDING BOX (2026-09-16, Phase 6). This used to be
; three full 400-cell sweeps (Pass A', cleanup, Pass B'), and it measured as
; 16.71 frames - 25.3% of the whole finalize, second only to PCAutotilePass -
; on a build where the river finally carves something. It now sweeps only
; PCCarveRiver's bounding box grown by 2 and clipped to the grid, and returns
; immediately when the walk carved nothing at all.
;
; WHY THAT IS OUTPUT-IDENTICAL, and it is measured, not argued.
; PCAutotilePass has already classified the whole grid before the river runs,
; so a cell still reading plain fill is one PCClassifyCell has already declined
; to convert. This pass differs only in setting wProcCaveIncludeWater, which
; changes PCIsFloorLike's answer for exactly one block ID (118), so a fill cell
; with no water in the neighbourhood PCClassifyCell examines must reclassify to
; the same "leave it alone" - visiting it cannot do anything.
; tools/pyboy_smoke/audit_cave_river_edge_locality.py tests precisely that,
; by diffing the grid across this routine and reporting each converted cell's
; distance to the nearest water block: 959 conversions over 64 caves, 100% of
; them at Chebyshev distance 1, none at 2 or beyond. That audit is a contract,
; not a one-off - it exits nonzero if a conversion ever lands outside the
; margin, which is the thing that would make this scoping wrong.
;
; WHY THE MARGIN IS 2 AND NOT 1, despite nothing ever being observed past 1:
; Pass A' can mint a floor cell adjacent to water, and Pass B' then classifies
; THAT cell's own neighbours, one step further out again. It is rare enough not
; to have occurred in 64 caves, but it is a real path through the code, so the
; box carries the margin the mechanism can reach rather than the margin that
; happened to show up.
;
; WHY A BOUNDING BOX RATHER THAN THE POSITION LIST the previous version of this
; note proposed (track each water cell during the walk, visit only those
; neighbours; rejected then for not fitting in wBuffer for a river of unbounded
; length). Measured over 64 caves with
; tools/pyboy_smoke/analyse_cave_river_locality.py: the deduplicated
; distance-2 neighbourhood averages 53.0 cells of 400 (7.5x less work) and the
; bounding box averages 65.3 (6.1x). The list wins by 0.5 frames - and only if
; it deduplicates, since 10 water cells' 5x5 neighbourhoods naively enumerate
; 250 overlapping visits, four times WORSE than the box, so it would need a
; 400-bit visited map on top of the list itself. The box costs four wBuffer
; bytes that were already dead here and no SRAM at all.
; ============================================================
PCAutotileRiverEdges:
	; No water at all: nothing in here can convert anything, so skip all three
	; sweeps. PCCarveRiver leaves this sentinel when every start roll was
	; rejected, and it re-seeds it on entry, so this can never read a stale box.
	ld a, [wBuffer + wProcCaveRiverMinX]
	cp PC_RIVER_NO_BOX
	ret z

	; Grow the box by 2 on every side and clip it to the grid, in place - from
	; here down the four bytes hold the sweep bounds rather than the water's own
	; extent. See the header for why the margin is 2.
	ld a, [wBuffer + wProcCaveRiverMinX]
	sub 2
	jr nc, .minXClipped
	xor a
.minXClipped
	ld [wBuffer + wProcCaveRiverMinX], a
	ld a, [wBuffer + wProcCaveRiverMinY]
	sub 2
	jr nc, .minYClipped
	xor a
.minYClipped
	ld [wBuffer + wProcCaveRiverMinY], a
	ld a, [wBuffer + wProcCaveRiverMaxX]
	add a, 2                     ; MaxX <= 19, so this cannot wrap
	cp PC_SIZE
	jr c, .maxXClipped
	ld a, PC_SIZE - 1
.maxXClipped
	ld [wBuffer + wProcCaveRiverMaxX], a
	ld a, [wBuffer + wProcCaveRiverMaxY]
	add a, 2
	cp PC_SIZE
	jr c, .maxYClipped
	ld a, PC_SIZE - 1
.maxYClipped
	ld [wBuffer + wProcCaveRiverMaxY], a

	ld a, 1
	ld [wBuffer + wProcCaveIncludeWater], a

	; --- Pass A': peninsula resolution only, plain fill (25) only ---
	; All three sweeps below walk the clipped box instead of 0..PC_SIZE-1. The
	; tail test is "continue while Max >= the incremented loop variable", which
	; is why each one loads the bound into b and compares the other way round.
	ld a, [wBuffer + wProcCaveRiverMinY]
	ld [wBuffer + wProcCaveLoopY], a
.aYLoop
	ld a, [wBuffer + wProcCaveRiverMinX]
	ld [wBuffer + wProcCaveLoopX], a
.aXLoop
	ld a, [wBuffer + wProcCaveLoopX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveLoopY]
	ld [wBuffer + wProcCaveCurY], a

	call PCReadCell
	cp 25
	jr nz, .aSkipCell
	call PCClassifyCell
	jr nc, .aSkipCell
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .aSkipCell           ; an edge/corner result - leave it for Pass B'
	call PCWriteCell
.aSkipCell
	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMaxX]
	cp b
	jr nc, .aXLoop
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMaxY]
	cp b
	jr nc, .aYLoop

	; cleanup: convert this pass's own pending-floor sentinels to real
	; floor now that Pass A's own sweep is fully finished.
	; Box-scoped like the other two: Pass A' only ever writes
	; PC_BLOCK_PENDING_FLOOR inside the box, so there is nothing outside it
	; for this sweep to find.
	ld a, [wBuffer + wProcCaveRiverMinY]
	ld [wBuffer + wProcCaveLoopY], a
.cleanYLoop
	ld a, [wBuffer + wProcCaveRiverMinX]
	ld [wBuffer + wProcCaveLoopX], a
.cleanXLoop
	ld a, [wBuffer + wProcCaveLoopX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveLoopY]
	ld [wBuffer + wProcCaveCurY], a
	call PCReadCell
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .cleanSkip
	ld a, PC_BLOCK_FLOOR
	call PCWriteCell
.cleanSkip
	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMaxX]
	cp b
	jr nc, .cleanXLoop
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMaxY]
	cp b
	jr nc, .cleanYLoop

	; --- Pass B': edge/corner classification, layout now fully fixed ---
	ld a, [wBuffer + wProcCaveRiverMinY]
	ld [wBuffer + wProcCaveLoopY], a
.bYLoop
	ld a, [wBuffer + wProcCaveRiverMinX]
	ld [wBuffer + wProcCaveLoopX], a
.bXLoop
	ld a, [wBuffer + wProcCaveLoopX]
	ld [wBuffer + wProcCaveCurX], a
	ld a, [wBuffer + wProcCaveLoopY]
	ld [wBuffer + wProcCaveCurY], a

	call PCReadCell
	cp 25
	jr nz, .bSkipCell
	call PCClassifyCell
	jr nc, .bSkipCell
	cp PC_BLOCK_PENDING_FLOOR
	jr nz, .bHaveValue
	ld a, PC_BLOCK_FLOOR        ; shouldn't fire - Pass A' already resolved
.bHaveValue                     ; every real peninsula case
	call PCWriteCell
.bSkipCell
	ld a, [wBuffer + wProcCaveLoopX]
	inc a
	ld [wBuffer + wProcCaveLoopX], a
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMaxX]
	cp b
	jr nc, .bXLoop
	ld a, [wBuffer + wProcCaveLoopY]
	inc a
	ld [wBuffer + wProcCaveLoopY], a
	ld b, a
	ld a, [wBuffer + wProcCaveRiverMaxY]
	cp b
	jr nc, .bYLoop

	xor a
	ld [wBuffer + wProcCaveIncludeWater], a
	ret

; ----------------------------------------------------------------------
; DRAFT 4: floor decor (12-19) [IMPLEMENTED 2026-06-26, see
; PCSprinkleFloorDecor above]. Resolved the open question below by direct
; .bst decode: 12-19 are NOT fully passable (12/16 raw tiles pass, one
; corner is a 2x2 wall decal). Originally limited to one decal,
; "accepting a small risk" of it walling off a forced corridor - later
; proven (not just estimated) that this can't actually happen at all,
; given every PC-block is 2 tiles wide and a single decal only ever
; blocks one of 4 sub-tile quadrants, never a full side - see
; PCSprinkleFloorDecor's header comment for the full reasoning. No
; per-cell connectivity check needed at any decal count.

; ----------------------------------------------------------------------
; DRAFT 5: copy/paste feature stamps (e.g. pools)
; Plan: hand-author small .bin block-grids (not extracted from
; existing ROM maps), then randomly stamp one into a procedurally
; "acceptable" spot. Most open-ended item on the list, lowest priority,
; deliberately not sketched in code yet - needs a design conversation
; first: how is a stamp's size/shape declared (fixed NxM, or with its own
; embedded width/height header), how is an "acceptable spot" defined
; (probably: an NxM block of cells that are ALL still plain 25 - reuses
; the same "still untouched fill" guarantee PCDecorateLast already relies
; on), and how does the stamp get loaded into ROM (INCBIN per stamp file,
; with a lookup table of pointers + dimensions). Come back to this only
; after drafts 1-4 are real and tested.
	ret
