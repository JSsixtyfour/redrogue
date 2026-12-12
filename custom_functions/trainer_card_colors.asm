; custom_functions/trainer_card_colors.asm
;
; Trainer-card badge colours, per SLOT rather than per badge bit.
;
; The card's colours used to be fixed per screen position: ShinRed's CGB
; attribute map (BGMapAttributes_TrainerCard) and vanilla's SGB ATTR_BLK packet
; both paint each slot in the colour of the Kanto badge that vanilla drew there.
; That breaks twice in this tree:
;   * Unearned slots show a leader face, the "?" or a revealed leader, and those
;     took the slot's badge colours (playtest report, 2026-12-12). ShinRed fixed
;     this with a post-pass (HandleBadgeFaceAttributes) that was not ported.
;   * Slots fill in DEFEAT order with any of 17 leaders (trainer_card_slots.asm),
;     so a slot's position says nothing about which badge it holds.
; So the colours now come from the block drawn in each slot: CardBlockPalettes
; below, indexed like CardLeaderClasses and the art sheet. Unearned slots use
; CARD_BLOCK_UNKNOWN's entry, the card's own palette 0.
;
; CGB has eight BG palettes but the card's fade path only manages 0-3 (the
; PAL_SET: MEWMON, BADGE, REDMON, YELLOWMON) and writes 4-7 white on every BGP
; update. The Johto colours that no card palette matches go in 4-7, loaded by
; RogueCardPalNormal after the card's own GBPalNormal. GBPalWhiteOut on exit
; whites them again with no help from here.
;
; Johto colours are pokecrystal's: its trainer card paints each Johto leader's
; slot with that leader's trainer palette (data/trainers/palettes.asm, the
; middle two colours of gfx/trainers/<leader>.png). Whitney uses REDMON, a near
; match. Four spare palettes for seven other colours, so two merges:
;   * Clair shares Falkner's blue, as she does on Crystal's own card.
;   * Chuck, Pryce and Jasmine share one brown (mains 12,8,8 / 12,9,8 / 16,9,11).
; Falkner cannot use BADGE: on CGB that is ShinRed's teal for Cascade and Earth
; (data/gfx/cgb_palettes.asm), not the SGB table's blue.
;
; SGB has only the four PAL_SET palettes, so palettes 4-7 map to the nearest of
; them (CardSGBPalForCGBPal).
;
; BANK-INDEPENDENT. Every entry point is reached by farcall; the one call into
; SECTION "rogue" goes through RogueCardBlockForSlotFar.

DEF CARD_PAL_BUGSY   EQU 4
DEF CARD_PAL_MORTY   EQU 5
DEF CARD_PAL_BROWN   EQU 6 ; Chuck, Pryce and Jasmine
DEF CARD_PAL_BLUE    EQU 7 ; Falkner and Clair

; Badge-box cells, from DrawBadges: slot i's 2x2 face/badge sits at
; column 3 + 4 * (i % 4), row 12 for slots 0-3 and row 15 for slots 4-7.
DEF CARD_SLOT_COL0     EQU 3
DEF CARD_SLOT_ROW_TOP  EQU 12
DEF CARD_SLOT_ROW_LOW  EQU 15
; The badge box interior, rows 11-16 and columns 2-17. Cleared to palette 0
; first because ShinRed's map also paints a few cells around the Rainbow slot
; (the Rainbow Badge's SGB stripes), and the revealed leader's name sits there.
DEF CARD_BOX_COL       EQU 2
DEF CARD_BOX_ROW       EQU 11
DEF CARD_BOX_WIDTH     EQU 16
DEF CARD_BOX_HEIGHT    EQU 6

; The SGB packet keeps vanilla's 10 data sets: the most a card can need is one
; set per uniform slot plus three for the Rainbow Badge's cells (its top-left is
; palette 0), so 7 + 3.
DEF CARD_SGB_BLK_SETS  EQU 10

; Palette of each badge cell: top-left, top-right, bottom-left, bottom-right.
; Kanto rows are the palettes BGMapAttributes_TrainerCard gave each badge's home
; slot. Order is the card BLOCK order (CardLeaderClasses).
CardBlockPalettes:
	db 0, 0, 0, 0                                     ;  0 BROCK    Boulder
	db 1, 1, 1, 1                                     ;  1 MISTY    Cascade
	db 3, 3, 3, 3                                     ;  2 LT_SURGE Thunder
	db 0, 2, 1, 3                                     ;  3 ERIKA    Rainbow
	db 2, 2, 2, 2                                     ;  4 KOGA     Soul
	db 3, 3, 3, 3                                     ;  5 SABRINA  Marsh
	db 2, 2, 2, 2                                     ;  6 BLAINE   Volcano
	db 1, 1, 1, 1                                     ;  7 GIOVANNI Earth
	db CARD_PAL_BLUE, CARD_PAL_BLUE, CARD_PAL_BLUE, CARD_PAL_BLUE ;  8 FALKNER Zephyr
	db CARD_PAL_BUGSY, CARD_PAL_BUGSY, CARD_PAL_BUGSY, CARD_PAL_BUGSY ;  9 BUGSY Hive
	db 2, 2, 2, 2                                     ; 10 WHITNEY  Plain (REDMON)
	db CARD_PAL_MORTY, CARD_PAL_MORTY, CARD_PAL_MORTY, CARD_PAL_MORTY ; 11 MORTY Fog
	db CARD_PAL_BROWN, CARD_PAL_BROWN, CARD_PAL_BROWN, CARD_PAL_BROWN ; 12 CHUCK Storm
	db CARD_PAL_BROWN, CARD_PAL_BROWN, CARD_PAL_BROWN, CARD_PAL_BROWN ; 13 JASMINE Mineral
	db CARD_PAL_BROWN, CARD_PAL_BROWN, CARD_PAL_BROWN, CARD_PAL_BROWN ; 14 PRYCE Glacier
	db CARD_PAL_BLUE, CARD_PAL_BLUE, CARD_PAL_BLUE, CARD_PAL_BLUE ; 15 CLAIR Rising
	db 2, 2, 2, 2                                     ; 16 JANINE   Soul, Koga's
	db 0, 0, 0, 0                                     ; 17 CARD_BLOCK_UNKNOWN, every unearned slot
CardBlockPalettesEnd:
ASSERT CardBlockPalettesEnd - CardBlockPalettes == NUM_CARD_BLOCKS * 4, \
       "CardBlockPalettes needs one row per card block, CARD_BLOCK_UNKNOWN included"

; BG palettes 4-7. White and black are the CGB card palettes' own
; (data/gfx/cgb_palettes.asm), the middle two are pokecrystal's leader colours.
CardExtraPalettes:
	RGB 31,31,31, 26,18,15, 13,21,06, 03,03,03 ; 4 Bugsy
	RGB 31,31,31, 29,17,12, 12,07,22, 03,03,03 ; 5 Morty
	RGB 31,31,31, 25,16,12, 12,08,08, 03,03,03 ; 6 Chuck (Pryce, Jasmine)
	RGB 31,31,31, 27,17,14, 07,05,31, 03,03,03 ; 7 Falkner (Clair)
CardExtraPalettesEnd:
ASSERT CardExtraPalettesEnd - CardExtraPalettes == 4 * PAL_SIZE

; SGB palette for each CGB palette above: 0-3 are the same PAL_SET palettes on
; both; 4-7 take the nearest main colour on the SGB table (green -> YELLOWMON,
; purple and blue -> BADGE, which is blue there; brown -> MEWMON).
CardSGBPalForCGBPal:
	db 0, 1, 2, 3, 3, 1, 0, 1

; ============================================================
; RogueCardEarnedSlotMask
; OUTPUT: e = bitmask of earned card slots, bit i = slot i
;
; Moved here from trainer_card_slots.asm unchanged; it reads only WRAM.
; Returned in e because DrawBadges reaches this by farcall, and Bankswitch
; destroys a/b/c/h/l on both sides (project_farcall_bc_clobber_bug_class).
;
; DrawBadges used to read wObtainedBadges here, which worked only while badge
; bit i and slot i were the same thing. Badges are earned in scattered bit order
; in this tree (_PickNextGym picks a random unset bit), so with slots in defeat
; order the two have nothing to do with each other: after two wins the bitfield
; might be %00100010 while slots 0 and 1 are the filled ones.
RogueCardEarnedSlotMask::
	ld a, [wBadgeSlotOrder]
	and a
	jr z, .legacy
	ld hl, wBadgeSlotOrder + NUM_BADGES - 1
	ld c, NUM_BADGES
	ld e, 0
.loop
	ld a, [hld]                ; walk backwards so slot 0 ends up in bit 0
	and a
	jr z, .empty
	scf
	jr .shiftIn
.empty
	and a                      ; clear carry
.shiftIn
	rl e
	dec c
	jr nz, .loop
	ret

.legacy
	; Nothing recorded. Only reachable if DrawBadges runs without a sync having
	; happened; fall back to vanilla's bit-is-slot behaviour.
	ld a, [wObtainedBadges]
	ld e, a
	ret

; ============================================================
; CardSlotPalettes
; INPUT:  c = card slot (0-7)
; OUTPUT: hl = that slot's 4-byte row of CardBlockPalettes
; Preserves c. Clobbers a, b, de.
;
; An earned slot uses its leader's block. Anything else, the revealed leader
; included, uses CARD_BLOCK_UNKNOWN: the face half is drawn there, and faces
; belong to the card's palette.
CardSlotPalettes:
	push bc
	call RogueCardEarnedSlotMask ; e = mask
	pop bc
	ld a, c
	inc a
.findBit                         ; c + 1 rotations leave bit c in carry
	rr e
	dec a                        ; dec leaves carry alone
	jr nz, .findBit
	ld a, CARD_BLOCK_UNKNOWN
	jr nc, .gotBlock
	push bc
	ld e, c
	farcall RogueCardBlockForSlotFar ; e = block; Bankswitch keeps de
	pop bc
	ld a, e
.gotBlock
	ld l, a
	ld h, 0
	add hl, hl
	add hl, hl
	ld de, CardBlockPalettes
	add hl, de
	ret

; INPUT:  c = card slot (0-7)
; OUTPUT: d = column, e = row of the slot's top-left cell. Clobbers a.
CardSlotCell:
	ld a, c
	and 3
	add a
	add a
	add CARD_SLOT_COL0
	ld d, a
	ld e, CARD_SLOT_ROW_TOP
	ld a, c
	cp 4
	ret c
	ld e, CARD_SLOT_ROW_LOW
	ret

; ============================================================
; RogueCardApplyBadgeAttributes
; CGB only. Rewrites the badge box's attributes after LoadBGMapAttributes has
; loaded ShinRed's trainer-card map: palette 0 for the whole box, then each
; slot's four cells from CardSlotPalettes. Both BG maps, like the loader.
;
; Runs with the LCD on (the card is still whited out), so each write waits for
; a mode that allows VRAM access, with interrupts off while rVBK is 1: VBlank's
; tile-map copy assumes bank 0.
RogueCardApplyBadgeAttributes::
	ld hl, vBGMap0 + CARD_BOX_ROW * TILEMAP_WIDTH + CARD_BOX_COL
	ld b, CARD_BOX_HEIGHT
.row
	ld c, CARD_BOX_WIDTH
.col
	xor a
	call CardPutAttribute
	inc hl
	dec c
	jr nz, .col
	ld de, TILEMAP_WIDTH - CARD_BOX_WIDTH
	add hl, de
	dec b
	jr nz, .row

	ld c, 0
.slot
	call CardSlotPalettes        ; hl = the slot's 4 palettes
	push hl
	call CardSlotCell            ; d = column, e = row
	ld l, e
	ld h, 0
	REPT 5                       ; * TILEMAP_WIDTH (32)
	add hl, hl
	ENDR
	ld a, d
	ld de, vBGMap0
	add l                        ; column; a row starts 32-aligned, so no carry
	ld l, a
	add hl, de
	pop de                       ; de = the slot's palettes
	ld a, [de]                   ; top-left
	inc de
	call CardPutAttribute
	inc hl
	ld a, [de]                   ; top-right
	inc de
	call CardPutAttribute
	push de
	ld de, TILEMAP_WIDTH - 1
	add hl, de
	pop de
	ld a, [de]                   ; bottom-left
	inc de
	call CardPutAttribute
	inc hl
	ld a, [de]                   ; bottom-right
	call CardPutAttribute
	inc c
	ld a, c
	cp NUM_BADGES
	jr c, .slot
	ret

; a = attribute byte, hl = cell address in vBGMap0. Writes it to that cell in
; both BG maps' attribute bank. Preserves everything but a and flags.
CardPutAttribute:
	push bc
	ld b, a
	di
	ld a, 1
	ldh [rVBK], a
.wait0
	ldh a, [rSTAT]
	and %10                      ; modes 2 and 3; VRAM is free in 0 and 1
	jr nz, .wait0
	ld [hl], b
	set 2, h                     ; vBGMap0 + $400 = vBGMap1
.wait1
	ldh a, [rSTAT]
	and %10
	jr nz, .wait1
	ld [hl], b
	res 2, h
	xor a
	ldh [rVBK], a
	ei
	pop bc
	ret

; ============================================================
; RogueCardPalNormal
; The card's "show it" step: StartMenu_TrainerInfo's former inline
; Delay3 (non-SGB) + GBPalNormal, then on CGB the extra badge palettes 4-7.
; They have to come after GBPalNormal, which writes 4-7 white.
;
; The colours go through GBCGamma like every faded palette does (it returns
; them unchanged unless Enhanced Colors and its gamma option are on), staged in
; wTrainerCardBlkPacket: SendSGBPackets has already consumed that packet.
RogueCardPalNormal::
	ld a, [wOnSGB]
	and a
	call z, Delay3
	call GBPalNormal
	ldh a, [hGBC]
	and a
	ret z
	ld hl, CardExtraPalettes
	ld de, wTrainerCardBlkPacket
	ld bc, CardExtraPalettesEnd - CardExtraPalettes
	call CopyData
	ld hl, wTrainerCardBlkPacket
	ld b, 4 * PAL_COLORS
.gamma
	ld a, [hli]
	ld e, a
	ld a, [hld]
	ld d, a
	push hl
	push bc
	predef GBCGamma              ; de = the colour, corrected
	pop bc
	pop hl
	ld [hl], e
	inc hl
	ld [hl], d
	inc hl
	dec b
	jr nz, .gamma
	; Upload at the start of a fresh VBlank, as debug_ball_colors.asm does:
	; palette RAM is closed during mode 3, and 32 bytes fit in one VBlank.
	di
.visible
	ldh a, [rLY]
	cp LY_VBLANK
	jr nc, .visible
.vblank
	ldh a, [rLY]
	cp LY_VBLANK
	jr c, .vblank
	ld a, BGPI_AUTOINC | (CARD_PAL_BUGSY * PAL_SIZE)
	ldh [rBGPI], a
	ld hl, wTrainerCardBlkPacket
	ld b, 4 * PAL_SIZE
.copy
	ld a, [hli]
	ldh [rBGPD], a
	dec b
	jr nz, .copy
	ei
	ret

; ============================================================
; RogueBuildCardBlkPacket
; SGB side: builds the card's ATTR_BLK packet in wTrainerCardBlkPacket, one data
; set per uniform slot and one per non-zero cell of a mixed one (Rainbow). Unused
; sets stay zeroed, which the SGB ignores, exactly as vanilla zeroed the sets of
; unearned badges. Also runs on CGB, where the packet is only the key that
; LoadCGBScreenAttributesForBlkPacket looks up.
DEF CARD_SGB_PACKET_END EQUS "wTrainerCardBlkPacket + 2 + CARD_SGB_BLK_SETS * 6"

RogueBuildCardBlkPacket::
	ld hl, wTrainerCardBlkPacket
	ld bc, $40
	xor a
	call FillMemory
	ld hl, wTrainerCardBlkPacket
	ld a, ($4 << 3) + ((CARD_SGB_BLK_SETS * 6) / 16 + 1) ; ATTR_BLK CARD_SGB_BLK_SETS
	ld [hli], a
	ld [hl], CARD_SGB_BLK_SETS
	ld bc, wTrainerCardBlkPacket + 2 ; bc = packet cursor
	xor a
.slot                            ; a = slot
	push af
	push bc
	ld c, a
	call CardSlotPalettes        ; hl = the slot's 4 palettes
	call CardSlotCell            ; d = column, e = row
	pop bc
	push hl
	ld a, [hli]
	cp [hl]
	jr nz, .mixed
	inc hl
	cp [hl]
	jr nz, .mixed
	inc hl
	cp [hl]
	jr nz, .mixed
	pop hl
	and a                        ; palette 0 is the card's base: nothing to add
	call nz, CardPutSGBSet2x2
	jr .next

.mixed
	; One 1x1 set per non-zero cell.
	pop hl
	ld a, [hli]                  ; top-left
	and a
	call nz, CardPutSGBSet1x1
	inc d
	ld a, [hli]                  ; top-right
	and a
	call nz, CardPutSGBSet1x1
	dec d
	inc e
	ld a, [hli]                  ; bottom-left
	and a
	call nz, CardPutSGBSet1x1
	inc d
	ld a, [hl]                   ; bottom-right
	and a
	call nz, CardPutSGBSet1x1
.next
	pop af
	inc a
	cp NUM_BADGES
	jr c, .slot
	ret

; a = CGB palette, bc = packet cursor, d = x1, e = y1. Writes one data set and
; advances bc by 6, or writes nothing once the packet is full. Preserves de, hl.
CardPutSGBSet1x1:
	push hl
	ld l, 0
	jr CardPutSGBSet
CardPutSGBSet2x2:
	push hl
	ld l, 1
CardPutSGBSet:                   ; l = extent - 1; the entry pushed hl
	push de
	ld h, a                      ; h = CGB palette
	ld a, c
	sub LOW(CARD_SGB_PACKET_END)
	ld a, b
	sbc HIGH(CARD_SGB_PACKET_END)
	jr nc, .done                 ; full: never write past the packet
	push hl
	ld e, h
	ld d, 0
	ld hl, CardSGBPalForCGBPal
	add hl, de
	ld a, [hl]
	pop hl                       ; l = extent - 1 again
	ld e, a
	add a
	add a
	or e
	ld e, a                      ; same palette inside and on the border
	ld a, %010                   ; vanilla's control byte for these sets
	ld [bc], a
	inc bc
	ld a, e
	ld [bc], a
	inc bc
	pop de
	push de
	ld a, d
	ld [bc], a                   ; x1
	inc bc
	ld a, e
	ld [bc], a                   ; y1
	inc bc
	ld a, d
	add l
	ld [bc], a                   ; x2
	inc bc
	ld a, e
	add l
	ld [bc], a                   ; y2
	inc bc
.done
	pop de
	pop hl
	ret
