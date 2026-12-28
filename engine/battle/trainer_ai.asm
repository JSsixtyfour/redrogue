; creates a set of moves that may be used and returns its address in hl
; unused slots are filled with 0, all used slots may be chosen with equal probability
AIEnemyTrainerChooseMoves:
; PERF (2026-08-27): run the whole decision in CGB double speed, then drop back
; to single before returning. Measured at 480,086 cycles / ~6.8 frames / ~114ms
; at T3 even after the _Divide optimisation (AI_PERF_INVESTIGATION.md), which is
; a visible hitch before every enemy move.
;
; Battle deliberately runs at SINGLE speed - init_battle_variables.asm does
; `predef SingleCPUSpeed ; battle transitions have known double-speed visual
; faults` - so this is a NARROW, self-restoring exception, not a change to that
; policy. It is safe precisely because the hazard is TRANSITIONS (rendering),
; and move selection renders nothing: it is pure computation between frames.
; Exact precedent: engine/battle/experience.asm wraps the EXP calculation the
; same way inside the same single-speed battle ("shaves off about 1 second").
;
; SetCPUSpeed honours the player's 60 FPS option (wOptions2 BIT_60_FPS) rather
; than forcing double, so with the option off BOTH calls are no-ops and no
; `stop` is executed. predef preserves bc/de/hl (GetPredefPointer saves them,
; GetPredefRegisters restores them), so the `hl` this routine returns survives
; the exit call - which is why the paired call sits AFTER each `ld hl`.
	predef SetCPUSpeed

; Phase 2b / L1: open a new decision in the anti-spam and fatigue history
; (the moves themselves are recorded at execution by AITrackExecutedEnemyMove,
; so item turns and interrupted moves never count). See ai_predicates.asm.
	call AITrackLastMove
	call AIClearDecisionCaches ; a new decision starts with nothing cached
	ld a, AI_SCORE_BASE ; Phase 2b: was a hardcoded $a; the baseline is now a
	                    ; constant so widening it is a single edit
	ld hl, wBuffer ; init temporary move selection array. Only the moves with the lowest numbers are chosen in the end
	ld [hli], a   ; move 1
	ld [hli], a   ; move 2
	ld [hli], a   ; move 3
	ld [hl], a    ; move 4
	ld a, [wEnemyDisabledMove] ; forbid disabled move (if any)
	swap a
	and $f
	jr z, .noMoveDisabled
	ld hl, wBuffer
	dec a
	ld c, a
	ld b, $0
	add hl, bc    ; advance pointer to forbidden move
	ld [hl], AI_SCORE_DISABLED ; forbid disabled move
.noMoveDisabled
; Enemies spend PP (2026-10-20, enemy_move_pp.asm). A move with none left is
; excluded by the legality filter after the layers, not given a score here:
; its score stays what the layers make it, so the layers see the same slots
; they always did.
; AI Overhaul Phase 1: which scoring layers run is now driven by the
; battle-count-derived SKILL TIER, not by the trainer class. AIGetLayerWord
; returns the tier's 16-bit layer bitmask; layers execute in bit order.
; It returns in de because Bankswitch destroys a and bc but preserves de/hl.
	farcall AIGetLayerWord ; de = layer bitmask for this battle's tier
.beforeLayers ; harness hook point only (tools/pyboy_smoke): the last instant
              ; before any scoring layer runs, so a test scenario can prime
              ; WRAM (e.g. HP, to hit an exact predicate band deterministically)
              ; and have every layer - including AI_REDUNDANT - see it, not
              ; just layers that happen to run later in the bit order. Must
              ; stay a distinct address from .nextLayer (needs a real
              ; instruction between them): hook_ai_scores() already hooks
              ; .nextLayer, and PyBoy allows only one hook per address.
	ld b, 0                ; b = layer index
.nextLayer
	ld a, b
	cp NUM_AI_LAYERS
	jr nc, .layersDone     ; stop before the flag bits: they are data, not routines
	srl d
	rr e                   ; carry = "is layer b enabled"
	jr nc, .skipLayer
	push de
	push bc
	ld hl, AIScoringPointers
	ld c, b
	ld b, 0
	add hl, bc
	add hl, bc             ; two bytes per pointer
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld de, .layerReturn
	push de
	jp hl                  ; execute the layer
.layerReturn
	pop bc
	pop de
.skipLayer
	inc b
	jr .nextLayer
.layersDone
; The personality layer runs at EVERY tier, outside the bitmask, so that
; class-specific AI (Gambler's Paradise) survives at every skill level rather
; than only appearing once its tier happens to include AI_PLAN.
	call AIRunPersonality
.loopFindMinimumEntries
; The harness reads the layer + personality scores at this label (hook_ai_scores,
; hook_ai_personality_timing), so the Explosion veto and the reliable-KO pass
; run just past it. The veto goes first: it clears a vetoed slot's KO bit.
	call AIExplosionTradeVeto
	call AIReliableKOWins
	call AIDangerSetupYields
	call AIThawingMoveYields
	call AICounterRule
; Find the minimum among legal, existing slots. Legality is checked here even
; if a personality layer wrote scores directly, bypassing the score helpers.
	ld hl, wBuffer
	ld de, wEnemyMonMoves
	ld b, 1
	ld c, $ff
.findMinimum
	ld a, [de]
	and a
	jr z, .advanceMinimum
	ld a, [wEnemyDisabledMove]
	swap a
	and $f
	cp b
	jr z, .advanceMinimum
	call AIEnemySlotHasPP
	jr z, .advanceMinimum ; no PP left
	ld a, [hl]
	cp c
	jr nc, .advanceMinimum
	ld c, a
.advanceMinimum
	inc hl
	inc de
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .findMinimum
; Near-tie mixing (AI_T4_REGRET_PLAN E4), OFF since 2026-12-23 (AI_NEAR_TIE 0): the
; random pick below also takes moves scored up to AI_NEAR_TIE worse than the best,
; so the same board does not always get the same answer. At 1 it measured free on
; two seed pools (gate regret +0.0013 and +0.0008 per decision, both CIs include 0),
; while a move 2 points off already costs. Never on a reliable-KO turn, and a near-tie must
; be ENCOURAGED (below AI_SCORE_BASE): a move a layer pushed back to neutral,
; such as setup the setup gate withheld, looks exactly like an untouched one,
; and must not be mixed back in. Exact ties at any score still all count.
	ld a, [wAIReliableKOFound]
	and a
	jr nz, .thresholdSet           ; a KO turn: exact ties only
	ld a, c
	add AI_NEAR_TIE
	jr c, .thresholdSet            ; a saturated best ($FF) must not wrap to 0,
	                               ; which would exclude every legal move
	cp AI_SCORE_BASE
	jr nc, .thresholdSet           ; would reach neutral or worse: exact ties only
	ld c, a                        ; c = highest score still a candidate
.thresholdSet
	ld hl, wBuffer
	ld de, wEnemyMonMoves
	ld b, 1
.filterMinimalEntries
	ld a, [wEnemyDisabledMove]
	swap a
	and $f
	cp b
	jr z, .exclude
	call AIEnemySlotHasPP
	jr z, .exclude ; no PP left
	ld a, [hl]
	cp c
	jr z, .candidate
	jr nc, .exclude                ; above the threshold
.candidate
	ld a, [de]
	jr .storeCandidate
.exclude
	xor a
.storeCandidate
	ld [hli], a
	inc de
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .filterMinimalEntries
	ld hl, wBuffer    ; use created temporary array as move set
	predef SingleCPUSpeed ; restore battle's single speed; preserves hl
	ret
; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;.useOriginalMoveSet
;	ld hl, wEnemyMonMoves    ; use original move set
;	predef SingleCPUSpeed ; restore battle's single speed; preserves hl
;	ret

; nz if enemy move slot b (1-4) has PP left. Preserves bc, de, hl. The same
; test as EnemySlotHasPP (enemy_move_pp.asm, bank $2C), local to this bank so
; the legality loops can call it; SelectEnemyMove's random draw relies on the
; two agreeing, or it could redraw forever.
AIEnemySlotHasPP:
	push hl
	push bc
	ld hl, wEnemyMonPP - 1
	ld c, b
	ld b, 0
	add hl, bc
	ld a, [hl]
	and PP_MASK
	pop bc
	pop hl
	ret

; nz if enemy move slot b (1-4) can be chosen: it holds a move, is not the
; disabled one, and has PP. The same three tests as the legality filter in
; AIEnemyTrainerChooseMoves. Preserves bc, de, hl.
AIEnemySlotIsLive:
	push hl
	push bc
	ld hl, wEnemyMonMoves - 1
	ld c, b
	ld b, 0
	add hl, bc
	ld a, [hl]
	pop bc
	pop hl
	and a
	ret z ; empty slot
	ld a, [wEnemyDisabledMove]
	swap a
	and $f
	cp b
	jp nz, AIEnemySlotHasPP
	xor a ; disabled: z
	ret

; T2/T3 without a Substitute. Keep the old neutral floor for slow setup.
; Pure Attack boosts, Focus Energy and exposed charges must also lose ties
; to an immediate hit. Never add a second penalty to an already worse score.
AIDangerSetupYields:
	ld a, [wAITier]
	cp AI_TIER_SKILLED + 1
	ret c
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	ret nz
	ld hl, wBuffer
	lb bc, 1, 0 ; b = slot, c = 0 until the first affected move
.slot
	call AIEnemySlotIsLive
	jr z, .next
	push hl
	ld hl, wEnemyMonMoves - 1
	call AIIndexLiveSlot
	ld a, [hl]
	cp DIG ; hides like Fly despite CHARGE_EFFECT
	jr z, .skip
	call ReadMove
	ld a, [wEnemyMoveEffect]
	ld d, a
	ld hl, .effects
.find
	ld a, [hli]
	and a
	jr z, .skip
	cp d
	ld a, [hli]
	jr nz, .find
	ld d, a
	pop hl
	ld a, c
	and a
	jr nz, .score
	push hl
	push bc
	push de
	call AIPlayerWouldKO
	call c, .hitFloor ; carry clear means no danger
	pop de
	pop bc
	pop hl
	ret nc
	ld c, a
.score
	ld a, d
	and a
	ld a, AI_SCORE_BASE
	jr z, .apply
	bit 0, d
	jr nz, .attack
.hit
	ld a, c
	dec a
	jr z, .next ; no immediate hit
	inc a
	jr .apply
.attack
	ld a, c
	cp AI_SCORE_BASE
	jr nc, .apply
	ld a, AI_SCORE_BASE
.apply
	cp [hl]
	jr c, .next
	ld [hl], a
	jr .next
.skip
	pop hl
.next
	inc hl
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .slot
	ret
.effects ; effect, floor rule: 0 neutral, 1 neutral or worse than a hit, 2 hit only
	db ATTACK_UP1_EFFECT, 1, ATTACK_UP2_EFFECT, 1
	db FOCUS_ENERGY_EFFECT, 2, CHARGE_EFFECT, 2
	db SPECIAL_UP1_EFFECT, 0, SPECIAL_UP2_EFFECT, 0
	db SPEED_UP1_EFFECT, 0, SPEED_UP2_EFFECT, 0
	db SPEED_DOWN1_EFFECT, 0, SPEED_DOWN2_EFFECT, 0
	db CONVERSION_EFFECT, 0, TRANSFORM_EFFECT, 0
	db 0

; Return carry and one worse than the best immediate hit, or 1 if none.
.hitFloor
	lb bc, 1, AI_SCORE_MAX
.scan
	call AIEnemySlotIsLive
	jr z, .advance
	ld hl, wEnemyMonMoves - 1
	call AIIndexLiveSlot
	ld a, [hl]
	call ReadMove
	ld a, [wEnemyMoveEffect]
	cp CHARGE_EFFECT
	jr z, .advance
	cp FLY_EFFECT
	jr z, .advance
	call AICachedLiveHit
	jr z, .advance
	ld hl, wBuffer - 1
	call AIIndexLiveSlot
	ld a, [hl]
	cp c
	jr nc, .advance
	ld c, a
.advance
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .scan
	ld a, c
	cp AI_SCORE_MAX
	jr nz, .found
	xor a
.found
	inc a
	scf
	ret

; Shared by danger and thaw checks. b = live slot, nz with hl = nonzero
; one-hit estimate from AI_DAMAGE. No new damage simulation.
AICachedLiveHit:
; Both callers face a non-sleeper. Reject conditional or sacrificial hits.
	cp EXPLODE_EFFECT
	ret z
	cp OHKO_EFFECT
	ret z
	cp DREAM_EATER_EFFECT
	ret z
	ld a, [wEnemyMoveNum]
	cp COUNTER
	ret z
	ld hl, wAIEnemyEstimateCache - 2
	call AIIndexLiveSlot
	call AIIndexLiveSlot ; two bytes per slot
	ld a, [hli]
	bit AI_ESTIMATE_VALID_BIT, a
	ret z
	and ~(1 << AI_ESTIMATE_VALID_BIT)
	ld l, [hl]
	ld h, a
	or l
	ret

; T2/T3: a Fire move with a burn chance thaws a frozen target (CheckDefrost), which
; otherwise never thaws by itself. So while the player is frozen, such a move goes last
; unless it is a reliable KO or no other live attack takes 1/8 of the player's current
; HP (2026-12-25). Not when nothing would thaw: a Substitute stops the effect, and Fire
; Spin has another one. Moves that KO their user, seldom hit or need a sleeper do not
; count as the other attack, nor does Counter: its estimate is a plain 1-power hit, but
; it fails unless the player has just used a Normal or Fighting attack.
; Clobbers af, bc, de, hl.
AIThawingMoveYields:
	ld a, [wAITier]
	cp AI_TIER_SKILLED + 1
	ret c
	ld a, [wBattleMonStatus]
	bit FRZ, a
	ret z
	ld a, [wPlayerBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	ret nz
	call AIIsThemedGambler ; clobbers only a
	ret z
	lb bc, 1, 1 ; b = slot 1-4, c = its bit
	ld de, 0 ; d = the thawing slots, e = 1 once another good attack is found
.slot
	call AIEnemySlotIsLive ; preserves bc, de, hl
	jr z, .next
	ld hl, wEnemyMonMoves - 1
	call AIIndexLiveSlot
	ld a, [hl]
	call ReadMove ; preserves bc, de, hl
	ld a, [wEnemyMoveEffect]
	cp BURN_SIDE_EFFECT1
	jr z, .thaws
	cp BURN_SIDE_EFFECT2
	jr z, .thaws
	call AICachedLiveHit
	jr z, .next
	add hl, hl
	add hl, hl
	add hl, hl ; the estimate is capped at 999
	ld a, [wBattleMonHP + 1]
	push de
	ld e, a
	ld a, [wBattleMonHP]
	ld d, a
	ld a, l
	sub e
	ld a, h
	sbc d
	pop de
	jr c, .next
	ld e, 1
	jr .next
.thaws
	ld a, [wAIReliableKOFound]
	and c
	jr nz, .next ; it KOs instead
	ld a, d
	or c
	ld d, a
.next
	sla c
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .slot
	dec e
	ret nz ; nothing else is worth using
	ld hl, wBuffer
	ld b, NUM_MOVES
.score
	srl d ; carry = this slot thaws
	jr nc, .keep
	ld [hl], AI_SCORE_MAX
.keep
	inc hl
	dec b
	jr nz, .score
	ret
AIIndexLiveSlot: ; hl += b
	ld a, l
	add b
	ld l, a
	ret nc
	inc h
	ret

; A Struggle turn is a decision too (S3, 2026-10-21). ChooseEnemyMove's Struggle
; exit (enemy_move_pp.asm, bank $2C) skips AIEnemyTrainerChooseMoves, so without
; this the caches still held the LAST real decision's answers, and on an
; enemy-first turn the keep bit (core.asm .enemyMovesFirst) told TrainerAI they
; were current. Measured: a full-HP decision cached "the player cannot KO us";
; at 1 HP and out of PP, TrainerAI's switch check read that NO (fresh: YES).
; It also opens the move history, so the Struggle is recorded. Farcalled.
AIStartStruggleDecision::
	call AITrackLastMove
	jp AIClearDecisionCaches

; AIEnemySlotIsLive for a scan that counts b down from NUM_MOVES (the slot is
; NUM_MOVES + 1 - b). Flags are the answer: nz = live. Preserves bc, de, hl.
AIEnemyCountdownSlotIsLive:
	push bc
	ld a, NUM_MOVES + 1
	sub b
	ld b, a
	call AIEnemySlotIsLive
	pop bc
	ret

; z = the Gambler's Paradise themed AI: a Gambler outside a Money Match (a Money
; Match Gambler plays as an ordinary route trainer, Phase M). The personality,
; the reliable-KO pass and the Explosion veto all leave that AI its own rules.
; Clobbers a.
AIIsThemedGambler:
	ld a, [wTrainerClass]
	cp GAMBLER
	ret nz
	ld a, [wMoneyMatchState]
	bit BIT_MONEY_MATCH_ACTIVE, a
	ret

; Explosion / Self-Destruct trade veto (2026-10-21, AI_EXPLOSION_PP_SPEC). The
; measured driver of a healthy mon exploding is AI_DAMAGE's kill bonus (AI_KILL
; or AI_KILL_FIRST plus the best-damage nudge), which no AI_SMART penalty can
; offset: Golem at 60% HP scored Explosion 10 against 18-19 for everything else.
; So this runs after every layer and the personality, just before the
; reliable-KO pass. A live Explosion slot that is not worth the trade
; (AIExplosionWorthIt) gets AI_SCORE_MAX, still below AI_SCORE_DISABLED, so a
; mon with nothing else usable still explodes, and loses its wAIReliableKOFound
; bit, so AIReliableKOWins cannot raise every other move above it. T0 keeps
; vanilla behaviour. Clobbers af, bc, de, hl.
AIExplosionTradeVeto:
	call AIExplosionVetoMask ; a = the vetoed slots
.masked ; zero-byte seam: hook_ai_scores records a, so a vetoed KO is not "missed"
	ld hl, wBuffer
	ld b, NUM_MOVES
.nextSlot
	rra ; carry = this slot is vetoed
	jr nc, .keep
	ld [hl], AI_SCORE_MAX
.keep
	inc hl
	dec b
	jr nz, .nextSlot
	ret

; The Explosion / Self-Destruct slots the trade policy forbids this decision.
; OUTPUT a = their mask (bit 0 = slot 1); their wAIReliableKOFound bits are
; cleared. Runs twice: from AI_DAMAGE's .applyBest, so the scarce-PP rule and
; AI_PLAN (which withholds its push while a reliable KO stands) see only KOs
; the policy allows (2026-10-21 review: a vetoed Explosion's bit cancelled a
; SleepLead Hypnosis), and from AIExplosionTradeVeto for the scores. The second
; run gives the same answer: a vetoed slot's bit is already clear, and a cleared
; bit only ever makes AIExplosionWorthIt say no. Touches no wBuffer scratch.
; Clobbers af, bc, de, hl.
AIExplosionVetoMask:
	ld d, 0 ; d = the vetoed slots
	ld a, [wAITier] ; tier + 1, 0 = unresolved
	cp AI_TIER_COMPETENT + 1
	jr c, .done ; unresolved or T0
	call AIIsThemedGambler ; clobbers only a
	jr z, .done
	ld hl, wEnemyMonMoves
	lb bc, 1, 1 ; b = slot 1-4, c = its bit in wAIReliableKOFound
.nextSlot
	ld a, [hl]
	cp SELFDESTRUCT
	jr z, .explodes
	cp EXPLOSION
	jr nz, .next
.explodes
	call AIEnemySlotIsLive ; preserves bc, de, hl
	jr z, .next
	push hl
	push de
	push bc
	call AIExplosionWorthIt
	pop bc
	pop de
	pop hl
	jr c, .next
	ld a, d
	or c
	ld d, a
	ld a, [wAIReliableKOFound]
	or c
	xor c ; clear this slot's bit
	ld [wAIReliableKOFound], a
.next
	inc hl
	sla c
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .nextSlot
.done
	ld a, d
	ret

; Carry set if exploding from the slot whose wAIReliableKOFound bit is c is worth
; the trade. T1 (the cheap guard): at or below half HP. T2/T3: below a quarter, or the
; player can KO us this turn, or this slot reliably KOs the player's LAST live
; mon. That last one wins the battle outright: HandlePlayerMonFainted
; (core.asm) blacks the player out before it ever looks at our HP. Never into a
; Substitute at any tier: the blast stops at the sub and the user still faints
; (ExplodeEffect zeroes our HP unconditionally). A trainer's own last mon, and a wild
; boss, only trade when this slot reliably KOs the player's last one: anything else
; just loses the battle (2026-12-23). T1 never knows of a reliable KO, so there they
; never trade. Clobbers af, bc, de, hl.
AIExplosionWorthIt:
	ld a, [wPlayerBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	jr nz, .no
	ldh a, [hIsInBattle]
	cp 2
	jr nz, .ourLast ; a wild boss is alone; its party bytes are stale, so do not count them
	push bc
	call AIEnemyOnLastMon
	pop bc
	jr nc, .notOurLast
.ourLast
	ld a, [wAIReliableKOFound]
	and c
	ret z ; not a reliable KO (and carry clear)
	jp AIPlayerOnLastMon
.notOurLast
	ld a, [wAITier]
	cp AI_TIER_SKILLED + 1
	jp c, AIEnemyHPAtMostHalf ; T1
	push bc
	call AIEnemyHPBelowQuarter ; clobbers bc
	pop bc
	ret c
	push bc
	call AIPlayerWouldKO ; cached for this decision
	pop bc
	ret c
	ld a, [wAIReliableKOFound]
	and c
	ret z ; not a reliable KO (and carry clear)
	jr AIPlayerOnLastMon
.no
	and a
	ret

; Carry set if the trainer's active mon is their last live one. Clobbers af, bc, de, hl.
AIEnemyOnLastMon:
	ld hl, wEnemyMon1HP
	ld a, [wEnemyPartyCount]
	ld e, a
	ld a, [wEnemyMonPartyPos]
	ld d, a
	ld b, 0
	jp AIPlayerOnLastMon.partyMon ; the same walk over the other party

; Carry set if the player's active mon is their last live one, so KOing it wins
; the battle. Shared by AIExplosionWorthIt and AIPossibleKOEndsBattle (#61).
; Clobbers af, bc, de, hl.
AIPlayerOnLastMon:
; OR every party mon's HP except the active one (wPlayerMonNumber, which d
; counts down to).
	ld hl, wPartyMon1HP
	ld a, [wPartyCount]
	ld e, a
	ld a, [wPlayerMonNumber]
	ld d, a
	ld b, 0
.partyMon
	ld a, d
	and a
	jr z, .skipActive
	ld a, [hli]
	or [hl]
	dec hl
	or b
	ld b, a
.skipActive
	dec d
	ld a, l
	add PARTYMON_STRUCT_LENGTH
	ld l, a
	jr nc, .sameHigh
	inc h
.sameHigh
	dec e
	jr nz, .partyMon
	ld a, b
	and a
	ret nz ; a reserve is alive: the KO does not end the battle
	scf
	ret

; A reliable KO always wins outright (2026-10-21, AI review). AI_DAMAGE gives a
; reliable kill AI_KILL, but the layers are capped one at a time, not in sum:
; seed 39 (autoplay swarm) had WILL's non-lethal, 85%-accurate Fire Blast reach
; the same score as a reliable Body Slam KO through AI_SMART's burn-rider bonus
; (-2) plus AI_DAMAGE's unreliable-kill tier (-3), and the tie-break threw the
; KO away half the time (the #55 shape again, with a different pair of layers).
; So after every layer and the personality: every slot that is not a live
; reliable KO is raised to at least the best live KO's score + 1. Scores are only
; ever raised, the KO slots keep their own order (AI_KILL_FIRST etc.), and a KO
; slot that is disabled or out of PP does not count. The themed Gambler keeps
; its own rules, as it does for plans. Clobbers af, bc, de, hl.
AIReliableKOWins:
	ld a, [wAIReliableKOFound]
	and a
	ret z
	ld e, a ; e = the slots that reliably kill (bit 0 = slot 1)
	call AIIsThemedGambler ; clobbers only a
	ret z ; Gambler's Paradise themed AI, as in AIRunPersonality
.findBestKill
	ld hl, wBuffer
	ld b, 1 ; slot 1-4
	ld c, $ff ; c = lowest live KO score
	ld d, e
.nextKill
	srl d ; carry = this slot reliably kills
	jr nc, .skipKill
	call AIEnemySlotIsLive
	jr z, .skipKill
	ld a, [hl]
	cp c
	jr nc, .skipKill
	ld c, a
.skipKill
	inc hl
	inc b
	ld a, b
	cp NUM_MOVES + 1
	jr nz, .nextKill
	ld a, c
	inc a
	ret z ; no live reliable KO
	ld c, a ; c = the best KO's score + 1
	ld hl, wBuffer
	ld b, NUM_MOVES
.nextSlot
	srl e
	jr c, .keep ; a KO slot keeps its score
	ld a, [hl]
	cp c
	jr nc, .keep
	ld [hl], c
.keep
	inc hl
	dec b
	jr nz, .nextSlot
	ret

; Scoring layers, indexed by bit position in the tier's layer word. The order
; here IS the execution order (see constants/ai_constants.asm). Entries marked
; "stub" are placeholders for later phases and currently just return.
AIScoringPointers:
	dw AILayerRedundant            ; bit 0  AI_REDUNDANT - stub until Phase 2a
	dw AIMoveChoiceModification1   ; bit 1  AI_BASIC
	dw AIMoveChoiceModification3   ; bit 2  AI_TYPES
	dw AIMoveChoiceModification2   ; bit 3  AI_SETUP
	dw AILayerSmart                ; bit 4  AI_SMART
	dw AILayerDamage               ; bit 5  AI_DAMAGE
	dw AILayerThreat               ; bit 6  AI_THREAT
	dw AILayerPlan                 ; bit 7  AI_PLAN    - stub until Phase 5
	dw AILayerRisky                ; bit 8  AI_RISKY
	assert (@ - AIScoringPointers) / 2 == NUM_AI_LAYERS, 		"AIScoringPointers must have exactly NUM_AI_LAYERS entries"

; Every scoring layer named in AIScoringPointers above is now real. Each lives
; in its own file, INCLUDEd into this section at the bottom of the file so they
; all land in bank $0E, which the dispatcher's same-bank `jp hl` requires:
;   AILayerRedundant  Phase 2a   engine/battle/ai/ai_redundant.asm
;   AILayerSmart      Phase 2b   engine/battle/ai/ai_smart.asm
;   AILayerDamage     Phase 3    engine/battle/ai/ai_damage.asm
;   AILayerThreat     Phase 3    engine/battle/ai/ai_threat.asm
;   AILayerRisky      Phase 3    engine/battle/ai/ai_risky.asm
;   AILayerPlan       Phase 5    engine/battle/ai/ai_plan.asm
; (AILayerPlan is the one layer split across two banks - the bulk of the plan
; system is in bank $2C, engine/battle/ai/ai_plans.asm. See either file's
; header for why that split is possible and where the boundary falls.)

; Trainer-class personality. Runs at every tier, outside the layer bitmask, so
; that class-specific AI survives at every skill level.
;
; Phase 5 did NOT fold this into the plan system, contrary to what this comment
; used to anticipate. AIRunPersonality runs AFTER the whole layer loop and so
; wins any disagreement with a plan by construction, which makes "the Gambler
; also has a plan" a silent conflict rather than a feature. AILayerPlan instead
; returns immediately for a trainer class with a forced personality: the plan
; document's "trainer-class personality forces a plan and skips selection",
; expressed as a skip rather than as a plan-table entry.
AIRunPersonality:
	call AIIsThemedGambler
	jp z, AIMoveChoiceModification5 ; Gambler's Paradise themed AI
.softPersonality
	call AIGetSoftPersonality
	and a
	ret z
	cp NUM_AI_PERSONALITIES
	ret nc
; A lean, not a loop (F4, 2026-10-21 AI review). The one-point nudge made the
; favoured move the strict minimum on every tied turn: the swarm measured
; OFFENSE/CONTROL changing the chosen move in 27-64% of decisions and CONTROL
; behind most status-move streaks at T0/T1, with no measurable gain in pressure.
; So the profile applies on half of its decisions: one Random per decision, and
; only when a real profile would apply. Random preserves bc, de and hl.
	ld b, a
	call Random
.coinDrawn ; harness hook point (test_ai_personality sets A here to pick the side)
	add a ; carry = the draw's top bit: a fair coin
	ret nc ; this decision plays without the lean
	ld a, b
	jr AIDispatchSoftPersonality

; The profile without the coin: test_ai_personality's profile-logic fixtures
; call this so they need no RNG control. Same resolve as AIRunPersonality.
AIApplySoftPersonality::
	call AIGetSoftPersonality
	and a
	ret z
	cp NUM_AI_PERSONALITIES
	ret nc
AIDispatchSoftPersonality: ; a = profile, 1 .. NUM_AI_PERSONALITIES - 1
	dec a
	add a
	ld hl, AISoftPersonalityPointers
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
	jp hl

; Resolve individual (trainer class, trainer number) overrides before applying
; the class-wide default. Carry from the individual lookup distinguishes an
; explicit AI_PERSONALITY_NONE from a missing record, so NONE can neutralize
; one trainer without changing the rest of its class.
AIGetSoftPersonality:
 ld a, [wTrainerClass]
 ld b, a
 ld a, [wTrainerNo]
 ld c, a
 ld hl, AISoftPersonalityByTrainer
 call AIGetSoftPersonalityByTrainer
 ret c ; a matching NONE record is an explicit neutral override

 ; The cached profile from this battle's roll (fixtures may inject one).
 ; Battle initialization zeroes it with wMiscBattleData.
 ld a, [wAIRandomPersonality]
 and a
 jr z, .checkRandomAssignment
 dec a
 ret

.checkRandomAssignment
 ; Ordinary-trainer random assignment. Exact overrides above take precedence;
 ; classes outside the allowlist go to the fixed class assignments below.
 ld a, AI_RANDOM_PERSONALITIES_ENABLED
 and a
 jr z, .classFallback

 ; When enabled, normal offline trainers draw one soft personality per battle.
 ; Link battles keep their shared RNG stream; fixed classes use the fallback.
 ld a, [wLinkState]
 cp LINK_STATE_BATTLING
 jr z, .classFallback
 ld a, b
 call AIIsRandomPersonalityClass
 jr nc, .classFallback

 ; Half of these trainers keep the neutral style (2026-10-16); the rest
 ; split evenly over the N - 1 real profiles. Cache profile + 1 so the style,
 ; NONE included, survives enemy switches without a re-roll.
 call Random ; HOME Random is equivalent to BattleRandom offline
 add a ; carry = the draw's top bit: a fair coin
 ld a, AI_PERSONALITY_NONE + 1 ; ld keeps the carry
 jr nc, .cacheProfile
 ld c, NUM_AI_PERSONALITIES - 1
 call Rangerandom
 inc a ; profiles are 1..N; NONE is 0
 inc a ; cache profile + 1
.cacheProfile
 ld [wAIRandomPersonality], a
 dec a
 ret

.classFallback
 ld a, b
 ld hl, AISoftPersonalityByClass
.next
 ld a, [hli]
 cp $ff
 jr z, .none
 cp b
 jr z, .found
 inc hl
 jr .next
.found
 ld a, [hl]
 ret
.none
 xor a
 ret

; Input: a = trainer class. Output: carry set for ordinary classes whose soft
; personality is randomized. Preserve bc for the override and fallback tables.
AIIsRandomPersonalityClass:
 push bc
 ld hl, AIRandomPersonalityClasses
 ld de, 1
 call IsInArray
 pop bc
 ret

; Explicit allowlist keeps newly added and special classes neutral by default.
; Regular Gym trainers (for example PSYCHIC_TR) are eligible; leaders have their
; own excluded classes. BLACKBELT trainer 1 is excluded by an exact override.
AIRandomPersonalityClasses:
 db YOUNGSTER
 db BUG_CATCHER
 db LASS
 db SAILOR
 db JR_TRAINER_M
 db JR_TRAINER_F
 db POKEMANIAC
 db SUPER_NERD
 db HIKER
 db BIKER
 db BURGLAR
 db ENGINEER
 db FISHER
 db SWIMMER
 db CUE_BALL
 db BEAUTY
 db PSYCHIC_TR
 db ROCKER
 db JUGGLER
 db TAMER
 db BIRD_KEEPER
 db BLACKBELT
 db SCIENTIST
 db ROCKET
 db COOLTRAINER_M
 db COOLTRAINER_F
 db GENTLEMAN
 db CHANNELER
 db -1
; Input: b = raw wTrainerClass, c = raw wTrainerNo, hl = sparse table.
; Table rows are <class, trainer number, profile>, terminated by $ff.
; Output: a = profile; carry set when the exact pair matched (including NONE).
AIGetSoftPersonalityByTrainer:
.next
	ld a, [hli]
	cp $ff
	jr z, .none
	cp b
	jr nz, .skipTrainerNumber
	ld a, [hli]
	cp c
	jr nz, .skipProfile
	ld a, [hli]
	scf
	ret
.skipTrainerNumber
	inc hl ; trainer number
.skipProfile
	inc hl ; profile
	jr .next
.none
	xor a ; clear carry: no individual override was found
	ret

IF DEF(_DEBUG)
; PyBoy-only seam: interpret a synthetic table at wBuffer + 2. Input bytes at
; wBuffer are <class, trainer number>; output is <profile, matched flag>.
AISoftPersonalityTestResolveTrainerOverride::
 ld a, [wBuffer]
 ld b, a
 ld a, [wBuffer + 1]
 ld c, a
 ld hl, wBuffer + 2
 call AIGetSoftPersonalityByTrainer
 ld [wBuffer], a
 ld a, 0
 adc a ; matched flag from the helper's carry result
 ld [wBuffer + 1], a
 ret

; Resolve a live trainer profile through the production override/random/fallback
; order, storing it in wBuffer for deterministic PyBoy assertions.
AISoftPersonalityTestResolve::
 call AIGetSoftPersonality
 ld [wBuffer], a
 ret
ENDC

AISoftPersonalityByTrainer:
 ; Exact identity exceptions precede random selection.
 db BLACKBELT, 1, AI_PERSONALITY_NONE ; Fighting Dojo Karate Master
 IF DEF(_DEBUG)
 ; Stable defensive-profile fixture for the Debug/PyBoy suite only.
 db HIKER, 1, AI_PERSONALITY_DEFENSIVE
 ENDC
 db $ff

AISoftPersonalityByClass:
 ; db TRAINER_CLASS, AI_PERSONALITY_* ; fixed fallback for reviewed classes
 db $ff
AISoftPersonalityPointers:
	dw AISoftPersonalityOffense
	dw AISoftPersonalityControl
	dw AISoftPersonalityDefensive
	assert (@ - AISoftPersonalityPointers) / 2 == NUM_AI_PERSONALITIES - 1, \
		"AISoftPersonalityPointers must cover every non-neutral personality"

; Prefer direct pressure. This reads only the acting monster's own moves and
; applies a one-point soft preference without changing legality.
AISoftPersonalityOffense::
	ld c, 1
	jp AISoftPersonalityByPower

; Prefer disruptive effects rather than all non-damaging moves. This profile
; deliberately leaves setup and healing to their existing tactical scoring.
AISoftPersonalityControl::
	ld hl, wBuffer
	ld de, wEnemyMonMoves
	ld b, NUM_MOVES
.nextMove
	ld a, [de]
	inc de
	and a
	jr z, .advance
	push hl
	push bc
	push de
	call ReadMove
	ld a, [wEnemyMoveEffect]
	ld hl, AISoftPersonalityControlEffects
	ld de, 1
	call IsInArray
	pop de
	pop bc
	pop hl
	jr nc, .advance
	ld a, AI_NUDGE
	call AIEncourage
.advance
	inc hl
	dec b
	jr nz, .nextMove
	ret

; Status, confusion, trapping, disabling, seeding, and stat-drop effects.
; Includes damaging moves with a disruption side effect. Pure boosts, screens,
; healing, Substitute, Transform, and fixed-damage moves are not personality
; targets. Existing AI_REDUNDANT and AIEncourage keep no-op/disabled moves safe.
AISoftPersonalityControlEffects:
	db SLEEP_EFFECT
	db POISON_EFFECT
	db PARALYZE_EFFECT
	db POISON_SIDE_EFFECT1
	db BURN_SIDE_EFFECT1
	db FREEZE_SIDE_EFFECT1
	db PARALYZE_SIDE_EFFECT1
	db FLINCH_SIDE_EFFECT1
	db POISON_SIDE_EFFECT2
	db BURN_SIDE_EFFECT2
	db FREEZE_SIDE_EFFECT2
	db PARALYZE_SIDE_EFFECT2
	db FLINCH_SIDE_EFFECT2
	db ATTACK_DOWN1_EFFECT
	db DEFENSE_DOWN1_EFFECT
	db SPEED_DOWN1_EFFECT
	db SPECIAL_DOWN1_EFFECT
	db ACCURACY_DOWN1_EFFECT
	db EVASION_DOWN1_EFFECT
	db TRAPPING_EFFECT
	db CONFUSION_EFFECT
	db ATTACK_DOWN2_EFFECT
	db DEFENSE_DOWN2_EFFECT
	db SPEED_DOWN2_EFFECT
	db SPECIAL_DOWN2_EFFECT
	db ACCURACY_DOWN2_EFFECT
	db EVASION_DOWN2_EFFECT
	db ATTACK_DOWN_SIDE_EFFECT
	db DEFENSE_DOWN_SIDE_EFFECT
	db SPEED_DOWN_SIDE_EFFECT
	db SPECIAL_DOWN_SIDE_EFFECT
	db CONFUSION_SIDE_EFFECT
	db HAZE_EFFECT
	db LEECH_SEED_EFFECT
	db DISABLE_EFFECT
	db -1

; Prefer useful defensive moves only when the tactical layers left them at the
; neutral baseline. This keeps stronger choices and explicit penalties intact.
; Recovery is eligible below half HP. Screens require full HP and no matching
; screen already active. Defense boosts require at least half HP and room below
; the stat cap. Substitute requires at least half HP and must survive the
; believed player attacks. Redundant / disabled scores are never nudged.
AISoftPersonalityDefensive::
	ld hl, wBuffer
	ld de, wEnemyMonMoves
	ld b, NUM_MOVES
.nextMove
	ld a, [de]
	inc de
	and a
	jr z, .advance
	push hl
	push bc
	push de
	call ReadMove
	ld a, [wEnemyMoveEffect]
	cp HEAL_EFFECT
	jr z, .checkHeal
	cp LIGHT_SCREEN_EFFECT
	jr z, .checkLightScreen
	cp REFLECT_EFFECT
	jr z, .checkReflect
	cp DEFENSE_UP1_EFFECT
	jr z, .checkDefenseBoost
	cp DEFENSE_UP2_EFFECT
	jr z, .checkDefenseBoost
	cp SUBSTITUTE_EFFECT
	jr z, .checkSubstitute
	jr .skip
.checkHeal
	call AIEnemyHPBelowHalf
	jr c, .eligible
	jr .skip
.checkLightScreen
	call AIEnemyHPAtMax
	jr nc, .skip
	ld a, [wEnemyBattleStatus3]
	bit HAS_LIGHT_SCREEN_UP, a
	jr nz, .skip
	jr .eligible
.checkReflect
	call AIEnemyHPAtMax
	jr nc, .skip
	ld a, [wEnemyBattleStatus3]
	bit HAS_REFLECT_UP, a
	jr nz, .skip
	jr .eligible
.checkDefenseBoost
	call AIEnemyHPBelowHalf
	jr c, .skip
	ld a, [wEnemyMonStatMods + 1]
	cp $d
	jr z, .skip
	jr .eligible
.checkSubstitute
	call AIEnemyHPBelowHalf
	jr c, .skip
	ld a, [wEnemyBattleStatus2]
	bit HAS_SUBSTITUTE_UP, a
	jr nz, .skip
	call AISubWouldSurvive
	jr c, .eligible
	jr .skip
.eligible
	pop de
	pop bc
	pop hl
	ld a, [hl]
	cp AI_SCORE_MAX
	jr nc, .advance ; includes AI_SCORE_MAX (79) and AI_SCORE_DISABLED (80)
	cp AI_SCORE_BASE
	jr nz, .advance ; personality never changes a tactical score
	ld a, AI_NUDGE
	call AIEncourage
	jr .advance
.skip
	pop de
	pop bc
	pop hl
.advance
	inc hl
	dec b
	jp nz, .nextMove
	ret
AISoftPersonalityByPower:
	ld hl, wBuffer
	ld de, wEnemyMonMoves
	ld b, NUM_MOVES
.nextMove
	ld a, [de]
	inc de
	and a
	jr z, .advance
	push bc
	push de
	call ReadMove
	ld a, [wEnemyMovePower]
	and a
	jr nz, .damagingMove
	ld a, [wEnemyMoveEffect]
	cp SPECIAL_DAMAGE_EFFECT
	jr z, .damagingMove
	cp BIDE_EFFECT
	pop de
	pop bc
	jr nz, .statusMove
	jr .damageClassKnown
.damagingMove
	pop de
	pop bc
.damageClassKnown
	ld a, c
	and a
	jr z, .advance
	jr .encourage
.statusMove
	ld a, c
	and a
	jr nz, .advance
.encourage
	ld a, AI_NUDGE
	call AIEncourage
.advance
	inc hl
	dec b
	jr nz, .nextMove
	ret

; discourages moves that cause no damage but only a status ailment if player's mon already has one
AIMoveChoiceModification1:
	ld a, [wBattleMonStatus]
	and a
	ret z ; return if no status ailment on player's mon
	ld hl, wBuffer - 1 ; temp move selection array (-1 byte offset)
	ld de, wEnemyMonMoves ; enemy moves
	ld b, NUM_MOVES + 1
.nextMove
	dec b
	ret z ; processed all 4 moves
	inc hl
	ld a, [de]
	and a
	ret z ; no more moves in move set
	inc de
	call ReadMove
	ld a, [wEnemyMovePower]
	and a
	jr nz, .nextMove
	ld a, [wEnemyMoveEffect]
	push hl
	push de
	push bc
	ld hl, StatusAilmentMoveEffects
	ld de, 1
	call IsInArray
	pop bc
	pop de
	pop hl
	jr nc, .nextMove
	; Phase 2b: was `ld a,[hl] / add $5 / ld[hl],a`. AIDiscourage preserves
	; bc/de/hl (only clobbers a), so this drops straight in - hl still points
	; at this move's score byte from the pop above.
	ld a, AI_HEAVY
	call AIDiscourage
	jr .nextMove

StatusAilmentMoveEffects:
	db EFFECT_01 ; unused sleep effect
	db SLEEP_EFFECT
	db POISON_EFFECT
	db PARALYZE_EFFECT
	db -1 ; end

; slightly encourage moves with specific effects.
; in particular, stat-modifying moves and other move effects
; that fall in-between
AIMoveChoiceModification2:
	; Phase 2b: was `cp $1 / ret nz`, which only fires on the SECOND time this
	; enemy mon acts (wAILayer2Encouragement starts at 0 on send-out - see
	; core.asm:1037/6394 - and is incremented after the move executes, so a
	; check for ==1 matches the second action, never the first). Yume and
	; PureRGB both fix this the same way: fire on turn 1 of the send-out.
	ld a, [wAILayer2Encouragement]
	and a
	ret nz
; 2026-09-01: resolve "does this mon own a physical damaging move" ONCE, before
; the loop, for the gate at .preferMove. Must be before the loop because it uses
; ReadMove itself; doing it per move would fight the loop's own ReadMove.
	call AIOwnsPhysicalMove
	ld hl, wBuffer - 1 ; temp move selection array (-1 byte offset)
	ld de, wEnemyMonMoves ; enemy moves
	ld b, NUM_MOVES + 1
.nextMove
	dec b
	ret z ; processed all 4 moves
	inc hl
	ld a, [de]
	and a
	ret z ; no more moves in move set
	inc de
	call ReadMove
	ld a, [wEnemyMoveEffect]
	cp ATTACK_UP1_EFFECT
	jr c, .nextMove
	cp BIDE_EFFECT
	jr c, .preferMove
	cp ATTACK_UP2_EFFECT
	jr c, .nextMove
	cp POISON_EFFECT
	jr c, .preferMove
	jr .nextMove
.preferMove
; Not setup for this bonus (2026-11-12, measured on 250 autoplay seeds, T2+):
; Light Screen and Reflect (a screen ends when its user leaves, Gen 1 rules, and
; Light Screen was the most picked and most wasted boost: 69% of the time the mon
; fainted without acting again) and the single-stage self-boosts, Attack/Defense/
; Speed/Special +1 (56% wasted, against 18% for +2). They stay legal and are
; still picked when nothing scores better. a = this move's effect.
; Since 2026-12-23 only +2 boosts, evasion and Transform get it. The ranges above also
; let through stat drops on the player, Haze, Conversion, Swift, Pay Day and healing.
; The checks after .realSetup for screens, +1 boosts and Defense drops therefore never
; match now; they are kept for when stat drops get a rule of their own.
	cp EVASION_UP1_EFFECT
	jr z, .realSetup
	cp TRANSFORM_EFFECT
	jr z, .realSetup
	cp ATTACK_UP2_EFFECT
	jr c, .nextMove
	cp EVASION_UP2_EFFECT + 1
	jr nc, .nextMove
.realSetup
	cp LIGHT_SCREEN_EFFECT
	jr z, .nextMove
	cp REFLECT_EFFECT
	jr z, .nextMove
	cp SPECIAL_UP1_EFFECT + 1
	jr c, .nextMove ; ATTACK_UP1 .. SPECIAL_UP1 (below: already filtered out)
	ASSERT ATTACK_UP1_EFFECT + 3 == SPECIAL_UP1_EFFECT
; ===========================================================================
; USEFULNESS GATE (2026-09-01). Diagnosed from a real round-2 battle: a Krabby
; opened with Leer on every send-out and then split its turns roughly evenly
; between Leer and Bubble. Leer lowers DEFENSE, which in Gen 1 only ever helps
; a PHYSICAL move; Bubble is Water, and Water is special. So the encouragement
; below was steering the mon toward a move that could not improve any attack it
; owned.
;
; Worth stating plainly, because it is a regression this overhaul introduced
; rather than vanilla behaviour: vanilla gave this layer to 8 trainer classes
; out of ~47 (data/trainers/move_choices.asm, still on disk) and fired it on the
; SECOND action of a send-out. Phase 1 gave it to every trainer at T1 and up,
; and Phase 2b moved it to the FIRST action. Both changes were individually
; defensible; together they turned a rare quirk into "every trainer opens with
; its stat move, every send-out". A vanilla trainer would have picked uniformly
; at random and led with Leer far LESS often than we did.
;
; Only the two effect families whose entire value depends on our own damage
; CATEGORY are gated:
;   ATTACK_UP*    - raises our Attack, which only physical moves read
;   DEFENSE_DOWN* - lowers their Defense, which only physical moves read
; Deliberately NOT gated:
;   SPECIAL_UP*   - Gen 1 Special is offence AND defence in one stat, so
;                   Amnesia is worth using even on a mon with no special attack
;   SPECIAL_DOWN* - same reason in mirror: it weakens their special attacks as
;                   well as helping ours, so it is never purely wasted
;   SPEED/ACCURACY/EVASION - category-independent (Speed boosts DO get their
;                   own turn-order gate below, added 2026-10-08)
	ld a, [wEnemyMoveEffect] ; still this move's effect: ReadMove above is the
	                         ; last thing that wrote the block
	cp ATTACK_UP1_EFFECT
	jr z, .needsPhysical
	cp ATTACK_UP2_EFFECT
	jr z, .needsPhysical
	cp DEFENSE_DOWN1_EFFECT
	jr z, .needsPhysical
	cp DEFENSE_DOWN2_EFFECT
	jr z, .needsPhysical
; Speed boosts (2026-10-08, FOLLOWUPS #61): no blanket encourage when we already
; act first. AISmartSpeedAlreadyAhead (AI_BACKLOG B2) nudges such a boost DOWN
; by 1, which this layer's 2 used to drown out: a Pidgeot already faster than a
; 47-HP Golbat chose Agility over a Take Down that could KO. AIEnemyIsFaster
; clobbers af/bc/de; b is the loop counter and de the move cursor.
	cp SPEED_UP1_EFFECT
	jr z, .speedBoost
	cp SPEED_UP2_EFFECT
	jr nz, .doPrefer
.speedBoost
	push bc
	push de
	call AIEnemyIsFaster
	pop de
	pop bc ; pop keeps the carry
	jr c, .nextMove ; already strictly faster: the boost buys no turn order
	jr .doPrefer
.needsPhysical
	ld a, [wBuffer + AI_BUF_PHYSICAL]
	and a
	jr z, .nextMove ; no physical move in this set: the boost buys nothing
.doPrefer
	; Phase 2b: was `dec [hl]`.
	ld a, AI_STRONG
	call AIEncourage
; Record the slot (FOLLOWUPS #61): AI_DAMAGE withdraws this encourage when a
; possible KO would end the battle, where the boost could never be used. b counts
; down from NUM_MOVES, as in AILayerDamage, and AI_DAMAGE rewrites CURSLOT
; before it reads it. AIMarkSlotBit preserves bc and de.
	ld a, NUM_MOVES
	sub b
	ld [wBuffer + AI_BUF_CURSLOT], a
	push hl
	ld hl, wBuffer + AI_BUF_SETUPMASK
	call AIMarkSlotBit
	pop hl
	jp .nextMove

; Sets wBuffer + AI_BUF_PHYSICAL to 1 if the active enemy mon owns at least one
; LIVE (not disabled, has PP) damaging move of power 2+ that reads the
; Attack/Defense stats, else 0.
;
; Gen 1 decides physical vs special from the move's TYPE, not per move, and the
; type constants are laid out so the whole test is one comparison: everything
; below SPECIAL ($14) is physical (constants/type_constants.asm names PHYSICAL
; and SPECIAL as the two range markers for exactly this purpose).
;
; Fixed-damage moves (Seismic Toss, Night Shade, Dragon Rage, Sonic Boom,
; Psywave) and Super Fang carry 0 or 1 base power and ignore Attack entirely, so
; the power test correctly excludes them: a Chansey whose only "physical" move
; is Seismic Toss gains nothing from Screech, which is right.
;
; MUST be called before AI_SETUP's move loop begins. It uses ReadMove, so it
; destroys the wEnemyMove* block; the loop re-reads every move anyway.
; Clobbers af, bc, de, hl.
AIOwnsPhysicalMove:
	ld hl, wEnemyMonMoves
	ld b, NUM_MOVES
.scan
	ld a, [hli]
	and a
	jr z, .no ; move list is packed, so a zero ends it
	call AIEnemyCountdownSlotIsLive
	jr z, .nextSlot ; disabled or out of PP: a boost cannot help it
	dec hl
	ld a, [hli] ; the liveness test clobbered a; ReadMove wants the move id
	push hl
	push bc
	call ReadMove
	ld a, [wEnemyMovePower]
	cp 2
	jr c, .notThisOne ; status (0) or fixed damage / Super Fang (1): ignores Attack
	ld a, [wEnemyMoveType]
	cp SPECIAL
	jr nc, .notThisOne ; special type: does not read Attack or Defense
	pop bc
	pop hl
	ld a, 1
	jr .store
.notThisOne
	pop bc
	pop hl
.nextSlot
	dec b
	jr nz, .scan
.no
	xor a
.store
	ld [wBuffer + AI_BUF_PHYSICAL], a
	ret

; All tiers heavily discourage type-immune attacks. T1+ also encourage effective
; attacks and mildly discourage resisted ones when another damaging type is
; available (at T1, only one that is not itself resisted or immune). Status (power 0) moves are skipped. Fixed-damage, called moves and Counter bypass this layer.
AIMoveChoiceModification3:
	ld hl, wBuffer - 1 ; temp move selection array (-1 byte offset)
	ld de, wEnemyMonMoves ; enemy moves
	ld b, NUM_MOVES + 1
.nextMove
	dec b
	ret z ; processed all 4 moves
	inc hl
	ld a, [de]
	and a
	ret z ; no more moves in move set
	inc de
; Counter returns doubled wDamage and skips AdjustDamageForMoveType
; (core.asm HandleCounterMove), so it hits a GHOST and its type never scales it.
; Tested on the id before ReadMove: 4 bytes, and this bank has none to spare.
	cp COUNTER
	jr z, .nextMove
	call ReadMove
; Phase 3 Step 3: fixed-damage moves ignore type effectiveness completely in
; this engine - Seismic Toss deals the user's level whatever it hits, and it
; ignores immunity too (AI_OVERHAUL_PLAN.md follow-up F1). Scoring them off the
; type chart is therefore not merely redundant but wrong: it was encouraging
; Seismic Toss as "super effective" against a Normal type, where its damage is
; identical to what it does to anything else. AI_DAMAGE ranks these on their
; real simulated damage instead.
	ld a, [wEnemyMoveEffect]
	cp SPECIAL_DAMAGE_EFFECT
	jr z, .nextMove
	cp SUPER_FANG_EFFECT
	jr z, .nextMove
; AI_OVERHAUL_PLAN.md follow-up F2, 2026-09-01. Metronome and Mirror Move carry
; a type in the move table (NORMAL and FLYING) that is never the type of the
; attack they actually produce: both replace the whole wEnemyMove* block with
; the move they pick (MetronomePickMove / MirrorMoveCopyMove in core.asm) before
; anything reads a type for damage. Scoring them off their OWN listed type is
; therefore the same class of mistake the fixed-damage skip above corrects - the
; AI was discouraging Metronome against a Ghost (NORMAL does nothing to GHOST)
; and against a Rock type, when Metronome into a Ghost is exactly as good as
; Metronome into anything else, and it was discouraging Mirror Move against Rock
; and Electric for the same non-reason.
;
; F2's own text proposed retyping Metronome to BIRD instead. That does fix the
; AI - BIRD has zero rows in the matchup chart, so it resolves neutral - but it
; is the worse fix here: it corrects one move instead of two, and BIRD has a
; real name string (data/types/names.asm), so Metronome would read "BIRD" on the
; move-info preview screen. Skipping the layer keeps the displayed type honest.
	cp METRONOME_EFFECT
	jr z, .nextMove
	cp MIRROR_MOVE_EFFECT
	jr z, .nextMove
; 2026-11-21: zero-power status moves skip the type chart entirely. Their listed
; type never scales anything they do, so "super effective" Thunder Wave on a
; Water type was earning a nudge it had no claim to (measured: one of the three
; boosts that made a low-HP Electabuzz pick Thunder Wave over a near-KO
; ThunderPunch into Octillery), and Sing was discouraged as "resisted" by Rock.
; The one immunity that does stop a status move, Ground vs Thunder Wave, is
; AI_REDUNDANT's job (AIPrimaryParalyzeIsBlocked saturates it); the others the
; chart lists (Ghost vs Normal) do not apply to status moves in this engine.
; Hoisting the old power-0 skip from the immune branch keeps this byte-neutral.
	ld a, [wEnemyMovePower]
	and a
	jr z, .nextMove
	push hl
	push bc
	push de
	callfar AIGetTypeEffectiveness
	pop de
	pop bc
	pop hl
	ld a, [wTypeEffectiveness]
	ld c, a ; c is free here; .notEffectiveMove saves bc before reusing it
	and a
	jr nz, .scoreEffectiveness
; Type-immune attacks are whole-move no-ops, just like AI_REDUNDANT's heavy
; cases. Do not require alternative coverage before discouraging them.
; Only damaging moves reach here (status moves were skipped above).
	ld a, AI_SATURATE
	jr .discourageMove
.scoreEffectiveness
; Novices share the no-op immunity check, but no weakness/resistance strategy.
	ld a, [wAITier] ; cached tier + 1
	dec a
	jr z, .nextMove
	ld a, c
	cp EFFECTIVE
	jr z, .nextMove
	jr c, .notEffectiveMove
	; Phase 2b: was `dec [hl]`.
	ld a, AI_NUDGE
	call AIEncourage
	jr .nextMove
.notEffectiveMove ; discourages non-effective moves if better moves are available
	push hl
	push de
	push bc
	ld a, [wEnemyMoveType]
	ld d, a
	ld hl, wEnemyMonMoves  ; enemy moves
	ld b, NUM_MOVES + 1
	ld c, $0
.loopMoves
	dec b
	jr z, .done
	ld a, [hli]
	and a
	jr z, .done
	call AIEnemyCountdownSlotIsLive
	jr z, .loopMoves ; a dead slot is no better alternative
	dec hl
	ld a, [hli] ; the liveness test clobbered a; ReadMove wants the move id
	call ReadMove
	ld a, [wEnemyMoveEffect]
	cp SUPER_FANG_EFFECT
	jr z, .betterMoveFound ; Super Fang is considered to be a better move
	cp SPECIAL_DAMAGE_EFFECT
	jr z, .betterMoveFound ; any special damage moves are considered to be better moves
	cp FLY_EFFECT
	jr z, .checkBetter ; Fly is considered to be a better move (T1: unless it is resisted)
	ld a, [wEnemyMoveType]
	cp d
	jr z, .loopMoves
	ld a, [wEnemyMovePower]
	and a
	jr z, .loopMoves ; damaging moves of a different type are considered to be better moves
.checkBetter
; T1: not if that move is itself resisted or does nothing. Otherwise a mon with only
; resisted attacks always preferred a status move, which this layer never marks down.
; T2/T3 keep the plain test: AI_DAMAGE ranks their attacks by real damage.
	ld a, [wAITier] ; cached tier + 1
	cp AI_TIER_COMPETENT + 1
	jr nz, .betterMoveFound
	push hl
	push bc
	push de
	callfar AIGetTypeEffectiveness ; of the move ReadMove loaded above
	pop de
	pop bc
	pop hl
	ld a, [wTypeEffectiveness]
	cp EFFECTIVE
	jr c, .loopMoves
.betterMoveFound ; a is nonzero on every path here
	ld c, a
.done
	ld a, c
	pop bc
	pop de
	pop hl
	and a
	jp z, .nextMove
	; Phase 2b: was `inc [hl]`.
	ld a, AI_NUDGE
.discourageMove
	call AIDiscourage
	jp .nextMove
; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;AIMoveChoiceModification4:
;	ret

; Gambler's Paradise AI (GAMBLER trainer class, via move_choices "1, 5").
; Scores the enemy's moves toward the high-risk gambler fantasy. Lower score =
; more preferred; ties are broken randomly by the caller, so unscored moves
; act as the "pick something random" fallback for free.
;
; The signature play is a one-hit KO (Fissure/Horn Drill/Guillotine), but Gen 1
; auto-misses OHKO moves when the user is slower - so this AI only reaches for
; the OHKO when it can actually connect (fast enough, target not immune), and
; otherwise sets up the speed check first (Agility, or a
; paralysis move to quarter the target's speed) before firing next turn. Trap
; moves, sleep, speed-drops and Metronome fill in as secondary gambles.
;
; Shared conditions are precomputed once into c as bit flags:
;   bit 0 = enemy is fast enough for an OHKO to connect (speed >= player)
;   bit 1 = unused. Was "enemy level >= player level", a Gen 2 rule: Gen 1's
;           OneHitKOEffect_ checks speed only. Route trainers sit below the
;           player's level by design, so the gate vetoed nearly every OHKO.
;   bit 2 = player has no status (room to inflict paralysis/sleep)
;   bit 3 = enemy's moveset contains an OHKO move (worth setting up for)
AIMoveChoiceModification5:
	ld c, 0
	; bit 0: enemy speed >= player speed (2-byte big-endian: +0 hi, +1 lo)
	ld a, [wEnemyMonSpeed]
	ld b, a
	ld a, [wBattleMonSpeed]
	cp b
	jr z, .speedHiEqual
	jr c, .enemyFastEnough    ; player_hi < enemy_hi
	jr .speedChecked          ; player_hi > enemy_hi
.speedHiEqual
	ld a, [wEnemyMonSpeed + 1]
	ld b, a
	ld a, [wBattleMonSpeed + 1]
	cp b
	jr c, .enemyFastEnough    ; player_lo < enemy_lo
	jr nz, .speedChecked      ; player_lo > enemy_lo
.enemyFastEnough              ; equal speed also counts as "fast enough"
	set 0, c
.speedChecked
	; bit 2: player has no status
	ld a, [wBattleMonStatus]
	and a
	jr nz, .statusChecked
	set 2, c
.statusChecked
	; bit 3: enemy knows an OHKO move
	ld hl, wEnemyMonMoves
	ld b, NUM_MOVES
.ohkoScan
	ld a, [hl]
	and a
	jr z, .flagsReady         ; empty slot: no more moves
	call ReadMove             ; preserves hl/de/bc
	ld a, [wEnemyMoveEffect]
	cp OHKO_EFFECT
	jr z, .setOhkoFlag
	inc hl
	dec b
	jr nz, .ohkoScan
	jr .flagsReady
.setOhkoFlag
	set 3, c
.flagsReady
	ld hl, wBuffer - 1        ; score array (-1 offset, matches other mods)
	ld de, wEnemyMonMoves
	ld b, NUM_MOVES + 1
.nextMove
	dec b
	ret z
	inc hl
	ld a, [de]
	and a
	ret z                     ; no more moves
	inc de
	call ReadMove
	ld a, [wEnemyMoveEffect]
	cp OHKO_EFFECT
	jr z, .ohko
	cp TRAPPING_EFFECT
	jr z, .trap
	cp SLEEP_EFFECT
	jr z, .sleep
	cp SPEED_UP2_EFFECT
	jr z, .agility
	cp PARALYZE_EFFECT
	jr z, .paralyze
	cp PARALYZE_SIDE_EFFECT1
	jr z, .paralyzeSide
	cp PARALYZE_SIDE_EFFECT2
	jr z, .paralyzeSide
	cp SPEED_DOWN1_EFFECT
	jp z, .speedDown
	cp SPEED_DOWN_SIDE_EFFECT
	jp z, .speedDown
	cp METRONOME_EFFECT
	jp z, .metronome
	jr .nextMove              ; neutral
.ohko
	bit 0, c                  ; fast enough?
	jr z, .ohkoAvoid
	push hl                   ; not type-immune?
	push bc
	push de
	callfar AIGetTypeEffectiveness
	pop de
	pop bc
	pop hl
	ld a, [wTypeEffectiveness]
	and a
	jr z, .ohkoAvoid
	ld a, [hl]                ; viable OHKO - strongly prefer
	sub 6
	ld [hl], a
	jp .nextMove
.ohkoAvoid                    ; would auto-miss or is gated off - avoid
	ld a, [hl]
	add 5
	ld [hl], a
	jp .nextMove
.trap
	ld a, [hl]
	sub 4
	ld [hl], a
	jp .nextMove
.sleep
	bit 2, c                  ; only if player has no status
	jp z, .nextMove
	ld a, [hl]
	sub 3
	ld [hl], a
	jp .nextMove
.agility
	bit 0, c                  ; already fast enough?
	jr nz, .agilityIdle
	bit 3, c                  ; holding an OHKO to set up?
	jr z, .agilityIdle
	ld a, [hl]                ; slower + has OHKO - set up the speed flip
	sub 5
	ld [hl], a
	jp .nextMove
.agilityIdle                  ; otherwise a wasted turn
	ld a, [hl]
	add 2
	ld [hl], a
	jp .nextMove
.paralyzeSide
	push bc                   ; keep loop counter and setup flags
	call AISmartParaSideBlocked
	pop bc
	jp c, .nextMove
.paralyze
	bit 0, c                  ; already fast enough - no setup needed
	jp nz, .nextMove
	bit 3, c                  ; no OHKO to set up
	jp z, .nextMove
	bit 2, c                  ; player already statused
	jp z, .nextMove
	ld a, [hl]                ; slower + has OHKO + statusable - quarter their speed
	sub 5
	ld [hl], a
	jp .nextMove
.speedDown
	bit 0, c
	jp nz, .nextMove
	bit 3, c
	jp z, .nextMove
	ld a, [hl]                ; slower + has OHKO - drop their speed instead
	sub 3
	ld [hl], a
	jp .nextMove
.metronome
	ld a, [hl]
	sub 2
	ld [hl], a
	jp .nextMove

ReadMove:
	push hl
	push de
	push bc
	ld de, wEnemyMoveNum
; Shared with AIReadMoveIntoPlayerBlock (ai_threat.asm, same bank), which pushes
; the same three pairs and jumps here with its own de. Copies move a's Moves row
; to de. The row offset is (a-1)*6 done as three adds (~68 cycles) instead of
; AddNTimes: these two lookups were 12.8% of AI decision time
; (AI_PERF_INVESTIGATION.md §9). a = 0 wraps to row 255, exactly as before.
ReadMoveIntoDE::
	ASSERT MOVE_LENGTH == 6
	dec a
	ld l, a
	ld h, 0
	ld c, l
	ld b, h              ; bc = n
	add hl, hl           ; 2n
	add hl, bc           ; 3n
	add hl, hl           ; 6n
	ld bc, Moves
	add hl, bc
; The 6-byte row is copied unrolled, not through CopyData: ~140 cycles against
; ~350 with the call and loop, at ~25 calls a decision (measured 2026-11-12, ~3%
; of a decision). `xor a` at the end leaves a and the flags as CopyData did
; (a = 0, Z set, C clear), so no caller can tell the difference.
	REPT MOVE_LENGTH - 1
		ld a, [hli]
		ld [de], a
		inc de
	ENDR
	ld a, [hl]
	ld [de], a
	xor a
	pop bc
	pop de
	pop hl
	ret

; data/trainers/move_choices.asm is SUPERSEDED by the per-tier layer words in
; engine/battle/ai/ai_core.asm (AITierLayers). It is no longer assembled - the
; table it defined is unreferenced, and dropping it reclaims its bytes in this
; nearly-full bank. The file is kept on disk because Phase 5 may reuse its
; class-by-class breakdown when authoring trainer personalities.

; data/trainers/pic_pointers_money.asm floats in its own section since 2026-11-12
; (main.asm "Trainer Pic Money"): GetTrainerInformation switches to its BANK().

; data/trainers/names.asm (TrainerNames) floats in its own section since
; 2026-11-12 (main.asm "Trainer Names"): every reader goes through BANK().

INCLUDE "engine/battle/misc.asm"

; Relocated 2026-09-10 (gym-leader expansion, Phase 0b) to
; SECTION "Trainer Parties" in bank $39 - see main.asm and layout.link.
;
; read_trainer_party.asm, special_moves.asm and parties.asm move as ONE unit
; because ReadTrainer walks both tables with plain `[hli]` reads: splitting any
; of them from the others would turn that walk into a cross-bank read. The only
; outward data dependency left behind is the Moves table, which is reached
; through the GetMoveMaxPPFar farcall (engine/battle/get_move_max_pp_far.asm).
; ReadTrainer's one caller already used `callfar` (engine/battle/core.asm), so
; no call site changed.
;
; Reason: this bank was down to 75 free bytes, and Phase 0a adds 11 trainer
; classes - a row in each of five NUM_TRAINERS-keyed tables, two of which
; (TrainerPicAndMoneyPointers, TrainerNames) stay in this bank.
TrainerAI:
; Runs at commit (ai_turn_plan.asm AICommitEnemyTurn), before either side's move:
; a trainer's switch or item goes first, Gen 2 style. The switch decision, the
; item veto and the replacement come from wAITurnPlan, decided before the
; player's menu. The one-decision caches from move selection are kept only if
; nothing they were computed from has changed since, which the player's menu
; action can do (AIRevalidateDecisionCaches, FOLLOWUPS #48). Only the item path
; reads them here: with items off nothing past this point does (the switch is
; played back from the plan), and the next decision clears them. ~20k cycles
; saved per commit (Codex review 2026-10-22).
IF AI_TRAINER_ITEMS
	call AIRevalidateDecisionCaches
ENDC
	and a
	ldh a, [hIsInBattle]
	dec a
	ret z ; if not a trainer, we're done here
	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret z ; if in a link battle, we're done as well
; A mon locked into a multi-turn action can't give up its turn for an item or
; a switch. TrainerAI returning carry skips ExecuteEnemyMove entirely, so the
; lock is never advanced or cleared: e.g. Giovanni's Guard Spec during Dig's
; underground turn kept the mon CHARGING_UP + INVULNERABLE for an extra turn,
; and an item during Wrap left the player trapped with CANNOT_MOVE.
	ld a, [wEnemyBattleStatus1]
	and AI_LOCKED_STATUS1
	jr nz, .noItem
	ld a, [wEnemyBattleStatus2]
	and AI_LOCKED_STATUS2
	jr nz, .noItem
; AI Overhaul Phase 6: T2+ trainers only consider items when their active
; mon is the ace (Gen 2's rule - no other living party member). T0/T1 fall
; straight through to .dispatch, unchanged from vanilla item AI. The farcall
; to AIGetTier runs UNCONDITIONALLY (even for T0/T1) purely to resolve and
; cache wAITier - AIIncreaseStat (below) reads it back for its own gate
; without a second farcall. Resolving it has no observable effect on its
; own, so T0/T1 stay byte-identical.
	farcall AIGetTier ; resolve wAITier - its `a` return cannot survive the trip
	ld a, [wAITier]
	and a
	jr z, .dispatch ; unresolved: behave exactly as before
	dec a ; a = resolved tier (0-3)
	cp AI_TIER_SKILLED
	jr c, .dispatch ; T0/T1: vanilla, no ace restriction
	call AITrySmartSwitch
	ret c ; switch and item eligibility are independent
IF !AI_TRAINER_ITEMS
; No trainer items: past the smart switch, the class handlers could only use an
; item (their switch rolls can't fire on the ace turns this path reaches).
	jr .noItem
ELSE
	farcall AIActiveMonIsAce ; bank $2C - loops the enemy party
	jr nc, .noItem ; not the ace: no item this turn
; AI_BACKLOG B6, first slice (2026-09-30): the winning-action veto the switch
; path already has, applied to items. When the move already selected reliably
; KOs the player at this action point, any item - a heal, X item, Full Heal on
; a mon that can act, Guard Spec - trades a won exchange for a free player turn.
; Asked only when an item use is left ($ff = not loaded yet, also "left"), and
; only here, on ace turns, where the switch ranking never runs - so it does not
; add to the measured worst case (FOLLOWUPS #48). Not part of the turn plan
; (ai_turn_plan.asm): trainers use no items while AI_TRAINER_ITEMS is 0.
	ld a, [wAICount]
	and a
	jr z, .noItem
	call AIEnemyHasReliableFirstKO ; same bank; refuses sleep/freeze/paralysis
	jr c, .noItem
ENDC
.dispatch
	ld a, [wTrainerClass] ; what trainer class is this?
	dec a
	ld c, a
	ld b, 0
	ld hl, TrainerAIPointers
	add hl, bc
	add hl, bc
	add hl, bc
	ld a, [wAICount]
	and a
	ret z ; if no AI uses left, we're done here
	inc hl
	inc a
	jr nz, .getpointer
	dec hl
	ld a, [hli]
	ld [wAICount], a
.getpointer
	ld a, [hli]
	ld h, [hl]
	ld l, a
	call Random
	jp hl
.noItem
	and a ; carry clear: no item used, TrainerAI's caller falls through to a
	      ; normal move-based turn
	ret

; T2+ switching is independent of item eligibility and remaining item uses,
; and of trainer class: every T2+ trainer can switch intelligently
; (decision 2026-09-29; it used to be only Juggler, Cooltrainer F and the
; AgathaAI classes). The smart predicate owns emergency certainty and its
; generic probability; T0/T1 never get here and keep the original class rolls.
; No selected player input is consulted here. Carry SET = switched.
AITrySmartSwitch:
	jp AISwitchIfEnoughMons
	ASSERT BANK(AISwitchIfEnoughMons) == BANK(@)

INCLUDE "data/trainers/ai_pointers.asm"

INCLUDE "engine/battle/ai/ai_accessors.asm"

INCLUDE "engine/battle/ai/ai_score_helpers.asm"

INCLUDE "engine/battle/ai/ai_predicates.asm"

INCLUDE "engine/battle/ai/ai_redundant.asm"

INCLUDE "engine/battle/ai/ai_smart.asm"

INCLUDE "engine/battle/ai/ai_damage.asm"

INCLUDE "engine/battle/ai/ai_threat.asm"

INCLUDE "engine/battle/ai/ai_risky.asm"

INCLUDE "engine/battle/ai/ai_plan.asm"

INCLUDE "engine/battle/ai/ai_setup_gate.asm"

INCLUDE "engine/battle/ai/ai_counter.asm"

INCLUDE "engine/battle/ai/ai_screen.asm"

JugglerAI:
	cp 25 percent + 1
	ret nc
	jp AISwitchIfEnoughMons

CooltrainerFAI:
	; AI Overhaul Phase 6: fixed - the intended 25% gate was dead code (the
	; `ret nc` right after the roll was commented out), so Cooltrainer F's
	; Hyper Potion and switch-consideration checks ran on EVERY call
	; regardless of the roll. This is a real balance change: Cooltrainer F is
	; now noticeably less item-happy than she has been up to this point.
	cp 25 percent + 1
	ret nc
IF AI_TRAINER_ITEMS
	ld a, 10
	call AICheckIfHPBelowFraction
	jp c, AIUseHyperPotion
ENDC
	ld a, 5
	call AICheckIfHPBelowFraction
	ret nc
	jp AISwitchIfEnoughMons

AgathaAI:
	cp 8 percent
	jp c, AISwitchIfEnoughMons
IF AI_TRAINER_ITEMS
	cp 50 percent + 1
	ret nc
	ld a, 4
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseSuperPotion
ELSE
	and a ; carry clear: no item
	ret
ENDC

IF AI_TRAINER_ITEMS
BlackbeltAI:
	cp 13 percent - 1
	ret nc
	jp AIUseXAttack

GiovanniAI:
	cp 25 percent + 1
	ret nc
	jp AIUseGuardSpec

CooltrainerMAI:
	cp 25 percent + 1
	ret nc
	jp AIUseXAttack

BrockAI:
; if his active monster has a status condition, use a full heal
	ld a, [wEnemyMonStatus]
	and a
	ret z
	jp AIUseFullHeal

MistyAI:
	cp 25 percent + 1
	ret nc
	jp AIUseXDefend

LtSurgeAI:
	cp 25 percent + 1
	ret nc
	jp AIUseXSpeed

ErikaAI:
	cp 50 percent + 1
	ret nc
	ld a, 10
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseSuperPotion

KogaAI:
	cp 25 percent + 1
	ret nc
	jp AIUseXAttack

BlaineAI:
	cp 25 percent + 1
	ret nc
	; was missing the HP-fraction check every other potion-using AI here has
	; (Erika/Sabrina/Lance/CooltrainerF) - used Super Potion on every 25%
	; roll regardless of HP, even near-full
	ld a, 10
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseSuperPotion

SabrinaAI:
	cp 25 percent + 1
	ret nc
	ld a, 10
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseHyperPotion

Rival2AI:
	cp 13 percent - 1
	ret nc
	ld a, 5
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUsePotion

Rival3AI:
	cp 13 percent - 1
	ret nc
	ld a, 5
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseFullRestore

LoreleiAI:
	cp 50 percent + 1
	ret nc
	ld a, 5
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseSuperPotion

BrunoAI:
	cp 25 percent + 1
	ret nc
	jp AIUseXDefend

LanceAI:
	cp 50 percent + 1
	ret nc
	ld a, 5
	call AICheckIfHPBelowFraction
	ret nc
	jp AIUseHyperPotion

ELSE
; Classes whose handler only ever used an item: with AI_TRAINER_ITEMS off they
; share one no-action exit (carry clear = a normal move-based turn).
BlackbeltAI:
GiovanniAI:
CooltrainerMAI:
BrockAI:
MistyAI:
LtSurgeAI:
ErikaAI:
KogaAI:
BlaineAI:
SabrinaAI:
Rival2AI:
Rival3AI:
LoreleiAI:
BrunoAI:
LanceAI:
	and a
	ret

ENDC

GenericAI:
	and a ; clear carry
	ret

; end of individual trainer AI routines

; The item-use routines below are assembled only with AI_TRAINER_ITEMS on
; (2026-10-21): with it off nothing reaches them, and bank $0E needed the room
; (the Explosion trade veto). Flipping the constant brings all of them back;
; their tests skip on the same constant.
IF AI_TRAINER_ITEMS
DecrementAICount:
	ld hl, wAICount
	dec [hl]
	scf
	ret

AIPlayRestoringSFX:
	ld a, SFX_HEAL_AILMENT
	jp PlaySoundWaitForCurrent

AIUseFullRestore:
	ld a, [wEnemyMonStatus]
	and a
	jr nz, .use ; preserve Full Restore's useful status-cure line
	xor a ; zero means Full Restore's full-HP heal
	call AIItemHealWouldStillDie
	jr c, .futile
.use
	call AIPlayRestoringSFX
	call AICureStatus
	ld a, FULL_RESTORE
	ld [wAIItem], a
	ld de, wHPBarOldHP
	ld hl, wEnemyMonHP + 1
	ld a, [hld]
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
	inc de
	ld hl, wEnemyMonMaxHP + 1
	ld a, [hld]
	ld [de], a
	inc de
	ld [wHPBarMaxHP], a
	ld [wEnemyMonHP + 1], a
	ld a, [hl]
	ld [de], a
	ld [wHPBarMaxHP+1], a
	ld [wEnemyMonHP], a
	jr AIPrintItemUseAndUpdateHPBar
.futile
	and a
	ret

AIUsePotion:
; enemy trainer heals his monster with a potion
	ld a, 20
	call AIItemHealWouldStillDie
	jr c, .futile
.use
	call AIPlayRestoringSFX
	ld a, POTION
	ld b, 20
	jr AIRecoverHP
.futile
	and a
	ret

AIUseSuperPotion:
; enemy trainer heals his monster with a super potion
	ld a, 50
	call AIItemHealWouldStillDie
	jr c, .futile
.use
	call AIPlayRestoringSFX
	ld a, SUPER_POTION
	ld b, 50
	jr AIRecoverHP
.futile
	and a
	ret

AIUseHyperPotion:
; enemy trainer heals his monster with a hyper potion
	ld a, 200
	call AIItemHealWouldStillDie
	jr c, .futile
.use
	call AIPlayRestoringSFX
	ld a, HYPER_POTION
	ld b, 200
	jr AIRecoverHP
.futile
	and a
	ret

AIRecoverHP:
; heal b HP and print "trainer used $(a) on pokemon!"
	ld [wAIItem], a
	ld hl, wEnemyMonHP + 1
	ld a, [hl]
	ld [wHPBarOldHP], a
	add b
	ld [hld], a
	ld [wHPBarNewHP], a
	ld a, [hl]
	ld [wHPBarOldHP+1], a
	ld [wHPBarNewHP+1], a
	jr nc, .next
	inc a
	ld [hl], a
	ld [wHPBarNewHP+1], a
.next
	inc hl
	ld a, [hld]
	ld b, a
	ld de, wEnemyMonMaxHP + 1
	ld a, [de]
	dec de
	ld [wHPBarMaxHP], a
	sub b
	ld a, [hli]
	ld b, a
	ld a, [de]
	ld [wHPBarMaxHP+1], a
	sbc b
	jr nc, AIPrintItemUseAndUpdateHPBar
	inc de
	ld a, [de]
	dec de
	ld [hld], a
	ld [wHPBarNewHP], a
	ld a, [de]
	ld [hl], a
	ld [wHPBarNewHP+1], a
	; fallthrough

AIPrintItemUseAndUpdateHPBar:
	call AIPrintItemUse_
	hlcoord 2, 2
	xor a
	ld [wHPBarType], a
	predef UpdateHPBar2
	push af
	farcall DrawEnemyHUDAndHPBar ; Shin Red import Phase 13.4: redraw the enemy HUD
	pop af
	jp DecrementAICount
ENDC ; AI_TRAINER_ITEMS

AISwitchIfEnoughMons:
; enemy trainer switches if there are 2 or more unfainted mons in party
	ld a, [wEnemyPartyCount]
	ld c, a
	ld hl, wEnemyMon1HP

	ld d, 0 ; keep count of unfainted monsters

	; count how many monsters haven't fainted yet
.loop
	ld a, [hli]
	ld b, a
	ld a, [hld]
	or b
	jr z, .Fainted ; has monster fainted?
	inc d
.Fainted
	push bc
	ld bc, PARTYMON_STRUCT_LENGTH
	add hl, bc
	pop bc
	dec c
	jr nz, .loop

	ld a, d ; how many available monsters are there?
	cp 2    ; don't bother if only 1
	jr c, .noSwitch
; AI Overhaul Phase 4: having a spare mon is now only the PRECONDITION, not the
; decision. T2+ reaches here through AITrySmartSwitch before item gates, and
; takes AIShouldSwitch's answer from the plan made before the player's menu.
; T0/T1 (and an unresolved tier) keep the JugglerAI / CooltrainerFAI / AgathaAI
; class rolls: the roll already asked for this switch.
	ld a, [wAITier]
	cp AI_TIER_SKILLED + 1 ; wAITier holds tier + 1; carry = T0/T1/unresolved
	jr c, .switchDecisionReady
	ld a, [wAITurnPlan]
	add a, a ; carry = AI_TURN_SWITCH_BIT
	ASSERT AI_TURN_SWITCH_BIT == 6
	add a, a
.switchDecisionReady
	jp c, SwitchEnemyMon
.noSwitch
	and a
	ret

SwitchEnemyMon:

	; Shin Red import Phase 4 (4.14): if the player is mid-trapping-move (Wrap
	; etc.) when the AI switches out, end it here and mark the player as having
	; already used their turn this round. Without this, wPlayerNumAttacksLeft
	; stays nonzero against a mon that is no longer the trapping target, so the
	; PP-decrement bookkeeping in MoveHitTest/CheckNumAttacksLeft can underflow.
	ld a, [wPlayerBattleStatus1]
	bit USING_TRAPPING_MOVE, a
	jr z, .prepareWithdraw
	ld hl, wPlayerBattleStatus1
	res USING_TRAPPING_MOVE, [hl]
	xor a
	ld [wPlayerNumAttacksLeft], a
	ld a, $ff
	ld [wPlayerSelectedMove], a
.prepareWithdraw

; prepare to withdraw the active monster: copy HP, party pos, and status to roster

	ld a, [wEnemyMonPartyPos]
	ld hl, wEnemyMon1HP
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	ld hl, wEnemyMonHP
	ld bc, MON_STATUS + 1 - MON_HP ; also copies party pos in-between HP and status
	call CopyData
	; Mirror Move can hand an enemy Super Transform, whose borrowed HP pool can
	; exceed the roster mon's own max HP
	rfarcall ClampPartyMonHPToMax ; de = roster struct + MON_STATUS + 1

	ld hl, AIBattleWithdrawText
	call PrintText

	; This wFirstMonsNotOutYet variable is abused to prevent the player from
	; switching in a new mon in response to this switch.
	ld a, 1
	ld [wFirstMonsNotOutYet], a
	ld hl, wAITurnPlan
	set AI_TURN_ARMED_BIT, [hl] ; AISelectSendOut: send in the planned replacement
	callfar EnemySendOut
	ld hl, wAITurnPlan
	res AI_TURN_ARMED_BIT, [hl]
	ld hl, wAISwitchState
	ld a, [hl]
	and AI_SWITCH_COUNT_MASK
	add AI_SWITCH_STEP
	cp AI_SWITCH_COUNT_MAX
	jr c, .gotSwitchCount
	ld a, AI_SWITCH_COUNT_MAX
.gotSwitchCount
	ld [hl], a
	xor a
	ld [wFirstMonsNotOutYet], a

	ld a, [wLinkState]
	cp LINK_STATE_BATTLING
	ret z
	scf
	ret

AIBattleWithdrawText:
	text_far _AIBattleWithdrawText
	text_end

IF AI_TRAINER_ITEMS
AIUseFullHeal:
	call AIPlayRestoringSFX
	call AICureStatus
	ld a, FULL_HEAL
	jp AIPrintItemUse

AICureStatus:
; cures the status of enemy's active pokemon
	ld a, [wEnemyMonPartyPos]
	ld hl, wEnemyMon1Status
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	; Shin Red import Phase 5: undo the burn/paralysis stat penalty before
	; wEnemyMonStatus is cleared below, mirroring the item_effects.asm fixes.
	; bc (just consumed by AddNTimes) is dead here.
	push hl
	farcall UndoBurnParStatsForEnemy
	pop hl
	xor a
	ld [hl], a ; clear status in enemy team roster
	ld [wEnemyMonStatus], a ; clear status of active enemy
	ld [wEnemyToxicCounter], a
	ld hl, wEnemyBattleStatus3
	res BADLY_POISONED, [hl]
	; Shin Red import Phase 13.4: the cured status stayed on the enemy HUD.
	farcall DrawEnemyHUDAndHPBar
	ret

; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;AIUseXAccuracy: ; unreferenced
;	call AIPlayRestoringSFX
;	ld hl, wEnemyBattleStatus2
;	set USING_X_ACCURACY, [hl]
;	ld a, X_ACCURACY
;	jp AIPrintItemUse

AIUseGuardSpec:
	call AIPlayRestoringSFX
	ld hl, wEnemyBattleStatus2
	set PROTECTED_BY_MIST, [hl]
	ld a, GUARD_SPEC
	jp AIPrintItemUse

; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;AIUseDireHit: ; unreferenced
;	call AIPlayRestoringSFX
;	ld hl, wEnemyBattleStatus2
;	set GETTING_PUMPED, [hl]
;	ld a, DIRE_HIT
;	jp AIPrintItemUse
ENDC ; AI_TRAINER_ITEMS

AICheckIfHPBelowFraction:
; return carry if enemy trainer's current HP is below 1 / a of the maximum
	ldh [hDivisor], a
	ld hl, wEnemyMonMaxHP
	ld a, [hli]
	ldh [hDividend], a
	ld a, [hl]
	ldh [hDividend + 1], a
	ld b, 2
	call Divide
	ldh a, [hQuotient + 3]
	ld c, a
	ldh a, [hQuotient + 2]
	ld b, a
	ld hl, wEnemyMonHP + 1
	ld a, [hld]
	ld e, a
	ld a, [hl]
	ld d, a
	ld a, d
	sub b
	ret nz
	ld a, e
	sub c
	ret

IF AI_TRAINER_ITEMS
AIUseXAttack:
	ld b, ATTACK_UP1_EFFECT
	ld a, X_ATTACK
	jr AIIncreaseStat

AIUseXDefend:
	ld b, DEFENSE_UP1_EFFECT
	ld a, X_DEFEND
	jr AIIncreaseStat

AIUseXSpeed:
	ld b, SPEED_UP1_EFFECT
	ld a, X_SPEED
	jr AIIncreaseStat

; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;AIUseXSpecial:
;	ld b, SPECIAL_UP1_EFFECT
;	ld a, X_SPECIAL
	; fallthrough

AIIncreaseStat:
; AI Overhaul Phase 6, two additions layered onto the vanilla body below:
;
; 1. IDEMPOTENCE (every tier - a bugfix, not a strategic upgrade): don't
;    waste the item-use message and wAICount on a stat already at the Gen 1
;    cap ($D/13). StatModifierUpEffect (effects.asm) already refuses the
;    boost at cap and prints "Nothing happened", but only AFTER
;    AIPrintItemUse_ has announced the item and DecrementAICount has spent a
;    use - this check runs first and skips both. b (the +1 effect id -
;    ATTACK_UP1_EFFECT etc, the only kind the four X-items ever pass) maps
;    directly onto wEnemyMonStatMods' byte order (Attack/Defense/Speed/
;    Special), the same mapping StatModifierUpEffect itself uses.
;
; 2. KO-SIMULATOR GATE (T2+ only, via wAITier - already resolved by
;    TrainerAI's own farcall to AIGetTier before dispatch, so no second
;    farcall here): don't set up a stat when the player can KO this turn
;    anyway. AIPlayerWouldKO (ai_threat.asm, same bank $0E, plain call) is
;    exactly the Phase 3 predicate for this. T0/T1 skip straight to the
;    vanilla body once the idempotence check passes.
;
; Layered ON TOP of each class handler's own flat percentage roll rather
; than replacing it: touching six independently hand-tuned handlers
; (BlackbeltAI/CooltrainerMAI/KogaAI/BrunoAI/MistyAI/LtSurgeAI), several with
; their own documented history, is a materially larger and riskier change
; than one shared gate both paths funnel through, for the same practical
; effect - a losing T2+ trainer stops wasting a turn setting up when it is
; about to be OHKO'd anyway.
	push af ; item id, needed at .proceed
	push bc ; effect id (b) + scratch (c), needed throughout
	ld a, b
	sub ATTACK_UP1_EFFECT
	ld c, a
	ld b, 0
	ld hl, wEnemyMonStatMods
	add hl, bc
	ld a, [hl]
	cp $d
	jr z, .maxedOut ; af and bc both still pushed here
	pop bc
	ld a, [wAITier]
	and a
	jr z, .proceed ; unresolved: behave as before
	dec a
	cp AI_TIER_SKILLED
	jr c, .proceed ; T0/T1: vanilla, no KO check
	push bc
	call AIPlayerWouldKO
	pop bc
	jr c, .wouldDie ; af still pushed here, bc already popped
.proceed
	pop af
	ld [wAIItem], a
	push bc
	call AIPrintItemUse_
	pop bc
	ld hl, wEnemyMoveEffect
	ld a, [hld]
	push af
	ld a, [hl]
	push af
	push hl
	ld a, XSTATITEM_DUPLICATE_ANIM
	ld [hli], a
	ld [hl], b
	callfar StatModifierUpEffect
	pop hl
	pop af
	ld [hli], a
	pop af
	ld [hl], a
	jp DecrementAICount
.maxedOut
	pop bc
.wouldDie
	pop af
	and a ; carry clear: no item used
	ret

AIPrintItemUse:
	ld [wAIItem], a
	call AIPrintItemUse_
	jp DecrementAICount

AIPrintItemUse_:
; print "x used [wAIItem] on z!"
	ld a, [wAIItem]
	ld [wNamedObjectIndex], a
	call GetItemName
	ld hl, AIBattleUseItemText
	jp PrintText

AIBattleUseItemText:
	text_far _AIBattleUseItemText
	text_end
ENDC ; AI_TRAINER_ITEMS
