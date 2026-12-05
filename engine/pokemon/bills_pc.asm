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
; Each occupied box slot owns four BG tiles (one 2x2 frame): slot n uses tiles
; 4n..4n+3, so the 20 slots fill $00-$4f. The selected box icon's alternate frame
; goes to the four scratch tiles after them; $54-$5f stay free (HP-bar and border
; tiles start at $62, and $78 is ChangeBox's Poke Ball). Party icons are not BG
; tiles: they are the party menu's own OAM, loaded into vSprites.
DEF BILLS_PC_ICON_SCRATCH_TILE EQU BILLS_PC_BOX_COLUMNS * BILLS_PC_BOX_ROWS * 4
ASSERT BILLS_PC_BOX_COLUMNS * BILLS_PC_BOX_ROWS == MONS_PER_BOX
ASSERT BILLS_PC_ICON_SCRATCH_TILE + 4 <= $60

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
	; The box icons live in BG tiles $00-$4f (slot n owns 4n..4n+3) and the
	; animation scratch in $50-$53, all of which overlap the overworld's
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
	; ChangeBox's box list covers the top-left corner, where the party icons
	; are OAM drawn above every BG tile; the redraw below brings them back.
	call ClearSprites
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
	call ClearSprites ; the party icons' OAM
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
	jp DrawBillsPCBoxMons

FinishRedrawingBillsPCBoxScreen:
	ld a, 1
	ldh [hAutoBGTransferEnabled], a
	call ApplyBillsPCBoxPalette
	call Delay3
	; OAM reaches the screen at the next VBlank, but the new tilemap takes the
	; three frames above; drawn earlier, the party icons would sit on top of the
	; previous screen (e.g. STATS) for those frames.
	jp DrawBillsPCPartyMons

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
	call GBPalNormal
	; The party icons are OAM: draw them through the BG's shades, as when they
	; were BG tiles. GBPalNormal on exit restores the register.
	ld a, %11100100
	ldh [rOBP0], a
	call UpdateGBCPal_OBP0
	; CGB ignores rOBP0, and its object palettes are the map's own (enhanced
	; colors never build them from this packet), so copy BG palette 1
	; (PAL_BILLS_PC, the party column's) into object palette 1 verbatim. On
	; exit GBPalNormal changes rOBP0 again, which rebuilds the map's palettes.
	ldh a, [hGBC]
	and a
	ret z
	ld c, 0
.copyColorByte
	ld a, 1 * 8 ; palette 1, eight bytes
	add c
	ldh [rBGPI], a
	ldh [rOBPI], a
.waitPaletteRAM
	ldh a, [rSTAT]
	and %10 ; palette RAM is locked in Mode 3
	jr nz, .waitPaletteRAM
	ldh a, [rBGPD]
	ldh [rOBPD], a
	inc c
	ld a, c
	cp 8
	jr c, .copyColorByte
	ret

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

; Box icons are BG tiles: the selected one's alternate frame is copied into the
; scratch tiles and its tilemap entries point there. Party icons are the party
; menu's OAM, and their alternate frame is an edit of that OAM, undone by the
; opposite edit (ShiftBillsPCPartyIconFrame). wAnimCounter is a generic one-byte
; animation counter, not live for any other system while Bill's PC is open.
; Bit 7 records the displayed frame; the lower seven bits pace the change.
AnimateBillsPCSelectedIcon:
	call DelayFrame
	ld a, [wAnimCounter]
	bit 7, a
	jr nz, .alternateFrame
	inc a
	cp BILLS_PC_ICON_ANIM_DELAY
	jr c, .storeTimer
	ld a, $80
	ld [wAnimCounter], a
	ldh a, [hCurrentMenuItem]
	cp PARTY_LENGTH
	ld b, 1
	jr c, ShiftBillsPCPartyIconFrame
	call GetBillsPCIconTileForMenuItem
	ret c
	ld hl, vChars2 tile BILLS_PC_ICON_SCRATCH_TILE
	ld d, 4
	call LoadBillsPCIconFrame
	ret c ; no alternate frame: Poke Ball, Helix and Chansey stay still
	ldh a, [hCurrentMenuItem]
	call GetBillsPCIconCoordForMenuItem
	ld a, BILLS_PC_ICON_SCRATCH_TILE
	jp PlaceBillsPCBoxIcon

.alternateFrame
	and $7f
	inc a
	cp BILLS_PC_ICON_ANIM_DELAY
	jr nc, .showFrame1
	or $80
.storeTimer
	ld [wAnimCounter], a
	ret

.showFrame1
	xor a
	ld [wAnimCounter], a
	ldh a, [hCurrentMenuItem]
	jr RestoreBillsPCIcon

; Restore the old cursor's icon after a cursor move. Full redraws already draw
; frame 1, but movement-only redraws need this.
RestoreBillsPCPreviousIcon:
	ld a, [wLastMenuItem]
	cp PARTY_LENGTH
	jr nc, RestoreBillsPCIcon
	; An OAM icon is only edited while the alternate frame shows.
	ld b, a
	ld a, [wAnimCounter]
	bit 7, a
	ret z
	ld a, b
	; fallthrough

; Show frame 1 of menu item a's icon.
RestoreBillsPCIcon:
	cp PARTY_LENGTH
	ld b, -1
	jr c, ShiftBillsPCPartyIconFrame
	push af
	call GetBillsPCIconTileForMenuItem
	pop bc ; b = menu item; the carry from above survives
	ret c
	push de
	ld a, b
	call GetBillsPCIconCoordForMenuItem
	pop de
	ld a, e
	jp PlaceBillsPCBoxIcon

; Move party icon a between its two OAM frames the way AnimatePartyMon does:
; b = 1 shows the alternate frame, b = -1 restores frame 1. Poke Ball and Helix
; (first tile at offset 1 within their slot) bob one pixel instead.
ShiftBillsPCPartyIconFrame:
	ld hl, wPartyCount
	cp [hl]
	ret nc
	swap a ; OBJ_SIZE * 4 bytes per icon
	ASSERT LOW(wShadowOAM) == 0 && OBJ_SIZE * 4 == $10
	ld l, a
	ld h, HIGH(wShadowOAM)
	inc l
	inc l ; tile ID
	ld a, [hl]
	and 7
	cp 1
	jr z, .bob
	ld a, b
	add a
	add a ; four tiles further on
	ld b, a
	jr .edit
.bob
	dec l
	dec l ; Y coordinate
.edit
	ld c, 4
	ld de, OBJ_SIZE
.loop
	ld a, [hl]
	add b
	ld [hl], a
	add hl, de
	dec c
	jr nz, .loop
	ret

; Input: a = PC menu item. Output for an occupied box slot: e = its first BG
; tile, wCurPartySpecies = its species, carry clear. Carry for a party slot
; (those are OAM) or an empty box slot.
GetBillsPCIconTileForMenuItem:
	sub PARTY_LENGTH
	ret c
	call BillsPCBoxSlotHasMon ; c = slot, a = species
	scf
	ret z
	ld [wCurPartySpecies], a
	ld a, c
	add a
	add a
	ld e, a
	and a
	ret

; Input: a = PC menu item of a box slot. Output: hl = its icon's BG coord.
GetBillsPCIconCoordForMenuItem:
	sub PARTY_LENGTH
	ld hl, BillsPCBoxIconCoords
	jp GetBillsPCIconCoord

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

; Party icons are the party menu's OAM at the party menu's positions, which are
; this screen's party column: column 1, every second row from the top.
DrawBillsPCPartyMons:
	farcall LoadPartyIconsBySlot
	xor a
.loop
	ldh [hPartyMonIndex], a
	ld hl, wPartySpecies
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hl]
	cp $ff
	ret z
	farcall WriteMonPartySpriteOAMByPartyIndex
	; CGB object palette 1 is this screen's PAL_BILLS_PC, the palette its
	; party column had as BG tiles (ApplyBillsPCBoxPalette); DMG ignores it.
	ldh a, [hPartyMonIndex]
	swap a ; OBJ_SIZE * 4 bytes per icon
	add OAMA_FLAGS
	ld l, a
	ld h, HIGH(wShadowOAM)
	ld de, OBJ_SIZE
	ld b, 4
.palette
	set 0, [hl]
	add hl, de
	dec b
	jr nz, .palette
	ldh a, [hPartyMonIndex]
	inc a
	jr .loop

; Each occupied box slot n loads its own icon into BG tiles 4n..4n+3.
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
	ld l, b
	ld h, 0
	REPT 6 ; 4 tiles = $40 bytes per slot
		add hl, hl
	ENDR
	ld de, vChars2
	add hl, de
	ld d, 0
	call LoadBillsPCIconFrame
	pop bc
	push bc
	ld a, b
	ld hl, BillsPCBoxIconCoords
	call GetBillsPCIconCoord
	pop bc
	ld a, b
	add a
	add a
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

; Category icons are built from overworld sprite tiles: a frame is a left-column
; tile and the tile `step` tiles below it, and the right column mirrors them.
; Per category: frame 1, then frame 2 (dw source tile, db bank, db step); a
; step of 0 means the category has no such frame.
MACRO bills_pc_icon_frame
	IF _NARG == 0
		dw 0
		db 0, 0
	ELSE
		dw \1 tile \2
		db BANK(\1), \3
	ENDC
ENDM

BillsPCCategoryIconFrames:
	; ICON_MON
	bills_pc_icon_frame MonsterSprite, 12, 2
	bills_pc_icon_frame MonsterSprite, 0, 2
	; ICON_BALL (the party menu bobs it instead)
	bills_pc_icon_frame PokeBallSprite, 0, 2
	bills_pc_icon_frame
	; ICON_HELIX (the party menu bobs it instead)
	bills_pc_icon_frame FossilSprite, 0, 2
	bills_pc_icon_frame
	; ICON_FAIRY
	bills_pc_icon_frame FairySprite, 12, 2
	bills_pc_icon_frame FairySprite, 0, 2
	; ICON_BIRD
	bills_pc_icon_frame BirdSprite, 12, 2
	bills_pc_icon_frame BirdSprite, 0, 2
	; ICON_WATER
	bills_pc_icon_frame SeelSprite, 0, 2
	bills_pc_icon_frame SeelSprite, 12, 2
	; ICON_BUG
	bills_pc_icon_frame BugIconFrame2, 0, 1
	bills_pc_icon_frame BugIconFrame1, 0, 1
	; ICON_GRASS
	bills_pc_icon_frame PlantIconFrame2, 0, 1
	bills_pc_icon_frame PlantIconFrame1, 0, 1
	; ICON_SNAKE
	bills_pc_icon_frame SnakeIconFrame1, 0, 1
	bills_pc_icon_frame SnakeIconFrame2, 0, 1
	; ICON_QUADRUPED
	bills_pc_icon_frame QuadrupedIconFrame1, 0, 1
	bills_pc_icon_frame QuadrupedIconFrame2, 0, 1
	; ICON_PIKACHU
	bills_pc_icon_frame PikachuSprite, 12, 2
	bills_pc_icon_frame PikachuSprite, 0, 2
	; ICON_CHANSEY
	bills_pc_icon_frame ChanseySprite, 0, 2
	bills_pc_icon_frame
	ASSERT @ - BillsPCCategoryIconFrames == (ICON_CHANSEY + 1) * 8

; Input: wCurPartySpecies. Output for Pokedex 1-151: carry set, b = bank and
; de = frame 1 of its icon in gfx/party_mon_icons.asm (as GetUniquePartyIcon,
; which is out of reach in bank $1c and returns in a and hl).
GetBillsPCUniqueIconSource:
	ld a, [wCurPartySpecies]
	ld [wPokedexNum], a
	predef IndexToPokedex
	ld a, [wPokedexNum]
	dec a ; Pokedex 0 wraps to $ff and is rejected below
	cp NUM_KANTO_PARTY_ICONS
	ret nc
	ld d, a
	ld e, 0
	srl d
	rr e ; de = (Pokedex number - 1) * PARTY_MON_ICON_SIZE
	ld b, BANK(PartyMonIcons1)
	bit 6, d
	jr z, .gotBank
	inc b
	res 6, d
.gotBank
	set 6, d ; both sections start at $4000
	scf
	ret

; Copy one frame of wCurPartySpecies's icon into four BG tiles.
; Input: hl = destination, d = 0 for frame 1 or 4 for frame 2.
; Carry: the icon has no such frame (Poke Ball, Helix and Chansey frame 2).
LoadBillsPCIconFrame:
	push hl
	push de
	call GetBillsPCUniqueIconSource
	jr nc, .category
	pop af ; a = frame
	pop hl
	and a
	jr z, .copy
	ld a, e
	add 4 * TILE_SIZE ; frame 2 follows frame 1's four tiles
	ld e, a
.copy
	ld c, 4
	call CopyVideoData
	and a
	ret

.category
	farcall GetCurPartyMonSpriteID ; e = ICON_* << 2
	pop af ; a = frame
	sla e ; 8 bytes per category
	add e
	ld e, a
	ld d, 0
	ld hl, BillsPCCategoryIconFrames
	add hl, de
	ld a, [hli]
	ld e, a
	ld a, [hli]
	ld d, a
	ld a, [hli]
	ld b, a
	ld c, [hl]
	pop hl
	ld a, c
	and a
	scf
	ret z
	; fallthrough

; Input: de = left-column source tile, b = bank, c = rows apart in tiles (1 or
; 2), hl = destination. Writes that tile, its mirror, the tile c below, and its
; mirror. Returns carry clear.
LoadBillsPCMirroredIcon:
	call .row
	ld a, c
	swap a ; c tiles in bytes
	add e
	ld e, a
	adc d
	sub e
	ld d, a
	push bc
	ld bc, 2 * TILE_SIZE
	add hl, bc
	pop bc
	call .row
	and a
	ret

.row
	push bc
	push de
	push hl
	ld c, 1
	call CopyVideoData ; keeps bc, de and hl
	ld a, b
	ld bc, TILE_SIZE
	add hl, bc
	call CopyFlippedBillsPCBoxIconTile
	pop hl
	pop de
	pop bc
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
