; custom_functions/map_mon_color.asm
;
; Pokemon that stand on a map wear their battle colors on CGB, like the follower
; (follower_color.asm). They take OBJ palettes 5 and 6, in table order; two that
; match share one, and one that finds neither free keeps the map's color.
;
; Set once per map load, from RefreshBallRarityCache: after the stage's pictures
; are patched, before the palette command. Nothing here runs per frame.
;
; farcall-only. Same section as follower_color.asm.

; Where an entry's species comes from, when it is not a fixed one. No species uses
; these ids.
DEF MAP_MON_BOSS     EQU $ff ; the stage's boss
DEF MAP_MON_OPTIONAL EQU $fe ; the optional encounter
DEF MAP_MON_PICTURE  EQU $00 ; the cave side room's scenery: from its picture
	ASSERT NUM_POKEMON_INDEXES < MAP_MON_OPTIONAL

; map_mons map, then a slot, species pair for each Pokemon, most important first.
MACRO map_mons
	db \1
	SHIFT
	db _NARG / 2
	REPT _NARG / 2
		db \1, \2
		SHIFT 2
	ENDR
ENDM

MapMonTable:
	; procedural stages
	map_mons PROCEDURAL_CAVE_1,           1, MAP_MON_BOSS, CAVE_OPTIONAL_MON, MAP_MON_OPTIONAL
	map_mons PROCEDURAL_FOREST,           1, MAP_MON_BOSS, FOREST_OPTIONAL_MON, MAP_MON_OPTIONAL
	map_mons PROCEDURAL_FACILITY,         1, MAP_MON_BOSS, FACILITY_OPTIONAL_MON, MAP_MON_OPTIONAL
	map_mons PROCEDURAL_FOREST_GROTTO,    1, MAP_MON_OPTIONAL
	map_mons PROCEDURAL_FACILITY_SUBROOM, 3, MAP_MON_OPTIONAL
	; three Pokemon, two palettes: the unreachable mountain one goes last
	map_mons PROCEDURAL_CAVE_SUBROOM,     6, MAP_MON_OPTIONAL, CAVESUB_SLOT_WATER_MON, MAP_MON_PICTURE, CAVESUB_SLOT_LAND_MON, MAP_MON_PICTURE
	; fixed characters (slot = the object's number in data/maps/objects)
	map_mons MR_FUJIS_HOUSE,    3, PSYDUCK, 4, NIDORINO
	map_mons REDS_HOUSE_1F,     2, MR_MIME
	map_mons IGAS_DOJO,         3, NIDORINO
	map_mons POKEMON_FAN_CLUB,  3, PIKACHU, 4, SEEL
	map_mons COPYCATS_HOUSE_2F, 2, DODUO ; the other three are dolls
	map_mons BILLS_HOUSE,       1, KABUTO ; Bill, before the Cell Separator
	map_mons SS_ANNE_B1F_ROOMS, 6, MACHOKE
	map_mons ROUTE_12,         11, SNORLAX
	map_mons POWER_PLANT,      14, ZAPDOS
	db -1

; The cave side room's scenery (CaveSubroomPatchSprites picks one of these).
MapMonPictures:
	db SPRITE_LAPRAS,   LAPRAS
	db SPRITE_SEEL,     SEEL
	db SPRITE_CLEFAIRY, CLEFAIRY
	db SPRITE_MACHOP,   MACHOP
	db SPRITE_MACHOKE,  MACHOKE
	db SPRITE_CUBONE,   CUBONE
	db SPRITE_DELIBIRD, KRABBY ; no Delibird species: Krabby stands in for its red palette
	db SPRITE_WOBBUFFET, ZUBAT ; no Wobbuffet species: Zubat stands in for its blue palette
	db 0

; CGB only (the caller has checked). Clobbers everything.
SetMapMonColors::
	xor a
	ld [wMapMonColors], a
	ld [wMapMonColors + 1], a
	ldh a, [hCurMap]
	ld c, a
	ld hl, MapMonTable
.find
	ld a, [hli]
	cp -1
	ret z
	cp c
	ld a, [hli] ; its number of Pokemon; flags still from cp c
	jr z, .found
	add a
	add l
	ld l, a
	jr nc, .find
	inc h
	jr .find
.found
	ld b, a
.loop
	ld a, [hli]
	ld c, a ; sprite slot
	ld a, [hli]
	ld d, a ; species, or where to find it
	push bc
	push hl
	call .colorOne
	pop hl
	pop bc
	dec b
	jr nz, .loop
	ret

; c = sprite slot, d = the table's species byte.
.colorOne
	; A slot with picture 0 does not exist (the other floor's objects, an
	; encounter that was not rolled).
	ld a, c
	swap a
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	ld a, [hl] ; [x#SPRITESTATEDATA1_PICTUREID]
	and a
	ret z
	ld e, 0 ; MON_CATCH_RATE bits: an ordinary mon
	inc d
	jr z, .boss ; MAP_MON_BOSS
	inc d
	jr z, .optional ; MAP_MON_OPTIONAL
	dec d
	dec d
	jr nz, .gotMon
; MAP_MON_PICTURE
	ld b, a
	ld hl, MapMonPictures
.picture
	ld a, [hli]
	and a
	ret z
	cp b
	ld a, [hli]
	jr nz, .picture
	ld d, a
	jr .gotMon
.boss
	; The bytes its battle starts from (home/trainers.asm), so the color always
	; names the Pokemon you fight.
	ld a, [wRoguePokemonForm1]
	ASSERT FORM_SHIFT == 5
	rrca
	rrca
	rrca
	and FORM_MASK
	ld e, a
	ld a, [wRoguePokemon1]
	ld d, a
	jr .gotMon
.optional
	ld a, [wOptionalEncounterSpecies]
	; Always a special form, whose flags and types are only set when its battle
	; starts (optional_encounter.asm), so take the palette battle will give it from
	; a Pokemon that has it: the Ice Onix and Snorlax are blue, the pink Butterfree
	; and the Psychic Psyduck line pink.
	ld d, ZUBAT
	cp ONIX
	jr z, .gotMon
	cp SNORLAX
	jr z, .gotMon
	ld d, BUTTERFREE
	ld e, 1 << BIT_SPECIAL_FORM
.gotMon
	ld a, d
	and a
	ret z
	push bc
	ld a, [wPokedexNum]
	push af
	add sp, -(MON_CATCH_RATE + 1) ; as much of a mon struct as GetMonColor reads
	ld hl, sp + MON_CATCH_RATE
	ld [hl], e
	ld hl, sp + MON_SPECIES
	ld [hl], d
	ld d, h
	ld e, l
	farcall GetMonColor ; e = PAL_*MON id
	add sp, MON_CATCH_RATE + 1
	pop af
	ld [wPokedexNum], a
	pop bc
	ld a, c
	swap a
	ld l, a
	ld h, HIGH(wSpriteStateData1)
	ld a, [hl] ; its sheet again
	push bc
	call AddSheetShading
	pop bc
; The first palette that is free or already this color and shading.
	ld hl, wMapMonColors
	ld b, MAP_MON_OBJ_PAL
.palette
	ld a, [hl]
	and a
	jr z, .take
	cp e
	jr z, .gotPalette
	inc hl
	inc b
	ld a, b
	cp MAP_MON_OBJ_PAL + NUM_MAP_MON_OBJ_PALS
	jr c, .palette
	ret ; both taken: it keeps the map's color
.take
	ld [hl], e
.gotPalette
	ld a, b
	ld b, 0
	ld hl, wBallRarityPal
	add hl, bc
	ld [hl], a
	ret
