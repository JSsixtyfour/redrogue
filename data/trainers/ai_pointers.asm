TrainerAIPointers:
	table_width 3
	; one entry per trainer class
	; first byte, number of times (per Pokémon) it can occur
	; next two bytes, pointer to AI subroutine for trainer class
	; subroutines are defined in engine/battle/trainer_ai.asm
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI ; nurse_joy - a good NPC, no special AI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 3, JugglerAI ; juggler
	dbw 3, GenericAI
	dbw 3, GenericAI
	dbw 2, BlackbeltAI ; blackbelt
	dbw 3, GenericAI ; rival1
	dbw 3, GenericAI
	dbw 3, GenericAI ; officer_jenny - a good NPC, no special AI
	dbw 3, GenericAI
	dbw 1, GiovanniAI ; giovanni
	dbw 3, GenericAI
	dbw 2, CooltrainerMAI ; cooltrainerm
	dbw 1, CooltrainerFAI ; cooltrainerf
	dbw 2, BrunoAI ; bruno
	dbw 5, BrockAI ; brock
	dbw 1, MistyAI ; misty
	dbw 1, LtSurgeAI ; surge
	dbw 1, ErikaAI ; erika
	dbw 2, KogaAI ; koga
	dbw 2, BlaineAI ; blaine
	dbw 1, SabrinaAI ; sabrina
	dbw 3, GenericAI
	dbw 1, Rival2AI ; rival2
	dbw 1, Rival3AI ; rival3
	dbw 2, LoreleiAI ; lorelei
	dbw 3, GenericAI
	dbw 2, AgathaAI ; agatha
	dbw 1, LanceAI ; lance
	dbw 3, GenericAI ; rival_miniboss
	dbw 1, GiovanniAI ; giovanni_miniboss
	dbw 3, GenericAI ; jessie_james, same as Rocket
	dbw 1, LtSurgeAI ; falkner
	dbw 1, KogaAI ; bugsy
	dbw 1, MistyAI ; whitney
	dbw 2, AgathaAI ; morty
	dbw 2, BlackbeltAI ; chuck
	dbw 1, BrockAI ; jasmine
	dbw 2, LoreleiAI ; pryce
	dbw 1, LanceAI ; clair
	dbw 2, KogaAI ; janine
	dbw 2, SabrinaAI ; will
	dbw 2, AgathaAI ; karen
	dbw 2, KogaAI ; koga_e4 - same AI as the gym Koga, only the party differs
	dbw 3, GenericAI ; final_ai - never uses items
	dbw 2, BlackbeltAI ; karate_miniboss
	dbw 3, GenericAI ; red_miniboss, as rival_miniboss
	dbw 3, GenericAI ; green_miniboss
	dbw 1, Rival3AI ; red_champion, as rival3
	dbw 1, Rival3AI ; green_champion
	dbw 3, GenericAI ; cynthia, as green_miniboss
	dbw 1, Rival3AI ; cynthia_champion, as green_champion
	assert_table_length NUM_TRAINERS
