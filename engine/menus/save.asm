TryLoadSaveFile:
	call ClearScreen
	call LoadFontTilePatterns
	call LoadTextBoxTilePatterns
; A save from another layout is refused before any of it is read, and is left
; exactly as it is so the patch page can convert it.
	call SaveHeaderIsCurrent
	jr c, .headerCurrent
	ld hl, SaveNeedsConvertingText
	ld a, b
	and a
	jr z, .refuse
	jr .badsum ; interrupted current-schema write, not a conversion request
.headerCurrent
	call LoadMainData
	jr c, .badsum
	call LoadCurrentBoxData
	jr c, .badsum
	call LoadPartyAndDexData
	jr c, .badsum
	ldh a, [hGBC]
	and a
	jr z, .gammaDone
	CheckEvent EVENT_GAMMA_SHADER
	ld a, 1
	jr z, .restoreGammaSetting
	inc a
.restoreGammaSetting
	ldh [hGBC], a
.gammaDone
	ld a, $2 ; good checksum
	jr .done
.badsum
	ld hl, FileDataDestroyedText
.refuse
	ld de, wStatusFlags5
	ld a, [de]
	set BIT_NO_TEXT_DELAY, a
	ld [de], a
	call PrintText
	ld c, 100
	call DelayFrames
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	ld a, $1 ; no usable save: only NEW GAME is offered
.done
	ld [wSaveFileStatus], a
	ret

FileDataDestroyedText:
	text_far _FileDataDestroyedText
	text_end

SaveNeedsConvertingText:
	text_far _SaveNeedsConvertingText
	text_end

; The save header (constants/save_constants.asm), byte for byte.
SaveHeaderBytes:
	db SAVE_HEADER_MAGIC_0, SAVE_HEADER_MAGIC_1, SAVE_HEADER_MAGIC_2, SAVE_HEADER_MAGIC_3
	dw SAVE_SCHEMA_ID
	dw ~SAVE_SCHEMA_ID & $ffff
.end
ASSERT SaveHeaderBytes.end - SaveHeaderBytes == SAVE_HEADER_SIZE

; Carry set for a committed current header; b=1 for an interrupted current
; header, b=0 otherwise. Opens and closes SRAM without changing its contents.
SaveHeaderIsCurrent:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK(sSaveHeader) == BMODE_ADVANCED
	ld [rRAMB], a
	ld hl, sSaveHeader
	ld de, SaveHeaderBytes
	ld c, SAVE_HEADER_SIZE
	ld b, 0
	ld a, [hl]
	cp SAVE_HEADER_WRITING
	jr nz, .loop
	inc b
	inc hl
	inc de
	dec c
.loop
	ld a, [de]
	cp [hl]
	jr nz, .different
	inc de
	inc hl
	dec c
	jr nz, .loop
	ld a, b
	and a
	jr nz, .close
	scf
.close
	jp GoodCheckSum ; closes SRAM, keeping carry
.different
	ld b, 0
	and a
	jp GoodCheckSum

; Every Save* routine below calls this with SRAM open and bank 1 selected, so
; every path invalidates the header before touching a saved payload. Publish
; the remaining schema bytes while invalid; StoreSaveChecksum commits last.
; Clobbers af, bc, de, hl.
WriteSaveHeader:
	ld a, SAVE_HEADER_WRITING
	ld [sSaveHeaderMagic], a
	ld hl, SaveHeaderBytes + 1
	ld de, sSaveHeader + 1
	ld bc, SAVE_HEADER_SIZE - 1
	jp CopyData

; Opens SRAM on the save bank, then compares the sum of sGameData with
; sMainDataCheckSum: z = they match. SRAM is left open for the caller to read
; and close (GoodCheckSum/CheckSumFailed). Clobbers af, bc, d, hl; keeps e.
OpenSaveDataAndCheckSum:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == BMODE_ADVANCED
	ld [rRAMB], a
; This vc_hook does not have to be in any particular location.
; It is defined here because it refers to the same labels as the lines below.
	vc_hook Unknown_save_limit
CheckSaveDataSum:
	ld hl, sGameData
	ld bc, sGameDataEnd - sGameData
	call CalcCheckSum
	ld c, a
	ld a, [sMainDataCheckSum]
	cp c
	ret

; e = the player appearance held by a committed, current-schema save whose
; checksum is good, else PLAYER_APPEARANCE_RED (no save, an erased, older or
; interrupted one, a bad sum, or an out-of-range index). The raw saved choice,
; so the JOEY challenge does not change it. For the title screen, which runs
; before any save is loaded: it only reads SRAM, closing it again, and changes
; no state, so the main menu still validates and reports the save as before.
GetSavedTitleAppearance::
	call SaveHeaderIsCurrent ; closes SRAM
	ld e, PLAYER_APPEARANCE_RED
	ret nc
	call OpenSaveDataAndCheckSum
	call nz, CheckSaveDataSum ; one retry, as LoadMainData
	jr nz, .close
	ASSERT wPlayerAppearance >= wMainDataStart && wPlayerAppearance < wMainDataEnd
	ld a, [sMainData + (wPlayerAppearance - wMainDataStart)]
	cp NUM_PLAYER_APPEARANCES
	jr nc, .close
	ld e, a
.close
	jp GoodCheckSum

LoadMainData:
	call OpenSaveDataAndCheckSum
	jp z, .checkSumMatched

; If the computed checksum didn't match the saved on, try again.
	call CheckSaveDataSum
	jp nz, CheckSumFailed

.checkSumMatched
	ld hl, sPlayerName
	ld de, wPlayerName
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, sMainData
	ld de, wMainDataStart
	ld bc, wMainDataEnd - wMainDataStart
	call CopyData
	; Restore the live theft holder from the SAME save as the party/boxes.
	; Both SRAM records are in bank 1; no farcall may disturb this window.
	ASSERT BANK(sStolenRecord) == BANK(sMainData)
	ld hl, wStolenSaveSnapshot
	ld de, sStolenRecord
	ld bc, sStolenRecordEnd - sStolenRecord
	call CopyData
	ld hl, wCurMapTileset
	set BIT_NO_PREVIOUS_MAP, [hl]
	ld hl, sSpriteData
	ld de, wSpriteDataStart
	ld bc, wSpriteDataEnd - wSpriteDataStart
	call CopyData
	ld a, [sTileAnimations]
	ldh [hTileAnimations], a
	ld a, [sCurMap]         ; restore current map id into HRAM so Continue enters
	ldh [hCurMap], a        ; the saved map (not map 0), fixing the sprite-set glitch

; Continue skips LoadTilesetHeader, but the saved tileset header holds ROM
; addresses from the build that wrote the save (the collision lists sit in HOME
; and move with any HOME edit; a stale pointer turns floor into walls). Reload
; it from this ROM, the same way LoadTilesetHeader selects it.
	ld hl, MiniSaffronTilesetHeader
	cp MINI_SAFFRON
	jr z, .copyTilesetHeader
	ld a, [wCurMapTileset]
	and ~(1 << BIT_NO_PREVIOUS_MAP)
	ld l, a
	ld h, 0
	ld d, h
	ld e, l
	add hl, hl
	add hl, de
	add hl, hl
	add hl, hl ; hl = tileset * 12
	ld de, Tilesets
	add hl, de
.copyTilesetHeader
	ld de, wTilesetBank
	ld bc, wGrassTile + 1 - wTilesetBank
	ld a, BANK(Tilesets)
	call FarCopyData

; this part is redundant, LoadCurrentBoxData is always called next
	ld hl, sCurBoxData
	ld de, wBoxDataStart
	ld bc, wBoxDataEnd - wBoxDataStart
	call CopyData

	and a
	jp GoodCheckSum

LoadCurrentBoxData:
	call OpenSaveDataAndCheckSum
	jr nz, CheckSumFailed
	ld hl, sCurBoxData
	ld de, wBoxDataStart
	ld bc, wBoxDataEnd - wBoxDataStart
	call CopyData
	and a
	jp GoodCheckSum

LoadPartyAndDexData:
	call OpenSaveDataAndCheckSum
	jp nz, CheckSumFailed
	ld hl, sPartyData
	ld de, wPartyDataStart
	ld bc, wPartyDataEnd - wPartyDataStart
	call CopyData
	ld hl, sMainData
	ld de, wPokedexOwned
	ld bc, wPokedexDataEnd - wPokedexOwned ; base + form owned/seen
	call CopyData
	and a
	jp GoodCheckSum

CheckSumFailed:
	scf
	; fallthrough

GoodCheckSum:
	ld a, BMODE_SIMPLE ; preserve flags
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; [code sweep 2026-09-27] unreferenced vanilla code, commented out to reclaim ROM
;TryLoadSaveFileIgnoreChecksum: ; unreferenced
;; don't update wSaveFileStatus upon success or failure
;; don't display warning in case of failed checksum
;	call LoadMainData
;	call LoadCurrentBoxData
;	jp LoadPartyAndDexData

SaveMenu:
	farcall PrintSaveScreenText
	ld hl, WouldYouLikeToSaveText
	call SaveTheGame_YesOrNo
	and a   ;|0 = Yes|1 = No|
	ret nz
	ld a, [wSaveFileStatus]
	dec a
	jr z, .save
	call CheckPreviousSaveFile
	jr z, .save
	ld hl, OlderFileWillBeErasedText
	call SaveTheGame_YesOrNo
	and a
	ret nz
.save
	call SaveGameData
	ld c, 10
	call DelayFrames
	ld hl, GameSavedText
	call PrintText
	ld a, SFX_SAVE
	call PlaySoundWaitForCurrent
	call WaitForSoundToFinish
	ld c, 10
	jp DelayFrames

SaveTheGame_YesOrNo:
	call PrintText
	hlcoord 0, 7
	lb bc, 8, 1
	ld a, TWO_OPTION_MENU
	ld [wTextBoxID], a
	call DisplayTextBoxID
	ldh a, [hCurrentMenuItem]
	ret

WouldYouLikeToSaveText:
	text_far _WouldYouLikeToSaveText
	text_end

GameSavedText:
	text_far _GameSavedText
	text_end

OlderFileWillBeErasedText:
	text_far _OlderFileWillBeErasedText
	text_end

SaveMainData:
	call OpenSaveData
	call CopyMainSaveData
	call CopyCurrentBoxSaveData
	jp FinishSaveData

; Partial-save entrypoints keep their original region/checksum contracts.
; Full saves share only the raw copies, publishing one final checksum.
OpenSaveData:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == BMODE_ADVANCED
	ld [rRAMB], a
	jp WriteSaveHeader

CopyMainSaveData:
	; Capture raw theft SRAM before copying Main Data and checksumming it.
	; Do not do this in partial party/box saves: they must retain the last
	; complete save's theft snapshot, just as they retain its run state.
	ASSERT BANK(sStolenRecord) == BANK(sMainData)
	call CaptureStolenSaveData

	ld hl, wPlayerName
	ld de, sPlayerName
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, wMainDataStart
	ld de, sMainData
	ld bc, wMainDataEnd - wMainDataStart
	call CopyData
	ld hl, wSpriteDataStart
	ld de, sSpriteData
	ld bc, wSpriteDataEnd - wSpriteDataStart
	call CopyData

	ldh a, [hTileAnimations]
	ld [sTileAnimations], a
	ldh a, [hCurMap]
	ld [sCurMap], a
	ret

CaptureStolenSaveData:
	ld hl, sStolenRecord
	ld de, wStolenSaveSnapshot
	ld bc, sStolenRecordEnd - sStolenRecord
	jp CopyData

FinishSaveData:
	ld hl, sGameData
	ld bc, sGameDataEnd - sGameData
	call CalcCheckSum
StoreSaveChecksum:
	ld [sMainDataCheckSum], a
	; Payload and checksum are complete before the one-byte commit becomes
	; visible. No partial image can pass solely by colliding with the old sum.
	ld a, SAVE_HEADER_MAGIC_0
	ld [sSaveHeaderMagic], a
	xor a
	ld [rBMODE], a
	ld [rRAMG], a
	ret

SaveCurrentBoxData:
	call OpenSaveData
	call CopyCurrentBoxSaveData
	jp FinishSaveData

CopyCurrentBoxSaveData:
	ld hl, wBoxDataStart
	ld de, sCurBoxData
	ld bc, wBoxDataEnd - wBoxDataStart
	jp CopyData

SavePartyAndDexData:
	call OpenSaveData
	call CopyPartySaveData
	ld hl, wPokedexOwned ; pokédex only
	ld de, sMainData
	ld bc, wPokedexDataEnd - wPokedexOwned ; base + form owned/seen
	call CopyData
	jp FinishSaveData

CopyPartySaveData:
	ld hl, wPartyDataStart
	ld de, sPartyData
	ld bc, wPartyDataEnd - wPartyDataStart
	jp CopyData

; Lengths remain linker-resolved WRAM spans, as in the partial writers.
; a carries the running, uncomplemented checksum between regions.
MACRO copy_save_data_with_checksum
	ld hl, \1
	ld de, \2
	ld bc, \3
	call CopySaveDataAndSum
ENDM

SaveGameData::
	; All full-save callers must capture the live CGB gamma setting, including
	; internal saves that never pass through SaveMenu. DMG keeps the saved bit.
	ldh a, [hGBC]
	and a
	jr z, .doneGamma
	cp 2
	jr z, .onGamma
	ResetEvent EVENT_GAMMA_SHADER
	jr .doneGamma
.onGamma
	SetEvent EVENT_GAMMA_SHADER
.doneGamma
	ld a, $2
	ld [wSaveFileStatus], a
	call OpenSaveData
	call CaptureStolenSaveData
	xor a
.copyName
	copy_save_data_with_checksum wPlayerName, sPlayerName, NAME_LENGTH
.copyMain
	copy_save_data_with_checksum wMainDataStart, sMainData, wMainDataEnd - wMainDataStart
.copySprites
	copy_save_data_with_checksum wSpriteDataStart, sSpriteData, wSpriteDataEnd - wSpriteDataStart
.copyParty
	copy_save_data_with_checksum wPartyDataStart, sPartyData, wPartyDataEnd - wPartyDataStart
.copyBox
	copy_save_data_with_checksum wBoxDataStart, sCurBoxData, wBoxDataEnd - wBoxDataStart
.copyMap
	ld c, a
	ldh a, [hTileAnimations]
	ld [sTileAnimations], a
	add c
	ld c, a
	ldh a, [hCurMap]
	ld [sCurMap], a
	add c
.commit
	cpl
	ld bc, 0
	ld hl, sGameDataEnd
	jp StoreSaveChecksum

PURGE copy_save_data_with_checksum

; Copy bc bytes from hl to de; add each written byte to a (mod 256).
; The low count is copied first (0-3 bytes, then four-byte batches), then b
; whole 256-byte pages. Each page uses 64 batches, without overreading.
; The stack keeps page counts while c holds the sum; VBlank preserves all
; these registers. No temporary RAM or interrupt masking is needed.
CopySaveDataAndSum:
	push bc
	ld b, c
	ld c, a
	push bc
	ld a, b
	and 3
	ld b, a
	call nz, .tail
	pop af ; a = original low count; c retains the updated checksum
	srl a
	srl a
	ld b, a
	and a
	call nz, .batch4
	pop af ; a = original high count; the restored flags are not consumed
	and a
	jr z, .done
.pages
	push af
	ld b, 64
	call .batch4
	pop af
	dec a
	jr nz, .pages
.done
	ld a, c
	ret
.tail
	ld a, [hli]
	ld [de], a
	inc de
	add c
	ld c, a
	dec b
	jr nz, .tail
	ret
.batch4
	REPT 4
	ld a, [hli]
	ld [de], a
	inc de
	add c
	ld c, a
	ENDR
	dec b
	jr nz, .batch4
	ret

; a = the complemented 8-bit sum of the bc bytes at hl; hl ends just past them.
; Clobbers bc, d. Four bytes per pass: about 5 cycles a byte against the old
; byte loop's 11 (the 3,703-byte sGameData: ~2.3 DMG frames -> ~1).
CalcCheckSum:
	ld a, c
	and 3
	ld d, a ; bytes left over after the passes of four
	srl b
	rr c
	srl b
	rr c ; bc = passes of four
	xor a
	inc d
	jr .oddCheck
.odd
	add [hl]
	inc hl
.oddCheck
	dec d
	jr nz, .odd
	inc b ; with dec c / dec b below, runs exactly bc passes
	inc c
	jr .fourCheck
.four
	REPT 4
	add [hl]
	inc hl
	ENDR
.fourCheck
	dec c
	jr nz, .four
	dec b
	jr nz, .four
	cpl
	ret

CalcIndividualBoxCheckSums:
	ld hl, sBox1 ; sBox7
	ld de, sBank2IndividualBoxChecksums ; sBank3IndividualBoxChecksums
	ld b, NUM_BOXES / 2
.loop
	push bc
	push de
	ld bc, wBoxDataEnd - wBoxDataStart
	call CalcCheckSum
	pop de
	ld [de], a
	inc de
	pop bc
	dec b
	jr nz, .loop
	ret

GetBoxSRAMLocation:
; in: a = box num
; out: b = box SRAM bank, hl = pointer to start of box
	ld hl, BoxSRAMPointerTable
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	cp NUM_BOXES / 2
	ld b, 2
	jr c, .next
	inc b
	sub NUM_BOXES / 2
.next
	ld e, a
	ld d, 0
	add hl, de
	add hl, de
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ret

BoxSRAMPointerTable:
	dw sBox1 ; sBox7
	dw sBox2 ; sBox8
	dw sBox3 ; sBox9
	dw sBox4 ; sBox10
	dw sBox5 ; sBox11
	dw sBox6 ; sBox12

; Transaction-only box exchange. e = absolute target box (0..11).
; Uses the ordinary PC copy/checksum lifecycle without menus or an early save.
; Caller MUST complete party recovery and SaveGameData before player control.
RentalExchangeBox::
	ld a, e
	cp NUM_BOXES
	jr nc, .invalid
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	cp e
	jr z, .done
	push de
	call GetBoxSRAMLocation
	ld e, l
	ld d, h
	ld hl, wBoxDataStart
	call CopyBoxToOrFromSRAM
	pop de
	ld a, e
	set BIT_HAS_CHANGED_BOXES, a
	ld [wCurrentBoxNum], a
	call GetBoxSRAMLocation
	ld de, wBoxDataStart
	call CopyBoxToOrFromSRAM
.done
	scf
	ret
.invalid
	and a
	ret

ChangeBox::
	ld hl, WhenYouChangeBoxText
	call PrintText
	call YesNoChoice
	ldh a, [hCurrentMenuItem]
	and a
	ret nz ; return if No was chosen
	ld hl, wCurrentBoxNum
	bit BIT_HAS_CHANGED_BOXES, [hl] ; is it the first time player is changing the box?
	call z, EmptyAllSRAMBoxes ; if so, empty all boxes in SRAM
	call DisplayChangeBoxMenu
	call UpdateSprites
	ld hl, hUILayoutFlags
	set BIT_DOUBLE_SPACED_MENU, [hl]
	call HandleMenuInput
	ld hl, hUILayoutFlags
	res BIT_DOUBLE_SPACED_MENU, [hl]
	bit B_PAD_B, a
	ret nz
	call GetBoxSRAMLocation
	ld e, l
	ld d, h
	ld hl, wBoxDataStart
	call CopyBoxToOrFromSRAM ; copy old box from WRAM to SRAM
	ldh a, [hCurrentMenuItem]
	set BIT_HAS_CHANGED_BOXES, a
	ld [wCurrentBoxNum], a
	call GetBoxSRAMLocation
	ld de, wBoxDataStart
	call CopyBoxToOrFromSRAM ; copy new box from SRAM to WRAM
	ld hl, wCurMapTextPtr
	ld de, wChangeBoxSavedMapTextPointer
	ld a, [hli]
	ld [de], a
	inc de
	ld a, [hl]
	ld [de], a
	call RestoreMapTextPointer
	call SaveGameData
	ld hl, wChangeBoxSavedMapTextPointer
	call SetMapTextPointer
	ld a, SFX_SAVE
	call PlaySoundWaitForCurrent
	call WaitForSoundToFinish
	ret

WhenYouChangeBoxText:
	text_far _WhenYouChangeBoxText
	text_end

CopyBoxToOrFromSRAM:
; copy an entire box from hl to de with b as the SRAM bank
	push hl
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, b
	ld [rRAMB], a
	ld bc, wBoxDataEnd - wBoxDataStart
	call CopyData
	pop hl

; mark the source box as an empty box
	xor a
	ld [hli], a
	dec a
	ld [hl], a

	ld hl, sBox1 ; sBox7
	ld bc, sBank2AllBoxesChecksum - sBox1
	call CalcCheckSum
	ld [sBank2AllBoxesChecksum], a ; sBank3AllBoxesChecksum
	call CalcIndividualBoxCheckSums
	xor a
	ld [rBMODE], a
	ld [rRAMG], a
	ret

DisplayChangeBoxMenu:
	xor a
	ldh [hAutoBGTransferEnabled], a
	ld a, PAD_A | PAD_B
	ld [wMenuWatchedKeys], a
	ld a, 11
	ld [wMaxMenuItem], a
	ld a, 1
	ld [wTopMenuItemY], a
	ld a, 12
	ld [wTopMenuItemX], a
	xor a
	ld [wMenuWatchMovingOutOfBounds], a
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	hlcoord 0, 0
	ld b, 2
	ld c, 9
	call TextBoxBorder
	ld hl, ChooseABoxText
	call PrintText
	hlcoord 11, 0
	ld b, 12
	ld c, 7
	call TextBoxBorder
	ld hl, hUILayoutFlags
	set BIT_SINGLE_SPACED_LINES, [hl]
	ld de, BoxNames
	hlcoord 13, 1
	call PlaceString
	ld hl, hUILayoutFlags
	res BIT_SINGLE_SPACED_LINES, [hl]
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	cp 9
	jr c, .singleDigitBoxNum
	sub 9
	hlcoord 8, 2
	ld [hl], '1'
	add '0'
	jr .next
.singleDigitBoxNum
	add '1'
.next
	ldcoord_a 9, 2
	hlcoord 1, 2
	ld de, BoxNoText
	call PlaceString
	call GetMonCountsForAllBoxes
	hlcoord 18, 1
	ld de, wBoxMonCounts
	ld bc, SCREEN_WIDTH
	ld a, NUM_BOXES
.loop
	push af
	ld a, [de]
	and a ; is the box empty?
	jr z, .skipPlacingPokeball
	ld [hl], $78 ; place pokeball tile next to box name if box not empty
.skipPlacingPokeball
	add hl, bc
	inc de
	pop af
	dec a
	jr nz, .loop
	ld a, 1
	ldh [hAutoBGTransferEnabled], a
	ret

ChooseABoxText:
	text_far _ChooseABoxText
	text_end

BoxNames:
	db   "BOX 1"
	next "BOX 2"
	next "BOX 3"
	next "BOX 4"
	next "BOX 5"
	next "BOX 6"
	next "BOX 7"
	next "BOX 8"
	next "BOX 9"
	next "BOX10"
	next "BOX11"
	next "BOX12@"

BoxNoText:
	db "BOX No.@"

EmptyAllSRAMBoxes:
; marks all boxes in SRAM as empty (initialisation for the first time the
; player changes the box)
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK("Saved Boxes 1")
	ld [rRAMB], a
	call EmptySRAMBoxesInBank
	ld a, BANK("Saved Boxes 2")
	ld [rRAMB], a
	call EmptySRAMBoxesInBank
	xor a
	ld [rBMODE], a
	ld [rRAMG], a
	ret

EmptySRAMBoxesInBank:
; marks every box in the current SRAM bank as empty
	ld hl, sBox1 ; sBox7
	call EmptySRAMBox
	ld hl, sBox2 ; sBox8
	call EmptySRAMBox
	ld hl, sBox3 ; sBox9
	call EmptySRAMBox
	ld hl, sBox4 ; sBox10
	call EmptySRAMBox
	ld hl, sBox5 ; sBox11
	call EmptySRAMBox
	ld hl, sBox6 ; sBox12
	call EmptySRAMBox
	ld hl, sBox1 ; sBox7
	ld bc, sBank2AllBoxesChecksum - sBox1
	call CalcCheckSum
	ld [sBank2AllBoxesChecksum], a ; sBank3AllBoxesChecksum
	call CalcIndividualBoxCheckSums
	ret

EmptySRAMBox:
	xor a
	ld [hli], a
	dec a
	ld [hl], a
	ret

GetMonCountsForAllBoxes:
	ld hl, wBoxMonCounts
	push hl
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, BANK("Saved Boxes 1")
	ld [rRAMB], a
	call GetMonCountsForBoxesInBank
	ld a, BANK("Saved Boxes 2")
	ld [rRAMB], a
	call GetMonCountsForBoxesInBank
	xor a
	ld [rBMODE], a
	ld [rRAMG], a
	pop hl

; copy the count for the current box from WRAM
	ld a, [wCurrentBoxNum]
	and BOX_NUM_MASK
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [wBoxCount]
	ld [hl], a

	ret

GetMonCountsForBoxesInBank:
	ld a, [sBox1] ; sBox7
	ld [hli], a
	ld a, [sBox2] ; sBox8
	ld [hli], a
	ld a, [sBox3] ; sBox9
	ld [hli], a
	ld a, [sBox4] ; sBox10
	ld [hli], a
	ld a, [sBox5] ; sBox11
	ld [hli], a
	ld a, [sBox6] ; sBox12
	ld [hli], a
	ret

; check if we're trying to save over a different playthrough
; return result in zero flag
; z set: a valid save file was found, and saved PlayerID is different from wPlayerID
CheckPreviousSaveFile:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == BMODE_ADVANCED
	ld [rRAMB], a
	ld a, [sPlayerName]
	and a
	jr z, .next
	ld hl, sGameData
	ld bc, sGameDataEnd - sGameData
	call CalcCheckSum
	ld c, a
	ld a, [sMainDataCheckSum]
	cp c
	jr nz, .next ; return z set if save data is corrupted
	ld hl, sMainData + (wPlayerID - wMainDataStart) ; player ID
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld a, [wPlayerID]
	cp l
	jr nz, .next
	ld a, [wPlayerID + 1]
	cp h
.next
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

SaveHallOfFameTeams:
	ld a, [wNumHoFTeams]
	dec a
	cp HOF_TEAM_CAPACITY
	jr nc, .shiftHOFTeams
	ld hl, sHallOfFame
	ld bc, HOF_TEAM
	call AddNTimes
	ld e, l
	ld d, h
	ld hl, wHallOfFame
	ld bc, HOF_TEAM
	jr HallOfFame_Copy

.shiftHOFTeams
; if the space designated for HOF teams is full, then shift all HOF teams to the next slot, making space for the new HOF team
; this deletes the last HOF team though
	ld hl, sHallOfFame + HOF_TEAM
	ld de, sHallOfFame
	ld bc, HOF_TEAM * (HOF_TEAM_CAPACITY - 1)
	call HallOfFame_Copy
	ld hl, wHallOfFame
	ld de, sHallOfFame + HOF_TEAM * (HOF_TEAM_CAPACITY - 1)
	ld bc, HOF_TEAM
	jr HallOfFame_Copy

LoadHallOfFameTeams:
	ld hl, sHallOfFame
	ld bc, HOF_TEAM
	ld a, [wHoFTeamIndex]
	call AddNTimes
	ld de, wHallOfFame
	ld bc, HOF_TEAM
	; fallthrough

HallOfFame_Copy:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	ld [rRAMB], a
	call CopyData
	xor a
	ld [rBMODE], a
	ld [rRAMG], a
	ret

; Fill SRAM with $ff, erasing save data. Used by DoClearSaveDialogue
ClearAllSRAMBanks:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	xor a
	call .PadSRAM_FF
	ld a, 1
	call .PadSRAM_FF
	ld a, 2
	call .PadSRAM_FF
	ld a, 3
	call .PadSRAM_FF
	xor a
	ld [rBMODE], a
	ld [rRAMG], a
	ret

.PadSRAM_FF
	ld [rRAMB], a
	ld hl, STARTOF(SRAM)
	ld bc, SIZEOF(SRAM)
	ld a, $ff
	jp FillMemory
