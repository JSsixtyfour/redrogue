; Trainer AI overhaul constants (AI_OVERHAUL_PLAN.md).
;
; The AI is selected by a battle-count-derived SKILL TIER rather than by
; trainer class. Each tier owns a 16-bit word:
;
;   bits 0-11  scoring layers, dispatched in bit order through AIScoringPointers
;   bits 12-15 behaviour flags, never dispatched, queried with AIHasFlag
;
; Layers always run in bit order, so the bit numbering below IS the execution
; order. Cheap eliminations run first; the most decisive adjustments run last.

; --- Scoring layers (dispatched) ---
DEF AI_REDUNDANT  EQU 1 << 0 ; kill moves that would do literally nothing
DEF AI_BASIC      EQU 1 << 1 ; vanilla layer 1: status move onto a statused target
DEF AI_TYPES      EQU 1 << 2 ; vanilla layer 3: type effectiveness
DEF AI_SETUP      EQU 1 << 3 ; vanilla layer 2: prefer stat-up/setup moves
DEF AI_SMART      EQU 1 << 4 ; per-move-effect heuristics
DEF AI_DAMAGE     EQU 1 << 5 ; damage/KO simulator scoring
DEF AI_THREAT     EQU 1 << 6 ; "can the player KO me next turn" awareness
DEF AI_PLAN       EQU 1 << 7 ; adaptive multi-turn strategy plans
DEF AI_RISKY      EQU 1 << 8 ; big bonus for a predicted KO
; bits 9-11 reserved for future layers

; Number of dispatched layer slots. The dispatch loop stops here, which is what
; keeps the flag bits below from ever being called as routines.
DEF NUM_AI_LAYERS EQU 9

; --- Behaviour flags (queried, NEVER dispatched) ---
; bits 12-15 reserved for per-tier flags, queried with AIHasFlag. Bit 12 was
; AI_OMNISCIENT until 2026-09-29; moveset knowledge is now a per-class opt-in
; (AIOmniscientClasses, ai_accessors.asm), so no tier is omniscient.

; --- Trainer items -------------------------------------------------------------
; 1 = enemy trainers use items (potions, X items, Full Heal, Guard Spec) from their
; class handlers in trainer_ai.asm; 0 = never (player feedback #8, 2026-10-09).
; With 0 the class handlers keep only their switch rolls (Juggler, Cooltrainer F,
; Agatha's classes, T0/T1) and T2+ goes straight from the smart switch to no item.
; The AIUse* routines stay assembled either way (their tests call them directly).
DEF AI_TRAINER_ITEMS EQU 0

; --- Skill tiers ---
DEF AI_TIER_NOVICE    EQU 0
DEF AI_TIER_COMPETENT EQU 1
DEF AI_TIER_SKILLED   EQU 2
DEF AI_TIER_EXPERT    EQU 3
DEF AI_MAX_TIER       EQU AI_TIER_EXPERT
DEF NUM_AI_TIERS      EQU AI_MAX_TIER + 1

; Highest round index AITierByRound is defined for. round = progress / ROUND_BATTLES,
; clamped here (the Rogue scheme runs rounds 0-8; see func_enc_gen.asm).
DEF AI_MAX_ROUND EQU NUM_ROGUE_ROUNDS

; Rows in AITierByRound and entries in AITierCeiling: one per LEVELS difficulty
; setting (constants/ram_constants.asm). Derived from the enum rather than
; written as 5, so adding a difficulty becomes a compile error here instead of a
; silent off-the-end table read.
DEF NUM_AI_DIFFICULTY_ROWS EQU DIFFICULTY_VERY_HARD + 1

; BossAITierByRound's "no AI" entry: the wild-area boss keeps the wild random
; move draw (engine/battle/init_battle_variables.asm, WildBossArmAI).
DEF NO_BOSS_AI EQU $ff

; --- Score array bounds ---
; Scores live in wBuffer+0..3. Lower is better. Saturating helpers clamp to this
; range so no stack of adjustments can wrap a byte into (or past) the
; disabled-move sentinel.
DEF AI_SCORE_BASE     EQU 20  ; widened from 10 in Phase 2b (was ExtremeYellow's idea,
                              ; matches pokecrystal's baseline exactly)
DEF AI_SCORE_MIN      EQU 1
DEF AI_SCORE_MAX      EQU 79
DEF AI_SCORE_DISABLED EQU $50 ; 80: reserved sentinel for a disabled move
; Near-tie mixing (AI_T4_REGRET_PLAN E4): the move chooser's random pick also
; takes moves up to this many points worse than the best, if still encouraged
; (below AI_SCORE_BASE), never on a reliable-KO turn. Gate-measured 2026-11-19:
; 1 costs nothing within noise on two seed pools; 2 starts to cost. 0 = exact
; ties only, chosen 2026-12-23: the damage bands are wide, so a move one point
; behind is usually clearly weaker (weak plain attacks at T2: 1.2% -> 0.3%).
DEF AI_NEAR_TIE       EQU 0

; --- Scoring vocabulary (Phase 2b) ---
; Why the baseline widened from 10 to 20: with base 10 there are only 9 points
; of headroom between the baseline and AI_SCORE_MIN, so a move attracting
; several encouragements at once (super-effective, STAB, predicted KO, and a
; plan bonus) floors out at 1 and becomes indistinguishable from every other
; floored move. Base 20 doubles that headroom without touching the disabled
; sentinel at 80, so graded scoring stays meaningful once AI_SMART (and later
; the damage layer) start stacking adjustments on the same move.
;
; Use these names rather than bare numbers, so a future rescale is one edit.
; Magnitudes match pokecrystal's, which is where the base-20 scale comes from.
DEF AI_NUDGE       EQU 1  ; a mild preference
DEF AI_STRONG      EQU 2  ; a clear preference
DEF AI_VERY_STRONG EQU 3  ; a decisive preference
DEF AI_PARALYZE_FLIP EQU 4 ; paralysis that makes us act first (AISmart_Paralyze): beats a
                          ; half-HP hit with the best-damage nudge (3), ties one that
                          ; might KO (4). 5 was tested and gains nothing more
DEF AI_HEAVY       EQU 10 ; pokecrystal's AIDiscourageMove: a big penalty, but
                          ; deliberately NOT a ban - a move at base+10 still
                          ; beats one at base+20, and can still be chosen if
                          ; every alternative is worse.

; Phase 3: a move the damage simulator says KILLS this turn. Larger than
; AI_VERY_STRONG on purpose - "take the guaranteed kill" is rank 1 of the plan's
; priority cascade and must outrank every ordinary preference stacked against
; it, including AI_TYPES' nudges and AI_SMART's per-effect opinions. It is still
; below AI_HEAVY, so a move AI_REDUNDANT proved cannot work never wins on the
; strength of a KO it would not actually land.
DEF AI_KILL        EQU 5

; 2026-11-12 (after FOLLOWUPS #61): a move that MIGHT kill this turn (a possible
; KO on the max roll or max hits, or one that can miss) - one point above the
; half-HP tier (AI_STRONG), which it used to equal, so the scores can tell "might
; win now" from "a big hit". Two-turn kills stay at AI_STRONG: they land next
; turn. Below AI_KILL, so a reliable kill still outranks it.
DEF AI_KILL_POSSIBLE EQU AI_STRONG + 1

; F16 (2026-09-02): a lethal move that ALSO ACTS FIRST. When two moves both
; kill, raw damage is the wrong tiebreak - turn order is, because the bigger one
; is worthless if the player moves first and wins the exchange.
;
; The size is derived, not picked. It has to beat everything a competing
; NON-priority kill can accumulate on the same board. That budget CHANGED when
; F22 shipped, and the history is worth keeping because it is why this constant
; is 9 rather than 7:
;
;   Originally (pre-F22):  AI_KILL (5) + best-expected-damage nudge (1)
;                                      + AI_SMART's largest rider bonus (3) = 9
;   Now (post-F22):        AI_KILL (5) + best-expected-damage nudge (1)
;                                      + largest NON-rider AI_SMART bonus (1) = 7
;
; F22 removed the rider term entirely (a status rider on a move that KOs is
; worth nothing, so AI_SMART no longer pays for one), which means 8 would now
; be sufficient. 9 is RETAINED as one point of margin rather than re-churning
; the fixtures that encode it, and because the two survivors of F22's gate -
; AISmart_HyperBeam (no recharge on a KO) and AISmart_DrainHP (the drain still
; heals) - are legitimate AI_NUDGE bonuses that a lethal move genuinely can
; still carry.
;
; The case that motivated the whole constant, measured before it existed: a
; slower mon's Quick Attack scored 7 against Body Slam's 8 (kill 5 +
; best-damage 1 + that move's own paralysis rider 2), so the AI took Body Slam,
; moved second, and lost a won game. Note the FIRST attempt at this constant was
; AI_KILL + AI_STRONG (7) and still lost that board - the rider term is exactly
; what it failed to account for.
;
; Still below AI_HEAVY, and AI_PLAN_MAX_MAGNITUDE is defined against AI_KILL
; rather than against this, so the "a plan can never out-encourage a kill"
; invariant is unaffected.
DEF AI_KILL_FIRST  EQU AI_KILL + 4

; --- Optional trainer personalities (Checkpoint E) ---
; These are soft, post-layer score nudges, not skill tiers or legality rules.
; Profile 0 is deliberately neutral. Class assignments are sparse and explicit
; in AISoftPersonalityByClass, so each activation is a reviewable balance step.
DEF AI_PERSONALITY_NONE     EQU 0
DEF AI_PERSONALITY_OFFENSE  EQU 1
DEF AI_PERSONALITY_CONTROL  EQU 2
DEF AI_PERSONALITY_DEFENSIVE EQU 3
DEF NUM_AI_PERSONALITIES    EQU 4
; Ordinary-trainer random assignment (enabled 2026-10-16): each battle, a
; trainer of an AIRandomPersonalityClasses class draws one non-neutral profile,
; cached in wAIRandomPersonality (zeroed with wMiscBattleData at battle start).
; Explicit individual/class assignments still take precedence.
DEF AI_RANDOM_PERSONALITIES_ENABLED EQU 1

; Enough to saturate a score to AI_SCORE_MAX from the baseline in one step,
; for the "this move does literally nothing" case. Deliberately expressed as a
; computation, not a literal, so it stays correct if the baseline moves again.
; (Phase 2a used a hardcoded 69, which happened to remain correct across the
; 10 -> 20 widening only by luck.)
DEF AI_SATURATE    EQU AI_SCORE_MAX - AI_SCORE_BASE + 1

; --- wBuffer layout during one AI cycle (30 bytes, EXACT fit) ---
; Documented here because overrunning it silently corrupts the move scores.
;   +0  .. +3   move scores
;   +4  .. +9   saved wPlayerMove* block (Phase 3 Step 2, see below)
;   +10         scratch slot index for the player-move scan
;   +11         nonzero if the enemy outspeeds the player (AI_THREAT, cached)
;   +12 .. +13  enemy HP total the player's moves are tested against
;   +14 .. +15  best expected damage this AI_DAMAGE pass
;   +16         slot that damage belongs to
;   +17         slot currently being scored
;   +18 .. +19  AISelectSendOut best-candidate record (Phase 4)
;   +20 .. +27  per-slot move class masks (Phase 5), two bytes each
;   +28         magnitude AILayerPlan is applying this turn (+29 free)
DEF AI_BUF_SCORES     EQU 0
; +0..+3 again, OUTSIDE move selection only: the believed player attack types
; ($ff = none) that AIBuildPlayerThreatTypes writes for the switch/send-out
; ranking. Safe because the score array is dead once SelectEnemyMove has taken
; its pick, and send-out/switch decisions never run inside move selection.
DEF AI_BUF_THREATTYPES EQU 0

; wAIPlayerKOCache states (AIPlayerWouldKO's one-decision cache).
DEF AI_KO_CACHE_EMPTY EQU 0 ; not computed this decision
DEF AI_KO_CACHE_NO    EQU 1 ; computed: the believed moveset cannot KO us
DEF AI_KO_CACHE_YES   EQU 2 ; computed: it can

; AIPredictSpeedAtStage flag byte (b): bit PAR = paralysed; this bit = apply
; the player earned x1.125 Speed boost. Must not collide with PAR (6).
DEF AI_SPEED_EARNED_BOOST_BIT EQU 7
; ...and this bit = witch challenge 8's halving (HalvePlayerSpeedIfSluggish).
DEF AI_SPEED_SLUGGISH_BIT EQU 5
ASSERT AI_SPEED_SLUGGISH_BIT != PAR && AI_SPEED_SLUGGISH_BIT != AI_SPEED_EARNED_BOOST_BIT

; wAILastMoveNum sentinel: a new mon was just sent out (AITrackLastMove).
; Above every real move id and below CANNOT_MOVE ($ff).
DEF AI_LAST_MOVE_FRESH_MON EQU $fe

; wAISameMoveCount flag bit: this decision's move has executed and been
; recorded (AITrackExecutedEnemyMove). The streak itself saturates below it.
DEF AI_MOVE_EXECUTED_BIT EQU 7

; wAIEnemyEstimateCache: set in a slot's high byte when it holds an estimate.
; Estimates never exceed 999 ($03E7), so the bit is free.
DEF AI_ESTIMATE_VALID_BIT EQU 7

; wAITurnPlan (ai_turn_plan.asm AIPlanEnemyTurn): the enemy's turn, decided
; before the player's battle menu so the player's switch or item cannot inform
; it. Psychic classes and forced turns decide at commit instead.
DEF AI_TURN_MOVE_CHOSEN_BIT EQU 7 ; a move was chosen (not locked); commit skips SelectEnemyMove
DEF AI_TURN_SWITCH_BIT      EQU 6 ; T2+: switch out (goes before every move)
DEF AI_TURN_PLANNED_BIT     EQU 5 ; planned before the menu (commit: no new decision)
DEF AI_TURN_ARMED_BIT       EQU 4 ; SwitchEnemyMon: AISelectSendOut takes the planned slot
DEF AI_TURN_SLOT_MASK       EQU %111 ; the ranked replacement's party slot + 1, 0 = none

; wAISwitchState: how much the trainer resists another voluntary T2/T3 switch
; (AISwitchGate, ai_postko.asm). A switch adds AI_SWITCH_STEP, a turn spent in
; battle takes 1 back, a free replacement after a faint starts at 0.
DEF AI_SWITCH_COUNT_MASK    EQU %111
DEF AI_SWITCH_STEP          EQU 2
DEF AI_SWITCH_COUNT_MAX     EQU 3 * AI_SWITCH_STEP ; no switch at all
DEF AI_JUST_ARRIVED_BIT     EQU 7 ; this decision is the active mon's first
	ASSERT AI_SWITCH_COUNT_MAX <= AI_SWITCH_COUNT_MASK

; A mon locked into a multi-turn action cannot give its turn up for an item or
; a switch (TrainerAI, and the plan that mirrors it).
DEF AI_LOCKED_STATUS1 EQU (1 << STORING_ENERGY) | (1 << THRASHING_ABOUT) | (1 << CHARGING_UP) | (1 << USING_TRAPPING_MOVE) | (1 << INVULNERABLE)
DEF AI_LOCKED_STATUS2 EQU (1 << NEEDS_TO_RECHARGE) | (1 << USING_RAGE)

; wAIPlayerKOMaxDamage flag bits (high byte). Possible delivery never exceeds
; 5 x 999 = $1383, so bits 5-7 are free.
DEF AI_KO_MAX_VALID_BIT   EQU 7 ; holds a scan result
DEF AI_KO_MAX_PARTIAL_BIT EQU 6 ; the scan stopped at a KO: a lower bound only

; +4..+9 was reserved for a per-move cache of {effect, power, type, accuracy}.
; That cache was CANCELLED in Phase 2b: its entire justification was avoiding
; cross-bank ReadMove farcalls, which evaporated once every scoring layer was
; pinned to bank $0E alongside the Moves table. The region is reused by
; AIPlayerWouldKO (Phase 3 Step 2), which has to borrow the live wPlayerMove*
; block to ask the damage simulator "what would this player move do to me",
; and stashes the real contents here for the duration of the scan.
DEF AI_BUF_MOVESAVE   EQU 4  ; 6 bytes: a whole MOVE_LENGTH move record
DEF AI_BUF_SCANSLOT   EQU 10 ; 1 byte: which of the player's 4 slots we are on
DEF AI_BUF_THREATFAST EQU 11 ; 1 byte: nonzero if the enemy outspeeds the player
                             ; on RAW SPEED, cached once per AI_THREAT pass. Note
                             ; this is not the same question as "do I act first" -
                             ; Quick Attack and Counter override it per move; see
                             ; AIEnemyActsFirstWith in ai_predicates.asm.
DEF AI_BUF_EFFHP      EQU 12 ; 2 bytes: the enemy HP total the player's moves are
                             ; tested against. Normally the live current HP, but
                             ; AIHealWouldStillDie substitutes the POST-heal total,
                             ; so "would healing actually save me" reuses the same
                             ; scan instead of needing a max-damage value.
; Phase 3 Step 3: AI_DAMAGE's best-expected-damage tracking. Coarse damage
; tiers (kills / half / quarter) cannot separate two moves that land in the same
; band - Thunderbolt and Thunder both "take at least a quarter" - so the layer
; also tracks which move has the highest EXPECTED damage and gives it an extra
; nudge. That comparative pass is what actually implements "prefer the better
; move"; the tiers only say how threatening a move is in absolute terms.
DEF AI_BUF_BESTDMG    EQU 14 ; 2 bytes: best expected damage seen this pass
DEF AI_BUF_BESTSLOT   EQU 16 ; 1 byte: which move slot that was ($ff = none yet)
DEF AI_BUF_CURSLOT    EQU 17 ; 1 byte: the slot being scored right now, stashed
                             ; because the AIEstimateDamage farcall destroys
                             ; every register that could otherwise carry it
; Phase 4: AISelectSendOut's running best-candidate record. Lives in the +14..19
; span rather than the +20..25 party-score array, because the two are used at
; DIFFERENT moments - the array is AIScoreParty's output during a switch
; decision, this is the send-out scan's own scratch - and overlapping them would
; make one silently depend on the other's timing.
DEF AI_BUF_BESTPARTYSCORE EQU 18 ; 1 byte: best type multiplier seen ($ff = none)
DEF AI_BUF_BESTPARTYSLOT  EQU 19 ; 1 byte: slot it belongs to ($ff = none yet)
; B10 (2026-10-21): AIScoreSendOutMon's score for a mon with no damaging move
; left to use. Above every real score (at most 135) and below the $ff "no
; bound", so it ranks last but is still chosen when nothing else is alive.
DEF AI_SEND_OUT_SPENT EQU $fe
; B9 (2026-10-21): AI_DAMAGE's possible-KO mask, one bit per slot (slot N = bit N),
; for the scarce-PP tiebreak at .applyBest; from AIPossibleKOEndsBattle on, minus
; vetoed Explosions, for AIHazeYieldsToKO. Shares +18 with the send-out ranking,
; which runs at switch time, never inside a move-scoring pass.
DEF AI_BUF_POSSKO EQU AI_BUF_BESTPARTYSCORE
; FOLLOWUPS #61 (2026-11-12): the slots AI_SETUP encouraged this decision, one bit
; per slot, so AI_DAMAGE can withdraw that encourage when a possible KO would end
; the battle. Cleared at decision start; AI_SETUP (bit 3) writes it and AI_DAMAGE
; (bit 5) reads it, with only AI_SMART between. Shares +19 with the send-out
; ranking, which AI_THREAT (bit 6, after the read) may overwrite.
DEF AI_BUF_SETUPMASK EQU AI_BUF_BESTPARTYSLOT
; wAIReliableKOFound bit 7 (bits 0-3 are the reliable-KO slots): a live,
; this-turn possible KO on the player's LAST live mon, i.e. one hit could win the
; battle. AI_PLAN reads the whole byte, so it withholds its push for this too.
DEF AI_KO_ENDS_BATTLE_BIT EQU 7
DEF AI_SCARCE_PP EQU 2 ; at or below this, the best-damage nudge looks elsewhere

; E1 move guess (ai_guess_learnset.asm): the TM rarity ceiling the guess may presume
; rises with badges, since gym leaders give a TM each. TUNING KNOBS (2026-11-18,
; proposed; the guess swarm tunes them): below ULTRA, Poke/Great Ball TMs; from it,
; + Ultra; from MASTER, + Master Ball TMs (Earthquake, Psychic, Thunderbolt, ...).
DEF AI_GUESS_ULTRA_BADGES EQU 2
DEF AI_GUESS_MASTER_BADGES EQU 3
; AIHazeVerdict (ai_postko.asm): the player's Attack or Special stage at which a Haze
; that takes its KO away turns decisive. Measured +0.119 at +4, +0.038 (not
; significant) at +2; 2 also covers one Swords Dance / Amnesia that already KOs.
DEF AI_HAZE_KO_STAGES EQU 2
; AIHazeVerdict, slower half (2026-11-20, AI backlog "Level-matched Haze VALUE"): a
; slower mon facing a player Attack or Special stage of this or more Hazes
; decisively. Level-matched, Haze beat the best other move by +0.072 at +4
; [+0.031, +0.112] and +0.004 at +2 (neutral), whether or not the boosted hit KOs.
DEF AI_HAZE_SLOW_STAGES EQU 4
; AI_BUF_SETUPMASK bit 7: the faster Haze verdict gave a slot AI_VERY_STRONG this
; decision. AIHazeYieldsToKO (AI_DAMAGE's .applyBest) reads and clears it before
; AISetupGate walks bits 0-3 of the same byte as a slot mask.
DEF AI_HAZE_DECISIVE_BIT EQU 7
ASSERT AI_HAZE_DECISIVE_BIT >= NUM_MOVES
DEF AI_SCARCE_MAX_HITS EQU 8 ; a best move needing more hits than this keeps its nudge
; Phase 5: the four per-slot MOVE CLASS masks, two bytes each, little-endian.
; This region was reserved through Phase 4 as AI_BUF_PARTY (six party scores)
; plus AI_BUF_SCOREBACKUP (a four-byte pre-min-find score backup) and NEITHER
; was ever written: Phase 4 folded party scoring into AISelectSendOut, which
; needs only the two-byte running best record at +18..19, and nothing has yet
; needed to ask "were all four moves discouraged". Both DEFs are removed rather
; than left as dead reservations, so the free space is visible to whoever needs
; it next. If a score backup is wanted later, +28..29 is what is left - two
; bytes, not four - and it is currently the plan layer's directive scratch, so
; that is a real conflict to resolve rather than a spare corner.
DEF AI_BUF_PLANCLASS  EQU 20 ; 8 bytes: slot N's class mask at +20 + N*2
; B9 part B: AI_DAMAGE owns the same 8 bytes until .applyBest returns (slot N's
; expected damage at +20 + N*2, big-endian, 0 for a two-turn move); AI_PLAN
; rebuilds them with AIClassifyMoveset before anything reads them.
DEF AI_BUF_SLOTDMG    EQU AI_BUF_PLANCLASS
; B5's "the reserve keeps more than half its HP" answer, written by the B4
; survival scan (_AIBestReserveThreatScan) and read by AISacrificeBeatsSwitch
; right after, in the same switch decision. Switch decisions never run inside
; move selection, where AI_PLAN and AI_DAMAGE own +20.
DEF AI_BUF_RESERVEHALF EQU AI_BUF_PLANCLASS
DEF AI_RESERVE_HALF_NO      EQU 0 ; takes half or more (or was KO'd)
DEF AI_RESERVE_HALF_KEEPS   EQU 1
; AI_SETUP's usefulness gate (2026-09-01). Set once per AI_SETUP pass, BEFORE
; its move loop starts, to 1 if this mon owns a physical damaging move and 0 if
; it does not. It has to live here rather than in a register because the loop
; already needs hl (score pointer), de (movelist cursor) and b (counter), and
; every iteration calls ReadMove, which would destroy anything left in a or c.
; +29 was the last free wBuffer byte; wBuffer is now an exact 30-byte fit with
; nothing spare. Anything wanting scratch after this needs a real allocation.
DEF AI_BUF_PHYSICAL   EQU 29
; Setup gate (2026-11-12, after FOLLOWUPS #61): AI_SETUP is done with +29 once its
; loop ends, so AI_DAMAGE's .applyBest reuses it to hand AI_PLAN the gate's
; flags. AI_THREAT, between them, never touches +28/+29. Cleared at decision
; start, so a tier without AI_DAMAGE sees "no boost is free".
DEF AI_BUF_SETUPGATE  EQU AI_BUF_PHYSICAL
; Screen handler (ai_screen.asm, 2026-11-12) scratch, live only inside AI_SMART:
; best believed hit per kind (physical, special, fixed; big-endian words), the
; best overall, and the best once the screen is up. AI_DAMAGE and AI_PLAN reuse
; these bytes later in the decision.
DEF AI_BUF_SCREEN_HITS  EQU AI_BUF_PLANCLASS ; +20, 6 bytes
DEF AI_BUF_SCREEN_BEST  EQU AI_BUF_PLANCLASS + 6 ; +26, 2 bytes
DEF AI_BUF_SCREEN_AFTER EQU AI_BUF_PLANCLASS + 8 ; +28, 2 bytes (+28 PLANMAG, +29 SETUPGATE: both written later)
ASSERT AI_BUF_SCREEN_AFTER + 2 <= 30
; 1 = a slower mon is never encouraged to raise a screen (the A/B variant).
DEF AI_SCREEN_FASTER_ONLY EQU 0
; AI review CP2 (2026-11-12): a damaging move whose CalcCritRate threshold is at
; least this (75%) is estimated as a critical hit (ai_crit.asm). In practice the
; four high-crit moves from base Speed >= 48 (any speed after Focus Energy), and a
; special form that always crits. Measured: high-crit hits crit 91% (21 of 23).
DEF AI_CRIT_CERTAIN EQU $C0
; FOLLOWUPS #88 (2026-11-12): the switch-in fallback. When the top-ranked reserve
; would be KO'd on entry, AIReplacementIsBetterAndSurvives excludes it and
; re-ranks, at most this many times. Scratch, live only inside switch decisions
; (AI_DAMAGE's +16/+17 are spent by then): the slots excluded so far, and the
; tries left. Every other ranking entry clears the mask.
DEF AI_SENDOUT_FALLBACKS EQU 2
DEF AI_BUF_SENDOUT_TRIES EQU AI_BUF_BESTSLOT ; +16
DEF AI_BUF_SENDOUT_SKIP  EQU AI_BUF_CURSLOT  ; +17
DEF AI_SG_ATK2_FREE_BIT  EQU 0 ; +2 Attack cuts our best move's hits-to-KO by one or more
DEF AI_SG_SPC2_FREE_BIT  EQU 1 ; +2 Special, likewise
DEF AI_SG_ATK1_FREE_BIT  EQU 2 ; +1 Attack (x1.5), likewise
DEF AI_SG_SPC1_FREE_BIT  EQU 3 ; +1 Special (x1.5), likewise
DEF AI_SG_HURTS_KNOWN_BIT EQU 4 ; the two bits below hold this decision's answer
DEF AI_SG_HURTS_BIT      EQU 5 ; the foe's best hit takes half our HP or more
DEF AI_SG_BOOM_BIT       EQU 6 ; ...and it is the Explosion estimate that does
; Bit 7 is free (CP8's AI_SG_CRIT_BIT, cut 2026-11-13, FU4).
DEF AI_SG_FREE_MASK EQU (1 << AI_SG_ATK2_FREE_BIT) | (1 << AI_SG_SPC2_FREE_BIT) | (1 << AI_SG_ATK1_FREE_BIT) | (1 << AI_SG_SPC1_FREE_BIT)
; Hits-to-KO is counted up to this many; more counts as AI_SG_MAX_HITS + 1.
DEF AI_SG_MAX_HITS EQU 8

DEF AI_BUF_PLANMAG    EQU 28 ; 1 byte: the magnitude AILayerPlan is currently
                             ; applying, held here rather than in a register
                             ; because the apply loop already needs hl (score
                             ; pointer), de (mask cursor) and bc (the 16-bit
                             ; directive mask itself), leaving only a as
                             ; scratch. +29 is AI_BUF_PHYSICAL, above.

; wAIMoveClassMask was never allocated, and Phase 5 deliberately did NOT
; allocate it. Classification is recomputed at the top of every AILayerPlan
; pass from wEnemyMonMoves rather than cached across turns, which costs four
; ReadMove calls once per turn - the same order as one AI_DAMAGE pass - and in
; exchange the masks cannot go stale against a Transform, a Mimic, a Disable,
; or a mid-battle switch. Nothing about the plan system needs WRAM that
; survives a turn except wAIPlan/wAIPlanStep, which Phase 1 already allocated.

; --- Move classes (Phase 5) ---
; A 16-bit mask describing what a move is FOR, so plans can say "the speed-boost
; move" without naming Agility, and so a mon with a different moveset still
; qualifies for the same plan.
;
; Classes are keyed on the move's EFFECT byte, not on its move id. That is a
; deliberate departure from the plan document's `dbw move, classbit` shape and
; it is strictly better here: the effect byte is what the engine itself
; dispatches on, so a class can never disagree with what the move actually does,
; and the table is ~30 entries instead of ~100. The one class that is not
; effect-derived is AICLASS_DAMAGE, which is simply "power != 0" and is applied
; by the classifier directly.
;
; A CLASS IS A MOVE'S PRIMARY PURPOSE, NOT ITS SIDE EFFECTS. Body Slam is
; AICLASS_DAMAGE, not AICLASS_PARALYZE, even though it paralyses 30% of the
; time. That distinction is what keeps a plan directive sharp: a paralysis plan
; that says "use the paralyse move" must mean Thunder Wave, not a physical
; attack that sometimes happens to paralyse. Secondary-effect value is already
; scored, per rider and by real proc rate, by AI_SMART (Phase 3 Step 3).
;
; Sixteen bits is the budget, so three classes from the plan document's list
; were cut rather than widening every mask to three bytes:
;   HIGH_CRIT   - AI_RISKY already nudges HighCriticalMoves when the AI is
;                 losing, which is the only board state a crit-fishing PLAN
;                 would ever fire on.
;   STRONG_STAB - not a static property of a move at all: it depends on the
;                 USER's types. What plans actually want from it is
;                 AICLASS_DAMAGE.
;   FINISHER    - would have held HYPER_BEAM_EFFECT alone, and both things a
;                 finisher plan would do are already done: AI_DAMAGE applies
;                 AI_KILL when Hyper Beam kills, and AISmart_HyperBeam owns the
;                 recharge trade-off. The bit went to AICLASS_BOOST_DEF instead,
;                 which nothing else covers and which Substitute-behind-Barrier
;                 lines genuinely need.
DEF AICLASS_SLEEP     EQU 1 << 0
DEF AICLASS_PARALYZE  EQU 1 << 1
DEF AICLASS_POISON    EQU 1 << 2
DEF AICLASS_CONFUSE   EQU 1 << 3
DEF AICLASS_TRAP      EQU 1 << 4
DEF AICLASS_RECOVERY  EQU 1 << 5
DEF AICLASS_BOOST_SPD EQU 1 << 6
DEF AICLASS_BOOST_ATK EQU 1 << 7
DEF AICLASS_BOOST_SPC EQU 1 << 8
DEF AICLASS_BOOST_DEF EQU 1 << 9
DEF AICLASS_SCREEN    EQU 1 << 10
DEF AICLASS_SUB       EQU 1 << 11
DEF AICLASS_EXPLODE   EQU 1 << 12
DEF AICLASS_OHKO      EQU 1 << 13
DEF AICLASS_DRAIN     EQU 1 << 14
DEF AICLASS_DAMAGE    EQU 1 << 15 ; the one dynamic class: any move that deals
                                  ; damage at all. Nonzero base power, plus the
                                  ; fixed-damage effects, which carry 0 power.

; Composites, for plan masks and directives.
DEF AICLASS_BOOST_ANY  EQU AICLASS_BOOST_SPD | AICLASS_BOOST_ATK | AICLASS_BOOST_SPC | AICLASS_BOOST_DEF
DEF AICLASS_STATUS_ANY EQU AICLASS_SLEEP | AICLASS_PARALYZE | AICLASS_POISON | AICLASS_CONFUSE

; --- Strategy plans (Phase 5) ---
; wAIPlan holds a plan ID; 0 means "not selected yet", which is what the
; battle-start zeroing of wMiscBattleData gives us for free, and what
; AISelectSendOut writes back on every send-out so a fresh mon re-selects.
; A plan's index into AIPlanTable is its ID minus one.
DEF AI_PLAN_NONE          EQU 0
DEF AI_PLAN_BRUISER       EQU 1  ; the guaranteed fallback: qualifies for every mon
DEF AI_PLAN_AGILITY_WRAP  EQU 2  ; outspeed first, then soft-lock with a trap move
DEF AI_PLAN_WRAP_LOCK     EQU 3  ; already faster: trap without spending a turn on Agility
DEF AI_PLAN_SLEEP_LEAD    EQU 4  ; land the highest-value status in the game
DEF AI_PLAN_AMNESIA_REST  EQU 5  ; boost Special, sustained by healing
DEF AI_PLAN_AMNESIA       EQU 6  ; boost Special alone
DEF AI_PLAN_TOXIC_STALL   EQU 7  ; poison, then outlast on Recover
DEF AI_PLAN_CHANSEY_STALL EQU 8  ; paralyze, then outlast on Recover
DEF AI_PLAN_PARA_SWEEP    EQU 9  ; paralyze a faster player, then attack
DEF AI_PLAN_SUB_STALL_REC EQU 10 ; sub, then chip with a rider, healing behind it
DEF AI_PLAN_SUB_STALL_PSN EQU 11 ; sub, then chip with poison
DEF AI_PLAN_SUB_SETUP     EQU 12 ; sub, then boost safely behind it
DEF AI_PLAN_BOMB_TRADE    EQU 13 ; preserve the Explosion user for a worthwhile trade
DEF AI_PLAN_OHKO_FISH     EQU 14 ; a losing-position gamble on a one-hit KO move
DEF AI_PLAN_SWORDS_DANCE  EQU 15 ; boost Attack alone
DEF NUM_AI_PLANS          EQU 15

; Table-order tiebreak: AIPlanSelect keeps the EARLIER entry on an exact
; fitness tie, so a plan whose required mask is a SUPERSET of a relative's is
; always listed first - a mon that qualifies for both takes the richer plan.
; AGILITY_WRAP (TRAP|BOOST_SPD) before WRAP_LOCK (TRAP) follows this already;
; AMNESIA_REST (BOOST_SPC|RECOVERY) before AMNESIA (BOOST_SPC), and both
; SUB_STALL variants (SUB|RECOVERY, SUB|POISON) before bare SUB_SETUP (SUB),
; follow the same rule below.

; Plan directive magnitudes MUST stay below AI_KILL. This is an invariant, not a
; style preference: rank 1 of the plan's priority cascade is "take a guaranteed
; KO", and AI_DAMAGE has already applied AI_KILL to any lethal move by the time
; AI_PLAN (bit 7) runs. A plan that could out-encourage a kill would make a
; setup mon walk past a won game to keep boosting.
DEF AI_PLAN_MAX_MAGNITUDE EQU AI_KILL - 1

; Incumbency bonus. Added to the fitness of the plan that is ALREADY active, so
; a challenger has to be meaningfully better - not merely better by one point on
; a board that jitters turn to turn - before the AI abandons a half-executed
; plan. This is the same lesson Phase 4's anti-ping-pong guard encodes for
; switching, applied to plans, and it is why this design needs no explicit
; abort-condition list or aborted-plan exclusion set: a plan that has become
; impossible returns a fitness of 0 from its own fitness routine and loses to
; the fallback regardless of incumbency.
DEF AI_PLAN_INCUMBENCY EQU 8
