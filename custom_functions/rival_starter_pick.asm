; ============================================================
; Blue's starter pick in Oak's Lab.
;
; Own section since 2026-12-20 (it was in "rogue", $38, which had 5 B free when
; the defensive scoring below was added). Reached only by the rfarcall in
; scripts/OaksLab.asm; everything it calls is HOME or a farcall.
; ============================================================
SECTION "Rival Starter Pick", ROMX

; Choose Blue's starter from the two slots the player did NOT take.
; in:  e = player's chosen slot (1..3)   [passed via 'e' because farcall/Bankswitch
;         clobbers a/bc/hl but preserves d/e]
; out: wRivalStarter              = Blue's chosen species
;      wRivalStarterBallSpriteIndex = ROGUE_STARTER_POKEBALL_1/2/3 (1-based object const) of that slot
;      wPlayerStarter/wPlayerStarterForm = the player's own pick, recorded here because
;         every pick path already funnels through this call (bank $07 has no room)
; Priority: higher rarity class > higher matchup score against the player's
; starter (.candidateScore: attack first, then defense) > random.
RivalPickStarter::
	; player ball index p = e - 1
	ld a, e
	dec a
	push af                       ; save p
	; defender types = the player's starter's types (into wBattleMonType/+1)
	call .speciesFromIndex        ; a(=p) -> a = player's species, hl = its wRoguePokemon slot
	ld [wCurSpecies], a
	ld [wFormContextSpecies], a   ; form follows below
	ld [wPlayerStarter], a        ; named by Oak's champion text (ChampionsRoom)
	ld de, wRoguePokemonForm1 - wRoguePokemon1
	add hl, de
	ld a, [hl]
	ld [wPlayerStarterForm], a
	; the starter's FORM types (species context set above): against an
	; A-VULPIX the rival used to pick as if it faced a Fire type
	ld [wFormContextForm], a
	call GetMonHeader
	ld a, [wMonHType1]
	ld [wBattleMonType], a
	ld a, [wMonHType2]
	ld [wBattleMonType + 1], a
	pop af                        ; a = p
	; candidate ball indices: candA in d, candB in e
	ld d, 0
	or a
	jr nz, .candA
	ld d, 1                       ; p==0 -> candA=1
.candA
	ld e, 2
	cp 2
	jr nz, .candB
	ld e, 1                       ; p==2 -> candB=1
.candB
	; tierA (from candA)
	ld a, d
	call .speciesFromIndex        ; a = speciesA
	ld b, a
	call .classOfSpecies          ; b = tierA
	push bc                       ; save tierA
	; tierB (from candB)
	ld a, e
	call .speciesFromIndex        ; a = speciesB
	ld b, a
	call .classOfSpecies          ; b = tierB
	pop af                        ; a = tierA (high byte of saved bc)
	cp b
	jr z, .tie
	jr c, .chooseB                ; tierA < tierB
.chooseA                          ; tierA > tierB
	ld a, d
	jr .commit
.chooseB
	ld a, e
	jr .commit
.tie
	; equal rarity: the higher matchup score wins, equal scores go to a coin
	push de                       ; save candA(d)/candB(e)
	ld a, d
	call .candidateScore          ; a = scoreA
	pop de
	push de
	push af                       ; save scoreA
	ld a, e
	call .candidateScore          ; a = scoreB
	ld b, a
	pop af                        ; a = scoreA
	pop de                        ; d=candA, e=candB
	cp b
	jr z, .tieRandom
	ld a, d
	jr nc, .commit                ; scoreA > scoreB
	ld a, e
	jr .commit
.tieRandom
	call Random
	and 1
	jr z, .commitD
	ld a, e
	jr .commit
.commitD
	ld a, d
.commit
	; a = chosen 0-based ball index (0..2)
	push af
	call .speciesFromIndex        ; a = chosen species
	ld [wRivalStarter], a         ; stable WRAM - see the union note in wram.asm
	ld de, wRoguePokemonForm1 - wRoguePokemon1
	add hl, de
	ld b, [hl]
	swap b                        ; high nibble = chosen form, low nibble = ball 1..3
	pop af
	inc a
	or b
	ld [wRivalStarterBallSpriteIndex], a
	ret

; a = ball index (0..2) -> a = wRoguePokemon(index+1). Preserves bc/de.
.speciesFromIndex
	push de
	ld hl, wRoguePokemon1
	ld e, a
	ld d, 0
	add hl, de
	ld a, [hl]
	pop de
	ret

; b = species -> b = rarity class (1..4; 1 for a species in no pool). Preserves de.
.classOfSpecies
	push de
	ld e, b
	farcall RogueClassifySpeciesFar ; e = class (only d/e survive the farcall)
	ld b, e
	pop de
	ret

; a = candidate ball index; defender (player) types already in wBattleMonType/+1.
; -> a = matchup score 0..9, higher is better for Blue:
;      +5 if a candidate type is super-effective vs the player's types (attack)
;      +4/3/2/1/0 for the player's best type vs the candidate (defense):
;         immune / resisted (0.25x or 0.5x) / neutral / 2x / 4x
;    Attack outweighs any defense difference (5 > 4).
; Combined dual-type multipliers throughout (AIGetTypeEffectiveness).
; Clobbers bc/de/hl. wBattleMonType holds the player's types again on return.
.candidateScore
	call .speciesFromIndex
	ld [wCurSpecies], a
	ld [wFormContextSpecies], a
	ld de, wRoguePokemonForm1 - wRoguePokemon1
	add hl, de
	ld a, [hl]
	ld [wFormContextForm], a
	call GetMonHeader             ; wMonHType1/2 = candidate's types
	; attack: the candidate's types against the player's
	call .maxEffectiveness
	cp SUPER_EFFECTIVE            ; ld below keeps the flags
	ld a, 0
	jr c, .noAttack
	ld a, 5
.noAttack
	push af
	; defense: the player's types against the candidate's
	call .swapTypes               ; wBattleMonType = candidate, wMonHType1/2 = player
	call .maxEffectiveness
	push af
	call .swapTypes               ; put the player back as the defender
	pop af                        ; a = player's best multiplier vs the candidate
	ld c, 4
	and a
	jr z, .ranked                 ; immune
	dec c
	cp EFFECTIVE
	jr c, .ranked                 ; resisted
	dec c
	cp EFFECTIVE + 1
	jr c, .ranked                 ; neutral
	dec c
	cp SUPER_EFFECTIVE + 1
	jr c, .ranked                 ; 2x
	dec c                         ; 4x
.ranked
	pop af                        ; a = attack points
	add c
	ret

; -> a = the larger multiplier of wMonHType1 and wMonHType2 attacking
;    wBattleMonType/+1 (tenths: 0, 2, 5, 10, 20 or 40). Clobbers bc/de/hl.
.maxEffectiveness
	ld a, [wMonHType1]
	call .effectiveness
	push af
	ld a, [wMonHType2]
	call .effectiveness
	pop bc                        ; b = first multiplier
	cp b
	ret nc
	ld a, b
	ret

; a = attacking type -> a = multiplier vs wBattleMonType/+1. Clobbers bc/de/hl.
.effectiveness
	ld [wEnemyMoveType], a
	callfar AIGetTypeEffectiveness
	ld a, [wTypeEffectiveness]
	ret

; Swap wMonHType1/2 with wBattleMonType/+1. Clobbers af/bc/hl.
.swapTypes
	ld hl, wMonHType1
	ld bc, wBattleMonType
	call .swapByte
.swapByte
	ld a, [bc]
	push af
	ld a, [hl]
	ld [bc], a
	pop af
	ld [hli], a
	inc bc
	ret
