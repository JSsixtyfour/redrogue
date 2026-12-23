; Mr. Fuji's THICK CLUB CUBONE has its own front pic. The mon is an ordinary
; CUBONE carrying BIT_SPECIAL_FORM, not a form record (Cubone's form bits decide
; what it evolves into), so nothing in GetMonHeader can tell it apart. Each
; screen that draws its front swaps the pic into the loaded header first.
;
; The next GetMonHeader restores the ordinary pic. Farcall-only.
SECTION "Thick Club Pic", ROMX ; pinned to $43 in layout.link

; The pics are in gfx/pics.asm ("Fuji Cubone Pic").
FujiCubonePicDim: INCBIN "gfx/pokemon/front/fujicubone.dim"

; The status screen's step before it draws the front.
; IN: de = wLoadedMon, its header loaded. CLOBBERS: all
StatusScreenPrepareFrontPic::
	ld hl, MON_CATCH_RATE
	add hl, de
	bit BIT_FUSION, [hl]
	jr z, ThickClubFrontPic
	farjp PreloadFusionSecondaryPic

; IN: wCurSpecies = the species to load, its form context published;
;     wLoadedMon = the evolving mon, before it evolves. CLOBBERS: all
EvolutionLoadPic::
	call GetMonHeader
	ld de, wLoadedMon
	call ThickClubFrontPic
	hlcoord 7, 2
	jp LoadFlippedFrontSpriteByMonIndex

; IN: de = the mon's struct, wMonHeader = the header to draw. The header's
; species is the one tested: an evolution also loads the new species.
; CLOBBERS: af, hl
ThickClubFrontPic::
	ld hl, MON_CATCH_RATE
	add hl, de
	bit BIT_SPECIAL_FORM, [hl]
	ret z
	bit BIT_FUSION, [hl]
	ret nz ; a fusion keeps its two species' own pics
	; fall through

; The SPECIAL FORMS page: every entry there is a special form.
; IN: wMonHeader = the header to draw. CLOBBERS: af, hl
ThickClubFrontPicForHeader::
	ld a, [wMonHIndex]
	cp CUBONE
	ret nz
	ld a, [FujiCubonePicDim]
	ld hl, wMonHSpriteDim
	ld [hli], a
	ASSERT wMonHFrontSprite == wMonHSpriteDim + 1
	ld a, LOW(FujiCubonePicFront)
	ld [hli], a
	ld a, HIGH(FujiCubonePicFront)
	ld [hli], a
	ASSERT wMonHBackSprite == wMonHFrontSprite + 2
	ld a, LOW(FujiCubonePicBack)
	ld [hli], a
	ld [hl], HIGH(FujiCubonePicBack)
	ld a, BANK(FujiCubonePicFront)
	ld [wMonHPicBank], a
	ret
