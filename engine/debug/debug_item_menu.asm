; ============================================================================
; Debug item screen (debug builds only): set any key item and any bag item.
;
; Opened with SELECT from the option engine (engine/menus/options_menu.asm), so
; it is reachable from the Debug 2 setup screen before a run and from
; START > OPTION at any point during one. The title screen's option page is
; excluded there: no game is loaded behind it.
;
; KEY ITEMS, one row each. LEFT/RIGHT walks OFF, TIER1, TIER2, TIER3.
;   OFF   not owned (ownership, equipped bit and tier all cleared)
;   PC    owned but not equipped. A fourth item lands here because only
;         KEY_ITEM_MAX_ACTIVE can be equipped; RIGHT equips it once there is room
; On ELEMENT BOY, A steps the type, and turning it on unlocks every cartridge.
; Every key item change also refills the per-run uses (KO DEFIANCE, TURN REWIND
; and the changed die), as a new run would.
;
; BAG ITEM, the last row. LEFT/RIGHT picks the item, A steps its count through
; 0, 1, 10, 99.
;
; Not a page of the option engine itself: that engine dispatches rows with
; `jp hl`, so a page must sit in its bank, and bank $3A has no room in the debug
; build. This screen has its own loop and is reached only by farcall.
;
; SCRATCH. No new RAM. wOptionsMenuRow is the cursor and is restored on exit.
; wOptionsMenuPage holds the bag item index and goes back to 0, its only value
; while every page set has one page. wItemQuantity must survive: the Debug 2
; screen keeps its SEED row there.
; ============================================================================

IF DEF(_DEBUG)

PUSHS
SECTION "Debug Item Menu", ROMX, BANK[$44]

DEF DBGITEM_NUM_KEY     EQU 14
DEF DBGITEM_BAG_ROW     EQU DBGITEM_NUM_KEY
DEF DBGITEM_NUM_ROWS    EQU DBGITEM_NUM_KEY + 1
DEF DBGITEM_NUM_BAG     EQU NUM_RECOVERY_ITEMS + NUM_STAT_ITEMS + NUM_VALUABLE_ITEMS
DEF DBGITEM_MAX_TIER    EQU 2 ; internal tiers are 0-based, shown as TIER1-3
DEF DBGITEM_NAME_COL    EQU 2
DEF DBGITEM_VALUE_COL   EQU 14
DEF DBGITEM_COUNT_COL   EQU 16
DEF DBGITEM_VALUE_RIGHT EQU 18
DEF DBGITEM_OWNED       EQU %01
DEF DBGITEM_EQUIPPED    EQU %11 ; owned + active

DebugItemMenu::
	ld a, [wCurItem] ; also wCurPartySpecies
	push af
	ld a, [wItemQuantity]
	push af
	ld a, [wOptionsMenuRow]
	push af
	xor a
	ld [wOptionsMenuRow], a
	ld [wOptionsMenuPage], a
	call DebugItemDrawScreen
.loop
	call JoypadLowSensitivity
	ldh a, [hJoy5]
	ld b, a
	and PAD_B | PAD_START | PAD_SELECT
	jr nz, .exit
	ld a, b
	and PAD_A | PAD_UP | PAD_DOWN | PAD_LEFT | PAD_RIGHT
	jr z, .loop
	push bc
	ld a, SFX_PRESS_AB
	call PlaySound
	pop bc
	bit B_PAD_A, b
	jr nz, .aPressed
	ld a, b
	and PAD_UP | PAD_DOWN
	jr nz, .move
	call DebugItemChange
	jr .redrawRow
.aPressed
	call DebugItemPressA
.redrawRow
	ld a, [wOptionsMenuRow]
	call DebugItemDrawRow
	call DebugItemDrawFooter
	jr .loop
.move
	ld a, [wOptionsMenuRow]
	bit B_PAD_UP, b
	jr nz, .up
	inc a
	cp DBGITEM_NUM_ROWS
	jr c, .storeRow
	xor a
	jr .storeRow
.up
	dec a
	cp $ff
	jr nz, .storeRow
	ld a, DBGITEM_NUM_ROWS - 1
.storeRow
	ld [wOptionsMenuRow], a
	call DebugItemDrawCursor
	call DebugItemDrawFooter
	jr .loop
.exit
	ld a, SFX_PRESS_AB
	call PlaySound
	xor a
	ld [wOptionsMenuPage], a
	pop af
	ld [wOptionsMenuRow], a
	pop af
	ld [wItemQuantity], a
	pop af
	ld [wCurItem], a
	ret

; ============================================================================
; Editing
; ============================================================================

; LEFT/RIGHT on the current row, direction in hJoy5.
DebugItemChange:
	ld a, [wOptionsMenuRow]
	cp DBGITEM_BAG_ROW
	jr nz, DebugItemCycleKey
	ldh a, [hJoy5]
	bit B_PAD_RIGHT, a
	ld a, [wOptionsMenuPage]
	jr nz, .right
	dec a
	cp $ff
	jr nz, .store
	ld a, DBGITEM_NUM_BAG - 1
	jr .store
.right
	inc a
	cp DBGITEM_NUM_BAG
	jr c, .store
	xor a
.store
	ld [wOptionsMenuPage], a
	ret

; a = key item row. Steps its state one place in hJoy5's direction.
DebugItemCycleKey:
	call DebugItemKeyRow ; c = key item index
	push bc
	call DebugItemGetState ; d = owned/active bits, e = tier
	ldh a, [hJoy5]
	and PAD_RIGHT
	ld b, a ; nonzero = RIGHT
	ld a, d
	cp DBGITEM_EQUIPPED
	jr z, .equipped
	and DBGITEM_OWNED
	jr nz, .inPC
; OFF: RIGHT enters at the first tier, LEFT wraps to the last
	ld e, 0
	ld a, b
	and a
	jr nz, .grant
	ld e, DBGITEM_MAX_TIER
.grant
	call DebugItemHasFreeSlot
	ld d, DBGITEM_EQUIPPED
	jr c, .store
	ld d, DBGITEM_OWNED
	jr .store
.inPC
	ld a, b
	and a
	jr z, .off
	call DebugItemHasFreeSlot
	ld d, DBGITEM_EQUIPPED
	jr c, .store
	jr .off
.equipped
	ld a, b
	and a
	ld a, e
	jr z, .tierDown
	cp DBGITEM_MAX_TIER
	jr nc, .off
	inc e
	jr .store
.tierDown
	and a
	jr z, .off
	dec e
	jr .store
.off
	ld de, 0
.store
	pop bc
	push bc
	push de
	call DebugItemPutState
	pop de
	pop bc
	; fall through

; c = the key item index just changed, d = its new owned/active bits, e = tier.
; Brings the run's cached copies in line with SRAM.
DebugItemApplyEffects:
	ld a, c
	cp KEY_ITEM_BIT_ELEMENT_BOY_OWNED / 2
	jr nz, .notElementBoy
	ld a, d
	and a
	jr z, .refresh
	call DebugItemUnlockElementTypes
	jr .refresh
.notElementBoy
; Dice hold 1 + tier charges, two bits each, in key item order
	ASSERT KEY_ITEM_BIT_MON_DICE_OWNED == KEY_ITEM_BIT_DOOR_DICE_OWNED + 2
	ASSERT KEY_ITEM_BIT_ITEM_DICE_OWNED == KEY_ITEM_BIT_DOOR_DICE_OWNED + 4
	sub KEY_ITEM_BIT_DOOR_DICE_OWNED / 2
	jr c, .refresh
	cp 3
	jr nc, .refresh
	add a
	inc a
	ld b, a
	ld c, %11
	inc e
.shift
	dec b
	jr z, .shifted
	sla c
	sla e
	jr .shift
.shifted
	ld a, c
	cpl
	ld c, a
	ld a, [wDiceCharges]
	and c
	or e
	ld [wDiceCharges], a
.refresh
	farcall ApplyKeyItemTierEffects
	ret

; Unlocks all 15 cartridges and, if no type was ever picked, picks the first.
DebugItemUnlockElementTypes:
	call DebugItemOpenSRAM
	ld a, $ff
	ld [sElementBoyCartridges], a
	ld a, $7f
	ld [sElementBoyCartridges + 1], a
	ld a, [sElementBoyType]
	inc a
	jr nz, .done
	ld a, [DebugItemTypes]
	ld [sElementBoyType], a
.done
	xor a
	ld [rRAMG], a
	ret

; A on the current row: ELEMENT BOY's type, or the bag item's count.
DebugItemPressA:
	ld a, [wOptionsMenuRow]
	cp DBGITEM_BAG_ROW
	jr z, .bagCount
	call DebugItemElementRowOwned
	ret z
	call DebugItemFindType ; hl = the current type's record
	ld de, DBGITEM_TYPE_SIZE
	add hl, de
	ld a, [hl]
	cp $ff
	jr nz, .gotType
	ld a, [DebugItemTypes]
.gotType
	ld b, a
	call DebugItemOpenSRAM
	ld a, b
	ld [sElementBoyType], a
	xor a
	ld [rRAMG], a
	farcall RogueElementBoyRefreshCache
	ret
.bagCount
	call DebugItemBagEntry ; hl = the count
	ld a, [hl]
	ld b, 1
	and a
	jr z, .storeCount
	ld b, 10
	cp b
	jr c, .storeCount
	ld b, 99
	cp b
	jr c, .storeCount
	ld b, 0
.storeCount
	ld [hl], b
	ret

; ============================================================================
; State
; ============================================================================

DebugItemOpenSRAM:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ret

; a = key item row. Returns [wCurItem] = its item id, c = its key item index.
; Clobbers af, b, hl.
DebugItemKeyRow:
	add a
	ld c, a
	ld b, 0
	ld hl, DebugItemKeyTable
	add hl, bc
	ld a, [hli]
	ld [wCurItem], a
	ld c, [hl]
	ret

; c = key item index. Returns hl = its byte in sKeyItemsBitfield and b = the
; shift of its two bits. sKeyItemTiers is laid out the same way, 4 bytes on.
; Clobbers af, de.
DebugItemLocate:
	ASSERT sKeyItemTiers == sKeyItemsBitfield + 4
	ld a, c
	and 3
	add a
	ld b, a
	ld a, c
	srl a
	srl a
	ld e, a
	ld d, 0
	ld hl, sKeyItemsBitfield
	add hl, de
	ret

; c = key item index. Returns d = its owned (bit 0) and active (bit 1) bits,
; e = its tier. Clobbers af, b, hl.
DebugItemGetState:
	call DebugItemLocate
	call DebugItemOpenSRAM
	ld d, [hl]
	inc hl
	inc hl
	inc hl
	inc hl
	ld e, [hl]
	xor a
	ld [rRAMG], a
	inc b
.shift
	dec b
	jr z, .shifted
	srl d
	srl e
	jr .shift
.shifted
	ld a, d
	and %11
	ld d, a
	ld a, e
	and %11
	ld e, a
	ret

; The reverse: c = key item index, d = owned/active bits, e = tier.
; Clobbers af, bc, de, hl.
DebugItemPutState:
	push de
	call DebugItemLocate
	pop de
	ld c, %11
	inc b
.shift
	dec b
	jr z, .shifted
	sla c
	sla d
	sla e
	jr .shift
.shifted
	call DebugItemOpenSRAM
	ld a, c
	cpl
	ld c, a
	ld a, [hl]
	and c
	or d
	ld [hli], a
	inc hl
	inc hl
	inc hl
	ld a, [hl]
	and c
	or e
	ld [hl], a
	xor a
	ld [rRAMG], a
	ret

; Carry set if another key item can be equipped. Clobbers af, hl.
; Preserves bc, de.
DebugItemHasFreeSlot:
	push bc
	push de
	lb bc, 0, 0 ; b = equipped so far, c = key item row
.loop
	push bc
	ld hl, DebugItemKeyTable + 1
	ld b, 0
	add hl, bc
	add hl, bc
	ld c, [hl]
	call DebugItemGetState
	pop bc
	ld a, d
	cp DBGITEM_EQUIPPED
	jr nz, .next
	inc b
.next
	inc c
	ld a, c
	cp DBGITEM_NUM_KEY
	jr c, .loop
	ld a, b
	cp KEY_ITEM_MAX_ACTIVE
	pop de
	pop bc
	ret

; Returns [wCurItem] = the bag row's item and hl = its count byte. Reads the
; pocket tables themselves, so an item appended to one shows up here.
; Clobbers af, bc, de.
DebugItemBagEntry:
	ld a, [wOptionsMenuPage]
	ld hl, RecoveryItemTable
	ld de, wRecoveryItemCounts
	cp NUM_RECOVERY_ITEMS
	jr c, .gotPocket
	sub NUM_RECOVERY_ITEMS
	ld hl, StatItemTable
	ld de, wStatItemCounts
	cp NUM_STAT_ITEMS
	jr c, .gotPocket
	sub NUM_STAT_ITEMS
	ld hl, ValuableItemTable
	ld de, wValuableItemCounts
.gotPocket
	ld c, a
	ld b, 0
	add hl, bc
	push hl
	ld h, d
	ld l, e
	add hl, bc
	pop de
	push hl ; the count
	ld h, d
	ld l, e
	ld de, wCurItem
	ld bc, 1
	ASSERT BANK(RecoveryItemTable) == BANK(StatItemTable)
	ASSERT BANK(RecoveryItemTable) == BANK(ValuableItemTable)
	ld a, BANK(RecoveryItemTable)
	call FarCopyData
	pop hl
	ret

; NZ if the cursor is on ELEMENT BOY and it is owned. Clobbers af, bc, de, hl.
DebugItemElementRowOwned:
	ld a, [wOptionsMenuRow]
	cp DBGITEM_BAG_ROW
	jr z, .no
	call DebugItemKeyRow
	ld a, c
	cp KEY_ITEM_BIT_ELEMENT_BOY_OWNED / 2
	jr nz, .no
	call DebugItemGetState
	ld a, d
	and DBGITEM_OWNED
	ret
.no
	xor a
	ret

; Returns hl = the DebugItemTypes record of ELEMENT BOY's current type, or the
; first record if it has none. Clobbers af, bc, de.
DebugItemFindType:
	call DebugItemOpenSRAM
	ld a, [sElementBoyType]
	ld b, a
	xor a
	ld [rRAMG], a
	ld hl, DebugItemTypes
	ld de, DBGITEM_TYPE_SIZE
.scan
	ld a, [hl]
	cp $ff ; end of the table, and also what "no type picked" is stored as
	jr z, .none
	cp b
	ret z
	add hl, de
	jr .scan
.none
	ld hl, DebugItemTypes
	ret

; ============================================================================
; Drawing
; ============================================================================

DebugItemDrawScreen:
	xor a
	ldh [hAutoBGTransferEnabled], a
	call ClearScreen
	call Delay3
	hlcoord 0, 0
	lb bc, DBGITEM_NUM_ROWS, SCREEN_WIDTH - 2
	call TextBoxBorder
	xor a
.rowLoop
	push af
	call DebugItemDrawRow
	pop af
	inc a
	cp DBGITEM_NUM_ROWS
	jr c, .rowLoop
	call DebugItemDrawCursor
	call DebugItemDrawFooter
	ld a, 1
	ldh [hAutoBGTransferEnabled], a
	jp Delay3

; a = row. Returns hl = its name cell. Clobbers af, bc.
DebugItemRowCoord:
	hlcoord DBGITEM_NAME_COL, 1
	ld bc, SCREEN_WIDTH
	jp AddNTimes

; hl = first cell, b = how many to blank. Preserves hl.
DebugItemBlank:
	push hl
	ld a, ' '
.loop
	ld [hli], a
	dec b
	jr nz, .loop
	pop hl
	ret

; a = row. Draws its name and value. Clobbers all.
DebugItemDrawRow:
	push af
	call DebugItemRowCoord
	ld b, DBGITEM_VALUE_RIGHT - DBGITEM_NAME_COL + 1
	call DebugItemBlank
	pop af
	push hl
	cp DBGITEM_BAG_ROW
	jr z, .bag
	call DebugItemKeyRow ; c = key item index
	pop hl
	push hl
	push bc
	call DebugItemPlaceName
	pop bc
	call DebugItemGetState
	pop hl
	ld bc, DBGITEM_VALUE_COL - DBGITEM_NAME_COL
	add hl, bc
	ld a, d
	cp DBGITEM_EQUIPPED
	jr z, .equipped
	and DBGITEM_OWNED
	ld de, DebugItemOffText
	jp z, PlaceString
	ld de, DebugItemPCText
	jp PlaceString
.equipped
	ld a, e
	add '1'
	push af
	ld de, DebugItemTierText
	call PlaceString
	ld bc, DBGITEM_VALUE_RIGHT - DBGITEM_VALUE_COL
	add hl, bc
	pop af
	ld [hl], a
	ret
.bag
	call DebugItemBagEntry
	ld d, h
	ld e, l ; de = the count
	pop hl
	push hl
	push de
	call DebugItemPlaceName
	pop de
	pop hl
	ld bc, DBGITEM_COUNT_COL - DBGITEM_NAME_COL
	add hl, bc
	ld [hl], '×'
	inc hl
	lb bc, 1, 2
	jp PrintNumber

; hl = cell, [wCurItem] = item. Clobbers all.
DebugItemPlaceName:
	ld a, [wCurItem]
	ld [wNamedObjectIndex], a
	call GetItemName ; de = wNameBuffer; preserves hl
	jp PlaceString

DebugItemDrawCursor:
	ld c, 0
	hlcoord 1, 1
.loop
	ld a, [wOptionsMenuRow]
	cp c
	ld a, ' '
	jr nz, .place
	ld a, '▷'
.place
	ld [hl], a
	ld de, SCREEN_WIDTH
	add hl, de
	inc c
	ld a, c
	cp DBGITEM_NUM_ROWS
	jr c, .loop
	ret

; What the current row's buttons do, below the box.
DebugItemDrawFooter:
	hlcoord 1, SCREEN_HEIGHT - 1
	ld b, SCREEN_WIDTH - 2
	call DebugItemBlank
	push hl
	ld de, DebugItemBagHelp
	ld a, [wOptionsMenuRow]
	cp DBGITEM_BAG_ROW
	jr z, .place
	call DebugItemElementRowOwned
	ld de, DebugItemKeyHelp
	jr z, .place
	call DebugItemFindType
	inc hl
	ld d, h
	ld e, l ; the type's name
	pop hl
	push hl
	ld bc, DebugItemTypeHelpEnd - DebugItemTypeHelp
	add hl, bc
	call PlaceString
	ld de, DebugItemTypeHelp
.place
	pop hl
	jp PlaceString

; ============================================================================
; Data
; ============================================================================

; KEEP IN SYNC with KeyItemPocketTable (custom_functions/key_item_pocket.asm);
; test_debug_item_menu.py compares them.
DebugItemKeyTable:
	db LEFTOVERS,    KEY_ITEM_BIT_LEFTOVERS_OWNED / 2
	db PP_TONIC,     KEY_ITEM_BIT_PP_TONIC_OWNED / 2
	db KO_DEFIANCE,  KEY_ITEM_BIT_KO_DEFIANCE_OWNED / 2
	db SHINY_CHARM,  KEY_ITEM_BIT_SHINY_CHARM_OWNED / 2
	db AMULET_COIN,  KEY_ITEM_BIT_AMULET_COIN_OWNED / 2
	db TURN_REWIND,  KEY_ITEM_BIT_TURN_REWIND_OWNED / 2
	db RARE_SCOPE,   KEY_ITEM_BIT_RARE_SCOPE_OWNED / 2
	db RARE_LENS,    KEY_ITEM_BIT_RARE_LENS_OWNED / 2
	db DV_BOOSTER,   KEY_ITEM_BIT_DV_BOOSTER_OWNED / 2
	db STAT_BOOSTER, KEY_ITEM_BIT_STAT_BOOSTER_OWNED / 2
	db DOOR_DICE,    KEY_ITEM_BIT_DOOR_DICE_OWNED / 2
	db MON_DICE,     KEY_ITEM_BIT_MON_DICE_OWNED / 2
	db ITEM_DICE,    KEY_ITEM_BIT_ITEM_DICE_OWNED / 2
	db ELEMENT_BOY,  KEY_ITEM_BIT_ELEMENT_BOY_OWNED / 2
	ASSERT @ - DebugItemKeyTable == DBGITEM_NUM_KEY * 2

DebugItemOffText:  db "  OFF@"
DebugItemPCText:   db "   PC@"
DebugItemTierText: db "TIER@"

; at most SCREEN_WIDTH - 2 characters
DebugItemKeyHelp:  db "LEFT/RIGHT: TIER@"
DebugItemBagHelp:  db "LEFT/RIGHT A:COUNT@"
DebugItemTypeHelp: db "A:TYPE "
DebugItemTypeHelpEnd:
	db "@"

; type, name padded to 8
DEF DBGITEM_TYPE_SIZE EQU 10
DebugItemTypes:
	db NORMAL,       "NORMAL  @"
	db FIGHTING,     "FIGHTING@"
	db FLYING,       "FLYING  @"
	db POISON,       "POISON  @"
	db GROUND,       "GROUND  @"
	db ROCK,         "ROCK    @"
	db BUG,          "BUG     @"
	db GHOST,        "GHOST   @"
	db FIRE,         "FIRE    @"
	db WATER,        "WATER   @"
	db GRASS,        "GRASS   @"
	db ELECTRIC,     "ELECTRIC@"
	db PSYCHIC_TYPE, "PSYCHIC @"
	db ICE,          "ICE     @"
	db DRAGON,       "DRAGON  @"
	ASSERT @ - DebugItemTypes == 15 * DBGITEM_TYPE_SIZE
	db $ff ; end

POPS

ENDC
