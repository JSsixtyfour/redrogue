; Every overworld sprite is a 2x2 block of OBJs whose tiles are first, first+1,
; first+2 and first+3 (top left, top right, bottom left, bottom right), either
; as drawn or mirrored left to right. Only the bottom row can go behind grass.
; PrepareOAMData writes that layout directly; each row here supplies the first
; tile's offset within the sprite's tiles and the attribute byte.
MACRO facing
	db \1, \2 ; first tile offset, OAM attributes (0 or OAM_XFLIP)
ENDM

DEF FACING_STANDING_DOWN EQU $00
DEF FACING_WALKING_DOWN  EQU $80
DEF FACING_STANDING_UP   EQU $04
DEF FACING_WALKING_UP    EQU $84
DEF FACING_STANDING_LEFT EQU $08
DEF FACING_WALKING_LEFT  EQU $88

SpriteFacingAndAnimationTable:: ; also read by PrepareOAMNoFlip (HOME)
; This table is used for overworld sprites $1-$9.
	facing FACING_STANDING_DOWN, 0         ; facing down, walk animation frame 0
	facing FACING_WALKING_DOWN,  0         ; facing down, walk animation frame 1
	facing FACING_STANDING_DOWN, 0         ; facing down, walk animation frame 2
	facing FACING_WALKING_DOWN,  OAM_XFLIP ; facing down, walk animation frame 3
	facing FACING_STANDING_UP,   0         ; facing up, walk animation frame 0
	facing FACING_WALKING_UP,    0         ; facing up, walk animation frame 1
	facing FACING_STANDING_UP,   0         ; facing up, walk animation frame 2
	facing FACING_WALKING_UP,    OAM_XFLIP ; facing up, walk animation frame 3
	facing FACING_STANDING_LEFT, 0         ; facing left, walk animation frame 0
	facing FACING_WALKING_LEFT,  0         ; facing left, walk animation frame 1
	facing FACING_STANDING_LEFT, 0         ; facing left, walk animation frame 2
	facing FACING_WALKING_LEFT,  0         ; facing left, walk animation frame 3
	facing FACING_STANDING_LEFT, OAM_XFLIP ; facing right, walk animation frame 0
	facing FACING_WALKING_LEFT,  OAM_XFLIP ; facing right, walk animation frame 1
	facing FACING_STANDING_LEFT, OAM_XFLIP ; facing right, walk animation frame 2
	facing FACING_WALKING_LEFT,  OAM_XFLIP ; facing right, walk animation frame 3
; The rest of this table is used for sprites $a and $b.
; All orientation and animation parameters lead to the same result.
; Used for immobile sprites like items on the ground.
REPT 16
	facing FACING_STANDING_DOWN, 0
ENDR
SpriteFacingAndAnimationTableEnd:
	ASSERT SpriteFacingAndAnimationTableEnd - SpriteFacingAndAnimationTable == 32 * 2
