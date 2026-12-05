_FlorasGrottoFloraText::
	text "I'm FLORA, the"
	line "keeper of this"
	cont "grove."

	para "May I offer some"
	line "of its plenty?"
	prompt

_FlorasGrottoFloraAlreadyGotText::
	text "May the sun shine"
	line "down upon you!"
	done

_FloraGift2Desc::
	text_ram wNameBuffer ; resolved species (ODDISH/GLOOM/VILEPLUME/BELLOSSOM), filled by BridgePrintGiftDesc
	text " with"
	line "SPORE"
	done

_FloraGift3Desc::
	text "Evolves certain"
	line "#MON!"
	done
