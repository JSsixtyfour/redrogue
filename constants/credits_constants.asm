; CreditsTextPointers indexes (see data/credits/credits_text.asm)
	const_def
	const CRED_VERSION        ; $00
	const CRED_TAJIRI         ; $01
	const CRED_TA_OOTA        ; $02
	const CRED_MORIMOTO       ; $03
	const CRED_WATANABE       ; $04
	const CRED_MASUDE         ; $05
	const CRED_NISINO         ; $06
	const CRED_SUGIMORI       ; $07
	const CRED_NISHIDA        ; $08
	const CRED_MIYAMOTO       ; $09
	const CRED_KAWAGUCHI      ; $0A
	const CRED_ISHIHARA       ; $0B
	const CRED_YAMAUCHI       ; $0C
	const CRED_ZINNAI         ; $0D
	const CRED_HISHIDA        ; $0E
	const CRED_SAKAI          ; $0F
	const CRED_YAMAGUCHI      ; $10
	const CRED_YAMAMOTO       ; $11
	const CRED_TANIGUCHI      ; $12
	const CRED_NONOMURA       ; $13
	const CRED_FUZIWARA       ; $14
	const CRED_MATSUSIMA      ; $15
	const CRED_TOMISAWA       ; $16
	const CRED_KAWAMOTO       ; $17
	const CRED_KAKEI          ; $18
	const CRED_TSUCHIYA       ; $19
	const CRED_TA_NAKAMURA    ; $1A
	const CRED_YUDA           ; $1B
	const CRED_MON            ; $1C
	const CRED_DIRECTOR       ; $1D
	const CRED_PROGRAMMERS    ; $1E
	const CRED_CHAR_DESIGN    ; $1F
	const CRED_MUSIC          ; $20
	const CRED_SOUND_EFFECTS  ; $21
	const CRED_GAME_DESIGN    ; $22
	const CRED_MONSTER_DESIGN ; $23
	const CRED_GAME_SCENE     ; $24
	const CRED_PARAM          ; $25
	const CRED_MAP            ; $26
	const CRED_TEST           ; $27
	const CRED_SPECIAL        ; $28
	const CRED_PRODUCERS      ; $29
	const CRED_PRODUCER       ; $2A
	const CRED_EXECUTIVE      ; $2B
	const CRED_TAMADA         ; $2C
	const CRED_SA_OOTA        ; $2D
	const CRED_YOSHIKAWA      ; $2E
	const CRED_TO_OOTA        ; $2F
	const CRED_US_STAFF       ; $30
	const CRED_US_COORD       ; $31
	const CRED_TILDEN         ; $32
	const CRED_KAWAKAMI       ; $33
	const CRED_HI_NAKAMURA    ; $34
	const CRED_GIESE          ; $35
	const CRED_OSBORNE        ; $36
	const CRED_TRANS          ; $37
	const CRED_OGASAWARA      ; $38
	const CRED_IWATA          ; $39
	const CRED_IZUSHI         ; $3A
	const CRED_HARADA         ; $3B
	const CRED_MURAKAWA       ; $3C
	const CRED_FUKUI          ; $3D
	const CRED_CLUB           ; $3E
	const CRED_PAAD           ; $3F
; Red Rogue sections (same order as CreditsTextPointers)
	const CRED_RR_TITLE
	const CRED_RR_BY
	const CRED_RR_JSSIXTYFOUR
	const CRED_RR_ARTISTS
	const CRED_RR_SKIDMARC
	const CRED_RR_HALO
	const CRED_RR_KYLE
	const CRED_RR_MUSICIANS
	const CRED_RR_PUN
	const CRED_RR_MUSICIAN
	const CRED_RR_SHYGUY
	const CRED_RR_THANKS
	const CRED_RR_THANKS_2
	const CRED_RR_PRET
	const CRED_RR_SHINRED
	const CRED_RR_JOJOBEAR
	const CRED_RR_YLEGACY
	const CRED_RR_YLEGACYDEV
	const CRED_RR_CRZSHADOWS
	const CRED_RR_SMITH
	const CRED_RR_YLEGACYART
	const CRED_RR_ISONA
	const CRED_RR_ALAKADOOF
	const CRED_RR_KARLOS
	const CRED_RR_CHAMBER
	const CRED_RR_SOLOO993
	const CRED_RR_BLUEEMERALD
	const CRED_RR_LAKE
	const CRED_RR_NESLUG
	const CRED_RR_PIKACH25
	const CRED_RR_ZACH
	const CRED_RR_PURERGB
	const CRED_RR_VORTYNE
	const CRED_RR_YUME
	const CRED_RR_POKEFANMARC
	const CRED_RR_EXYELLOW
	const CRED_RR_RAINBOWMP
	const CRED_RR_KEP
	const CRED_RR_MEMENTO
	const CRED_RR_ALBATROSS
	const CRED_RR_REDPP
	const CRED_RR_LUNA
	const CRED_RR_POLISHED
	const CRED_RR_RANGI
	const CRED_RR_ALGORITHMS
	const CRED_RR_RAK
	const CRED_RR_SAUKAS
	const CRED_RR_ALBRECHT
	const CRED_RR_CODE
	const CRED_RR_MATEO
	const CRED_RR_XILLICIS
	const CRED_RR_YAKINEEN
	const CRED_RR_PLAGUE
	const CRED_RR_DANNYE
	const CRED_RR_PGATTIC
	const CRED_RR_SOUP
	const CRED_RR_SATO
	const CRED_RR_SULOKU
	const CRED_RR_PORYGON
	const CRED_RR_PRET_WIKI
	const CRED_RR_RESEARCH
	const CRED_RR_SMOGON
	const CRED_RR_PMARIGLIA
	const CRED_RR_GENERICMAD
	const CRED_RR_EMERALD
	const CRED_RR_CONTRIBS
	const CRED_RR_TUTORIALS
	const CRED_RR_EXPANSION
	const CRED_RR_TOOLS
	const CRED_RR_POLISHEDMAP
	const CRED_RR_RGBDS
	const CRED_RR_BGB
	const CRED_RR_PYBOY
	const CRED_RR_KEP_2
	const CRED_RR_QUICKSLASH
	const CRED_RR_SOPE
	const CRED_RR_LEAD_ARTIST
DEF NUM_CRED_STRINGS EQU const_value

	const_def -1, -1
	const CRED_TEXT_FADE_MON ; $FF
	const CRED_TEXT_MON      ; $FE
	const CRED_TEXT_FADE     ; $FD
	const CRED_TEXT          ; $FC
	const CRED_COPYRIGHT     ; $FB
	const CRED_THE_END       ; $FA

; string ids share CreditsOrder's byte space with the commands above
	assert NUM_CRED_STRINGS <= LOW(CRED_THE_END), "too many credits strings"

; wCreditsFlags bits (engine/movie/credits.asm)
DEF BIT_CREDITS_SKIP        EQU 0 ; START pressed: jump to THE END
DEF BIT_CREDITS_START_ARMED EQU 1 ; START seen released since the roll began
DEF BIT_CREDITS_FAST        EQU 2 ; SELECT toggled 4x speed on
DEF BIT_CREDITS_SELECT_HELD EQU 3 ; SELECT was down last frame (edge detect)
DEF CREDITS_FAST_STEP       EQU 4 ; frames counted per real frame while fast
