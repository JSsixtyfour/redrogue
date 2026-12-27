; A sheet whose walking half is a pose instead of a walk: SPRITE_WOBBUFFET's
; salute. Its sprite never walks (STAY), so every step it tries fails, and on
; some of those failures it holds the pose until the next one. Here in HOME
; because bank $01, which holds CanWalkOntoTile, is full.
;
; The pose is facing index 1, SpriteFacingAndAnimationTable's walk-down frame:
; NotYetMoving zeroes the animation frame every tick, so UpdateSpriteImage then
; draws facing + 0 = 1. TryWalking has just set the facing back to down (0), so
; the pose ends at the next step unless it is rolled again. IMAGEINDEX is not
; redrawn until the next tick, so it still says whether the sprite was posing:
; a pose that just ended is followed by a rest, never by another pose. The
; sprite must sit in a VRAM slot that loads its walking half (slots 1-9,
; data/sprites/facings.asm).
;
; Timing, measured in PyBoy (2026-12-27): a movement tick is two frames at either
; frame rate setting, so the pose lasts about 1 second and comes back about
; every 5 seconds on average.

; Out of 256: the chance that a failed step, after the rest, starts the pose.
; The engine's own delay before each step is 1-128 ticks.
DEF SPRITE_POSE_ODDS  EQU 128
; How long the pose is held, in movement ticks.
DEF SPRITE_POSE_TICKS EQU 30
; The rest after a pose: the engine's delay with this bit set, 64-127 ticks.
DEF SPRITE_POSE_REST_BIT EQU 6
DEF SPRITE_POSE_FACING EQU 1

; CanWalkOntoTile's failure exit (engine/overworld/movement.asm), after it set
; the delay before the next step. In: hCurrentSpriteOffset; hRandomSub, left by
; the Random call there. Out: carry set (the step failed). Clobbers a, hl.
ShowSpritePose::
	ld h, HIGH(wSpriteStateData1)
	ldh a, [hCurrentSpriteOffset]
	ld l, a
	ld a, [hl]                      ; x#SPRITESTATEDATA1_PICTUREID
	cp SPRITE_WOBBUFFET
	jr nz, .done
	ASSERT SPRITESTATEDATA1_IMAGEINDEX == SPRITESTATEDATA1_PICTUREID + 2
	inc l
	inc l
	ld a, [hl]
	and $f
	jr z, .roll
; It was posing ($ff, off screen, also lands here): rest first.
	ld a, l
	add SPRITESTATEDATA2_MOVEMENTDELAY - SPRITESTATEDATA1_IMAGEINDEX
	ld l, a
	ASSERT HIGH(wSpriteStateData2) == HIGH(wSpriteStateData1) + 1
	inc h
	set SPRITE_POSE_REST_BIT, [hl]  ; x#SPRITESTATEDATA2_MOVEMENTDELAY
	jr .done
.roll
	ldh a, [hRandomSub]
	cp SPRITE_POSE_ODDS
	jr nc, .done
	ld a, l
	add SPRITESTATEDATA1_FACINGDIRECTION - SPRITESTATEDATA1_IMAGEINDEX
	ld l, a
	ld [hl], SPRITE_POSE_FACING
	inc h
	add SPRITESTATEDATA2_MOVEMENTDELAY - SPRITESTATEDATA1_FACINGDIRECTION
	ld l, a
	ld [hl], SPRITE_POSE_TICKS      ; x#SPRITESTATEDATA2_MOVEMENTDELAY
.done
	scf
	ret
