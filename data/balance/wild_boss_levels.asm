; Wild-area boss levels. INCLUDEd in place by
; custom_functions/procedural_cave_gen.asm (PCGetBossLevel reads it with a plain
; [hl]; every procedural stage farcalls PCGetBossLevel). Part of the balance
; system, see constants/balance_constants.asm.

PCBossLevelTable:
; one entry per round (0-8, wBattleCount / ROUND_BATTLES). Curve F
; (2026-10-02, BALANCE_LEVEL_SPIKE.md) set the boss well above the party (the
; rule: it is a lone wild mon). 2026-10-06: every row -2, since the boss sat
; ~6.5 over the team average on entry; it is now ~4.5 over. Row 0 is
; unreachable (wild areas start at count ROUND_BATTLES); the last entry
; (Victory Road) is 57. Curve H (2026-12-12 balance check): rounds 1-8 +1 to
; +4 so each boss's gap stays just above its round's leader. Curve H follow-up
; (2026-12-13): round 7 (the boss before the 8th badge) 54 -> 55, so its gap
; clears the Gym 8 ace's in the model instead of tying it.
	db 11  ; round 0
	db 21  ; round 1
	db 27  ; round 2 (2026-12-04: 24 -> 25; Curve H: 27)
	db 29  ; round 3
	db 36  ; round 4
	db 44  ; round 5
	db 43  ; round 6
	db 55  ; round 7
	db 57  ; round 8

; Campaign boss Master Ball widths out of 256, indexed by the same round.
; Any Master rolls above this cap become Ultra Ball.
PCBossMasterWidths:
	db 0, 0, 26, 31, 36, 41, 46, 51, 59
	ASSERT @ - PCBossMasterWidths == LAST_ROUND + 1
