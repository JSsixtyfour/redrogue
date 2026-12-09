; tests if current object is toggled off/has been hidden
; Lives in bank $01 beside CheckSpriteAvailability, which calls it directly for
; every sprite on every overworld pass (it used to cost an rfarcall each into
; bank $03). Also predef IsObjectHidden; the predef table records its bank.
; Out: hIsToggleableObjectOff and a = nonzero if hidden. Clobbers bc, hl; de is
; left alone here (LobbyKeySwapObjectHidden may use it).
IsObjectHidden::
	ldh a, [hCurrentSpriteOffset]
	swap a
	ld b, a                         ; b = sprite slot number
	cp PC_KEY_SWAP_ATTENDANT
	jr nz, .ordinarySlot
	ldh a, [hCurMap]
	cp INDIGO_PLATEAU_LOBBY
	jr nz, .ordinarySlot
	farjp LobbyKeySwapObjectHidden
.ordinarySlot
	; The lobby owns a fixed service roster. Read the same live toggle bits
	; directly, as the procedural-stage slot mappings below already do.
	; Slot 13's checkpoint gate was handled above; unassigned slots retain
	; the ordinary list lookup. No visibility result is cached.
	ldh a, [hCurMap]
	cp INDIGO_PLATEAU_LOBBY
	jr nz, .ordinaryMap
	ld a, b
	sub PC_PSYCHIC
	jp c, .notHidden ; nurse, clerks and daycare/relearner are never toggled
	cp PC_RENTAL_OFFICIAL - PC_PSYCHIC + 1
	jp nc, .normalCheck
	add TOGGLE_PC_PSYCHIC
	ld c, a
	jp .checkRewardBit
	ASSERT PC_WITCH - PC_PSYCHIC == TOGGLE_PC_WITCH - TOGGLE_PC_PSYCHIC
	ASSERT PC_POKESALESMAN - PC_PSYCHIC == TOGGLE_PC_POKESALESMAN - TOGGLE_PC_PSYCHIC
	ASSERT PC_TRADENERD - PC_PSYCHIC == TOGGLE_PC_TRADENERD - TOGGLE_PC_PSYCHIC
	ASSERT PC_MOVETUTOR - PC_PSYCHIC == TOGGLE_PC_MOVETUTOR - TOGGLE_PC_PSYCHIC
	ASSERT PC_RENTAL_OFFICIAL - PC_PSYCHIC == TOGGLE_PC_RENTAL_OFFICIAL - TOGGLE_PC_PSYCHIC
.ordinaryMap
	ld a, b
	dec a
	cp 5 ; slots 1-5
	jr c, .checkMaybeRoguePG
	cp 10
	jr c, .checkMaybeRoguePB ; slots 6-10
	jp .normalCheck
.checkMaybeRoguePG
	; The three map-class questions below go through GetCurMapStageClass's
	; per-map cache (home/map_objects.asm), not two far calls each: this runs
	; per sprite per pass and made the lobby drop frames on DMG/SGB.
	call GetCurMapStageClass        ; preserves bc
	bit 0, a                        ; wild-area stage map?
	jr z, .normalCheck              ; Z set = not a stage map
	ld c, TOGGLE_WILD_AREA_BOSS  ; slot 1 = boss
	ld a, b
	cp 1
	jr z, .checkRewardBit
	ld c, TOGGLE_WILD_AREA_POKEBALL_1 ; slot 2
	cp 2
	jr z, .checkRewardBit
	ld c, TOGGLE_WILD_AREA_POKEBALL_2 ; slot 3
	cp 3
	jr z, .checkRewardBit
	ld c, TOGGLE_WILD_AREA_POKEBALL_3 ; slot 4
	cp 4
	jr z, .checkRewardBit
	ld c, TOGGLE_WILD_AREA_POKEBALL_4 ; slot 5
	cp 5
	jr z, .checkRewardBit
.checkMaybeRoguePB
	; Facility owns slots 6-9 as four independent fake item balls. Do this
	; before the generic rogue-stage slot mapping: Facility deliberately is not
	; in RogueStageMapTable, and must not inherit its reward/trade meanings.
	ldh a, [hCurMap]
	cp PROCEDURAL_FACILITY
	jr nz, .checkMaybeWildAreaNpc
	ld a, b
	sub 6
	cp 4
	jr nc, .normalCheck
	add a, TOGGLE_FACILITY_FAKE_BALL_1
	ld c, a
	jr .checkRewardBit
.checkMaybeWildAreaNpc
	; Phase 7 rollout: the cave and forest's stage-event NPC pair, slots 6-7,
	; resolved the same way .checkMaybeRoguePG resolves slots 1-5 - directly to
	; TOGGLE_WILD_AREA_NPC_1/2 for any WildAreaStageMapTable member, never
	; through the per-map ToggleableObjectStates table below. This is what lets
	; the forest reuse the cave's exact declared rows (both stages' scripts
	; already share TOGGLE_WILD_AREA_BOSS/POKEBALL_1-4 the same way) without a
	; second, forest-only pair of consts and a second HideObject/ShowObject
	; target to keep in sync.
	call GetCurMapStageClass        ; preserves bc
	bit 0, a                        ; wild-area stage map?
	jr z, .checkMaybeGenericRoguePB     ; Z set = not a wild-area stage map
	ld c, TOGGLE_WILD_AREA_NPC_1
	ld a, b
	cp 6
	jr z, .checkRewardBit
	ld c, TOGGLE_WILD_AREA_NPC_2
	cp 7
	jr z, .checkRewardBit
	; slot 8+ on a wild-area map (none declare one today): fall through
.checkMaybeGenericRoguePB
	ldh a, [hCurMap]
	cp FIGHTING_DOJO
	jr z, .dojoRewardBalls
	call GetCurMapStageClass        ; preserves bc
	bit 1, a                        ; rogue stage map?
	jr z, .normalCheck              ; Z set = not a stage map
	ld c, TOGGLE_STAGE_RANDOM_ITEM  ; slot 6 = random item
	ld a, b
	cp 6
	jr z, .checkRewardBit
	ld c, TOGGLE_ROGUE_REWARD_POKEBALL_1
	cp 7
	jr z, .checkRewardBit
	ld c, TOGGLE_ROGUE_REWARD_POKEBALL_2
	cp 8
	jr z, .checkRewardBit
	ld c, TOGGLE_ROGUE_REWARD_POKEBALL_3
	cp 9
	jr z, .checkRewardBit
	ld c, TOGGLE_ROGUE_TRADE_NPC    ; slot 10 = trade NPC
.checkRewardBit
	call TestToggleableObjectFlag
	jr nz, .hidden
	jr .notHidden
.normalCheck
	ld hl, wToggleableObjectList
.loop
	ld a, [hli]
	cp -1
	jr z, .notHidden                ; not toggleable -> not hidden
	cp b
	ld a, [hli]
	jr nz, .loop
	ld c, a
	call TestToggleableObjectFlag
	jr nz, .hidden
.notHidden
	xor a
.hidden
	ldh [hIsToggleableObjectOff], a
	ret
.dojoRewardBalls
	ld a, b
	sub FIGHTINGDOJO_REWARD_BALL_1
	cp 2
	jr nc, .normalCheck
	ASSERT FIGHTINGDOJO_REWARD_BALL_2 == FIGHTINGDOJO_REWARD_BALL_1 + 1
	add TOGGLE_ROGUE_REWARD_POKEBALL_1
	ld c, a
	jr .checkRewardBit

; Test-only twin of ToggleableObjectFlagAction (bank $03) for the visibility
; check: a mask table instead of a shift loop, and no register saves.
; c = global toggleable object index.
; Out: a = that bit of wToggleableObjectFlags (nonzero if set), Z if clear.
; Clobbers b, hl. Preserves c and de.
TestToggleableObjectFlag:
	ld a, c
	and 7
	add LOW(.masks)
	ld l, a
	adc HIGH(.masks)
	sub l
	ld h, a
	ld b, [hl]                      ; b = 1 << (c & 7)
	ld a, c
	srl a
	srl a
	srl a                           ; a = byte index
	add LOW(wToggleableObjectFlags)
	ld l, a
	adc HIGH(wToggleableObjectFlags)
	sub l
	ld h, a
	ld a, [hl]
	and b
	ret

.masks
	db 1 << 0, 1 << 1, 1 << 2, 1 << 3, 1 << 4, 1 << 5, 1 << 6, 1 << 7
