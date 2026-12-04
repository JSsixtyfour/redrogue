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
; (Victory Road) is 55.
	db 11  ; round 0
	db 19  ; round 1
	db 25  ; round 2 (2026-12-04: 24 -> 25, keeps it above the gym 3 leader at the per-stage encounter rates)
	db 28  ; round 3
	db 33  ; round 4
	db 40  ; round 5
	db 42  ; round 6
	db 51  ; round 7
	db 55  ; round 8

; Campaign boss Master Ball widths out of 256, indexed by the same round.
; Any Master rolls above this cap become Ultra Ball.
PCBossMasterWidths:
	db 0, 0, 26, 31, 36, 41, 46, 51, 59
	ASSERT @ - PCBossMasterWidths == LAST_ROUND + 1
