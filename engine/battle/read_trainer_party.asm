; InitBattleCommon's entry point (callfar). Building the enemy party is pure
; computation and renders nothing, so it runs at the player's CGB speed setting
; like the AI move choice (trainer_ai.asm) and the EXP calculation
; (experience.asm). Battle's single-speed rule protects transitions and
; animations, not this. InitBattleVariables has just forced single speed, so
; restoring single on exit returns to exactly that state. SetCPUSpeed honours
; the 60 FPS option: with it off, neither call switches.
; It also starts the battle music: a trainer's song can depend on the party
; just built (Mewtwo), so InitBattleVariables leaves trainer battles to here.
; Cost, measured 2026-11-08 (real lobby battles): the song starts later by this
; routine's run time, 1-12 frames on CGB at 60 FPS and 2-31 on DMG (worst:
; Elite Four/Rival3 in late rounds, about 0.5 s). Nothing is added to the time
; before the transition: the encounter music plays through the party build, and
; the battle song now lands 2-3 frames before BattleTransition instead of
; running ahead of it over a frozen screen.
ReadTrainerFast:
	predef SetCPUSpeed
	call ReadTrainer
	predef SingleCPUSpeed
	jpfar PlayBattleMusic

ReadTrainer:
	rfarcall JoeyUpdateRivalStarter

; don't change any moves in a link battle
	;ld a, [wLinkState]
	;and a
	;ret nz

; set [wEnemyPartyCount] to 0, [wEnemyPartySpecies] to FF
; XXX first is total enemy pokemon?
; XXX second is species of first pokemon?
	ld hl, wEnemyPartyCount
	xor a
	ld [hli], a
	dec a
	ld [hl], a
; Blackout "You were defeated by" message: every slot starts as LEARNSET (0),
; which is what the vanilla authored and roster paths produce. The paths that
; write their own movesets overwrite their slots below.
	xor a
	call FillEnemyMoveOrigins
; BIT_ROGUE_FINAL_TRAINER belongs to the trainer being built now. Only
; GetRandRoster sets or clears it, so every authored or spec team (leaders,
; rivals, mini-bosses, Elite Four) used to inherit the previous battle's
; value. A leader always follows the final gym trainer, which sets it, so
; AIResolveTier gave every leader an extra skill tier. Clear it here, and
; GetRandRoster sets it again for the final route and gym trainers.
	ld hl, wRogueFlagsBitfield
	res BIT_ROGUE_FINAL_TRAINER, [hl]

; Phase 2: a party spec for (wTrainerClass, wTrainerNo) supersedes BOTH older
; team paths. RogueBuildParty returns carry clear when there is no spec, and
; everything below then runs exactly as it did before, which is what makes the
; migration incremental.
;
; This is hooked HERE, above the TrainerDataPointers lookup, and not further
; down at .IterateTrainer. It has to be: the .SkipTrainer walk below advances
; through (wTrainerNo - 1) authored teams by scanning for their terminators, so
; a class whose rounds have moved to specs and no longer carries 24 authored
; teams would have that scan run off the end of its data and into the next
; class's. Deciding before the walk means a spec-driven class needs no authored
; teams at all.
;
; It still falls into .AddAdditionalMoveData rather than returning: that block
; applies the SpecialTrainerMoves table (empty for now, kept as a feature; see
; special_moves.asm) and, at .FinishUp, computes wAmountMoneyWon - which every
; trainer battle needs regardless of how its party was built.
	xor a
	ld [wTrainerPartyFormMode], a ; specs carry per-mon forms themselves
	ld a, [wTrainerClass]
	cp FINAL_AI
	jr nz, .notFinalAI
	call ReadFinalAITrainer       ; same bank
	ld a, LOSS_ORIGIN_CHAMPION
	call FillEnemyMoveOrigins
	jp .FinishUp                 ; no SpecialTrainerMoves row exists for it
.notFinalAI
	call RogueBuildParty          ; same bank, so a plain call
	jp c, .AddAdditionalMoveData

; get the pointer to trainer data for this class
	ld a, [wTrainerClass] ; get trainer class
	dec a
	add a
	ld hl, TrainerDataPointers
	ld c, a
	ld b, 0
	add hl, bc ; hl points to trainer class
	ld a, [hli]
	ld h, [hl]
	ld l, a
; A roster class (party rolled by GetRandRoster) has no authored teams of its
; own: its label is empty and aliases the next class's data, and only its FIRST
; byte matters (anything but TRAINERPARTY_LEVELS/FORMS means "roll a roster").
; Walking wTrainerNo teams from there left the class entirely: every map
; trainer with a set above 1 (Pewter Gym sets 2-4, Route 19's swimmers, ...)
; loaded the rival's Oak's Lab team, a later rival team, or Prof. Oak's.
; Measured 2026-09-28 (BALANCE_PHASE5_PLAN.md A4). So a roster class uses
; team 1 whatever its set.
	ld a, [hl]
IF DEF(_DEBUG)
; A spec_covered_stub class (parties.asm) is only here when a caller handed it a
; wTrainerNo its spec list does not cover. Release builds roll a roster below.
	cp TRAINERPARTY_SPEC_ONLY
	jr nz, .notSpecOnly
	rst $38
.notSpecOnly
ENDC
	cp TRAINERPARTY_LEVELS
	jr z, .walkToTeam
	cp TRAINERPARTY_FORMS
	jr z, .walkToTeam
	ld b, 1                       ; roster class: never walk out of it
	jr .CheckNextTrainer
.walkToTeam
	ld a, [wTrainerNo]
	ld b, a
; At this point b contains the trainer number,
; and hl points to the trainer class.
; Our next task is to iterate through the trainers,
; decrementing b each time, until we get to the right one.
.CheckNextTrainer
	dec b
	jr z, .IterateTrainer
.SkipTrainer
	ld a, [hli]
	and a
	jr nz, .SkipTrainer
	jr .CheckNextTrainer

; if the first byte of trainer data is FF,
; - each pokemon has a specific level
;      (as opposed to the whole team being of the same level)
; - if [wLoneAttackNo] != 0, one pokemon on the team has a special move
; else the first byte is the level of every pokemon on the team
.IterateTrainer
; Phase 2R increment 8c: the layout marker also selects whether entries carry a
; form byte. TRAINERPARTY_FORMS teams are <level, species, form> triples; every
; other layout is unchanged. The flag is cleared FIRST so a normal team can never
; inherit form mode from a previous battle.
	xor a
	ld [wTrainerPartyFormMode], a
	ld a, [hli]
	cp TRAINERPARTY_FORMS
	jr nz, .notFormParty
	ld [wTrainerPartyFormMode], a ; nonzero = entries carry a form byte
	jr .SpecialTrainer            ; otherwise identical to the per-mon-level path
.notFormParty
	cp TRAINERPARTY_LEVELS ; is the trainer special?
	jr z, .SpecialTrainer ; if so, check for special moves
    farcall GetRandRoster
    jr nz, .LoopTrainerData
; Phase 5: the roster is built, with vanilla WriteMonMoves movesets. Apply the
; difficulty grid's row for this battle on top. wBattleCount decides which -
; route trainers and gym trainers get different rows, and both ramp with the
; round. Same bank, so plain calls.
;
; GetRandRoster has always returned with z set unconditionally (`xor a` then
; `ret`), so the old `jp z` here was already unconditional. The conditional is
; kept rather than dropped because it is what documents the contract, and
; because a future non-z return must NOT be mixed - it would mean the roster
; path declined and the authored list below is live.
;
; Gamblers go through here too since party roster Phase 6: RogueRosterMixId
; returns MIX_GAMBLER for them, so every slot takes its forced set from the
; curated corpus. SpecialTrainerMoves runs at .AddAdditionalMoveData, after
; this, so it still wins.
    call RogueRosterMixId
    call RogueApplyMixToParty
    jp .AddAdditionalMoveData
.LoopTrainerData
	ld a, [hli]
	and a ; have we reached the end of the trainer data?
	jp z, .AddAdditionalMoveData
	ld [wCurPartySpecies], a
	ld a, ENEMY_PARTY_DATA
	ld [wMonDataLocation], a
	push hl
	call AddPartyMon
	pop hl
	jr .LoopTrainerData
.SpecialTrainer
; if this code is being run:
; - each pokemon has a specific level
;      (as opposed to the whole team being of the same level)
; - if [wLoneAttackNo] != 0, one pokemon on the team has a special move
	ld a, [hli]
	and a ; have we reached the end of the trainer data?
	jr z, .AddAdditionalMoveData
	ld [wCurEnemyLevel], a
	push hl
	farcall RogueApplyTrainerLevelModifiers
	pop hl
	ld a, [hli]
	ld [wCurPartySpecies], a
; Phase 2R increment 8c: consume this entry's form byte, if the layout has one.
;
; It MUST be consumed here, before the terminator peek below: that peek reads the
; next byte expecting it to be the following mon's LEVEL, and in a
; TRAINERPARTY_FORMS team the very next byte is this mon's form. Leaving it for
; later would make the ace detection read a form index as a level.
;
; wSpawnForm survives to AddPartyMon below - the farcalls in between only patch
; the species, they never create a mon - and AddPartyMon folds it into this mon's
; own MON_CATCH_RATE and zeroes it again.
	ld a, [wTrainerPartyFormMode]
	and a
	jr z, .noPartyForm
	ld a, [hli]               ; the entry's form index
	jr .gotPartyForm
.noPartyForm
	xor a                     ; ordinary layouts: explicitly no form
.gotPartyForm
	ld [wSpawnForm], a
	push hl
	farcall PatchRivalStarterSpecies
	pop hl
; Challenge 11's legendary swap is NOT here any more. Every gym leader has a
; party spec, so RogueBuildParty builds the team and this loop never sees a
; leader (measured in BGB 2026-10-13: the old hook never fired). The swap lives
; in the spec builder, PartyGenLegendaryBossAce.
	ld a, ENEMY_PARTY_DATA
	ld [wMonDataLocation], a
	push hl
	call AddPartyMon
	pop hl
	jr .SpecialTrainer
.AddAdditionalMoveData
; does the trainer have additional move data?
	ld a, [wTrainerClass]
	ld b, a
	ld a, [wTrainerNo]
	ld c, a
	ld hl, SpecialTrainerMoves
.loopAdditionalMoveData
	ld a, [hli]
	cp $ff
	jr z, .FinishUp
	cp b
	jr nz, .loopSkipTrainer
	ld a, [hli]
	cp c
	jr nz, .loopSkipTrainer
	ld d, h
	ld e, l
.writeAdditionalMoveDataLoop
	ld a, [de]
	inc de
	and a
	jp z, .FinishUp
	dec a
	push af                   ; a = 0-based party slot; a hand-authored move makes it ORIGINAL
	ld c, a
	ld b, 0
	ld hl, wEnemyMoveOrigins
	add hl, bc
	ld [hl], LOSS_ORIGIN_ORIGINAL
	pop af
	ld hl, wEnemyMon1Moves
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [de]
	inc de
	dec a
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [de]
	inc de
	ld [hl], a
	; Give the substituted move its own max PP.
	;
	; The Moves table lives in bank $0E and this routine no longer does, so the
	; lookup is a farcall to GetMoveMaxPPFar, which sits beside the table. e is
	; the only register pair Bankswitch preserves, so it carries both the move
	; id in and the max PP back out; de is pushed anyway because it is the live
	; SpecialTrainerMoves read cursor.
	push de
	push hl
	ld e, a                   ; e = move id just written
	farcall GetMoveMaxPPFar   ; e = its max PP
	pop hl                    ; hl -> the move byte just written
	ld bc, MON_PP - MON_MOVES
	add hl, bc                ; hl -> matching PP byte in the enemy mon struct
	ld a, e
	ld [hl], a
	pop de
	jr .writeAdditionalMoveDataLoop
.loopSkipTrainer
	ld a, [hli]
	and a
	jr nz, .loopSkipTrainer
	jr .loopAdditionalMoveData
.FinishUp
; Phase 7e: if the Psychic stole one of the player's mon, it is on their team.
; Deliberately here and not earlier - RogueApplyMixToParty and the
; SpecialTrainerMoves loop above both rewrite movesets across the whole enemy
; party, and the stolen mon has to keep its own four moves. Self-gating; a
; no-op for every other trainer in the game.
	farcall StageEventInjectStolenMon
; clear wAmountMoneyWon addresses
	xor a
	ld de, wAmountMoneyWon
	ld [de], a
	inc de
	ld [de], a
	inc de
	ld [de], a
	ld a, [wCurEnemyLevel]
	ld b, a

; AMULET COIN: inflate the BCD-add loop count below by the key item's tier
; percentage. Money is base x level (b iterations of the same BCD add), so
; extra iterations are extra money with no BCD arithmetic of our own - see
; KEY_ITEM_EFFECTS_PLAN_PC.md.
;
; Register care needed here: Multiply's wrapper (home/math.asm) does NOT
; preserve de (only Divide's does), and de is live below as the accumulator
; write cursor .LastLoop's AddBCDPredef uses - so de is pushed across the
; whole block. c is loaded with a redundant copy of the level: Divide needs
; b set to 2 (its byte-count input), and its wrapper preserves bc as a PAIR
; at call time, so b comes back as 2, not the level, without a copy saved
; somewhere else first. farcall also clobbers b, hence the copy is taken
; before it, not after.
;
; The LEVELS setting's prize bonus (DIFF_PRIZE_BONUS_PCT_*, player feedback #6)
; rides the same loop: its percent is ADDED to the Amulet Coin's, so both are
; percents of base x level. Worst case 100 * (111 + 20) = 13,100 fits the 16-bit
; product, and level + 131% of 100 = 231 still fits b.
	push de
	ld c, b                        ; c = level, safe across the b=2 clobber below
	push bc
	ld a, AMULET_COIN
	ld [wCurItem], a
	farcall GetKeyItemPowerInE     ; e = 0 (not active) or 1-3 (displayed tier)
	ld a, e                        ; not a: Bankswitch returns the caller's bank in a
	pop bc
	ld d, 0                        ; d = Amulet Coin percent
	and a
	jr z, .gotAmuletPct
	dec a
	ld hl, .AmuletCoinPctTable
	ld e, a
	add hl, de                     ; d is 0 here
	ld d, [hl]                     ; 10/15/20
.gotAmuletPct
	ld a, [wOptions2]
	and DIFFICULTY_MASK
	cp NUM_AI_DIFFICULTY_ROWS
	jr c, .difficultyInRange
	xor a                          ; corrupt option byte: NORMAL, as AIResolveTier does
.difficultyInRange
	ld e, a
	ld a, d
	ld d, 0
	ld hl, .PrizeBonusPctTable
	add hl, de
	add [hl]                       ; a = Amulet Coin % + difficulty %
	jr z, .noAmuletCoin
	ldh [hMultiplier], a
	xor a
	ldh [hMultiplicand], a
	ldh [hMultiplicand + 1], a
	ld a, b
	ldh [hMultiplicand + 2], a
	call Multiply                  ; level * pct always fits in 16 bits
	                                ; (max 100*131=13100), so hProduct+2/+3 hold it
	ldh a, [hProduct + 2]
	ldh [hDividend], a
	ldh a, [hProduct + 3]
	ldh [hDividend + 1], a
	ld a, 100
	ldh [hDivisor], a
	ld b, 2
	call Divide
	ldh a, [hQuotient + 3]         ; a = extra loop iterations
	add c                          ; c = original level, saved above
	ld b, a                        ; b = level + extra, still fits a byte (max 231)
.noAmuletCoin
	pop de

.LastLoop
; update wAmountMoneyWon addresses (money to win) based on enemy's level
	ld hl, wTrainerBaseMoney + 2
	ld c, 3 ; wAmountMoneyWon is a 3-byte number
	push bc
	predef AddBCDPredef
	pop bc
	inc de
	inc de
    inc de ; increment de one more time to prevent the previous memory address (wEscapedFromBattle) from being affected
	dec b
	jr nz, .LastLoop ; repeat wCurEnemyLevel (+ AMULET COIN bonus) times
	ret

.AmuletCoinPctTable:
	db 10, 15, 20

; Per stored DIFFICULTY_* value (balance_constants.asm).
.PrizeBonusPctTable:
	db DIFF_PRIZE_BONUS_PCT_NORMAL
	db DIFF_PRIZE_BONUS_PCT_EASY
	db DIFF_PRIZE_BONUS_PCT_VERY_EASY
	db DIFF_PRIZE_BONUS_PCT_HARD
	db DIFF_PRIZE_BONUS_PCT_VERY_HARD
	assert @ - .PrizeBonusPctTable == NUM_AI_DIFFICULTY_ROWS, \
		"PrizeBonusPctTable must have one entry per difficulty"

; a = LOSS_ORIGIN_* code: write it to every wEnemyMoveOrigins slot.
FillEnemyMoveOrigins:
	ld hl, wEnemyMoveOrigins
	ld bc, PARTY_LENGTH
	jp FillMemory

; FINAL_AI setup, run inside ReadTrainer after GetTrainerInformation and before
; _LoadTrainerPic. Loads a random archived Champion team as the enemy party,
; points the trainer portrait at the player's current front pic, and seeds
; wCurEnemyLevel for ReadTrainer's money loop.
ReadFinalAITrainer:
	farcall FinalTeamArchiveLoadRandomEnemy
	ld a, [wActionResultOrTookBattleTurn]
	and a
	jr nz, .partyLoaded
; The VR only authorizes the Lair when a valid record exists, so this is
; unreachable in play. Mirror the player's current party rather than
; fielding an empty one.
	ld hl, wPartyDataStart
	ld de, wEnemyPartyCount
	ld bc, wPartyDataEnd - wPartyDataStart
	call CopyData
.partyLoaded
	farcall GetPlayerFrontPic ; de = front pic, always in BANK(RedPicFront)
	ld a, e
	ld [wTrainerPicPointer], a
	ld a, d
	ld [wTrainerPicPointer + 1], a
	ld a, BANK(RedPicFront)
	ld [wTrainerPicBank], a
; ReadTrainer's money loop runs wCurEnemyLevel times; use the last mon's
; level, the vanilla "level of last enemy mon" rule.
	ld a, [wEnemyPartyCount]
	and a
	ret z
	dec a
	ld hl, wEnemyMon1Level
	ld bc, PARTYMON_STRUCT_LENGTH
	call AddNTimes
	ld a, [hl]
	ld [wCurEnemyLevel], a
	ret
