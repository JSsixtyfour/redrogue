; INPUT:
; [wListMenuID] = list menu ID
; [wListPointer] = address of the list (2 bytes)
DisplayListMenuID::
	xor a
	ldh [hAutoBGTransferEnabled], a ; disable auto-transfer
	ld a, 1
	ldh [hJoy7], a ; joypad state update flag
	ld a, [wBattleType]
	and a ; is it the Old Man battle?
	jr nz, .specialBattleType
	ld a, $01 ; hardcoded bank
	jr .bankswitch
.specialBattleType ; Old Man battle
	ld a, BANK(DisplayBattleMenu)
.bankswitch
	call BankswitchHome
	ld hl, wStatusFlags5
	set BIT_NO_TEXT_DELAY, [hl]
	xor a
	ld [wMenuItemToSwap], a ; 0 means no item is currently being swapped
	ld [wListCount], a
	ld a, [wListPointer]
	ld l, a
	ld a, [wListPointer + 1]
	ld h, a ; hl = address of the list
	ld a, [hl] ; the first byte is the number of entries in the list
	ld [wListCount], a
	; Item pockets are rebuilt, but the shared scroll/cursor can belong to a
	; longer list. Validate before descriptions or names can read past $ff.
	; Keep valid positions, including CANCEL at index count; reset stale ones.
	ld a, [wListMenuID]
	cp ITEMLISTMENU
	jr nz, .positionReady
	ld a, [wListScrollOffset]
	ld b, a
	ld a, [wListCount]
	sub b
	jr c, .resetPosition
	ld b, a ; entries remaining before CANCEL, without an overflowing sum
	ldh a, [hCurrentMenuItem]
	cp 3 ; the list cursor has rows 0..2
	jr nc, .resetPosition
	cp b
	jr c, .positionReady
	jr z, .positionReady
.resetPosition
	xor a
	ld [wListScrollOffset], a
	ldh [hCurrentMenuItem], a
.positionReady
	ld a, LIST_MENU_BOX
	ld [wTextBoxID], a
	call DisplayTextBoxID ; draw the menu text box
	call UpdateSprites ; disable sprites behind the text box
; The hlcoord/lb de that used to sit here (vanilla flagged them "appears to be
; useless") really were dead - UpdateSprites takes no arguments and nothing
; below reads hl or de before overwriting them. Reclaimed for ROM0 headroom.
	ld a, [wListMenuID]
	and a ; PCPOKEMONLISTMENU?
	jr nz, .skipMovingSprites
	call UpdateSprites
.skipMovingSprites
	ld a, 1 ; max menu item ID is 1 if the list has less than 2 entries
	ld [wMenuWatchMovingOutOfBounds], a
	ld a, [wListCount]
	cp 2 ; does the list have less than 2 entries?
	jr c, .setMenuVariables
	ld a, 2 ; max menu item ID is 2 if the list has at least 2 entries
.setMenuVariables
	ld [wMaxMenuItem], a
	ld a, 4
	ld [wTopMenuItemY], a
	ld a, 5
	ld [wTopMenuItemX], a
	ld a, PAD_A | PAD_B | PAD_SELECT | PAD_RIGHT | PAD_LEFT ; marcelnote - added PAD_RIGHT | PAD_LEFT for bag pockets
	ld [wMenuWatchedKeys], a
	; Print the initial bag/mart description only after the list input context is
	; active. PrintBagInfoText deliberately rejects stale list IDs while
	; wMenuWatchMovingOutOfBounds is zero.
	ld a, [wListMenuID]
	cp ITEMLISTMENU
	jr z, .doPrintBagInfo
	cp CREDITLISTMENU
	jr z, .doPrintBagInfo
	cp PRICEDITEMLISTMENU
	jr nz, .skipBagInfo
.doPrintBagInfo
	rfarcall PrintBagInfoText ; in ROMX
.skipBagInfo
	ld c, 10
	call DelayFrames

DisplayListMenuIDLoop::
	xor a
	ldh [hAutoBGTransferEnabled], a ; disable transfer
	call PrintListMenuEntries
	ld a, 1
	ldh [hAutoBGTransferEnabled], a ; enable transfer
	call Delay3
	ld a, [wBattleType]
	and a ; is it the Old Man battle?
	jr z, .notOldManBattle
; Old Man battle
	ld a, '▶'
	ldcoord_a 5, 4 ; place menu cursor in front of first menu entry
	ld c, 80
	call DelayFrames
	xor a
	ldh [hCurrentMenuItem], a
	hlcoord 5, 4
	ld a, l
	ld [wMenuCursorLocation], a
	ld a, h
	ld [wMenuCursorLocation + 1], a
	jr .buttonAPressed
.notOldManBattle
	call LoadGBPal
	; Only print bag info box in the bag pocket context, not mart/PC/other menus
	ld a, [wListMenuID]
	cp ITEMLISTMENU
	jr nz, .readInput
    rfarcall PrintBagInfoText ; in ROMX
.readInput::
	call HandleMenuInput
	push af
	call PlaceMenuCursor
	pop af
	bit B_PAD_A, a
	jp z, .checkOtherKeys
.buttonAPressed
    ld hl, wBagPocketsFlags ; marcelnote - for bag pockets and TM printing
    res BIT_PRINT_INFO_BOX, [hl]
	ldh a, [hCurrentMenuItem]
	call PlaceUnfilledArrowMenuCursor

; The $01 seeding of wMenuExitMethod/wChosenMenuItem that used to sit here was
; dead (vanilla said so): every exit from this point writes both - ExitListMenu
; sets CANCELLED_MENU plus the cursor index, and the fall-through path sets
; CHOSE_MENU_ITEM plus the index. Reclaimed for ROM0 headroom.
	xor a
	ld [wMenuWatchMovingOutOfBounds], a
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld a, [wListScrollOffset]
	add c
	ld c, a
	ld a, [wListCount]
	and a ; is the list empty?
	jp z, ExitListMenu ; if so, exit the menu
	dec a
	cp c ; did the player select Cancel?
	jp c, ExitListMenu ; if so, exit the menu
	ld a, c
	ldh [hWhichPokemon], a
	ld a, [wListMenuID]
	cp ITEMLISTMENU
	jr nz, .skipMultiplying
; if it's an item menu
	sla c ; item entries are 2 bytes long, so multiply by 2
.skipMultiplying
	ld a, [wListPointer]
	ld l, a
	ld a, [wListPointer + 1]
	ld h, a
	inc hl ; hl = beginning of list entries
	ld b, 0
	add hl, bc
	ld a, [hl]
	ld [wCurListMenuItem], a
	ld a, [wListMenuID]
	and a ; PCPOKEMONLISTMENU?
	jr z, .pokemonList
; if it's an item menu
	ASSERT wCurListMenuItem == wCurItem
	push hl
	call GetListEntryPrice
	pop hl
	ld a, [wListMenuID]
    
    ; move deleter/relearner code
    cp a, MOVESLISTMENU
    jr z, .skipStoringItemName
    ;
    
    
    
	cp ITEMLISTMENU
	jr nz, .skipGettingQuantity
	inc hl
	ld a, [hl] ; a = item quantity
	ld [wMaxItemQuantity], a
.skipGettingQuantity
	ld a, [wCurItem]
	ld [wNameListIndex], a
	; The TM description leaves MOVE_NAME active. Select from the item list
	; explicitly, or GetName can return unterminated ROM bytes for a TM ID.
	ld a, ITEM_NAME
	ld [wNameListType], a
	ld a, BANK(ItemNames)
	ld [wPredefBank], a
	call GetName
	jr .storeChosenEntry
.pokemonList
	ASSERT wCurListMenuItem == wCurPartySpecies
	ld hl, wPartyCount
	ld a, [wListPointer]
	cp l ; is it a list of party pokemon or box pokemon?
	ld hl, wPartyMonNicks
	jr z, .getPokemonName
	ld hl, wBoxMonNicks ; box pokemon names
.getPokemonName
	ldh a, [hWhichPokemon]
	call GetPartyMonName
.storeChosenEntry ; store the menu entry that the player chose and return
	ld de, wNameBuffer
	call CopyToStringBuffer
    .skipStoringItemName    ; skip here if skipping storing item name
	ld a, CHOSE_MENU_ITEM
	ld [wMenuExitMethod], a
	ldh a, [hCurrentMenuItem]
	ld [wChosenMenuItem], a
	xor a
	ld [hJoy7], a ; joypad state update flag, changed for move relearner
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	jp BankswitchBack
.checkOtherKeys ; check B, SELECT, Up, and Down keys
	bit B_PAD_B, a
	jp nz, ExitListMenu ; if so, exit the menu
	bit B_PAD_SELECT, a
	jp nz, HandleItemListSwapping ; field bag sort or legacy SELECT handling
	;;;;;;;;;; marcelnote - for bag pockets
	bit B_PAD_RIGHT, a
	jr nz, .switchPocketForward
	bit B_PAD_LEFT, a
	jr nz, .switchPocketBackward
	;;;;;;;;;;
    
    
	bit B_PAD_DOWN, a
	ld hl, wListScrollOffset
	jr z, .upPressed
; Down pressed
	ld a, [hl]
	add 3
	ld b, a
	ld a, [wListCount]
	cp b ; will going down scroll past the Cancel button?
	jp c, DisplayListMenuIDLoop
	inc [hl] ; if not, go down
	call .martTMRefresh
	jp DisplayListMenuIDLoop
.upPressed
	ld a, [hl]
	and a
	jp z, DisplayListMenuIDLoop
	dec [hl]
	call .martTMRefresh
	jp DisplayListMenuIDLoop
.martTMRefresh
	; For PRICEDITEMLISTMENU (mart buy): update TM content display immediately
	; after cursor moves so it reflects the item NOW under the cursor, not the
	; previous one. hCurrentMenuItem and wListScrollOffset are already updated.
	ld a, [wListMenuID]
	cp CREDITLISTMENU
	jr z, .doRefresh
	cp PRICEDITEMLISTMENU
	ret nz
.doRefresh
	rfarcall PrintBagInfoText
	ret
; marcelnote - new for bag pockets; 5 pockets cycle in ROMX (PocketSwitchROMX)
; to keep this HOME-bank stub small. d = direction (1 = forward/RIGHT,
; 0 = backward/LEFT) going in; carry set coming back means the switch was
; rejected (wrong menu, or withdrawing from PC).
; Direction MUST travel in d, not a: farcall routes through Bankswitch, whose
; first instruction (ldh a,[hLoadedROMBank]) clobbers a. farcall preserves de.
.switchPocketForward
	ld d, 1
	jr .doPocketSwitch
.switchPocketBackward
	ld d, 0
.doPocketSwitch
	rfarcall PocketSwitchROMX
	jp c, DisplayListMenuIDLoop
	xor a
	ldh [hCurrentMenuItem], a
	ld [wListScrollOffset], a
	call ExitListMenu  ; prevents BankswitchHome issue in DisplayListMenuID
	jp DisplayListMenuID

DisplayChooseQuantityMenu::
; text box dimensions/coordinates for just quantity
	hlcoord 15, 9
	ld b, 1 ; height
	ld c, 3 ; width
	ld a, [wListMenuID]
	cp PRICEDITEMLISTMENU
	jr nz, .drawTextBox
; text box dimensions/coordinates for quantity and price
	hlcoord 7, 9
	ld b, 1  ; height
	ld c, 11 ; width
.drawTextBox
	call TextBoxBorder
	hlcoord 16, 10
	ld a, [wListMenuID]
	cp PRICEDITEMLISTMENU
	jr nz, .printInitialQuantity
	hlcoord 8, 10
.printInitialQuantity
	ld de, InitialQuantityText
	call PlaceString
	xor a
	ld [wItemQuantity], a ; initialize current quantity to 0
	jp .incrementQuantity
.waitForKeyPressLoop
	call JoypadLowSensitivity
	ldh a, [hJoyPressed] ; newly pressed buttons
	bit B_PAD_A, a
	jp nz, .buttonAPressed
	bit B_PAD_B, a
	jp nz, .buttonBPressed
	bit B_PAD_UP, a
	jr nz, .incrementQuantity
	bit B_PAD_DOWN, a
	jr nz, .decrementQuantity
	jr .waitForKeyPressLoop
.incrementQuantity
	ld a, [wMaxItemQuantity]
	inc a
	ld b, a
	ld hl, wItemQuantity ; current quantity
	inc [hl]
	ld a, [hl]
	cp b
	jr nz, .handleNewQuantity
; wrap to 1 if the player goes above the max quantity
	ld a, 1
	ld [hl], a
	jr .handleNewQuantity
.decrementQuantity
	ld hl, wItemQuantity ; current quantity
	dec [hl]
	jr nz, .handleNewQuantity
; wrap to the max quantity if the player goes below 1
	ld a, [wMaxItemQuantity]
	ld [hl], a
.handleNewQuantity
	hlcoord 17, 10
	ld a, [wListMenuID]
	cp PRICEDITEMLISTMENU
	jr nz, .printQuantity
.printPrice
	call CalculateItemQuantityPrice
	hlcoord 12, 10
	ld de, SpacesBetweenQuantityAndPriceText
	call PlaceString
	ld de, hMoney ; total price
	ld c, 3 | LEADING_ZEROES | MONEY_SIGN
	call PrintBCDNumber
	hlcoord 9, 10
.printQuantity
	ld de, wItemQuantity ; current quantity
	lb bc, LEADING_ZEROES | 1, 2 ; 1 byte, 2 digits
	call PrintNumber
	jp .waitForKeyPressLoop
.buttonAPressed ; the player chose to make the transaction
	xor a
	ld [wMenuItemToSwap], a ; 0 means no item is currently being swapped
	ret
.buttonBPressed ; the player chose to cancel the transaction
	xor a
	ld [wMenuItemToSwap], a ; 0 means no item is currently being swapped
	ld a, $ff
	ret

InitialQuantityText::
	db "×01@"

SpacesBetweenQuantityAndPriceText::
	db "      @"

ExitListMenu::
	ldh a, [hCurrentMenuItem]
	ld [wChosenMenuItem], a
	ld a, CANCELLED_MENU
	ld [wMenuExitMethod], a
	ld [wMenuWatchMovingOutOfBounds], a
	xor a
	ldh [hJoy7], a
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	call BankswitchBack
	xor a
	ld [wMenuItemToSwap], a ; 0 means no item is currently being swapped
	scf
	ret

; Only the buy list adjusts the unit price. Sales select through ITEMLISTMENU
; before switching to the priced quantity box, which reuses hItemPrice. Only priced
; move lists are tutor menus; unpriced relearner/deleter lists must not interpret
; move IDs as item IDs.
GetListEntryPrice::
	ld a, [wListMenuID]
	cp CREDITLISTMENU
	jr nz, .ordinary
	rfarjp GetCreditListPrice
.ordinary
	cp MOVESLISTMENU              ; a is still wListMenuID
	jr z, .moves
	cp PRICEDITEMLISTMENU
	jp nz, GetItemPrice
	call GetItemPrice
	rfarjp MartAdjustUnitPrice    ; keeps de = hItemPrice
.moves
	ld a, [wPrintItemPrices]
	dec a ; 1 = money; tutor prices never use Credit Exchange formatting
	ret nz
	ld a, [wCurListMenuItem]
	ld e, a
	rfarjp GetTutorMovePrice

PrintListMenuEntries::
	; Row 3 is never an entry. The mart's sell list keeps its pocket label there,
	; so leave it alone: clearing it would blink the label on every scroll.
	hlcoord 5, 4
	ld b, 8
	ld c, 14
	call ClearScreenArea
	ld a, [wListPointer]
	ld e, a
	ld a, [wListPointer + 1]
	ld d, a
	inc de ; de = beginning of list entries
	ld a, [wListScrollOffset]
	ld c, a
	ld a, [wListMenuID]
	cp ITEMLISTMENU
	ld a, c
	jr nz, .skipMultiplying
; if it's an item menu
; item entries are 2 bytes long, so multiply by 2
	sla a
	sla c
.skipMultiplying
	add e
	ld e, a
	jr nc, .noCarry
	inc d
.noCarry
	hlcoord 6, 4 ; coordinates of first list entry name
	ld b, 4 ; print 4 names
.loop
	ld a, b
	ldh [hWhichPokemon], a
	ld a, [de]
	ld [wNamedObjectIndex], a
	cp $ff
	jp z, .printCancelMenuItem
	push bc
	push de
	push hl
	push hl
	push de
	ld a, [wListMenuID]
	and a ; PCPOKEMONLISTMENU?
	jr z, .pokemonPCMenu
	cp MOVESLISTMENU
	jr z, .movesMenu
; item menu
	call GetItemName
	jr .placeNameString
.pokemonPCMenu
	push hl
	ld hl, wPartyCount
	ld a, [wListPointer]
	cp l ; is it a list of party pokemon or box pokemon?
	ld hl, wPartyMonNicks
	jr z, .getPokemonName
	ld hl, wBoxMonNicks ; box pokemon names
.getPokemonName
	ldh a, [hWhichPokemon]
	ld b, a
	ld a, 4
	sub b
	ld b, a
	ld a, [wListScrollOffset]
	add b
	call GetPartyMonName
	pop hl
	jr .placeNameString
.movesMenu
	call GetMoveName
.placeNameString
	call PlaceString
	pop de
	pop hl
	ld a, [wPrintItemPrices]
	and a ; should prices be printed?
	jr z, .skipPrintingItemPrice
; print item price
	push af ; 1 = money, 2 = credits (Credit Exchange, see engine/events/credit_mart.asm)
	push hl
	ld a, [de]
	; `ld de, ItemPrices` used to sit here and was dead: GetItemPrice takes its
	; table from wItemPrices and its item from wCurItem, and overwrites de with
	; hItemPrice on both exit paths (GetMachinePrice likewise reads only
	; wCurItem). Reclaimed for ROM0 headroom.
	ld [wCurItem], a
	call GetListEntryPrice
	pop hl
	ld bc, SCREEN_WIDTH + 5 ; 1 row down and 5 columns right
	add hl, bc
	ld c, 3 | LEADING_ZEROES | MONEY_SIGN
	pop af
	dec a
	jr z, .gotPriceFormat
	inc de ; credits are 4 digits, so skip the always-zero top BCD byte
	; LEADING_ZEROES is misleadingly named: SET suppresses them (see the
	; PrintBCDNumber header comment), CLEAR prints them. This bit was clear
	; here, which is why prices rendered as "0030" instead of "30".
	ld c, 2 | LEADING_ZEROES ; suppress leading zeroes; no yen sign - not money
.gotPriceFormat
	call PrintBCDNumber
.skipPrintingItemPrice
	ld a, [wListMenuID]
	and a ; PCPOKEMONLISTMENU?
	jr nz, .skipPrintingPokemonLevel
; print Pokemon level
	ld a, [wNamedObjectIndex]
	push af
	push hl
	ld hl, wPartyCount
	ld a, [wListPointer]
	cp l ; is it a list of party pokemon or box pokemon?
	ld a, PLAYER_PARTY_DATA
	jr z, .next
	ld a, BOX_DATA
.next
	ld [wMonDataLocation], a
	ld hl, hWhichPokemon
	ld a, [hl]
	ld b, a
	ld a, $04
	sub b
	ld b, a
	ld a, [wListScrollOffset]
	add b
	ld [hl], a
	call LoadMonData
	ld a, [wMonDataLocation]
	and a ; is it a list of party pokemon or box pokemon?
	jr z, .skipCopyingLevel
; copy level
	ld a, [wLoadedMonBoxLevel]
	ld [wLoadedMonLevel], a
.skipCopyingLevel
	pop hl
	ld bc, SCREEN_WIDTH + 8 ; 1 row down and 8 columns right
	add hl, bc
	call PrintLevel
	pop af
	ld [wNamedObjectIndex], a
.skipPrintingPokemonLevel
	pop hl
	pop de
	inc de
	ld a, [wListMenuID]
	cp ITEMLISTMENU
	jr nz, .nextListEntry
; print item quantity
	; Compare the whole pocket index, not the legacy single bits: POCKET_STAT
	; is 3 (%011), so a bit test read it as the TM pocket and hid its counts.
	ld a, [wBagPocketsFlags]
	and POCKET_INDEX_MASK
	ASSERT POCKET_KEY_ITEMS == 1 && POCKET_TM_PACK == 2
	dec a
	jr z, .skipPrintingItemQuantity ; key items: binary active/not, no qty
	dec a
	jr z, .skipPrintingItemQuantity ; TMs: binary owned/not-owned, no qty
	ld a, [wNamedObjectIndex]
	ld [wCurItem], a
	call IsKeyItem ; check if item is unsellable
	ld a, [wIsKeyItem]
	and a ; is the item unsellable?
	jr nz, .skipPrintingItemQuantity ; if so, don't print the quantity
	push hl
	ld bc, SCREEN_WIDTH + 8 ; 1 row down and 8 columns right
	add hl, bc
	ld a, '×'
	ld [hli], a
	ld a, [wNamedObjectIndex]
	push af
	ld a, [de]
	ld [wMaxItemQuantity], a
	push de
	ld de, wTempByteValue
	ld [de], a
	lb bc, 1, 2
	call PrintNumber
	pop de
	pop af
	ld [wNamedObjectIndex], a
	pop hl
.skipPrintingItemQuantity
	inc de
	pop bc
	inc c
	push bc
	inc c
	ld a, [wMenuItemToSwap] ; ID of item chosen for swapping (counts from 1)
	and a ; is an item being swapped?
	jr z, .nextListEntry
	sla a
	cp c ; is it this item?
	jr nz, .nextListEntry
	dec hl
	ld a, '▷'
	ld [hli], a
.nextListEntry
	ld bc, 2 * SCREEN_WIDTH ; 2 rows
	add hl, bc
	pop bc
	inc c
	dec b
	jp nz, .loop
	ld bc, -8
	add hl, bc
	ld a, '▼'
	ld [hl], a
	ret
.printCancelMenuItem
	ld de, ListMenuCancelText
	jp PlaceString

; PrintBagInfoText, GetCurrentMenuItem and their strings
; live in ROMX (custom_functions/tm_bag.asm) to keep the HOME bank free.
; All callers use farcall.

; marcelnote - moved from home/list_menu.asm
ListMenuCancelText::
	db "CANCEL@"

CalculateItemQuantityPrice::
; hMoney = hItemPrice * wItemQuantity (nonzero), halved for sales.
; Shared by the quantity menu and the quantity-one TM sale path.
	ld c, $03
	ld a, [wItemQuantity]
	ld b, a
	ld hl, hMoney
	xor a
	ld [hli], a
	ld [hli], a
	ld [hl], a
.addLoop
	ld de, hMoney + 2
	ld hl, hItemPrice + 2
	push bc
	predef AddBCDPredef
	pop bc
	dec b
	jr nz, .addLoop
	ldh a, [hHalveItemPrices]
	and a
	ret z
	xor a
	ldh [hDivideBCDDivisor], a
	ldh [hDivideBCDDivisor + 1], a
	ld a, $02
	ldh [hDivideBCDDivisor + 2], a
	predef DivideBCDPredef3
	ldh a, [hDivideBCDQuotient]
	ldh [hMoney], a
	ldh a, [hDivideBCDQuotient + 1]
	ldh [hMoney + 1], a
	ldh a, [hDivideBCDQuotient + 2]
	ldh [hMoney + 2], a
	ret
