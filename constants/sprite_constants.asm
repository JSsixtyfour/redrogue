; overworld sprites
; SpriteSheetPointerTable indexes (see data/sprites/sprites.asm)
	const_def
	const SPRITE_NONE                    ; $00
	const SPRITE_RED                     ; $01
	const SPRITE_BLUE                    ; $02
	const SPRITE_OAK                     ; $03
	const SPRITE_YOUNGSTER               ; $04
	const SPRITE_MONSTER                 ; $05
	const SPRITE_COOLTRAINER_F           ; $06
	const SPRITE_COOLTRAINER_M           ; $07
	const SPRITE_LITTLE_GIRL             ; $08
	const SPRITE_BIRD                    ; $09
	const SPRITE_MIDDLE_AGED_MAN         ; $0a
	const SPRITE_GAMBLER                 ; $0b
	const SPRITE_SUPER_NERD              ; $0c
	const SPRITE_GIRL                    ; $0d
	const SPRITE_HIKER                   ; $0e
	const SPRITE_BEAUTY                  ; $0f
	const SPRITE_GENTLEMAN               ; $10
	const SPRITE_DAISY                   ; $11
	const SPRITE_BIKER                   ; $12
	const SPRITE_SAILOR                  ; $13
	const SPRITE_COOK                    ; $14
	const SPRITE_BIKE_SHOP_CLERK         ; $15
	const SPRITE_MR_FUJI                 ; $16
	const SPRITE_GIOVANNI                ; $17
	const SPRITE_ROCKET                  ; $18
	const SPRITE_CHANNELER               ; $19
	const SPRITE_WAITER                  ; $1a
	const SPRITE_SILPH_WORKER_F          ; $1b
	const SPRITE_MIDDLE_AGED_WOMAN       ; $1c
	const SPRITE_BRUNETTE_GIRL           ; $1d
	const SPRITE_LANCE                   ; $1e
	const SPRITE_CHANSEY                 ; $1f
	const SPRITE_SCIENTIST               ; $20
	const SPRITE_ROCKER                  ; $21
	const SPRITE_SWIMMER                 ; $22
	const SPRITE_SAFARI_ZONE_WORKER      ; $23
	const SPRITE_GYM_GUIDE               ; $24
	const SPRITE_GRAMPS                  ; $25
	const SPRITE_CLERK                   ; $26
	const SPRITE_FISHING_GURU            ; $27
	const SPRITE_GRANNY                  ; $28
	const SPRITE_NURSE                   ; $29
	const SPRITE_LINK_RECEPTIONIST       ; $2a
	const SPRITE_SILPH_PRESIDENT         ; $2b
	const SPRITE_SILPH_WORKER_M          ; $2c
	const SPRITE_WARDEN                  ; $2d
	const SPRITE_CAPTAIN                 ; $2e
	const SPRITE_FISHER                  ; $2f
	const SPRITE_KOGA                    ; $30
	const SPRITE_GUARD                   ; $31
	const SPRITE_PIKACHU                 ; $32
	const SPRITE_MOM                     ; $33
	const SPRITE_BALDING_GUY             ; $34
	const SPRITE_LITTLE_BOY              ; $35
	const SPRITE_VOLTORB_DECO            ; $36
	const SPRITE_GAMEBOY_KID             ; $37
	const SPRITE_FAIRY                   ; $38
	const SPRITE_AGATHA                  ; $39
	const SPRITE_BRUNO                   ; $3a
	const SPRITE_LORELEI                 ; $3b
	const SPRITE_SEEL                    ; $3c
	const SPRITE_OMANYTE_DECO            ; $3d
	const SPRITE_SNORLAX_DECO            ; $3e
DEF FIRST_STILL_SPRITE EQU const_value
	const SPRITE_POKE_BALL               ; $3f
	const SPRITE_FOSSIL                  ; $40
	const SPRITE_BOULDER                 ; $41
	const SPRITE_PAPER                   ; $42
	const SPRITE_POKEDEX                 ; $43
	const SPRITE_CLIPBOARD               ; $44
	const SPRITE_SNORLAX                 ; $45
	const SPRITE_UNUSED_OLD_AMBER        ; $46
	const SPRITE_OLD_AMBER               ; $47
	const SPRITE_UNUSED_GAMBLER_ASLEEP_1 ; $48
	const SPRITE_UNUSED_GAMBLER_ASLEEP_2 ; $49
	DEF SPRITE_LOBBY_MOVE_RELEARNER EQU SPRITE_UNUSED_GAMBLER_ASLEEP_1
	DEF SPRITE_LOBBY_DAYCARE_LADY   EQU SPRITE_UNUSED_GAMBLER_ASLEEP_2
	const SPRITE_GAMBLER_ASLEEP          ; $4a
DEF FIRST_EXTRA_WALKING_SPRITE EQU const_value
	const SPRITE_JESSIE                 ; $4b
	const SPRITE_JAMES                  ; $4c
	const SPRITE_OFFICER_JENNY          ; $4d
	const SPRITE_GREEN                  ; $4e
	const SPRITE_DODUO                  ; $4f
	const SPRITE_PSYDUCK                ; $50
	const SPRITE_NIDORINO               ; $51
	const SPRITE_KABUTO                 ; $52
	const SPRITE_SPEAROW                ; $53
	const SPRITE_CUBONE                 ; $54
	const SPRITE_ARTICUNO               ; $55
	const SPRITE_ZAPDOS                 ; $56
	const SPRITE_MOLTRES                ; $57
	const SPRITE_MEWTWO                 ; $58
	; Yellow Legacy batch 2 (2026-09-25). Every sheet is a padded 384-byte
	; walking sheet (gfx/sprites.asm), so all stay in this walking-slot range.
	const SPRITE_FEAROW                 ; $59 full walking sheets: followers + dolls
	const SPRITE_KANGASKHAN             ; $5a
	const SPRITE_LAPRAS                 ; $5b
	const SPRITE_MACHOP                 ; $5c
	const SPRITE_MEW                    ; $5d
	const SPRITE_NIDORAN_F              ; $5e
	const SPRITE_PIDGEY                 ; $5f
	const SPRITE_SLOWPOKE               ; $60
	const SPRITE_VAPOREON               ; $61 standing poses only: dolls, never walk
	const SPRITE_BULBASAUR              ; $62 full walking sheet since 2026-12-22; its whole line
	const SPRITE_CLEFAIRY               ; $63 full walking sheet since 2026-12-07; every Clefairy form
	const SPRITE_JIGGLYPUFF             ; $64
	const SPRITE_MACHOKE                ; $65
	const SPRITE_MEOWTH                 ; $66
	const SPRITE_MR_MIME                ; $67
	const SPRITE_NIDORAN_M              ; $68
	const SPRITE_ODDISH                 ; $69 full walking sheet since 2026-12-22; its whole line
	const SPRITE_PIDGEOT                ; $6a
	const SPRITE_POLIWRATH              ; $6b
	const SPRITE_SANDSHREW              ; $6c full walking sheet since 2026-12-07; every Sandshrew form
	const SPRITE_SEEL2                  ; $6d
	const SPRITE_JOLTEON                ; $6e one pose: dolls, never walk
	const SPRITE_FLAREON                ; $6f
	const SPRITE_WIGGLYTUFF             ; $70
	const SPRITE_LOBBY_MOVE_TUTOR
	const SPRITE_LOBBY_RENTAL_OFFICIAL
	const SPRITE_PORYGON                 ; $73
	const SPRITE_DROWZEE                 ; $74 full walking sheet (2026-11-03)
	const SPRITE_GENGAR                  ; $75
	const SPRITE_BUTTERFREE              ; $76
	const SPRITE_HITMONLEE               ; $77
	const SPRITE_HITMONCHAN              ; $78
	const SPRITE_DRAGONITE               ; $79
	const SPRITE_RATICATE                ; $7A full walking sheet (2026-11-27); every Raticate form
	const SPRITE_RATTATA                 ; $7B full walking sheet (2026-11-30); every Rattata form
	const SPRITE_SANDSLASH               ; $7C full walking sheet (2026-12-07); every Sandslash form
	const SPRITE_CHARIZARD               ; $7D full walking sheet (2026-12-07); every Charizard form
	const SPRITE_GENERIC_BUG             ; $7E generic walking sheets (2026-12-09) for
	const SPRITE_GENERIC_PLANT           ; $7F species in the bug / plant / quad
	const SPRITE_GENERIC_QUAD            ; $80 overworld categories
	const SPRITE_DRATINI                 ; $81 no-flip walking sheets (2026-12-09):
	const SPRITE_DRAGONAIR               ; $82 down/up walk is 1 4 1 4, never mirrored
	const SPRITE_MAGIKARP                ; $83 (PrepareOAMNoFlip)
	const SPRITE_RAICHU                  ; $84
	const SPRITE_EEVEE                    ; $85 (2026-12-14)
	const SPRITE_EXEGGUTOR                ; $86 (2026-12-14)
	const SPRITE_GRIMER                   ; $87 (2026-12-14)
	const SPRITE_MUK                      ; $88 (2026-12-14) no-flip (PrepareOAMNoFlip)
	const SPRITE_SCYTHER                  ; $89 (2026-12-14)
	const SPRITE_GENERIC_QUAD2            ; $8A (2026-12-14) canid/feline category sheet
	const SPRITE_GENERIC_BAT              ; $8B (2026-12-15) bat category sheet
	const SPRITE_GENERIC_SERPENT          ; $8C (2026-12-15) serpent category sheet
	const SPRITE_GENERIC_MONGOOSE         ; $8D (2026-12-15) bipedal mammal category sheet
	const SPRITE_MR_MIME_BROOM            ; $8E (2026-12-15) Red's House 1F NPC
	const SPRITE_HYPNO                    ; $8F (2026-12-16) no-flip (PrepareOAMNoFlip)
	const SPRITE_LICKITUNG                ; $90 (2026-12-16)
	const SPRITE_GENERIC_GHOST            ; $91 (2026-12-16) no-flip; Ghost types without their own sheet
	const SPRITE_SHUCKLE                  ; $92 (2026-12-17) no-flip (PrepareOAMNoFlip)
	const SPRITE_BLACK_BELT               ; $93 (2026-12-17) Black Belts, Iga, Koichi; was Koga's sheet
	const SPRITE_BROCK                    ; $94 Crystal sheets (2026-12-17), through SPRITE_BILL
	const SPRITE_MISTY                    ; $95
	const SPRITE_LT_SURGE                 ; $96
	const SPRITE_ERIKA                    ; $97
	const SPRITE_JANINE                   ; $98
	const SPRITE_SABRINA                  ; $99
	const SPRITE_BLAINE                   ; $9A
	const SPRITE_FALKNER                  ; $9B
	const SPRITE_BUGSY                    ; $9C
	const SPRITE_WHITNEY                  ; $9D
	const SPRITE_MORTY                    ; $9E
	const SPRITE_CHUCK                    ; $9F
	const SPRITE_JASMINE                  ; $A0
	const SPRITE_PRYCE                    ; $A1
	const SPRITE_CLAIR                    ; $A2
	const SPRITE_WILL                     ; $A3 standing poses only, never walks
	const SPRITE_KAREN                    ; $A4 standing poses only, never walks
	const SPRITE_BILL                     ; $A5
	const SPRITE_LASS                     ; $A6 (2026-12-18) every Lass: map trainers, the Cup Lass, the player
	const SPRITE_KABUTOPS                 ; $A7 (2026-12-18)
	const SPRITE_FOSSIL_KABUTOPS          ; $A8 (2026-12-18) ghost-variant Kabutops only
	const SPRITE_HAUNTER                  ; $A9 (2026-12-18)
	const SPRITE_CYNTHIA                  ; $AA (2026-12-19) placed at run time: her stage event and the Champion's room
	const SPRITE_DIGLETT                  ; $AB (2026-12-20)
	const SPRITE_DUGTRIO                  ; $AC (2026-12-20) no-flip (PrepareOAMNoFlip)
	const SPRITE_VOLTORB                  ; $AD (2026-12-22) never on a map: map Voltorbs are balls
	const SPRITE_ELECTRODE                ; $AE (2026-12-22)
	const SPRITE_GASTLY                   ; $AF (2026-12-22)
	const SPRITE_LUGIA                    ; $B0 (2026-12-22)
	const SPRITE_MAGNEMITE                ; $B1 (2026-12-22)
	const SPRITE_MAGNETON                 ; $B2 (2026-12-22)
	const SPRITE_PARASECT                 ; $B3 (2026-12-22)
	const SPRITE_JYNX                     ; $B4 (2026-12-22)
	const SPRITE_BELLSPROUT               ; $B5 (2026-12-23)
	const SPRITE_PINSIR                   ; $B6
	const SPRITE_POLIWAG                  ; $B7 also Poliwhirl and Politoed
	const SPRITE_CHARMANDER               ; $B8 (2026-12-24) also Charmeleon
	const SPRITE_DELIBIRD                 ; $B9 (2026-12-24) no such species: cold cave subroom scenery only
	const SPRITE_SQUIRTLE                 ; $BA (2026-12-26) also Wartortle and Blastoise
	const SPRITE_WOBBUFFET                ; $BB (2026-12-27) no such species: plain cave subroom scenery only
	const SPRITE_KRABBY                   ; $BC (2026-12-27)
	const SPRITE_KINGLER                  ; $BD (2026-12-27)
	const SPRITE_SWIMMER_PLAYER           ; $BE (2026-12-29) a Swimmer on land (the player, Seafoam 1F); swimming NPCs use SPRITE_SWIMMER
DEF NUM_SPRITES EQU const_value - 1

; CGB OBJ palette of the follower's own battle color (custom_functions/
; follower_color.asm). 1-3 and 7 are the Poke Balls', 5 and 7 the healing machine's.
DEF FOLLOWER_OBJ_PAL EQU 4
; Pokemon standing on a map (custom_functions/map_mon_color.asm).
; The healing machine also uses 5, in Pokemon Centers only.
DEF MAP_MON_OBJ_PAL  EQU 5 ; and 6
DEF NUM_MAP_MON_OBJ_PALS EQU 2
DEF NUM_OWN_OBJ_PALS EQU 3 ; 4-6: OBJ palettes a Pokemon's own color can fill
; Bits 6-7 of those ids say how the walking sheet's light and mid shades are drawn.
; Neither: white and the battle color.
DEF BIT_OWN_PAL_LIGHT EQU 7 ; battle color and the palette's darker color
DEF BIT_OWN_PAL_BODY  EQU 6 ; white and the palette's darker color
DEF OWN_PAL_ID_MASK   EQU %00111111
DEF wOwnObjPals EQUS "wFollowerColor" ; their ids as one array (ram/wram.asm)

; SpriteSheetPointerTable bank byte, bit 7: a 12-tile sheet with standing poses
; only; its walk frames are loaded from the sheet's start (overworld_sprite_stand_only).
; ROM banks stay below $80 even at 2 MiB, so the bit is free.
DEF SPRITE_SHEET_STAND_ONLY_F EQU 7
DEF SPRITE_SHEET_STAND_ONLY   EQU 1 << SPRITE_SHEET_STAND_ONLY_F

; Neutral Pokemon-to-overworld-sprite categories.
; Static boss and walking follower consumers translate these separately.
	const_def
	const MON_SPRITE_CATEGORY_MONSTER
	const MON_SPRITE_CATEGORY_BIRD
	const MON_SPRITE_CATEGORY_SEEL
	const MON_SPRITE_CATEGORY_FAIRY
	const MON_SPRITE_CATEGORY_POKE_BALL
	const MON_SPRITE_CATEGORY_SNORLAX
	const MON_SPRITE_CATEGORY_FOSSIL
	const MON_SPRITE_CATEGORY_PIKACHU
	const MON_SPRITE_CATEGORY_CHANSEY
	const MON_SPRITE_CATEGORY_BUG       ; 2026-12-09 generic sheets: party icon
	const MON_SPRITE_CATEGORY_PLANT     ; category bug / grass / quadruped
	const MON_SPRITE_CATEGORY_QUAD
	const MON_SPRITE_CATEGORY_QUAD2     ; 2026-12-14 canid/feline quadrupeds
	const MON_SPRITE_CATEGORY_BAT       ; 2026-12-15
	const MON_SPRITE_CATEGORY_SERPENT   ; 2026-12-15 snake party icon species
	const MON_SPRITE_CATEGORY_MONGOOSE  ; 2026-12-15 bipedal mammals
DEF NUM_MON_SPRITE_CATEGORIES EQU const_value
	ASSERT NUM_MON_SPRITE_CATEGORIES <= 16, "PokemonSpriteCategoryTable stores a category in a nybble"
