DisplayPCMainMenu::
	xor a
	ldh [hAutoBGTransferEnabled], a
	call SaveScreenTilesToBuffer2
	ld a, [wNumHoFTeams]
	and a
	jr nz, .leaguePCAvailable
	CheckEvent EVENT_GOT_POKEDEX
	jr z, .noOaksPC
	ld a, [wNumHoFTeams]
	and a
	jr nz, .leaguePCAvailable
	hlcoord 0, 0
	ld b, 6
	ld c, 14
	jr .next
.noOaksPC
	hlcoord 0, 0
	ld b, 4
	ld c, 14
	jr .next
.leaguePCAvailable
	hlcoord 0, 0
	ld b, 8
	ld c, 14
.next
	call TextBoxBorder
	call UpdateSprites
	ld a, 2
	ld [wMaxMenuItem], a
	hlcoord 2, 2
	ld de, BillsPCText
.next2
	call PlaceString
	CheckEvent EVENT_GOT_POKEDEX
	jr z, .noOaksPC2
	hlcoord 2, 4
	ld de, OaksPCText
	call PlaceString
	ld a, [wNumHoFTeams]
	and a
	jr z, .noLeaguePC
	ld a, 3
	ld [wMaxMenuItem], a
	hlcoord 2, 6
	ld de, PKMNLeaguePCText
	call PlaceString
	hlcoord 2, 8
	ld de, LogOffPCText
	jr .next3
.noLeaguePC
	hlcoord 2, 6
	ld de, LogOffPCText
	jr .next3
.noOaksPC2
	ld a, $1
	ld [wMaxMenuItem], a
	hlcoord 2, 4
	ld de, LogOffPCText
.next3
	call PlaceString
	ld a, PAD_A | PAD_B
	ld [wMenuWatchedKeys], a
	ld a, 2
	ld [wTopMenuItemY], a
	ld a, 1
	ld [wTopMenuItemX], a
	xor a
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ld a, 1
	ldh [hAutoBGTransferEnabled], a
	ret

SomeonesPCText:   db "SOMEONE's PC@"
BillsPCText:      db "BILL's PC@"
PlayersPCText:    db "'s PC@"
OaksPCText:       db "PROF.OAK's PC@"
PKMNLeaguePCText: db "<PKMN>LEAGUE@"
LogOffPCText:     db "LOG OFF@"

DEF BILLS_PC_BOX_COLUMNS EQU 5
DEF BILLS_PC_BOX_ROWS    EQU 4
DEF BILLS_PC_ICON_ANIM_DELAY EQU 6
DEF BILLS_PC_ICON_SCRATCH_TILE EQU $30

; The category atlas occupies $00-$2f and the selected-icon animation scratch
; occupies $30-$33. Keep six species-specific first frames in the intervening
; free BG-tile range; each entry is four tiles (one 2x2 frame).
DEF BILLS_PC_ICON_EXEGGUTOR_TILE EQU $34
DEF BILLS_PC_ICON_MEW_TILE       EQU $38
DEF BILLS_PC_ICON_JOLTEON_TILE   EQU $3c
DEF BILLS_PC_ICON_DUGTRIO_TILE   EQU $40
DEF BILLS_PC_ICON_ARTICUNO_TILE  EQU $44
DEF BILLS_PC_ICON_PIKACHU_TILE   EQU $48

MACRO load_bills_pc_box_icon_to_scratch
	ld de, \1 tile \2
	ld hl, vChars2 tile BILLS_PC_ICON_SCRATCH_TILE
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile \2
	ld hl, vChars2 tile (BILLS_PC_ICON_SCRATCH_TILE + 1)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
	ld de, \1 tile (\2 + 2)
	ld hl, vChars2 tile (BILLS_PC_ICON_SCRATCH_TILE + 2)
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile (\2 + 2)
	ld hl, vChars2 tile (BILLS_PC_ICON_SCRATCH_TILE + 3)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
ENDM

MACRO load_bills_pc_box_symmetric_icon_to_scratch
	ld de, \1 tile \2
	ld hl, vChars2 tile BILLS_PC_ICON_SCRATCH_TILE
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile \2
	ld hl, vChars2 tile (BILLS_PC_ICON_SCRATCH_TILE + 1)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
	ld de, \1 tile (\2 + 1)
	ld hl, vChars2 tile (BILLS_PC_ICON_SCRATCH_TILE + 2)
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile (\2 + 1)
	ld hl, vChars2 tile (BILLS_PC_ICON_SCRATCH_TILE + 3)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
ENDM

; Point de/bc at tiles of a species icon (gfx/party_mon_icons.asm): 16x32px,
; four raw tiles for the initial 2x2 frame followed by four for its alternate
; frame. \1 = Pokedex number (1-151), \2 = first tile, \3 = tile count.
MACRO ld_kanto_party_icon
	IF (\1 - 1) * PARTY_MON_ICON_SIZE < $4000
		ld de, PartyMonIcons1 + (\1 - 1) * PARTY_MON_ICON_SIZE + (\2) * TILE_SIZE
		lb bc, BANK(PartyMonIcons1), \3
	ELSE
		ld de, PartyMonIcons2 + (\1 - 1) * PARTY_MON_ICON_SIZE - $4000 + (\2) * TILE_SIZE
		lb bc, BANK(PartyMonIcons2), \3
	ENDC
ENDM

MACRO load_bills_pc_unique_icon_to_scratch
	ld_kanto_party_icon \1, 4, 4
	ld hl, vChars2 tile BILLS_PC_ICON_SCRATCH_TILE
	call CopyVideoData
ENDM

; Yume's 5x4 BG-icon storage screen, reconciled with Red Rogue's compact box
; representation. Party slots are 0..5 and box slots are 6..25. Box mutations
; that cross into an empty domain continue through MoveMon/RemovePokemon. SWAP
; exchanges species, structs, OTs, and nicknames as complete units; cross-domain
; swaps additionally rebuild the party-only level and stats for the incoming mon.
BillsPC_::
	ld hl, wStatusFlags5
	set BIT_NO_TEXT_DELAY, [hl]
	ld a, $ff
	ld [wParentMenuItem], a ; no SWAP source selected
	xor a
	inc a ; MONSTER_NAME
	ld [wNameListType], a
	call LoadHpBarAndStatusTilePatterns

	ld a, [wListScrollOffset]
	push af
	ldh a, [hUpdateSpritesEnabled]
	push af
	xor a
	ldh [hUpdateSpritesEnabled], a
	; The icon atlas lives in BG tiles $00-$4b, which overlap the overworld's
	; animated flower ($03) and water ($14) tiles. Rooms on an animated tileset
	; (Gym, Dojo, Overworld) would keep rewriting those two icon quarters.
	ldh a, [hTileAnimations]
	push af
	xor a
	ldh [hTileAnimations], a

	ld a, [wMiscFlags]
	bit BIT_USING_GENERIC_PC, a
	jr nz, .loadGrid
	ld a, SFX_TURN_ON_PC
	call PlaySound
	ld hl, SwitchOnText
	call PrintText

.loadGrid
	call GBPalWhiteOutWithDelay3
	call ClearScreen
	xor a
	ld [wAnimCounter], a
	; DisplayChangeBoxMenu marks non-empty boxes with tile $78.
	ld hl, vChars2 tile $78
	ld de, PokeballTileGraphics
	lb bc, BANK(PokeballTileGraphics), 1
	call CopyVideoData
	xor a
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ld [wPartyAndBillsPCSavedMenuItem], a
	call RedrawBillsPCBoxScreen
	call WaitBillsPCButtonsReleased

.inputLoop
	call AnimateBillsPCSelectedIcon
	call JoypadLowSensitivity
	ldh a, [hJoy5]
	and a
	jr z, .inputLoop
	ld b, a
	bit B_PAD_B, b
	jr z, .notB
	ld a, [wParentMenuItem]
	inc a
	jp z, ExitBillsPC
	ld a, $ff
	ld [wParentMenuItem], a
	jp .redrawAfterChoice
.notB
	bit B_PAD_START, b
	jr nz, .changeBox
	bit B_PAD_A, b
	jr nz, .chooseMon
	bit B_PAD_LEFT, b
	jr nz, .left
	bit B_PAD_RIGHT, b
	jr nz, .right
	bit B_PAD_UP, b
	jr nz, .up
	bit B_PAD_DOWN, b
	jr z, .inputLoop
	call MoveBillsPCCursorDown
	jr .inputLoop

.up
	call MoveBillsPCCursorUp
	jr .inputLoop

.left
	call MoveBillsPCCursorLeft
	jr .inputLoop

.right
	call MoveBillsPCCursorRight
	jr .inputLoop

.changeBox
	ld a, [wParentMenuItem]
	inc a
	jr nz, .inputLoop ; changing boxes would invalidate a pending box source
	ld a, SFX_PRESS_AB
	call PlaySound
	ldh a, [hCurrentMenuItem]
	push af
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	farcall ChangeBox
	ld hl, wStatusFlags5
	set BIT_NO_TEXT_DELAY, [hl]
	pop af
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ld [wPartyAndBillsPCSavedMenuItem], a
	call RedrawBillsPCBoxScreen
	call WaitBillsPCButtonsReleased
	jr .inputLoop

.chooseMon
	ld a, [wParentMenuItem]
	inc a
	jr z, .noPendingSwap
	call ExecuteBillsPCSwap
	jp .redrawAfterChoice
.noPendingSwap
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jp c, .partyActionMenu
	sub PARTY_LENGTH
	call BillsPCBoxSlotHasMon
	jp z, .emptyBoxSlot

	; Box submenu: SWAP / WITHDRAW / STATS / RELEASE / CANCEL.
	ldh a, [hCurrentMenuItem]
	ld [wPartyAndBillsPCSavedMenuItem], a
	call DrawBillsPCSelectedCursor
	hlcoord 9, 7
	lb bc, 9, 9
	call TextBoxBorder
	hlcoord 11, 8
	ld de, SwapPCText
	call PlaceString
	hlcoord 11, 10
	ld de, WithdrawPCText
	call PlaceString
	hlcoord 11, 12
	ld de, StatsPCText
	call PlaceString
	hlcoord 11, 14
	ld de, ReleasePCText
	call PlaceString
	hlcoord 11, 16
	ld de, CancelPCText
	call PlaceString
	ld hl, wTopMenuItemY
	ld a, 8
	ld [hli], a
	ld a, 10
	ld [hli], a
	xor a
	ldh [hCurrentMenuItem], a
	inc hl ; wTileBehindCursor
	ld a, 4
	ld [hli], a ; wMaxMenuItem
	ld a, PAD_A | PAD_B
	ld [hli], a ; wMenuWatchedKeys
	xor a
	ld [hl], a ; wLastMenuItem
	call HandleMenuInput
	ld b, a
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	bit B_PAD_B, b
	jp nz, .redrawAfterChoice
	ld a, c
	and a
	jr nz, .boxWithdrawOption
	call BeginBillsPCSwap
	jp .redrawAfterChoice

.boxWithdrawOption
	dec a
	jr nz, .boxStatsOption
	call WithdrawBillsPCSelectedBoxMon
	jp .redrawAfterChoice

.boxStatsOption
	dec a
	jr nz, .boxReleaseOption
	ld a, [wPartyAndBillsPCSavedMenuItem]
	sub PARTY_LENGTH
	call BillsPCBoxSlotHasMon
	jp z, .redrawAfterChoice
	ld [wCurPartySpecies], a
	ld a, c
	ldh [hWhichPokemon], a
	ld a, BOX_DATA
	ld [wMonDataLocation], a
	call ClearSprites
	predef StatusScreen
	predef StatusScreen2
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	jp .redrawAfterChoice

.boxReleaseOption
	dec a
	jp nz, .redrawAfterChoice
	call ReleaseBillsPCSelectedBoxMon
	jp .redrawAfterChoice

.emptyBoxSlot
	call WaitBillsPCButtonsReleased
	xor a
	ldh [hFrameCounter], a
	jp .inputLoop

.partyActionMenu
	; Party submenu: SWAP / DEPOSIT / STATS / CANCEL.
	ldh a, [hCurrentMenuItem]
	ld [wPartyAndBillsPCSavedMenuItem], a
	call DrawBillsPCSelectedCursor
	hlcoord 9, 9
	lb bc, 7, 9
	call TextBoxBorder
	hlcoord 11, 10
	ld de, SwapPCText
	call PlaceString
	hlcoord 11, 12
	ld de, DepositPCText
	call PlaceString
	hlcoord 11, 14
	ld de, StatsPCText
	call PlaceString
	hlcoord 11, 16
	ld de, CancelPCText
	call PlaceString
	ld hl, wTopMenuItemY
	ld a, 10
	ld [hli], a
	ld a, 10
	ld [hli], a
	xor a
	ldh [hCurrentMenuItem], a
	inc hl ; wTileBehindCursor
	ld a, 3
	ld [hli], a ; wMaxMenuItem
	ld a, PAD_A | PAD_B
	ld [hli], a ; wMenuWatchedKeys
	xor a
	ld [hl], a ; wLastMenuItem
	call HandleMenuInput
	ld b, a
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	bit B_PAD_B, b
	jr nz, .redrawAfterChoice
	ld a, c
	and a
	jr nz, .partyDepositOption
	call BeginBillsPCSwap
	jr .redrawAfterChoice

.partyDepositOption
	dec a
	jr nz, .partyStatsOption
	call DepositBillsPCSelectedPartyMon
	jr .redrawAfterChoice

.partyStatsOption
	dec a
	jr nz, .redrawAfterChoice
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hWhichPokemon], a
	ld c, a
	ld b, 0
	ld hl, wPartySpecies
	add hl, bc
	ld a, [hl]
	ld [wCurPartySpecies], a
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	call ClearSprites
	predef StatusScreen
	predef StatusScreen2
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a

.redrawAfterChoice
	call RedrawBillsPCBoxScreen
	call WaitBillsPCButtonsReleased
	jp .inputLoop

ExitBillsPC:
	call GBPalWhiteOutWithDelay3
	ld hl, wMiscFlags
	res BIT_NO_MENU_BUTTON_SOUND, [hl]
	call ReloadTilesetTilePatterns
	call LoadScreenTilesFromBuffer2
	call RunDefaultPaletteCommand
	call GBPalNormal

	ld a, [wMiscFlags]
	bit BIT_USING_GENERIC_PC, a
	jr nz, .restoreState
	ld a, SFX_TURN_OFF_PC
	call PlaySound
	call WaitForSoundToFinish

.restoreState
	xor a
	ld [wAnimCounter], a
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ld [wPartyAndBillsPCSavedMenuItem], a
	ldh [hWhichPokemon], a
	ld a, $ff
	ld [wParentMenuItem], a
	xor a
	ld [wPlayerMonNumber], a
	ld [wMonDataLocation], a

	pop af
	ldh [hTileAnimations], a ; tileset tiles were reloaded above, so resuming is safe
	pop af
	ldh [hUpdateSpritesEnabled], a
	pop af
	ld [wListScrollOffset], a
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	ret

BeginBillsPCSwap:
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ld [wParentMenuItem], a
	ret

ExecuteBillsPCSwap:
	ld a, [wParentMenuItem]
	cp PARTY_LENGTH
	jr nc, .sourceBox

	; A party source can swap with another party mon or move through the
	; established compact deposit path when an empty box cell is chosen.
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jr c, .swapPartyMons
	sub PARTY_LENGTH
	call BillsPCBoxSlotHasMon
	jr nz, .swapPartyAndBoxMons
	ld a, [wParentMenuItem]
	ld [wPartyAndBillsPCSavedMenuItem], a
	ldh [hCurrentMenuItem], a
	ld a, $ff
	ld [wParentMenuItem], a
	jp DepositBillsPCSelectedPartyMon

.swapPartyMons
	call SwapBillsPCSelectedPartyMons
	jr .swapped

.sourceBox
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jr nc, .sourceAndDestinationBox
	ld b, a
	ld a, [wPartyCount]
	cp b
	jr z, .rejectUnavailableCrossDomain
	jr c, .rejectUnavailableCrossDomain
	jr .swapPartyAndBoxMons
.sourceAndDestinationBox
	sub PARTY_LENGTH
	call BillsPCBoxSlotHasMon
	jr z, .moveBoxMonToTail
	call SwapBillsPCSelectedBoxMons
	jr .swapped

.swapPartyAndBoxMons
	call SwapBillsPCSelectedPartyAndBoxMons

.swapped
	ld a, $ff
	ld [wParentMenuItem], a
	ld a, SFX_SWAP
	jp PlaySound

.moveBoxMonToTail
	; Compact boxes cannot retain a visual hole. Move the selected record to
	; the tail by rotating it through each following occupied slot.
	ld a, [wParentMenuItem]
	ld b, a
	ld a, [wBoxCount]
	add PARTY_LENGTH - 1
	cp b
	jr z, .swapped
	ld a, b
	inc a
	ldh [hCurrentMenuItem], a
	call SwapBillsPCSelectedBoxMons
	ldh a, [hCurrentMenuItem]
	ld [wParentMenuItem], a
	jr .moveBoxMonToTail

.rejectUnavailableCrossDomain
	ld a, $ff
	ld [wParentMenuItem], a
	ld a, SFX_DENIED
	call PlaySound
	ld hl, CantSwapPCText
	jp PrintBillsPCSelectedMessageNoName

SwapBillsPCSelectedPartyMons:
	ld hl, wPartySpecies
	ld bc, 1
	call GetBillsPCPartySwapPointers
	call SwapBillsPCByteRanges
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	call GetBillsPCPartySwapPointers
	call SwapBillsPCByteRanges
	ld hl, wPartyMonOT
	ld bc, NAME_LENGTH
	call GetBillsPCPartySwapPointers
	call SwapBillsPCByteRanges
	ld hl, wPartyMonNicks
	ld bc, NAME_LENGTH
	call GetBillsPCPartySwapPointers
	call SwapBillsPCByteRanges
	; The four arrays above now contain the swapped party records. Mirror that
	; location exchange in the sparse selected-effect registry.
	farcall BridgeTrackBillsPCPartySwap
	ret

SwapBillsPCSelectedBoxMons:
	ld hl, wBoxSpecies
	ld bc, 1
	call GetBillsPCBoxSwapPointers
	call SwapBillsPCByteRanges
	ld hl, wBoxMons
	ld bc, BOXMON_STRUCT_LENGTH
	call GetBillsPCBoxSwapPointers
	call SwapBillsPCByteRanges
	ld hl, wBoxMonOT
	ld bc, NAME_LENGTH
	call GetBillsPCBoxSwapPointers
	call SwapBillsPCByteRanges
	ld hl, wBoxMonNicks
	ld bc, NAME_LENGTH
	call GetBillsPCBoxSwapPointers
	call SwapBillsPCByteRanges
	farcall BridgeTrackBillsPCBoxSwap
	ret

; Exchanges one occupied party slot with one occupied box slot without changing
; either compact list's count or ordering. The first BOXMON_STRUCT_LENGTH bytes
; are the shared persistent mon record. The party-only level and stats are then
; rebuilt exactly as MoveMon does for BOX_TO_PARTY, including fusion handling.
SwapBillsPCSelectedPartyAndBoxMons:
	; Preserve the complete outgoing party struct before replacing its shared
	; boxed fields. This existing union scratch is also used by PartyMenu swaps.
	call GetBillsPCCrossDomainStructPointers
	ld h, d
	ld l, e
	ld de, wSwitchPartyMonTempBuffer
	ld bc, PARTYMON_STRUCT_LENGTH
	call CopyData

	; Copy the incoming box record into the party slot.
	call GetBillsPCCrossDomainStructPointers
	ld bc, BOXMON_STRUCT_LENGTH
	call CopyData

	; Copy the outgoing party's persistent fields into the box slot.
	call GetBillsPCCrossDomainStructPointers
	ld d, h
	ld e, l
	ld hl, wSwitchPartyMonTempBuffer
	ld bc, BOXMON_STRUCT_LENGTH
	call CopyData

	; A boxed mon's level mirror comes from the party-only level field, not the
	; stale MON_BOX_LEVEL byte retained in a party struct's shared prefix.
	call GetBillsPCCrossDomainStructPointers
	ld bc, MON_BOX_LEVEL
	add hl, bc
	ld a, [wSwitchPartyMonTempBuffer + MON_LEVEL]
	ld [hl], a

	; Species, OT, and nickname arrays are parallel to the structs and must move
	; with them. These ranges are equal-sized, so the existing in-place helper is
	; safe across the party and box domains.
	ld hl, wPartySpecies
	ld de, wBoxSpecies
	ld bc, 1
	call GetBillsPCCrossDomainSwapPointers
	call SwapBillsPCByteRanges
	ld hl, wPartyMonOT
	ld de, wBoxMonOT
	ld bc, NAME_LENGTH
	call GetBillsPCCrossDomainSwapPointers
	call SwapBillsPCByteRanges
	ld hl, wPartyMonNicks
	ld de, wBoxMonNicks
	ld bc, NAME_LENGTH
	call GetBillsPCCrossDomainSwapPointers
	call SwapBillsPCByteRanges

	; Recalculate the incoming party mon's derived fields from its preserved EXP,
	; DVs, and stat experience. Save the two grid-selection bytes across the far
	; calls because they remain the source/destination contract until we return.
	ldh a, [hCurrentMenuItem]
	push af
	ld a, [wParentMenuItem]
	push af
	call GetBillsPCCrossDomainIndices
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	ldh a, [hWhichPokemon]
	call AddNTimes
	push hl
	xor a ; PLAYER_PARTY_DATA
	ld [wMonDataLocation], a
	call LoadMonData
	farcall CalcLevelFromExperience
	ld a, d
	ld [wCurEnemyLevel], a
	pop hl
	ld bc, MON_LEVEL
	add hl, bc
	ld a, [wCurEnemyLevel]
	ld [hli], a
	ld d, h
	ld e, l ; de = MON_STATS
	ld bc, (MON_HP_EXP - 1) - MON_STATS
	add hl, bc ; hl = MON_HP_EXP - 1
	ld b, 1
	; The data swap is already complete. Move sparse bridge ownership before
	; recalculating the incoming party mon so its ray follows it across domains.
	;
	; de MUST be preserved here: it is the MON_STATS destination CalcStats writes
	; to, and BridgeTrackBillsPCCrossDomainSwap falls through into
	; BridgeSwapSelectedOwners, which does `ld d, b / ld e, c` to hold its two
	; owner ids. Without this push, de came back as a pair of small owner numbers,
	; CalcStats wrote the rebuilt stats into low ROM where the writes were
	; discarded, and the party slot kept the OUTGOING mon's stats - a level 5 mon
	; showing the level 57 Articuno it was swapped with. The level write above
	; goes through hl, which is why the level looked right and only the stats did
	; not. PrepareFusionAndBridgeRayCalcStats preserves de itself (push/pop around
	; a single .done exit), so only this first farcall needs the guard.
	push de
	push bc
	push hl
	farcall BridgeTrackBillsPCCrossDomainSwap
	pop hl
	pop bc
	pop de
	push bc
	push hl
	farcall PrepareFusionAndBridgeRayCalcStats
	pop hl
	pop bc
	call CalcStats
	pop af
	ld [wParentMenuItem], a
	pop af
	ldh [hCurrentMenuItem], a
	; Rebuilds are complete and the original grid selections are restored.
	ret

; Resolves a cross-domain SWAP without allocating persistent state.
; Output: hWhichPokemon = party index, a = box index.
GetBillsPCCrossDomainIndices:
	ld a, [wParentMenuItem]
	cp PARTY_LENGTH
	jr nc, .boxSource
	ldh [hWhichPokemon], a
	ldh a, [hCurrentMenuItem]
	sub PARTY_LENGTH
	ret
.boxSource
	sub PARTY_LENGTH
	push af
	ldh a, [hCurrentMenuItem]
	ldh [hWhichPokemon], a
	pop af
	ret

; Party and box structs have different strides. Compute each pointer with its
; own struct length rather than sharing bc as the equal-range helper below does.
; Output: de = selected party struct, hl = selected box struct.
GetBillsPCCrossDomainStructPointers:
	call GetBillsPCCrossDomainIndices
	push af
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	ldh a, [hWhichPokemon]
	call AddNTimes
	ld d, h
	ld e, l
	pop af
	ld hl, wBoxMons
	ld bc, BOXMON_STRUCT_LENGTH
	jp AddNTimes

; Input: hl = party array base, de = box array base, bc = entry size.
; Output: de = selected party entry, hl = selected box entry. bc is preserved.
GetBillsPCCrossDomainSwapPointers:
	push de
	call GetBillsPCCrossDomainIndices
	push af
	ldh a, [hWhichPokemon]
	call AddNTimes
	ld d, h
	ld e, l
	pop af
	pop hl
	jp AddNTimes

; Input: hl = party array base, bc = entry size.
; Output: de = pending source entry, hl = current destination entry.
GetBillsPCPartySwapPointers:
	push hl
	ld a, [wParentMenuItem]
	call AddNTimes
	ld d, h
	ld e, l
	pop hl
	ldh a, [hCurrentMenuItem]
	jp AddNTimes

; Input: hl = box array base, bc = entry size.
; Output: de = pending source entry, hl = current destination entry.
GetBillsPCBoxSwapPointers:
	push hl
	ld a, [wParentMenuItem]
	sub PARTY_LENGTH
	call AddNTimes
	ld d, h
	ld e, l
	pop hl
	ldh a, [hCurrentMenuItem]
	sub PARTY_LENGTH
	jp AddNTimes

; Swap bc bytes in-place between de and hl without allocating RAM scratch.
SwapBillsPCByteRanges:
.loop
	ld a, [de]
	push af
	ld a, [hl]
	ld [de], a
	pop af
	ld [hli], a
	inc de
	dec bc
	ld a, b
	or c
	jr nz, .loop
	ret

RedrawBillsPCBoxScreen:
	call RedrawBillsPCBoxScreenCommon
	call DrawBillsPCCursor
	jr FinishRedrawingBillsPCBoxScreen

RedrawBillsPCBoxScreenForSelectedMessage:
	call PrepareBillsPCSelectedRedraw
	jr FinishRedrawingBillsPCBoxScreen

PrepareBillsPCSelectedRedraw:
	call RedrawBillsPCBoxScreenCommon
	call DrawBillsPCCursorOnly
	call DrawBillsPCSelectedCursor
	jp ClearBillsPCInfoText

RedrawBillsPCBoxScreenCommon:
	xor a
	ldh [hAutoBGTransferEnabled], a
	ld [wAnimCounter], a
	call LoadBillsPCBoxIconTilePatterns
	call ClearScreen
	call ClearSprites

	; Boxed-mon 5x4 grid and lower information text box.
	hlcoord 3, 0
	lb bc, 8, 15
	call TextBoxBorder
	hlcoord 0, 12
	lb bc, 4, 18
	call TextBoxBorder
	hlcoord 4, 0
	ld de, BillsPCChangeBoxText
	call PlaceString
	call DrawBillsPCPartyMons
	jp DrawBillsPCBoxMons

FinishRedrawingBillsPCBoxScreen:
	ld a, 1
	ldh [hAutoBGTransferEnabled], a
	call ApplyBillsPCBoxPalette
	jp Delay3

ApplyBillsPCBoxPalette:
	; InitCGBPalettes transforms base colors through the live DMG registers.
	; Initial entry follows a whiteout (rBGP = $00), while message redraws follow
	; text rendering (rBGP = $e4). Normalize the register without transferring
	; the previous CGB palette, which would create a visible one-frame flash.
	ld a, %11100100
	ldh [rBGP], a
	; The palette bank is effectively full, so keep these screen-specific
	; packets with Bill's PC and copy them to WRAM before crossing banks.
	ld hl, BillsPCPalPacket
	ld de, wTextBoxBuffer
	ld bc, BillsPCBlkPacketEnd - BillsPCPalPacket
	call CopyData
	; Bankswitch destroys hl but preserves de. The palette-bank wrapper restores
	; the fixed palette pointer while this carries the following ATTR_BLK packet.
	ld de, wTextBoxBuffer + (BillsPCPalPacketEnd - BillsPCPalPacket)
	farcall SendBillsPCPackets
	jp GBPalNormal

BillsPCPalPacket:
	db $51 ; PAL_SET, one 16-byte packet
	dw PAL_GRAYMON, PAL_BILLS_PC, PAL_GRAYMON, PAL_GRAYMON
	ds 7, 0
BillsPCPalPacketEnd:

BillsPCBlkPacket:
	db $22, 3 ; ATTR_BLK, three data sets
	db %011, 0, 00,00, 19,17
	db %011, 5, 01,00, 02,11
	db %011, 5, 05,01, 18,08
	ds 12, 0
BillsPCBlkPacketEnd:

WaitBillsPCButtonsReleased:
	call Joypad
	ldh a, [hJoyHeld]
	and PAD_A | PAD_B | PAD_START
	jr nz, WaitBillsPCButtonsReleased
	xor a
	ldh [hJoy5], a
	ldh [hJoyPressed], a
	ret

MoveBillsPCCursorUp:
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jr nc, .notParty
	and a
	ret z
	dec a
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor
.notParty
	sub PARTY_LENGTH
	cp BILLS_PC_BOX_COLUMNS
	ret c
	sub BILLS_PC_BOX_COLUMNS
	add PARTY_LENGTH
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor

MoveBillsPCCursorDown:
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jr nc, .notParty
	inc a
	ld b, a
	ld a, [wPartyCount]
	cp b
	ret z
	ret c
	ld a, b
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor
.notParty
	sub PARTY_LENGTH
	cp MONS_PER_BOX - BILLS_PC_BOX_COLUMNS
	ret nc
	add PARTY_LENGTH + BILLS_PC_BOX_COLUMNS
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor

MoveBillsPCCursorLeft:
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	ret c
	sub PARTY_LENGTH
	call GetBillsPCBoxRowAndColumn
	and a
	jr z, .firstColumn
	ldh a, [hCurrentMenuItem]
	dec a
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor
.firstColumn
	ld a, [wPartyCount]
	dec a
	cp b
	jr nc, .gotPartyRow
	ld b, a
.gotPartyRow
	ld a, b
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor

MoveBillsPCCursorRight:
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jr c, .party
	sub PARTY_LENGTH
	call GetBillsPCBoxRowAndColumn
	cp BILLS_PC_BOX_COLUMNS - 1
	ret z
	ldh a, [hCurrentMenuItem]
	inc a
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor
.party
	cp BILLS_PC_BOX_ROWS
	ret nc
	ld c, a
	ld b, 0
	ld hl, BillsPCBoxRowStartMenuItems
	add hl, bc
	ld a, [hl]
	ldh [hCurrentMenuItem], a
	jp DrawBillsPCCursor

BillsPCBoxRowStartMenuItems:
	db PARTY_LENGTH
	db PARTY_LENGTH + BILLS_PC_BOX_COLUMNS
	db PARTY_LENGTH + BILLS_PC_BOX_COLUMNS * 2
	db PARTY_LENGTH + BILLS_PC_BOX_COLUMNS * 3

; Input: a = box slot 0..19. Output: b = row, a = column.
GetBillsPCBoxRowAndColumn:
	ld b, 0
.loop
	cp BILLS_PC_BOX_COLUMNS
	ret c
	sub BILLS_PC_BOX_COLUMNS
	inc b
	jr .loop

; The party menu's icons animate only while the cursor is over a Pokemon. The
; PC uses BG tiles instead of OAM, so the selected icon's alternate four tiles
; are copied into a temporary tile range and its tilemap entries point there.
; wAnimCounter is already a generic one-byte animation counter and is not live
; for any other system while Bill's PC is open. Bit 7 records the displayed
; frame; the lower seven bits pace the change.
AnimateBillsPCSelectedIcon:
	call DelayFrame
	ld a, [wAnimCounter]
	bit 7, a
	jr nz, .alternateFrame
	inc a
	cp BILLS_PC_ICON_ANIM_DELAY
	jr c, .storeBaseTimer
	ld a, $80
	ld [wAnimCounter], a
	call GetBillsPCSelectedIconCategory
	ret c
	call LoadBillsPCSelectedAlternateFrame
	ret c
	jp PlaceBillsPCSelectedScratchIcon

.storeBaseTimer
	ld [wAnimCounter], a
	ret

.alternateFrame
	and $7f
	inc a
	cp BILLS_PC_ICON_ANIM_DELAY
	jr c, .storeAlternateTimer
	xor a
	ld [wAnimCounter], a
	call GetBillsPCSelectedIconCategory
	ret c
	jp PlaceBillsPCSelectedBaseIcon

.storeAlternateTimer
	or $80
	ld [wAnimCounter], a
	ret

; Return the selected mon's category in e. Carry means that the selected
; position is empty. The helper accepts the full PC menu index in a.
GetBillsPCIconCategoryForMenuItem:
	cp PARTY_LENGTH
	jr c, .party
	sub PARTY_LENGTH
	call BillsPCBoxSlotHasMon
	jr z, .empty
	jr .gotSpecies
.party
	ld c, a
	ld b, 0
	ld hl, wPartySpecies
	add hl, bc
	ld a, [hl]
	cp $ff
	jr z, .empty
.gotSpecies
	ld [wCurPartySpecies], a
	; Six debug-party species have Yellow Legacy's two-frame, eight-tile
	; icons. All other species retain the category atlas path.
	jp GetBillsPCIconTileBase
.empty
	scf
	ret

; Input: wCurPartySpecies = internal species ID. Output: e = the four-tile
; first-frame BG base; carry clear. The fallback is bank-safe because
; GetCurPartyMonSpriteID returns its category in e after its farcall.
GetBillsPCIconTileBase:
	ld a, [wCurPartySpecies]
	cp EXEGGUTOR
	jr z, .exeggutor
	cp MEW
	jr z, .mew
	cp JOLTEON
	jr z, .jolteon
	cp DUGTRIO
	jr z, .dugtrio
	cp ARTICUNO
	jr z, .articuno
	cp PIKACHU
	jr z, .pikachu
	farcall GetCurPartyMonSpriteID
	and a
	ret
.exeggutor
	ld e, BILLS_PC_ICON_EXEGGUTOR_TILE
	and a
	ret
.mew
	ld e, BILLS_PC_ICON_MEW_TILE
	and a
	ret
.jolteon
	ld e, BILLS_PC_ICON_JOLTEON_TILE
	and a
	ret
.dugtrio
	ld e, BILLS_PC_ICON_DUGTRIO_TILE
	and a
	ret
.articuno
	ld e, BILLS_PC_ICON_ARTICUNO_TILE
	and a
	ret
.pikachu
	ld e, BILLS_PC_ICON_PIKACHU_TILE
	and a
	ret

GetBillsPCSelectedIconCategory:
	ldh a, [hCurrentMenuItem]
	jr GetBillsPCIconCategoryForMenuItem

; Restore the old cursor's icon after a cursor move. Full redraws already write
; the normal tile IDs, but this is also needed for movement-only redraws.
RestoreBillsPCPreviousIcon:
	ld a, [wLastMenuItem]
	call GetBillsPCIconCategoryForMenuItem
	ret c
	ld a, e
	push af
	ld a, [wLastMenuItem]
	call GetBillsPCIconCoordForMenuItem
	pop af
	jp PlaceBillsPCBoxIcon

GetBillsPCIconCoordForMenuItem:
	cp PARTY_LENGTH
	jr c, .party
	sub PARTY_LENGTH
	ld hl, BillsPCBoxIconCoords
	jp GetBillsPCIconCoord
.party
	ld hl, BillsPCPartyIconCoords
	jp GetBillsPCIconCoord

PlaceBillsPCSelectedScratchIcon:
	ldh a, [hCurrentMenuItem]
	call GetBillsPCIconCoordForMenuItem
	ld a, BILLS_PC_ICON_SCRATCH_TILE
	jp PlaceBillsPCBoxIcon

PlaceBillsPCSelectedBaseIcon:
	push de
	ldh a, [hCurrentMenuItem]
	call GetBillsPCIconCoordForMenuItem
	pop de
	ld a, e
	jp PlaceBillsPCBoxIcon

; Load the PartyMenu-equivalent alternate frame into the four-tile scratch
; range. Carry means this category has no safe BG equivalent. Poké Ball and
; Helix move by one pixel in PartyMenu OAM and therefore remain static here;
; BG tilemaps cannot express that sub-tile movement without an OAM overlay.
LoadBillsPCSelectedAlternateFrame:
	ld a, e
	cp BILLS_PC_ICON_EXEGGUTOR_TILE
	jr z, .uniqueExeggutor
	cp BILLS_PC_ICON_MEW_TILE
	jr z, .uniqueMew
	cp BILLS_PC_ICON_JOLTEON_TILE
	jr z, .uniqueJolteon
	cp BILLS_PC_ICON_DUGTRIO_TILE
	jr z, .uniqueDugtrio
	cp BILLS_PC_ICON_ARTICUNO_TILE
	jr z, .uniqueArticuno
	cp BILLS_PC_ICON_PIKACHU_TILE
	jr z, .uniquePikachu
	cp ICON_MON << 2
	jr z, .monster
	cp ICON_FAIRY << 2
	jp z, .fairy
	cp ICON_BIRD << 2
	jp z, .bird
	cp ICON_WATER << 2
	jp z, .water
	cp ICON_BUG << 2
	jp z, .bug
	cp ICON_GRASS << 2
	jp z, .grass
	cp ICON_SNAKE << 2
	jp z, .snake
	cp ICON_QUADRUPED << 2
	jp z, .quadruped
	cp ICON_PIKACHU << 2
	jp z, .pikachu
	; ICON_BALL, ICON_HELIX, and ICON_CHANSEY have no alternate tile frame.
	scf
	ret
.uniqueExeggutor
	load_bills_pc_unique_icon_to_scratch DEX_EXEGGUTOR
	ret
.uniqueMew
	load_bills_pc_unique_icon_to_scratch DEX_MEW
	ret
.uniqueJolteon
	load_bills_pc_unique_icon_to_scratch DEX_JOLTEON
	ret
.uniqueDugtrio
	load_bills_pc_unique_icon_to_scratch DEX_DUGTRIO
	ret
.uniqueArticuno
	load_bills_pc_unique_icon_to_scratch DEX_ARTICUNO
	ret
.uniquePikachu
	load_bills_pc_unique_icon_to_scratch DEX_PIKACHU
	ret
.monster
	load_bills_pc_box_icon_to_scratch MonsterSprite, 0
	ret
.fairy
	load_bills_pc_box_icon_to_scratch FairySprite, 0
	ret
.bird
	load_bills_pc_box_icon_to_scratch BirdSprite, 0
	ret
.water
	load_bills_pc_box_icon_to_scratch SeelSprite, 12
	ret
.bug
	load_bills_pc_box_symmetric_icon_to_scratch BugIconFrame1, 0
	ret
.grass
	load_bills_pc_box_symmetric_icon_to_scratch PlantIconFrame1, 0
	ret
.snake
	load_bills_pc_box_symmetric_icon_to_scratch SnakeIconFrame2, 0
	ret
.quadruped
	load_bills_pc_box_symmetric_icon_to_scratch QuadrupedIconFrame2, 0
	ret
.pikachu
	load_bills_pc_box_icon_to_scratch PikachuSprite, 0
	ret

DrawBillsPCCursor:
	call RestoreBillsPCPreviousIcon
	xor a
	ld [wAnimCounter], a
	call DrawBillsPCCursorOnly
	call DrawBillsPCPendingSourceCursor
	jr DrawBillsPCInfoText

DrawBillsPCPendingSourceCursor:
	ld a, [wParentMenuItem]
	inc a
	ret z
	dec a
	ld b, a
	ldh a, [hCurrentMenuItem]
	cp b
	ret z
	ld a, b
	call GetBillsPCCursorCoord
	ld [hl], '▷'
	ret

DrawBillsPCCursorOnly:
	ld a, [wLastMenuItem]
	call GetBillsPCCursorCoord
	ld [hl], ' '
	ldh a, [hCurrentMenuItem]
	call GetBillsPCCursorCoord
	ld [hl], '▶'
	ldh a, [hCurrentMenuItem]
	ld [wLastMenuItem], a
	ld [wPartyAndBillsPCSavedMenuItem], a
	ret

DrawBillsPCSelectedCursor:
	ld a, [wPartyAndBillsPCSavedMenuItem]
	call GetBillsPCCursorCoord
	ld [hl], '▷'
	ret

DrawBillsPCInfoText:
	call ClearBillsPCInfoText
	hlcoord 1, 14
	ld de, BillsPCWhatToDoText
	call PlaceString
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	jr c, .partyMon
	sub PARTY_LENGTH
	call BillsPCBoxSlotHasMon
	ret z
	ld a, c
	ldh [hWhichPokemon], a
	ld hl, wBoxMonNicks
	call DrawBillsPCHoveredMonName
	ld hl, wBoxMons
	ld bc, BOXMON_STRUCT_LENGTH
	ldh a, [hWhichPokemon]
	call AddNTimes
	ld bc, MON_BOX_LEVEL
	add hl, bc
	ld a, [hl]
	jr .drawLevel
.partyMon
	ld c, a
	ld b, 0
	ld hl, wPartySpecies
	add hl, bc
	ld a, [hl]
	cp $ff
	ret z
	ld a, c
	ldh [hWhichPokemon], a
	ld hl, wPartyMonNicks
	call DrawBillsPCHoveredMonName
	ld hl, wPartyMons
	ld bc, PARTYMON_STRUCT_LENGTH
	ldh a, [hWhichPokemon]
	call AddNTimes
	ld bc, MON_LEVEL
	add hl, bc
	ld a, [hl]
.drawLevel
	ld [wLoadedMonLevel], a
	hlcoord 15, 10
	jp PrintLevel

DrawBillsPCHoveredMonName:
	ldh a, [hWhichPokemon]
	call SkipFixedLengthTextEntries
	ld d, h
	ld e, l
	hlcoord 5, 10
	jp PlaceString

ClearBillsPCInfoText:
	hlcoord 1, 13
	lb bc, 4, 18
	call ClearScreenArea
	hlcoord 4, 10
	lb bc, 2, 15
	jp ClearScreenArea

DepositBillsPCSelectedPartyMon:
	ld a, [wPartyCount]
	dec a
	ld hl, CantDepositLastMonText
	jp z, PrintBillsPCSelectedMessageNoName
	ld a, [wBoxCount]
	cp MONS_PER_BOX
	ld hl, BoxFullText
	jp nc, PrintBillsPCSelectedMessageNoName

	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hWhichPokemon], a
	ld hl, wPartyMonNicks
	call CopyBillsPCMonNameToStringBuffer
	ldh a, [hWhichPokemon]
	ld c, a
	ld b, 0
	ld hl, wPartySpecies
	add hl, bc
	ld a, [hl]
	ld [wCurPartySpecies], a
	ld a, PARTY_TO_BOX
	ld [wMoveMonType], a
	call MoveMon
	xor a
	ld [wRemoveMonFromBox], a
	call RemovePokemon

	; Clamp the party cursor if the removed mon was its last visible slot.
	ldh a, [hCurrentMenuItem]
	ld b, a
	ld a, [wPartyCount]
	dec a
	cp b
	jr nc, .partyCursorValid
	ldh [hCurrentMenuItem], a
.partyCursorValid
	call BuildBillsPCBoxNumString

	; Hide the newly appended box entry for the first animation redraw.
	ld a, [wBoxCount]
	dec a
	ld c, a
	ld b, 0
	ld hl, wBoxSpecies
	add hl, bc
	ld a, [hl]
	push hl
	push af
	ld [hl], $ff
	ld a, SFX_WITHDRAW_DEPOSIT
	call PlaySound
	call RedrawBillsPCBoxScreenForSelectedMessage
	pop af
	pop hl
	ld [hl], a
	call RedrawBillsPCBoxScreenForSelectedMessage
	ld hl, MonWasStoredText
	jp PrintBillsPCMessageAfterRedraw

WithdrawBillsPCSelectedBoxMon:
	ld a, [wPartyCount]
	cp PARTY_LENGTH
	ld hl, CantTakeMonText
	jp nc, PrintBillsPCSelectedMessageNoName
	ld a, [wPartyAndBillsPCSavedMenuItem]
	sub PARTY_LENGTH
	ldh [hWhichPokemon], a
	call BillsPCBoxSlotHasMon
	ld hl, NoMonText
	jp z, PrintBillsPCSelectedMessageNoName
	ld [wCurPartySpecies], a
	ld hl, wBoxMonNicks
	call CopyBillsPCMonNameToStringBuffer
	xor a ; BOX_TO_PARTY
	ld [wMoveMonType], a
	call MoveMon
	ld a, 1
	ld [wRemoveMonFromBox], a
	call RemovePokemon

	; Hide the newly appended party entry for the first animation redraw.
	ld a, [wPartyCount]
	dec a
	ld c, a
	ld b, 0
	ld hl, wPartySpecies
	add hl, bc
	ld a, [hl]
	push hl
	push af
	ld [hl], $ff
	ld a, SFX_WITHDRAW_DEPOSIT
	call PlaySound
	call RedrawBillsPCBoxScreenForSelectedMessage
	pop af
	pop hl
	ld [hli], a
	ld [hl], $ff
	call RedrawBillsPCBoxScreenForSelectedMessage
	ld hl, MonIsTakenOutText
	jr PrintBillsPCMessageAfterRedraw

ReleaseBillsPCSelectedBoxMon:
	ld a, [wPartyAndBillsPCSavedMenuItem]
	sub PARTY_LENGTH
	ldh [hWhichPokemon], a
	call BillsPCBoxSlotHasMon
	ld hl, NoMonText
	jr z, PrintBillsPCSelectedMessageNoName
	ld [wCurPartySpecies], a
	ld hl, wBoxMonNicks
	call CopyBillsPCMonNameToStringBuffer
	ld hl, OnceReleasedText
	call PrintBillsPCSelectedMessage
	call YesNoChoice
	ldh a, [hCurrentMenuItem]
	and a
	ld a, [wPartyAndBillsPCSavedMenuItem]
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ret nz
	; YesNoChoice uses hWhichPokemon, so recover the box slot from the
	; persistent grid selection before looking up and removing the mon.
	ld a, [wPartyAndBillsPCSavedMenuItem]
	sub PARTY_LENGTH
	ldh [hWhichPokemon], a
	call BillsPCBoxSlotHasMon
	push af
	ld hl, wBoxMonNicks
	call CopyBillsPCMonNameToStringBuffer
	ld a, 1
	ld [wRemoveMonFromBox], a
	call RemovePokemon
	call WaitForSoundToFinish
	pop af
	call PlayCry
	ld hl, MonWasReleasedText
	jr PrintBillsPCSelectedMessage

PrintBillsPCSelectedMessageNoName:
	push hl
	call RedrawBillsPCBoxScreenForSelectedMessage
	pop hl
	jp PrintText

PrintBillsPCSelectedMessage:
	push hl
	call RedrawBillsPCBoxScreenForSelectedMessage
	call RestoreBillsPCMessageString
	pop hl
	jp PrintText

PrintBillsPCMessageAfterRedraw:
	push hl
	call RestoreBillsPCMessageString
	pop hl
	jp PrintText

RestoreBillsPCMessageString:
	ld de, wNameBuffer
	jp CopyToStringBuffer

; Input: a = compact box slot. Output: c = slot, a = species, z if empty.
BillsPCBoxSlotHasMon:
	ld c, a
	ld b, 0
	ld hl, wBoxCount
	cp [hl]
	jr nc, .empty
	ld hl, wBoxSpecies
	add hl, bc
	ld a, [hl]
	and a
	ret
.empty
	xor a
	ret

CopyBillsPCMonNameToStringBuffer:
	ldh a, [hWhichPokemon]
	call GetPartyMonName
	ld de, wNameBuffer
	jp CopyToStringBuffer

BuildBillsPCBoxNumString:
	ld hl, wBoxNumString
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	cp 9
	jr c, .singleDigit
	sub 9
	ld [hl], '1'
	inc hl
	add '0'
	jr .store
.singleDigit
	add '1'
.store
	ld [hli], a
	ld [hl], '@'
	ret

DrawBillsPCPartyMons:
	ld hl, wPartySpecies
	ld b, 0
.loop
	ld a, [hli]
	cp $ff
	ret z
	ld [wCurPartySpecies], a
	push hl
	push bc
	call GetBillsPCIconTileBase
	pop bc
	ld c, e
	ld a, b
	ld hl, BillsPCPartyIconCoords
	call GetBillsPCIconCoord
	ld a, c
	call PlaceBillsPCBoxIcon
	pop hl
	inc b
	jr .loop

DrawBillsPCBoxMons:
	ld hl, wBoxSpecies
	ld b, 0
.loop
	ld a, [hli]
	cp $ff
	ret z
	ld [wCurPartySpecies], a
	push hl
	push bc
	call GetBillsPCIconTileBase
	pop bc
	ld c, e
	ld a, b
	ld hl, BillsPCBoxIconCoords
	call GetBillsPCIconCoord
	ld a, c
	call PlaceBillsPCBoxIcon
	pop hl
	inc b
	jr .loop

GetBillsPCCursorCoord:
	cp PARTY_LENGTH
	jr c, .party
	sub PARTY_LENGTH
	ld hl, BillsPCBoxCursorCoords
	jr GetBillsPCIconCoord
.party
	ld hl, BillsPCPartyCursorCoords
	; fallthrough

; Input: a = table index. Output: hl = BG coord.
GetBillsPCIconCoord:
	add a
	ld e, a
	ld d, 0
	add hl, de
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ret

; Place a 2x2 mon icon into BG tiles. Input: a = first tile, hl = top-left.
PlaceBillsPCBoxIcon:
	ld [hli], a
	inc a
	ld [hl], a
	ld de, SCREEN_WIDTH - 1
	add hl, de
	inc a
	ld [hli], a
	inc a
	ld [hl], a
	ret

BillsPCPartyIconCoords:
	dwcoord 1,  0
	dwcoord 1,  2
	dwcoord 1,  4
	dwcoord 1,  6
	dwcoord 1,  8
	dwcoord 1, 10

BillsPCPartyCursorCoords:
	dwcoord 0,  1
	dwcoord 0,  3
	dwcoord 0,  5
	dwcoord 0,  7
	dwcoord 0,  9
	dwcoord 0, 11

BillsPCBoxCursorCoords:
	dwcoord  4,  2
	dwcoord  7,  2
	dwcoord 10,  2
	dwcoord 13,  2
	dwcoord 16,  2
	dwcoord  4,  4
	dwcoord  7,  4
	dwcoord 10,  4
	dwcoord 13,  4
	dwcoord 16,  4
	dwcoord  4,  6
	dwcoord  7,  6
	dwcoord 10,  6
	dwcoord 13,  6
	dwcoord 16,  6
	dwcoord  4,  8
	dwcoord  7,  8
	dwcoord 10,  8
	dwcoord 13,  8
	dwcoord 16,  8

BillsPCBoxIconCoords:
	dwcoord  5,  1
	dwcoord  8,  1
	dwcoord 11,  1
	dwcoord 14,  1
	dwcoord 17,  1
	dwcoord  5,  3
	dwcoord  8,  3
	dwcoord 11,  3
	dwcoord 14,  3
	dwcoord 17,  3
	dwcoord  5,  5
	dwcoord  8,  5
	dwcoord 11,  5
	dwcoord 14,  5
	dwcoord 17,  5
	dwcoord  5,  7
	dwcoord  8,  7
	dwcoord 11,  7
	dwcoord 14,  7
	dwcoord 17,  7

MACRO load_bills_pc_box_icon
	ld de, \1 tile \2
	ld hl, vChars2 tile (\3 << 2)
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile \2
	ld hl, vChars2 tile ((\3 << 2) + 1)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
	ld de, \1 tile (\2 + 2)
	ld hl, vChars2 tile ((\3 << 2) + 2)
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile (\2 + 2)
	ld hl, vChars2 tile ((\3 << 2) + 3)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
ENDM

MACRO load_bills_pc_box_symmetric_icon
	ld de, \1 tile \2
	ld hl, vChars2 tile (\3 << 2)
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile \2
	ld hl, vChars2 tile ((\3 << 2) + 1)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
	ld de, \1 tile (\2 + 1)
	ld hl, vChars2 tile ((\3 << 2) + 2)
	lb bc, BANK(\1), 1
	call CopyVideoData
	ld de, \1 tile (\2 + 1)
	ld hl, vChars2 tile ((\3 << 2) + 3)
	ld a, BANK(\1)
	call CopyFlippedBillsPCBoxIconTile
ENDM

; Copy the first four raw tiles (one 2x2 frame) of a species icon into its
; reserved BG-tile base. \1 = Pokedex number, \2 = BG tile.
MACRO load_bills_pc_unique_icon
	ld_kanto_party_icon \1, 0, 4
	ld hl, vChars2 tile \2
	call CopyVideoData
ENDM

; Load all 12 species icon categories as BG tiles. Chansey extends Yume's 44
; tiles to 48, occupying tile IDs $00-$2f and preserving Red Rogue's icon set.
; The six reserved bases in $34-$4b hold first frames for the debug-party
; species; every other species resolves to the category atlas above.
LoadBillsPCBoxIconTilePatterns:
	load_bills_pc_box_icon MonsterSprite, 12, ICON_MON
	load_bills_pc_box_icon PokeBallSprite, 0, ICON_BALL
	load_bills_pc_box_icon FossilSprite, 0, ICON_HELIX
	load_bills_pc_box_icon FairySprite, 12, ICON_FAIRY
	load_bills_pc_box_icon BirdSprite, 12, ICON_BIRD
	load_bills_pc_box_icon SeelSprite, 0, ICON_WATER
	load_bills_pc_box_symmetric_icon BugIconFrame2, 0, ICON_BUG
	load_bills_pc_box_symmetric_icon PlantIconFrame2, 0, ICON_GRASS
	load_bills_pc_box_symmetric_icon SnakeIconFrame1, 0, ICON_SNAKE
	load_bills_pc_box_symmetric_icon QuadrupedIconFrame1, 0, ICON_QUADRUPED
	load_bills_pc_box_icon PikachuSprite, 12, ICON_PIKACHU
	load_bills_pc_box_icon ChanseySprite, 0, ICON_CHANSEY
	load_bills_pc_unique_icon DEX_EXEGGUTOR, BILLS_PC_ICON_EXEGGUTOR_TILE
	load_bills_pc_unique_icon DEX_MEW,       BILLS_PC_ICON_MEW_TILE
	load_bills_pc_unique_icon DEX_JOLTEON,   BILLS_PC_ICON_JOLTEON_TILE
	load_bills_pc_unique_icon DEX_DUGTRIO,   BILLS_PC_ICON_DUGTRIO_TILE
	load_bills_pc_unique_icon DEX_ARTICUNO,  BILLS_PC_ICON_ARTICUNO_TILE
	load_bills_pc_unique_icon DEX_PIKACHU,   BILLS_PC_ICON_PIKACHU_TILE
	ret

; Copy one icon tile through existing text scratch while reversing each row.
; Input: a = source bank, de = source tile, hl = destination VRAM tile.
CopyFlippedBillsPCBoxIconTile:
	push hl
	ld h, d
	ld l, e
	ld de, wTextBoxBuffer
	ld bc, TILE_SIZE
	call FarCopyData
	ld hl, wTextBoxBuffer
	ld b, TILE_SIZE
.loop
	ld a, [hl]
	push hl
	ld e, a
	and $f
	ld hl, BillsPCBoxReversedNibbles
	add l
	ld l, a
	adc h
	sub l
	ld h, a
	ld a, [hl]
	swap a
	ld d, a
	ld a, e
	swap a
	and $f
	ld hl, BillsPCBoxReversedNibbles
	add l
	ld l, a
	adc h
	sub l
	ld h, a
	ld a, [hl]
	or d
	pop hl
	ld [hli], a
	dec b
	jr nz, .loop
	pop hl
	ld de, wTextBoxBuffer
	ldh a, [hLoadedROMBank]
	ld b, a
	ld c, 1
	jp CopyVideoData

BillsPCBoxReversedNibbles:
	db $0, $8, $4, $c, $2, $a, $6, $e
	db $1, $9, $5, $d, $3, $b, $7, $f

BillsPCChangeBoxText: db "START CHANGE BOX@"
BillsPCWhatToDoText: db "Choose a <PKMN>.@"
SwapPCText:          db "SWAP@"
DepositPCText:       db "DEPOSIT@"
WithdrawPCText:      db "WITHDRAW@"
StatsPCText:         db "STATS@"
ReleasePCText:       db "RELEASE@"
CancelPCText:        db "CANCEL@"

SwitchOnText:
	text_far _SwitchOnText
	text_end

MonWasStoredText:
	text_far _MonWasStoredText
	text_end

CantDepositLastMonText:
	text_far _CantDepositLastMonText
	text_end

BoxFullText:
	text_far _BoxFullText
	text_end

MonIsTakenOutText:
	text_far _MonIsTakenOutText
	text_end

NoMonText:
	text_far _NoMonText
	text_end

CantSwapPCText:
	text "Those can't swap!@"
	text_end

CantTakeMonText:
	text_far _CantTakeMonText
	text_end

OnceReleasedText:
	text_far _OnceReleasedText
	text_end

MonWasReleasedText:
	text_far _MonWasReleasedText
	text_end

CableClubLeftGameboy::
	ldh a, [hSerialConnectionStatus]
	cp USING_EXTERNAL_CLOCK
	ret z
	ld a, [wSpritePlayerStateData1FacingDirection]
	cp SPRITE_FACING_RIGHT
	ret nz
	ldh a, [hCurMap]
	cp TRADE_CENTER
	ld a, LINK_STATE_START_TRADE
	jr z, .next
	inc a ; LINK_STATE_START_BATTLE
.next
	ld [wLinkState], a
	call EnableAutoTextBoxDrawing
	tx_pre_jump JustAMomentText

CableClubRightGameboy::
	ldh a, [hSerialConnectionStatus]
	cp USING_INTERNAL_CLOCK
	ret z
	ld a, [wSpritePlayerStateData1FacingDirection]
	cp SPRITE_FACING_LEFT
	ret nz
	ldh a, [hCurMap]
	cp TRADE_CENTER
	ld a, LINK_STATE_START_TRADE
	jr z, .next
	inc a ; LINK_STATE_START_BATTLE
.next
	ld [wLinkState], a
	call EnableAutoTextBoxDrawing
	tx_pre_jump JustAMomentText

JustAMomentText::
	text_far _JustAMomentText
	text_end

UnusedOpenBillsPC: ; unreferenced
	ld a, [wSpritePlayerStateData1FacingDirection]
	cp SPRITE_FACING_UP
	ret nz
	call EnableAutoTextBoxDrawing
	tx_pre_jump OpenBillsPCText

OpenBillsPCText::
	script_bills_pc
