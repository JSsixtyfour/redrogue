; custom_functions/wild_area_budget.asm
;
; The wild area's per-visit encounter budget (2026-12-12). The four generators
; (cave, cemetery, forest, facility) each carried the same inline cap; they now
; rfarcall SetWildAreaBudget once per fresh entry, which also takes off what the
; area's trainers cost (WILD_BUDGET_TEAM_SHIFT / WILD_BUDGET_RESIDENTS,
; constants/balance_constants.asm). Moving the cap here saved bytes in every
; generator bank, `$3F` (the cave) included.
;
; Floating section, farcall-only. Reads trainer_difficulty_settings across banks
; with FarCopyData2: FarCopyData would overwrite wBuffer + 0, which is the
; cemetery's wCemMapIndex while it generates a floor.

SECTION "Wild Area Budget", ROMX

	ASSERT wProcCemWildBudget == wProcCaveWildBudget
	ASSERT wProcForestWildBudget == wProcCaveWildBudget
	ASSERT wProcFacilityWildBudget == wProcCaveWildBudget

; ------------------------------------------------------------
; SetWildAreaBudget
; wProcCaveWildBudget (and its three aliases) =
;   min(WILD_BUDGET_MAX, WILD_BUDGET_BASE + progress / WILD_BUDGET_DIVISOR)
;   - trainers present x (route team size >> WILD_BUDGET_TEAM_SHIFT), floor 0.
; The lobby clerk header shares the byte until the player leaves the lobby, so
; callers only run this on a fresh entry. No register inputs; SRAM untouched.
; Clobbers a/bc/de/hl.
; ------------------------------------------------------------
SetWildAreaBudget::
	call GetRunProgress
	ld b, 0
.div
	cp WILD_BUDGET_DIVISOR
	jr c, .gotQuotient
	sub WILD_BUDGET_DIVISOR
	inc b
	jr .div
.gotQuotient
	ld a, b
	add a, WILD_BUDGET_BASE
	cp WILD_BUDGET_MAX + 1
	jr c, .noClamp
	ld a, WILD_BUDGET_MAX
.noClamp
	push af                      ; the cap before the trainers
	call WildAreaTrainerCost     ; a = encounters the trainers take
	ld b, a
	pop af
	sub b
	jr nc, .store
	xor a                        ; never below 0 (0 = no encounters this visit)
.store
	ld [wProcCaveWildBudget], a
	ret

; a = trainers present x one trainer's cost. One trainer costs the current
; round's route team (trainer_difficulty_settings bytes 2-5, the normal class
; counts GetRandRoster deals) >> WILD_BUDGET_TEAM_SHIFT. The round is
; GetRunRoundStep's, the one GetRandRoster builds these trainers from.
WildAreaTrainerCost:
	call GetRunRoundStep         ; b = round 0-8
	ld a, b
	ld c, a
	add a                        ; x2
	add a                        ; x4
	add a                        ; x8
	add c                        ; x9
	add c                        ; x10
	add c                        ; x11: one 11-byte block per round
	ld c, a
	ld b, 0
	ld hl, trainer_difficulty_settings + 2 ; byte 2: the pokeball class count
	add hl, bc
	call .sumTwo                 ; bytes 2-3
	ld d, a
	inc hl
	inc hl
	push de
	call .sumTwo                 ; bytes 4-5
	pop de
	add d                        ; a = the route team size
REPT WILD_BUDGET_TEAM_SHIFT
	srl a
ENDR
	ld d, a                      ; d = one trainer's cost
	ld a, [wStageEvent]
	and STAGE_EVENT_TYPE_MASK    ; STAGE_EVENT_NONE = 0: no stage pair this visit
	ld c, WILD_BUDGET_RESIDENTS
	jr z, .count
	inc c
.count
	xor a
.mul
	add d
	dec c
	jr nz, .mul
	ret

; a = the sum of the two bytes at BANK(trainer_difficulty_settings):hl. Keeps hl.
.sumTwo
	push hl
	ld de, wRewardLevelDataBuffer ; GetRewardMonLevel's own scratch, read at once
	ld bc, 2
	ld a, BANK(trainer_difficulty_settings)
	call FarCopyData2
	pop hl
	ld a, [wRewardLevelDataBuffer]
	ld b, a
	ld a, [wRewardLevelDataBuffer + 1]
	add b
	ret
