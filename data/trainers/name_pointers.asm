TrainerNamePointers:
; These are only used for trainers' defeat speeches.
; They were originally shortened variants of the trainer class names
; in the Japanese versions, but are now redundant with TrainerNames.
	table_width 2
	dw .YoungsterName
	dw .BugCatcherName
	dw .LassName
	dw wTrainerName
	dw .JrTrainerMName
	dw .JrTrainerFName
	dw .PokemaniacName
	dw .SuperNerdName
	dw wTrainerName
	dw wTrainerName
	dw .BurglarName
	dw .EngineerName
	dw wTrainerName ; NURSE_JOY - "NURSE JOY" needs no shortened defeat speech
	dw wTrainerName
	dw .SwimmerName
	dw wTrainerName
	dw wTrainerName
	dw .BeautyName
	dw wTrainerName
	dw .RockerName
	dw .JugglerName
	dw wTrainerName
	dw wTrainerName
	dw .BlackbeltName
	dw wTrainerName
	dw .ProfOakName
	dw wTrainerName ; OFFICER_JENNY - "OFC.JENNY" needs no shortened defeat speech
	dw .ScientistName
	dw wTrainerName
	dw .RocketName
	dw .CooltrainerMName
	dw .CooltrainerFName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName
	dw wTrainerName ; JESSIE_JAMES
	dw wTrainerName ; FALKNER
	dw wTrainerName ; BUGSY
	dw wTrainerName ; WHITNEY
	dw wTrainerName ; MORTY
	dw wTrainerName ; CHUCK
	dw wTrainerName ; JASMINE
	dw wTrainerName ; PRYCE
	dw wTrainerName ; CLAIR
	dw wTrainerName ; JANINE
	dw wTrainerName ; WILL
	dw wTrainerName ; KAREN
	dw wTrainerName ; KOGA_E4
	dw wTrainerName ; FINAL_AI
	dw wTrainerName ; KARATE_MINIBOSS
	dw wTrainerName ; RED_MINIBOSS
	dw wTrainerName ; GREEN_MINIBOSS
	dw wTrainerName ; RED_CHAMPION
	dw wTrainerName ; GREEN_CHAMPION
	dw wTrainerName ; CYNTHIA
	dw wTrainerName ; CYNTHIA_CHAMPION
	assert_table_length NUM_TRAINERS

.YoungsterName:     db "YOUNGSTER@"
.BugCatcherName:    db "BUG CATCHER@"
.LassName:          db "LASS@"
.JrTrainerMName:    db "JR.TRAINER♂@"
.JrTrainerFName:    db "JR.TRAINER♀@"
.PokemaniacName:    db "POKéMANIAC@"
.SuperNerdName:     db "SUPER NERD@"
.BurglarName:       db "BURGLAR@"
.EngineerName:      db "ENGINEER@"
.SwimmerName:       db "SWIMMER@"
.BeautyName:        db "BEAUTY@"
.RockerName:        db "ROCKER@"
.JugglerName:       db "JUGGLER@"
.BlackbeltName:     db "BLACKBELT@"
.ProfOakName:       db "PROF. OAK@"
.ScientistName:     db "SCIENTIST@"
.RocketName:        db "ROCKET@"
.CooltrainerMName:  db "COOLTRAINER♂@"
.CooltrainerFName:  db "COOLTRAINER♀@"
