; custom_functions/party_gen_aces.asm
;
; The spec builder's two steps for a replaced ace (Challenge 11's legendary, the
; Endless Uber). Out of "Trainer Parties" ($39) since 2026-12-15 for room: both work
; only on WRAM and through farcalls, and the builder farcalls them.
SECTION "Party Gen Aces", ROMX

; ===========================================================================
; PartyGenLegendaryBossAce
;
; Challenge 11 (Legendary Boss). On the team's LAST slot, the ace, asks
; RollLegendaryBossAce (rogue bank) whether this trainer's ace becomes a
; legendary. That routine owns every gate (bargain accepted, challenge 11,
; trainer class in LegendaryBossTable) and writes the species itself, because
; only the flags survive the farcall back.
;
; A swapped ace takes the form RollLegendaryBossAce writes to wSpawnForm (none,
; except Giovanni's Armored Mewtwo), and retains the slot's ordinary moveset
; source and difficulty roll. Only Endless Uber aces take the boss marker.
; The swap runs
; after the pool draw, so the uber filter in PartyGenPoolCandidateOk never sees
; the legendary: it keeps every leader uber-free outside this challenge and
; Endless (EndlessSpecAceUber).
; ===========================================================================
PartyGenLegendaryBossAce::
	ld a, [wPartyGenNMons]
	dec a
	ld b, a
; Red's last slot is his Pikachu, whatever happens: the Uber takes the one before.
; (Challenge 11 never reaches him, LegendaryBossTable lists gym leaders.)
	ld a, [wTrainerClass]
	cp RED_MINIBOSS
	jr z, .red
	cp RED_CHAMPION
	jr nz, .haveSlot
.red
	dec b
.haveSlot
	ld a, [wPartyGenSlot]
	cp b
	ret nz                         ; not the ace
	farcall RollLegendaryBossAce   ; WRAM in (and wSpawnForm out), carry out
	ret c                          ; challenge uses the slot's ordinary moveset source
	; Endless: the ace of a leader, Elite Four member, Champion or mini-boss may
	; become an Uber instead (custom_functions/endless.asm). Same contract, same
	; boss moveset path.
	farcall EndlessSpecAceUber
	ret nc
.swapped
	ld a, [wPartyGenSlot]
	ld c, a
	ld b, 0
	ld hl, wPartyGenSlotSource
	add hl, bc
	ld [hl], MSRC_SET | (1 << MSRC_LEGENDARY_BOSS_BIT)
	ret

; Last step of PartyGenBuildSlot.
PartyGenKeepLegendaryMoves::
; Preserve the generated challenge ace before overworld menus reuse the enemy
; party UNION. Keep the original four moves even if battle uses Transform.
	ld a, [wLegendaryBossSpecies]
	and a
	ret z
	ld b, a
	ld a, [wCurPartySpecies]
	cp b
	ret nz
	ld a, [wPartyGenNMons]
	dec a
	ld b, a
	ld a, [wPartyGenSlot]
	cp b
	ret nz
	ld hl, wEnemyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld de, wLegendaryBossMoves
	ld bc, NUM_MOVES
	jp CopyData
