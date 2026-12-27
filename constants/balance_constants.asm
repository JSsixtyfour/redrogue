; Balance knobs. The single place to tune run difficulty, EXP, wild areas and
; money. See BALANCE_SYSTEM.md (Red Rogue Files) for what each one drives and
; for tools/balance/model.py, which reads this file to predict the effect of a
; change before any ROM is built.
;
; Everything here is a DEF, so this file costs zero ROM bytes by itself.

; --- Experience -------------------------------------------------------------

; 1 = wild battles pay the same EXP as trainer battles (the 1.5x trainer boost
; applies to every battle). 0 = vanilla: wild battles pay 2/3 of a trainer
; battle. Wild-area bosses are OW_POKEMON, so they are wild battles here too.
DEF WILD_EXP_MATCHES_TRAINER EQU 1
; Wild battles then lose EXP >> WILD_EXP_CUT_SHIFT (after the boost above), so
; 3 = -12.5% (x1.3125 of the base). 0 = no cut. Trainer battles never take it.
; 2026-12-22: added at 3 with WILD_BUDGET_BASE/MAX +1/+2, so a wild area pays
; about the same total EXP over more battles and calms later (the budget ran out
; at 1.15-2.1x the shortest full-clear path in rounds 2-3). Curve-neutral in the
; model (leader gaps within 0.1). Read by GainExperience (experience.asm).
DEF WILD_EXP_CUT_SHIFT EQU 3
ASSERT WILD_EXP_CUT_SHIFT < 8

; --- Trainer level tables (data, not DEFs) -----------------------------------
; These live in data/balance/ because they are byte tables read at runtime:
;   trainer_levels.asm    route trainers (steps 1-4 of the round) and gym
;                         trainers (steps 5-7), one 11-byte block per round. Also
;                         the source of every reward level (GetRewardMonLevel).
;   wild_levels.asm       wild-area encounter levels, one byte per round.
;   wild_boss_levels.asm  wild-area boss levels, one byte per round.

; --- Gym leaders ------------------------------------------------------------
; Per round (= badge about to be earned): team size, level of slot 0, and the
; level added per slot. The ace (last slot) is BASE + (MONS - 1) * STEP.
; Read by gym_round_spec in data/trainers/party_specs.asm.
; Round 1 was 2 mons, L11-13 until 2026-12-04: a playtest team at L13 found the
; ace in easy reach. Then L12-14 (ace gap +1.1 -> +2.1 in model.py). Curve H, 2026-12-12:
; Gyms 1-2 played as a free space on HARD, so both slots rose: round 1 L13-15
; (+3.1), round 2 L17/20 -> L19/21 (+2.2 -> +3.2). 2026-12-15: round 2 gained a
; third mon, L17/19/21, same ace. The 2026-12-13 AI tier fix had left its leader
; softer than rounds 1 and 3 (bot losses 49% against 71% and 65%).
; 2026-12-22 (BALANCE_ASSESSMENT_2026-12-22.md, paired played fights): round 1's
; ace 15 -> 16 (L13/16; bot losses 73% -> 80%; a lower mon +1 measured no
; change), and round 4 gained a fourth mon, L25/27/29/31, same ace (46% -> 63%;
; it was the softest of the first five leaders). 2026-12-27: round 1 L13/16 -> L14/15,
; a flatter pair (ace gap +3.9 -> +2.9; fights in BALANCE_CHANGELOG.md).
DEF GYM_R1_MONS EQU 2
DEF GYM_R1_BASE EQU 14
DEF GYM_R1_STEP EQU 1
DEF GYM_R2_MONS EQU 3
DEF GYM_R2_BASE EQU 17
DEF GYM_R2_STEP EQU 2
DEF GYM_R3_MONS EQU 3
DEF GYM_R3_BASE EQU 22
DEF GYM_R3_STEP EQU 3
DEF GYM_R4_MONS EQU 4
DEF GYM_R4_BASE EQU 25
DEF GYM_R4_STEP EQU 2
DEF GYM_R5_MONS EQU 4
DEF GYM_R5_BASE EQU 31
DEF GYM_R5_STEP EQU 2
DEF GYM_R6_MONS EQU 4
DEF GYM_R6_BASE EQU 39
DEF GYM_R6_STEP EQU 2
DEF GYM_R7_MONS EQU 5
DEF GYM_R7_BASE EQU 41
DEF GYM_R7_STEP EQU 2
DEF GYM_R8_MONS EQU 6
DEF GYM_R8_BASE EQU 47
DEF GYM_R8_STEP EQU 2

; --- Curated moveset level window --------------------------------------------
; A curated set (MSRC_SET) is written for a level range. When no set of the
; mix's tier covers a mon's exact level, PartyGenApplySetMoveset widens the
; window once, DOWNWARD only: a set whose range ends up to this many levels
; under the mon also qualifies. Only after that does the slot take its mix
; row's fallback source. Never upward - a set written for higher levels would
; hand the mon its moves early.
DEF SET_LEVEL_SLACK_BELOW EQU 10
; The curated corpus's level ceiling: tools/gen_movesets.py clamps every
; record's lvl_min/lvl_max to 1-100. An enemy above it (Endless, levels past 100;
; ENDLESS_MODE_CHECKPOINT_G.md B3) is matched against the sets as if it were
; this level, so its strongest sets stay available instead of none.
DEF MOVESET_CORPUS_MAX_LEVEL EQU 100

; --- TM level gate (MOVESET_DIFFICULTY_ANALYSIS_2026-10-27.md R2.2) ----------
; Gen 1 TMs have no level requirement, so without this a level-11 gym ace could
; field Earthquake. A TM-ONLY move (one the mon does not learn by level-up at or
; below its level) of grade G is allowed only from level TM_GATE_LEVEL_G, the
; grade being its MoveRankByID entry. Two readers, one table:
;   - PartyGenDrawCandidate: a TM-only draw under the gate is ineligible, for
;     every generated source (MSRC_RANDOM_TM, MSRC_RANDOM_TM_ONLY).
;   - tools/gen_movesets.py: a curated set's lvl_min is raised to the gate of its
;     strongest TM-only move (a move the line learns by level-up counts at that
;     level instead, if lower); a set whose window closes is not emitted.
; The levels follow the gym ace curve (11 18 25 31 37 44 51 57).
DEF TM_GATE_LEVEL_F EQU 1
DEF TM_GATE_LEVEL_D EQU 1
DEF TM_GATE_LEVEL_C EQU 15
DEF TM_GATE_LEVEL_B EQU 22
DEF TM_GATE_LEVEL_A EQU 30
DEF TM_GATE_LEVEL_S EQU 36
; Curated sets only (tools/gen_movesets.py): a status move (power 0 in moves.asm)
; opens this many percent earlier than its grade's gate, rounded so the gate
; stays at least 1 (Thunder Wave 36 -> 18, Reflect 30 -> 15, Toxic 22 -> 11,
; Double Team 15 -> 8). Generated rolls keep the full gate. 2026-12-13.
DEF TM_GATE_STATUS_REDUCE_PCT EQU 50

; --- Weak-move cap (the TM level gate turned around) -------------------------
; A generated roll stops choosing the weakest moves once a trainer's Pokemon is
; strong enough to know better: from level WEAK_CAP_LEVEL_G, a move of grade G
; (its MoveRankByID entry) is only a last resort. PartyGenPickOne takes it only
; when none of its draws found anything else, so a Pokemon whose pool holds
; nothing stronger at its level still fills its four slots. The difficulty's
; DIFF_TM_GATE_SHIFT_* moves the cap later, the same shift the TM gate takes.
; Read through WeakCapLevelByRank (PartyGenWeakCapped) and mirrored by
; tools/balance/movesets.py. Curated sets, literal moves and the vanilla
; learnset fill (MSRC_LEARNSET) never reach it.
; Level 30 is where grade A TMs open (TM_GATE_LEVEL_A): a Pokemon that can
; field Surf has no reason to field Tackle. WEAK_CAP_NONE turns a grade off.
DEF WEAK_CAP_NONE EQU $FF
DEF WEAK_CAP_LEVEL_F EQU 30
DEF WEAK_CAP_LEVEL_D EQU WEAK_CAP_NONE
DEF WEAK_CAP_LEVEL_C EQU WEAK_CAP_NONE
DEF WEAK_CAP_LEVEL_B EQU WEAK_CAP_NONE
DEF WEAK_CAP_LEVEL_A EQU WEAK_CAP_NONE
DEF WEAK_CAP_LEVEL_S EQU WEAK_CAP_NONE

; --- Elite Four -------------------------------------------------------------
; Tier t (1-4, from wBattleCount 86-89): slot 0 is E4_BASE_LEVEL + t, and each
; slot adds E4_LEVEL_STEP. Read through the E4_T curve in party_specs.asm.
DEF E4_BASE_LEVEL EQU 49
DEF E4_LEVEL_STEP EQU 2

; --- Champions (RIVAL3, Champion Lance, Prof. Oak) ----------------------------
; Six mons: slot 0 is CHAMPION_BASE_LEVEL, each slot adds CHAMPION_LEVEL_STEP,
; the ace last. Read by champion_spec in party_specs.asm.
DEF CHAMPION_BASE_LEVEL EQU 60
DEF CHAMPION_LEVEL_STEP EQU 1
; The same curve under the names banded_round_spec builds (<curve><round>_*):
; every Champion is one round of six (party roster Phase 5, 2026-10-07).
DEF CHAMPION_R1_MONS EQU 6
DEF CHAMPION_R1_BASE EQU CHAMPION_BASE_LEVEL
DEF CHAMPION_R1_STEP EQU CHAMPION_LEVEL_STEP

; --- Mini-bosses (Rival, Giovanni, Karate Master) -----------------------------
; One spec per round (1-9). The round is read from wBattleCount when the battle
; starts (PartyGenSpecIndex, engine/battle/rogue_build_party.asm), never from
; the trainer's set number, so the Victory Road rival is round 9 wherever he
; is met. Slot 0 is BASE, each slot adds STEP; the ace (last slot) is
; BASE + (MONS - 1) * STEP.
;
; MONS is that round's LARGEST route team, as for the wild-area trainers: the
; mini-boss stands in for the route's final trainer (party roster Phase 4,
; 2026-10-07; was a flat 5 with randomly rolled levels).
; test_party_roster_curves.py fails if the two drift apart.
;
; Levels come from the old trainer_difficulty_settings_miniboss rows (Curve F,
; 2026-10-02, BALANCE_LEVEL_SPIKE.md): BASE is the old min_level, and STEP is
; the largest whole step that keeps the ace within the old min + range - 1, so
; the mini-boss still lands between the route's final trainer and the round's
; leader. Round 1 is never reached (mini-bosses start at
; MINIBOSS_FIRST_BATTLECOUNT) but has a record, so every index is covered.
; Read by miniboss_records in data/trainers/party_specs.asm.
DEF MINIBOSS_R1_MONS EQU 2
DEF MINIBOSS_R1_BASE EQU 7
DEF MINIBOSS_R1_STEP EQU 2
DEF MINIBOSS_R2_MONS EQU 3
DEF MINIBOSS_R2_BASE EQU 13
DEF MINIBOSS_R2_STEP EQU 1
DEF MINIBOSS_R3_MONS EQU 4
DEF MINIBOSS_R3_BASE EQU 20
DEF MINIBOSS_R3_STEP EQU 1
DEF MINIBOSS_R4_MONS EQU 4
DEF MINIBOSS_R4_BASE EQU 24
DEF MINIBOSS_R4_STEP EQU 1
DEF MINIBOSS_R5_MONS EQU 5
DEF MINIBOSS_R5_BASE EQU 28
DEF MINIBOSS_R5_STEP EQU 1
DEF MINIBOSS_R6_MONS EQU 5
DEF MINIBOSS_R6_BASE EQU 34
DEF MINIBOSS_R6_STEP EQU 1
DEF MINIBOSS_R7_MONS EQU 6
DEF MINIBOSS_R7_BASE EQU 38
DEF MINIBOSS_R7_STEP EQU 1
DEF MINIBOSS_R8_MONS EQU 6
DEF MINIBOSS_R8_BASE EQU 46
DEF MINIBOSS_R8_STEP EQU 1
DEF MINIBOSS_R9_MONS EQU 6
DEF MINIBOSS_R9_BASE EQU 53
DEF MINIBOSS_R9_STEP EQU 1
; Red's Pikachu, his last Pokemon: this percent of the round's ordinary last level
; as a mini-boss, to the nearest level, and a fixed level as Champion. Both before
; the LEVELS setting. It is paid for as an ordinary last Pokemon (MONEY_BASE_MINIBOSS).
DEF RED_PIKACHU_LEVEL_PCT EQU 120
; Round 3 is lower than the percent gives (28): that one beat the test bot in 80% of
; 200 Hard fights, against 38% to 49% for the other mini-bosses; 25 with a NORMAL set
; did in 50%. His HARD sets all start at 26, so under that he would roll random moves.
DEF RED_PIKACHU_R3_LEVEL EQU 25
DEF RED_PIKACHU_CHAMPION_LEVEL EQU 75
; Green's first Pokemon in rounds 2 and 3: this many levels under the curve, to pay for
; the Ultra ace she leads up to (GreenClasses, custom_functions/protagonist_team.asm).
DEF GREEN_OPENER_LEVEL_DROP EQU 3

; --- Wild-area stage-event trainers (optional battle) ------------------------
; Jessie & James, Psychic, Burglar, Joy, Jenny... One spec per round (1-9).
; Slot 0 is BASE, each slot adds STEP. Beating one pays money and trainer EXP but
; never advances wBattleCount (core.asm TrainerBattleVictory). How often one
; appears is STAGE_EVENT_CHANCE (out of 256).
;
; MONS is that round's LARGEST route team (party roster Phase 3, 2026-10-07):
; the class-count sum of the round's trainer_difficulty_settings block in
; data/balance/trainer_levels.asm, 2/3/4/4/5/5/6/6/6. It was 2/2/3/3/4/4/5/5/6.
; test_party_roster_curves.py fails if the two drift apart.
; Read by banded_round_spec / stage_event_banded_records in data/trainers/party_specs.asm.
DEF STAGE_EVENT_R1_MONS EQU 2
DEF STAGE_EVENT_R1_BASE EQU 7
DEF STAGE_EVENT_R1_STEP EQU 1
DEF STAGE_EVENT_R2_MONS EQU 3
DEF STAGE_EVENT_R2_BASE EQU 15
DEF STAGE_EVENT_R2_STEP EQU 1
DEF STAGE_EVENT_R3_MONS EQU 4
DEF STAGE_EVENT_R3_BASE EQU 20
DEF STAGE_EVENT_R3_STEP EQU 1
DEF STAGE_EVENT_R4_MONS EQU 4
DEF STAGE_EVENT_R4_BASE EQU 24
DEF STAGE_EVENT_R4_STEP EQU 1
DEF STAGE_EVENT_R5_MONS EQU 5
DEF STAGE_EVENT_R5_BASE EQU 29
DEF STAGE_EVENT_R5_STEP EQU 1
DEF STAGE_EVENT_R6_MONS EQU 5
DEF STAGE_EVENT_R6_BASE EQU 36
DEF STAGE_EVENT_R6_STEP EQU 1
DEF STAGE_EVENT_R7_MONS EQU 6
DEF STAGE_EVENT_R7_BASE EQU 36
DEF STAGE_EVENT_R7_STEP EQU 1
DEF STAGE_EVENT_R8_MONS EQU 6
DEF STAGE_EVENT_R8_BASE EQU 46
DEF STAGE_EVENT_R8_STEP EQU 1
DEF STAGE_EVENT_R9_MONS EQU 6
DEF STAGE_EVENT_R9_BASE EQU 48
DEF STAGE_EVENT_R9_STEP EQU 1

; --- Prize money -------------------------------------------------------------
; Money won = base x level of the enemy's last mon (BCD), plus Amulet Coin
; +10/15/20%. Read by data/trainers/pic_pointers_money.asm.
DEF MONEY_BASE_TRAINER EQU 80 ; was 75 until 2026-10-06 (+7%; route and gym trainers)
DEF MONEY_BASE_LEADER EQU 215 ; was 200 until 2026-10-06 (+7.5%)
DEF MONEY_BASE_LEADER_GIOVANNI EQU 160 ; GIOVANNI's own gym-leader row differs from the other leaders (was 150 until 2026-10-06)
DEF MONEY_BASE_E4 EQU 200
DEF MONEY_BASE_RIVAL1 EQU 100
DEF MONEY_BASE_RIVAL2 EQU 150
DEF MONEY_BASE_CHAMPION EQU 300 ; RIVAL3, RED_CHAMPION, GREEN_CHAMPION, CYNTHIA_CHAMPION, FINAL_AI
DEF MONEY_BASE_OAK EQU 300
; Every mini-boss class, the Victory Road Rival included. Rival 100, Giovanni 200
; and Koichi 150 until 2026-12-15. All five also pay for the same level at the
; same round: Red's Pikachu bonus is left out (TrainerPrizeLevel).
DEF MONEY_BASE_MINIBOSS EQU 150

; Cynthia prefers Time Warp Pokemon: while she draws, the Warp group's
; direct-pick count at the slot's tier counts this many times in
; RogueRollGroupForTier. 4 gives about half her team from
; Time Warp. A power of two: the roller applies it as shifts.
DEF CYNTHIA_WARP_WEIGHT_SHIFT EQU 2
DEF CYNTHIA_WARP_WEIGHT EQU 1 << CYNTHIA_WARP_WEIGHT_SHIFT

; --- Difficulty (LEVELS option) ------------------------------------------------
; One pair per stored DIFFICULTY_* value (constants/ram_constants.asm). The labels
; moved one step easier on 2026-10-09 (player feedback #5): HARD is the balance
; baseline (the old NORMAL), NORMAL is the old EASY, and so on; the old +20% tier is
; gone. Stored values did not change, so NORMAL (0) stays the new-game default.
;
; DIFF_LEVEL_PCT_*: enemy levels change by level*|pct|//100, signed (negative =
; lower), floor 1, cap 100. Read by RogueApplyDifficulty (func_enc_gen.asm).
; The change is capped at DIFF_LEVEL_CAP_PER_10PCT levels per 10% (NORMAL -2,
; EASY -4, VERY EASY -6, VERY HARD +2), reached at level 20; below that the
; percent alone applies. Added 2026-12-05: an uncapped percent grows with level,
; so every setting drifted away from HARD as a run went on (balance model, 2000
; runs: NORMAL's leader gap fell from +1.1 at Gym 1 to -0.9 at the Champion,
; VERY EASY's to -7.2, VERY HARD's rose to +7.0). Capped, each setting holds a
; steady distance from HARD after round 3 (NORMAL Champion +2.2, HARD +3.1).
; A harder setting (positive pct) uses DIFF_LEVEL_CAP_UP_PER_10PCT instead:
; VERY HARD at +2 was under 1 level above HARD late (Champion +3.8), barely a
; separate setting, so it gets +4, reached at level 40.
DEF DIFF_LEVEL_CAP_PER_10PCT    EQU 2
DEF DIFF_LEVEL_CAP_UP_PER_10PCT EQU 4
DEF DIFF_LEVEL_PCT_NORMAL    EQU -10
DEF DIFF_LEVEL_PCT_EASY      EQU -20
DEF DIFF_LEVEL_PCT_VERY_EASY EQU -30
DEF DIFF_LEVEL_PCT_HARD      EQU 0
DEF DIFF_LEVEL_PCT_VERY_HARD EQU 10
; DIFF_PRIZE_BONUS_PCT_*: extra prize money, percent of base x level, added to the
; Amulet Coin's percent before ReadTrainer's money loop (read_trainer_party.asm).
; Re-solved 2026-10-10 on the ROM's Curve G (L8 start, routes 4 and 7 skipped, EXP
; Share 68.75%): HARD ends at the pre-pass run's end-of-run money (b6025506 measured
; with today's model: 185,321 spendable) +5%; each easier tier really ends
; x1.1/1.2/1.3 of HARD despite its lower enemy levels. Phase 0's 40/71/111/16 came
; from the model before its quota fix.
; Re-solved 2026-12-05 after the level caps (DIFF_LEVEL_CAP_*) raised the easier
; settings' enemy levels, and so their prize money, to x1.13/1.30/1.50 of HARD
; (model, 2000 runs, Champion spendable; HARD 191,592): back to x1.10/1.20/1.30.
; VERY HARD now ends level with HARD (x1.00) instead of ~8% richer (FOLLOWUPS #63).
; Re-solved 2026-12-12 after Curve H (the balance check) raised enemy levels (rounds 3-8,
; finale +2): HARD back to the money it ended with on the old curve, measured with
; the corrected model (wild-area trainers' prizes counted, 1.5x exploration):
; 201,234 spendable; the other tiers keep x1.10/1.20/1.30/1.00 of HARD.
DEF DIFF_PRIZE_BONUS_PCT_NORMAL    EQU 31  ; x1.31 (was 37)
DEF DIFF_PRIZE_BONUS_PCT_EASY      EQU 53  ; x1.53 (was 60)
DEF DIFF_PRIZE_BONUS_PCT_VERY_EASY EQU 77  ; x1.77 (was 86)
DEF DIFF_PRIZE_BONUS_PCT_HARD      EQU 13  ; x1.13 (was 18)
DEF DIFF_PRIZE_BONUS_PCT_VERY_HARD EQU 4   ; x1.04 (was 9)
; Moveset strength (MOVESET_DIFFICULTY_ANALYSIS_2026-10-27.md R2.3). The
; MovesetMixTable as written is VERY HARD; each easier setting subtracts from it.
; Read through DifficultyMovesetMods (rogue_build_party.asm).
; DIFF_SET_PCT_*: chance (of 100) an MSRC_SET slot uses a curated set at all; the
;   rest take the mix row's fallback, as a set slot with no matching set does.
;   0 is VERY EASY's old "never a curated set" rule.
; DIFF_RANK_DELTA_*: added to every mix row's rank_row (clamped BAD..ELITE): which
;   move grades a generated roll prefers.
; DIFF_TM_CAP_DELTA_*: added to every mix row's tm_cap (clamped 0..NUM_MOVES).
; DIFF_TM_GATE_SHIFT_*: levels added to every TM_GATE_LEVEL_* for generated rolls.
;   Curated sets keep the unshifted gate (their windows are built offline).
DEF DIFF_SET_PCT_NORMAL           EQU 65
DEF DIFF_SET_PCT_EASY             EQU 40
DEF DIFF_SET_PCT_VERY_EASY        EQU 0
DEF DIFF_SET_PCT_HARD             EQU 85
DEF DIFF_SET_PCT_VERY_HARD        EQU 100
DEF DIFF_RANK_DELTA_NORMAL        EQU -1
DEF DIFF_RANK_DELTA_EASY          EQU -2
DEF DIFF_RANK_DELTA_VERY_EASY     EQU -2
DEF DIFF_RANK_DELTA_HARD          EQU -1
DEF DIFF_RANK_DELTA_VERY_HARD     EQU 0
DEF DIFF_TM_CAP_DELTA_NORMAL      EQU -1
DEF DIFF_TM_CAP_DELTA_EASY        EQU -1
DEF DIFF_TM_CAP_DELTA_VERY_EASY   EQU -2
DEF DIFF_TM_CAP_DELTA_HARD        EQU 0
DEF DIFF_TM_CAP_DELTA_VERY_HARD   EQU 0
DEF DIFF_TM_GATE_SHIFT_NORMAL     EQU 3
DEF DIFF_TM_GATE_SHIFT_EASY       EQU 6
DEF DIFF_TM_GATE_SHIFT_VERY_EASY  EQU 10
DEF DIFF_TM_GATE_SHIFT_HARD       EQU 0
DEF DIFF_TM_GATE_SHIFT_VERY_HARD  EQU 0

; --- Economy -------------------------------------------------------------
; BCD, $3000 = Y3000. Read by engine/movie/oak_speech/init_player_data.asm.
DEF START_MONEY EQU $3000

; --- Wild areas ---------------------------------------------------------
; Encounter chance per step = rate/256. Read by data/wild/maps/Procedural*.asm.
; 2026-12-11: all four rates cut ~15% (Facility 10->9, Cave 13->11, Forest
; 25->21, Cemetery 15->13) because the areas played too busy once running steps
; began rolling encounters (2026-12-04). The ~5-per-visit figures below are the
; old rates' tuning; scale them by ~0.85 for the current rates. The balance
; model (tools/balance/model.py) put the cost at ~0.1 level and 2 fewer wild
; battles over a full run.
; 2026-12-25: all four cut ~30% (Facility 9->6, Cave 11->8, Forest 21->15,
; Cemetery 11->8), with WILD_BUDGET_BASE/MAX +2: a round 2 Cave with a deep floor
; spent its whole budget on the shortest full-clear path. The per-visit figures
; and rates in the comments below are the older tunings'.
DEF WILD_AREA_ENCOUNTER_RATE EQU 6 ; the Facility's rate, and the base the others scale from
; Per-stage rates are tuned so a visit that collects all four balls yields about
; the same number of wild encounters everywhere (~5). Measured 2026-11-21 over 60
; generated layouts per stage (shortest route entrance -> all balls -> exit, exact
; expected count): at rate 10 the Cave gave 4.1 and the Facility 5.0; Forest and
; Cemetery figures are with their own rates, below. The Cave's caverns route
; shorter (~106 steps vs the Facility's ~128), hence its higher rate: 13 -> ~5.4.
DEF WILD_CAVE_ENCOUNTER_RATE EQU 8
ASSERT WILD_AREA_ENCOUNTER_RATE <= WILD_CAVE_ENCOUNTER_RATE && WILD_CAVE_ENCOUNTER_RATE < 256
; The Forest only rolls on grass tiles (FOREST tileset, see TryDoWildEncounter),
; while Cave/Facility/Cemetery roll on every floor tile. Measured 2026-11-21 in
; generated Forest layouts: 47.4% of all reachable steps are grass (100 layouts),
; and 31% (grass-avoiding) to 58% (grass-ignoring) of the shortest entrance-to-
; exit route (60 layouts). Parity with the other stages per step walked would be
; 10/0.47 = 21 for a wanderer and 10/0.31 = 32 for a path-follower; 20 is a
; deliberately conservative pick between Route 4 (20) and Route 1 (25). Collecting
; all balls at 20: 3.8 encounters (grass-avoiding) to 6.6 (grass-ignoring), mean 5.2.
; Raised to 25 on 2026-11-26 because it played thin. Only tile $20 rolls: the
; plain grass block ($01) has tile $34 at two of its four half-block check
; corners, so half the steps on solid-looking grass never roll. Measured over five
; random walks: 90 of 252 steps were on $20 (~36%), so 20 was ~7/256 per step
; walked, below Viridian Forest's 8. At 25 that is ~9.
; Re-measure if the Forest generator's grass density changes.
DEF WILD_FOREST_ENCOUNTER_RATE EQU 15
ASSERT WILD_AREA_ENCOUNTER_RATE <= WILD_FOREST_ENCOUNTER_RATE && WILD_FOREST_ENCOUNTER_RATE < 256
; The Cemetery rolls on every floor tile like Cave/Facility, but its floors are
; small (10x9 blocks): measured 2026-11-21 over 60 floor-1 layouts, ~109
; reachable steps per floor, so ~436 for all four, against 553 (Facility) and
; 1219 (Cave). Less to explore means fewer steps walked per visit, so the rate
; is raised to compensate: 13 matches the Facility's area, 20 the Cave/Facility
; mean; 15 sits between (the Cave's open caverns overstate what gets walked).
; Collecting all four floors' balls at 15: ~22.5 steps per floor, ~5.2 encounters
; (floor 1 measured, x4 estimated: the harness cannot enter floors 2-4 directly).
; This is the figure the other stages' rates were tuned to.
; Its budget is shared across all four floors, so the cap is unchanged.
; 2026-12-12: cut 13 -> 11 because it still played too busy. It may not go
; below the Facility rate (assert below).
DEF WILD_CEMETERY_ENCOUNTER_RATE EQU 8
ASSERT WILD_AREA_ENCOUNTER_RATE <= WILD_CEMETERY_ENCOUNTER_RATE && WILD_CEMETERY_ENCOUNTER_RATE < 256
; Per-visit random encounter budget: min(MAX, BASE + wBattleCount/DIVISOR).
; The divisor is half a round, so the budget grows by 2 per round whatever
; ROUND_BATTLES is (constants/round_constants.asm).
; Read by the cave/forest/cemetery/facility generators.
; 2026-12-12: BASE 8 -> 9 and MAX 18 -> 19, one more wild battle per visit
; before an area calms, in every round (the cap included).
; 2026-12-22: BASE 9 -> 10 and MAX 19 -> 21, paired with WILD_EXP_CUT_SHIFT 3
; (about -12.5% EXP per wild battle): same EXP per visit, more battles.
; 2026-12-25: BASE 10 -> 12 and MAX 21 -> 23, with the ~30% encounter rate cut.
DEF WILD_BUDGET_BASE EQU 12
DEF WILD_BUDGET_DIVISOR EQU ROUND_BATTLES / 2
DEF WILD_BUDGET_MAX EQU 23
ASSERT 0 < WILD_BUDGET_DIVISOR
ASSERT 0 < WILD_BUDGET_BASE && WILD_BUDGET_BASE <= WILD_BUDGET_MAX && WILD_BUDGET_MAX < 255
ASSERT WILD_BUDGET_BASE + 255 / WILD_BUDGET_DIVISOR <= 255
; Trainers in a wild area take encounters off that cap (2026-12-12): each
; trainer PRESENT, fought or not, costs half a route trainer's team of the
; current round (the round's route block size >> WILD_BUDGET_TEAM_SHIFT, rounded
; down). Present = the WILD_BUDGET_RESIDENTS every area always holds (the generic
; route trainer, plus the Cemetery's Channeler, the Forest rest house's Money
; Match Gambler, or the Cave or Facility subroom's resident), plus the stage
; event when one is armed. Their wins never advance wBattleCount, so without
; this they were pure EXP on top of a full cap; the balance model put the run
; ~2 levels softer than its targets by Gym 8. SetWildAreaBudget
; (custom_functions/wild_area_budget.asm) applies it; the cap never drops below 0.
DEF WILD_BUDGET_TEAM_SHIFT EQU 1
DEF WILD_BUDGET_RESIDENTS EQU 2
ASSERT WILD_BUDGET_TEAM_SHIFT < 8
; wBattleCount credit on exiting a wild area: it stands in for the stage
; block (ROUTE_BATTLES) a wild area replaces, so the next battle is the
; round's first gym trainer. Read by procedural_stage_hooks.asm.
DEF WILD_AREA_EXIT_BATTLES EQU ROUTE_BATTLES
; Rarity class of wild-area mons (PCRollMonClass, via RollSpreadClass): base
; widths out of 256 are pokeball 205 / great 38 / ultra 10 / master 3. The
; bonus is round * STEP (+ BOSS_BUMP for the boss); it shrinks the pokeball band
; and the freed width is split evenly over great, ultra and master. A boss's
; pokeball share by the round it is fought in: 27% (round 2), 24% (3), 18% (5),
; 14% (6), 8% (8). Its masterball share is set by PCBossMasterWidths alone
; (wild_boss_levels.asm): the bump only drains pokeball. 2026-12-22: bump
; 102 -> 128 (was 37/34/28/25/18% pokeball).
DEF WILD_CLASS_ROUND_STEP EQU 8
DEF WILD_BOSS_RARITY_BUMP EQU 128
; First round (1-based) in which a wild GRASS encounter may be masterball tier.
; Before it, Random_Wild_Selection_Far folds a masterball class roll into
; ultraball, so the odds table above is unchanged and master's share simply
; lands in ultra. Bosses use their own gate in PCRollBossClass.
; Was effectively 1 until 2026-10-13: a round 2 Forest rolled a wild Tauros.
DEF WILD_MASTER_MIN_ROUND EQU 5

; Wild encounter base level per round (0-8); the caller adds 0-2. Emitted in
; two banks, so it is a macro rather than one table: PCWildLevelTable
; (data/balance/wild_levels.asm, every procedural stage's grass encounters) and
; PFacFakeWildLevelTable (the facility's four fake-ball Voltorb/Electrode
; encounters, procedural_facility_gen.asm). They used to be two typed-out
; copies that could drift apart.
MACRO wild_area_levels
	db 9, 12, 16, 23, 27, 34, 37, 44, 55 ; Curve H, 2026-12-12 (was 9, 12, 16, 22, 26, 33, 36, 43, 53)
ENDM

; Chance out of 256 that an offered wild area carries a stage-event trainer.
; 256 = every offered wild area carries one. StageEventRoll (wild_area_selection.asm)
; skips its `cp` entirely at that value rather than comparing against an
; 8-bit-unrepresentable 256, so the knob still works for any value below it.
DEF STAGE_EVENT_CHANCE EQU 256

; --- Roster party sizes ---------------------------------------------------
; A normal (not final) route or gym trainer whose table size is at least
; ROSTER_VARY_MIN_SIZE and below ROSTER_FULL_SIZE fields one mon fewer, half the
; time (GetRandRosterLoop.maybeShrink, func_enc_gen.asm). The final trainer of
; each block always fields the full size; gym leaders are specs and never vary.
; MIN_SIZE 3 means a 2-mon team never drops to 1.
DEF ROSTER_VARY_MIN_SIZE EQU 3
DEF ROSTER_FULL_SIZE EQU 6

; --- Reward levels --------------------------------------------------------
; GetRewardMonLevel (rogue_reward_menu.asm) = min + range/2 of the current
; round's gym-trainer block (data/balance/trainer_levels.asm), clamped to
; [FLOOR, CAP]. The range/2 itself is code (srl a), not a knob. Drives stage
; balls, the salesman, daycares and the bridge gift. The floor only binds in
; round 1 (Curve G's gym block gives 8 there; round 2 already gives 14): 10 puts
; the first route's gift two levels over the L8 starter (8 until 2026-10-10,
; when it sat over an L5 starter; playtest 2026-10-03: L6 was too low). The
; starter itself is STARTER_LEVEL (.flatStart).
DEF REWARD_LEVEL_FLOOR EQU 10

; The run's opening level (player feedback, 2026-10-10; was a hard-coded 5):
; Oak's Lab starter balls and rival (Rival1Data's Oak's Lab rows), and the
; run-start Reward Room's balls and flat level (GetRewardMonLevel .flatStart).
; Curve G is solved around it (BALANCE_FEEDBACK_PHASE0, curve_solver --curve G).
DEF STARTER_LEVEL EQU 8
DEF REWARD_LEVEL_CAP EQU 50

; --- HM/TM prices -------------------------------------------------------------
; One price per move grade (MoveRankByID, data/moves/move_ranks.asm). Each HM
; and TM carries its tier in data/items/tm_prices.asm; GetMachinePrice
; (engine/items/tm_prices.asm) reads the price here. BCD THOUSANDS, one byte:
; $20 = Y20,000, so the ceiling is Y99,000. (The old table stored the price
; itself as a BCD thousands digit, which capped it at Y9,000.)
; 2026-10-06: cut at least 15% from 2/4/6/10/15/20 thousand, rounded down to
; the next whole thousand the byte can hold (F 2 -> 1 is the only step that
; size, since 2 -> 1.7 isn't representable).
; 2026-10-09 (player feedback #10): D-S another -15%, rounded down the same way
; (3/5/8/12/17 -> 2/4/6/10/14 thousand); F stays Y1,000.
	const_def
	const TM_PRICE_TIER_F ; 0
	const TM_PRICE_TIER_D ; 1
	const TM_PRICE_TIER_C ; 2
	const TM_PRICE_TIER_B ; 3
	const TM_PRICE_TIER_A ; 4
	const TM_PRICE_TIER_S ; 5
DEF NUM_TM_PRICE_TIERS EQU const_value
; Changing one of these fails the build until its Move Tutor fee is reviewed
; (tutor_fee_set_against, below).
DEF TM_PRICE_F_BCD EQU $01
DEF TM_PRICE_D_BCD EQU $02
DEF TM_PRICE_C_BCD EQU $04
DEF TM_PRICE_B_BCD EQU $05
DEF TM_PRICE_A_BCD EQU $09
DEF TM_PRICE_S_BCD EQU $12

; --- Random item tier ramp ---------------------------------------------------
; Random_Item_Selection (engine/items/random_item_selection.asm): every stage,
; wild-area, Dojo and gym item ball. The tier widths out of 256 (pokeball,
; great, ultra; master is the rest) step up by round, the same round index as
; wild_area_levels (run progress / ROUND_BATTLES, clamped to LAST_ROUND), so
; early balls are stingier and round 7 on is the old fixed table (item_*_odds,
; still what the lobby healing clerk reads). A gym leader's TM adds
; GYM_ITEM_RARITY_BONUS (below) to its roll.
; Rows are rounds 0-8. Rarity bonuses cascade over these (home/rarity_class.asm).
; 2026-12-10: added; was 52/77/76/51 in every round. 2026-12-11: ultra ramps
; too (70 -> 76, the difference in great), since the ultra TMs (Ice Beam,
; Flamethrower, Thunder, Rock Slide, Toxic) are near master strength.
MACRO item_class_width_rows
	item_class_widths 60, 92, 70 ; master 34
	item_class_widths 59, 90, 71 ; 36
	item_class_widths 58, 88, 72 ; 38
	item_class_widths 57, 86, 73 ; 40
	item_class_widths 55, 83, 73 ; 45
	item_class_widths 54, 81, 74 ; 47
	item_class_widths 53, 79, 75 ; 49
	item_class_widths 52, 77, 76 ; 51, the old table
	item_class_widths 52, 77, 76 ; Victory Road, Elite Four, Endless
ENDM
; Witch prize b (PRIZE_RARITY_ITEM), added to every item tier roll for the rest
; of the run. 2026-12-10: was 51, the whole round-7 pokeball band.
DEF WITCH_ITEM_RARITY_BONUS EQU 34
; The gym leader's TM roll bonus (GymLeaderRandomItem), matched to the Witch's.
; Until 2026-12-22 it was the round's whole pokeball band (52-59), so a gym never
; gave a pokeball tier TM and always gave a good one. At 34 a gym gives pokeball
; 7-10% / great 34-39% / ultra 32-34% / master 19-25% by round (was 0 / 37-43 /
; 35-36 / 22-27). Master barely moves: the route rows alone give 14-20%.
DEF GYM_ITEM_RARITY_BONUS EQU WITCH_ITEM_RARITY_BONUS

; --- Reward Pokemon tier ramp --------------------------------------------------
; Random_Pokemon_Selection's class ladder (engine/pokemon/random_pokemon_selection.asm)
; when the class is rolled: stage reward balls, Reward Rooms and the bridge gift.
; Widths out of 256: pokeball, great (ultra is the rest; the stage ladder's
; masterball band, opened by a rarity bonus, stays 1 wide). Rows are run rounds
; 0-8, the same index as item_class_width_rows. The starter (Oak's Lab) keeps
; the fixed 128 / 102 / 26 row (pokeball_odds, rarity.asm); so do the salesman
; and the trader, which pick their class themselves, and the reduced-rarity
; challenge's reverse cascade (RewardClassWidthsDown).
; 2026-12-22: added (was 128 / 102 / 26 in every round). Early rounds are
; stingier and late rounds richer, with the same average over rounds 0-7 (one
; Reward Room each), so the run's total rarity is unchanged: ultra 8.6% in round
; 0 rising to 11.7% from round 7 (was 10.2%).
MACRO reward_class_width_rows
	reward_class_widths 136,  98 ; ultra 22
	reward_class_widths 134,  99 ; 23
	reward_class_widths 132, 100 ; 24
	reward_class_widths 130, 101 ; 25
	reward_class_widths 126, 103 ; 27
	reward_class_widths 124, 104 ; 28
	reward_class_widths 122, 105 ; 29
	reward_class_widths 120, 106 ; 30
	reward_class_widths 120, 106 ; Victory Road, Elite Four, Endless
ENDM
; Each row is the plain 3-class table (4 bytes) then the stage table (5 bytes).
DEF REWARD_ROW_STAGE EQU 4
DEF REWARD_ROW_SIZE EQU 9

; --- Lobby clerk (stat/TM) odds ----------------------------------------------
; Random_StatTM_Mart_Selection (engine/items/random_item_selection_mart.asm).
; Each slot is a stat item when a roll is below CLERK_STAT_SHARE, else a TM;
; then a second roll picks the class: a roll <= *_POKEBALL_ODDS is pokeball
; class, <= *_GREATBALL_ODDS great, <= *_ULTRABALL_ODDS ultra, else master.
; Cumulative thresholds out of 256 (a threshold t covers rolls 0..t).
DEF CLERK_STAT_SHARE EQU 128 ; 50% stat items, 50% TMs
; TMs: 30% / 35% / 25% / 10% (master = the S-grade TMs and Surf)
DEF CLERK_TM_POKEBALL_ODDS  EQU 76
DEF CLERK_TM_GREATBALL_ODDS EQU 76 + 90
DEF CLERK_TM_ULTRABALL_ODDS EQU 76 + 90 + 64
; Stat: vitamins 35% / HP Up, PP Up 25% / evolution stones 37% / Rare Candy 3%
DEF CLERK_STAT_POKEBALL_ODDS  EQU 88
DEF CLERK_STAT_GREATBALL_ODDS EQU 88 + 64
DEF CLERK_STAT_GREATBALL_ODDS_KANTO EQU 169 ; about 30% per stone in a 10-item stock
DEF CLERK_STAT_ULTRABALL_ODDS EQU 88 + 64 + 95

; --- Lobby sink prices ------------------------------------------------------
; BCD thousands bytes like the TM prices: $20 = Y20,000. Read by
; scripts/IndigoPlateauLobby.asm.
DEF SALESMAN_PRICE_POKEBALL_BCD EQU $05
DEF SALESMAN_PRICE_GREATBALL_BCD EQU $10
DEF SALESMAN_PRICE_ULTRABALL_BCD EQU $18
; Inclusive endpoints of the salesman/rental class roll (0..255).
DEF SALESMAN_CLASS_POKEBALL_MAX EQU $99
DEF SALESMAN_CLASS_GREATBALL_MAX EQU $99 + $5e
; Lobby Move Tutor fees, ordinary integers encoded by TutorMovePrices (bcd3).
; Independent of reusable TM prices; OFFLIST tutor moves use the F-tier fee.
; 2026-12-27: at least 25% under the TM tier; was 900/1800/2700/4500/9000/13500.
DEF MOVE_TUTOR_PRICE_F EQU 500
DEF MOVE_TUTOR_PRICE_D EQU 1500
DEF MOVE_TUTOR_PRICE_C EQU 2500
DEF MOVE_TUTOR_PRICE_B EQU 3500
DEF MOVE_TUTOR_PRICE_A EQU 6500
DEF MOVE_TUTOR_PRICE_S EQU 9000
; TRIPWIRE: each fee was set against the TM price in its row below. Changing any
; TM_PRICE_*_BCD fails the build until the fee is reviewed; then update the row.
; A lesson is one move for one Pokemon and a TM is reusable, so a fee must also
; stay at least 25% under its TM.
MACRO tutor_fee_set_against ; tier, TM price (BCD thousands) the fee was set against
	ASSERT TM_PRICE_\1_BCD == \2, \
		"TM_PRICE_\1_BCD changed: review MOVE_TUTOR_PRICE_\1, then update its tutor_fee_set_against row"
	ASSERT MOVE_TUTOR_PRICE_\1 * 4 <= ((TM_PRICE_\1_BCD >> 4) * 10 + (TM_PRICE_\1_BCD & $0F)) * 1000 * 3, \
		"MOVE_TUTOR_PRICE_\1 must be at least 25% under TM_PRICE_\1_BCD"
ENDM
	tutor_fee_set_against F, $01
	tutor_fee_set_against D, $02
	tutor_fee_set_against C, $04
	tutor_fee_set_against B, $05
	tutor_fee_set_against A, $09
	tutor_fee_set_against S, $12
; Cemetery resurrection NPC fees (CEMETERY_RESURRECTION_NPC_SPEC.md, D1): ordinary
; integers encoded with bcd3. Ironman brings back a fallen mon at the salesman's
; tier price + 25%, by the mon's rarity tier (Master and Uber pay the Ultra
; price); outside Ironman he revives a fainted party mon for a flat fee.
DEF RESURRECT_FEE_POKEBALL  EQU 6250
DEF RESURRECT_FEE_GREATBALL EQU 12500
DEF RESURRECT_FEE_ULTRABALL EQU 22500
DEF RESURRECT_REVIVE_FEE    EQU 3000
	ASSERT RESURRECT_FEE_ULTRABALL <= 99999
; The two high bytes of a 3-byte BCD money value, from a BCD-thousands byte:
; $TU -> $0T, $U0 (Y TU,000), as (high << 8) | middle for `ld de`/`ld bc`.
DEF SALESMAN_PRICE_POKEBALL_WORD  EQU ((SALESMAN_PRICE_POKEBALL_BCD >> 4) << 8) | ((SALESMAN_PRICE_POKEBALL_BCD & $0F) << 4)
DEF SALESMAN_PRICE_GREATBALL_WORD EQU ((SALESMAN_PRICE_GREATBALL_BCD >> 4) << 8) | ((SALESMAN_PRICE_GREATBALL_BCD & $0F) << 4)
DEF SALESMAN_PRICE_ULTRABALL_WORD EQU ((SALESMAN_PRICE_ULTRABALL_BCD >> 4) << 8) | ((SALESMAN_PRICE_ULTRABALL_BCD & $0F) << 4)
; Pickup fee uses the full level gain, with room for five displayed digits.
DEF DAYCARE_PRICE_PER_LEVEL EQU 175
	ASSERT MAX_LEVEL * DAYCARE_PRICE_PER_LEVEL <= 99999
; A circuit starts at 1 and ends at CHAMPION_BATTLECOUNT + 1 after the win.
; Leave room for every increment before EndlessContinue rebases both slots.
DEF DAYCARE_ELAPSED_CARRY_MAX EQU $ff - CHAMPION_BATTLECOUNT
; The Psychic's price is computed (Y1000 x (badges + 1)), not a literal here.

; --- Lobby NPC appearance odds ----------------------------------------------
; Chance out of 256 that each optional lobby resident is present on a lobby
; visit, rolled on every lobby entry. Debug 1 and Debug 2 (BIT_DEBUG_MODE)
; skip the roll and always show them. The Witch is still hidden for the
; Elite Four stretch, and the Psychic only ever appears when a gym is next.
; Rolled in custom_functions/witch_setup.asm (Witch) and
; engine/events/lobby_psychic.asm (the other four).
DEF LOBBY_WITCH_CHANCE EQU 85     ; ~1/3
; Replaces LOBBY_WITCH_CHANCE on visits where Challenge 11 is offerable
; (IsLegendaryBossOfferable), so legendary gym battles come up more often
; without making the witch commoner for every other challenge. 115 = ~45%
; (2026-10-22).
DEF LOBBY_WITCH_LEGENDARY_CHANCE EQU 115
; Out of 256: once the witch appears and Challenge 11 is offerable, she picks it
; outright this often (80% since 2026-10-22; was 192 = 75% from
; 2026-10-13). With the boost above, an eligible visit offers it ~37% of the
; time (was ~26%).
DEF LEGENDARY_BOSS_PRIORITY_CHANCE EQU 205
DEF LOBBY_PSYCHIC_CHANCE EQU 154  ; RETIRED 2026-10-09: the Psychic is always present on gym-next visits (gym choice)
DEF LOBBY_SALESMAN_CHANCE EQU 85  ; ~1/3
DEF LOBBY_TRADER_CHANCE EQU 85    ; ~1/3
DEF LOBBY_RENTAL_CHANCE EQU 85   ; same independent rate as other services
DEF LOBBY_TUTOR_CHANCE EQU 85     ; ~1/3
