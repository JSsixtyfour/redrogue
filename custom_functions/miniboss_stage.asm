; ============================================================
; Mini-bosses, the STAGE half: turning the offered boss into the trainer on the
; stage the player enters. The offer half is custom_functions/miniboss.asm.
;
; Own section in $42 since 2026-12-15 (it was in "rogue", $38, until the Red and
; Green picker needed the room). Every entry from outside is a farcall, and
; nothing here reads another bank's ROM.
; ============================================================
SECTION "Mini-boss Stage", ROMX

; Indexed by (type - 1): db OPP class, overworld sprite, team-select mode.
DEF MINIBOSS_STAGE_ENTRY_SIZE EQU 3
MiniBossStageTable:
	db OPP_RIVAL_MINIBOSS,    SPRITE_BLUE,     TEAM_STARTER_BASED
	db OPP_GIOVANNI_MINIBOSS, SPRITE_GIOVANNI, TEAM_RANDOM_3_SET
	db OPP_KARATE_MINIBOSS,   SPRITE_BLACK_BELT, TEAM_RANDOM_3_SET
	db OPP_RED_MINIBOSS,      SPRITE_RED,      TEAM_STARTER_BASED
	db OPP_GREEN_MINIBOSS,    SPRITE_GREEN,    TEAM_STARTER_BASED
	ASSERT @ - MiniBossStageTable == NUM_MINIBOSS_TYPES * MINIBOSS_STAGE_ENTRY_SIZE

; ============================================================
; MiniBossCheckActivate  (called from a stage's setup script, Step 6)
; If an offered mini-boss's chosen map == the map now being entered, marks it
; active (wRogueFlagsBitfield bit 7) and returns a = boss type. Otherwise
; returns a = 0. Reward-rarity stacking keys off bit 7 (Step 7).
; ============================================================
MiniBossCheckActivate::
	call MiniBossOfferedType
	and a
	ret z                   ; no mini-boss offered this selection
	ld e, a                 ; e = offered type
	ld a, [wRogueFlagsBitfield]
	bit BIT_MINIBOSS_DOOR, a
	ld a, [wLobbyDoor1StageMap]
	jr z, .haveMap
	ld a, [wLobbyDoor2StageMap]
.haveMap
	ld b, a                 ; b = the mini-boss door's stage map
	ldh a, [hCurMap]
	cp b
	jr nz, .none            ; player entered the OTHER door's (normal) route
	ld hl, wRogueFlagsBitfield
	set BIT_MINIBOSS_ACTIVE, [hl]
	ld a, e                 ; return the boss type
	ret
.none
	xor a
	ret

; -> a = the offered type (1-NUM_MINIBOSS_TYPES), 0 if nothing is offered.
; The only decoder of the saved offer code. A code that no type has (extension
; set with code 3) reads as nothing offered. Clobbers hl.
MiniBossOfferedType:
	ld a, [wRogueFlagsBitfield]
	and MINIBOSS_TYPE_MASK
	ret z
	ASSERT MINIBOSS_TYPE_SHIFT == 4
	swap a
	ld hl, wMiniBossCount
	bit BIT_MINIBOSS_OFFER_EXT, [hl]
	ret z
	add MINIBOSS_EXT_TYPE_BASE
	cp NUM_MINIBOSS_TYPES + 1
	ret c
	xor a
	ret

; a = boss type (1-based) -> hl = its MiniBossStageTable entry. Clobbers a/bc.
MiniBossEntryForType:
	ld hl, MiniBossStageTable - MINIBOSS_STAGE_ENTRY_SIZE
	ld bc, MINIBOSS_STAGE_ENTRY_SIZE
	jp AddNTimes

; -> a = the current map's boss-trainer object slot (1-based) from
; MiniBossStageSlots, or 0 if this map has no boss slot registered.
; Clobbers a/b/hl (leaves c/d/e intact for callers holding state across it).
MiniBossSlotForCurMap:
	ldh a, [hCurMap]
	ld b, a
	ld hl, MiniBossStageSlots
.scan
	ld a, [hli]
	cp -1
	jr z, .none
	cp b
	jr z, .found
	inc hl                       ; skip the slot byte
	jr .scan
.none
	xor a
	ret
.found
	ld a, [hl]
	ret

; ============================================================
; MiniBossApplyStageTrainer  (farcalled from a stage's setup script)
; Generic replacement for the per-map hardcoded trainer swap. If this map is the
; active mini-boss stage, overwrites the boss-trainer object's wMapSpriteExtraData
; (2 bytes: OPP class + trainer number) with the rolled boss, read from the
; registry:
;   - class  = MiniBossStageTable[type-1] byte 0 (OPP_*_MINIBOSS)
;   - number = 1 for TEAM_STARTER_BASED, random 1-3 for TEAM_RANDOM_3_SET
; wMapSpriteExtraData is read fresh by EngageMapTrainer at engage time, so
; patching it once here at setup is sufficient; the overworld sprite is swapped
; separately by MiniBossPatchStageSprite. No-op on a non-mini-boss stage. The
; object slot per map comes from MiniBossStageSlots (same table the sprite swap
; uses), so a map is rolled out by adding one MiniBossStageSlots row + one map-
; list entry + one `farcall MiniBossApplyStageTrainer` in its setup script.
; Clobbers a/bc/de/hl (safe: farcalled from script setup).
; ============================================================
MiniBossApplyStageTrainer::
	call MiniBossCheckActivate   ; a = boss type (0 = not the mini-boss stage); sets bit 7
	and a
	ret z
	call MiniBossEntryForType    ; hl -> registry entry
	ld a, [hli]                  ; byte 0 = OPP class
	ld d, a                      ; d = OPP class (survives the slot lookup)
	inc hl
	ld a, [hl]                   ; byte 2 = team-select mode
	ld e, a                      ; e = team-select mode (survives the slot lookup)
	call MiniBossSlotForCurMap   ; a = object slot (0 = none); preserves d/e
	and a
	ret z
	; hl = wMapSpriteExtraData + (slot-1)*2  (2 bytes per object: class, number)
	dec a
	add a
	ld c, a
	ld b, 0
	ld hl, wMapSpriteExtraData
	add hl, bc
	ld a, d                      ; OPP class
	ld [hli], a                  ; write class; hl -> trainer-number byte
	ld a, e                      ; team-select mode
	cp TEAM_RANDOM_3_SET
	jr z, .random3
	ld a, 1                      ; TEAM_STARTER_BASED (or default): the single team
	ld [hl], a
	ret
.random3
	push hl
	ld c, 3
	call Rangerandom             ; a = 0..2 (bc/de preserved)
	inc a                        ; -> 1..3
	pop hl
	ld [hl], a
	ret

; ============================================================
; MiniBossPatchStageSprite  (called from LoadMapData in home/overworld.asm)
; Runs on every map load, in the window between LoadMapHeader (which populates
; the sprite slots from the map's object list) and InitMapSprites (which loads
; VRAM tile patterns from each slot's PICTUREID). If the map being loaded is the
; active mini-boss stage, this repoints the boss-trainer object's overworld sprite
; to the boss's sprite BEFORE its tiles are loaded - the same technique the
; procedural cave/forest boss system uses (the ordering is load-bearing: writing
; PICTUREID after InitMapSprites would leave the wrong tiles loaded; see
; FOREST_STATUS_AND_FIX_PLAN.md). Outdoors the
; picture must also be in the map's fixed sprite set: AdjustOutsideSpriteSet
; (outside_sprite_set.asm) puts it there when it is not.
;
; wMapSpriteExtraData (the trainer CLASS) is patched separately, later, by the
; route script - that's read at battle-engage time and is unaffected by this.
; Clobbers a/bc/de/hl (fine: called via farcall, InitMapSprites needs no regs).
; ============================================================
MiniBossPatchStageSprite::
	ldh a, [hCurMap]
	cp CHAMPIONS_ROOM
	jr z, ChampionPatchSprite
	call MiniBossCheckActivate   ; a = boss type (0 = not the mini-boss stage); sets bit 7
	and a
	ret z
	call MiniBossEntryForType    ; hl -> registry entry
	inc hl                       ; byte 1 = overworld sprite id
	ld a, [hl]
	ld c, a                      ; c = boss sprite id (survives the slot lookup below)
	call MiniBossSlotForCurMap   ; a = object slot (0 = none registered for this map)
	and a
	ret z
	; wSprite<slot>StateData1PictureID = wSprite01StateData1PictureID + (slot-1)*len
	dec a
	ld hl, wSprite01StateData1PictureID
	and a
	jr z, .write
	ld b, a
	ld de, SPRITESTATEDATA1_LENGTH
.addSlot
	add hl, de
	dec b
	jr nz, .addSlot
.write
	ld a, c                      ; boss sprite id
	ld [hl], a                   ; PICTUREID of the boss's object slot
	ret

; Red, Green and Cynthia as Champion use the Rival's object (slot 1), which the
; room shows for every Champion but Lance and Oak. Only its picture differs.
ChampionPatchSprite:
	ld a, [wRunChampion]
	ld b, SPRITE_RED
	cp RED_CHAMPION
	jr z, .write
	ld b, SPRITE_GREEN
	cp GREEN_CHAMPION
	jr z, .write
	ld b, SPRITE_CYNTHIA
	cp CYNTHIA_CHAMPION
	ret nz
.write
	ld a, b
	ld [wSprite01StateData1PictureID], a
	ret

; map id -> the boss-trainer object slot (1-based, = the object's const index in
; that map's objects file) whose sprite gets swapped to the boss. Keep in sync
; with each route's MiniBossApplyStageTrainer hook and the map lists in
; custom_functions/miniboss.asm. -1 = end.
MiniBossStageSlots:
	; The boss is a stage's 4th and last battle, in slot 5: slot 1 is padding.
	db ROUTE_1, 5
	db ROUTE_3, 5
	db ROUTE_5, 5
	db ROUTE_6, 5
	db UNDERGROUND_PATH_WEST_EAST, 5
	db ROUTE_9, 5
	db ROUTE_12, 5
	db ROUTE_13, 5
	db ROUTE_15, 5
	db ROUTE_25, 5
	db DIGLETTS_CAVE, 5
	db ROCK_TUNNEL_1F, 5
	db POKEMON_TOWER_2F, 5
	db POKEMON_TOWER_7F, 5
	db POWER_PLANT, 5
	db POKEMON_MANSION_1F, 5
	db SEAFOAM_ISLANDS_1F, 5
	db MT_MOON_1F, 5
	db VIRIDIAN_FOREST, 5
	db ROCKET_HIDEOUT_B1F, 5
	db FIGHTING_DOJO, 1          ; the master himself (PLACE_OWN_STAGE)
	db -1
