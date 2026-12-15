HealEffect_:
	ldh a, [hWhoseTurn]
	and a
	ld de, wBattleMonHP
	ld hl, wBattleMonMaxHP
	ld a, [wPlayerMoveNum]
	jr z, .healEffect
	ld de, wEnemyMonHP
	ld hl, wEnemyMonMaxHP
	ld a, [wEnemyMoveNum]
.healEffect
	ld b, a
	ld a, [de]
	cp [hl] ; compares the MOST significant HP bytes (current vs max)
	; Shin Red import Phase 4 (4.15): vanilla threw this comparison away and kept
	; only its carry, so the full-HP test reduced to "low bytes differ by exactly
	; the borrow" - true whenever the HP gap was 255 or 511, which wrongly
	; reported "already at max HP". e.g. current 1 / max 256: carry is set, then
	; the low-byte sbc gives 1 - 0 - 1 = 0. Branching out on a high-byte mismatch
	; is sufficient: if those differ, HP provably is not full.
	inc de
	inc hl
	jr nz, .passed ; high bytes differed, so HP is not full - skip the test below
	ld a, [de]
	sbc [hl]
	jp z, .failed ; no effect if user's HP is already at its maximum
.passed
	ld a, b
	cp REST
	jr nz, .healHP
	; de is the live current-HP pointer: the Bridge predicate loads d and e
	; with its own arguments, so it must be saved across the farcall.
	push hl
	push de
	farcall RestPrecheck ; Bridge Rest block + Sleep Clause release
	pop de
	pop hl
	jp c, .failed
	; The pushed flags carry "full heal" into .healHP. The farcall destroyed
	; vanilla's Z from cp REST, so set Z again explicitly.
	xor a
	push hl
	push de
	push af
	ld c, MOVE_ANNOUNCE_DELAY
	call DelayFrames
	ld hl, wBattleMonStatus
	ldh a, [hWhoseTurn]
	and a
	jr z, .restEffect
	ld hl, wEnemyMonStatus
.restEffect
	; Shin Red import Phase 13.2: Rest cured the status byte but left the
	; burn/paralysis stat penalty and the Toxic bit. A stale BADLY_POISONED kept
	; Leech Seed's damage ramping. UndoBurnParStats reads the status, so it runs
	; before the write below; hWhoseTurn already names the Rest user.
	push hl
	farcall UndoBurnParStats
	ld hl, wPlayerBattleStatus3
	ld de, wPlayerToxicCounter
	ldh a, [hWhoseTurn]
	and a
	jr z, .clearToxic
	ld hl, wEnemyBattleStatus3
	ld de, wEnemyToxicCounter
.clearToxic
	res BADLY_POISONED, [hl]
	xor a
	ld [de], a
	pop hl
	ld a, [hl]
	and a
	ld [hl], 2 ; clear status and set number of turns asleep to 2
	ld hl, StartedSleepingEffect ; if mon didn't have an status
	jr z, .printRestText
	ld hl, FellAsleepBecameHealthyText ; if mon had an status
.printRestText
	call PrintText
	pop af
	pop de
	pop hl
.healHP
	ld a, [hld]
	ld [wHPBarMaxHP], a
	ld c, a
	ld a, [hl]
	ld [wHPBarMaxHP+1], a
	ld b, a
	jr z, .gotHPAmountToHeal
; Recover and Softboiled only heal for half the mon's max HP
	srl b
	rr c
.gotHPAmountToHeal
	push hl
	push de
	ld d, b
	ld e, c
	farcall BridgeScalePlayerHealingMoveAmount
	ld b, d
	ld c, e
	pop de
	pop hl
; update HP
	ld a, [de]
	ld [wHPBarOldHP], a
	add c
	ld [de], a
	ld [wHPBarNewHP], a
	dec de
	ld a, [de]
	ld [wHPBarOldHP+1], a
	adc b
	ld [de], a
	ld [wHPBarNewHP+1], a
	inc hl
	inc de
	ld a, [de]
	dec de
	sub [hl]
	dec hl
	ld a, [de]
	sbc [hl]
	jr c, .playAnim
; copy max HP to current HP if an overflow occurred
	ld a, [hli]
	ld [de], a
	ld [wHPBarNewHP+1], a
	inc de
	ld a, [hl]
	ld [de], a
	ld [wHPBarNewHP], a
.playAnim
	ld hl, PlayCurrentMoveAnimation
	call EffectCallBattleCore
	ldh a, [hWhoseTurn]
	and a
	hlcoord 10, 9
	ld a, $1
	jr z, .updateHPBar
	hlcoord 2, 2
	xor a
.updateHPBar
	ld [wHPBarType], a
	predef UpdateHPBar2
	ld hl, DrawHUDsAndHPBars
	call EffectCallBattleCore
	ld hl, RegainedHealthText
	jp PrintText
.failed
	ld c, MOVE_ANNOUNCE_DELAY
	call DelayFrames
	ld hl, PrintButItFailedText_
	jp EffectCallBattleCore

StartedSleepingEffect:
	text_far _StartedSleepingEffect
	text_end

FellAsleepBecameHealthyText:
	text_far _FellAsleepBecameHealthyText
	text_end

RegainedHealthText:
	text_far _RegainedHealthText
	text_end
