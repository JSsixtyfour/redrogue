; custom_functions/trainer_card_slots.asm
;
; Trainer-card slot resolution (GYM_LEADER_EXPANSION_PLAN.md, Phase 4a).
;
; Vanilla's trainer card is hardwired to the Kanto eight: badge bit i is always
; leader i, and DrawTrainerInfo blits the first 64 tiles of the art sheet in one
; shot so VRAM slot i is always leader i's face/badge pair. With 17 possible
; leaders on a 17-block sheet (constants/trainer_constants.asm NUM_CARD_LEADERS)
; that no longer holds, so the blit becomes eight per-slot copies and the
; slot -> leader question moves here.
;
; The array this reads, wBadgeSlotOrder, holds leaders in DEFEAT order: beating
; Cerulean first puts Misty in slot 1 regardless of which badge bit she set.
;
; BANK-INDEPENDENT. Lives in SECTION "rogue" only because that is where the
; badge/stage logic already is and the bank has headroom; every caller reaches
; it by farcall or by an in-bank call from random_stage_selection.asm.

; Trainer classes in TRAINER-CARD BLOCK order, which is a SEPARATE index space
; from the trainer class ids and is NOT derivable from them. Blocks 0-7 must
; stay in wObtainedBadges BIT order (BIT_BOULDERBADGE..BIT_EARTHBADGE) - note
; that puts SABRINA (Marsh, bit 5) before BLAINE (Volcano, bit 6), which is the
; opposite of their class-id order. Blocks 8-16 are the Johto eight then Janine.
; The sheet's block map is documented in tools/make_placeholder_badges.py.
;
; Used in both directions: block -> class by index, class -> block by scan.
CardLeaderClasses::
	db BROCK, MISTY, LT_SURGE, ERIKA, KOGA, SABRINA, BLAINE, GIOVANNI
	db FALKNER, BUGSY, WHITNEY, MORTY, CHUCK, JASMINE, PRYCE, CLAIR
	db JANINE
CardLeaderClassesEnd::

ASSERT CardLeaderClassesEnd - CardLeaderClasses == NUM_CARD_LEADERS, \
       "CardLeaderClasses must have one row per block in gfx/trainer_card/badges.png"

; ============================================================
; RogueSyncBadgeSlots
; Brings wBadgeSlotOrder into agreement with wObtainedBadges.
;
; Deliberately a SYNC rather than an append-on-victory hook. The plan put a
; "record the leader" call in each gym script, but every one of those sites is
; reachable only through its own map-script bank, and four of the eight Kanto
; gyms live in bank $17, which had 2 bytes free - ten bytes per site there would
; have forced the floating "Maps 16" section (7,986 bytes of map scripts) into a
; different bank to buy a feature that only affects a menu. Syncing instead
; costs one in-bank call in the lobby path and one more at card-open time, and
; it is self-correcting: a wBadgeSlotOrder that is stale, partly written, or
; left over from a previous run converges on the next call.
;
; Order is still exact, because the two call sites bracket every way a badge can
; be earned: SelectAndPatchLobbyExit runs on every return to the lobby, so at
; most one new badge exists per sync, and RogueBlitCardBadges catches the case
; where the player opens the card inside the gym they just cleared.
;
; Takes no arguments and preserves nothing.
RogueSyncBadgeSlots::
	ld a, [wObtainedBadges]
	and a
	jr nz, .haveBadges
	; Zero badges means a fresh run, so anything still in the array belongs to
	; a previous one. This is what resets it; no separate run-start hook.
	;
	; Foresight is deliberately NOT cleared here. Zero badges is also the state
	; the player is in while walking into the FIRST gym of a run, so spending it
	; on this branch would make gym 1 the one gym that can never be revealed.
	; Unspent foresight surviving into a later run is the far smaller problem,
	; and a new game zeroes the byte anyway: wRogueFlagsBitfield2 sits above
	; wGameProgressFlagsEnd, inside init_player_data's bulk clear.
	ld hl, wBadgeSlotOrder
	ld bc, NUM_BADGES
	xor a
	jp FillMemory

.haveBadges
	ld b, a                    ; b = wObtainedBadges, shifted out LSB-first
	ld c, 0                    ; c = badge bit index
.bitLoop
	srl b
	jr nc, .nextBit
	push bc
	ld a, c
	call RogueCardLeaderForBadgeBit
	call RogueRecordBadgeSlot
	; (Foresight used to be spent here. Reveals now live in wGymChoice, which the
	; badge award itself clears, so there is nothing per-gym left to spend.)
	pop bc
.nextBit
	inc c
	ld a, c
	cp NUM_BADGES
	jr c, .bitLoop
	ret

; ============================================================
; RogueCardLeaderForBadgeBit
; INPUT:  a = badge bit index (0-7)
; OUTPUT: a = trainer class id of the leader who owns that badge slot this run
;
; Phase 7 rolls wRunGymLineup and _PickNextGym picks a random unset BADGE BIT,
; so badge bit i and wRunGymLineup[i] are the same gym by construction. Until
; that lands the lineup is all zeroes and this falls back to the vanilla
; identity mapping, badge bit i -> card block i -> the Kanto leader.
RogueCardLeaderForBadgeBit::
	ld e, a
	ld d, 0
	ld hl, wRunGymLineup
	add hl, de
	ld a, [hl]
	and a
	ret nz
	ld hl, CardLeaderClasses
	add hl, de
	ld a, [hl]
	ret

; ============================================================
; RogueRecordBadgeSlot
; INPUT:  a = trainer class id
; OUTPUT: carry set if this leader was NEWLY recorded, clear if it was already
;         there (or could not be stored). The caller uses that as "a gym has
;         just been beaten", which is the only edge in the whole system.
;
; Appends at the first empty slot. The array is always densely packed from index
; 0, so the first zero found is both the end of the recorded run and the correct
; append point.
RogueRecordBadgeSlot::
	ld b, a
	ld hl, wBadgeSlotOrder
	ld c, NUM_BADGES
.find
	ld a, [hl]
	cp b
	jr z, .notNew              ; already recorded
	and a
	jr z, .append
	inc hl
	dec c
	jr nz, .find
	                           ; all 8 slots full and this class is not among
	                           ; them: drop it rather than overwrite history
.notNew
	and a                      ; clear carry
	ret
.append
	ld [hl], b
	scf
	ret

; ============================================================
; RogueCardBlockForSlot
; INPUT:  a = card slot index (0-7)
; OUTPUT: a = block index into GymLeaderFaceAndBadgeTileGraphics (0-16)
;
; Three cases:
;   earned          the leader recorded in wBadgeSlotOrder
;   the NEXT slot   the leader of the gym currently queued, if the player has
;                   foresight and a gym really is queued
;   anything else   CARD_BLOCK_UNKNOWN, whose face half is the "?"
;
; The reveal is deliberately ONE slot, not every unearned slot. Foresight tells
; the player who is behind the next gym door; it is not a table of contents for
; the whole run. So it lands on the slot that the next victory will fill, which
; is the first empty one - and because the array is densely packed, "slot i is
; the next one" is just "slot i is empty and slot i-1 is not".
;
; The revealed leader comes from the QUEUED GYM's badge bit, not from the slot
; index. Those are different numbers once any badge has been earned: with two
; badges the next slot is 2, while the queued gym might be badge bit 5.
;
; A recorded class with no block at all (which should not happen) also draws the
; "?" rather than something arbitrary.
RogueCardBlockForSlot::
	ld e, a
	ld d, 0
	ld hl, wBadgeSlotOrder
	add hl, de
	ld a, [hl]
	and a
	jr nz, .haveClass
	call RogueCardRevealedLeaderForSlot ; carry + a = class of a revealed gym door
	jr nc, .unknown
.haveClass
	ld b, a
	ld hl, CardLeaderClasses
	ld c, 0
.scan
	ld a, [hli]
	cp b
	jr z, .found
	inc c
	ld a, c
	cp NUM_CARD_LEADERS
	jr c, .scan
.unknown
	ld a, CARD_BLOCK_UNKNOWN
	ret
.found
	ld a, c
	ret

; ============================================================
; RogueCardRevealedSlot
; OUTPUT: carry set and a = the single card slot the foresight reveal occupies;
;         carry clear if nothing is being revealed.
; PRESERVES de, which RogueCardBlockForSlot depends on.
;
; The revealed slot is the one the next win will fill, which - because
; wBadgeSlotOrder is always densely packed from index 0 - is simply its first
; empty entry. Three things must hold: the player has foresight, a gym is
; queued rather than a route, and there is a slot left to fill at all.
;
; Single source of truth for "which slot", used by RogueCardBlockForSlot to
; choose a face, by RogueBlitCardBadges to choose a name strip, and by
; DrawBadges to decide which cell draws the name.
RogueCardRevealedSlot::
	push de
	ld a, 1
	call RogueGymDoorSlot      ; carry: door 1 is a gym door; b = revealed
	pop de
	jr nc, .none
	ld a, b
	and a
	jr z, .none
	jp RogueCardFirstEmptySlot
.none
	and a                      ; clear carry
	ret

; ============================================================
; RogueCardFirstEmptySlot
; OUTPUT: carry + a = the first empty card slot (the one the next win fills);
;         carry clear if all eight are earned. Clobbers c, hl.
; ============================================================
RogueCardFirstEmptySlot:
	ld hl, wBadgeSlotOrder
	ld c, 0
.scan
	ld a, [hli]
	and a
	jr z, .found
	inc c
	ld a, c
	cp NUM_BADGES
	jr c, .scan
	and a                      ; clear carry
	ret
.found
	ld a, c
	scf
	ret

; ============================================================
; RogueCardRevealedLeaderForSlot
; INPUT:  e = card slot (0-7), known to be unearned
; OUTPUT: carry + a = the leader whose face this slot shows; carry clear = "?"
; The first empty slot shows door 1's gym, the next one door 2's, each only
; while revealed. Door 2 and the last gym start hidden. Preserves e.
; ============================================================
RogueCardRevealedLeaderForSlot:
	push de
	call RogueCardFirstEmptySlot
	pop de
	ret nc
	ld c, a
	ld a, e
	sub c                      ; 0 = door 1's slot, 1 = door 2's
	jr c, .no
	cp 2
	jr nc, .no
	inc a                      ; door number
	push de
	call RogueGymDoorSlot      ; preserves de
	pop de
	ret nc
	dec b
	jr nz, .no                 ; b was 0: hidden
	push de
	call RogueCardLeaderForBadgeBit
	pop de
	scf
	ret
.no
	and a
	ret

; ============================================================
; RogueGymDoorSlot
; INPUT:  a = lobby door (1 or 2)
; OUTPUT: carry set if that door is a gym door this visit (gym next, a choice
;         latched, and for door 2 a second gym exists); then a = its badge
;         slot and b = 1 if revealed, 0 if hidden.
; Door 1 of a pair is always revealed; door 2 is revealed by the Psychic
; (BIT_GYM_CHOICE_REVEALED) or by entering its gym. Gym 8 uses the same reveal bit.
; The second gym of a back-to-back pair is always shown.
;
; Inside door 2's gym the two doors trade places: standing in it means the
; player took door 2, so that leader is the one being faced (no secret any more)
; and the one the next win records. Without the swap the card kept previewing
; door 1's leader in the slot that door 2's leader was about to fill. The test
; is hCurMap against door 2's gym map, the same one RogueGymChoiceMapLoad uses to
; point the badge at the gym entered, so the lobby (Psychic, door signs) and
; door 1's gym never swap.
; Preserves de and hl.
; ============================================================
RogueGymDoorSlot:
	push de
	ld e, a                    ; e = door
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_GYM_NEXT, a
	jr z, .no
	ld a, [wGymChoice]
	bit BIT_GYM_CHOICE_LATCHED, a
	jr z, .no
	ld c, a                    ; c = the latch
	and GYM_CHOICE_DOOR2_MASK
	rrca
	rrca
	rrca
	ld d, a                    ; d = door 2's slot
	ld a, c
	and GYM_CHOICE_DOOR1_MASK  ; a = door 1's slot
	cp d
	jr z, .single
	push bc
	ld b, a                    ; b = door 1's slot
	ld a, d
	call RogueSlotMap          ; a = door 2's gym map; preserves bc/de/hl
	ld c, a
	ldh a, [hCurMap]
	cp c
	ld a, b
	jr nz, .doorsInOrder
	ld a, d                    ; the entered gym plays door 1
	ld d, b                    ; and door 1's gym plays door 2
.doorsInOrder
	pop bc
	dec e
	jr nz, .door2
	ld b, 1                    ; door 1 of a pair: always revealed
	jr .yes
.door2
	ld a, d
.revealBit
	ld b, 0
	bit BIT_GYM_CHOICE_REVEALED, c
	jr z, .yes
	inc b
	jr .yes
.single
	dec e
	jr nz, .no                 ; one gym left: there is no door 2
	push bc                    ; preserve the reveal bit in c
	call MiniBossCountBadges   ; same bank, preserves d (the single slot)
	pop bc
	cp NUM_BADGES - 1
	ld a, d
	jr z, .revealBit
	ld b, 1                    ; second half of a pair
.yes
	pop de
	scf
	ret
.no
	pop de
	and a
	ret

; ============================================================
; RogueGymDoorInfoFar  (farcall, from the lobby Psychic and door signs, $3C)
; INPUT:  e = lobby door (1 or 2)
; OUTPUT: d = the leader class behind that door (0 = not a gym door), and
;         e = 1 if revealed, 0 if hidden. In d/e: Bankswitch destroys a/b/c/h/l.
; ============================================================
RogueGymDoorInfoFar::
	ld a, e
	call RogueGymDoorSlot
	ld d, 0
	ret nc
	push bc
	call RogueCardLeaderForBadgeBit ; a = class; clobbers de/hl
	pop bc
	ld d, a
	ld e, b
	ret

; ============================================================
; RogueCardRevealedSlotForDraw
; OUTPUT: e = door 1's revealed slot index, or $FF when nothing is revealed.
;
; Exists only so DrawBadges can ask the question across a farcall: it returns in
; e because Bankswitch destroys a/b/c/h/l on both sides.
;
; DrawBadges has to ask for itself rather than being handed the answer by
; RogueBlitCardBadges, even though the blit already computed it. wBadgeNameTile
; is the obvious place to pass it and is a TRAP: it shares a UNION with
; wTrainerInfoTextBoxWidth, which DrawTrainerInfo writes AFTER the blit runs, so
; anything left there would be overwritten before DrawBadges ever read it.
;
; Door 2's name (a revealed pair) is written into wTileMap here, before DrawBadges
; draws its rows: DrawBadges only ever writes ONE cell's name column (the one its
; countdown names), so this cell's survives, and DrawBadges itself (a floating
; section in a nearly full bank) needs no second countdown byte.
RogueCardRevealedSlotForDraw::
	call RogueCardSecondNameSlot
	jr nc, .doorOneOnly
	ld b, a                    ; b = slot 0-7
	and %11
	add a
	add a
	ld e, a
	ld d, 0                    ; de = 4 * column
	hlcoord 3, 11              ; slot 0's name column (DrawBadges' cell geometry)
	add hl, de
	bit 2, b
	jr z, .rowReady
	ld de, 3 * SCREEN_WIDTH    ; slots 4-7: the second badge row
	add hl, de
.rowReady
	ld a, CARD_NAME2_VRAM_TILE
	ld [hli], a
	inc a
	ld [hli], a
	inc a
	ld [hl], a
.doorOneOnly
	call RogueCardRevealedSlot
	ld e, $FF
	ret nc
	ld e, a
	ret

; ============================================================
; RogueCardSecondNameSlot
; OUTPUT: carry set and a = the slot that names door 2's leader (the slot after
;         door 1's); carry clear unless two gyms are offered and the Psychic has
;         revealed door 2. The same test RogueCardRevealedLeaderForSlot uses for
;         that slot's face, so face and name always agree.
; Clobbers bc, hl. Preserves de.
RogueCardSecondNameSlot:
	ld a, 2
	call RogueGymDoorSlot      ; preserves de; carry = door 2 exists (a pair)
	jr nc, .no
	dec b
	jr nz, .no                 ; b was 0: door 2 is still hidden
	push de
	call RogueCardFirstEmptySlot
	pop de
	ret nc
	inc a                      ; a pair means >= 2 unbeaten gyms, so this is <= 7
	cp NUM_BADGES
	ret
.no
	and a
	ret

; ============================================================
; RogueCardNextGymBadgeBit
; OUTPUT: carry set and a = badge bit (0-7) of the gym the player is queued to
;         enter; carry clear if the queued stage is a route, not a gym.
;
; _PickNextGym computes exactly this index, then discards it and keeps only the
; map id, so recover it by re-deriving every slot's map THE SAME WAY
; _PickNextGym does and matching wRogueMap. That costs no WRAM, which matters
; here: wRogueFlagsBitfield2 is now full and this does not deserve a fresh byte.
;
; FIXED 2026-09-25 (lobby Psychic work). This used to reverse-scan the Kanto-only
; GymMapByBadge, which is only right while the lineup is empty. Since Phase 7,
; slot i's map is GymMapForLeader(wRunGymLineup[i]), so the old scan named the
; wrong leader for any shuffled Kanto gym (Brock queued in slot 1 -> PEWTER_GYM
; -> "bit 0" -> slot 0's leader) and called every Johto gym "not a gym".
; Measured on a real rolled lineup: 7 of 8 queued gyms resolved wrongly. It had
; no visible effect only because nothing granted foresight until the Psychic.
; Slots map to distinct gyms (Koga and Janine share FUCHSIA_GYM, but the pool
; holds exactly one of them), so the first match is the only match.
;
; wRogueMap is the right source rather than either wLobbyDoorNStageMap: both
; doors default to it, and the bridge layer, the only thing that can repoint
; them on a gym cycle, still routes onward to wRogueMap after its gift.
;
; GymMapByBadge and GymMapForLeader live in random_stage_selection.asm, which
; shares SECTION "rogue" with this file, so these are in-bank BY CONSTRUCTION.
; If either file is ever moved, they move together or this needs far calls.
; PRESERVES de (RogueCardRevealedSlot's contract).
RogueCardNextGymBadgeBit::
	ld c, 0
.scan
	; a = slot c's gym this run: its lineup leader's gym, or the fixed Kanto
	; gym for an empty slot - _PickNextGym's .noLineup fallback, per slot.
	push de
	ld e, c
	ld d, 0
	ld hl, wRunGymLineup
	add hl, de
	ld a, [hl]
	and a
	jr z, .kantoSlot
	call GymMapForLeader       ; preserves bc and hl
	jr .gotSlotMap
.kantoSlot
	ld hl, GymMapByBadge
	add hl, de
	ld a, [hl]
.gotSlotMap
	pop de
	ld b, a
	ld a, [wRogueMap]
	cp b
	jr z, .found
	inc c
	ld a, c
	cp NUM_BADGES
	jr c, .scan
	and a                      ; clear carry: the queued stage is not a gym
	ret
.found
	ld a, c
	scf
	ret

; ============================================================
; RogueNextGymLeaderFar
; OUTPUT: e = trainer class of the leader behind the queued gym, or 0 if the
;         queued stage is not a gym.
;
; The farcall-safe face of RogueCardNextGymBadgeBit + RogueCardLeaderForBadgeBit
; for the lobby Psychic (engine/events/lobby_psychic.asm, bank $3C), which needs
; the same "who is next" answer the foresight reveal draws. Returns in e because
; Bankswitch destroys a/b/c/h/l on both sides.
RogueNextGymLeaderFar::
	ld e, 0
	call RogueCardNextGymBadgeBit
	ret nc
	call RogueCardLeaderForBadgeBit ; clobbers de, so e is written after
	ld e, a
	ret

; ============================================================
; RogueCardBlockForSlotFar
; INPUT:  e = card slot index (0-7)
; OUTPUT: e = RogueCardBlockForSlot's block for it
; The far entry for custom_functions/trainer_card_colors.asm. The resolver takes
; and returns a, which Bankswitch destroys on both sides; e survives it.
; (RogueCardEarnedSlotMask, which used to sit here, moved to that file to pay
; for these bytes: this bank is nearly full and the mask reads only WRAM.)
RogueCardBlockForSlotFar::
	ld a, e
	call RogueCardBlockForSlot
	ld e, a
	ret

; ============================================================
; RogueBlitCardBadges
; Copies the eight face/badge blocks this run's card needs into vChars2 tiles
; $20-$5F, one 8-tile block per slot. Replaces DrawTrainerInfo's single 64-tile
; copy, which could only ever produce the Kanto eight in bit order.
;
; MUST run with the LCD off - DrawTrainerInfo already brackets this with
; DisableLCD/EnableLCD. Syncs the slot array first so that opening the card
; inside a gym you just cleared shows the badge you just won.
RogueBlitCardBadges::
	call RogueSyncBadgeSlots
	ld c, 0                    ; c = slot index
.loop
	push bc
	ld a, c
	call RogueCardBlockForSlot
	call .BlockOffset          ; hl = block * CARD_TILES_PER_LEADER tiles
	ld de, GymLeaderFaceAndBadgeTileGraphics
	add hl, de
	pop bc
	push bc
	push hl                    ; stash source; the destination needs hl too
	ld a, c
	call .BlockOffset
	ld de, vChars2 tile $20
	add hl, de
	ld d, h
	ld e, l
	pop hl
	ld bc, CARD_TILES_PER_LEADER tiles
	ld a, BANK(GymLeaderFaceAndBadgeTileGraphics)
	call FarCopyData2
	pop bc
	inc c
	ld a, c
	cp NUM_BADGES
	jr c, .loop

	; The revealed leaders' names: door 1's into vChars2 tile CARD_NAME_VRAM_TILE,
	; and door 2's (a pair the Psychic revealed) into CARD_NAME2_VRAM_TILE. Two
	; 3-tile strips rather than one per slot - see CARD_NAME_TILES for why an
	; earned badge gets none.
	call RogueCardRevealedSlot
	ret nc
	ld de, vChars2 tile CARD_NAME_VRAM_TILE
	call .BlitName
	call RogueCardSecondNameSlot
	ret nc
	ld de, vChars2 tile CARD_NAME2_VRAM_TILE
	; fallthrough
; a = card slot, de = the strip's VRAM destination.
.BlitName
	push de
	call RogueCardBlockForSlot ; the face's block, so name and face always agree
	call .NameOffset
	ld de, LeaderNameTileGraphics
	add hl, de
	pop de
	ld bc, CARD_NAME_TILES tiles
	ld a, BANK(LeaderNameTileGraphics)
	jp FarCopyData2

; a -> hl = a * CARD_TILES_PER_LEADER tiles (128). The source block stride and
; the destination slot stride are both one block, so this serves both.
.BlockOffset
	ld h, 0
	ld l, a
	REPT 7
	add hl, hl
	ENDR
	ret

; a -> hl = a * CARD_NAME_TILES tiles (48). Not a power of two, so it is 32 + 16
; rather than a shift run. Clobbers de, which the caller reloads anyway.
.NameOffset
	ld h, 0
	ld l, a
	REPT 4
	add hl, hl
	ENDR
	ld d, h
	ld e, l                    ; de = a * 16
	add hl, hl                 ; hl = a * 32
	add hl, de                 ; hl = a * 48
	ret
