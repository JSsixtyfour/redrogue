; Immutable direct-loss recovery record. Three free-only spans, never X7 pages.
SECTION "Loss Recovery 1", SRAM[$be00], BANK[1]
sLossRecovery1:: ds 512
SECTION "Loss Recovery 2", SRAM[$ba53], BANK[3]
sLossRecovery2:: ds 497
SECTION "Loss Recovery 3", SRAM[$be00], BANK[3]
sLossRecovery3:: ds 507
sLossRecoveryCRC:: ds 4
sLossRecoveryValid:: db
ASSERT sLossRecoveryValid == $bfff

SECTION "Sprite Buffers", SRAM

sSpriteBuffer0:: ds SPRITEBUFFERSIZE
sSpriteBuffer1:: ds SPRITEBUFFERSIZE
sSpriteBuffer2:: ds SPRITEBUFFERSIZE

	ds $100

sHallOfFame:: ds HOF_TEAM * HOF_TEAM_CAPACITY

; Cave generation staging buffer - written at Pallet-Town-entry by PCPreloadCave
; (custom_functions/procedural_cave_gen.asm), read at warp-in by PCFinalizeCave.
; Lives here because this is regenerable data (ClearAllSRAMBanks wiping it is
; harmless - PCPreloadCave will just refill it next Pallet-Town-entry), and SRAM
; bank 0 has ~1960 bytes free after the sprite/HoF data above.
sProcCaveStagingBuffer:: ds 600

; Procedural cemetery: four 10x9 maps concatenated (4x90=360 bytes) plus
; one pokeball position (X,Y) and one item per map. Lives in the same bank
; as the cave buffer since only one system runs at a time.
sProcCemeteryMaps:: ds 4 * 90  ; indexed by (mapIndex*90 + row*10 + col)
sProcCemeteryBallX:: ds 4      ; pokeball block X per map
sProcCemeteryBallY:: ds 4      ; pokeball block Y per map
sProcCemeteryItem:: ds 4       ; item ID per map (for pickup)
sProcCemeteryReady:: db        ; bit N = floor N has been generated (lazy per-map);
                                ; bits 4-5 = the boss's form index (PCemRollBoss /
                                ; PCemRestoreBossSpecies), bits 6-7 = the Cup Lass
                                ; (cemetery_channeler_constants.asm)
sProcCemeteryItemGot:: db      ; bit N = floor N item has been collected; cleared on new generation
sProcCemeteryUsedPrefabs:: dw  ; bit N = prefab N (PCemPrefabTable) already used this run;
                                ; at most 4 bits ever set (one per floor), cleared per-run
sProcCemeteryBossSpecies:: db  ; cemetery boss species, rolled at preload (PCemGenerateMaps).
                                ; Persisted here because wRoguePokemon1 is shared scratch that
                                ; wild battles clobber (random_pokemon_selection.asm) between
                                ; preload and the floor-4 boss engage; restored via
                                ; PCemRestoreBossSpecies right before the battle + join offer.
                                ; Mirrors the forest's sProcForestBossSpecies.
sProcCemeteryBossMove:: db     ; the boss's ghost move (LICK/NIGHT_SHADE/CONFUSE_RAY), rolled
                                ; once at preload so the battle enemy and the gifted mon match.
sProcCaveStagingEntranceY:: db
sProcCaveStagingEntranceX:: db
sProcCaveStagingExitY:: db
sProcCaveStagingExitX:: db
sProcCaveStagingBossSprite:: db    ; SPRITE_* constant for the boss, set during PCPreloadCave
sProcCaveStagingLadderID:: db      ; index into PCLadderTable (0-2), rolled during PCPreloadCave
sProcCaveStagingLadderOffset:: db  ; sub-tile remainder (0 or 1) for wWarpEntries
sProcCaveSignVariant:: db          ; 0=items text, 1=boss text; rolled in PCRollBoss
sProcCaveEntranceWarpID:: db       ; 1/3/4/5 = bottom/top/left/right; patched into source wWarpEntries
sProcCaveBallsStaged:: db          ; non-zero = ball positions/items already rolled
sProcCaveBallXY:: ds 8             ; X,Y interleaved for each of the 4 pokeballs
sProcCaveBallItems:: ds 4          ; item ID for each pokeball
sProcCaveBaked:: db                ; non-zero = staging buffer holds FINISHED tiles

; Procedural forest maze state. The baked 20x20 map itself
; (sProcForestStagingBuffer) is NOT here any more: since 2026-10-08 it lives in
; its own section, "Procedural Forest Staging", above the reserved X7 page (see
; the end of this file). It used to sit here as a 600-byte stride copy that
; ran $BC41-$BE98, straight through $BD00-$BDFF. Everything below moved down
; 600 bytes as a result (save schema 6 carries old saves across).
sProcForestExitI:: db              ; 0-8: which cell (col for N, row for W/E) is
                                   ; the exit, along whichever edge sProcForestExitEdge
                                   ; selects
sProcForestExitEdge:: db           ; 0=N, 1=W, 2=E, uniform at PFPreloadForest;
                                   ; stable through the complete stage visit.
sProcForestRiverSide:: db          ; 0=left, 1=right, $FF=not a river run (exit
                                   ; roll then uses the normal unconstrained pick)
sProcForestBaked:: db              ; non-zero = buffer holds finished baked maze
sProcForestBossSpecies:: db        ; wRoguePokemon1 saved at Pallet Town entry
sProcForestBossSprite:: db         ; SPRITE_* overworld category (PCGetBossOWSprite),
                                   ; patched into wSprite01's PICTUREID BEFORE
                                   ; InitMapSprites loads tiles — same pattern as
                                   ; cave's sProcCaveStagingBossSprite. Without this,
                                   ; water species load land-sprite tiles/palette
                                   ; (confirmed bug: Tentacool showed as land monster).
sProcForestBallXY:: ds 8           ; Y0,X0,Y1,X1,Y2,X2,Y3,X3 in tile coords (block*2+4)
sProcForestBallItems:: ds 4        ; item ID per pokeball
sProcForestItemGot:: db            ; bit N = pokeball N collected this run
sProcForestSignVariant:: db        ; 0=items text, 1=boss text — rolled once at
                                   ; Pallet Town entry (PFPreloadForest), stable
                                   ; for the run. Same mechanism as cave's
                                   ; sProcCaveSignVariant.
; Debug: set to 1-4 in debugger to force specific algo (0=random).
; 1=Sidewinder 2=BinaryTree 3=Backtracker 4=HuntAndKill. Persists in SRAM.
sProcForestAlgoForce:: db
; Generation-time scratch — NEVER use wOverworldMap's border padding for this
; (confirmed hazard: corrupts the live map, causes trainer-! on pokeballs, crashes).
; Dual-purpose, safe because these never run concurrently:
;   - PFBacktracker: 81-byte packed (col|row<<4) cell coordinate stack
;   - PFScanForBall: 8 bytes ball X/Y + 4 bytes per-ball reservoir counters (runs
;     AFTER the algorithm phase, so reusing Backtracker's stack space is safe)
; SRAM stays open (RAMG_SRAM_ENABLE) for the whole first-visit generation window
; specifically so this buffer is reachable without an open/close dance — SRAM
; enable only gates $A000-$BFFF, it has zero effect on WRAM (wOverworldMap,
; wBuffer), so leaving it open during algorithm execution is safe.
sProcForestGenScratch:: ds 81
                                   ; (autotile/decor/river/ladder already applied),
                                   ; so re-entry just blits instead of re-running
                                   ; the whole pipeline

; --- Phase 4a: per-stage palette variant ---------------------------------
; The generalisation of sProcFacilityPalette (which stays put in the facility's
; own bank-1 section). One byte per procedural stage, rolled in that stage's
; preload beside its sign variant while SRAM is already open, stable for the
; whole run. Read by ResolveEnhancedBasePalSet
; (custom_functions/func_enhancedcolor.asm) on the CGB enhanced path and by
; SetPal_Overworld (engine/gfx/palettes.asm) on the SGB/DMG path, so both colour
; systems key off the SAME byte and can never disagree about which variant a run
; is in.
;
; APPENDED AT THE END of the bank-0 section on purpose. Inserting them next to
; their sibling sProc*SignVariant bytes would read better but would shift every
; later sProc* address, and the staging buffers either side of them are read
; back by offset from the pyboy harness.
;
; ⚠ Fresh SRAM powers up $ff, and an old save predates these fields entirely, so
; a variant byte can legitimately be $ff the first time it is read. Every
; consumer therefore RANGE-CHECKS against that stage's variant count and falls
; back to 0 (the stage's default look) rather than indexing a table with it.
; 0 is always "default", so the fallback is also the correct-looking answer.
sProcCavePalette:: db              ; 0=default cavern, 1=cold/blue, 2=dark
sProcForestPalette:: db            ; 0=spring, 1=fall, 2=default green forest
sProcCemeteryPalette:: db          ; 0=default cemetery; 1+ added in Phase 4d

; --- Phase 7: stage-event placement state -------------------------------
; APPENDED AT THE END for the same reason the palette bytes above were: the
; pyboy harness reads the staging buffers by offset, so nothing may be
; inserted ahead of them. Measured 2026-09-16: SRAM bank 0 had $00fe (254)
; free before this block. (2026-10-08: this whole tail moved down 600 bytes
; when the forest map left this section for the X7 fix; harness reads go by
; label, so they followed.)
;
; Only ONE wild area is live at a time (the lobby offers exactly one), so a
; single set of fields serves all four stages rather than one set per stage.
;
; These must be SRAM, not wBuffer, because the fast-blit re-entry paths
; (PCFinalizeCaveFast and friends) skip generation entirely - a hideout that
; lived only in wBuffer would be lost the moment the player stepped out and
; back in, and the villain would relocate somewhere new.
;
; ⚠ Fresh SRAM powers up $ff and ClearAllSRAMBanks FILLS $ff, so every read
; here happens only when wStageEvent says an event is armed; the generator
; writes all of them before the first read on that path.
; The resolved hideout, in BLOCK coords (0-19). Sprite position is block*2+4,
; as everywhere else. $ff = NO hideout this cave (STAGE_EVENT_NO_HIDEOUT), which
; is also what fresh/cleared SRAM reads, so "unset" and "disarmed" are the same
; value by design and every consumer needs only the one check.
sStageEventHideoutX:: db
sStageEventHideoutY:: db
; Second candidate, kept only between PCStageHideoutCapture and
; PCStageHideoutResolve. Two of the generator's five edge targets CAN land on
; the same cell (same edge, same offset: 1 in 54), and a hideout on the exit
; cell is a villain standing inside the boss - measured, 1 collision in 200
; caves, the same exact-overlap class as the forest's ball/boss bug. The
; resolve step compares both candidates against the exit AFTER the target loop
; has finished, which is what makes the check immune to whether the exit was
; rolled before or after the candidate.
sStageEventHideoutAltX:: db
sStageEventHideoutAltY:: db
sStageEventSprite6:: db            ; SPRITE_* for NPC object slot 6, staged at preload and
sStageEventSprite7:: db            ; patched into PICTUREID before InitMapSprites loads tiles
                                   ; (the same ordering constraint as the boss sprite - see
                                   ; ProcBossPatchStageSprite). $00 = slot unused this visit.
; CEMETERY ONLY. Which floor the villain hid on, as a floor INDEX 0-3 (so 1-3
; are cemetery floors 2-4; 0 is never rolled because floor 1 is the arrival
; floor). $ff = no hideout / not a cemetery run, matching the X/Y sentinel
; above so "unset" and "disarmed" stay the same value everywhere.
;
; WHY A FLOOR AND A CELL ARE ROLLED AT DIFFERENT TIMES. The cemetery generates
; LAZILY - PCemFinalizeMap builds a floor the first time the player enters it,
; so at preload (PCemGenerateMaps) floors 2-4 do not exist yet and no cell on
; them can be chosen. The floor is rolled at preload, where it costs nothing
; and needs no map; the CELL is chosen inside PCemGenerateOneMap, at the one
; moment that floor's blocks are known to be fresh and complete. No other
; stage needs this split because the other three are one map generated whole.
sStageEventHideoutFloor:: db
; The wild area's generic trainer (custom_functions/forest_generic_trainer.asm,
; GENERIC_TRAINER_ALL_AREAS_SPEC.md): one per area, on one floor. Rolled at the
; area's preload; his cell picked at his floor's first generation (the Forest:
; from the ball scan's dead ends, which PFBraidPass opens afterwards, so the saved
; maze cannot re-derive it). Picked once per area ($ff = not yet), so another
; floor's generation leaves it alone. Outside the deep floors' saved SRAM tail on
; purpose: that tail is shared by the cave, Forest and Facility
; (deep_floor_core.asm). Only one wild area is live at a time.
sWildGenericRow:: db               ; bits 0-3: the area pool's index + 1 (0 = none);
                                   ; bits 4-5: facing (0 down, 1 up, 2 left, 3 right)
sWildGenericCell:: db              ; packed cell, col | row << 4; $ff = not picked, $fe = none
sWildGenericFloor:: db             ; his floor ordinal (0 = floor 1; a deep floor 2 is 1)


; Procedural facility: 20x20 block map staged here at warp-in time. Same layout
; as cave/forest (600-byte stride buffer). Lives in its OWN SRAM section (not the
; bank-0 "Sprite Buffers" one) because cave+cemetery+forest already fill bank 0 -
; this floats into a bank with room (1-3). Regenerable, so ClearAllSRAMBanks
; wiping it is harmless (PFacPreload refills it next Pallet Town entry). Only one
; procedural system runs at a time. Unlike cave/forest, the base map is
; floor-filled (block 14) and the generator autotiles every wall cell, so no
; generic fill block survives inside the player area (border block 46 only ever
; appears in the map's border ring).
SECTION "Procedural Facility SRAM", SRAM, BANK[1]

sProcFacilityStagingBuffer:: ds 600 ; PFAC_BASE+(PFAC_SIZE-1)*PFAC_STRIDE+PFAC_SIZE = 595 used
sProcFacilityExitI:: db            ; 0-8: which cell along the exit edge is the exit
sProcFacilityExitEdge:: db         ; 0=N (default), 1=W, 2=E; zeroed every Pallet Town
                                   ; entry by PFacPreload, W/E debug-only
sProcFacilityBaked:: db            ; non-zero = buffer holds finished baked map
sProcFacilityBossSpecies:: db      ; wRoguePokemon1 saved at assigned-stage preload
sProcFacilityBossSprite:: db       ; SPRITE_* overworld category (PCGetBossOWSprite),
                                   ; patched into wSprite01 PICTUREID BEFORE InitMapSprites
sProcFacilityBallXY:: ds 8         ; Y0,X0,Y1,X1,Y2,X2,Y3,X3 in tile coords (block*2+4)
sProcFacilityBallItems:: ds 4      ; item ID per pokeball
sProcFacilityItemGot:: db          ; bits 0-3 unused (ball hide state is the toggle flags);
                                   ; bit 7 = fresh-entry objects shown for this stage
                                   ; (BIT_PFAC_OBJECTS_SHOWN, scripts/ProceduralFacility.asm)
sProcFacilitySignVariant:: db      ; 0=items text, 1=boss text; rolled once at Pallet
                                   ; Town entry (PFacPreload), stable for the run
sProcFacilityPalette:: db          ; 0=PowerPlant (PAL_ROUTE/green), 1=Mansion
                                   ; (PAL_CINNABAR/red); rolled at assigned-stage preload,
                                   ; read by SetPal_Overworld's FACILITY case (step 9)
  sProcFacilityEntryBattleCount:: db ; wBattleCount snapshot taken on first Facility
                                     ; warp-in; owns all four fake-ball species/levels
; Generation-time scratch — NEVER use wOverworldMap's border padding (same hazard
; as forest). Reused across non-concurrent generation phases. The room records
; (PFAC_ROOM_MAX x PFAC_ROOM_STRIDE, ASSERTed <= 81) live here too.
  sProcFacilityGenScratch:: ds 81    ; bytes 72-79 persist four fake-ball Y/X pairs

; REMOVED 2026-10-08: sProcFacilityRoomBuf (240 bytes, "redesign v2" packed
; room table). Dead: never referenced by any asm or tool, and measured
; untouched across 80 generated Facility layouts with a marker fill. It was
; the tail of this section and ran $BCA5-$BD94, through the X7 page reserved at
; the end of this file; deleting it ends the section at $BCA4.


; Four-entry rolling archive of champion parties for the final AI encounter.
; This is deliberately separate from sGameData and its all-or-nothing checksum:
; each record has its own checksum, so one interrupted write cannot invalidate
; the player's ordinary save or the other three archived teams.
SECTION "Final Team Archive SRAM", SRAM, BANK[1]

DEF FINAL_TEAM_ARCHIVE_CAPACITY EQU 4
DEF FINAL_TEAM_PARTY_SIZE EQU 404
DEF FINAL_TEAM_RECORD_SIZE EQU FINAL_TEAM_PARTY_SIZE + 2
DEF FINAL_TEAM_ARCHIVE_HEADER_SIZE EQU 11

sFinalTeamArchive::
sFinalTeamArchiveMagic:: ds 2
sFinalTeamArchiveVersion:: db
sFinalTeamArchiveCount:: db
sFinalTeamArchiveNextIndex:: db
sFinalTeamArchiveLatestIndex:: db
sFinalTeamArchiveRecordChecksums:: ds FINAL_TEAM_ARCHIVE_CAPACITY
sFinalTeamArchiveHeaderChecksum:: db
sFinalTeamArchiveRecords:: ds FINAL_TEAM_ARCHIVE_CAPACITY * FINAL_TEAM_RECORD_SIZE
sFinalTeamArchiveEnd::
ASSERT FINAL_TEAM_RECORD_SIZE == 406
ASSERT sFinalTeamArchiveEnd - sFinalTeamArchive == 1635


SECTION "Save Data", SRAM

; Phase 7d: the stage-event theft record. What a villain took off the player,
; held until it is either won back or the player leaves the wild area.
;
; NOT part of sGameData, on purpose: the record is meant to die with the visit,
; so it must not participate in save/load or the checksum. Carved from the
; padding well below, the same one every previous feature has drawn from.
;
; ⚠ This is SRAM BANK 1 ("Save Data"), while every other stage-event field
; (sStageEventHideout*, sStageEventSprite*) is in bank 0 ("Sprite Buffers").
; Anything touching both must re-select rRAMB between them - measured from the
; map file, not assumed, because the plan had this well in bank 0.
;
; THE FORM NEEDS NO FIELD HERE. A mon's form index lives in MON_CATCH_RATE
; bits 5-6 (FORM_MASK), inside the box struct, alongside the fusion, shiny and
; ghost bits. So a flat copy of the struct carries the form - and the shiny
; flag, and everything else - at full fidelity for free. The plan budgeted a
; separate form byte and a wSpawnForm read; both are unnecessary, and the
; wSpawnForm read would have been actively wrong, since wSpawnForm describes
; the mon most recently CREATED, not the one being copied.
sStolenRecord::
sStolenKind::     db  ; STOLEN_NOTHING / STOLEN_MON / STOLEN_ITEM; also the
                      ; validity tag, since fresh $ff matches no valid kind
sStolenItem::     db  ; item id, when kind = STOLEN_ITEM (7d.2)
sStolenBoxMon::   ds BOXMON_STRUCT_LENGTH ; 33: species, level, moves, PP, DVs,
                                          ; stat exp, OT ID, and the catch-rate
                                          ; byte carrying form/fusion/shiny
sStolenNickname:: ds NAME_LENGTH
sStolenOTName::   ds NAME_LENGTH
sStolenRecordEnd::
ASSERT sStolenRecordEnd - sStolenRecord == 57

	ds $40 - (sStolenRecordEnd - sStolenRecord) ; the 7 bytes up to the save header's fixed address

; Save header (constants/save_constants.asm): "RRSG", SAVE_SCHEMA_ID, its
; complement. Every Save* routine in engine/menus/save.asm rewrites it and
; TryLoadSaveFile checks it before reading anything else. Its address is part
; of the save format, read by the patch page's save converter, so it is pinned
; and asserted: carved from the padding below, nothing else moved. Erasing the
; save (ClearAllSRAMBanks, $ff) leaves no valid header.
sSaveHeader::
sSaveHeaderMagic::           ds 4
sSaveHeaderSchemaID::        dw
sSaveHeaderSchemaIDInverse:: dw
sSaveHeaderEnd::
ASSERT sSaveHeader == $a040 && BANK(sSaveHeader) == 1, "the save header must stay at SRAM bank 1 $a040"
ASSERT sSaveHeaderEnd - sSaveHeader == SAVE_HEADER_SIZE

	ds $3b7 - 7 - SAVE_HEADER_SIZE
	        ; was $3b7; 15 bytes carved for the save header above (7 of them alignment).
	        ; was $3bb; 4 bytes carved for sRoomOwnedExt below (room dolls 12-47).
	        ; was $3f4; 57 bytes carved for sStolenRecord above (Phase 7d).
	        ; was $591; 112 bytes carved for sFusionDiagBuf below, 4 bytes carved for sKeyItemTiers below,
	        ; 1 byte sElementBoyType + 2 sElementBoyCartridges + 34 sTurnRewindBuf (Key Item Effects),
	        ; 14 bytes carved for sRoomFurniture/sRoomDecorSlots/sRoomOwned below (Room Decoration System),
	        ; 77 bytes carved for the debug-only FIGHT 2 injected-team fixture below,
	        ; 1 byte sRogueSpeciesGroupsEnabled (species groups)

; Room decoration owned bits 32-63 (sRoomOwned holds 0-31). Taken from the pad
; directly above rather than appended to sRoomOwned, so no other SRAM field
; moves. Not adjacent to the other room fields: RoomClearState clears it
; separately, and RoomOwnedByteAddr maps owned byte indices 4-7 here.
sRoomOwnedExt:: ds 4

; FIGHT 2 deterministic scenario fixture. The harness writes this only for a
; debug ROM; release code never reads it. Keeping it outside sGameData means it
; does not alter the save checksum or shift any existing saved field.
; Header: magic, player count, enemy count, OPP_* trainer id, AI tier+1.
; Then 12 fixed entries: species, level, move1, move2, move3, move4.
sDebugFight2Spec::
sDebugFight2SpecMagic:: db
sDebugFight2PlayerCount:: db
sDebugFight2EnemyCount:: db
sDebugFight2TrainerClass:: db
sDebugFight2AITier:: db
sDebugFight2Mons:: ds 12 * 6
sDebugFight2SpecEnd::
ASSERT sDebugFight2SpecEnd - sDebugFight2Spec == 77

; Diagonal tile save buffer for sprite fusion.
; Holds the 7 diagonal tiles (col==row) from species_a's 2bpp interleaved
; output (sSpriteBuffer1+2), saved before species_b overwrites them.
; 7 tiles * 16 bytes = 112 bytes.
sFusionDiagBuf:: ds 112

; TM/HM ownership bitfield for the roguelike run.
; Bit N = owned: bits 0-49 = TM01-TM50, bits 50-54 = HM01-HM05.
; Cleared at run reset. Saved across power cycles.
sTMBitfield:: ds 7

; Key items pocket.
; sKeyItemsBitfield: paired own+active bits for each key item.
;   Bit 0 = LEFTOVERS owned, bit 1 = LEFTOVERS active (in bag)
;   Bit 2 = PP_TONIC owned,  bit 3 = PP_TONIC active
;   Bit 4 = KO_DEFIANCE owned, bit 5 = KO_DEFIANCE active
;   Bit 6 = EXP_ALL owned,  bit 7 = EXP_ALL active
; Active = item is in the bag and usable. Max 3 active at once.
; GiveItem auto-activates if slots available; PC WITHDRAW/DEPOSIT for manual swap.
sKeyItemsBitfield:: ds 4    ; only byte 0 is used; extra bytes cost nothing

; Key item upgrade tiers: 2 bits per item, 16 items, tier 0-3.
; Same bit ordering as sKeyItemsBitfield (item N -> bits 2N, 2N+1).
; SRAM so upgrades persist across runs and blackouts.
; MUST stay immediately after sKeyItemsBitfield: ClearKeyItemsBitfield
; (custom_functions/key_item_pocket.asm) zeroes both as one 8-byte run on new
; game. Separating them would leave tiers holding stale SRAM, which reads as
; "already maxed" and hides items from the Credit Exchange upgrade vendor.
sKeyItemTiers:: ds 4

; Room Decoration System (SilphCoDorm) — persistent room-customization state.
; Cross-run persistent like the key-item fields above, not part of the save
; checksum (sGameData). All-zero is a valid default: default furniture,
; nothing placed, nothing owned.
sRoomFurniture:: ds 2 ; b0: bits0-3 TOP(0-9), bits4-6 MIDDLE(0-5), bit7 BOTTOM not default
                      ; b1: bit0 PC(0-1), bit1 BOTTOM is the STATUE (else POTTED PLANT), bits2-7 free
sRoomDecorSlots:: ds 8 ; slot 0-7: 0 = empty, 1-47 = decoration id
sRoomOwned:: ds 4 ; bits 0-7 TOP options 1-8, bit 8 LONG DESK, bits 9-12 MIDDLE
                  ; options 1-4, bit 13 POTTED PLANT, bits 14-24 decorations 1-11,
                  ; bit 25 TOP option 9, bit 26 MIDDLE option 5 (appended, not renumbered),
                  ; bits 27-31 decorations 12-16; 17-45 continue in sRoomOwnedExt,
                  ; bit 61 STATUE (BOTTOM option 2), 62-63 decorations 46-47: all 64 used

; ELEMENT BOY's chosen type (see KEY_ITEM_EFFECTS_PLAN_PC.md). $FF = not yet
; chosen. SRAM so the choice survives run reset and blackout, like key-item
; ownership. The ELEMENT BOY's tier needs no separate storage - it is key item
; index 14 in sKeyItemTiers above.
sElementBoyType:: db

; ELEMENT BOY cartridges the player has unlocked: 1 bit per selectable type,
; indexed by position in ElementBoyTypeList (custom_functions/element_boy.asm),
; so 15 bits in 2 bytes. Gym leaders, the Elite Four and the Champion each
; grant their signature type's cartridge on defeat; the player equips one at
; the PC. SRAM because cartridges persist across runs and blackouts, exactly
; like key-item ownership - accumulating them over several runs is the point.
sElementBoyCartridges:: ds 2

; Species-group toggles (Johto / Kanto Time Warp). One bit per group, using the
; BIT_GROUP_* positions from constants/rogue_species_groups.asm. Bit 0 (Kanto)
; is unused - Kanto is always in the pool and cannot be toggled off.
;
; This is the ENABLED state only. Whether a group is UNLOCKED is derived from
; the persistent activation events at read time (see RogueGetActiveGroupMask),
; so a toggle set here for a group the player has not earned yet is simply
; ignored. Exception: high bits matching GROUP_OVERRIDE_TAG select CHEAT's
; active low bits directly, without changing permanent story events. An exact
; GROUP_OVERRIDE_MASK match keeps legacy $ff on the ordinary unlock path.
;
; SRAM, outside sGameData, because the toggles are meant to persist across runs
; and blackouts exactly like sElementBoyCartridges above. MUST stay adjacent to
; sElementBoyCartridges: ClearKeyItemsBitfield (custom_functions/key_item_pocket.asm)
; zeroes it there on a new game. SRAM powers up as $ff and ClearAllSRAMBanks
; FILLS $ff, so an explicit clear is mandatory, not defensive.
sRogueSpeciesGroupsEnabled:: db

; TURN REWIND snapshot: the active player mon's HP/PP/status/stat-mods/battle
; status only (not a full battle-state snapshot - see
; KEY_ITEM_EFFECTS_PLAN_PC.md §5 for why the reduced scope is sound).
; Written once per turn on move commit; a single buffer is sufficient because
; restoring only ever undoes the most recent turn. Byte 0 doubles as the
; "no snapshot yet this battle" sentinel ($ff).
sTurnRewindBuf:: ds 34

sGameData::
sPlayerName::  ds NAME_LENGTH
sMainData::    ds wMainDataEnd - wMainDataStart
sSpriteData::  ds wSpriteDataEnd - wSpriteDataStart
sPartyData::   ds wPartyDataEnd - wPartyDataStart
sCurBoxData::  ds wBoxDataEnd - wBoxDataStart
sTileAnimations:: db
; current map id - hCurMap lives in HRAM (not in the saved wMainData block), so
; it must be saved/restored explicitly like hTileAnimations above, or Continue
; loads with hCurMap=0 and InitOutsideMapSprites loads the wrong sprite set
sCurMap:: db
sGameDataEnd::
sMainDataCheckSum:: db


; The PC boxes will not fit into one SRAM bank,
; so they use multiple SECTIONs
DEF box_n = 0
MACRO boxes
	REPT \1
		DEF box_n += 1
	sBox{d:box_n}:: ds wBoxDataEnd - wBoxDataStart
	ENDR
ENDM

; Ironman fallen log: every mon Ironman released this run, stored whole (party
; struct, then OT name, then nickname) so a future revival can restore it
; exactly. wFallenCount (WRAM, saved) says how many entries are valid; the rest
; is garbage by definition. Outside the box checksums and sGameData. Cleared at
; new game and at every run end (FallenLogClear). Bank 2 shares with "Saved
; Boxes 1". Capacity is 10, not 12, since 2026-10-08: at 12 x 66 bytes the
; log ran $BA53-$BD6A, into the X7 page reserved at the end of this file, and
; neither bank 2 nor bank 3 has 792 contiguous bytes below that page (685).
; Nothing reads the log yet, so the cut is invisible in play.
SECTION "Fallen Log SRAM", SRAM, BANK[2]

sFallenLog:: ds FALLEN_LOG_CAPACITY * FALLEN_ENTRY_SIZE
sFallenLogEnd::

; Reward offer DVs (custom_functions/reward_offer_info.asm): a fixed DV pair per
; offer slot (wRoguePokemon1-3), rolled lazily and keyed by the species in
; sRogueOfferDVTag, so the INFO preview and the given mon agree. Outside
; sGameData and its checksum on purpose: any stale value is still a valid DV
; pair, and a reset-without-saving must NOT re-roll them. Cleared at new game.
SECTION "Reward Offer DVs SRAM", SRAM, BANK[2]

sRogueOfferDVs:: ds 3 * 2   ; MON_DVS layout per slot: Atk/Def, Spd/Spc
sRogueOfferDVTag:: ds 3     ; species each slot's DVs were rolled for
sRogueOfferShiny:: ds 3     ; each slot's shiny roll (shiny_rolls.asm), rolled with its DVs
sRogueOfferDVsEnd::

SECTION "Saved Boxes 1", SRAM

; sBox1 - sBox6
	boxes 6
sBank2AllBoxesChecksum:: db
sBank2IndividualBoxChecksums:: ds 6

SECTION "Saved Boxes 2", SRAM

; sBox7 - sBox12
	boxes 6
sBank3AllBoxesChecksum:: db
sBank3IndividualBoxChecksums:: ds 6

; All 12 boxes fit within 2 SRAM banks
	ASSERT box_n == NUM_BOXES, \
		"boxes: Expected {d:NUM_BOXES} total boxes, got {d:box_n}"

ENDSECTION


; ============================================================================
; EVERDRIVE X7 RESERVED PAGE: $BD00-$BDFF in EVERY SRAM bank. Keep it empty.
;
; Measured on hardware 2026-10-08 (PFOREST_X7_INVESTIGATION.md, FOLLOWUPS #58):
; once the EverDrive GB X7's in-game menu is OPENED (no save state needs to be
; taken or loaded), reads of $BD00-$BDFF return the cartridge's own data
; (starting 01 00 40 3E) instead of our SRAM, in all four banks, with the bank
; select ignored, until power-off. Re-asserting RAMG/RAMB, or an RTC-select
; "kick", does not clear it. The real SRAM underneath is untouched (a power
; cycle reads it back intact), and no other page changes (whole-SRAM page sums:
; exactly 0:BD 1:BD 2:BD 3:BD). Anything stored in this page therefore reads
; back as garbage for the rest of a session in which the menu was used. The
; first symptom was the procedural forest refilling with junk after a battle.
;
; layout.link places these four empty sections at `org $bd00` in banks 0-3, so
; the linker refuses to build if anything grows into the page. Do NOT put data
; here, even "scratch": writes made while the menu's overlay is active are
; unmeasured and may not reach the real SRAM.
; ============================================================================
SECTION "X7 Menu Page 0", SRAM, BANK[0]
	ds $100
SECTION "X7 Menu Page 1", SRAM, BANK[1]
	ds $100
SECTION "X7 Menu Page 2", SRAM, BANK[2]
	ds $100
SECTION "X7 Menu Page 3", SRAM, BANK[3]
	ds $100

; The forest's baked map, moved here from "Sprite Buffers" for the page above.
; COMPACT: 20 rows of 20 blocks, no stride padding (the bake and the fast blit
; in PFinalizeForest skip wOverworldMap's border on the WRAM side only). The old
; 600-byte stride copy's other 200 bytes were never written. Placed by
; layout.link right after "X7 Menu Page 0", at $BE00.
SECTION "Procedural Forest Staging", SRAM, BANK[0]
sProcForestStagingBuffer:: ds 20 * 20
