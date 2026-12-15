TransformEffect_:
	; Fails against a target in the air or underground (Fly/Dig). Vanilla read
	; the user's own BattleStatus1 on the player's turn and hWhoseTurn on the
	; enemy's, so it never failed (fix from Pokemon Yume b467bc25a).
	ldh a, [hWhoseTurn]
	and a
	ld hl, wBattleMonSpecies
	ld de, wEnemyMonSpecies
	ld bc, wEnemyBattleStatus3
	ld a, [wPlayerBattleStatus1] ; enemy's turn: the target is the player's mon
	jr nz, .hitTest
; player's turn
	ld hl, wEnemyMonSpecies
	ld de, wBattleMonSpecies
	ld bc, wPlayerBattleStatus3
	xor a
	ld [wPlayerMoveListIndex], a
	ld a, [wEnemyBattleStatus1]  ; the target is the enemy's mon
.hitTest
	bit INVULNERABLE, a ; is the target invulnerable (mid Fly/Dig)?
	jp nz, .failed
	; Fails if the user or the target has already transformed, as in later
	; generations. Two mons that only know Transform would otherwise copy
	; each other forever: each Transform refills the user's PP to 5, so no one
	; ever runs dry and Struggles, and a trainer battle cannot be fled (found
	; by the autoplay bot, 2026-10-20). Now a transformed mon's Transform
	; fails, its PP drains (enemies spend PP too, enemy_move_pp.asm), and
	; Struggle ends it.
	ld a, [wPlayerBattleStatus3]
	push hl
	ld hl, wEnemyBattleStatus3
	or [hl]
	pop hl
	bit TRANSFORMED, a
	jp nz, .failed
	push hl
	push de
	push bc
	ld hl, wPlayerBattleStatus2
	ldh a, [hWhoseTurn]
	and a
	jr z, .transformEffect
	ld hl, wEnemyBattleStatus2
.transformEffect
; animation(s) played are different if target has Substitute up
	bit HAS_SUBSTITUTE_UP, [hl]
	push af
	ld hl, HideSubstituteShowMonAnim
	ld b, BANK(HideSubstituteShowMonAnim)
	call nz, Bankswitch
	ld a, [wOptions]
	add a
	ld hl, PlayCurrentMoveAnimation
	ld b, BANK(PlayCurrentMoveAnimation)
	jr nc, .gotAnimToPlay
	ld hl, AnimationTransformMon
	ld b, BANK(AnimationTransformMon)
.gotAnimToPlay
	call Bankswitch
	ld hl, ReshowSubstituteAnim
	ld b, BANK(ReshowSubstituteAnim)
	pop af
	call nz, Bankswitch
	pop bc
	ld a, [bc]
	set TRANSFORMED, a ; mon is now transformed
	ld [bc], a
	pop de
	pop hl
	push hl
; transform user into opposing Pokemon
; species
	ld a, [hl]
	ld [de], a
; type 1 and type 2
	ld bc, $5
	add hl, bc
	inc de
	inc de
	inc de
	inc de
	inc de
	ld bc, 2
	call CopyData
; Skip the catch rate byte - do NOT copy it. Vanilla lumped it into a single
; 7-byte "type 1, type 2, catch rate, moves" copy, but in this ROM
; MON_CATCH_RATE is a flag field (ghost / fusion / type variant / special form -
; see MON_CATCH_RATE_BITFIELD_PC.md), so copying it laundered flags between the
; two mons: a transformed Light Ball Pikachu / Thick Club Marowak lost its form
; for the rest of the battle, and an enemy Ditto that transformed into a flagged
; player mon inherited that mon's boosts. The user keeps its own byte instead.
; A preserved flag stays inert while transformed anyway, because the capability
; lookup (GetSpecialFormCaps) is keyed on the struct's species, which Transform
; has already overwritten with the target's.
	inc hl
	inc de
; moves
	ld bc, NUM_MOVES
	call CopyData
	ldh a, [hWhoseTurn]
	and a
	jr z, .next
; save enemy mon DVs at wTransformedEnemyMonOriginalDVs
; Shin Red import Phase 4 (4.18-T3): skip the save if the enemy is already
; Transformed, so re-transforming can't overwrite the true original DVs with
; already-borrowed ones
	ld a, [wEnemyBattleStatus3]
	bit TRANSFORMED, a
	jr nz, .next
	ld a, [de]
	ld [wTransformedEnemyMonOriginalDVs], a
	inc de
	ld a, [de]
	ld [wTransformedEnemyMonOriginalDVs + 1], a
	dec de
.next
; Shin Red import Phase 4 (4.18-T4): clear the transforming side's own
; Disable state now that the transform is committed - otherwise a stale
; disabled *slot index* carries onto a different, borrowed move and locks
; out an unrelated move for the rest of the battle
	ldh a, [hWhoseTurn]
	and a
	jr nz, .clearEnemyDisable
	xor a
	ld [wPlayerDisabledMove], a
	ld [wPlayerDisabledMoveNumber], a
	jr .disableCleared
.clearEnemyDisable
	xor a
	ld [wEnemyDisabledMove], a
	ld [wEnemyDisabledMoveNumber], a
.disableCleared
; DVs
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hli]
	ld [de], a
	inc de
; Skip level and max HP
	inc hl
	inc hl
	inc hl
	inc de
	inc de
	inc de
; Attack, Defense, Speed, and Special stats
	ld bc, (NUM_STATS - 1) * 2
	call CopyData
	ld bc, wBattleMonMoves - wBattleMonPP
	add hl, bc ; ld hl, wBattleMonMoves
	ld b, NUM_MOVES
.copyPPLoop
; 5 PP for all moves
	ld a, [hli]
	and a
	jr z, .lessThanFourMoves
	ld a, 5
	ld [de], a
	inc de
	dec b
	jr nz, .copyPPLoop
	jr .copyStats
.lessThanFourMoves
; 0 PP for blank moves
	xor a
	ld [de], a
	inc de
	dec b
	jr nz, .lessThanFourMoves
.copyStats
; original (unmodified) stats and stat mods
	pop hl                       ; the TARGET's battle struct
	ld a, [hl]
	ld [wNamedObjectIndex], a
	ld [wFormContextSpecies], a  ; "transformed into A-MEOWTH": the target's
	ld bc, MON_CATCH_RATE        ; own form (bc is reloaded below)
	add hl, bc
	ld a, [hl]
	and FORM_MASK
	rlca                         ; bits 5-6 -> 0..3
	rlca
	rlca
	ld [wFormContextForm], a
	call GetMonName
	ld hl, wEnemyMonUnmodifiedAttack
	ld de, wPlayerMonUnmodifiedAttack
	call .copyBasedOnTurn ; original (unmodified) stats
	ld hl, wEnemyMonStatMods
	ld de, wPlayerMonStatMods
	call .copyBasedOnTurn ; stat mods
; Super Transform's success path ends here too.
.succeeded
	ld hl, TransformedText
	call PrintText
	farjp ReapplyPlayerStatEffectsAfterTransform

.copyBasedOnTurn
	ldh a, [hWhoseTurn]
	and a
	jr z, .gotStatsOrModsToCopy
	push hl
	ld h, d
	ld l, e
	pop de
.gotStatsOrModsToCopy
	ld bc, (NUM_STATS - 1) * 2
	jp CopyData

.failed
	ld c, MOVE_ANNOUNCE_DELAY
	call DelayFrames
	ld hl, PrintButItFailedText_
	jp EffectCallBattleCore

TransformedText:
	text_far _TransformedText
	text_end

; SuperTransformEffect_ is a parallel copy of TransformEffect_ above, not a
; refactor of it - this is deliberate. It's a few dozen duplicated lines, but
; it means normal Transform (used by Mew, wild Ditto, AI trainers, etc.) is
; completely unaffected by this gift-mon-exclusive move; nothing here is
; shared, so nothing here can break it.
;
; Differences from TransformEffect_: on top of every step Transform normally
; does (species/type/moves/DVs/stats/stat mods - note stat mods already include
; the target's current stage boosts/drops, e.g. a Swords Dance buff, since
; that's just how vanilla Transform works here), the user also takes the
; target's max HP and current HP, and full base PP instead of a flat 5. Only
; the battle copy borrows the HP pool: every battle-to-party write-back ends in
; ClampPartyMonHPToMax, so the party mon never holds more than its own max HP.
SuperTransformEffect_:
	; Fails against a target in the air or underground (Fly/Dig). Vanilla read
	; the user's own BattleStatus1 on the player's turn and hWhoseTurn on the
	; enemy's, so it never failed (fix from Pokemon Yume b467bc25a).
	ldh a, [hWhoseTurn]
	and a
	ld hl, wBattleMonSpecies
	ld de, wEnemyMonSpecies
	ld bc, wEnemyBattleStatus3
	ld a, [wPlayerBattleStatus1] ; enemy's turn: the target is the player's mon
	jr nz, .hitTest
; player's turn
	ld hl, wEnemyMonSpecies
	ld de, wBattleMonSpecies
	ld bc, wPlayerBattleStatus3
	xor a
	ld [wPlayerMoveListIndex], a
	ld a, [wEnemyBattleStatus1]  ; the target is the enemy's mon
.hitTest
	bit INVULNERABLE, a ; is the target invulnerable (mid Fly/Dig)?
	jp nz, .failed
	; Fails if the user or the target has already transformed, as in later
	; generations. Two mons that only know Transform would otherwise copy
	; each other forever: each Transform refills the user's PP to 5, so no one
	; ever runs dry and Struggles, and a trainer battle cannot be fled (found
	; by the autoplay bot, 2026-10-20). Now a transformed mon's Transform
	; fails, its PP drains (enemies spend PP too, enemy_move_pp.asm), and
	; Struggle ends it.
	ld a, [wPlayerBattleStatus3]
	push hl
	ld hl, wEnemyBattleStatus3
	or [hl]
	pop hl
	bit TRANSFORMED, a
	jp nz, .failed
	push hl
	push de
	push bc
	ld hl, wPlayerBattleStatus2
	ldh a, [hWhoseTurn]
	and a
	jr z, .transformEffect
	ld hl, wEnemyBattleStatus2
.transformEffect
; animation(s) played are different if target has Substitute up
	bit HAS_SUBSTITUTE_UP, [hl]
	push af
	ld hl, HideSubstituteShowMonAnim
	ld b, BANK(HideSubstituteShowMonAnim)
	call nz, Bankswitch
	ld a, [wOptions]
	add a
	ld hl, PlayCurrentMoveAnimation
	ld b, BANK(PlayCurrentMoveAnimation)
	jr nc, .gotAnimToPlay
	ld hl, AnimationTransformMon
	ld b, BANK(AnimationTransformMon)
.gotAnimToPlay
	call Bankswitch
	ld hl, ReshowSubstituteAnim
	ld b, BANK(ReshowSubstituteAnim)
	pop af
	call nz, Bankswitch
	pop bc
	ld a, [bc]
	set TRANSFORMED, a ; mon is now transformed
	ld [bc], a
	pop de
	pop hl
	push hl
; transform user into opposing Pokemon
; species
	ld a, [hl]
	ld [de], a
; type 1 and type 2
	ld bc, $5
	add hl, bc
	inc de
	inc de
	inc de
	inc de
	inc de
	ld bc, 2
	call CopyData
; Skip the catch rate byte - do NOT copy it. Vanilla lumped it into a single
; 7-byte "type 1, type 2, catch rate, moves" copy, but in this ROM
; MON_CATCH_RATE is a flag field (ghost / fusion / type variant / special form -
; see MON_CATCH_RATE_BITFIELD_PC.md), so copying it laundered flags between the
; two mons: a transformed Light Ball Pikachu / Thick Club Marowak lost its form
; for the rest of the battle, and an enemy Ditto that transformed into a flagged
; player mon inherited that mon's boosts. The user keeps its own byte instead.
; A preserved flag stays inert while transformed anyway, because the capability
; lookup (GetSpecialFormCaps) is keyed on the struct's species, which Transform
; has already overwritten with the target's.
	inc hl
	inc de
; moves
	ld bc, NUM_MOVES
	call CopyData
	ldh a, [hWhoseTurn]
	and a
	jr z, .next
; save enemy mon DVs at wTransformedEnemyMonOriginalDVs
; Shin Red import Phase 4 (4.18-T3): skip the save if the enemy is already
; Transformed, so re-transforming can't overwrite the true original DVs with
; already-borrowed ones
	ld a, [wEnemyBattleStatus3]
	bit TRANSFORMED, a
	jr nz, .next
	ld a, [de]
	ld [wTransformedEnemyMonOriginalDVs], a
	inc de
	ld a, [de]
	ld [wTransformedEnemyMonOriginalDVs + 1], a
	dec de
.next
; DVs
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hli]
	ld [de], a
	inc de
; Skip level
	inc hl
	inc de
; Max HP, Attack, Defense, Speed, and Special stats. Unlike vanilla Transform,
; max HP is copied too: the user takes the target's whole HP pool, and its
; current HP is copied below. The party struct keeps the user's own max HP;
; ClampPartyMonHPToMax caps the HP written back to it.
	ld bc, NUM_STATS * 2
	call CopyData
	ld bc, wBattleMonMoves - wBattleMonPP
	add hl, bc ; ld hl, wBattleMonMoves
; full base PP for each copied move (vanilla Transform gives a flat 5
; instead)
	dec de    ; LoadMovePPs writes starting at de+1, matching its own loop
	predef LoadMovePPs
.copyStats
; original (unmodified) stats and stat mods
	pop hl                       ; the TARGET's battle struct
	ld a, [hl]
	ld [wNamedObjectIndex], a
	ld [wFormContextSpecies], a  ; "transformed into A-MEOWTH": the target's
	ld bc, MON_CATCH_RATE        ; own form (bc is reloaded below)
	add hl, bc
	ld a, [hl]
	and FORM_MASK
	rlca                         ; bits 5-6 -> 0..3
	rlca
	rlca
	ld [wFormContextForm], a
	call GetMonName
	ld hl, wEnemyMonUnmodifiedAttack
	ld de, wPlayerMonUnmodifiedAttack
	call .copyBasedOnTurn ; original (unmodified) stats
	ld hl, wEnemyMonStatMods
	ld de, wPlayerMonStatMods
	call .copyBasedOnTurn ; stat mods
; --- Super Transform addition starts here ---
; copy the target's current HP onto the user. No clamp: the user's max HP is
; the target's now (copied above), so the target's current HP always fits.
	ldh a, [hWhoseTurn]
	and a
	ld hl, wEnemyMonHP
	ld de, wBattleMonHP
	jr z, .gotHPAddrs
	ld hl, wBattleMonHP
	ld de, wEnemyMonHP
.gotHPAddrs
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
; show the new HP and max HP before "transformed into" prints
	predef DrawPlayerHUDAndHPBar
	predef DrawEnemyHUDAndHPBar
; --- Super Transform addition ends here ---
	jp TransformEffect_.succeeded

.copyBasedOnTurn
	ldh a, [hWhoseTurn]
	and a
	jr z, .gotStatsOrModsToCopy
	push hl
	ld h, d
	ld l, e
	pop de
.gotStatsOrModsToCopy
	ld bc, (NUM_STATS - 1) * 2
	jp CopyData

.failed
	ld hl, PrintButItFailedText_
	jp EffectCallBattleCore

; ClampPartyMonHPToMax - finish a battle-to-party HP/status write-back (the
; MON_STATUS + 1 - MON_HP byte CopyData from wBattleMonHP or wEnemyMonHP) by
; capping the party mon's current HP at its own max HP. Super Transform gives
; the battle copy the target's max HP, but the party struct keeps the mon's
; real one, so the borrowed HP can be larger than the party mon's pool.
; In:  de = party struct + MON_STATUS + 1 (where that CopyData leaves it).
; Clobbers af, bc, de, hl.
ClampPartyMonHPToMax::
	ld hl, (MON_HP + 1) - (MON_STATUS + 1)
	add hl, de
	ld d, h
	ld e, l              ; de = current HP, low byte
	ld bc, MON_MAXHP - MON_HP
	add hl, bc           ; hl = max HP, low byte
	ld a, [hld]
	ld c, a
	ld a, [de]
	sub c
	dec de               ; 16-bit dec: flags untouched
	ld a, [de]
	sbc [hl]             ; carry = current HP < max HP
	ret c
	ld a, [hli]          ; current HP >= max HP: set it to max HP
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
	ret
