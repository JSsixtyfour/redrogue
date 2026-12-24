_RunPaletteCommand:
	; Enhanced overworld palettes are valid only when SetPal_Overworld installs
	; them below. Clear the transient state before dispatching any palette
	; command so menus and other non-overworld screens use their normal path.
	ld hl, wRogueFlagsBitfield2
	res 3, [hl]
	xor a
	ld [wFollowerColorLive], a ; same rule: SetPal_Overworld sets it again

	call GetPredefRegisters
	ld a, b
	cp SET_PAL_DEFAULT
	jr nz, .not_default
	ld a, [wDefaultPaletteCommand]
.not_default
	cp SET_PAL_PARTY_MENU_HP_BARS
	jp z, UpdatePartyMenuBlkPacket
	ld l, a
	ld h, 0
	add hl, hl
	ld de, SetPalFunctions
	add hl, de
	ld a, [hli]
	ld h, [hl]
	ld l, a
	ld de, SendSGBPackets
	push de
	jp hl

SetPal_BattleBlack:
	ld hl, PalPacket_Black
	ld de, BlkPacket_Battle
	ret

; uses PalPacket_Empty to build a packet based on mon IDs and health color
SetPal_Battle:
	ld hl, PalPacket_Empty
	ld de, wPalPacket
	ld bc, $10
	call CopyData
	ld a, [wPlayerBattleStatus3]
	ld hl, wBattleMonSpecies
	call DeterminePaletteID
	ld b, a
	ld a, [wEnemyBattleStatus3]
	ld hl, wEnemyMonSpecies2
	call DeterminePaletteID
	ld c, a
	ld hl, wPalPacket + 1
	ld a, [wPlayerHPBarColor]
	add PAL_GREENBAR
	ld [hli], a
	inc hl
	ld a, [wEnemyHPBarColor]
	add PAL_GREENBAR
	ld [hli], a
	inc hl
	ld a, b
	ld [hli], a
	inc hl
	ld a, c
	ld [hl], a
	; A trainer portrait has no instance flags. The player species is zero
	; until send-out. Transform changes the struct species but keeps its flags.
	ld a, [wBattleMonSpecies]
	and a
	jr z, .enemy
	ld de, wBattleMon
	ld hl, wPalPacket + 5
	ld a, [wPlayerBattleStatus3]
	call ApplyBattleMonPalette
.enemy
	ld a, [wEnemyMonSpecies2]
	and a
	jr z, .enemyNotTypeVariant ; trainer portrait
	ld hl, wEnemyMonSpecies
	cp [hl]
	ld a, [wEnemyBattleStatus3]
	jr z, .enemyReady
	bit TRANSFORMED, a
	jr z, .enemyNotTypeVariant
.enemyReady
	ld de, wEnemyMon
	ld hl, wPalPacket + 7
	call ApplyBattleMonPalette
.enemyNotTypeVariant
	ld hl, wPalPacket
	ld de, BlkPacket_Battle
	ld a, SET_PAL_BATTLE
	ld [wDefaultPaletteCommand], a
	ret

SetPal_TownMap:
	ld hl, PalPacket_TownMap
	ld de, BlkPacket_WholeScreen
	ret

; uses PalPacket_Empty to build a packet based the mon ID
SetPal_StatusScreen:
	ld hl, PalPacket_Empty
	ld de, wPalPacket
	ld bc, $10
	call CopyData
	ld a, [wCurPartySpecies]
	cp NUM_POKEMON_INDEXES + 1
	jr c, .pokemon
	ld a, $1 ; not pokemon
.pokemon
	call DeterminePaletteIDOutOfBattle
	push af
	ld hl, wPalPacket + 1
	ld a, [wStatusScreenHPBarColor]
	add PAL_GREENBAR
	ld [hli], a
	inc hl
	pop af
	ld [hl], a
	ld de, wLoadedMon
	ld hl, wPalPacket + 3
	xor a ; status screen shows the stored form
	call ApplyBattleMonPalette
.notTypeVariant
	ld hl, wPalPacket
	ld de, BlkPacket_StatusScreen
	ret

; ============================================================
; Apply the same instance colors to both combatants and the status screen.
; de = mon, hl = palette slot, a = battle status 3 (zero outside battle).
ApplyBattleMonPalette:
	bit TRANSFORMED, a
	jr nz, .variants ; keep DeterminePaletteID's Ditto base
	push de
	call ApplyFormPaletteToSlot ; preserves hl
	pop de
.variants
	push hl
	ld hl, MON_CATCH_RATE
	add hl, de
	ld a, [hl]
	pop hl
	bit BIT_TYPE_VARIANT, a
	jr nz, .type
	bit BIT_GHOST_VARIANT, a
	jr nz, .ghost
	bit BIT_SHINY, a
	ret z
.shiny
	push hl
	ld a, [hl]
	call ShinyPaletteConvert
	pop hl
	jr .store
.type
	push de
	push hl
	farcall GetTypeVariantPalette
	pop hl
	ld a, e
	pop de
	and a
	jr nz, .store
	; Poison-stripped: it keeps its own colours, shiny included.
	push hl
	ld hl, MON_CATCH_RATE
	add hl, de
	bit BIT_SHINY, [hl]
	pop hl
	ret z
	jr .shiny
.ghost
	ld a, PAL_PURPLEMON
.store
	ld [hl], a
	ret

; ShinyPaletteConvert — map a mon's normal palette to its shiny one.
;
; Ported from shinpokered's ShinyDVConvert (custom_functions/func_shiny.asm in
; that repo). The key idea, and the reason no new SGB palette data is needed:
; a shiny mon REUSES another existing mon palette rather than getting a
; bespoke one. The ten mon palettes are permuted in a single cycle
; (MEW->YELLOW->BROWN->RED->PINK->CYAN->GREEN->BLUE->PURPLE->GRAY->MEW).
; Shin implements this as a cp/jr chain; a table is the same mapping in far
; fewer bytes, since PAL_MEWMON..PAL_GRAYMON are contiguous here.
;
; INPUT:  a = normal palette id
; OUTPUT: a = shiny palette id, or a unchanged if it is not a mon palette
;         (DeterminePaletteIDOutOfBattle can return non-mon palettes for the
;         "not a pokemon" case, so the range guard is load-bearing).
; CLOBBERS: de, hl
; ============================================================
ShinyPaletteConvert:
	sub PAL_MEWMON
	cp PAL_GRAYMON - PAL_MEWMON + 1
	jr c, .isMonPalette
	add PAL_MEWMON                 ; out of range - hand back what we were given
	ret
.isMonPalette
	ld e, a
	ld d, 0
	ld hl, ShinyPaletteMap
	add hl, de
	ld a, [hl]
	ret

; For a farcall, which can't carry a. IN/OUT: e.
ShinyPaletteConvertInE::
	ld a, e
	call ShinyPaletteConvert
	ld e, a
	ret

; Indexed by (normal palette - PAL_MEWMON). Order must match the PAL_*MON
; constant block in constants/palette_constants.asm.
ShinyPaletteMap:
	db PAL_YELLOWMON  ; PAL_MEWMON
	db PAL_PURPLEMON  ; PAL_BLUEMON
	db PAL_PINKMON    ; PAL_REDMON
	db PAL_GREENMON   ; PAL_CYANMON
	db PAL_GRAYMON    ; PAL_PURPLEMON
	db PAL_REDMON     ; PAL_BROWNMON
	db PAL_BLUEMON    ; PAL_GREENMON
	db PAL_CYANMON    ; PAL_PINKMON
	db PAL_BROWNMON   ; PAL_YELLOWMON
	db PAL_MEWMON     ; PAL_GRAYMON

SetPal_PartyMenu:
	ld hl, PalPacket_PartyMenu
	ld de, wPartyMenuBlkPacket
	ret

SetPal_Pokedex:
	ld hl, PalPacket_Pokedex
	ld de, wPalPacket
	ld bc, $10
	call CopyData
	ld a, [wCurPartySpecies]
	call DeterminePaletteIDOutOfBattle
	ld hl, wPalPacket + 3
	ld [hl], a
	; Reward INFO preview: the offer's form and shiny palette. The real Pokedex
	; describes the base species, so outside a preview this leaves the slot alone.
	farcall RewardInfoPalette
	ld hl, wPalPacket
	ld de, BlkPacket_Pokedex
	ret

; IN: de = mon / battle struct, hl = its palette slot in wPalPacket.
; Overwrites the slot with the mon's form palette when it has one
; (GetFormPalette, func_forms.asm). Clobbers af, bc, de.
ApplyFormPaletteToSlot:
	push hl
	farcall GetFormPaletteForStruct
	pop hl
	ld a, e
	and a
	ret z
	ld [hl], a
	ret

; de = mon (species at +0, MON_CATCH_RATE's form and flag bits). Returns e = the
; PAL_*MON id battle gives it. Clobbers wPokedexNum.
GetMonColor::
	ld a, [de]
	push de
	call DeterminePaletteIDOutOfBattle
	pop de
	ld hl, wMonColorScratch
	ld [hl], a
	xor a ; not in battle: no Transform
	call ApplyBattleMonPalette
	ld a, [wMonColorScratch]
	ld e, a
	ret

; de = 0-3 for OBJ palettes 4-7. Z = an ordinary palette, else de = the battle
; palette it holds and hl = its wOwnObjPals byte. Safe with WRAM bank 2.
; Clobbers af, hl.
OwnObjPalette:
	ld a, [wFollowerColorLive]
	and a
	ret z
	ld hl, wOwnObjPals
	add hl, de
	ld a, [hl]
	and OWN_PAL_ID_MASK
	ret z
	call GetGBCBasePalAddress ; returns Z
	or 1
	ret

; Writes OBJ palettes 4-6 through rOBP0 where a Pokemon owns them. Call with WRAM
; bank 2 selected.
WriteOwnObjPals:
	ld de, 0
.loop
	push de
	call OwnObjPalette
	jr z, .next
	ld b, [hl]
	ldh a, [rOBP0]
	call OwnObjPattern
	call ConvertDMGPal
	pop de
	push de
	ld a, e
	add 4
	call TransferCurOBPData
.next
	pop de
	inc e
	ld a, e
	cp NUM_OWN_OBJ_PALS
	jr c, .loop
	ret

; a = the OBP0 pattern, b = a wOwnObjPals byte. Returns a = the pattern that sheet
; is drawn with. Only the normal pattern changes, so every fade step stays the
; player's.
OwnObjPattern:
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

SetPal_Slots:
	ld hl, PalPacket_Slots
	ld de, BlkPacket_Slots
	ret

SetPal_TitleScreen:
	ld hl, PalPacket_Titlescreen
	ld de, BlkPacket_Titlescreen
	ret

; used mostly for menus and the Oak intro
SetPal_Generic:
	ld hl, PalPacket_Generic
	ld de, BlkPacket_WholeScreen
	ret

SetPal_NidorinoIntro:
	ld hl, PalPacket_NidorinoIntro
	ld de, BlkPacket_NidorinoIntro
	ret

SetPal_GameFreakIntro:
	ld hl, PalPacket_GameFreakIntro
	ld de, BlkPacket_GameFreakIntro
	ld a, SET_PAL_GENERIC
	ld [wDefaultPaletteCommand], a
	ret

; uses PalPacket_Empty to build a packet based on the current map
SetPal_Overworld:
	; ShinRed handles the enhanced overworld as a complete alternate palette
	; command: build and transfer attributes, install the enhanced palettes, and
	; skip SendSGBPackets. Keep that work in its existing far bank so this tight
	; palette bank only owns the mode dispatch.
	ldh a, [hGBC]
	and a
	jr z, .normalColors
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	jr z, .normalColors
	farcall LoadEnhancedOverworldPaletteCommand
	pop de ; discard the SendSGBPackets return address pushed by _RunPaletteCommand
	ret
.normalColors
	ld a, 1
	ld [wFollowerColorLive], a
	ld hl, PalPacket_Empty
	ld de, wPalPacket
	ld bc, $10
	call CopyData
	call GetOverworldPalette
	ld hl, wPalPacket + 1
	ld [hld], a
	; CGB: slots 1-3 carry the rarity Poke Ball palettes, which InitCGBPalettes
	; and every OBP fade rebuild through wGBCBasePalPointers like slot 0. The
	; whole-screen attribute block keeps the map on BG palette 0, so the BG
	; copies of these slots go unused. Not on SGB: these IDs are past
	; NUM_SGB_PALS and the SGB has no such palettes.
	ldh a, [hGBC]
	and a
	jr z, .gotPacket
	ld hl, wPalPacket + 3
	ld a, PAL_BALL_GREAT
	ld [hli], a
	inc hl
	inc a ; PAL_BALL_ULTRA
	ld [hli], a
	inc hl
	inc a ; PAL_BALL_MASTER
	ld [hl], a
	ld hl, wPalPacket
.gotPacket
	ld de, BlkPacket_WholeScreen
	ld a, SET_PAL_OVERWORLD
	ld [wDefaultPaletteCommand], a
	ret

; Returns a = the PAL_* palette for the current map on the SGB / non-enhanced
; CGB path (the enhanced path never comes here). Table-driven, after pureRGB's
; GetOverworldPalette. It replaces a tileset/map compare chain whose jr ranges
; broke the link more than once; a new special case is now one table row.
;
; Precedence: MapPaletteFunctions (map -> routine), then MapPalettes (map ->
; palette), then TilesetPalettes (tileset -> palette), then town/route by map
; ID, then an indoor map's wLastMap town. A MapPalettes row beats its map's
; tileset row, which Ecruteak's and Blackthorn's gyms rely on.
; Clobbers a, bc, de, hl.
GetOverworldPalette:
	ldh a, [hCurMap]
	ld hl, MapPaletteFunctions
	ld de, 3
	call IsInArray
	jr nc, .noFunction
	inc hl
	ld a, [hli]
	ld h, [hl]
	ld l, a
	jp hl
.noFunction
	ldh a, [hCurMap]
	ld hl, MapPalettes
	ld de, 2
	call IsInArray
	jr c, .found
	ld a, [wCurMapTileset]
	ld hl, TilesetPalettes
	call IsInArray ; de is still 2
	jr c, .found
	ldh a, [hCurMap]
	cp FIRST_INDOOR_MAP
	jr c, .townOrRoute
	ld a, [wLastMap] ; town or route that current dungeon or building is located
.townOrRoute
	cp NUM_CITY_MAPS
	jr c, .town
	ld a, PAL_ROUTE - 1
.town
	inc a ; a town's palette ID is its map ID + 1
	ret
.found
	inc hl
	ld a, [hl]
	ret

; Map -> palette routine (returns a = PAL_*). Each reads its procedural
; stage's SRAM variant byte, the same byte the enhanced path's
; ResolveEnhancedBasePalSet reads (custom_functions/func_enhancedcolor.asm),
; so the two colour systems always agree about which variant a run is in.
MapPaletteFunctions:
	db PROCEDURAL_CAVE_1
	dw ProcCaveOverworldPalette
	db PROCEDURAL_CAVE_SUBROOM
	dw ProcCaveOverworldPalette ; inherit the parent's range-checked saved theme
	db PROCEDURAL_FOREST
	dw ProcForestOverworldPalette
	db PROCEDURAL_FOREST_GROTTO
	dw ProcForestOverworldPalette
	db PROCEDURAL_FACILITY
	dw ProcFacilityOverworldPalette
	db -1

MapPalettes:
	db CERULEAN_CAVE_2F,  PAL_CAVE
	db CERULEAN_CAVE_B1F, PAL_CAVE
	db CERULEAN_CAVE_1F,  PAL_CAVE
	db LORELEIS_ROOM,     PAL_PALLET ; vanilla's `xor a / jr .town`
	db BRUNOS_ROOM,       PAL_CAVE
	; The Silph Co hub is always Saffron. Inheriting wLastMap made its colours
	; depend on the route in: a new game zero-fills wLastMap, and 0 is
	; PALLET_TOWN. wLastMap itself is left alone because Silph Co 1F's bottom
	; doors are LAST_MAP warps.
	db SILPH_CO_1F,       PAL_SAFFRON
	db SILPH_CO_B1F,      PAL_SAFFRON
	db SILPH_CO_DORM,     PAL_SAFFRON
	db SILPH_CO_VR,       PAL_SAFFRON
	db PALMS_ROOM,        PAL_SAFFRON
	db CREDIT_EXCHANGE,   PAL_SAFFRON
	; Vanilla maps a run enters from the lobby. Vanilla colours them by the town
	; whose door leads in, read from wLastMap; here wLastMap is the lobby, which
	; falls through to PAL_ROUTE. Maps whose vanilla entrance is on a route want
	; PAL_ROUTE anyway and need no row.
	db PEWTER_GYM,                PAL_PEWTER
	db CERULEAN_GYM,              PAL_CERULEAN
	db VERMILION_GYM,             PAL_VERMILION
	db CELADON_GYM,               PAL_CELADON
	db FUCHSIA_GYM,               PAL_FUCHSIA
	db SAFFRON_GYM,               PAL_SAFFRON
	db CINNABAR_GYM,              PAL_CINNABAR
	db VIRIDIAN_GYM,              PAL_VIRIDIAN
	db POKEMON_MANSION_1F,        PAL_CINNABAR
	db ROCKET_HIDEOUT_B1F,        PAL_CELADON
	db SS_ANNE_B1F,               PAL_VERMILION
	db SS_ANNE_B1F_ROOMS,         PAL_VERMILION
	db GAME_CORNER,               PAL_CELADON
	db FIGHTING_DOJO,             PAL_SAFFRON
	db COPYCATS_HOUSE_2F,         PAL_SAFFRON
	db MR_FUJIS_HOUSE,            PAL_LAVENDER
	db SS_ANNE_CAPTAINS_ROOM,     PAL_VERMILION
	db CINNABAR_LAB_FOSSIL_ROOM,  PAL_CINNABAR
	db POKEMON_FAN_CLUB,          PAL_VERMILION
	db WARDENS_HOUSE,             PAL_FUCHSIA
	db VIRIDIAN_SCHOOL_HOUSE,     PAL_VIRIDIAN
	db OLD_MANS_HOUSE,            PAL_VIRIDIAN
	db CERULEAN_TRASHED_HOUSE,    PAL_CERULEAN
	db REDS_HOUSE_1F,             PAL_PALLET
	db OAKS_LAB,                  PAL_PALLET
	db INDIGO_PLATEAU_LOBBY,      PAL_INDIGO
	db LANCES_ROOM,               PAL_INDIGO
	db CHAMPIONS_ROOM,            PAL_INDIGO
	db HALL_OF_FAME,              PAL_INDIGO
	; Maps with no vanilla colour. Azalea's gym and Flora's Grotto are green too,
	; which is what the lobby's wLastMap already gives them. Ecruteak's and
	; Blackthorn's rows override their CEMETERY tileset's grey.
	db VIOLET_GYM,                PAL_CERULEAN
	db GOLDENROD_GYM,             PAL_PINKMON
	db ECRUTEAK_GYM,              PAL_CAVE
	db CIANWOOD_GYM,              PAL_CAVE
	db OLIVINE_GYM,               PAL_PEWTER
	db MAHOGANY_GYM,              PAL_FOREST_WINTER ; FOREST tileset, winter patch
	db BLACKTHORN_GYM,            PAL_CERULEAN
	db IGAS_DOJO,                 PAL_FUCHSIA
	db KOGAS_ROOM,                PAL_INDIGO
	db WILLS_ROOM,                PAL_INDIGO
	db -1

TilesetPalettes:
	db CEMETERY, PAL_GRAYMON ; Pokemon Tower, Agatha, the procedural cemeteries
	db CAVERN,   PAL_CAVE    ; every cave without its own row above
	db -1

ProcCaveOverworldPalette:
	ld a, BANK(sProcCavePalette)
	ld hl, sProcCavePalette
	call ReadOverworldPaletteVariant
	; $ff on a save that predates the field, any out-of-range value, and
	; variant 0 all keep the default look. Only variant 1 (cold) remains; to add
	; one, bump PROC_CAVE_PAL_COUNT and add the ProcCavePalSets row on the
	; enhanced side.
	cp PROC_CAVE_PAL_COUNT
	jr nc, .default
	and a
	jr z, .default
	ld a, PAL_CAVE_COLD
	ret
.default
	ld a, PAL_CAVE
	ret

ProcForestOverworldPalette:
	ld a, BANK(sProcForestPalette)
	ld hl, sProcForestPalette
	call ReadOverworldPaletteVariant
	; 0 spring, 1 fall, 3 winter. Variant 2 (green) and anything past
	; PROC_FOREST_PAL_COUNT, $ff included, all fall through to the pre-2B green,
	; so no separate range check is needed.
	and a
	ld a, PAL_FOREST_SPRING
	ret z
	dec c              ; ReadOverworldPaletteVariant leaves the byte in c too
	ld a, PAL_FOREST_FALL
	ret z
	inc c ; restore original variant after the fall comparison
	ld a, c
	cp 3
	ld a, PAL_FOREST_WINTER
	ret z
	ld a, PAL_VIRIDIAN
	ret

ProcFacilityOverworldPalette:
	; Any nonzero byte, $ff included, is the Mansion look: unchanged from the
	; compare chain this replaced, which had no range check here.
	ld a, BANK(sProcFacilityPalette)
	ld hl, sProcFacilityPalette
	call ReadOverworldPaletteVariant
	and a
	ld a, PAL_ROUTE    ; 0 = PowerPlant (greenish route palette)
	ret z
	ld a, PAL_CINNABAR ; Mansion (reddish Cinnabar palette)
	ret

; a = SRAM bank, hl = address. Returns the byte in a and c, with SRAM closed
; and rBMODE back to simple. Same open/read/close shape as the enhanced path's
; ReadProcPaletteVariant, which lives in another bank.
ReadOverworldPaletteVariant:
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

; used when a Pokemon is the only thing on the screen
; such as evolution, trading and the Hall of Fame
SetPal_PokemonWholeScreen:
	push bc
	ld hl, PalPacket_Empty
	ld de, wPalPacket
	ld bc, $10
	call CopyData
	pop bc
	bit 0, c ; 1 = black silhouette, 2 = shiny
	ld a, PAL_BLACK
	jr nz, .next
	ld a, [wWholeScreenPaletteMonSpecies]
	call DeterminePaletteIDOutOfBattle
	; Its form's palette, if any (evolution, Hall of Fame). Callers that set
	; the species also set wWholeScreenPaletteMonForm (0 when unknown).
	push bc
	push af
	ld a, [wWholeScreenPaletteMonSpecies]
	ld d, a
	ld a, [wWholeScreenPaletteMonForm]
	ld e, a
	farcall GetFormPalette
	pop af
	inc e
	dec e                      ; z = no form palette; a keeps the species one
	jr z, .checkShiny
	ld a, e
.checkShiny
	pop bc
	bit 1, c
	call nz, ShinyPaletteConvert
.next
	ld [wPalPacket + 1], a
	ld hl, wPalPacket
	ld de, BlkPacket_WholeScreen
	ret

SetPal_TrainerCard:
; The packet is built per card SLOT (slots fill in defeat order with any of 17
; leaders), not per badge bit as vanilla did; see trainer_card_colors.asm.
	farcall RogueBuildCardBlkPacket
	ld hl, PalPacket_TrainerCard
	ld de, wTrainerCardBlkPacket
	ret

SetPalFunctions:
; entries correspond to SET_PAL_* constants
	dw SetPal_BattleBlack
	dw SetPal_Battle
	dw SetPal_TownMap
	dw SetPal_StatusScreen
	dw SetPal_Pokedex
	dw SetPal_Slots
	dw SetPal_TitleScreen
	dw SetPal_NidorinoIntro
	dw SetPal_Generic
	dw SetPal_Overworld
	dw SetPal_PartyMenu
	dw SetPal_PokemonWholeScreen
	dw SetPal_GameFreakIntro
	dw SetPal_TrainerCard


DeterminePaletteID:
	bit TRANSFORMED, a ; a is battle status 3
	ld a, PAL_GRAYMON  ; if the mon has used Transform, use Ditto's palette
	ret nz
	ld a, [hl]
DeterminePaletteIDOutOfBattle:
	ld [wPokedexNum], a
	and a ; is the mon index 0?
	jr z, .skipDexNumConversion
	push bc
	predef IndexToPokedex
	pop bc
	ld a, [wPokedexNum]
.skipDexNumConversion
	ld e, a
	ld d, 0
	ld hl, MonsterPalettes ; not just for Pokemon, Trainers use it too
	add hl, de
	ld a, [hl]
	ret

InitPartyMenuBlkPacket:
	ld hl, BlkPacket_PartyMenu
	ld de, wPartyMenuBlkPacket
	ld bc, $30
	jp CopyData

UpdatePartyMenuBlkPacket:
; Update the blk packet with the palette of the HP bar that is
; specified in [wWhichPartyMenuHPBar].
	ld hl, wPartyMenuHPBarColors
	ld a, [wWhichPartyMenuHPBar]
	ld e, a
	ld d, 0
	add hl, de
	ld e, l
	ld d, h
	ld a, [de]
	and a
	ld e, (1 << 2) | 1 ; green
	jr z, .next
	dec a
	ld e, (2 << 2) | 2 ; yellow
	jr z, .next
	ld e, (3 << 2) | 3 ; red
.next
	push de
	ld hl, wPartyMenuBlkPacket + 8 + 1
	ld bc, 6
	ld a, [wWhichPartyMenuHPBar]
	call AddNTimes
	pop de
	ld [hl], e
	ret

SendSGBPacket:
;check number of packets
	ld a, [hl]
	and $07
	ret z
; store number of packets in B
	ld b, a
.loop2
; save B for later use
	push bc
; disable ReadJoypad to prevent it from interfering with sending the packet
	ld a, 1
	ldh [hDisableJoypadPolling], a
; send RESET signal (P14=LOW, P15=LOW)
	xor a ; JOYP_SGB_START
	ldh [rJOYP], a
; set P14=HIGH, P15=HIGH
	ld a, JOYP_SGB_FINISH
	ldh [rJOYP], a
;load length of packets (16 bytes)
	ld b, 16
.nextByte
;set bit counter (8 bits per byte)
	ld e, 8
; get next byte in the packet
	ld a, [hli]
	ld d, a
.nextBit0
	bit 0, d
; if 0th bit is not zero set P14=HIGH, P15=LOW (send bit 1)
	ld a, JOYP_SGB_ONE
	jr nz, .next0
; else (if 0th bit is zero) set P14=LOW, P15=HIGH (send bit 0)
	ld a, JOYP_SGB_ZERO
.next0
	ldh [rJOYP], a
; must set P14=HIGH,P15=HIGH between each "pulse"
	ld a, JOYP_SGB_FINISH
	ldh [rJOYP], a
; rotation will put next bit in 0th position (so  we can always use command
; "bit 0, d" to fetch the bit that has to be sent)
	rr d
; decrease bit counter so we know when we have sent all 8 bits of current byte
	dec e
	jr nz, .nextBit0
	dec b
	jr nz, .nextByte
; send bit 0 as a "stop bit" (end of parameter data)
	ld a, JOYP_SGB_ZERO
	ldh [rJOYP], a
; set P14=HIGH,P15=HIGH
	ld a, JOYP_SGB_FINISH
	ldh [rJOYP], a
	xor a
	ldh [hDisableJoypadPolling], a
; wait for about 70000 cycles
	call Wait7000
; restore (previously pushed) number of packets
	pop bc
	dec b
; return if there are no more packets
	ret z
; else send 16 more bytes
	jr .loop2

LoadSGB:
	xor a
	ld [wOnSGB], a
	call CheckSGB
	jr c, .setFlag
; Not an SGB. shinpokered's LoadSGB still raises wOnSGB when running on colour
; hardware ("if on gbc, set SGB flag but skip all the SGB vram stuff"), because
; wOnSGB is what gates the colour path in RunPaletteCommand and in eight other
; consumers - mon_icons (party menu sprites), slot_machine, trade, hall of fame,
; player_animations and three battle animation sites. This used to `ret nc`
; here, so a real CGB left the flag at 0 and every one of those took the DMG
; branch. Falling through keeps us byte-faithful to the reference.
	ld a, [wOnCGB]
	and a
	ret z
.setFlag
	ld a, 1
	ld [wOnSGB], a
	ld a, [wOnCGB]
	and a
	ret nz ; on CGB, skip all the SGB VRAM work below
	di
	call PrepareSuperNintendoVRAMTransfer
	ei
	ld a, 1
	ld [wCopyingSGBTileData], a
	ld de, ChrTrnPacket
	ld hl, SGBBorderGraphics
	call CopyGfxToSuperNintendoVRAM
	ld a, 2
	ld [wCopyingSGBTileData], a
	ld de, PctTrnPacket
	ld hl, BorderPalettes
	call CopyGfxToSuperNintendoVRAM
	xor a
	ld [wCopyingSGBTileData], a
	ld de, PalTrnPacket
	ld hl, SuperPalettes
	call CopyGfxToSuperNintendoVRAM
	call ClearVram
	ld hl, MaskEnCancelPacket
	jp SendSGBPacket

PrepareSuperNintendoVRAMTransfer:
	ld hl, .packetPointers
	ld c, 9
.loop
	push bc
	ld a, [hli]
	push hl
	ld h, [hl]
	ld l, a
	call SendSGBPacket
	pop hl
	inc hl
	pop bc
	dec c
	jr nz, .loop
	ret

.packetPointers
; Only the first packet is needed.
	dw MaskEnFreezePacket
	dw DataSndPacket1
	dw DataSndPacket2
	dw DataSndPacket3
	dw DataSndPacket4
	dw DataSndPacket5
	dw DataSndPacket6
	dw DataSndPacket7
	dw DataSndPacket8

CheckSGB:
; Returns whether the game is running on an SGB in carry.
	ld hl, MltReq2Packet
	di
	call SendSGBPacket
	ld a, 1
	ldh [hDisableJoypadPolling], a
	ei
	call Wait7000
	ldh a, [rJOYP]
	and JOYP_SGB_MLT_REQ
	cp JOYP_SGB_MLT_REQ
	jr nz, .isSGB
	ld a, JOYP_SGB_ZERO
	ldh [rJOYP], a
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	call Wait7000
	call Wait7000
	ld a, JOYP_SGB_FINISH
	ldh [rJOYP], a
	call Wait7000
	call Wait7000
	ld a, JOYP_SGB_ONE
	ldh [rJOYP], a
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	call Wait7000
	vc_hook Unknown_network_reset
	call Wait7000
	ld a, JOYP_SGB_FINISH
	ldh [rJOYP], a
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	ldh a, [rJOYP]
	call Wait7000
	call Wait7000
	ldh a, [rJOYP]
	and JOYP_SGB_MLT_REQ
	cp JOYP_SGB_MLT_REQ
	jr nz, .isSGB
	call SendMltReq1Packet
	and a
	ret
.isSGB
	call SendMltReq1Packet
	scf
	ret

SendMltReq1Packet:
	ld hl, MltReq1Packet
	call SendSGBPacket
	jp Wait7000

CopyGfxToSuperNintendoVRAM:
	di
	push de
	call DisableLCD
	ld a, $e4
	ldh [rBGP], a
	ld de, vChars1
	ld a, [wCopyingSGBTileData]
	and a
	jr z, .standardCopy
	dec a
	jr z, .borderTiles
	call CopySGBTilemapPals
	jr .next
.borderTiles
	call CopySGBBorderTiles
	jr .next
.standardCopy
	ld bc, 256 tiles
	call CopyData
.next
	ld hl, vBGMap0
	ld de, TILEMAP_WIDTH - SCREEN_WIDTH
	ld a, $80
	ld c, (256 + SCREEN_WIDTH - 1) / SCREEN_WIDTH ; enough rows to fit 256 tiles
.loop
	ld b, SCREEN_WIDTH
.innerLoop
	ld [hli], a
	inc a
	dec b
	jr nz, .innerLoop
	add hl, de
	dec c
	jr nz, .loop
	ld a, LCDC_DEFAULT
	ldh [rLCDC], a
	pop hl
	call SendSGBPacket
	xor a
	ldh [rBGP], a
	ei
	ret

Wait7000:
; Each loop takes 9 cycles so this routine actually waits 63000 cycles.
	ld de, 7000
.loop
	nop
	nop
	nop
	dec de
	ld a, d
	or e
	jr nz, .loop
	ret

SendSGBPackets:
	ld a, [wOnCGB]
	and a
	jr z, .notCGB
	push de
	call InitCGBPalettes
	pop de ; the ATTR_BLK packet; must be DE, farcall clobbers HL
	farcall LoadCGBScreenAttributesForBlkPacket
	; ShinRed waits for the newly installed palette and attribute state to be
	; presented before returning to the caller. Without this, BGB can remain on
	; the cleared frame using the previous screen's colors until the next menu
	; input supplies another frame boundary.
	ldh a, [rLCDC]
	and LCDC_ENABLE
	ret z
	call Delay3
	ret
.notCGB
	push de
	call SendSGBPacket
	pop hl
	jp SendSGBPacket

; Bill's PC keeps its screen-specific packets in its own bank. The caller
; copies both to this fixed WRAM buffer because Bankswitch uses hl for the
; destination routine address and therefore cannot pass a ROM/WRAM pointer.
SendBillsPCPackets::
	ld hl, wTextBoxBuffer
	jp SendSGBPackets

InitCGBPalettes:
; ShinRed's palette initialization contract, compacted into one four-entry loop.
; Each selected base palette is transformed through the current DMG BGP, OBP0,
; and OBP1 patterns before reaching hardware. DMGPalToGBCPal also maintains the
; wLast* caches, so repeated menu transitions cannot skip a required update.
; Red Rogue keeps the palette workspace in manually managed WRAM bank 2, hence
; the interrupt and rSVBK save/restore around the complete operation.
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a

	inc hl ; skip PAL_SET command byte
	ld c, 0 ; active palette index
.palLoop
	ld a, [hli] ; palette ID, low byte
	inc hl ; high byte is always zero
	push hl ; packet cursor
	call GetGBCBasePalAddress ; de = selected CGB base palette

	push de
	ld hl, w2GBCBasePalPointers
	ld b, 0
	add hl, bc
	add hl, bc
	ld [hl], e
	inc hl
	ld [hl], d
	pop de

	xor a ; CONVERT_BGP
	call DMGPalToGBCPal
	ld a, c
	call TransferCurBGPData
	ld a, CONVERT_OBP0
	call DMGPalToGBCPal
	ld a, c
	call TransferCurOBPData
	ld a, CONVERT_OBP1
	call DMGPalToGBCPal
	ld a, c
	add 4
	call TransferCurOBPData

	pop hl
	inc c
	ld a, c
	cp 4
	jr c, .palLoop
	call WriteOwnObjPals

	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret
    
    DMGPalToGBCPal::	;gbcnote - new function
; Populate wGBCPal with colors from a base palette, selected using one of the
; DMG palette registers.
; Input:
; a = which DMG palette register
; de = address of GBC base palette
	and a
	jr nz, .notBGP
	ld a, [rBGP]
	ld [wLastBGP], a
	jr .convert
.notBGP
	dec a
	jr nz, .notOBP0
	ld a, [rOBP0]
	ld [wLastOBP0], a
	jr .convert
.notOBP0
	ld a, [rOBP1]
	ld [wLastOBP1], a
.convert
	; fallthrough
; a = palette data (a DMG palette register's value), de = as above.
ConvertDMGPal:

DEF NUM_COLORS = 4
;"A" now holds the palette data
DEF color_index = 0
	REPT NUM_COLORS
		ld b, a	;"B" now holds the palette data
		and %11	;"A" now has just the value for the shade of palette color 0
		call .GetColorAddress
		;copy the color that HL points to into wGBCPal offset by the loop
		ld a, [hli]
		ld [wGBCPal + color_index * 2], a
		ld a, [hl]
		ld [wGBCPal + color_index * 2 + 1], a

		IF color_index < (NUM_COLORS + -1)
			ld a, b	;restore the palette data back into "A"
			;rotate the palette data bits twice to the right so the next color in line becomes color 0
			rrca
			rrca
		ENDC
DEF color_index = color_index + 1
	ENDR
	ret
.GetColorAddress:
	add a	;double the value of the shade in "A"
	ld l, a	;load 2x shade value into "L"
	xor a	;zero "A"
	ld h, a	;and load it to "H", so HL is now [00|2x shade]
	add hl, de	;HL now holds the base palette address offset by 2x shade in bytes (base, base+2, base+4, or base+6)
	ret

TransferCurBGPData::
; a = indexed offset of wGBCBasePalPointers
	push de
	;multiply index by 8 since each index represents 8 bytes worth of data
	add a
	add a
	add a
	or $80 ; set auto-increment bit of rBGPI
	ld [rBGPI], a
	ld de, rBGPD
	ld hl, wGBCPal
	ld a, [rLCDC]
	and LCDC_ENABLE
	jr nz, .lcdEnabled
	rept NUM_COLORS
	call TransferPalColorLCDDisabled
	endr
	jr .done
.lcdEnabled
	rept NUM_COLORS
	call TransferPalColorLCDEnabled
	endr
.done
	pop de
	ret	
    
    BufferBGPPal::
; Copy wGBCPal to palette a in wBGPPalsBuffer.
; a = indexed offset of wGBCBasePalPointers
	push de
	;multiply index by 8 since each index represents 8 bytes worth of data
	add a
	add a
	add a
	ld l, a
	xor a
	ld h, a
	ld de, wBGPPalsBuffer
	add hl, de	;hl now points to wBGPPalsBuffer + 8*index
	ld de, wGBCPal
	ld c, PAL_SIZE
.loop	;copy the 8 bytes of wGBCPal to its indexed spot in wBGPPalsBuffer
	ld a, [de]
	ld [hli], a
	inc de
	dec c
	jr nz, .loop
	pop de
	ret
	
TransferBGPPals::
; Transfer the buffered BG palettes.
	ld a, [rLCDC]
	and LCDC_ENABLE
	jr z, .lcdDisabled
	; have to wait until LCDC is disabled
	; LCD should only ever be disabled during the V-blank period to prevent hardware damage
	di	;disable interrupts
.waitLoop
	ld a, [rLY]
	cp 144	;V-blank can be confirmed when the value of LY is greater than or equal to 144
	jr c, .waitLoop
.lcdDisabled
	call .DoTransfer
	ei	;enable interrupts
	ret
.DoTransfer:
	xor a
	or $80 ; set the auto-increment bit of rBPGI
	ld [rBGPI], a
	ld de, rBGPD
	ld hl, wBGPPalsBuffer
	ld c, 4 * PAL_SIZE
.loop
	ld a, [hli]
	ld [de], a
	dec c
	jr nz, .loop
;GBCnote - the version for non-enhanced GBC colors should white out BGP 4-7 since it is not used. prevents problems.
	ld c, 2 * PAL_SIZE
.loop2
	ld a, $ff
	ld [de], a
	ld a, $7f
	ld [de], a
	dec c
	jr nz, .loop2
	ret

TransferCurOBPData:
; a = indexed offset of wGBCBasePalPointers
	push de
	;multiply index by 8 since each index represents 8 bytes worth of data
	add a
	add a
	add a
	or $80 ; set auto-increment bit of OBPI
	ld [rOBPI], a
	ld de, rOBPD
	ld hl, wGBCPal
	ld a, [rLCDC]
	and LCDC_ENABLE
	jr nz, .lcdEnabled
	rept NUM_COLORS
	call TransferPalColorLCDDisabled
	endr
	jr .done
.lcdEnabled
	rept NUM_COLORS
	call TransferPalColorLCDEnabled
	endr
.done
	pop de
	ret	

TransferPalColorLCDEnabled:
; Transfer a palette color while the LCD is enabled.
; In case we're already in H-blank or V-blank, wait for it to end. This is a
; precaution so that the transfer doesn't extend past the blanking period.
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr z, TransferPalColorLCDEnabled	;repeat if still in h-blank or v-blank
; Wait for H-blank or V-blank to begin.
.notInBlankingPeriod
	ld a, [rSTAT]
	and %10 ; mask for non-V-blank/non-H-blank STAT mode
	jr nz, .notInBlankingPeriod
; fall through
TransferPalColorLCDDisabled:
; Transfer a palette color while the LCD is disabled.
	ld a, [hli]
	ld [de], a
	ld a, [hli]
	ld [de], a
	ret

; Banked bodies for the HOME UpdateGBCPal_* entry stubs. Keep the hardware and
; no-change gates from Shin Red, then tail-call the conversion routines in this
; same section.
; All three in one bank switch, for LoadGBPal_ on every overworld frame
; (FOLLOWUPS #12, Step B). Sequential on purpose: the Enhanced BGP update marks
; the OBP caches current itself, so each body must compare after the previous
; one has run, exactly as three separate calls did.
UpdateGBCPal_All_::
	call UpdateGBCPal_BGP_
	call UpdateGBCPal_OBP0_
	jp UpdateGBCPal_OBP1_

UpdateGBCPal_BGP_::
	ldh a, [hGBC]
	and a
	ret z
	ldh a, [rBGP]
	ld b, a
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	ld a, [wLastBGP]
	ld c, a
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ld a, c
	cp b
	ret z
	jp _UpdateGBCPal_BGP

UpdateGBCPal_OBP0_::
	ldh a, [hGBC]
	and a
	ret z
	ldh a, [rOBP0]
	ld b, a
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	ld a, [wLastOBP0]
	ld c, a
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ld a, c
	cp b
	ret z
	ld d, CONVERT_OBP0
	jp _UpdateGBCPal_OBP

UpdateGBCPal_OBP1_::
	ldh a, [hGBC]
	and a
	ret z
	ldh a, [rOBP1]
	ld b, a
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	ld a, [wLastOBP1]
	ld c, a
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ld a, c
	cp b
	ret z
	ld d, CONVERT_OBP1
	jp _UpdateGBCPal_OBP
	
_UpdateGBCPal_BGP::
;use a different function if doing enhanced GBC overworld palettes
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	jr z, .notEnhancedGBC
	ld hl, wRogueFlagsBitfield2
	bit 3, [hl]
	jr z, .notEnhancedGBC
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	callfar UpdateEnhancedGBCPal_BGP
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret
.notEnhancedGBC
	
;;We're on a GBC and this stuff takes a while. Switch to double speed mode if not already.
;	ld a, [rKEY1]
;	bit 7, a
;	ld a, $ff
;	jr nz, .doublespeed	
;	predef SetCPUSpeed
;	xor a
;.doublespeed
;	push af

	;prevent the BGmap from updating during vblank 
	;because this is going to take a frame or two in order to fully run
	;otherwise a partial update (like during a screen whiteout) can be distracting
	ld hl, wRogueFlagsBitfield2
	set 6, [hl]
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a

	ld bc, $0000	;BC is going to track the index
.loop	
	ld hl, wGBCBasePalPointers
	push bc
	rlc c
	add hl, bc
	ld a, [hli]
	ld e, a
	ld a, [hl]
	ld d, a
	xor a ; CONVERT_BGP
	call DMGPalToGBCPal
	pop bc
	push bc
	ld a, c
	call BufferBGPPal	; Copy wGBCPal to palette indexed in wBGPPalsBuffer.
	pop bc
	inc c
	ld a, c
	cp NUM_ACTIVE_PALS
	jr c, .loop

; commenting this out and doing a proper loop to save space
;index = 0
;	REPT NUM_ACTIVE_PALS
;		ld a, [wGBCBasePalPointers + index * 2]
;		ld e, a
;		ld a, [wGBCBasePalPointers + index * 2 + 1]
;		ld d, a
;		xor a ; CONVERT_BGP
;		call DMGPalToGBCPal
;		ld a, index
;		call BufferBGPPal	; Copy wGBCPal to palette indexed in wBGPPalsBuffer.
;index = index + 1
;	ENDR

	call TransferBGPPals	;Transfer wBGPPalsBuffer contents to rBGPD
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ld hl, wRogueFlagsBitfield2	;re-allow BGmap updates
	res 6, [hl]
	
;	pop af
;	inc a
;	ret z	;return now if 2x cpu mode was already active at the start of this function
;	;otherwise return to single cpu mode and return
;	predef SingleCPUSpeed
	ret    
    
 _UpdateGBCPal_OBP::
;use a different function if doing enhanced GBC overworld palettes
	ld a, [wOptions2]
	bit BIT_ENHANCED_COLORS, a
	jr z, .notEnhancedGBC
	ld hl, wRogueFlagsBitfield2
	bit 3, [hl]
	jr z, .notEnhancedGBC
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	callfar UpdateEnhancedGBCPal_OBP
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	ret
.notEnhancedGBC

;;We're on a GBC and this stuff takes a while. Switch to double speed mode if not already.
;	ld a, [rKEY1]
;	bit 7, a
;	ld a, $ff
;	jr nz, .doublespeed	
;	predef SetCPUSpeed
;	xor a
;.doublespeed
;	push af

; d then c = CONVERT_OBP0 or CONVERT_OBP1
	ld a, d
	ld c, a
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a

	ld de, $0000	;DE is going to track the index
.loop
	ld a, c
	cp CONVERT_OBP1
	jr nz, .ordinary
	push de
	call OwnObjPalette
	pop de
	jr nz, .nextPal ; a Pokemon's own color: the OBP0 pass writes it
.ordinary
	ld hl, wGBCBasePalPointers
	push de
	rlc e
	add hl, de

	ld a, [hli]
	ld e, a
	ld a, [hl]
	ld d, a
	ld a, c
	call DMGPalToGBCPal
	ld a, c
	dec a
	rlca
	rlca

	pop de
	add e
	;OBP0: a = 0, 1, 2, or 3
	;OBP1: a = 4, 5, 6, or 7
	call TransferCurOBPData	;this preserves DE

.nextPal
	inc e
	ld a, e
	cp NUM_ACTIVE_PALS
	jr c, .loop
	dec c
	call z, WriteOwnObjPals ; the OBP0 pass
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	
; commenting this out and doing a proper loop to save space
;index = 0
;	REPT NUM_ACTIVE_PALS
;		ld a, [wGBCBasePalPointers + index * 2]
;		ld e, a
;		ld a, [wGBCBasePalPointers + index * 2 + 1]
;		ld d, a
;		ld a, c
;		call DMGPalToGBCPal
;		ld a, c
;		dec a
;		rlca
;		rlca
;
;		IF index > 0
;			IF index == 1
;				inc a
;			ELSE
;				add index
;			ENDC
;		ENDC
;		;OBP0: a = 0, 1, 2, or 3
;		;OBP1: a = 4, 5, 6, or 7
;		call TransferCurOBPData
;index = index + 1
;	ENDR

;	pop af
;	inc a
;	ret z	;return now if 2x cpu mode was already active at the start of this function
;	;otherwise return to single cpu mode and return
;	predef SingleCPUSpeed
	ret
	

CopySGBBorderTiles:
; SGB tile data is stored in a 4BPP planar format.
; Each tile is 32 bytes. The first 16 bytes contain bit planes 1 and 2, while
; the second 16 bytes contain bit planes 3 and 4.
; This function converts 2BPP planar data into this format by mapping
; 2BPP colors 0-3 to 4BPP colors 0-3. 4BPP colors 4-15 are not used.
	ld b, 128
.tileLoop
; Copy bit planes 1 and 2 of the tile data.
	ld c, TILE_SIZE
.copyLoop
	ld a, [hli]
	ld [de], a
	inc de
	dec c
	jr nz, .copyLoop

; Zero bit planes 3 and 4.
	ld c, 16
	xor a
.zeroLoop
	ld [de], a
	inc de
	dec c
	jr nz, .zeroLoop

	dec b
	jr nz, .tileLoop
	ret

CopySGBTilemapPals:
; Copy the trimmed border tilemap, filling the GB screen and omitted tail with
; zeroes while leaving the source pointer ready for the three SGB palettes.
	ld bc, (6 + SCREEN_WIDTH + 6) * 5 * 2
	call CopyData
	ld b, SCREEN_HEIGHT
.loop
	push bc
	ld bc, 6 * 2
	call CopyData
	ld bc, SCREEN_WIDTH * 2
	call ClearBytes
	ld bc, 6 * 2
	call CopyData
	pop bc
	dec b
	jr nz, .loop
	ld bc, (6 + SCREEN_WIDTH + 6) * 5 * 2
	call CopyData
	ld bc, $100
	call ClearBytes
	ld bc, 3 * 16 * COLOR_SIZE
	call CopyData
	ret

ClearBytes::
; Clear bc bytes at de.
.loop
	xor a
	ld [de], a
	inc de
	dec bc
	ld a, c
	or b
	jr nz, .loop
	ret
    
 GetGBCBasePalAddress:: ;gbcnote - new function
; Input: a = palette ID
; Output: de = palette address
	push hl
	ld l, a
	xor a
	ld h, a
	add hl, hl
	add hl, hl
	add hl, hl
	ld de, CGBPalettes
	add hl, de
	ld a, l
	ld e, a
	ld a, h
	ld d, a
	pop hl
	ret   
    ;gbcnote - This function loads the palette for a given pokemon index in wcf91 into a specified palette register on the GBC
;d = CONVERT_OBP0, CONVERT_OBP1, or CONVERT_BGP
;e = palette register # (0 to 7)
TransferMonPal:
	ldh a, [hGBC]
	and a
	ret z 
	push bc
	ld c, e
	ld b, d
	ld a, [wCurItem]
	cp VICTREEBEL+1
	jr c, .isMon
	sub VICTREEBEL+1
.back	
	call GetGBCBasePalAddress
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	ld a, b
	call DMGPalToGBCPal
	ld a, b
	and a
	jr z, .do_bgp
	ld a, c
	call TransferCurOBPData
	jr .done
.do_bgp
	ld a, c
	call TransferCurBGPData

.done
	ld a, 1
	ldh [rSVBK], a
	pop af
	ldh [rSVBK], a
	pop af
	ldh [rIE], a
	pop bc
	ret
.isMon	
	call DeterminePaletteIDOutOfBattle
	jr .back
    
;joenote - This is a function specifically for translating the default pokeyellow pals into the GBC color buffer
;DE is passed-in containing the address of a pal pattern...like FadePal4 or something
BufferAllPokeyellowColorsGBC:
	ldh a, [rIE]
	push af
	xor a
	ldh [rIE], a
	ldh a, [rSVBK]
	push af
	ld a, 2
	ldh [rSVBK], a
	call .BGP0to3Loop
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
	; All saved registers belong to the bank-2 stack. .ReadMasterPals reads the
	; base palette pointers out of w2GBCBasePalPointers, so it has to run with
	; bank 2 still selected. Switch to bank 1 only for the gamma predef, then
	; return to bank 2 before restoring them.
	push bc
	push de
	push hl
	ld c, a ; .ReadMasterPals reads the color index back out of c
	call .ReadMasterPals	;get the color into DE
	ld a, 1
	ldh [rSVBK], a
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
;first grab the correct base palette from wGBCBasePalPointers
;the offset of the correct pointer corresponds to double the value of bits 2 and 3 of the wGBCColorControl value
;
; Red Rogue: verbatim port of shinpokered's
; BufferAllPokeyellowColorsGBC.ReadMasterPals. What was here before was an
; accidental copy of the ENHANCED routine's body, carrying two defects:
;   1. it named GBCEnhancedOverworldPalettes, which lives in bank $2C, from
;      this bank-$1C section. The label assembles fine but the [hl] reads ran
;      with bank $1C mapped, so every colour was really unrelated bank-$1C
;      bytes reinterpreted as RGB. That is why the fade tint changed between
;      commits with no edits to the fade system.
;   2. the caller clobbered a with its rSVBK write before calling in, so the
;      palette index was always 0 and all four BG palettes came out identical.
	push de ;need the value in DE for later because it holds the pal pattern like FadePal4 or something

	ld a, c
	sub 32 + FOLLOWER_OBJ_PAL * 4
	jr c, .notFollower
	rrca
	rrca
	and %11
	ld e, a
	ld d, 0
	call OwnObjPalette
	jr z, .notFollower
	ld b, [hl]
	ld h, d
	ld l, e
	pop de
	dec de ; from the rOBP1 pattern to the rOBP0 one
	ld a, [de]
	call OwnObjPattern
	jr .gotPattern
.notFollower
	ld a, c
	and %00001100
	rrca
	rrca
	ld de, $0000
	ld e, a
	ld hl, wGBCBasePalPointers
	add hl, de
	add hl, de

;load the low byte of the pointer address
	ld a, [hli]
	ld e, a
;load the high byte of the pointer address
	ld a, [hli]
	ld d, a
;point HL to the base pal address
	ld h, d
	ld l, e

	pop de ;get the pal pattern back
	ld a, [de]
.gotPattern
	;now put the pattern in E and make D zero
	ld d, 0
	ld e, a

;need to look at the last two bits of wGBCColorControl to determine which hardware pal color is desired
; c holds that index; reading w2GBCColorControl directly would work here too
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

INCLUDE "data/sgb/sgb_packets.asm"

INCLUDE "data/pokemon/palettes.asm"

INCLUDE "data/sgb/sgb_palettes.asm"
INCLUDE "data/gfx/cgb_palettes.asm"

INCLUDE "data/sgb/sgb_border.asm"
