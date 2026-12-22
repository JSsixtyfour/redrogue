; wSlotMachineFlags (unused: every slot machine pull can win)
	const_def 6
	const BIT_SLOTS_CAN_WIN               ; 6
	const BIT_SLOTS_CAN_WIN_WITH_7_OR_BAR ; 7

; wMiscFlags
	const_def
	const BIT_SEEN_BY_TRAINER      ; 0
	const BIT_BOULDER_DUST         ; 1
	const BIT_TURNING              ; 2
	const BIT_USING_GENERIC_PC     ; 3
	const BIT_NO_SPRITE_UPDATES    ; 4
	const BIT_NO_MENU_BUTTON_SOUND ; 5
	const BIT_TRIED_PUSH_BOULDER   ; 6
	const BIT_PUSHED_BOULDER       ; 7

; wAutoTextBoxDrawingControl
DEF BIT_NO_AUTO_TEXT_BOX EQU 0

; wTextPredefFlag
DEF BIT_TEXT_PREDEF EQU 0

; wFontLoaded
DEF BIT_FONT_LOADED EQU 0
; Transient: set by InitOutsideMapSprites when the follower changed the fixed
; set's order, cleared by LoadMapSpriteTilePatterns before it returns.
DEF BIT_RELOAD_STANDING_FRAMES EQU 7

; wCurrentMapScriptFlags
	const_def 5
	const BIT_CUR_MAP_LOADED_1 ; 5
	const BIT_CUR_MAP_LOADED_2 ; 6
	const BIT_CUR_MAP_USED_ELEVATOR ; 7

; wOptions
DEF TEXT_DELAY_MASK EQU %111
	const_def 6
	const BIT_BATTLE_SHIFT     ; 6
	const BIT_BATTLE_ANIMATION ; 7

DEF TEXT_DELAY_INSTANT EQU %000 ; 0 (Shin Red import Phase 8; see extra_options.asm)
DEF TEXT_DELAY_FAST    EQU %001 ; 1
DEF TEXT_DELAY_MEDIUM  EQU %011 ; 3
DEF TEXT_DELAY_SLOW    EQU %101 ; 5

; wOptions2 bits 0-2: enemy level difficulty (LEVELS row, extra options menu)
DEF DIFFICULTY_MASK EQU %00000111
; bit 3: follower option. Clear = ON so existing/new saves keep the feature on.
DEF BIT_FOLLOWER_DISABLED EQU 3
	const_def
	const DIFFICULTY_NORMAL     ; 0 - must stay 0; InitOptions' xor a defaults here
	const DIFFICULTY_EASY       ; 1
	const DIFFICULTY_VERY_EASY  ; 2
	const DIFFICULTY_HARD       ; 3
	const DIFFICULTY_VERY_HARD  ; 4

; wOptions2 persistent CGB options. Colors and 60 FPS default on in InitOptions_.
DEF BIT_ENHANCED_COLORS EQU 6
DEF BIT_60_FPS         EQU 7

; wOptions3 (saved, extra option bits; see ram/wram.asm)
DEF BIT_IRONMAN EQU 0 ; fainted party mons are released (custom_functions/ironman.asm)
; Battle speed, bits 1-2: the value is how many times DelayFrames halves its
; count while hIsInBattle is set (home/delay.asm). 0 = 1X (what every save
; from before the option reads), 1 = 2X (the new-game default, InitOptions_),
; 2 = 4X.
DEF BATTLE_SPEED_MASK EQU %110
DEF BATTLE_SPEED_X2   EQU 1 << 1
DEF BATTLE_SPEED_X4   EQU 2 << 1
; EXP Share (the option that replaced the EXP_ALL key item, 2026-09-28): set =
; the whole party gains EXP from each KO (FaintEnemyPokemon, engine/battle/core.asm).
; New games start ON (InitOptions_); a save from before the option reads OFF.
DEF BIT_EXP_SHARE EQU 3
; REDUCED battle animations (after OFF in the B. ANIM. rotation), for motion
; sensitivity: includes OFF's disabled move animations, and skips screen and
; text-window shakes
; (PredefShakeScreen*, the slow WX shake, AnimationShakeEnemyHUD), as are the
; wavy screen, Double Team's wobble, the screen flashes (AnimationFlashScreen,
; AnimationFlashScreenLong) and the overworld poison flash
; (ApplyOutOfBattlePoisonDamage). The options row also sets BIT_BATTLE_ANIMATION.
; Consumers honor this bit alone too, for older REDUCED saves. A save from
; before this option reads zero, i.e. full animations.
DEF BIT_REDUCED_ANIM EQU 4
; ENH GAMMA (2026-10-09): set = Enhanced Colors runs every colour through
; GBCGamma's mix matrix + gamma-2 curve (custom_functions/func_gamma.asm), the
; ShinRed look meant for backlit screens. Clear = the authored colours go to the
; hardware raw, which a real GBC LCD already softens. Off by default, and every
; save from before the option reads off. Meaningless while Enhanced Colors is off.
DEF BIT_GBC_GAMMA EQU 5
; Field bag ordering: clear = TYPE, set = ALPHA.
DEF BIT_BAG_SORT_ALPHA EQU 6

; wLetterPrintingDelayFlags
	const_def
	const BIT_FAST_TEXT_DELAY ; 0
	const BIT_TEXT_DELAY      ; 1

; wCurMapTileset
DEF BIT_NO_PREVIOUS_MAP EQU 7

; wCurrentBoxNum
DEF BIT_HAS_CHANGED_BOXES EQU 7
DEF BOX_NUM_MASK EQU %01111111

; wObtainedBadges, wBeatGymFlags
	const_def
	const BIT_BOULDERBADGE ; 0
	const BIT_CASCADEBADGE ; 1
	const BIT_THUNDERBADGE ; 2
	const BIT_RAINBOWBADGE ; 3
	const BIT_SOULBADGE    ; 4
	const BIT_MARSHBADGE   ; 5
	const BIT_VOLCANOBADGE ; 6
	const BIT_EARTHBADGE   ; 7
DEF NUM_BADGES EQU const_value

; wStatusFlags1
	const_def
	const BIT_STRENGTH_ACTIVE           ; 0
	const BIT_SURF_ALLOWED              ; 1
	const_skip                          ; 2 ; unused
	const BIT_GOT_OLD_ROD               ; 3
	const BIT_GOT_GOOD_ROD              ; 4
	const BIT_GOT_SUPER_ROD             ; 5
	const BIT_GAVE_SAFFRON_GUARDS_DRINK ; 6
	const BIT_UNUSED_CARD_KEY           ; 7

; wStatusFlags2
	const_def
	const BIT_WILD_ENCOUNTER_COOLDOWN ; 0
	const BIT_NO_AUDIO_FADE_OUT       ; 1
	; Status screen party cycling (StatusScreenCycle, engine/pokemon/status_view.asm).
	; All three are transient: set and cleared within one visit to the screen.
	const BIT_STATUS_SCREEN_CYCLE     ; 2 - Up/Down may switch party mon
	const BIT_STATUS_SCREEN_CYCLED    ; 3 - a wait loop just switched hWhichPokemon
	const BIT_STATUS_SCREEN_PAGE2     ; 4 - reopen on page 2: page 1 draws unseen, no wait
	; Start-menu END RUN (RogueStartMenuEndRun) -> OverworldLoopLessDelay. Set and
	; consumed within one DisplayTextID dispatch. Not wOutOfBattleBlackout: that
	; byte IS wChosenMenuItem, so any NPC's NO answer read back as END RUN.
	const BIT_END_RUN_REQUESTED       ; 5
	; The cave's deep floor (custom_functions/cave_deep_floor.asm): ball 1's
	; toggle for the floor the player is NOT on. Saved, so it stays with the
	; save point a reset returns to. Floor 2 is entered with it clear (shown).
	const BIT_DEEP_OFF_BALL           ; 6
	; The same for ball 2, which a deep floor 2 may also keep (the shared core,
	; custom_functions/deep_floor_core.asm).
	const BIT_DEEP_OFF_BALL_2         ; 7

; wStatusFlags3
	const_def
	const BIT_INIT_TRADE_CENTER_FACING ; 0
	const_skip 2                       ; 1-2 ; unused
	const BIT_WARP_FROM_CUR_SCRIPT     ; 3
	const BIT_ON_DUNGEON_WARP          ; 4
	const BIT_NO_NPC_FACE_PLAYER       ; 5
	const BIT_TALKED_TO_TRAINER        ; 6
	const BIT_PRINT_END_BATTLE_TEXT    ; 7

; wStatusFlags4
	const_def
	const BIT_GOT_LAPRAS              ; 0
	; Set by the nurse's heal or by the lobby's exit-door heal warning, cleared on
	; each fresh lobby entry: the warning (LobbyHealWarning) fires at most once a
	; visit and never after a heal. Was vanilla's write-only BIT_UNKNOWN_4_1.
	const BIT_LOBBY_HEAL_HANDLED      ; 1
	const BIT_USED_POKECENTER         ; 2
	const BIT_GOT_STARTER             ; 3
	const BIT_NO_BATTLES              ; 4
	const BIT_BATTLE_OVER_OR_BLACKOUT ; 5
	const BIT_LINK_CONNECTED          ; 6
	const BIT_INIT_SCRIPTED_MOVEMENT  ; 7

; wStatusFlags5
	const_def
	const BIT_SCRIPTED_NPC_MOVEMENT   ; 0
	const BIT_UNKNOWN_5_1             ; 1
	const BIT_UNKNOWN_5_2             ; 2
	const_skip                        ; 3 ; unused
	const BIT_UNKNOWN_5_4             ; 4
	const BIT_DISABLE_JOYPAD          ; 5
	const BIT_NO_TEXT_DELAY           ; 6
	const BIT_SCRIPTED_MOVEMENT_STATE ; 7

; wStatusFlags6
	const_def
	const BIT_GAME_TIMER_COUNTING ; 0
	const BIT_DEBUG_MODE          ; 1
	const BIT_FLY_OR_DUNGEON_WARP ; 2
	const BIT_FLY_WARP            ; 3
	const BIT_DUNGEON_WARP        ; 4
	const BIT_ALWAYS_ON_BIKE      ; 5
	const BIT_ESCAPE_WARP         ; 6
	const BIT_DEBUG2_MODE         ; 7 - Debug 2 new game (Indigo lobby spawn, Porygon rival, battle-count prompt)

; wStatusFlags7
	const_def
	const BIT_TEST_BATTLE        ; 0
	const BIT_NO_MAP_MUSIC       ; 1
	const BIT_FORCED_WARP        ; 2
	const BIT_TRAINER_BATTLE     ; 3
	const BIT_USE_CUR_MAP_SCRIPT ; 4
	const_skip 1                 ; 5 ; unused
	const BIT_LEARN_MOVE_HIDES_SPRITES ; 6 - LearnMove hides map sprites behind its forget-move box (shinpokered's D733 bit 6)
	const BIT_USED_FLY           ; 7

; wElite4Flags
	const_def
	const BIT_UNUSED_BEAT_ELITE_4 ; 0
	const BIT_STARTED_ELITE_4     ; 1
	const_skip                     ; 2 - RETIRED. Was BIT_VICTORY_ROAD_CLEARED;
	                               ; moved to EVENT_VICTORY_ROAD_CLEARED in
	                               ; event_constants.asm so a blackout revokes the
	                               ; Victory Road clear. Kept as a skip rather than
	                               ; reclaimed: bits 0/1 keep their positions and
	                               ; nothing silently inherits bit 2's old meaning.
	; Set once the lobby move tutor's greeting has been shown; cleared on each
	; fresh lobby entry (PCPsychicSetup). Later talks that visit skip the greeting
	; and yes/no. The forest rest house tutor shares it.
	const BIT_MOVE_TUTOR_GREETED  ; 3
	; DISABLED 2026-11-30, bit 4 is free again. Would be set only while
	; rogue_pokemon_randomized_batch rolls a stage's offers, making the ownership
	; check (AllSpeciesCheckFar) also count the offers already rolled, so no two
	; offers (the trade included) share an evolution family.
	; const BIT_OFFER_ROLL_FAMILIES ; 4

; wMovementFlags
	const_def
	const BIT_STANDING_ON_DOOR ; 0
	const BIT_EXITING_DOOR     ; 1
	const BIT_STANDING_ON_WARP ; 2
	const BIT_RUNNING          ; 3 ; current step uses running speed/graphics
	const_skip 2               ; 4-5 ; unused
	const BIT_LEDGE_OR_FISHING ; 6
	const BIT_SPINNING         ; 7

; wRogueFlagsBitfield
	const_def
	const BIT_ROGUE_GYM_NEXT        ; 0 — set on route entry, cleared on badge receipt
	const BIT_ROGUE_FINAL_TRAINER   ; 1 — final trainer of tier (level/class bonus)
	const BIT_ROGUE_TRADE_ACTIVE    ; 2 — trade offer is live for this reward batch
	const BIT_WITCH_ACCEPTED        ; 3 — player accepted the active witch challenge
	const_skip 2                    ; 4-5 — mini-boss offered type (MINIBOSS_TYPE_MASK/SHIFT)
	const BIT_MINIBOSS_DOOR         ; 6 — which lobby door holds the mini-boss (0 = door 1, 1 = door 2)
	const BIT_MINIBOSS_ACTIVE       ; 7 — a mini-boss is active on the stage being entered

; wRogueFlagsBitfield2 bit 7. The rest of that byte is claimed - bits 0-1 are
; Credit Exchange slot pulls and bits 2-6 are the Shin Red hFlagsFFFA VRAM/DMA
; flags, despite what the stale "6 of its 8 bits are still free" note in
; ram/wram.asm used to say. Bit 7 is safe to hold a persistent gameplay flag:
; every writer of that byte was audited (2026-09-11) and all of them preserve
; the other bits - engine/gfx/palettes.asm uses single-bit set/res,
; custom_functions/func_gamma.asm round-trips the whole byte through push/pop af,
; and slot_machine.asm's `inc b` cannot carry out of bits 0-1.
;
; Set: the player is on the cave's deep floor (floor 2, the same map with its
; SRAM state exchanged, custom_functions/cave_deep_floor.asm). Inside
; wGameProgressFlags, so the run reset clears it; the cave's lobby preload
; clears it too. Was BIT_ROGUE_PREDICT_BADGES until 2026-10-09 (the trainer
; card reveal, now in wGymChoice), then unused and never set.
DEF BIT_ROGUE_DEEP_FLOOR EQU 7

; wGymChoice (ram/wram.asm): the gym-next lobby's two doors.
DEF GYM_CHOICE_DOOR1_MASK  EQU %00000111 ; door 1's badge slot (0-7)
DEF GYM_CHOICE_DOOR2_SHIFT EQU 3
DEF GYM_CHOICE_DOOR2_MASK  EQU %00111000 ; door 2's badge slot; == door 1's when one gym is left
DEF BIT_GYM_CHOICE_REVEALED EQU 6        ; the Psychic revealed the hidden door
DEF BIT_GYM_CHOICE_LATCHED  EQU 7        ; 0 = nothing latched (new game, or a badge was just won)

; wEndlessDepth (ram/wram.asm) saturates here rather than wrapping.
DEF ENDLESS_DEPTH_MAX EQU $ff

; wRogueFlagsBitfield bits 4-5 hold the offered mini-boss CODE (see MINIBOSS_* below):
; 0 = nothing offered, 1-3 = types 1-3, or types 4-5 as codes 1-2 when
; wMiniBossCount's BIT_MINIBOSS_OFFER_EXT is set. Nonzero always means "a
; mini-boss is offered", so presence tests need only this field. Anything that
; needs to know WHICH boss must go through MiniBossOfferedType
; (custom_functions/miniboss_stage.asm), never the raw code.
DEF MINIBOSS_TYPE_SHIFT EQU 4
DEF MINIBOSS_TYPE_MASK  EQU %00110000
DEF MINIBOSS_EXT_TYPE_BASE EQU 3 ; type = code + this when the extension bit is set

; wMiniBossCount (ram/wram.asm), packed since schema 28:
;   bits 0-1 = scheduled mini-bosses beaten this circuit, 0-2
;   bits 2-6 = which ones: bit (MINIBOSS_DEFEATED_SHIFT + type - 1)
;   bit 7    = offer extension, see above; part of the OFFER, cleared with it
DEF MINIBOSS_COUNT_MASK     EQU %00000011
DEF MINIBOSS_DEFEATED_SHIFT EQU 2
DEF MINIBOSS_DEFEATED_MASK  EQU %01111100
DEF BIT_MINIBOSS_OFFER_EXT  EQU 7

; wWitchChallenge values (1-NUM_WITCH_CHALLENGES; challenge and prize are
; rolled independently in PCWitchSetup, no fixed pairing)
DEF CHALLENGE_NO_REWARD_POKEMON     EQU 1  ; tier: low
DEF CHALLENGE_NO_RANDOM_ITEM        EQU 2  ; tier: low
DEF CHALLENGE_NO_MONEY              EQU 3  ; tier: low
DEF CHALLENGE_REDUCED_RARITY        EQU 4  ; tier: low
DEF CHALLENGE_INCREASED_LEVELS      EQU 5  ; tier: medium
DEF CHALLENGE_INCREASED_RARITY_FOES EQU 6  ; tier: medium
DEF CHALLENGE_PARTY_LIMIT           EQU 7  ; tier: medium
DEF CHALLENGE_SLOWED_POKEMON        EQU 8  ; tier: medium
DEF CHALLENGE_ALL_POISONED          EQU 9  ; tier: hard
DEF CHALLENGE_TURN_LIMIT            EQU 10 ; tier: hard
DEF CHALLENGE_LEGENDARY_BOSS        EQU 11 ; tier: hard
DEF CHALLENGE_RECOIL_ATTACKS        EQU 12 ; tier: hard
DEF CHALLENGE_GAMBLERS_PARADISE     EQU 13 ; tier: special
; 14/16/17 all ride the shared post-player-move seam in
; custom_functions/witch_battle_effects.asm (HandlePostPlayerMoveWitchEffects),
; alongside CHALLENGE_RECOIL_ATTACKS - they cost nothing in the Battle Core bank.
DEF CHALLENGE_SAME_MOVE_PENALTY     EQU 14 ; tier: medium - maxHP/8 for repeating a move
DEF CHALLENGE_NO_HEALING            EQU 15 ; tier: hard   - medicine refused OUTSIDE battle
DEF CHALLENGE_RECOIL_PHYSICAL       EQU 16 ; tier: medium - recoil on physical moves only
DEF CHALLENGE_RECOIL_SPECIAL        EQU 17 ; tier: medium - recoil on special moves only
DEF CHALLENGE_DOUBLE_PP             EQU 18 ; tier: medium - your moves burn 2 PP per use
DEF NUM_WITCH_CHALLENGES            EQU 18

; CHALLENGE_REDUCED_RARITY's luck penalty on the reward mon roll: subtracted
; from the stacked rarity bonus, any shortfall rolled as a reverse cascade.
; Equal to PRIZE_RARITY_POKEMON's +51 on purpose, so prize + challenge = base odds.
DEF CHALLENGE_REDUCED_RARITY_PENALTY EQU 51

; Run challenges: opt-in handicaps chosen at the Dorm PC between runs, active
; for the whole run (custom_functions/run_challenges.asm). One bit each in
; wRunChallenges, and the same bit in wChallengeBadges once a run is cleared
; with it on. Both bytes are SAVED, so a bit index is append-only and never
; reordered. Each effect site tests its bit with the run_challenge macro
; (macros/code.asm) alongside its witch test, so a run challenge and the witch's
; zone challenge of the same kind behave identically.
	const_def
	const RUN_CH_REDUCED_RARITY   ; 0  witch 4: reward mon rolls -51 luck
	const RUN_CH_RARER_FOES       ; 1  witch 6: trainer mons one class rarer
	const RUN_CH_HIGHER_LEVELS    ; 2  witch 5: trainer levels +~10%
	const RUN_CH_NO_RANDOM_ITEM   ; 3  witch 2: no stage random item
	const RUN_CH_SLOWED           ; 4  witch 8: your Speed halved
	const RUN_CH_DOUBLE_PP        ; 5  witch 18: your moves burn 2 PP
	const RUN_CH_SAME_MOVE        ; 6  witch 14: maxHP/8 for repeating a move
	const RUN_CH_TURN_LIMIT       ; 7  witch 10: HP drain past 6 + round turns
	const RUN_CH_NO_HEALING       ; 8  witch 15: no medicine outside battle
	const RUN_CH_RECOIL_PHYSICAL  ; 9  witch 16: 1/4 recoil on physical moves
	const RUN_CH_RECOIL_SPECIAL   ; 10 witch 17: 1/4 recoil on special moves
	const RUN_CH_LESS_MONEY       ; 11 run only: trainer prize money -25%
	const RUN_CH_PRICIER_ITEMS    ; 12 run only: money mart purchases +25%
	const RUN_CH_FULL_PARTIES     ; 13 run only: trainers never field one fewer
	const RUN_CH_FEWER_REWARDS    ; 14 run only: fewer reward Pokemon
	const RUN_CH_NO_GIFTS         ; 15 run only: no bridge gift rooms are rolled
	; 16 and up live in wRunChallengesExt (wRunChallenges is full), and their
	; badges are BIT_CHBADGE_* extras, since wChallengeBadges/Hi are full too.
	const RUN_CH_JOEY             ; 16 run only: RATTATA starters, Youngster look
	const RUN_CH_BLIND            ; 17 run only: reward offers are named ??????????
; wRivalStarterBallSpriteIndex packs the 1-based ball below the form nibble.
DEF RIVAL_BALL_MASK EQU $0f
DEF NUM_RUN_CHALLENGES EQU const_value ; offered in the Dorm PC list

; BLIND: an offer site ORs this bit into the form it publishes in
; wFormContextForm before GetMonName. GetFormNameSource strips it and, while
; RUN_CH_BLIND is on, names the offer ?????????? (custom_functions/func_forms.asm).
; Forms are 0-NUM_FORM_SLOTS, so the bit is free; the give path publishes the
; plain form, so the mon taken still bakes its real name.
DEF BLIND_OFFER_BIT EQU 7
DEF BLIND_OFFER EQU 1 << BLIND_OFFER_BIT
ASSERT const_value <= 24, "wRunChallenges + wRunChallengesExt hold 24 bits"
; RECORDS page 1 has 16 rows, one per wChallengeBadges/Hi bit. Challenges from
; 16 up show their badge on page 2 with the extras instead.
DEF NUM_RUN_CH_BADGE_ROWS EQU 16

; wChallengeBadges2 bits: badges with no Dorm PC toggle, plus combinations.
	const_def
	const BIT_CHBADGE_IRONMAN     ; 0 cleared with Ironman on all run
	const BIT_CHBADGE_SET_STYLE   ; 1 cleared with battle style SET all run
	const BIT_CHBADGE_THREE       ; 2 cleared with 3+ run challenges at once
	const BIT_CHBADGE_SIX         ; 3 cleared with 6+ run challenges at once
	const BIT_CHBADGE_ALL         ; 4 cleared with every run challenge on
	const BIT_CHBADGE_JOEY        ; 5 cleared with RUN_CH_JOEY on
	const BIT_CHBADGE_BLIND       ; 6 cleared with RUN_CH_BLIND on
DEF NUM_CHBADGE_EXTRA EQU const_value
ASSERT const_value <= 8

; FEWER REWARDS withholds the stage reward Pokemon on the 0-based rounds whose bit is
; set here (bit n = round n): %00100010 is rounds 2 and 6 by the player's count, the
; routes after gym 1 and gym 5. Round 1 is never withheld (starter + Reward Room + stage
; reward = 3 Pokemon at the first gym). Victory Road and Endless (round 8+) never are.
DEF FEWER_REWARDS_ROUND_MASK EQU %00100010

; Run turn limit: the same 6 + round the witch quotes (WitchComputeTurnLimit).
; wRunTurnsLeft counts DOWN from it, so the run needs one byte, not the witch's
; limit + count pair, which sits in a UNION the witch's other challenges share.

; Gambler's Paradise fields fully-evolved mons with high-level movesets
; (Fissure/Horn Drill/etc.). PCWitchSetup rerolls it if wBattleCount is below
; this, so it only appears once the run's levels/species make sense. round =
; wBattleCount/10; 40 = round 5 start, whose trainers roll levels 28-34
; (min 0x1C + range 6) - i.e. the ~level 30 bracket. Tune freely.
DEF GAMBLERS_PARADISE_MIN_BATTLES   EQU 4 * ROUND_BATTLES

; wWitchPrize values.
;
; EVERY prize is PERMANENT: earned once per run by surviving the challenge,
; persists for the rest of the run, wiped on blackout, and stacks with the
; others and with anything outside the witch system.
;
; The earned set lives in wWitchPrizesEarned (ram/wram.asm) as bit (id - 1).
; Effect hooks MUST test that bitfield, never wWitchPrize - that byte only says
; which prize is on OFFER this lobby visit, and it is re-rolled every visit.
; PCWitchSetup grants the bit on the next lobby entry if BIT_WITCH_ACCEPTED
; survived the zone, and re-rolls any prize already earned so none is offered
; twice in a run.
DEF PRIZE_RARITY_POKEMON EQU 1  ; a: +51 (20% of the 0-255 roll) to reward mon class
DEF PRIZE_RARITY_ITEM    EQU 2  ; b: +WITCH_ITEM_RARITY_BONUS to the item tier roll
DEF PRIZE_MONEY          EQU 3  ; c: +10% to wAmountMoneyWon
DEF PRIZE_EXP_BOOST      EQU 4  ; d: +10% EXP
DEF PRIZE_CRIT_BOOST     EQU 5  ; e: +25% to the player's crit threshold
DEF PRIZE_ACC_BOOST      EQU 6  ; f: +10 percentage points to move accuracy, capped at 255
DEF PRIZE_SPECIAL_BOOST  EQU 7  ; g: x1.125 Special (sets the SPECIAL bit in wEarnedStatBoosts)
DEF PRIZE_RESIST_SUPER   EQU 8  ; h: incoming super-effective damage x3/4
DEF PRIZE_MULTISTRIKE    EQU 9  ; i: your 2-5 hit moves always roll 4 or 5
DEF PRIZE_CHEAP_ITEMS    EQU 10 ; j: 10% off at the money marts
DEF NUM_WITCH_PRIZES     EQU 10
; High byte of wWitchPrizesEarned: first bit beyond the ten prize flags.
DEF BIT_WITCH_UBER_RECEIVED EQU 2

; wEarnedStatBoosts bits - which 1.125x stat boosts have been earned this run.
; BADGES NO LONGER GRANT THESE. Order must match wBattleMonAttack..Special:
; ApplyEarnedStatBoosts reads the byte once and shifts through bits 0-3.
	const_def
	const BIT_STAT_BOOST_ATTACK  ; 0
	const BIT_STAT_BOOST_DEFENSE ; 1
	const BIT_STAT_BOOST_SPEED   ; 2
	const BIT_STAT_BOOST_SPECIAL ; 3

; wBridgeGlobalEffects bits. These bonuses persist only for the current run.
; Keep the stat-reward entries synchronized with BridgeGrantGlobalEffect,
; which mirrors them into wEarnedStatBoosts for the established 1.125x path.
	const_def
	const BRIDGE_EFFECT_CRITICAL_DAMAGE  ; 0
	const BRIDGE_EFFECT_CUTE_BOOST       ; 1
	const BRIDGE_EFFECT_REWARD_RARITY    ; 2
	const BRIDGE_EFFECT_ATTACK_BOOST     ; 3
	const BRIDGE_EFFECT_STAB_DAMAGE      ; 4
	const BRIDGE_EFFECT_SUPER_EFFECTIVE  ; 5
	const BRIDGE_EFFECT_REPEAT           ; 6
	const BRIDGE_EFFECT_NO_RECOIL        ; 7
	const BRIDGE_EFFECT_SPEED_BOOST      ; 8
	const BRIDGE_EFFECT_STATUS_CHANCE    ; 9
	const BRIDGE_EFFECT_ACCURACY         ; 10
	const BRIDGE_EFFECT_DEFENSE_BOOST    ; 11
	const BRIDGE_EFFECT_HEALING          ; 12
	const BRIDGE_EFFECT_TOXIC_POISON     ; 13
	const BRIDGE_EFFECT_EVASION          ; 14
	const BRIDGE_EFFECT_DRAINING         ; 15
	const BRIDGE_EFFECT_MONEY            ; 16
DEF NUM_BRIDGE_GLOBAL_EFFECTS EQU const_value
DEF BRIDGE_GLOBAL_EFFECT_BYTES EQU (NUM_BRIDGE_GLOBAL_EFFECTS + 7) / 8
ASSERT NUM_BRIDGE_GLOBAL_EFFECTS == 17
ASSERT BRIDGE_GLOBAL_EFFECT_BYTES == 3


; ============================================================
; Mini-boss framework (see K:\...\Red Rogue Files\MINIBOSS_FRAMEWORK.md)
; ============================================================
; Mini-boss types. Saved, as the offered code and the defeated bits above, so
; append only.
DEF MINIBOSS_NONE     EQU 0
DEF MINIBOSS_RIVAL    EQU 1
DEF MINIBOSS_GIOVANNI EQU 2
DEF MINIBOSS_KARATE   EQU 3   ; own FightingDojo stage (not a RogueStageMapTable stage)
DEF MINIBOSS_RED      EQU 4   ; never offered to a player who looks like Red
DEF MINIBOSS_GREEN    EQU 5   ; never offered to a player who looks like Green
DEF NUM_MINIBOSS_TYPES EQU 5  ; number of *real* bosses (excludes NONE), = highest type id
ASSERT MINIBOSS_KARATE == MINIBOSS_EXT_TYPE_BASE, "types past the 2-bit field use the extension bit"
ASSERT NUM_MINIBOSS_TYPES - MINIBOSS_EXT_TYPE_BASE <= MINIBOSS_TYPE_MASK >> MINIBOSS_TYPE_SHIFT
ASSERT ((1 << NUM_MINIBOSS_TYPES) - 1) << MINIBOSS_DEFEATED_SHIFT == MINIBOSS_DEFEATED_MASK
ASSERT MINIBOSS_COUNT_MASK | MINIBOSS_DEFEATED_MASK | (1 << BIT_MINIBOSS_OFFER_EXT) == $ff
ASSERT MINIBOSS_COUNT_MASK + MINIBOSS_DEFEATED_MASK + (1 << BIT_MINIBOSS_OFFER_EXT) == $ff

; Highest type the lobby (and Debug 2) may offer. A type joins only when its
; whole encounter works: sign, sprite, team, text.
DEF MINIBOSS_MAX_ROLLABLE_TYPE EQU MINIBOSS_GREEN

; Registry set-number modes. The team itself is the round's party spec
; (party_specs.asm miniboss_records); the set number only moves the off-type
; slot, as a gym leader's variant does.
DEF TEAM_STARTER_BASED EQU 0  ; set 1 (Rival)
DEF TEAM_RANDOM_3_SET  EQU 1  ; set 1-3 at random (Giovanni, Karate)

; Chance tuning (out of 256). Base 25% ~= 64; +25% per non-mini-boss route.
DEF MINIBOSS_BASE_CHANCE EQU 64   ; ~25% at wRoutesSinceSpecial = 0
DEF MINIBOSS_STEP        EQU 64    ; +~25% per non-mini-boss route (guaranteed by the 4th)
DEF MINIBOSS_MIN_PER_RUN EQU 2    ; scheduled completion quota (one per half-run)
DEF MINIBOSS_FIRST_BATTLECOUNT EQU ROUND_BATTLES ; not eligible until wBattleCount >= this (skips route 1)
DEF MINIBOSS_TOTAL_ROUTES EQU 8   ; ~routes per run (one before each gym); used by the >=2 guarantee

; --- Wild Area door integration ---
; Rollable wild-area types.
DEF WILD_AREA_CAVE      EQU 0
DEF WILD_AREA_FOREST    EQU 1
DEF WILD_AREA_CEMETERY  EQU 2
DEF WILD_AREA_FACILITY  EQU 3
DEF NUM_WILD_AREA_TYPES EQU 4
DEF WILD_AREA_MIN_PER_RUN EQU 2          ; completed wild areas, one per half-run
; Not eligible until wBattleCount >= this (skips route 1), same as miniboss.
DEF WILD_AREA_FIRST_BATTLECOUNT EQU ROUND_BATTLES

; wWildAreaState bit layout:
;   bits 0-2 and 7 = "offered this cycle" mask (one bit per wild-area type)
;   bits 3-4 = completed wild-area count this run (0-2; legacy encoding holds 3)
; Facility uses bit 7 so existing saves retain the original count encoding.
DEF WILD_AREA_MASK        EQU %10000111
DEF WILD_AREA_COUNT_SHIFT EQU 3
DEF WILD_AREA_COUNT_MASK  EQU %00011000

; --- Procedural stage events (Phase 7, PROCEDURAL_WILD_AREA_PLAN.md) ---
; A wild area can carry one "stage event": an NPC pair or single NPC placed in
; front of the player at finalize time, which speaks once and then either robs
; the player and hides (villains) or hands over a favour (Joy/Jenny). The type
; is rolled by StageEventRoll (custom_functions/wild_area_selection.asm) right
; after the wild-area type is settled, so an event can only ever exist on a
; lobby visit that actually offers a wild area.
DEF STAGE_EVENT_NONE         EQU 0
DEF STAGE_EVENT_JESSIE_JAMES EQU 1  ; villain pair, steals a party mon
DEF STAGE_EVENT_PSYCHIC      EQU 2  ; villain, steals a party mon (rebuilt into its team)
DEF STAGE_EVENT_BURGLAR      EQU 3  ; villain, steals a bag item
DEF STAGE_EVENT_JOY          EQU 4  ; good NPC (7f)
DEF STAGE_EVENT_JENNY        EQU 5  ; good NPC (7f)
; Cynthia (2026-12-20, CYNTHIA_PLAN_2026-12-19.md): a good NPC who fights at
; mini-boss strength, only while the Kanto Time Warp group is active. Type 6 was
; STAGE_EVENT_BOTH_GOOD (Joy + Jenny together, retired 2026-09-17), then briefly
; the Money Match Gambler (2026-10-13), who moved to the wild areas' subrooms.
DEF STAGE_EVENT_CYNTHIA      EQU 6  ; good NPC; Time Warp runs only
DEF NUM_STAGE_EVENT_TYPES    EQU 6 ; fits STAGE_EVENT_TYPE_MASK's three bits: no save layout change

; Only types 1..STAGE_EVENT_MAX_ROLLABLE are rolled, the same escape hatch
; MINIBOSS_MAX_ROLLABLE_TYPE gives the mini-boss registry: a type can sit in
; every table without being reachable. All six are rolled, uniformly, except
; that StageEventRoll leaves Cynthia (the last) out unless Time Warp is active.
DEF STAGE_EVENT_MAX_ROLLABLE EQU 6
	ASSERT STAGE_EVENT_CYNTHIA == STAGE_EVENT_MAX_ROLLABLE

; wMoneyMatchState (ram/wram.asm): bit 7 = this battle is a Money Match, bit 6 =
; no bet (the Facility Super Nerd), bits 0-5 = player actions taken so far,
; saturating. Set by MoneyMatchHouseTalk on
; YES, counted by BattleTurnCommitted, paid by MoneyMatchApplyPayout, zeroed by
; EndOfBattle so it can never reach the next battle.
DEF BIT_MONEY_MATCH_ACTIVE    EQU 7
; Set together with ACTIVE by the Facility's Super Nerd (FacSuperNerdTalk): the
; same route-step-3 fight with the ordinary AI, but no bet, so the payout
; leaves the prize alone.
DEF BIT_MONEY_MATCH_NO_PAYOUT EQU 6
; wSafariZoneGateCurScript while a Super Nerd battle is pending, in the subroom
; or the Facility (FacSuperNerdSettle). The forest rest house uses 1 in the same
; byte; the Safari Zone is unreachable and the maps never run at once.
DEF SCRIPT_SUPER_NERD_AFTER_BATTLE EQU 2
; The forest rest house's resident (scripts/ProceduralForestRestHouse.asm).
DEF SCRIPT_PFRESTHOUSE_AFTER_MONEY_MATCH EQU 1
; The turn count lives below both flags and saturates at TURNS_MASK, so it can
; never set NO_PAYOUT (at 7 bits a 64-turn Gambler match lost its payout). The
; payout floor is reached by 15 turns past the free ones (at most 22), well
; under 63.
DEF MONEY_MATCH_TURNS_MASK    EQU %00111111
	ASSERT MONEY_MATCH_TURNS_MASK < 1 << BIT_MONEY_MATCH_NO_PAYOUT
; He fights as this route step of the current round (a typical route trainer:
; the "3rd trainer of the route"), whatever wBattleCount's own step is.
DEF MONEY_MATCH_STEP          EQU 3
	ASSERT MONEY_MATCH_STEP >= 1 && MONEY_MATCH_STEP < FINAL_ROUTE_STEP, \
		"Money Match must be an ordinary route step (no final-trainer bonus)"
; The Cup Lass (custom_functions/cup_lass.asm, CUP_LASS_PLAN.md) appears only in
; these rounds, as round indexes (gyms beaten): 2..5 = on the way to Gyms 3-6.
; Rounds 4 and 7 skip the route, so they have no wild area: her real rounds are
; 3, 5 and 6 (measured 2026-12-13, 0 wild-area entries in those rounds over 100
; played seeds). tools/gen_party_roster.py reads both for its band lint.
DEF CUP_LASS_FIRST_ROUND EQU 2
DEF CUP_LASS_LAST_ROUND  EQU 5
; Out of 256: the share of Super Nerd slots (his, or the PokeManiac's in his
; object) that she takes in those rounds. 51 = 20%, the PokeManiac's odds.
DEF CUP_LASS_ODDS        EQU 51
; Payout = 2 x prize x k/16, k = 16 minus each turn past the free ones (enemy
; party size + MONEY_MATCH_FREE_TURN_BUFFER), never below 1.
DEF MONEY_MATCH_FREE_TURN_BUFFER EQU 1
DEF MONEY_MATCH_DECAY_STEPS   EQU 16

; wStageEvent bit layout (ram/wram.asm). One byte holds the whole lifecycle.
;   bits 0-2 = type (STAGE_EVENT_*)
;   bits 3-4 = phase (STAGE_EVENT_PHASE_*)
;   bit 5    = the theft took an ITEM, not a mon (set by the party-size and
;              fusion-ineligibility fallbacks, so recovery knows what to give back)
;   bits 6-7 = free
DEF STAGE_EVENT_TYPE_MASK      EQU %00000111
DEF STAGE_EVENT_PHASE_MASK     EQU %00011000
DEF STAGE_EVENT_PHASE_SHIFT    EQU 3
DEF BIT_STAGE_EVENT_STOLE_ITEM EQU 5

DEF STAGE_EVENT_PHASE_WAITING EQU 0 ; standing in front of the player, not yet spoken to
DEF STAGE_EVENT_PHASE_HIDING  EQU 1 ; spoke, robbed the player, vanished to the hideout
DEF STAGE_EVENT_PHASE_SETTLED EQU 2 ; beaten / resolved, nothing left to do this visit
; Beaten, but the goods could NOT be handed back - party and box both full, or
; the bag pocket full. The theft record is still live and the villain is still
; standing at the hideout; talking to them retries the hand-over.
;
; WHY A FOURTH PHASE rather than re-checking the record. The auto-recovery
; block in each map script fires on every script tick while the phase is
; HIDING and a beat flag is set, so a failed hand-over that left the phase at
; HIDING would reprint its "no room" box forever. OWED stops that block dead
; while still being distinguishable from SETTLED, which is what the talk-time
; retry keys off. Phase is two bits (0-3), so this costs nothing.
DEF STAGE_EVENT_PHASE_OWED    EQU 3

; sStageEventHideoutX/Y sentinel: this cave produced no usable hideout, so the
; event does not manifest. Deliberately $ff, because that is what fresh SRAM and
; ClearAllSRAMBanks both leave behind - "never written" and "deliberately
; disarmed" then need exactly one check, not two.
DEF STAGE_EVENT_NO_HIDEOUT EQU $ff

; --- Phase 7d: what the villain took --------------------------------------
; sStolenKind, beside the record itself in SRAM, is the SINGLE source of truth
; for what was stolen. wStageEvent bit 5 was originally specified to carry
; "took an item rather than a mon"; it is deliberately NOT used for that, and
; is left reserved. Two copies of the same fact in two different memories is
; exactly the shape that drifts, and the copy that matters is the one that can
; disagree with the record's actual contents - so it lives with the record.
;
; It doubles as the record's validity tag: SRAM powers up $ff and
; ClearAllSRAMBanks fills $ff, neither of which equals STOLEN_MON or
; STOLEN_ITEM, so an unwritten record reads as "nothing to give back" without
; needing a separate magic byte.
DEF STOLEN_NOTHING EQU 0
DEF STOLEN_MON     EQU 1
DEF STOLEN_ITEM    EQU 2

; What StageEventGiveBack managed to do, so the map script can pick its text.
; NO_ROOM is a real outcome, not an error: the theft guarantees the party had
; at least 2 mons at the time, but the player can fill it inside the wild area
; before recovering, and a full party has nowhere to put the mon back.
;
; TO_BOX is the party-full case, which used to be NO_ROOM and used to lose the
; mon outright. It is a SUCCESS - the mon is in the current box - so it clears
; the record and settles the event exactly as MON does.
;
; NO_ROOM now means party AND box both full (or, for an item, the pocket full).
; It is the only result that does NOT settle the event: it leaves the phase at
; STAGE_EVENT_PHASE_OWED with the record intact, so talking to the villain
; again retries the hand-over.
DEF STAGE_GIVEBACK_NOTHING EQU 0  ; the villain never took anything
DEF STAGE_GIVEBACK_MON     EQU 1
DEF STAGE_GIVEBACK_ITEM    EQU 2
DEF STAGE_GIVEBACK_NO_ROOM EQU 3
DEF STAGE_GIVEBACK_TO_BOX  EQU 4
DEF NUM_STAGE_GIVEBACK_RESULTS EQU 5

; --- Bridge System (twice-per-run gift-room interludes) ---
; Bridges sit ON TOP of the door randomization: when one fires, BOTH lobby doors
; become two different bridge rooms; entering either gives a gift, then the room's
; exit routes straight to the pre-decided next route/gym (no lobby return / choice).
; They do NOT consume a route/gym/special slot. See custom_functions/bridge_selection.asm.
DEF BRIDGE_PER_RUN           EQU 2   ; target bridges per run (also the hard cap)
DEF BRIDGE_FIRST_BATTLECOUNT EQU ROUND_BATTLES ; not eligible until wBattleCount >= this (skips route 1)
DEF BRIDGE_CHANCE_RANGE      EQU 6   ; ~1-in-N per eligible visit before the guarantee kicks in
; wBridgeState bit layout: bits 0-5 = offered-this-run mask for room indices 8-13;
; bits 6-7 = saturating bridge count (0-3). (Rooms 0-7 live in wBridgeOfferedLo.)
DEF BRIDGE_HI_ROOM_MASK   EQU %00111111
DEF BRIDGE_COUNT_SHIFT    EQU 6
DEF BRIDGE_COUNT_MASK     EQU %11000000

; Reward-rarity bonuses while a mini-boss is active (wRogueFlagsBitfield bit 7).
; Stack ADDITIVELY on top of any witch-prize rarity bonus (both can be active
; at once) - same magnitude as the witch prize bump, so a mini-boss during a
; rarity-boosting witch challenge gives very high rarity.
DEF MINIBOSS_POKEMON_RARITY_BONUS EQU 51
DEF MINIBOSS_ITEM_RARITY_BONUS    EQU 51

; hFindPathFlags
	const_def
	const BIT_PATH_FOUND_Y ; 0
	const BIT_PATH_FOUND_X ; 1

; hNPCPlayerRelativePosFlags
	const_def
	const BIT_PLAYER_LOWER_Y ; 0
	const BIT_PLAYER_LOWER_X ; 1
    
    ; wBagPocketsFlags: bits 0-2 = pocket index (0-4), bits 3-4 = flags
	; Pocket indices:
	DEF POCKET_RECOVERY     EQU 0   ; potions/status/PP/drinks/revives/flute
	DEF POCKET_KEY_ITEMS    EQU 1   ; passive items (owned via sKeyItemsBitfield)
	DEF POCKET_TM_PACK      EQU 2   ; TMs/HMs (owned via sTMBitfield)
	DEF POCKET_STAT         EQU 3   ; vitamins, candy, stones
	DEF POCKET_VALUABLE     EQU 4   ; nuggets, pearls (sell-only)
	DEF NUM_POCKETS         EQU 5
	DEF POCKET_INDEX_MASK   EQU $07 ; bits 0-2 hold the pocket index
	; Legacy flag aliases kept for code that still checks specific bits 0-1
	DEF BIT_KEY_ITEMS_POCKET EQU 0  ; bit 0 set → pocket index has bit 0 set (= key items = 1)
	DEF BIT_TM_POCKET        EQU 1  ; bit 1 set → pocket index has bit 1 set (= TM = 2)
	; Higher flags (bits 3-4, moved up to make room for 3-bit pocket index)
	DEF BIT_PRINT_INFO_BOX   EQU 3  ; was bit 2; print pocket name info box
	DEF BIT_PC_WITHDRAWING   EQU 4  ; was bit 3; prevent pocket switching during PC withdraw
	; Reuses the same PrintBagInfoText cursor-move hook the TM pack's move-name
	; box uses, to draw the room PC's furniture/decoration descriptions.
	DEF BIT_ROOM_DESC_BOX    EQU 5  ; room PC option list open; see room_pc.asm
	; The battle menu's ITEM list (key items + POKE FLUTE) is open: no pocket
	; switching, and the info box describes the item. See battle_menu_extras.asm.
	DEF BIT_BATTLE_ITEM_LIST EQU 6
	; Items in each count pocket's table (custom_functions/pocket_items.asm
	; asserts these against the tables). NUM_STAT_ITEMS read 15 while the table
	; held 18, so PP UP / M.GENE / M.TOME were counted in wValuableItemCounts.
	DEF NUM_RECOVERY_ITEMS  EQU 21
	DEF NUM_STAT_ITEMS      EQU 18
	DEF NUM_VALUABLE_ITEMS  EQU 4
	; Count indices read directly by RogueResetRunState (credit_popup.asm) for the
	; starting items. Positions in RecoveryItemTable (pocket_items.asm); keep in
	; sync if that table is reordered.
	DEF RECOVERY_IDX_POTION    EQU 0
	DEF RECOVERY_IDX_FULL_HEAL EQU 10
	; Saved count bytes per pocket (wram.asm). Larger than the tables so a new
	; item can be appended to a table without moving the save layout; raising
	; a *_SLOTS value is a save-format change (SAVE_COMPATIBILITY_RUNBOOK.md).
	DEF RECOVERY_ITEM_SLOTS EQU 24
	DEF STAT_ITEM_SLOTS     EQU 24
	DEF VALUABLE_ITEM_SLOTS EQU 8
	DEF ITEM_COUNT_SLOTS    EQU RECOVERY_ITEM_SLOTS + STAT_ITEM_SLOTS + VALUABLE_ITEM_SLOTS
	ASSERT NUM_RECOVERY_ITEMS <= RECOVERY_ITEM_SLOTS
	ASSERT NUM_STAT_ITEMS <= STAT_ITEM_SLOTS
	ASSERT NUM_VALUABLE_ITEMS <= VALUABLE_ITEM_SLOTS

; sKeyItemsBitfield paired own+active bits (must remain stable once save data exists)
; Each item uses two consecutive bits: even = owned, odd = active (in bag).
DEF KEY_ITEM_BIT_LEFTOVERS_OWNED    EQU 0
DEF KEY_ITEM_BIT_LEFTOVERS_ACTIVE   EQU 1
DEF KEY_ITEM_BIT_PP_TONIC_OWNED     EQU 2
DEF KEY_ITEM_BIT_PP_TONIC_ACTIVE    EQU 3
DEF KEY_ITEM_BIT_KO_DEFIANCE_OWNED  EQU 4
DEF KEY_ITEM_BIT_KO_DEFIANCE_ACTIVE EQU 5
DEF KEY_ITEM_BIT_EXP_ALL_OWNED      EQU 6
DEF KEY_ITEM_BIT_EXP_ALL_ACTIVE     EQU 7
DEF KEY_ITEM_BIT_SHINY_CHARM_OWNED      EQU 8
DEF KEY_ITEM_BIT_SHINY_CHARM_ACTIVE     EQU 9
DEF KEY_ITEM_BIT_AMULET_COIN_OWNED      EQU 10
DEF KEY_ITEM_BIT_AMULET_COIN_ACTIVE     EQU 11
DEF KEY_ITEM_BIT_TURN_REWIND_OWNED      EQU 12
DEF KEY_ITEM_BIT_TURN_REWIND_ACTIVE     EQU 13
DEF KEY_ITEM_BIT_RARE_SCOPE_OWNED       EQU 14
DEF KEY_ITEM_BIT_RARE_SCOPE_ACTIVE      EQU 15
DEF KEY_ITEM_BIT_RARE_LENS_OWNED        EQU 16
DEF KEY_ITEM_BIT_RARE_LENS_ACTIVE       EQU 17
DEF KEY_ITEM_BIT_DV_BOOSTER_OWNED       EQU 18
DEF KEY_ITEM_BIT_DV_BOOSTER_ACTIVE      EQU 19
DEF KEY_ITEM_BIT_STAT_BOOSTER_OWNED     EQU 20
DEF KEY_ITEM_BIT_STAT_BOOSTER_ACTIVE    EQU 21
DEF KEY_ITEM_BIT_DOOR_DICE_OWNED        EQU 22
DEF KEY_ITEM_BIT_DOOR_DICE_ACTIVE       EQU 23
DEF KEY_ITEM_BIT_MON_DICE_OWNED         EQU 24
DEF KEY_ITEM_BIT_MON_DICE_ACTIVE        EQU 25
DEF KEY_ITEM_BIT_ITEM_DICE_OWNED        EQU 26
DEF KEY_ITEM_BIT_ITEM_DICE_ACTIVE       EQU 27
DEF KEY_ITEM_BIT_ELEMENT_BOY_OWNED    EQU 28
DEF KEY_ITEM_BIT_ELEMENT_BOY_ACTIVE   EQU 29
; All 15 items × 2 bits = 30 bits = 4 bytes (byte 0-3 of sKeyItemsBitfield).
; Active bit is always own_bit + 1 (by construction — callers may use inc c).
DEF KEY_ITEM_MAX_ACTIVE EQU 3   ; max items in bag at once

; Independent bits of the existing saved wOptionalEncounterState byte.
DEF BIT_OPTIONAL_OFFER_SHOWN EQU 0
DEF BIT_OPTIONAL_DEFEATED    EQU 1
DEF BIT_OPTIONAL_RESOLVED    EQU 2
; Bit 3 (outside the mask): a deep Facility's encounter stands on floor 2, not floor 1
; (mirrors FACILITY_DEEP_CTRL bit ENC_2 so OptionalEncounterIsCurrent needs no SRAM).
DEF BIT_OPTIONAL_ON_FLOOR_2  EQU 3
DEF OPTIONAL_ENCOUNTER_STATE_MASK EQU (1 << BIT_OPTIONAL_OFFER_SHOWN) | (1 << BIT_OPTIONAL_DEFEATED) | (1 << BIT_OPTIONAL_RESOLVED)
ASSERT OPTIONAL_ENCOUNTER_STATE_MASK == %111

; wOptionalEncounterPackage: 1 Pink; 2 cold+Mist; 3 cold+Haze; from here on the
; Facility's Psychic package, one id per support move (OptionalPsychicSupport).
DEF OPTIONAL_PACKAGE_PSYCHIC EQU 4
DEF NUM_OPTIONAL_PSYCHIC_PACKAGES EQU 6

; rLCDC
DEF LCDC_DEFAULT EQU LCDC_ON | LCDC_WIN_9C00 | LCDC_WIN_ON | LCDC_BLOCK21 | LCDC_BG_9800 | LCDC_OBJ_8 | LCDC_OBJ_ON | LCDC_BG_ON
