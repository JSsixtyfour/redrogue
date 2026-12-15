; ============================================================
; What a mini-boss says, and what his lobby sign says. Same section ($42) as
; miniboss_stage.asm, whose MiniBossOfferedType picks the line.
;
; Each entry point is a text stream for text_far, so a stage script or a sign
; needs one 5-byte wrapper whoever the boss is. bc is the live text cursor all the
; way through: nothing here may change it.
;
; Red only ever says "...". Green's lines are placeholders for the author.
; ============================================================

; hl = table of NUM_MINIBOSS_TYPES text pointers -> hl = the offered boss's.
; Keeps bc/de.
PickMiniBossText:
	push hl
	call MiniBossOfferedType
	pop hl
	and a
	jr z, .first                    ; nothing offered (never in play): row 1
	dec a
.first
	add a
	add l
	ld l, a
	jr nc, .noCarry
	inc h
.noCarry
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ret

; Before the battle, on his stage.
MiniBossBattleText::
	text_asm
	ld hl, .texts
	jp PickMiniBossText
.texts
	dw .rival
	dw .giovanni
	dw MiniBossNoText               ; Koichi speaks in scripts/FightingDojo.asm
	dw _RedMiniBossBattleText
	dw _GreenMiniBossBattleText
	ASSERT @ - .texts == NUM_MINIBOSS_TYPES * 2
.rival
	text_far _CeruleanCityRivalPreBattleText
	text_end
.giovanni
	text_far _RocketHideoutB4FGiovanniImpressedYouGotHereText
	text_end

; His defeat, in the battle. Prints after "NAME: " on the same line.
MiniBossEndBattleText::
	text_asm
	ld hl, .texts
	jp PickMiniBossText
.texts
	dw .rival
	dw .giovanni
	dw MiniBossNoText
	dw _RedMiniBossEndBattleText
	dw _GreenMiniBossEndBattleText
	ASSERT @ - .texts == NUM_MINIBOSS_TYPES * 2
.rival
	text_far _Route22Rival1DefeatedText
	text_end
.giovanni
	text_far _GiovanniMiniBossEndBattleText
	text_end

; Talking to him again once the reward is taken.
MiniBossAfterBattleText::
	text_asm
	ld hl, .texts
	jp PickMiniBossText
.texts
	dw .rival
	dw .giovanni
	dw MiniBossNoText
	dw _RedMiniBossAfterBattleText
	dw _GreenMiniBossAfterBattleText
	ASSERT @ - .texts == NUM_MINIBOSS_TYPES * 2
.rival
	text_far _Route22RivalAfterBattleText1
	text_end
.giovanni
	text_far _RocketHideoutB4FGiovanniHopeWeMeetAgainText
	text_end

MiniBossNoText:
	text_end

; ------------------------------------------------------------
; RED AND GREEN'S MINI-BOSS LINES. Each is its own text: edit freely.
; Lines are 17 tiles at most. Their Champion lines are in text/ChampionsRoom.asm.
; ------------------------------------------------------------

; 1. Before the battle.
_RedMiniBossBattleText::
	text "..."
	done

_GreenMiniBossBattleText::
	text "Oh, I get it! You"
	line "came for a battle"
	cont "with me, too,"
	cont "huh?"
	done

; 2. Defeated, still in the battle. Prints after "RED: " / "GREEN: ", so the first
; line has only 12 / 10 tiles left. Must end in `prompt`.
_RedMiniBossEndBattleText::
	text "..."
	prompt

_GreenMiniBossEndBattleText::
	text "Aww! I"
	line "lost!"
	prompt

; 3. After the battle: talked to again once the reward is taken.
_RedMiniBossAfterBattleText::
	text "..."
	done

_GreenMiniBossAfterBattleText::
	text "INSERT TEXT HERE"
	done

; The lobby sign of the door that leads to the boss: door number if both doors are
; open, name, RARITY BOOST, then the door's item prize.
MACRO miniboss_sign_name
	text \1
	line "RARITY BOOST"
	cont "@"
	text_asm
	jr .pickPrize
ENDM

MiniBossSignText::
	text_asm
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_DOOR, a
	ld hl, .door1
	ret z
	ld hl, .door2
	ret
.door1
	text_far _LobbyDoor1InlineHeadingText
	text_asm
	jr .pickName
.door2
	text_far _LobbyDoor2InlineHeadingText
	text_asm
.pickName
	ld hl, .names
	jp PickMiniBossText
.names
	dw .rival
	dw .giovanni
	dw .karate
	dw .red
	dw .green
	ASSERT @ - .names == NUM_MINIBOSS_TYPES * 2
.rival
	miniboss_sign_name "RIVAL"
.giovanni
	miniboss_sign_name "GIOVANNI"
.karate
	miniboss_sign_name "KOICHI"
.red
	miniboss_sign_name "RED"
.green
	miniboss_sign_name "GREEN"

.pickPrize
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_DOOR, a
	ld a, [wRogueDoor1]             ; the door's item category, 0-3
	jr z, .haveDoor
	ld a, [wRogueDoor2]
.haveDoor
	ld hl, .healing
	and a
	ret z
	ld hl, .stat
	dec a
	ret z
	ld hl, .tm
	dec a
	ret z
	ld hl, .money
	ret
.healing
	text "HEALING ITEMS@"
	text_end
.stat
	text "STAT BOOSTS@"
	text_end
.tm
	text "TM ITEMS@"
	text_end
.money
	text "MONEY@"
	text_end
