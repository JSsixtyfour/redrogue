; Species-specific party menu icons for Pokedex numbers 1-151, from the pret
; wiki tutorial "Add All Unique Party Menu Sprite Icons" (the Yellow Legacy set,
; credited in README.md). Species past 151 keep the category icons.
;
; Each icon is 16x32px: frame 1's 2x2 tiles, then frame 2's (eight tiles, $80
; bytes), indexed by Pokedex number - 1. 151 icons do not fit one bank, so the
; first $4000 bytes (128 icons) fill one bank and the rest start the next.
; GetUniquePartyIcon relies on that split: both sections start at $4000 and the
; second is in the bank right after the first (layout.link pins both).

SECTION "Party Mon Icons 1", ROMX

PartyMonIcons1::
	INCBIN "gfx/icons/party_mon_icons.2bpp", 0, $4000

SECTION "Party Mon Icons 2", ROMX

PartyMonIcons2::
	INCBIN "gfx/icons/party_mon_icons.2bpp", $4000
PartyMonIcons2End::

	ASSERT BANK(PartyMonIcons2) == BANK(PartyMonIcons1) + 1
	ASSERT PartyMonIcons1 == $4000 && PartyMonIcons2 == $4000
	ASSERT $4000 + (PartyMonIcons2End - PartyMonIcons2) == NUM_KANTO_PARTY_ICONS * PARTY_MON_ICON_SIZE
