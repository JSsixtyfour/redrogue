"""Focused PyBoy smoke for the contained Yellow-derived follower slice."""

from pathlib import Path
import io
import unittest

from harness import RedRogueHarness
from source_constants import parse_map_constants, parse_rgbds_constants


ROOT = Path(__file__).resolve().parents[2]

# The Debug1 fixture's lead is Exeggutor: grass party icon. It had no dedicated sheet,
# so it followed the generic plant sheet; its own sheet since 2026-12-14.
LEAD_SHEET = "SPRITE_EXEGGUTOR"
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"


def check_follower_reversal(case, h, limit):
    """Measure the actual collision passes and accepted steps on a live turn."""
    h.tick(60)
    h.pyboy.button_press("up")
    try:
        h.wait_until(lambda: h.read8("wWalkCounter") != 0, "first lobby step", 60)
    finally:
        h.pyboy.button_release("up")
    h.tick(50)
    y, x = h.read8("wYCoord"), h.read8("wXCoord")
    case.assertEqual(
        (h.read8("wSprite15StateData2MapY"), h.read8("wSprite15StateData2MapX")),
        (y + 5, x + 4),
    )
    count = h.read8("wNumSprites")
    h.write8("wFollowerBlockCounter", 6)  # stale progress from an earlier turn
    passes, steps = [], []
    h.hook_flag("FollowerBlocksStep", lambda: passes.append(h.read8("wFollowerBlockCounter")))
    h.hook_flag("FollowerQueuePlayerStep", lambda: steps.append(
        (h.read8("wFollowerBlockCounter"), h.read8("wNumSprites"))
    ))
    h.pyboy.button_press("down")
    try:
        h.wait_until(lambda: bool(steps), "reversal through follower", 60)
    finally:
        h.pyboy.button_release("down")
    h.tick(50)
    case.assertEqual(passes, list(range(limit)))
    case.assertEqual(steps, [(limit, count)])
    case.assertEqual((h.read8("wYCoord"), h.read8("wXCoord")), (y + 1, x))
    case.assertEqual(h.read8("wWalkCounter"), 0)
    case.assertEqual(h.read8("wMiscFlags") & 4, 0)


class YellowFollowerRuntimeTest(unittest.TestCase):
    def setUp(self) -> None:
        self.harness = RedRogueHarness(ROOT, ARTIFACTS)

    def tearDown(self) -> None:
        self.harness.close()

    def background_tiles_at(self, y_pixels: int, x_pixels: int) -> list[int]:
        y = (y_pixels + 4) & 0xF0
        x = (x_pixels + 2) >> 3
        bottom_left = 5 * (y >> 1) + x + 20
        tilemap = self.harness.address("wTileMap")
        return [
            self.harness.pyboy.memory[tilemap + bottom_left],
            self.harness.pyboy.memory[tilemap + bottom_left - 1],
            self.harness.pyboy.memory[tilemap + bottom_left - 20],
            self.harness.pyboy.memory[tilemap + bottom_left - 19],
        ]

    def follower_background_tiles(self) -> list[int]:
        return self.background_tiles_at(
            self.harness.read8("wSprite15StateData1YPixels"),
            self.harness.read8("wSprite15StateData1XPixels"),
        )

    def load_debug_follower_map(self, map_id: int) -> dict[str, int]:
        prepare = self.harness.hook_flag("FollowerPrepareMap")
        self.harness.boot_debug1(map_id)
        for _ in range(300):
            if prepare["count"]:
                break
            self.harness.tap("a", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: prepare["count"] > 0,
            "follower map preparation",
            2400,
        )
        return prepare

    def test_first_conscious_party_member_replaces_fainted_lead_after_battle(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        pokemon = parse_rgbds_constants(ROOT / "constants" / "pokemon_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])
        self.harness.tick(60)

        hp_hi = self.harness.read8("wPartyMon1HP")
        hp_lo = self.harness.read8("wPartyMon1HP", 1)
        self.assertNotEqual(hp_hi | hp_lo, 0)

        status4 = self.harness.read8("wStatusFlags4")
        self.harness.write8("wStatusFlags4", status4 | (1 << 5))
        self.harness.call_routine("FollowerUpdate")
        self.assertEqual(self.harness.read8("wSprite15StateData1ImageIndex"), 0xFF)
        self.assertEqual(
            self.harness.read8("wSprite15StateData1MovementStatus"),
            0,
        )
        self.harness.write8("wStatusFlags4", status4)
        self.harness.call_routine("FollowerUpdate")
        self.assertNotEqual(
            self.harness.read8("wSprite15StateData1MovementStatus"),
            0,
        )

        self.harness.write8("wPartyCount", 2)
        self.harness.write8("wPartySpecies", pokemon["PIKACHU"], 1)
        self.harness.write8("wPartyMon1HP", 0)
        self.harness.write8("wPartyMon1HP", 0, 1)
        self.harness.write8("wPartyMon2HP", 0)
        self.harness.write8("wPartyMon2HP", 1, 1)
        observed = {}
        active = self.harness.hook_flag(
            "FollowerPrepareAfterBattle.active",
            lambda: observed.update(picture=self.harness.pyboy.register_file.E),
        )

        self.harness.probe_routine_until(
            "FollowerPrepareAfterBattle",
            lambda: active["count"] > 0,
        )
        self.assertEqual(observed["picture"], sprites["SPRITE_PIKACHU"])

        self.harness.write8("wPartyMon2HP", 0, 1)
        self.harness.call_routine("FollowerPrepareAfterBattle")
        self.assertEqual(self.harness.read8("wSprite15StateData1ImageIndex"), 0xFF)
        self.assertEqual(
            self.harness.read8("wSprite15StateData1MovementStatus"),
            0,
        )
        self.assertEqual(self.harness.read8("wFollowerCommandBufferSize"), 0xFF)

    def test_lobby_preserves_roster_and_assigns_reserved_follower_layout(self) -> None:
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        self.harness.boot_to_lobby(battle_count=1)

        self.assertEqual(self.harness.read8("hCurMap"), self.harness.LOBBY_MAP)
        self.assertEqual(self.harness.read8("wNumSprites"), 13)
        expected = [
            (sprites["SPRITE_NURSE"], 3),
            (sprites["SPRITE_CLERK"], 4),
            (sprites["SPRITE_CLERK"], 4),
            (sprites["SPRITE_GENTLEMAN"], 5),
            (sprites["SPRITE_UNUSED_GAMBLER_ASLEEP_2"], 11),
            (sprites["SPRITE_UNUSED_GAMBLER_ASLEEP_1"], 12),
            (sprites["SPRITE_YOUNGSTER"], 6),
            (sprites["SPRITE_CHANNELER"], 7),
            (sprites["SPRITE_MIDDLE_AGED_MAN"], 8),
            (sprites["SPRITE_SUPER_NERD"], 9),
            (sprites["SPRITE_LOBBY_MOVE_TUTOR"], 13),
            (sprites["SPRITE_LOBBY_RENTAL_OFFICIAL"], 14),
            (sprites["SPRITE_LOBBY_RENTAL_OFFICIAL"], 14),  # Shared rental pose.
        ]
        for slot, (picture, image_base) in enumerate(expected, start=1):
            with self.subTest(slot=slot):
                self.assertEqual(
                    self.harness.read8(f"wSprite{slot:02d}StateData1PictureID"),
                    picture,
                )
                self.assertEqual(
                    self.harness.read8(
                        f"wSprite{slot:02d}StateData2ImageBaseOffset"
                    ),
                    image_base,
                )
        self.assertEqual(
            self.harness.read8("wSprite11StateData1FacingDirection"),
            0,
            "the lobby Game Boy Kid should default to facing down",
        )
        self.assertNotEqual(self.harness.read8("wSprite15StateData1PictureID"), 0)
        self.assertEqual(self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2)

    def test_running_uses_fast_follower_cadence_and_wait_resets_pose(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        ram = parse_rgbds_constants(ROOT / "constants" / "ram_constants.asm")
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])
        self.harness.tick(60)

        self.harness.call_routine("FollowerClearQueue")
        self.harness.write8("wFollowerCommandBufferSize", 1)
        self.harness.write8("wFollowerCommandBuffer", 1)
        self.harness.write8("wFollowerCommandBuffer", 1, 1)
        movement_flags = self.harness.read8("wMovementFlags")
        self.harness.write8(
            "wMovementFlags",
            movement_flags | (1 << ram["BIT_RUNNING"]),
        )
        self.harness.write8("wSprite15StateData1MovementStatus", 1)
        self.harness.call_routine("FollowerUpdate")
        self.assertEqual(
            self.harness.read8("wSprite15StateData1MovementStatus"),
            5,
            "a sustained player run should start the follower fast path",
        )

        self.harness.write8("wMovementFlags", movement_flags)
        for _ in range(40):
            self.harness.call_routine("FollowerUpdate")
            if self.harness.read8("wSprite15StateData1MovementStatus") == 1:
                break
        self.assertEqual(self.harness.read8("wSprite15StateData1MovementStatus"), 1)
        self.harness.write8("wSprite15StateData1IntraAnimFrameCounter", 4)
        self.harness.write8("wSprite15StateData1AnimFrameCounter", 3)
        self.harness.call_routine("FollowerUpdate")
        self.assertEqual(self.harness.read8("wSprite15StateData1IntraAnimFrameCounter"), 0)
        self.assertEqual(self.harness.read8("wSprite15StateData1AnimFrameCounter"), 0)
        self.assertEqual(self.harness.read8("wSprite15StateData1ImageIndex") & 3, 0)

    def test_healing_machine_hides_follower_before_oam_freeze(self) -> None:
        self.harness.boot_to_lobby(battle_count=1)
        for _ in range(8):
            y = self.harness.read8("wYCoord")
            self.harness.move_tile("up")
            self.harness.tick(16)
            if self.harness.read8("wYCoord") == y:
                break
        before = self.harness.read8("wSprite15StateData1ImageIndex")
        self.assertNotEqual(before, 0xFF)
        memory = self.harness.pyboy.memory
        hidden = []

        def on_hidden() -> None:
            # The seam follows a DelayFrame, so drive a real heal (a probed
            # call cannot wait for VBlank). Besides the index, the shadow OAM
            # the heal is about to freeze must hold nothing at the follower's
            # screen position.
            y = self.harness.read8("wSprite15StateData1YPixels") + 0x10
            x = self.harness.read8("wSprite15StateData1XPixels") + 0x08
            oam = self.harness.address("wShadowOAM")
            at_follower = [
                index for index in range(40)
                if memory[oam + index * 4] == y and memory[oam + index * 4 + 1] == x
            ]
            hidden.append((
                self.harness.read8("wSprite15StateData1ImageIndex"),
                at_follower,
            ))

        hidden_seam = self.harness.hook_flag(
            "AnimateHealingMachine.followerHidden", on_hidden
        )
        for _ in range(400):
            if hidden_seam["count"]:
                break
            self.harness.tap("a", 2)
            self.harness.tick(6)

        self.assertTrue(hidden, "the nurse heal never reached the OAM freeze")
        self.assertEqual(hidden, [(0xFF, [])])

    def test_healing_machine_never_rebuilds_oam_outside_vblank(self) -> None:
        # VBlank runs PrepareOAMData every frame, and the routine is not
        # reentrant: its progress lives in HRAM (hOAMBufferOffset,
        # hSpriteOffset2, hSpriteScreenY). AnimateHealingMachine used to
        # farcall it from the main thread; a VBlank landing mid-pass made the
        # resumed pass append the sprite it was drawing (the player) at the
        # follower's row for the whole heal. Measured 2026-12-10 on a console
        # state where it hit every heal; this fresh fixture's timing misses the
        # race, so assert the structural rule instead: every rebuild during the
        # heal returns into VBlank.
        self.harness.boot_to_lobby(battle_count=1)
        for _ in range(8):
            y = self.harness.read8("wYCoord")
            self.harness.move_tile("up")
            self.harness.tick(16)
            if self.harness.read8("wYCoord") == y:
                break

        window = {"open": False, "healed": False}
        callers = set()
        memory = self.harness.pyboy.memory

        def on_prepare(_context) -> None:
            if not window["open"]:
                return
            sp = self.harness.pyboy.register_file.SP
            ret = memory[sp] | memory[sp + 1] << 8
            callers.add(self.harness.symbols.nearest(0, ret) or f"${ret:04x}")

        def on_heal(_context) -> None:
            window["open"] = True

        def on_refresh(_context) -> None:
            window["open"] = False
            window["healed"] = True

        self.harness.register_hook("PrepareOAMData", on_prepare)
        self.harness.register_hook("AnimateHealingMachine", on_heal)
        self.harness.register_hook("FollowerRefreshAfterHeal", on_refresh)
        for _ in range(500):
            if window["healed"]:
                break
            self.harness.tap("a", 2)
            self.harness.tick(6)

        self.assertTrue(window["healed"], "the nurse heal never finished")
        self.assertEqual(self.harness.hook_errors, [])
        self.assertTrue(callers, "VBlank should rebuild OAM during the heal")
        for caller in callers:
            self.assertTrue(
                caller.startswith("VBlank"),
                f"PrepareOAMData entered from {caller} during the heal",
            )

    def follower_sheet_tiles(self, picture: int) -> list[int]:
        """The 12 standing-frame tiles (192 bytes) of a SpriteSheetPointerTable entry."""
        constants = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        stand_only = constants.get("SPRITE_SHEET_STAND_ONLY_F", 7)
        memory = self.harness.pyboy.memory
        table_bank = self.harness.symbols.bank("SpriteSheetPointerTable")
        entry = self.harness.address("SpriteSheetPointerTable") + (picture - 1) * 4
        low, high, _length, bank = (memory[table_bank, entry + i] for i in range(4))
        bank &= ~(1 << stand_only) & 0xFF
        source = low | high << 8
        return [memory[bank, source + i] for i in range(192)]

    def follower_vram_tiles(self) -> list[int]:
        # Image base 2 = vNPCSprites tile 12.
        return [self.harness.pyboy.memory[0, 0x80C0 + i] for i in range(192)]

    def test_nurse_heal_shows_revived_lead_during_farewell_text(self) -> None:
        # A fainted slot 1 leaves slot 2 following. After the heal, slot 1 must
        # be drawn with its own tiles while the farewell text is up; the old
        # code swapped the picture id but left slot 2's tiles in VRAM until the
        # textbox closed (measured 2026-12-05: Pikachu tiles under a slot-1 id).
        pokemon = parse_rgbds_constants(ROOT / "constants" / "pokemon_constants.asm")
        self.harness.boot_to_lobby(battle_count=1)
        lead_picture = self.harness.read8("wSprite15StateData1PictureID")
        self.assertNotEqual(lead_picture, 0)
        for _ in range(8):
            y = self.harness.read8("wYCoord")
            self.harness.move_tile("up")
            self.harness.tick(16)
            if self.harness.read8("wYCoord") == y:
                break

        self.harness.write8("wPartySpecies", pokemon["PIKACHU"], 1)
        self.harness.write8("wPartyMon2", pokemon["PIKACHU"])
        self.harness.write8("wPartyMon1HP", 0)
        self.harness.write8("wPartyMon1HP", 0, 1)
        self.harness.tap("start", 2)
        self.harness.tick(40)
        self.harness.tap("b", 2)
        self.harness.tick(60)
        slot2_picture = self.harness.read8("wSprite15StateData1PictureID")
        self.assertNotEqual(slot2_picture, lead_picture, "slot 2 should be following")
        self.assertNotEqual(
            self.follower_sheet_tiles(slot2_picture),
            self.follower_sheet_tiles(lead_picture),
            "the two leads need distinct sheets for this test to mean anything",
        )
        self.assertEqual(self.follower_vram_tiles(), self.follower_sheet_tiles(slot2_picture))

        farewell = self.harness.address("PokemonCenterFarewellText")
        seen = []

        def on_print(_context) -> None:
            if self.harness.pyboy.register_file.HL == farewell and not seen:
                seen.append({
                    "picture": self.harness.read8("wSprite15StateData1PictureID"),
                    "image": self.harness.read8("wSprite15StateData1ImageIndex"),
                    "tiles": self.follower_vram_tiles(),
                })

        self.harness.register_hook("PrintText", on_print)
        for _ in range(400):
            if seen:
                break
            self.harness.tap("a", 2)
            self.harness.tick(6)
        self.assertTrue(seen, "the nurse's farewell text was never printed")
        self.assertEqual(seen[0]["picture"], lead_picture)
        self.assertNotEqual(seen[0]["image"], 0xFF, "the follower should be visible again")
        self.assertEqual(seen[0]["tiles"], self.follower_sheet_tiles(lead_picture))

    def test_debug2_first_crowded_indoor_group_spawns_reserved_follower(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        for map_name in ("POWER_PLANT", "MT_MOON_1F", "VICTORY_ROAD_1F"):
            with self.subTest(map=map_name):
                self.harness.boot_to_lobby(battle_count=1)
                self.harness.enter_stage_door1(
                    maps[map_name],
                    description=map_name,
                )
                self.assertLessEqual(self.harness.read8("wNumSprites"), 14)
                self.assertNotEqual(
                    self.harness.read8("wSprite15StateData1PictureID"),
                    0,
                )
                self.assertEqual(
                    self.harness.read8("wSprite15StateData2ImageBaseOffset"),
                    2,
                )
                self.harness.close()
                self.harness = RedRogueHarness(ROOT, ARTIFACTS)

    def test_debug2_all_outdoor_maps_spawn_reserved_follower(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        first_indoor = maps["REDS_HOUSE_1F"]
        outdoor_maps = sorted(
            (map_id, map_name)
            for map_name, map_id in maps.items()
            if map_id < first_indoor
        )
        for _, map_name in outdoor_maps:
            with self.subTest(map=map_name):
                self.harness.close()
                self.harness = RedRogueHarness(ROOT, ARTIFACTS)
                self.harness.boot_to_lobby(battle_count=1)
                self.harness.enter_stage_door1(maps[map_name], description=map_name)
                sprite_count = self.harness.read8("wNumSprites")
                self.assertLessEqual(sprite_count, 14)
                follower_picture = self.harness.read8(
                    "wSprite15StateData1PictureID"
                )
                self.assertNotEqual(follower_picture, 0)
                self.assertEqual(
                    self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2
                )
                fixed_set = self.harness.read_bytes("wSpriteSet", 11)
                self.assertEqual(fixed_set[0], follower_picture)
                self.assertNotIn(
                    follower_picture,
                    fixed_set[1:9],
                    f"{map_name} retained a duplicate follower walking sheet",
                )

    def test_debug2_procedural_group_preserves_dynamic_objects_and_follower(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        for map_name in (
            "PROCEDURAL_CAVE_1",
            "PROCEDURAL_FOREST",
            "PROCEDURAL_CEMETERY_1",
            "PROCEDURAL_CEMETERY_2",
            "PROCEDURAL_CEMETERY_3",
            "PROCEDURAL_CEMETERY_4",
        ):
            with self.subTest(map=map_name):
                self.harness.close()
                self.harness = RedRogueHarness(ROOT, ARTIFACTS)
                self.harness.boot_to_lobby(battle_count=1)
                # The procedural boss sheet is normally staged after the lobby
                # selects its doors. This test replaces that selection, so run
                # the same production preload after installing the entry map.
                # Cemetery floor 1 generates all four floors; floors 2-4 are
                # not themselves valid ProcPreloadAssignedWildArea classifiers.
                preload_map = (
                    maps["PROCEDURAL_CEMETERY_1"]
                    if map_name.startswith("PROCEDURAL_CEMETERY_")
                    else maps[map_name]
                )
                self.harness.preload_wild_area(preload_map)
                self.harness.enter_stage_door1(maps[map_name], description=map_name)
                self.assertLessEqual(self.harness.read8("wNumSprites"), 14)
                if map_name in ("PROCEDURAL_CAVE_1", "PROCEDURAL_FOREST"):
                    self.assertNotEqual(
                        self.harness.read8("wSprite01StateData1PictureID"), 0
                    )
                self.assertNotEqual(
                    self.harness.read8("wSprite01StateData2ImageBaseOffset"), 0
                )
                self.assertNotEqual(
                    self.harness.read8("wSprite15StateData1PictureID"), 0
                )
                self.assertEqual(
                    self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2
                )

    def test_debug2_representative_indoor_groups_spawn_reserved_follower(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        map_names = (
            "PEWTER_GYM",
            "CERULEAN_GYM",
            "VERMILION_GYM",
            "CELADON_GYM",
            "FUCHSIA_GYM",
            "SAFFRON_GYM",
            "CINNABAR_GYM",
            "VIRIDIAN_GYM",
            "VIRIDIAN_FOREST",
            "DIGLETTS_CAVE",
            "ROCK_TUNNEL_1F",
            "ROCKET_HIDEOUT_B1F",
            "POKEMON_TOWER_2F",
            "POKEMON_MANSION_1F",
            "SEAFOAM_ISLANDS_1F",
        )
        for map_name in map_names:
            with self.subTest(map=map_name):
                self.harness.boot_to_lobby(battle_count=1)
                self.harness.enter_stage_door1(maps[map_name], description=map_name)
                self.assertNotEqual(
                    self.harness.read8("wSprite15StateData1PictureID"), 0
                )
                self.assertEqual(
                    self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2
                )
                self.harness.close()
                self.harness = RedRogueHarness(ROOT, ARTIFACTS)

    def test_league_and_finale_rooms_spawn_reserved_follower(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        for map_name in (
            "LORELEIS_ROOM",
            "BRUNOS_ROOM",
            "AGATHAS_ROOM",
            "LANCES_ROOM",
            "CHAMPIONS_ROOM",
            "HALL_OF_FAME",
        ):
            with self.subTest(map=map_name):
                self.harness.boot_to_lobby(battle_count=1)
                self.harness.enter_stage_door1(maps[map_name], description=map_name)
                self.assertNotEqual(
                    self.harness.read8("wSprite15StateData1PictureID"), 0
                )
                self.assertEqual(
                    self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2
                )
                self.harness.close()
                self.harness = RedRogueHarness(ROOT, ARTIFACTS)

    def test_bridge_rooms_update_sprites_once_per_pass(self) -> None:
        """A bridge room script that calls ShowObject or HideObject on every pass
        runs a second UpdateSprites, so the follower finishes each step in half
        the passes and never reaches walk frame 3, the mirrored one. Mr. Fuji's
        house and Oak's Lab both did."""
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        toggles = parse_rgbds_constants(ROOT / "constants" / "toggle_constants.asm")
        # map, toggle, hidden once the room is set up
        rooms = (
            ("MR_FUJIS_HOUSE", "TOGGLE_MR_FUJIS_HOUSE_MR_FUJI", False),
            ("OAKS_LAB", "TOGGLE_OAKS_LAB_RIVAL", True),
            ("VIRIDIAN_SCHOOL_HOUSE", None, None),  # control
        )
        for map_name, toggle, hidden in rooms:
            with self.subTest(map=map_name):
                self.harness.close()
                self.harness = RedRogueHarness(ROOT, ARTIFACTS)
                h = self.harness
                h.boot_to_lobby(battle_count=1)
                if toggle is not None:
                    # Start from the wrong state: the room has to set it itself.
                    index = toggles[toggle]
                    flags = h.read8("wToggleableObjectFlags", index // 8)
                    mask = 1 << (index % 8)
                    h.write8(
                        "wToggleableObjectFlags",
                        flags & ~mask if hidden else flags | mask,
                        index // 8,
                    )
                h.enter_stage_door1(maps[map_name], description=map_name)
                if toggle is not None:
                    self.assertEqual(
                        bool(h.read8("wToggleableObjectFlags", index // 8) & mask),
                        hidden,
                    )

                walk_frames = set()

                def record() -> None:
                    if h.read8("wSprite15StateData1MovementStatus") in (3, 5):
                        walk_frames.add(h.read8("wSprite15StateData1AnimFrameCounter"))

                passes = h.hook_flag("RunMapScript", record)
                updates = h.hook_flag("_UpdateSprites")
                h.tick(120)
                self.assertGreater(passes["count"], 30)
                self.assertLessEqual(abs(updates["count"] - passes["count"]), 1)
                for direction in ("up", "down", "up", "down"):
                    h.pyboy.button_press(direction)
                    h.tick(70)
                    h.pyboy.button_release(direction)
                    h.tick(20)
                self.assertIn(3, walk_frames, "the mirrored walk frame never showed")

    def test_dorm_spawns_and_follows_after_two_accepted_steps(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        ram_constants = parse_rgbds_constants(ROOT / "constants" / "ram_constants.asm")
        enter_map = self.harness.hook_flag("EnterMap")
        load_map = self.harness.hook_flag("LoadMapData")
        init_sprites = self.harness.hook_flag("InitMapSprites")
        prepare = self.harness.hook_flag("FollowerPrepareMap")
        self.harness.boot_debug1(maps["SILPH_CO_DORM"])

        for _ in range(300):
            if prepare["count"]:
                break
            self.harness.tap("a", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: prepare["count"] > 0,
            "Dorm follower map preparation",
            2400,
        )
        self.assertGreater(enter_map["count"], 0, "EnterMap was never reached")
        self.assertGreater(load_map["count"], 0, "LoadMapData was never reached")
        self.assertGreater(init_sprites["count"], 0, "InitMapSprites was never reached")
        self.assertGreater(prepare["count"], 0, "FollowerPrepareMap was never reached")
        self.assertEqual(
            self.harness.read8("wSprite15StateData1PictureID"),
            sprites[LEAD_SHEET],
        )
        self.assertEqual(self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2)

        accepted = []
        for direction in ("up", "right", "down", "left") * 3:
            before = (
                self.harness.read8("wYCoord"),
                self.harness.read8("wXCoord"),
            )
            self.harness.move_tile(direction)
            after = (
                self.harness.read8("wYCoord"),
                self.harness.read8("wXCoord"),
            )
            if after != before:
                accepted.append((before, after))
            if len(accepted) == 2:
                break

        self.assertEqual(len(accepted), 2, "could not find two accepted Dorm steps")
        self.harness.tick(40)
        follower = (
            self.harness.read8("wSprite15StateData2MapY") - 4,
            self.harness.read8("wSprite15StateData2MapX") - 4,
        )
        player = (
            self.harness.read8("wYCoord"),
            self.harness.read8("wXCoord"),
        )
        self.assertNotEqual(follower, player)
        self.assertNotEqual(self.harness.read8("wSprite15StateData1ImageIndex"), 0xFF)

        dy = follower[0] - player[0]
        dx = follower[1] - player[1]
        self.assertEqual(abs(dy) + abs(dx), 1)
        reverse = {
            (-1, 0): "up",
            (1, 0): "down",
            (0, -1): "left",
            (0, 1): "right",
        }[(dy, dx)]
        walking_images = []
        self.harness.pyboy.button_press(reverse)
        # Turning toward the follower blocks for a few passes (Yellow's collision
        # counter), so hold until the step starts, then watch that one step.
        self.harness.wait_until(
            lambda: self.harness.read8("wWalkCounter") != 0,
            "the reverse step through the follower",
            40,
        )
        self.harness.pyboy.button_release(reverse)
        for _ in range(24):
            self.harness.tick(1)
            image = self.harness.read8("wSprite15StateData1ImageIndex")
            if image != 0xFF:
                walking_images.append(image)
        self.assertEqual(
            (
                self.harness.read8("wYCoord"),
                self.harness.read8("wXCoord"),
            ),
            follower,
            "slot 15 still blocked the player's reverse step",
        )
        self.assertGreaterEqual(
            len({image & 0x3 for image in walking_images}),
            2,
            "follower walking frames did not visibly advance",
        )

        menu_init = self.harness.hook_flag("DisplayTextIDInit")
        follower_updates = self.harness.hook_flag("FollowerUpdate")
        updates_before_menu = follower_updates["count"]
        self.harness.wait_until(
            lambda: self.harness.read8("wWalkCounter") == 0,
            "player movement completion before menu",
            240,
        )
        overworld_tiles = self.harness.read_bytes("wTileMap", 20 * 18)
        self.harness.tap("start", 6)
        self.harness.wait_until(
            lambda: menu_init["count"] > 0,
            "start-menu DisplayTextIDInit",
            240,
        )
        self.harness.tick(6)
        self.assertGreater(
            follower_updates["count"],
            updates_before_menu,
            "menu initialization never dispatched slot 15",
        )
        covered_tiles = self.follower_background_tiles()
        self.assertTrue(
            any(tile >= 0x60 for tile in covered_tiles),
            f"test position was not covered by the Start menu: {covered_tiles}",
        )
        self.assertEqual(
            self.harness.read8("wSprite15StateData1ImageIndex"),
            0xFF,
            f"covered follower remained visible over Start menu tiles {covered_tiles}",
        )

        saved_map_y = self.harness.read8("wSprite15StateData2MapY")
        saved_map_x = self.harness.read8("wSprite15StateData2MapX")
        saved_pixel_y = self.harness.read8("wSprite15StateData1YPixels")
        saved_pixel_x = self.harness.read8("wSprite15StateData1XPixels")
        uncovered_position = None
        for map_delta_y in range(1, 9):
            for map_delta_x in range(1, 10):
                tiles = self.background_tiles_at(
                    map_delta_y * 16 - 4,
                    map_delta_x * 16,
                )
                if all(tile < 0x60 for tile in tiles):
                    uncovered_position = (map_delta_y, map_delta_x)
                    break
            if uncovered_position is not None:
                break
        self.assertIsNotNone(uncovered_position, "Start menu left no uncovered 2x2 region")
        map_delta_y, map_delta_x = uncovered_position
        self.harness.write8(
            "wSprite15StateData2MapY",
            self.harness.read8("wYCoord") + map_delta_y,
        )
        self.harness.write8(
            "wSprite15StateData2MapX",
            self.harness.read8("wXCoord") + map_delta_x,
        )
        self.harness.write8(
            "wSprite15StateData1YPixels",
            map_delta_y * 16 - 4,
        )
        self.harness.write8(
            "wSprite15StateData1XPixels",
            map_delta_x * 16,
        )
        self.harness.call_routine("FollowerUpdate")
        uncovered_tiles = self.follower_background_tiles()
        self.assertTrue(
            all(tile < 0x60 for tile in uncovered_tiles),
            f"synthetic left-side position was still covered: {uncovered_tiles}",
        )
        self.assertNotEqual(
            self.harness.read8("wSprite15StateData1ImageIndex"),
            0xFF,
            "uncovered follower was hidden by the Start menu",
        )
        self.harness.write8("wSprite15StateData2MapY", saved_map_y)
        self.harness.write8("wSprite15StateData2MapX", saved_map_x)
        self.harness.write8("wSprite15StateData1YPixels", saved_pixel_y)
        self.harness.write8("wSprite15StateData1XPixels", saved_pixel_x)
        self.harness.call_routine("FollowerUpdate")

        prepare_before_close = prepare["count"]
        init_before_close = init_sprites["count"]
        for _ in range(30):
            if self.harness.read8("wFontLoaded") == 0:
                break
            self.harness.tap("start", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: (
                self.harness.read8("wFontLoaded") == 0
                and prepare["count"] > prepare_before_close
                and init_sprites["count"] > init_before_close
            ),
            "Start-menu close and follower refresh",
            480,
        )
        self.harness.tick(6)
        self.assertEqual(
            (
                self.harness.read8("wSprite15StateData1PictureID"),
                self.harness.read8("wSprite15StateData2ImageBaseOffset"),
                self.harness.read8("wSprite15StateData2MapY"),
                self.harness.read8("wSprite15StateData2MapX"),
                self.harness.read8("wSprite15StateData1YPixels"),
                self.harness.read8("wSprite15StateData1XPixels"),
            ),
            (
                sprites[LEAD_SHEET],
                2,
                saved_map_y,
                saved_map_x,
                saved_pixel_y,
                saved_pixel_x,
            ),
            "closing the Start menu changed the follower's identity or position",
        )

        battle_fields = (
            "wSprite15StateData1PictureID",
            "wSprite15StateData1ImageIndex",
            "wSprite15StateData1YPixels",
            "wSprite15StateData1XPixels",
            "wSprite15StateData1MovementStatus",
            "wSprite15StateData1AnimFrameCounter",
            "wSprite15StateData2MapY",
            "wSprite15StateData2MapX",
            "wSprite15StateData2ImageBaseOffset",
            "wFollowerCommandBufferSize",
        )
        battle_snapshot = tuple(self.harness.read8(field) for field in battle_fields)
        queue_snapshot = self.harness.read_bytes("wFollowerCommandBuffer", 16)
        battle_bit = ram_constants["BIT_BATTLE_OVER_OR_BLACKOUT"]
        self.harness.write8(
            "wStatusFlags4",
            self.harness.read8("wStatusFlags4") | (1 << battle_bit),
        )
        # LoadMapData waits frames (DisableLCD, CopyVideoData), so call_routine
        # returns mid-frame and resumes the parked overworld loop for the rest
        # of it. That loop's UpdateSprites would see the forced battle bit and
        # hide slot 15, which is FollowerUpdate's intended battle suppression,
        # not LoadMapData's doing. Whether it reached UpdateSprites before the
        # frame ended depended on the map song's bank path (2026-09-23 probe).
        # Observe at LoadMapData's shared exit and drop the forced bit there.
        load_map_exit = {"armed": True, "fields": None, "queue": None}

        def capture_load_map_exit() -> None:
            if not load_map_exit["armed"]:
                return
            load_map_exit["armed"] = False
            load_map_exit["fields"] = tuple(
                self.harness.read8(field) for field in battle_fields
            )
            load_map_exit["queue"] = self.harness.read_bytes(
                "wFollowerCommandBuffer", 16
            )
            self.harness.write8(
                "wStatusFlags4",
                self.harness.read8("wStatusFlags4") & ~(1 << battle_bit),
            )

        self.harness.hook_flag("LoadMapData.restoreRomBank", capture_load_map_exit)
        prepare_before_battle_return = prepare["count"]
        self.harness.call_routine("LoadMapData")
        self.assertFalse(load_map_exit["armed"], "LoadMapData exit was never reached")
        self.assertGreater(
            prepare["count"],
            prepare_before_battle_return,
            "battle-return map load did not reach follower scheduling",
        )
        self.assertEqual(
            load_map_exit["fields"],
            battle_snapshot,
            "battle-return map loading changed slot-15 follower state",
        )
        self.assertEqual(
            load_map_exit["queue"],
            queue_snapshot,
            "battle-return map loading changed the follower queue",
        )
        self.harness.call_routine("FollowerUpdate")

        trainer_card_entry = io.BytesIO()
        self.harness.save_state(trainer_card_entry)
        try:
            tilemap = self.harness.address("wTileMap")
            for offset in range(20 * 18):
                self.harness.pyboy.memory[tilemap + offset] = 0x7F
            self.harness.call_routine("FollowerUpdate")
            self.assertEqual(
                self.harness.read8("wSprite15StateData1ImageIndex"),
                0xFF,
                "follower remained visible on the Trainer Card's cleared tilemap",
            )
        finally:
            self.harness.load_state(trainer_card_entry)

        tilemap = self.harness.address("wTileMap")
        for offset, tile in enumerate(overworld_tiles):
            self.harness.pyboy.memory[tilemap + offset] = tile
        self.harness.write8("wFontLoaded", 0)
        self.harness.write8(
            "wSprite15StateData2MapY",
            self.harness.read8("wYCoord") + map_delta_y,
        )
        self.harness.write8(
            "wSprite15StateData2MapX",
            self.harness.read8("wXCoord") + map_delta_x,
        )
        self.harness.write8("wSprite15StateData1YPixels", map_delta_y * 16 - 4)
        self.harness.write8("wSprite15StateData1XPixels", map_delta_x * 16)
        self.harness.call_routine("FollowerUpdate")
        self.assertNotEqual(
            self.harness.read8("wSprite15StateData1ImageIndex"),
            0xFF,
            "follower did not recover after restoring the saved map tilemap: "
            f"tiles={self.follower_background_tiles()} "
            f"player=({self.harness.read8('wYCoord')},{self.harness.read8('wXCoord')}) "
            f"follower=({self.harness.read8('wSprite15StateData2MapY')},"
            f"{self.harness.read8('wSprite15StateData2MapX')})",
        )

    def test_talking_to_follower_uses_slot15_text_and_face_lifecycle(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        facing = {
            "SPRITE_FACING_DOWN": 0x00,
            "SPRITE_FACING_UP": 0x04,
            "SPRITE_FACING_LEFT": 0x08,
            "SPRITE_FACING_RIGHT": 0x0C,
        }
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])

        accepted = 0
        for direction in ("up", "right", "down", "left") * 3:
            before = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            self.harness.move_tile(direction)
            after = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            accepted += after != before
            if accepted == 2:
                break
        self.assertEqual(accepted, 2)
        self.harness.tick(40)

        player = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
        follower = (
            self.harness.read8("wSprite15StateData2MapY") - 4,
            self.harness.read8("wSprite15StateData2MapX") - 4,
        )
        delta = (follower[0] - player[0], follower[1] - player[1])
        direction_for_delta = {
            (1, 0): facing["SPRITE_FACING_DOWN"],
            (-1, 0): facing["SPRITE_FACING_UP"],
            (0, -1): facing["SPRITE_FACING_LEFT"],
            (0, 1): facing["SPRITE_FACING_RIGHT"],
        }
        self.assertIn(delta, direction_for_delta)
        player_facing = direction_for_delta[delta]
        self.harness.write8("wSpritePlayerStateData1FacingDirection", player_facing)

        interaction = self.harness.hook_flag("FollowerFindInteraction")
        face_player = self.harness.hook_flag("FollowerFacePlayer")
        display_text = self.harness.hook_flag("DisplayTextID")
        get_mon_name = self.harness.hook_flag("GetMonName")
        play_cry = self.harness.hook_flag("PlayCry")
        wait_text = self.harness.hook_flag("WaitForTextScrollButtonPress")
        close_text = self.harness.hook_flag("CloseTextDisplay")
        authored_count = self.harness.read8("wNumSprites")
        self.harness.tap("a", 3)
        self.harness.wait_until(
            lambda: wait_text["count"] > 0,
            "follower interaction prompt",
            600,
        )
        self.assertEqual(play_cry["count"], 0)
        self.assertEqual(close_text["count"], 0)
        self.assertNotEqual(self.harness.read8("wFontLoaded") & 1, 0)
        self.assertGreater(display_text["count"], 0)
        self.assertNotEqual(self.harness.read8("hTextID"), 0)
        self.harness.tap("a", 3)
        self.harness.wait_until(
            lambda: close_text["count"] > 0
            and self.harness.read8("wFontLoaded") & 1 == 0,
            "follower interaction text close",
            600,
        )

        self.assertGreater(interaction["count"], 0)
        self.assertGreater(face_player["count"], 0)
        self.assertGreater(wait_text["count"], 0)
        self.assertGreater(get_mon_name["count"], 0)
        self.assertGreater(play_cry["count"], 0)
        self.assertEqual(self.harness.read8("wNumSprites"), authored_count)
        self.assertEqual(
            self.harness.read8("wSprite15StateData1FacingDirection"),
            player_facing ^ 4,
        )
        self.assertEqual(
            self.harness.read8("wSprite15StateData1PictureID"),
            sprites[LEAD_SHEET],
        )
        self.assertEqual(self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2)
        self.assertEqual(self.harness.read8("wFontLoaded") & 1, 0)

    def test_late_a_press_during_turn_keeps_follower_talk_face_to_face(self) -> None:
        """A direction, then A on the next overworld pass: the turn is recorded
        but not drawn yet. Yellow cancels it before Pikachu's text; without that
        the follower talked while both sprites turned their backs."""
        h = self.harness
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        down, up = 0x00, 0x04
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])
        for direction in ("up", "right", "up"):
            h.move_tile(direction)
            h.tick(30)
        self.assertEqual(
            (h.read8("wSprite15StateData2MapY") - 4, h.read8("wSprite15StateData2MapX") - 4),
            (h.read8("wYCoord") + 1, h.read8("wXCoord")),
            "the follower must stand below the player",
        )
        h.tap("down", 1)
        h.tick(40)
        self.assertEqual(h.read8("wSpritePlayerStateData1FacingDirection"), down)
        state = io.BytesIO()
        h.save_state(state)
        for away in ("left", "right", "up"):
            with self.subTest(away=away):
                state.seek(0)
                h.load_state(state)
                seen = []

                def capture(_context) -> None:
                    seen.append((
                        bool(h.read8("wMiscFlags") & (1 << 2)),  # BIT_TURNING
                        h.read8("wSpritePlayerStateData1FacingDirection"),
                        h.read8("wSprite15StateData1FacingDirection"),
                    ))

                h.register_hook("DisplayTextID", capture)
                try:
                    h.pyboy.button_press(away)
                    h.tick(1)
                    h.pyboy.button_press("a")
                    h.tick(4)
                    h.pyboy.button_release(away)
                    h.pyboy.button_release("a")
                    h.tick(40)
                finally:
                    h.unregister_hook("DisplayTextID", capture)
                # True: the press landed on the pending-turn pass under test.
                self.assertEqual(seen, [(True, down, up)])

    def test_follower_block_bypasses_preserve_counter_and_sprite_count(self):
        h = self.harness
        h.boot_to_lobby()
        count = h.read8("wNumSprites")
        # Place slot 15 exactly one tile below the stationary player.
        for name, override in (
            ("visible control", {}),
            ("scripted", {"wStatusFlags5": 0x80}),
            ("ledge", {"wMovementFlags": 0x40}),
            ("B held", {"hJoyHeld": 2}),
            ("hidden", {"wSprite15StateData1ImageIndex": 0xFF}),
            ("empty", {"wSprite15StateData1PictureID": 0}),
            ("beside player", {"wSprite15StateData1XPixels": 0x50}),
        ):
            with self.subTest(name=name):
                fixture = {
                    "wStatusFlags5": 0, "wMovementFlags": 0, "hJoyHeld": 0,
                    "wFollowerBlockCounter": 3, "wSpritePlayerStateData1FacingDirection": 0,
                    "wSprite15StateData1PictureID": 1, "wSprite15StateData1ImageIndex": 0,
                    "wSprite15StateData1MovementStatus": 1,
                    "wSprite15StateData1YPixels": 0x4C, "wSprite15StateData1XPixels": 0x40,
                }
                for label, value in (fixture | override).items():
                    h.write8(label, value)
                result = h.call_routine("FollowerBlocksStep", capture=lambda rom: (
                    bool(rom.pyboy.register_file.F & 0x10),
                    rom.read8("wFollowerBlockCounter"), rom.read8("wNumSprites"),
                    rom.read8("wSprite15StateData1MovementStatus"),
                ))
                blocked = not override
                self.assertEqual(result, (blocked, 3 + blocked, count, 1))

    def test_follower_reversal_talk_and_menu_recovery(self):
        h = self.harness
        h.boot_to_lobby()
        h.tick(60)
        h.move_tile("up")
        h.tick(50)
        y = h.read8("wYCoord")
        state = io.BytesIO()
        h.save_state(state)
        seen = []
        h.hook_flag("DisplayTextID", lambda: seen.append(h.read8("hTextID")))
        for key in ("a", "start"):
            with self.subTest(key=key):
                h.load_state(state)
                seen.clear()
                h.pyboy.button_press("down")
                try:
                    h.wait_until(lambda: h.read8("wFollowerBlockCounter") == 2,
                                 "second blocked pass", 20)
                    h.tap(key, 2)
                finally:
                    h.pyboy.button_release("down")
                h.tick(40)
                self.assertEqual(h.read8("wYCoord"), y)
                if key == "start" and not seen:
                    # Normal menus are gated while BIT_TURNING is set.
                    self.assertEqual(h.read8("wMiscFlags") & 4, 0)
                    h.tap("start", 3)
                    h.tick(40)
                self.assertEqual(seen, [0x1E if key == "a" else 0])  # follower / Start

    def test_follower_reversal_single_speed(self):
        h = self.harness
        h.boot_to_lobby()
        h.write8("wOptions2", h.read8("wOptions2") & 0x7F)
        check_follower_reversal(self, h, 8)

    def test_held_turn_toward_follower_blocks_briefly_like_yellow(self) -> None:
        """Yellow's wPikachuCollisionCounter: the tap that turns the player toward
        the follower must not also walk through it, but holding on, holding B, or
        pressing again once turned still does."""
        h = self.harness
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        down = 0x00
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])
        base = h.read8("wOptions2")
        for sixty in (False, True):
            h.write8("wOptions2", base | (1 << 7) if sixty else base & ~(1 << 7))  # BIT_60_FPS
            h.tick(10)
            if not sixty:
                for direction in ("up", "right", "up"):
                    h.move_tile(direction)
                    h.tick(30)
            state = io.BytesIO()
            h.save_state(state)
            start = (h.read8("wYCoord"), h.read8("wXCoord"))
            self.assertEqual(h.read8("wSprite15StateData2MapY") - 4, start[0] + 1)

            def hold(frames, *buttons):
                for button in buttons:
                    h.pyboy.button_press(button)
                h.tick(frames)
                for button in buttons:
                    h.pyboy.button_release(button)
                h.tick(40)
                self.assertEqual(h.read8("wSpritePlayerStateData1FacingDirection"), down)
                return h.read8("wYCoord") - start[0]

            for frames in (2, 6, 12):
                with self.subTest(sixty=sixty, held=frames):
                    h.load_state(state)
                    self.assertEqual(hold(frames, "down"), 0, "the tap walked through the follower")
                    self.assertEqual(h.read8("wSprite15StateData1FacingDirection"), 0x04)
                    self.assertEqual(hold(6, "down"), 1, "a second press must walk through")
            with self.subTest(sixty=sixty, held="long"):
                h.load_state(state)
                self.assertGreaterEqual(hold(26, "down"), 1)
            with self.subTest(sixty=sixty, held="B"):
                h.load_state(state)
                self.assertGreaterEqual(hold(8, "b", "down"), 1)
            h.load_state(state)

    def test_lead_sheet_change_during_text_reload_preserves_visible_pose(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        pokemon = parse_rgbds_constants(ROOT / "constants" / "pokemon_constants.asm")
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])

        accepted = 0
        for direction in ("up", "right", "down", "left") * 3:
            before = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            self.harness.move_tile(direction)
            after = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            accepted += after != before
            if accepted == 2:
                break
        self.assertEqual(accepted, 2)
        self.harness.tick(40)

        saved_pose = (
            self.harness.read8("wSprite15StateData2MapY"),
            self.harness.read8("wSprite15StateData2MapX"),
            self.harness.read8("wSprite15StateData1YPixels"),
            self.harness.read8("wSprite15StateData1XPixels"),
            self.harness.read8("wSprite15StateData1FacingDirection"),
        )
        self.assertNotEqual(self.harness.read8("wSprite15StateData1ImageIndex"), 0xFF)
        self.harness.write8("wPartySpecies", pokemon["PIKACHU"])
        self.harness.write8("wFontLoaded", 1)
        self.harness.call_routine("FollowerPrepareMap")

        self.assertEqual(
            self.harness.read8("wSprite15StateData1PictureID"),
            sprites["SPRITE_PIKACHU"],
        )
        self.assertEqual(
            (
                self.harness.read8("wSprite15StateData2MapY"),
                self.harness.read8("wSprite15StateData2MapX"),
                self.harness.read8("wSprite15StateData1YPixels"),
                self.harness.read8("wSprite15StateData1XPixels"),
                self.harness.read8("wSprite15StateData1FacingDirection"),
            ),
            saved_pose,
        )
        self.assertNotEqual(
            self.harness.read8("wSprite15StateData1ImageIndex"),
            0xFF,
            "new lead remained hidden until the next accepted player step",
        )
        self.harness.write8("wFontLoaded", 0)

    def test_actual_party_swap_refreshes_lead_before_first_step(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        self.load_debug_follower_map(maps["SILPH_CO_DORM"])

        accepted = 0
        for direction in ("up", "right", "down", "left") * 3:
            before = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            self.harness.move_tile(direction)
            after = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            accepted += after != before
            if accepted == 2:
                break
        self.assertEqual(accepted, 2)
        self.harness.tick(40)
        old_species = self.harness.read8("wPartySpecies")
        old_picture = self.harness.read8("wSprite15StateData1PictureID")
        self.assertNotEqual(
            (
                self.harness.read8("wSprite15StateData2MapY"),
                self.harness.read8("wSprite15StateData2MapX"),
            ),
            (
                self.harness.read8("wYCoord") + 4,
                self.harness.read8("wXCoord") + 4,
            ),
            "party-swap fixture started with the follower overlapping the player",
        )

        party_menu = self.harness.hook_flag("PartyMenuInit")
        redisplay_start = self.harness.hook_flag("RedisplayStartMenu")
        close_text = self.harness.hook_flag("CloseTextDisplay")

        self.harness.tap("start", 6)
        self.harness.wait_until(
            lambda: (self.harness.read8("wFontLoaded") & 1)
            and redisplay_start["count"] > 0,
            "start menu before party swap",
            240,
        )
        self.harness.tick(12)
        self.harness.write8("hCurrentMenuItem", 1)
        self.harness.tap("a", 3)
        self.harness.wait_until(
            lambda: party_menu["count"] > 0,
            "party menu opening",
            600,
        )

        # Change the authoritative lead-species list while the real party
        # screen is active. The production party swap changes the full parallel
        # structures, but the follower contract intentionally reads only this
        # list at the subsequent map-sprite reload.
        new_lead = self.harness.read_bytes("wPartySpecies", 6)[5]  # PIKACHU in Debug1
        self.harness.write8("wPartySpecies", new_lead)
        self.harness.pyboy.memory[self.harness.address("wPartySpecies") + 5] = old_species
        self.assertNotEqual(self.harness.read8("wPartySpecies"), old_species)
        for _ in range(30):
            if redisplay_start["count"] > 1:
                break
            self.harness.tap("b", 1)
            self.harness.tick(2)
        self.harness.wait_until(
            lambda: redisplay_start["count"] > 1,
            "return to start menu after party swap",
            600,
        )
        for _ in range(30):
            if not (self.harness.read8("wFontLoaded") & 1):
                break
            self.harness.tap("start", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: close_text["count"] > 0
            and not (self.harness.read8("wFontLoaded") & 1),
            "party-swap menu close",
            600,
        )
        self.harness.tick(8)

        self.assertNotEqual(self.harness.read8("wPartySpecies"), old_species)
        self.assertNotEqual(
            self.harness.read8("wSprite15StateData1PictureID"),
            old_picture,
            "party swap did not refresh the lead follower sheet",
        )
        self.assertNotEqual(
            self.harness.read8("wSprite15StateData1ImageIndex"),
            0xFF,
            "party-swapped follower stayed hidden until the first player step: "
            f"status={self.harness.read8('wSprite15StateData1MovementStatus')} "
            f"base={self.harness.read8('wSprite15StateData2ImageBaseOffset')} "
            f"map=({self.harness.read8('wSprite15StateData2MapY')},"
            f"{self.harness.read8('wSprite15StateData2MapX')}) "
            f"player=({self.harness.read8('wYCoord') + 4},"
            f"{self.harness.read8('wXCoord') + 4}) "
            f"pixels=({self.harness.read8('wSprite15StateData1YPixels')},"
            f"{self.harness.read8('wSprite15StateData1XPixels')})",
        )

    def test_follower_option_clears_and_restores_only_at_prepare_boundary(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        prepare = self.load_debug_follower_map(maps["SILPH_CO_DORM"])
        # BIT_FOLLOWER_DISABLED is a DEF constant; the lightweight runtime
        # constant parser intentionally handles only the older EQU form.
        disabled_mask = 1 << 3
        self.harness.wait_until(
            lambda: not (self.harness.read8("wFontLoaded") & 1),
            "initial debug-map text close before follower toggle",
            600,
        )

        self.harness.write8("wOptions2", self.harness.read8("wOptions2") | disabled_mask)
        before = prepare["count"]
        self.harness.tap("start", 6)
        self.harness.wait_until(
            lambda: self.harness.read8("wFontLoaded") & 1,
            "start menu opening for follower disable",
            240,
        )
        for _ in range(30):
            if not (self.harness.read8("wFontLoaded") & 1):
                break
            self.harness.tap("start", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: prepare["count"] > before
            and not (self.harness.read8("wFontLoaded") & 1),
            "map sprite reload after follower disable",
            600,
        )
        self.assertEqual(self.harness.read8("wSprite15StateData1PictureID"), 0)
        self.assertEqual(self.harness.read8("wSprite15StateData1ImageIndex"), 0xFF)

        self.harness.write8("wOptions2", self.harness.read8("wOptions2") & ~disabled_mask)
        before = prepare["count"]
        self.harness.tap("start", 6)
        self.harness.wait_until(
            lambda: self.harness.read8("wFontLoaded") & 1,
            "start menu opening for follower enable",
            240,
        )
        for _ in range(30):
            if not (self.harness.read8("wFontLoaded") & 1):
                break
            self.harness.tap("start", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: prepare["count"] > before
            and not (self.harness.read8("wFontLoaded") & 1),
            "map sprite reload after follower enable",
            600,
        )
        self.assertEqual(
            self.harness.read8("wSprite15StateData1PictureID"),
            sprites[LEAD_SHEET],
        )
        self.assertEqual(self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2)

    def test_dorm_b1f_warp_uses_yellow_default_state_zero(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        prepare = self.load_debug_follower_map(maps["SILPH_CO_DORM"])

        # Walk to the door column (x = 4; the exit warps are x = 4/5, y = 7) one
        # exact step at a time: a 20-frame move_tile can take two steps once the
        # map is fully settled, which boot_debug1 now guarantees. Three fixed
        # presses only ever worked because the old boot returned mid-intro and
        # the first presses were partly eaten. wXCoord changes when a step
        # STARTS, so release as soon as it does and let the walk finish.
        for _ in range(8):
            x = self.harness.read8("wXCoord")
            if x >= 4:
                break
            self.harness.pyboy.button_press("right")
            for _ in range(40):
                self.harness.tick(1)
                if self.harness.read8("wXCoord") != x:
                    break
            self.harness.pyboy.button_release("right")
            self.harness.wait_until(
                lambda: self.harness.read8("wWalkCounter") == 0,
                "Dorm step completion",
                120,
            )
            self.harness.tick(2)
        self.assertEqual(self.harness.read8("wXCoord"), 4, "did not stop at the Dorm door")
        prepare_before = prepare["count"]
        self.harness.move_tile("down")
        self.harness.wait_until(
            lambda: (
                self.harness.read8("hCurMap") == maps["SILPH_CO_B1F"]
                and prepare["count"] > prepare_before
            ),
            "Dorm to B1F follower warp",
            1200,
        )
        self.harness.tick(60)
        self.assertEqual(
            (
                self.harness.read8("wSprite15StateData1PictureID"),
                self.harness.read8("wSprite15StateData2ImageBaseOffset"),
                self.harness.read8("wSprite15StateData2MapY"),
                self.harness.read8("wSprite15StateData2MapX"),
                self.harness.read8("wFollowerSpawnState"),
            ),
            (
                sprites[LEAD_SHEET],
                2,
                self.harness.read8("wYCoord") + 4,
                self.harness.read8("wXCoord") + 4,
                0,
            ),
            "Dorm to B1F did not consume Yellow's default overlap state",
        )

        prepare_before = prepare["count"]
        self.harness.move_tile("up")
        self.harness.wait_until(
            lambda: (
                self.harness.read8("hCurMap") == maps["SILPH_CO_DORM"]
                and prepare["count"] > prepare_before
            ),
            "B1F to Dorm follower warp",
            1200,
        )
        self.harness.tick(60)
        self.assertEqual(self.harness.read8("wSprite15StateData1PictureID"), sprites[LEAD_SHEET])
        self.assertEqual(self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2)
        self.assertEqual(self.harness.read8("wFollowerSpawnState"), 0)

    def test_active_yellow_ledge_latch_and_two_tile_motion(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        ram_constants = parse_rgbds_constants(ROOT / "constants" / "ram_constants.asm")
        prepare = self.harness.hook_flag("FollowerPrepareMap")
        self.harness.boot_debug1(maps["SILPH_CO_DORM"])
        for _ in range(300):
            if prepare["count"]:
                break
            self.harness.tap("a", 1)
            self.harness.tick(4)
        self.harness.wait_until(
            lambda: prepare["count"] > 0,
            "Dorm follower map preparation for ledge probe",
            2400,
        )
        self.harness.tick(8)

        ledge_flag = 1 << ram_constants["BIT_LEDGE_OR_FISHING"]
        command_by_direction = (
            (1 << 2, 5),  # PLAYER_DIR_DOWN -> FOLLOWER_COMMAND_LEDGE_DOWN
            (1 << 3, 6),  # PLAYER_DIR_UP -> FOLLOWER_COMMAND_LEDGE_UP
            (1 << 1, 7),  # PLAYER_DIR_LEFT -> FOLLOWER_COMMAND_LEDGE_LEFT
            (1 << 0, 8),  # PLAYER_DIR_RIGHT -> FOLLOWER_COMMAND_LEDGE_RIGHT
        )
        for direction, expected_command in command_by_direction:
            self.harness.call_routine("FollowerClearQueue")
            self.harness.write8("wFollowerLedgeLatch", 0)
            self.harness.write8("wWalkBikeSurfState", 0)
            self.harness.write8("wMovementFlags", ledge_flag)
            self.harness.write8("wPlayerDirection", direction)
            self.harness.call_routine("FollowerQueuePlayerStep")
            self.assertEqual(self.harness.read8("wFollowerLedgeLatch"), 1)
            self.assertEqual(self.harness.read8("wFollowerCommandBufferSize"), 0)
            self.assertEqual(
                self.harness.read8("wFollowerCommandBuffer"), expected_command
            )
            self.harness.call_routine("FollowerQueuePlayerStep")
            self.assertEqual(self.harness.read8("wFollowerLedgeLatch"), 0)
            self.assertEqual(self.harness.read8("wFollowerCommandBufferSize"), 0)

        self.harness.call_routine("FollowerClearQueue")
        self.harness.write8("wFollowerLedgeLatch", 0)
        self.harness.write8("wMovementFlags", ledge_flag)
        self.harness.write8("wPlayerDirection", 1 << 2)
        self.harness.call_routine("FollowerQueuePlayerStep")
        self.harness.call_routine("FollowerQueuePlayerStep")
        self.harness.write8("wMovementFlags", 0)

        start_map_y = self.harness.read8("wYCoord") + 3
        start_map_x = self.harness.read8("wXCoord") + 4
        start_pixel_y = 44
        start_pixel_x = 64
        self.harness.write8("wSprite15StateData2MapY", start_map_y)
        self.harness.write8("wSprite15StateData2MapX", start_map_x)
        self.harness.write8("wSprite15StateData1YPixels", start_pixel_y)
        self.harness.write8("wSprite15StateData1XPixels", start_pixel_x)
        self.harness.write8("wSprite15StateData1MovementStatus", 1)
        self.harness.write8("wFontLoaded", 0)
        tile_y = (start_pixel_y + 4) & 0xF0
        tile_x = (start_pixel_x + 2) >> 3
        bottom_left = 5 * (tile_y >> 1) + tile_x + 20
        tilemap = self.harness.address("wTileMap")
        for offset in (bottom_left, bottom_left - 1, bottom_left - 20, bottom_left - 19):
            self.harness.pyboy.memory[tilemap + offset] = 0
        self.assertEqual(
            (
                self.harness.read8("wWalkBikeSurfState"),
                self.harness.read8("wMovementFlags"),
                self.harness.read8("wPlayerDirection"),
                self.harness.read8("wFollowerLedgeLatch"),
                self.harness.read8("wFollowerCommandBufferSize"),
                self.harness.read8("wSprite15StateData1PictureID"),
                self.harness.read8("hCurMap"),
            ),
            (0, 0, 1 << 2, 0, 0, sprites[LEAD_SHEET], maps["SILPH_CO_DORM"]),
        )
        append_commands = []
        append_bank, append_address = self.harness.symbols.get("FollowerAppendCommand")
        reject_hook = self.harness.hook_flag("FollowerAppendCommand.reject")
        command_start = self.harness.hook_flag("FollowerStartCommand")
        visibility_hidden = self.harness.hook_flag("FollowerCheckVisibility.hidden")

        def capture_append(_context) -> None:
            append_commands.append(self.harness.pyboy.register_file.A)

        self.harness.pyboy.hook_register(
            append_bank, append_address, capture_append, None
        )
        try:
            self.harness.call_routine("FollowerQueuePlayerStep")
        finally:
            self.harness.pyboy.hook_deregister(append_bank, append_address)
        self.assertEqual(append_commands, [1], "ordinary post-ledge command was not encoded")
        self.assertEqual(reject_hook["count"], 0, "ordinary post-ledge command was rejected")
        self.assertEqual(self.harness.read8("wFollowerCommandBufferSize"), 0)
        self.assertEqual(self.harness.read_bytes("wFollowerCommandBuffer", 2), [1, 0xFF])
        self.assertEqual(
            visibility_hidden["count"],
            0,
            "synthetic ledge fixture was rejected by follower visibility",
        )
        self.assertGreater(command_start["count"], 0, "queued ledge command was not dispatched")
        self.assertEqual(self.harness.read8("wSprite15StateData1MovementStatus"), 4)
        for _ in range(20):
            if self.harness.read8("wSprite15StateData1MovementStatus") == 1:
                break
            self.harness.call_routine("FollowerUpdate")
        self.assertEqual(self.harness.read8("wSprite15StateData1MovementStatus"), 1)
        self.assertEqual(self.harness.read8("wSprite15StateData2MapY"), start_map_y + 2)
        self.assertEqual(self.harness.read8("wSprite15StateData2MapX"), start_map_x)
        self.assertEqual(
            self.harness.read8("wSprite15StateData1YPixels"),
            (start_pixel_y + 32) & 0xFF,
        )
        self.assertEqual(self.harness.read8("wSprite15StateData1XPixels"), start_pixel_x)


class YellowFollowerRoute1CGBContract:
    def setUp(self) -> None:
        self.harness = RedRogueHarness(ROOT, ARTIFACTS, cgb_mode=True)

    def tearDown(self) -> None:
        self.harness.close()

    def test_route1_fixed_set_and_player_movement_at_60fps(self) -> None:
        maps = parse_map_constants(ROOT / "constants" / "map_constants.asm")
        sprites = parse_rgbds_constants(ROOT / "constants" / "sprite_constants.asm")
        self.harness.boot_to_lobby(battle_count=1)
        self.harness.enter_stage_door1(maps["ROUTE_1"], description="Route 1")

        self.assertEqual(self.harness.read8("hCurMap"), maps["ROUTE_1"])
        self.assertEqual(self.harness.read8("wOptions2") & 0x40, 0x40)
        self.assertEqual(self.harness.pyboy.memory[0xFF4D] & 0x80, 0x80)
        fixed_set = self.harness.read_bytes("wSpriteSet", 11)
        original_walking = [
            sprites["SPRITE_BLUE"],
            sprites["SPRITE_YOUNGSTER"],
            sprites["SPRITE_GIRL"],
            sprites["SPRITE_FISHER"],
            sprites["SPRITE_COOLTRAINER_M"],
            sprites["SPRITE_GAMBLER"],
            sprites["SPRITE_SEEL"],
            sprites["SPRITE_OAK"],
            sprites["SPRITE_SWIMMER"],
        ]
        self.assertEqual(fixed_set[0], sprites[LEAD_SHEET])
        self.assertEqual(len([p for p in original_walking if p in fixed_set[1:9]]), 8)
        self.assertEqual(
            fixed_set[9:],
            [sprites["SPRITE_POKE_BALL"], sprites["SPRITE_GAMBLER_ASLEEP"]],
        )
        for slot in range(1, self.harness.read8("wNumSprites") + 1):
            picture = self.harness.read8(
                f"wSprite{slot:02d}StateData1PictureID"
            )
            expected = 0 if not picture else fixed_set.index(picture) + 2
            self.assertEqual(
                self.harness.read8(f"wSprite{slot:02d}StateData2ImageBaseOffset"),
                expected,
                f"Route 1 slot {slot} used the wrong fixed-set image base",
            )
        self.assertEqual(
            self.harness.read8("wSprite15StateData1PictureID"),
            sprites[LEAD_SHEET],
        )
        self.assertEqual(self.harness.read8("wSprite15StateData2ImageBaseOffset"), 2)

        movement_flags = self.harness.read8("wMovementFlags")
        player_walk_anim = self.harness.read8(
            "wSpritePlayerStateData2WalkAnimationCounter"
        )
        update_enabled = self.harness.read8("hUpdateSpritesEnabled")
        player_image_base = self.harness.read8(
            "wSpritePlayerStateData2ImageBaseOffset"
        )
        self.assertEqual(
            player_image_base,
            1,
            "Route 1 fixed-set loading cleared the player's image base",
        )
        update_calls = self.harness.hook_flag("UpdateSprites")
        update_loop_calls = self.harness.hook_flag("_UpdateSprites")
        player_updates = self.harness.hook_flag("UpdatePlayerSprite")

        start = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
        player_images = []
        walk_counters = []
        intra_frames = []
        anim_frames = []
        self.harness.pyboy.button_press("left")
        for _ in range(36):
            self.harness.tick(1)
            player_images.append(
                self.harness.read8("wSpritePlayerStateData1ImageIndex")
            )
            walk_counters.append(self.harness.read8("wWalkCounter"))
            intra_frames.append(
                self.harness.read8("wSpritePlayerStateData1IntraAnimFrameCounter")
            )
            anim_frames.append(
                self.harness.read8("wSpritePlayerStateData1AnimFrameCounter")
            )
        self.harness.pyboy.button_release("left")
        self.harness.wait_until(
            lambda: self.harness.read8("wWalkCounter") == 0,
            "Route 1 player movement completion",
            120,
        )
        self.harness.tick(4)
        end = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
        self.assertNotEqual(end, start, "Route 1 player step did not complete")
        self.assertEqual(self.harness.read8("wWalkCounter"), 0)
        self.assertGreaterEqual(
            len({image & 3 for image in player_images}),
            2,
            "Route 1 player walking frames did not animate at 60 FPS: "
            f"images={player_images} walk={walk_counters} "
            f"intra={intra_frames} anim={anim_frames} "
            f"movement_flags={movement_flags:#04x} "
            f"player_walk_anim={player_walk_anim:#04x} "
            f"update_enabled={update_enabled:#04x} "
            f"player_image_base={player_image_base:#04x} "
            f"update_calls={update_calls['count']} "
            f"update_loop_calls={update_loop_calls['count']} "
            f"player_updates={player_updates['count']}",
        )

        collision_position = None
        for _ in range(16):
            before = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            self.harness.move_tile("left")
            self.harness.wait_until(
                lambda: self.harness.read8("wWalkCounter") == 0,
                "Route 1 westward movement completion",
                120,
            )
            after = (self.harness.read8("wYCoord"), self.harness.read8("wXCoord"))
            if after == before:
                collision_position = after
                break
        self.assertIsNotNone(
            collision_position,
            "could not reach a Route 1 west-wall collision fixture",
        )
        self.harness.move_tile("right")
        self.harness.wait_until(
            lambda: self.harness.read8("wWalkCounter") == 0,
            "Route 1 post-collision recovery step",
            120,
        )
        self.assertNotEqual(
            (self.harness.read8("wYCoord"), self.harness.read8("wXCoord")),
            collision_position,
            "player remained stuck after a Route 1 wall collision",
        )


if __name__ == "__main__":
    unittest.main()
