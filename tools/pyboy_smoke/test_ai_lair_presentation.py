"""Checkpoint 9 runtime contracts for the AI Lair presentation."""

from source_constants import parse_map_constants, parse_object_events, parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT


APPEARANCE_COUNT = 32  # data/player/appearance.asm; build-enforced by assert_table_length
APPEARANCE_STRIDE = 8  # overworld sprite, front pic, back pic, name (dw each)
SPRITE_TABLE_STRIDE = 4  # graphics ptr (2), tile count, bank

# Numeric SPRITE_* ids from constants/sprite_constants.asm, used only to assert
# AILairPatchMirrorSprite's output; these are not address symbols so they are
# not resolvable from the .sym file.
SPRITE_RED = 1
SPRITE_ROCKER = 0x21
SPRITE_GREEN = 0x4E
SPRITE_BLACK_BELT = 0x93


class AILairMirrorTableTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        assert self.harness is not None
        self.harness.boot_fight2(seed=1)

    def _read_rom_bytes(self, bank: int, addr: int, length: int) -> list[int]:
        h = self.harness
        assert h is not None
        saved_bank = h.read8("hLoadedROMBank")
        h.pyboy.memory[0x2000] = bank
        data = list(h.pyboy.memory[addr : addr + length])
        h.pyboy.memory[0x2000] = saved_bank
        return data

    def test_mirror_table_matches_each_appearances_own_walk_sheet(self) -> None:
        h = self.harness
        assert h is not None
        appearance_bank, appearance_addr = h.symbols.get("PlayerAppearanceTable")
        mirror_bank, mirror_addr = h.symbols.get("AILairMirrorSpriteIDs")
        sheet_bank, sheet_addr = h.symbols.get("SpriteSheetPointerTable")
        expected_sprite_bank = h.symbols.bank("RedSprite")

        appearance_bytes = self._read_rom_bytes(
            appearance_bank, appearance_addr, APPEARANCE_COUNT * APPEARANCE_STRIDE
        )
        mirror_ids = self._read_rom_bytes(mirror_bank, mirror_addr, APPEARANCE_COUNT)

        for i in range(APPEARANCE_COUNT):
            row = appearance_bytes[i * APPEARANCE_STRIDE : i * APPEARANCE_STRIDE + 2]
            sprite_id = mirror_ids[i]
            with self.subTest(appearance_index=i, sprite_id=sprite_id):
                self.assertGreater(sprite_id, 0)
                sheet_row = self._read_rom_bytes(
                    sheet_bank,
                    sheet_addr + (sprite_id - 1) * SPRITE_TABLE_STRIDE,
                    SPRITE_TABLE_STRIDE,
                )
                self.assertEqual(sheet_row[0:2], row, "graphics pointer mismatch")
                self.assertEqual(sheet_row[3], expected_sprite_bank, "bank mismatch")

    def test_select_order_is_a_permutation_starting_at_red(self) -> None:
        # ChoosePlayerCharacter's .find loop never terminates on a missing index.
        h = self.harness
        assert h is not None
        bank, addr = h.symbols.get("PlayerAppearanceSelectOrder")
        order = self._read_rom_bytes(bank, addr, APPEARANCE_COUNT)
        self.assertEqual(order[0], 0)
        self.assertEqual(sorted(order), list(range(APPEARANCE_COUNT)))


class AILairPatchRoutineTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        assert self.harness is not None
        self.harness.boot_fight2(seed=1)

    def _patch_for(self, appearance_index: int) -> int:
        h = self.harness
        assert h is not None
        h.write8("wPlayerAppearance", appearance_index)
        h.park_before_hijack()
        h.call_routine("AILairPatchMirrorSprite")
        return h.read8("wSprite01StateData1PictureID")

    def test_entry_shows_an_opponent_an_older_save_holds_as_hidden(self) -> None:
        h = self.harness
        assert h is not None
        toggle = 0xF1  # TOGGLE_AI_LAIR_OPPONENT (constants/toggle_constants.asm)
        before = h.read8("wToggleableObjectFlags", offset=toggle // 8)
        self.assertFalse(before & (1 << toggle % 8), "a new game must start with it shown")
        h.write8("wToggleableObjectFlags", 0xFF, offset=toggle // 8)
        self._patch_for(0)
        after = h.read8("wToggleableObjectFlags", offset=toggle // 8)
        self.assertEqual(after, 0xFF & ~(1 << toggle % 8), "only the opponent's bit clears")

    def test_red_appearance_mirrors_red_sprite(self) -> None:
        self.assertEqual(self._patch_for(0), SPRITE_RED)

    def test_biker_appearance_mirrors_rocker_sprite(self) -> None:
        self.assertEqual(self._patch_for(1), SPRITE_ROCKER)

    def test_blackbelt_appearance_mirrors_black_belt_sprite(self) -> None:
        # Index 3 = blackbelt.
        self.assertEqual(self._patch_for(3), SPRITE_BLACK_BELT)

    def test_first_female_appearance_mirrors_green_sprite(self) -> None:
        # Index 25 = green, the first female row.
        self.assertEqual(self._patch_for(25), SPRITE_GREEN)

    def test_out_of_range_appearance_falls_back_to_red(self) -> None:
        self.assertEqual(self._patch_for(APPEARANCE_COUNT + 5), SPRITE_RED)


class AILairBattleTransitionTest(HarnessTestCase):
    """The opponent stays at its stool when the battle transition starts.

    BattleTransition clears every OAM block except the player's and the one of
    the sprite in hSpriteIndex, so the opening script has to point hSpriteIndex
    at the opponent. With a stale index the opponent vanished from the stool the
    moment the transition began, while the player stayed on screen.
    """

    def test_opponent_keeps_its_oam_block_through_the_transition(self) -> None:
        h = self.harness
        assert h is not None
        maps = parse_map_constants(REPO_ROOT / "constants" / "map_constants.asm")
        ram = parse_rgbds_constants(REPO_ROOT / "constants" / "ram_constants.asm")
        objects = parse_object_events(REPO_ROOT / "data" / "maps" / "objects" / "AILair.asm")
        opponent = 1 + [o[-1] for o in objects].index("TEXT_AILAIR_OPPONENT")

        h.boot_debug1(maps["SILPH_CO_DORM"])
        # The Hall of Fame's own way into the Lair (scripts/HallOfFame.asm).
        h.write8("hWarpDestinationMap", maps["AI_LAIR"])
        h.write8("wDestinationWarpID", 0)
        h.write8("wLastMap", maps["HALL_OF_FAME"])
        flags = h.read8("wStatusFlags3") | (1 << ram["BIT_WARP_FROM_CUR_SCRIPT"])
        h.write8("wStatusFlags3", flags)
        h.wait_until(lambda: h.read8("hCurMap") == maps["AI_LAIR"], "the AI Lair", 3000)

        entry: dict[str, object] = {}

        def capture(_context) -> None:
            if entry:
                return
            images = [
                h.read8("wSpritePlayerStateData1ImageIndex", offset=16 * slot)
                for slot in range(opponent)
            ]
            # The opponent's block, counted the way BattleTransition counts it:
            # one block per visible sprite in the slots before it.
            block = sum(1 for image in images if image != 0xFF)
            entry["index"] = h.read8("hSpriteIndex")
            entry["block"] = block
            entry["oam"] = h.read_bytes("wShadowOAM", 16, offset=16 * block)

        h.register_hook("BattleTransition", capture)
        for step in range(600):
            if entry:
                break
            h.tick(4)
            if step % 10 == 9:
                h.tap("a", 4)  # the opening line
        self.assertTrue(entry, "the opening never started the battle")
        self.assertEqual(entry["index"], opponent, "hSpriteIndex must name the opponent")
        self.assertGreater(entry["block"], 0, "the opponent must have its own block after the player")
        self.assertTrue(all(0 < y < 160 for y in entry["oam"][::4]), "opponent hidden at entry")
        h.tick(10)
        block = entry["block"]
        self.assertEqual(
            h.read_bytes("wShadowOAM", 16, offset=16 * block),
            entry["oam"],
            "the opponent's sprite was cleared by the transition",
        )


class AILairArchiveQueryTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        assert self.harness is not None
        self.harness.boot_fight2(seed=7)

    def _has_valid_team(self) -> int:
        h = self.harness
        assert h is not None
        h.park_before_hijack()
        h.call_routine("FinalTeamArchiveHasValidTeam")
        return h.read8("wActionResultOrTookBattleTurn")

    def test_empty_archive_publishes_zero(self) -> None:
        h = self.harness
        assert h is not None
        h.write_sram_bytes("sFinalTeamArchive", [0xFF] * (11 + 4 * 406), bank=1)
        h.park_before_hijack()
        h.call_routine("FinalTeamArchiveInit")
        self.assertEqual(self._has_valid_team(), 0)

    def test_one_capture_publishes_one(self) -> None:
        h = self.harness
        assert h is not None
        h.write_sram_bytes("sFinalTeamArchive", [0xFF] * (11 + 4 * 406), bank=1)
        h.park_before_hijack()
        h.call_routine("FinalTeamArchiveInit")

        start = h.address("wPartyDataStart")
        for offset in range(404):
            h.pyboy.memory[start + offset] = 0
        h.write8("wPartyCount", 1)
        h.write8("wPartySpecies", 25)
        h.write8("wPartySpecies", 0xFF, offset=1)
        h.write8("wPartyMon1Species", 25)
        h.write8("wPartyMon1HP", 0)
        h.write8("wPartyMon1HP", 1, offset=1)
        h.write8("wPartyMon1MaxHP", 0)
        h.write8("wPartyMon1MaxHP", 50, offset=1)
        h.write8("wPartyMon1Status", 0x40)
        h.write8("wFusionSecondarySpecies", 0)
        h.write8("wFusionSecondaryForm", 0)
        h.park_before_hijack()
        h.call_routine("FinalTeamArchiveCapture")
        self.assertEqual(h.read8("wActionResultOrTookBattleTurn"), 1)

        self.assertEqual(self._has_valid_team(), 1)

    def test_only_corrupted_record_publishes_zero(self) -> None:
        h = self.harness
        assert h is not None
        record_size = 406
        h.write_sram_bytes("sFinalTeamArchive", [0xFF] * (11 + 4 * record_size), bank=1)
        h.park_before_hijack()
        h.call_routine("FinalTeamArchiveInit")

        start = h.address("wPartyDataStart")
        for offset in range(404):
            h.pyboy.memory[start + offset] = 0
        h.write8("wPartyCount", 1)
        h.write8("wPartySpecies", 25)
        h.write8("wPartySpecies", 0xFF, offset=1)
        h.write8("wPartyMon1Species", 25)
        h.write8("wPartyMon1HP", 0)
        h.write8("wPartyMon1HP", 1, offset=1)
        h.write8("wPartyMon1MaxHP", 0)
        h.write8("wPartyMon1MaxHP", 50, offset=1)
        h.write8("wPartyMon1Status", 0x40)
        h.write8("wFusionSecondarySpecies", 0)
        h.write8("wFusionSecondaryForm", 0)
        h.park_before_hijack()
        h.call_routine("FinalTeamArchiveCapture")
        self.assertEqual(h.read8("wActionResultOrTookBattleTurn"), 1)

        # Corrupt the one record's species byte without updating its checksum.
        base = h.address("sFinalTeamArchiveRecords")
        record_species_offset = 1
        h.pyboy.memory[0x0000] = 0x0A
        h.pyboy.memory[0x4000] = 1
        h.pyboy.memory[base + record_species_offset] = 99
        h.pyboy.memory[0x0000] = 0

        self.assertEqual(self._has_valid_team(), 0)
