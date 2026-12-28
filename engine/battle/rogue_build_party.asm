; RogueBuildParty - the party spec resolver (Phase 2 of
; GYM_LEADER_EXPANSION_PLAN.md).
;
; Builds an enemy party from a declarative record instead of from an authored
; `db level, species, ...` list or GetRandRoster's rarity-class roll. Reached
; from ReadTrainer, which keeps both older paths as the fallback: this routine
; reports "no spec for this trainer" by returning carry clear, and the caller
; carries on exactly as before. That is what lets Phase 3 convert nineteen
; characters one round at a time.
;
; BANK CONTRACT. Every table this file walks with a plain [hli] is INCLUDEd into
; the same "Trainer Parties" section - see the block comment at that INCLUDE in
; main.asm - and the ASSERTs at the bottom of this file fail the build if any of
; them drifts out of the bank. The cross-bank helpers it needs are reached by
; farcall, and every one of those was checked against the rule that Bankswitch
; destroys a, b, c, h and l on BOTH legs of a farcall and spares only d, e and
; the flags (see the `project_farcall_bc_clobber_bug_class` note): the helpers
; used here either take their input from WRAM or pass it in de.

; ===========================================================================
; RogueBuildParty
;
; INPUT:  wTrainerClass, wTrainerNo. The enemy party count and terminator have
;         already been reset by ReadTrainer.
; OUTPUT: carry SET   - a spec existed and the enemy party is built
;         carry CLEAR - no spec; the caller must use the authored path
; CLOBBERS: everything. The caller holds no live registers across this call.
; ===========================================================================
RogueBuildParty::
	call PartyGenFindSpec
	ret nc
	ld a, l
	ld [wPartyGenSpecPtr], a
	ld a, h
	ld [wPartyGenSpecPtr + 1], a
; Test entry: a PyBoy test writes wPartyGenSpecPtr and empties the enemy party,
; then calls here to build a spec no (class, wTrainerNo) reaches - the Phase 2
; worked examples FalknerSpec2/3 since gym 1 lost its authored hole.
RogueBuildPartyFromSpecPtr::
	call PartyGenSpecHeader

; n_mons is clamped ONCE, here, into wPartyGenNMons, and every later reader
; takes it from there rather than from the spec header. Two reasons: the clamp
; then cannot be forgotten at one of the three read sites (it used to be
; repeated in PartyGenPickFreeSlot and open-coded again in this loop), and
; Phase 5's RogueApplyMixToParty can drive the same machinery with a count that
; has no spec header to come from.
	ld a, [hl]                     ; n_mons
	cp PARTY_LENGTH + 1
	jr c, .countOk
	ld a, PARTY_LENGTH
.countOk
	ld [wPartyGenNMons], a

	call PartyGenAssignSources
	call PartyGenPreRollAce

	xor a
	ld [wPartyGenSlot], a
.slotLoop
	ld a, [wPartyGenNMons]
	ld b, a
	ld a, [wPartyGenSlot]
	cp b
	jr nc, .done                   ; slot index reached n_mons
	call PartyGenBuildSlot
	ld a, [wPartyGenSlot]
	inc a
	ld [wPartyGenSlot], a
	jr .slotLoop
.done
	scf
	ret

; ===========================================================================
; PartyGenFindSpec
;
; OUTPUT: carry SET -> hl = the spec record for (wTrainerClass, wTrainerNo)
;         carry CLEAR -> no spec
;
; Three separate ways to say "no spec", all of which mean "use the authored
; path": the class has no spec list at all, wTrainerNo is outside the list, or
; the list entry is a `dw 0` hole. The hole is what lets one class mix authored
; and generated teams across its wTrainerNo range.
; ===========================================================================
PartyGenFindSpec:
; The stage-event classes are also vanilla map trainers (Saffron Gym's
; Psychics, the Mansion Burglars) whose set number is not a round; they only
; use their specs on a Wild Area map. Nothing is live yet, so the farcall's
; clobbers are free; carry survives it.
	farcall StageEventSpecAllowed
	jr nc, .noSpec
	call PartyGenSpecIndex
	and a
	jr z, .noSpec                  ; the index is 1-based; 0 is never a spec
	ld e, a                        ; e = index, kept to the range check
	ld a, [wTrainerClass]
	and a
	jr z, .noSpec
	dec a
	add a                          ; * 2; class ids stop well below $80, no carry
	ld c, a
	ld b, 0
	ld hl, PartySpecPointers
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld a, h
	or l
	jr z, .noSpec                  ; class has no spec list

	ld a, [hli]                    ; entry count
	ld b, a
	ld a, e
	cp b
	jr z, .inRange
	jr nc, .noSpec                 ; index past the end of the list
.inRange
	dec a                          ; 1-based index -> 0-based
	add a                          ; * 2
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld a, h
	or l
	jr z, .noSpec                  ; `dw 0` hole
	scf
	ret
.noSpec
	xor a                          ; also clears carry
	ret

; OUTPUT: a = the 1-based index into the class's spec list. CLOBBERS b.
;
; wTrainerNo for every class but the five mini-bosses, whose list is keyed on
; the ROUND (party roster Phase 4, 2026-10-07): RogueBattleRound + 1, 1-9. Their
; wTrainerNo is the stage object's or Victory Road's set number (1-3) and says
; nothing about the round, so the round is taken from wBattleCount here, at
; battle time, the way the old BuildMiniBossTeam took its levels. One place
; for it, so no caller that hands a mini-boss a set number can pick the tier.
PartyGenSpecIndex:
	ld a, [wTrainerClass]
	cp RIVAL_MINIBOSS
	jr z, .round
	cp GIOVANNI_MINIBOSS
	jr z, .round
	cp KARATE_MINIBOSS
	jr c, .byNumber
	cp GREEN_MINIBOSS + 1          ; KARATE, RED, GREEN are contiguous
	jr c, .round
.byNumber
	ld a, [wTrainerNo]
	ret
.round
	call RogueBattleRound          ; b = round index 0-8
	ld a, b
	inc a
	ret

; hl = the current spec record. Re-read rather than cached; see wPartyGenSpecPtr.
PartyGenSpecHeader:
	ld a, [wPartyGenSpecPtr]
	ld l, a
	ld a, [wPartyGenSpecPtr + 1]
	ld h, a
	ret

; hl = this spec's MovesetMixTable row.
PartyGenMixRow:
	call PartyGenSpecHeader
	ld bc, 4
	add hl, bc
	ld a, [hl]                     ; mix id
	ld hl, MovesetMixTable
	ld bc, MIX_ENTRY_SIZE
	jp AddNTimes

; ===========================================================================
; PartyGenAssignSources
;
; Fills wPartyGenSlotSource with one MSRC_* per slot, once, before any mon is
; built. Three claims in priority order:
;
;   1. A slot override naming a source (BIT_POVR_SOURCE) or literal moves
;      (BIT_POVR_MOVES) claims its slot outright. An override that pins only a
;      species does NOT claim the slot's source - it still takes a quota, which
;      is what makes "this exact species, but roll its moveset" expressible.
;   2. BIT_PSPEC_ACE_LAST claims the last slot for the strongest source the mix
;      names, and spends that source's quota. "Strongest" is the highest MSRC_*
;      with a nonzero quota, which works because the MSRC_* order in
;      party_spec_constants.asm is ascending in power by construction.
;   3. The remaining quotas are shuffled across the slots still unassigned,
;      STRONGEST SOURCE FIRST. A mix that asks for more units than the team
;      has free slots therefore drops its weakest units, never its curated
;      sets - the row's intent survives a small team.
;
; Anything left over takes the mix row's fallback column. MSRC_LEARNSET there
; is free: AddPartyMon's `predef WriteMonMoves` already produces exactly that.
; ===========================================================================
PartyGenAssignSources:
; Mark every slot unassigned. $FF, not MSRC_LEARNSET, so the quota shuffle can
; tell "nobody claimed this" from "deliberately vanilla".
	ld hl, wPartyGenSlotSource
	ld b, PARTY_LENGTH
	ld a, $FF
.clearLoop
	ld [hli], a
	dec b
	jr nz, .clearLoop
	ld a, $FF
	ld [wPartyGenAceSource], a     ; $FF = the ace rule did not claim a source

; --- claim 1: slot overrides that name a source or literal moves ---
	call PartyGenSpecHeader
	ld bc, PARTY_SPEC_HEADER_SIZE
	add hl, bc
.overrideLoop
	ld a, [hl]
	cp PARTY_SPEC_OVERRIDES_END
	jr z, .overridesDone
	ld b, a                        ; b = slot index
	inc hl
	ld a, [hli]                    ; a = flags, hl -> first field
	ld c, a
	push hl
	push bc
	bit BIT_POVR_MOVES, c
	jr z, .noLiteralMoves
	ld a, MSRC_EXPLICIT            ; literal moves imply the explicit source
	jr .claimSlot
.noLiteralMoves
	bit BIT_POVR_SOURCE, c
	jr z, .noSourceClaim
; Read the MSRC_* byte out of the override. b is the field index wanted and is
; preserved by PartyGenFieldPtr, so it has to be loaded after b's slot-index use
; above is saved on the stack.
	ld b, BIT_POVR_SOURCE
	call PartyGenFieldPtr
	jr nc, .noSourceClaim
	ld a, [hl]
	jr .claimSlot
.noSourceClaim
	pop bc
	pop hl
	jr .skipOverride
.claimSlot
	ld d, a                        ; d = source to store
	pop bc                         ; b = slot index
	ld a, b
	cp PARTY_LENGTH
	jr nc, .claimOutOfRange        ; ignore a malformed slot index rather than
	ld hl, wPartyGenSlotSource     ; scribbling past the array
	ld c, a
	ld b, 0
	add hl, bc
	ld [hl], d
.claimOutOfRange
	pop hl
.skipOverride
; hl -> this override's first field byte; skip the fields to reach the next
; override. The flag byte is re-read from hl - 1.
	dec hl
	ld a, [hl]
	inc hl
	call PartyGenSkipFields
	jr .overrideLoop
.overridesDone

; --- claim 2: the ace ---
	call PartyGenSpecHeader
	ld bc, 5
	add hl, bc
	bit BIT_PSPEC_ACE_LAST, [hl]
	jr z, .quotas
	ld a, [wPartyGenNMons]         ; already clamped to PARTY_LENGTH
	and a
	jr z, .quotas
	dec a                          ; last slot index
	ld c, a
	ld b, 0
	ld hl, wPartyGenSlotSource
	add hl, bc
	ld a, [hl]
	inc a                          ; was it $FF?
	jr nz, .quotas                 ; an override already claimed the ace slot
; Walk the quota columns from the strongest end and take the first nonzero.
	push hl                        ; the ace's slot-source byte
	call PartyGenMixRow
	ld bc, NUM_MSRC_QUOTAS - 1
	add hl, bc                     ; hl -> the last quota column
	ld b, NUM_MSRC_QUOTAS - 1      ; b = the MSRC_* that column stands for
.aceScan
	ld a, [hl]
	and a
	jr nz, .aceFound
	ld a, b
	and a
	jr z, .aceNone                 ; the mix names no source at all
	dec b
	dec hl
	jr .aceScan
.aceFound
; The quota this source spends on the ace is charged in WRAM, NOT by
; decrementing the table. `ld [hl], a` here would write into MovesetMixTable,
; which sits at $4Exx in a ROMX bank - and a write to $4000-$5FFF on MBC3 is the
; RAM-bank / RTC select register. It does not store anything; it silently
; repoints SRAM, and the damage shows up later somewhere else entirely.
	ld a, b
	ld [wPartyGenAceSource], a
	pop hl
	ld [hl], a
	jr .quotas
.aceNone
	pop hl

; --- claim 3: shuffle the remaining quotas across unassigned slots ---
; For each source, strongest (MSRC_SET) down to MSRC_LEARNSET, for each unit of
; its quota, pick a random still-unassigned slot. Bounded: the outer walk is
; NUM_MSRC_QUOTAS x PARTY_LENGTH, and a quota unit that finds no free slot is
; dropped (the mix overflowed the team) - and because the walk runs strongest
; first, what is dropped is the weakest of the row's units.
.quotas
	ld d, NUM_MSRC_QUOTAS - 1      ; d = source id
.quotaSourceLoop
	call PartyGenMixRow
	ld c, d
	ld b, 0
	add hl, bc
	ld e, [hl]                     ; e = this source's quota
; Charge the ace's unit against this register copy. See .aceFound for why it
; cannot be charged against the table itself.
	ld a, [wPartyGenAceSource]
	cp d
	jr nz, .quotaUnitLoop
	ld a, e
	and a
	jr z, .quotaUnitLoop
	dec e
.quotaUnitLoop
	ld a, e
	and a
	jr z, .quotaNextSource
	push de
	call PartyGenPickFreeSlot      ; hl -> a free slot byte, carry set if any
	pop de
	jr nc, .quotaNextSource        ; team is full; drop the rest of this quota
	ld [hl], d
	dec e
	jr .quotaUnitLoop
.quotaNextSource
	ld a, d
	and a
	jr z, .quotasDone              ; MSRC_LEARNSET (0) was the last column
	dec d
	jr .quotaSourceLoop
.quotasDone

; --- anything still unclaimed takes the row's fallback source ---
	call PartyGenMixRow
	ld bc, MIX_FALLBACK_OFFSET
	add hl, bc
	ld d, [hl]                     ; d = fallback MSRC_*
	ld hl, wPartyGenSlotSource
	ld b, PARTY_LENGTH
.defaultLoop
	ld a, [hl]
	inc a
	jr nz, .defaultNext
	ld [hl], d
.defaultNext
	inc hl
	dec b
	jr nz, .defaultLoop
	ret

; ===========================================================================
; PartyGenPickFreeSlot
;
; OUTPUT: carry SET -> hl points at an unassigned ($FF) byte of
;         wPartyGenSlotSource, chosen uniformly among those within n_mons
;         carry CLEAR -> no slot is free
;
; Count then select, the same two-pass shape _PickNextGym uses for badge bits,
; so the choice is uniform without needing a retry loop.
; ===========================================================================
PartyGenPickFreeSlot:
	ld a, [wPartyGenNMons]         ; already clamped to PARTY_LENGTH
	ld e, a                        ; e = slots in play
	and a
	jr z, .none

	ld hl, wPartyGenSlotSource
	ld b, e
	ld c, 0                        ; c = free slots found
.countLoop
	ld a, [hli]
	inc a
	jr nz, .countNext
	inc c
.countNext
	dec b
	jr nz, .countLoop

	ld a, c
	and a
	jr z, .none
	call Rangerandom               ; a = 0 .. c-1, HOME, preserves bc/de
	ld c, a

; Bounded by the array length. Rangerandom's result is in range for the count
; measured above, so the bound is unreachable today - but an unbounded scan for
; a $FF byte would, if that ever stopped holding, walk out of the 6-byte array
; and hand the caller a pointer into the rest of the union for `ld [hl], d` to
; write through. A wild WRAM write is not the failure mode to leave latent in a
; routine this small.
	ld hl, wPartyGenSlotSource
	ld b, PARTY_LENGTH
.selectLoop
	ld a, [hl]
	inc a
	jr nz, .selectNext
	ld a, c
	and a
	jr z, .found
	dec c
.selectNext
	inc hl
	dec b
	jr nz, .selectLoop
	xor a                          ; ran out of array: report no free slot
	ret
.found
	scf
	ret
.none
	xor a
	ret

; ===========================================================================
; PartyGenFieldPtr
;
; Locates one optional field inside a slot override.
;
; INPUT:  hl = the override's first field byte
;         c  = the override's flag byte
;         b  = the BIT_POVR_* index wanted
; OUTPUT: carry SET -> hl = that field's first byte
;         carry CLEAR -> the field is absent
; CLOBBERS: af, c, de, hl. PRESERVES b.
;
; Fields are stored in bit order, so the offset of field b is the sum of the
; widths of the present fields below it. PartySpecOverrideFieldWidths supplies
; the widths, which is why adding a field costs one const and one table row and
; nothing else.
;
; The width is added to l with an explicit carry into h rather than through
; `add hl, bc`, because bc is holding the target index and the shifting flag
; byte - de is needed to index the width table itself.
; ===========================================================================
PartyGenFieldPtr:
	ld e, 0                        ; e = bit cursor
.loop
	ld a, e
	cp b
	jr z, .atTarget
	srl c                          ; test bit `e` of the original flags
	jr nc, .next
	push hl
	ld hl, PartySpecOverrideFieldWidths
	ld d, 0
	add hl, de
	ld a, [hl]
	pop hl
	add a, l
	ld l, a
	jr nc, .next
	inc h
.next
	inc e
	jr .loop
.atTarget
	srl c
	ret nc                         ; field absent
	scf
	ret

; ===========================================================================
; PartyGenSkipFields
;
; INPUT:  a = an override's flag byte, hl = its first field byte
; OUTPUT: hl = the byte after the last field, i.e. the next override
; CLOBBERS: af, bc, de, hl
; ===========================================================================
PartyGenSkipFields:
	ld c, a
	ld e, 0
.loop
	ld a, e
	cp NUM_POVR_FIELDS
	ret nc
	srl c
	jr nc, .next
	push hl
	ld hl, PartySpecOverrideFieldWidths
	ld d, 0
	add hl, de
	ld a, [hl]
	pop hl
	add a, l
	ld l, a
	jr nc, .next
	inc h
.next
	inc e
	jr .loop

; ===========================================================================
; PartyGenBuildSlot
;
; Builds the one mon for slot [wPartyGenSlot]: resolve species and form,
; resolve level, evolve if it came from the pool, create it, then apply its
; assigned moveset source.
; ===========================================================================
PartyGenBuildSlot:
; --- level, before the species roll: ScaleTrainer_evolution needs it ---
	call PartyGenResolveLevel
	ld c, PARTY_GEN_MAX_RETRIES
	push bc

; --- species and form ---
.speciesRetry
	call PartyGenResolveSpecies    ; sets wCurPartySpecies, carry set if pinned
	push af                        ; remember whether it was pinned

; A pinned species is NOT evolved. Evolving it would defeat the pin, which is
; the whole point of BIT_POVR_SPECIES - an author writing PIDGEOT at level 17
; means Pidgeot, not "whatever Pidgeot evolves into by then".
	jr nc, .poolDrawn
; The one pin that IS evolved: RIVAL_STARTER_PLACEHOLDER becomes this run's
; wRivalStarter, promoted by the same rule every authored rival team uses
; (ScaleTrainer_evolution), so a spec-built rival keeps his starter as the ace.
; A no-op for every other pinned species. wCurEnemyLevel is already resolved
; above, and the pinned-carry is safe on the stack.
	farcall PatchRivalStarterSpecies
	jr .noEvolve
.poolDrawn
; A POOL_FORM_KEEP entry (a gym ace) is used as written, exactly like a pin.
; This also turns its form spec back into an ordinary one for ResolveForm.
	call PartyGenTakeKeepFlag
	jr c, .noEvolve
; wSpawnForm is the entry's form spec. A PINNED form (a literal 1..3) evolves
; through its OWN list, exactly as the player's does (FORM_EVOLUTION_LISTS_PLAN.md):
; an empty list - Sandy Shocks, Scream Tail - stays put, and the form the line
; ends on is written back as the literal spec PartyGenResolveForm passes through.
; A POOL_FORM_ROLL or POOL_FORM_BASE entry evolves as its base species (a rolled
; form is only chosen after this); plain Farfetch'd's list is empty, so it stays.
	ld a, [wSpawnForm]
	cp POOL_FORM_ROLL
	jr z, .baseSpeciesLine
	and a
	jr z, .baseSpeciesLine
	ld e, a
	ld a, [wCurPartySpecies]
	ld d, a
	farcall EvolvePoolMon          ; d/e out; publishes wCurPartySpecies
	ld a, e
	ld [wSpawnForm], a             ; a literal index again, 0 if it left the form
	jr .noEvolve
.baseSpeciesLine
	ld a, [wCurPartySpecies]
	ld d, a
	farcall ScaleTrainer_evolution ; d = species in; publishes the promoted one
.noEvolve
	pop af                        ; pinned species bypass duplicate preferences
	jr c, .resolvedForm
; Split evolutions can differ from the earlier candidate probe. Check the
; actual chosen species, retrying within the same bounded preference policy.
	call PartyGenSpecHeader
	ld bc, 5
	add hl, bc
	bit BIT_PSPEC_NO_DUPES, [hl]
	jr z, .poolForm
	call PartyGenSpeciesAlreadyUsed
	jr nc, .poolForm
	pop bc
	dec c
	push bc
	jr nz, .speciesRetry
; Respect future pins even when the active pool runs out of families.
	ld hl, .reserves
.reserve
	ld a, [hli]
	ld [wCurPartySpecies], a
	push hl
	call PartyGenSpeciesAlreadyUsed
	pop hl
	jr c, .reserve
	xor a
	ld [wSpawnForm], a
	jr .poolForm
.reserves
	db FARFETCHD, TANGELA, LICKITUNG, DROWZEE, KRABBY, PSYDUCK
.poolForm
	and a                         ; carry clear = resolve the pool form spec
.resolvedForm
	pop bc                        ; discard retry counter, preserving carry

; --- form ---
; wCurPartySpecies is FINAL here, after any evolution step, which matters
; because a form record is keyed to the species that carries the sprite: rolling
; before the evolve would ask for (EXEGGCUTE, 1), which does not exist, instead
; of (EXEGGUTOR, 1), which does.
	push af                        ; carry = pinned by an override
	call PartyGenResolveForm
	pop af
	call nc, PartyGenTypeDemandKeepsForm ; pool draws only

; --- Challenge 11: the ace may become a legendary ---
; After the form, because the swap rewrites wSpawnForm, and before AddPartyMon,
; which is the creation the species must be final for.
	farcall PartyGenLegendaryBossAce ; custom_functions/party_gen_aces.asm

; --- create it ---
; wSpawnForm is written immediately before AddPartyMon and nothing between them
; creates a mon, which is the "write wSpawnForm only just before a creation"
; rule holding by construction. AddPartyMon folds the form into this mon's own
; MON_CATCH_RATE bits 5-6 and clears wSpawnForm again.
	ld a, ENEMY_PARTY_DATA
	ld [wMonDataLocation], a
	call AddPartyMon

; --- moveset ---
	call PartyGenApplyMoveset
	farjp PartyGenKeepLegendaryMoves

; ===========================================================================
; PartyGenResolveLevel
;
; wCurEnemyLevel = an override's absolute level, else base_level + slot * step
; with a signed step, clamped to 1..MAX_LEVEL. Then the existing witch and
; difficulty modifiers run, exactly as the authored path does.
; ===========================================================================
PartyGenResolveLevel:
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	jr nc, .fromSpec
	ld b, BIT_POVR_LEVEL
	call PartyGenFieldPtr
	jr nc, .fromSpec
	ld a, [hl]
	jr .gotLevel
.fromSpec
	call PartyGenSpecHeader
	inc hl
	ld a, [hli]                    ; base level
	ld d, a
	ld a, [hl]                     ; level step, signed
	ld e, a
	ld a, [wPartyGenSlot]
	ld b, a
	ld a, d
.stepLoop
	ld d, a
	ld a, b
	and a
	jr z, .stepDone
	ld a, d
	add e                          ; a signed step just wraps, which is correct
	dec b
	jr .stepLoop
.stepDone
	ld a, d
.gotLevel
; Clamp. A negative step can walk a late slot below 1, and ENEMY_MAX_LEVEL is
; the ceiling every enemy level path respects (RogueApplyDifficulty clamps again).
	and a
	jr nz, .notZero
	inc a
.notZero
IF ENEMY_MAX_LEVEL < 255
	cp ENEMY_MAX_LEVEL + 1
	jr c, .inRange
	ld a, ENEMY_MAX_LEVEL
.inRange
ENDC
	ld [wCurEnemyLevel], a
	farcall RogueApplyTrainerLevelModifiers
	ret

; ===========================================================================
; PartyGenResolveSpecies
;
; OUTPUT: wCurPartySpecies set; carry SET if the species was PINNED by an
;         override (so the caller must not evolve it), carry CLEAR if it came
;         from the pool.
; ===========================================================================
PartyGenResolveSpecies:
; The last slot takes the ace PartyGenPreRollAce drew up front, if any. It
; returns as a pool draw (carry clear), so a keep entry still skips evolution.
	ld a, [wPartyGenAceSpecies]
	and a
	jr z, .notPreRolled
	ld a, [wPartyGenNMons]
	dec a
	ld b, a
	ld a, [wPartyGenSlot]
	cp b
	jr nz, .notPreRolled
	ld a, [wPartyGenAceSpecies]
	ld [wCurPartySpecies], a
	ld a, [wPartyGenAceForm]
	ld [wSpawnForm], a
	xor a                          ; consume the reservation before checking this slot
	ld [wPartyGenAceSpecies], a
	and a                          ; carry clear = from the pool
	ret
.notPreRolled
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	jr nc, PartyGenRollFromPool
	ld b, BIT_POVR_SPECIES
	call PartyGenFieldPtr
	jr nc, PartyGenRollFromPool
	ld a, [hl]
	ld [wCurPartySpecies], a
	scf
	ret

; ===========================================================================
; PartyGenRollFromPool
;
; Rolls a species from the spec's pool, honouring the active species groups and
; BIT_PSPEC_NO_DUPES.
;
; A pool is three contiguous runs (Kanto, Johto, Time Warp) with one count each.
; Only the runs whose group bit is active this run are eligible, so a pool
; shrinks to the player's unlock state without a per-entry group byte. The
; eligible runs are not contiguous in general - Johto off with Time Warp on is a
; legal state - so the draw is "roll within the total, then walk the runs
; subtracting", which is three iterations, not a scan.
; ===========================================================================
PartyGenRollFromPool:
	ld c, PARTY_GEN_MAX_RETRIES
.retry
	push bc
	call PartyGenDrawFromPool      ; wCurPartySpecies set, carry set on success
	pop bc
	jr nc, .giveUp
	push bc
	call PartyGenPoolCandidateOk   ; carry set = passes every filter
	pop bc
	jr c, .accept
	dec c
	jr nz, .retry
; Retries exhausted. The LAST draw stands: it is a real member of the pool and
; only failed a preference (a duplicate, a rarity or type filter), so it is a
; strictly better answer than refusing to build the slot. Bounded-then-accept,
; the same shape the moveset sampler uses, and for the same reason: a pool
; smaller than the team size or a filter no pool member satisfies must degrade,
; never spin. Before settling, a slot on the spec's own pool gets one pass at
; the off-type pool, if the spec names one.
	call PartyGenTryOffTypeFallback
.accept
	xor a                          ; carry clear = came from the pool
	ret
.giveUp
; No eligible entry at all - an empty pool, or every run's group locked. Fall
; back to the pool's first entry, unfiltered, so wCurPartySpecies cannot be left
; holding whatever the previous mon used.
	call PartyGenPoolList
	ld a, [hl]
	ld [wCurPartySpecies], a
	xor a
	ld [wSpawnForm], a
	xor a
	ret

; ===========================================================================
; PartyGenPreRollAce
;
; If the last slot draws from a pool of its OWN (a BIT_POVR_POOL override,
; i.e. a banded gym leader's ace) and is not a species pin, draw it now, before
; any other slot, into wPartyGenAceSpecies/wPartyGenAceForm. The other slots
; then dedupe against it (PartyGenSpeciesAlreadyUsed), so fodder that would
; evolve into the chosen ace is rerolled instead of the ace running out of
; unused choices. Measured before this: a Kanto Brock gym 8 team whose fodder
; took Golem, Rhydon and Omastar left the ace a second Kabutops.
;
; Ace pools are POOL_FORM_KEEP, so the draw needs no level: it is deduped and
; fielded as drawn. The party is empty here, so nothing can reject it but the
; uber/rarity/type filters.
; ===========================================================================
PartyGenPreRollAce:
	xor a
	ld [wPartyGenAceSpecies], a
	ld a, [wPartyGenNMons]
	and a
	ret z
	dec a
	ld b, a
; No push/pop around this call: it PRESERVES b and returns the override's flags
; in c, which PartyGenFieldPtr needs. A `pop bc` here used to overwrite c with a
; stale value, so the species-pin test read garbage flags and usually bailed:
; the ace was never pre-rolled, the fodder could not dedupe against it, and the
; ace slot drew last from its own small pool, already used up by the fodder
; (measured 2026-11-22: Bruno 7/96 teams with two Hitmontop or two Machamp).
	call PartyGenFindOverrideForSlot
	ret nc                         ; no override on the last slot
	push bc                        ; b = the last slot, c = its flags
	ld b, BIT_POVR_SPECIES
	call PartyGenFieldPtr
	pop bc
	ret c                          ; a species pin: built as today
	call PartyGenSlotPoolOverride  ; b = the last slot
	ret nc                         ; no pool of its own
	ld a, [wPartyGenNMons]
	dec a
	ld [wPartyGenSlot], a
	call PartyGenRollFromPool
	ld a, [wCurPartySpecies]
	ld [wPartyGenAceSpecies], a
	ld a, [wSpawnForm]
	ld [wPartyGenAceForm], a
	ret

; ===========================================================================
; PartyGenTryOffTypeFallback
;
; Called when a slot's retries are exhausted. If the slot draws from the spec's
; OWN pool and the spec names an off-type pool (a BIT_POVR_POOL override on
; PARTY_GEN_OFFTYPE_SLOT), retry the slot from the off-type pool with the same
; bounded loop. The draw is made with wPartyGenSlot temporarily set to the
; pseudo-slot, which is what makes PartyGenPoolEntry resolve the off-type pool
; and the rarity/type lookups find no demands. If that pool is empty for the
; active groups, or every draw from it fails too, the original last draw is put
; back: an on-type duplicate beats an off-type duplicate.
;
; OUTPUT: wCurPartySpecies/wSpawnForm = the draw to build. CLOBBERS everything.
; ===========================================================================
PartyGenTryOffTypeFallback:
	ld a, [wPartyGenSlot]
	cp PARTY_GEN_OFFTYPE_SLOT
	ret z                          ; already the fallback
	call PartyGenSlotPoolId
	ld b, a
	call PartyGenSpecHeader
	inc hl
	inc hl
	inc hl
	ld a, [hl]                     ; the spec's own pool
	cp b
	ret nz                         ; an ace or off-type slot keeps its own result
	ld b, PARTY_GEN_OFFTYPE_SLOT
	call PartyGenSlotPoolOverride
	ret nc                         ; no off-type pool in this spec

	ld a, [wCurPartySpecies]
	push af
	ld a, [wSpawnForm]
	push af
	ld a, [wPartyGenSlot]
	push af
	ld a, PARTY_GEN_OFFTYPE_SLOT
	ld [wPartyGenSlot], a
	ld c, PARTY_GEN_MAX_RETRIES
.retry
	push bc
	call PartyGenDrawFromPool
	pop bc
	jr nc, .keepOriginal           ; nothing eligible in the off-type pool
	push bc
	call PartyGenPoolCandidateOk
	pop bc
	jr c, .took
	dec c
	jr nz, .retry
.keepOriginal
	pop af
	ld [wPartyGenSlot], a
	pop af
	ld [wSpawnForm], a
	pop af
	ld [wCurPartySpecies], a
	ret
.took
	pop af
	ld [wPartyGenSlot], a
	pop af                         ; discard the saved on-type draw
	pop af
	ret

; ===========================================================================
; PartyGenSlotPoolOverride
;
; INPUT:  b = slot index (or PARTY_GEN_OFFTYPE_SLOT)
; OUTPUT: carry SET -> a = the pool id that slot's BIT_POVR_POOL override names
;         carry CLEAR -> no such override
; CLOBBERS: af, bc, de, hl
; ===========================================================================
PartyGenSlotPoolOverride:
	call PartyGenFindOverrideForSlot
	ret nc
	ld b, BIT_POVR_POOL
	call PartyGenFieldPtr
	ret nc
	ld a, [hl]
	scf
	ret

; ===========================================================================
; PartyGenSlotPoolId
;
; OUTPUT: a = the pool id slot [wPartyGenSlot] draws from:
;   1. its own BIT_POVR_POOL override (a gym ace), else
;   2. the off-type pool, if this is the round variant's off-type slot, else
;   3. the spec header's pool.
; CLOBBERS: af, bc, de, hl
; ===========================================================================
PartyGenSlotPoolId:
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenSlotPoolOverride
	ret c
; Is this the off-type slot? slot = (wTrainerNo - 1) mod 3, capped at
; n_mons - 2 so the ace slot can never be taken.
	ld a, [wPartyGenNMons]
	sub 2
	jr c, .header                  ; a 1-mon team has no off-type slot
	ld c, a                        ; c = the highest slot allowed
	ld a, [wTrainerNo]
	dec a
.mod3
	cp 3
	jr c, .gotVariant
	sub 3
	jr .mod3
.gotVariant
	cp c
	jr c, .capped
	ld a, c
.capped
	ld b, a
	ld a, [wPartyGenSlot]
	cp b
	jr nz, .header
	ld b, PARTY_GEN_OFFTYPE_SLOT
	call PartyGenSlotPoolOverride
	ret c
.header
	call PartyGenSpecHeader
	inc hl
	inc hl
	inc hl
	ld a, [hl]
	ret

; ===========================================================================
; PartyGenFormSpecKeeps
;
; INPUT:  a = a pool entry's form spec
; OUTPUT: carry SET if it carries POOL_FORM_KEEP (use the species as written).
;         a PRESERVED.
; POOL_FORM_ROLL ($FF) has bit 6 set too and is NOT a keep spec.
; ===========================================================================
PartyGenFormSpecKeeps:
	cp POOL_FORM_ROLL
	jr z, .no
	bit POOL_FORM_KEEP_BIT, a
	jr z, .no
	scf
	ret
.no
	and a
	ret

; ===========================================================================
; PartyGenSpecPinnedForm
;
; INPUT:  a = a pool entry's form spec
; OUTPUT: a = the form index it pins (POOL_FORM_KEEP | n and a literal n both
;         give n), 0 for POOL_FORM_ROLL / POOL_FORM_ROLL_KEEP / POOL_FORM_BASE
; ===========================================================================
PartyGenSpecPinnedForm:
	cp POOL_FORM_ROLL
	jr z, .none
	cp POOL_FORM_ROLL_KEEP
	jr z, .none
	ASSERT NUM_FORM_SLOTS <= %11
	and %11                        ; drops POOL_FORM_KEEP
	ret
.none
	xor a
	ret

; ===========================================================================
; PartyGenHeaderHasType
;
; INPUT:  d = a type
; OUTPUT: Z if wMonHType1 or wMonHType2 is that type
; CLOBBERS: a
; ===========================================================================
PartyGenHeaderHasType:
	ld a, [wMonHType1]
	cp d
	ret z
	ld a, [wMonHType2]
	cp d
	ret

; ===========================================================================
; PartyGenTypeDemandKeepsForm
;
; A BIT_POVR_TYPE slot is filtered before its form is known (the form is
; resolved after the evolution step). A form that resolves afterwards can drop
; the demanded type - an Eevee branch is a FORM of Jolteon, and Espeon is
; Psychic - so if the resolved form lacks the type, field the base species,
; which is what the filter judged. Pool draws only; a pinned form is the
; author's call.
; CLOBBERS: af, bc, de, hl
; ===========================================================================
PartyGenTypeDemandKeepsForm:
	ld a, [wSpawnForm]
	and a
	ret z                          ; base species: the filter already judged it
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	ret nc
	ld b, BIT_POVR_TYPE
	call PartyGenFieldPtr
	ret nc
	ld d, [hl]                     ; d = the demanded type
	ld a, [wCurPartySpecies]
	ld [wCurSpecies], a
	ld [wFormContextSpecies], a
	ld a, [wSpawnForm]
	ld [wFormContextForm], a
	push de
	call GetMonHeader
	pop de
	call PartyGenHeaderHasType
	ret z
	xor a
	ld [wSpawnForm], a
	ret

; ===========================================================================
; PartyGenTakeKeepFlag
;
; OUTPUT: carry SET if wSpawnForm held a keep spec; it is rewritten as the
;         ordinary spec PartyGenResolveForm expects (POOL_FORM_ROLL_KEEP ->
;         POOL_FORM_ROLL, POOL_FORM_KEEP | n -> n).
; CLOBBERS: af
; ===========================================================================
PartyGenTakeKeepFlag:
	ld a, [wSpawnForm]
	call PartyGenFormSpecKeeps
	ret nc
	cp POOL_FORM_ROLL_KEEP
	jr nz, .literal
	ld a, POOL_FORM_ROLL
	jr .store
.literal
	res POOL_FORM_KEEP_BIT, a
.store
	ld [wSpawnForm], a
	scf
	ret

; hl -> the TrainerPoolTable entry (the three counts, then the `dw`) of the
; pool slot [wPartyGenSlot] draws from - see PartyGenSlotPoolId.
PartyGenPoolEntry:
	call PartyGenSlotPoolId        ; a = pool id
; INPUT a = pool id. hl -> its TrainerPoolTable row.
PartyGenPoolEntryId:
	ld hl, TrainerPoolTable
	ld bc, POOL_TABLE_ENTRY_SIZE
	jp AddNTimes

; hl -> entry 0 of this spec's pool species list, i.e. the table entry's `dw`
; DEREFERENCED. Distinct from PartyGenPoolEntry, which points at the counts -
; conflating the two reads a run count as a species id.
PartyGenPoolList:
	call PartyGenPoolEntry
	ld bc, 3
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ret

; ===========================================================================
; PartyGenPoolCandidateOk
;
; OUTPUT: carry SET if the freshly drawn wCurPartySpecies passes every filter
;         that applies to this slot.
;
; Five filters, cheapest first:
;   BIT_PSPEC_NO_DUPES     already on the team
;   BIT_PSPEC_NO_RIVAL_STARTER  the rival's starter species (wRivalStarter)
;   BIT_PSPEC_ALLOW_UBER RARITY_TIER_UBER species are excluded unless set, so
;                          a pool may list Articuno without a route trainer
;                          being handed one
;   BIT_POVR_RARITY        this slot demands a specific rarity tier
;   BIT_POVR_TYPE          this slot demands a type
;
; The type test reads the species AS DRAWN, before the evolution step, but with
; the form its entry PINS (an Alolan Ninetales ace is judged Ice, not Fire). A
; ROLLED form is not known yet - it resolves after the evolution step - so
; PartyGenTypeDemandKeepsForm re-checks it there and falls back to the base
; species if the form lost the demanded type (2026-10-17; this used to filter
; every entry on its BASE type).
; ===========================================================================
PartyGenPoolCandidateOk:
; --- duplicates ---
	call PartyGenSpecHeader
	ld bc, 5
	add hl, bc
	bit BIT_PSPEC_NO_DUPES, [hl]
	jr z, .dupesOk
; All branches remain in the same family.
	call PartyGenSpeciesAlreadyUsed
	jp c, .reject
.dupesOk

; --- the rival's own starter ---
; Reserve every branch of the starter line.
	call PartyGenSpecHeader
	ld bc, 5
	add hl, bc
	bit BIT_PSPEC_NO_RIVAL_STARTER, [hl]
	jr z, .starterOk
	ld a, [wRivalStarter]
	call PartyGenSameFamily
	jr z, .reject
.starterOk

; --- legendary ---
	call PartyGenSpecHeader
	ld bc, 5
	add hl, bc
	bit BIT_PSPEC_ALLOW_UBER, [hl]
	jr nz, .legendOk
	ld a, [wCurPartySpecies]
	ld e, a
	farcall RogueGetSpeciesTierFar ; e = RARITY_TIER_*, $FF if in no pool
	ld a, e
	cp RARITY_TIER_UBER
	jr z, .reject
.legendOk

; --- per-slot rarity ---
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	jr nc, .accept                 ; no override, so no rarity or type demand
	push bc
	push hl
	ld b, BIT_POVR_RARITY
	call PartyGenFieldPtr
	jr nc, .rarityOk
	ld d, [hl]                     ; d = the demanded tier; survives the farcall
	ld a, [wCurPartySpecies]
	ld e, a
	farcall RogueGetSpeciesTierFar
	ld a, e
	cp d
	jr nz, .rejectPopped
.rarityOk
	pop hl
	pop bc

; --- per-slot type ---
	push bc
	push hl
	ld b, BIT_POVR_TYPE
	call PartyGenFieldPtr
	jr nc, .typeOk
	ld d, [hl]                     ; d = the demanded type
	ld a, [wCurPartySpecies]
	ld [wCurSpecies], a
	; judged with the form the entry PINS (an Alolan Ninetales ace is Ice);
	; a rolled form is checked after it resolves, PartyGenTypeDemandKeepsForm
	ld [wFormContextSpecies], a
	ld a, [wSpawnForm]
	call PartyGenSpecPinnedForm
	ld [wFormContextForm], a
	push de
	call GetMonHeader              ; HOME; publishes wMonHType1/2
	pop de
	call PartyGenHeaderHasType
	jr nz, .rejectPopped
.typeOk
	pop hl
	pop bc
.accept
	scf
	ret
.rejectPopped
	pop hl
	pop bc
.reject
	xor a
	ret

; ===========================================================================
; PartyGenDrawFromPool
;
; One uniform draw across the eligible runs of the spec's pool.
;
; OUTPUT: carry SET -> wCurPartySpecies = the drawn species and wSpawnForm = the
;                      entry's form SPEC, resolved later by PartyGenResolveForm
;         carry CLEAR -> no eligible entry
;
; The eligible runs are not contiguous in general (Johto off with Time Warp on
; is a legal state), so this is "total the active runs, roll once inside that
; total, then walk the three runs subtracting". The important subtlety: the
; DRAW is charged only against active runs, but the list OFFSET must advance
; past inactive runs too, because their entries still occupy space in the list.
; Conflating the two would silently return the wrong species whenever a middle
; group was disabled - the kind of bug that looks like a bad pool rather than
; bad indexing.
; ===========================================================================
PartyGenDrawFromPool:
	call PartyGenSlotPoolId        ; a = pool id
	cp POOL_PROTAGONIST
	jr nz, PartyGenDrawFromPoolId
	ASSERT NUM_TRAINER_POOLS <= POOL_PROTAGONIST
	farjp ProtagonistDrawMon       ; Red and Green; same outputs, carry set
; INPUT a = pool id: the draw with no spec behind it (RogueDrawFromPoolFar).
PartyGenDrawFromPoolId:
	call PartyGenPoolEntryId
	ld a, [hli]
	ld b, a                        ; b = Kanto run count
	ld a, [hli]
	ld c, a                        ; c = Johto run count
	ld a, [hli]
	ld d, a                        ; d = Johto tail << 4 | Time Warp run count
	ld a, [hli]
	ld e, a
	ld a, [hl]
	ld h, a
	ld l, e                        ; hl = the species list base
	push hl

; The mask has to come back in e: RogueGetActiveGroupMask returns in a, which a
; farcall destroys. See RogueGetActiveGroupMaskFar in engine/pokemon/rarity.asm.
	push bc
	push de
	farcall RogueGetActiveGroupMaskFar
	ld a, e                        ; stash it in a, which survives the pops
	pop de
	pop bc
	ld e, a                        ; e = active group mask

; Unpack the Time Warp byte. Its run ends in a tail that needs Johto on as well
; (forms of Johto species, Weavile, Mamoswine...); with Johto off that tail is
; not drawable. It is the END of the run, and so of the list, so trimming the
; count is enough - no later run's offset depends on it.
	ld a, d
	and $0f
	ld h, a                        ; h = the whole Time Warp run (hl is stacked)
	bit BIT_GROUP_JOHTO, e
	jr nz, .warpCounted
	ld a, d
	swap a
	and $0f                        ; a = the Johto tail
	cpl
	inc a
	add h
	ld h, a                        ; h = the run without its Johto tail
.warpCounted
	ld d, h                        ; d = drawable Time Warp count

; --- total the ACTIVE runs ---
	xor a
	bit BIT_GROUP_KANTO, e
	jr z, .skipKantoTotal
	add b
.skipKantoTotal
	bit BIT_GROUP_JOHTO, e
	jr z, .skipJohtoTotal
	add c
.skipJohtoTotal
	bit BIT_GROUP_WARP, e
	jr z, .skipWarpTotal
	add d
.skipWarpTotal
	and a
	jr z, .empty

	push bc
	push de
	ld c, a
	call Rangerandom               ; a = 0 .. total-1, HOME
	pop de
	pop bc
	ld h, a                        ; h = the draw, counted down run by run
	ld l, 0                        ; l = list offset accumulated so far

; --- Kanto run ---
	bit BIT_GROUP_KANTO, e
	jr z, .kantoInactive
	ld a, b
	cp h
	jr z, .kantoPast               ; count == draw, so the draw is past this run
	jr c, .kantoPast               ; count < draw
	ld a, l                        ; count > draw: the draw lands here
	add h
	jr .found
.kantoPast
	ld a, h
	sub b
	ld h, a
.kantoInactive
	ld a, l
	add b
	ld l, a

; --- Johto run ---
	bit BIT_GROUP_JOHTO, e
	jr z, .johtoInactive
	ld a, c
	cp h
	jr z, .johtoPast
	jr c, .johtoPast
	ld a, l
	add h
	jr .found
.johtoPast
	ld a, h
	sub c
	ld h, a
.johtoInactive
	ld a, l
	add c
	ld l, a

; --- Time Warp run ---
	bit BIT_GROUP_WARP, e
	jr z, .outOfRange
	ld a, d
	cp h
	jr z, .outOfRange
	jr c, .outOfRange
	ld a, l
	add h
	jr .found
.outOfRange
; Unreachable while the total above is exact. Falling back to entry 0 rather
; than to whatever hl happened to hold keeps a future arithmetic slip a wrong
; species instead of a garbage index.
	xor a
.found
	pop hl                         ; hl = the species list base
	add a                          ; entry index * POOL_ENTRY_SIZE
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hli]
	ld [wCurPartySpecies], a
	ld a, [hl]
	ld [wSpawnForm], a             ; the form SPEC, not yet a form index
	scf
	ret
.empty
	pop hl
	xor a
	ret

; ===========================================================================
; RogueDrawFromPoolFar (farcall target)
;
; INPUT:  e = pool id (a TrainerPoolTable row, e.g. POOL_BAND_Gambler_Fod1)
; OUTPUT: wCurPartySpecies = one entry of that pool, drawn from the runs the
;         active species groups allow; the pool's FIRST entry if none is active
;         (the same fallback PartyGenRollFromPool's .giveUp takes)
;
; For the roster path (GetRandRosterLoop, another bank), which has no spec: the
; Gambler's pool (party roster Phase 6). The farcall contract is honoured: the
; argument comes in e, the result goes out in WRAM. No filters, no evolution:
; the caller evolves by level itself. wSpawnForm is left holding the entry's form
; SPEC; the roster loop overwrites it with its own form roll before AddPartyMon.
; CLOBBERS everything.
; ===========================================================================
RogueDrawFromPoolFar::
	ld a, e
	push af
	call PartyGenDrawFromPoolId
	pop bc                         ; b = pool id (pop leaves the flags alone)
	ret c
	ld a, b
	call PartyGenPoolEntryId
	ld bc, 3
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a                        ; hl = the species list
	ld a, [hl]
	ld [wCurPartySpecies], a
	ret

; ===========================================================================
; Compare a with the candidate, preserving the override list cursor.
PartyGenSameFamily:
	push hl
	push bc
	push de
	ld e, a
	ld a, [wCurPartySpecies]
	ld d, a
	farcall TrainerSameFamily
	pop de
	pop bc
	pop hl
	ret

PartyGenSpeciesAlreadyUsed:
	farcall TrainerFamilyUsed
	ret c

; --- the pre-rolled ace, not built yet ---
.checkPinned
	ld a, [wPartyGenAceSpecies]
	and a
	jr z, .noAce
	call PartyGenSameFamily
	jr z, .yes
.noAce
; --- pinned by an override, built or not ---
	call PartyGenSpecHeader
	ld de, PARTY_SPEC_HEADER_SIZE
	add hl, de
.overrideLoop
	ld a, [hl]
	cp PARTY_SPEC_OVERRIDES_END
	jr z, .no
	inc hl
	ld a, [hli]                    ; a = flags, hl -> first field
	ld b, a                        ; b = flags, kept for the skip below
; PartyGenFieldPtr moves hl, so the first-field pointer is stacked to resume the
; walk from it afterwards.
	push hl
	push bc                        ; b = flags, c = the species under test
	ld c, a                        ; c = flags, as PartyGenFieldPtr wants it
	ld b, BIT_POVR_SPECIES
	call PartyGenFieldPtr
	pop bc                         ; restores c = the species under test
	jr nc, .nextOverride
	ld a, [hl]
	cp RIVAL_STARTER_PLACEHOLDER
	jr nz, .compare
	ld a, [wRivalStarter]
.compare
	call PartyGenSameFamily
	jr z, .yesPop
.nextOverride
	pop hl                         ; the first-field pointer
	ld a, b                        ; the flags
	push bc
	call PartyGenSkipFields
	pop bc
	jr .overrideLoop
.yesPop
	pop hl
.yes
	scf
	ret
.no
	xor a
	ret

; ===========================================================================
; PartyGenResolveForm
;
; INPUT:  carry SET if the species was pinned by an override (in which case the
;         override's own form byte is authoritative), carry CLEAR if it came
;         from the pool (in which case wSpawnForm already holds the pool
;         entry's form SPEC).
; OUTPUT: wSpawnForm holds a literal form index, 0 for none.
;
; POOL_FORM_ROLL no longer substitutes a random regional form. It only
; consumes an explicitly selected Eevee evolution, or resolves to form 0. A pinned
; 1..NUM_FORM_SLOTS is passed through UNGATED, deliberately and consistently
; with authored TRAINERPARTY_FORMS teams: TRAINER_PARTY_FORMS.md's rule is that
; authored content shows what you wrote regardless of unlock state, and that a
; form index with no matching record degrades to the base species silently.
; ===========================================================================
PartyGenResolveForm:
	jr nc, .haveSpec
; Pinned species: re-read the override's form byte, which sits directly after
; the species byte in the BIT_POVR_SPECIES field.
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	jr nc, .noForm
	ld b, BIT_POVR_SPECIES
	call PartyGenFieldPtr
	jr nc, .noForm
; The starter resolver already published any Eevee evolution form. Keep it
; instead of overwriting the shared evolution's choice with the base-form pin.
	ld a, [hli]
	cp RIVAL_STARTER_PLACEHOLDER
	ret z
	ld a, [hl]
	ld [wSpawnForm], a
.haveSpec
	ld a, [wSpawnForm]
	cp POOL_FORM_ROLL
	jr z, .roll
	and a
	ret z                          ; POOL_FORM_BASE (0)
; A literal index survives only if the FINAL species has that form: a Galarian
; Farfetch'd fodder entry evolved into Sirfetch'd, which has no form 1.
	ld e, a
	ld a, [wCurPartySpecies]
	ld d, a
	farcall IsFormRecordedFar
	ret c
	jr .noForm
.roll
; Legacy POOL_FORM_ROLL means base form, except an already selected Eevee branch.
	ld a, [wCurPartySpecies]
	ld e, a
	farcall RogueRollFormForSpecies
	ld a, e
	ld [wSpawnForm], a
	ret
.noForm
	xor a
	ld [wSpawnForm], a
	ret

; ===========================================================================
; PartyGenFindOverrideForSlot
;
; INPUT:  b = slot index
; OUTPUT: carry SET -> hl = that override's first field byte, c = its flags
;         carry CLEAR -> the slot has no override
; PRESERVES b.
; ===========================================================================
PartyGenFindOverrideForSlot:
	call PartyGenSpecHeader
	ld de, PARTY_SPEC_HEADER_SIZE
	add hl, de
.loop
	ld a, [hl]
	cp PARTY_SPEC_OVERRIDES_END
	jr z, .notFound
	cp b
	jr z, .found
	inc hl
	ld a, [hli]
	push bc
	call PartyGenSkipFields
	pop bc
	jr .loop
.found
	inc hl
	ld a, [hli]
	ld c, a
	scf
	ret
.notFound
	xor a
	ret

; ===========================================================================
; PartyGenApplyMoveset
;
; The mon for this slot has just been created, so it ALREADY carries its
; MSRC_LEARNSET moveset: AddPartyMon runs `predef WriteMonMoves`, which is
; exactly that source. Every other source overwrites those four move bytes and
; their matching PP.
; ===========================================================================
PartyGenApplyMoveset:
	ld a, [wPartyGenSlot]
	ld c, a
	ld b, 0
	ld hl, wPartyGenSlotSource
	add hl, bc
	ld a, [hl]
	bit MSRC_LEGENDARY_BOSS_BIT, a
	jr nz, .legendaryBoss
	ld [wPartyGenSource], a

	cp MSRC_LEARNSET
	jp z, PartyGenEnsureAttack     ; the moves are done, for free, by AddPartyMon
	cp MSRC_TUTOR
	jp z, PartyGenEnsureAttack     ; declared, no table yet: behaves as learnset
	cp MSRC_EXPLICIT
	jr nz, .notExplicit
	ld a, LOSS_ORIGIN_ORIGINAL     ; literal moves in a spec are hand-authored
	call PartyGenRecordOrigin
	jp PartyGenApplyExplicitMoves
.notExplicit
	cp MSRC_SET
	jp nz, PartyGenRollTrainerMoves
; A slot with its own tier mask (Red's Pikachu) always tries a set, except on VERY EASY.
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	jr nc, .mixTier
	ld b, BIT_POVR_SETTIER
	call PartyGenFieldPtr
	jr nc, .mixTier
	ld e, [hl]
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp DIFFICULTY_VERY_EASY
	jr z, .setFallback
	call PartyGenApplySetMovesetMask
	ret c
	jr .setFallback
.mixTier
; DIFF_SET_PCT_* decides whether this set slot uses a curated set at all. A slot
; that loses the roll takes its mix row's fallback, the same path as a species
; with no matching set. VERY EASY's 0% is the old "never" rule (player feedback #7).
	call PartyGenDiffAllowsSet
	jr nc, .setFallback
	call PartyGenApplySetMoveset
	ret c                          ; a matching curated set was found and written
; An ELITE-only row (MIX_E4_SETS) tries the species' HARD sets before the roll, so
; a mon with no ELITE set near this level still plays a curated set
	call PartyGenMixRow
	ld bc, 6
	add hl, bc
	ld a, [hl]                     ; set_tier_mask
	cp TIER_ELITE
	jr nz, .setFallback
	ld e, TIER_HARD
	call PartyGenApplySetMovesetMask
	ret c
	jr .setFallback

; Endless Uber ace (PartyGenLegendaryBossAce). Its own boss sets
; first, then the shared corpus's strongest grades, then the mix's fallback
; like any MSRC_SET slot. VERY EASY keeps the legendary's level-up learnset
; rather than the mix's random fallback: AddPartyMon
; already wrote those four moves, so there is nothing to do.
.legendaryBoss
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp DIFFICULTY_VERY_EASY
	ld a, MSRC_LEARNSET            ; (keeps the flags)
	ld [wPartyGenSource], a
	ret z
	ld a, MSRC_SET
	ld [wPartyGenSource], a
	ld e, TIER_LEGENDARY_BOSS
	call PartyGenApplySetMovesetMask
	ret c
	ld e, TIER_ELITE | TIER_HARD
	call PartyGenApplySetMovesetMask
	ret c
.setFallback
; MSRC_SET falls back to the mix row's fallback source when this species has
; no curated set passing this mix's set_tier_mask near this mon's level, even
; after PartyGenApplySetMoveset widened its level window - not a bug, since the
; corpus tier distribution is skewed enough (HARD 1,204 of 1,816 kept records,
; EASY 114, BAD 26 - see data/trainers/movesets.asm's own header) and its level
; ranges gappy enough that an uncommon species legitimately yields zero
; candidates. The row picks the fallback so a band keeps its own difficulty:
; the soft gym rows roll level-up moves, the hard ones roll with TMs.
	call PartyGenMixRow
	ld bc, MIX_FALLBACK_OFFSET
	add hl, bc
	ld a, [hl]
	ld [wPartyGenSource], a
	cp MSRC_LEARNSET
	jp z, PartyGenEnsureAttack     ; the mon keeps AddPartyMon's vanilla four
	; fallthrough

PartyGenRollTrainerMoves:
	call PartyGenRollMoveset       ; rentals call this directly and skip the repair
	jp PartyGenCheckDreamEater

; ===========================================================================
; PartyGenRollMoveset
;
; Fills all four move slots from the candidate pool the source names.
; wPartyGenSource selects which pool:
;
;   MSRC_LEARNSET_FULL   level-up segment, UNWEIGHTED (its whole character is
;                        "any of them", not "the good ones")
;   MSRC_RANDOM          level-up segment, rank-weighted
;   MSRC_RANDOM_TM       both segments, rank-weighted, tm_cap on TM-only moves
;   MSRC_RANDOM_TM_ONLY  TM segment first, rank-weighted, tm_cap on TM-only
;                        moves; once it gives no more, the level-up segment
; ===========================================================================
PartyGenRollMoveset:
	ld a, LOSS_ORIGIN_GENERATED    ; also the MSRC_SET no-match fallback above
	call PartyGenRecordOrigin
; Reload the header for the mon that was just created, so wMonHMoves and
; wMonHLearnset describe THIS mon, form included, rather than whatever species
; GetMonHeader last saw. Species and form are read back out of the mon's own
; struct rather than from wCurPartySpecies, which AddPartyMon is free to have
; modified on its way through.
	call PartyGenSlotMonBase       ; hl -> the mon's party_struct base
	ld a, [hl]                     ; MON_SPECIES
	ld [wCurSpecies], a
	call PublishFormContext        ; HOME; reads MON_CATCH_RATE at hl, keeps hl
	call GetMonHeader

; --- level-up candidates ---
; Every rolled source loads these, MSRC_RANDOM_TM_ONLY included: it falls back
; to them once its TMs give out, and PartyGenIsTMOnly needs them to tell a
; TM-only move from one the mon also learns (which does not spend tm_cap).
; Leaving them out made every TM pick count against tm_cap and left nothing
; to fall back on: GYM_LATE's cap of 3 left each TM-only slot one move short,
; and Ditto (no TMs) with none.
	farcall GetLevelUpMovesFar     ; WRAM in, WRAM out; see that routine's header

; --- TM/HM candidates ---
	ld a, [wPartyGenSource]
	cp MSRC_RANDOM_TM
	jr z, .countTMs
	cp MSRC_RANDOM_TM_ONLY
	jr z, .countTMs
	xor a                          ; MSRC_RANDOM and MSRC_LEARNSET_FULL: none
	ld [wPartyGenTMCount], a
	jr .tmsDone
.countTMs
	call PartyGenCountTMs
.tmsDone
	xor a
	ld [wPartyGenTMUsed], a

; Keep AddPartyMon's four moves on the stack, for the case where the roll
; below picks nothing at all (see .movesFinal).
	call PartyGenSlotMonMoves
	ld a, [hli]
	ld d, a
	ld a, [hli]
	ld e, a
	push de                        ; moves 1-2
	ld a, [hli]
	ld d, a
	ld e, [hl]
	push de                        ; moves 3-4

; Clear the four move slots. Two reasons: the "is this move already chosen"
; test reads them, so a leftover learnset move would wrongly exclude itself
; from the new pool; and if the pool runs dry the slot must end up NO_MOVE
; rather than holding half a vanilla moveset.
	call PartyGenClearMoves

	ld c, 0                        ; c = move slot being filled
.pickLoop
	push bc
	call PartyGenPickOne           ; a = move id, 0 if nothing selectable
	pop bc
	and a
	jr z, .poolDry
	push bc
	call PartyGenWriteMove
	pop bc
	inc c
	ld a, c
	cp NUM_MOVES
	jr c, .pickLoop
	jr .movesFinal
.poolDry
; MSRC_RANDOM_TM_ONLY's learnset fallback: its TMs are used up (or tm_cap is
; reached), so the remaining slots come from the moves the mon learns. A zero
; TM count is what switches PartyGenDrawCandidate to the level-up segment;
; .rolled counts the TMs again for PartyGenApplyRequireFlags.
	ld a, [wPartyGenSource]
	cp MSRC_RANDOM_TM_ONLY
	jr nz, .movesFinal             ; pool exhausted; the rest stay NO_MOVE
	ld a, [wPartyGenTMCount]
	and a
	jr z, .movesFinal              ; the fallback is exhausted too
	xor a
	ld [wPartyGenTMCount], a
	jr .pickLoop
.movesFinal:
; c = slots filled. Zero means the pool had nothing this mon can use, e.g. the
; mix's filters rejected every candidate. (PartyGenCountTMs below clobbers c,
; so this test comes first.) A mon with no moves at all froze the
; battle (SelectEnemyMove's random pick never finds a move: Whitney's Ditto,
; back when TM-only rolls left out the level-up pool), so it keeps
; AddPartyMon's moves instead.
	pop de                         ; moves 3-4
	pop hl                         ; moves 1-2
	ld a, c
	and a
	jr nz, .rolled
	push de
	push hl
	ld a, h
	ld c, 0
	call PartyGenWriteMove         ; preserves de only
	pop hl
	ld a, l
	ld c, 1
	call PartyGenWriteMove
	pop de
	ld a, d
	ld c, 2
	call PartyGenWriteMove
	ld a, e
	ld c, 3
	call PartyGenWriteMove
.rolled
	ld a, [wPartyGenSource]
	cp MSRC_RANDOM_TM_ONLY
	call z, PartyGenCountTMs       ; undo .poolDry's zero for the pass below
; The four move slots are final here on every path (pool exhausted early or
; all four filled). require_flags gets its one guaranteed pass now, after
; every write and before this mon counts as done.
	call PartyGenApplyRequireFlags
	; fallthrough

; ===========================================================================
; PartyGenEnsureAttack
;
; A rolled or level-up set must be able to deal damage: require_flags has no
; "damaging" bit, and 0.48% of rolled sets came out all status, about one per run
; (Will's Xatu: Confuse Ray / Double Team / Light Screen / Reflect). A level-up
; set's last four moves can be all status too (Blissey at 47). If none of the four
; can deal damage, the weakest is replaced by a legal attack, the most recently
; learned one if it learns any, else (rolls only) the first TM attack past its
; level gate.
;
; Metronome, Mirror Move, Mimic and Bide count as able to: they can, and they are
; those mons' character. A required move is never the one replaced, and with no
; legal attack (Ditto) nothing changes. Draws no Random, so it can only change
; the rare set it rewrites. Curated sets never reach this.
; ===========================================================================
PartyGenEnsureAttack:
	ld c, 0
.scanSlot
	call .slotMove
	call .canDealDamage
	ret c                          ; this set can already attack
	inc c
	ld a, c
	cp NUM_MOVES
	jr c, .scanSlot

; A level-up set never built the roll's candidates: it needs only the moves this
; mon learns, form included, and no TMs. Loaded here so most mons skip the cost.
	ld a, [wPartyGenSource]
	cp MSRC_LEARNSET
	jr z, .loadLearned
	cp MSRC_TUTOR
	jr nz, .pickTarget
.loadLearned
	call PartyGenSlotMonBase       ; hl -> the mon's party_struct base
	ld a, [hl]                     ; MON_SPECIES
	ld [wCurSpecies], a
	call PublishFormContext        ; HOME; reads MON_CATCH_RATE at hl, keeps hl
	call GetMonHeader
	farcall GetLevelUpMovesFar     ; WRAM in, WRAM out
	xor a
	ld [wPartyGenTMCount], a

.pickTarget
; e = the slot to replace: the first empty one, else the lowest-ranked move the
; row does not require. $FF = every move is required.
	ld c, 0
	ld de, $FFFF                   ; d = lowest rank so far, e = its slot
.targetSlot
	call .slotMove
	and a
	jr z, .emptySlot
	push bc
	push de
	call PartyGenMoveHasRequiredFlag
	pop de
	pop bc
	jr c, .targetNext              ; required: keep it
	call .slotMove
	push de
	ld e, a
	call PartyGenMoveRank          ; preserves bc/de
	pop de
	cp d
	jr nc, .targetNext
	ld d, a
	ld e, c
.targetNext
	inc c
	ld a, c
	cp NUM_MOVES
	jr c, .targetSlot
	ld a, e
	inc a
	ret z                          ; nothing may be replaced
	jr .replace
.emptySlot
	ld e, c
.replace
	call .findLearned
	ret nc
	ld c, e
	jp PartyGenWriteMove

; Carry and a = unused attack, else carry clear. Preserves target slot e.
.findLearned
	call .learnedAttack
	ret c
	jr .findTM

; Level-up candidates in reverse, so the most recently learned attack wins. d = its
; index, so .learnedLoop can be called again for the next one.
.learnedAttack
	ld a, [wPartyGenCandidateCount]
	ld d, a
.learnedLoop
	ld a, d
	and a
	ret z                          ; carry clear
	dec d
	ld c, d
	ld b, 0
	ld hl, wPartyGenCandidates
	add hl, bc
	ld a, [hl]
	push de
	call .attackCandidate
	pop de                         ; pop keeps the carry
	ret c
	jr .learnedLoop

; TM attacks, under the roll's own level gate. PartyGenTMMoveByIndex clobbers d.
.findTM
	ld d, 0
.tmLoop
	ld a, [wPartyGenTMCount]
	cp d
	ret z
	push de
	ld a, d
	call PartyGenTMMoveByIndex     ; a = move, 0 = off the end
	ld e, a
	and a
	jr z, .tmDone                  ; carry clear
	call PartyGenIsTMOnly          ; carry = not also learned by level
	jr nc, .tmEligible
	call PartyGenTMGated           ; carry = under its gate at this level
	jr nc, .tmEligible
	xor a                          ; carry clear
	jr .tmDone
.tmEligible
	ld a, e
	call .attackCandidate
.tmDone
	pop de                         ; pop keeps the carry
	ret c
	inc d
	jr .tmLoop

; c = slot. OUTPUT: a = that slot's move. Preserves bc, de.
.slotMove
	push bc
	push de
	call PartyGenSlotMonMoves      ; clobbers af, bc, hl
	pop de
	pop bc
	push bc
	ld b, 0
	add hl, bc
	pop bc
	ld a, [hl]
	ret

; a = move id, 0 = none. OUTPUT: carry set if it can deal damage. Preserves bc.
.canDealDamage
	and a
	ret z                          ; carry clear
	cp METRONOME
	jr z, .yes
	cp MIRROR_MOVE
	jr z, .yes
	cp MIMIC
	jr z, .yes
	cp BIDE
	jr z, .yes
	ld e, a
	push bc
	farcall AIMoveIdDealsDamage    ; e in, carry out, survives the return
	pop bc
	ret
.yes
	scf
	ret

; a = move id, 0 = none. OUTPUT: carry set and a = the move if the roll could
; legally have picked this attack. Dream Eater is left out: it needs a sleeping
; target, and this set may have no way to make one. Clobbers everything else.
.attackCandidate
	and a
	ret z                          ; carry clear
	cp DREAM_EATER
	jr z, .notCandidate
	ld e, a
	call PartyGenMoveAlreadyChosen
	jr c, .notCandidate
	call PartyGenMoveRank          ; preserves bc/de
	cp MOVE_RANK_OFFLIST
	jr z, .notCandidate
	call PartyGenMoveForbidden     ; preserves e; carry = the mix forbids it
	jr c, .notCandidate
	push de
	farcall AIMoveIdDealsDamage    ; clobbers de
	pop de
	jr nc, .notCandidate
	ld a, e
	scf
	ret
.notCandidate
	xor a                          ; carry clear
	ret

; Only trainer rolls reach here, after required moves and the attack guarantee.
; Dream Eater alone passes the damage test. Replace it without forcing sleep
; or consuming Random. Curated, explicit, rental and natural sets stay intact.
PartyGenCheckDreamEater:
	call PartyGenSlotMonMoves
	ld d, h
	ld e, l
	farcall PartyGenUnsupportedMove ; d = unsupported slot, carry clear if none
	ret nc
	ld b, d
	xor a
	ld [wPartyGenTMUsed], a
	ld c, a
.scan
	call PartyGenEnsureAttack.slotMove
	and a
	jr z, .search
	ld e, a
	ld a, c
	cp b
	jr z, .next
	call PartyGenChargeTMOnly
.next
	inc c
	ld a, c
	cp NUM_MOVES
	jr c, .scan
.search
	call PartyGenTMCapReached
	jr nc, .room
	xor a
	ld [wPartyGenTMCount], a
.room
; The highest-graded attack it learned by level, the newest on a tie. Grade F, the
; moves the weak-move cap drops, is left to the search after this one.
	push bc                        ; c = number of moves
	ld a, [wPartyGenCandidateCount]
	ld d, a
	ASSERT MOVE_RANK_F == 0
	ld bc, 0                       ; b = best grade so far, c = its move
.best
	push bc
	call PartyGenEnsureAttack.learnedLoop
	pop bc
	jr nc, .bestDone
	ld e, a
	call PartyGenMoveRank          ; preserves bc/de
	cp b
	jr c, .best
	jr z, .best
	ld b, a
	ld c, e
	jr .best
.bestDone
	ld a, c
	pop bc
	and a
	jr nz, .attack
	ld e, b
	push bc
	call PartyGenEnsureAttack.findLearned
	pop bc
	jr nc, .noAttack
.attack
	ld c, b
	call PartyGenWriteMove
	jp PartyGenCheckDreamEater ; recheck after Dream Eater or multiple boosts
.noAttack
	push bc
	ld c, b
	call PartyGenEnsureAttack.slotMove
	pop bc
	cp DREAM_EATER
	ret nz ; no spare attack: keep the boost rather than shrink the set
; All attacks exhausted. Try another legal learned move before shortening
; the set. Keep the last move if removal would leave no moves at all.
	ld a, [wPartyGenCandidateCount]
	ld d, a
.fallback
	ld a, d
	and a
	jr z, .shorten
	dec d
	push bc
	ld c, d
	ld b, 0
	ld hl, wPartyGenCandidates
	add hl, bc
	ld e, [hl]
	call PartyGenMoveAlreadyChosen
	jr c, .skip
	call PartyGenMoveRank
	cp MOVE_RANK_OFFLIST
	jr z, .skip
	call PartyGenMoveForbidden
	jr c, .skip
	pop bc
	ld a, e
.write
	ld c, b
	jp PartyGenWriteMove
.skip
	pop bc
	jr .fallback
.shorten
	dec c
	ret z
	call PartyGenEnsureAttack.slotMove
	push af
	push bc
	xor a
	call PartyGenWriteMove
	pop bc
	pop af
	cp DREAM_EATER
	ret z
	jr .write

; ===========================================================================
; PartyGenApplySetMoveset (MSRC_SET)
;
; The moveset corpus (data/trainers/movesets.asm, generated by
; tools/gen_movesets.py) lives in banks $3A/$3B/$3D, not here in $39, and at
; ~16 KB total it cannot be moved to share this bank the way the smaller
; tables above do. Every read of it goes through FarCopyData2 (HOME, plain
; `call` - HOME is always mapped, so this needs no farcall) rather than a raw
; [hl] walk, which is what a routine executing from ROMX must do to read a
; DIFFERENT ROMX bank's data safely.
;
; TWO FULL PASSES, not rejection sampling - the same reasoning
; RogueRollFormForSpecies documents for its own two-pass walk: a narrow
; set_tier_mask on a lightly-covered species can leave very few or zero
; legal records, and a bounded-retry sampler could report "none" when one
; actually exists. Pass 1 counts how many of this species' records pass the
; filter; pass 2 walks again to find the Nth passing one, N rolled by
; Rangerandom against the pass-1 count. Cost is at most 2x the species'
; record count in 8-byte FarCopyData2 reads (max seen in the corpus: 40, i.e.
; a bounded handful of calls), once per mon, not per party-gen retry.
;
; Reuses wPartyGenCandidates (16 B) + wPartyGenTMCount + wPartyGenTMUsed as
; scratch - none of the three are read again until PartyGenRollMoveset
; re-populates them fresh, which happens only on the fallback path this
; routine's failure leads to. Byte layout, entirely local to this routine:
;   wPartyGenCandidates + 0,1   records array base address (dw)
;   wPartyGenCandidates + 2     record count for this species
;   wPartyGenCandidates + 3     the bank the records array lives in
;   wPartyGenCandidates + 4..11 the record currently being examined (8 B)
;   wPartyGenCandidates + 12    loop index i
;   wPartyGenCandidates + 13    level slack below: a record whose lvl_max is
;                               at most this far under the mon's level passes
;   wPartyGenCandidates + 14    nonzero once the window has been widened
;   wPartyGenCandidates + 15    rental-only provenance filter (ordinary entry clears)
;   wPartyGenTMUsed             this mix's set_tier_mask
;   wPartyGenTMCount            pass 1: running match count. pass 2: the
;                               target ordinal, countding down to 0
;
; TWO WINDOWS. The first attempt wants the mon's level inside the record's
; lvl_min..lvl_max, exactly as the corpus wrote it. If nothing passes, the
; window widens once, DOWNWARD, by SET_LEVEL_SLACK_BELOW (balance_constants.asm)
; and both passes run again. The corpus ranges are gappy - a species can have
; sets for 20-30 and 45-55 and nothing between - and a set written for a few
; levels lower is a far better match for the slot's intent than no set at all.
; lvl_min is never relaxed: a set from higher levels would hand the mon its
; moves early.
;
; OUTPUT: carry SET and the mon's 4 moves + PP written, if a record passing
;         this mix's set_tier_mask near this mon's level exists.
;         carry CLEAR otherwise - caller takes the mix row's fallback source.
; ===========================================================================
; Provider-free rental selector checkpoint. Input e = allowed tier mask;
; wPartyGenSlot identifies an existing temporary enemy mon, level is in
; wCurEnemyLevel. Carry clear requests generated fallback without mutation.
; Special forms are refused outright: the corpus's form sets (MovesetFormIndex)
; are never Stadium rentals, so the provenance filter would reject them anyway.
RentalApplyStadiumSetMoveset::
	ld a, e
	ld [wPartyGenTMUsed], a
	ld a, 1
	ld [wPartyGenCandidates + 15], a
	call PartyGenSlotMonBase
	ld bc, MON_CATCH_RATE
	add hl, bc
	ld a, [hl]
	and FORM_MASK
	jr z, PartyGenApplySetMovesetMask.begin
	xor a
	ret

; Ordinary entry: the mix row's set_tier_mask.
PartyGenApplySetMoveset:
	call PartyGenMixRow             ; hl -> this spec's mix row
	ld bc, 6
	add hl, bc
	ld e, [hl]                      ; set_tier_mask
	; fallthrough

; Same, with the tier mask in e (the Challenge 11 boss slot). Both ordinary
; entries reset the rental scratch filter, including after a rental.
PartyGenApplySetMovesetMask:
	ld a, e
	ld [wPartyGenTMUsed], a
	xor a
	ld [wPartyGenCandidates + 15], a

.begin
	call PartyGenSlotMonBase       ; hl -> mon struct; MON_SPECIES is byte 0
	ld a, [hl]
	ld [wPartyGenCandidates + 4], a ; species (record scratch, free until .loadRecord)
	ld bc, MON_CATCH_RATE
	add hl, bc
	ld a, [hl]
	and FORM_MASK
	jr z, .baseSets
	; A form never reads its base species' sets, except through .formSetAliases.
	ld c, a                        ; c = form bits
	ld a, [wPartyGenCandidates + 4]
	ld b, a                        ; b = species
	ld hl, .formSetAliases
.aliasScan
	ld a, [hli]
	and a
	jr z, .noAlias
	cp b
	ld a, [hli]                    ; (keeps the flags)
	jr nz, .aliasNext
	cp c
	jr z, .alias
.aliasNext
	inc hl
	jr .aliasScan
.alias
	ld a, [hl]
	ld [wPartyGenCandidates + 4], a ; read that species' sets instead
	jr .baseSets
.noAlias
	ld a, c
	jp .formLookup
.baseSets
	ld a, [wPartyGenCandidates + 4]
	ld c, a
	ld b, 0
	ld hl, MovesetSpeciesIndex
	add hl, bc
	add hl, bc
	add hl, bc
	add hl, bc                     ; hl = &MovesetSpeciesIndex[species] (*4)
	ld a, BANK(MovesetSpeciesIndex)
	ld de, wPartyGenCandidates
	ld bc, 4
	call FarCopyData2               ; wPartyGenCandidates[0..3] = offset,count,bank
.haveIndex
	ld a, [wPartyGenCandidates + 2]
	and a
	jp z, .noMatch                  ; this species has no curated sets at all
	ld a, [wPartyGenTMUsed]
	cp TIER_CUP_LASS                ; MIX_CUP_LASS asks for it alone
	jr z, .cupLass

	xor a
	ld [wPartyGenCandidates + 13], a ; exact window first: no slack
	ld [wPartyGenCandidates + 14], a ; not widened yet

; --- pass 1: count how many records pass the filter ---
.pass1Start
	xor a
	ld [wPartyGenTMCount], a
	ld [wPartyGenCandidates + 12], a ; i = 0
.pass1Loop
	call .loadRecord
	call .recordPasses
	jr nc, .pass1NoMatch
	ld hl, wPartyGenTMCount
	inc [hl]
.pass1NoMatch
	ld hl, wPartyGenCandidates + 12
	inc [hl]
	ld a, [hl]
	ld hl, wPartyGenCandidates + 2
	cp [hl]
	jr c, .pass1Loop

	ld a, [wPartyGenTMCount]
	and a
	jr nz, .pass1HasMatch
; Nothing passed. Widen the level window once and count again.
	ld hl, wPartyGenCandidates + 14
	ld a, [hl]
	and a
	jp nz, .noMatch                  ; already widened: nothing near this level
	inc [hl]
	ld a, SET_LEVEL_SLACK_BELOW
	ld [wPartyGenCandidates + 13], a
	jr .pass1Start
.pass1HasMatch

; --- roll which of the matches (0..matchcount-1) to use, then find it ---
	ld c, a
	call Rangerandom                 ; a = 0..matchcount-1; PRESERVES bc/de
	ld [wPartyGenTMCount], a         ; now the target ordinal, counted down below
	xor a
	ld [wPartyGenCandidates + 12], a ; i = 0 again
.pass2Loop
	call .loadRecord
	call .recordPasses
	jr nc, .pass2Next
	ld a, [wPartyGenTMCount]
	and a
	jr z, .pass2Found
	dec a
	ld [wPartyGenTMCount], a
.pass2Next
	ld hl, wPartyGenCandidates + 12
	inc [hl]
	jr .pass2Loop
; No bound check on i here: pass 1 already proved at least (target+1) records
; among the first `count` pass the SAME filter, so pass 2 finding its target
; before i reaches count is guaranteed, not merely hoped for.

; The Cup Lass ranks her sets instead of filtering them (custom_functions/
; cup_lass.asm): carry = the chosen record is in wPartyGenCandidates+4..11.
.cupLass
	rfarcall CupLassPickSet
	jr nc, .noMatch
.pass2Found:
	ld a, [wPartyGenCandidates + 9] ; origin_id = this set's LossOriginLabels index
	call PartyGenRecordOrigin
	ld c, 0
	ld a, [wPartyGenCandidates + 4]
	call PartyGenWriteMove
	ld c, 1
	ld a, [wPartyGenCandidates + 5]
	call PartyGenWriteMove
	ld c, 2
	ld a, [wPartyGenCandidates + 6]
	call PartyGenWriteMove
	ld c, 3
	ld a, [wPartyGenCandidates + 7]
	call PartyGenWriteMove
	scf
	ret
.noMatch:
	xor a
	ret

; Forms that draw another species' curated sets instead of MovesetFormIndex's.
; db species, form bits (MON_CATCH_RATE layout), species whose sets it uses
.formSetAliases
	db MEWTWO, ARMORED_MEWTWO_FORM << FORM_SHIFT, MEWTWO ; graphic only
	; Only graphic-only forms belong here. A form with its own stats or moves
	; gets its own catalog rows (Galarian Mr. Mime's MR_RIME alias was removed
	; 2026-10-28 for its own MR_MIME_GALAR sets; see ADDING_POKEMON.md).
	db 0

; Form index nonzero (a = form bits, still masked): scan MovesetFormIndex
; (data/trainers/movesets.asm) for (species, form). A hit copies the entry's
; last 4 bytes, which have MovesetSpeciesIndex's layout, to [0..3]. No entry
; means no sets: carry clear, and the caller takes the mix row's fallback,
; which rolls from the form's own learnset. Entry scratch is [6..11], the
; walk pointer [12..13]; .pass1Start resets both before they are reused.
.formLookup:
	rlca
	rlca
	rlca                            ; FORM_MASK bits 5-6 -> bits 0-1
	ld [wPartyGenCandidates + 5], a
	ld hl, MovesetFormIndex
.formScan
	ld a, l
	ld [wPartyGenCandidates + 12], a
	ld a, h
	ld [wPartyGenCandidates + 13], a
	ld a, BANK(MovesetFormIndex)
	ld de, wPartyGenCandidates + 6
	ld bc, MOVESET_FORM_ENTRY_SIZE
	call FarCopyData2
	ld a, [wPartyGenCandidates + 6] ; entry species; 0 ends the list
	and a
	jr z, .noMatch
	ld hl, wPartyGenCandidates + 4
	cp [hl]
	jr nz, .formNext
	ld a, [wPartyGenCandidates + 7] ; entry form index
	inc hl
	cp [hl]
	jr z, .formFound
.formNext
	ld a, [wPartyGenCandidates + 12]
	ld l, a
	ld a, [wPartyGenCandidates + 13]
	ld h, a
	ld bc, MOVESET_FORM_ENTRY_SIZE
	add hl, bc
	jr .formScan
.formFound
	ld hl, wPartyGenCandidates + 8
	ld de, wPartyGenCandidates
	ld bc, 4
	call CopyData
	jp .haveIndex

; Loads the i-th record (wPartyGenCandidates+12) of the species array
; described by wPartyGenCandidates+0..3 into wPartyGenCandidates+4..11.
; CLOBBERS af, bc, de, hl.
.loadRecord:
	ld a, [wPartyGenCandidates + 12]
	ld c, a
	ld b, 0
	sla c
	rl b
	sla c
	rl b
	sla c
	rl b                            ; bc = i * 8 (MOVESET_RECORD_SIZE)
	ld a, [wPartyGenCandidates]
	ld l, a
	ld a, [wPartyGenCandidates + 1]
	ld h, a
	add hl, bc                      ; hl = records base + i*8
	ld a, [wPartyGenCandidates + 3] ; bank
	ld de, wPartyGenCandidates + 4
	ld bc, 8
	jp FarCopyData2                 ; tail call; FarCopyData2 itself ends in ret

; OUTPUT: carry SET if the record just loaded (wPartyGenCandidates+4..11)
;         passes this mix's set_tier_mask AND the current level window:
;         lvl_min <= level <= lvl_max + slack_below.
;         A TIER_GAMBLER match (only MIX_GAMBLER asks for it) skips the window:
;         his sets suit him at any level. Other trainers reach the same records
;         through TIER_HARD, inside the window.
; The upper test is written as lvl_max + slack_below >= level so nothing
; underflows; the sum cannot pass 255 (see the ASSERT below).
; CLOBBERS af, hl, d; rental provenance query also clobbers bc/de.
.recordPasses:
	ld a, [wPartyGenCandidates + 15]
	and a
	jr z, .provenanceReady
	ld a, [wPartyGenCandidates + 9]
	ld e, a
	rfarcall RentalIsStadiumOrigin
	jr nc, .recordFail
.provenanceReady
	ld a, [wPartyGenCandidates + 8] ; tier
	ld hl, wPartyGenTMUsed          ; set_tier_mask
	and [hl]
	jr z, .recordFail
	and TIER_GAMBLER
	jr nz, .recordOk
	call .setLevel
	ld hl, wPartyGenCandidates + 10 ; lvl_min
	cp [hl]
	jr c, .recordFail                ; level < lvl_min
	inc hl                            ; lvl_max
	ld a, [hl]
	ld hl, wPartyGenCandidates + 13
	add [hl]
	ld d, a                           ; d = lvl_max + slack_below
	call .setLevel
	ld h, a
	ld a, d
	cp h
	jr c, .recordFail                 ; lvl_max + slack_below < level
.recordOk
	scf
	ret
.recordFail:
	xor a
	ret

; a = wCurEnemyLevel, clamped to the corpus ceiling (MOVESET_CORPUS_MAX_LEVEL).
.setLevel:
	ld a, [wCurEnemyLevel]
	cp MOVESET_CORPUS_MAX_LEVEL + 1
	ret c
	ld a, MOVESET_CORPUS_MAX_LEVEL
	ret

; Corpus lvl_min/lvl_max are 1-MOVESET_CORPUS_MAX_LEVEL (tools/gen_movesets.py).
ASSERT MOVESET_CORPUS_MAX_LEVEL + SET_LEVEL_SLACK_BELOW < 256, \
	"a set level slack this large would overflow .recordPasses' 8-bit sum"

; ===========================================================================
; PartyGenPickOne
;
; OUTPUT: a = the chosen move id, 0 if nothing is selectable
;
; REJECTION SAMPLING, not a weighted sum. Draw a candidate uniformly, then
; accept it with probability weight/64 from MoveRankWeightTable. Chosen over
; "sum the weights, roll inside the total, walk subtracting" because the sum
; over a ~70-candidate pool with weights up to 64 overflows a byte, forcing
; 16-bit accumulation AND a 16-bit modulo, for a distribution that is no better:
; rejection sampling is exactly proportional to weight.
;
; The retry budget bounds it. If every draw is rejected, the last ELIGIBLE draw
; is taken anyway, so the routine always terminates and a slot is never left
; empty because the dice were unkind. That tail is uniform rather than weighted,
; which is a real and deliberate bias: it only bites when the whole candidate
; pool sits in a low-weight rank, and taking a low-ranked move there is the
; correct outcome anyway.
;
; MSRC_LEARNSET_FULL skips the weighting entirely and accepts the first eligible
; draw, which is what distinguishes it from MSRC_RANDOM.
;
; A weak move past its grade's cap (PartyGenWeakCapped, WEAK_CAP_LEVEL_* in
; balance_constants.asm) is never accepted, unweighted sources included. It is
; taken only when the whole budget found no other eligible move: a Pokemon with
; nothing stronger at its level keeps a full moveset rather than an empty slot.
; ===========================================================================
PartyGenPickOne:
	ld b, PARTY_GEN_MAX_DRAWS
	ld hl, 0
	push hl                        ; h = the last eligible draw, l = the last capped one; 0 = none yet
.draw
	call PartyGenDrawCandidate     ; e = move id (0 = ineligible), c = weight (0 = capped)
	ld a, e
	and a
	jr z, .next
	pop hl
	ld a, c
	and a
	jr nz, .eligible
; A weak move past its cap (PartyGenWeakCapped) is never accepted on a draw. It is
; remembered apart, for the tail below, so that it fills a slot only when no
; other eligible move turned up in the whole budget.
	ld l, e
	push hl
	jr .next
.eligible
	ld h, e
	push hl                        ; remember it
	ld a, [wPartyGenSource]
	cp MSRC_LEARNSET_FULL
	jr z, .accept                  ; unweighted source
	call Random                    ; HOME; preserves bc/de/hl
	and 63
	cp c
	jr c, .accept                  ; roll < weight
.next
	dec b
	jr nz, .draw
; Budget spent. Take the last ELIGIBLE draw if there was one. This used to
; test only the final draw, so whenever that one draw was ineligible the pick
; came back empty with eligible moves left, and the roll stopped filling slots.
; Nothing the draws test changes within one pick, so that move is still legal.
; Only with none at all does a capped weak move get the slot, and never while
; MSRC_RANDOM_TM_ONLY is still on its TM segment: that source's level-up
; fallback comes first, since it may hold stronger moves than a weak TM.
	pop hl
	ld a, h
	and a
	jr nz, .tail
	ld a, [wPartyGenSource]
	cp MSRC_RANDOM_TM_ONLY
	jr nz, .capped
	ld a, [wPartyGenTMCount]
	and a
	jr z, .capped                  ; already on the level-up segment
	xor a                          ; 0: PartyGenRollMoveset's .poolDry switch
	ret
.capped
	ld a, l
	and a
	ret z
.tail
	ld e, a
	jr .charge
.accept
	pop hl                         ; drop the remembered draws
.charge
	call PartyGenChargeTMOnly      ; spends tm_cap if e is a TM-only move
	ld a, e
	ret

; ===========================================================================
; PartyGenDrawCandidate
;
; One uniform draw over the two candidate segments, with the eligibility filter
; applied.
;
; OUTPUT: e = the drawn move id, or 0 if the draw was ineligible
;         c = its acceptance weight out of 64, or 0 with a nonzero e when the
;             move is past its weak-move cap (PartyGenWeakCapped): eligible
;             only as PartyGenPickOne's last resort
; PRESERVES b (PartyGenPickOne's retry counter).
;
; The candidate space is [level-up segment][TM segment]. A draw below
; wPartyGenCandidateCount indexes the buffer; the rest index the set bits of
; wMonHLearnset.
; ===========================================================================
PartyGenDrawCandidate:
	push bc
; MSRC_RANDOM_TM_ONLY draws from the TM segment alone while it has one, then
; (PartyGenRollMoveset zeroes the count) from the level-up segment alone.
	ld a, [wPartyGenSource]
	cp MSRC_RANDOM_TM_ONLY
	jr nz, .bothSegments
	ld a, [wPartyGenTMCount]
	and a
	jr z, .bothSegments            ; with no TMs, both segments is the level-up one
	ld c, a
	call Rangerandom               ; a = 0 .. TM count-1; preserves bc/de
	ld hl, wPartyGenCandidateCount
	add [hl]                       ; past the level-up segment
	jr .drawn
.bothSegments
	ld a, [wPartyGenCandidateCount]
	ld c, a
	ld a, [wPartyGenTMCount]
	add c
	jr z, .none
	ld c, a
	call Rangerandom               ; a = 0 .. total-1; preserves bc/de
.drawn
	ld hl, wPartyGenCandidateCount
	cp [hl]
	jr c, .levelUpSegment

; --- TM segment ---
	sub [hl]
	call PartyGenTMMoveByIndex     ; a = the move for the a-th set learnset bit
	ld e, a
	and a
	jr z, .ineligible
	call PartyGenIsTMOnly          ; carry set if e is not level-learnable here
	jr nc, .filter
	call PartyGenTMCapReached
	jr c, .ineligible
	call PartyGenTMGated           ; carry set if this mon is under its grade's gate
	jr c, .ineligible
	jr .filter

; --- level-up segment ---
.levelUpSegment
	ld c, a
	ld b, 0
	ld hl, wPartyGenCandidates
	add hl, bc
	ld a, [hl]
	ld e, a
	and a
	jr z, .ineligible

; --- eligibility ---
.filter
	call PartyGenMoveAlreadyChosen
	jr c, .ineligible
	call PartyGenMoveRank          ; a = MOVE_RANK_* for the move in e
	cp MOVE_RANK_OFFLIST
	jr z, .ineligible              ; Splash, Teleport, Whirlwind, Struggle, ...
	ld c, a                        ; c = rank
	call PartyGenMoveForbidden
	jr c, .ineligible
	ld a, c
	call PartyGenRankWeight        ; a = weight out of 64 for (rank, rank_row); preserves bc/de
	and a
	jr z, .ineligible              ; weight 0 means unreachable for this row
; The weight parks in d, not c, so `pop bc` can restore the caller's retry
; counter in b first and c can then be overwritten. d is free here: e carries
; the move id and d is not part of this routine's output.
	ld d, a
	ld a, c                        ; the rank, still in c
	call PartyGenWeakCapped        ; carry set if past its grade's weak-move cap
	jr nc, .weightReady
	ld d, 0                        ; weight 0 with a move: last resort only
.weightReady
	pop bc
	ld c, d
	ret
.ineligible
	ld e, 0
	pop bc
	ld c, 0
	ret
.none
	ld e, 0
	pop bc
	ld c, 0
	ret

; ===========================================================================
; PartyGenMoveRank / PartyGenRankWeight / PartyGenMoveForbidden
; ===========================================================================

; INPUT: e = move id. OUTPUT: a = MOVE_RANK_*. CLOBBERS af, hl. PRESERVES bc/de.
PartyGenMoveRank:
	ld hl, MoveRankByID
	push bc
	ld c, e
	ld b, 0
	add hl, bc
	pop bc
	ld a, [hl]
	ret

; INPUT: a = MOVE_RANK_*. OUTPUT: a = acceptance weight out of 64.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenRankWeight:
	push bc
	push de
	ld e, a                        ; e = rank
	call PartyGenMixRow
	ld bc, 7                       ; mix row -> its rank_row byte
	add hl, bc
	ld a, [hl]                     ; a = RANK_ROW_*
	cp NUM_RANK_ROWS
	jr c, .rowInRange
	xor a                          ; a malformed row reads as the easiest one
.rowInRange
; The difficulty's DIFF_RANK_DELTA_*, clamped to BAD..ELITE. d is free (pushed).
	ld d, a
	call PartyGenDiffMods
	inc hl                         ; DIFF_MODS_RANK_DELTA
	ld a, d
	add [hl]
	bit 7, a
	jr z, .notBelowBad
	xor a
.notBelowBad
	cp NUM_RANK_ROWS
	jr c, .rowShifted
	ld a, NUM_RANK_ROWS - 1
.rowShifted
	ld hl, MoveRankWeightTable
	ld bc, NUM_MOVE_RANKS
	call AddNTimes                 ; hl -> that row
	ld c, e
	ld b, 0
	add hl, bc
	ld a, [hl]
	pop de
	pop bc
	ret

; INPUT: e = move id. OUTPUT: carry SET if the mix forbids it.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenMoveForbidden:
	push bc
	push de
	call PartyGenMoveFlags         ; de = this move's MOVEFLAG_* mask
	call PartyGenMixRow
	ld bc, 11                      ; mix row -> forbid_flags (low byte first)
	add hl, bc
	ld a, [hli]
	and e
	jr nz, .forbidden
	ld a, [hl]
	and d
	jr nz, .forbidden
	pop de
	pop bc
	xor a
	ret
.forbidden
	pop de
	pop bc
	scf
	ret

; INPUT: e = move id. OUTPUT: de = its 16-bit MOVEFLAG_* mask.
; CLOBBERS af, hl. PRESERVES bc.
;
; MoveFlagsByID (data/moves/move_ranks.asm) is generated by
; tools/reorder_move_ranks.py from the CORRECTED move-rankings corpus, with
; every mask bit already translated from the source's MOVEFLAG_* bit
; assignments to this tree's (they differ - see that script's header). bc is
; explicitly saved and restored around the index math below, rather than
; merely "not needed after", because PartyGenMoveForbidden's caller relies on
; this preserving bc across the call.
PartyGenMoveFlags:
	push bc
	ld hl, MoveFlagsByID
	ld c, e
	ld b, 0
	add hl, bc
	add hl, bc                     ; MoveFlagsByID + e*2 (2 bytes per entry)
	pop bc
	ld a, [hli]
	ld e, a
	ld a, [hl]
	ld d, a
	ret

; OUTPUT: bc = the current spec's require_flags mask (0 if none).
; CLOBBERS af, de, hl.
;
; A fresh read via PartyGenMixRow rather than a cached value: this is called
; only a handful of times per mon, so the extra in-bank read costs nothing,
; and it avoids every register-lifetime problem that keeping the mask alive
; across PartyGenSlotMonMoves/PartyGenMoveFlags (which between them clobber
; af/bc/de/hl) would otherwise create.
PartyGenRequireFlagsMask:
	call PartyGenMixRow
	ld de, 9                       ; mix row -> require_flags (low byte first)
	add hl, de
	ld a, [hli]
	ld c, a
	ld a, [hl]
	ld b, a
	ret

; INPUT: a = move id (0 = empty slot, never satisfies)
; OUTPUT: carry SET if this move's MOVEFLAG_* mask intersects the current
;         spec's require_flags mask.
; CLOBBERS af, bc, de, hl.
PartyGenMoveHasRequiredFlag:
	and a
	jr z, .no
	push af                         ; stash the move id across the mask fetch,
	                                 ; which clobbers af like everything else here
	call PartyGenRequireFlagsMask   ; bc = require mask
	pop af
	ld e, a
	call PartyGenMoveFlags          ; de = this move's flags; PRESERVES bc
	ld a, e
	and c
	jr nz, .yes
	ld a, d
	and b
	jr nz, .yes
.no:
	xor a
	ret
.yes:
	scf
	ret

; ===========================================================================
; PartyGenApplyRequireFlags
;
; Guarantees at least one of a just-built mon's four moves carries a bit from
; the spec's require_flags mask, WHEN A LEGAL CANDIDATE CARRYING ONE EXISTS.
; Called once at the tail of PartyGenRollMoveset on every exit path (the pool
; can run dry before all four slots fill), after the four move slots are
; already final.
;
; Does nothing when:
;   - the mix's require_flags mask is 0 (no requirement), or
;   - one of the four already-written moves already carries a required bit, or
;   - no candidate in the level-up+TM candidate space carries one. This is the
;     "when a legal candidate exists" clause - it must not loop or fail.
;
; A qualifying candidate replaces an EMPTY (NO_MOVE) slot if one exists -
; nothing sacrificed - else the slot holding the weakest already-chosen move
; (lowest MOVE_RANK_*; ties keep the earliest slot).
;
; Every register gets clobbered by the mix of calls this needs
; (PartyGenSlotMonMoves alone clobbers af/bc/hl), so slot indices and other
; loop state that must survive a sub-call are carried on the stack via
; push/pop pairs rather than in a register, throughout.
; ===========================================================================
PartyGenApplyRequireFlags:
	call PartyGenRequireFlagsMask   ; bc = require mask
	ld a, b
	or c
	ret z                            ; no requirement on this spec's mix row

; --- pass 1: does any already-chosen move already satisfy it? ---
	ld c, 0                          ; c = slot index 0..NUM_MOVES-1
.chosenLoop
	ld a, c
	cp NUM_MOVES
	jr nc, .chosenPassFailed
	push bc
	call PartyGenSlotMonMoves        ; hl -> MON_MOVES[0]
	pop bc
	push bc
	ld b, 0
	add hl, bc                       ; hl -> MON_MOVES[slot]
	pop bc
	ld a, [hl]
	push bc
	call PartyGenMoveHasRequiredFlag
	pop bc
	jr c, .satisfied                 ; already satisfied - nothing to do
	inc c
	jr .chosenLoop
.satisfied:
	ret
.chosenPassFailed:

; --- pass 2: pick the slot to (maybe) overwrite ---
; An empty slot wins immediately and unconditionally; otherwise the weakest
; already-chosen move's slot.
	ld c, 0                           ; c = slot index
	ld d, $FF                         ; d = best rank seen so far (worse than any real rank)
	ld e, 0                           ; e = best slot index found so far
.rankLoop
	ld a, c
	cp NUM_MOVES
	jr nc, .rankLoopDone
	push bc
	push de
	call PartyGenSlotMonMoves
	pop de
	pop bc
	push bc
	ld b, 0
	add hl, bc
	pop bc
	ld a, [hl]
	and a
	jr z, .isEmpty
	push bc
	push de
	ld e, a
	call PartyGenMoveRank             ; a = MOVE_RANK_* for this move; PRESERVES bc/de...
	pop de
	pop bc
	cp d
	jr nc, .rankNext                  ; not weaker than the current best
	ld d, a
	ld e, c
.rankNext:
	inc c
	jr .rankLoop
.isEmpty:
	ld e, c
.rankLoopDone:
; e = the slot to (possibly) overwrite.
	push de                           ; kept alive across the whole candidate scan below

; --- pass 3: scan the candidate space for a move carrying the flag ---
	ld a, [wPartyGenCandidateCount]
	ld b, a                           ; b = level-up candidate count (loop bound)
	ld d, 0                           ; d = index into wPartyGenCandidates
.levelUpLoop
	ld a, d
	cp b
	jr nc, .levelUpDone
	ld c, d
	ld hl, wPartyGenCandidates
	push bc
	ld b, 0
	add hl, bc
	ld a, [hl]
	pop bc
	push bc
	push de
	call .tryCandidate                ; carry + a = move id, if it qualifies
	pop de
	pop bc
	jr c, .writeIt
	inc d
	jr .levelUpLoop
.levelUpDone:

	ld a, [wPartyGenTMCount]
	ld b, a
	ld d, 0
.tmLoop
	ld a, d
	cp b
	jr nc, .noneFound
; PartyGenTMMoveByIndex takes its ordinal in `a` and then uses `d` AS THAT
; COUNTDOWN, so it returns with d clobbered - de must be saved here, not just
; bc. It was not, until 2026-09-10: d is this loop's index, so the first call
; reset it to 0, `inc d` made it 1, the next call reset it to 0 again, and the
; loop never reached b. Measured as 2,962,876 calls without returning.
;
; Nothing could reach it before Phase 3. MIX_ELITE is the only shipping mix row
; with a nonzero require_flags and no spec referenced MIX_ELITE until the round
; 6-8 leader specs landed, so the whole TM leg of this scan was dead code.
	push bc
	push de
	ld a, d
	call PartyGenTMMoveByIndex        ; a = the move for the d-th set TM bit
	pop de
	pop bc
	push bc
	push de
	call .tryCandidate
	pop de
	pop bc
	jr c, .writeIt
	inc d
	jr .tmLoop

.noneFound:
	pop de                             ; discard the target slot; nothing to write
	ret

.writeIt:
; a = the winning candidate's move id (from .tryCandidate). de was pushed
; once, above, holding the target slot in e.
	ld c, a                            ; stash the move id; unaffected by the pop below
	pop de                             ; e = target slot index
	ld a, c                            ; a = move id
	ld c, e                            ; c = slot index - PartyGenWriteMove's input
	jp PartyGenWriteMove               ; writes MON_MOVES[c] = a and its PP, then rets

; INPUT: a = candidate move id (0 = no such candidate, e.g. an unset level-up
;        buffer slot)
; OUTPUT: carry SET and a = move id, if it is a legal, not-yet-chosen
;         candidate carrying a required flag. Carry CLEAR otherwise.
; CLOBBERS af, bc, de, hl.
.tryCandidate:
	and a
	ret z                              ; carry already clear from `and a`
	push af                            ; stash the original candidate move id
	ld e, a
	call PartyGenMoveAlreadyChosen     ; carry set if already one of the 4 moves
	jr c, .tryCandidateReject
	call PartyGenMoveRank              ; e preserved; a = MOVE_RANK_*
	cp MOVE_RANK_OFFLIST
	jr z, .tryCandidateReject
	call PartyGenMoveForbidden         ; e preserved; carry set if the mix forbids it
	jr c, .tryCandidateReject
	ld a, e
	call PartyGenMoveHasRequiredFlag   ; carry set if it satisfies the requirement
	jr nc, .tryCandidateReject
	pop af                             ; a = the original candidate move id
	scf
	ret
.tryCandidateReject:
	pop af
	xor a
	ret

; ===========================================================================
; Candidate-space helpers
; ===========================================================================

; OUTPUT: wPartyGenTMCount = popcount(wMonHLearnset)
; CLOBBERS af, bc, de, hl
PartyGenCountTMs:
	ld hl, wMonHLearnset
	ld d, 0                        ; d = bits found
	ld e, 0                        ; e = bit index
.byteLoop
; Guarded before the read as well as inside the bit loop, so the walk cannot
; read one byte past the flag_array on a NUM_TM_HM that is a multiple of 8.
	ld a, e
	cp NUM_TM_HM
	jr nc, .done
	ld a, [hli]
	ld c, a
	ld b, 8
.bitLoop
	ld a, e
	cp NUM_TM_HM
	jr nc, .done                   ; the last byte is only partly used
	srl c
	jr nc, .bitNext
	inc d
.bitNext
	inc e
	dec b
	jr nz, .bitLoop
	jr .byteLoop
.done
	ld a, d
	ld [wPartyGenTMCount], a
	ret

; INPUT:  a = which SET bit of wMonHLearnset to take (0-based)
; OUTPUT: a = the corresponding move id, 0 if the index runs off the end
; CLOBBERS af, bc, de, hl
;
; ⚠ `d` IN PARTICULAR. This routine copies the input ordinal into d and counts
; it down, so a caller looping over TM indexes must NOT keep its loop counter
; there - and must push de, not just bc, across the call. PartyGenApplyRequireFlags
; did exactly that and span forever; see the note at its .tmLoop.
;
; Bit i of the bitfield means "can learn TMMovesForPartyGen[i]" - the convention
; CanLearnTM establishes in engine/items/tms.asm, where one counter indexes
; both. Bit order inside a byte is LSB-first, matching FlagAction's
; `mask = 1 << (index & 7)`.
PartyGenTMMoveByIndex:
	ld d, a                        ; d = the set-bit ordinal wanted
	ld hl, wMonHLearnset
	ld e, 0                        ; e = absolute bit index
	ld a, [hl]
	ld c, a
	ld b, 8
.loop
	ld a, e
	cp NUM_TM_HM
	jr nc, .offEnd
	srl c
	jr nc, .next
	ld a, d
	and a
	jr z, .found
	dec d
.next
	inc e
	dec b
	jr nz, .loop
	ld a, e
	cp NUM_TM_HM
	jr nc, .offEnd                 ; do not read past the flag_array
	inc hl
	ld a, [hl]
	ld c, a
	ld b, 8
	jr .loop
.found
	ld hl, TMMovesForPartyGen
	push de
	ld c, e
	ld b, 0
	add hl, bc
	pop de
	ld a, [hl]
	ret
.offEnd
	xor a
	ret

; INPUT:  e = move id
; OUTPUT: carry SET if the move is TM-ONLY, i.e. not also in the level-up
;         segment. A move that is both does not spend tm_cap.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenIsTMOnly:
	push bc
	ld a, [wPartyGenCandidateCount]
	and a
	jr z, .tmOnly
	ld b, a
	ld hl, wPartyGenCandidates
.loop
	ld a, [hli]
	cp e
	jr z, .alsoLevelUp
	dec b
	jr nz, .loop
.tmOnly
	pop bc
	scf
	ret
.alsoLevelUp
	pop bc
	xor a
	ret

; OUTPUT: carry SET if this slot has already taken its tm_cap of TM-only moves.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenTMCapReached:
	push bc
	push de
	call PartyGenMixRow
	ld bc, 8                       ; mix row -> tm_cap
	add hl, bc
	ld b, [hl]                     ; b = tm_cap; bc is restored by the pop below
; The difficulty's DIFF_TM_CAP_DELTA_*, clamped to 0..NUM_MOVES.
	call PartyGenDiffMods
	inc hl
	inc hl                         ; DIFF_MODS_TM_CAP_DELTA
	ld a, b
	add [hl]
	bit 7, a
	jr z, .notNegative
	xor a
.notNegative
	cp NUM_MOVES + 1
	jr c, .capShifted
	ld a, NUM_MOVES
.capShifted
	ld b, a
	ld a, [wPartyGenTMUsed]
; Compared as `used < cap` and then inverted, rather than as `cap < used`. The
; latter reads naturally and is off by one: used == cap must count as reached,
; and `cp` yields no carry on equality.
	cp b                           ; carry SET iff used < cap, i.e. room left
	ccf                            ; carry SET iff the cap is reached
	pop de
	pop bc
	ret

; INPUT:  e = a TM-only move id
; OUTPUT: carry SET if wCurEnemyLevel is under TMGateLevelByRank for its grade
;         plus the difficulty's DIFF_TM_GATE_SHIFT_* (the TM level gate,
;         balance_constants.asm). An off-list move returns carry clear: the
;         eligibility filter rejects it on its own.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenTMGated:
	call PartyGenMoveRank          ; a = MOVE_RANK_*; preserves bc/de
	cp MOVE_RANK_OFFLIST
	ret nc
	add LOW(TMGateLevelByRank)
	ld l, a
	adc HIGH(TMGateLevelByRank)
	sub l
	ld h, a                        ; hl = &TMGateLevelByRank[rank]
	push de
	ld d, [hl]                     ; d = the grade's gate
	call PartyGenDiffMods
	inc hl
	inc hl
	inc hl                         ; DIFF_MODS_TM_GATE_SHIFT
	ld a, d
	add [hl]
	jr nc, .noOverflow
	ld a, $FF
.noOverflow
	ld d, a
	ld a, [wCurEnemyLevel]
	cp d                           ; carry SET iff level < gate
	pop de
	ret

; INPUT:  a = MOVE_RANK_* of a candidate (never MOVE_RANK_OFFLIST: the filter
;         rejects those first)
; OUTPUT: carry SET if wCurEnemyLevel is at or past WeakCapLevelByRank for that
;         grade plus the difficulty's DIFF_TM_GATE_SHIFT_* (the weak-move cap,
;         balance_constants.asm). WEAK_CAP_NONE never caps, whatever the shift.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenWeakCapped:
	add LOW(WeakCapLevelByRank)
	ld l, a
	adc HIGH(WeakCapLevelByRank)
	sub l
	ld h, a                        ; hl = &WeakCapLevelByRank[rank]
	ld a, [hl]
	cp WEAK_CAP_NONE
	ret z                          ; equal: carry clear, never capped
	push de
	ld d, a                        ; d = the grade's cap
	call PartyGenDiffMods
	inc hl
	inc hl
	inc hl                         ; DIFF_MODS_TM_GATE_SHIFT
	ld a, d
	add [hl]
	jr nc, .noOverflow
	ld a, WEAK_CAP_NONE
.noOverflow
	ld d, a
	ld a, [wCurEnemyLevel]
	cp d                           ; carry SET iff level < cap
	ccf                            ; carry SET iff level >= cap
	pop de
	ret

; Spends one unit of tm_cap if the move in e is TM-only.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenChargeTMOnly:
	call PartyGenIsTMOnly
	ret nc
	ld hl, wPartyGenTMUsed
	inc [hl]
	ret

; INPUT:  e = move id
; OUTPUT: carry SET if it is already in one of this mon's four move slots.
; CLOBBERS af, bc, hl. PRESERVES de.
PartyGenMoveAlreadyChosen:
	call PartyGenSlotMonMoves
	ld b, NUM_MOVES
.loop
	ld a, [hli]
	and a
	jr z, .next                    ; an empty slot is not a match
	cp e
	jr z, .yes
.next
	dec b
	jr nz, .loop
	xor a
	ret
.yes
	scf
	ret

; ===========================================================================
; Enemy-mon struct helpers
; ===========================================================================

; hl -> the party_struct base of the most recently added enemy mon.
;
; The zero guard is load-bearing, not defensive noise. AddPartyMon returns
; early without adding when the party is already full, so a count of 0 reaching
; here would `dec a` to $FF and AddNTimes would add 255 x PARTYMON_STRUCT_LENGTH
; = 11,220 bytes to wEnemyMon1 - wrapping clean out of WRAM and landing in
; $0000-$1FFF, which is the MBC3 RAM-ENABLE register, not memory. The
; subsequent move/PP writes would toggle SRAM instead of writing anything.
; hl -> the party_struct of the mon this build step is working on, which is
; wPartyGenSlot's.
;
; Phase 5 changed the index from "wEnemyPartyCount - 1" to wPartyGenSlot. On the
; spec path the two are the same number by construction - PartyGenBuildSlot
; calls AddPartyMon for slot i and the count is i + 1 immediately afterwards,
; and n_mons is clamped to PARTY_LENGTH so AddPartyMon can never fail on a party
; that started empty. What the change buys is Phase 5's RogueApplyMixToParty,
; which walks a party that is ALREADY complete and so cannot use the count to
; name a slot.
PartyGenSlotMonBase:
	ld hl, wEnemyMon1
	jr PartyGenSlotOffset

; hl -> MON_MOVES of the same mon.
PartyGenSlotMonMoves:
	ld hl, wEnemyMon1Moves
	; fallthrough

; Guarded against an empty party so a caller that reaches here before any mon
; exists gets slot 0's address rather than walking backwards off the array.
PartyGenSlotOffset:
	ld a, [wEnemyPartyCount]
	and a
	ret z
	ld a, [wPartyGenSlot]
	ld bc, PARTYMON_STRUCT_LENGTH
	jp AddNTimes

; Zeroes this mon's four move ids and their PP.
PartyGenClearMoves:
	call PartyGenSlotMonMoves
	ld b, NUM_MOVES
	xor a
.moveLoop
	ld [hli], a
	dec b
	jr nz, .moveLoop
	call PartyGenSlotMonMoves
	ld bc, MON_PP - MON_MOVES
	add hl, bc
	ld b, NUM_MOVES
	xor a
.ppLoop
	ld [hli], a
	dec b
	jr nz, .ppLoop
	ret

; INPUT: a = move id, c = move slot (0..NUM_MOVES-1)
; Writes MON_MOVES[c] and its full PP into the last enemy mon.
; CLOBBERS af, bc, hl. PRESERVES de.
PartyGenWriteMove:
	push de
	ld e, a                        ; e = move id; the only pair a farcall spares
	push bc
	call PartyGenSlotMonMoves
	pop bc
	ld b, 0
	add hl, bc
	ld a, e
	ld [hl], a
	and a
	jr z, .writePP                 ; NO_MOVE: e is already zero, clear the PP too
	push hl
	farcall GetMoveMaxPPFar        ; e = move id in, its max PP out
	pop hl
.writePP
	ld bc, MON_PP - MON_MOVES
	add hl, bc
	ld a, e
	ld [hl], a
	pop de
	ret

; ===========================================================================
; PartyGenRecordOrigin
;
; a = LOSS_ORIGIN_* code / LossOriginLabels index for the mon in wPartyGenSlot.
; Read back by PrintLossOrigin on a blackout. Clobbers a and hl only.
; ===========================================================================
PartyGenRecordOrigin:
	push bc
	push af
	ld a, [wPartyGenSlot]
	ld c, a
	ld b, 0
	ld hl, wEnemyMoveOrigins
	add hl, bc
	pop af
	ld [hl], a
	pop bc
	ret

; ===========================================================================
; PartyGenApplyExplicitMoves
;
; Copies the four literal move ids out of the slot's BIT_POVR_MOVES field.
; Deliberately bypasses the rank table and the off-list exclusion: an author
; naming a move means that move, even Whirlwind.
; ===========================================================================
PartyGenApplyExplicitMoves:
	ld a, [wPartyGenSlot]
	ld b, a
	call PartyGenFindOverrideForSlot
	ret nc
	ld b, BIT_POVR_MOVES
	call PartyGenFieldPtr
	ret nc
	push hl                        ; hl -> the four literal move ids
	call PartyGenClearMoves
	pop hl
	ld c, 0
.loop
	push bc
	push hl
	ld a, [hl]
	call PartyGenWriteMove
	pop hl
	pop bc
	inc hl
	inc c
	ld a, c
	cp NUM_MOVES
	jr c, .loop
	ret

; ===========================================================================
; Phase 5: binding MovesetMixTable to wBattleCount
;
; Gym leaders and the Elite Four already reach their mix row through the spec
; record the round selects, so nothing here is needed for them. Everything
; below exists for the trainers that have NO spec: GetRandRoster's rarity-class
; rosters, which are most of the battles in a run. Those keep their own
; species, form and level choices; this
; applies the moveset half of the spec system to the party afterwards.
;
; Doing it afterwards rather than per-mon inside GetRandRoster is deliberate.
; That loop holds four live registers across every step (b = class loop,
; d = inner counter, e = minimum level, hl = difficulty-table cursor) and
; already brackets its form roll in three pushes for exactly that reason; it
; also lives in another bank, so each hook would be a farcall with the
; a/b/c/h/l destruction that implies. One call on a finished party needs none
; of that, and it is the same call for the mini-boss path.
; ===========================================================================

; ===========================================================================
; RogueBattleRound
;
; OUTPUT: b = round index 0-8, a = step within the round 0-9
;
; GetRunRoundStep is GetRandRoster's own split, shared rather than copied: the
; two have to agree about which battle is which, Endless included.
; ===========================================================================
RogueBattleRound:
	call GetRunRoundStep            ; b = round (held at 8 in Endless), a = step
; A Money Match fights as route step MONEY_MATCH_STEP of this round (Phase M),
; the PokeManiac and the Cup Lass as FINAL_ROUTE_STEP: the same override
; GetRandRoster applies.
; Touches only a and the flags, which leave as callers always got them: carry
; set (from the `cp` above), and Z clear on the override path.
	push hl
	ld hl, wMoneyMatchState
	bit BIT_MONEY_MATCH_ACTIVE, [hl]
	pop hl
	ret z
	ld a, [wTrainerClass]
	cp POKEMANIAC
	jr z, .finalRouteStep
	cp LASS                         ; the Cup Lass (only while ACTIVE, above)
	ld a, MONEY_MATCH_STEP
	jr nz, .mmStep
.finalRouteStep
	ld a, FINAL_ROUTE_STEP
.mmStep
	or a                            ; Z clear (a is a step, never 0)
	scf                             ; the carry the `cp ROUND_BATTLES` left
	ret

; ===========================================================================
; RogueBandIndex
;
; INPUT:  b = round index from RogueBattleRound (gyms already beaten, 0-8)
; OUTPUT: c = 0-based band, 0 .. NUM_GYM_BANDS - 1
;
; One band cut for every trainer kind: the band of the gym being fought towards.
; Round index r is fought on the way to gym r + 1, so r / GYM_BAND_ROUNDS is
; that gym's 0-based band - the same band gym_round_spec gives the leader's own
; spec (data/trainers/party_specs.asm), and the same pools. Index 8 (past gym 8,
; Victory Road) clamps to the last band.
; CLOBBERS af.
; ===========================================================================
RogueBandIndex:
	ld a, b
	ld c, -1
.divide
	inc c
	sub GYM_BAND_ROUNDS
	jr nc, .divide                 ; c = round index / GYM_BAND_ROUNDS
	ld a, c
	cp NUM_GYM_BANDS
	ret c
	ld c, NUM_GYM_BANDS - 1
	ret

; ===========================================================================
; RogueRosterMixId
;
; OUTPUT: a = the MovesetMixTable row for the roster trainer wBattleCount
;         implies.
;
; THE ROUTE/TRAINER LINE FALLS AT FINAL_ROUTE_STEP HERE AND AT FIRST_GYM_STEP IN
; GetRandRoster, and that is intended, not a drift. GetRandRoster puts
; FINAL_ROUTE_STEP - the final route trainer - on the ROUTE level table; the
; plan's difficulty grid groups it with the gym trainers, because "final route /
; gym trainer" is one row of that grid. FINAL_ROUTE_STEP is already the step
; that alone gets BIT_ROGUE_FINAL_TRAINER's level
; bonus and rarer class distribution, so giving it the tougher moveset row is
; the same statement about the same battle.
; ===========================================================================
RogueRosterMixId::
; Gambler's Paradise is outside the grid: every gambler slot takes its forced
; set (MIX_GAMBLER, party roster Phase 6). `ld` leaves the flags alone.
	ld a, [wTrainerClass]
	cp GAMBLER
	jr nz, .notGambler
	ld a, [wMoneyMatchState]       ; a Money Match Gambler takes the route
	bit BIT_MONEY_MATCH_ACTIVE, a  ; grid row (Phase M)
	ld a, MIX_GAMBLER
	ret z
.notGambler
; The Cup Lass (CUP_LASS_PLAN.md): a LASS fought as a wild-area resident takes
; her own sets. Keyed on the resident flag, so every route Lass keeps the grid.
; Class reloaded: on the Money Match Gambler's way here a holds MIX_GAMBLER.
	ld a, [wTrainerClass]
	cp LASS
	jr nz, .notCupLass
	ld a, [wMoneyMatchState]
	bit BIT_MONEY_MATCH_ACTIVE, a
	ld a, MIX_CUP_LASS
	ret nz
.notCupLass
	call RogueBattleRound          ; b = round index, a = step
	ld d, 0                        ; d = kind row 0: route trainers
	cp FINAL_ROUTE_STEP
	jr c, .gotKind
	ld d, NUM_GYM_BANDS            ; kind row 1: final route / gym trainers
.gotKind
	call RogueBandIndex            ; c = band
	ld a, c
	add d
	ld c, a
	ld b, 0
	ld hl, RosterMixByKindAndBand
	add hl, bc
	ld a, [hl]
	ret

; ===========================================================================
; RogueBossMixId
;
; OUTPUT: a = the gym-leader mix row for the current round, which is the plan's
;         "mini-boss / rival matches the gym leader of the same round": the
;         row the next leader's own spec uses.
; ===========================================================================
RogueBossMixId::
	call RogueBattleRound          ; b = round index
	call RogueBandIndex            ; c = band
	ld b, 0
	ld hl, GymMixByBand
	add hl, bc
	ld a, [hl]
	ret

; Both generated from <KIND>_BAND<n>_MIX (party_specs.asm), the same constants
; gym_round_spec reads, so no two readers of a band can drift apart.
RosterMixByKindAndBand:
	table_width NUM_GYM_BANDS, RosterMixByKindAndBand
	FOR n, 1, NUM_GYM_BANDS + 1
	db ROUTE_BAND{d:n}_MIX         ; steps 0-4
	ENDR
	FOR n, 1, NUM_GYM_BANDS + 1
	db TRAINER_BAND{d:n}_MIX       ; steps 5-9
	ENDR
	assert_table_length 2

GymMixByBand:
	table_width 1, GymMixByBand
	FOR n, 1, NUM_GYM_BANDS + 1
	db GYM_BAND{d:n}_MIX
	ENDR
	assert_table_length NUM_GYM_BANDS

; ===========================================================================
; Difficulty and movesets (MOVESET_DIFFICULTY_ANALYSIS_2026-10-27.md R2.3)
;
; MovesetMixTable as written is VERY HARD; each setting's row below says how
; much easier the movesets are, from the DIFF_* knobs in balance_constants.asm.
; Read on the hot path (every candidate draw reads the rank delta), so a row is
; reached by index, not by a search.
; ===========================================================================
DEF DIFF_MODS_SET_PCT       EQU 0
DEF DIFF_MODS_RANK_DELTA    EQU 1
DEF DIFF_MODS_TM_CAP_DELTA  EQU 2
DEF DIFF_MODS_TM_GATE_SHIFT EQU 3
DEF DIFF_MODS_SIZE          EQU 4

MACRO difficulty_moveset_mods
	db DIFF_SET_PCT_\1, LOW(DIFF_RANK_DELTA_\1), LOW(DIFF_TM_CAP_DELTA_\1), DIFF_TM_GATE_SHIFT_\1
	ASSERT DIFF_SET_PCT_\1 <= 100, "DIFF_SET_PCT_\1 is a percent"
ENDM

; One row per stored DIFFICULTY_* value, in stored order (DifficultyLevelPct's).
DifficultyMovesetMods:
	table_width DIFF_MODS_SIZE, DifficultyMovesetMods
	difficulty_moveset_mods NORMAL
	difficulty_moveset_mods EASY
	difficulty_moveset_mods VERY_EASY
	difficulty_moveset_mods HARD
	difficulty_moveset_mods VERY_HARD
	assert_table_length NUM_AI_DIFFICULTY_ROWS
ASSERT DIFFICULTY_NORMAL == 0 && DIFFICULTY_EASY == 1 && DIFFICULTY_VERY_EASY == 2 \
	&& DIFFICULTY_HARD == 3 && DIFFICULTY_VERY_HARD == 4, \
	"DifficultyMovesetMods rows are in stored DIFFICULTY_* order"

; OUTPUT: hl -> this difficulty's DifficultyMovesetMods row (a corrupt option
;         byte reads as NORMAL, the new-game default).
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenDiffMods:
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp NUM_AI_DIFFICULTY_ROWS
	jr c, .inRange
	xor a
.inRange
	ASSERT DIFF_MODS_SIZE == 4
	add a
	add a
	add LOW(DifficultyMovesetMods)
	ld l, a
	adc HIGH(DifficultyMovesetMods)
	sub l
	ld h, a
	ret

; OUTPUT: carry SET if this MSRC_SET slot may use a curated set: a 0..99 roll
;         under the difficulty's DIFF_SET_PCT_*. A character's own sets
;         (TIER_GAMBLER, TIER_CUP_LASS in the mix's tier mask) are the
;         character, not a difficulty lever: always allowed. So is an Elite Four
;         or Champion ace, except at a difficulty's 0%.
; CLOBBERS af, hl. PRESERVES bc/de.
PartyGenDiffAllowsSet:
	push bc
	call PartyGenMixRow
	ld bc, 6                       ; mix row -> set_tier_mask
	add hl, bc
	pop bc
	ld a, [hl]
	and TIER_GAMBLER | TIER_CUP_LASS
	jr z, .notCharacterSet
	scf
	ret
.notCharacterSet
; An Elite Four or Champion ace (the last slot on the ELITE-only row) does not take
; the chance of a generated set. VERY EASY's 0% still means no curated sets at all.
	ld a, [hl]
	cp TIER_ELITE
	jr nz, .roll
	ld a, [wPartyGenSlot]
	inc a
	ld hl, wPartyGenNMons
	cp [hl]
	jr nz, .roll
	call PartyGenDiffMods          ; hl -> DIFF_MODS_SET_PCT
	ld a, [hl]
	and a
	ret z                          ; carry clear
	scf
	ret
.roll
	call PartyGenDiffMods          ; hl -> DIFF_MODS_SET_PCT
	push bc
	ld c, 100
	call Rangerandom               ; a = 0..99; preserves bc/de/hl
	pop bc
	cp [hl]                        ; carry SET iff roll < percent
	ret

; ===========================================================================
; RogueApplyMixToParty
;
; INPUT: a = MovesetMixTable row id
;
; Re-rolls the movesets of an enemy party that is ALREADY complete, slot by
; slot, under that mix. Species, forms, levels and the party count are left
; exactly as the path that built them left them.
;
; It drives the ordinary Phase 2 machinery through a mix-only pseudo-spec (see
; MixOnlySpecs in data/trainers/party_specs.asm), so nothing downstream needs
; to know it is running without a real spec. The two things a finished party
; cannot take from a spec header are supplied here: the slot count, from
; wEnemyPartyCount into wPartyGenNMons, and each mon's level, from its own
; MON_LEVEL into wCurEnemyLevel.
;
; CLOBBERS: everything.
; ===========================================================================
RogueApplyMixToParty::
	ld b, a                        ; b = mix id
	ld a, [wEnemyPartyCount]
	and a
	ret z                          ; nothing was built, so nothing to mix
	cp PARTY_LENGTH + 1
	jr c, .countOk
	ld a, PARTY_LENGTH
.countOk
	ld [wPartyGenNMons], a

	ld a, b
	ld hl, MixOnlySpecs
	ld bc, MIX_ONLY_SPEC_SIZE
	call AddNTimes
	ld a, l
	ld [wPartyGenSpecPtr], a
	ld a, h
	ld [wPartyGenSpecPtr + 1], a

	call PartyGenAssignSources

	xor a
	ld [wPartyGenSlot], a
.slotLoop
	ld a, [wPartyGenNMons]
	ld b, a
	ld a, [wPartyGenSlot]
	cp b
	ret nc
; wCurEnemyLevel gates both the level-up candidate walk (GetLevelUpMovesFar)
; and the curated set's level band, and on this path it still holds whatever
; the LAST mon the builder made was - which is the right answer for exactly one
; of the slots. Read it back out of the mon being worked on instead.
	call PartyGenSlotMonBase
	ld bc, MON_LEVEL
	add hl, bc
	ld a, [hl]
	ld [wCurEnemyLevel], a
	call PartyGenApplyMoveset
	ld a, [wPartyGenSlot]
	inc a
	ld [wPartyGenSlot], a
	jr .slotLoop

; ===========================================================================
; Bank contract
;
; Every table above is read with a plain in-bank [hl]. Splitting any of them out
; of this section would not fail to assemble - it would read whatever data
; happened to sit at the same offset in whatever bank was mapped, which is this
; project's most-repeated bug (see the cross-bank-call notes). Fail the link
; instead.
; ===========================================================================
ASSERT BANK(RogueBuildParty) == BANK(PartySpecPointers), \
       "RogueBuildParty walks PartySpecPointers and the spec records in-bank"
ASSERT BANK(RogueBuildParty) == BANK(MovesetMixTable), \
       "RogueBuildParty reads MovesetMixTable in-bank"
ASSERT BANK(RogueBuildParty) == BANK(PartySpecOverrideFieldWidths), \
       "RogueBuildParty reads PartySpecOverrideFieldWidths in-bank"
ASSERT BANK(RogueBuildParty) == BANK(TrainerPoolTable), \
       "RogueBuildParty walks TrainerPoolTable and the species runs in-bank"
ASSERT BANK(RogueBuildParty) == BANK(MoveRankByID), \
       "RogueBuildParty reads MoveRankByID once per candidate draw; a farcall \
per lookup is not viable"
ASSERT BANK(RogueBuildParty) == BANK(MoveFlagsByID), \
       "PartyGenMoveFlags reads MoveFlagsByID in-bank, same reason as MoveRankByID"
ASSERT BANK(RogueBuildParty) == BANK(MoveRankWeightTable), \
       "RogueBuildParty reads MoveRankWeightTable in-bank"
ASSERT BANK(RogueBuildParty) == BANK(TMMovesForPartyGen), \
       "RogueBuildParty reads TMMovesForPartyGen in-bank"
ASSERT BANK(RogueBuildParty) == BANK(TMGateLevelByRank), \
       "PartyGenTMGated reads TMGateLevelByRank in-bank"
ASSERT BANK(RogueBuildParty) == BANK(WeakCapLevelByRank), \
       "PartyGenWeakCapped reads WeakCapLevelByRank in-bank"

; Outside-battle rental generation. Caller owns a temporary initialized enemy
; mon at slot 0, preserves overworld scratch, and copies out the result.
; Full final-trainer team size, quota assignment, then uniform slot sampling:
; no one-mon quota shrink, Gambler shortcut, leader mix or literal overrides.
RentalChooseTrainerSource::
	call RogueBattleRound
	push bc                         ; b = current round
	call RogueBandIndex
	ld b, 0
	ld hl, RosterMixByKindAndBand + NUM_GYM_BANDS
	add hl, bc
	ld a, [hl]
	ld hl, MixOnlySpecs
	ld bc, MIX_ONLY_SPEC_SIZE
	call AddNTimes
	ld a, l
	ld [wPartyGenSpecPtr], a
	ld a, h
	ld [wPartyGenSpecPtr + 1], a
	pop bc
	call RentalReadTrainerCounts
	ld hl, wPartyGenCandidates
	ld a, [hli]
	add [hl]
	inc hl
	add [hl]
	inc hl
	add [hl]
	and a
	jr nz, .nonempty
	inc a
.nonempty
	cp PARTY_LENGTH + 1
	jr c, .countReady
	ld a, PARTY_LENGTH
.countReady
	ld [wPartyGenNMons], a
	call PartyGenAssignSources
.sampleSlot
	ld a, [wPartyGenNMons]
	ld c, a
	call Rangerandom
	ld c, a
	ld b, 0
	ld hl, wPartyGenSlotSource
	add hl, bc
	ld a, [hl]
	ld [wPartyGenSource], a
	xor a
	ld [wPartyGenSlot], a
	ret

; Same upcoming-zone context as reward levels. Non-hub callers are in-stage;
; lobby and lobby bridge use the next door's route/gym tier. Run-start reward
; room precedes a route; paired-gym reward room precedes the next gym.
; b is the round index. Copy four class-count bytes to trainer scratch.
; Both tables share a bank; no returned raw ROM pointer escapes this reader.
RentalReadTrainerCounts:
	ldh a, [hCurMap]
	cp REWARD_ROOM
	jr nz, .notRewardRoom
	ld a, [wObtainedBadges]
	and a
	jr z, .route
	jr .gym
.notRewardRoom
	cp INDIGO_PLATEAU_LOBBY
	jr z, .hub
	cp OAKS_LAB
	jr nz, .gym
	ld a, [wWarpedFromWhichMap]
	cp INDIGO_PLATEAU_LOBBY
	jr nz, .gym
.hub
	push bc
	call RogueBattleRound
	pop bc
	cp ROUTE_BATTLES
	jr c, .route
.gym
	ld hl, trainer_difficulty_settings_gym
	jr .copy
.route
	ld hl, trainer_difficulty_settings
.copy
	ld a, b
	ld bc, 11
	call AddNTimes
	ld bc, 7                       ; final-trainer class counts, no size shrink
	add hl, bc
	ld a, BANK(trainer_difficulty_settings)
	ld de, wPartyGenCandidates
	ld bc, 4
	jp FarCopyData2

RentalGenerateMovesForSlot::
	call RentalChooseOfferSource
	ld a, [wPartyGenSource]
	cp MSRC_SET
	jr nz, .generated
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp DIFFICULTY_VERY_EASY
	jr z, .fallback
	call PartyGenMixRow
	ld bc, 6                       ; set tier mask
	add hl, bc
	ld e, [hl]
	call RentalApplyStadiumSetMoveset
	jr c, .ready
.fallback
	call PartyGenMixRow
	ld bc, MIX_FALLBACK_OFFSET
	add hl, bc
	ld a, [hl]
	ld [wPartyGenSource], a
.generated
; Rentals are the player's mons, so the difficulty's moveset penalties
; (DifficultyMovesetMods) do not apply: the roll runs as VERY HARD, the mix table
; as written. VERY EASY's own "no curated set" rule above still does.
	ld a, [wOptions2]
	push af
	and LOW(~DIFFICULTY_MASK)
	or DIFFICULTY_VERY_HARD
	ld [wOptions2], a
	call PartyGenRollMoveset
	pop af
	ld [wOptions2], a
.ready
	ld a, [wPartyGenSource]
	ld [wRentalOfferSource], a
	ret

ASSERT BANK(trainer_difficulty_settings) == BANK(trainer_difficulty_settings_gym)

; Rental-only override approved for rounds 5-8. Ordinary trainers and the
; representative team allocation remain unchanged. Half choose SET; half
; uniformly sample only generated slots from that allocation (no rejection).
RentalChooseOfferSource::
	call RentalChooseTrainerSource
	call RogueBattleRound
	ld a, b
	cp 4
	ret c
	cp 8
	ret nc
.stadiumRoll
	call Random
	add a
	jr nc, .generated
	ld a, MSRC_SET
	ld [wPartyGenSource], a
	ret
.generated
	ld hl, wPartyGenSlotSource
	ld a, [wPartyGenNMons]
	ld b, a
	ld c, 0
.count
	ld a, [hli]
	cp MSRC_SET
	jr z, .next
	inc c
.next
	dec b
	jr nz, .count
	ld a, c
	and a
	jr z, .fallback
.generatedRoll
	call Rangerandom
	ld c, a
	ld hl, wPartyGenSlotSource
	ld a, [wPartyGenNMons]
	ld b, a
.scan
	ld a, [hli]
	cp MSRC_SET
	jr z, .scanNext
	ld d, a
	ld a, c
	and a
	jr z, .found
	dec c
.scanNext
	dec b
	jr nz, .scan
.fallback
	call PartyGenMixRow
	ld bc, MIX_FALLBACK_OFFSET
	add hl, bc
	ld d, [hl]
.found
	ld a, d
	ld [wPartyGenSource], a
	ret
