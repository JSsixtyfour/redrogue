; Battery-save identification (Red Rogue Files/SAVE_COMPATIBILITY_PLAN.md).
;
; Every save writes an 8-byte header at SRAM bank 1 $a040 (sSaveHeader in
; ram/sram.asm): the ASCII magic "RRSG", SAVE_SCHEMA_ID little-endian, then its
; 16-bit complement. Continue reads the header before any saved block; a save
; whose header is missing or names another schema is refused with a message
; pointing at the patch page's converter, and left untouched.
; Writers hold the first magic byte at SAVE_HEADER_WRITING until payload and
; checksum publication finish. An interrupted current header is refused as
; damaged data, without conversion. Completed schema-16 headers are unchanged.
;
; SAVE_SCHEMA_ID names the save LAYOUT AND MEANING, not the release. Bump it
; whenever a stored field moves, resizes, appears or disappears, or a stored
; value changes meaning (an ID renumbered, a flag reused) even if no byte
; moves. `make save_schema` fails when the layout changes without a bump, and
; each bump needs a migration in the patch page's converter
; (SAVE_COMPATIBILITY_RUNBOOK.md). Schema 1 is the 2026-10-01 74f82c1b
; layout plus this header; that build's untagged saves convert by tagging.
; Schema 2 (2026-10-03): the three item count arrays grew to their *_SLOTS
; sizes (21/15/4 -> 24/24/8), shifting the rest of the main data block.
; Schema 3 (2026-10-03): the legacy bag's 8 bytes (wNumBagItems, wBagItems,
; wNumBagKeyItems) and the vanilla PC item box (wNumBoxItems, wBoxItems, 102
; bytes) were deleted, shifting the rest of the main data block down.
; Schema 4 (2026-10-06): new SRAM bank 2 section "Reward Offer DVs SRAM"
; (sRogueOfferDVs, sRogueOfferDVTag, 9 bytes) after the fallen log. Nothing
; moved; old saves get it zeroed, as a new game does.
; Schema 5 (2026-10-07): wPlayerStarterForm, 1 byte carved from the ds 2 pad
; after wFossilMon in the main data block. Nothing moved; old saves get it
; zeroed (the base form), as a new game does.
; Schema 6 (2026-10-08): SRAM $BD00-$BDFF reserved in every bank (the EverDrive
; X7 menu covers it; see the end of ram/sram.asm). The forest's baked map left
; "Sprite Buffers" for its own section at $BE00 and became compact (600 -> 400
; bytes), so the bank-0 tail after it moved down 600 bytes; the dead
; sProcFacilityRoomBuf was deleted; the Ironman fallen log shrank 12 -> 10
; entries and the reward offer DVs moved down after it. Old saves: fields
; copied by label, the forest map repacked, the log trimmed and wFallenCount
; clamped (migration x7MenuPageReserved).

; Schema 7 (2026-10-09): wGymChoice (the gym-next lobby's latched pair of gyms,
; player feedback #1) took the saved `ds 1` after wCreditsEarnedThisRun, the
; byte wExpAllLevel left in 2026-09. Nothing moved; old saves get it zeroed
; (nothing latched, so the next gym-next lobby rolls a pair), migration
; gymChoiceAdded.

; Schema 8 (2026-10-11): wDayCareDepositBattleCount / wDayCareDepositBattleCount2
; left unsaved union scratch (where the two were one shared byte, so depositing
; at either daycare reset the other's growth clock) for the saved pad after
; wCurMapScript. Nothing moved; old saves get both set to their wBattleCount,
; migration dayCareDepositCountsSaved.

; Schema 9: append the complete 57-byte theft holder snapshot to Main Data.
; Existing Main Data offsets stay fixed; subsequent bank-1 save blocks move.
; Migration stolenSaveSnapshotAdded copies the old raw holder into the new
; snapshot and shifts the subsequent save blocks by their schema labels.
; Schema 10: append the dedicated 16-byte rental contract and latched offer.
; Older saves have no rental; rentalRecordAdded initializes it to zero.
; Schema 11 (2026-10-13): wroguenpctradeform (the form of the random trade's
; offered mon, which the lobby/rest-house trader used to drop) took the first
; byte of the saved pad after wOptions3. Nothing moved; old saves get it zeroed
; (form 0, the plain species, as an offer rolled before this change would have
; delivered), migration tradeFormAdded.
; Schema 12: free-only direct-loss recovery record, initialized invalid by
; lossRecoveryAdded. Existing payload and companion addresses do not move.
; Schema 13: per-run clock and top five Champion times in existing saved pads.
; No existing field moves. Legacy runs have no known start time and stay idle.
; Schema 14 (2026-10-28): wEndlessDepth and wEndlessFlags took the last two
; bytes of the saved pad after wroguenpctradeform. Nothing moved; old saves get
; both zeroed (an ordinary run, no continuation pending), migration
; endlessAdded. Eligibility needs no conversion: EVENT_AI_DEFEATED is ZONE 0.
; Schema 15 (2026-10-28, Crystal audio port): the follower block in the main data
; block keeps its 19 live bytes but drops 100 unused padding bytes (ds 128 - 19 ->
; ds 28 - 19), so every saved main-data field after wFollowerDataEnd moves down 100
; bytes. Meanings are unchanged; migration followerPadTrimmed copies them by label.
; The loss-recovery record is repacked to match and cleared on conversion.
; Schema 16 (2026-10-30): the eight Johto gym-guide toggles were removed (the
; guides no longer hide), so TOGGLE_SILPH_CO_B1F_SCIENTIST through
; TOGGLE_CAVESUB_BALL moved down 8 ($F5-$FF -> $ED-$F7). No field moved;
; migration flagsRenumbered translates the toggle bits by name.
; Schema 18 (2026-11-03, Pokedex forms): wPokedexFormOwned/Seen (7 B each) are
; inserted after wPokedexSeen and 15 B of dead vanilla padding before
; wGameProgressFlags is removed, so main-data fields between them move by
; varying amounts and everything after moves down 1. Meanings unchanged;
; migration dexFormsAdded copies by label, recovers exact forms from held
; party/box/daycare mons, and clears the loss-recovery record.
; Schema 19 (2026-11-04, PC Records): wFurthestRunsFirst/Last and
; wSpecialCollected take three saved pads. Nothing moves. Migration recordsAdded
; zero-fills them, credits held special forms, and clears the loss-recovery
; record. Also absorbs NUM_SPRITES $73 -> $79 (six sprites appended, no id moved).
; Schema 20 (2026-11-14): no field moves. ROUTE_17 left the event generator's
; live maps (retired stage, FOLLOWUPS #98) and the regeneration renumbered the
; events; flagsRenumbered translates them by name. wStatusFlags4 bit 1, vanilla's
; write-only BIT_UNKNOWN_4_1 (set by every trainer battle, never cleared), is now
; BIT_LOBBY_HEAL_HANDLED, a once-per-visit latch; lobbyHealLatchCleared clears it
; so a save made in the lobby still gets the exit-door heal warning.
; Schema 21 (2026-11-14, run challenges): wRunChallenges, wChallengeBadges/Hi/2,
; wBestHeat and wRunChallengeBroken take seven saved pads (the ds 1 after
; wPlayerStarterForm, the four between the status flags, the ds 2 after
; wCardKeyDoorX). Nothing moves. Migration runChallengesAdded zeroes them,
; marks the run in progress as having broken every badge condition (its start
; was never seen), and clears the loss-recovery record.
; Schema 22 (2026-11-18, cave deep floor): no field moves. wRogueFlagsBitfield2
; bit 7, BIT_ROGUE_PREDICT_BADGES (never set since 2026-10-09 but never cleared
; either, so a save from a run before then can still hold it), is now
; BIT_ROGUE_DEEP_FLOOR. Migration deepFloorBitCleared clears it, so an old save
; made inside the procedural cave loads on floor 1 rather than floor 2.
; Schema 23 (2026-11-19, Bridge records): wBridgeSelectedEffects grew from two
; [owner, effect] records to four (Owner3/Effect3/Owner4/Effect4 inserted after
; Effect2, so the array stays contiguous). Every later saved field moved up 4.
; Migration bridgeRecordsAdded copies the fields by label and zeroes the two new
; records (empty, as a new game has them).
; Schema 24 (2026-11-19, the Forest's generic route trainer): a new event,
; EVENT_BEAT_FOREST_GENERIC_TRAINER, renumbered the events after it (migration
; flagsRenumbered translates them by name), and two new bank-0 SRAM bytes,
; sForestGenericRow/Cell. Migration forestGenericAdded writes "no trainer" into
; them, so an old save made inside a Forest has none until the next Forest.
; Schema 25 (2026-11-20): the generic route trainer in every wild area
; (GENERIC_TRAINER_ALL_AREAS_SPEC.md). sForestGenericRow/Cell renamed
; sWildGenericRow/Cell (same addresses) and sWildGenericFloor appended from free
; space; the defeat flags moved out of the event table into wWildGenericBeaten (a
; main-data pad byte), so EVENT_BEAT_FOREST_GENERIC_TRAINER was retired and the
; events after it renumbered (flagsRenumbered). Migration wildGenericAdded writes
; "no trainer" and an unbeaten byte, so an old save in a wild area has none until
; the next area's preload.
; Schema 26 (2026-11-25): sRogueOfferShiny, 3 bytes appended to "Reward Offer DVs
; SRAM" (bank 2); only the section's end label moves. Migration
; rogueOfferShinyAdded writes $ff (never shiny), so an offer rolled before this
; keeps its DVs and stays as it was shown. The ELEMENT BOY's identifiers took its
; new name (FOLLOWUPS #108): labels and events renamed, no value or address
; changed, and the step knows the two renamed SRAM labels.
; Schema 27 (2026-11-27): the JOEY run challenge. wRunChallengesExt (run
; challenges 16-23) took the follower reservation's last spare saved byte, after
; wWildGenericBeaten; nothing moved. wChallengeBadges2 bit 5 now means the JOEY
; badge (never set before). Migration joeyChallengeAdded writes both as a new game
; does: no challenge on, no badge.
; Schema 28 (2026-12-15): Red and Green mini-bosses. wMiniBossCount is packed:
; bits 0-1 still the count, bits 2-6 which bosses were beaten this circuit, bit 7
; the offered type's extension (all were 0 before, the count never passed 2).
; Nothing moved. Migration miniBossHistoryAdded keeps the count and clears the
; rest: an old save cannot say whom it beat, so that boss may return once.
; Schema 29 (2026-12-20): Cynthia. STAGE_EVENT_CYNTHIA takes stage-event type 6
; (NUM_STAGE_EVENT_TYPES and STAGE_EVENT_MAX_ROLLABLE 5 -> 6) and the trainer
; classes CYNTHIA/CYNTHIA_CHAMPION are appended ($45/$46, NUM_TRAINERS $44 -> $46).
; Nothing moved and no existing value changed. Type 6 was last stored by the
; 2026-10-13 Money Match Gambler build; migration cynthiaAdded clears a saved
; wStageEvent of type 6 to none so such a save never wakes up with Cynthia.
; Schema 30 (2026-12-24): Pokedex order. Gen 2 species run in National Dex
; order, with 193-194 reserved for Espeon and Umbreon (forms), and the later
; evolutions follow Celebi in National Dex order (241-254). The base
; wPokedexOwned/Seen bits are indexed by Pokedex number, so migration
; dexOrderChanged moves them. No field moved.
; Schema 31 (2026-12-28): the Dorm's dolls run in Pokedex order, so the decoration
; ids in sRoomDecorSlots were renumbered. Migration decorationsReordered moves each
; placed doll to its new id. Owned bits kept their places and no field moved.
DEF SAVE_SCHEMA_ID EQU 31

DEF SAVE_HEADER_SIZE EQU 8
; Transient invalid magic while a writer owns the save. Completed headers and
; the stored layout are unchanged; old ROMs also reject this non-"RRSG" magic.
DEF SAVE_HEADER_WRITING EQU $ad
; "RRSG" as raw ASCII, not through the game's text charmap.
DEF SAVE_HEADER_MAGIC_0 EQU $52 ; R
DEF SAVE_HEADER_MAGIC_1 EQU $52 ; R
DEF SAVE_HEADER_MAGIC_2 EQU $53 ; S
DEF SAVE_HEADER_MAGIC_3 EQU $47 ; G
