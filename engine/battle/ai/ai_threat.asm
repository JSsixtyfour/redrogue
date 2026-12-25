; AI_THREAT layer (AI_OVERHAUL_PLAN.md Phase 3 Step 2): rank 2 of the priority
; cascade, "do not die for free". T3 only.
;
; INCLUDEd into "Battle Engine 7" (bank $0E) alongside every other AILayer*.
; The player-side damage simulation it depends on lives in bank $0F for the
; register-contract reason documented on AIEstimateDamage; this layer reaches it
; with one farcall per PLAYER move, not once per enemy move.
;
; WHAT IT DOES, AND WHY THIS ORDERING:
; the layer is silent unless the simulator says the player can KO the enemy's
; active mon this turn. Once that is true:
;
;   1. Taking the enemy's OWN kill is already handled - AI_DAMAGE (bit 5) runs
;      BEFORE this layer (bit 6) and has already applied AI_KILL to any lethal
;      move. Rank 1 outranks rank 2 by construction, so this layer deliberately
;      does NOT re-score ordinary kills; doing so would double-count.
;   2. A PRIORITY kill is the exception, and is the whole reason this layer
;      cares about Quick Attack: if raw speed says the enemy loses the race but
;      Quick Attack still kills, that converts a loss into a win, and no
;      speed-blind layer can see it. Encouraged on top of AI_DAMAGE's AI_KILL.
;   3. Investment moves are discouraged hard - a boost, screen or Substitute
;      pays off NEXT turn, and there may not be one.
;   4. A heal that still leaves the enemy dead is discouraged just as hard. This
;      is the ONLY healing case this layer touches; see the note below.
;   5. A disabling status is encouraged only if the enemy ACTS FIRST with it,
;      because only then does it resolve before the player's lethal move.
;   6. If the enemy acts second, the turn is lost on a max roll - so an OHKO
;      attempt gets a nudge, variance being the only line that still wins.
;
; "ACTS FIRST" IS NOT "IS FASTER". Gen 1 hardcodes Quick Attack (moves first)
; and Counter (moves last) in MainInBattleLoop, so raw Speed is only the
; fallback. Every branch below that depends on move order therefore asks
; AIEnemyActsFirstWith, which is per-move, rather than the cached raw-speed
; answer - the cached value is used ONLY to decide whether Quick Attack's
; priority is buying anything.
;
; HEALING - NARROWED, after a correction. An earlier revision of this layer left
; healing alone entirely, reasoning that a mon about to be KO'd is usually at low
; HP, which is exactly when AISmart_Heal correctly encourages a heal. That is
; still true, and blanket suppression would still be wrong. But it missed the
; case the plan actually meant: a heal that does NOT outrun the incoming damage
; leaves the enemy dead anyway, having spent its last turn doing nothing. That
; case is precisely computable - Recover and Softboiled restore half of max HP,
; Rest restores all of it (engine/battle/move_effects/heal.asm) - so it is
; suppressed here and nothing else about healing is touched.

AILayerThreat:
	call AIPlayerWouldKO
	ret nc ; the player cannot kill us this turn - this layer has no opinion

; Cache the RAW SPEED answer once. Used only as the gate on Quick Attack's
; priority being worth anything; per-move order comes from AIEnemyActsFirstWith.
	call AIEnemyIsFaster
	ld a, 0
	jr nc, .storeSpeed
	inc a
.storeSpeed
	ld [wBuffer + AI_BUF_THREATFAST], a

	ld hl, wBuffer - 1 ; temp move selection array (-1 byte offset)
	ld de, wEnemyMonMoves
	ld b, NUM_MOVES + 1
.nextMove
	dec b
	ret z ; processed all 4 moves
	inc hl
	ld a, [de]
	and a
	ret z ; no more moves in move set
	inc de
	push hl ; STACK: [hl=scorePtr]
	push de ; STACK: [de=movelistPtr, hl=scorePtr]
	push bc ; STACK: [bc=loopCounter, de=movelistPtr, hl=scorePtr]
	call ReadMove

	call AIIsInvestmentMove
	jr c, .discourageHeavy

; Quick Attack: only interesting when raw speed says we would otherwise lose the
; race. If we are already faster, priority buys nothing and its 40 base power is
; simply a weak move, so leave it to AI_DAMAGE.
	ld a, [wEnemyMoveNum]
	cp QUICK_ATTACK
	jr nz, .checkHeal
	ld a, [wBuffer + AI_BUF_THREATFAST]
	and a
	jr nz, .checkHeal ; already faster - nothing to rescue
	call AIEstimateEnemyDamage ; AI_DAMAGE's estimate belongs to whichever move
	                           ; it scored last; the cache makes this free
	call AIAdjustEnemyDamageForPossibleDelivery
	call AIMoveWouldKO
	jr nc, .noChange
	ld a, AI_STRONG
	scf
	jr .apply

.checkHeal
	ld a, [wEnemyMoveEffect]
	cp HEAL_EFFECT
	jr nz, .checkStatus
	call AIHealWouldStillDie
	jr nc, .noChange ; the heal genuinely saves us - leave AISmart_Heal's
	                 ; encouragement alone
	jr .discourageHeavy

.checkStatus
	call AIIsDisablingStatus
	jr nc, .checkGamble
	call AIEnemyActsFirstWith
	jr nc, .noChange ; we act second: the status never resolves, so it is no out
	ld a, AI_STRONG
	scf
	jr .apply

.checkGamble
	ld a, [wEnemyMoveEffect]
	cp OHKO_EFFECT
	jr nz, .noChange
	call AIEnemyActsFirstWith
	jr c, .noChange ; acting first, an ordinary attack beats a 30% gamble
	ld a, AI_NUDGE
	scf
	jr .apply

.discourageHeavy
	ld a, AI_HEAVY
	and a ; carry CLEAR = discourage (and a always clears carry)
	jr .apply

.noChange
	xor a ; also clears carry; .apply's zero test sends it straight on

.apply
; a = magnitude (0 for "leave alone"), carry = direction. The three pops below
; touch neither a nor the flags (POP rr for BC/DE/HL preserves both - only
; POP AF does not), so both survive the unwind. Branch on CARRY FIRST: any
; `and`/`or`/`cp` used to test a for zero would clear it. Getting that order
; wrong was the original bug in ai_smart.asm's dispatcher.
	pop bc
	pop de
	pop hl
	jr c, .encourage
	and a
	jr z, .nextMove
	call AIDiscourage
	jr .nextMove
.encourage
	and a
	jr z, .nextMove
	call AIEncourage
	jr .nextMove

; ---------------------------------------------------------------------------
; Carry SET if ANY move the AI believes the player has would KO the enemy's
; active mon this turn. Short-circuits on the first lethal move found.
;
; Reads the player's moveset through AIGetPlayerMoveN, the accessor seam, NOT
; through wBattleMonMoves directly - this is the single most important consumer
; of that seam, because "which moves does the opponent have" is exactly the
; information Phase 7's fair-play tiers withhold. When that lands, a fair-play
; trainer will reason here only about moves it has actually been shown, with no
; edit to this routine.
;
; It borrows the live wPlayerMove* block, because GetDamageVarsForPlayerAttack
; reads the move's power and type from there and nowhere else. The real contents
; are stashed in wBuffer for the duration and put back on every exit path.
; GetCurrentMove does reload that block from wPlayerSelectedMove before the move
; actually executes, so this is belt-and-braces - but proving non-destructiveness
; is cheaper than proving nothing else reads it in between.
; Clobbers af, bc, de, hl (only af on a cache hit).
;
; ONE-DECISION CACHE (2026-09-29, AI review option 3): every input - both
; sides' HP, stats, stages, Substitute, and the believed player moveset - is
; fixed for the length of one decision, yet a T3 move selection asked this up to
; three times (THREAT, RISKY, plan checks) at ~20-30k cycles each (measured).
; wAIPlayerKOCache is cleared at the start of AIEnemyTrainerChooseMoves (or by
; the turn plan when no move choice ran), and the turn plan (ai_turn_plan.asm)
; reads it right after. With trainer items on, TrainerAI, after the player's
; menu, keeps it if nothing it was computed from has changed, or re-derives it
; from wAIPlayerKOMaxDamage when only our HP has (AIRevalidateDecisionCaches),
; else clears it. A caller outside those decisions must clear it first
; (AIClearDecisionCaches).
AIPlayerWouldKO::
	ld a, [wAIPlayerKOCache]
	and a
	jr z, .compute
	dec a ; AI_KO_CACHE_NO -> 0, AI_KO_CACHE_YES -> 1
	rra ; carry = cached answer
	ret
.compute
	ld a, [wEnemyMonHP]
	ld [wBuffer + AI_BUF_EFFHP], a
	ld a, [wEnemyMonHP + 1]
	ld [wBuffer + AI_BUF_EFFHP + 1], a
; A sleeping or frozen player mon cannot attack this turn, not even on the turn it
; wakes (CheckPlayerStatusConditions), so nothing KOs us (AI_BACKLOG B34, 2026-12-25;
; a full HP Nidoking fled a frozen Alakazam). Put the bar out of reach instead of
; skipping the scan: its largest hit is still wanted by the two-turn questions.
; The Hyper Beam recharge turn is the same, and has no menu to switch out in.
	ld a, [wBattleMonStatus]
	and SLP_MASK | (1 << FRZ)
	jr nz, .helpless
	ld a, [wPlayerBattleStatus2]
	bit NEEDS_TO_RECHARGE, a
	jr z, .scan
.helpless
	ld a, $ff
	ld [wBuffer + AI_BUF_EFFHP], a
	ld [wBuffer + AI_BUF_EFFHP + 1], a
.scan
	call _AIScanPlayerMovesForKO ; de = largest delivery seen (Super Fang excluded)
	ld a, AI_KO_CACHE_NO
	jr nc, .store
	set AI_KO_MAX_PARTIAL_BIT, d ; stopped at the KO: later slots unscanned
	ld a, AI_KO_CACHE_YES
.store
	ld [wAIPlayerKOCache], a
	ld b, a
	set AI_KO_MAX_VALID_BIT, d
	ld hl, wAIPlayerKOMaxDamage
	ld [hl], d
	inc hl
	ld [hl], e ; for AIRevalidateDecisionCaches (ai_predicates.asm)
	ld a, b
	dec a
	rra ; carry = the answer just computed
	ret

; Carry SET if the player's best move STILL kills the enemy after the heal move
; currently loaded in the wEnemyMove* block resolves - i.e. the heal is a wasted
; turn. Same scan as AIPlayerWouldKO, run against the post-heal HP total.
;
; Heal amounts are engine facts, not guesses: Rest restores the full max HP,
; while Recover and Softboiled restore half of it (the `srl b / rr c` in
; HealEffect_). Anything that overflows or exceeds max HP clamps to max HP.
; Clobbers af, bc, de, hl.
AIHealWouldStillDie::
	ld a, [wEnemyMonMaxHP]
	ld h, a
	ld a, [wEnemyMonMaxHP + 1]
	ld l, a ; hl = max HP, preserved across everything below
	ld a, [wEnemyMoveNum]
	cp REST
	jr z, .storeMax ; Rest goes to full, so post-heal HP is simply max HP
	ld d, h
	ld e, l
	srl d
	rr e ; de = maxHP / 2, the Recover/Softboiled amount
	ld a, [wEnemyMonHP]
	ld b, a
	ld a, [wEnemyMonHP + 1]
	ld c, a ; bc = current HP
	ld a, e
	add c
	ld e, a
	ld a, d
	adc b
	ld d, a ; de = current + heal
	jr c, .storeMax ; overflowed 16 bits, so certainly at or past max
	ld a, l
	sub e
	ld a, h
	sbc d
	jr c, .storeMax ; max HP < de, so the heal caps out
	ld a, d
	ld [wBuffer + AI_BUF_EFFHP], a
	ld a, e
	ld [wBuffer + AI_BUF_EFFHP + 1], a
	jp _AIScanPlayerMovesForKO
.storeMax
	ld a, h
	ld [wBuffer + AI_BUF_EFFHP], a
	ld a, l
	ld [wBuffer + AI_BUF_EFFHP + 1], a
	jp _AIScanPlayerMovesForKO

; Checkpoint D item-payoff gate. INPUT: a = fixed item heal amount, or 0 for
; Full Restore's full-HP heal. Carry SET when a T2/T3 trainer would still be
; KO'd after that heal; T0/T1 preserve vanilla item behavior and return clear.
; Uses the same visible-moveset and maximum-damage contract as AIHealWouldStillDie.
; Clobbers af, bc, de, hl. Assembled only with AI_TRAINER_ITEMS on, like the
; item routines that call it (trainer_ai.asm).
IF AI_TRAINER_ITEMS
AIItemHealWouldStillDie::
	ld b, a
	ld a, [wAITier]
	and a
	jr z, .worthwhile
	dec a
	cp AI_TIER_SKILLED
	jr c, .worthwhile
	ld a, [wEnemyMonMaxHP]
	ld h, a
	ld a, [wEnemyMonMaxHP + 1]
	ld l, a ; hl = max HP
	ld a, b
	and a
	jr z, .storeMax
	ld d, 0
	ld e, a
	ld a, [wEnemyMonHP]
	ld b, a
	ld a, [wEnemyMonHP + 1]
	ld c, a
	ld a, e
	add c
	ld e, a
	ld a, d
	adc b
	ld d, a
	jr c, .storeMax
	ld a, l
	sub e
	ld a, h
	sbc d
	jr c, .storeMax
	ld a, d
	ld [wBuffer + AI_BUF_EFFHP], a
	ld a, e
	ld [wBuffer + AI_BUF_EFFHP + 1], a
	jp _AIScanPlayerMovesForKO
.storeMax
	ld a, h
	ld [wBuffer + AI_BUF_EFFHP], a
	ld a, l
	ld [wBuffer + AI_BUF_EFFHP + 1], a
	jp _AIScanPlayerMovesForKO
.worthwhile
	and a
	ret
ENDC ; AI_TRAINER_ITEMS

; B4 switch-in survival (AI_BACKLOG, 2026-09-29). Farcall target from
; AIReplacementIsBetter ($2C), NO register inputs: the reserve is the slot in
; wBuffer + AI_BUF_BESTPARTYSLOT that the ranking just chose. OUTPUT: e = 1 if
; it would survive every believed player move at its current HP, e = 0 if one
; would KO it. Stages the reserve's HP, types, Defense and Special into
; wEnemyMon, with our Substitute and screens OFF (they do not follow a switch),
; runs the UNCACHED scan (wAIPlayerKOCache must keep describing the active mon),
; then restores every borrowed byte. Clobbers af, bc, d, hl.
; AI review CP2 (2026-11-12): also stages the reserve's species, catch-rate byte
; (its form bits), DVs and level, and clears TRANSFORMED. A crit-certain player
; move is estimated through the engine's crit path, whose GetEnemyMonStat rebuilds
; the defending stat from exactly those, and would otherwise use the ACTIVE mon's.
AIBestReserveSurvivesThreat::
	xor a
; a = 0: test against the reserve's HP; a = 1: against HALF of it (B5,
; AIBestReserveKeepsHalf). Carried on the stack under the eight saved words and
; read back with `ld hl, sp + 17` - keep that offset in step with the pushes.
_AIBestReserveThreatScan:
	push af
	ld hl, wEnemyMonHP
	ld a, [hli]
	ld d, a
	ld e, [hl]
	push de
	ld a, [wEnemyMonType1]
	ld d, a
	ld a, [wEnemyMonType2]
	ld e, a
	push de
	ld hl, wEnemyMonDefense
	ld a, [hli]
	ld d, a
	ld e, [hl]
	push de
	ld hl, wEnemyMonSpecial
	ld a, [hli]
	ld d, a
	ld e, [hl]
	push de
	ld a, [wEnemyBattleStatus2]
	ld d, a
	ld a, [wEnemyBattleStatus3]
	ld e, a
	push de
	ld a, [wEnemyMonSpecies]
	ld d, a
	ld a, [wEnemyMonCatchRate]
	ld e, a
	push de
	ASSERT wEnemyMonLevel == wEnemyMonDVs + 2
	ld hl, wEnemyMonDVs
	ld a, [hli]
	ld d, a
	ld a, [hli]
	ld e, a
	push de
	ld a, [hl] ; level
	push af

	ld a, [wBuffer + AI_BUF_BESTPARTYSLOT]
	ld hl, wEnemyMon1
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes ; hl = the reserve's party struct
	push hl
	ld a, [hl]
	ld [wEnemyMonSpecies], a
	inc hl ; HP
	ld a, [hli]
	ld [wEnemyMonHP], a
	ld [wBuffer + AI_BUF_EFFHP], a
	ld a, [hli]
	ld [wEnemyMonHP + 1], a
	ld [wBuffer + AI_BUF_EFFHP + 1], a
	inc hl ; BoxLevel
	inc hl ; Status
	ld a, [hli]
	ld [wEnemyMonType1], a
	ld a, [hli]
	ld [wEnemyMonType2], a
	ASSERT wEnemyMon1CatchRate == wEnemyMon1Type2 + 1
	ld a, [hl]
	ld [wEnemyMonCatchRate], a
	pop hl
	push hl
	ld bc, wEnemyMon1DVs - wEnemyMon1
	add hl, bc
	ld a, [hli]
	ld [wEnemyMonDVs], a
	ld a, [hl]
	ld [wEnemyMonDVs + 1], a
	ld bc, wEnemyMon1Level - (wEnemyMon1DVs + 1)
	add hl, bc
	ld a, [hl]
	ld [wEnemyMonLevel], a
	pop hl
	push hl
	ld bc, wEnemyMon1Defense - wEnemyMon1
	add hl, bc
	ld a, [hli]
	ld [wEnemyMonDefense], a
	ld a, [hl]
	ld [wEnemyMonDefense + 1], a
	pop hl
	ld bc, wEnemyMon1Special - wEnemyMon1
	add hl, bc
	ld a, [hli]
	ld [wEnemyMonSpecial], a
	ld a, [hl]
	ld [wEnemyMonSpecial + 1], a
	ld hl, wEnemyBattleStatus2
	res HAS_SUBSTITUTE_UP, [hl]
	ld hl, wEnemyBattleStatus3
	res HAS_REFLECT_UP, [hl]
	res HAS_LIGHT_SCREEN_UP, [hl]
	res TRANSFORMED, [hl] ; GetEnemyMonStat would read the active mon's copied stats
	ld hl, sp + 17 ; the entry flag's a, above the eight saved words
	ld a, [hl]
	and a
	jr z, .fullHP
	ld hl, wBuffer + AI_BUF_EFFHP
	srl [hl]
	inc hl
	rr [hl] ; the scan's bar is now half the reserve's HP
.fullHP

	call _AIScanPlayerMovesForKO ; carry = some believed move KOs the reserve
IF DEF(STADIUM_SWITCH)
; E2b test build only: AIStadiumSwitch needs the reserve's T (the hit it takes).
; The scan has restored the move block it saved at AI_BUF_MOVESAVE, so those
; bytes are dead until the next scan. `ld` keeps the scan's carry.
	ld a, d
	ld [wBuffer + AI_BUF_MOVESAVE], a
	ld a, e
	ld [wBuffer + AI_BUF_MOVESAVE + 1], a
ENDC
; B5's half question from the same scan (Codex review 2026-10-22: it used to
; rescan, ~43k cycles): a full scan that found no KO leaves de = the largest
; delivery, so the reserve keeps more than half iff de < HP / 2, the comparison
; the half scan makes per move. Super Fang is left out of de, but it takes
; max(1, floor(HP / 2)), which always meets the half bar, so a scan that met one
; is a NO without rescanning (measured 2026-11-21: same verdict as the rescan on
; every board, 7-15 rescans saved). (In the rescan's own mode HP is already
; halved and what is stored here is not read.)
	ld a, AI_RESERVE_HALF_NO
	jr c, .storeHalf ; KO'd, and the scan stopped early: never asked
	inc b
	dec b
	jr nz, .storeHalf ; a Super Fang was scanned: takes half
; B5 v2 (2026-11-12): a reserve SLOWER than the player takes the entry hit and
; then next turn's before it acts, so it must survive two hits with room for a
; crit: keep 3de < HP. Measured on 250 autoplay seeds: 18% of slower reserves
; that "kept half" fainted before acting, against 2% of faster ones, which keep
; the half test (they act right after the entry hit).
	push de
	call .reserveIsFaster
	pop de
	jr c, .halfTest
	ld hl, wBuffer + AI_BUF_EFFHP
	ld a, [hli]
	ld b, a
	ld c, [hl] ; bc = HP
	ld h, d
	ld l, e
	add hl, hl
	add hl, de ; 3de: at most 3 x $1383, no overflow
	ld a, l
	sub c
	ld a, h
	sbc b ; carry iff 3de < HP
	jr .gotHalf
.halfTest
	ld hl, wBuffer + AI_BUF_EFFHP
	ld a, [hli]
	ld b, a
	ld c, [hl]
	srl b
	rr c ; bc = HP / 2, as the half scan rounds it
	ld a, e
	sub c
	ld a, d
	sbc b ; carry iff de < HP / 2
.gotHalf
	ld a, AI_RESERVE_HALF_NO
	adc 0 ; AI_RESERVE_HALF_KEEPS on carry
	ASSERT AI_RESERVE_HALF_KEEPS == AI_RESERVE_HALF_NO + 1
	and a ; carry clear: it survives
.storeHalf
	ld [wBuffer + AI_BUF_RESERVEHALF], a
	ld e, 1
	jr nc, .restore
	dec e
.restore ; e survives every pop below (they load hl and a only)
	pop af
	ld [wEnemyMonLevel], a
	pop hl
	ld a, h
	ld [wEnemyMonDVs], a
	ld a, l
	ld [wEnemyMonDVs + 1], a
	pop hl
	ld a, h
	ld [wEnemyMonSpecies], a
	ld a, l
	ld [wEnemyMonCatchRate], a
	pop hl
	ld a, h
	ld [wEnemyBattleStatus2], a
	ld a, l
	ld [wEnemyBattleStatus3], a
	pop hl
	ld a, h
	ld [wEnemyMonSpecial], a
	ld a, l
	ld [wEnemyMonSpecial + 1], a
	pop hl
	ld a, h
	ld [wEnemyMonDefense], a
	ld a, l
	ld [wEnemyMonDefense + 1], a
	pop hl
	ld a, h
	ld [wEnemyMonType1], a
	ld a, l
	ld [wEnemyMonType2], a
	pop hl
	ld a, h
	ld [wEnemyMonHP], a
	ld a, l
	ld [wEnemyMonHP + 1], a
	pop af ; the entry flag; e survives
	ret

; Carry SET if the ranked reserve (wBuffer + AI_BUF_BESTPARTYSLOT) is strictly
; faster than the player's active mon: the Speed it will have once sent out
; against the live wBattleMonSpeed. A tie counts as slower. Clobbers af, bc, de, hl.
; AI review CP1 (2026-11-12): send-out quarters a paralysed mon's Speed (minimum
; 1) after copying its party stats (ApplyBurnAndParalysisPenaltiesToEnemy), so
; the raw party Speed let a paralysed reserve pass as faster.
_AIBestReserveThreatScan.reserveIsFaster:
	ld a, [wBuffer + AI_BUF_BESTPARTYSLOT]
	ld hl, wEnemyMon1Status
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [hl]
	push af ; the reserve's status
	ld bc, wEnemyMon1Speed - wEnemyMon1Status
	add hl, bc
	ld a, [hli]
	ld d, a
	ld e, [hl] ; de = the reserve's party Speed
	pop af
	and 1 << PAR
	jr z, .gotSpeed
	srl d
	rr e
	srl d
	rr e ; quartered, as QuarterSpeedDueToParalysis does
	ld a, d
	or e
	jr nz, .gotSpeed
	inc e ; minimum 1
.gotSpeed
	ld hl, wBattleMonSpeed
	ld a, [hli]
	ld b, a
	ld c, [hl] ; bc = the player's
	ld a, c
	sub e
	ld a, b
	sbc d ; carry iff player < reserve
	ret

; e = 1 if the best-ranked reserve would keep MORE than half its current HP
; through every believed player move, e = 0 if one would take half or more.
; Same staging and contract as AIBestReserveSurvivesThreat. Clobbers af, bc, d, hl.
; No ROM caller since the Super Fang fallback went (2026-11-21): the B4 scan
; derives this answer. Kept as the reference the PyBoy tests pin that derivation
; to (test_ai_switching.py, half_answers).
AIBestReserveKeepsHalf:
	ld a, 1
	jp _AIBestReserveThreatScan

; B5 team preservation (AI_BACKLOG, 2026-09-30). Farcall target from
; AIShouldSwitch ($2C), asked only once the KO-threat trigger has found a
; better reserve that survives (so wBuffer + AI_BUF_BESTPARTYSLOT is it).
; Carry SET = SACRIFICE: stay in and let the active mon fall, because a
; replacement sent in after a faint enters without taking a hit, while one
; switched in now takes the player's attack. Two cases make that the better
; trade:
;   - the active mon is below a quarter HP: little is kept by saving it;
;   - the reserve would lose half or more of its HP to the hit, i.e. the
;     switch spends most of the mon that is meant to answer the threat.
; The reserve test uses the scan's POSSIBLE delivery (max roll, max hits), so
; it leans toward the sacrifice. No register inputs; clobbers af, bc, de, hl.
AISacrificeBeatsSwitch::
	ld hl, wEnemyMonHP
	ld a, [hli]
	ld d, a
	ld e, [hl]
	sla e
	rl d
	sla e
	rl d ; de = HP * 4 (HP <= 999, so no overflow)
	ld hl, wEnemyMonMaxHP + 1
	ld a, e
	sub [hl]
	dec hl
	ld a, d
	sbc [hl] ; carry iff HP * 4 < MaxHP
	ret c ; below a quarter: sacrifice
	ld a, [wBuffer + AI_BUF_RESERVEHALF] ; from the B4 scan just before:
	cp AI_RESERVE_HALF_KEEPS ; carry iff NO: the hit would take half or more
	ret

; Shared scan. Compares every believed player move against whatever HP total
; sits in wBuffer + AI_BUF_EFFHP, which is what lets the "would I survive if I
; healed" question reuse this wholesale instead of needing a max-damage value.
; Also returns de = the largest delivered damage it saw, Super Fang excluded
; (half of OUR current HP, so not HP-independent); with carry set that is only a
; lower bound, since the scan stops at the first KO. Only AIPlayerWouldKO and
; the reserve scan read it. b = nonzero if a Super Fang was scanned (so de does
; not cover every move). The running maximum and that flag live on the stack
; across the loop.
_AIScanPlayerMovesForKO:
	ld hl, wPlayerMoveNum
	ld de, wBuffer + AI_BUF_MOVESAVE
	ld bc, MOVE_LENGTH
	call CopyData
	xor a
	ld [wBuffer + AI_BUF_SCANSLOT], a
	ld h, a
	ld l, a
	push hl ; h: a Super Fang was scanned (returned in b)
	push hl ; running maximum
.nextSlot
	ld a, [wBuffer + AI_BUF_SCANSLOT]
	cp NUM_MOVES
	jr nc, .noKO
	call AIGetPlayerThreatMoveN ; plain same-bank call: this accessor takes its
	                      ; argument in a, which could not survive a farcall
	and a
	jr z, .emptySlot ; unrevealed (Phase 7 fair play) or a real gap - either
	                 ; way, KEEP SCANNING. Before Phase 7 the real moveset was
	                 ; always packed (first zero = end of list, safe to stop),
	                 ; but AIGetPlayerMoveN can now return a sparse revealed set:
	                 ; the player can reveal slot 2 before
	                 ; slot 0. Stopping at the first zero would silently skip
	                 ; every already-revealed move behind an unrevealed one.
	call AIReadMoveIntoPlayerBlock
	farcall AIEstimatePlayerMoveDamage ; -> wAIDamageEstimate
	call AIAdjustPlayerDamageForPossibleDelivery
	ld a, [wPlayerMoveEffect]
	cp SUPER_FANG_EFFECT
	jr z, .superFang
	pop hl
	ld a, [wAIDamageEstimate + 1]
	sub l
	ld a, [wAIDamageEstimate]
	sbc h ; carry iff this move < the maximum so far
	jr c, .keepMax
	ld a, [wAIDamageEstimate]
	ld h, a
	ld a, [wAIDamageEstimate + 1]
	ld l, a
.keepMax
	push hl
	jr .maxDone
.superFang
	pop hl
	pop de
	ld d, 1
	push de
	push hl
.maxDone
	call AIDamageWouldKOEnemy
	jr c, .yesKO
.emptySlot
	ld hl, wBuffer + AI_BUF_SCANSLOT
	inc [hl]
	jr .nextSlot
.yesKO
	call .restorePlayerMove
	pop de
	pop bc
	scf
	ret
.noKO
	call .restorePlayerMove
	pop de
	pop bc
	and a ; clear carry
	ret
.restorePlayerMove
	ld hl, wBuffer + AI_BUF_MOVESAVE
	ld de, wPlayerMoveNum
	ld bc, MOVE_LENGTH
	jp CopyData

; ReadMove's twin, targeting the PLAYER's move block instead of the enemy's.
; Same shape deliberately; see ReadMove in trainer_ai.asm. INPUT: a = move id.
AIReadMoveIntoPlayerBlock:
	push hl
	push de
	push bc
	ld de, wPlayerMoveNum
	ASSERT BANK(ReadMoveIntoDE) == BANK(@) ; plain jp: must stay co-located
	jp ReadMoveIntoDE    ; pops bc/de/hl and returns for us

; Carry SET if the loaded enemy move is an "investment": it spends this turn to
; be better on a later one. Two contiguous stat-raising bands plus the four
; standalone setup moves.
; Clobbers af.
AIIsInvestmentMove:
	ld a, [wEnemyMoveEffect]
	cp ATTACK_UP1_EFFECT
	jr c, .checkSingles ; below the +1 band
	cp PAY_DAY_EFFECT
	jr c, .yes ; inside ATTACK_UP1..EVASION_UP1
	cp ATTACK_UP2_EFFECT
	jr c, .checkSingles ; between the bands
	cp HEAL_EFFECT
	jr c, .yes ; inside ATTACK_UP2..EVASION_UP2
.checkSingles
	cp FOCUS_ENERGY_EFFECT
	jr z, .yes
	cp LIGHT_SCREEN_EFFECT
	jr z, .yes
	cp REFLECT_EFFECT
	jr z, .yes
	cp SUBSTITUTE_EFFECT
	jr z, .yes
	and a ; clear carry
	ret
.yes
	scf
	ret

; Carry SET if the loaded enemy move's whole point is to stop the target acting.
; Only the guaranteed-application effects qualify: the side-effect versions
; (Body Slam's paralysis, Ice Beam's freeze) are a chance riding on an attack,
; and AI_DAMAGE already scores those on their damage.
;
; Paralysis qualifies only when the enemy has no real hit (2026-11-21): no move
; it can use THIS turn expected to take 40% of the player's current HP. Sleep
; stops the player's lethal move; paralysis stops it a quarter of the time, so
; spending a last turn on it is only right when attacking would barely matter.
; Measured: Electabuzz at 20/86 HP, Octillery able to KO it, chose Thunder Wave
; over a ThunderPunch worth ~55 of Octillery's 72 HP on this layer's push.
; AIImmediateHitUnder40Pct (ai_para_hit.asm, out of the full $0E/$0F) reads
; AI_DAMAGE's per-slot hits, where a two-turn move lands 0, plus a blast the
; trade policy allows. It used to read the best-damage record, which ranks Solar
; Beam at half its hit: a threatened Solar Beam user (49 of 100 HP) skipped
; Thunder Wave for a move that lands nothing before the player's KO.
; Clobbers af, bc, de, hl.
AIIsDisablingStatus:
	ld a, [wEnemyMoveEffect]
	cp SLEEP_EFFECT
	jr z, .yes
	cp PARALYZE_EFFECT
	jr z, .paralyze
	and a
	ret
.paralyze
	farcall AIImmediateHitUnder40Pct ; carry = no hit worth 40%; flags survive
	ret
.yes
	scf
	ret
