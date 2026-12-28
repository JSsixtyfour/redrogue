SECTION "bank1", ROMX

INCLUDE "data/sprites/facings.asm"
INCLUDE "engine/events/black_out.asm"
INCLUDE "data/pokemon/mew.asm"
INCLUDE "engine/battle/safari_zone.asm"
INCLUDE "engine/movie/title.asm"
INCLUDE "engine/pokemon/load_mon_data.asm"
INCLUDE "data/items/prices.asm"
INCLUDE "data/items/names.asm"
; Shin Red import Phase 6: data/text/unused_names.asm moved to its own floating
; section below. "bank1" overflowed in the debug build when
; CheckSpriteAvailability gained its rounded-up tile test.
INCLUDE "engine/gfx/sprite_oam.asm"
INCLUDE "engine/gfx/oam_dma.asm"
INCLUDE "engine/link/print_waiting_text.asm"
INCLUDE "engine/overworld/sprite_collisions.asm"
INCLUDE "engine/debug/debug_menu.asm"
INCLUDE "engine/overworld/movement.asm"
INCLUDE "engine/overworld/object_visibility.asm"
INCLUDE "engine/link/cable_club.asm"
INCLUDE "engine/menus/main_menu.asm"
INCLUDE "engine/movie/oak_speech/oak_speech.asm"
INCLUDE "engine/overworld/special_warps.asm"
INCLUDE "engine/debug/debug_party.asm"
INCLUDE "engine/menus/naming_screen.asm"
INCLUDE "engine/movie/oak_speech/oak_speech2.asm"
INCLUDE "engine/menus/swap_items.asm"
INCLUDE "engine/events/pokemart.asm"
INCLUDE "engine/pokemon/learn_move.asm"
INCLUDE "engine/events/pokecenter.asm"
INCLUDE "engine/events/set_blackout_map.asm"
INCLUDE "engine/menus/display_text_id_init.asm"
INCLUDE "engine/menus/draw_start_menu.asm"
INCLUDE "engine/link/cable_club_npc.asm"
INCLUDE "engine/menus/text_box.asm"
INCLUDE "engine/events/display_pokedex.asm"

INCLUDE "engine/menus/softboiled.asm"


; Relocated intact from the nearly-full fixed bank1 section. Its only entry is
; the existing HOME far-jump wrapper, and its calls target HOME or a predef.
; Floating: pinned to $2F it left the floating ProceduralFacilityGen 12 B short
; there, which pushed the generator into bank $40 and doubled the ROM.
SECTION "Subtract Paid Money", ROMX
INCLUDE "engine/items/subtract_paid_money.asm"


; Fixed-Pikachu, two-map donor-faithful follower test slice. All public entry
; points are banked; keep the movement lifecycle together in the roomy rogue
; bank while the native Yellow dispatch seam stays in bank1.
INCLUDE "engine/overworld/follower_yellow_test.asm"


; Declares its own floating SECTION (see the file header). Kept out of "bank1",
; which has almost no slack: this is the whole body of both option pages, and
; bank1 keeps only a farjp stub (DisplayOptionMenu in main_menu.asm).
INCLUDE "engine/menus/options_menu.asm"

INCLUDE "engine/menus/new_game_consent.asm"

; Declares its own floating SECTION (see the file header). Reached only by
; callfar (from engine/battle/core.asm and engine/battle/experience.asm), so
; it doesn't need to live in any particular bank.
INCLUDE "engine/battle/exp_bar.asm"

INCLUDE "audio/move_swap.asm"

; Declares its own floating SECTION (see the file header). Reached only by
; farcall (from scripts/Daycare.asm and scripts/IndigoPlateauLobby.asm), so it
; doesn't need to live in any particular bank.
INCLUDE "engine/events/daycare_upgrade.asm"

; Declares its own floating SECTION (see the file header). Kept out of
; "Battle Core", which had no room left; reached by farcall from
; engine/battle/effects.asm.
INCLUDE "custom_functions/apply_self_stat_penalty.asm"
INCLUDE "custom_functions/apply_single_badge_boost.asm"
INCLUDE "engine/battle/ai/ai_core.asm"

; Pinned to bank $2C (see the file header). Switching is decided once per
; TURN, not once per move, so unlike every AILayer* routine it is not forced
; into bank $0E by the scoring-loop dispatch.
INCLUDE "engine/battle/ai/ai_switching.asm"
INCLUDE "engine/battle/ai/ai_postko.asm"

; Pinned to bank $3C: the enemy plans its turn before the battle menu.
INCLUDE "engine/battle/ai/ai_turn_plan.asm"

; Also pinned to bank $2C, and a separate section from the switching engine so
; either can be relocated without dragging the other. The plan system's bank
; $0E half is INCLUDEd into trainer_ai.asm as engine/battle/ai/ai_plan.asm.
INCLUDE "engine/battle/ai/ai_plans.asm"

; Pinned to bank $2A (from $2C, 2026-11-12). Enemy trainer DV/stat-exp rolling (AI Overhaul
; Phase 6) - moved out of engine/pokemon/add_mon.asm (bank $03, only 38
; bytes free) into its own section here; add_mon.asm keeps only the minimal
; call sites.
INCLUDE "engine/battle/ai/ai_roster.asm"

; Also pinned to bank $2C. AI Overhaul Phase 7 (fair play): records which
; player moves have been revealed. Its hook site, engine/battle/core.asm's
; PlayerCanExecuteMove, is in Battle Core (bank $0F, CLOSED per ROM_BIBLE.md),
; so only an 8-byte farcall lives there; the real logic lives here instead.
INCLUDE "engine/battle/ai/ai_fairplay.asm"

; FIGHT 2 is debug-only and too large for the nearly-full fixed bank1 section.
; Its only bank1 callers use farcall, so keep it in a floating section.
INCLUDE "engine/debug/debug_fight2.asm"

; The Debug 2 configuration screen. Declares its own floating _DEBUG-gated
; SECTION, reached only by farcall from PrepareNewGameDebug in bank1, and it
; calls into the option-page engine ("Options Menu") by plain label - both are
; floating ROMX sections, so that edge is a farcall too. Kept out of bank1 for
; the usual reason: bank1 has no slack.
INCLUDE "engine/debug/debug2_config.asm"
; Debug item screen, opened with SELECT from the option screens. Its own
; _DEBUG-gated section, pinned to $44 in the file; farcall-only.
INCLUDE "engine/debug/debug_item_menu.asm"
INCLUDE "engine/debug/debug_ball_colors.asm"

; The debug build's crash screen, entered from the $38 vector (home/header.asm).
; Its own SECTION, pinned to $3A beside "Build ID" (layout.link); empty in
; release.
INCLUDE "engine/debug/crash_screen.asm"

; RemovePokemon's HOME stub already uses jpfar, and the implementation only
; accesses RAM and its own local labels. Keep this infrequent routine out of
; bank $01 so per-frame 60 FPS sprite timing can remain in its native bank.
SECTION "Remove Pokemon", ROMX, BANK[$12]
INCLUDE "engine/pokemon/remove_mon.asm"


; Shin Red import Phase 6: moved out of the fixed "bank1" section, which
; overflowed by $27 bytes in the debug build once CheckSpriteAvailability gained
; its rounded-up tile test. This is leftover Japanese badge/ranking name data
; from vanilla with ZERO references anywhere in the tree, so it is entirely
; bank-independent. Relocated rather than deleted so nothing is lost.
SECTION "Unused Names", ROMX
INCLUDE "data/text/unused_names.asm"

SECTION "Pick Up Item", ROMX
INCLUDE "engine/events/pick_up_item.asm"

; Shin Red import Phase 5: same relocation reasoning as "Drain HP Effect"
; below - "bank3" (item_effects.asm) had zero free bytes, and this routine's
; only entry point is the ItemUsePokeFlute stub left in item_effects.asm.
SECTION "Poke Flute Item Use", ROMX
INCLUDE "engine/items/item_effects_pokeflute.asm"

; Moved out of "bank1" (which overflowed when the Player PC gained its
; CARTRIDGE option) into its own floating section. Safe to relocate: its only
; entry point is `jpfar DrainHPEffect_` from effects.asm, and every symbol it
; references is either HOME (PrintText), a WRAM address, or one of its own
; text stubs that moves with it - no same-bank dependencies.
SECTION "Drain HP Effect", ROMX
INCLUDE "engine/battle/move_effects/drain_hp.asm"

SECTION "bank3", ROMX

INCLUDE "engine/joypad.asm"
INCLUDE "data/maps/songs.asm"
INCLUDE "data/maps/map_header_banks.asm"
INCLUDE "engine/overworld/clear_variables.asm"
INCLUDE "engine/overworld/player_state.asm"
INCLUDE "engine/events/poison.asm"
INCLUDE "engine/overworld/tilesets.asm"
INCLUDE "data/maps/toggleable_objects.asm"
INCLUDE "engine/overworld/field_move_messages.asm"
; engine/items/inventory.asm (vanilla list inventories) removed with the legacy bag, 2026-10-03
INCLUDE "engine/overworld/wild_mons.asm"
INCLUDE "engine/items/item_effects.asm"
INCLUDE "engine/overworld/update_map.asm"
INCLUDE "engine/overworld/cut.asm"
INCLUDE "engine/overworld/toggleable_objects.asm"
INCLUDE "engine/overworld/push_boulder.asm"
INCLUDE "engine/pokemon/add_mon.asm"
INCLUDE "engine/flag_action.asm"
INCLUDE "engine/events/heal_party.asm"
INCLUDE "engine/math/bcd.asm"
INCLUDE "engine/movie/oak_speech/init_player_data.asm"
INCLUDE "engine/overworld/pathfinding.asm"
INCLUDE "engine/gfx/hp_bar.asm"
INCLUDE "engine/events/hidden_events/bookshelves.asm"
INCLUDE "engine/events/hidden_events/indigo_plateau_statues.asm"
INCLUDE "engine/events/hidden_events/book_or_sculpture.asm"
INCLUDE "engine/events/hidden_events/elevator.asm"
INCLUDE "engine/events/hidden_events/town_map.asm"
INCLUDE "engine/events/hidden_events/pokemon_stuff.asm"


; Relocated out of the pinned "bank3" section on 2026-09-11 (Phase 4c), which
; the leader-name drawing had taken down to 14 free bytes - the same "bank is
; effectively full" hazard ROM_BIBLE.md flags for Battle Core. Moving it gives
; that bank back the whole routine instead of spending its last scraps.
;
; Safe to relocate: DrawBadges is reached through the bank-aware predef table,
; and every symbol it touches is HOME (CopyData, FillMemory), WRAM, a farcall,
; or one of its own local labels. It does not reference the art it draws - the
; tile data is blitted into VRAM beforehand by RogueBlitCardBadges.
SECTION "Draw Badges", ROMX
INCLUDE "engine/menus/draw_badges.asm"


; Relocated from bank $03. GetQuantityOfItemInBag is dispatched through the
; bank-aware predef table; this file's remaining cross-bank dependencies use
; HOME helpers or farcall.
SECTION "Bag Item Quantity", ROMX

INCLUDE "engine/items/get_bag_item_quantity.asm"


SECTION "Font Graphics", ROMX

INCLUDE "gfx/font.asm"


; Yume's Pokedex stat bars are loaded into a temporary BG tile range through
; BANK(), so keep their 17-tile payload out of the nearly full font bank.
SECTION "Pokedex Stats Bar Graphics", ROMX

StatsBarGraphics: INCBIN "gfx/pokedex/stats_bar.2bpp"
StatsBarGraphicsEnd:


SECTION "Battle Engine 1", ROMX

INCLUDE "engine/overworld/is_player_just_outside_map.asm"
INCLUDE "engine/pokemon/status_screen.asm"
INCLUDE "engine/menus/party_menu.asm"
INCLUDE "gfx/player.asm"
; Shin Red import Phase 6: engine/overworld/turn_sprite.asm
; (UpdateSpriteFacingOffsetAndDelayMovement) is no longer assembled. Its only caller
; was DisplayTextID in home/text_script.asm, removed this phase per Pokemon Yellow and
; shinpokered. The file is left in the tree for reference.
;INCLUDE "engine/overworld/turn_sprite.asm"
INCLUDE "engine/menus/start_sub_menus.asm"
INCLUDE "engine/items/tms.asm"
INCLUDE "engine/battle/end_of_battle.asm"
INCLUDE "engine/battle/wild_encounters.asm"
INCLUDE "engine/battle/move_effects/recoil.asm"
INCLUDE "engine/battle/move_effects/conversion.asm"
INCLUDE "engine/battle/move_effects/haze.asm"
INCLUDE "engine/battle/get_trainer_name.asm"
INCLUDE "engine/math/random.asm"


SECTION "Battle Engine 2", ROMX

INCLUDE "engine/gfx/load_pokedex_tiles.asm"
INCLUDE "engine/overworld/map_sprites.asm"
INCLUDE "engine/overworld/emotion_bubbles.asm"
INCLUDE "engine/events/evolve_trade.asm"
INCLUDE "engine/battle/move_effects/substitute.asm"
INCLUDE "engine/menus/pc.asm"


SECTION "Player Appearance", ROMX

INCLUDE "data/player/appearance.asm"
INCLUDE "engine/movie/title_player.asm"


; New-game difficulty screen. Floating: entered only by farcall from OakSpeech,
; and it reaches ChoosePlayerCharacter by farjp, so any bank works.
SECTION "Difficulty Select", ROMX

INCLUDE "engine/menus/difficulty_select.asm"


SECTION "Play Time", ROMX

INCLUDE "engine/play_time.asm"


SECTION "Doors and Ledges", ROMX

INCLUDE "engine/overworld/auto_movement.asm"
INCLUDE "engine/overworld/doors.asm"
INCLUDE "engine/overworld/ledges.asm"


; Species Groups Phase 2 step 4: MonsterNames moved out of bank $07 to bank $30.
; At 101 new species the table reaches ~2,670 bytes and bank $07 had SIX bytes
; free. It is one contiguous fixed-stride table (GetMonName does
; `ld a, BANK(MonsterNames)` then a flat SkipFixedLengthTextEntries walk), so it
; cannot be split; it has to move whole. The two engine files that used to share
; this section stay in $07, unmoved, under their own name.
;
; The only two raw (non-BANK()) references to MonsterNames were both audited and
; are both dead: NamePointers[0] in home/names2.asm is never dereferenced
; (MONSTER_NAME branches to GetMonName before the table lookup), and the
; `ld de, MonsterNames` in InitList (engine/battle/misc.asm) was never stored -
; that routine only writes hl to wListPointer. It is now commented out (code
; sweep 2026-09-27), so InitList no longer references MonsterNames at all.
SECTION "Monster Names", ROMX

INCLUDE "data/pokemon/names.asm"


SECTION "Clear Save and Elevator", ROMX

INCLUDE "engine/movie/oak_speech/clear_save.asm"
INCLUDE "engine/events/elevator.asm"


SECTION "Hidden Events 1", ROMX

INCLUDE "engine/menus/oaks_pc.asm"
INCLUDE "engine/events/hidden_events/new_bike.asm"
INCLUDE "engine/events/hidden_events/oaks_lab_posters.asm"
INCLUDE "engine/events/hidden_events/safari_game.asm"
INCLUDE "engine/events/hidden_events/cinnabar_gym_quiz.asm"
INCLUDE "engine/events/hidden_events/magazines.asm"
INCLUDE "engine/events/hidden_events/bills_house_pc.asm"
INCLUDE "engine/events/hidden_events/oaks_lab_email.asm"


SECTION "Bill's PC", ROMX

INCLUDE "engine/pokemon/bills_pc.asm"


SECTION "Battle Engine 3", ROMX

INCLUDE "engine/battle/print_type.asm"
; save_trainer_name.asm moved out 2026-09-10 (gym-leader expansion, Phase 1) to
; SECTION "Trainer Class Names". It carries TrainerNamePointers,
; which is NUM_TRAINERS entries wide, and this bank had 10 bytes free - the 11
; new leader classes needed 22, overflowing bank $09 by 12.
INCLUDE "engine/battle/move_effects/focus_energy.asm"


; Gym-leader expansion, Phase 1. SaveTrainerName plus the TrainerNamePointers
; table and every name string it points at, moved here as one unit from
; "Battle Engine 3" (bank $09, which had 10 bytes free).
;
; Indivisible: SaveTrainerName does a plain in-bank read of TrainerNamePointers
; and then dereferences the bare `dw` it finds there into a name string in the
; same file, so the routine, the table and the strings must share a bank.
; Its only caller is `farcall SaveTrainerName` (home/trainers.asm), so the
; entry point is already bank-independent and no call site changed.
;
; Pinned to $29 in layout.link (it sat beside "Trainer Parties" in $39 until
; 2026-11-04, when the party builder needed that room).
SECTION "Trainer Class Names", ROMX

INCLUDE "engine/battle/save_trainer_name.asm"


SECTION "Battle Engine 4", ROMX

INCLUDE "engine/battle/move_effects/leech_seed.asm"


SECTION "Battle Engine 5", ROMX

INCLUDE "engine/battle/display_effectiveness.asm"
; Fixed-size trainer-card assets stay here. The roster-sized ones (the per-leader
; face/badge sheet) declare their own pinned section; see gfx/trainer_card_art.asm.
INCLUDE "gfx/trainer_card.asm"
INCLUDE "engine/items/tmhm.asm"
INCLUDE "engine/battle/scale_sprites.asm"
INCLUDE "engine/battle/move_effects/pay_day.asm"
INCLUDE "engine/slots/game_corner_slots2.asm"


; Declares its own inline-pinned SECTION "Trainer Card Art" in bank $3C.
INCLUDE "gfx/trainer_card_art.asm"


SECTION "Battle Engine 6", ROMX

INCLUDE "engine/battle/move_effects/mist.asm"
INCLUDE "engine/battle/move_effects/one_hit_ko.asm"


SECTION "Slot Machines", ROMX

INCLUDE "engine/movie/title2.asm"
INCLUDE "engine/battle/link_battle_versus_text.asm"
INCLUDE "engine/slots/slot_machine.asm"
INCLUDE "engine/events/pewter_guys.asm"
; engine/math/multiply_divide.asm was here: _Multiply/_Divide moved INLINE into
; home/math.asm (2026-09-24) to drop their bank-switch trampolines.
INCLUDE "engine/slots/game_corner_slots.asm"


; Species Groups Phase 2 step 4: BaseStats moved out of "Battle Engine 7" to
; bank $30. At 252 species the table alone is 7,056 bytes, which would take this
; section to ~17,156 - over a 16 KiB bank on its own. GetMonHeader and
; evos_moves.asm both reach it via `ld a, BANK(BaseStats)`, so it is
; bank-independent; and BASE_PIC_BANK (step 6) means each row can name pics in
; any other bank, which is what lets Mew's row sit here while its pics stay in
; bank $01.
SECTION "Base Stats", ROMX

INCLUDE "data/pokemon/base_stats.asm"


; Species Groups Phase 2R. Pinned to the SAME bank as BaseStats in layout.link,
; because GetMonHeader calls ApplyFormOverride with that bank already mapped -
; a plain in-bank call, no farcall, no register laundering, and ROM0 pays only
; the 3 bytes of the call itself. home/pokemon.asm asserts the two banks match.
SECTION "Species Forms", ROMX

INCLUDE "custom_functions/func_forms.asm"
INCLUDE "data/pokemon/forms.asm"


; Pokedex form collection core: registration, identity catalog, counts. Pinned
; beside "Species Forms" so GetEnemySpawnForm is a plain same-bank call.
SECTION "Dex Forms", ROMX

INCLUDE "custom_functions/dex_forms.asm"
INCLUDE "custom_functions/special_collection.asm"


; The Pokedex menu (species + forms, "split by kind") and the form data page,
; pinned to $27 in layout.link.
SECTION "Form Dex", ROMX

INCLUDE "custom_functions/form_dex.asm"

; Form Pokedex descriptions (declares its own sections, pinned to $21/$22).
INCLUDE "data/pokemon/dex_form_text.asm"


SECTION "Battle Engine 7", ROMX

INCLUDE "data/moves/moves.asm"
; Must stay in this section: it does a plain in-bank read of Moves, above,
; and carries a link-time ASSERT that enforces it.
INCLUDE "engine/battle/get_move_max_pp_far.asm"
INCLUDE "engine/battle/trainer_ai.asm"


; Floated out of "Battle Engine 7" (2026-11-13, AI review CP5's growth in $0E).
; Self-contained: its only entry is ScrollTrainerPicAfterBattle's jpfar (core.asm),
; and it calls only HOME routines and _LoadTrainerPic by callfar.
SECTION "Scroll Trainer Pic", ROMX

INCLUDE "engine/battle/scroll_draw_trainer_pic.asm"


; ============================================================================
; Gym-leader expansion, Phase 0b (2026-09-10). Evacuated from "Battle Engine 7"
; in bank $0E, which was down to 75 free bytes.
;
; These three files are ONE indivisible unit. ReadTrainer walks
; TrainerDataPointers and each team's data with plain `[hli]` reads and walks
; SpecialTrainerMoves the same way, so any split between them becomes a silent
; cross-bank read. The audit behind the move: no label in parties.asm is
; referenced from outside these files, ReadTrainer's only caller already used
; `callfar`.
;
; The one dependency that could NOT come along is the Moves table (bank $0E),
; read for a substituted move's max PP. That is now a farcall to
; GetMoveMaxPPFar, which lives beside Moves and carries a link-time ASSERT.
;
; Pinned to bank $39 in layout.link rather than floated: this section grows a
; lot in Phase 2 (party specs for 11 new leader classes), and per this repo's
; first-fit rule a large section must never be left to land wherever rgblink
; happens to find room.
; ============================================================================
SECTION "Trainer Parties", ROMX

INCLUDE "engine/battle/read_trainer_party.asm"

INCLUDE "data/trainers/special_moves.asm"
; YL-6B Joy/Jenny battles are archived as inactive future options.
; See reference/yellow_legacy/joy_jenny/options.asm before selecting a role,
; progression gate, rewards, rematch policy, or trainer-class allocation.
; INCLUDE "reference/yellow_legacy/joy_jenny/options.asm"

INCLUDE "data/trainers/parties.asm"

; Phase 2 party spec system. All four files MUST share this bank with
; RogueBuildParty, which walks every one of them with plain [hli] reads:
;   party_specs.asm  PartySpecPointers -> bare `dw` spec records, and the
;                    MovesetMixTable / field-width rows read alongside them
;   pools.asm        TrainerPoolTable  -> bare `dw` species runs
;   move_ranks.asm   MoveRankByID + MoveRankWeightTable, consulted once per
;                    candidate move per weighted pick - the hottest read in the
;                    whole party build, so a farcall per lookup is not an option
; A link-time ASSERT in rogue_build_party.asm fails the build if any of them
; drifts out of this bank.
INCLUDE "data/trainers/party_specs.asm"

INCLUDE "data/trainers/pools.asm"

INCLUDE "data/moves/move_ranks.asm"

INCLUDE "engine/battle/rogue_build_party.asm"

; The curated MSRC_SET corpus, generated by tools/gen_movesets.py. Unlike the
; four files above, this does NOT share RogueBuildParty's bank - at ~15 KB it
; cannot (bank $39/"Trainer Parties" has only ~10 KB free), so it declares its
; own three pinned sections (see data/trainers/movesets.asm's own SECTION
; lines) and is read through a farcall, not a plain [hli] walk.
;
; Included AFTER rogue_build_party.asm, not before: this file's own SECTION
; directives become the "currently open" section for whatever follows, and
; rogue_build_party.asm has no SECTION of its own - it inherits "Trainer
; Parties" from above. Including movesets.asm first silently swept
; RogueBuildParty into "Movesets Index Tail" instead, which is exactly the
; kind of section-inheritance mistake this file's own next SECTION
; ("Stat Penalty Functions") guards against for everything that follows here.
INCLUDE "data/trainers/movesets.asm"
; Declares its own SECTION (bank $35, beside LossOriginLabels).
INCLUDE "engine/battle/loss_origin.asm"

; Shin Red import Phase 5: UndoBurnParStats needs to be farcall-reachable from
; both "bank3" (item_effects.asm) and here (trainer_ai.asm's AICureStatus), so
; it gets its own floating section rather than living in either.
SECTION "Stat Penalty Functions", ROMX
INCLUDE "engine/battle/stat_penalty_functions.asm"

; Moved out of "Battle Engine 7" to make room for the Gambler AI in trainer_ai.
; All entry points (DrawAllPokeballs / DrawEnemyPokeballs /
; SetupPlayerAndEnemyPokeballs) are callfar'd and PokeballTileGraphics is
; referenced via BANK(), so this file is bank-independent.
SECTION "HUD Pokeball GFX", ROMX
INCLUDE "engine/battle/draw_hud_pokeball_gfx.asm"

; Moved out of "Battle Engine 7" to make room for the final-sequence Elite
; Four/Champion team data growth (data/trainers/parties.asm). Both external
; entry points (PrepareRelearnableMoveList / PrepareMoveTutorList) are
; already reached via an explicit `ld b, Bank(...) / call Bankswitch`, and
; EvolutionAfterBattle/TryEvolvingMon are only ever reached via `predef`, so
; this file is bank-independent.
SECTION "Evos Moves", ROMX
INCLUDE "engine/pokemon/evos_moves.asm"
; Walks the evolution lists with plain in-bank reads; ASSERTed in the file.
INCLUDE "engine/pokemon/mist_stone_chooser.asm"
; Must share this bank with EvosMovesPointerTable, which it walks with plain
; [hli] reads; a link-time ASSERT in the file enforces it.
INCLUDE "engine/pokemon/get_levelup_moves.asm"
INCLUDE "custom_functions/boss_attack.asm" ; plain-calls GetLevelUpMovesFar
; Per-form learnset overrides. Same bank rule as above and for the same reason:
; the entries hold bare `dw` record pointers, so table and records can never be
; split from each other or from EvosMovesPointerTable, which they fall back to.
INCLUDE "data/pokemon/form_evos_moves.asm"
; Pokedex page 3 (what a mon evolves into). Same bank rule: it walks the lists
; in place and calls the real evolution gate; ASSERTed in the file.
INCLUDE "custom_functions/dex_evo_page.asm"
INCLUDE "engine/battle/trainer_families.asm"

SECTION "Pokemon Data 1", ROMX    ; marcelnote - new, moved from Battle Engine 7

; data/pokemon/cries.asm retired: cries are crysaudio/red_rogue_cries.asm (PokemonCries), in audio.asm


SECTION "Battle Core", ROMX

INCLUDE "engine/battle/core.asm"
INCLUDE "engine/battle/effects.asm"

SECTION "Battle Move Info", ROMX

INCLUDE "engine/battle/move_info.asm"

SECTION "Battle Pic Helpers", ROMX

INCLUDE "engine/battle/battle_pic_helpers.asm"

SECTION "Status View Navigation", ROMX

INCLUDE "engine/pokemon/status_view.asm"

; ALIGN[8]: SpriteNybbleReverseTable is the first thing in it and is page-indexed.
SECTION "Sprite Plane Split", ROMX, ALIGN[8]

INCLUDE "engine/gfx/split_sprite_planes.asm"


SECTION "bank10", ROMX

INCLUDE "engine/menus/pokedex.asm"
INCLUDE "engine/movie/trade.asm"
INCLUDE "engine/movie/intro.asm"
INCLUDE "engine/movie/trade2.asm"


SECTION "Pokédex Rating", ROMX

INCLUDE "engine/events/pokedex_rating.asm"


SECTION "Hidden Events Core", ROMX

INCLUDE "engine/overworld/hidden_events.asm"


SECTION "Screen Effects", ROMX

INCLUDE "engine/gfx/screen_effects.asm"


SECTION "Predefs", ROMX

INCLUDE "engine/events/give_pokemon.asm"
INCLUDE "engine/predefs.asm"


SECTION "Paralyze Effect", ROMX

INCLUDE "engine/battle/move_effects/paralyze.asm"


SECTION "Battle Engine 8", ROMX

INCLUDE "engine/battle/init_battle_variables.asm"
INCLUDE "engine/battle/move_effects/heal.asm"                 ; marcelnote - moved from Battle Engine 7
INCLUDE "engine/battle/move_effects/transform.asm"            ; marcelnote - moved from Battle Engine 7
INCLUDE "engine/battle/move_effects/reflect_light_screen.asm" ; marcelnote - moved from Battle Engine 7
INCLUDE "engine/battle/shinred_turn_fixes.asm" ; predefs only, so placement is free


SECTION "Hidden Events 2", ROMX

INCLUDE "engine/events/rogue_reward_menu.asm"
INCLUDE "engine/events/bridge_gift_menu.asm"


; Split from "Hidden Events 2" so that section still fits beside "Battle Engine 7"
; in $0E: no other bank has room for it, and first-fit would open a new ROM bank.
; Keep this file whole. TMNotebook and ViridianSchoolNotebook are text predefs
; (raw dw, data/text_predef_pointers.asm), so they must share a bank with
; PrintNotebookText, which the hidden event table reaches by dba.
SECTION "School Notebooks", ROMX

INCLUDE "engine/events/hidden_events/school_notebooks.asm"


; The Dorm TV picture and its hidden event. Keep this file whole: DormTVText is
; a text predef (raw dw, data/text_predef_pointers.asm), so it must share a bank
; with DormTVHiddenEvent, which the hidden event table reaches by dba.
SECTION "Dorm TV", ROMX

INCLUDE "engine/events/dorm_tv.asm"


; Reached only by far calls and jumps and the dba in the hidden event table.
SECTION "Dorm Dolls", ROMX

INCLUDE "engine/events/dorm_dolls.asm"


; Split from "Hidden Events 2" for the same reason (2026-11-12, FOLLOWUPS #61's
; AI growth in $0E). Keep this file whole: CardKeySuccessText and CardKeyFailText
; are text predefs (raw dw) printed by PrintCardKeyText, which bookshelves.asm
; reaches by farjp.
SECTION "Card Key", ROMX

INCLUDE "engine/events/card_key.asm"


; Split from "Hidden Events 2" for the same reason (2026-11-13, AI review CP5's
; growth in $0E). Keep each file whole: the hidden event table reaches the Print*
; routines by dba, and each prints its own text predefs (raw dw) by tx_pre_jump.
SECTION "Dojo And HQ Signs", ROMX

INCLUDE "engine/events/hidden_events/fighting_dojo.asm"
INCLUDE "engine/events/hidden_events/indigo_plateau_hq.asm"


; Moved out of "Battle Engine 7" (2026-11-12) to make room for the AI setup gate
; in $0E. Bank-free: GetTrainerName_, LobbyPsychic and evos_moves.asm all set
; wPredefBank from BANK(TrainerNames) before GetName (home/names2.asm), which
; switches to that bank to read the list.
SECTION "Trainer Names", ROMX

INCLUDE "data/trainers/names.asm"


; Moved out of "Battle Engine 7" (2026-11-12) for the AI screen handler in $0E.
; Bank-free: its one reader, GetTrainerInformation (home/trainers2.asm), switches
; to BANK(TrainerPicAndMoneyPointers) before walking it.
SECTION "Trainer Pic Money", ROMX

INCLUDE "data/trainers/pic_pointers_money.asm"


; The AI setup gate's species table (2026-11-12). Bank-free: its one caller in
; $0E farcalls it, so it stays out of that full bank.
SECTION "AI Boom Species", ROMX

INCLUDE "engine/battle/ai/ai_boom_species.asm"


; AI review CP2 (2026-11-12): crit-certain estimates. Bank-free: its callers in
; $0E farcall it, so it stays out of that full bank.
SECTION "AI Crit", ROMX

INCLUDE "engine/battle/ai/ai_crit.asm"


; AI review CP3 (2026-11-12): the high-crit move a species learns by level-up.
; Bank-free: its caller in $0E farcalls it, so it stays out of that full bank.
; E1 learnset move guess: its own two floating sections (declared inside the file).
INCLUDE "engine/battle/ai/ai_guess_learnset.asm"

SECTION "AI Crit Species", ROMX

INCLUDE "engine/battle/ai/ai_crit_species.asm"


; AI_THREAT's paralysis test (2026-11-21). Bank-free: its caller in $0E farcalls
; it. Pinned in layout.link so it does not reshuffle the first-fit floaters.
SECTION "AI Paralysis Hit", ROMX

INCLUDE "engine/battle/ai/ai_para_hit.asm"


; TryKODefiance's revival (2026-11-24), out of the full Battle Core. Pinned in
; layout.link so it does not reshuffle the first-fit floaters.
SECTION "KO Defiance Revive", ROMX

INCLUDE "custom_functions/ko_defiance_revive.asm"


; The AI stalemate breaker's test (2026-11-24), out of bank $10, where debug had 3 B.
SECTION "AI Stalemate", ROMX

INCLUDE "engine/battle/ai/ai_stalemate.asm"


SECTION "Battle Engine 9", ROMX

INCLUDE "engine/battle/experience.asm"


SECTION "Diploma", ROMX

INCLUDE "engine/events/diploma.asm"


SECTION "Trainer Sight", ROMX

INCLUDE "engine/overworld/trainer_sight.asm"


SECTION "Battle Engine 10", ROMX

INCLUDE "engine/battle/common_text.asm"
INCLUDE "engine/pokemon/experience.asm"
INCLUDE "engine/events/oaks_aide.asm"


SECTION "Saffron Guards", ROMX

INCLUDE "engine/events/saffron_guards.asm"


SECTION "Item Descriptions", ROMX

INCLUDE "data/items/tmhm_names.asm"
INCLUDE "custom_functions/item_descriptions.asm"
INCLUDE "custom_functions/bag_sort.asm"


SECTION "Starter Dex", ROMX

INCLUDE "engine/events/starter_dex.asm"


SECTION "Hidden Events 3", ROMX

INCLUDE "engine/pokemon/set_types.asm"
INCLUDE "engine/events/hidden_events/reds_room.asm"
INCLUDE "engine/events/hidden_events/route_15_binoculars.asm"
INCLUDE "engine/events/hidden_events/museum_fossils.asm"
INCLUDE "engine/events/hidden_events/school_blackboard.asm"
INCLUDE "engine/events/hidden_events/vermilion_gym_trash.asm"


SECTION "Cinnabar Lab Fossils", ROMX

INCLUDE "engine/events/cinnabar_lab.asm"


SECTION "Hidden Events 4", ROMX

INCLUDE "engine/events/hidden_events/gym_statues.asm"
INCLUDE "engine/events/hidden_events/bench_guys.asm"
INCLUDE "engine/events/hidden_events/blues_room.asm"
INCLUDE "engine/events/hidden_events/pokecenter_pc.asm"


SECTION "Battle Engine 11", ROMX

INCLUDE "engine/battle/decrement_pp.asm"
INCLUDE "engine/battle/enemy_move_pp.asm"

INCLUDE "gfx/version.asm"


SECTION "bank1C", ROMX

INCLUDE "engine/movie/splash.asm"
INCLUDE "engine/movie/hall_of_fame.asm"
INCLUDE "engine/overworld/healing_machine.asm"
INCLUDE "engine/overworld/player_animations.asm"
INCLUDE "engine/battle/battle_transitions.asm"
INCLUDE "engine/items/town_map.asm"
INCLUDE "engine/gfx/mon_icons.asm"
INCLUDE "engine/gfx/palettes.asm"
INCLUDE "engine/menus/save.asm"


INCLUDE "gfx/party_mon_icons.asm"


SECTION "Animated Tiles", ROMX

INCLUDE "engine/gfx/animated_tiles.asm"


; Relocated from bank $1C. Both public entry points are dispatched through the
; bank-aware predef table; all internal code, data, and local pointer tables
; remain together in this section.
SECTION "In-Game Trades", ROMX

INCLUDE "engine/events/in_game_trades.asm"


SECTION "CGB Screen Attributes", ROMX
; Shin Red import Phase 3. Loader plus its ~3600 bytes of generated attribute
; tables, kept together in one bank: the loader reads the tables directly, and
; bank $1C (palettes.asm / SendSGBPackets) has nowhere near room for them. Called
; by farcall, so it does not care which bank the linker picks.

INCLUDE "engine/gfx/cgb_attributes.asm"
INCLUDE "custom_functions/func_gamma.asm"


; The enhanced attribute generator directly indexes these tables while running
; in the CGB helper bank. Keep its ROM reads local to that bank.
SECTION "Overworld CGB Tile Palettes", ROMX, BANK[$2C]
; Shin Red import Phase 3 (CGB color). The bank-$2C enhanced attribute engine
; directly reads these pointers and tables.

INCLUDE "data/gfx/overworld_tile_palettes.asm"


SECTION "Itemfinder 1", ROMX

INCLUDE "engine/movie/credits.asm"
INCLUDE "engine/pokemon/status_ailments.asm"
INCLUDE "engine/items/itemfinder.asm"


SECTION "Vending Machine", ROMX

INCLUDE "engine/events/vending_machine.asm"
INCLUDE "engine/pokemon/calc_stats.asm"


SECTION "Itemfinder 2", ROMX

INCLUDE "engine/menus/league_pc.asm"
INCLUDE "engine/events/hidden_items.asm"


SECTION "bank1E", ROMX

INCLUDE "engine/battle/animations.asm"
INCLUDE "engine/overworld/cut2.asm"
INCLUDE "engine/overworld/dust_smoke.asm"
INCLUDE "gfx/fishing.asm"
INCLUDE "data/moves/animations.asm"
INCLUDE "data/battle_anims/subanimations.asm"
INCLUDE "data/battle_anims/frame_blocks.asm"
INCLUDE "engine/movie/evolution.asm"
INCLUDE "engine/overworld/elevator.asm"
INCLUDE "engine/items/tm_prices.asm"

SECTION "Move Tutor Prices", ROMX

INCLUDE "engine/pokemon/tutor_prices.asm"

SECTION "Credit Exchange", ROMX

INCLUDE "engine/events/credit_mart.asm"


SECTION "Trainer Card Colors", ROMX
; Per-slot badge colours for the trainer card (CGB attributes and palettes 4-7,
; SGB ATTR_BLK). Its own floating section because "rogue" is nearly full; every
; entry point is reached by farcall.

INCLUDE "custom_functions/trainer_card_colors.asm"


SECTION "rogue", ROMX

INCLUDE "custom_functions/random_stage_selection.asm"
INCLUDE "custom_functions/trainer_card_slots.asm"
INCLUDE "custom_functions/miniboss.asm"
INCLUDE "custom_functions/wild_area_selection.asm"
; NOTE: custom_functions/stage_events.asm is NOT included here. It declares its
; own SECTION so the farcall-only half of the stage-event system can float into
; a bank with room - "rogue" overflowed when TM theft landed. See its header.
INCLUDE "custom_functions/bridge_selection.asm"
INCLUDE "custom_functions/bridge_effects.asm"
INCLUDE "custom_functions/bridge_selected_effects.asm"
INCLUDE "custom_functions/final_sequence.asm"
INCLUDE "custom_functions/tm_bag.asm"
INCLUDE "custom_functions/key_item_pocket.asm"
INCLUDE "custom_functions/credit_popup.asm"
INCLUDE "custom_functions/pocket_items.asm"
INCLUDE "custom_functions/dice_items.asm"
INCLUDE "custom_functions/witch_battle_effects.asm"
INCLUDE "custom_functions/witch_setup.asm"
INCLUDE "custom_functions/element_boy.asm"

INCLUDE "engine/pokemon/rarity.asm"
INCLUDE "engine/pokemon/random_pokemon_selection.asm"
INCLUDE "engine/rogue_pointers.asm"
INCLUDE "custom_functions/func_enc_gen.asm"
INCLUDE "custom_functions/legendary_boss_helpers.asm"
INCLUDE "custom_functions/func_ghost_variant.asm"
INCLUDE "custom_functions/func_fusion.asm"
INCLUDE "custom_functions/func_special_form.asm"
INCLUDE "custom_functions/func_shiny.asm"
; "rogue" ENDS HERE. procedural_cave_gen.asm and most files below open their own
; SECTION, so everything from here down floats to other banks: a plain call between
; a file above this line and one below it is a cross-bank bug waiting on layout.
INCLUDE "custom_functions/turn_rewind.asm"
INCLUDE "custom_functions/bridge_intimidate.asm"
INCLUDE "custom_functions/special_encounter_policy.asm"
INCLUDE "custom_functions/rival_starter_pick.asm"
INCLUDE "custom_functions/miniboss_stage.asm"
INCLUDE "custom_functions/miniboss_text.asm" ; same section
INCLUDE "custom_functions/outside_sprite_set.asm"
INCLUDE "custom_functions/follower_color.asm"
INCLUDE "custom_functions/map_mon_color.asm" ; same section
INCLUDE "custom_functions/trainer_prize.asm"
INCLUDE "custom_functions/protagonist_team.asm"
INCLUDE "custom_functions/final_ai_trainer.asm"
INCLUDE "custom_functions/party_gen_aces.asm"
INCLUDE "custom_functions/wild_area_budget.asm"
INCLUDE "custom_functions/procedural_cave_gen.asm"
INCLUDE "custom_functions/procedural_cemetery_gen.asm"
INCLUDE "custom_functions/procedural_forest_gen.asm"
; The Forest's generic route trainer (GENERIC_TRAINER_TRIAL_SPEC.md). After the
; generator, whose PF_* and wPF* constants it uses; pinned to $1A by its SECTION.
INCLUDE "custom_functions/forest_generic_trainer.asm"
INCLUDE "custom_functions/procedural_facility_gen.asm"
INCLUDE "custom_functions/procedural_overlap_fallbacks.asm"
INCLUDE "custom_functions/procedural_stage_hooks.asm"
INCLUDE "custom_functions/room_decor.asm"
INCLUDE "custom_functions/room_pc.asm"
INCLUDE "custom_functions/run_records.asm"
INCLUDE "custom_functions/run_challenges.asm"
INCLUDE "custom_functions/gym_statue_names.asm"
INCLUDE "custom_functions/room_vendor.asm"
INCLUDE "custom_functions/map_graphics_reload.asm"
INCLUDE "custom_functions/relocated_home.asm"
INCLUDE "engine/items/item_rarity.asm"
; Same section as the item tier tables and BufferAllEnhancedColorsGBC: it reads
; the one directly and is read directly by the other.
INCLUDE "custom_functions/ball_rarity.asm"
INCLUDE "engine/items/random_item_selection.asm"
INCLUDE "engine/items/random_item_selection_mart.asm"
INCLUDE "engine/events/reward_poke_balls.asm"
INCLUDE "gfx/trade.asm"  ; marcelnote - moved from Battle Engine 7, LoadTradingGFXAndMonNames uses BANK()
INCLUDE "engine/gfx/save_screen_area_to_buffer3.asm"
INCLUDE "custom_functions/func_enhancedcolor.asm"


SECTION "Bridge Extended Effects", ROMX

INCLUDE "custom_functions/bridge_effects_extended.asm"
; Must stay in this section: RestPrecheck plain-calls BridgePlayerRestIsBlocked.
INCLUDE "custom_functions/sleep_clause.asm"
; GetEnemyCatchRateByte plain-calls WildMonAddShiny.
INCLUDE "custom_functions/shiny_rolls.asm"

; Procedural stage events (Phase 7): the farcall-only half, in its own section
; so it can float. See custom_functions/stage_events.asm's header for why the
; theft itself had to stay behind in "rogue".
INCLUDE "custom_functions/stage_events.asm"

; Karate Master mini-boss reward menu. Opens its own floating section; must
; follow bridge_gift_menu.asm (it reuses BRIDGE_MON_FINALIZE_SPECIAL).
INCLUDE "custom_functions/karate_dojo.asm"

SECTION "Final Team Archive", ROMX

INCLUDE "custom_functions/final_team_archive.asm"

; Battle menu END/ITEM logic and the ghost-variant entrance fade. Reached only
; by farcall from Battle Core, which has no room for it. Pinned to $3A in
; layout.link (see the header of the file for the register contract).
SECTION "Battle Menu Extras", ROMX

INCLUDE "custom_functions/battle_menu_extras.asm"

SECTION "Player PC", ROMX

INCLUDE "engine/menus/players_pc.asm"

; Witch challenge overworld effects (challenge 9's per-step re-poison). Opens
; its own section, pinned to $3A in layout.link; farcall-only.
INCLUDE "custom_functions/witch_zone_effects.asm"

; Run-milestone credit awards. Opens its own section, pinned to $3A in
; layout.link (moved out of "rogue" 2026-10-13); farcall-only.
INCLUDE "custom_functions/credit_award.asm"

; Money Match (PROCEDURAL_SUBROOMS_PLAN Phase M). Opens its own section, pinned
; to $3A in layout.link; farcall-only.
INCLUDE "custom_functions/money_match.asm"
INCLUDE "custom_functions/facility_subroom.asm"
INCLUDE "custom_functions/cave_subroom.asm"
INCLUDE "custom_functions/cemetery_channeler.asm"
; The Cup Lass resident (CUP_LASS_PLAN.md). Opens its own section, pinned to $15
; in layout.link; farcall-only.
INCLUDE "custom_functions/cup_lass.asm"
; The Cemetery's two extra floors late in a run (PROCEDURAL_DEEP_FLOOR_PLAN.md,
; Cemetery SPEC). After the generator, whose CEMAP_* constants it uses;
; pinned to $28 by its SECTION; farcall-only.
INCLUDE "custom_functions/cemetery_deep_floor.asm"
; The Cemetery's resurrection NPC and the Ironman fallen log's writer
; (CEMETERY_RESURRECTION_NPC_SPEC.md). Pinned to $28 by its SECTION;
; farcall-only.
INCLUDE "custom_functions/cemetery_resurrector.asm"
; Which slot the Cemetery boss gives up for its ghost move. Pinned to $28 too.
INCLUDE "custom_functions/cemetery_ghost_slot.asm"

; Route boss after-battle decision (reward menu vs. normal line vs. mini-boss
; line). Reached only by farcall from the route scripts, whose map
; banks are too tight to hold it. Keep the decision code and its local text
; together in $22; expanded quotes exhausted $3C. All entry calls are farcall,
; and the only outgoing plain calls (Delay3/PrintText) are HOME routines.
SECTION "Rogue Boss After Battle", ROMX, BANK[$22]

INCLUDE "custom_functions/rogue_boss_after_battle.asm"

; Run reset, toggle step: re-shows the objects stage scripts hide (hide bits
; are not events, so the ZONE 1 event wipe cannot reach them). farcall only,
; from RogueResetRunState; pinned to $3C because "rogue" is nearly full.
SECTION "Rogue Run Toggle Clear", ROMX, BANK[$3C]

INCLUDE "custom_functions/run_toggle_clear.asm"

SECTION "Body Armor Moves", ROMX

INCLUDE "custom_functions/body_armor_moves.asm"

; RogueShowStageRewards: shows a stage's reward pokeballs / trade NPC on demand,
; for stages that hide them until a custom condition (SS Anne B1F). farcall
; only; pinned out of RogueRefresh's bank ($20), which is full. Moved from $3C
; to $42 when $3C ran out (the reward INFO page's column header).
SECTION "Rogue Show Stage Rewards", ROMX, BANK[$42]

INCLUDE "custom_functions/show_stage_rewards.asm"

; Indigo Plateau lobby NPC logic: the two daycare NPCs and the gym-foresight
; Psychic. The lobby map script's bank ($06) is effectively full, so its text
; pointers are text_asm stubs that farcall in here. Pinned to $3C for the same
; first-fit reason as the sections above.
SECTION "Lobby NPCs", ROMX, BANK[$3C]

INCLUDE "engine/events/lobby_daycare.asm"
INCLUDE "engine/events/lobby_psychic.asm"

; Ironman mode: releases fainted party mons after battle / poison, and keeps
; them from evolving on the way out. farcall only; pinned to $3C (7 KB free)
; for the same first-fit reason as the sections above.
SECTION "Ironman", ROMX, BANK[$3C]

INCLUDE "custom_functions/ironman.asm"

; Reward offer DVs + INFO screen. Pinned to $3C beside Ironman (whose new-game
; SRAM init calls RogueOfferDVsClear directly), same first-fit reason.
SECTION "Reward Offer Info", ROMX, BANK[$3C]

INCLUDE "custom_functions/reward_offer_info.asm"

; Dedicated rental lifecycle leaves. No plain calls/data edges from other
; sections; keep the core out of the nearly full rogue and lobby banks.
SECTION "Rental Core", ROMX, BANK[$31]
INCLUDE "custom_functions/rental_core.asm"

; Lobby exit-door heal reminder, rfarjp'd every frame from the lobby script
; (bank $06 has only a few bytes free). Pinned beside Rental Core for room.
SECTION "Lobby Heal Warning", ROMX, BANK[$31]
INCLUDE "custom_functions/lobby_heal_warning.asm"

SECTION "Loss Recovery", ROMX, BANK[$2A]
INCLUDE "custom_functions/loss_recovery.asm"

; The Thick Club CUBONE's front pic. Declares its own section, pinned to $43.
INCLUDE "custom_functions/thick_club_pic.asm"

; Endless mode continuation. Declares its own section, pinned to $3C (roomy) so
; first-fit does not reshuffle other banks; farcall-only. After "rogue" so gym_leader_pool_rows and the
; gym pool constants from random_stage_selection.asm are already defined.
INCLUDE "custom_functions/endless.asm"

; Door Dice's gym roll. Declares its own floating section; farcall-only.
INCLUDE "custom_functions/door_dice_gyms.asm"
