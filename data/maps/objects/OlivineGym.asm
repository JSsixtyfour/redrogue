	object_const_def
	const_export OLIVINEGYM_JASMINE
	const_export OLIVINEGYM_LASS
	const_export OLIVINEGYM_GENTLEMAN
	const_export OLIVINEGYM_ENGINEER
	const_export OLIVINEGYM_GYM_GUIDE

OlivineGym_Object:
	db $3 ; border block

	def_warp_events
	warp_event  4, 13, WARP_NO_RETURN, 3
	warp_event  5, 13, WARP_NO_RETURN, 3
	warp_event  4, 0,  INDIGO_PLATEAU_LOBBY, 1
	warp_event  5, 0,  INDIGO_PLATEAU_LOBBY, 1

	def_bg_events

	def_object_events
	object_event  4,  1, SPRITE_JASMINE, STAY, DOWN, TEXT_OLIVINEGYM_JASMINE, OPP_JASMINE, 1
	object_event  3,  9, SPRITE_COOLTRAINER_F, STAY, RIGHT, TEXT_OLIVINEGYM_LASS, OPP_LASS, 1
	object_event  6,  8, SPRITE_GENTLEMAN, STAY, LEFT, TEXT_OLIVINEGYM_GENTLEMAN, OPP_GENTLEMAN, 2
	object_event  6,  5, SPRITE_SUPER_NERD, STAY, LEFT, TEXT_OLIVINEGYM_ENGINEER, OPP_ENGINEER, 1
	object_event  7, 11, SPRITE_GYM_GUIDE, STAY, DOWN, TEXT_OLIVINEGYM_GYM_GUIDE

	def_warps_to OLIVINE_GYM
