SECTION "Turn Rewind", ROMX, BANK[$10]

; custom_functions/turn_rewind.asm
;
; LIVE as of 2026-08-07. This was briefly cut because wiring it in overflowed
; "Battle Core" (that ROM bank had ~1 free byte). It was reattached once the
; ELEMENT BOY work reclaimed ~117 bytes there by relocating
; HandleRecoilChallenge out to custom_functions/witch_battle_effects.asm; the
; four hooks below need 37 of those bytes. See KEY_ITEM_EFFECTS_PLAN_PC.md §5.
;
; TURN REWIND (reduced scope - see KEY_ITEM_EFFECTS_PLAN_PC.md §5). Restores
; only the player's active mon's HP/PP/status/stat-mods/battle-status from
; the START of the most recent turn - not a full battle-state snapshot.
; Refuses if no snapshot exists yet (turn 1), if this turn's snapshot was
; already restored once, if the mon leveled up since (the snapshot would give a
; move it just learned 0 PP, and the old level's stats), or if the player
; switched mons since the snapshot was taken (sTurnRewindBuf byte 0 doubles as both the saved wPlayerMonNumber AND,
; via a $ff sentinel, the "no snapshot" flag - a real party slot index is
; always 0-5, so $ff can never collide).
;
; Snapshot happens once per turn, at move-commit time (MainInBattleLoop's
; .selectEnemyMove seam, engine/battle/core.asm) - at that instant the state
; is still "start of turn N", so restoring it during turn N+1's menu undoes
; turn N exactly. This deliberately does NOT restore the enemy side (HP
; dealt/stat boosts applied last turn stay applied), which is a real,
; intentional asymmetry - see the plan doc.
;
; Field layout in sTurnRewindBuf (34 bytes):
;   0      wPlayerMonNumber (sentinel: $ff = no snapshot)
;   1-2    wBattleMonHP
;   3      wBattleMonStatus
;   4-7    wBattleMonPP            (NUM_MOVES, contiguous per battle_struct)
;   8-15   wBattleMonAttack..Special (contiguous per battle_struct)
;   16-23  wPlayerMonStatMods..End (contiguous named span, incl 2 pad bytes)
;   24-32  9 scattered single-byte fields (see the field list below) - each
;          copied individually rather than assumed contiguous, since only
;          the three runs above are macro-guaranteed to be adjacent
;   33     wBattleMonLevel, only compared, never restored

; The battle menu's ITEM list offers TURN REWIND whenever it is active; picking
; it runs TurnRewindRestore from BattleKeyItemGate
; (custom_functions/battle_menu_extras.asm), which prints the result. Each
; successful rewind spends one of wTurnRewindUsages, 2 + tier per run (ram/wram.asm).

; ============================================================
; TurnRewindInit — call once at battle start (InitBattleCommon,
; engine/battle/core.asm). Marks "no snapshot yet" for this battle.
; ============================================================
TurnRewindInit::
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a       ; select bank 1 explicitly; ambient bank is unreliable
	ld a, $ff
	ld [sTurnRewindBuf], a
	xor a
	ld [rRAMG], a
	ret

; ============================================================
; TurnRewindSnapshot — call once per turn, at move-commit time. No-ops if
; TURN REWIND isn't active, so the caller doesn't need to check first.
; CLOBBERS: af, bc, de, hl
; ============================================================
TurnRewindSnapshot::
	ld a, TURN_REWIND
	ld [wCurItem], a
	farcall GetKeyItemPowerInE
	ld a, e
	and a
	ret z                          ; not active - nothing to snapshot

	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a       ; select bank 1 explicitly; ambient bank is unreliable

	ld a, [wPlayerMonNumber]
	ld [sTurnRewindBuf + 0], a

	ld a, [wBattleMonHP]
	ld [sTurnRewindBuf + 1], a
	ld a, [wBattleMonHP + 1]
	ld [sTurnRewindBuf + 2], a

	ld a, [wBattleMonStatus]
	ld [sTurnRewindBuf + 3], a

	ld hl, wBattleMonPP
	ld de, sTurnRewindBuf + 4
	ld bc, NUM_MOVES
	call CopyData

	ld hl, wBattleMonAttack
	ld de, sTurnRewindBuf + 8
	ld bc, 8
	call CopyData

	ld hl, wPlayerMonStatMods
	ld de, sTurnRewindBuf + 16
	ld bc, wPlayerMonStatModsEnd - wPlayerMonStatMods
	call CopyData

	ld a, [wPlayerBattleStatus1]
	ld [sTurnRewindBuf + 24], a
	ld a, [wPlayerBattleStatus2]
	ld [sTurnRewindBuf + 25], a
	ld a, [wPlayerBattleStatus3]
	ld [sTurnRewindBuf + 26], a
	ld a, [wPlayerDisabledMove]
	ld [sTurnRewindBuf + 27], a
	ld a, [wPlayerDisabledMoveNumber]
	ld [sTurnRewindBuf + 28], a
	ld a, [wPlayerConfusedCounter]
	ld [sTurnRewindBuf + 29], a
	ld a, [wPlayerToxicCounter]
	ld [sTurnRewindBuf + 30], a
	ld a, [wPlayerSubstituteHP]
	ld [sTurnRewindBuf + 31], a
	ld a, [wPlayerNumAttacksLeft]
	ld [sTurnRewindBuf + 32], a
	ld a, [wBattleMonLevel]
	ld [sTurnRewindBuf + 33], a

	xor a
	ld [rRAMG], a
	ret

; ============================================================
; MoveSlotsSwapped: SwapMovesInMenu just swapped two of the active mon's move
; slots, wMenuItemToSwap and hCurrentMenuItem (both 1-based, still set). Swap
; the same slots in this mon's snapshot, or a rewind would give each move the
; other's PP and PP Ups, and the Disable. Then the AI's revealed-move bits
; follow, unless the swapped moves were copies made by Transform.
; CLOBBERS: af, bc, de, hl
; ============================================================
MoveSlotsSwapped::
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [wPlayerMonNumber]
	ld hl, sTurnRewindBuf + 0
	cp [hl]
	jr nz, .snapshotDone           ; none, or another mon's
	ld a, [wMenuItemToSwap]
	ld b, a
	call .ppSlot
	ld d, h
	ld e, l
	ldh a, [hCurrentMenuItem]
	ld c, a
	call .ppSlot
	ld a, [de]
	push af
	ld a, [hl]
	ld [de], a
	pop af
	ld [hl], a
	; the disabled move: slot in the high nibble, turns left in the low one
	ld hl, sTurnRewindBuf + 27
	ld a, [hl]
	swap a
	and $f
	cp b
	ld d, c
	jr z, .moveDisable
	cp c
	ld d, b
	jr nz, .snapshotDone
.moveDisable
	ld a, [hl]
	and $f
	swap d
	or d
	ld [hl], a
.snapshotDone
	xor a
	ld [rRAMG], a
	ld a, [wPlayerBattleStatus3]
	bit TRANSFORMED, a
	ret nz
	farcall AISwapRevealedMoveSlots
	ret
; hl = the snapshot's PP byte for 1-based slot a
.ppSlot
	add LOW(sTurnRewindBuf + 4 - 1)
	ld l, a
	adc HIGH(sTurnRewindBuf + 4 - 1)
	sub l
	ld h, a
	ret

; ============================================================
; TurnRewindRestore — called by BattleKeyItemGate when TURN REWIND is picked
; from the battle ITEM list. The list only shows active key items, so the item
; is known to be active; this only checks whether a usable snapshot exists.
; OUTPUT: Z set = refused (no snapshot, snapshot already used, different party
;         slot, leveled up since, or transformation),
;         Z clear (NZ) = restored. Flags survive the farcall back to the
;         caller (Bankswitch preserves flags).
; CLOBBERS: af, bc, de, hl
; ============================================================
TurnRewindRestore::
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a       ; select bank 1 explicitly; ambient bank is unreliable

	; jp, not jr: .refuse sits past the whole restore body, ~150 bytes away.
	ld a, [sTurnRewindBuf + 0]
	cp $ff
	jp z, .refuse                  ; no snapshot yet this battle, or already used
	ld b, a
	ld a, [wPlayerMonNumber]
	cp b
	jp nz, .refuse                 ; switched mons since the snapshot was taken
	; A level up since may have taught moves the snapshot has no PP for, and
	; raised the stats it would lower again (FOLLOWUPS #154).
	ld a, [wBattleMonLevel]
	ld hl, sTurnRewindBuf + 33
	cp [hl]
	jp nz, .refuse
	; The snapshot cannot restore species, moves, types, or max HP.
	ld hl, wPlayerBattleStatus3
	ld a, [sTurnRewindBuf + 26]
	xor [hl]
	and 1 << TRANSFORMED
	jp nz, .refuse

	ld a, [sTurnRewindBuf + 1]
	ld [wBattleMonHP], a
	ld a, [sTurnRewindBuf + 2]
	ld [wBattleMonHP + 1], a

	ld a, [sTurnRewindBuf + 3]
	ld [wBattleMonStatus], a

	ld hl, sTurnRewindBuf + 4
	ld de, wBattleMonPP
	ld bc, NUM_MOVES
	call CopyData

	ld hl, sTurnRewindBuf + 8
	ld de, wBattleMonAttack
	ld bc, 8
	call CopyData

	ld hl, sTurnRewindBuf + 16
	ld de, wPlayerMonStatMods
	ld bc, wPlayerMonStatModsEnd - wPlayerMonStatMods
	call CopyData

	ld a, [sTurnRewindBuf + 24]
	ld [wPlayerBattleStatus1], a
	ld a, [sTurnRewindBuf + 25]
	ld [wPlayerBattleStatus2], a
	ld a, [sTurnRewindBuf + 26]
	ld [wPlayerBattleStatus3], a
	ld a, [sTurnRewindBuf + 27]
	ld [wPlayerDisabledMove], a
	ld a, [sTurnRewindBuf + 28]
	ld [wPlayerDisabledMoveNumber], a
	ld a, [sTurnRewindBuf + 29]
	ld [wPlayerConfusedCounter], a
	ld a, [sTurnRewindBuf + 30]
	ld [wPlayerToxicCounter], a
	ld a, [sTurnRewindBuf + 31]
	ld [wPlayerSubstituteHP], a
	ld a, [sTurnRewindBuf + 32]
	ld [wPlayerNumAttacksLeft], a

; Spend the snapshot. A rewind does not take the turn, so the ITEM list comes
; back and a second rewind would copy the same values again and cost another
; charge for nothing. With the sentinel back in byte 0, a second one is refused
; with "Can't rewind right now!" and keeps its charge, like a rewind after a
; switch. The next move commit takes a fresh snapshot. Written here, before the
; callfar below, while SRAM bank 1 is still selected.
	ld a, $ff
	ld [sTurnRewindBuf + 0], a

; sync restored HP/status to the party slot too, exactly like TryKODefiance's
; revival does (engine/battle/core.asm, ~line 1358) - Gen 1 keeps wPartyMonN
; and wBattleMon as two separate copies that must be kept in sync manually.
; The shared write-back also caps HP at the party mon's own max HP, which a
; Super Transform borrowed HP pool can exceed. It touches no SRAM.
	callfar ReadPlayerMonCurHPAndStatus

; ...and PP, which the restore above refunds in wBattleMonPP. Without this the
; battle copy stayed one ahead of the party copy, and when the battle copy next
; reached 0, DecrementPP took the party byte from 0 to $FF (PP 63, all PP Ups):
; autoplay seed 124 (--vary --runs 2), Oddish's Absorb, measured 2026-10-21.
; A Transformed mon's battle PP belongs to the copied moves, not the party mon,
; so skip it then, exactly as DecrementPP does.
	ld a, [wPlayerBattleStatus3]
	bit TRANSFORMED, a
	jr nz, .ppSynced
	ld a, [wPlayerMonNumber]
	ld bc, PARTYMON_STRUCT_LENGTH
	ld hl, wPartyMon1PP
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, wBattleMonPP
	ld bc, NUM_MOVES
	call CopyData
.ppSynced

	xor a
	ld [rRAMG], a
	ld a, 1
	and a                           ; a=1 -> NZ = success
	ret
.refuse
	xor a
	ld [rRAMG], a
	ret                             ; a=0 from the xor above -> Z = refused
