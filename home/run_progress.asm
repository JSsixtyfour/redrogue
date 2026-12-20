; ============================================================
; GetRunProgress  (Endless mode, ENDLESS_MODE_CHECKPOINT_D.md section 3.1)
;
; How far the RUN has come, for every reader that scales with it: levels,
; rarity, movesets, wild budgets and early-game gates. wBattleCount itself is
; circuit-local scheduling (a continuation sets it back to 1), so scheduling,
; elapsed-time and presentation readers keep reading the raw count
; (ENDLESS_MODE_CHECKPOINT_A.md section 7 classifies every reader).
;
; Out: a = wBattleCount at depth 0, so the original circuit is unchanged;
;      else min(255, wBattleCount + depth * ENDLESS_CIRCUIT_SPAN). The span is
;      a multiple of ROUND_BATTLES, so a mod ROUND_BATTLES is the raw step.
; Preserves bc/de/hl. Flags are NOT preserved, unlike the `ld a, [wBattleCount]`
; it replaces. In HOME because its readers span many banks.
; ============================================================
GetRunProgress::
	ld a, [wEndlessDepth]
	and a
	jr nz, .endless
	ld a, [wBattleCount]
	ret
.endless
	push bc
	ld b, a                       ; circuits completed beyond the first
	ld a, [wBattleCount]
.circuit
	add ENDLESS_CIRCUIT_SPAN
	jr c, .saturate               ; at most four passes before it saturates
	dec b
	jr nz, .circuit
	pop bc
	ret
.saturate
	ld a, $ff
	pop bc
	ret

; ============================================================
; GetRunRoundStep
;
; Out: b = round index, min(progress / ROUND_BATTLES, LAST_ROUND)
;      a = step within the round (wBattleCount mod ROUND_BATTLES),
;      carry set, Z clear
;
; For readers that use BOTH numbers. Clamp the ROUND, not the count: the old
; readers clamped the count to LAST_ROUND_BATTLECOUNT before dividing, which
; turns any progress past it into step FINAL_GYM_TRAINER_STEP (a final gym
; trainer), so every Endless route trainer would read the gym table. Past
; the authored rows the round holds at LAST_ROUND.
; The step comes from the circuit-local count, never from progress: progress
; saturates at 255, and 255 mod ROUND_BATTLES is always the final gym trainer
; (the 2026-10-29 review). The span is a multiple of ROUND_BATTLES, so below
; saturation the two agree, and at depth 0 progress IS the count.
; Preserves c/de/hl.
; ============================================================
	ASSERT ENDLESS_CIRCUIT_SPAN % ROUND_BATTLES == 0
	ASSERT ROUND_BATTLES & (ROUND_BATTLES - 1) == 0, "the step is a mask"
GetRunRoundStep::
	call GetRunProgress
	ld b, 0
.round
	cp ROUND_BATTLES
	jr c, .step
	sub ROUND_BATTLES
	inc b
	ASSERT LAST_ROUND == 8
	bit 3, b                      ; b == LAST_ROUND: the round stops here
	jr z, .round
.step
	ld a, [wBattleCount]
	and ROUND_BATTLES - 1
	cp ROUND_BATTLES              ; carry set, Z clear, as callers always got
	ret

; ============================================================
; WitchAllPrizesEarned  (PCWitchSetup, custom_functions/witch_setup.asm)
; Z set when every prize 1..NUM_WITCH_PRIZES has its wWitchPrizesEarned bit,
; which only a long (Endless) run can reach. In HOME because the witch's bank,
; $38, has no room for it. Clobbers a.
; ============================================================
	ASSERT NUM_WITCH_PRIZES > 8 && NUM_WITCH_PRIZES <= 16
WitchAllPrizesEarned::
	ld a, [wWitchPrizesEarned]
	inc a
	ret nz                        ; a low-byte prize is still missing
	ld a, [wWitchPrizesEarned + 1]
	and (1 << (NUM_WITCH_PRIZES - 8)) - 1
	cp (1 << (NUM_WITCH_PRIZES - 8)) - 1
	ret

; ============================================================
; RogueWeighGroupCount  (Cynthia, 2026-12-20)
; The tail of RogueGetTierBaseCount (engine/pokemon/rarity.asm), in HOME only
; because "rogue" has almost no room; it reads no table, so any bank may be
; mapped. In: a = a group's direct-pick count at a tier, c = that group's id.
; Out: a, times CYNTHIA_WARP_WEIGHT if wRoguePreferGroup (0 = none, else group
; + 1) names this group. Clobbers l; keeps bc, de and h.
; ============================================================
RogueWeighGroupCount::
	ld l, a
	ld a, [wRoguePreferGroup]
	dec a                        ; 0 (none) -> $ff, never a group id
	cp c
	ld a, l
	ret nz
	REPT CYNTHIA_WARP_WEIGHT_SHIFT
	add a
	ENDR
	ret
