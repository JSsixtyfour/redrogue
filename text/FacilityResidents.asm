; The Facility / cave subroom residents' lines (custom_functions/facility_subroom.asm
; keeps text_far stubs under the same names). Moved out of bank $3F 2026-12-13
; (CUP_LASS_PLAN.md). Section "Resident Text", text.asm.

; Placeholder lines (2026-10-14).
_FacSuperNerdOfferText::
	text "Beat me and I'll"
	line "give you an item"
	cont "from my stash!"

	para "Ready?"
	done

_FacSuperNerdDeclinedText::
	text "Oh? But I wanted"
	line "to see your"
	cont "#MON!"
	done

_FacSuperNerdAfterText::
	text "Enjoy the item,"
	line "you earned it."
	done

_FacSuperNerdGotItemText::
	text "<PLAYER> got"
	line "@"
	text_ram wStringBuffer
	text "!@"
	sound_get_item_1
	text_end

_FacSuperNerdNoRoomText::
	text "Your BAG is full!"
	line "Come back for it."
	done

; In battle: he lost. Line 1 already holds "SUPER NERD: " (12 of 18).
_FacSuperNerdBeatenText::
	text "Wow!"
	para "You have the"
	line "coolest #MON!"
	prompt

; In battle: he won.
_FacSuperNerdWonText::
	text "Better luck next"
	line "time!"
	prompt

; The PokeManiac's placeholder lines (2026-10-14).
_FacManiacOfferText::
	text "Best me and one"
	line "of my #MON is"
	cont "yours."

	para "Ready?"
	done

_FacManiacDeclinedText::
	text "Too risky huh? I"
	line "understand."
	done

_FacManiacAfterText::
	text "Take good care of"
	line "it, OK?"
	done

_FacManiacGotMonText::
	text "<PLAYER> got"
	line "@"
	text_ram wStringBuffer
	text "!@"
	sound_get_key_item
	text_end

_FacManiacNoRoomText::
	text "I'll hold onto it"
	line "until you make"
	cont "room."
	done

; In battle: he lost. Line 1 already holds "POKEMANIAC: " (12 of 18).
_FacManiacBeatenText::
	text "Okay."
	para "Let me roll the"
	line "dice to choose"
	cont "which #MON."
	prompt

; In battle: he won. Same prefix, so line 1 has 6.
_FacManiacWonText::
	text "Oh,"
	para "Nice try!"
	prompt
