; custom_functions/protagonist_team.asm
;
; Who Red, Green and Cynthia field, in both their roles. The party spec builder
; (engine/battle/rogue_build_party.asm) does everything else: levels, movesets,
; duplicates, Endless. Their specs name POOL_PROTAGONIST instead of a real pool, and
; PartyGenDrawFromPool then asks here for the slot's Pokemon.
;
;   Red    an equal-weight draw from RedPool, which grows as the run goes on. His
;          last slot is always Pikachu, pinned by the spec, so it never gets here.
;   Green  the ordinary trainer rarity draw (GetRandMon), with one slot a tier
;          rarer than the round's final route trainer.
;   Cynthia Green's draw on her own rows (CynthiaClasses), with the Time Warp
;          group weighted CYNTHIA_WARP_WEIGHT times in the group roll.
;
; All three prefer a different PRIMARY type in every slot, judged on the evolved species
; and its form. Legendaries are exempt both ways: never turned down for their type,
; and their type does not stop a later ordinary species.
;
; Legendary odds stay those of a plain draw. Repairing a type must not become a
; second chance at a legendary, so once a slot has drawn an ordinary species of a
; new family, the slot stays ordinary however many redraws follow.

SECTION "Protagonist Team", ROMX

; One draw is about 4 ms on DMG. Only Green's second Master slot ever runs out of new
; types (about 1 Champion team in 25), and then pays for every try before the battle.
DEF PROTAG_DRAW_TRIES EQU 40

; Scratch in the builder's move-candidate buffer, which is filled only after the
; slot's Pokemon exists.
DEF PROTAG_LOCKED   EQU 0 ; nonzero: this slot has drawn an ordinary species
DEF PROTAG_FALLBACK EQU 1 ; first acceptable species but for its type, then its form
DEF PROTAG_TRIES    EQU 3

; ============================================================
; ProtagonistDrawMon  -- farcalled from PartyGenDrawFromPool
; In: wTrainerClass, wPartyGenSlot, wCurEnemyLevel and the party built so far.
; Out: wCurPartySpecies and wSpawnForm, already evolved to the slot's level and
;      marked "use as written". Carry always set: there is always an answer.
; If no draw gives a new primary type, the first one that met the other rules is
; used. Clobbers everything.
; ============================================================
ProtagonistDrawMon::
	xor a
	ld [wRoguePreferGroup], a     ; belt and braces: only CynthiaDraw sets it
	ld [wPartyGenCandidates + PROTAG_LOCKED], a
	ld [wPartyGenCandidates + PROTAG_FALLBACK], a
	ld a, PROTAG_DRAW_TRIES
	ld [wPartyGenCandidates + PROTAG_TRIES], a
.try
	call ProtagonistIsRed
	jr nz, .notRed
	call RedDraw
	jr .drawn
.notRed
	ld a, [wTrainerClass]
	cp CYNTHIA
	jr z, .cynthia
	cp CYNTHIA_CHAMPION
	jr nz, .green
.cynthia
	call CynthiaDraw
	jr .drawn
.green
	call GreenDraw
.drawn                            ; d = species, e = form
	farcall EvolvePoolMon         ; to wCurEnemyLevel; publishes wCurPartySpecies
	ld a, e
	ld [wSpawnForm], a
	farcall TrainerFamilyUsed
	jr c, .reject
	ld a, [wCurPartySpecies]
	call IsLegendarySpecies
	jr nz, .ordinary
	ld a, [wPartyGenCandidates + PROTAG_LOCKED]
	and a
	jr z, .accept
	jr .reject
.ordinary
	ld hl, wPartyGenCandidates + PROTAG_LOCKED
	ld [hl], 1
	ASSERT PROTAG_FALLBACK == PROTAG_LOCKED + 1
	inc hl
	ld a, [hl]
	and a
	jr nz, .haveFallback
	ld a, [wCurPartySpecies]
	ld [hli], a
	ld a, [wSpawnForm]
	ld [hl], a
.haveFallback
	call ProtagonistTypeIsNew
	jr c, .accept
.reject
	ld hl, wPartyGenCandidates + PROTAG_TRIES
	dec [hl]
	jr nz, .try
	ld hl, wPartyGenCandidates + PROTAG_FALLBACK
	ld a, [hli]
	and a
	jr z, .reserve
	ld [wCurPartySpecies], a
	ld a, [hl]
	ld [wSpawnForm], a
	jr .accept
.reserve                          ; only duplicates came up: the roster's own way out
	farcall TrainerFamilyReserve
.accept
	ld hl, wSpawnForm
	set POOL_FORM_KEEP_BIT, [hl]  ; already evolved, so the builder must not
	scf
	ret

; Z if the trainer is Red, in either role. Clobbers a.
ProtagonistIsRed:
	ld a, [wTrainerClass]
	cp RED_MINIBOSS
	ret z
	cp RED_CHAMPION
	ret

; a = species -> Z if it is a legendary an ordinary draw can give, any form.
; Keeps everything but a.
IsLegendarySpecies:
	push hl
	push bc
	ld b, a
	ld hl, .legendaries
.next
	ld a, [hli]
	cp b
	jr z, .done
	and a
	jr nz, .next
	inc a                         ; NZ
.done
	pop bc
	pop hl
	ret
.legendaries
	db ARTICUNO, ZAPDOS, MOLTRES, RAIKOU, ENTEI, SUICUNE, 0

; Carry if the candidate's primary type is on nobody else's. Red's Pikachu counts
; from the start, though it is built last. Clobbers everything.
ProtagonistTypeIsNew:
	ld a, [wCurPartySpecies]
	ld [wCurSpecies], a
	ld [wFormContextSpecies], a
	ld a, [wSpawnForm]
	ld [wFormContextForm], a
	call GetMonHeader
	ld a, [wMonHType1]
	ld c, a
	call ProtagonistIsRed
	jr nz, .party
	ld a, c
	cp ELECTRIC
	jr z, .taken
.party
	ld a, [wEnemyPartyCount]
	and a
	jr z, .new
	ld b, a
	ld hl, wEnemyMon1Species
.mon
	ld a, [hl]
	call IsLegendarySpecies
	jr z, .next
	push hl
	ld de, MON_TYPE1 - MON_SPECIES
	add hl, de
	ld a, [hl]                    ; the built mon's own, so its form's
	pop hl
	cp c
	jr z, .taken
.next
	ld de, PARTYMON_STRUCT_LENGTH
	add hl, de
	dec b
	jr nz, .mon
.new
	scf
	ret
.taken
	and a
	ret

; ------------------------------------------------------------
; Red
; ------------------------------------------------------------

; Out: d = species, e = 0 (base form). Equal weight over every entry whose group is
; active and whose band has been reached.
RedDraw:
	farcall RogueGetActiveGroupMaskFar ; e = groups
	call GetRunRoundStep          ; b = round index 0-8; keeps e
	srl b                         ; bands are two rounds, as everyone's are
	ASSERT GYM_BAND_ROUNDS == 2
	ld d, b
	inc d                         ; d = first band not reached; 5 in round 9, the same as 4
	ld b, $ff
	call RedPoolWalk              ; a = how many
	ld c, a
	call Rangerandom
	ld b, a
	call RedPoolWalk
	ld e, 0
	ret

; b = which eligible entry ($ff: none, just count), d, e as above.
; Out: carry and d = its species, or carry clear and a = eligible entries.
; Clobbers bc/hl.
RedPoolWalk:
	ld hl, RedPool
	ld c, 0
.entry
	ld a, [hli]
	and a
	jr z, .end
	push bc
	ld c, a
	and %11
	cp d
	jr nc, .skip
	ld a, c
	srl a
	srl a
	and e
	jr z, .skip
	pop bc
	ld a, c
	cp b
	jr z, .hit
	inc c
	inc hl
	jr .entry
.skip
	pop bc
	inc hl
	jr .entry
.hit
	ld d, [hl]
	scf
	ret
.end
	ld a, c
	and a
	ret

; \1 = first band (1-4: rounds 1-2, 3-4, 5-6, 7 and later, the Champion included),
; \2 = species group bit, \3.. = species. One entry per line, so evolutions and
; Eevee's branches share their line's single chance.
MACRO red_pool
	DEF _flags = (\1 - 1) | (1 << (\2 + 2))
	SHIFT 2
	REPT _NARG
	db _flags, \1
	SHIFT
	ENDR
ENDM
RedPool:
	red_pool 1, BIT_GROUP_KANTO, BULBASAUR, CHARMANDER, SQUIRTLE, EEVEE, MACHOP, GROWLITHE, POLIWAG
	red_pool 1, BIT_GROUP_KANTO, GASTLY, NIDORAN_M, BELLSPROUT, MEOWTH, DODUO, DRATINI, KABUTO
	red_pool 1, BIT_GROUP_JOHTO, CHIKORITA, CYNDAQUIL, TOTODILE
	red_pool 2, BIT_GROUP_KANTO, SCYTHER, AERODACTYL
	red_pool 3, BIT_GROUP_KANTO, SNORLAX, LAPRAS, TAUROS, GYARADOS
	red_pool 4, BIT_GROUP_KANTO, ARTICUNO, ZAPDOS, MOLTRES
	red_pool 4, BIT_GROUP_JOHTO, RAIKOU, ENTEI, SUICUNE
	db 0

; ------------------------------------------------------------
; Green
; ------------------------------------------------------------
; GetRandMon's inverted classes. Its own rules (Rarer Foes, the witch, the Endless
; floors) run on top, as for every trainer.
DEF GREEN_P EQU 4
DEF GREEN_G EQU 3
DEF GREEN_U EQU 2
DEF GREEN_M EQU 1

; Out: d = species, e = form.
GreenDraw:
	ld hl, GreenClasses
	; fall through
; hl = the rows to draw from (GreenClasses or CynthiaClasses).
ProtagonistRowDraw:
	call ProtagonistSlotClass
	ld e, a
	farcall GetRandMonFar
	ld a, [wCurPartySpecies]
	ld d, a
	ld a, [wSpawnForm]
	ld e, a
	ret

; In: hl = the rows. Out: a = the class to ask for in this slot. Keeps hl
; through GetRunRoundStep, which touches only a and b.
ProtagonistSlotClass:
	ld a, [wPartyGenSlot]
	ld c, a                       ; c = slot
	ld a, [wEndlessDepth]
	and a
	jr nz, .endless
	call GetRunRoundStep          ; b = round index 0-8; keeps c
	ld a, b
	add a
	add b
	add a                         ; * PARTY_LENGTH
	ASSERT PARTY_LENGTH == 6
	add c
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	ret

; Endless keeps the last row (4 Ultra, 2 Master for Green, and Cynthia's row 9
; is the same; test_protagonist_teams holds both) while EndlessRosterClass
; turns one more slot of every roster to Master each round, so a slot that floor
; already lifts would waste the promotion. Promote the last slot it does not lift.
; s = Endless rounds so far: ordinary slots 4-5, and any slot with slot + s >= 6, are
; Master; slots 0-1 stay Ultra, then flip a coin each once s >= 5.
.endless
	ld a, c
	cp 3
	jr nc, .master                ; slots 4-5 always, 3 promoted or lifted
	call GetRunProgress
	srl a
	srl a
	srl a
	ASSERT ROUND_BATTLES == 8
	sub LAST_ROUND
	ld b, a                       ; b = s, 1 or more
	ld a, c
	and a
	jr z, .slot0
	add b
	cp PARTY_LENGTH - 1
	jr nc, .master
	ld a, GREEN_U
	ret
.slot0
; Every other slot is Master by now. The two coins an ordinary roster flips leave it
; all Master a quarter of the time; with one promoted, three quarters. GetRandMon
; flips one of them for this slot, so flip the other here.
	ld a, b
	cp PARTY_LENGTH - 1
	ld a, GREEN_U
	ret c
	call Random
	rrca
	ld a, GREEN_U
	ret nc
.master
	ld a, GREEN_M
	ret

; Rounds 1-9, weakest first: the round's final route trainer (trainer_difficulty_
; settings bytes 7-10) with its weakest Pokemon one tier rarer. The Champion uses
; round 9's. test_protagonist_teams checks every row against that table.
; Rounds 2 and 3 are her own (2026-12-17): all Great, they were the easiest of any
; mini-boss. She builds up to an Ultra ace instead, from a Poke opener that is also
; GREEN_OPENER_LEVEL_DROP levels low.
GreenClasses:
	table_width PARTY_LENGTH
	db GREEN_G, GREEN_G, 0, 0, 0, 0
	db GREEN_P, GREEN_G, GREEN_U, 0, 0, 0
	db GREEN_P, GREEN_G, GREEN_G, GREEN_U, 0, 0
	db GREEN_G, GREEN_G, GREEN_G, GREEN_G, 0, 0
	db GREEN_G, GREEN_G, GREEN_U, GREEN_U, GREEN_U, 0
	db GREEN_G, GREEN_U, GREEN_U, GREEN_U, GREEN_U, 0
	db GREEN_G, GREEN_U, GREEN_U, GREEN_U, GREEN_U, GREEN_M
	db GREEN_G, GREEN_U, GREEN_U, GREEN_U, GREEN_U, GREEN_M
	db GREEN_U, GREEN_U, GREEN_U, GREEN_U, GREEN_M, GREEN_M
	assert_table_length NUM_MINIBOSS_TIERS

; ------------------------------------------------------------
; Cynthia
; ------------------------------------------------------------

; Out: d = species, e = form. Green's draw on her rows, with the Time Warp group
; weighted while GetRandMonFar runs. The byte is cleared again straight after, so
; no other caller of the roller (rewards, wild draws, rosters) ever sees it.
CynthiaDraw:
	ld a, SPECIES_GROUP_WARP + 1
	ld [wRoguePreferGroup], a
	ld hl, CynthiaClasses
	call ProtagonistRowDraw
	xor a
	ld [wRoguePreferGroup], a     ; keeps d and e
	ret

; Rounds 1-9, weakest first: the round's final route trainer (trainer_difficulty_
; settings bytes 7-10) with its weakest Pokemon one tier rarer, as Green's rule
; reads, but on her stage-event team sizes (STAGE_EVENT_R<n>_MONS, the same
; counts). Not GreenClasses: Green's rounds 2 and 3 are tuned for mini-boss
; levels. Her Champion uses round 9's row, as Green's does.
CynthiaClasses:
	table_width PARTY_LENGTH
	db GREEN_G, GREEN_G, 0, 0, 0, 0
	db GREEN_G, GREEN_G, GREEN_G, 0, 0, 0
	db GREEN_G, GREEN_G, GREEN_G, GREEN_G, 0, 0
	db GREEN_G, GREEN_G, GREEN_G, GREEN_G, 0, 0
	db GREEN_G, GREEN_G, GREEN_U, GREEN_U, GREEN_U, 0
	db GREEN_G, GREEN_U, GREEN_U, GREEN_U, GREEN_U, 0
	db GREEN_G, GREEN_U, GREEN_U, GREEN_U, GREEN_U, GREEN_M
	db GREEN_G, GREEN_U, GREEN_U, GREEN_U, GREEN_U, GREEN_M
	db GREEN_U, GREEN_U, GREEN_U, GREEN_U, GREEN_M, GREEN_M
	assert_table_length NUM_STAGE_EVENT_TIERS
; ProtagonistSlotClass indexes both tables by the same round.
ASSERT NUM_STAGE_EVENT_TIERS == NUM_MINIBOSS_TIERS
