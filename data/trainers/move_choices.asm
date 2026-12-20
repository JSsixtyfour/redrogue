DEF __move_choices__ = 0

MACRO move_choices
	IF _NARG
		db \# ; all args
	ENDC
	db 0 ; end
	DEF __move_choices__ += 1
ENDM

; move choice modification methods that are applied for each trainer class
TrainerClassMoveChoiceModifications:
	move_choices         ; YOUNGSTER
	move_choices 1       ; BUG CATCHER
	move_choices 1       ; LASS
	move_choices 1, 3    ; SAILOR
	move_choices 1       ; JR_TRAINER_M
	move_choices 1       ; JR_TRAINER_F
	move_choices 1, 2, 3 ; POKEMANIAC
	move_choices 1, 2    ; SUPER_NERD
	move_choices 1       ; HIKER
	move_choices 1       ; BIKER
	move_choices 1, 3    ; BURGLAR
	move_choices 1       ; ENGINEER
	move_choices 1, 2    ; NURSE_JOY
	move_choices 1, 3    ; FISHER
	move_choices 1, 3    ; SWIMMER
	move_choices         ; CUE_BALL
	move_choices 1, 5    ; GAMBLER (Gambler's Paradise themed AI)
	move_choices 1, 3    ; BEAUTY
	move_choices 1, 2    ; PSYCHIC_TR
	move_choices 1, 3    ; ROCKER
	move_choices 1       ; JUGGLER
	move_choices 1       ; TAMER
	move_choices 1       ; BIRD_KEEPER
	move_choices 1       ; BLACKBELT
	move_choices 1       ; RIVAL1
	move_choices 1, 3    ; PROF_OAK
	move_choices 1, 2    ; OFFICER_JENNY
	move_choices 1, 2    ; SCIENTIST
	move_choices 1, 3    ; GIOVANNI
	move_choices 1       ; ROCKET
	move_choices 1, 3    ; COOLTRAINER_M
	move_choices 1, 3    ; COOLTRAINER_F
	move_choices 1       ; BRUNO
	move_choices 1       ; BROCK
	move_choices 1, 3    ; MISTY
	move_choices 1, 3    ; LT_SURGE
	move_choices 1, 3    ; ERIKA
	move_choices 1, 3    ; KOGA
	move_choices 1, 3    ; BLAINE
	move_choices 1, 3    ; SABRINA
	move_choices 1, 2    ; GENTLEMAN
	move_choices 1, 3    ; RIVAL2
	move_choices 1, 3    ; RIVAL3
	move_choices 1, 2, 3 ; LORELEI
	move_choices 1       ; CHANNELER
	move_choices 1       ; AGATHA
	move_choices 1, 3    ; LANCE
	move_choices 1       ; RIVAL_MINIBOSS
	move_choices 1, 3    ; GIOVANNI_MINIBOSS
	move_choices 1       ; JESSIE_JAMES, same as Rocket
	move_choices 1       ; FALKNER
	move_choices 1       ; BUGSY
	move_choices 1       ; WHITNEY
	move_choices 1       ; MORTY
	move_choices 1       ; CHUCK
	move_choices 1       ; JASMINE
	move_choices 1       ; PRYCE
	move_choices 1, 3    ; CLAIR
	move_choices 1       ; JANINE
	move_choices 1       ; WILL
	move_choices 1       ; KAREN
	move_choices 1, 3    ; KOGA_E4 - matches the gym KOGA: 1 plus AI_TYPES
	move_choices 1, 3    ; FINAL_AI - vestigial; the AI tier drives move choice
	move_choices 1, 3    ; KARATE_MINIBOSS
	move_choices 1       ; RED_MINIBOSS (this table is vestigial, see FINAL_AI)
	move_choices 1       ; GREEN_MINIBOSS
	move_choices 1       ; RED_CHAMPION
	move_choices 1       ; GREEN_CHAMPION
	move_choices 1       ; CYNTHIA
	move_choices 1       ; CYNTHIA_CHAMPION
	assert __move_choices__ == NUM_TRAINERS, \
		"TrainerClassMoveChoiceModifications: expected {d:NUM_TRAINERS} entries, got {d:__move_choices__}"
