; Battle music is picked in two steps: the battle is sorted into a BMUSIC_*
; category, then the category's ramp table names the song for this point in
; the run. Ramp rows are (first round, song), ascending; the last row whose
; round has been reached plays, so a category with one row plays one song all
; game. In Endless (wEndlessDepth != 0) the ramp is ignored and any of the
; category's rows can play. A one-row category never calls Random, so it costs
; no RNG draw.
	const_def
	const BMUSIC_WILD
	const BMUSIC_TRAINER
	const BMUSIC_GYM_LEADER
	const BMUSIC_FINAL
	const BMUSIC_STAGE_BOSS     ; procedural stage boss, Johto off
	const BMUSIC_JOHTO_TRAINER  ; gym trainer on one of the 8 Johto gym maps
	const BMUSIC_JOHTO_LEADER   ; Johto gym leader (not Janine), Will, Karen
	const BMUSIC_JOHTO_BOSS     ; procedural stage boss, EVENT_JOHTO_ACTIVATED set
	const BMUSIC_JOHTO_CHAMPION ; Lance as this run's Champion
	const BMUSIC_MEWTWO         ; a wild Mewtwo, or a trainer whose party has one
	const BMUSIC_ROCKET         ; ROCKET, EVENT_JOHTO_ACTIVATED set
	const BMUSIC_HO_OH          ; a wild Ho-Oh, or a trainer whose party has one
	const BMUSIC_KANTO_ROCKET   ; GIOVANNI_MINIBOSS always; ROCKET with Johto off
	const BMUSIC_FINAL_ROUTE    ; a round's last route trainer (FINAL_ROUTE_STEP)
	const BMUSIC_FINAL_GYM      ; the last gym trainer before the leader (FINAL_GYM_TRAINER_STEP)
	const BMUSIC_MONEY_MATCH    ; the forest rest house Gambler's bet and the Cup Lass (not the other no-bet fights)
	const BMUSIC_FINAL_AI       ; FINAL_AI, the player's own archived Champion team; Cynthia, both roles
DEF NUM_BMUSIC_CATEGORIES EQU const_value

PlayBattleMusic::
	call GetBattleMusicSong
	ld e, a
	; fall through

; e = song. The mid-battle evolution rebuild enters here with the song that
; was playing: re-running the routing would re-roll an Endless pick, and the
; cemetery boss flag it reads is one-shot (cleared by LoadEnemyMonData).
; Passed in e, not a: farcall clobbers a, b, c, h and l going in.
PlayBattleSong::
	xor a
	ld [wMusicFade], a
	ld [wLowHealthAlarm], a
	dec a ; SFX_STOP_ALL_MUSIC
	call PlaySound
	call DelayFrame
	ld a, e
	ld c, 0 ; PlayMusic ignores c: songs carry their own bank (Crystal audio)
	jp PlayMusic

; Out: a = song for the battle being set up. No frame waits, so the smoke
; harness can drive it directly.
GetBattleMusicSong::
	call GetBattleMusicCategory
	add a
	ld e, a
	ld d, 0
	ld hl, BattleMusicRamps
	add hl, de
	ld a, [hli]
	ld h, [hl]
	ld l, a
.gotRamp ; hl = this category's ramp (smoke tests swap in their own here)
	ld a, [wEndlessDepth]
	and a
	jr nz, .endless
	ld a, [wBattleCount]
	ld b, -1
.round
	inc b
	sub ROUND_BATTLES
	jr nc, .round
	; b = round. Row 0 always applies; take each later row while b reaches it.
	inc hl
	ld a, [hli]
	ld c, a
.ramp
	ld a, [hli]
	cp -1
	jr z, .done
	cp b
	jr z, .take
	jr nc, .done ; this row's round is still ahead
.take
	ld a, [hli]
	ld c, a
	jr .ramp
.endless
	push hl
	ld b, 0
.count
	ld a, [hli]
	inc hl
	inc b
	cp -1
	jr nz, .count
	dec b ; rows, without the terminator
	pop hl
	ld a, b
	dec a
	jr z, .pick ; one row: no roll
	call Random
.mod
	sub b
	jr nc, .mod
	add b
.pick
	add a
	inc a
	ld e, a
	ld d, 0
	add hl, de
	ld c, [hl]
.done
	ld a, c
	ret

; Out: a = BMUSIC_*
; Mewtwo or Ho-Oh on the other side overrides every category except the run's
; finale (BMUSIC_FINAL, the alternate Champion and FINAL_AI); Mewtwo wins if a party has
; both. For a trainer this reads the
; built party, so trainer battles pick their song after ReadTrainer (see
; ReadTrainerFast); InitBattleVariables picks it for wild battles.
GetBattleMusicCategory:
	call GetBaseBattleMusicCategory
	cp BMUSIC_FINAL
	ret z
	cp BMUSIC_JOHTO_CHAMPION
	ret z
	cp BMUSIC_FINAL_AI
	ret z
	ld c, a
	ld d, MEWTWO
	call OpponentHasSpecies
	ld a, BMUSIC_MEWTWO
	ret c
	ld d, HO_OH
	call OpponentHasSpecies
	ld a, BMUSIC_HO_OH
	ret c
	ld a, c
	ret

; In: d = species. Out: carry = the wild mon, or any mon in the trainer's
; party, is that species. Species only, so every form counts. Keeps c and d.
OpponentHasSpecies:
	ld a, [wIsTrainerBattle]
	and a
	jr nz, .party
	ld a, [wEnemyMonSpecies2] ; set by InitOpponent and TryDoWildEncounter alike
	cp d
	jr z, .yes
	and a
	ret
.party
	ld hl, wEnemyPartyCount
	ld a, [hli]
	and a
	ret z ; carry clear
	cp PARTY_LENGTH + 1
	jr c, .count
	ld a, PARTY_LENGTH
.count
	ld b, a
.loop
	ld a, [hli]
	cp d
	jr z, .yes
	dec b
	jr nz, .loop
	and a
	ret
.yes
	scf
	ret

GetBaseBattleMusicCategory:
	ld a, [wGymLeaderNo]
	and a
	jp nz, .gymLeader ; jp: Cynthia's test below put it out of jr range
	ld a, [wIsTrainerBattle]
	and a
	jp z, .wildBattle
	; A Money Match with a bet on it (the Gambler), or the Cup Lass: a LASS
	; fought as a no-bet resident. The other residents (the Facility Super Nerd,
	; the cemetery Channeler) set NO_PAYOUT with ACTIVE too, and keep their usual
	; routing. EndOfBattle zeroes the state, so it never reaches another battle.
	ld a, [wMoneyMatchState]
	bit BIT_MONEY_MATCH_ACTIVE, a
	jr z, .notMoneyMatch
	bit BIT_MONEY_MATCH_NO_PAYOUT, a
	jr z, .moneyMatch
	ld a, [wCurOpponent]
	cp OPP_LASS
	jr nz, .notMoneyMatch
.moneyMatch
	ld a, BMUSIC_MONEY_MATCH
	ret
.notMoneyMatch
	; The Elite Four are a random draw in room order, so a member's song is
	; set by when they are fought, not who they are: the last member plays the
	; gym leader theme (Will and Karen the Johto one) and the rest are trainer
	; battles (the last trainer band, with Victory Road). Lance as Champion is
	; in CHAMPIONS_ROOM, not here.
	ldh a, [hCurMap]
	cp LANCES_ROOM
	jr z, .eliteFour
	sub LORELEIS_ROOM
	cp KARENS_ROOM - LORELEIS_ROOM + 1
	jr nc, .notEliteFour
.eliteFour
	ld a, [wBattleCount]
	cp E4_FIRST_BATTLECOUNT + NUM_E4_BATTLES - 1
	ld a, BMUSIC_TRAINER
	ret c
	ld a, [wCurOpponent]
	cp OPP_WILL
	jr z, .johtoLeader
	cp OPP_KAREN
	jr z, .johtoLeader
	ld a, BMUSIC_GYM_LEADER
	ret
.notEliteFour
	ld a, [wCurOpponent]
	cp OPP_RIVAL3
	jr z, .finalBattle
	cp OPP_FINAL_AI
	jr z, .finalAI
	; Cynthia's two classes are the last two (ASSERT in trainer_constants.asm):
	; both play her own theme, the FINAL_AI category's, in the wild area and as
	; Champion. Tested before the Champion range below, which they sit inside.
	cp OPP_CYNTHIA
	jr nc, .finalAI
	cp OPP_RED_CHAMPION           ; Red and Green as Champion
	jr nc, .finalBattle
	cp OPP_LANCE
	jr z, .checkChampionsRoomLance
	cp OPP_PROF_OAK
	jr z, .checkChampionsRoomOak
	cp OPP_WILL
	jr z, .johtoLeader
	cp OPP_KAREN
	jr z, .johtoLeader
	cp OPP_ROCKET
	jr z, .rocket
	cp OPP_GIOVANNI_MINIBOSS
	jr z, .rocket
	; A round's last route trainer and last gym trainer have their own themes.
	; GetRandRoster sets BIT_ROGUE_FINAL_TRAINER for exactly those two steps
	; (and for the PokeManiac, who fights as the route's last trainer), and
	; ReadTrainer clears it for authored teams, so the Elite Four (whose third
	; member falls on step FINAL_GYM_TRAINER_STEP) never match. The step says
	; which of the two this is. Rocket grunts keep their own theme (above).
	; Disabled 2026-12-03: the two TCG duel themes are off, so these trainers
	; play the ordinary (or Johto gym) trainer theme. Uncomment to restore.
	; ld a, [wRogueFlagsBitfield]
	; bit BIT_ROGUE_FINAL_TRAINER, a
	; jr nz, .finalTrainer ; at the end: the jr to .finalBattle above must stay in range
.johtoGymCheck
	; Johto gym trainers by map: they are ordinary classes. Janine's Fuchsia
	; Gym is a Kanto map, so its trainers keep the Kanto theme.
	ldh a, [hCurMap]
	ld c, a
	ld hl, JohtoGymMaps
.johtoGymLoop
	ld a, [hli]
	cp -1
	jr z, .normalTrainerBattle
	cp c
	jr nz, .johtoGymLoop
	ld a, BMUSIC_JOHTO_TRAINER
	ret
.normalTrainerBattle
	ld a, BMUSIC_TRAINER
	ret
.rocket
; Giovanni's mini-boss always gets the Kanto Rocket theme. Crystal's Rocket
; theme is a Johto-mode feature, so Rocket grunts get it only with Johto on.
	cp OPP_GIOVANNI_MINIBOSS
	jr z, .kantoRocket
	CheckEvent EVENT_JOHTO_ACTIVATED
	jr z, .kantoRocket
	ld a, BMUSIC_ROCKET
	ret
.kantoRocket
	ld a, BMUSIC_KANTO_ROCKET
	ret
.gymLeader
	ld a, [wCurOpponent]
	; Janine leads a Kanto gym, so she keeps the Kanto leader theme.
	ASSERT CLAIR == FALKNER + 7 ; the eight Johto leaders, contiguous
	cp OPP_FALKNER
	jr c, .kantoLeader
	cp OPP_CLAIR + 1
	jr c, .johtoLeader
.kantoLeader
	ld a, BMUSIC_GYM_LEADER
	ret
.johtoLeader
	ld a, BMUSIC_JOHTO_LEADER
	ret
.checkChampionsRoomLance
; Lance as an Elite Four member keeps the gym leader theme; Lance as an
; alternate Champion (Phase 7e, wRunChampion == LANCE) gets the Johto Champion
; theme. wCurOpponent alone can't tell the two apart.
	ldh a, [hCurMap]
	cp CHAMPIONS_ROOM
	ld a, BMUSIC_JOHTO_CHAMPION
	ret z
	ld a, BMUSIC_GYM_LEADER
	ret
.checkChampionsRoomOak
; OPP_PROF_OAK only ever reaches battle as an alternate Champion (Phase 7e);
; give him the same finale theme as RIVAL3.
	ldh a, [hCurMap]
	cp CHAMPIONS_ROOM
	jr z, .finalBattle
	ld a, BMUSIC_TRAINER
	ret
.finalBattle
	ld a, BMUSIC_FINAL
	ret
.finalAI
	ld a, BMUSIC_FINAL_AI
	ret
.wildBattle
	call IsStageBossBattle
	ld a, BMUSIC_WILD
	ret nc
	CheckEvent EVENT_JOHTO_ACTIVATED
	ld a, BMUSIC_STAGE_BOSS
	ret z
	ld a, BMUSIC_JOHTO_BOSS
	ret
; Disabled 2026-12-03 with the BIT_ROGUE_FINAL_TRAINER check above.
; .finalTrainer
; 	call GetRunRoundStep ; a = step within the round
; 	cp FIRST_GYM_STEP
; 	ld a, BMUSIC_FINAL_ROUTE
; 	ret c
; 	ld a, BMUSIC_FINAL_GYM
; 	ret

; Out: carry = this wild battle is a procedural stage's boss.
; The cemetery boss is started by its map script and flags itself
; (wProcCemBossBattle, still set here: LoadEnemyMonData clears it, and that
; runs after InitBattleVariables). The cave, forest and facility bosses are
; object slot 1 fought through TalkToTrainer, which sets BIT_TALKED_TO_TRAINER;
; the overworld loop clears that bit after every battle, so an ordinary wild
; encounter never sees it. The facility's fake-ball Voltorbs take the same
; path from slots 6-9, hence the slot test.
IsStageBossBattle::
	ld a, [wProcCemBossBattle]
	and a
	jr nz, .yes
	ld a, [wStatusFlags3]
	bit BIT_TALKED_TO_TRAINER, a
	ret z ; carry clear from the `and a`
	ldh a, [hActiveSpriteIndex]
	cp 1
	jr nz, .no
	ASSERT PROCEDURAL_FACILITY == PROCEDURAL_CAVE_1 + 2 && PROCEDURAL_FOREST == PROCEDURAL_CAVE_1 + 1
	ldh a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr c, .no
	cp PROCEDURAL_FACILITY + 1
	ret ; carry = in range
.no
	and a
	ret
.yes
	scf
	ret

; GetBaseBattleMusicCategory's Elite Four room test: Lance's room, plus a
; contiguous run of the other six.
	ASSERT BRUNOS_ROOM == LORELEIS_ROOM + 1 && AGATHAS_ROOM == LORELEIS_ROOM + 2
	ASSERT KOGAS_ROOM == LORELEIS_ROOM + 3 && WILLS_ROOM == LORELEIS_ROOM + 4
	ASSERT KARENS_ROOM == LORELEIS_ROOM + 5

JohtoGymMaps:
	db VIOLET_GYM
	db AZALEA_GYM
	db GOLDENROD_GYM
	db ECRUTEAK_GYM
	db CIANWOOD_GYM
	db OLIVINE_GYM
	db MAHOGANY_GYM
	db BLACKTHORN_GYM
	db -1

BattleMusicRamps:
	table_width 2
	dw BattleMusicRampWild
	dw BattleMusicRampTrainer
	dw BattleMusicRampGymLeader
	dw BattleMusicRampFinal
	dw BattleMusicRampStageBoss
	dw BattleMusicRampJohtoTrainer
	dw BattleMusicRampJohtoLeader
	dw BattleMusicRampJohtoBoss
	dw BattleMusicRampJohtoChampion
	dw BattleMusicRampMewtwo
	dw BattleMusicRampRocket
	dw BattleMusicRampHoOh
	dw BattleMusicRampKantoRocket
	dw BattleMusicRampFinalRoute
	dw BattleMusicRampFinalGym
	dw BattleMusicRampMoneyMatch
	dw BattleMusicRampFinalAI
	assert_table_length NUM_BMUSIC_CATEGORIES

; Each ramp: `db first round, song` rows in ascending round order, then -1.
; The first row must be round 0. To make a category change song as the run
; advances, add a row, e.g. `db 4, MUSIC_SOMETHING` plays from round 4 (battle
; 4 * ROUND_BATTLES) on. Every row is also in that category's Endless pool.
BattleMusicRampWild:
	db 0, MUSIC_WILD_BATTLE
	db -1
; Bands 2 (gyms 3-4), 3 (gyms 5-6, GYM_BAND_ROUNDS) and 4 (gyms 7-8) have their
; own themes.
; A band's battles are rounds (first gym - 1) to (last gym - 1): a gym's route
; and gym trainers are fought in the round before its leader's win.
; Round 8 (NUM_ROGUE_ROUNDS) is Victory Road and the first three Elite Four
; members; the last member is routed to the gym leader theme by room.
BattleMusicRampTrainer:
	db 0, MUSIC_TRAINER_BATTLE
	db 2, MUSIC_PIKA_CUP_BATTLE
	db 4, MUSIC_PETIT_CUP_BATTLE
	db 6, MUSIC_POKE_CUP13_BATTLE
	db NUM_ROGUE_ROUNDS, MUSIC_PRIME_CUP_BATTLE
	db -1
	ASSERT (E4_FIRST_BATTLECOUNT + NUM_E4_BATTLES - 2) / ROUND_BATTLES == NUM_ROGUE_ROUNDS
	ASSERT (NUM_ROGUE_ROUNDS * ROUND_BATTLES + 1) / ROUND_BATTLES == NUM_ROGUE_ROUNDS
BattleMusicRampGymLeader:
	db 0, MUSIC_GYM_LEADER_BATTLE
	db -1
BattleMusicRampFinal:
	db 0, MUSIC_FINAL_BATTLE
	db -1
BattleMusicRampStageBoss:
	db 0, MUSIC_WILD_BATTLE
	db -1
BattleMusicRampJohtoTrainer:
	db 0, MUSIC_JOHTO_TRAINER_BATTLE
	db -1
BattleMusicRampJohtoLeader:
	db 0, MUSIC_JOHTO_GYM_BATTLE
	db -1
BattleMusicRampJohtoBoss:
	db 0, MUSIC_SUICUNE_BATTLE
	db -1
BattleMusicRampJohtoChampion:
	db 0, MUSIC_CHAMPION_BATTLE
	db -1
BattleMusicRampMewtwo:
	db 0, MUSIC_MEWTWO_BATTLE
	db -1
BattleMusicRampRocket:
	db 0, MUSIC_ROCKET_BATTLE
	db -1
BattleMusicRampHoOh:
	db 0, MUSIC_HO_OH_BATTLE
	db -1
BattleMusicRampKantoRocket:
	db 0, MUSIC_POKE_CUP_BATTLE
	db -1
BattleMusicRampFinalRoute:
	db 0, MUSIC_TCG_CLUB_MASTER_DUEL
	db -1
BattleMusicRampFinalGym: ; disabled (see .finalTrainer); its TCG2 song gave its slot to Cynthia
	db 0, MUSIC_TCG_CLUB_MASTER_DUEL
	db -1
BattleMusicRampMoneyMatch:
	db 0, MUSIC_MAGIKARP
	db -1
BattleMusicRampFinalAI:
	db 0, MUSIC_CYNTHIA_BATTLE
	db -1
