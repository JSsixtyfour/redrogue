; Trainer AI core: skill-tier resolution, the per-tier layer table, the
; behaviour-flag query, the saturating score helpers, and the player-state
; accessor seam. See AI_OVERHAUL_PLAN.md.
;
; Lives in its own floating section rather than in "Battle Engine 7" (bank $0E,
; ~243 bytes free) or "Battle Core" (bank $0F, ~50 bytes free). Four banks are
; completely empty, so this has room to grow through the later phases.
;
; CALLING CONVENTION ACROSS THE BANK BOUNDARY:
; Bankswitch (home/bankswitch.asm) clobbers a and bc on the way back out, and
; leaves de and hl as the callee left them. So every routine here that has to
; return something to a caller in another bank returns it in de or hl, never in
; a or bc. Getting this wrong fails silently.

SECTION "Trainer AI Core", ROMX

; Base skill tier by Rogue round. round = (wBattleCount - 1) / ROUND_BATTLES,
; so a leader (step 0, count ROUND_BATTLES * n) reads its own round's column.
; These tables ARE the difficulty ladder - retuning the ramp means editing the
; numbers below and nothing else.
; One row per LEVELS difficulty setting (wOptions2 bits 0-2), one byte per
; round. ROW ORDER FOLLOWS THE CONSTANT VALUES, not difficulty order: the enum
; in constants/ram_constants.asm is NORMAL=0, EASY=1, VERY_EASY=2, HARD=3,
; VERY_HARD=4, because NORMAL must stay 0 for InitOptions' `xor a`. Reordering
; these rows to read "easiest first" would silently mis-index.
;
; Design, 2026-09-01: difficulty changes WHERE the ladder starts and
; where it stops, not merely how fast it climbs.
; 2026-10-09 (player feedback #5/#7): every label moved one step easier, so each
; row is the row one step harder in the old ladder, and VERY EASY is all T0.
;   VERY EASY  T0 only, bosses included (ceiling T0)
;   EASY       half T0, half T1 (the old VERY EASY)
;   NORMAL     thirds of T0 / T1 / T2 (the old EASY)
;   HARD       the original ladder, the balance baseline (the old NORMAL)
;   VERY HARD  thirds of T1 / T2 / T3 (the old HARD)
; The old VERY HARD (half T2, half T3) is gone.
; Verified monotone: read down any round column and the tier never decreases as
; difficulty rises.
;
; Consequence worth knowing before retuning: VERY EASY and EASY never reach
; T2 and NORMAL never reaches T3, so they never meet the plan system, the
; switching engine or threat awareness. That is what "stop" means here, not an
; oversight.
AITierByRound:
;	round: 0  1  2  3  4  5  6  7  8
	db 0, 0, 0, 1, 1, 1, 2, 2, 2 ; DIFFICULTY_NORMAL
	db 0, 0, 0, 0, 0, 1, 1, 1, 1 ; DIFFICULTY_EASY
	db 0, 0, 0, 0, 0, 0, 0, 0, 0 ; DIFFICULTY_VERY_EASY
	db 0, 0, 1, 1, 2, 2, 2, 3, 3 ; DIFFICULTY_HARD
	db 1, 1, 1, 2, 2, 2, 3, 3, 3 ; DIFFICULTY_VERY_HARD
	assert @ - AITierByRound == (AI_MAX_ROUND + 1) * NUM_AI_DIFFICULTY_ROWS, \
		"AITierByRound must have one row per difficulty and one entry per round"

ASSERT FINAL_AI > AI_MAX_TIER, "FINAL_AI's tier trick needs the class id above every tier"

; Highest tier each difficulty may reach, applied AFTER the boss bumps. Without
; this a gym leader's +1 would walk VERY EASY into T2 and EASY into T3, undoing
; the "stop" the rows above exist to express. It also subsumes the AI_MAX_TIER
; clamp, since no entry exceeds it.
;
; TUNING KNOB: raise a row here if bosses should stay a real spike even on the
; easy settings. One byte per difficulty.
AITierCeiling:
	db AI_TIER_SKILLED   ; DIFFICULTY_NORMAL
	db AI_TIER_COMPETENT ; DIFFICULTY_EASY
	db AI_TIER_NOVICE    ; DIFFICULTY_VERY_EASY
	db AI_TIER_EXPERT    ; DIFFICULTY_HARD
	db AI_TIER_EXPERT    ; DIFFICULTY_VERY_HARD
	assert @ - AITierCeiling == NUM_AI_DIFFICULTY_ROWS, \
		"AITierCeiling must have one entry per difficulty"

; Which layers and flags each tier runs. One 16-bit word per tier; adding a
; layer to a tier is a one-word edit. Layers execute in bit order.
;
; NOTE ON PHASE 1: AI_REDUNDANT, AI_SMART, AI_DAMAGE, AI_THREAT, AI_PLAN and
; AI_RISKY are stubs until their phases land, so today T0 has no active
; scoring at all. That is intentional and temporary - AI_REDUNDANT (Phase 2a)
; is what gives T0 its "does not do useless things" floor. Vanilla already
; shipped classes with no AI layers (YOUNGSTER, CUE_BALL), so this is not a new
; category of behaviour.
;
; INFORMATION MODEL: no tier is omniscient. Since the 2026-09-29 review (Phase
; 2) every tier reasons about the player's MOVESET only from what this party
; member has revealed plus a visible-type guess (AIGetPlayerMoveN,
; ai_accessors.asm). Omniscience is a per-class opt-in there
; (AIOmniscientClasses: FINAL_AI today), not a bit in this table. Type/status/
; HP/stat stages stay live at every tier (design decision, 2026-08-25: a human
; opponent can see all of those on screen too).
AITierLayers:
	dw AI_REDUNDANT | AI_TYPES                                             ; T0 Novice (types: immunity only)
	dw AI_REDUNDANT | AI_BASIC | AI_TYPES                                  ; T1 Competent (no AI_SETUP: status
	                                                                       ; moves only tie with attacks)
	dw AI_REDUNDANT | AI_BASIC | AI_TYPES | AI_SETUP | AI_SMART \
	   | AI_DAMAGE                                                         ; T2 Skilled
	dw AI_REDUNDANT | AI_BASIC | AI_TYPES | AI_SETUP | AI_SMART \
	   | AI_DAMAGE | AI_THREAT | AI_PLAN | AI_RISKY                        ; T3 Expert
	assert (@ - AITierLayers) / 2 == NUM_AI_TIERS, \
		"AITierLayers must have one word per tier"

; Resolve this battle's skill tier and cache it.
; OUTPUT: a = tier (0..AI_MAX_TIER). Also stores tier+1 in wAITier.
; Safe to call at any point in a battle: it depends only on state that is
; already settled by the time the AI first runs.
AIResolveTier::
; A debug override wins outright, so the harness can pin a tier by writing one
; byte. Stored as tier+1 so that 0 means "no override".
	ld a, [wAIDebugTierOverride]
	and a
	jr z, .noOverride
	dec a
	cp AI_MAX_TIER + 1
	jr c, .store
	ld a, AI_MAX_TIER
	jr .store
.noOverride
; round = min((progress - 1) / ROUND_BATTLES, AI_MAX_ROUND), by repeated
; subtraction. The leader is fought at count ROUND_BATTLES * n, the next
; round's first multiple, so plain progress / ROUND_BATTLES gave every leader
; the NEXT round's base tier before its +1 bump (Gym 2 and Gym 4 on HARD were
; two tiers above their round, 2026-12-13). Every other step is 1-7 into its
; round, where the -1 changes nothing. Progress 0 (before Oak's Lab, debug
; fights) stays round 0 rather than wrapping.
	call GetRunProgress
	and a
	jr z, .countReady
	dec a
.countReady
	ld b, 0
.divideByRound
	cp ROUND_BATTLES
	jr c, .gotRound
	sub ROUND_BATTLES
	inc b
	jr .divideByRound
.gotRound
	ld a, b
	cp AI_MAX_ROUND + 1
	jr c, .roundInRange
	ld a, AI_MAX_ROUND
.roundInRange
	ld d, 0
	ld e, a
	ld hl, AITierByRound
	add hl, de ; hl = NORMAL's row, offset by the round

; Advance to this playthrough's difficulty row. c keeps the difficulty index
; alive for the ceiling lookup after the boss bumps; the bumps below touch only
; a and b, so it survives them.
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp NUM_AI_DIFFICULTY_ROWS
	jr c, .difficultyInRange
	xor a ; a value outside the enum can only come from a corrupt option byte;
	      ; fall back to NORMAL rather than indexing off the end of the table
.difficultyInRange
	ld c, a
	ld de, AI_MAX_ROUND + 1
.rowLoop
	and a
	jr z, .gotRow
	add hl, de
	dec a
	jr .rowLoop
.gotRow
	ld b, [hl] ; b = base tier for this round at this difficulty

; Boss bumps. Each is worth one tier, and the clamp below catches the overlap.
; The Elite Four and Champion deliberately need no test here: they only occur
; at E4_FIRST_BATTLECOUNT and up, which is round 8, the last column.
	ld a, [wGymLeaderNo]
	and a
	jr z, .notGymLeader
	inc b
.notGymLeader
; Cynthia's wild-area class fights at mini-boss strength, so she takes this
; bump too; her Champion class does not need it. Offsets from RIVAL_MINIBOSS so
; the two pairs cost one test each (a is reloaded below).
	ld a, [wTrainerClass]
	sub RIVAL_MINIBOSS    ; classes below wrap to $D0 and up: no test matches them
	ASSERT GIOVANNI_MINIBOSS == RIVAL_MINIBOSS + 1
	cp GIOVANNI_MINIBOSS - RIVAL_MINIBOSS + 1
	jr c, .miniBoss
	cp KARATE_MINIBOSS - RIVAL_MINIBOSS
	jr c, .notMiniBoss
	cp GREEN_MINIBOSS - RIVAL_MINIBOSS + 1 ; KARATE, RED, GREEN are contiguous
	jr c, .miniBoss
	cp CYNTHIA - RIVAL_MINIBOSS
	jr nz, .notMiniBoss
.miniBoss
	inc b
.notMiniBoss
; Final trainer of a tier already gets a level and class bonus; give it a skill
; bump too. This is a tuning knob - drop these five lines to disable it.
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_FINAL_TRAINER, a
	jr z, .notFinalTrainer
	inc b
.notFinalTrainer
; FINAL_AI always plays at its difficulty's ceiling. Loading b with the class id
; (well above AI_MAX_TIER) lets the clamp below pick AITierCeiling[difficulty].
	ld a, [wTrainerClass]
	cp FINAL_AI
	jr nz, .notFinalAI
	ld b, a
.notFinalAI
; Clamp to this difficulty's ceiling. Deliberately AFTER the bumps - see
; AITierCeiling. No separate AI_MAX_TIER clamp is needed: no ceiling entry
; exceeds it.
	ld hl, AITierCeiling
	ld d, 0
	ld e, c
	add hl, de
	ld a, [hl]
	cp b
	jr c, .store ; ceiling < computed tier: keep the ceiling
	ld a, b
.store
	push af
	inc a
	ld [wAITier], a ; cached as tier+1; 0 means unresolved
	pop af
	ret

; Get this battle's skill tier, resolving it on first use.
; OUTPUT: a = tier (0..AI_MAX_TIER).
; Lazy rather than resolved during battle init on purpose: wMiscBattleData is
; bulk-zeroed partway through InitBattleVariables, so anything written there
; earlier would be wiped. Zero-means-unresolved makes that a feature.
AIGetTier::
	ld a, [wAITier]
	and a
	jp z, AIResolveTier
	dec a
	ret

; Get the layer/flag word for this battle's tier.
; OUTPUT: de = the 16-bit layer word.
; Returns in de because a and bc do not survive Bankswitch - see the header.
AIGetLayerWord::
	call AIGetTier
	add a ; two bytes per entry
	ld hl, AITierLayers
	ld d, 0
	ld e, a
	add hl, de
	ld a, [hli]
	ld d, [hl]
	ld e, a
	ret

; Test a behaviour flag (bits 12-15 of the layer word) for this battle's tier.
; INPUT:  de = flag mask to test
; OUTPUT: z clear if any tested bit is set, z set if none are.
; No flag is defined today: AI_OMNISCIENT was its only user and became the
; per-class AIOmniscientClasses list (ai_accessors.asm) on 2026-09-29. Kept as
; the query for the next per-tier flag.
AIHasFlag::
	push de
	call AIGetLayerWord
	ld a, d
	ld h, a
	ld a, e
	ld l, a
	pop de
	ld a, h
	and d
	jr nz, .set
	ld a, l
	and e
.set
	ret

; --- Player-state accessor seam: MOVED (Phase 3 Step 2) --------------------
; AIGetTargetType1 / AIGetTargetType2 / AIGetTargetStatus / AIGetPlayerMoveN now
; live in engine/battle/ai/ai_accessors.asm, INCLUDEd into bank $0E beside the
; scoring layers. They had to move: they are called from the per-move scoring
; loop with plain same-bank calls, and AIGetPlayerMoveN's argument arrives in
; `a`, which cannot survive a farcall. Leaving them here produced a real
; cross-bank `call` bug - see that file's header for the full account.
;
; Phase 7 (2026-08-26) edited only AIGetPlayerMoveN of those four, to change
; the information model - see that file's header for the full account.
