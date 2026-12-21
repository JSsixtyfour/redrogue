; custom_functions/stage_events.asm
;
; Procedural stage-event support that is reached ONLY by farcall, split out of
; custom_functions/wild_area_selection.asm into its own section.
;
; WHY THE SPLIT (2026-09-17). Adding TM theft overflowed the "rogue" section by
; 122 bytes in the debug build: `Section "rogue" grew too big (max size =
; 0x4000 bytes, reached 0x407A)`. The theft itself CANNOT leave that section -
; it reads RecoveryItemTable / StatItemTable / ValuableItemTable and calls
; RemovePocketItem and RemoveTMHM, all of which live there, and a raw `ld hl,
; <table>` across banks reads whatever happens to be mapped. So the routines
; that have NO same-bank dependency moved out instead.
;
; Everything here is entered by farcall from another bank already, so nothing
; about the call convention changed. `predef ShowObject` is bank-safe: Predef
; saves hLoadedROMBank and restores it before returning (home/predef.asm).
;
; CONTRACT for adding to this file: only routines with no same-bank reference.
; Anything that reads a table or plain-calls a helper in "rogue" belongs beside
; it, not here.

; PINNED REACTIVELY to $3A. Left floating, rgblink's first fit dropped this
; 188-byte section into bank $03 - one of the tightest banks in the ROM - and
; took it from 73 free bytes down to 59. That is the documented first-fit
; pressure hazard (project_romx_firstfit_bank_pressure): the linker backfills
; the smallest hole it can, so an unpinned section gravitates to exactly the
; bank that can least afford it. $3A had ~9 KB free and holds nothing this
; touches, and everything here is farcall-only, so the bank choice is free.
SECTION "Stage Events", ROMX, BANK[$3A]

; Zeroes the theft record's tag. Called at the top of every theft and from the
; lobby-time reset, so a record can never outlive the visit that created it.
; A Bridge effect the villain is still holding ends with it. A successful give-back
; has already moved its effect to the mon's new slot, so its call finds nothing.
; Clobbers a.
StageEventClearStolenRecord::
	push hl
	push bc
	ld hl, wBridgeSelectedEffects
	ld b, BRIDGE_SELECTED_RECORD_COUNT
.nextEffect
	ld a, [hl]
	cp BRIDGE_SELECTED_OWNER_STOLEN
	jr nz, .keepEffect
	xor a
	ld [hli], a
	ld [hld], a
.keepEffect
	inc hl
	inc hl
	dec b
	jr nz, .nextEffect
	pop bc
	pop hl
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	xor a
	ld [sStolenKind], a
	ld [sStolenItem], a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

StageEventStageSprites::
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld [sStageEventSprite6], a      ; a is still 0: default both slots to unused
	ld [sStageEventSprite7], a
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	ret z                           ; STAGE_EVENT_NONE - leave both at 0
	; No hideout means the generator found nowhere for the villain to go after
	; the theft, so the event must not manifest AT ALL - appearing and then
	; having nowhere to vanish to would be worse than not appearing. Gating it
	; here, on the sprite bytes, makes that one decision rather than one per
	; consumer: every later stage of the lifecycle already treats a zero sprite
	; as "this slot does not exist".
	ld a, [sStageEventHideoutX]
	cp STAGE_EVENT_NO_HIDEOUT
	jr nz, .haveSomewhereToHide
	; The CEMETERY resolves its hideout later than the other three. Its floors
	; generate lazily, so at preload - which is when this routine runs - only
	; the FLOOR has been rolled and the cell on it does not exist yet. A
	; pending floor answers this question just as well as a resolved cell, and
	; checking it here keeps "an event with nowhere to hide must not manifest"
	; ONE rule rather than giving the cemetery its own copy of this routine.
	;
	; The floor byte is cemetery-only, so it is cleared back to the sentinel by
	; StageEventClearStagedSprites at every lobby selection. Without that
	; clear a cave with no hideout could pass this gate on a floor left behind
	; by an earlier cemetery run.
	ld a, [sStageEventHideoutFloor]
	cp STAGE_EVENT_NO_HIDEOUT
	ret z
.haveSomewhereToHide
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	dec a                           ; type is 1-based; table row is 0-based
	add a                           ; 2 bytes per row
	ld c, a
	ld b, 0
	ld hl, StageEventSpriteTable
	add hl, bc
	ld a, [hli]
	ld [sStageEventSprite6], a
	ld a, [hl]
	ld [sStageEventSprite7], a
	ret

; One row per STAGE_EVENT_* type, starting at type 1: the sprite for NPC object
; slot 6, then for slot 7. 0 = this event does not use that slot.
;
; Jessie and James are the only pair among the villains, so every other villain
; row leaves slot 7 empty; STAGE_EVENT_BOTH_GOOD is the good-NPC pair. All five
; sprites are 12-tile walking sprites that already exist with .png/.2bpp in the
; tree, and procedural maps are indoor, so the outdoor sprite-set bound that
; restricts which SPRITE_* a route may use does not apply to any of them.

StageEventSpriteTable:
	db SPRITE_JESSIE,        SPRITE_JAMES         ; STAGE_EVENT_JESSIE_JAMES
	db SPRITE_YOUNGSTER,     0                    ; STAGE_EVENT_PSYCHIC
	db SPRITE_SUPER_NERD,    0                    ; STAGE_EVENT_BURGLAR
	db SPRITE_NURSE,         0                    ; STAGE_EVENT_JOY
	db SPRITE_OFFICER_JENNY, 0                    ; STAGE_EVENT_JENNY
	db SPRITE_CYNTHIA,       0                    ; STAGE_EVENT_CYNTHIA
	ASSERT NUM_STAGE_EVENT_TYPES == 6, "StageEventSpriteTable needs a row per type"

; ============================================================
; StageEventShowCaveNpcs  (Phase 7b)
; Reveals whichever of the cave's two stage-event NPC objects this event
; actually uses. Both default to OFF in ToggleableObjectStates, because the
; common case - a cave with no event - should show neither.
;
; The staged SPRITE byte is the single source of truth for "is this slot in
; use". Re-deriving it from wStageEvent's type here would be a second copy of
; the same decision, free to drift out of step with StageEventStageSprites;
; reading the byte that routine published cannot drift.
;
; Farcalled from ProceduralCave1_Script's EVENT_ENTER_ROOM setup. Reaching
; ShowObject from ROMX is safe: Predef (home/predef.asm) saves hLoadedROMBank
; on entry and restores it before returning.
; Clobbers a/bc/de/hl.
; ============================================================
; ============================================================
; StageEventApplyTrainers  (Phase 7e, team number dynamic since 7f)
; Patches the OPP class and team number of the two NPC object slots from the
; rolled event type, the same mechanism MiniBossApplyStageTrainer uses for a
; mini-boss: wMapSpriteExtraData + (slot-1)*2, two bytes, class then set.
;
; EngageMapTrainer reads that pair fresh at engage time and copies the class
; into wCurOpponent and the set into wTrainerNo, so patching once per map load
; is sufficient and nothing needs to re-run per battle.
;
; The object list's declared class is a placeholder; what it has to get right
; at build time is the TRAINER flag, which comes from declaring the object
; with eight arguments rather than seven.
;
; Called from the cave's finalize, beside the sprite placement. No-ops when no
; event is armed - the objects are invisible and PICTUREID-zeroed then, so the
; stale class in wMapSpriteExtraData is unreachable.
;
; The team number (wTrainerNo) is the SAME round-tier for both slots, computed
; once by StageEventRoundTier rather than read from the table - this is what
; makes the rolled team scale with the round instead of pinning to team 1
; forever. Class differs per slot only for STAGE_EVENT_BOTH_GOOD (Joy in the
; base slot, Jenny in the next one); every other row uses the same class for
; both, which for Jessie & James is exactly the point - talking to either
; starts the identical battle, so the pair reads as one encounter.
;
; INPUT: d = this map's base NPC object slot (6 for Cave/Forest, 10 for
; Facility - Cemetery has no pair and does not call this). The base slot's
; pair gets the table's two class bytes; the base+1 slot is contiguous with
; it in wMapSpriteExtraData, so no second input is needed. Survives the
; StageEventRoundTier call (that routine only touches a/b) and the table
; walk (which uses bc for the row offset, not d/e).
; Clobbers a/bc/hl. Preserves e only incidentally (not a caller contract).
; ============================================================
StageEventApplyTrainers::
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	ret z
	push af
	call StageEventRoundTier      ; a = wTrainerNo (1-9); d (base slot) survives
	ld e, a                       ; e = team number, shared by both slots
	pop af
	dec a                         ; 1-based type -> 0-based row
	add a                         ; 2 bytes per row
	ld c, a
	ld b, 0
	ld hl, StageEventTrainerTable
	add hl, bc
	ld a, [hli]
	ld c, a                       ; c = base slot's class
	ld a, [hl]
	ld b, a                       ; b = base+1 slot's class (0 = unused, harmless)

	push bc
	ld a, d
	dec a
	add a
	ld l, a
	ld h, 0
	ld bc, wMapSpriteExtraData
	add hl, bc                    ; hl -> base slot's (class, team) pair
	pop bc
	ld a, c
	ld [hli], a
	ld a, e
	ld [hli], a                   ; hl now -> base+1 slot's pair
	ld a, b
	ld [hli], a
	ld a, e
	ld [hl], a
	; Joy's sheet contains healing poses, not directional walking frames.
	; Reassert her standard standing frame on entry and battle return. Keep
	; her logical facing consistent with the fixed DOWN movement constraint.
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	cp STAGE_EVENT_JOY
	ret nz
	ld a, d
	swap a
	add SPRITESTATEDATA1_INTRAANIMFRAMECOUNTER
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	xor a
	ld [hli], a                    ; intra-animation counter
	ld [hli], a                    ; animation frame
	ASSERT SPRITE_FACING_DOWN == 0
	ld [hl], a                     ; facing DOWN selects the standing pose
	ld a, d
	dec a
	add a
	ld l, a
	ld h, 0
	ld bc, wMapSpriteData
	add hl, bc
	ld [hl], DOWN
	ret

; Every stage-event trainer on a procedural map gets adjacency-only sight.
; The engine measures sight in pixels: one movement tile is 16 pixels.
;
; ALL OF THEM, NOT A SPRITE LIST (2026-11-18). This used to clamp only the
; Nurse, Jessie, James and Jenny pictures, so the Burglar (SUPER_NERD) and
; Psychic (YOUNGSTER) kept the header's range 4. Trainer approach never checks
; collision, so on these generated layouts they walked straight through graves
; and wall corners to reach the player.
;
; A CLAMP, NOT A STORE: the keep-table rows also hold each map's slot-1 boss,
; whose header range is 0 (talk-only). min(range, 16) leaves that 0 alone, so
; no picture test is needed to protect it.
; Clobbers a/bc/hl; preserves de. TrainerEngage saves its incoming hl/de.
StageEventLimitTrainerSight::
	ldh a, [hCurMap]
	cp POKEMON_TOWER_7F             ; excluded from the keep-sprite table scan
	ret z
	call StageEventKeepSpriteOnDefeat
	ret nc
	; Cynthia asks before she fights (StageEventCynthiaOffer), so she never
	; walks up: talk-only, the boss's range 0. Keep rows list the boss first,
	; then the stage-event pair, then the generic trainer, so c = 3 or 2 here
	; is one of the pair's slots.
	ld a, c
	sub 2
	cp 2
	jr nc, .clamp                  ; the boss or the generic trainer
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	cp STAGE_EVENT_CYNTHIA
	jr nz, .clamp
	xor a
	ld [wTrainerEngageDistance], a
	ret
.clamp
	ld a, [wTrainerEngageDistance]
	cp 16 + 1
	ret c                          ; already adjacent-only or talk-only
	ld a, 16
	ld [wTrainerEngageDistance], a
	ret

; a = wTrainerNo (1-9), the SAME round tier stage_event_banded_records
; (data/trainers/party_specs.asm) is keyed on. Duplicates RogueBattleRound's
; clamp/divide (engine/battle/rogue_build_party.asm, another bank) rather than
; farcalling it for three instructions.
; Clobbers a/b.
StageEventRoundTier:
	call GetRunProgress
	cp LAST_ROUND_BATTLECOUNT + 1
	jr c, .noClamp
	ld a, LAST_ROUND_BATTLECOUNT
.noClamp
	ld b, 0
.loop
	cp ROUND_BATTLES
	jr c, .done
	sub ROUND_BATTLES
	inc b
	jr .loop
.done
	ld a, b
	inc a                         ; 0-based round -> 1-based wTrainerNo
	ret

; One row per STAGE_EVENT_* type from 1: OPP class for slot 6, then for slot
; 7 (0 = slot 7 unused). STAGE_EVENT_BOTH_GOOD is the only row where the two
; differ - Joy and Jenny are two independent ordinary trainers, not a pair
; sharing one battle the way Jessie & James do.
StageEventTrainerTable:
	db OPP_JESSIE_JAMES,  OPP_JESSIE_JAMES   ; STAGE_EVENT_JESSIE_JAMES
	db OPP_PSYCHIC_TR,    0                  ; STAGE_EVENT_PSYCHIC
	db OPP_BURGLAR,       0                  ; STAGE_EVENT_BURGLAR
	db OPP_NURSE_JOY,     0                  ; STAGE_EVENT_JOY
	db OPP_OFFICER_JENNY, 0                  ; STAGE_EVENT_JENNY
	db OPP_CYNTHIA,       0                  ; STAGE_EVENT_CYNTHIA
	ASSERT NUM_STAGE_EVENT_TYPES == 6, "StageEventTrainerTable needs a row per type"

; ============================================================
; StageEventSyncPairScreenPos  (2026-09-17)
; Re-derives SPRITESTATEDATA1_YPIXELS/XPIXELS from MAPY/MAPX for the stage
; event's two NPC slots.
;
; WHY THIS HAS TO EXIST. A sprite carries its position twice: MAPY/MAPX in
; StateData2, and YPIXELS/XPIXELS in StateData1. CheckSpriteAvailability
; decides the on-screen window test from the MAP pair but the text-box test
; (GetTileSpriteStandsOn) and TrainerEngage both read the PIXEL pair. The only
; thing that resyncs them in normal play is InitializeSpriteScreenPosition,
; reached from UpdateNPCSprite - but UpdateNPCSprite does `ret c` on an
; invisible sprite BEFORE it gets there, so once the two disagree the sprite
; cannot repair itself.
;
; Every stage-event placement writes MAP coords and never pixels. That is
; harmless on an ordinary map load, where LoadMapHeader has just zeroed the
; sprite state - but NOT after a battle: LoadMapHeader skips the object-list
; load when BIT_BATTLE_OVER_OR_BLACKOUT is set ("battles don't destroy this
; data"), so the pixels still hold wherever the trainer walked to, while
; PCPlaceStageEventNpcs slams the map coords back to the hideout. The sprite
; then reads as offscreen (IMAGEINDEX $ff), which also makes
; DetectCollisionBetweenSprites skip it - the reported "they flicker on and
; off and no longer block you, and the location can change".
;
; SYNCING ONCE IS NOT ENOUGH - the slot also has to be left READY (2026-09-22).
; Reported as "I see the sprite, but it can't be interacted with, it will
; eventually warp to another space within the hideout and finalize."
;
; MEASURED on the approach to the hideout: both slots sit at MOVEMENTSTATUS 2
; (delayed) with MOVEMENTDELAY 95 and 3, and the delay NEVER DECREMENTS while
; the pair is off screen, because UpdateNPCSprite does CheckSpriteAvailability
; / `ret c` before it dispatches on the status. So an off-screen NPC is frozen:
; status 2 forever, and UpdateSpriteMovementDelay is the one path that never
; calls InitializeSpriteScreenPosition. The pixel pair therefore stops tracking
; the player the moment he takes a step (16 of 16 steps desynced), the sprite
; draws where it used to be, and GetTileSpriteStandsOn - which reads the PIXEL
; pair - does not match where the player is standing, so it will not talk.
; Walk close enough for CheckSpriteAvailability to pass and the frozen delay
; finally drains, status returns to 1, and the position snaps. That drain is
; the "warp, then finalize".
;
; Taking the slot out of status 2 is the whole fix, one byte per slot. The
; status-1 (ready) path re-derives the screen position every tick once the
; sprite is available. It is set to 1, not 0: 0 re-runs InitializeSpriteStatus,
; whose IMAGEINDEX $ff blanked an on-screen NPC for a frame after every battle
; (2026-09-25). Off screen the two are equivalent, since CheckSpriteAvailability
; writes $ff itself there.
;
; INPUT: d = base sprite slot (the pair is d and d+1).
; Clobbers a/b/c/h/l. Preserves d/e - which is why the slot travels in d:
; farcall destroys a/b/c/h/l on BOTH legs.
; ============================================================
StageEventSyncPairScreenPos::
	ld a, d
	call StageEventSettleSprite
	ld a, d
	inc a
	; fall through to settle the partner

; INPUT: a = sprite slot. In-bank callers only; farcall destroys a.
StageEventSettleSprite:
	swap a                          ; slot -> sprite state offset
	ldh [hCurrentSpriteOffset], a
	ld h, HIGH(wSpriteStateData1)   ; page-aligned, so the offset IS the low byte
	add SPRITESTATEDATA1_MOVEMENTSTATUS
	ld l, a
	; READY (1), NOT 0 (2026-09-25). Status 0 routes UpdateNPCSprite through
	; InitializeSpriteStatus, which writes IMAGEINDEX $ff: a sprite already on
	; screen after a battle blanked for a frame. MEASURED in BGB: $ff from
	; InitializeSpriteStatus, then UpdateSpriteImage $20, then $2C. Status 1 still
	; ends the frozen status-2 delay above and re-derives position every tick. A
	; slot already at 0 (fresh map load) stays 0 so it gets its normal init.
	ld a, [hl]
	and a
	jr z, .statusSet
	ld [hl], 1
.statusSet
	farcall InitializeSpriteScreenPosition
	ret

; ============================================================
; StageEventGiveBack  (Phase 7e)
; Returns whatever the villain took, once, after they are beaten. Farcalled
; from the cave's map script when a stage-event NPC's beat flag is set and the
; end-battle text has cleared - the same shape the boss join offer uses.
;
; On every SUCCESSFUL path it clears the record's tag and advances the phase to
; SETTLED, so this can never fire twice and a half-returned mon cannot be
; re-returned. On the ONE failing path - no room anywhere - it does neither:
; the phase goes to OWED and the record stays live, which is what lets the
; player make space and talk to the villain again (1C, 2026-09-22). The phase
; used to be advanced to SETTLED up front, before the outcome was known, which
; is exactly what destroyed the mon on a full party.
;
; OUTPUT: wStageEventScratch = a STAGE_GIVEBACK_* result for the caller to
; pick text with. a holds the same value, but callers must NOT read it: every
; caller is a map script reaching this by `farcall`, and Bankswitch's return
; leg does `ld a, b` with the caller's ROM bank, so `a` arrives holding the
; BANK NUMBER. That is what the "12 ERROR." box was - $11 indexed 26 bytes
; past the end of a 4-entry text table. See [[project_farcall_home_clobbers_a]].
; Clobbers a/bc/de/hl.
; ============================================================
; ============================================================
; StageEventNameLoot  (2026-09-17)
; Fills wNameBuffer with the name of whatever the villain took, so both the
; arrival line and the recovery line can say it out loud instead of "your
; #MON".
;
; The mon case uses the stored NICKNAME, not the species: that is the name
; the player knows it by, and it is already sitting in SRAM, so it costs a
; copy rather than a GetMonName call.
;
; MUST run while the stolen record still exists. For the arrival that is
; automatic (the theft just happened); for the recovery it is why
; StageEventGiveBack calls this as its very first action, before either of
; its StageEventClearStolenRecord calls.
;
; OUTPUT: a = sStolenKind. Clobbers a/bc/de/hl.
; ============================================================
StageEventNameLoot::
	call StageEventReadStolenKind
	cp STOLEN_MON
	jr z, .mon
	cp STOLEN_ITEM
	jr z, .item
	ret                           ; nothing taken - leave the buffer alone
.item
	call StageEventReadStolenItem
	ld [wNamedObjectIndex], a
	call GetItemName              ; -> wNameBuffer
	ld a, STOLEN_ITEM
	ret
.mon
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	ld hl, sStolenNickname
	ld de, wNameBuffer
	ld bc, NAME_LENGTH
	call CopyData
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, STOLEN_MON
	ret

; ============================================================
; StageEventPrintLootLine  (2026-09-17)
; The second half of the arrival: the villain names what they just took.
; Farcalled from each map's arrival text handler, after it has printed that
; type's greeting, so the two print as one box sequence.
;
; Silent for the good NPCs and for the empty-handed fallback (one mon left
; and an empty bag) - in both cases nothing was taken and there is nothing to
; announce, and the greeting already stands on its own.
; ============================================================
StageEventPrintLootLine::
	call StageEventNameLoot       ; a = kind, wNameBuffer = its name
	cp STOLEN_MON
	jr z, .mon
	cp STOLEN_ITEM
	jr z, .item
	ret
.mon
	ld hl, StageEventTookMonTexts
	jr .pickByType
.item
	ld hl, StageEventTookItemTexts
.pickByType
	; One line per villain, because "They" only fits Jessie & James. Both
	; tables are indexed by STAGE_EVENT_* type starting at 1 and hold rows
	; for the three THIEVES only - the good NPCs take nothing, so they never
	; reach here, and the guard below keeps a future type from indexing past
	; the end if that ever stops being true.
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	cp STAGE_EVENT_JOY
	ret nc
	dec a                         ; type is 1-based; row is 0-based
	add a, a
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	jp PrintText

StageEventTookMonTexts:
	dw StageEventTookMonJessieJames
	dw StageEventTookMonPsychic
	dw StageEventTookMonBurglar
StageEventTookItemTexts:
	dw StageEventTookItemJessieJames
	dw StageEventTookItemPsychic
	dw StageEventTookItemBurglar

StageEventTookMonJessieJames:
	text_far _StageEventTookMonJessieJamesText
	text_end
StageEventTookMonPsychic:
	text_far _StageEventTookMonPsychicText
	text_end
StageEventTookMonBurglar:
	text_far _StageEventTookMonBurglarText
	text_end
StageEventTookItemJessieJames:
	text_far _StageEventTookItemJessieJamesText
	text_end
StageEventTookItemPsychic:
	text_far _StageEventTookItemPsychicText
	text_end
StageEventTookItemBurglar:
	text_far _StageEventTookItemBurglarText
	text_end

StageEventGiveBack::
	; Name the loot BEFORE anything below can clear the record - both the
	; item and the mon paths call StageEventClearStolenRecord on success, and
	; the recovery text needs the name after that has happened.
	call StageEventNameLoot
	call StageEventReadStolenKind ; a = sStolenKind
	; The phase is advanced at the TAIL now, not here. It used to be set to
	; SETTLED up front, on the reasoning that every path ended the event; that
	; stopped being true the moment one path could fail, and a full party then
	; took the .noRoom exit with the event already closed and the record about
	; to be wiped at the next lobby selection. The mon was simply gone.
	cp STOLEN_ITEM
	jr z, .giveItem
	cp STOLEN_MON
	jr z, .giveMon
	ld a, STAGE_GIVEBACK_NOTHING  ; they never managed to take anything
	jr .settle
.giveItem
	call StageEventReadStolenItem ; a = sStolenItem
	; #134: keep the debt at 99. Cuttable for 5 B in $3A in a space emergency.
	; Replace the next two instructions with ld b, a / ld c, 1 / call GiveItem.
	; This forfeits the stolen item at 99. Leave the item-ball check intact.
	ld [wCurItem], a
	farcall TryGiveOneItemWithRoom
	jr nc, .noRoom
	call StageEventClearStolenRecord
	ld a, STAGE_GIVEBACK_ITEM
	jr .settle
.noRoom
	; The ONE path that leaves the event open. OWED rather than SETTLED, so
	; the map script's automatic recovery block stops firing (it would reprint
	; this box every tick) while the villain stays fightable-and-talkable and
	; the record stays live for the retry.
	ld a, [wStageEvent]
	and ~STAGE_EVENT_PHASE_MASK & $ff
	or STAGE_EVENT_PHASE_OWED << STAGE_EVENT_PHASE_SHIFT
	ld [wStageEvent], a
	ld a, STAGE_GIVEBACK_NO_ROOM
	jr .done
.giveMon
	; A full party is no longer a failure - it is the BOX path. The theft
	; guaranteed at least 2 mons at the time, so at most 5 remained, but the
	; player can catch or be given one inside the wild area before recovering.
	ld a, [wPartyCount]
	cp PARTY_LENGTH
	jr nc, .giveMonToBox
	call StageEventRebuildStolenMon
	call StageEventClearStolenRecord
	ld a, STAGE_GIVEBACK_MON
	jr .settle
.giveMonToBox
	call StageEventStolenMonToBox ; carry set = it fitted
	jr nc, .noRoom                ; party AND box both full
	rfarcall RentalTrackBoxRecovery
	call StageEventClearStolenRecord
	ld a, STAGE_GIVEBACK_TO_BOX
.settle
	push af
	ld a, [wStageEvent]
	and ~STAGE_EVENT_PHASE_MASK & $ff
	or STAGE_EVENT_PHASE_SETTLED << STAGE_EVENT_PHASE_SHIFT
	ld [wStageEvent], a
	pop af
; The store has to be the LAST thing on every path: StageEventRebuildStolenMon
; and StageEventStolenMonToBox both use wStageEventScratch as their own
; scratch, so writing the result any earlier would be overwritten by the very
; path that produces it.
.done
	ld [wStageEventScratch], a
	ret

; ============================================================
; StageEventStolenMonToBox  (1C, 2026-09-22)
; Appends the recorded mon to the CURRENT BOX when the party is full.
;
; WHY NOT SendNewMonToBox, which is the obvious candidate: it rebuilds the mon
; from wEnemyMon, stamps the player's own name over the OT and pops the
; AskName nickname prompt. None of that is wanted - this is the player's own
; mon coming home, and the record already holds it at full fidelity. The shape
; copied instead is _MoveMon's PARTY_TO_BOX tail (engine/pokemon/add_mon.asm):
; bounds-check against MONS_PER_BOX, then APPEND at wBoxCount.
;
; The record is a 33-byte BOX struct, so unlike the party path there is no
; struct conversion to do and no stats to recompute - a box mon stores neither.
; The one derived field a box mon DOES store is MON_BOX_LEVEL, and the record's
; copy of it is stale: the struct was copied out of a PARTY struct, where byte
; 3 is the unused BoxLevel cache and the live level lives at MON_LEVEL, past
; the 33 bytes that were saved. _MoveMon has the same problem and solves it by
; copying the party struct's MON_LEVEL across; there is no MON_LEVEL here, so
; the level is recomputed from experience the same way the give-to-party path
; recomputes it.
;
; MONS_PER_BOX is 20 and nothing here advances to the next box, so a full box
; is a hard stop - that is the carry-clear exit, and it is the only one.
;
; OUTPUT: carry set = the mon is in the box. carry clear = the box was full and
; NOTHING was written. Clobbers a/bc/de/hl.
; ============================================================
StageEventStolenMonToBox:
	ld a, [wBoxCount]
	cp MONS_PER_BOX
	jr c, .haveRoom
	and a                         ; carry clear = no room
	ret
.haveRoom
	; --- grow the box list ---
	inc a
	ld [wBoxCount], a
	ld c, a                       ; c = new box count (1-based)
	ld b, 0
	ld hl, wBoxSpecies
	add hl, bc
	ld [hl], $ff                  ; terminator one past the new entry
	dec hl
	; sStolenRecord is in SRAM bank 1 while every other stage-event field is
	; in bank 0, so rRAMB has to be re-selected here rather than assumed.
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	ld a, [sStolenBoxMon]         ; box struct byte 0 = species
	ld [hl], a
	ld [wCurPartySpecies], a
	; --- copy the struct and both names into the new slot ---
	ld a, [wBoxCount]
	dec a                         ; 0-based slot index
	ld [wStageEventScratch], a
	ld hl, wBoxMons
	ld bc, BOXMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenBoxMon
	ld bc, BOXMON_STRUCT_LENGTH
	call CopyData
	ld a, [wStageEventScratch]
	ld hl, wBoxMonNicks
	ld bc, NAME_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenNickname
	ld bc, NAME_LENGTH
	call CopyData
	ld a, [wStageEventScratch]
	ld hl, wBoxMonOT
	ld bc, NAME_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenOTName
	ld bc, NAME_LENGTH
	call CopyData
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	; --- MON_BOX_LEVEL, recomputed from the experience that is the truth ---
	ld a, [wStageEventScratch]
	ldh [hWhichPokemon], a
	ld a, BOX_DATA
	ld [wMonDataLocation], a
	call LoadMonData
	farcall CalcLevelFromExperience ; d = level; farcall keeps d/e
	ld a, [wStageEventScratch]
	ld hl, wBoxMons
	ld bc, BOXMON_STRUCT_LENGTH
	push de
	call AddNTimes                ; hl = the new mon's struct base
	pop de
	ld bc, MON_BOX_LEVEL
	add hl, bc
	ld [hl], d
	scf
	ret

; OUTPUT: a = sStolenKind. Clobbers a.
StageEventReadStolenKind:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	ld a, [sStolenKind]
	ld b, a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, b
	ret

; OUTPUT: a = sStolenItem. Clobbers a/b.
StageEventReadStolenItem:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	ld a, [sStolenItem]
	ld b, a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ld [rRAMG], a
	ld a, b
	ret

; ============================================================
; StageEventRebuildStolenMon  (Phase 7e)
; Appends the recorded mon to the party at full fidelity.
;
; WHY NOT AddPartyMon OR GivePokemon: both CREATE a mon from a species and a
; level, rolling fresh DVs and fresh moves. The whole point of the record is
; that the player gets THEIR mon back - same DVs, same stat exp, same moves
; and PP, same OT and nickname, same form. So the box struct is copied in
; verbatim and only the two DERIVED fields are recomputed.
;
; Level and stats are recomputed rather than stored, which is what _MoveMon's
; box-to-party path does for exactly the same reason: experience is the source
; of truth, the party struct's level and five stats are a cache of it, and
; copying a cache is how it goes stale.
;
; The form needs no special handling on the way back either - it rode in on
; MON_CATCH_RATE bits 5-6 inside the struct and is still there.
; Clobbers a/bc/de/hl.
; ============================================================
StageEventRebuildStolenMon:
	; --- grow the party list ---
	ld a, [wPartyCount]
	inc a
	ld [wPartyCount], a
	ld c, a                       ; c = new party length (1-based)
	ld b, 0
	ld hl, wPartySpecies
	add hl, bc
	ld [hl], $ff                  ; terminator one past the new entry
	dec hl
	; species comes from the record's first byte
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	ld a, [sStolenBoxMon]         ; box struct byte 0 = species
	ld [hl], a
	ld [wCurPartySpecies], a
	; --- copy the struct and both names into the new slot ---
	ld a, [wPartyCount]
	dec a                         ; 0-based slot index
	ld [wStageEventScratch], a
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenBoxMon
	ld bc, BOXMON_STRUCT_LENGTH
	call CopyData
	ld a, [wStageEventScratch]
	ld hl, wPartyMonNicks
	ld bc, NAME_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenNickname
	ld bc, NAME_LENGTH
	call CopyData
	ld a, [wStageEventScratch]
	ld hl, wPartyMonOT
	ld bc, NAME_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenOTName
	ld bc, NAME_LENGTH
	call CopyData
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	; The new slot takes over the rental and Bridge ownership BEFORE the stats:
	; a Growth Ray left on the stolen owner here returned as HP 330 of 294.
	rfarcall RentalTrackPartyRecovery
	; --- recompute the two derived fields from experience ---
	ld a, [wStageEventScratch]
	ldh [hWhichPokemon], a
	xor a
	ld [wMonDataLocation], a      ; PLAYER_PARTY_DATA
	call LoadMonData
	farcall CalcLevelFromExperience ; d = level; farcall keeps d/e
	ld a, [wStageEventScratch]
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	push de
	call AddNTimes                ; hl = the new mon's struct base
	pop de
	ld bc, BOXMON_STRUCT_LENGTH
	add hl, bc                    ; hl = its Level byte, just past the box part
	ld a, d
	ld [wCurEnemyLevel], a
	; The CalcStats call convention is copied verbatim from _MoveMon's
	; box-to-party tail (engine/pokemon/add_mon.asm), because getting it from
	; the doc comment alone is easy to get wrong: de is the MON_STATS
	; destination but hl is the STAT EXP base, wPartyMon*HPExp - 1, NOT the
	; same pointer. An earlier draft passed MON_STATS in both and would have
	; computed every stat from the wrong bytes.
	ld [hli], a                   ; write level; hl now = MON_STATS
	ld d, h
	ld e, l                       ; de = MON_STATS destination
	ld bc, (MON_HP_EXP - 1) - MON_STATS
	add hl, bc                    ; hl = wPartyMon*HPExp - 1
	ld b, $1                      ; consider stat exp
	; Same wrapper every other recalc site uses. The theft excludes fused mons
	; so the fusion half is moot here, but the bridge-ray half is not, and
	; keeping the sequence identical to the reference is cheaper than
	; reasoning about which half this path needs.
	push de
	push bc
	push hl
	farcall PrepareFusionAndBridgeRayCalcStats
	pop hl
	pop bc
	pop de
	call CalcStats                ; writes the five stats to [de]
	ret

; ============================================================
; StageEventIsEventMap  (2026-10-06)
; OUTPUT: carry SET if hCurMap is a Wild Area map, the only maps a stage
;         event's characters ever stand on. Clobbers a only.
;
; Not GetCurMapStageClass: its wild-area bit comes from WildAreaStageMapTable,
; which is the 4-pokeball mechanism's list and leaves out the Cemetery floors.
; ============================================================
StageEventIsEventMap::
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr z, .yes
	cp PROCEDURAL_FOREST
	jr z, .yes
	cp PROCEDURAL_FACILITY
	jr z, .yes
	cp PROCEDURAL_CEMETERY_1
	jr z, .yes
	cp PROCEDURAL_CEMETERY_2
	jr z, .yes
	cp PROCEDURAL_CEMETERY_3
	jr z, .yes
	cp PROCEDURAL_CEMETERY_4
	jr z, .yes
	and a                         ; carry clear
	ret
.yes
	scf
	ret

; ============================================================
; StageEventSpecAllowed  (2026-10-06)
; Asked by PartyGenFindSpec before it uses wTrainerClass's spec list.
; OUTPUT: carry SET = the spec list may be used. Clobbers a only.
;
; The five stage-event classes are shared with vanilla map trainers (Saffron
; Gym's Psychics; the Burglars in Cinnabar Gym, Pokemon Mansion and the
; Underground Path). Their spec lists are indexed by ROUND, which
; StageEventApplyTrainers writes into wTrainerNo, so a vanilla trainer's fixed
; set number picked a fixed round's ambush team: set 1 got round 1's two mons
; at Lv5-6 whatever round the run was in. Off a Wild Area map these classes
; decline the spec and roll a GetRandRoster team, as they did before Phase 7f.
; ============================================================
StageEventSpecAllowed::
	ld a, [wTrainerClass]
	cp JESSIE_JAMES
	jr z, StageEventIsEventMap
	cp PSYCHIC_TR
	jr z, StageEventIsEventMap
	cp BURGLAR
	jr z, StageEventIsEventMap
	cp NURSE_JOY
	jr z, StageEventIsEventMap
	cp OFFICER_JENNY
	jr z, StageEventIsEventMap
	scf                           ; any other class: no restriction
	ret

; ============================================================
; StageEventDisarmOnOtherStage  (2026-10-06)
; Run on every map load (ProcBossPatchStageSprite). wStageEvent is armed at
; lobby selection for the wild area on offer, but the player may walk through
; the OTHER door. If the map just loaded is a lobby door's destination and is
; not a Wild Area, that is what happened: disarm the event, so nothing reads a
; live event during a stage it does not belong to. The next lobby selection
; clears it anyway; this closes the window in between.
;
; Keyed on the door maps rather than "any non-Wild-Area map" on purpose: the
; lobby's own side rooms (the dorm) load between the roll and the door, and
; must leave the event armed.
; Clobbers a/hl.
; ============================================================
StageEventDisarmOnOtherStage::
	ld a, [wStageEvent]
	and a
	ret z
	call StageEventIsEventMap
	ret c
	ldh a, [hCurMap]
	ld hl, wLobbyDoor1StageMap
	cp [hl]
	jr z, .disarm
	ld hl, wLobbyDoor2StageMap
	cp [hl]
	ret nz
.disarm
	xor a
	ld [wStageEvent], a
	ret

; ============================================================
; StageEventInjectStolenMon  (Phase 7e)
; Puts the mon the Psychic stole onto the Psychic's own team, as its last
; slot, so the player fights their own Pokemon to get it back.
;
; ORDERING IS THE WHOLE TRAP HERE, and it is a known one in this codebase.
; This runs from .FinishUp in read_trainer_party.asm, which is AFTER
; RogueApplyMixToParty (the plan's explicit requirement) and also after the
; SpecialTrainerMoves loop. Both of those rewrite movesets across the enemy
; party, so injecting earlier would have the stolen mon's own four moves
; rolled away - which is the same shape as the GetRandRosterLoop override
; ordering already recorded for the GAMBLER path.
;
; THE LAST SLOT, not the first: it reads as the trainer's ace, and it means
; the injection cannot be masked by a lead that the AI switches out.
;
; Gated five ways, because this writes into a live enemy party and any of
; these being wrong would corrupt an unrelated trainer's team:
;   - the armed event is the Psychic
;   - the trainer being built IS a Psychic (not some other class on the map)
;   - we are on a Wild Area map (Saffron Gym's Psychics are PSYCHIC_TR too,
;     and wStageEvent can still be armed outside one)
;   - something was actually stolen, and it was a mon
;   - the enemy party is non-empty
; Clobbers a/bc/de/hl.
; ============================================================
StageEventInjectStolenMon::
	call StageEventFindStolenEnemySlot
	ret nc
	ld [wStageEventScratch], a

	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK(sStolenRecord)
	ld [rRAMB], a
	; species also has to go into the parallel list, or the battle engine and
	; the party menu disagree about what this slot holds
	ld a, [wStageEventScratch]
	ld c, a
	ld b, 0
	ld hl, wEnemyPartySpecies
	add hl, bc
	ld a, [sStolenBoxMon]
	ld [hl], a
	ld [wCurPartySpecies], a
	; the struct itself
	ld a, [wStageEventScratch]
	ld hl, wEnemyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenBoxMon
	ld bc, BOXMON_STRUCT_LENGTH
	call CopyData
	; the nickname, so the player recognises their own mon on the field
	ld a, [wStageEventScratch]
	ld hl, wEnemyMonNicks
	ld bc, NAME_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, sStolenNickname
	ld bc, NAME_LENGTH
	call CopyData
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a

	; Recompute level and stats from experience, exactly as the give-back
	; does - same reason, and the same CalcStats convention (de = MON_STATS
	; destination, hl = the stat-exp base, NOT the same pointer).
	ld a, [wStageEventScratch]
	ldh [hWhichPokemon], a
	ld a, ENEMY_PARTY_DATA
	ld [wMonDataLocation], a
	call LoadMonData
	farcall CalcLevelFromExperience ; d = level
	ld a, [wStageEventScratch]
	ld hl, wEnemyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	push de
	call AddNTimes
	pop de
	ld bc, BOXMON_STRUCT_LENGTH
	add hl, bc                    ; hl = this slot's Level byte
	; CalcStats takes the level from wCurEnemyLevel, not the struct, and here
	; that still holds the Psychic's own level: without this the stolen mon
	; kept its HP but got stats for that level (a level 90 Exeggutor at
	; 294/58 HP, found by the autoplay data checks 2026-10-20). The give-back
	; sets it too. Restored after: ReadTrainer's prize money loop reads it
	; next and must still see the Psychic's level.
	ld a, [wCurEnemyLevel]
	push af
	ld a, d
	ld [wCurEnemyLevel], a
	ld [hli], a                   ; hl now = MON_STATS
	ld d, h
	ld e, l
	ld bc, (MON_HP_EXP - 1) - MON_STATS
	add hl, bc                    ; hl = HPExp - 1
	ld b, $1
	; same wrapper as the give-back: arms the Mystic swap (special forms are
	; keyed on the struct, so it applies on the enemy side too)
	push de
	push bc
	push hl
	farcall PrepareFusionAndBridgeRayCalcStats
	call StageEventArmStolenStatGift
	pop hl
	pop bc
	pop de
	call CalcStats
	pop af
	ld [wCurEnemyLevel], a
	ret

; Carry set and a = last enemy slot if this is the Psychic's theft battle.
StageEventFindStolenEnemySlot:
	ld a, [wTrainerClass]
	cp PSYCHIC_TR
	jr nz, .absent
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	cp STAGE_EVENT_PSYCHIC
	jr nz, .absent
	call StageEventIsEventMap     ; Saffron Gym's Psychics share the class
	ret nc
	call StageEventReadStolenKind
	cp STOLEN_MON
	jr nz, .absent
	ld a, [wEnemyPartyCount]
	and a
	ret z
	dec a
	scf
	ret
.absent
	and a
	ret

; LoadEnemyMonData recalculates stats again on every send-out. Arm the gift
; for the injected slot alongside the ordinary form and Mystic stat context.
StageEventPublishEnemyStatContext::
	farcall PublishEnemyFormAndStatContext
	ldh a, [hIsInBattle]
	cp 2
	ret nz
	call StageEventFindStolenEnemySlot
	ret nc
	ld b, a
	ldh a, [hWhichPokemon]
	cp b
	ret nz
	; fall through

; The villain fields the mon it stole, so a stat gift still counts. The ray
; preparer cannot see it: it only knows party and loaded-mon owners. This also
; keeps the record's HP legal: a Growth Ray mon's HP is above its plain max HP.
; A mon has at most one selected effect, so the first match ends the search.
; Clobbers a/bc/hl.
StageEventArmStolenStatGift:
	ld hl, wBridgeSelectedEffects
	ld b, BRIDGE_SELECTED_RECORD_COUNT
.loop
	ld a, [hli]
	cp BRIDGE_SELECTED_OWNER_STOLEN
	ld a, [hli]                   ; ld keeps the flags from the owner test
	jr z, .found
	dec b
	jr nz, .loop
	ret
.found
	cp BRIDGE_SELECTED_EFFECT_SHRINK_RAY
	jr z, .arm
	cp BRIDGE_SELECTED_EFFECT_GROWTH_RAY
	jr z, .arm
	cp BRIDGE_SELECTED_EFFECT_BODY_ARMOR
	ret nz
.arm
	; wBridgeCalcEffectFlags' bits are numbered by effect id.
	ld b, a
	ld a, 1
.shift
	add a
	dec b
	jr nz, .shift
	ld hl, wBridgeCalcEffectFlags
	or [hl]
	ld [hl], a
	ret

; ============================================================
; StageEventPrintAfterLine  (1C, 2026-09-22)
; The whole after-battle beat for a stage-event NPC, farcalled from each map's
; one-line text_asm stub. It lives here rather than in the map scripts because
; "Maps 6" is bank 17 and has tens of bytes free, not hundreds - and because
; the four stages would otherwise carry four identical copies of it.
;
; The local text streams below are legal for the same reason
; StageEventPrintLootLine's are: this is entered by farcall, so bank $3A is
; the mapped bank while PrintText walks them.
;
; TWO JOBS:
;
; 1. THE RETRY. A hand-over that found no room left the phase at OWED with the
;    theft record still live, and talking is how the player collects once they
;    have made space. StageEventGiveBack re-reads the record and, on success,
;    clears it and settles the event, so this is safe to reach repeatedly and
;    stops being the retry the moment it works. Its result comes back through
;    wStageEventScratch, never through `a`.
; 2. Otherwise, a per-type idle line. For a PAIR that is the only thing the
;    surviving partner can do: beating either one ends the encounter, and the
;    recovery block sets BOTH beat flags precisely so the other gives this
;    instead of starting a second battle with nothing left to win.
;    James has his own; the table's JESSIE_JAMES row is Jessie's. He is told
;    apart by picture, not slot: the pair's slots differ per stage (6-7, 10-11,
;    2-3). No other stage-event type uses SPRITE_JAMES.
;
; INPUT: hActiveSpriteIndex (the sprite talked to; DisplayTextID sets it).
; Clobbers a/bc/de/hl.
; ============================================================
StageEventPrintAfterLine::
	ld a, [wStageEvent]
	and STAGE_EVENT_PHASE_MASK
	cp STAGE_EVENT_PHASE_OWED << STAGE_EVENT_PHASE_SHIFT
	jr nz, .idle
	call StageEventGiveBack       ; in-bank: -> wStageEventScratch
	jp StageEventPrintRecoverLine
.idle
	ASSERT SPRITESTATEDATA1_PICTUREID == 0
	ASSERT LOW(wSpriteStateData1) == 0
	ld h, HIGH(wSpriteStateData1)
	ldh a, [hActiveSpriteIndex]
	swap a                        ; 16 bytes per sprite; a slot is 0-15
	ld l, a
	ld a, [hl]
	cp SPRITE_JAMES
	ld hl, StageEventAfterJames
	jp z, PrintText
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	dec a                         ; type is 1-based; the table is 0-based
	add a, a
	ld c, a
	ld b, 0
	ld hl, StageEventAfterTexts
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	jp PrintText

; ============================================================
; StageEventPrintRecoverLine  (1C, 2026-09-22)
; Prints the line that says what came back, picked by the STAGE_GIVEBACK_*
; result the give-back left in wStageEventScratch.
;
; THIS USED TO BE FOUR IDENTICAL COPIES, one per stage: each map script had its
; own handler, its own five-row pointer table and its own five text_far
; wrappers, all naming the same shared strings, and bank $3A carried a fifth
; copy for the retry path. Folding them into one saved roughly 170 bytes in
; bank 17, which is where "Maps 6" lives and where there is least to spare.
; Each map now carries a 16-byte text_asm stub that farcalls this.
;
; Intercept the box result to print its authored BILL's PC transfer line,
; then reuse the capture path's full-box reminder. Other recovery results
; must not print a transfer reminder merely because the current box is full.
;
; INPUT: wStageEventScratch. Clobbers a/bc/de/hl.
; ============================================================
StageEventPrintRecoverLine::
	ld a, [wStageEventScratch]
	cp STAGE_GIVEBACK_TO_BOX
	jr z, .toBox
	add a, a                      ; two bytes per pointer
	ld c, a
	ld b, 0
	ld hl, StageEventRecoverTexts
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	jp PrintText
.toBox
	ld hl, StageEventRecoverToBoxBill
.haveLine
	call PrintText
	; The capture path's own follow-up, reused rather than reinvented. Its
	; guard is `wBoxCount == MONS_PER_BOX`, so it is silent unless this
	; give-back is what filled the box.
	farcall BridgeMaybePrintBoxFullReminder
	ret

StageEventAfterTexts:
	dw StageEventAfterJessie      ; STAGE_EVENT_JESSIE_JAMES (James: see .idle)
	dw StageEventAfterPsychic     ; STAGE_EVENT_PSYCHIC
	dw StageEventAfterBurglar     ; STAGE_EVENT_BURGLAR
	dw StageEventAfterJoy         ; STAGE_EVENT_JOY
	dw StageEventAfterJenny       ; STAGE_EVENT_JENNY
	dw StageEventAfterCynthia     ; STAGE_EVENT_CYNTHIA
	ASSERT NUM_STAGE_EVENT_TYPES == 6, "StageEventAfterTexts needs a row per stage-event type"

; The ONLY recover-line table now - all four stages print from it. The TO_BOX
; row is still listed so the table stays dense and indexable by the result,
; but StageEventPrintRecoverLine intercepts that result before the lookup so
; it can append the box-full reminder after the transfer prompt. The row
; keeps the table dense and remains a valid direct transfer-line lookup.
StageEventRecoverTexts:
	dw StageEventRecoverNothing     ; STAGE_GIVEBACK_NOTHING
	dw StageEventRecoverMon         ; STAGE_GIVEBACK_MON
	dw StageEventRecoverItem        ; STAGE_GIVEBACK_ITEM
	dw StageEventRecoverNoRoom      ; STAGE_GIVEBACK_NO_ROOM
	dw StageEventRecoverToBoxBill   ; STAGE_GIVEBACK_TO_BOX
	ASSERT NUM_STAGE_GIVEBACK_RESULTS == 5, "StageEventRecoverTexts needs a row per give-back result"

StageEventAfterJessie:
	text_far _StageEventAfterJessieText
	text_end
StageEventAfterJames:
	text_far _StageEventAfterJamesText
	text_end
StageEventAfterPsychic:
	text_far _StageEventAfterPsychicText
	text_end
StageEventAfterBurglar:
	text_far _StageEventAfterBurglarText
	text_end
StageEventAfterJoy:
	text_far _StageEventAfterJoyText
	text_end
StageEventAfterJenny:
	text_far _StageEventAfterJennyText
	text_end
StageEventAfterCynthia:
	text_far _StageEventAfterCynthiaText
	text_end
StageEventRecoverNothing:
	text_far _StageEventRecoverNothingText
	text_end
StageEventRecoverMon:
	text_far _StageEventRecoverMonText
	text_end
StageEventRecoverItem:
	text_far _StageEventRecoverItemText
	text_end
StageEventRecoverNoRoom:
	text_far _StageEventRecoverNoRoomText
	text_end
StageEventRecoverToBoxBill:
	text_far _StageEventRecoverToBoxBillText
	text_end

; ============================================================
; StageEventKeepSpriteOnDefeat  (1C, 2026-09-22)
; EndTrainerBattle's hide-on-defeat carve-out, lifted out of HOME.
;
; Three kinds of object on the procedural maps must NOT vanish when beaten:
;
;   - the BOSS (slot 1 on Cave, Forest and Facility). A join-offer script owns
;     its visibility, and has since Phase 7.
;   - the STAGE-EVENT NPC PAIR. New in 1C. They used to be hidden by the
;     engine here AND by an explicit HideObject pair in each map's recovery
;     block; both are gone, because a hand-over that found no room has to be
;     retryable, which means the villain has to still be standing there.
;   - POKEMON_TOWER_7F, whose scripts end the battle themselves.
;
; Everything else on these maps takes ordinary hide-on-defeat, and that is not
; academic: the Facility's four FAKE POKEBALLS are OW_POKEMON trainer objects
; in slots 6-9 and are CONSUMED when beaten. A blanket per-map exemption would
; leave them standing and re-fightable, which is exactly the bug the
; 2026-09-17 narrowing fixed. Hence slot lists, not map lists.
;
; SIDE EFFECT, and it is a real fix: PROCEDURAL_FOREST declares no entries at
; all in data/maps/toggleable_objects.asm, so the caller's unchecked IsInArray
; would read past that list's terminator and HideObject a garbage toggle
; index. Slots 1, 6 and 7 are every trainer object the Forest has, so the
; caller can no longer reach that path on that map.
;
; INPUT: hCurMap, hActiveSpriteIndex (the beaten sprite's slot).
; OUTPUT: carry set = leave the sprite where it is.
; Clobbers a/bc/hl. Preserves d/e.
; ============================================================
StageEventKeepSpriteOnDefeat::
	; 7F is the one EVERY-slot exemption, so it is a compare and not a table
	; row: a row's slot list is matched against hActiveSpriteIndex, which is
	; 1-based and so can never match the 0 that would have to pad it.
	ldh a, [hCurMap]
	cp POKEMON_TOWER_7F
	jr z, .keep
	ld hl, StageEventKeepSpriteTable
.rowLoop
	ld a, [hli]
	ld b, a                         ; b = this row's map id
	inc a
	jr z, .hide                     ; hit the -1 terminator: an ordinary map
	ldh a, [hCurMap]
	cp b
	jr z, .matched
	ASSERT STAGE_EVENT_KEEP_SLOTS == 4
	inc hl                          ; step over the row's four slot bytes
	inc hl
	inc hl
	inc hl
	jr .rowLoop
.matched
	ldh a, [hActiveSpriteIndex]
	ld b, a
	ld c, STAGE_EVENT_KEEP_SLOTS
.slotLoop
	ld a, [hli]
	cp b
	jr z, .keep
	dec c
	jr nz, .slotLoop
.hide
	and a                           ; carry clear
	ret
.keep
	scf
	ret

DEF STAGE_EVENT_KEEP_SLOTS EQU 4

; One row per map: the map id, then STAGE_EVENT_KEEP_SLOTS sprite slots to
; exempt. 0 pads a row that needs fewer - sprite slot 0 does not exist, since
; hActiveSpriteIndex here is a 1-based object index, so it can never match.
;
; The Cemetery has no boss OBJECT: its ghost boss is a wild battle, and slot 1
; on every floor is a plain item pokeball that never reaches EndTrainerBattle.
; Its floors are also not contiguous map ids (VICTORY_ROAD_1F sits between
; PROCEDURAL_CEMETERY_3 and _4), which is why this is a table and not a range.
StageEventKeepSpriteTable:
	ASSERT WILD_AREA_BOSS == FACILITY_BOSS, "all three procedural bosses must share slot 1"
	ASSERT FOREST_BOSS == FACILITY_BOSS, "all three procedural bosses must share slot 1"
	db PROCEDURAL_CAVE_1,     1, 6, 7, CAVE_GENERIC ; boss, stage-event NPC pair, generic trainer
	db PROCEDURAL_FOREST,     1, 6, 7, FOREST_GENERIC ; + the generic trainer
	db PROCEDURAL_FACILITY,   1, 10, 11, FACILITY_GENERIC ; slots 6-9 are the fake balls: hide those
	db PROCEDURAL_CEMETERY_1, 0, 2, 3, CEMETERY_GENERIC
	db PROCEDURAL_CEMETERY_2, 0, 2, 3, CEMETERY_GENERIC
	db PROCEDURAL_CEMETERY_3, 0, 2, 3, CEMETERY_GENERIC
	db PROCEDURAL_CEMETERY_4, 0, 2, 3, CEMETERY_GENERIC
	db -1

StageEventShowCaveNpcs::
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
	and a
	ret z                           ; no event armed - leave both hidden
	push de                         ; ShowObject clobbers freely
	ld a, TOGGLE_WILD_AREA_NPC_1
	ld [wToggleableObjectIndex], a
	predef ShowObject
	pop de
	ld a, e
	and a
	ret z                           ; single-NPC event
	ld a, TOGGLE_WILD_AREA_NPC_2
	ld [wToggleableObjectIndex], a
	predef ShowObject
	ret

; ============================================================
; StageEventClearStagedSprites  (Phase 7c)
; Zeroes sStageEventSprite6/7, from the top of SpecialEncounterRollAndAssign
; beside the wStageEvent clear.
;
; This is the STRUCTURAL half of the phantom-NPC fix; the other half is the
; per-map gate in ProcBossPatchStageSprite. Either alone stops today's bug, but
; only this one stops it coming back: without it, the staged sprites outlive
; the assignment that set them, because only a stage's own preload ever writes
; them and only the Cave has one that does. Anything that later reads them on
; another stage - a new stage growing NPC slots, a debug path, a reordering -
; would see a previous cave's villains. Clearing at the single choke point
; every lobby selection passes through means there is no stale value to read,
; rather than a rule that each new stage has to remember.
;
; ORDERING, checked not assumed: the lobby does `call SelectAndPatchLobbyExit`
; then `call ProcPreloadAssignedWildArea` (custom_functions/dice_items.asm:60),
; so the roll and this clear both run BEFORE the preload that re-stages them.
; Clearing here cannot wipe the sprites the current assignment just published.
;
; Opens and closes its own SRAM window: this runs from the lobby, where no
; caller guarantees SRAM state either way.
; Clobbers a.
; ============================================================
StageEventClearStagedSprites::
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Sprite Buffers") == 0
	xor a
	ld [rRAMB], a
	ld [sStageEventSprite6], a
	ld [sStageEventSprite7], a
	; The cemetery's hideout FLOOR belongs to this same reset. It is the only
	; stage-event field a non-cemetery run never writes, so without clearing
	; it here a stale floor from an earlier cemetery would survive into a cave
	; or forest run and wrongly satisfy StageEventStageSprites' hideout gate.
	ld a, STAGE_EVENT_NO_HIDEOUT
	ld [sStageEventHideoutFloor], a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	; Phase 7d: the theft record is the other half of this lobby-time reset,
	; so a robbery can never outlive the visit that produced it. It gets its
	; own SRAM window rather than sharing this one, because it lives in a
	; DIFFERENT bank (1, "Save Data") from the sprites above (0).
	jp StageEventClearStolenRecord

; Floating: bank $3A has no room for it in the Debug build.
SECTION "Stage Event Cynthia Offer", ROMX

; Each wild area's stage-event NPC text calls this before TalkToTrainer.
; Cynthia's intro ends on a question: YES goes on to the battle (her row in
; the maps' hideout tables is empty, so nothing prints twice), NO leaves her
; standing, and talking to her again asks again, as the Cup Lass does. Any
; other event, or Cynthia already beaten, goes straight on to TalkToTrainer.
; Every wild area resets all four beat flags on entry, so one set here is
; this area's. Out: carry = the player said no; skip the battle.
StageEventCynthiaOffer::
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK
	cp STAGE_EVENT_CYNTHIA
	jr nz, .goOn
	ASSERT EVENT_BEAT_STAGE_EVENT_NPC_1 / 8 == EVENT_BEAT_STAGE_EVENT_NPC_2 / 8
	ld a, [wEventFlags + EVENT_BEAT_STAGE_EVENT_NPC_1 / 8]
	and (1 << (EVENT_BEAT_STAGE_EVENT_NPC_1 % 8)) | (1 << (EVENT_BEAT_STAGE_EVENT_NPC_2 % 8))
	jr nz, .goOn
	ASSERT EVENT_BEAT_FACILITY_STAGE_NPC_1 / 8 == EVENT_BEAT_FACILITY_STAGE_NPC_2 / 8
	ld a, [wEventFlags + EVENT_BEAT_FACILITY_STAGE_NPC_1 / 8]
	and (1 << (EVENT_BEAT_FACILITY_STAGE_NPC_1 % 8)) | (1 << (EVENT_BEAT_FACILITY_STAGE_NPC_2 % 8))
	jr nz, .goOn
	ld hl, .askText
	call PrintText
	call YesNoChoice
	ldh a, [hCurrentMenuItem]
	and a
	jr nz, .declined
	inc a                          ; YES: close the box as the battle starts,
	ldh [hNoWaitAfterText], a      ; as the Channeler's does (carry is clear)
	ret
.declined
	scf
	ret
.goOn
	and a
	ret

.askText
	text_far _StageEventHideoutCynthiaText
	text_end
