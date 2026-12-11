; Keep the readable groups as the single source for the ROM and benchmark policies.
; Compact 0..8 and 20..26 into 16 indices, including the neutral BIRD row.
; Two defenders per byte, even in the low nibble. Values are twice the
; multiplier, so 0, 1, 2 and 4 mean immune, half, neutral and double.
ASSERT UNUSED_TYPES + NUM_TYPES - UNUSED_TYPES_END == 16
ASSERT NO_EFFECT == 0 && NOT_VERY_EFFECTIVE == 5 && EFFECTIVE == 10 && SUPER_EFFECTIVE == 20

MACRO type_group
	ASSERT \1 < UNUSED_TYPES || (\1 >= UNUSED_TYPES_END && \1 < NUM_TYPES)
	REDEF _chart_row = \1 - (\1 >= UNUSED_TYPES_END) * (UNUSED_TYPES_END - UNUSED_TYPES)
	ASSERT !DEF(_chart_group_{d:_chart_row}), "duplicate attacking type"
	DEF _chart_group_{d:_chart_row} = 1
ENDM

MACRO type_pair
	ASSERT \1 < UNUSED_TYPES || (\1 >= UNUSED_TYPES_END && \1 < NUM_TYPES)
	ASSERT \2 == NO_EFFECT || \2 == NOT_VERY_EFFECTIVE || \2 == SUPER_EFFECTIVE
	REDEF _chart_col = \1 - (\1 >= UNUSED_TYPES_END) * (UNUSED_TYPES_END - UNUSED_TYPES)
	; DEF rejects duplicate defenders within a group.
	DEF _chart_{d:_chart_row}_{d:_chart_col} = \2 / 5
ENDM

	type_group WATER
;	    defender,     *=
	type_pair FIRE,         SUPER_EFFECTIVE
	type_pair ROCK,         SUPER_EFFECTIVE
	type_pair WATER,        NOT_VERY_EFFECTIVE
	type_pair GRASS,        NOT_VERY_EFFECTIVE
	type_pair GROUND,       SUPER_EFFECTIVE
	type_pair DRAGON,       NOT_VERY_EFFECTIVE

	type_group FIRE
;	    defender,     *=
	type_pair GRASS,        SUPER_EFFECTIVE
	type_pair ICE,          SUPER_EFFECTIVE
	type_pair FIRE,         NOT_VERY_EFFECTIVE
	type_pair WATER,        NOT_VERY_EFFECTIVE
	type_pair BUG,          SUPER_EFFECTIVE
	type_pair ROCK,         NOT_VERY_EFFECTIVE
	type_pair DRAGON,       NOT_VERY_EFFECTIVE

	type_group GRASS
;	    defender,     *=
	type_pair WATER,        SUPER_EFFECTIVE
	type_pair GRASS,        NOT_VERY_EFFECTIVE
	type_pair FIRE,         NOT_VERY_EFFECTIVE
	type_pair GROUND,       SUPER_EFFECTIVE
	type_pair BUG,          NOT_VERY_EFFECTIVE
	type_pair POISON,       NOT_VERY_EFFECTIVE
	type_pair ROCK,         SUPER_EFFECTIVE
	type_pair FLYING,       NOT_VERY_EFFECTIVE
	type_pair DRAGON,       NOT_VERY_EFFECTIVE

	type_group ELECTRIC
;	    defender,     *=
	type_pair WATER,        SUPER_EFFECTIVE
	type_pair ELECTRIC,     NOT_VERY_EFFECTIVE
	type_pair GRASS,        NOT_VERY_EFFECTIVE
	type_pair GROUND,       NO_EFFECT
	type_pair FLYING,       SUPER_EFFECTIVE
	type_pair DRAGON,       NOT_VERY_EFFECTIVE

	type_group GROUND
;	    defender,     *=
	type_pair FLYING,       NO_EFFECT
	type_pair FIRE,         SUPER_EFFECTIVE
	type_pair ELECTRIC,     SUPER_EFFECTIVE
	type_pair GRASS,        NOT_VERY_EFFECTIVE
	type_pair BUG,          NOT_VERY_EFFECTIVE
	type_pair ROCK,         SUPER_EFFECTIVE
	type_pair POISON,       SUPER_EFFECTIVE

	type_group ICE
;	    defender,     *=
	type_pair ICE,          NOT_VERY_EFFECTIVE
	type_pair WATER,        NOT_VERY_EFFECTIVE
	type_pair GRASS,        SUPER_EFFECTIVE
	type_pair GROUND,       SUPER_EFFECTIVE
	type_pair FLYING,       SUPER_EFFECTIVE
	type_pair DRAGON,       SUPER_EFFECTIVE

	type_group PSYCHIC_TYPE
;	    defender,     *=
	type_pair PSYCHIC_TYPE, NOT_VERY_EFFECTIVE
	type_pair FIGHTING,     SUPER_EFFECTIVE
	type_pair POISON,       SUPER_EFFECTIVE

	type_group NORMAL
;	    defender,     *=
	type_pair ROCK,         NOT_VERY_EFFECTIVE
	type_pair GHOST,        NO_EFFECT

	type_group GHOST
;	    defender,     *=
	type_pair GHOST,        SUPER_EFFECTIVE
	type_pair NORMAL,       NO_EFFECT
	type_pair PSYCHIC_TYPE, SUPER_EFFECTIVE

	type_group FIGHTING
;	    defender,     *=
	type_pair NORMAL,       SUPER_EFFECTIVE
	type_pair POISON,       NOT_VERY_EFFECTIVE
	type_pair FLYING,       NOT_VERY_EFFECTIVE
	type_pair PSYCHIC_TYPE, NOT_VERY_EFFECTIVE
	type_pair BUG,          NOT_VERY_EFFECTIVE
	type_pair ROCK,         SUPER_EFFECTIVE
	type_pair ICE,          SUPER_EFFECTIVE
	type_pair GHOST,        NO_EFFECT

	type_group POISON
;	    defender,     *=
	type_pair GRASS,        SUPER_EFFECTIVE
	type_pair POISON,       NOT_VERY_EFFECTIVE
	type_pair GROUND,       NOT_VERY_EFFECTIVE
	type_pair BUG,          SUPER_EFFECTIVE
	type_pair ROCK,         NOT_VERY_EFFECTIVE
	type_pair GHOST,        NOT_VERY_EFFECTIVE

	type_group FLYING
;	    defender,     *=
	type_pair ELECTRIC,     NOT_VERY_EFFECTIVE
	type_pair FIGHTING,     SUPER_EFFECTIVE
	type_pair BUG,          SUPER_EFFECTIVE
	type_pair GRASS,        SUPER_EFFECTIVE
	type_pair ROCK,         NOT_VERY_EFFECTIVE

	type_group BUG
;	    defender,     *=
	type_pair FIRE,         NOT_VERY_EFFECTIVE
	type_pair GRASS,        SUPER_EFFECTIVE
	type_pair FIGHTING,     NOT_VERY_EFFECTIVE
	type_pair FLYING,       NOT_VERY_EFFECTIVE
	type_pair PSYCHIC_TYPE, SUPER_EFFECTIVE
	type_pair GHOST,        NOT_VERY_EFFECTIVE
	type_pair POISON,       SUPER_EFFECTIVE

	type_group ROCK
;	    defender,     *=
	type_pair FIRE,         SUPER_EFFECTIVE
	type_pair FIGHTING,     NOT_VERY_EFFECTIVE
	type_pair GROUND,       NOT_VERY_EFFECTIVE
	type_pair FLYING,       SUPER_EFFECTIVE
	type_pair BUG,          SUPER_EFFECTIVE
	type_pair ICE,          SUPER_EFFECTIVE

	type_group DRAGON
;	    defender,     *=
	type_pair DRAGON,       SUPER_EFFECTIVE

TypeEffects:
FOR _atk, 16
	FOR _def, 16
		IF !DEF(_chart_{d:_atk}_{d:_def})
			DEF _chart_{d:_atk}_{d:_def} = 2
		ENDC
		IF _def % 2 == 0
			REDEF _chart_low = _chart_{d:_atk}_{d:_def}
		ELSE
			db _chart_low | (_chart_{d:_atk}_{d:_def} << 4)
		ENDC
		PURGE _chart_{d:_atk}_{d:_def}
	ENDR
	IF DEF(_chart_group_{d:_atk})
		PURGE _chart_group_{d:_atk}
	ENDC
ENDR
ASSERT @ - TypeEffects == 128
PURGE _chart_low, _chart_row, _chart_col, type_group, type_pair
