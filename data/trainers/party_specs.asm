; Party specs: one record per (trainer class, wTrainerNo) saying how a team is
; built. Phase 2 of GYM_LEADER_EXPANSION_PLAN.md. Constants and the reasoning
; behind every field are in constants/party_spec_constants.asm.
;
; MIGRATION IS INCREMENTAL BY DESIGN. RogueBuildParty is consulted first and the
; existing authored/procedural paths in read_trainer_party.asm are the fallback,
; so a class may have specs for some wTrainerNo values and authored `db level,
; species` teams for the rest. A `dw 0` hole in a class's spec list means
; exactly that: no spec for this round, use the old path. That is what lets
; Phase 3 convert 19 characters one round at a time without a flag day.

; --- Moveset mixes ---------------------------------------------------------
; The "how many of each, at different gyms" control. Quotas are dealt to the
; slots that have no override STRONGEST SOURCE FIRST (MSRC_SET down to
; MSRC_LEARNSET), so when a row asks for more units than the team has slots, it
; is the weakest units that are dropped, never the curated sets. Any slot no
; quota reaches takes the row's fallback source.
;
; \1..\6 = quotas for MSRC_LEARNSET, MSRC_LEARNSET_FULL, MSRC_RANDOM,
;          MSRC_RANDOM_TM, MSRC_RANDOM_TM_ONLY, MSRC_SET - in MSRC_* order, so
;          the column and the constant cannot drift apart.
; \7      = set_tier_mask, which corpus grades MSRC_SET may draw from (0 = any)
; \8      = rank_row, a row of MoveRankWeightTable
; \9      = tm_cap, how many of a slot's four moves may be TM-ONLY moves under
;           MSRC_RANDOM_TM. A move that is both level-learnable and a TM does
;           not spend the cap, so tm_cap 4 makes it a fully unrestricted union.
; \10     = require_flags, \11 = forbid_flags (MOVEFLAG_* masks)
; \12     = fallback, an MSRC_* below MSRC_SET. Two jobs: the source of every
;           slot no quota reaches, and the source an MSRC_SET slot rolls when no
;           curated record fits this mon even after the level window widens
;           (see PartyGenApplySetMoveset). One column for both on purpose: "what
;           this row rolls when it has nothing more specific to say".
;
; The macro also records each row's quota total as QUOTA_SUM_OF_MIX_<row>, which
; gym_round_spec asserts against the team size of every round that uses it.
;
; ⚠ RGBDS's `\<digit>` substitution only reaches \1-\9 - `\10` parses as `\1`
; (parameter 1) followed by a LITERAL character "0", not as parameter 10. An
; earlier version of this macro wrote `dw \10` / `dw \11` directly and it
; assembled without error, silently emitting garbage (row 0's `\1` is 4, so
; `\10` rendered as the number 40, `\11` as 41) into every row's
; require_flags/forbid_flags - found 2026-09-10 while wiring up require_flags,
; by dumping the built ROM's actual table bytes against the source. `SHIFT 9`
; is the standard fix: it discards the first 9 arguments, so what was
; parameter 10 becomes \1 and what was parameter 11 becomes \2.
DEF NUM_MIX_ROWS_SEEN = 0
MACRO mix
	db \1, \2, \3, \4, \5, \6
	db \7, \8, \9
	DEF QUOTA_SUM_OF_MIX_{d:NUM_MIX_ROWS_SEEN} EQU \1 + \2 + \3 + \4 + \5 + \6
	SHIFT 9
	dw \1                   ; require_flags (was param 10)
	dw \2                   ; forbid_flags  (was param 11)
	ASSERT \3 < MSRC_SET, "a mix's fallback must be a rollable source below MSRC_SET"
	db \3                   ; fallback      (was param 12)
	DEF NUM_MIX_ROWS_SEEN += 1
ENDM
DEF MIX_ENTRY_SIZE EQU 14
DEF MIX_FALLBACK_OFFSET EQU 13

; --- The difficulty grid (Phase 5) -----------------------------------------
; Thirteen rows: three trainer KINDS by four BANDS, plus a sets-only row for the
; Elite Four. Every kind uses the same bands, the ones the gym leader's species
; pools use (GYM_BAND_ROUNDS, data/trainers/band_pools.asm):
;
;   kind \ band        gyms 1-2       gyms 3-4       gyms 5-6       gyms 7-8
;   route trainer      ROUTE_EARLY    ROUTE_MID      ROUTE_LATE     ROUTE_FINAL
;   final route / gym  TRAINER_EARLY  TRAINER_MID    TRAINER_LATE   TRAINER_FINAL
;   gym leader         GYM_EARLY      GYM_MID        GYM_LATE       ELITE
;   mini-boss / rival  (the gym leader row of the same band)
;
;   Elite Four         E4_SETS at every tier
;
; A roster trainer's band is the band of the gym it is fought on the way to
; (RogueBandIndex). <KIND>_BAND<n>_MIX below is the ONE place a band's row is
; named: gym_round_spec reads the GYM ones for the leader's own spec, and
; RosterMixByKindAndBand / GymMixByBand (rogue_build_party.asm) are generated
; from them, so no two readers can disagree about a band.
;
; MIX_GAMBLER is outside the grid: Gambler's Paradise (party roster Phase 6). Every
; slot takes a TIER_GAMBLER set, i.e. its species' row in PARTY_ROSTER.md's
; Gamblers Sets table, keyed on the species actually FIELDED (after evolution).
; RogueRosterMixId returns it for the GAMBLER class. Its quota of 6 is meant for
; every slot: a smaller team just leaves the extra units unplaced.
;
; MIX_CUP_LASS is outside the grid too: the Cup Lass resident (CUP_LASS_PLAN.md).
; The Gambler's row with her own bit: every slot takes a TIER_CUP_LASS set, her
; species' row in PARTY_ROSTER.md's CupLass Sets table. RogueRosterMixId returns
; it for a LASS fought as a resident (BIT_MONEY_MATCH_ACTIVE); route Lasses keep
; the grid.
;
; MIX_ELITE keeps its Phase 2 name rather than becoming MIX_GYM_FINAL: it is
; referenced by name in a dozen comments and five tests, and the
; genuinely-Elite-Four row is MIX_E4_SETS.
	const_def
	const MIX_ROUTE_EARLY     ; 0
	const MIX_ROUTE_MID       ; 1
	const MIX_ROUTE_LATE      ; 2
	const MIX_ROUTE_FINAL     ; 3
	const MIX_TRAINER_EARLY   ; 4
	const MIX_TRAINER_MID     ; 5
	const MIX_TRAINER_LATE    ; 6
	const MIX_TRAINER_FINAL   ; 7
	const MIX_GYM_EARLY       ; 8
	const MIX_GYM_MID         ; 9
	const MIX_GYM_LATE        ; 10
	const MIX_ELITE           ; 11
	const MIX_E4_SETS         ; 12
	const MIX_GAMBLER         ; 13
	const MIX_CUP_LASS        ; 14
DEF NUM_MOVESET_MIXES EQU const_value

; Bands. A band is GYM_BAND_ROUNDS consecutive gyms; the leader's species pools
; (Ace/Fod/Off<band>) and every kind's moveset row are keyed on it.
DEF GYM_BAND_ROUNDS     EQU 2
DEF NUM_GYM_BANDS       EQU 4
DEF ROUTE_BAND1_MIX     EQU MIX_ROUTE_EARLY   ; gyms 1-2
DEF ROUTE_BAND2_MIX     EQU MIX_ROUTE_MID     ; gyms 3-4
DEF ROUTE_BAND3_MIX     EQU MIX_ROUTE_LATE    ; gyms 5-6
DEF ROUTE_BAND4_MIX     EQU MIX_ROUTE_FINAL   ; gyms 7-8
DEF TRAINER_BAND1_MIX   EQU MIX_TRAINER_EARLY
DEF TRAINER_BAND2_MIX   EQU MIX_TRAINER_MID
DEF TRAINER_BAND3_MIX   EQU MIX_TRAINER_LATE
DEF TRAINER_BAND4_MIX   EQU MIX_TRAINER_FINAL
DEF GYM_BAND1_MIX       EQU MIX_GYM_EARLY
DEF GYM_BAND2_MIX       EQU MIX_GYM_MID
DEF GYM_BAND3_MIX       EQU MIX_GYM_LATE
DEF GYM_BAND4_MIX       EQU MIX_ELITE

; READING THE ROWS: a row is "these few units, then the fallback for every
; other slot". Quotas are dealt strongest source first and the fallback fills
; whatever is left, so a row says the same thing to a 2-mon team and a 6-mon
; one, and no unit depends on the team reaching some size. Rule of thumb, held
; by tests (test_difficulty_grid.py): a row's quota total fits the SMALLEST team
; its band fields - roster sizes come from data/balance/trainer_levels.asm, gym
; sizes from GYM_R<n>_MONS (also asserted at build time in gym_round_spec).
;
;   ROUTE_EARLY    vanilla learnset
;   ROUTE_MID      1 random, rest learnset
;   ROUTE_LATE     1 random+TM (tm_cap 1), 1 random, rest learnset
;   ROUTE_FINAL    2 random+TM (tm_cap 1), 1 random, rest learnset
;                  Route rows fall back to the VANILLA learnset, never the full
;                  one: MSRC_LEARNSET_FULL draws uniformly from every level-up
;                  move, so it is variety, not difficulty, and can come out
;                  softer than the four most recent moves.
;   TRAINER_EARLY  all random                          (unchanged: the old "3
;                  random" on teams that never exceed 3)
;   TRAINER_MID    1 random+TM, rest random            (the old row's TM slot
;                  only reached a 6th mon, which rounds 3-5 never field)
;   TRAINER_LATE   1 curated set, 1 random+TM, rest random (NORMAL preference
;                  since the 2026-10-27 rebalance; TRAINER_FINAL stays HARD)
;   TRAINER_FINAL  1 curated set, rest random+TM       (the old rounds 6-8 row,
;                  with its set always landing; sets now NORMAL or HARD so the
;                  curated mon is no softer than its random+TM teammates)
;   GYM_EARLY  2 mons: ace set (BAD only), one full learnset. Most gym 1-2 aces
;              have no Bad set at levels 11-18, so the fallback is the plain
;              level-up roll, keeping the opening gyms soft.
;   GYM_MID    3 mons: ace set (NORMAL only), one random, one random+TM, all on
;              RANK_ROW_NORMAL with tm_cap 2.
;   GYM_LATE   4 mons: two sets (NORMAL or HARD), one random+TM, one TM-only
;              (TMs up to tm_cap, then learned moves; see MSRC_RANDOM_TM_ONLY).
;   ELITE      5-6 mons: three sets (HARD or ELITE), one random+TM, one
;              TM-only; gym 8's sixth mon takes the random+TM fallback.
;
; THE LADDER. rank_row never falls band to band within a kind:
;
;   band       gyms 1-2  gyms 3-4  gyms 5-6  gyms 7-8
;   route      BAD       EASY      NORMAL    HARD
;   trainer    EASY      NORMAL    NORMAL    HARD
;   leader     NORMAL    NORMAL    HARD      ELITE
;
; Routes sit between the gyms on either side of them: a band's route is no
; softer than the previous band's gym trainers and no harder than its own
; leader. Gyms 3-4 routes stay on EASY, just under the gym 2 leader, so the
; step from gym 2 to the gym 3-4 trainers is not doubled up on the routes.
; Within a band, route <= trainer <= leader, and where two of them share a
; rank_row the tougher one names a stronger source (route FINAL random+TM vs
; trainer FINAL curated set). All of this is held by test_difficulty_grid.py. It is deliberately NOT the lever
; AITierByRound pulls - that one scales how well the AI uses a moveset, this
; one scales what is in the moveset.
;
; Selfdestruct and Explosion use ordinary level-up eligibility and TM gates.
MovesetMixTable::
	table_width MIX_ENTRY_SIZE, MovesetMixTable
	;   learn full rand rTM TMonly set  tier_mask                rank_row        tm_cap require         forbid              fallback
	mix     0,   0,   0,   0,  0,   0,  0,                       RANK_ROW_BAD,    0,   0,              0,                  MSRC_LEARNSET       ; ROUTE_EARLY
	mix     0,   0,   1,   0,  0,   0,  0,                       RANK_ROW_EASY,   0,   0,              0,                  MSRC_LEARNSET       ; ROUTE_MID
	mix     0,   0,   1,   1,  0,   0,  0,                       RANK_ROW_NORMAL, 1,   0,              0,                  MSRC_LEARNSET       ; ROUTE_LATE
	mix     0,   0,   1,   2,  0,   0,  0,                       RANK_ROW_HARD,   1,   0,              0,                  MSRC_LEARNSET       ; ROUTE_FINAL
	mix     0,   0,   0,   0,  0,   0,  0,                       RANK_ROW_EASY,   0,   0,              0,                  MSRC_RANDOM         ; TRAINER_EARLY
	mix     0,   0,   0,   1,  0,   0,  0,                       RANK_ROW_NORMAL, 2,   0,              0,                  MSRC_RANDOM         ; TRAINER_MID
	mix     0,   0,   0,   1,  0,   1,  TIER_EASY | TIER_NORMAL, RANK_ROW_NORMAL, 2,   0,              0,                  MSRC_RANDOM         ; TRAINER_LATE
	mix     0,   0,   0,   0,  0,   1,  TIER_NORMAL | TIER_HARD, RANK_ROW_HARD,   3,   0,              0,                  MSRC_RANDOM_TM      ; TRAINER_FINAL
	mix     0,   1,   0,   0,  0,   1,  TIER_BAD,                RANK_ROW_NORMAL, 2,   0,              0,                  MSRC_RANDOM         ; GYM_EARLY
	mix     0,   0,   1,   1,  0,   1,  TIER_NORMAL,             RANK_ROW_NORMAL, 2,   0,              0,                  MSRC_RANDOM         ; GYM_MID
	mix     0,   0,   0,   1,  1,   2,  TIER_NORMAL | TIER_HARD, RANK_ROW_HARD,   3,   0,              0,                  MSRC_RANDOM_TM      ; GYM_LATE
	mix     0,   0,   0,   1,  1,   3,  TIER_HARD | TIER_ELITE,  RANK_ROW_ELITE,  4,   MOVEFLAG_SLEEP, 0,                  MSRC_RANDOM_TM      ; ELITE
	mix     0,   0,   0,   0,  0,   5,  TIER_ELITE,              RANK_ROW_ELITE,  4,   MOVEFLAG_SLEEP, 0,                  MSRC_RANDOM_TM      ; E4_SETS
	mix     0,   0,   0,   0,  0,   6,  TIER_GAMBLER,            RANK_ROW_HARD,   3,   0,              0,                  MSRC_RANDOM_TM      ; GAMBLER
	mix     0,   0,   0,   0,  0,   6,  TIER_CUP_LASS,           RANK_ROW_HARD,   3,   0,              0,                  MSRC_RANDOM_TM      ; CUP_LASS
	assert_table_length NUM_MOVESET_MIXES

; --- Slot override field widths --------------------------------------------
; Bytes consumed by each BIT_POVR_* field, in bit order. The parser walks bits
; 0..NUM_POVR_FIELDS-1 and consumes this many bytes per set bit, so adding a
; field is one const in party_spec_constants.asm plus one row here.
PartySpecOverrideFieldWidths::
	table_width 1, PartySpecOverrideFieldWidths
	db 2 ; BIT_POVR_SPECIES - species, form spec
	db 1 ; BIT_POVR_LEVEL   - absolute level
	db 1 ; BIT_POVR_SOURCE  - MSRC_*
	db 4 ; BIT_POVR_MOVES   - four literal move ids
	db 1 ; BIT_POVR_TYPE    - required type
	db 1 ; BIT_POVR_RARITY  - required rarity tier
	db 1 ; BIT_POVR_POOL    - pool id
	db 1 ; BIT_POVR_SETTIER - TIER_* mask
	assert_table_length NUM_POVR_FIELDS

; --- Spec records ----------------------------------------------------------
; \1 = n_mons (1..PARTY_LENGTH), \2 = base level, \3 = per-slot level step
; (signed), \4 = pool id, \5 = mix id, \6 = BIT_PSPEC_* flags
MACRO party_spec
	db \1, \2, \3, \4, \5, \6
ENDM
DEF PARTY_SPEC_HEADER_SIZE EQU 6

; \1 = slot index (0-based), \2 = BIT_POVR_* flags. The optional bytes the flags
; name follow immediately, IN BIT ORDER.
MACRO slot_override
	db \1, \2
ENDM

; --- Mix-only pseudo-specs (Phase 5) ---------------------------------------
; One spec record per MovesetMixTable row, carrying NOTHING but the mix id.
;
; RogueApplyMixToParty re-uses the whole Phase 2 source-assignment and moveset
; machinery on a party that some OTHER path already built - GetRandRoster's
; rarity-class roll. That machinery reads
; the mix id, the BIT_PSPEC_* flags and the slot-override list back out of a
; spec record through wPartyGenSpecPtr, so the cheapest way to drive it is to
; hand it a real record that happens to describe nothing else.
;
; Every field but the mix id is zero and is genuinely unread on this path:
;
;   n_mons       superseded by wPartyGenNMons, which RogueApplyMixToParty sets
;                from wEnemyPartyCount (the party already exists, so the count
;                is a measurement rather than an instruction)
;   base, step   levels are already final; the applier reads each mon's own
;                MON_LEVEL into wCurEnemyLevel instead
;   pool         no species is rolled
;   flags        0, so no ACE_LAST claim and no NO_DUPES retry
;   overrides    PARTY_SPEC_OVERRIDES_END immediately - there are none
;
; 7 bytes x NUM_MOVESET_MIXES. Generated by FOR rather than written out, so a
; new mix row cannot be added without its pseudo-spec appearing with it.
DEF MIX_ONLY_SPEC_SIZE EQU PARTY_SPEC_HEADER_SIZE + 1

MixOnlySpecs::
	table_width MIX_ONLY_SPEC_SIZE, MixOnlySpecs
	FOR m, NUM_MOVESET_MIXES
	party_spec 0, 0, 0, 0, m, 0
	db PARTY_SPEC_OVERRIDES_END
	ENDR
	assert_table_length NUM_MOVESET_MIXES


; ===========================================================================
; Phase 3: every gym leader and Elite Four member gets full round coverage.
;
; WHY FULL COVERAGE IS MANDATORY, not a nicety. InitGymBattle picks
; wTrainerNo = (round - 1) * 3 + 1 + rand(3), so a class wired into gym
; rotation is asked for all 24 values. RogueBuildParty declines any round with
; no spec and control falls into the TrainerDataPointers lookup, whose
; .SkipTrainer scans forward through wTrainerNo - 1 terminators - past the end
; of a short class's data and into the NEXT class's. Measured 2026-09-10:
; wTrainerNo 2 on a class with one authored team produced a level-53 Bruno
; party. So partial coverage is worse than none, and Phase 7 cannot wire a
; leader into rotation until its coverage is complete.
;
; THE SHAPE, three levels:
;
;   round    1..8, from wBattleCount / ROUND_BATTLES. Sets team size and levels.
;   variant  three per round, the rand(3).
;   wTrainerNo = (round - 1) * 3 + variant + 1, variants A/B/C = 0/1/2.
;
; GYM LEADERS (banded design, 2026-09-29, see gym_round_spec below): the three
; variants of a round share ONE record, and the ace is rolled from the band's
; ace pool rather than pinned. The variant now only moves the off-type mon to a
; different slot. Until then each variant pinned a different signature ace
; (A primary, B none, C secondary); the ace pool replaces that with a list the
; designer controls directly.
;
; NO wTrainerNo 1 HOLE ANY MORE. Until 2026-09-29 round 1 variant A was a
; `dw 0` on every gym leader, so a third of gym 1 fights used the old authored
; team in data/trainers/parties.asm. The gym leaders now follow the Elite Four
; (below): a full 24-entry list, so RogueBuildParty never declines for any
; wTrainerNo InitGymBattle hands out and the .SkipTrainer landmine above cannot
; fire. The authored leader teams were unreachable and are gone: each leader's
; parties.asm block is a one-byte spec_covered_stub (2026-10-07), except
; GiovanniData, whose sets 25-27 are past the end of his list.
;
; THE ELITE FOUR HAVE NO HOLE (Trainer Revamp, 2026-09-23). The seven E4
; classes and the Champion rival cover wTrainerNo 1 with a spec too, because
; their authored round-1 team was the same fixed 4-5 mon list on every run - the
; "E4 teams aren't random" report. Their authored data in parties.asm was
; unreachable and is now a spec_covered_stub. The .SkipTrainer landmine above cannot fire for them either way:
; a full list means RogueBuildParty never declines.
;
; POOLS ARE GATED BY SPECIES GROUPS, aces included: a gym ace is a pool draw,
; so its Johto/Warp entries drop out of a run that has not unlocked them. That
; is why every Kanto leader's Ace list keeps at least one Kanto entry. An E4
; ace is still a pin and, like an authored team, shows exactly what was written.
; ===========================================================================

DEF NUM_ROUND_VARIANTS EQU 3        ; InitGymBattle's own `ld c, 3`
DEF NUM_GYM_ROUNDS     EQU 8
DEF NUM_GYM_TEAMS      EQU NUM_GYM_ROUNDS * NUM_ROUND_VARIANTS
ASSERT NUM_GYM_TEAMS == 24, "GiovanniData (parties.asm) holds 24 placeholder sets before his authored 25-27"
DEF NUM_E4_TIERS       EQU 4        ; InitElite4Battle, wBattleCount E4_FIRST_BATTLECOUNT..+3 (69..72)
DEF NUM_E4_TEAMS       EQU NUM_E4_TIERS * NUM_ROUND_VARIANTS

; Every gym leader shares one team-size and level curve. MEASURED from the
; eight shipped Kanto rosters rather than invented - all eight are identical
; round for round, which is what makes one shared curve the right answer:
;
;   round    1     2     3     4     5     6     7     8
;   mons     2     2     3     3     4     4     5     6
;   levels 12-14 18-21 18-24 24-29 37-43 37-43 40-47 42-50
;
; base + slot * step reproduces both endpoints exactly on every round but 4,
; which lands 25-29 against the authored 24-29.
;
; The table above is the ORIGINAL shipped curve. The live values are the
; GYM_R<round>_* constants in constants/balance_constants.asm; tune them there.
DEF GYM_SPEC_FLAGS EQU (1 << BIT_PSPEC_NO_DUPES) | (1 << BIT_PSPEC_ACE_LAST)

; BANDED DESIGN (BALANCE_PHASE5_PLAN.md workstream F, 2026-09-29). Rounds are
; grouped into bands of GYM_BAND_ROUNDS (gyms 1-2, 3-4, 5-6, 7-8), and each band
; has three pools per leader in data/trainers/band_pools.asm:
;
;   Ace<band>  the LAST slot rolls from it, via a BIT_POVR_POOL override. Its
;              entries are POOL_FORM_KEEP, so the ace is used as written.
;   Fod<band>  the spec's own pool: every other slot, evolved by level.
;   Off<band>  from band 2: a BIT_POVR_POOL override on PARTY_GEN_OFFTYPE_SLOT.
;              One slot per team draws from it, and a fodder slot that finds
;              every on-type species taken falls back to it.
;
; The round variants no longer differ in the record: all three wTrainerNo of a
; round point at ONE record per round. The off-type mon's POSITION still
; differs by variant, because PartyGenSlotPoolId derives it from wTrainerNo.
; This replaced 23 records per leader (4.6 KB for the 17) with 8.
;
; The band also picks the moveset row, through GYM_BAND<n>_MIX (defined with
; the mix ids above), and the band's row must fit every team in the band: its
; quota total may not exceed the round's team size, or a unit would be dropped.
; GYM_BAND_ROUNDS and NUM_GYM_BANDS are defined with the mix ids too, because
; every trainer kind's band is cut on them, not only the leader's.
ASSERT NUM_GYM_BANDS * GYM_BAND_ROUNDS == NUM_GYM_ROUNDS, \
	"NUM_GYM_BANDS bands of GYM_BAND_ROUNDS rounds must cover every gym round"

; Which bands have an Ace / Off-type pool: BAND_POOL_PASS 3 defines
; BAND_HAS_<Char>_<Ace|Fod|Off><band> for every pool in band_pools.asm. It has
; to run here, because pools.asm (the POOL_BAND_* ids) is assembled after this
; file, too late for an IF.
INCLUDE "data/trainers/band_pool_macros.asm"
DEF BAND_POOL_PASS = 3
INCLUDE "data/trainers/band_pools.asm"

; One banded round record, for any trainer kind on PARTY_ROSTER.md's pools
; (party roster Phase 2, 2026-10-07; gym leaders were the only kind before).
;
; \1 = character prefix: the label prefix and the pool-name prefix
;      (POOL_BAND_<Char>_<Ace|Fod|Off><band>)
; \2 = curve prefix: team size and levels come from <curve><round>_MONS /
;      _BASE / _STEP in constants/balance_constants.asm (GYM_R, and the kinds
;      the later phases add)
; \3 = round (indexes the curve), \4 = band (picks the pools)
; \5 = mix id, \6 = BIT_PSPEC_* flags
; \7, \8 = optional: a species and form spec PINNED in the last slot instead
;      of an Ace pool (the rival's starter placeholder)
;
; Every slot draws from Fod<band>. The other two lists are optional per band,
; exactly as the doc writes them:
;   Ace<band>  present: the last slot is a BIT_POVR_POOL override on it, as
;              before. Absent (and no pin): no last-slot override, and
;              BIT_PSPEC_ACE_LAST is cleared, so every slot is fodder and the
;              mix deals its quotas over the whole team.
;   AceR<rnd>  a per-round ace list (the doc's `- Aces (round r):`, gym leaders
;              only, 2026-10-25). Wins over Ace<band> for that one round, so a
;              band's two rounds can field different aces: one list cannot be
;              fair at both the gym 1 ace level and the gym 2 one.
;   Off<band>  present: a BIT_POVR_POOL override on PARTY_GEN_OFFTYPE_SLOT.
;              Absent: none. Gym leaders have no Off1, which is what the old
;              `IF _band >= 2` encoded.
MACRO banded_round_spec
	DEF _rnd = \3
	DEF _band = \4
	DEF _n = \2{d:_rnd}_MONS
	DEF _bl = \2{d:_rnd}_BASE
	DEF _st = \2{d:_rnd}_STEP
	DEF _mix = \5
	ASSERT QUOTA_SUM_OF_MIX_{d:_mix} <= _n, \
		"\1 round {d:_rnd}: mix {d:_mix} deals {d:QUOTA_SUM_OF_MIX_{d:_mix}} units to a {d:_n}-mon team"
	ASSERT DEF(BAND_HAS_\1_Fod{d:_band}), "\1 band {d:_band} has no Fodder pool in PARTY_ROSTER.md"
	DEF _flags = \6
	IF _NARG >= 7
	DEF _ace = 2                        ; pinned species
	ELIF DEF(BAND_HAS_\1_AceR{d:_rnd})
	DEF _ace = 3                        ; this round's own Ace pool
	ELIF DEF(BAND_HAS_\1_Ace{d:_band})
	DEF _ace = 1                        ; Ace pool
	ELSE
	DEF _ace = 0                        ; ace-less band
	DEF _flags = _flags & ~(1 << BIT_PSPEC_ACE_LAST)
	ENDC
	party_spec _n, _bl, _st, POOL_BAND_\1_Fod{d:_band}, _mix, _flags
	IF _ace == 2
	slot_override _n - 1, 1 << BIT_POVR_SPECIES
	db \7, \8
	ELIF _ace == 1
	slot_override _n - 1, 1 << BIT_POVR_POOL
	db POOL_BAND_\1_Ace{d:_band}
	ELIF _ace == 3
	slot_override _n - 1, 1 << BIT_POVR_POOL
	db POOL_BAND_\1_AceR{d:_rnd}
	ENDC
	IF DEF(BAND_HAS_\1_Off{d:_band})
	slot_override PARTY_GEN_OFFTYPE_SLOT, 1 << BIT_POVR_POOL
	db POOL_BAND_\1_Off{d:_band}
	ENDC
	db PARTY_SPEC_OVERRIDES_END
ENDM

; \1 = label prefix (also the pool-name prefix), \2 = round 1..8, \3 = extra
; spec flags applied from round 7 on. The gym leader's banded_round_spec: the
; GYM_R curve, the band cut on GYM_BAND_ROUNDS and the GYM_BAND<n>_MIX row.
MACRO gym_round_spec
	DEF _grnd = \2
	DEF _gband = (_grnd - 1) / GYM_BAND_ROUNDS + 1
	DEF _gflags = GYM_SPEC_FLAGS
	IF _grnd >= 7
	DEF _gflags = _gflags | (\3)
	ENDC
	banded_round_spec \1, GYM_R, _grnd, _gband, GYM_BAND{d:_gband}_MIX, _gflags
ENDM

; \1 = label prefix. The 24-entry pointer list: every wTrainerNo points at its
; round's record, wTrainerNo 1 included (the authored-team hole was removed
; 2026-09-29, so gym 1 always uses the banded pools).
MACRO gym_leader_pointers
\1Specs::
	db NUM_GYM_TEAMS
	FOR t, 1, NUM_GYM_TEAMS + 1
	DEF _r = (t - 1) / NUM_ROUND_VARIANTS + 1
	dw \1Round{d:_r}
	ENDR
ENDM

; \1 = label prefix, \2 = extra spec flags from round 7 on.
MACRO gym_leader_records
	FOR r, 1, NUM_GYM_ROUNDS + 1
\1Round{d:r}:
	gym_round_spec \1, r, \2
	ENDR
ENDM

; The Elite Four grid is FOUR tiers, not eight rounds: InitElite4Battle derives
; the tier linearly from wBattleCount E4_FIRST_BATTLECOUNT..+3 (69-72) rather
; than from the round grid gym leaders use, so an E4-only character needs 12
; teams and asking it for 24
; is a bug, not extra headroom. Six mons (was five), levels 52-62 at tier 1
; through 55-65 at tier 4: the ace at tier 4 lands on 65, the Champion rival's
; ace level, which is what Champion Lance draws (ChampionsRoom.asm, wTrainerNo
; 10-12). The base moved from 52 + tier to 51 + tier along with the sixth slot so
; the ace stayed within one level of the shipped rosters' 62.
;
DEF E4_TEAM_SIZE EQU 6

; The E4_T curve banded_round_spec reads (<curve><tier>_MONS/_BASE/_STEP): six
; mons, slot 0 at E4_BASE_LEVEL + tier, E4_LEVEL_STEP per slot.
FOR t, 1, NUM_E4_TIERS + 1
	DEF E4_T{d:t}_MONS EQU E4_TEAM_SIZE
	DEF E4_T{d:t}_BASE EQU E4_BASE_LEVEL + t
	DEF E4_T{d:t}_STEP EQU E4_LEVEL_STEP
ENDR

; Party roster Phase 7a (2026-10-07): each member is ONE band of
; PARTY_ROSTER.md pools (<Member>_Ace1 / _Fod1), so the three variants of a
; tier share one record, \1Tier<t>, as a gym round's do. The ace is drawn
; from Ace1 every fight; until now variant A pinned one ace, C another and B
; had none.
;
; Every slot is on MIX_E4_SETS, the "sets only, ELITE mask" row: each slot draws
; a curated set. A species with no TIER_ELITE record near its level tries its
; TIER_HARD records (PartyGenApplyMoveset), then falls back to the row's
; MSRC_RANDOM_TM under RANK_ROW_ELITE. There is no tier ladder
; in the row: the four tiers are within three levels, so the ladder lives in the
; levels instead.
MACRO e4_member_pointers
\1Specs::
	db NUM_E4_TEAMS
	FOR t, 1, NUM_E4_TEAMS + 1      ; no wTrainerNo 1 hole - see above
	DEF _e4t = (t - 1) / NUM_ROUND_VARIANTS + 1
	dw \1Tier{d:_e4t}
	ENDR
ENDM

; \1 = member prefix (its PARTY_ROSTER.md block).
MACRO e4_member_records
	FOR t, 1, NUM_E4_TIERS + 1
\1Tier{d:t}:
	banded_round_spec \1, E4_T, t, 1, MIX_E4_SETS, GYM_SPEC_FLAGS
	ENDR
ENDM

; Per-class spec lists. wTrainerNo is 1-based, so entry i serves wTrainerNo
; i + 1. A wTrainerNo of 0, one past the count, or a `dw 0` hole all mean "no
; spec, use the authored path".
;
; Keyed by the class CONSTANT rather than written out as 61 positional rows on
; purpose: assert_table_length proves this table has NUM_TRAINERS entries but
; cannot see a row sitting at the wrong index, which is this repo's documented
; misaligned-table failure mode. Matching on `n == BROCK` is immune to it, and
; stays correct if the class ids are ever renumbered.
PartySpecPointers::
	table_width 2, PartySpecPointers
FOR n, 1, NUM_TRAINERS + 1
	IF n == BROCK
	dw BrockSpecs
	ELIF n == MISTY
	dw MistySpecs
	ELIF n == LT_SURGE
	dw LtSurgeSpecs
	ELIF n == ERIKA
	dw ErikaSpecs
	ELIF n == KOGA
	dw KogaSpecs
	ELIF n == BLAINE
	dw BlaineSpecs
	ELIF n == SABRINA
	dw SabrinaSpecs
	ELIF n == GIOVANNI
	dw GiovanniSpecs
	ELIF n == FALKNER
	dw FalknerSpecs
	ELIF n == BUGSY
	dw BugsySpecs
	ELIF n == WHITNEY
	dw WhitneySpecs
	ELIF n == MORTY
	dw MortySpecs
	ELIF n == CHUCK
	dw ChuckSpecs
	ELIF n == JASMINE
	dw JasmineSpecs
	ELIF n == PRYCE
	dw PryceSpecs
	ELIF n == CLAIR
	dw ClairSpecs
	ELIF n == JANINE
	dw KogaSpecs                        ; Janine shares Koga's pools (PARTY_ROSTER.md)
	ELIF n == WILL
	dw WillSpecs
	ELIF n == KAREN
	dw KarenSpecs
	ELIF n == KOGA_E4
	dw KogaE4Specs
	ELIF n == LORELEI
	dw LoreleiSpecs
	ELIF n == BRUNO
	dw BrunoSpecs
	ELIF n == AGATHA
	dw AgathaSpecs
	ELIF n == LANCE
	dw LanceSpecs
	ELIF n == RIVAL3
	dw Rival3Specs
	ELIF n == PROF_OAK
	dw ProfOakSpecs
	ELIF n == JESSIE_JAMES
	dw JessieJamesSpecs
	ELIF n == PSYCHIC_TR
	dw PsychicSpecs
	ELIF n == BURGLAR
	dw BurglarSpecs
	ELIF n == NURSE_JOY
	dw NurseJoySpecs
	ELIF n == OFFICER_JENNY
	dw OfficerJennySpecs
	ELIF n == RIVAL_MINIBOSS
	dw RivalMiniBossSpecs
	ELIF n == GIOVANNI_MINIBOSS
	dw GiovanniMiniBossSpecs
	ELIF n == KARATE_MINIBOSS
	dw KarateMiniBossSpecs
	ELIF n == RED_MINIBOSS
	dw RedMiniBossSpecs
	ELIF n == GREEN_MINIBOSS
	dw GreenMiniBossSpecs
	ELIF n == RED_CHAMPION
	dw RedChampionSpecs
	ELIF n == GREEN_CHAMPION
	dw GreenChampionSpecs
	ELIF n == CYNTHIA
	dw CynthiaSpecs
	ELIF n == CYNTHIA_CHAMPION
	dw GreenChampionSpecs               ; the same record: who she draws is ProtagonistDrawMon's
	ELSE
	dw 0
	ENDC
ENDR
	assert_table_length NUM_TRAINERS

; ---------------------------------------------------------------------------
; Falkner. His rounds are banded like everyone's.
;
; FalknerSpec2/3 below are the two specs Phase 2 built and verified against the
; running ROM. No (class, wTrainerNo) reaches them any more (until 2026-09-29
; they were Falkner's round 1 B and C); they stay as TEST FIXTURES, built via
; RogueBuildPartyFromSpecPtr, because they exercise a species pin, a level pin,
; literal moves and the uber flag that no shipping record uses. They are also
; still the clearest reading of the record format.
;
; Note the override fields appear in BIT ORDER (species, level, moves) - the
; parser consumes them that way, so a different order silently misreads.
; ---------------------------------------------------------------------------
	gym_leader_pointers Falkner
	gym_leader_records  Falkner, 0

FalknerSpec2:
	party_spec 3, 13, 1, POOL_FALKNER, MIX_GYM_EARLY, \
	           (1 << BIT_PSPEC_NO_DUPES) | (1 << BIT_PSPEC_ACE_LAST)
	slot_override 2, (1 << BIT_POVR_SPECIES) | (1 << BIT_POVR_LEVEL) | (1 << BIT_POVR_MOVES)
	db PIDGEOT, POOL_FORM_BASE                                ; BIT_POVR_SPECIES
	db 17                                                     ; BIT_POVR_LEVEL
	db WING_ATTACK, SAND_ATTACK, QUICK_ATTACK, AGILITY        ; BIT_POVR_MOVES
	db PARTY_SPEC_OVERRIDES_END

; Identical to FalknerSpec2's pool and flags EXCEPT for BIT_PSPEC_ALLOW_UBER,
; and with no slot overrides so every slot rolls. It exists so the uber filter
; is tested from both sides rather than only in the direction that passes when
; the filter is broken. A filter that always rejected, or always accepted,
; fails one of the pair.
;
; The flag has no gameplay effect here any more: FalknerPool's MEWTWO was a
; fixture for this same test and Phase 3 removed it, as the Phase 2 handoff
; asked. test_uber_filter_reads_the_spec_flag drives PartyGenPoolCandidateOk
; directly with wCurPartySpecies written by hand, so it never needed the pool
; entry - only this flags byte. SabrinaSpecs is where ALLOW_UBER is real
; content instead.
FalknerSpec3:
	party_spec 3, 13, 1, POOL_FALKNER, MIX_GYM_EARLY, \
	           (1 << BIT_PSPEC_ALLOW_UBER)
	db PARTY_SPEC_OVERRIDES_END

; ---------------------------------------------------------------------------
; The eight Kanto gym leaders. Their pools are data/trainers/band_pools.asm
; (Brock_Ace1 .. Giovanni_Off4); the only argument left here is the extra spec
; flags from round 7, 0 for everyone since no gym pool lists an uber.
; ---------------------------------------------------------------------------
	gym_leader_pointers Brock
	gym_leader_records  Brock, 0

	gym_leader_pointers Misty
	gym_leader_records  Misty, 0

	gym_leader_pointers LtSurge
	gym_leader_records  LtSurge, 0

	gym_leader_pointers Erika
	gym_leader_records  Erika, 0

	gym_leader_pointers Koga
	gym_leader_records  Koga, 0

	gym_leader_pointers Blaine
	gym_leader_records  Blaine, 0

	gym_leader_pointers Sabrina
	gym_leader_records  Sabrina, 0

; GiovanniData carries 27 authored teams, three more than the 24 a gym leader
; can be asked for. wTrainerNo 25-27 are unreachable through InitGymBattle and
; stay authored; nothing here touches them.
	gym_leader_pointers Giovanni
	gym_leader_records  Giovanni, 0

; ---------------------------------------------------------------------------
; The seven remaining Johto gym leaders (Janine reuses KogaSpecs, see
; PartySpecPointers). Phase 7 only draws these
; when BIT_GROUP_JOHTO is enabled, so their ace pools may be Johto-only.
;
; Morty and Clair have few on-type lines, so their fodder pools carry themed
; off-type species (Agatha-style "spooky" for Morty, Lance-style dragons for
; Clair) and the off-type fallback covers the rest.
; ---------------------------------------------------------------------------
	gym_leader_pointers Bugsy
	gym_leader_records  Bugsy, 0

	gym_leader_pointers Whitney
	gym_leader_records  Whitney, 0

	gym_leader_pointers Morty
	gym_leader_records  Morty, 0

	gym_leader_pointers Chuck
	gym_leader_records  Chuck, 0

	gym_leader_pointers Jasmine
	gym_leader_records  Jasmine, 0

	gym_leader_pointers Pryce
	gym_leader_records  Pryce, 0

	gym_leader_pointers Clair
	gym_leader_records  Clair, 0

; ---------------------------------------------------------------------------
; Will and Karen are Elite Four only and get TWELVE teams, not 24 - see the
; E4 note above. Their aces (PARTY_ROSTER.md) are their Gen 2 signature and an
; eeveelution, which is a JOLTEON form index in this tree.
; ---------------------------------------------------------------------------
	e4_member_pointers Will
	e4_member_records  Will

	e4_member_pointers Karen
	e4_member_records  Karen

; ---------------------------------------------------------------------------
; KOGA_E4 - the Elite Four Koga, a SEPARATE class from the gym KOGA.
;
; The two roles need different grids: the gym Koga is 24 records indexed by
; ROUND, while InitElite4Battle hands out wTrainerNo 1-12 on the four-tier E4
; grid. On one shared class an Elite Four Koga would have fielded his gym
; rounds 1-4 - about level 15 against a level 55 party - through BOTH the spec
; path and the authored KogaData fallback.
;
; Because he is his own class, this is the Will/Karen shape verbatim: no macro
; of his own, no offset arithmetic, and InitElite4Battle needs no branch. He
; draws from his own KogaE4 pools (PARTY_ROSTER.md), separate from the gym
; Koga's since the Trainer Revamp (Articuno is E4-only, Beedrill gym-only).
; ---------------------------------------------------------------------------
	e4_member_pointers KogaE4
	e4_member_records  KogaE4

; ---------------------------------------------------------------------------
; The Kanto Elite Four (Trainer Revamp, 2026-09-23). Until now they had no
; spec list at all, so every tier fielded the same authored five. LANCE's
; list carries one more record after the twelve: Champion Lance's
; (LANCE_CHAMPION_TEAM, see the Champions block below).
; ---------------------------------------------------------------------------
	e4_member_pointers Lorelei
	e4_member_records  Lorelei

	e4_member_pointers Bruno
	e4_member_records  Bruno

	e4_member_pointers Agatha
	e4_member_records  Agatha

LanceSpecs::
	db LANCE_CHAMPION_TEAM
	FOR t, 1, NUM_E4_TEAMS + 1
	DEF _e4t = (t - 1) / NUM_ROUND_VARIANTS + 1
	dw LanceTier{d:_e4t}
	ENDR
	dw ChampionLanceSpec              ; LANCE_CHAMPION_TEAM
	ASSERT LANCE_CHAMPION_TEAM == NUM_E4_TEAMS + 1, \
		"Champion Lance's record must follow the twelve Elite Four records"
	e4_member_records  Lance

; ---------------------------------------------------------------------------
; The Champions (party roster Phase 5, 2026-10-07), on PARTY_ROSTER.md's
; "## Champions" pools: one band each, six mons on the CHAMPION_R1 curve
; (CHAMPION_BASE_LEVEL / CHAMPION_LEVEL_STEP), every slot under MIX_E4_SETS.
;
;   RIVAL3   ChampionsRoom.asm hands out wTrainerNo 1-5 and all five reach ONE
;            record. His ace is always his own starter: the last slot pins
;            RIVAL_STARTER_PLACEHOLDER, which PartyGenBuildSlot turns into
;            wRivalStarter evolved to the slot's level, and NO_RIVAL_STARTER
;            keeps the pool slots off that line. Rival3_Fod1 is the old
;            RivalThreePool entry for entry.
;   LANCE    Champion Lance is wTrainerNo LANCE_CHAMPION_TEAM, the record
;            after the Elite Four Lance's twelve (see LanceSpecs above). Until
;            now he fielded the E4 tier-4 records.
;   PROF_OAK wTrainerNo 1-3 (ChampionsRoom.asm's roll), one record. ALLOW_UBER
;            lets an uber in his pools through; none is listed since 2026-10-23
;            (Mew left his Aces), so it is inert until one is added back.
;
; Their parties.asm blocks (Rival3Data, LanceData, ProfOakData) are
; spec_covered_stubs.
; ---------------------------------------------------------------------------
DEF NUM_RIVAL3_TEAMS EQU 5          ; ChampionsRoom.asm's `ld c, 5`
DEF NUM_PROF_OAK_TEAMS EQU 3        ; ChampionsRoom.asm's `ld c, 3`

; \1 = character prefix, \2 = extra spec flags, \3/\4 = optional pinned ace.
MACRO champion_spec
	IF _NARG >= 4
	banded_round_spec \1, CHAMPION_R, 1, 1, MIX_E4_SETS, GYM_SPEC_FLAGS | (\2), \3, \4
	ELSE
	banded_round_spec \1, CHAMPION_R, 1, 1, MIX_E4_SETS, GYM_SPEC_FLAGS | (\2)
	ENDC
ENDM

Rival3Specs::
	db NUM_RIVAL3_TEAMS
	REPT NUM_RIVAL3_TEAMS
	dw Rival3Spec
	ENDR

Rival3Spec:
	champion_spec Rival3, 1 << BIT_PSPEC_NO_RIVAL_STARTER, RIVAL_STARTER_PLACEHOLDER, POOL_FORM_BASE

ChampionLanceSpec:
	champion_spec ChampionLance, 0

ProfOakSpecs::
	db NUM_PROF_OAK_TEAMS
	REPT NUM_PROF_OAK_TEAMS
	dw ProfOakSpec
	ENDR

ProfOakSpec:
	champion_spec ProfOak, 1 << BIT_PSPEC_ALLOW_UBER

; ===========================================================================
; Phase 7f: procedural stage-event characters (PROCEDURAL_WILD_AREA_PLAN.md).
;
; These are not gym leaders - there is no round/variant grid, because
; InitGymBattle never touches them. StageEventApplyTrainers
; (custom_functions/stage_events.asm) drives wTrainerNo itself, computing it
; from wBattleCount with the same round formula RogueBattleRound
; (rogue_build_party.asm) uses (wBattleCount / 10, clamped to round 9) - a
; duplicated three-line clamp, because the routine that needs it lives in a
; different bank.
;
; One spec per round (1-9), the same nine rounds the mini-bosses use. Team size is that round's LARGEST route team, 2/3/4/4/5/5/6/6/6
; (party roster Phase 3, 2026-10-07; was 2/2/3/3/4/4/5/5/6): an ambush fields
; what the round's strongest route trainer does. STAGE_EVENT_R<n>_* in
; balance_constants.asm.
;
; BANDED CHARACTERS (Phase 3). A character with a `### <Prefix>` block under
; "## Wild-area trainers" in data/trainers/PARTY_ROSTER.md uses
; stage_event_banded_records: the nine tiers map onto the four bands as
; 1-2 / 3-4 / 5-6 / 7-9 (tier 9 joins band 4), every slot draws Fod<band>, and
; a band that lists Aces gets a pool-rolled ace in the last slot. Aces are
; OPTIONAL per band: an ace-less band is all fodder. All five characters are
; banded (Phase 3b); the old flat one-pool shape is gone.
; ===========================================================================

; Sets _semix to the moveset row for tier \1 (1-9).
MACRO stage_event_mix
	IF (\1) <= 2
	DEF _semix = MIX_ROUTE_EARLY
	ELIF (\1) <= 4
	DEF _semix = MIX_ROUTE_MID
	ELIF (\1) <= 6
	DEF _semix = MIX_ROUTE_LATE
	ELSE
	DEF _semix = MIX_ROUTE_FINAL
	ENDC
ENDM

; \1 = label prefix.
MACRO stage_event_pointers
\1Specs::
	db NUM_STAGE_EVENT_TIERS
	FOR t, 1, NUM_STAGE_EVENT_TIERS + 1
	dw \1Spec{d:t}
	ENDR
ENDM

; \1 = character prefix (its PARTY_ROSTER.md block). The banded shape: tier t
; is band min((t - 1) / GYM_BAND_ROUNDS + 1, NUM_GYM_BANDS), so tier 9 shares
; band 4. ACE_LAST is asked for and banded_round_spec drops it on an ace-less
; band, so those records carry the flat shape's flags.
MACRO stage_event_banded_records
	FOR t, 1, NUM_STAGE_EVENT_TIERS + 1
\1Spec{d:t}:
	DEF _seband = (t - 1) / GYM_BAND_ROUNDS + 1
	IF _seband > NUM_GYM_BANDS
	DEF _seband = NUM_GYM_BANDS
	ENDC
	stage_event_mix t
	banded_round_spec \1, STAGE_EVENT_R, t, _seband, _semix, \
		(1 << BIT_PSPEC_NO_DUPES) | (1 << BIT_PSPEC_ACE_LAST)
	ENDR
ENDM

DEF NUM_STAGE_EVENT_TIERS EQU 9 ; rounds 1-9, as NUM_MINIBOSS_TIERS

	stage_event_pointers       JessieJames
	stage_event_banded_records JessieJames

	stage_event_pointers       Psychic
	stage_event_banded_records Psychic

	stage_event_pointers       Burglar
	stage_event_banded_records Burglar

	stage_event_pointers       NurseJoy
	stage_event_banded_records NurseJoy

	stage_event_pointers       OfficerJenny
	stage_event_banded_records OfficerJenny

; ===========================================================================
; Mini-bosses (party roster Phase 4, 2026-10-07): the Rival, Giovanni and the
; Karate Master, on PARTY_ROSTER.md's "## Mini-bosses" pools. Until now they
; were curated species lists plus rarer-random fill (BuildMiniBossTeam).
;
; NINE RECORDS, KEYED ON THE ROUND. PartyGenFindSpec looks these three classes
; up by RogueBattleRound + 1 rather than by wTrainerNo (PartyGenSpecIndex,
; rogue_build_party.asm). Their wTrainerNo is whatever the stage object or the
; Victory Road object wrote, 1-3, and says nothing about the round; it still
; moves the off-type slot, exactly as a gym leader's variant does.
;
; Tier t is band min((t - 1) / GYM_BAND_ROUNDS + 1, NUM_GYM_BANDS), the cut the
; wild-area trainers use, so tier 9 (Victory Road) shares band 4. The moveset
; row is that band's gym leader row, GYM_BAND<n>_MIX: "the mini-boss matches the
; leader of its round", the row RogueBossMixId gave the old curated teams.
; Team size and levels are MINIBOSS_R<n>_* in balance_constants.asm.
;
; The rival's ace is pinned to his own starter (RIVAL_STARTER_PLACEHOLDER,
; evolved to the slot's level by PatchRivalStarterSpecies), as the Champion
; rival's is, and NO_RIVAL_STARTER keeps the fodder off that line.
; ===========================================================================
DEF NUM_MINIBOSS_TIERS EQU 9

; \1 = character prefix (its PARTY_ROSTER.md block), \2 = extra spec flags,
; \3, \4 = optional pinned ace species and form spec.
MACRO miniboss_records
\1Specs::
	db NUM_MINIBOSS_TIERS
	FOR t, 1, NUM_MINIBOSS_TIERS + 1
	dw \1Spec{d:t}
	ENDR
	FOR t, 1, NUM_MINIBOSS_TIERS + 1
\1Spec{d:t}:
	DEF _mbband = (t - 1) / GYM_BAND_ROUNDS + 1
	IF _mbband > NUM_GYM_BANDS
	DEF _mbband = NUM_GYM_BANDS
	ENDC
	IF _NARG >= 4
	banded_round_spec \1, MINIBOSS_R, t, _mbband, GYM_BAND{d:_mbband}_MIX, GYM_SPEC_FLAGS | (\2), \3, \4
	ELSE
	banded_round_spec \1, MINIBOSS_R, t, _mbband, GYM_BAND{d:_mbband}_MIX, GYM_SPEC_FLAGS | (\2)
	ENDC
	ENDR
ENDM

	miniboss_records RivalMiniBoss, 1 << BIT_PSPEC_NO_RIVAL_STARTER, RIVAL_STARTER_PLACEHOLDER, POOL_FORM_BASE
	miniboss_records GiovanniMiniBoss, 0
	miniboss_records KarateMiniBoss, 0

; ===========================================================================
; Red and Green (2026-12-15). The same round curve and moveset rows as the other
; mini-bosses and Champions; only who they field differs, and that is
; ProtagonistDrawMon's (POOL_PROTAGONIST).
;
; Red's last slot pins an ordinary Pikachu above the curve. The tier mask of its
; curated set is its own too: the mini-boss rows would give it BAD sets in rounds
; 1-2 and NORMAL ones in 3-4. The Champion row is ELITE already, and always gives
; the last slot a set.
; ===========================================================================
DEF RED_SET_TIER1 EQU TIER_NORMAL
DEF RED_SET_TIER2 EQU TIER_HARD
DEF RED_SET_TIER3 EQU TIER_HARD | TIER_ELITE
DEF RED_SET_TIER4 EQU TIER_ELITE

; \1 = label prefix, \2 = 1 for Red's pinned Pikachu, 0 for Green's low opener
MACRO protagonist_miniboss_records
\1Specs::
	db NUM_MINIBOSS_TIERS
	FOR t, 1, NUM_MINIBOSS_TIERS + 1
	dw \1Spec{d:t}
	ENDR
	FOR t, 1, NUM_MINIBOSS_TIERS + 1
\1Spec{d:t}:
	DEF _mbband = (t - 1) / GYM_BAND_ROUNDS + 1
	IF _mbband > NUM_GYM_BANDS
	DEF _mbband = NUM_GYM_BANDS
	ENDC
	party_spec MINIBOSS_R{d:t}_MONS, MINIBOSS_R{d:t}_BASE, MINIBOSS_R{d:t}_STEP, POOL_PROTAGONIST, GYM_BAND{d:_mbband}_MIX, GYM_SPEC_FLAGS
	IF \2
	DEF _last = MINIBOSS_R{d:t}_MONS - 1
	slot_override _last, (1 << BIT_POVR_SPECIES) | (1 << BIT_POVR_LEVEL) | (1 << BIT_POVR_SETTIER)
	db PIKACHU, POOL_FORM_BASE
	IF t == 3
	db RED_PIKACHU_R3_LEVEL
	db TIER_NORMAL ; no HARD set is open at this level
	ELSE
	db ((MINIBOSS_R{d:t}_BASE + _last * MINIBOSS_R{d:t}_STEP) * RED_PIKACHU_LEVEL_PCT + 50) / 100
	db RED_SET_TIER{d:_mbband}
	ENDC
	ELIF t == 2 || t == 3
	slot_override 0, 1 << BIT_POVR_LEVEL
	db MINIBOSS_R{d:t}_BASE - GREEN_OPENER_LEVEL_DROP
	ENDC
	db PARTY_SPEC_OVERRIDES_END
	ENDR
ENDM
	protagonist_miniboss_records RedMiniBoss, 1
	protagonist_miniboss_records GreenMiniBoss, 0

RedChampionSpecs::
	db 1
	dw RedChampionSpec
RedChampionSpec:
	party_spec CHAMPION_R1_MONS, CHAMPION_R1_BASE, CHAMPION_R1_STEP, POOL_PROTAGONIST, MIX_E4_SETS, GYM_SPEC_FLAGS
	slot_override CHAMPION_R1_MONS - 1, (1 << BIT_POVR_SPECIES) | (1 << BIT_POVR_LEVEL)
	db PIKACHU, POOL_FORM_BASE
	db RED_PIKACHU_CHAMPION_LEVEL
	db PARTY_SPEC_OVERRIDES_END

GreenChampionSpecs::
	db 1
	dw GreenChampionSpec
GreenChampionSpec:
	party_spec CHAMPION_R1_MONS, CHAMPION_R1_BASE, CHAMPION_R1_STEP, POOL_PROTAGONIST, MIX_E4_SETS, GYM_SPEC_FLAGS
	db PARTY_SPEC_OVERRIDES_END

; ===========================================================================
; Cynthia (2026-12-20, CYNTHIA_PLAN_2026-12-19.md). Who she fields is
; ProtagonistDrawMon's (POOL_PROTAGONIST), as for Red and Green.
;
; Her wild-area class is a stage event at mini-boss strength: the stage-event
; size and level curve Joy and Jenny use (STAGE_EVENT_R<t>, the round's largest
; route team on the final route trainer's level band), with the mini-boss
; moveset rows and flags (GYM_BAND<band>_MIX, GYM_SPEC_FLAGS). Nine records keyed
; on the round tier StageEventApplyTrainers writes into wTrainerNo, so tier 9
; (Endless and the clamp) shares band 4, as every stage event's does.
;
; party_spec checks nothing about the mix, so this asserts what banded_round_spec
; would: every quota fits the smallest team in its band.
;
; Her Champion shares Green's record outright (PartySpecPointers): CHAMPION_R1
; sizes and levels, MIX_E4_SETS. ProtagonistDrawMon tells the two apart by class.
; ===========================================================================
CynthiaSpecs::
	db NUM_STAGE_EVENT_TIERS
	FOR t, 1, NUM_STAGE_EVENT_TIERS + 1
	dw CynthiaSpec{d:t}
	ENDR
	FOR t, 1, NUM_STAGE_EVENT_TIERS + 1
CynthiaSpec{d:t}:
	DEF _cyband = (t - 1) / GYM_BAND_ROUNDS + 1
	IF _cyband > NUM_GYM_BANDS
	DEF _cyband = NUM_GYM_BANDS
	ENDC
	DEF _cymix = GYM_BAND{d:_cyband}_MIX
	ASSERT QUOTA_SUM_OF_MIX_{d:_cymix} <= STAGE_EVENT_R{d:t}_MONS, \
		"Cynthia tier {d:t}: mix {d:_cymix} deals {d:QUOTA_SUM_OF_MIX_{d:_cymix}} units to a {d:STAGE_EVENT_R{d:t}_MONS}-mon team"
	party_spec STAGE_EVENT_R{d:t}_MONS, STAGE_EVENT_R{d:t}_BASE, STAGE_EVENT_R{d:t}_STEP, POOL_PROTAGONIST, _cymix, GYM_SPEC_FLAGS
	db PARTY_SPEC_OVERRIDES_END
	ENDR
