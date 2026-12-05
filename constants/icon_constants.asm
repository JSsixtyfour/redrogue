; party menu icons
; used in MonPartySpritePointers (see data/icon_pointers.asm)
	const_def
	const ICON_MON         ; $0
	const ICON_BALL        ; $1
	const ICON_HELIX       ; $2
	const ICON_FAIRY       ; $3
	const ICON_BIRD        ; $4
	const ICON_WATER       ; $5
	const ICON_BUG         ; $6
	const ICON_GRASS       ; $7
	const ICON_SNAKE       ; $8
	const ICON_QUADRUPED   ; $9
	const ICON_PIKACHU     ; $a
	const ICON_CHANSEY     ; $b
	const_skip 2
	const ICON_TRADEBUBBLE ; $e

DEF ICONOFFSET EQU $40 ; difference between alternating icon frames' tile IDs

; Species-specific party icons (gfx/party_mon_icons.asm): Pokedex 1-151,
; eight tiles each (frame 1's 2x2 tiles, then frame 2's).
DEF NUM_KANTO_PARTY_ICONS EQU DEX_MEW
DEF PARTY_MON_ICON_SIZE EQU $80 ; 8 tiles
