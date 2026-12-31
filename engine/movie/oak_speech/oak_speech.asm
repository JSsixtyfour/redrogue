PrepareOakSpeech:
	ld a, [wLetterPrintingDelayFlags]
	push af
	ld a, [wOptions]
	push af
	; wOptions2 is inside the fill below too; keep it for the same reason as
	; wOptions (a player may have set it on the OPTION screen before New Game).
	ld a, [wOptions2]
	push af
	ld a, [wOptions3] ; Ironman is chosen on the same screen; same reason
	and ~(1 << BIT_BAG_SORT_ALPHA) ; each new game starts in TYPE order
	push af
	; Retrieve BIT_DEBUG_MODE set in DebugMenu for StartNewGameDebug.
	; BUG: StartNewGame carries over BIT_ALWAYS_ON_BIKE from previous save files,
	; which causes CheckForceBikeOrSurf to not return.
	; To fix this in debug builds, reset BIT_ALWAYS_ON_BIKE here or in StartNewGame.
	; In non-debug builds, the instructions can be removed.
	ld a, [wStatusFlags6]
	push af
	ld hl, wPlayerName
	ld bc, wBoxDataEnd - wPlayerName
	xor a
	call FillMemory
	ld hl, wSpriteDataStart
	ld bc, wSpriteDataEnd - wSpriteDataStart
	xor a
	call FillMemory
	pop af
	ld [wStatusFlags6], a
	pop af
	ld [wOptions3], a
	pop af
	ld [wOptions2], a
	pop af
	ld [wOptions], a
	pop af
	ld [wLetterPrintingDelayFlags], a
	ld a, [wOptionsInitialized]
	and a
	call z, InitOptions
	; These debug names are used for StartNewGameDebug.
	; TestBattle uses the debug names from DebugMenu.
	; A variant of this process is performed in PrepareTitleScreen.
	ld hl, DebugNewGamePlayerName
	ld de, wPlayerName
	ld bc, NAME_LENGTH
	call CopyData
	ld hl, DebugNewGameRivalName
	ld de, wRivalName
	ASSERT NAME_LENGTH < $100
	ld c, NAME_LENGTH ; the preceding CopyData returned with bc = 0
	jp CopyData

OakSpeech:
	predef SingleCPUSpeed ; preserve ShinRed's timing-sensitive intro boundary
	ld a, SFX_STOP_ALL_MUSIC
	call PlaySound
	ld c, 0
	ld a, MUSIC_ROUTES2
	call PlayMusic
	call ClearScreen
	call LoadTextBoxTilePatterns
	call PrepareOakSpeech
	predef InitPlayerData2
	; Give starting items: 2 POTIONs and 1 FULL_HEAL, matching every later run's
	; start (RogueResetRunState, custom_functions/credit_popup.asm). The player
	; starts with no key items: Palm hands over LEFTOVERS, PP_TONIC and
	; KO_DEFIANCE at the end of the VR intro (GiveStarterKeyItems,
	; scripts/SilphCoVR.asm).
	ld a, POTION
	ld [wCurItem], a
	ld a, 2
	ld [wItemQuantity], a
	farcall GiveRecoveryItem
	ld a, FULL_HEAL
	ld [wCurItem], a
	ld a, 1
	ld [wItemQuantity], a
	farcall GiveRecoveryItem
	ld a, [wDefaultMap]
	ld [wDestinationMap], a
	call PrepareForSpecialWarp
	xor a
	ldh [hTileAnimations], a
	ld a, [wStatusFlags6]
	bit BIT_DEBUG_MODE, a
	jp nz, .skipSpeech
; Prof Palm, not Oak — same generic scientist pic/sprite he uses as the
; SILPH_CO_VR NPC.
	ld de, ScientistPic
	lb bc, BANK(ScientistPic), $00
	call IntroDisplayPicCenteredOrUpperRight
	call FadeInIntroPic
	ld hl, OakSpeechText1
	call PrintText
	call GBFadeOutToWhite
	call ClearScreen
	; Fusion sprite WIP — reverted to Porygon until the approach is finalized.
	; See SESSION_NOTES_fusion_sprite.md for status.
	ld a, PORYGON
	ld [wCurSpecies], a
	ld [wCurPartySpecies], a
	call GetMonHeader
	hlcoord 6, 4
	call LoadFlippedFrontSpriteByMonIndex
	call MovePicLeft
	ld hl, OakSpeechText2
	call PrintText
	call GBFadeOutToWhite
	call ClearScreen
; Pick the difficulty, then the player's trainer class before naming them, so
; every pic shown from here on (and the shrink animation below) is already the
; chosen character. The difficulty screen chains into ChoosePlayerCharacter
; itself, keeping this a single same-size farcall in nearly-full bank1.
	farcall ChooseDifficultyThenCharacter
	call GBFadeOutToWhite
	call ClearScreen
	farcall GetPlayerFrontPic ; -> de (farcall clobbers bc, so set it after)
	lb bc, BANK(RedPicFront), $00
	call IntroDisplayPicCenteredOrUpperRight
	call MovePicLeft
	ld hl, IntroducePlayerText
	call PrintText
	call ChoosePlayerName
	call GBFadeOutToWhite
	call ClearScreen
	ld de, Rival1Pic
	lb bc, BANK(Rival1Pic), $00
	call IntroDisplayPicCenteredOrUpperRight
	call FadeInIntroPic
	ld hl, IntroduceRivalText
	call PrintText
	call ChooseRivalName
.skipSpeech
	call GBFadeOutToWhite
	call ClearScreen
	farcall GetPlayerFrontPic ; -> de (farcall clobbers bc, so set it after)
	lb bc, BANK(RedPicFront), $00
	call IntroDisplayPicCenteredOrUpperRight
	call GBFadeInFromWhite
	ld a, [wStatusFlags3]
	and a ; ???
	jr nz, .next
	ld hl, OakSpeechText3
	call PrintText
.next
; [code sweep 2026-09-27] vanilla no-op bank save/restore commented out to
; reclaim ROM: PlaySound restores hLoadedROMBank itself (DetermineAudioFunction
; saves and restores it), so this rewrote the bank that was already mapped.
;	ldh a, [hLoadedROMBank]
;	push af
	ld a, SFX_SHRINK
	call PlaySound
;	pop af
; bug: switching ROM Bank should not happen outside of Home Bank
; This code does nothing, as PlaySound does all necessary Bank switch
; It looks like a leftover from an early development stage
;	ldh [hLoadedROMBank], a
;	ld [rROMB], a
	ld c, 4
	call DelayFrames
	farcall GetPlayerWalkSprite ; -> de (farcall clobbers bc, so set it after)
	ld hl, vSprites
	lb bc, BANK(RedSprite), $0C
	call CopyVideoData
	ld de, ShrinkPic1
	lb bc, BANK(ShrinkPic1), $00
	call IntroDisplayPicCenteredOrUpperRight
	ld c, 4
	call DelayFrames
	ld de, ShrinkPic2
	lb bc, BANK(ShrinkPic2), $00
	call IntroDisplayPicCenteredOrUpperRight
	call ResetPlayerSpriteData
; [code sweep 2026-09-27] same vanilla no-op as above, commented out. Under the
; Crystal engine the fade-out is requested through wMusicFade/wMusicFadeID (0 = stop).
;	ldh a, [hLoadedROMBank]
;	push af
	ld a, 10
	ld [wMusicFade], a
	xor a
	ld [wMusicFadeID], a
;	pop af
; bug: switching ROM Bank should not happen outside of Home Bank
;	ldh [hLoadedROMBank], a
;	ld [rROMB], a
	ld c, 20
	call DelayFrames
	hlcoord 6, 5
	ld b, 7
	ld c, 7
	call ClearScreenArea
	call LoadTextBoxTilePatterns
	ld a, 1
	ldh [hUpdateSpritesEnabled], a
	ld c, 50
	call DelayFrames
	call GBFadeOutToWhite
	; Leave the DMG palette registers at the identity map before handing off to
	; the overworld. The enhanced CGB palette build reads rBGP/rOBP0/rOBP1 as
	; shade maps, so an intro that ends whited out would make every enhanced
	; overworld colour resolve to white. LoadEnhancedOverworldPaletteCommand used
	; to force these same three values on every palette build to compensate,
	; which destroyed every legitimate white-out in the game; doing it once here
	; fixes the intro without breaking fades everywhere else.
	;
	; Safe to do while the screen is white: on CGB, writing these registers does
	; not touch palette RAM by itself. Nothing becomes visible until the next
	; palette build reads them, which is exactly when we want the colour back.
	; FadePal4 is in HOME, so this reads correctly from any bank.
	ld hl, FadePal4
	ld a, [hli]
	ldh [rBGP], a
	ld a, [hli]
	ldh [rOBP0], a
	ld a, [hl]
	ldh [rOBP1], a
	jp ClearScreen

OakSpeechText1:
	text_far _OakSpeechText1
	text_end

OakSpeechText2:
	text_far _OakSpeechText2A
	; BUG: The cry played does not match the sprite displayed.
	sound_cry_porygon
	text_far _OakSpeechText2B
	text_end

IntroducePlayerText:
	text_far _IntroducePlayerText
	text_end

IntroduceRivalText:
	text_far _IntroduceRivalText
	text_end

OakSpeechText3:
	text_far _OakSpeechText3
	text_end

FadeInIntroPic:
	ld hl, IntroFadePalettes
	ld b, 6
.next
	ld a, [hli]
	ldh [rBGP], a
	call UpdateGBCPal_BGP
	ld c, 10
	call DelayFrames
	dec b
	jr nz, .next
	ret

IntroFadePalettes:
	dc 1, 1, 1, 0
	dc 2, 2, 2, 0
	dc 3, 3, 3, 0
	dc 3, 3, 2, 0
	dc 3, 3, 1, 0
	dc 3, 2, 1, 0

MovePicLeft:
	ld a, 119
	ldh [rWX], a
	call DelayFrame

	ld a, %11100100
	ldh [rBGP], a
	call UpdateGBCPal_BGP
.next
	call DelayFrame
	ldh a, [rWX]
	sub 8
	cp $FF
	ret z
	ldh [rWX], a
	jr .next

DisplayPicCenteredOrUpperRight:
	call GetPredefRegisters
IntroDisplayPicCenteredOrUpperRight:
; b = bank
; de = address of compressed pic
; c: 0 = centred, non-zero = upper-right
	push bc
	ld a, b
	call UncompressSpriteFromDE
	ld hl, sSpriteBuffer1
	ld de, sSpriteBuffer0
	ld bc, 2 * SPRITEBUFFERSIZE
	call CopyData
	ld de, vFrontPic
	call InterlaceMergeSpriteBuffers
	pop bc
	ld a, c
	and a
	hlcoord 15, 1
	jr nz, .next
	hlcoord 6, 4
.next
	xor a
	ld [rRAMG], a ; portrait copy finished, tilemap uses only the VRAM tile IDs
.sramClosed
	ldh [hStartTileID], a
	predef_jump CopyUncompressedPicToTilemap
