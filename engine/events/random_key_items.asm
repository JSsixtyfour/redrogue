; Random starter key items: only in pokerandom.gbc (make randomitem), which is
; the release Red ROM with this one change. Palm's gift at the end of the VR
; intro (scripts/SilphCoVR.asm) is three different key items drawn from
; RandomKeyItemPool instead of LEFTOVERS, PP TONIC and KO DEFIANCE. The draw
; happens when he hands them over, so every new game gets its own three.

IF DEF(_RANDOM_ITEMS)

PUSHS
SECTION "Random Key Items", ROMX, BANK[$44]

DEF NUM_RANDOM_KEY_ITEMS EQU KEY_ITEM_MAX_ACTIVE ; all of them fit in the bag

; Gives the items and announces each one. Reached by farcall from
; SilphCoVRKeyItemsText with its text box already open.
GiveRandomKeyItems::
	; Ownership is in SRAM and is written as soon as an item is given, so
	; resetting and loading a save from before the gift would add three more to
	; the first three. Nothing else grants a key item this early: start empty.
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BANK(sKeyItemsBitfield)
	ld [rRAMB], a
	xor a
	ld hl, sKeyItemsBitfield
REPT 4
	ld [hli], a
ENDR
	ld [rRAMG], a

	ld b, NUM_RANDOM_KEY_ITEMS
.nextItem
	push bc
.draw
	ld c, RandomKeyItemPoolEnd - RandomKeyItemPool
	call Rangerandom
	ld e, a
	ld d, 0
	ld hl, RandomKeyItemPool
	add hl, de
	ld a, [hl]
	ld [wCurItem], a
	farcall IsKeyItemOwned ; nz = already drawn (Bankswitch keeps the flags)
	jr nz, .draw
	ld a, [wCurItem]
	ld b, a
	ld c, 1
	call GiveItem ; leaves the name in wStringBuffer
	ld hl, RandomKeyItemReceivedText
	call PrintText
	pop bc
	dec b
	jr nz, .nextItem

	; First-run uses, the same as RogueResetRunState refills for later runs: one
	; per die here, KO DEFIANCE and TURN REWIND in ApplyKeyItemTierEffects.
	ld a, %00010101
	ld [wDiceCharges], a
	farcall ApplyKeyItemTierEffects
	ret

; Every key item except ELEMENT BOY: it does nothing until a gym leader gives a
; cartridge, and the first gym leader gives the item itself anyway.
RandomKeyItemPool:
	table_width 1
	db LEFTOVERS
	db PP_TONIC
	db KO_DEFIANCE
	db SHINY_CHARM
	db AMULET_COIN
	db TURN_REWIND
	db RARE_SCOPE
	db RARE_LENS
	db DV_BOOSTER
	db STAT_BOOSTER
	db DOOR_DICE
	db MON_DICE
	db ITEM_DICE
RandomKeyItemPoolEnd:
	assert_table_length 13

RandomKeyItemReceivedText:
	text_far _RandomKeyItemReceivedText
	sound_get_key_item
	text_promptbutton
	text_end

_RandomKeyItemReceivedText::
	text "<PLAYER> received"
	line "@"
	text_ram wStringBuffer
	text "!@"
	text_end

; The normal text says these items work on their own, which is not true of the
; dice or TURN REWIND.
_RandomKeyItemsExplainText::
	text "Those are KEY"
	line "ITEMS. They only"
	cont "work while they're"
	cont "in your bag, and"
	cont "you keep them"
	cont "between runs."
	done

POPS

ENDC
