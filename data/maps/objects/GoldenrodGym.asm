	object_const_def
	const_export GOLDENRODGYM_WHITNEY
	const_export GOLDENRODGYM_COOLTRAINER_M2
	const_export GOLDENRODGYM_COOLTRAINER_M3
	const_export GOLDENRODGYM_COOLTRAINER_M4
	const_export GOLDENRODGYM_GYM_GUIDE

GoldenrodGym_Object:
	db $3 ; border block

	def_warp_events
	warp_event  2, 17, WARP_NO_RETURN, 3
	warp_event  3, 17, WARP_NO_RETURN, 3
	warp_event  8,  0,  INDIGO_PLATEAU_LOBBY, 1
	warp_event  9,  0,  INDIGO_PLATEAU_LOBBY, 1

	def_bg_events

	def_object_events
	object_event  8,  3, SPRITE_WHITNEY, STAY, DOWN, TEXT_GOLDENRODGYM_WHITNEY, OPP_WHITNEY, 1
	object_event 17,  4, SPRITE_BEAUTY, STAY, DOWN, TEXT_GOLDENRODGYM_BEAUTY1, OPP_BEAUTY, 2
	object_event 13, 12, SPRITE_BEAUTY, STAY, DOWN, TEXT_GOLDENRODGYM_BEAUTY2, OPP_BEAUTY, 3
	object_event  9,  6, SPRITE_LASS, STAY, LEFT, TEXT_GOLDENRODGYM_LASS1, OPP_LASS, 4
	object_event  5, 15, SPRITE_GYM_GUIDE, STAY, DOWN, TEXT_GOLDENRODGYM_GYM_GUIDE

	def_warps_to GOLDENROD_GYM
