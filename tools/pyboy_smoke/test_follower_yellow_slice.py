"""Source gates for the contained Yellow-derived follower slice.

These checks prevent the rejected generalized draft and stationary publisher
from returning. Emulator acceptance is still required for choreography.
"""

from pathlib import Path
import re
import unittest


ROOT = Path(__file__).resolve().parents[2]


class YellowFollowerSliceTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.core = (ROOT / "engine/overworld/follower_yellow_test.asm").read_text()
        cls.main = (ROOT / "main.asm").read_text()
        cls.loader = (ROOT / "engine/overworld/map_sprites.asm").read_text()
        cls.outside_set = (ROOT / "custom_functions/outside_sprite_set.asm").read_text()
        cls.update = (ROOT / "engine/overworld/sprite_collisions.asm").read_text()
        cls.healing = (ROOT / "engine/overworld/healing_machine.asm").read_text()
        cls.overworld = (ROOT / "home/overworld.asm").read_text()
        cls.special_warps = (ROOT / "engine/overworld/special_warps.asm").read_text()
        cls.home = (ROOT / "home.asm").read_text()
        cls.predef_text = (ROOT / "data/text_predef_pointers.asm").read_text()
        cls.wram = (ROOT / "ram/wram.asm").read_text()
        cls.ram_constants = (ROOT / "constants/ram_constants.asm").read_text()
        cls.options_menu = (ROOT / "engine/menus/options_menu.asm").read_text()
        cls.pc = (ROOT / "engine/menus/pc.asm").read_text()

    def test_only_scoped_core_is_included(self):
        self.assertIn('INCLUDE "engine/overworld/follower_yellow_test.asm"', self.main)
        self.assertNotIn('INCLUDE "engine/overworld/follower.asm"', self.main)
        self.assertNotIn("follower_baseline.asm", self.main)

    def test_scope_enables_all_outdoors_and_ordinary_indoors(self):
        self.assertRegex(
            self.core,
            r"ldh a, \[hCurMap\]\s+cp FIRST_INDOOR_MAP\s+jr c, \.yes",
        )
        for enabled_procedural in (
            "PROCEDURAL_CAVE_1",
            "PROCEDURAL_FOREST",
            "PROCEDURAL_CEMETERY_1",
            "PROCEDURAL_CEMETERY_2",
            "PROCEDURAL_CEMETERY_3",
            "PROCEDURAL_CEMETERY_4",
            "PROCEDURAL_FACILITY",
        ):
            self.assertNotRegex(self.core, rf"db {enabled_procedural}\b")  # not ..._REST_HOUSE
        for excluded in (
            "TRADE_CENTER",
            "COLOSSEUM",
            "MINI_SAFFRON",
            "SILPH_CO_VR",
        ):
            self.assertIn(f"db {excluded}", self.core)
        for enabled_finale_map in (
            "LORELEIS_ROOM",
            "BRUNOS_ROOM",
            "AGATHAS_ROOM",
            "LANCES_ROOM",
            "CHAMPIONS_ROOM",
            "HALL_OF_FAME",
        ):
            self.assertNotIn(f"db {enabled_finale_map}", self.core)
        self.assertNotIn("db INDIGO_PLATEAU_LOBBY", self.core)
        self.assertIn("FollowerResolveActiveSpecies:", self.core)
        self.assertIn("FollowerResolveLeadPicture:", self.core)
        self.assertIn("farcall PCGetPokemonSpriteCategory", self.core)
        self.assertIn("ld hl, wPartySpecies", self.core)
        for forbidden in ("FollowerStartIdleAction",):
            self.assertNotIn(forbidden, self.core)

    def test_active_slot15_reserves_follower_base_two(self):
        self.assertRegex(
            self.loader,
            # Every indoor map reserves base 2, follower out or not, so NPC
            # bases never shift when a text-close reload spawns or drops it.
            r"(?ms)ld b, 1.*?cp FIRST_INDOOR_MAP\s+"
            r"jr c, \.findNextVRAMSlotLoop\s+(?:;[^\n]*\s+)*inc b",
        )
        # A text-close reload skips standing frames, except base 2's, whose
        # follower sheet can be new (first starter, lead swap, option on), and
        # except when an outdoor fixed set was reordered by a follower change.
        self.assertRegex(
            self.loader,
            r"(?s)jr nz, \.fontLoadedFirstLoad.*?\.fontLoadedFirstLoad\s+"
            r"(?:;[^\n]*\s+)*ldh a, \[hVRAMSlot\]\s+cp 2\s+"
            r"jr z, \.reloadStandingFrames\s+ld a, \[wFontLoaded\]\s+"
            r"bit BIT_RELOAD_STANDING_FRAMES, a\s+jr z, \.skipFirstLoad\s+"
            r"\.reloadStandingFrames.*?call CopyVideoData\s+\.skipFirstLoad",
        )
        self.assertRegex(
            self.loader,
            r"(?s)\.loadSpriteSet\s+ld a, \[wSpriteSet\]\s+push af.*?"
            r"pop af\s+ld hl, wSpriteSet\s+cp \[hl\]\s+jr z, \.sameSetOrder\s+"
            r"ld hl, wFontLoaded\s+set BIT_RELOAD_STANDING_FRAMES, \[hl\]",
        )
        # The flag is transient: cleared before LoadMapSpriteTilePatterns returns.
        self.assertRegex(
            self.loader,
            r"jr nz, \.zeroStoredPictureIDLoop\s+ld hl, wFontLoaded\s+"
            r"res BIT_RELOAD_STANDING_FRAMES, \[hl\]\s+ret",
        )

    def test_bills_pc_restores_swapped_follower_sheet_before_redraw(self):
        reload_main = self.pc.split("ReloadMainMenu:", 1)[1].split("LogOff:", 1)[0]
        self.assertRegex(
            reload_main,
            r"call ReloadMapData\s+(?:;[^\n]*\s+)*"
            r"farcall FollowerPrepareMap\s+call ReloadMapSpriteTilePatterns",
        )
        self.assertNotIn("call UpdateSprites", reload_main)

    def test_yellow_queue_sentinel_contract(self):
        self.assertIn("DEF FOLLOWER_COMMAND_EMPTY      EQU $ff", self.core)
        self.assertRegex(
            self.wram,
            r"wFollowerCommandBufferSize:: db\s+wFollowerCommandBuffer:: ds 16",
        )
        self.assertRegex(
            self.core,
            r"(?ms)FollowerDequeueCommand:.*?cp FOLLOWER_COMMAND_EMPTY.*?and a.*?jr z, \.empty",
        )

    def test_yellow_transition_spawn_states_are_explicit(self):
        self.assertRegex(
            self.wram,
            r"(?s)wFollowerCommandBuffer:: ds 16\s+.*?wFollowerSpawnState:: db\s+"
            r".*?wFollowerLedgeLatch:: db\s+.*?wOptionalEncounterSpecies:: db\s+"
            r"wOptionalEncounterPackage:: db[^\n]*\s+wOptionalEncounterLevel:: db\s+"
            r"wOptionalEncounterState:: db[^\n]*\s+wOptionalEncounterMap:: db\s+"
            r"wOptionalEncounterScript:: db\s+wOptionalEncounterBattle:: db[^\n]*\s+"
            r"ASSERT wOptionalEncounterBattle - wOptionalEncounterSpecies == 6\s+"
            # The generic trainers' flag byte (2026-11-20) takes one spare pad byte.
            # JOEY's run-challenge byte (schema 27) took the last one.
            r"(?:;[^\n]*\s+)*wWildGenericBeaten:: db\s+"
            r"(?:;[^\n]*\s+)*wRunChallengesExt:: db\s+wFollowerDataEnd::\s+"
            r"ASSERT wFollowerDataEnd - wFollowerDataStart == 28",
        )
        warp = self.overworld.split("WarpFound2::", 1)[1].split(
            "ContinueCheckWarpsNoCollisionLoop::", 1
        )[0]
        self.assertRegex(
            warp,
            r"(?s)xor a\s+ld \[wFollowerSpawnState\], a\s+"
            r"ldh a, \[hCurMap\]\s+ld \[wWarpedFromWhichMap\], a.*?"
            r"cp INDIGO_PLATEAU_LOBBY",
        )
        connection = self.overworld.split(
            ".loadNewMap ; load the connected map that was entered", 1
        )[1].split(".didNotEnterConnectedMap", 1)[0]
        self.assertRegex(
            connection,
            r"(?s)call LoadMapHeader.*?farcall FollowerInitConnectedMapSprites",
        )
        connected_wrapper = self.core.split(
            "FollowerInitConnectedMapSprites::", 1
        )[1].split("FollowerPrepareMap::", 1)[0]
        self.assertRegex(
            connected_wrapper,
            r"(?s)ld a, 2\s+ld \[wFollowerSpawnState\], a\s+farjp InitMapSprites",
        )
        transition_setters = self.core.split(
            "FollowerSetWarpSpawnStateAndCheck::", 1
        )[1].split("FollowerPrepareMap::", 1)[0]
        self.assertRegex(
            warp,
            r"(?s)cp ROGUE_MAP\s+jr z, \.randomStage\s+"
            r".*?farcall FollowerSetWarpSpawnStateAndCheck\s+"
            r"call CheckIfInOutsideMap",
        )
        self.assertIn("cp LAST_MAP", transition_setters)
        self.assertIn("call CheckIfInOutsideMap", transition_setters)
        self.assertIn("farjp IsPlayerStandingOnWarpPadOrHole", transition_setters)
        self.assertIn("FollowerSetSpawnOutside::", transition_setters)
        self.assertIn("FollowerSetSpawnWarpPad::", transition_setters)
        self.assertIn("FollowerSetSpawnBackOutside::", transition_setters)
        for map_name in (
            "OAKS_LAB",
            "ROUTE_22_GATE",
            "MT_MOON_B1F",
            "ROCK_TUNNEL_1F",
        ):
            self.assertIn(f"cp {map_name}", transition_setters)
        self.assertIn("cp VIRIDIAN_FOREST_NORTH_GATE", transition_setters)
        self.assertIn("cp VIRIDIAN_FOREST_SOUTH_GATE", transition_setters)
        for map_name in (
            "VICTORY_ROAD_2F",
            "ROUTE_7_GATE",
            "ROUTE_8_GATE",
            "ROUTE_16_GATE_1F",
            "ROUTE_18_GATE_1F",
            "ROUTE_15_GATE_1F",
            "ROUTE_11_GATE_1F",
            "CERULEAN_BADGE_HOUSE",
            "CERULEAN_TRASHED_HOUSE",
            "VERMILION_DOCK",
            "CELADON_MANSION_1F",
            "ROUTE_2_GATE",
            "FUCHSIA_GOOD_ROD_HOUSE",
            "VIRIDIAN_FOREST",
            "PROCEDURAL_FOREST_REST_HOUSE",
            "SAFARI_ZONE_WEST_REST_HOUSE",
            "PROCEDURAL_FACILITY_SUBROOM",
            "PROCEDURAL_CAVE_SUBROOM",
            "SAFARI_ZONE_SECRET_HOUSE",
            "SILPH_CO_ELEVATOR",
            "CELADON_MART_ELEVATOR",
            "CINNABAR_LAB_TRADE_ROOM",
            "CINNABAR_LAB_METRONOME_ROOM",
            "CINNABAR_LAB_FOSSIL_ROOM",
        ):
            self.assertIn(f"db {map_name}", transition_setters)
        self.assertRegex(
            transition_setters,
            r"(?s)FollowerSetSpawnBackOutside::.*?cp ROUTE_22_GATE.*?"
            r"cp ROUTE_2_GATE.*?cp SPRITE_FACING_UP.*?ld a, 3.*?ld a, 1.*?"
            r"ld \[wFollowerSpawnState\], a\s+ret",
        )
        prepare = self.core.split("FollowerPrepareMap::", 1)[1].split(
            "FollowerClearState:", 1
        )[0]
        self.assertIn("ld a, [wFollowerSpawnState]", prepare)
        self.assertIn("cp 1", prepare)
        self.assertIn("cp 2", prepare)
        for state in range(3, 8):
            self.assertIn(f"cp {state}", prepare)
        self.assertRegex(
            prepare,
            r"(?s)call FollowerIsTestMap\s+jr c, \.enabledMap\s+"
            r".*?xor a\s+ld \[wFollowerSpawnState\], a\s+ld \[wFollowerColor\], a[^\n]*\s+ret",
        )
        self.assertRegex(
            prepare,
            r"(?s)\.spawnRight\s+inc c\s+jr \.storeSpawnCoords",
        )
        self.assertRegex(
            prepare,
            r"(?s)\.spawnBelow\s+inc b\s+jr \.storeSpawnCoords",
        )
        self.assertRegex(
            prepare,
            r"(?s)\.spawnAbove\s+dec b\s+jr \.storeSpawnCoords",
        )
        self.assertRegex(
            prepare,
            r"(?s)\.spawnLeft\s+dec c\s+jr \.storeSpawnCoords",
        )
        self.assertRegex(
            prepare,
            r"(?s)\.spawnAhead.*?SPRITE_FACING_UP.*?SPRITE_FACING_LEFT.*?"
            r"jr \.spawnRight",
        )
        # Arrival facing deliberately copies the player rather than Yellow's
        # per-state table, then is refreshed after player dispatch.
        self.assertRegex(
            prepare,
            r"(?s)\.storeSpawnCoords.*?"
            r"ld a, \[wSpritePlayerStateData1FacingDirection\]\s+"
            r"ld \[wSprite15StateData1 \+ SPRITESTATEDATA1_FACINGDIRECTION\], a",
        )
        self.assertRegex(prepare, r"xor a\s+ld \[wFollowerSpawnState\], a")
        initialize = self.core.split("FollowerInitializeSpawn:", 1)[1].split(
            "FollowerDequeueCommand:", 1
        )[0]
        self.assertRegex(
            initialize,
            r"(?s)ld a, \[wSpritePlayerStateData1FacingDirection\]\s+"
            r"ld \[wSprite15StateData1 \+ SPRITESTATEDATA1_FACINGDIRECTION\], a\s+"
            r"call FollowerInitializeScreenPosition",
        )

    def test_battle_return_preserves_slot_15_before_spawn_scheduling(self):
        prepare = self.core.split("FollowerPrepareMap::", 1)[1].split(
            "FollowerClearState:", 1
        )[0]
        battle_guard = prepare.index("bit BIT_BATTLE_OVER_OR_BLACKOUT, a")
        picture_check = prepare.index("SPRITESTATEDATA1_PICTUREID")
        clear_state = prepare.index("call FollowerClearState", battle_guard)
        self.assertLess(battle_guard, picture_check)
        self.assertLess(battle_guard, clear_state)

    def test_special_warps_publish_yellow_state_before_red_map_preparation(self):
        prepare = self.special_warps.split("PrepareForSpecialWarp::", 1)[1].split(
            "LoadSpecialWarpData:", 1
        )[0]
        self.assertRegex(
            prepare,
            r"(?s)xor a\s+ld \[wFollowerSpawnState\], a\s+"
            r"ld a, \[wStatusFlags6\]\s+"
            r"bit BIT_FLY_OR_DUNGEON_WARP, a\s+"
            r"jr z, \.followerSpawnStateReady\s+"
            r"bit BIT_DUNGEON_WARP, a\s+"
            r"jr nz, \.followerSpawnStateReady\s+"
            r"ld a, 1\s+ld \[wFollowerSpawnState\], a\s+"
            r"\.followerSpawnStateReady\s+call LoadSpecialWarpData",
        )

    def test_enqueue_is_at_accepted_step_seam(self):
        self.assertRegex(
            self.overworld,
            r"(?ms)\.setWalkCounter\s+ld \[wWalkCounter\], a\s+.*?farcall FollowerQueuePlayerStep\s+jr \.moveAhead2",
        )

    def test_yellow_ledge_latch_and_two_tile_command_contract(self):
        queue = self.core.split("FollowerQueuePlayerStep::", 1)[1].split(
            "; Yellow AppendPikachuFollowCommandToBuffer", 1
        )[0]
        self.assertIn("bit BIT_LEDGE_OR_FISHING, a", queue)
        self.assertIn("ld [wFollowerLedgeLatch], a", queue)
        self.assertRegex(queue, r"(?s)\.firstLedgeHalf.*?add 4.*?call FollowerAppendCommand")
        self.assertIn("DEF FOLLOWER_STATUS_TWO_STEP EQU 4", self.core)
        self.assertIn("DEF FOLLOWER_COMMAND_LEDGE_DOWN  EQU 5", self.core)
        self.assertIn("DEF FOLLOWER_COMMAND_LEDGE_RIGHT EQU 8", self.core)
        start = self.core.split("FollowerStartCommand:", 1)[1].split(
            "FollowerCommandData:", 1
        )[0]
        self.assertRegex(start, r"(?s)\.twoStep.*?FOLLOWER_NORMAL_FRAMES.*?FOLLOWER_STATUS_TWO_STEP")
        self.assertIn("call z, FollowerAddStepVector", start)
        advance = self.core.split("FollowerAdvanceStep:", 1)[1].split(
            "FollowerWait:", 1
        )[0]
        self.assertEqual(advance.count("cp FOLLOWER_STATUS_TWO_STEP"), 2)
        seed = self.core.split("FollowerComputeSeedCommand:", 1)[1].split(
            "FollowerInitializeScreenPosition:", 1
        )[0]
        self.assertRegex(seed, r"(?s)\.magnitude.*?cp 2.*?jr c, \.command.*?add 4")

    def test_slot15_owns_update_dispatch(self):
        self.assertRegex(
            self.update,
            r"(?ms)\.updateCurrentSprite.*?cp \$f0.*?farjp FollowerUpdate.*?\.ordinarySprite.*?jp UpdateNonPlayerSprite",
        )

    def test_slot15_is_not_a_collision_target(self):
        self.assertNotIn("\tnop\n\n\tld h, HIGH(wSpriteStateData1)", self.update)
        self.assertRegex(
            self.update,
            r"(?ms)\.loop\s+ldh \[hCollidingSpriteOffset\], a\s+cp NUM_SPRITESTATEDATA_STRUCTS - 1\s+jp z, \.next",
        )

    def test_font_path_uses_yellow_overlap_only_hide_and_recovers(self):
        self.assertRegex(
            self.core,
            r"(?ms)and a\s+ret z\s+call FollowerCanFollow.*?\.leadAlive\s+"
            r"call FollowerCheckVisibility\s+ret c\s+"
            r"ld hl, wSprite15StateData1 \+ SPRITESTATEDATA1_MOVEMENTSTATUS\s+"
            r"bit BIT_FACE_PLAYER, \[hl\]\s+jp nz, FollowerFacePlayer\s+ld a, \[wFontLoaded\]",
        )
        self.assertRegex(
            self.core,
            r"(?ms)FollowerUpdate::.*?ld a, \[wFontLoaded\]\s+bit BIT_FONT_LOADED, a\s+jr z, \.notFontLoaded\s+jp FollowerRefreshAfterText",
        )
        image_update = self.core.split("FollowerUpdateImage:", 1)[1].split(
            "FollowerHideIfOverlappingPlayer:", 1
        )[0]
        self.assertRegex(
            image_update,
            r"(?ms)ld a, \[wFontLoaded\]\s+bit BIT_FONT_LOADED, a\s+jr z, \.normalImage\s+push bc\s+call FollowerHideIfOverlappingPlayer\s+pop bc\s+ret c\s+ld a, b\s+jr \.store",
        )
        refresh = self.core.split("FollowerRefreshAfterText:", 1)[1].split(
            "FollowerRefreshQueue:", 1
        )[0]
        self.assertIn("jp FollowerUpdateImage", refresh)

    def test_yellow_spinner_path_copies_player_image_nibble(self):
        image_update = self.core.split("FollowerUpdateImage:", 1)[1].split(
            "FollowerHideIfOverlappingPlayer:", 1
        )[0]
        self.assertRegex(
            image_update,
            r"(?s)ld a, \[wMovementFlags\]\s+bit BIT_SPINNING, a\s+"
            r"jr nz, \.copyPlayerImage.*?\.copyPlayerImage\s+"
            r"ld a, \[wSpritePlayerStateData1ImageIndex\]\s+"
            r"and \$f\s+or b\s+\.store\s+"
            r"ld \[wSprite15StateData1 \+ SPRITESTATEDATA1_IMAGEINDEX\], a",
        )

    def test_yellow_interaction_scans_slot15_without_changing_collision_count(self):
        self.assertRegex(
            self.home,
            # r?farjp: HOME uses the rst-vector rfarjp (same contract, 4 B).
            r"(?ms)FollowerInteraction::\s+r?farjp FollowerFindInteraction",
        )
        self.assertIn("call FollowerInteraction", self.overworld)
        interaction = self.core.split("FollowerFindInteraction::", 1)[1].split(
            "FollowerPikachuText:", 1
        )[0]
        self.assertRegex(
            interaction,
            r"(?ms)call IsSpriteOrSignInFrontOfPlayer.*?"
            r"ld a, \[wNumSprites\]\s+push af\s+"
            r"ld a, NUM_SPRITESTATEDATA_STRUCTS - 1\s+"
            r"ld \[wNumSprites\], a\s+call IsSpriteInFrontOfPlayer\s+"
            r"pop af\s+ld \[wNumSprites\], a",
        )
        self.assertRegex(
            interaction,
            r"(?ms)cp NUM_SPRITESTATEDATA_STRUCTS - 1.*?"
            r"call UpdateSprites.*?ldh \[hNoWaitAfterText\], a\s+"
            r"tx_pre FollowerPokemonText.*?xor a\s+"
            r"ldh \[hNoWaitAfterText\], a\s+ldh \[hTextID\], a\s+ret",
        )
        collision = self.overworld.split("CollisionCheckOnLand::", 1)[1].split(
            "CheckTilePassable::", 1
        )[0]
        self.assertIn("call IsSpriteInFrontOfPlayer", collision)
        self.assertNotIn("FollowerInteraction", collision)
        self.assertRegex(
            interaction,
            r"(?ms)call UpdateSprites.*?ld \[wNamedObjectIndex\], a\s+"
            r"call GetMonName.*?tx_pre FollowerPokemonText",
        )
        self.assertRegex(
            self.core,
            r"(?ms)FollowerPokemonText::\s+"
            r"text_far _FollowerPokemonInteractionText\s+text_asm.*?"
            r"call PlayCry\s+call WaitForSoundToFinish.*?jp TextScriptEnd",
        )
        follower_text = (ROOT / "text" / "ProceduralCave1.asm").read_text()
        self.assertRegex(
            follower_text,
            r"(?ms)_FollowerPokemonInteractionText::\s+"
            r"text_ram wNameBuffer\s+text \"!@\"\s+"
            r"text_promptbutton\s+text_end",
        )
        self.assertIn("add_tx_pre FollowerPokemonText", self.predef_text)
        self.assertNotIn("add_tx_pre UnusedPredefText", self.predef_text)

    def test_lead_sheet_refresh_preserves_pose_and_uses_yellow_speed_values(self):
        prepare = self.core.split("FollowerPrepareMap::", 1)[1].split(
            "FollowerClearState:", 1
        )[0]
        self.assertRegex(
            prepare,
            r"(?ms)cp e\s+jr z, \.samePicture\s+and a\s+jr z, \.newSpawn.*?"
            r"bit BIT_FONT_LOADED, a\s+jr z, \.newSpawn.*?"
            r"ld \[wSprite15StateData1 \+ SPRITESTATEDATA1_PICTUREID\], a.*?"
            r"jp FollowerRefreshAfterText",
        )
        start_sub_menus = (ROOT / "engine" / "menus" / "start_sub_menus.asm").read_text()
        party_exit = start_sub_menus.split(".exitMenu", 1)[1].split(
            ".chosePokemon", 1
        )[0]
        self.assertRegex(
            party_exit,
            r"(?ms)call GBPalWhiteOutWithDelay3.*?"
            r"farcall FollowerPrepareMap\s+"
            r"call RestoreScreenTilesAndReloadTilePatterns",
        )
        speed = self.core.split("FollowerGetAnimationTicks:", 1)[1].split(
            "FollowerWait:", 1
        )[0]
        self.assertIn("ld b, FOLLOWER_ANIM_TICKS", speed)
        self.assertIn("cp SPRITE_PIKACHU", speed)
        self.assertIn("ld b, 5", speed)

    def test_persistent_follower_toggle_uses_unused_options2_bit(self):
        self.assertIn("DEF BIT_FOLLOWER_DISABLED EQU 3", self.ram_constants)
        self.assertRegex(
            self.core,
            r"(?ms)\.enabledMap\s+ld a, \[wOptions2\]\s+"
            r"bit BIT_FOLLOWER_DISABLED, a\s+jr z, \.enabledOption\s+"
            r"call FollowerClearState",
        )
        # The FOLLOWER row moved from extra_options.asm's hand-rolled handlers
        # into the shared page table in options_menu.asm. Same wOptions2 bit,
        # same inverted sense (bit CLEAR is ON); it is now a table row rather
        # than an `xor [hl]` toggle, so assert the row and its order table.
        self.assertRegex(
            self.options_menu,
            r"optrow OptFollowerLabel,\s+\d+,\s+\d+,\s+wOptions2,"
            r"\s+1 << BIT_FOLLOWER_DISABLED,",
        )
        self.assertRegex(
            self.options_menu,
            r"OptFollowerOrder:\s+db 0, 1 << BIT_FOLLOWER_DISABLED",
        )
        self.assertRegex(self.options_menu, r'OptFollowerLabel:\s+db "FOLLOWER@"')

    def test_yellow_visibility_precedes_font_and_checks_four_tiles(self):
        visibility = self.core.split("FollowerCheckVisibility:", 1)[1].split(
            "; Yellow UpdatePikachuWalkingSprite", 1
        )[0]
        self.assertIn("call .getCurrentTile", visibility)
        # The limit depends on the tileset ($79 in the Dorm, $60 elsewhere).
        self.assertIn("ld_d_map_tile_limit", visibility)
        self.assertGreaterEqual(visibility.count("cp d"), 4)
        self.assertIn("ld [wSprite15StateData2 + SPRITESTATEDATA2_GRASSPRIORITY], a", visibility)
        trainer_info = (ROOT / "engine" / "menus" / "start_sub_menus.asm").read_text()
        self.assertRegex(
            trainer_info,
            r"(?ms)StartMenu_TrainerInfo::\s+call GBPalWhiteOut\s+call ClearScreen\s+call UpdateSprites",
        )

    def test_donor_movement_draws_before_ready_facing(self):
        advance = self.core.split("FollowerAdvanceStep:", 1)[1].split(
            "FollowerWait:", 1
        )[0]
        self.assertLess(advance.index("call FollowerUpdateImage"), advance.index("dec [hl]"))
        self.assertLess(advance.index("call FollowerComputeFacing"), advance.index("FOLLOWER_STATUS_READY"))
        self.assertIn("DEF FOLLOWER_ANIM_TICKS    EQU 2", self.core)
        self.assertIn("call Check60FPS", advance)

        start = self.core.split("FollowerStartCommand:", 1)[1].split(
            "FollowerCommandData:", 1
        )[0]
        self.assertRegex(
            start,
            r"(?ms)call FollowerAtLeastTwoQueued.*?jr c, \.fast.*?"
            r"bit BIT_RUNNING, a\s+jr z, \.speedReady\s+\.fast\s+"
            r"ld b, FOLLOWER_FAST_FRAMES\s+ld c, FOLLOWER_STATUS_FAST",
        )
        wait = self.core.split("FollowerWait:", 1)[1].split(
            "FollowerCheckVisibility:", 1
        )[0]
        self.assertIn("SPRITESTATEDATA1_INTRAANIMFRAMECOUNTER", wait)
        self.assertIn("SPRITESTATEDATA1_ANIMFRAMECOUNTER", wait)
        self.assertLess(wait.index("xor a"), wait.index("jp FollowerUpdateImage"))

    def test_camera_hook_is_only_in_actual_scroll_branch(self):
        advancement = self.overworld.split("AdvancePlayerSprite::", 1)[1]
        before_scroll, scroll = advancement.split(".scrollBackgroundAndSprites", 1)
        self.assertNotIn("FollowerApplyCameraScroll", before_scroll)
        self.assertRegex(
            scroll,
            # r?farcall: HOME uses the rst-vector rfarcall (same contract, 4 B).
            r"(?ms)\.done\s+.*?ld d, b\s+ld e, c\s+r?farcall FollowerApplyCameraScroll",
        )

    def test_loader_forces_reserved_base_two_for_slot15(self):
        self.assertIn("farcall FollowerPrepareMap", self.loader)
        self.assertIn("ld a, [wSprite15StateData1 + SPRITESTATEDATA1_PICTUREID]", self.loader)
        self.assertRegex(
            self.loader,
            r"(?ms)cp LOW\(wSprite15StateData2 \+ SPRITESTATEDATA2_IMAGEBASEOFFSET\).*?\.followerVRAMSlot\s+ld a, 2",
        )

    def test_all_outdoors_use_dynamic_unused_fixed_set_reservation(self):
        outside = self.loader.split("InitOutsideMapSprites:", 1)[1].split(
            "; Chooses the correct sprite set ID", 1
        )[0]
        self.assertRegex(
            outside,
            r"(?s)call \.isFollowerOutsideMap\s+jr c, \.loadSpriteSet",
        )
        # The adjustment itself is in outside_sprite_set.asm since 2026-12-15;
        # test_miniboss_delivery compares the VRAM it produces with the sheets.
        self.assertRegex(
            outside,
            r"(?s)rfarcall AdjustOutsideSpriteSet\s+ld hl, wSprite11StateData2PictureID",
        )
        self.assertRegex(
            self.outside_set,
            r"(?s)AdjustOutsideSpriteSet::\s+"
            r"ld a, \[wSprite15StateData1 \+ SPRITESTATEDATA1_PICTUREID\]\s+and a\s+"
            r"call nz, InsertFollowerIntoSpriteSet\s+call InsertBossIntoSpriteSet",
        )
        unused = self.outside_set.split("FindUnusedWalkingEntry:", 1)[1].split(
            "InsertFollowerIntoSpriteSet:", 1
        )[0]
        self.assertIn("ld a, [wNumSprites]", unused)
        self.assertIn("cp NUM_WALKING_SET_ENTRIES", unused)
        insert = self.outside_set.split("\nInsertFollowerIntoSpriteSet:", 1)[1]
        self.assertRegex(
            insert,
            r"(?s)\.findExistingFollowerEntry.*?cp d\s+jr z, \.haveDropIndex.*?"
            r"call FindUnusedWalkingEntry\s+jr c, \.haveDropIndex.*?"
            r"ld a, \[wSprite15StateData1 \+ SPRITESTATEDATA1_PICTUREID\]\s+"
            r"ld \[wSpriteSet\], a",
        )

        lobby = (ROOT / "data" / "maps" / "objects" / "IndigoPlateauLobby.asm").read_text()
        self.assertRegex(
            lobby,
            r"object_event\s+0,\s+2,\s+SPRITE_LOBBY_MOVE_TUTOR,\s+STAY,\s+DOWN,",
        )
        generic_loader = self.loader.split("LoadMapSpriteTilePatterns:", 1)[1].split(
            "InitOutsideMapSprites:", 1
        )[0]
        self.assertRegex(
            generic_loader,
            r"(?s)ld b, 1.*?ldh a, \[hCurMap\]\s+cp FIRST_INDOOR_MAP\s+"
            r"jr c, \.findNextVRAMSlotLoop\s+(?:;[^\n]*\s+)*inc b",
        )
        predicate = outside.split(".isFollowerOutsideMap", 1)[1]
        self.assertIn(
            "ld a, [wSprite15StateData1 + SPRITESTATEDATA1_PICTUREID]",
            predicate,
        )

    def test_species_categories_translate_to_walking_sheets(self):
        outside = self.loader.split("InitOutsideMapSprites:", 1)[1].split(
            "; Chooses the correct sprite set ID", 1
        )[0]
        resolver = self.core.split("FollowerResolveLeadPicture:", 1)[1].split(
            "; Called by InitMapSprites", 1
        )[0]
        active = self.core.split("FollowerResolveActiveSpecies:", 1)[1].split(
            "FollowerResolveLeadPicture:", 1
        )[0]
        self.assertIn("ld hl, wPartyMon1HP", active)
        self.assertIn("ld de, PARTYMON_STRUCT_LENGTH - 1", active)
        self.assertIn("cp NUM_POKEMON_INDEXES + 1", active)
        self.assertIn("call FollowerResolveActiveSpecies", resolver)
        self.assertRegex(
            resolver,
            r"(?s)\.categoryToWalkingSprite\s+"
            r"db SPRITE_MONSTER\s+db SPRITE_BIRD\s+db SPRITE_SEEL\s+"
            r"db SPRITE_FAIRY\s+db SPRITE_VOLTORB_DECO\s+"
            r"db SPRITE_SNORLAX_DECO\s+db SPRITE_OMANYTE_DECO\s+"
            r"db SPRITE_PIKACHU\s+db SPRITE_CHANSEY",
        )
        self.assertRegex(
            self.outside_set,
            r"(?s)ld hl, wSprite01StateData2PictureID\s+"
            r"ld de, wSpriteSet\s+ld b, SPRITE_SET_LENGTH.*?"
            r"\.copyAdjustedSet.*?ld \[hl\], a\s+"
            r"ld a, SPRITESTATEDATA2_LENGTH.*?dec b\s+jr nz, \.copyAdjustedSet",
        )
        generic_loader = self.loader.split("LoadMapSpriteTilePatterns:", 1)[1].split(
            "InitOutsideMapSprites:", 1
        )[0]
        self.assertNotIn("cp ROUTE_1", generic_loader)

    def test_after_battle_reloads_changed_active_follower_before_first_delay(self):
        self.assertRegex(
            self.overworld,
            r"(?s)MapEntryAfterBattle::.*?farcall FollowerPrepareAfterBattleAndCheckWarp",
        )
        after_battle = self.core.split("FollowerPrepareAfterBattle::", 1)[1].split(
            "; Called by InitMapSprites", 1
        )[0]
        self.assertRegex(
            after_battle,
            r"call FollowerIsTestMap\s+ret nc\s+ld a, \[wOptions2\]\s+"
            r"bit BIT_FOLLOWER_DISABLED, a\s+ret nz",
        )
        self.assertIn("call FollowerResolveLeadPicture", after_battle)
        self.assertIn("jr FollowerReloadMapSpritesAfterBattle", after_battle)
        reload_after_battle = self.core.split(
            "FollowerReloadMapSpritesAfterBattle:", 1
        )[1].split("FollowerPrepareAfterBattleAndCheckWarp::", 1)[0]
        self.assertRegex(
            reload_after_battle,
            r"call DisableLCD\s+farcall InitMapSprites\s+call EnableLCD\s+"
            r"call LoadPlayerSpriteGraphics\s+jp UpdateSprites",
        )
        self.assertNotIn("LoadFont", reload_after_battle)
        bridge = self.core.split("FollowerPrepareAfterBattleAndCheckWarp::", 1)[1].split(
            "; Called by InitMapSprites", 1
        )[0]
        delay = re.search(r"\b(?:r?farcall|call)\s+DelayFrame\b", bridge)
        self.assertIsNotNone(delay)
        self.assertLess(delay.start(), bridge.index("farjp IsPlayerStandingOnWarp"))
        self.assertIn("farjp FollowerRefreshAfterHeal", self.healing)
        heal_refresh = self.core.split("FollowerRefreshAfterHeal::", 1)[1].split(
            "; Called by InitMapSprites", 1
        )[0]
        self.assertRegex(
            heal_refresh,
            r"call FollowerPrepareMap\s+jp UpdateSprites",
        )


if __name__ == "__main__":
    unittest.main()
