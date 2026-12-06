; Lobby Psychic (engine/events/lobby_psychic.asm). The leader's name is in
; wNameBuffer and the price in wPriceTemp when these print.
_PsychicOfferText::
	text "A GYM challenge"
	line "lies ahead."

	para "For ¥@"
	text_bcd wPriceTemp, 3 | LEADING_ZEROES | LEFT_ALIGN
	text ", I'll"
	line "reveal its LEADER."
	done

_PsychicRefuseText::
	text "Very well, good"
	line "luck."
	done

_PsychicNoMoneyText::
	text "You do not have"
	line "the money."
	done

_PsychicRevealText::
	text "I see it now…"

	para "@"
	text_ram wNameBuffer
	text " awaits!"

	para "Look upon your"
	line "TRAINER CARD."
	done

_PsychicAlreadyText::
	text "@"
	text_ram wNameBuffer
	text " awaits"
	line "you. I have seen"
	cont "it."
	done

_PsychicNoGymText::
	text "Farewell traveler."
	line "Your path is a"
	cont "mystery to me now."
	done

; Door 1's sign on a gym cycle once foresight is bought (LobbyDoor1SignText).
_WitchIntroText::
	text "Kekeke..."
    para "I have a"
	line "challenge for you"
    cont "if you dare..."
	done

_WitchChallenge1Text::
	text "No reward #MON"
	line "in the next door."
	prompt

_WitchChallenge2Text::
	text "No item in the"
	line "next door."
	prompt

_WitchChallenge3Text::
	text "No trainer payouts"
	line "in the next door."
	prompt

_WitchChallenge4Text::
	text "Less rare reward"
	line "#MON in the"
	cont "next door."
	prompt

_WitchChallenge5Text::
	text "#MON will be"
	line "higher leveled"
	cont "than usual."
	prompt

_WitchChallenge6Text::
	text "Trainers will have"
	line "rarer #MON."
	prompt

; wPartyLimit is precomputed at roll time (WitchPrepChallengeParams).
_WitchChallenge7Text::
	text "Take at most @"
	text_decimal wPartyLimit, 1, 1
	text_start ; back to characters: a bare `line` here runs as sound commands
	line "#MON into the"
	cont "next door."

	para "Bring more and"
	line "the deal fails!"
	prompt

; Shown at lobby-door departure with too many #MON (WitchCheckPartyLimit).
; wPartyLimit is still the limit she quoted.
_WitchBargainBrokenText::
	text "CHALLENGE FAILED!"

	para "You brought more"
	line "than @"
	text_decimal wPartyLimit, 1, 1
	text " #MON."
	cont "No prize for you!"
	done

_WitchChallenge8Text::
	text "Your #MON will"
	line "run at half"
	cont "SPEED."
	prompt

_WitchChallenge9Text::
	text "Your TEAM stays"
	line "poisoned in the"
	cont "next door."
	prompt

; wBattleTurnLimit is precomputed at roll time (WitchPrepChallengeParams).
_WitchChallenge10Text::
	text "After @"
	text_decimal wBattleTurnLimit, 1, 2
	text " turns,"
	line "a battle will"
	cont "drain HP."
	prompt

_WitchChallenge11Text::
	text "The LEADER keeps"
	line "a LEGENDARY"
	cont "#MON."
	prompt

_WitchChallenge12Text::
	text "Recoil for all"
	line "your attacks."
	prompt

_WitchChallenge13Text::
	text "Face a group of"
	line "risky GAMBLERS."
	prompt

_WitchChallenge14Text::
	text "Repeat a move and"
	line "take damage."
	prompt

_WitchChallenge15Text::
	text "No healing items"
	line "in the next door."
	prompt

_WitchChallenge16Text::
	text "ATK moves cost"
	line "your #MON HP."
	prompt

_WitchChallenge17Text::
	text "SPC moves cost"
	line "your #MON HP."
	prompt

_WitchChallenge18Text::
	text "Your moves will"
	line "cost 2 PP."
	prompt

_WitchPrize1Text::
	text "Win and reward"
	line "#MON are rarer"
	cont "for this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize2Text::
	text "Win and receive"
	line "greater item"
	cont "rewards this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize3Text::
	text "Win and I'll boost"
	line "your prize money"
	cont "for this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize4Text::
	text "Win and your"
	line "#MON gain"
	cont "extra EXP for"
	cont "this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize5Text::
	text "Win and your"
	line "critical hits"
	cont "rise for this"
	cont "run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize6Text::
	text "Win and your"
	line "moves land"
	cont "more often for"
	cont "this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize7Text::
	text "Win and your"
	line "SPECIAL rises"
	cont "for this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize8Text::
	text "Win and your foes'"
	line "SUPER EFFECTIVE"
	cont "hits are weaker"
	cont "this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize9Text::
	text "Win and multi-hit"
	line "moves hit"
	cont "more often for"
	cont "this run."

	para "Do we have a"
	line "bargain?"
	done

_WitchPrize10Text::
	text "Win and prices are"
	line "10% cheaper this"
	cont "run."

	para "Do we have a"
	line "bargain?"
	done

; Challenge 11's door line (WitchLegendaryDoorLine) and her withdrawal when the
; door dice moved every eligible gym away (WitchLegendaryOfferCheck).
_WitchLegendaryDoor1Text::
	text "Your challenge is"
	line "behind DOOR 1."

	para "Enter DOOR 2 and"
	line "our deal is off."
	prompt

_WitchLegendaryDoor2Text::
	text "Your challenge is"
	line "behind DOOR 2."

	para "Enter DOOR 1 and"
	line "our deal is off."
	prompt

_WitchLegendaryEitherDoorText::
	text "You may choose"
	line "either door for"
	cont "your challenge."
	prompt

_WitchLegendaryWithdrawText::
	text "Hm… the fates"
	line "have shifted."
	para "I have no"
	line "bargain for you"
	cont "now."
	done

; DoorDiceBargainWarning: rolling after striking any bargain.
_DoorDiceBargainWarnText::
	text "Rolling will"
	line "break the witch's"
	cont "bargain!"
	para "Roll anyway?"
	done

; Fixed teaser for CHALLENGE_LEGENDARY_BOSS (wWitchPrize = 0 sentinel).
; Shown instead of a random prize; the boss trades a LEGENDARY for one
; of your masterball-class #MON.
_WitchPrizeLegendaryText::
	text "Win and the boss"
	line "will trade you a"
	cont "LEGENDARY!"

	para "Do we have a"
	line "bargain?"
	done

_WitchAcceptanceText::
	text "So mote it be."
	done
    
_WitchRefusalText::
	text "Huhuhu..."
	line "so you say..."
	done
    
_PCMoveTutorGreetingText::
    text "I have a pathway"
	line "for your #MON"
	cont "to learn many"
    cont "abilities, some"
    cont "might consider"
    cont "...unnatural."
    
    para "Fees vary by move."
	line "Interested?"
	done
    
_PCMoveTutorByeText::
    text "Until next time."
	done
    
_PCMoveTutorNotEnoughMoneyText::
    text "You lack the"
	line "funds for my"
    cont "services."
	prompt
    
_PCMoveTutorSaidYesText::
	text "Which #MON"
	line "should I tutor?"
	prompt
    
_PCMoveTutorWhichMoveText::
	text "Which move should"
	line "it learn?"
	done

_PCMoveTutorConfirmText::
	text_ram wStringBuffer
	text_start
	line "For ¥@"
	text_bcd hMoney, 3 | LEADING_ZEROES | LEFT_ALIGN
	text "?"
	cont "Teach this move?"
	done
    
_PCMoveTutorNoMovesText::
	text "I have nothing to"
	line "teach this"
	cont "#MON."
	prompt
    
_PCPokemonSalesmanIGotADealPokeballText::
	text "MAN: Hello, there!"
	line "Have I got a deal"
	cont "just for you!"

	para "I'll let you have"
	line "a swell"
    cont "@"
    text_ram wNameBuffer
    text_start
    cont "for just ¥{x:SALESMAN_PRICE_POKEBALL_BCD}000!"
	cont "What do you say?"
	done
    
_PCPokemonSalesmanIGotADealGreatballText::
	text "MAN: Hello, there!"
	line "Have I got a deal"
	cont "just for you!"

	para "I'll let you have"
	line "a swell"
    cont "@"
    text_ram wNameBuffer
    text_start
    cont "for just ¥{x:SALESMAN_PRICE_GREATBALL_BCD}000!"
	cont "What do you say?"
	done
    
_PCPokemonSalesmanIGotADealUltraballText::
	text "MAN: Hello, there!"
	line "Have I got a deal"
	cont "just for you!"

	para "I'll let you have"
	line "a swell"
    cont "@"
    text_ram wNameBuffer
    text_start
    cont "for just ¥{x:SALESMAN_PRICE_ULTRABALL_BCD}000!"
	cont "What do you say?"
	done

_PCPokemonSalesmanNoText::
	text "No? I'm only"
	line "doing this as a"
	cont "favor to you!"
	done

_PCPokemonSalesmanNoMoneyText::
	text "You'll need more"
	line "money than that!"
	done

_PCPokemonSalesmanNoRefundsText::
	text "MAN: Well, I don't"
	line "give refunds!"
	done

; Miniboss door signs, indexed by door, boss type, then item category.
_LobbyDoor1RivalHealingText::
	text_far _LobbyDoor1InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "HEALING ITEMS@"
	text_end

_LobbyDoor1RivalStatText::
	text_far _LobbyDoor1InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "STAT BOOSTS@"
	text_end

_LobbyDoor1RivalTMText::
	text_far _LobbyDoor1InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "TM ITEMS@"
	text_end

_LobbyDoor1RivalMoneyText::
	text_far _LobbyDoor1InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "MONEY@"
	text_end

_LobbyDoor1GiovanniHealingText::
	text_far _LobbyDoor1InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "HEALING ITEMS@"
	text_end

_LobbyDoor1GiovanniStatText::
	text_far _LobbyDoor1InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "STAT BOOSTS@"
	text_end

_LobbyDoor1GiovanniTMText::
	text_far _LobbyDoor1InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "TM ITEMS@"
	text_end

_LobbyDoor1GiovanniMoneyText::
	text_far _LobbyDoor1InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "MONEY@"
	text_end

_LobbyDoor1KarateHealingText::
	text_far _LobbyDoor1HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "HEALING ITEMS@"
	text_end

_LobbyDoor1KarateStatText::
	text_far _LobbyDoor1HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "STAT BOOSTS@"
	text_end

_LobbyDoor1KarateTMText::
	text_far _LobbyDoor1HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "TM ITEMS@"
	text_end

_LobbyDoor1KarateMoneyText::
	text_far _LobbyDoor1HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "MONEY@"
	text_end

_LobbyDoor2RivalHealingText::
	text_far _LobbyDoor2InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "HEALING ITEMS@"
	text_end

_LobbyDoor2RivalStatText::
	text_far _LobbyDoor2InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "STAT BOOSTS@"
	text_end

_LobbyDoor2RivalTMText::
	text_far _LobbyDoor2InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "TM ITEMS@"
	text_end

_LobbyDoor2RivalMoneyText::
	text_far _LobbyDoor2InlineHeadingText
	text "RIVAL"
	line "RARITY BOOST"
	cont "MONEY@"
	text_end

_LobbyDoor2GiovanniHealingText::
	text_far _LobbyDoor2InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "HEALING ITEMS@"
	text_end

_LobbyDoor2GiovanniStatText::
	text_far _LobbyDoor2InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "STAT BOOSTS@"
	text_end

_LobbyDoor2GiovanniTMText::
	text_far _LobbyDoor2InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "TM ITEMS@"
	text_end

_LobbyDoor2GiovanniMoneyText::
	text_far _LobbyDoor2InlineHeadingText
	text "GIOVANNI"
	line "RARITY BOOST"
	cont "MONEY@"
	text_end

_LobbyDoor2KarateHealingText::
	text_far _LobbyDoor2HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "HEALING ITEMS@"
	text_end

_LobbyDoor2KarateStatText::
	text_far _LobbyDoor2HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "STAT BOOSTS@"
	text_end

_LobbyDoor2KarateTMText::
	text_far _LobbyDoor2HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "TM ITEMS@"
	text_end

_LobbyDoor2KarateMoneyText::
	text_far _LobbyDoor2HeadingText
	text "KARATE MASTER"
	line "RARITY BOOST"
	cont "MONEY@"
	text_end

; Only show door numbers when both notepads are available. The lobby updates
; these from its actual door guards, including either legendary bargain door.
; Keep bc intact: it is the live text cursor, also across nested text_far.
LobbyOptionalDoorHeading:
	ld a, [wNumSigns]
	cp 2
	jr c, .single
	ld a, [wSignCoords]
	and a
	ret z
.single
	ld hl, .empty
	ret
.empty
	text_end

_LobbyDoor1HeadingText::
	text_asm
	ld hl, .numbered
	jp LobbyOptionalDoorHeading
.numbered
	text "DOOR 1:"
	line "@"
	text_end

_LobbyDoor1InlineHeadingText::
	text_asm
	ld hl, .numbered
	jp LobbyOptionalDoorHeading
.numbered
	text "DOOR 1: @"
	text_end

_LobbyDoor2HeadingText::
	text_asm
	ld hl, .numbered
	jp LobbyOptionalDoorHeading
.numbered
	text "DOOR 2:"
	line "@"
	text_end

_LobbyDoor2InlineHeadingText::
	text_asm
	ld hl, .numbered
	jp LobbyOptionalDoorHeading
.numbered
	text "DOOR 2: @"
	text_end
