; Boolean checks
DEF FALSE EQU 0
DEF TRUE  EQU 1

; flag operations
	const_def
	const FLAG_RESET ; 0
	const FLAG_SET   ; 1
	const FLAG_TEST  ; 2

; input
DEF NO_INPUT EQU 0

; SGB command MLT_REQ can be used to detect SGB hardware
DEF JOYP_SGB_MLT_REQ EQU %00000011

; Dorm room furniture choices that put a TV in the room
; (row indexes of RoomTopBlockTable / RoomMiddleBlockTable in room_decor.asm)
DEF ROOM_TOP_TV         EQU 5
DEF ROOM_TOP_TV_GAME    EQU 6
DEF ROOM_MIDDLE_TV_GAME EQU 4

; Dorm TV hidden event arguments: which TV cell the player checked
	const_def
	const DORM_TV_ON_WALL   ; 0: wall TV (TOP TV or TV + GAME)
	const DORM_TV_WALL_GAME ; 1: console under the wall TV (TOP TV + GAME)
	const DORM_TV_ON_TABLE  ; 2: TV or console of the TV + GAME table (MIDDLE)

DEF DORM_TV_TICKS_PER_FRAME EQU 21 ; frames each picture frame stays up (~350 ms)
