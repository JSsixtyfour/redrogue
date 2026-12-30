DEF w2GBCBasePalPointers          EQU $D000 ; NUM_ACTIVE_PALS * 2 = 8 bytes
DEF w2GBCPal                      EQU $D008 ; PAL_SIZE = 8 bytes
DEF w2LastBGP                     EQU $D010 ; 1 byte
DEF w2LastOBP0                    EQU $D011 ; 1 byte
DEF w2LastOBP1                    EQU $D012 ; 1 byte
DEF w2BGPPalsBuffer               EQU $D013 ; NUM_ACTIVE_PALS * PAL_SIZE = 32 bytes
DEF w2UpdateGBCPal_Index          EQU $D033 ; 1 byte
DEF w2GBCColorControl             EQU $D034 ; 1 byte
DEF w2GBCFlags	                  EQU $D035 ; 1 byte has to do with a bunch of menu spacing and stuff
; bit 3: LoadCurrentMapView is being called during player movement - GBCnote--> added this
; bit 4: Menus in the cable club are being displayed - GBCnote--> added this
; bit 5: 60fps option flag, wUnusedD721 bit 4
DEF w2MapViewHLPointer			EQU $d0fa	;wram bank 2 backup. 2 bytes
DEF w2CurMap					EQU $d0fc
DEF w2CurMapTileset				EQU $d0fd
DEF w2MapViewVRAMPointer		EQU $d0fe	;wram bank 2 backup. 2 bytes
DEF w2BGMapAttributes 			EQU $d100 	;In wram bank 2 (GBC only). This is 1024 bytes (32 by 32).

; The small dynamic-palette workspace was moved to WRAM bank 2 for Red Rogue.
; Keep Shin Red's original names as aliases so the imported palette engine can
; be audited independently of that placement change.
DEF wGBCBasePalPointers EQU w2GBCBasePalPointers
DEF wGBCPal             EQU w2GBCPal
DEF wLastBGP            EQU w2LastBGP
DEF wLastOBP0           EQU w2LastOBP0
DEF wLastOBP1           EQU w2LastOBP1
DEF wBGPPalsBuffer      EQU w2BGPPalsBuffer
DEF NUM_ACTIVE_PALS     EQU 4
DEF w2GBCFullPalBuffer			EQU $d500	;secondary buffer that is 128 bytes
DEF w3GBCFullPalBuffer			EQU $d500	;fade working copy in WRAM bank 3

DEF END_OF_OVERWORLD_TILES 		EQU $60		;This is 1 plus the value of the last overworld tile.
DEF BG_MAP_WIDTH  EQU 32
DEF BG_MAP_HEIGHT EQU 32
; DMGPalToGBCPal
DEF CONVERT_BGP  EQU 0
DEF CONVERT_OBP0 EQU 1
DEF CONVERT_OBP1 EQU 2

MACRO GBCEnh_Dark1
		dw (11 << 10 | 5 << 5 | 7)
ENDM
MACRO GBCEnh_Dark2
		dw (6 << 10 | 3 << 5 | 3)
ENDM

MACRO GBCEnh_Black
		dw (3 << 10 | 3 << 5 | 3)
ENDM
MACRO GBCEnh_White
		dw (31 << 10 | 31 << 5 | 31)
ENDM

const_def
	const PAL_ENH_OVW_RED     	; $00
	const PAL_ENH_OVW_PINK  	; $01
	const PAL_ENH_OVW_PURPLE 	; $02
	const PAL_ENH_OVW_GRAY   	; $03
	const PAL_ENH_OVW_GREEN    	; $04
	const PAL_ENH_OVW_YELLOW  	; $05
	const PAL_ENH_OVW_BROWN    	; $06
	const PAL_ENH_OVW_BLUE  	; $07
   

GBCEnhancedOverworldPalettes:	
	; PAL_ENH_OVW_RED     	; $00
	GBCEnh_White
	RGB 31, 10,  0
	RGB 21,  0,  0
	GBCEnh_Black
	
	; PAL_ENH_OVW_PINK  	; $01
	GBCEnh_White
	RGB 31, 15, 18
	RGB 31,  0,  6
	GBCEnh_Black

	; PAL_ENH_OVW_PURPLE 	; $02
	GBCEnh_White
	RGB 25, 15, 31
	RGB 19,  0, 22
	GBCEnh_Black

	; PAL_ENH_OVW_GRAY   	; $03
	GBCEnh_White
	RGB 20, 23, 10
	RGB 11, 11,  5
	GBCEnh_Black

	; PAL_ENH_OVW_GREEN    	; $04
	GBCEnh_White
	RGB 17, 31, 11
	RGB  1, 22,  6
	GBCEnh_Black
	
	; PAL_ENH_OVW_YELLOW  	; $05
	GBCEnh_White
	RGB 31, 31,  0
	RGB 28, 14,  0
	GBCEnh_Black

	; PAL_ENH_OVW_BROWN    	; $06
	GBCEnh_White
	RGB 22, 16,  5
	RGB 15,  7,  3
	GBCEnh_Black

	; PAL_ENH_OVW_BLUE  	; $07
	GBCEnh_White
	RGB 12, 14, 31
	RGB  0,  1, 25
	GBCEnh_Black


	
GBCEnhancedOverworldPalettes_ColdCavern:	;just used for seafoam islands for aesthetic
	; PAL_ENH_OVW_RED     	; $00
	GBCEnh_White
	RGB 31, 10,  0
	RGB 21,  0,  0
	GBCEnh_Black
	
	; PAL_ENH_OVW_PINK  	; $01
	GBCEnh_White
	RGB 31, 15, 18
	RGB 31,  0,  6
	GBCEnh_Black

	; PAL_ENH_OVW_PURPLE 	; $02
	GBCEnh_White
	RGB 25, 15, 31
	RGB 19,  0, 22
	GBCEnh_Black

	; PAL_ENH_OVW_GRAY   	; $03
	GBCEnh_White
	RGB $12, $12, $18
	RGB $A, $A,  $F
	GBCEnh_Black

	; PAL_ENH_OVW_GREEN    	; $04
	GBCEnh_White
	RGB 17, 31, 11
	RGB  1, 22,  6
	GBCEnh_Black
	
	; PAL_ENH_OVW_YELLOW  	; $05
	GBCEnh_White
	RGB 31, 31,  0
	RGB 28, 14,  0
	GBCEnh_Black

	; PAL_ENH_OVW_BROWN    	; $06
	GBCEnh_White
	RGB $10, $5, $16
	RGB $7, $3,  $F
	GBCEnh_Black

	; PAL_ENH_OVW_BLUE  	; $07
	GBCEnh_White
	RGB 12, 14, 31
	RGB  0,  1, 25
	GBCEnh_Black


	
GBCEnhancedOverworldPalettes_DarkCavern:	;palette set used for darkened areas like Rock Tunnel

	; PAL_ENH_OVW_RED     	; $00
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2
	
	; PAL_ENH_OVW_PINK  	; $01
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2

	; PAL_ENH_OVW_PURPLE 	; $02
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2

	; PAL_ENH_OVW_GRAY   	; $03
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2

	; PAL_ENH_OVW_GREEN    	; $04
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2
	
	; PAL_ENH_OVW_YELLOW  	; $05
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2

	; PAL_ENH_OVW_BROWN    	; $06
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2

	; PAL_ENH_OVW_BLUE  	; $07
	GBCEnh_White
	GBCEnh_Dark1
	GBCEnh_Dark1
	GBCEnh_Dark2


; 2B (2026-09-22): the Procedural Forest's two seasonal variants. Both are the
; DEFAULT set with only PAL_ENH_OVW_GREEN (register 4) replaced - that is the
; register PalSettings_FOREST assigns to the tree tiles
; (data/gfx/overworld_tile_palettes.asm), and it is the only thing that
; changes between the two. Colours are the "day" row of maps/springtrees2.pal
; and maps/falltrees2.pal, transcribed by hand (those files are pokecrystal
; morn/day/nite blocks with no INCBIN anywhere and no tool that reads them).
GBCEnhancedOverworldPalettes_ForestSpring:
	; PAL_ENH_OVW_RED     	; $00
	GBCEnh_White
	RGB 31, 10,  0
	RGB 21,  0,  0
	GBCEnh_Black

	; PAL_ENH_OVW_PINK  	; $01
	GBCEnh_White
	RGB 31, 15, 18
	RGB 31,  0,  6
	GBCEnh_Black

	; PAL_ENH_OVW_PURPLE 	; $02
	GBCEnh_White
	RGB 31, 18, 24 ; private tree palette, source cherry middle shades
	RGB 19,  8, 12
	GBCEnh_Black

	; PAL_ENH_OVW_GRAY   	; $03
	GBCEnh_White
	RGB 20, 23, 10
	RGB 11, 11,  5
	GBCEnh_Black

	; PAL_ENH_OVW_GREEN $04 - grass stays green; trees now use private slot 2
	GBCEnh_White
	RGB 17, 31, 11
	RGB  1, 22,  6
	; Colour 3 was the .pal file's RGB 6,0,0 (dark red). Every screen-black hold
	; (rBGP = $FF) shows each palette's colour 3, so the trees - most of the
	; Forest - flashed dark red for ~6 frames before every reveal (measured
	; 2026-09-24). The shared near-black keeps the hold black; outlines barely change.
	GBCEnh_Black

	; PAL_ENH_OVW_YELLOW  	; $05
	GBCEnh_White
	RGB 31, 31,  0
	RGB 28, 14,  0
	GBCEnh_Black

	; PAL_ENH_OVW_BROWN    	; $06
	GBCEnh_White
	RGB 22, 16,  5
	RGB 15,  7,  3
	GBCEnh_Black

	; PAL_ENH_OVW_BLUE  	; $07
	GBCEnh_White
	RGB 12, 14, 31
	RGB  0,  1, 25
	GBCEnh_Black

GBCEnhancedOverworldPalettes_ForestFall:
	; PAL_ENH_OVW_RED     	; $00
	GBCEnh_White
	RGB 31, 10,  0
	RGB 21,  0,  0
	GBCEnh_Black

	; PAL_ENH_OVW_PINK  	; $01
	GBCEnh_White
	RGB 31, 15, 18
	RGB 31,  0,  6
	GBCEnh_Black

	; PAL_ENH_OVW_PURPLE 	; $02
	GBCEnh_White
	RGB 25, 15, 31
	RGB 19,  0, 22
	GBCEnh_Black

	; PAL_ENH_OVW_GRAY   	; $03
	GBCEnh_White
	RGB 20, 23, 10
	RGB 11, 11,  5
	GBCEnh_Black

	; PAL_ENH_OVW_GREEN    	; $04 - fall trees, orange leaves (2026-10-06, was maps/falltrees2.pal's day row)
	GBCEnh_White
	RGB 17, 31, 11
	RGB 31, 2,  0
	GBCEnh_Black ; was RGB 6,0,0 - see the spring row above

	; PAL_ENH_OVW_YELLOW  	; $05
	GBCEnh_White
	RGB 31, 31,  0
	RGB 28, 14,  0
	GBCEnh_Black

	; PAL_ENH_OVW_BROWN    	; $06
	GBCEnh_White
	RGB 22, 16,  5
	RGB 15,  7,  3
	GBCEnh_Black

	; PAL_ENH_OVW_BLUE  	; $07
	GBCEnh_White
	RGB 12, 14, 31
	RGB  0,  1, 25
	GBCEnh_Black

; 2B (2026-09-22): PLACEHOLDER red alt set for the Procedural Facility's coin
; flip and for Pokemon Mansion (both use the FACILITY/MANSION tilesets, whose
; PalSettings_* tables lean hardest on PAL_ENH_OVW_GRAY (register 3, walls and
; floor) and PAL_ENH_OVW_BROWN (register 6)). Recolours those two registers red
; (2026-10-06, tuned in tools/palette_preview.py's editor); everything else is
; DEFAULT verbatim, same minimal-diff shape as the Cave's ColdCavern set above.
; Default environmental colors with only unused FOREST slot 2 recolored.
GBCEnhancedOverworldPalettes_ForestWinter:
	GBCEnh_White
	RGB 31, 10,  0
	RGB 21,  0,  0
	GBCEnh_Black
	GBCEnh_White
	RGB 31, 15, 18
	RGB 31,  0,  6
	GBCEnh_Black
	GBCEnh_White
	RGB 10, 23, 22 ; source evergreen middle shades
	RGB  1, 10,  9
	GBCEnh_Black
	GBCEnh_White
	RGB 20, 23, 10
	RGB 11, 11,  5
	GBCEnh_Black
	GBCEnh_White
	RGB 17, 31, 11
	RGB  1, 22,  6
	GBCEnh_Black
	GBCEnh_White
	RGB 31, 31,  0
	RGB 28, 14,  0
	GBCEnh_Black
	GBCEnh_White
	RGB 22, 16,  5
	RGB 15,  7,  3
	GBCEnh_Black
	GBCEnh_White
	RGB 12, 14, 31
	RGB  0,  1, 25
	GBCEnh_Black

GBCEnhancedOverworldPalettes_FacilityRed:
	; PAL_ENH_OVW_RED     	; $00
	GBCEnh_White
	RGB 31, 10,  0
	RGB 21,  0,  0
	GBCEnh_Black

	; PAL_ENH_OVW_PINK  	; $01
	GBCEnh_White
	RGB 31, 15, 18
	RGB 31,  0,  6
	GBCEnh_Black

	; PAL_ENH_OVW_PURPLE 	; $02
	GBCEnh_White
	RGB 25, 15, 31
	RGB 19,  0, 22
	GBCEnh_Black

	; PAL_ENH_OVW_GRAY   	; $03 - red walls/floor, was khaki-gray
	GBCEnh_White
	RGB 20,  4,  4
	RGB 25,  3,  5
	GBCEnh_Black

	; PAL_ENH_OVW_GREEN    	; $04
	GBCEnh_White
	RGB 17, 31, 11
	RGB  1, 22,  6
	GBCEnh_Black

	; PAL_ENH_OVW_YELLOW  	; $05
	GBCEnh_White
	RGB 31, 31,  0
	RGB 28, 14,  0
	GBCEnh_Black

	; PAL_ENH_OVW_BROWN    	; $06 - red-brown
	GBCEnh_White
	RGB 22,  5,  7
	RGB 15,  7,  3
	GBCEnh_Black

	; PAL_ENH_OVW_BLUE  	; $07
	GBCEnh_White
	RGB 12, 14, 31
	RGB  0,  1, 25
	GBCEnh_Black


; ---------------------------------------------------------------------------
; Phase 4b: base palette set selection
; ---------------------------------------------------------------------------
; Enhanced colour is two-level: a per-tileset PalSettings_* table decides WHICH
; of the 8 BG registers a tile draws from, and one of the 64-byte base sets
; above decides what colours those 8 registers hold. Until now the choice of
; base set was 16 hardcoded lines living inside .ReadMasterPals - a Seafoam
; map-ID range plus one wMapPalOffset == 6 test - re-evaluated on all 64 colours
; of every single rebuild.
;
; It is now an INDEX, resolved once per palette command into wEnhBasePalSet by
; ResolveEnhancedBasePalSet below, and .ReadMasterPals just indexes this table.
; Two reasons, both load-bearing:
;
;  1. The procedural stages pick their variant from a byte in SRAM. Reading SRAM
;     64 times per rebuild would mean 64 enable/select/read/disable dances
;     inside the palette inner loop, and every one of them is a chance to hit
;     the "SRAM left disabled, or rRAMB left on the wrong bank, across a call"
;     trap this project has already been bitten by twice (PROC_GEN_NOTES.md).
;     Once per palette command, there is exactly one such dance to audit.
;  2. It is strictly FASTER than what it replaces: the map compares leave the
;     64-iteration inner loop entirely.
;
; Adding a base set in Phase 4c/4d = write its 64-byte table above, add a dw
; here, bump ENH_BASE_SET_COUNT, add the variant row to that stage's
; Proc*PalSets. That is the whole contract.
;
; SAME-BANK REQUIREMENT: .ReadMasterPals reads through these pointers with a
; plain `ld a, [hli]`, so every table they point at must live in this bank
; alongside this one. MEASURED 2026-09-16, do not infer it from main.asm: this
; file lands in ROMX bank $2C, SECTION "Relocated HOME Routines", NOT in the
; "rogue" section that encloses its INCLUDE line - a file earlier in that
; include run opens its own SECTION. Bank $2C had 742 bytes free after Phase
; 4a/4b, room for ~11 more 64-byte base sets. A base set moved to another bank
; would read whatever happens to be mapped there and assemble perfectly clean.
EnhBasePalSetPointers:
	dw GBCEnhancedOverworldPalettes             ; ENH_BASE_DEFAULT
	dw GBCEnhancedOverworldPalettes_ColdCavern  ; ENH_BASE_COLD
	dw GBCEnhancedOverworldPalettes_DarkCavern  ; ENH_BASE_DARK
	dw GBCEnhancedOverworldPalettes_ForestSpring ; ENH_BASE_FOREST_SPRING
	dw GBCEnhancedOverworldPalettes_ForestFall   ; ENH_BASE_FOREST_FALL
	dw GBCEnhancedOverworldPalettes_FacilityRed  ; ENH_BASE_FACILITY_RED
	dw GBCEnhancedOverworldPalettes_ForestWinter ; ENH_BASE_FOREST_WINTER
EnhBasePalSetPointers_End:

DEF ENH_BASE_DEFAULT       EQU 0
DEF ENH_BASE_COLD          EQU 1
DEF ENH_BASE_DARK          EQU 2
DEF ENH_BASE_FOREST_SPRING EQU 3
DEF ENH_BASE_FOREST_FALL   EQU 4
DEF ENH_BASE_FACILITY_RED  EQU 5
DEF ENH_BASE_FOREST_WINTER EQU 6
DEF ENH_BASE_SET_COUNT EQU 7

ASSERT (EnhBasePalSetPointers_End - EnhBasePalSetPointers) / 2 == ENH_BASE_SET_COUNT, \
	"ENH_BASE_SET_COUNT does not match EnhBasePalSetPointers; .ReadMasterPals would index past the table"

; Variant byte -> base set, per stage. The variant is what the run rolled and
; what the SGB/DMG path in SetPal_Overworld also reads; the base set is a
; CGB-only implementation detail. Keeping them separate is what lets both colour
; systems key off one SRAM byte without the generator knowing about either.
ProcCavePalSets:
	db ENH_BASE_DEFAULT   ; sProcCavePalette 0 - ordinary cavern
	db ENH_BASE_COLD      ; 1 - cold/blue cavern, reusing the Seafoam set
	; A third row selecting ENH_BASE_DARK was built and then CUT 2026-09-16.
	; ENH_BASE_DARK is the Rock Tunnel set: it crushes every mid-tone to
	; near-black and is meant for a room you are supposed to need Flash in, so
	; as a cave you have to navigate normally it was unreadable. The base set
	; itself stays in EnhBasePalSetPointers above - it is still reachable
	; through the wMapPalOffset selector - it is just not a cave variant.
	; To add a variant here: append a db, bump PROC_CAVE_PAL_COUNT in
	; constants/palette_constants.asm, widen the roll in PCPreloadCave, and add
	; the matching SGB case in ProcCaveOverworldPalette (engine/gfx/palettes.asm).
	; The ASSERT below catches the
	; count if you forget it.
ProcCavePalSets_End:
; PROC_CAVE_PAL_COUNT lives in constants/palette_constants.asm, not here: the
; SGB/DMG path in engine/gfx/palettes.asm range-checks the same variant byte
; against the same number, and two copies of it would be free to drift apart.

ASSERT ProcCavePalSets_End - ProcCavePalSets == PROC_CAVE_PAL_COUNT, \
	"PROC_CAVE_PAL_COUNT does not match ProcCavePalSets; the range check would let a bad variant through"

ProcForestPalSets:
	db ENH_BASE_FOREST_SPRING ; sProcForestPalette 0
	db ENH_BASE_FOREST_FALL   ; 1
	db ENH_BASE_DEFAULT       ; 2 - ordinary green trees
	db ENH_BASE_FOREST_WINTER ; 3 - appended winter
ProcForestPalSets_End:

ASSERT ProcForestPalSets_End - ProcForestPalSets == PROC_FOREST_PAL_COUNT, \
	"PROC_FOREST_PAL_COUNT does not match ProcForestPalSets; the range check would let a bad variant through"

ProcFacilityPalSets:
	db ENH_BASE_DEFAULT      ; sProcFacilityPalette 0 - PowerPlant
	db ENH_BASE_FACILITY_RED ; 1 - Mansion
ProcFacilityPalSets_End:

ASSERT ProcFacilityPalSets_End - ProcFacilityPalSets == PROC_FACILITY_PAL_COUNT, \
	"PROC_FACILITY_PAL_COUNT does not match ProcFacilityPalSets; the range check would let a bad variant through"

; Resolve the base palette set for the current map into wEnhBasePalSet.
;
; Called once per palette command from LoadEnhancedOverworldPaletteCommand,
; BEFORE TransferGBCEnhancedOverworldPalettes rebuilds the 64-colour buffer.
; That ordering is the single thing to re-check if a variant ever shows the
; PREVIOUS map's colours for a frame: resolve must precede the rebuild, and
; every other rebuild path (fades via UpdateEnhancedGBCPal_*, the options-menu
; gamma change via func_gamma.asm) happens on a map whose palette command has
; already run, so the cached index is still the right one.
;
; Clobbers a, b, c, hl. Runs in ordinary WRAM bank 1.
ResolveEnhancedBasePalSet::
	ld b, ENH_BASE_DEFAULT
	ld a, [hCurMap]
	cp SEAFOAM_ISLANDS_1F
	jr z, .cold
	cp SEAFOAM_ISLANDS_B1F
	jr c, .notSeafoam
	cp SEAFOAM_ISLANDS_B4F + 1
	jr c, .cold
.notSeafoam
	; Vanilla's darkened-area selector. Kept wired even though nothing in Red
	; Rogue writes wMapPalOffset non-zero, so an imported map that does still
	; behaves. The Cave reaches the same set through its own variant instead.
	ld a, [wMapPalOffset]
	cp 6
	jr nz, .notDark
	ld b, ENH_BASE_DARK
	jr .store
.notDark
	ld a, [hCurMap]
	cp PROCEDURAL_CAVE_1
	jr z, .procCave
	cp PROCEDURAL_CAVE_SUBROOM
	jr z, .procCave ; same latched parent theme, including reloads and Continue
	cp PROCEDURAL_FOREST
	jr z, .procForest
	cp PROCEDURAL_FOREST_GROTTO
	jr z, .procForest
	cp PROCEDURAL_FACILITY
	jr z, .procFacility
	cp MAHOGANY_GYM ; always winter, matching LoadProcForestTreeTiles
	jr z, .winter
	; Pokemon Mansion is not rolled - it always gets the same warm set the
	; Facility's coin flip uses for its own "Mansion" result. Four explicit
	; compares because the map IDs are not contiguous ($A5, then $D6-$D8).
	cp POKEMON_MANSION_1F
	jr z, .mansion
	cp POKEMON_MANSION_2F
	jr z, .mansion
	cp POKEMON_MANSION_3F
	jr z, .mansion
	cp POKEMON_MANSION_B1F
	jr z, .mansion
	jr .store
.cold
	ld b, ENH_BASE_COLD
.store
	ld a, b
	ld [wEnhBasePalSet], a
	ret

.mansion
	ld b, ENH_BASE_FACILITY_RED
	jr .store

.winter
	ld b, ENH_BASE_FOREST_WINTER
	jr .store

.procCave
	ld a, BANK(sProcCavePalette)
	ld hl, sProcCavePalette
	call ReadProcPaletteVariant
	cp PROC_CAVE_PAL_COUNT
	jr nc, .store          ; $ff on a save that predates the field, or any
	                       ; out-of-range value, keeps ENH_BASE_DEFAULT
	ld hl, ProcCavePalSets
	add l
	ld l, a
	adc h
	sub l
	ld h, a
	ld b, [hl]
	jr .store

.procForest
	ld a, BANK(sProcForestPalette)
	ld hl, sProcForestPalette
	call ReadProcPaletteVariant
	cp PROC_FOREST_PAL_COUNT
	jr nc, .store
	ld hl, ProcForestPalSets
	add l
	ld l, a
	adc h
	sub l
	ld h, a
	ld b, [hl]
	jr .store

.procFacility
	ld a, BANK(sProcFacilityPalette)
	ld hl, sProcFacilityPalette
	call ReadProcPaletteVariant
	cp PROC_FACILITY_PAL_COUNT
	jr nc, .store
	ld hl, ProcFacilityPalSets
	add l
	ld l, a
	adc h
	sub l
	ld h, a
	ld b, [hl]
	jr .store

; Read one procedural stage's palette-variant byte out of SRAM.
; INPUT:  a = its SRAM bank, hl = its address.
; OUTPUT: a = the byte. SRAM is closed again and rBMODE is back to simple.
; Deliberately the same open/read/close shape as ReadOverworldPaletteVariant
; in engine/gfx/palettes.asm (the SGB-side twin, in another bank), down to the
; rBMODE dance, so there is one pattern to audit rather than two that drift apart.
ReadProcPaletteVariant:
	ld c, a
	ld a, RAMG_SRAM_ENABLE
	ld [rRAMG], a
	ld a, BMODE_ADVANCED
	ld [rBMODE], a
	ld a, c
	ld [rRAMB], a
	ld a, [hl]
	ld c, a
	ld a, BMODE_SIMPLE
	ld [rBMODE], a
	ASSERT RAMG_SRAM_DISABLE == BMODE_SIMPLE
	ld [rRAMG], a
	ld a, c
	ret



PalSettings_TownSpecialPal:
	db	PAL_ENH_OVW_PURPLE	;	PALLET_TOWN,		; $00
	db	PAL_ENH_OVW_GREEN	;	VIRIDIAN_CITY,		; $01
	db	PAL_ENH_OVW_GRAY	;	PEWTER_CITY,		; $02
	db	PAL_ENH_OVW_BLUE	;	CERULEAN_CITY,		; $03
	db	PAL_ENH_OVW_PURPLE	;	LAVENDER_TOWN,		; $04
	db	PAL_ENH_OVW_RED		;	VERMILION_CITY,		; $05
	db	PAL_ENH_OVW_GREEN	;	CELADON_CITY,		; $06
	db	PAL_ENH_OVW_PINK	;	FUCHSIA_CITY,		; $07
	db	PAL_ENH_OVW_RED		;	CINNABAR_ISLAND,	; $08
	db	PAL_ENH_OVW_BLUE	;	INDIGO_PLATEAU,		; $09
	db	PAL_ENH_OVW_YELLOW	;	SAFFRON_CITY,		; $0A

	

;This copies everything in wTileMap to w2BGMapAttributes in wram bank 2
;It also converts all the tile values to BG Map Attribute palettes
;Clobbers BC, HL, and DE
;This function is in the same spirit as LoadCurrentMapView, but for GBC color pals instead of tiles
LoadEnhancedOverworldPaletteCommand::
	ld a, SET_PAL_OVERWORLD
	ld [wDefaultPaletteCommand], a
	; Transient counterpart to the saved Enhanced Colors option. Palette update
	; hooks and smooth fades use this bit to select the enhanced CGB buffers.
	ld hl, wRogueFlagsBitfield2
	set 3, [hl]
	; Red Rogue relocated ShinRed's full palette buffer to WRAM bank 2. The
	; existing map-loading path already builds and transfers attributes. Select
	; bank 2 only for the palette build and prevent VBlank from observing the
	; temporary bank. Do not invoke ShinRed's full attribute HDMA path here: its
	; stack/audio assumptions do not survive Red Rogue's banked-WRAM adaptation.
	; Palette conversion treats the DMG palette registers as shade maps:
	; UpdateEnhancedGBCPal_BGP passes `ld de, rBGP` into .ReadMasterPals, so the
	; live register selects which entry of each base palette a colour resolves to.
	;
	; This used to force rBGP/rOBP0/rOBP1 from FadePal4 right here, to compensate
	; for Oak's final fade leaving them whited out. That normalization is gone,
	; and the same three writes now happen once at the end of the intro instead
	; (see the end of OakSpeech in engine/movie/oak_speech/oak_speech.asm).
	;
	; Forcing them here was actively harmful: honouring rBGP is what makes a
	; white-out survive a palette command. With rBGP = $00 every colour resolves
	; to shade 0, which is GBCEnh_White in all three base tables, so the screen
	; correctly stays white until whoever whited it out fades back in. Stomping
	; the register instead wrote real colours straight into CGB palette RAM,
	; which is what the hardware draws from, so the screen was revealed early.
	; That caused two separate confirmed bugs: the transition garbage on menu
	; exit (the redraw became visible mid-transfer), and the post-battle white
	; flash (MapEntryAfterBattle's GBFadeInFromWhite ran on an already-revealed
	; screen, yanking it back to white and ramping in). ShinRed's own
	; .enhancedGBCOverworld has no rBGP write at all; this matches it.
	; Phase 4b: pick this map's base palette set before anything rebuilds the
	; 64-colour buffer from it. MUST stay above the Transfer call - that call
	; is what does the rebuild.
	call ResolveEnhancedBasePalSet
	call TransferGBCEnhancedOverworldPalettes
	call TransferGBCEnhancedBGMapAttributes
	ret

; Both full redraw and scrolling select the same map/season-scoped table.
; Initial map attributes precede the palette command, so wEnhBasePalSet still
; names the previous map here. Read the latched season, not that stale cache.
GetOverworldTilePalPointer:
	ld a, [w2CurMap]
	cp MAHOGANY_GYM ; always winter, matching ResolveEnhancedBasePalSet
	jr z, .trees
	cp PROCEDURAL_FOREST
	jr z, .forest
	cp PROCEDURAL_FOREST_GROTTO
	jr nz, .normal
.forest
	ld a, BANK(sProcForestPalette)
	ld hl, sProcForestPalette
	call ReadProcPaletteVariant
	and a
	jr z, .trees
	cp 3 ; appended winter
	jr nz, .normal
.trees
	ld hl, PalSettings_SeasonalForest
	ret
.normal
	ld a, [w2CurMapTileset]
	ld c, a
	ld b, 0
	ld hl, OverworldTilePalPointers
	add hl, bc
	add hl, bc
	ld a, [hli]
	ld b, a
	ld h, [hl]
	ld l, b
	ret

MakeOverworldBGMapAttributes::
;only do the attributes when walking around, not during a menu or text since that will mess up the settings
	ld a, [hAutoBGTransferEnabled]
	and a
	ret nz
.endAutoBGTransferFlag
;only for GBC and only if option is active
	ld a, [hGBC]
	and a
	ret z
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	ret z
	

	ld a, [wMapViewVRAMPointer]
	ld b, a
	ld a, [wMapViewVRAMPointer+1]
	ld c, a
.jump_in	;label used for being called from other functions
	ld a, [hCurMap]
	ld d, a
	ld a, [wCurMapTileset]
	ld e, a
	
	di	;disable the interrupts while messing around in the other wram bank since a bunch of stuff runs during vblank

	ld a, 2
	ldh [rSVBK], a		;explicitly select WRAM bank 2
	
	ld a, b
	ld [w2MapViewVRAMPointer], a
	ld a, c
	ld [w2MapViewVRAMPointer+1], a
	ld a, d
	ld [w2CurMap], a
	ld a, e
	ld [w2CurMapTileset], a
	
	ld hl, hUILayoutFlags
	bit 3, [hl]
	jp nz, MakeOverworldBGMapAttributes_RolColUpdate	

;back up the stack pointer
	ld hl, sp + 0
	ld a, h
	ld [hSPTemp], a
	ld a, l
	ld [hSPTemp + 1], a ; save stack pinter
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
;copy wTileMap to w2BGMapAttributes
	ld hl, wTileMap
	ld sp, hl
	ld hl, w2BGMapAttributes - vBGMap0
	ld a, [w2MapViewVRAMPointer]
	ld c, a
	ld a, [w2MapViewVRAMPointer+1]
	ld b, a
	add hl, bc
	

	ld b, SCREEN_HEIGHT 	;tile map height
.w2ramCopyLoop_Y
	ld a, h
	ld [w2MapViewHLPointer], a
	ld a, l
	ld [w2MapViewHLPointer+1], a
	ld c, SCREEN_WIDTH	;tile map width
.w2ramCopyLoop_X
	pop de
	ld a, e
	ld [hli], a
	ld a, d
	ld [hl], a
	ld a, l
	and $1f
	cp $1f
	jr c, .w2ramCopyLoop_X_nowrap
	ld a, l
	sub BG_MAP_WIDTH
	ld l, a
	ld a, h
	sbc 0
	ld h, a
.w2ramCopyLoop_X_nowrap	
	inc hl
	dec c
	dec c
	jr nz, .w2ramCopyLoop_X

	ld a, [w2MapViewHLPointer+1]
	add BG_MAP_WIDTH
	ld l, a
	ld a, [w2MapViewHLPointer]
	adc 0
	cp $d5
	jr c, .w2ramCopyLoop_Y_nowrap
	sub 4
.w2ramCopyLoop_Y_nowrap
	ld h, a
	dec b
	jr nz, .w2ramCopyLoop_Y
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
;restore the stack pointer
	ld a, [hSPTemp]
	ld h, a
	ld a, [hSPTemp + 1]
	ld l, a
	ld sp, hl

; Select the ordinary or private seasonal tile palette table.
	call GetOverworldTilePalPointer

;backup this HL pointer
	ld a, h
	ld [hSPTemp], a
	ld a, l
	ld [hSPTemp+1], a

;now point DE to w2BGMapAttributes
	ld hl, w2BGMapAttributes - vBGMap0
	ld a, [w2MapViewVRAMPointer]
	ld c, a
	ld a, [w2MapViewVRAMPointer+1]
	ld b, a
	add hl, bc
	ld d, h
	ld e, l
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
;Convert the tile values in w2BGMapAttributes to color attribute settings
	ld b, SCREEN_HEIGHT 	;tile map height
.w2ramCopyLoop2_Y

	ld a, d
	ld [w2MapViewHLPointer], a
	ld a, e
	ld [w2MapViewHLPointer+1], a
	ld c, SCREEN_WIDTH	;tile map width
.w2ramCopyLoop2_X
	;get the tileset address pointer
	ld a, [hSPTemp]
	ld h, a
	ld a, [hSPTemp+1]
	ld l, a

	;point to the correct tile
	ld a, [de]

;error trap: tiles past the tileset are text-box tiles and stay gray. DORM
;also owns $60-$78 (constants/tileset_constants.asm), so it gets a table
;lookup there. The branch only runs for tiles >= $60.
	cp END_OF_OVERWORLD_TILES
	jr c, .inTileset
	cp NUM_EXTENDED_TILESET_TILES
	jr nc, .grayTile
	ld a, [w2CurMapTileset]
	cp DORM
	ld a, [de]
	jr z, .inTileset
.grayTile
	ld a, PAL_ENH_OVW_GRAY
	jr .copyColorAttribute
.inTileset
	add l
	ld l, a
	ld a, 0
	adc h
	ld h, a
	
	;get the correct color
	ld a, [hl]
	cp 8
	jr c, .copyColorAttribute
	call .townColor
.copyColorAttribute	
	ld [de], a
	ld a, e
	and $1f
	cp $1f
	jr c, .w2ramCopyLoop2_X_nowrap
	ld a, e
	sub BG_MAP_WIDTH
	ld e, a
	ld a, d
	sbc 0
	ld d, a
.w2ramCopyLoop2_X_nowrap	
	inc de
	dec c
	jr nz, .w2ramCopyLoop2_X

	ld a, [w2MapViewHLPointer+1]
	add BG_MAP_WIDTH
	ld e, a
	ld a, [w2MapViewHLPointer]
	adc 0
	cp $d5
	jr c, .w2ramCopyLoop2_Y_nowrap
	sub 4
.w2ramCopyLoop2_Y_nowrap	
	ld d, a
	dec b
	jr nz, .w2ramCopyLoop2_Y
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.return
;restore the original wram bank and return
	ld a, 1
	ldh [rSVBK], a
	ei	;re-enable interrupts
	ret
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.townColor
	push hl
	push bc
	ld a, [w2CurMap]
	ld c, a
	ld b, 0
	ld hl, PalSettings_TownSpecialPal	
	add hl, bc
	ld a, c
	cp SAFFRON_CITY+1	;set flags
	ld a, [hl]	;get pal value into A
	pop bc
	pop hl
	
	ret c
	ld a, PAL_ENH_OVW_BROWN	;for routes and other such maps
	ret
	
	
;same as above but just for updating the row/column when the player walks
MakeOverworldBGMapAttributes_RolColUpdate:	
	call .getTileset
	ld a, [wSpriteStateData1 + 3]
	cp $01
	jr z, .south
	cp $ff
	jr z, .north
	ld a, [wSpriteStateData1 + 5]
	cp $01
	jr z, .east
	cp $ff
	jr z, .west
	jp MakeOverworldBGMapAttributes.return
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.south
	ld hl, wTileMap + (SCREEN_WIDTH*SCREEN_HEIGHT - 2*SCREEN_WIDTH)
	
	;vram should be the $9800 table right now
	;get the pointer offset into BC
	ld a, [w2MapViewVRAMPointer]
	ld c, a
	ld a, [w2MapViewVRAMPointer+1]
	sub $98
	ld b, a
	
	;point to w2BGMapAttributes + offset
	ld de, w2BGMapAttributes
	ld a, c
	add e
	ld e, a
	ld a, b
	adc d
	ld d, a
	
	;point to w2BGMapAttributes + offset + offset to the last two rows of the map view
	ld bc, BG_MAP_WIDTH*(SCREEN_HEIGHT-2)
	ld a, c
	add e
	ld e, a
	ld a, b
	adc d
	cp $d5
	jr c, .south_no_wrap
	sub 4
.south_no_wrap
	ld d, a
	
	call .copyrow
	call .copyrow
	jp MakeOverworldBGMapAttributes.return
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.north
	ld hl, wTileMap
	
	;vram should be the $9800 table right now
	;get the pointer offset into BC
	ld a, [w2MapViewVRAMPointer]
	ld c, a
	ld a, [w2MapViewVRAMPointer+1]
	sub $98
	ld b, a
	
	;point to w2BGMapAttributes + offset
	ld de, w2BGMapAttributes
	ld a, c
	add e
	ld e, a
	ld a, b
	adc d
	ld d, a
	
	call .copyrow
	call .copyrow
	jp MakeOverworldBGMapAttributes.return	
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.east
	ld hl, wTileMap + (SCREEN_WIDTH - 2)
	
	;vram should be the $9800 table right now
	;get the pointer offset into BC
	ld a, [w2MapViewVRAMPointer]
	ld c, a
	ld a, [w2MapViewVRAMPointer+1]
	sub $98
	ld b, a
	
	;point to w2BGMapAttributes + offset
	ld de, w2BGMapAttributes
	ld a, c
	add e
	ld e, a
	ld a, b
	adc d
	ld d, a
	
	;point to w2BGMapAttributes + offset + offset to the last two columns of the map view
	ld a, e
	and %11100000
	ld b, a
	ld a, (SCREEN_WIDTH-2)
	add e
	and %00011111
	or b
	ld e, a
	
	call .copycol
	call .copycol
	jp MakeOverworldBGMapAttributes.return
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.west
	ld hl, wTileMap
	
	;vram should be the $9800 table right now
	;get the pointer offset into BC
	ld a, [w2MapViewVRAMPointer]
	ld c, a
	ld a, [w2MapViewVRAMPointer+1]
	sub $98
	ld b, a
	
	;point to w2BGMapAttributes + offset
	ld de, w2BGMapAttributes
	ld a, c
	add e
	ld e, a
	ld a, b
	adc d
	ld d, a
	
	call .copycol
	call .copycol
	jp MakeOverworldBGMapAttributes.return
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.copyrow	;copy a row from tile map address in HL to map attribute address in DE
	ld c, SCREEN_WIDTH
	push de
.copyrow_loop
	ld a, [hli]
	ld [de], a
	call .convert
	ld a, e
	and $1F
	cp $1F
	jr c, .notRowEnd
	ld a, e
	sub BG_MAP_WIDTH
	ld e, a
	ld a, d
	sbc 0
	ld d, a
.notRowEnd
	inc de
	dec c
	jr nz, .copyrow_loop
	;move to next row
	pop de
	ld a, BG_MAP_WIDTH
	add e
	ld e, a
	ld a, 0
	adc d
	ld d, a
	;account for rows looping back to the top
	cp $D5
	ret c
	sub 4
	ld d, a
	ret
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.copycol	;copy a column from tile map address in HL to map attribute address in DE
	ld c, SCREEN_HEIGHT
	push de
	push hl
.copycol_loop
	ld a, [hl]
	ld [de], a
	call .convert
;increment to the next map view row
	ld a, SCREEN_WIDTH
	add l
	ld l, a
	ld a, 0
	adc h
	ld h, a
;increment to the next BG Map attribute row	
	ld a, BG_MAP_WIDTH
	add e
	ld e, a
	ld a, 0
	adc d
	cp $D5
	jr c, .notColEnd
	sub 4
.notColEnd
	ld d, a
;decrement counter
	dec c
	jr nz, .copycol_loop
;move to next column
	pop hl
	pop de
	inc hl
	ld a, e
	and %11100000
	ld b, a
	inc de
	ld a, e
	and %00011111
	or b
	ld e, a
	ret
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.convert
	push hl
;based on the tileset, point HL to the correct list of BG map attributes for its tiles
	ld a, [hSPTemp]   
	ld h, a
	ld a, [hSPTemp+1]   
	ld l, a
;point to the correct tile
	ld a, [de]
	add l
	ld l, a
	ld a, 0
	adc h
	ld h, a	
;get the correct color
	ld a, [hl]
	cp 8
	jr c, .copyColorAttribute
	call MakeOverworldBGMapAttributes.townColor
.copyColorAttribute	
	ld [de], a
	pop hl
	ret
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;	
.getTileset
; Match full redraws, including the seasonal tree palette on new rows/columns.
	call GetOverworldTilePalPointer
	ld a, l
	ld [hSPTemp+1], a
	ld a, h
	ld [hSPTemp], a
	ret
	
	
	
MakeAndTransferOverworldBGMapAttributes_OpenText::
;only for GBC and only if option is active
	ld a, [hGBC]
	and a
	ret z
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	ret z
;only on the overworld bgmap
	ld a, [wRogueFlagsBitfield2]
	bit 3, a
	ret z
;opening a text box
	ld bc, $0098	;set the MapView offset to zero
	call MakeOverworldBGMapAttributes.jump_in
	ld a, %10 ;only do vBGMap1 space
	ld [hDivideBCDBuffer+2], a
	jp TransferGBCEnhancedBGMapAttributes.vBGMap_selected

MakeAndTransferOverworldBGMapAttributes_CloseText::
	; A CGB save can retain the overworld flag on DMG or SGB.
	; .jump_in skips the attribute builder's hardware and option checks.
	ldh a, [hGBC]
	and a
	ret z
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	ret z
;only on the overworld bgmap
	ld a, [wRogueFlagsBitfield2]
	bit 3, a
	ret z
;closing a text box
	ld a, [wMapViewVRAMPointer]
	ld b, a
	ld a, [wMapViewVRAMPointer+1]
	ld c, a
	call MakeOverworldBGMapAttributes.jump_in	
	ld a, %01 ;only do vBGMap0 space
	ld [hDivideBCDBuffer+2], a
	jp TransferGBCEnhancedBGMapAttributes.vBGMap_selected



;This is called late in VBLANK and transfers the BG Map Attributes for any redrawn rows/columns after RedrawRowOrColumn
GBCEnhancedRedrawRowOrColumn::
    ldh a, [hVblankBackup]
    
    and %11
	jp z, .skip_GBCEnhancedRedrawRowOrColumn
    
    ld a, [wVBlankSavedROMBank]
    
    
	ld a, [hVblankBackup]
	and %00000011
	ld b, a
	ld a, [hVblankBackup]
	and %11111100
	ld [hVblankBackup], a
	
	;only for GBC and only if option is active
	ld a, [hGBC]
	and a
	ret z
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	ret z
	
	;only on the overworld bgmap
	ld a, [wRogueFlagsBitfield2]
	bit 3, a
	ret z

	dec b
	jr nz, .colorRow
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
.colorColumn
	ld a, $1
	ld [rVBK], a	;change to vram bank 1

	ld a, 2
	ldh [rSVBK], a

	ld a, [hRedrawRowOrColumnDest]
	ld e, a
	ld l, a
	ld a, [hRedrawRowOrColumnDest + 1]
	ld d, a
	ld h, a
	ld bc, (w2BGMapAttributes - vBGMap0)
	add hl, bc
	ld c, SCREEN_HEIGHT
.loopCol

.waitVRAMC1
	ldh a, [rSTAT]		
	and %10				
	jr nz, .waitVRAMC1	

	ld a, [hli]
	ld [de], a
	inc de

.waitVRAMC2
	ldh a, [rSTAT]		
	and %10				
	jr nz, .waitVRAMC2	

	ld a, [hl]
	ld [de], a
	ld a, BG_MAP_WIDTH - 1
	add e
	ld e, a
	ld a, BG_MAP_WIDTH - 1
	add l
	ld l, a
	jr nc, .noCarryCol
	inc d
	inc h
.noCarryCol
; the following lines wrap us from bottom to top if necessary
	ld a, h
	cp $D5
	jr c, .noTopWrap
	ld a, $D1
	ld h, a
	ld a, $98
	ld d, a
.noTopWrap
	dec c
	jr nz, .loopCol
.finishColumn
	xor a
	ld [rVBK], a

	ld a, 1
	ldh [rSVBK], a
	ret
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
.colorRow
	ld a, $1
	ld [rVBK], a	;change to vram bank 1

	ld a, 2
	ldh [rSVBK], a

	ld a, [hRedrawRowOrColumnDest]
	ld e, a
	ld l, a
	ld a, [hRedrawRowOrColumnDest + 1]
	ld d, a
	ld h, a
	ld bc, (w2BGMapAttributes - vBGMap0)
	add hl, bc

; draw upper half
	call .DrawHalf

	ld a, [hRedrawRowOrColumnDest]
	ld e, a
	ld l, a
	ld a, [hRedrawRowOrColumnDest + 1]
	ld d, a
	ld h, a
	ld bc, (w2BGMapAttributes - vBGMap0)
	add hl, bc
	ld a, BG_MAP_WIDTH ; width of VRAM background map
	add e
	ld e, a
	ld a, BG_MAP_WIDTH ; width of VRAM background map
	add l
	ld l, a

; draw lower half
	call .DrawHalf

.finishRow
	xor a
	ld [rVBK], a
	ld a, 1
	ldh [rSVBK], a
.skip_GBCEnhancedRedrawRowOrColumn
	ret

.DrawHalf
	ld c, SCREEN_WIDTH / 2
.loopRow
.waitVRAMR1
	ldh a, [rSTAT]		
	and %10				
	jr nz, .waitVRAMR1	

	ld a, [hli]
	ld [de], a
	inc de

.waitVRAMR2
	ldh a, [rSTAT]		
	and %10				
	jr nz, .waitVRAMR2

	ld a, [hli]
	ld [de], a
	inc de
; the following lines wrap us from the right edge to the left edge if necessary
	ld a, e
	and $1f
	jr nz, .noSideWrap
	ld a, e
	sub BG_MAP_WIDTH
	ld e, a
	ld a, d
	sbc 0
	ld d, a
	ld a, l
	sub BG_MAP_WIDTH
	ld l, a
	ld a, h
	sbc 0
	ld h, a
.noSideWrap
	dec c
	jr nz, .loopRow
	ret
	
	

TransferGBCEnhancedBGMapAttributes:
;only for GBC and only if option is active
	ld a, [hGBC]
	and a
	ret z
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	ret z

	ld a, %11
	ld [hDivideBCDBuffer+2], a

.vBGMap_selected
	; The original path farcalled a ROMX loader while bank 2 replaced the stack
	; window. Perform the two aligned 1 KiB general-DMA transfers locally
	; instead. Entry and exit are WRAM bank 1; no stack access occurs until bank
	; 1 is restored.
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ld a, [hDivideBCDBuffer+2]
	ld b, a
	ld a, 2
	ldh [rSVBK], a
	ld a, 1
	ldh [rVBK], a
	bit 0, b
	jr z, .skipBGMap0
	ld de, vBGMap0
	call .transfer
.skipBGMap0
	bit 1, b
	jr z, .done
	ld de, vBGMap1
	call .transfer
.done
	xor a
	ldh [rVBK], a
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret

.transfer
	ld a, HIGH(w2BGMapAttributes)
	ldh [rHDMA1], a
	ld a, LOW(w2BGMapAttributes)
	ldh [rHDMA2], a
	ld a, d
	ldh [rHDMA3], a
	ld a, e
	ldh [rHDMA4], a
	ldh a, [rLCDC]
	bit B_LCDC_ENABLE, a
	jr z, .start
.waitVBlank
	ldh a, [rLY]
	cp $90
	jr c, .waitVBlank
.start
	ld a, $3f ; 64 blocks * 16 bytes = 1 KiB
	ldh [rHDMA5], a
	ret

	

;This function builds the buffer and writes the palettes used for the overworld to the GBC palette registers
TransferGBCEnhancedOverworldPalettes:
;only for GBC and only if option is active
	ld a, [hGBC]
	and a
	ret z
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	ret z
	; Public entry contract: callers are in ordinary WRAM bank 1. Keep the
	; caller's return address and saved state in bank 1, perform all palette
	; work in bank 2, then return to bank 1 before touching that saved stack.
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ld a, 2
	ldh [rSVBK], a
	
	call UpdateEnhancedGBCPal_BGP.skipHardwareUpdate
	ld d, CONVERT_OBP0
	call UpdateEnhancedGBCPal_OBP.skipHardwareUpdate
	ld d, CONVERT_OBP1
	call UpdateEnhancedGBCPal_OBP.skipHardwareUpdate
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret 


	
;joenote - This is a function specifically for translating the default enhanced GBC pals into the GBC color buffer
;DE is passed-in containing the address of a pal pattern...like FadePal4 or something
BufferAllEnhancedColorsGBC:
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	call .BGP0to3Loop
	call .BGP4to7Loop
	call .OBP0to3Loop
	call .OBP4to7Loop
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret	
	
.BGP0to3Loop
	ld hl, w2GBCFullPalBuffer
	xor a
.BGP0to3Loop_back
	call .readwriteinc
	cp 16
	jr c, .BGP0to3Loop_back
	ret

.BGP4to7Loop
	ld hl, w2GBCFullPalBuffer+32
	ld a, 16
.BGP4to7Loop_back
	call .readwriteinc
	cp 32
	jr c, .BGP4to7Loop_back
	ret

.OBP0to3Loop
	ld hl, w2GBCFullPalBuffer+64
	ld a, 32
	inc de	;increment to the rOBP0 portion of the pattern
.OBP0to3Loop_back
	call .readwriteinc
	cp 48
	jr c, .OBP0to3Loop_back
	ret

.OBP4to7Loop
	ld hl, w2GBCFullPalBuffer+96
	ld a, 48
	inc de	;already incremented to the rOBP0 portion, so now increment to the rOBP1 portion of the pattern
.OBP4to7Loop_back
	call .readwriteinc
	cp 64
	jr c, .OBP4to7Loop_back
	ret

.readwriteinc
	ld [w2GBCColorControl], a
	; Preserve these on the bank-2 stack before temporarily returning to bank 1
	; for ROM palette reads and the gamma predef. Pops occur only after bank 2
	; is selected again.
	push bc
	push de
	push hl
	ld c, a ; carry the color index into bank 1 without reading bank-2 WRAM there
	ld a, 1
	ldh [rSVBK], a
	ld a, c ; restore the color index after selecting ordinary WRAM bank 1
	call .ReadMasterPals	;get the color into DE
	predef GBCGamma
	ld a, 2
	ldh [rSVBK], a
	pop hl
	ld a, d
	ld [hli], a		;buffer high byte
	ld a, e
	ld [hli], a		;buffer low byte	
	pop de
	pop bc
	ld a, [w2GBCColorControl]
	inc a
	ret

.ReadMasterPals
;first grab the correct base palette from GBCEnhancedOverworldPalettes
;the offset of the correct pointer corresponds to double the value of bits 2, 3, and 4 of the w2GBCColorControl value
	push de ;need the value in DE for later because it holds the pal pattern like FadePal4 or something

	and %00011100
	rrca
	rrca
	ld de, $0000
	add a
	add a
	add a
	ld e, a

	; OBJ palettes 4-6 (colour indices 48-59) can hold a Pokemon's battle color (the
	; follower, a stage's wild Pokemon), read through rOBP0 like the player's. A
	; darkened cave keeps its own dark rows, so nothing glows there.
	ld a, c
	sub 32 + FOLLOWER_OBJ_PAL * 4
	cp NUM_OWN_OBJ_PALS * 4
	jr nc, .notFollower
	ld a, [wEnhBasePalSet]
	cp ENH_BASE_DARK
	jr z, .notFollower
	ld a, c
	rrca
	rrca
	and %11 ; OBJ 4-6 -> 0-2
	ld hl, wOwnObjPals
	add l
	ld l, a
	ld a, [hl]
	ld b, a ; its shading bits
	and OWN_PAL_ID_MASK
	jr z, .notFollower
	cp PAL_SNORLAX_FOLLOWER
	jr nz, .monRow
	ld a, PAL_GRAYMON + 1 ; its row follows EnhMonPalettes
.monRow
	sub PAL_MEWMON
	add a
	add a
	add a
	ld d, 0
	ld e, a
	ld hl, EnhMonPalettes
	add hl, de
	pop de
	dec de ; from the rOBP1 pattern to the rOBP0 one
	ld a, [de]
	call EnhOwnObjPattern
	jr .gotPattern
.notFollower

	; OBJ palettes 1-3 (colour indices 36-47) are the rarity Poke Ball rows,
	; in every base set (custom_functions/ball_rarity.asm). e is already
	; palette * 8 = 8, 16 or 24 here, so the table is biased back by one row.
	ld a, c
	sub 36
	cp 12
	jr nc, .notBallTier
	ld hl, BallRarityPalettes - PAL_SIZE
	jr .gotSet
.notBallTier
	; OBJ palette 7 (colour indices 60-63) is the standard red ball: row 3 of
	; BallRarityPalettes (read through rOBP1). e = 7 * PAL_SIZE here.
	ld a, c
	sub 60
	cp 4
	jr nc, .baseSet
	ld hl, BallRarityPalettes + 3 * PAL_SIZE - 7 * PAL_SIZE
	jr .gotSet
.baseSet

	; Phase 4b: what used to be four map compares plus a wMapPalOffset test,
	; re-run here on all 64 colours of every rebuild, is now one indexed load.
	; The base set was chosen once per palette command by
	; ResolveEnhancedBasePalSet. de holds the colour offset and must survive;
	; c holds the colour index carried in from bank 2 and must survive too.
	ld hl, EnhBasePalSetPointers
	ld a, [wEnhBasePalSet]
	add a
	add l
	ld l, a
	adc h
	sub l
	ld h, a
	ld a, [hli]
	ld h, [hl]
	ld l, a

.gotSet
	add hl, de
	pop de ;get the pal pattern back
	ld a, [de]
.gotPattern
	;now put the pattern in E and make D zero
	ld d, 0
	ld e, a

; c carried the bank-2 color index into this bank-1 phase
	ld a, c
	and %00000011
	jr z, .zero
	cp 1
	jr z, .one
	cp 2
	jr z, .two
	cp 3
	jr z, .three
	
;roll the bits to get the correct base pal color number for the hardware pal color number
.zero
	sla e
	rl d
	sla e
	rl d
.one
	sla e
	rl d
	sla e
	rl d
.two
	sla e
	rl d
	sla e
	rl d
.three
	sla e
	rl d
	sla e
	rl d

;mask out all but the last two bits of D to get the base pal color number in A
	ld a, d
	and %00000011
	
;colors are 2 bytes, so double A to make it an offset and store back into DE
	add a
	ld d, 0
	ld e, a

;add DE to HL to make HL point to the desired base pal color number
	add hl, de

;load the low byte of the color
	ld a, [hli]
	ld e, a
;load the high byte of the color
	ld a, [hli]
	ld d, a
	
	ret

	

; a = the OBP0 pattern, b = a wOwnObjPals byte. Returns a = the pattern that sheet
; is drawn with. Only the normal pattern changes, so every fade step stays the
; player's.
EnhOwnObjPattern:
	cp %11010000 ; 3100
	ret nz
	bit BIT_OWN_PAL_LIGHT, b
	ld a, %11100100 ; 3210
	ret nz
	bit BIT_OWN_PAL_BODY, b
	ld a, %11100000 ; 3200
	ret nz
	ld a, %11010000 ; 3100
	ret

; NZ = some OBJ palette 4-6 holds a Pokemon's own color. Clobbers af, hl.
EnhAnyOwnObjPal:
	ld hl, wOwnObjPals
	ld a, [hli]
	or [hl]
	inc hl
	or [hl]
	ret

	ASSERT HIGH(wOwnObjPals) == HIGH(wOwnObjPals + NUM_OWN_OBJ_PALS)
EnhMonPalettes:
INCLUDE "data/gfx/cgb_mon_palettes.asm"
	ASSERT @ - EnhMonPalettes == (PAL_GRAYMON - PAL_MEWMON + 1) * PAL_SIZE
INCLUDE "data/gfx/snorlax_follower_palette.asm" ; PAL_SNORLAX_FOLLOWER, read as row PAL_GRAYMON + 1

UpdateEnhancedGBCPal_BGP:
	ld a, [rBGP]
	ld [w2LastBGP], a
	ld b, 1 ; a real BGP change also stages any changed sprite palette, below
	jr .buildBG
.skipHardwareUpdate
	ld b, 0 ; TransferGBCEnhancedOverworldPalettes does its own OBP calls

;;We're on a GBC and this stuff takes a while. Switch to double speed mode if not already.
;	ld a, [rKEY1]
;	bit 7, a
;	ld a, $ff
;	jr nz, .doublespeed
;	predef SetCPUSpeed
;	xor a
;.doublespeed
;	push af

.buildBG
	ld de, rBGP
	call BufferAllEnhancedColorsGBC.BGP0to3Loop ; these preserve bc
	call BufferAllEnhancedColorsGBC.BGP4to7Loop

; Sprite palettes ride along in the same VBlank. LoadGBPal_ (and every fade
; step) writes rBGP, rOBP0 and rOBP1 first and only then calls the three
; UpdateGBCPal_* routines, so the OBP registers already hold their new values
; here. The OBP updates themselves write one colour per HBlank with no VBlank
; wait at all, and at a stage reveal they landed mid-frame (measured
; 2026-09-24: OBJ pals 0-3 on scanlines 52-67, right across the player sprite,
; 4-7 on 113-128). Build whichever OBP changed and mark its cache current, so
; the UpdateGBCPal_OBP0/1 call that follows returns early. An unchanged half is
; left alone: other code (follower, battle) writes OBJ palettes directly, and
; rewriting them from this buffer would clobber that.
	dec b
	ld b, 0 ; becomes bit 0 = OBP0 staged, bit 1 = OBP1 staged
	jr nz, .spritesStaged
	ld a, [rOBP0]
	ld hl, w2LastOBP0
	cp [hl]
	jr z, .obp0Current
	ld [hl], a
	ld de, rOBP0 - 1 ; the loop increments de once before reading
	call BufferAllEnhancedColorsGBC.OBP0to3Loop
	set 0, b
	; OBJ 4-6 live in the second half but can use OBP0's shade pattern.
	call EnhAnyOwnObjPal
	jr nz, .stageOBP1
.obp0Current
	ld a, [rOBP1]
	ld hl, w2LastOBP1
	cp [hl]
	jr z, .spritesStaged
.stageOBP1
	ldh a, [rOBP1]
	ld [w2LastOBP1], a
	ld de, rOBP1 - 1 ; ditto
	call BufferAllEnhancedColorsGBC.OBP4to7Loop
	set 1, b
.spritesStaged

	ld a, [rIE]		;manually disable interrupts
	push af
	xor a
	ld [rIE], a

	ld de, w2GBCFullPalBuffer

; Write all 32 BG colours inside one VBlank. This used to wait for VBlank and
; then call GBCBufferFastTransfer_BGP, which deliberately waits for VBlank to
; END and writes one colour per HBlank - so the 32 colours landed across the
; top 32 scanlines of the next visible frame, and every Enhanced reveal (stage
; loads, measured 2026-09-24) showed one torn frame: the top tile rows in the
; new palettes, the rest still dark. Interrupts are off here, so the VBlank
; handler cannot eat into the window; wait for its exact start (LY == $90;
; `>= $90` could fall through late in a VBlank) and burst.
	ld a, [rLCDC]
	bit 7, a
	jr z, .next
.wait
	ld a, [rLY]
	cp $90
	jr nz, .wait
.next
	push bc
	call GBCBufferFastTransfer_BGPVBlank
	pop bc
	bit 0, b
	jr z, .obp0Written
	push bc
	ld hl, w2GBCFullPalBuffer + 64 ; OBJ palettes 0-3
	ld a, %10000000                ; OBJ palette 0, auto-increment
	call GBCBufferFastTransfer_OBJHalfVBlank
	pop bc
.obp0Written
	bit 1, b
	jr z, .obp1Written
	ld hl, w2GBCFullPalBuffer + 96 ; OBJ palettes 4-7
	ld a, %10100000                ; OBJ palette 4, auto-increment
	call GBCBufferFastTransfer_OBJHalfVBlank
.obp1Written

	pop af		;re-enable interrupts
	ld [rIE], a
	
;	pop af
;	inc a
;	ret z	;return now if 2x cpu mode was already active at the start of this function
;	;otherwise return to single cpu mode and return
;	predef SingleCPUSpeed
	ret
	


UpdateEnhancedGBCPal_OBP:
; d = CONVERT_OBP0 or CONVERT_OBP1

	ld a, d
	dec a
	jr nz, .OBP1_hardwareUpdate
.OBP0_hardwareUpdate
	ld a, [rOBP0]
	ld [w2LastOBP0], a
	call .skipHardwareUpdate
	; A standalone OBP0 change also refreshes OBJ 4-6. Full transfers
	; enter .skipHardwareUpdate directly and already handle both halves.
	call EnhAnyOwnObjPal
	ret z
	ld d, CONVERT_OBP1
.OBP1_hardwareUpdate
	ld a, [rOBP1]
	ld [w2LastOBP1], a
.skipHardwareUpdate

;;We're on a GBC and this stuff takes a while. Switch to double speed mode if not already.
;	ld a, [rKEY1]
;	bit 7, a
;	ld a, $ff
;	jr nz, .doublespeed	
;	predef SetCPUSpeed
;	xor a
;.doublespeed
;	push af

	ld a, d
	dec a
	push af	;save flag register
	jr nz, .OBP1_buffer
.OBP0_buffer
	ld de, rOBP0
	dec de	;this will get incremented in the next call
	call BufferAllEnhancedColorsGBC.OBP0to3Loop
	jr .transfer
.OBP1_buffer
	ld de, rOBP1
	dec de	;this will get incremented in the next call
	call BufferAllEnhancedColorsGBC.OBP4to7Loop

.transfer
	pop af	;get flag register back
	ld de, w2GBCFullPalBuffer
	
	ld a, [rIE]		;manually disable interrupts
	push af
	ld a, 0
	ld [rIE], a

	jr nz, .OBP1_transfer
.OBP0_transfer
	call GBCBufferFastTransfer_OBP0
	jr .done
.OBP1_transfer
	call GBCBufferFastTransfer_OBP1
	
.done	
	pop af		;re-enable interrupts
	ld [rIE], a	

;	pop af
;	inc a
;	ret z	;return now if 2x cpu mode was already active at the start of this function
;	;otherwise return to single cpu mode and return
;	predef SingleCPUSpeed
	ret


	
;This is an extremely fast and lightweight function for transferring an entire 128 byte buffer of colors to the GBC
;Takes DE which points to the address of the buffer to use
;Unlike the reduced versions below for BGP/OBP, this has a built-in 1 frame delay as it waits for LY=$90
;--> Since you're writing every color, it's assumed you want it all to happen during the vblank period
GBCBufferFastTransfer:
	ld hl, sp + 0
	ld a, h
	ld [hSPTemp], a
	ld a, l
	ld [hSPTemp + 1], a ; save stack pointer
	
	ld h, d
	ld l, e
	ld sp, hl
	
	ld hl, rBGPI	
	ld a, %10000000	
	ld [hli], a		
	ld c, 32		

.wait
	ldh a, [rLY]		
	cp $90			;8 cycles
	jr nz, .wait	;8 cycles on pass-through
	
.loop
	pop de			;12 cycles
	ld a, d			;4 cycles
	ld [hl], a		;8 cycles
	ld a, e			;4 cycles
	ld [hl], a		;8 cycles
	dec c			;4 cycles
	jr nz, .loop	;12 cycles on loop, 8 on pass-through

	;now sitting at 1676 cycles passed
	
	ld hl, rOBPI	;12 cycles
	ld a, %10000000	;8 cycles
	ld [hli], a		;8 cycles
	ld c, 32		;8 cycles

.loop2
	pop de			;12 cycles
	ld a, d			;4 cycles
	ld [hl], a		;8 cycles
	ld a, e			;4 cycles
	ld [hl], a		;8 cycles
	dec c			;4 cycles
	jr nz, .loop2	;12 cycles on loop, 8 on pass-through
	
	;completed in 3372 cycles
	;at 456 cycles per scanline, this should fit within the vblank period

	ld a, [hSPTemp]
	ld h, a
	ld a, [hSPTemp + 1]
	ld l, a
	ld sp, hl
	ret
	
; All 32 BG colours from the big-endian buffer at de, in one burst. The caller
; has interrupts off and has waited for VBlank to start. With both sprite
; halves staged too (UpdateEnhancedGBCPal_BGP) that is 64 colours at 14
; M-cycles each, ~900 plus overhead, inside VBlank's ~1140 at single speed.
GBCBufferFastTransfer_BGPVBlank:
	ld h, d
	ld l, e
	ld a, %10000000 ; BG palette index 0, auto-increment
	ldh [rBGPI], a
	ld c, LOW(rBGPD)
	ld b, 32
	jr GBCPalBurst

; 16 OBJ colours (one OBP half, 4 palettes) from the buffer at hl. a = the
; rOBPI value (start index with the auto-increment bit).
GBCBufferFastTransfer_OBJHalfVBlank:
	ldh [rOBPI], a
	ld c, LOW(rOBPD)
	ld b, 16
	; fallthrough

; hl = big-endian colour buffer, c = LOW(data port), b = colour count, index
; register already set. Byte order matches the pop-based transfers above: the
; buffer stores each colour high byte first, and hardware takes low byte first.
; Clobbers a, b, e, hl.
GBCPalBurst:
	ld a, [hli] ; high byte
	ld e, a
	ld a, [hli] ; low byte
	ldh [c], a
	ld a, e
	ldh [c], a
	dec b
	jr nz, GBCPalBurst
	ret

GBCBufferFastTransfer_OBP0:
	ld hl, sp + 0
	ld a, h
	ld [hSPTemp], a
	ld a, l
	ld [hSPTemp + 1], a ; save stack pinter
	
	ld h, d
	ld l, e
	ld de, 64
	add hl, de
	ld sp, hl
	
	ld hl, rOBPI	
	ld a, %10000000	
	ld [hli], a		
	ld c, 16		

.loop
	ld a, [rLCDC]
	bit 7, a
	jr z, .next
.wait
; In case we're already in H-blank or V-blank, wait for it to end. This is a
; precaution so that the transfer doesn't extend past the blanking period.
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr z, .wait	;repeat if still in h-blank or v-blank
; Wait for H-blank or V-blank to begin.
.notInBlankingPeriod
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr nz, .notInBlankingPeriod
	
.next
	pop de			;12 cycles
	ld a, d			;4 cycles
	ld [hl], a		;8 cycles
	ld a, e			;4 cycles
	ld [hl], a		;8 cycles
	dec c			;4 cycles
	jr nz, .loop	;12 cycles on loop, 8 on pass-through

	ld a, [hSPTemp]
	ld h, a
	ld a, [hSPTemp + 1]
	ld l, a
	ld sp, hl
	ret
	
GBCBufferFastTransfer_OBP1:
	ld hl, sp + 0
	ld a, h
	ld [hSPTemp], a
	ld a, l
	ld [hSPTemp + 1], a ; save stack pinter
	
	ld h, d
	ld l, e
	ld de, 96
	add hl, de
	ld sp, hl
	
	ld hl, rOBPI	
	ld a, %10100000	
	ld [hli], a		
	ld c, 16		

.loop
	ld a, [rLCDC]
	bit 7, a
	jr z, .next
.wait
; In case we're already in H-blank or V-blank, wait for it to end. This is a
; precaution so that the transfer doesn't extend past the blanking period.
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr z, .wait	;repeat if still in h-blank or v-blank
; Wait for H-blank or V-blank to begin.
.notInBlankingPeriod
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr nz, .notInBlankingPeriod
	
.next
	pop de			;12 cycles
	ld a, d			;4 cycles
	ld [hl], a		;8 cycles
	ld a, e			;4 cycles
	ld [hl], a		;8 cycles
	dec c			;4 cycles
	jr nz, .loop	;12 cycles on loop, 8 on pass-through

	ld a, [hSPTemp]
	ld h, a
	ld a, [hSPTemp + 1]
	ld l, a
	ld sp, hl
	ret

	

; Copy the bank-2 primary palette snapshot to the bank-3 fade workspace.
; Entry and exit are WRAM bank 1. No call, push, or pop occurs while a foreign
; bank is selected, so the stack at $DFxx never changes identity.
; Clobbers bc, hl and de.
CopyGBCFullPalBuffer2to3:
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	; Same address in both banks, so each 4 bytes are read forward and written
	; back down. One bank switch per 4 bytes instead of per byte saves about 13
	; scanlines, which a single-speed fade step needs to finish within its frame.
	ASSERT w2GBCFullPalBuffer == w3GBCFullPalBuffer
	ASSERT HIGH(w2GBCFullPalBuffer) == HIGH(w2GBCFullPalBuffer + 128)
	ld hl, w2GBCFullPalBuffer
.loop
	ld a, 2
	ldh [rSVBK], a
	ld a, [hli]
	ld b, a
	ld a, [hli]
	ld c, a
	ld a, [hli]
	ld d, a
	ld e, [hl]
	ld a, 3
	ldh [rSVBK], a
	ld a, e
	ld [hld], a
	ld a, d
	ld [hld], a
	ld a, c
	ld [hld], a
	ld [hl], b
	ld a, l
	add 4
	ld l, a
	cp LOW(w2GBCFullPalBuffer + 128)
	jr nz, .loop
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret
	

	
DecrementAllColorsGBC_improved:	
	;Check if playing on a GBC and return if not so
	ld a, [hGBC]
	and a
	ret z
	
	ld c, d
	
	push bc
	call CopyGBCFullPalBuffer2to3
	pop bc
	
	;manually disable interrupts
	ld a, [rIE]		
	push af
	xor a
	ld [rIE], a
	
	ld a, 3
	ld [rSVBK], a
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
	ld hl, w3GBCFullPalBuffer
	ld b, 64	;two bytes a color: 32 background, 32 object
.mainLoop
	push bc	;save the value in C, which is the amount to darken this function call

;********************************************************************************************************************
;C = number to subract from each R, G, and B value
;HL = pointer for the color bytes to modify

;blue
	ld a, [hl]
	ld b, a				
	and %00000011	
	ld d, a				;d = blue negative
	ld a, %01111100
	and b				;a = positive
	ld b, c				
	rlc b
	rlc b				;b = amount to subtract from blue
	sub b				;a = a - b
	
	jr c, .makeMinBlue
	cp $C
	jr nc, .meetsMinBlue
.makeMinBlue
	ld a, $C	;minimum blue value if underflow
.meetsMinBlue
	
	or d
	ld [hli], a
	
;red
	ld a, [hl]
	ld b, a
	and %11100000
	ld e, a				;e = red negative
	ld a, %00011111
	and b				;a = positive
	sub c				;a = a - c

	jr c, .makeMinRed
	cp $03
	jr nc, .meetsMinRed
.makeMinRed
	ld a, $03	;minimum red value if underflow
.meetsMinRed

	or e
	ld [hld], a

;green
	ld a, [hli]
	ld b, a
	ld a, [hld]

	;load and shift HL five bits to the left
	push hl		;save the pointer
	ld h, 0
	ld l, c
	add hl, hl
	add hl, hl
	add hl, hl
	add hl, hl
	add hl, hl

	ld c, a
	;color is now in BC and number to subtract is in HL
	
	;e = green positive lo = red negative from above
	;d = green positive hi = blue negative from above
	
	;do DE = DE - HL - 3
	ld a, e
	sub l
	ld e, a
	ld a, d
	sbc h
	ld d, a
	jr c, .makeMinGreen
	ld a, e
	sub 3
	ld e, a
	ld a, d
	sbc 0
	ld d, a
	jr nc, .meetsMinGreen	
.makeMinGreen
	ld de, $0060 - 3	;<minimum green value if underflow> - 3
.meetsMinGreen
	
	inc de
	inc de
	inc de
	pop hl	

	;now make BC the green negatives, OR with DE, and load back into HL
	ld a, %01111100
	and b
	or d
	ld [hli], a
	ld a, %00011111
	and c
	or e
	ld [hli], a
;********************************************************************************************************************

	pop bc	;get the number of times to iterate
	dec b
	jr nz, .mainLoop
	ld de, w3GBCFullPalBuffer
	call GBCBufferFastTransfer
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
	
	ld a, 1
	ld [rSVBK], a

	;re-enable interrupts
	pop af		
	ld [rIE], a

; One frame and one audio tick per step, at either CPU speed: the transfer above
; waits for LY $90 and the pending VBlank runs at the rIE restore.
	ld a, 1
	and a
	ret
	
	
	
IncrementAllColorsGBC_improved:	
	;Check if playing on a GBC and return if not so
	ld a, [hGBC]
	and a
	ret z
	
	ld c, d
	
	push bc
	call CopyGBCFullPalBuffer2to3
	pop bc
	
	;manually disable interrupts
	ld a, [rIE]		
	push af
	xor a
	ld [rIE], a
	
	ld a, 3
	ld [rSVBK], a
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
	ld hl, w3GBCFullPalBuffer
	ld b, 64	;two bytes a color: 32 background, 32 object
.mainLoop
	push bc	;save the value in C, which is the amount to lighten this function call

;********************************************************************************************************************
;C = number to add to each R, G, and B value
;HL = pointer for the color bytes to modify

;blue
	ld a, [hl]
	ld b, a				
	and %00000011	
	ld d, a				;d = blue negative
	ld a, %01111100
	and b				;a = positive
	ld b, c				
	rlc b
	rlc b				;b = amount to add to blue
	add b				;a = a + b
	
	cp $7C+1
	jr c, .meetsMaxBlue
.makeMaxBlue
	ld a, $7C	;Maximum Blue value if overflow
.meetsMaxBlue
	
	or d
	ld [hli], a
	
;red
	ld a, [hl]
	ld b, a
	and %11100000
	ld e, a				;e = Red negative
	ld a, %00011111
	and b				;a = positive
	add c				;a = a + c

	cp $1F+1
	jr c, .meetsMaxRed
.makeMaxRed
	ld a, $1F	;Maximum Red value if underflow
.meetsMaxRed

	or e
	ld [hld], a

;green
	ld a, [hli]
	ld b, a
	ld a, [hld]

	;load and shift HL five bits to the left
	push hl		;save the pointer
	ld h, 0
	ld l, c
	add hl, hl
	add hl, hl
	add hl, hl
	add hl, hl
	add hl, hl

	ld c, a
	;color is now in BC and number to add is in HL
	
	;e = green positive lo = red negative from above
	;d = green positive hi = blue negative from above
	
	;do HL = HL + DE then make sure it's < $03E0+1
	add hl, de
	ld a, l
	sub $E1
	ld a, h
	sbc $03
	ld d, h
	ld e, l
	jr c, .meetsMaxGreen
.makeMaxGreen
	ld de, $03E0	;Maximum green value if overflow
.meetsMaxGreen
	
	pop hl	

	;now make BC the green negatives, OR with DE, and load back into HL
	ld a, %01111100
	and b
	or d
	ld [hli], a
	ld a, %00011111
	and c
	or e
	ld [hli], a
;********************************************************************************************************************

	pop bc	;get the number of times to iterate
	dec b
	jr nz, .mainLoop
	ld de, w3GBCFullPalBuffer
	call GBCBufferFastTransfer
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
	
	ld a, 1
	ld [rSVBK], a

	;re-enable interrupts
	pop af		
	ld [rIE], a

; One frame and one audio tick per step, at either CPU speed: the transfer above
; waits for LY $90 and the pending VBlank runs at the rIE restore.
	ld a, 1
	and a
	ret
	
;Sets the CPU speed of the GBC back to normal
SingleCPUSpeed:
	ld a, [hGBC]
	and a
	jr z, .return	;double speed is only a GBC feature
	ld a, [rKEY1]
	and %10000000
	call nz, ToggleCPUSpeed
.return
	call GetPredefRegisters
	ret
;Set the cpu speed in GBC mode based on if 60fps mode is active
SetCPUSpeed::
	ldh a, [hGBC]
	and a
	jr z, .return	;double speed is only a GBC feature
	
	ld a, [wOptions2]
	and 1 << BIT_60_FPS
	ld b, a
	ld a, [rKEY1]
	and %10000000
	cp b
	call nz, ToggleCPUSpeed
.return
	call GetPredefRegisters
	ret
;Toggles between 2x and 1x cpu speed
ToggleCPUSpeed:
	di
	ld a, [rIE]
	push af
	xor a
	ld [rIE], a
	ld [rIF], a
	ld a, $30
	ld [rJOYP], a
	ld a, $01
	ld [rKEY1], a
	stop
	; OAM DMA duration is fixed in real time, so its HRAM delay must double
	; with the CPU. Patch the immediate byte without growing the HRAM routine.
	ld a, [rKEY1]
	bit 7, a
	ld a, $28
	jr z, .dmaWaitReady
	add a
.dmaWaitReady
	ldh [hDMARoutine.waitCount + 1], a
	pop af
	ld [rIE], a
	ei
	ret	
    
SetAttackANimPal::
	call GetPredefRegisters

	;set wAnimPalette based on if in grayscale or color
	ld a, $e4
	ld [wAnimPalette], a
	ld a, [wOnSGB]
	and a
	jr z, .notSGB
	ld a, $f0
	ld [wAnimPalette], a
.notSGB
	
	;return if not on a GBC
	ldh a, [hGBC]
	and a
	ret z 
	
	ldh a, [hIsInBattle]
	and a
	ret z

	;only continue for valid move animations
	ld a, [wAnimationID]
	and a
	ret z
	cp STRUGGLE		;check for non-move battle animations
	call nc, CheckIfBall
	jp z, SetAttackAnimPal_otheranim	;reset battle pals for any other battle animations
	
	ld a, $e4
	ld [wAnimPalette], a
	
	push hl
	push bc
	push de
	ld a, [wCurItem]
	push af
	
	call CheckIfBall
	jr nz, .do_ball_color
	
;doing a move animation, so find its type and apply color
	ldh a, [hWhoseTurn]
	and a
	ld hl, wPlayerMoveType
	jr z, .playermove
	ld hl, wEnemyMoveType
.playermove
	ld a, [hl]
	ld bc, $0000
	ld c, a
	ld hl, TypePalColorList
	add hl, bc
	ld a, [hl]
	ld b, a

.starttransfer
	;make sure to reset palette/shade data into OBP0
	;have to do this so colors transfer to the proper positions
;	ld a, %11100100
;	ld [rOBP0], a
;NOTE: rOBP0 value is now set before entering this function, and colors will transfer based on its value
;		;Typically this will be $E4 or a complemented version of it
	
	ld c, 4
.transfer
	ld d, CONVERT_OBP0
	ld e, c
	dec e
	ld a, b	
	add VICTREEBEL+1
	ld [wCurItem], a
	push bc
	callfar TransferMonPal
	pop bc
	dec c
	jr nz, .transfer
	
	pop af
	ld [wCurItem], a
	pop de
	pop bc
	pop hl
	ret	
.do_ball_color
	ld a, [wCurItem]
	ld hl, ItemPalList
	ld b, 0
	ld c, a
	add hl, bc
	ld a, [hl]
	ld b, a
	jr .starttransfer
;this functions sets z flag if not using a ball item, otherwise clears z flag if using a ball item
CheckIfBall:
	ld a, [wAnimationID]
	cp TOSS_ANIM
	jr z, .is_ball
	cp ULTRATOSS_ANIM
	jr nz, .not_ball
.is_ball
	ld a, 1
	and a
	ret
.not_ball
	xor a
	ret
;This function copies BGP colors 0-3 into OBP colors 0-3
;It is meant to reset the object palettes on the fly
SetAttackAnimPal_otheranim:
	push hl
	push bc
	push de
	
	ld c, 4
.loop
	ld a, 4
	sub c
	;multiply index by 8 since each index represents 8 bytes worth of data
	add a
	add a
	add a
	ld [rBGPI], a
	or $80 ; set auto-increment bit for writing
	ld [rOBPI], a
	ld hl, rBGPD
	ld de, rOBPD
	
	ld b, 4
.loop2
	ld a, [rLCDC]
	and LCDC_ENABLE
	jr z, .lcd_dis
	;lcd in enabled otherwise
.wait1
	;wait for current blank period to end
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr z, .wait1
	;out of blank period now
.wait2
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr nz, .wait2
	;back in blank period now
.lcd_dis	
	;LCD is disabled, so safe to read/write colors directly
	ld a, [hl]
	ld [de], a
	ld a, [rBGPI]
	inc a
	ld [rBGPI], a
	ld a, [hl]
	ld [de], a
	ld a, [rBGPI]
	inc a
	ld [rBGPI], a
	dec b
	jr nz, .loop2
	
	dec c
	jr nz, .loop
	
	pop de
	pop bc
	pop hl
	ret
TypePalColorList:
	db PAL_YELLOWMON;normal
	db PAL_GRAYMON;fighting
	db PAL_MEWMON;flying
	db PAL_PURPLEMON;poison
	db PAL_BROWNMON;ground
	db PAL_GRAYMON;rock
	db PAL_BW;untyped/bird
	db PAL_GREENMON;bug
	db PAL_PURPLEMON;ghost
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_BW;unused
	db PAL_REDMON;fire
	db PAL_BLUEMON;water
	db PAL_GREENMON;grass
	db PAL_YELLOWMON;electric
	db PAL_PINKMON;psychic
	db PAL_CYANMON;ice
	db PAL_REDMON;dragon
ItemPalList:
	db PAL_BW	;null item
	db PAL_PURPLEMON	;master ball
	db PAL_UBALL	;ultra ball
	db PAL_BLUEMON	;great ball
	db PAL_REDMON	;pokeball
	db PAL_BW	;town map
	db PAL_BW	;bike
	db PAL_BW	;surfboard
	db PAL_GREENMON	;safari ball
