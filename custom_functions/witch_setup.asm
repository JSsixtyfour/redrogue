; custom_functions/witch_setup.asm
;
; The Lobby Witch's per-visit roll, relocated out of scripts/IndigoPlateauLobby.asm
; on 2026-09-02. That script lives in the "Maps 2" section (bank $06), which was
; down to 79 free bytes in the debug build - not enough to absorb the new
; challenge/prize text-table entries this feature adds, let alone the finale
; gating. The roll itself has no "Maps 2" dependencies at all (Rangerandom is
; HOME, ShowObject/HideObject go through predef), so it moved cleanly into the
; "rogue" section (bank $2F) alongside the witch's battle effects.
;
; Its one cross-bank call, HasMasterballClassMon in legendary_boss_helpers.asm,
; became a plain `call` in the process - that routine was already in bank $2F,
; so the farcall it needed from bank $06 is no longer necessary.
;
; PCWitchSetup is exported (::) because its only caller, IndigoPlateauLobby_Script,
; assembles into a different object file (maps.asm) and reaches it by farcall.

; Rolls whether the witch appears this lobby visit (~1/3 chance). If she
; appears, rolls her challenge and prize independently. BIT_WITCH_ACCEPTED
; stays clear until the player actually accepts in PCWitchText. Effects of
; the challenge/prize are not applied here - just the roll and bookkeeping.
; Rolls whether a lobby NPC appears this lobby visit and shows or hides its
; toggleable object accordingly. Debug 1 and Debug 2 (BIT_DEBUG_MODE) skip the
; roll and always show. Only the witch uses this copy; the Psychic, salesman,
; trader and move tutor roll through LobbyRollNPC in engine/events/
; lobby_psychic.asm, which sits in another bank and follows the same rule.
; Input:  a = toggle index of the NPC's toggleable object
;         b = chance out of 256 that it appears (a LOBBY_*_CHANCE constant)
; Output: Z set (and a = 0) if the NPC appears this visit, NZ (a = 1) if hidden
RollLobbyNPCAppearance:
    ld [wToggleableObjectIndex], a
    ld a, [wStatusFlags6]
    bit BIT_DEBUG_MODE, a
    jr nz, .show
    call Random               ; preserves bc
    cp b
    jr nc, .hide              ; rolled at or above the chance: not here this visit
.show
    predef ShowObject
    xor a
    ret
.hide
    predef HideObject
    ld a, 1
    and a                     ; `ld` sets no flags; the caller branches on NZ
    ret

; Rolls whether the witch appears, and if so, her challenge and prize as two
; independent factors (no fixed challenge->prize pairing - either can be any
; tier). Effects of the challenge/prize are applied elsewhere (Phase 2 hooks),
; not here - this is just the roll and bookkeeping.
; Returns e = the prize WitchSettlePendingPrize just granted (0 = none). The
; lobby script carries it to LobbyKeySwapAnnounce, which tells the player only
; once every resident has been rolled, so the box never frames a stale NPC.
PCWitchSetup::
    call WitchSettlePendingPrize ; -> e
    push de                   ; the roll below is free to clobber de
    call .roll
    pop de
    ret
.roll
    ; Gift rooms return straight to the lobby, so they cannot host a bargain.
    ; Check finalized doors (including Debug 2), after granting the prior prize.
    ld a, [wLobbyDoor1StageMap]
    ld c, a
    ld a, [wLobbyDoor2StageMap]
    ld d, a
    ld hl, BridgeRoomMaps
    ld b, NUM_BRIDGE_ROOMS
.checkBridgeDoors
    ld a, [hli]
    cp c
    jp z, .hideWitch
    cp d
    jp z, .hideWitch
    dec b
    jr nz, .checkBridgeDoors

    ; --- Finale gating ---
    ; Once all 8 badges are in, the run is on rails and the witch needs two
    ; special cases:
    ;   Victory Road next (not yet cleared) -> she still appears, but the roll
    ;                                          must behave like a ROUTE, not a gym
    ;   Elite Four next   (already cleared) -> no witch at all for the rest of
    ;                                          the run
    ; A "finale route mode" register would have to survive Rangerandom, so the
    ; gates further down just re-derive `wObtainedBadges == $FF` instead. It is
    ; four bytes each time and needs no state.
    ld a, [wObtainedBadges]
    cp $FF
    jr nz, .showWitch
    CheckEvent EVENT_VICTORY_ROAD_CLEARED
    jp nz, .hideWitch         ; jp, not jr: .hideWitch is at the far end of the routine
.showWitch
    ; Every prize already earned (reachable in Endless): only Challenge 11,
    ; whose reward is a mon rather than a prize bit, is left to offer
    ; (ENDLESS_MODE_CHECKPOINT_A.md Q3). If it is not offerable either, no
    ; witch: the old bounded reroll would have offered an owned prize.
    call WitchAllPrizesEarned
    jr nz, .prizesLeft
    call IsLegendaryBossOfferable
    jp nc, .hideWitch
.prizesLeft
    ; Present on LOBBY_WITCH_CHANCE of visits, or LOBBY_WITCH_LEGENDARY_CHANCE
    ; when Challenge 11 is offerable; always in the debug modes.
    ; Absent -> .hideWitch, which also zeroes the challenge and prize so
    ; nothing downstream sees an offer from a witch who is not there.
    call IsLegendaryBossOfferable ; clobbers b; `ld` below keeps its carry
    ld b, LOBBY_WITCH_CHANCE
    jr nc, .rollWitchAppearance
    ld b, LOBBY_WITCH_LEGENDARY_CHANCE
.rollWitchAppearance
    ld a, TOGGLE_PC_WITCH
    call RollLobbyNPCAppearance
    jp nz, .hideWitch         ; jp: .hideWitch is out of jr range, as above
    ; Challenge 11 priority (2026-10-13): when it is offerable,
    ; take it outright on LEGENDARY_BOSS_PRIORITY_CHANCE of visits, before the
    ; uniform roll (which can still land on it). The masterball-class
    ; requirement inside the gate is the intended limiter.
    call IsLegendaryBossOfferable
    jr nc, .rollChallenge
    call WitchAllPrizesEarned
    jr z, .setLegendaryBoss   ; nothing else left to offer
    call Random
    cp LEGENDARY_BOSS_PRIORITY_CHANCE
    jr c, .setLegendaryBoss
    ; Debug 2 used to force CHALLENGE_LEGENDARY_BOSS here unconditionally,
    ; skipping the roll and the map/badge/masterball gates below. Removed
    ; 2026-09-02: the witch now rolls normally in every build,
    ; Debug 2 included. Challenge 11 is reachable through the ordinary roll
    ; (.notLegendaryGate below), gated exactly as it always was.
.rollChallenge
    ld c, NUM_WITCH_CHALLENGES
    call Rangerandom          ; a = 0..NUM_WITCH_CHALLENGES-1
    inc a
    ; Gate Gambler's Paradise to later rounds: its themed teams are fully
    ; evolved with high-level movesets, so reroll if the run is still early.
    cp CHALLENGE_GAMBLERS_PARADISE
    jr nz, .notEarlyGamblerGate
    ld b, a                   ; stash challenge id across both checks below
    call GetRunProgress
    cp GAMBLERS_PARADISE_MIN_BATTLES
    jr c, .rollChallenge      ; wBattleCount < threshold - reroll
    ; Never during the finale: accepting it calls PatchLobbyExitToGameCorner,
    ; which overwrites wRogueMap AND both lobby door warps with GAME_CORNER.
    ; In the pre-Victory-Road lobby that strands the run short of Victory Road.
    ld a, [wObtainedBadges]
    cp $FF
    jr z, .rollChallenge
    ld a, b                   ; restore the rolled challenge id
.notEarlyGamblerGate
    ; Gate Challenge 11 (Legendary Boss): IsLegendaryBossOfferable (badges
    ; >= 4, a door whose leader has a legendary, a masterball-class mon).
    ; Then set the fixed reward.
    cp CHALLENGE_LEGENDARY_BOSS
    jr nz, .notLegendaryGate
    call IsLegendaryBossOfferable ; same bank
    jp nc, .rollChallenge
.setLegendaryBoss
    ; All checks passed! Set fixed reward marker (0 = no random roll).
    ld a, CHALLENGE_LEGENDARY_BOSS
    ld [wWitchChallenge], a
    xor a
    ld [wWitchPrize], a
    ret
.notLegendaryGate
    ; Reward suppression and reduced reward rarity have no downside before
    ; a gym: gyms have no stage reward Pokemon or random item. Reroll all
    ; three reward challenges on gym visits.
    ;
    ; The finale is route-mode regardless of BIT_ROGUE_GYM_NEXT: Victory Road is
    ; a real stage WITH a reward menu, so those challenges are meaningful there,
    ; and the flag can be left set from an earlier cycle (VictoryRoad1F_Script
    ; sets it on entry). Skip the gym rerolls entirely once badges are full.
    ld b, a                   ; stash challenge id; ld a,b below preserves flags
    ld a, [wObtainedBadges]
    cp $FF
    ld a, b                   ; restore it (does not disturb Z from the cp)
    jr z, .gotChallenge
    ld hl, wRogueFlagsBitfield
    bit BIT_ROGUE_GYM_NEXT, [hl]
    jr z, .gotChallenge
    cp CHALLENGE_NO_REWARD_POKEMON
    jr z, .rollChallenge
    cp CHALLENGE_NO_RANDOM_ITEM
    jr z, .rollChallenge
    cp CHALLENGE_REDUCED_RARITY
    jr z, .rollChallenge
    cp CHALLENGE_GAMBLERS_PARADISE
    jr z, .rollChallenge   ; Game Corner replaces a route, not a gym
.gotChallenge
    ; A challenge the run already has (Dorm PC run challenges) would pay a
    ; prize for no new downside: roll again. Never loops: several ids have no
    ; run counterpart (custom_functions/run_challenges.asm).
    ld d, a
    farcall WitchChallengeIsRunActive ; keeps d and the carry
    ld a, d
    jp c, .rollChallenge
    ld [wWitchChallenge], a   ; a = 1-based challenge id
    ; In "Witch Zone Effects" ($3A). farcall clobbers a/b/c/hl; none is live
    ; here (d/e are loaded just below).
    farcall WitchPrepChallengeParams ; the X her challenge text quotes
    ; No dupes: a prize already earned this run is never offered again, so the
    ; player never takes on a challenge for no new benefit. The loop always ends:
    ; with all ten earned, .showWitch and the Challenge 11 priority check above
    ; either hide the witch or take .setLegendaryBoss, whose reward is a mon rather
    ; than a prize (id 0), so this roll is reached only with one left unearned.
    ; d survives Rangerandom (it pushes bc; Random preserves hl/de/bc).
.rollPrize
    ld c, NUM_WITCH_PRIZES
    call Rangerandom          ; a = 0..NUM_WITCH_PRIZES-1
    inc a
    ld d, a                   ; stash the rolled prize id across the helper
    call WitchPrizeEarnedMask
    jr nc, .prizeOk           ; unreachable for a valid roll, but fail safe
    and [hl]
    jr nz, .rollPrize         ; already earned this run - roll again
.prizeOk
    ld a, d
    ld [wWitchPrize], a       ; 1-based prize id - independent of the challenge roll
    ret
; Elite Four next: take the witch off the board for the rest of the run. The
; object must be explicitly hidden - the toggle state resets on every warp, and
; the .showWitch path above would otherwise leave her standing there with a
; zeroed challenge.
.hideWitch
    ld a, TOGGLE_PC_WITCH
    ld [wToggleableObjectIndex], a
    predef HideObject
    ; fall through
.noWitch
    xor a
    ld [wWitchChallenge], a
    ld [wWitchPrize], a
    ret

; The previous bargain's settlement, at the start of every lobby visit and, by
; farcall, when an Endless continuation leaves the Hall of Fame for a route
; without passing through the lobby (custom_functions/endless.asm). Grants the
; prize on offer if the challenge was accepted and survived, then ends the offer.
; Returns e = the prize id just granted, 0 if none (Challenge 11's mon reward
; has no prize id, so it reads 0 here). Clobbers a/b/hl.
WitchSettlePendingPrize::
    ; Challenge 11's fielded legendary belongs to the gym just left. A new
    ; lobby visit ends that trade window. Cleared here, not in the lobby
    ; script, because "Maps 2" has no room; this runs once per lobby entry.
    xor a
    ld [wLegendaryBossSpecies], a
    ld e, a                   ; nothing granted yet
    ; --- Permanent prize grant (prizes 7-10) ---
    ; Arriving in the lobby with BIT_WITCH_ACCEPTED STILL SET is the success
    ; test, and it needs no separate detection: the player accepted a challenge
    ; on the previous visit and has walked back in alive. Blacking out warps to
    ; SILPH_CO_DORM (never here) and RogueOnBlackout clears the flag along with
    ; the whole ROGUE_RUN_EVENTS block, so a failed zone can never reach this.
    ; MUST run before the res below, which is what ends the previous offer.
    ld a, [wRogueFlagsBitfield]
    bit BIT_WITCH_ACCEPTED, a
    jr z, .noPrizeToGrant
    ld a, [wWitchPrize]
    call WitchPrizeEarnedMask ; -> a = mask, hl = the byte, carry set if valid
    jr nc, .noPrizeToGrant    ; 0 / out of range: nothing on offer to grant
    or [hl]
    ld [hl], a
    ld a, [wWitchPrize]
    ld e, a                   ; granted: the lobby announces it
    cp PRIZE_SPECIAL_BOOST
    jr nz, .noPrizeToGrant
    ld hl, wEarnedStatBoosts
    set BIT_STAT_BOOST_SPECIAL, [hl]
.noPrizeToGrant
    ld hl, wRogueFlagsBitfield
    res BIT_WITCH_ACCEPTED, [hl]
    ret

; ============================================================
; WitchPrizeEarnedMask
; Maps a prize id to its bit in wWitchPrizesEarned, for the two places that
; care: the grant at the top of PCWitchSetup and the no-dupe reroll below.
;
; ALL prizes are permanent now (earned once per run, wiped on blackout), so
; every id 1..NUM_WITCH_PRIZES has a bit: bit (id - 1) of the 16-bit
; wWitchPrizesEarned, i.e. prizes 1-8 in the low byte and 9-10 in the high byte.
;
; INPUT:  a = prize id (any value; 0 and out-of-range are rejected)
; OUTPUT: carry SET   -> a = bit mask, hl = the wWitchPrizesEarned byte holding it
;         carry CLEAR -> not a valid prize id; a and hl are meaningless
; CLOBBERS: a, b, hl
; ============================================================
WitchPrizeEarnedMask:
    and a
    jr z, .invalid              ; 0 = "no prize this visit"
    cp NUM_WITCH_PRIZES + 1
    jr nc, .invalid
    dec a                       ; 0-based bit index, 0..NUM_WITCH_PRIZES-1
    ld hl, wWitchPrizesEarned
    cp 8
    jr c, .gotByte
    sub 8
    inc hl                      ; high byte holds bits 8+ (prizes 9 and 10)
.gotByte
    ld b, a                     ; b = bit position within that byte
    ld a, 1
    inc b
.shift
    dec b
    jr z, .done
    add a
    jr .shift
.done
    scf
    ret
.invalid
    and a                       ; clear carry
    ret
