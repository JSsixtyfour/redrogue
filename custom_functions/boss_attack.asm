; A wild area's boss always comes with an attack. A wild mon gets its last four
; level-up moves, which can all be status moves (Chansey L44); trainers' mons get
; PartyGenEnsureAttack for that, which works on trainer party slots only.
; Must share a bank with GetLevelUpMovesFar ("Evos Moves").

; LoadEnemyMonData, wild path, after WriteMonMoves and before the PP is filled.
; The header and its form are still this mon's. Clobbers af, bc, de, hl.
WildBossEnsureAttack::
	farcall IsStageBossBattle      ; carry = a wild area's boss
	ret nc
	ld de, wEnemyMonMoves
	; fallthrough

; de = four move slots. If none can deal damage, the most recently learned attack
; goes in the first empty slot, else slot 1. Needs wCurSpecies, wCurEnemyLevel and
; this mon's header. Draws no Random. Clobbers af, bc, de, hl.
EnsureLearnedAttack:
	ld h, d
	ld l, e
	ld b, NUM_MOVES
.scan
	ld a, [hli]
	call .canAttack
	ret c
	dec b
	jr nz, .scan
	push de
	call GetLevelUpMovesFar        ; fills wPartyGenCandidates, oldest first
	pop de
	ld a, [wPartyGenCandidateCount]
	ld c, a
.candidate
	ld a, c
	and a
	ret z                          ; learns no attack (Ditto)
	dec c
	ld b, 0
	ld hl, wPartyGenCandidates
	add hl, bc
	ld a, [hl]
	call .dealsDamage
	jr nc, .candidate
	ld c, [hl]                     ; the attack
	ld h, d
	ld l, e
	ld b, NUM_MOVES
.findEmpty
	ld a, [hl]
	and a
	jr z, .store
	inc hl
	dec b
	jr nz, .findEmpty
	ld h, d
	ld l, e                        ; full: the oldest move goes
.store
	ld [hl], c
	ret

; a = move id, 0 = none. Carry = it can deal damage. Both preserve bc, de, hl.
.canAttack
	cp METRONOME
	jr z, .yes
	cp MIRROR_MOVE
	jr z, .yes
	cp MIMIC
	jr z, .yes
	cp BIDE
	jr z, .yes
.dealsDamage
	and a
	ret z                          ; carry clear
	cp DREAM_EATER
	ret z                          ; carry clear
	push bc
	push de
	push hl
	ld e, a
	farcall AIMoveIdDealsDamage    ; carry survives the return
	pop hl
	pop de
	pop bc
	ret
.yes
	scf
	ret

; The four wild areas' join offers. Gives the beaten boss (wRoguePokemon1, wSpawnForm)
; at its fight's level with the moves it fought with. Carry = given, as GivePokemon.
GiveBossPokemon::
	farcall PCGetBossGiftLevel     ; keeps the level and shininess
	ld a, [wRoguePokemon1]
	ld b, a
	ld a, [wCurEnemyLevel]
	ld c, a
	call GivePokemon
	ret nc                         ; party and box full
	ld hl, wBoxMon1                ; a boxed gift goes to the front
	ld a, [wAddedToParty]
	and a
	jr z, .gotMon
	ld a, [wPartyCount]
	dec a
	ld hl, wPartyMon1
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
.gotMon
	push hl
	ld a, [hl]
	ld [wCurSpecies], a
	call PublishFormContext        ; reads the form at hl, keeps hl
	call GetMonHeader
	pop hl
	push hl
	ld de, MON_MOVES
	add hl, de
	ld d, h
	ld e, l
	call EnsureLearnedAttack
	pop hl
	ld d, h
	ld e, l
	ld bc, MON_PP - 1
	add hl, bc
	push hl
	ld hl, MON_MOVES
	add hl, de
	pop de
	predef LoadMovePPs             ; hl = moves, de = PP - 1; a new mon has full PP
	scf
	ret

ASSERT BANK(EnsureLearnedAttack) == BANK(GetLevelUpMovesFar), \
       "EnsureLearnedAttack plain-calls GetLevelUpMovesFar"
