; custom_functions/room_pc.asm
;
; The SilphCoDorm room PC: KEY ITEMS / FURNITURE / DECORATIONS / RECORDS
; / CHALLENGES / (TOGGLES) / LOG OFF. Modelled on engine/menus/players_pc.asm's structure (TextBoxBorder
; + PlaceString + HandleMenuInput cursor struct) and PlayerPCCartridgeSwap's
; farcall-out/return-to-menu template for each option. FURNITURE/DECORATIONS
; option lists reuse RoomDrawPickList (a small single-spaced list renderer;
; the shared bag/vendor list system is item-id-based and doesn't fit a
; non-item option space without fabricating fake item entries).
;
; On log off, RoomStampBlocks + RoomPatchSprites re-apply the (possibly
; changed) state; the actual redraw is left to CloseTextDisplay, which always
; runs InitMapSprites + LoadCurrentMapView afterwards. See the comment at
; .logOff for why no explicit ReloadMapData is needed. Refresh is
; unconditional rather than dirty-flag-gated because WRAM0 has 0 free bytes
; for a flag and it costs nothing at once-per-visit.

SECTION "Room PC", ROMX

DEF ROOM_PC_KEY_ITEMS   EQU 0
DEF ROOM_PC_FURNITURE   EQU 1
DEF ROOM_PC_DECORATIONS EQU 2
DEF ROOM_PC_RECORDS     EQU 3
DEF ROOM_PC_CHALLENGES  EQU 4  ; Dorm PC run challenges (RunChallengesMenu)
DEF ROOM_PC_TOGGLES     EQU 5  ; only when wBuffer + 7 says TOGGLES is present;
                               ; without it LOG OFF takes this index

; ============================================================
; RoomPC — entry point, farcalled from SilphCoDorm's PC bg_event text_asm.
; ============================================================
RoomPC::
	call SaveScreenTilesToBuffer2
	xor a
.menu
	push af                      ; the cursor's row: 0, or the submenu just left
	; Re-assert on every pass, not once on entry: PlayerPC (KEY ITEMS) clears
	; BIT_NO_TEXT_DELAY on exit, and the descriptions then typed out letter by
	; letter for the rest of the visit.
	ld hl, wStatusFlags5
	set BIT_NO_TEXT_DELAY, [hl]
	call LoadScreenTilesFromBuffer2
	; 2-row-spaced entries: BIT_DOUBLE_SPACED_MENU must be CLEAR (its sense is
	; inverted from its name - see RoomDrawPickList). A prior visit to a
	; single-spaced picker sets it, so it can't be assumed clear on re-entry.
	ldh a, [hUILayoutFlags]
	res BIT_DOUBLE_SPACED_MENU, a
	ldh [hUILayoutFlags], a
	; RECORDS and CHALLENGES always exist. TOGGLES is gated by the persistent
	; expansion events or EVERYTHING. wBuffer + 7 is 1 while present (RoomDrawPickList
	; uses only wBuffer + 0..6).
	xor a
	ld [wBuffer + 7], a          ; TOGGLES absent
	ld c, ROOM_PC_TOGGLES        ; LOG OFF's index without it
	push bc
	farcall RogueEverythingActive
	pop bc
	jr z, .togglesAvailable
	CheckEvent EVENT_JOHTO_ACTIVATED
	jr nz, .togglesAvailable
	CheckEventReuseA EVENT_KANTO_TIMEWARP_ACTIVATED
	jr z, .gotMenuGates
.togglesAvailable
	ld a, 1
	ld [wBuffer + 7], a
	inc c
.gotMenuGates
	ld a, c                      ; wMaxMenuItem is the LOG OFF index
	ld [wMaxMenuItem], a
	; Seven rows no longer fit above the description box at two rows each, so
	; that case draws one row each (wBuffer + 9 = 1); six or fewer keep the
	; two-row spacing.
	ld b, c
	inc b                        ; interior height of a single-spaced box
	ld a, c
	cp ROOM_PC_TOGGLES + 1
	ld a, 1
	jr nc, .gotSpacing
	ld a, c
	add a
	add 2
	ld b, a                      ; interior height of a double-spaced box
	xor a
.gotSpacing
	ld [wBuffer + 9], a
	hlcoord 0, 0
	ld c, 12
	call TextBoxBorder
	call UpdateSprites
	xor a
	ld [wBuffer + 8], a          ; row being labelled
.labelLoop
	ld a, [wBuffer + 8]
	cp ROOM_PC_TOGGLES
	jr c, .gotLabel              ; the first five rows are fixed
	ld b, a
	ld a, [wMaxMenuItem]
	cp b
	ld a, 6                      ; LOG OFF, on the last row
	jr z, .gotLabel
	dec a                        ; TOGGLES, the row before it
.gotLabel
	add a
	ld c, a
	ld b, 0
	ld hl, .LabelTable
	add hl, bc
	ld a, [hli]
	ld d, [hl]
	ld e, a
	ld a, [wBuffer + 8]
	ld b, a
	ld a, [wBuffer + 9]
	and a
	ld a, b
	jr nz, .singleRow
	add a
	add 2                        ; screen row 2 + 2 * row
	jr .gotRow
.singleRow
	inc a                        ; screen row 1 + row
.gotRow
	hlcoord 2, 0
	ld bc, SCREEN_WIDTH
	call AddNTimes
	call PlaceString
	ld a, [wBuffer + 8]
	inc a
	ld [wBuffer + 8], a
	ld b, a
	ld a, [wMaxMenuItem]
	cp b
	jr nc, .labelLoop
.inputSetup
	pop af
	ldh [hCurrentMenuItem], a
	ld hl, wTopMenuItemY
	ld a, [wBuffer + 9]
	ld b, a
	ld a, 2
	sub b                        ; first row: 2 double-spaced, 1 single-spaced
	ld [hli], a                  ; wTopMenuItemY
	ld a, 1
	ld [hli], a                  ; wTopMenuItemX
	inc hl                       ; skip wTileBehindCursor
	ld a, [wMaxMenuItem]
	ld [hli], a                  ; wMaxMenuItem (re-store, already set above)
	ld a, PAD_A | PAD_B
	ld [hli], a                  ; wMenuWatchedKeys
	xor a
	ld [hl], a                   ; wMenuWatchMovingOutOfBounds
	ld hl, wListScrollOffset
	ld [hli], a
	ld [hl], a
	; A single-spaced menu needs the 1-row cursor stride (the bit's sense is
	; inverted from its name).
	ld a, [wBuffer + 9]
	and a
	jr z, .doubleSpaced
	ldh a, [hUILayoutFlags]
	set BIT_DOUBLE_SPACED_MENU, a
	ldh [hUILayoutFlags], a
.doubleSpaced
	; Descriptions in the text box, through the same PrintBagInfoText cursor
	; hook the option lists use: the table with or without the TOGGLES row.
	ld a, [wBuffer + 7]
	add a
	ld c, a
	ld b, 0
	ld hl, RoomPCDescTablePointers
	add hl, bc
	ld a, [hli]
	ld h, [hl]
	ld l, a
.descTableSet
	ld a, 2
	call RoomSetPickListOpts
	ld hl, wBagPocketsFlags
	set BIT_ROOM_DESC_BOX, [hl]
	call RoomPrintDescription
	call HandleMenuInput
	ld hl, wBagPocketsFlags
	res BIT_ROOM_DESC_BOX, [hl] ; leaves a alone - it still holds the keys pressed
	call PlaceUnfilledArrowMenuCursor
	bit B_PAD_B, a
	jr nz, .logOff
	ldh a, [hCurrentMenuItem]
	push af                      ; the row to come back to
	cp ROOM_PC_KEY_ITEMS
	jr nz, .notKeyItems
	ld hl, wMiscFlags
	set BIT_USING_GENERIC_PC, [hl]
	farcall PlayerPC
	ld hl, wMiscFlags            ; farcall returns PlayerPC's hl (wStatusFlags5)
	res BIT_USING_GENERIC_PC, [hl]
	jr .back
.notKeyItems
	cp ROOM_PC_FURNITURE
	jr nz, .notFurniture
	call RoomFurnitureMenu
	jr .back
.notFurniture
	cp ROOM_PC_DECORATIONS
	jr nz, .notDecorations
	call RoomDecorationsMenu
	jr .back
.notDecorations
	cp ROOM_PC_RECORDS           ; a still holds the selected row
	jr nz, .notRecords
	rfarcall RoomRecordsMenu
	; The submenu restores map graphics after using the Hall of Fame viewer.
	jr .back
.notRecords
	cp ROOM_PC_CHALLENGES
	jr nz, .notChallenges
	farcall RunChallengesMenu
	jr .back
.notChallenges
	ld c, a
	ld a, [wBuffer + 7]
	and a
	jr z, .logOffRow             ; no TOGGLES row: this is LOG OFF
	ld a, c
	cp ROOM_PC_TOGGLES
	jr nz, .logOffRow
	call RogueGroupToggleMenu
.back
	pop af
	jp .menu
.logOffRow
	pop af
.logOff
	; The top menu is single-spaced while TOGGLES is present (BIT_DOUBLE_SPACED_MENU
	; set, inverted name). Every vanilla menu assumes it clear: left set, the
	; START menu's cursor stepped one row and stopped between items.
	ldh a, [hUILayoutFlags]
	res BIT_DOUBLE_SPACED_MENU, a
	ldh [hUILayoutFlags], a
	; Erase the menu box back to the plain text-box screen, and give the
	; VBlank transfer its full three frames to land. AutoBgMapTransfer moves
	; only one third of wTileMap per frame, so doing anything else here before
	; Delay3 leaves the box half-erased on screen.
	call LoadScreenTilesFromBuffer2
	call Delay3
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	; Re-apply room state so the changes are visible on the way out.
	; Unconditional rather than dirty-flag-gated: WRAM0 has 0 free bytes, and
	; this runs once per PC visit, so the cost is irrelevant.
	farcall RoomStampBlocks
	farcall RoomPatchSprites
	; Take the window off-screen before anything below rewrites wTileMap, for
	; the same one-third-per-frame reason as above.
	ld a, SCREEN_HEIGHT_PX
	ldh [hWY], a
	call DelayFrame
	; CloseTextDisplay's own InitMapSprites is NOT sufficient here, which is
	; what made freshly-placed decorations render black or as the previous
	; occupant. It runs with BIT_FONT_LOADED still set, and in that mode
	; LoadMapSpriteTilePatterns takes .skipFirstLoad and reloads only the
	; UPPER half of each sprite's VRAM slot (the walking frames) - the text
	; engine only clobbers that half, so restoring it is all vanilla needs.
	; Decorations are STAY sprites drawn purely from the still frames in the
	; LOWER half, which therefore kept whatever PICTUREID occupied the slot at
	; map load. Worse for the 4-tile stills (POKEDEX / OLD AMBER): those take
	; .skipSecondLoad as well, so nothing at all is loaded for them.
	; ReloadMapSpriteTilePatterns clears BIT_FONT_LOADED and reloads both
	; halves with the LCD off, i.e. exactly the load the map-entry path does -
	; which is why re-entering the room always looked correct.
	call ReloadMapSpriteTilePatterns
	; The blocks need RedrawMapView, not LoadCurrentMapView. LoadCurrentMapView
	; only refills wTileMap, which the VBlank transfer sends to vBGMap1 - the
	; WINDOW. The overworld the player sees once the window is hidden is
	; vBGMap0, and nothing writes that except RedrawRowOrColumn (while walking)
	; and RedrawMapView. That is why stamped furniture used to block movement
	; immediately (collision reads wTileMap) yet stay invisible until the
	; player scrolled the map, and why opening any text box appeared to fix it
	; (the window comes back up showing the correct wTileMap).
	farcall RedrawMapView
	rfarjp DormSettleDolls       ; places the dolls on the new furniture, then UpdateSprites

.KeyItemsString:
	db "KEY ITEMS@"
.FurnitureString:
	db "FURNITURE@"
.DecorationsString:
	db "DECORATIONS@"
.HallOfFameString:
	db "RECORDS@"
.ChallengesString:
	db "CHALLENGES@"
.TogglesString:
	db "TOGGLES@"
.LogOffString:
	db "LOG OFF@"
.LabelTable:
	dw .KeyItemsString, .FurnitureString, .DecorationsString, .HallOfFameString, \
	   .ChallengesString, .TogglesString, .LogOffString

; ============================================================
; RoomFurnitureMenu — TOP / MIDDLE / PC / BOTTOM category select, then an
; option picker per category. Writes sRoomFurniture directly. A picker's choice
; and its B both come back to the category list; only B here leaves it.
; ============================================================
; Menu order is top-of-room downward: PC, TOP, MIDDLE, BOTTOM. The dispatch
; chain below tests by constant, not by position, so only these values and the
; PlaceString order need to agree.
DEF ROOM_FURN_PC     EQU 0
DEF ROOM_FURN_TOP    EQU 1
DEF ROOM_FURN_MIDDLE EQU 2
DEF ROOM_FURN_BOTTOM EQU 3

RoomFurnitureMenu:
	xor a
.menu
	push af                      ; the cursor's row
	lb bc, 10, 10
	call RoomOpenMenuBox
	hlcoord 2, 2
	ld de, .PcString
	call PlaceString
	hlcoord 2, 4
	ld de, .TopString
	call PlaceString
	hlcoord 2, 6
	ld de, .MiddleString
	call PlaceString
	hlcoord 2, 8
	ld de, .BottomString
	call PlaceString
	pop af
	ld c, 3
	call RoomRunMenu
	ret nz                       ; B: back to the PC's own menu
	push af
	call .open
	pop af
	jr .menu
.open
	cp ROOM_FURN_TOP
	jr nz, .notTop
	lb bc, 10, 16                     ; wide enough for "MONSTER POSTER" (14 chars from col 2)
	call RoomOpenBox
	ld hl, RoomTopDescTable
	ld a, 1                      ; 10 entries: row 2 would run into the box's bottom border
	call RoomSetPickListOpts
	ld bc, RoomVendorTopIds      ; show only owned pieces
	call RoomSetPickListFilter
	ld hl, RoomTopNameTable
	ld b, 10
	call RoomDrawPickList
	ret c
	jp RoomWriteFurnitureTop
.notTop
	cp ROOM_FURN_MIDDLE
	jr nz, .notMiddle
	lb bc, 7, 14
	call RoomOpenBox
	ld hl, RoomMiddleDescTable
	ld a, 2
	call RoomSetPickListOpts
	ld bc, RoomVendorMiddleIds   ; show only owned pieces
	call RoomSetPickListFilter
	ld hl, RoomMiddleNameTable
	ld b, 6
	call RoomDrawPickList
	ret c
	jp RoomWriteFurnitureMiddle
.notMiddle
	cp ROOM_FURN_PC
	jr nz, .notPc
	lb bc, 4, 14
	call RoomOpenBox
	ld hl, RoomPcDescTable
	ld a, 2
	call RoomSetPickListOpts
	ld bc, RoomVendorDeskIds     ; show only owned pieces
	call RoomSetPickListFilter
	ld hl, RoomPcNameTable
	ld b, 2
	call RoomDrawPickList
	ret c
	jp RoomWriteFurniturePc
.notPc
	; ROOM_FURN_BOTTOM
	lb bc, 4, 14
	call RoomOpenBox
	ld hl, RoomBottomDescTable
	ld a, 2
	call RoomSetPickListOpts
	ld bc, RoomVendorPlantIds    ; show only owned pieces
	call RoomSetPickListFilter
	ld hl, RoomBottomNameTable
	ld b, 3
	call RoomDrawPickList
	ret c
	jp RoomWriteFurnitureBottom

.TopString:
	db "TOP@"
.MiddleString:
	db "MIDDLE@"
.PcString:
	db "PC@"
.BottomString:
	db "BOTTOM@"

; ============================================================
; RoomOpenMenuBox - RoomOpenBox for a menu of two-row entries. The spacing bit
; must be CLEAR for those and can't be assumed clear on entry (see RoomPC).
; RoomOpenBox - back to the screen behind the PC, then a box in the top left
; corner with the sprites under it hidden. IN: b/c = interior height/width.
; Both clobber everything.
; ============================================================
RoomOpenMenuBox:
	ldh a, [hUILayoutFlags]
	res BIT_DOUBLE_SPACED_MENU, a
	ldh [hUILayoutFlags], a
RoomOpenBox:
	push bc
	call LoadScreenTilesFromBuffer2
	pop bc
	hlcoord 0, 0
	call TextBoxBorder
	jp UpdateSprites

; ============================================================
; RoomRunMenu - input for a list of two-row entries drawn from (2,2).
; IN: a = the cursor's row, c = the last row.
; OUT: NZ if B was pressed; else Z and a = the chosen row. Clobbers everything.
; ============================================================
RoomRunMenu:
	ldh [hCurrentMenuItem], a
	ld hl, wTopMenuItemY
	ld a, 2
	ld [hli], a
	dec a
	ld [hli], a                  ; wTopMenuItemX
	inc hl                       ; skip wTileBehindCursor
	ld a, c
	ld [hli], a                  ; wMaxMenuItem
	ld a, PAD_A | PAD_B
	ld [hli], a                  ; wMenuWatchedKeys
	xor a
	ld [hl], a                   ; wLastMenuItem
	ld hl, wListScrollOffset
	ld [hli], a
	ld [hl], a
	call HandleMenuInput
	call PlaceUnfilledArrowMenuCursor
	bit B_PAD_B, a
	ldh a, [hCurrentMenuItem]    ; keeps the flags
	ret

RoomTopNameTable:
	dw .Wall, .Bookshelf, .AwardShelf, .Window, .Chalkboard, .Tv, .TvGame, .Map, .Couch, \
	   .DinoPoster
.Wall:        db "WALL@"
.Bookshelf:   db "BOOKSHELF@"
.AwardShelf:  db "AWARD SHELF@"
.Window:      db "WINDOW@"
.Chalkboard:  db "CHALKBOARD@"
.Tv:          db "TV@"
.TvGame:      db "TV/GAME@"
.Map:         db "MAP@"
.Couch:       db "COUCH@"
.DinoPoster:  db "MONSTER POSTER@"

RoomMiddleNameTable:
	dw .Nothing, .NoteTable, .FlowerTable, .PlainTable, .TvGame, .Spaceship
.Nothing:     db "NOTHING@"
.NoteTable:   db "NOTE TABLE@"
.FlowerTable: db "FLOWER TABLE@"
.PlainTable:  db "PLAIN TABLE@"
.TvGame:      db "TV/GAME@"
.Spaceship:   db "SPACESHIP@"

RoomPcNameTable:
	dw .Desk, .LongDesk
.Desk:     db "DESK@"
.LongDesk: db "LONG DESK@"

RoomBottomNameTable:
	dw .Nothing, .PottedPlant, .Statue
.Nothing:      db "NOTHING@"
.PottedPlant:  db "POTTED PLANT@"
.Statue:       db "STATUE@"

; Description tables, one dw per entry, parallel to the name tables above.
; Two lines of at most 18 characters, joined by <NEXT>; they are drawn at
; (1,14) and (1,16) inside the standard text box by RoomPrintDescription.

; RoomPC's own top menu. The historical HoF slot now always holds RECORDS;
; TOGGLES is controlled by the persistent activation events.
; Keep a table for each combination because either optional row can be absent
; independently in an imported or otherwise unusual save.
RoomPCDescTable:
	dw .KeyItems, .Furniture, .Decorations, .HallOfFame, .Challenges, .LogOff
.KeyItems:    db "Store or take back<NEXT>your KEY ITEMS.@"
.Furniture:   db "Rearrange the room<NEXT>and its fixtures.@"
.Decorations: db "Set out dolls and<NEXT>keepsakes on show.@"
.HallOfFame:  db "View run times<NEXT>and CHAMPIONS.@"
.Challenges:  db "Handicaps for the<NEXT>next run.@"
.Toggles:     db "Turn extra species<NEXT>pools on or off.@"
.LogOff:      db "Close the PC.@"

RoomPCDescTableToggles:
	dw RoomPCDescTable.KeyItems, RoomPCDescTable.Furniture, \
	   RoomPCDescTable.Decorations, RoomPCDescTable.HallOfFame, \
	   RoomPCDescTable.Challenges, RoomPCDescTable.Toggles, RoomPCDescTable.LogOff

; Indexed by wBuffer + 7 (TOGGLES present).
RoomPCDescTablePointers:
	dw RoomPCDescTable, RoomPCDescTableToggles

RoomTopDescTable:
	dw .Wall, .Bookshelf, .AwardShelf, .Window, .Chalkboard, .Tv, .TvGame, \
	   .Map, .Couch, .DinoPoster
.Wall:       db "Bare wall. Nothing<NEXT>hung up here.@"
.Bookshelf:   db "A shelf stuffed<NEXT>with old books.@"
.AwardShelf:  db "Shows off badges<NEXT>and trophies.@"
.Window:      db "A window with a<NEXT>view outside.@"
.Chalkboard:  db "A wide board for<NEXT>notes and plans.@"
.Tv:          db "A television set<NEXT>up on the wall.@"
.TvGame:      db "A TV with a game<NEXT>console below it.@"
.Map:         db "A KANTO map pinned<NEXT>to the wall.@"
.Couch:       db "A long couch built<NEXT>into the wall.@"
.DinoPoster:  db "A poster of a big<NEXT>fossil skeleton.@"

RoomMiddleDescTable:
	dw .Nothing, .NoteTable, .FlowerTable, .PlainTable, .TvGame, .Spaceship
.Nothing:     db "Leave the middle<NEXT>of the room open.@"
.NoteTable:   db "A table piled with<NEXT>notes and papers.@"
.FlowerTable: db "A table set with a<NEXT>vase of flowers.@"
.PlainTable:  db "A plain table with<NEXT>room for three.@"
.TvGame:      db "A TV and console<NEXT>set on the floor.@"
.Spaceship:   db "A model spaceship<NEXT>on a display base.@"

RoomPcDescTable:
	dw .Desk, .LongDesk
.Desk:     db "A small desk that<NEXT>holds just the PC.@"
.LongDesk: db "A wide desk with<NEXT>space to display.@"

RoomBottomDescTable:
	dw .Nothing, .PottedPlant, .Statue
.Nothing:     db "Leave the corner<NEXT>of the room bare.@"
.PottedPlant: db "A leafy plant in<NEXT>a heavy clay pot.@"
.Statue:      db "A stone statue on<NEXT>a display base.@"

RoomDecorationDescTable:
	dw .None, .Bulbasaur, .Charmander, .Squirtle, .Pidgey2, .Pidgeot, \
	   .Spearow, .Fearow, .Pikachu, .Sandshrew, .NidoranF, .NidoranM, \
	   .Nidorino, .Clefairy2, .Jigglypuff, .Wigglytuff, .Oddish, .Meowth, \
	   .Psyduck, .Poliwrath, .Machop, .Machoke, .Slowpoke, .Doduo, \
	   .Seel2, .Gengar, .Voltorb, .Cubone, .Chansey, .Kangaskhan, \
	   .MrMime, .Lapras, .Eevee, .Vaporeon, .Jolteon, .Flareon, \
	   .Porygon, .Omanyte, .Kabuto, .Snorlax, .Articuno, .Zapdos, \
	   .Moltres, .Dragonite, .Mewtwo, .Mew, .Pokedex, .OldAmber
.None:       db "Clear this spot.@"
.Charmander: db "A plush CHARMANDER<NEXT>with a sewn flame.@"
.Squirtle:   db "A SQUIRTLE plush<NEXT>with a soft shell.@"
.Omanyte:    db "A plush OMANYTE.<NEXT>The shell spirals.@"
.Voltorb:    db "A round VOLTORB<NEXT>toy. It smells new.@"
.Gengar:     db "A GENGAR doll with<NEXT>a stitched grin.@"
.Chansey:    db "A CHANSEY doll<NEXT>with a felt pouch.@"
.Snorlax:    db "A huge SNORLAX<NEXT>pillow for naps.@"
.Pikachu:    db "A PIKACHU plush<NEXT>with worn cheeks.@"
.Pokedex:    db "A display POKEDEX,<NEXT>just for show.@"
.OldAmber:   db "A replica OLD<NEXT>AMBER. A keepsake.@"
.Eevee:      db "An EEVEE plush<NEXT>with a fluffy ruff.@"
.Doduo:      db "A DODUO plush with<NEXT>two fuzzy heads.@"
.Psyduck:    db "A PSYDUCK doll. It<NEXT>holds its head.@"
.Nidorino:   db "A NIDORINO plush<NEXT>with a soft horn.@"
.Kabuto:     db "A KABUTO toy with<NEXT>a hard shell.@"
.Spearow:    db "A SPEAROW doll. It<NEXT>looks grumpy.@"
.Cubone:     db "A CUBONE plush in<NEXT>a felt skull.@"
.Articuno:   db "An ARTICUNO doll<NEXT>with icy wings.@"
.Zapdos:     db "A ZAPDOS doll with<NEXT>jagged wings.@"
.Moltres:    db "A MOLTRES doll in<NEXT>fiery felt.@"
.Mewtwo:     db "A rare MEWTWO doll<NEXT>It stares back.@"
.Fearow:     db "A FEAROW doll with<NEXT>a long sharp beak.@"
.Kangaskhan: db "A KANGASKHAN doll,<NEXT>baby in its pouch.@"
.Lapras:     db "A LAPRAS plush,<NEXT>long, gentle neck.@"
.Machop:     db "A MACHOP doll with<NEXT>stubby small arms.@"
.Mew:        db "A rare pink MEW<NEXT>plush. So cute.@"
.NidoranF:   db "A NIDORAN F doll<NEXT>with round ears.@"
.Pidgey2:    db "A tiny PIDGEY doll<NEXT>with fluffy down.@"
.Slowpoke:   db "A SLOWPOKE doll<NEXT>with a blank look.@"
.Vaporeon:   db "A VAPOREON plush,<NEXT>smooth, finned.@"
.Bulbasaur:  db "A BULBASAUR plush<NEXT>with a leafy bulb.@"
.Clefairy2:  db "A CLEFAIRY plush<NEXT>a tiny pink wing.@"
.Jigglypuff: db "A JIGGLYPUFF doll,<NEXT>round and bouncy.@"
.Machoke:    db "A MACHOKE doll,<NEXT>muscled physique.@"
.Meowth:     db "A MEOWTH doll with<NEXT>a gold coin charm.@"
.MrMime:     db "A MR. MIME doll in<NEXT>a mime's costume.@"
.NidoranM:   db "A NIDORAN M doll<NEXT>with a small horn.@"
.Oddish:     db "An ODDISH plush,<NEXT>round with leaves.@"
.Pidgeot:    db "A PIDGEOT doll,<NEXT>a sweeping tail.@"
.Poliwrath:  db "A POLIWRATH doll,<NEXT>muscled, swirled.@"
.Sandshrew:  db "A SANDSHREW doll<NEXT>with a tough hide.@"
.Seel2:      db "A sitting SEEL<NEXT>tail curled up.@"
.Jolteon:    db "A JOLTEON plush,<NEXT>spiky, electric.@"
.Flareon:    db "A FLAREON plush,<NEXT>fluffy and warm.@"
.Wigglytuff: db "A WIGGLYTUFF doll,<NEXT>big, round, soft.@"
.Porygon:    db "A PORYGON doll<NEXT>all sharp corners.@"
.Dragonite:  db "A DRAGONITE plush,<NEXT>round and gentle.@"

; a = selected option (0-8); writes into sRoomFurniture byte0 bits0-3
RoomWriteFurnitureTop:
	ld c, a
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [sRoomFurniture]
	and %11110000
	or c
	ld [sRoomFurniture], a
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; a = selected option (0-4); writes into sRoomFurniture byte0 bits4-6
RoomWriteFurnitureMiddle:
	ld c, a
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, c
	swap a                        ; option << 4 (option is 0-4, fits in a nibble)
	ld c, a
	ld a, [sRoomFurniture]
	and %10001111
	or c
	ld [sRoomFurniture], a
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; a = selected option (0-2); byte0 bit7 = occupied, byte1 bit1 = statue.
; Retains the old plant encoding, and preserves the PC's byte1 bit0.
RoomWriteFurnitureBottom:
	ld c, a
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld hl, sRoomFurniture + 1
	res 1, [hl]
	ld a, c
	cp 2
	jr nz, .variantSet
	set 1, [hl]
.variantSet
	ld a, [sRoomFurniture]
	and %01111111
	ld b, a
	ld a, c
	and a
	jr z, .storeBottom
	set 7, b
.storeBottom
	ld a, b
	ld [sRoomFurniture], a
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; a = selected option (0-1); writes into sRoomFurniture byte1 bit0
RoomWriteFurniturePc:
	ld c, a
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [sRoomFurniture + 1]
	and %11111110
	or c
	ld [sRoomFurniture + 1], a
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret

; ============================================================
; RoomDecorationsMenu — BEDSIDE / BOTTOM / TOP / MIDDLE / PC area select.
; MIDDLE/PC may resolve to more than one live slot depending on furniture;
; when so, a small "SPOT 1/2/3" picker runs first. Writes sRoomDecorSlots.
; Each stage's choice or B comes back to the one before it: the decoration list
; to the spot picker (or here), the spot picker to here.
; ============================================================
; Same top-of-room-downward order as RoomFurnitureMenu; BEDSIDE has no
; furniture counterpart so it trails the four shared areas.
DEF ROOM_DECOR_PC      EQU 0
DEF ROOM_DECOR_TOP     EQU 1
DEF ROOM_DECOR_MIDDLE  EQU 2
DEF ROOM_DECOR_BOTTOM  EQU 3
DEF ROOM_DECOR_BEDSIDE EQU 4

RoomDecorationsMenu:
	xor a
.menu
	push af                      ; the cursor's row
	lb bc, 12, 10
	call RoomOpenMenuBox
	hlcoord 2, 2
	ld de, .PcString
	call PlaceString
	hlcoord 2, 4
	ld de, .TopString
	call PlaceString
	hlcoord 2, 6
	ld de, .MiddleString
	call PlaceString
	hlcoord 2, 8
	ld de, .BottomString
	call PlaceString
	hlcoord 2, 10
	ld de, .BedsideString
	call PlaceString
	pop af
	ld c, 4
	call RoomRunMenu
	ret nz                       ; B: back to the PC's own menu
	push af
	call .open
	pop af
	jr .menu
.open
	cp ROOM_DECOR_BEDSIDE
	jr nz, .notBedside
	xor a
	jp RoomPickDecorationForSlot
.notBedside
	cp ROOM_DECOR_BOTTOM
	jr nz, .notBottom
	ld a, 1
	jp RoomPickDecorationForSlot
.notBottom
	cp ROOM_DECOR_TOP
	jr nz, .notTop
	ld a, 2
	jp RoomPickDecorationForSlot
.notTop
	cp ROOM_DECOR_MIDDLE
	jr nz, .notMiddle
	jp RoomDecorMiddleSpotPicker
.notMiddle
	; ROOM_DECOR_PC
	jr RoomDecorPcSpotPicker

.BedsideString: db "BEDSIDE@"
.BottomString:  db "BOTTOM@"
.TopString:     db "TOP@"
.MiddleString:  db "MIDDLE@"
.PcString:      db "PC@"

; Reads sRoomFurniture's MIDDLE field; 1 live slot (index 3) unless
; FLOWER(2)/PLAIN(3), which have 3 (indices 3,4,5), or SPACESHIP(5), which
; has 2 (indices 3,4); those need a spot picker.
RoomDecorMiddleSpotPicker:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [sRoomFurniture]
	swap a
	and %00000111
	ld c, a
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, c
	cp 2
	jr z, .threeSpots
	cp 3
	jr z, .threeSpots
	cp 5
	jr z, .twoSpots
	ld a, 3
	jp RoomPickDecorationForSlot
.twoSpots
	lb bc, 2, 3                    ; SPACESHIP: slots 3, 4
	jr RoomDecorSpotPicker
.threeSpots
	lb bc, 3, 3                    ; slots 3, 4, 5
	; fall through

; The small SPOT list. IN: b = how many spots, c = the first one's
; sRoomDecorSlots index. Runs the decoration list for the chosen spot and comes
; back here; B returns to RoomDecorationsMenu.
RoomDecorSpotPicker:
	push bc
	lb bc, 6, 10
	call RoomOpenBox
	ld hl, 0                     ; spot pickers get no description box
	ld a, 2
	call RoomSetPickListOpts
	pop bc
	push bc
	ld hl, RoomSpotNameTable     ; its first two rows serve the two-spot case
	call RoomDrawPickList
	pop bc
	ret c
	push bc
	add c                        ; the spot's slot index
	call RoomPickDecorationForSlot
	pop bc
	jr RoomDecorSpotPicker

; Reads sRoomFurniture's PC field; 1 live slot (index 6) unless LONG DESK(1),
; which has 2 (indices 6,7) and needs a spot picker.
RoomDecorPcSpotPicker:
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [sRoomFurniture + 1]
	and 1
	ld c, a
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, c
	and a
	jr nz, .twoSpots
	ld a, 6
	jp RoomPickDecorationForSlot
.twoSpots
	lb bc, 2, 6                    ; slots 6, 7
	jr RoomDecorSpotPicker

RoomSpotNameTable:
	dw .Spot1, .Spot2, .Spot3
.Spot1: db "SPOT 1@"
.Spot2: db "SPOT 2@"
.Spot3: db "SPOT 3@"

; INPUT: a = sRoomDecorSlots index (0-7). Shows the 47-decoration + NONE
; picker and writes the choice back to that slot.
RoomPickDecorationForSlot:
	push af
	; The longest list here, so it starts on row 1 and its box is full width,
	; ending at row 13 - flush against the text box's first text row (14) and
	; covering the box's own top border so the two read as one frame. Rows
	; 1-12 show 12 of the 48 entries; RoomDrawPickList scrolls the rest.
	lb bc, 12, 18
	call RoomOpenBox
	ld hl, RoomDecorationDescTable
	ld a, 1
	call RoomSetPickListOpts
	ld bc, RoomVendorPalsIds     ; show only owned dolls; NONE is always there
	call RoomSetPickListFilter
	ld hl, RoomDecorationNameTable
	ld b, 48
	call RoomDrawPickList
	jr c, .cancelled
	; a = 0 (NONE) or 1-47 (decoration id) - RoomDrawPickList's index already
	; matches sRoomDecorSlots' own encoding (0=empty, 1-47=decoration).
	; Stash it in e (survives the slot-index pop, the SRAM-open sequence and the
	; bc/hl addressing math below).
	ld e, a
	pop af                        ; a = slot index
	ld c, a
	ld b, 0
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld hl, sRoomDecorSlots
	add hl, bc                    ; hl = sRoomDecorSlots + slot index
	ld [hl], e                    ; the decoration id
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ret
.cancelled
	pop af
	ret

; The vendor's PALS list shows these same names from entry 1 on (room_vendor.asm).
RoomDecorationNameTable:
	dw .None, .Bulbasaur, .Charmander, .Squirtle, .Pidgey2, .Pidgeot, \
	   .Spearow, .Fearow, .Pikachu, .Sandshrew, .NidoranF, .NidoranM, \
	   .Nidorino, .Clefairy2, .Jigglypuff, .Wigglytuff, .Oddish, .Meowth, \
	   .Psyduck, .Poliwrath, .Machop, .Machoke, .Slowpoke, .Doduo, \
	   .Seel2, .Gengar, .Voltorb, .Cubone, .Chansey, .Kangaskhan, \
	   .MrMime, .Lapras, .Eevee, .Vaporeon, .Jolteon, .Flareon, \
	   .Porygon, .Omanyte, .Kabuto, .Snorlax, .Articuno, .Zapdos, \
	   .Moltres, .Dragonite, .Mewtwo, .Mew, .Pokedex, .OldAmber
.None:       db "NONE@"
.Charmander: db "CHARMANDER@"
.Squirtle:   db "SQUIRTLE@"
.Omanyte:    db "OMANYTE@"
.Voltorb:    db "VOLTORB@"
.Gengar:     db "GENGAR@"
.Chansey:    db "CHANSEY@"
.Snorlax:    db "SNORLAX@"
.Pikachu:    db "PIKACHU@"
.Pokedex:    db "POKEDEX@"
.OldAmber:   db "OLD AMBER@"
.Eevee:      db "EEVEE@"
.Doduo:      db "DODUO@"
.Psyduck:    db "PSYDUCK@"
.Nidorino:   db "NIDORINO@"
.Kabuto:     db "KABUTO@"
.Spearow:    db "SPEAROW@"
.Cubone:     db "CUBONE@"
.Articuno:   db "ARTICUNO@"
.Zapdos:     db "ZAPDOS@"
.Moltres:    db "MOLTRES@"
.Mewtwo:     db "MEWTWO@"
.Fearow:     db "FEAROW@"
.Kangaskhan: db "KANGASKHAN@"
.Lapras:     db "LAPRAS@"
.Machop:     db "MACHOP@"
.Mew:        db "MEW@"
.NidoranF:   db "NIDORAN F@"
.Pidgey2:    db "PIDGEY@"
.Slowpoke:   db "SLOWPOKE@"
.Vaporeon:   db "VAPOREON@"
.Bulbasaur:  db "BULBASAUR@"
.Clefairy2:  db "CLEFAIRY@"
.Jigglypuff: db "JIGGLYPUFF@"
.Machoke:    db "MACHOKE@"
.Meowth:     db "MEOWTH@"
.MrMime:     db "MR. MIME@"
.NidoranM:   db "NIDORAN M@"
.Oddish:     db "ODDISH@"
.Pidgeot:    db "PIDGEOT@"
.Poliwrath:  db "POLIWRATH@"
.Sandshrew:  db "SANDSHREW@"
.Seel2:      db "SEEL@"
.Jolteon:    db "JOLTEON@"
.Flareon:    db "FLAREON@"
.Wigglytuff: db "WIGGLYTUFF@"
.Porygon:    db "PORYGON@"
.Dragonite:  db "DRAGONITE@"

; ============================================================
; RoomDrawPickList — a small single-spaced list picker.
; INPUT: hl = pointer to a table of dw string-pointers, b = entry count.
; OUTPUT: carry set if B pressed (cancelled); else carry clear and a = the
;         0-based selected index into the whole table. Draws from the row
;         RoomSetPickListOpts gave, inside a box the caller has already drawn.
;         Rows past ROOM_PICK_LAST_ROW belong to the text box, so a longer
;         list shows what fits and scrolls one entry at a time when the
;         cursor is pushed past the top or bottom row.
; Scroll state is wBuffer + 14..18, clear of RoomPC's + 7, the toggles
; menu's + 7..9 and the vendor's + 8..13, all live across this call:
;   + 14 scroll offset, + 15 entry count, + 16/17 table, + 18 visible rows.
;
; OWNERSHIP FILTER (RoomSetPickListFilter): the list then shows entry 0, the
; always-free default, plus only the entries whose piece the player owns.
; Every index inside this picker - scroll offset, cursor, entry count - is a
; VISIBLE index; RoomPickRealIndex converts one to its table index at the
; three places a table is read (name, description, and the returned choice),
; so callers still receive and write the real option number.
;   + 19..26 owned-bit snapshot (sRoomOwned, then sRoomOwnedExt)
;   + 27/28  piece-id table (a count byte, then one piece id per entry 1..N),
;            0 = no filter
; ============================================================
DEF ROOM_PICK_LAST_ROW EQU 12
DEF ROOM_LIST_PRICES   EQU 2 ; wBuffer + 29: the vendor's list, which has no descriptions
; wBuffer offsets: where the vendor's list opens. It has no ownership filter, so the
; filter's snapshot bytes are free.
DEF ROOM_LIST_START_SCROLL EQU 19
DEF ROOM_LIST_START_ROW    EQU 20

RoomDrawPickList:
	ld a, l
	ld [wBuffer + 16], a
	ld a, h
	ld [wBuffer + 17], a
	call RoomPickVisibleCount    ; b = entries actually shown
	ld a, b
	ld [wBuffer + 15], a
	xor a
	ld [wBuffer + 14], a
	ldh [hCurrentMenuItem], a
	ld a, [wBuffer + 29]
	cp ROOM_LIST_PRICES
	jr nz, .fromTop
	ld a, [wBuffer + ROOM_LIST_START_SCROLL]
	ld [wBuffer + 14], a
	ld a, [wBuffer + ROOM_LIST_START_ROW]
	ldh [hCurrentMenuItem], a
.fromTop
	ld a, [wBuffer + 6]
	ld c, a
	ld a, ROOM_PICK_LAST_ROW + 1
	sub c                        ; rows from the first entry's row to the last
	cp b
	jr c, .gotVisibleRows
	ld a, b                      ; the whole list fits
.gotVisibleRows
	ld [wBuffer + 18], a
	call RoomDrawVisibleEntries
.input
	ld hl, wTopMenuItemY
	ld a, [wBuffer + 6]
	ld [hli], a                  ; wTopMenuItemY = the list's first entry row
	ld a, 1
	ld [hli], a                  ; wTopMenuItemX
	inc hl
	ld a, [wBuffer + 3]
	ld [hli], a                  ; wMaxMenuItem
	ld a, PAD_A | PAD_B
	ld [hli], a
	xor a
	ld [hl], a
	ld hl, wListScrollOffset
	ld [hli], a
	ld [hl], a
	; BIT_DOUBLE_SPACED_MENU's sense is inverted from its name: CLEAR gives a
	; 2-row cursor stride, SET gives 1-row (see PlaceMenuCursor,
	; home/window.asm). This list is drawn 1 row per entry, so the bit must
	; be SET here to match.
	ldh a, [hUILayoutFlags]
	set BIT_DOUBLE_SPACED_MENU, a
	ldh [hUILayoutFlags], a
	; Only a list that does not fit asks HandleMenuInput to return on a push
	; past its top or bottom row; that return is the scroll request.
	ld a, [wBuffer + 18]
	ld b, a
	ld a, [wBuffer + 15]
	sub b                        ; 0 when every entry is on screen
	jr z, .setWatch
	ld a, 1
.setWatch
	ld [wMenuWatchMovingOutOfBounds], a
	; Descriptions, if this list has a table: BIT_ROOM_DESC_BOX routes
	; PrintBagInfoText - which HandleMenuInput_ farcalls on every cursor move -
	; to RoomPrintDescription. Draw the current entry's text by hand, since the
	; hook only fires once the cursor actually moves (and not on a scroll).
	ld a, [wBuffer + 4]
	ld b, a
	ld a, [wBuffer + 5]
	or b
	jr z, .noDescriptions
	ld hl, wBagPocketsFlags
	set BIT_ROOM_DESC_BOX, [hl]
	call RoomPrintDescription
.noDescriptions
	call HandleMenuInput
	ld hl, wBagPocketsFlags
	res BIT_ROOM_DESC_BOX, [hl] ; leaves a alone - it still holds the keys pressed
	ld b, a
	xor a
	ld [wMenuWatchMovingOutOfBounds], a ; other menus assume it clear
	ld a, b
	bit B_PAD_B, a
	jr nz, .cancelled
	bit B_PAD_A, a
	jr nz, .selected
	; Neither: the cursor was pushed past the top (UP) or bottom (DOWN) row.
	bit B_PAD_UP, a
	jr z, .scrollDown
	ld a, [wBuffer + 14]
	and a
	jr z, .input                 ; already showing the first entry
	dec a
	jr .scrolled
.scrollDown
	ld a, [wBuffer + 18]
	ld b, a
	ld a, [wBuffer + 14]
	add b                        ; the entry just below the window
	ld hl, wBuffer + 15
	cp [hl]
	jr nc, .input                ; already showing the last entry
	ld a, [wBuffer + 14]
	inc a
.scrolled
	ld [wBuffer + 14], a
	call RoomDrawVisibleEntries
	jr .input
.selected
	call .finish
	ldh a, [hCurrentMenuItem]
	ld b, a
	ld a, [wBuffer + 14]
	add b                        ; the visible index
	call RoomPickRealIndex       ; -> the table index the caller writes
	and a                        ; carry clear: a choice was made
	ret
.cancelled
	call .finish
	scf
	ret
.finish
	; Restore two-row spacing for the parent menu or vendor YES/NO prompt.
	ld hl, hUILayoutFlags
	res BIT_DOUBLE_SPACED_MENU, [hl]
	jp PlaceUnfilledArrowMenuCursor

; Draws the wBuffer + 18 visible entries starting at the scroll offset. A
; redraw after a scroll first blanks the window, cursor column included:
; PlaceMenuCursor saves the tile under the new arrow and restores it on the
; next move, so a stale arrow left there would be copied back.
RoomDrawVisibleEntries:
	ld a, [wBuffer + 18]
	ld b, a
	ld a, [wBuffer + 15]
	cp b
	jr z, .draw                  ; not scrolling; the caller's box is fresh
	ld a, [wBuffer + 6]
	hlcoord 1, 0
	ld bc, SCREEN_WIDTH
	call AddNTimes
	ld a, [wBuffer + 18]
	ld b, a
	ld c, 15                     ; cols 1-15: inside the narrowest scrolling box (vendor, c = 16)
	call ClearScreenArea
.draw
	ld a, [wBuffer + 18]
	ld b, a
	call RoomDrawEntries
	ld a, [wBuffer + 29]
	cp ROOM_LIST_PRICES
	ret nz
	jp RoomVendorDrawPrices      ; custom_functions/room_vendor.asm, same bank

; ============================================================
; RoomSetPickListOpts — per-list options for the next RoomDrawPickList call.
; INPUT: hl = description string-pointer table (0 = no description box),
;        a  = screen row the first entry is drawn on.
; Passed through wBuffer because RoomDrawPickList already needs hl and b for
; the name table itself; wBuffer + 0..3 are RoomDrawEntries' own scratch.
; ============================================================
RoomSetPickListOpts:
	ld [wBuffer + 6], a
	ld a, l
	ld [wBuffer + 4], a
	ld a, h
	ld [wBuffer + 5], a
	xor a
	ld [wBuffer + 14], a         ; RoomPC's own menu prints descriptions with no pick list
	; No ownership filter unless the caller asks for one afterwards. Every
	; list, and RoomPC's own menu's descriptions, sets its options first, so a
	; filter can never leak from one list into the next.
	ld [wBuffer + 27], a
	ld [wBuffer + 28], a
	ld [wBuffer + 29], a         ; descriptions are this bank's unless a list says otherwise
	ret

; ============================================================
; RoomSetPickListFilter — call AFTER RoomSetPickListOpts to hide unowned
; pieces from the next RoomDrawPickList. INPUT: bc = a RoomVendor*Ids table
; (custom_functions/room_vendor.asm): a count byte, then the owned-bit piece id
; of list entries 1..N. Entry 0 is the free default and is always shown.
; ============================================================
RoomSetPickListFilter:
	ld a, c
	ld [wBuffer + 27], a
	ld a, b
	ld [wBuffer + 28], a
	ret

; ============================================================
; RoomPickVisibleCount — b = the entry count RoomDrawPickList was given.
; OUTPUT: b = how many of them are shown. Unfiltered, b is returned as is.
; Filtered, snapshots the owned bits into wBuffer + 19..26 (one SRAM open for
; the whole list rather than one per row drawn) and returns 1 + the number of
; owned pieces in the filter table. Clobbers a, c, de, hl.
; ============================================================
RoomPickVisibleCount:
	ld a, [wBuffer + 27]
	ld l, a
	ld a, [wBuffer + 28]
	ld h, a
	or l
	ret z
	push hl
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld hl, sRoomOwned
	ld de, wBuffer + 19
	ld c, 4
.copyOwned
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .copyOwned
	ld hl, sRoomOwnedExt         ; piece ids 32-63 (see RoomOwnedByteAddr)
	ld c, 4
.copyExt
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .copyExt
	xor a
	ld [rRAMB], a               ; restore the ambient bank-0 selection (see file header)
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	pop hl
	ld c, [hl]                   ; c = pieces in the table
	ld b, 1                      ; entry 0, the free default
.countOwned
	inc hl
	ld a, [hl]
	call RoomPickIsOwned
	jr z, .notOwned
	inc b
.notOwned
	dec c
	jr nz, .countOwned
	ret

; ============================================================
; RoomPickRealIndex — a = a visible index -> a = the table index it shows.
; Identity when no filter is set. Preserves bc, de, hl.
; ============================================================
RoomPickRealIndex:
	push hl
	push de
	push bc
	ld b, a                      ; b = owned entries still to pass
	ld a, [wBuffer + 27]
	ld l, a
	ld a, [wBuffer + 28]
	ld h, a
	or l
	ld a, b
	jr z, .done                  ; no filter
	and a
	jr z, .done                  ; entry 0 is always itself
	ld c, 0                      ; c = table index reached
	inc hl                       ; skip the count byte
.next
	inc c
	ld a, [hli]
	call RoomPickIsOwned
	jr z, .next
	dec b
	jr nz, .next
	ld a, c
.done
	pop bc
	pop de
	pop hl
	ret

; a = piece id (0-63). Returns NZ if the wBuffer + 19..26 snapshot owns it.
; Clobbers a, de. Preserves bc, hl.
RoomPickIsOwned:
	push hl
	ld d, a
	srl a
	srl a
	srl a                        ; owned byte index, 0-7
	ld e, a
	ld a, d                      ; a = the piece id again
	ld d, 0
	ld hl, wBuffer + 19
	add hl, de
	ld d, [hl]                   ; d = that owned byte
	and %111
	ld e, a                      ; e = bit index
	ld a, d
	ld d, 0
	ld hl, RoomBitMasks          ; custom_functions/room_vendor.asm, same bank
	add hl, de
	and [hl]
	pop hl
	ret

; a = a visible index, hl = a dw string-pointer table -> de = that entry's
; string. Clobbers a, bc, hl.
RoomPickTableEntry:
	call RoomPickRealIndex
	add a                        ; dw-sized table entries
	ld c, a
	ld b, 0
	add hl, bc
	ld a, [hli]
	ld e, a
	ld d, [hl]
	ret

; ============================================================
; RoomPrintDescription — draw the highlighted entry's description into the
; standard text box. Called through PrintBagInfoText (custom_functions/
; tm_bag.asm) while BIT_ROOM_DESC_BOX is set, i.e. on every cursor move, and
; once directly by RoomDrawPickList for the initial entry.
;
; The box itself is the one DisplayTextIDInit already drew for the PC's
; bg_event and that every menu here restores via LoadScreenTilesFromBuffer2,
; so only rows 14-16 need clearing. Strings are two 18-char lines joined by
; <NEXT>, which steps down 2 rows while BIT_SINGLE_SPACED_LINES is clear.
; ============================================================
RoomPrintDescription::
	ld a, [wBuffer + 29]         ; nonzero: the list's strings live in another bank
	and a
	jr z, .drawHere
	farjp RunChallengePrintDescription
.drawHere
	hlcoord 1, 14
	ld b, 3
	ld c, SCREEN_WIDTH - 2
	call ClearScreenArea
	ldh a, [hCurrentMenuItem]
	ld c, a
	ld a, [wBuffer + 14]         ; scroll offset: the cursor row is window-relative
	add c                        ; the visible index
	ld c, a
	ld a, [wBuffer + 4]
	ld l, a
	ld a, [wBuffer + 5]
	ld h, a
	ld a, c
	call RoomPickTableEntry      ; de = its description, through any ownership filter
	hlcoord 1, 14
	jp PlaceString

; INPUT: b = how many rows to draw. Draws single-spaced from row wBuffer + 6,
; column 2, the entries from the scroll offset (wBuffer + 14) onward of the
; table at wBuffer + 16/17. Each row looks its entry up by visible index, so an
; ownership filter's gaps are skipped. Uses wBuffer (transient, this call only)
; to track the remaining-count/row-index, since PlaceString destroys bc. Also
; stashes entry count-1 for RoomDrawPickList's wMaxMenuItem.
RoomDrawEntries:
	ld a, b
	dec a
	ld [wBuffer + 3], a
	ld a, b
	ld [wBuffer], a
	xor a
	ld [wBuffer + 1], a
.loop
	ld a, [wBuffer + 16]
	ld l, a
	ld a, [wBuffer + 17]
	ld h, a
	ld a, [wBuffer + 14]
	ld c, a
	ld a, [wBuffer + 1]
	add c                        ; this row's visible index
	call RoomPickTableEntry      ; de = its string
	ld a, [wBuffer + 6]          ; first entry's row
	ld hl, wBuffer + 1
	add [hl]                     ; + this entry's window position
	hlcoord 2, 0
	ld bc, SCREEN_WIDTH
	call AddNTimes
	call PlaceString
	ld a, [wBuffer + 1]
	inc a
	ld [wBuffer + 1], a
	ld a, [wBuffer]
	dec a
	ld [wBuffer], a
	jr nz, .loop
	ret

; ============================================================
; RogueGroupToggleMenu — lists the species groups the player has unlocked
; and lets them flip each on or off. Reached from RoomPC's TOGGLES entry,
; whose gate is independent of the Hall of Fame. Each row is controlled by
; its own persistent activation event, so imported saves with either event
; alone still receive the correct option. Kanto itself is never listed - it
; cannot be disabled.
;
; Drawing/input follow RoomDrawPickList's single-spaced list conventions
; (BIT_DOUBLE_SPACED_MENU SET = 1-row cursor stride, PAD_A|PAD_B watched,
; PlaceUnfilledArrowMenuCursor after HandleMenuInput) rather than
; RoomDrawPickList itself, because that helper has no value column - it only
; draws a plain string list.
;
; Does not call SaveScreenTilesToBuffer2: RoomPC already saved the screen
; once on entry, and this menu is only ever reached via `call
; RogueGroupToggleMenu / jp .menu`, whose `.menu` restores buffer2 on return -
; the same convention RoomFurnitureMenu and RoomDecorationsMenu use.
;
; SRAM is opened only for the instant read or write of
; sRogueSpeciesGroupsEnabled and closed again immediately - never left open
; across a return.
; ============================================================
RogueGroupToggleMenu::
.redraw
	call LoadScreenTilesFromBuffer2
	ldh a, [hUILayoutFlags]
	set BIT_DOUBLE_SPACED_MENU, a ; inverted name: SET gives a 1-row stride
	ldh [hUILayoutFlags], a

	; wBuffer + 7/+8 hold the group mask for row 0/row 1. The second row is
	; compacted away when Johto is not active, so a Warp-only save still flips
	; the Warp bit when the first row is selected.
	xor a
	ld [wBuffer + 8], a
	farcall RogueEverythingActive
	jr z, .bothGroups
	CheckEvent EVENT_JOHTO_ACTIVATED
	jr z, .warpOnly
	ld a, 1 << BIT_GROUP_JOHTO
	ld [wBuffer + 7], a
	ld b, 1
	; a now holds the Johto group mask, not the event byte, so this must reload.
	CheckEvent EVENT_KANTO_TIMEWARP_ACTIVATED
	jr z, .gotRowCount
	jr .addWarp
.bothGroups
	ld a, 1 << BIT_GROUP_JOHTO
	ld [wBuffer + 7], a
	ld b, 1
.addWarp
	ld a, 1 << BIT_GROUP_WARP
	ld [wBuffer + 8], a
	inc b
	jr .gotRowCount
.warpOnly
	; The caller exposes this menu only when at least one activation event is
	; set, so a missing Johto event means Warp is the sole available row.
	ld a, 1 << BIT_GROUP_WARP
	ld [wBuffer + 7], a
	ld b, 1
.gotRowCount
	ld a, b
	ld [wBuffer + 9], a
	push bc
	hlcoord 0, 0
	pop bc
	ld c, 18
	call TextBoxBorder
	call UpdateSprites

	ld a, [wBuffer + 7]
	bit BIT_GROUP_JOHTO, a
	jr z, .drawWarpRow0
	hlcoord 2, 1
	ld de, .JohtoText
	call PlaceString
	hlcoord 13, 1
	ld c, 1 << BIT_GROUP_JOHTO
	call .drawValue
	jr .drawRow1
.drawWarpRow0
	hlcoord 2, 1
	ld de, .WarpText
	call PlaceString
	hlcoord 13, 1
	ld c, 1 << BIT_GROUP_WARP
	call .drawValue
.drawRow1
	ld a, [wBuffer + 8]
	and a
	jr z, .drawn
	hlcoord 2, 2
	ld de, .WarpText
	call PlaceString
	hlcoord 13, 2
	ld c, 1 << BIT_GROUP_WARP
	call .drawValue
.drawn

	xor a
	ldh [hCurrentMenuItem], a
	ld hl, wTopMenuItemY
	ld a, 1
	ld [hli], a                  ; wTopMenuItemY
	ld [hli], a                  ; wTopMenuItemX
	inc hl                       ; skip wTileBehindCursor
	ld a, [wBuffer + 9]
	dec a
	ld [hli], a                  ; wMaxMenuItem
	ld a, PAD_A | PAD_B
	ld [hli], a                  ; wMenuWatchedKeys
	xor a
	ld [hl], a                   ; wMenuWatchMovingOutOfBounds
	ld hl, wListScrollOffset
	ld [hli], a
	ld [hl], a

	call HandleMenuInput
	call PlaceUnfilledArrowMenuCursor
	bit B_PAD_B, a
	ret nz                       ; caller's jp .menu restores the screen

	ldh a, [hCurrentMenuItem]
	and a
	jr z, .flipRow0
	ld a, [wBuffer + 8]
	jr .flip
.flipRow0
	ld a, [wBuffer + 7]
.flip
	ld c, a
	call .flipGroupBit
	jp .redraw

; ---------------------------------------------------------------------------
; .drawValue
; INPUT:  hl = screen cursor, c = group bitmask
; CLOBBERS: af, de, hl
; ---------------------------------------------------------------------------
.drawValue
	push bc
	call .readGroupBit
	pop bc
	ld de, .OnText
	jr nz, .place
	ld de, .OffText
.place
	jp PlaceString

; ---------------------------------------------------------------------------
; .readGroupBit / .flipGroupBit
; INPUT:  c = group bitmask (1 << BIT_GROUP_JOHTO or 1 << BIT_GROUP_WARP)
; OUTPUT (.readGroupBit): Z = group off, NZ = group on
; CLOBBERS: af  (bc, de, hl preserved)
; ---------------------------------------------------------------------------
.readGroupBit
	push bc
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a       ; select bank 1 explicitly; ambient bank is unreliable
	ld a, [sRogueSpeciesGroupsEnabled]
	ld b, a
	xor a
	ld [rRAMG], a       ; never leave SRAM enabled across a return
	ld a, b
	pop bc
	and c
	ret

.flipGroupBit
	push bc
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ASSERT BANK("Save Data") == 1
	ld a, 1
	ld [rRAMB], a
	ld a, [sRogueSpeciesGroupsEnabled]
	xor c
	ld [sRogueSpeciesGroupsEnabled], a
	xor a
	ld [rRAMG], a
	pop bc
	ret

.JohtoText:
	db "JOHTO@"
.WarpText:
	db "KANTO WARP@"
.OnText:
	db "ON  @"
.OffText:
	db "OFF @"
