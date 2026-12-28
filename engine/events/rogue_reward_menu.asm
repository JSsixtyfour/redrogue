DEF ROGUE_REWARD_NUM_SLOTS EQU 3
; Inside the borders: cursor, a 10-letter name, a space, TRADE.
DEF ROGUE_REWARD_BOX_WIDTH EQU 1 + 10 + 1 + 5

RogueRewardMenu::
    ld hl, wStatusFlags5
	set BIT_NO_TEXT_DELAY, [hl]
	ld hl, RogueRewardText
	call PrintText
; the following are the menu settings
	xor a
	ldh [hCurrentMenuItem], a
	ld [wLastMenuItem], a
	ld a, PAD_A | PAD_B | PAD_UP | PAD_DOWN
	ld [wMenuWatchedKeys], a
	ld a, ROGUE_REWARD_NUM_SLOTS
	ld [wMaxMenuItem], a
	ld a, $04
	ld [wTopMenuItemY], a
	ld a, $01
	ld [wTopMenuItemX], a
	hlcoord 0, 2
	ld b, 8
	ld c, ROGUE_REWARD_BOX_WIDTH
	call TextBoxBorder
	call RogueDrawRewardSlots
	call UpdateSprites
	ld hl, RogueRewardTextChoice
	call PrintText
	; if trade is active, show hover box immediately (cursor starts at slot 0)
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_TRADE_ACTIVE, a
	jr z, .menuLoop
	jr .showTradeHover
.menuLoop
	call HandleMenuInput
	bit B_PAD_A, a
	jr nz, .aPressed
	bit B_PAD_B, a
	jr nz, .noChoice
	; cursor moved — update hover box if trade is active
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_TRADE_ACTIVE, a
	jr z, .menuLoop
	ldh a, [hCurrentMenuItem]
	and a
	jr nz, .eraseTradeHover
.showTradeHover
    hlcoord 0, 0
	lb bc, ROGUE_REWARD_BOX_WIDTH + 2, 3
	predef SaveScreenTileAreaToBuffer3
	hlcoord 0, 0
	ld b, 1
	ld c, ROGUE_REWARD_BOX_WIDTH
	call TextBoxBorder
	hlcoord 1, 1
	ld de, TradeHoverLabel
	call PlaceString
	ld a, [wroguenpctradegive]
	ld [wNamedObjectIndex], a
	call GetMonName
	hlcoord 7, 1
	ld de, wNameBuffer
	call PlaceString
	; The hover box is the only box this menu draws in rows 0-1, and the
	; UpdateSprites pass above ran before it existed, so an NPC standing in the
	; top map row stayed drawn over it. CheckSpriteAvailability hides a sprite
	; standing on a text-box tile, but only when a sprite pass runs.
	call UpdateSprites
	jr .menuLoop
.eraseTradeHover
	hlcoord 0, 0
	lb bc, ROGUE_REWARD_BOX_WIDTH + 2, 3
	predef LoadScreenTileAreaFromBuffer3
	call UpdateSprites           ; un-hide the NPC the hover box covered
	jr .menuLoop
.aPressed
	ldh a, [hCurrentMenuItem]
	cp ROGUE_REWARD_NUM_SLOTS
	jr z, .noChoice
	call HandleRewardChoice
.noChoice
	ld hl, wStatusFlags5
	res BIT_NO_TEXT_DELAY, [hl]
	ret

RogueRewardText:
    text_far _RogueRewardText
	text_end

RogueRewardTextChoice:
	text_far _WhichPrizeText
	text_end

; ---------------------------------------------------------------------------
; RogueDrawRewardSlots
; Draws each of wRoguePokemon1..ROGUE_REWARD_NUM_SLOTS's name, then NO THANKS
; beneath them, and the TRADE label over slot 0 if a trade offer is active
; there. One count-driven loop instead of three unrolled copies of the same
; draw, following the same shape BridgeGiftMenu uses for its own gift rows
; (BridgeCoordRow2, same bank, so a plain call reaches it).
; ---------------------------------------------------------------------------
RogueDrawRewardSlots:
	ld c, 0                      ; c = slot index (0-based), also wRoguePokemon offset
.slotLoop
; ⚠ c CANNOT be held across the calls below. PlaceString ends its terminator
; branch with `ld b, h / ld c, l` (home/text.asm, PlaceNextChar), so it returns
; bc = the FINAL CURSOR POSITION, and GetMonName leaves bc = 0 from its CopyData.
; Either one turns the slot counter into a tilemap address low byte (~$fc), after
; which `inc c` / `cp ROGUE_REWARD_NUM_SLOTS` fails its `jr c` and the loop ENDS
; after drawing slot 0 - the bottom two offers silently never render, while
; NO THANKS below still does because it is outside the loop.
;
; Found 2026-09-09 from an in-game screenshot showing only the first offer, with
; all three species bytes verified valid in WRAM. Pre-dates the form work: it
; arrived with the count-driven loop that replaced three unrolled draws.
	push bc
	ld a, c
	add a
	add 4                        ; row = 4 + 2*index
	call BridgeCoordRow2         ; hl = coord(2, row)
	push hl
	ld hl, wRoguePokemon1
	ld d, 0
	ld e, c
	add hl, de
	ld a, [hl]
	ld [wNamedObjectIndex], a
	; Phase 2R: show the offer's form name in the reward list.
	; Increment 8: index THIS slot's form. This loop draws all three names in one
	; pass, which is exactly why the single wSpawnForm could not serve - it gave
	; slots 1 and 2 whatever form slot 3 happened to roll. de is still the slot
	; offset here; `add hl, de` does not modify de.
	ld hl, wRoguePokemonForm1
	add hl, de
	ld a, [hl]
	or BLIND_OFFER               ; BLIND run challenge: name it ??????????
	ld [wFormContextForm], a
	ld a, [wNamedObjectIndex]
	ld [wFormContextSpecies], a
	call GetMonName
	pop hl
	call PlaceString             ; preserves hl, DESTROYS bc
	pop bc                       ; slot index back
	; slot 0 only: TRADE label if a trade offer occupies it
	ld a, c
	and a
	jr nz, .noTradeLabel
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_TRADE_ACTIVE, a
	jr z, .noTradeLabel
	push bc                      ; this PlaceString destroys bc too
	hlcoord 13, 4
	ld de, TradeSlotLabel
	call PlaceString
	pop bc
.noTradeLabel
	inc c
	ld a, c
	cp ROGUE_REWARD_NUM_SLOTS
	jr c, .slotLoop

	ld a, ROGUE_REWARD_NUM_SLOTS
	add a
	add 4                        ; row = 4 + 2*ROGUE_REWARD_NUM_SLOTS
	call BridgeCoordRow2
	ld de, NoThanksText
	jp PlaceString

HandleRewardChoice:
    ldh a, [hCurrentMenuItem]
    ld b, a
    push bc
	call RewardNameSlot
    ; trade offer always occupies slot 1 (index 0); BIT_ROGUE_TRADE_ACTIVE gates it
    ldh a, [hCurrentMenuItem]
    and a
    jr nz, .givePrize
    ld a, [wRogueFlagsBitfield]
    bit BIT_ROGUE_TRADE_ACTIVE, a
    jr z, .givePrize
    ; trade slot selected — run full in-game trade dialogue with animation
    pop bc                          ; balance push bc from top of HandleRewardChoice
    ld hl, wStatusFlags5
    res BIT_NO_TEXT_DELAY, [hl]     ; restore normal text speed for animation
    ld a, TRADE_FOR_RANDOM
    ld [wWhichTrade], a
    ldh a, [hTileAnimations]
    push af
    xor a
    ldh [hTileAnimations], a
    predef RogueDoInGameTradeDialogue
    pop af
    ldh [hTileAnimations], a
    ; TRADE_FOR_RANDOM flag is set by InGameTrade_DoTrade on success
    ld c, TRADE_FOR_RANDOM
    ld b, FLAG_TEST
    ld hl, wCompletedInGameTradeFlags
    predef FlagActionPredef
    ld a, c
    and a
    ret z                           ; declined or wrong mon selected
    SetEvent EVENT_GOT_ROGUE_POKEMON
    ; RogueDoInGameTradeDialogue prints nothing after a TRADE_FOR_RANDOM trade,
    ; and this menu closes through HoldTextDisplayOpen, which never waits. So the
    ; restored pre-trade screen flashed for a frame and the box closed. Print the
    ; result and wait for a button here. The trade NPC stays visible, unlike the
    ; pokeballs.
    ld hl, RewardTradedText
    jp PrintText
.givePrize
	ld hl, SoYouWantRewardText
	call PrintText
	; YES / NO / INFO (reward_offer_info.asm). INFO shows the Pokedex page with
	; this offer's form and DVs and returns z: the map was reloaded under it,
	; and it left wNamedObjectIndex (= wPokedexNum) holding a DEX number, which
	; .giveMon would give as the species. So re-name the slot and ask again.
	pop bc
	push bc
	ld e, b
	inc e                        ; slot 1-3
	farcall RewardOfferChoice
	jr nz, .answered
	pop bc
	push bc
	call RewardNameSlot
	jr .givePrize
.answered
	ldh a, [hCurrentMenuItem] ; yes/no answer (Y=0, N=1)
	and a
    pop bc
	jp nz, .printOhFineThen
.giveMon
    ; Challenge 7 limits stage entry only; gifts may grow the party afterward.
    ; Increment 8: publish the chosen slot's form before the mon is built. b is
    ; still the slot index here and is reloaded with the SPECIES a few lines down
    ; (just before GivePokemon), so this has to read it now, not there.
    push bc
    ld c, b
    ld b, 0
    ld hl, wRoguePokemonForm1
    add hl, bc
    ld a, [hl]
    ld [wSpawnForm], a
    ld a, c
    inc a                        ; and the DVs its INFO screen shows (slot 1-3)
    ld [wSpawnDVSlot], a
    pop bc
    ld a, TOGGLE_ROGUE_REWARD_POKEBALL_1
    add a, b
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, [wNamedObjectIndex]
	ld [wCurPartySpecies], a
	push af
	call GetRewardMonLevel
	ld c, a
	pop af
	ld b, a
	call GivePokemon
    SetEvent EVENT_GOT_ROGUE_POKEMON

; If either the party or box was full, wait after displaying message.
	push af
	ld a, [wAddedToParty]
	and a
	call z, WaitForTextScrollButtonPress
	pop af

; If the mon couldn't be given to the player (because both the party and box
; were full), return without subtracting coins.
	ret nc
	; _GivePokemon's add-to-party success path sets hNoWaitAfterText=1 for its
	; own purposes and never clears it - without this, Goodluck below would
	; flash by without waiting for a button press.
	xor a
	ldh [hNoWaitAfterText], a
	ld hl, Goodluck
	jp PrintText
.printOhFineThen
	ld hl, OhFineThenRewardText
	jp PrintText

SoYouWantRewardText:
	text_far _SoYouWantPrizeText
	text_end

TradeSlotLabel:
	db "TRADE@"

TradeHoverLabel:
	db "GIVE:@"

RewardTradedText:
	text_far _TradedForText
	sound_get_key_item
	text_waitbutton
	text_end

; These waits were commented out in e3797812 to stop a double wait, but the menu
; now closes through HoldTextDisplayOpen (TextScript_RogueRewardMenu), which never
; waits, so without them these texts flashed for a frame and closed.
OhFineThenRewardText:
	text_far _OhFineThenText
	text_waitbutton
	text_end

Goodluck:
	text_far _Goodluck
	text_waitbutton
	text_end

NoThanksText:
	db "NO THANKS@"

GetRewardMonLevel::
	; The run-start Reward Room and Oak's Lab's starter selection use a flat STARTER_LEVEL regardless
	; of progress. Oak's Lab bridge gifts instead use the lobby's battle-count
	; path because the room was entered as an interlude over the next stage.
	; Everywhere else, the level is tailored to
	; whichever tier is relevant (the middle of that tier's standard,
	; non-final-bonus trainer level band, floored at 5), read directly from
	; trainer_difficulty_settings/_gym so it can never drift out of sync with
	; the actual trainer data.
	;
	; Two different callers, two different tiers:
	; - A stage's own reward pokeballs are rolled at stage entry, while still
	;   on a route - the gym of the SAME round is always what's coming up
	;   next, so this case always uses the gym tier, no remainder check.
	; - The salesman/trader (lobby only) needs to know which door is
	;   literally next, which does depend on wBattleCount's position within
	;   the round (remainder 0-4 = route next, 5-9 = gym next).
	ldh a, [hCurMap]
	cp REWARD_ROOM
	jr nz, .notRewardRoom
	; Mid-run the Reward Room stands in for a back-to-back pair's skipped
	; route (its ROUTE_BATTLES already credited), so it rewards like a stage.
	ld a, [wObtainedBadges]
	and a
	jr z, .flatStart
	jr .stageCaller
.notRewardRoom
	cp OAKS_LAB
	jr nz, .checkLobby
	ld a, [wWarpedFromWhichMap]
	cp INDIGO_PLATEAU_LOBBY
	jr z, .lobbyCaller
	jr .flatStart
.checkLobby
	cp INDIGO_PLATEAU_LOBBY
	jr z, .lobbyCaller

.stageCaller
	call GetRunProgress
	cp LAST_ROUND_BATTLECOUNT + 1
	jr c, .noClampRoundStage
	ld a, LAST_ROUND_BATTLECOUNT
.noClampRoundStage
	ld b, 0                 ; b = round index (0-8)
.getRoundIndexStage
	cp ROUND_BATTLES
	jr c, .gotTable
	sub ROUND_BATTLES
	inc b
	jr .getRoundIndexStage

.lobbyCaller
	call GetRunRoundStep    ; b = round index (0-8), a = step, same split as GetRandRoster
	; a = remainder within the round (0-9): 0-4 means a gym was just cleared
	; (or no battles yet) and a route is next; 5-9 means a route was just
	; cleared and the gym is next.
	cp ROUTE_BATTLES
	jr nc, .gotTable
	ld hl, trainer_difficulty_settings
	jr .pickedTable
.gotTable
	ld hl, trainer_difficulty_settings_gym
.pickedTable
	ld a, b                 ; each settings block is 11 bytes
	ld d, a
	add a, a                ; *2
	add a, a                ; *4
	add a, a                ; *8
	add a, d                ; *9
	add a, d                ; *10
	add a, d                ; *11
	ld c, a
	ld b, 0
	add hl, bc               ; hl -> this round's 11-byte block (still bank 07 address)
	ld de, wRewardLevelDataBuffer ; trainer_difficulty_settings/_gym live in bank 07,
	ld a, BANK(trainer_difficulty_settings) ; this function doesn't - read across
	ld bc, 2                ; banks instead of a plain (same-bank-only) [hl] read
	call FarCopyData
	; Rewards land MID-band: minimum + range/2. This used to be minimum + range,
	; one above the strongest standard trainer, which turned out too high
	; (round 2 route-next gave 16; now 14). Every reward-level consumer moves with
	; it: stage reward pokeballs and trade, lobby salesman/trader, both daycares.
	ld a, [wRewardLevelDataBuffer]   ; byte 0: level range
	srl a                    ; half the range (code, not a knob)
	ld b, a
	ld a, [wRewardLevelDataBuffer + 1] ; byte 1: minimum level
	add b                    ; minimum + range/2
	cp REWARD_LEVEL_FLOOR
	jr nc, .atLeastFive
	ld a, REWARD_LEVEL_FLOOR ; round 1 gives 3-6, too low next to the starter
.atLeastFive
	; Endless lifts the cap (2026-10-29: rewards keep growing to 100);
	; the bonus below and its 100 clamp bound the level instead.
	ld b, a
	ld a, [wEndlessDepth]
	and a
	ld a, b
	jr nz, .levelOk
	cp REWARD_LEVEL_CAP + 1
	jr c, .levelOk
	ld a, REWARD_LEVEL_CAP
.levelOk
	ld [wCurEnemyLevel], a
	; Endless: the round's level bonus, so rewards (and both daycares' growth
	; targets) keep pace with the trainers. No-op at depth 0.
	farcall EndlessRewardLevelBonus
	ld a, [wCurEnemyLevel]          ; callers read the level from a too
	ret
.flatStart
	ld a, STARTER_LEVEL
	ld [wCurEnemyLevel], a
	ret

RogueRefresh::
	farcall MarkCurrentStageVisited  ; record this stage as visited for no-duplicate selection
	; e = what this stage withholds (witch challenges 1 and 2, or the run's FEWER
	; REWARDS / NO RANDOM ITEM). Kept across the predefs below, which keep de.
	farcall RewardChallengeFlags
	push de                        ; e survives the object toggles; popped at .randomItemCheck
	; no reward pokemon: hide all 3 pokeballs and the trade NPC instead of the
	; usual show/hide-by-trade-flag logic below
	bit 0, e
	jr z, .normalPokeballLogic
	ld a, TOGGLE_ROGUE_REWARD_POKEBALL_1
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_ROGUE_TRADE_NPC
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_ROGUE_REWARD_POKEBALL_2
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_ROGUE_REWARD_POKEBALL_3
	ld [wToggleableObjectIndex], a
	predef HideObject
	farcall WitchCloseRewardOffers
	jr .randomItemCheck
.normalPokeballLogic
	; show/hide pokeball 1 and trade NPC based on trade active flag
	ld a, [wRogueFlagsBitfield]
	bit BIT_ROGUE_TRADE_ACTIVE, a
	jr nz, .tradeActive
	; no trade: show pokeball 1, hide trade NPC
	ld a, TOGGLE_ROGUE_REWARD_POKEBALL_1
	ld [wToggleableObjectIndex], a
	predef ShowObject
	ld a, TOGGLE_ROGUE_TRADE_NPC
	ld [wToggleableObjectIndex], a
	predef HideObject
	jr .showRest
.tradeActive
	; trade: hide pokeball 1, show trade NPC
	ld a, TOGGLE_ROGUE_REWARD_POKEBALL_1
	ld [wToggleableObjectIndex], a
	predef HideObject
	ld a, TOGGLE_ROGUE_TRADE_NPC
	ld [wToggleableObjectIndex], a
	predef ShowObject
.showRest
    ld a, TOGGLE_ROGUE_REWARD_POKEBALL_2
	ld [wToggleableObjectIndex], a
	predef ShowObject
    ld a, TOGGLE_ROGUE_REWARD_POKEBALL_3
	ld [wToggleableObjectIndex], a
	predef ShowObject
.randomItemCheck
	; Random_Item_Selection has run by now (batch -> item roll -> here), so
	; the item ball's rarity colour can finally be cached.
	farcall RefreshBallRarityCache
	pop de
	; no random item (witch or run challenge): hide it instead of the usual show
	bit 1, e
	jr z, .showRandomItem
.hideRandomItem
	ld a, TOGGLE_STAGE_RANDOM_ITEM
	ld [wToggleableObjectIndex], a
	predef HideObject
	ret
.showRandomItem
    ld a, TOGGLE_STAGE_RANDOM_ITEM
	ld [wToggleableObjectIndex], a
	predef ShowObject
	; Challenge 9 (ALL_POISONED): poison the team the moment a stage loads. The
	; per-step overworld hook keeps it poisoned for the rest of the zone (gyms
	; included, which never run RogueRefresh). This block used to end the file
	; with no ret and fell through into PrintNotebookText.
	farjp WitchReapplyPoison

; IN: b = reward slot 0-2. Names it (form name included) into wNameBuffer and
; sets wNamedObjectIndex to its species, which .giveMon gives. Called on
; entry and again after the INFO screen, which overwrites both.
RewardNameSlot:
	ld d, 0
	ld e, b
	ld hl, wRoguePokemon1
	add hl, de
	ld a, [hl]
	ld [wNamedObjectIndex], a
	; Phase 2R: show the offer's form name in the reward list.
	; Increment 8: the SELECTED slot's form, indexed the same way as the draw loop.
	ld hl, wRoguePokemonForm1
	add hl, de
	ld a, [hl]
	or BLIND_OFFER               ; BLIND run challenge: name it ??????????
	ld [wFormContextForm], a
	ld a, [wNamedObjectIndex]
	ld [wFormContextSpecies], a
	jp GetMonName
