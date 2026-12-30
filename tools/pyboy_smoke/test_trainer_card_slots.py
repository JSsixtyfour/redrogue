"""Checks for the Phase 4a/4b trainer-card slot system.

Two halves, for two different failure modes.

The static half decodes `CardLeaderClasses` out of the built ROMs. That table is
a hand-written 17-row index space that is NOT derivable from the trainer class
ids, and nothing in the build can see a transposed row: `ASSERT` proves only
that it has NUM_CARD_LEADERS entries, which is this repo's documented
"table whose count assert passes while its rows are misaligned" failure mode.
The specific trap is SABRINA before BLAINE - the sheet is in wObtainedBadges BIT
order (Marsh is bit 5, Volcano bit 6) while their class ids run the other way,
so a row order copied from constants/trainer_constants.asm assembles cleanly and
silently swaps two badges on the card.

The runtime half drives RogueSyncBadgeSlots in the real ROM. wBadgeSlotOrder is
what the whole phase renders from, and the routine has to be order-preserving,
idempotent and self-resetting at once; none of that is visible from source.

4b's resolver, RogueCardBlockForSlot, takes its slot in `a` and so cannot be
driven by call_routine at all: the Bankswitch trampoline destroys `a` before the
callee sees it (project_farcall_home_clobbers_a). Per the documented workaround
in project_call_routine_harness_limits, the tests below drive the caller,
RogueBlitCardBadges, which takes no arguments, and read the decision off hooks
on the resolver own .found/.unknown exits. Those runs blit into VRAM
with the LCD on, which is not how the routine is used in game; that is harmless
here because nothing asserts on VRAM and each test method boots its own machine.
"""
import re
import unittest

from source_constants import (
    parse_map_constants,
    parse_rgbds_constants,
    parse_trainer_class_indexes,
)
from test_party_spec_coverage import Image, ROMS
from test_smoke import HarnessTestCase, REPO_ROOT

TRAINER_CONSTANTS = REPO_ROOT / "constants" / "trainer_constants.asm"
NUM_BADGES = 8

# gfx/trainer_card/badges.png block order, per tools/make_placeholder_badges.py.
# Blocks 0-7 are the Kanto eight in BADGE BIT order, which is where Sabrina and
# Blaine cross over relative to their class ids.
EXPECTED_BLOCKS = [
    "BROCK",      # 0  Boulder, bit 0
    "MISTY",      # 1  Cascade, bit 1
    "LT_SURGE",   # 2  Thunder, bit 2
    "ERIKA",      # 3  Rainbow, bit 3
    "KOGA",       # 4  Soul,    bit 4
    "SABRINA",    # 5  Marsh,   bit 5  <- class id $28, after BLAINE's $27
    "BLAINE",     # 6  Volcano, bit 6  <- class id $27, before SABRINA's $28
    "GIOVANNI",   # 7  Earth,   bit 7
    "FALKNER", "BUGSY", "WHITNEY", "MORTY",
    "CHUCK", "JASMINE", "PRYCE", "CLAIR",
    "JANINE",     # 16 badge half is Koga's Soul Badge, deliberately duplicated
]


class TrainerCardBlockMapTest(unittest.TestCase):
    def _classes(self):
        return parse_trainer_class_indexes(TRAINER_CONSTANTS)

    def test_block_table_matches_the_sheet_in_every_rom(self) -> None:
        classes = self._classes()
        expected = [classes[name] for name in EXPECTED_BLOCKS]
        for name in ROMS:
            with self.subTest(rom=name):
                image = Image(name)
                start = image.offset("CardLeaderClasses")
                end = image.offset("CardLeaderClassesEnd")
                self.assertEqual(
                    list(image.rom[start:end]),
                    expected,
                    "CardLeaderClasses does not match the badges.png block map",
                )

    def test_table_length_tracks_the_art_sheet(self) -> None:
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        image = Image("pokered")
        length = image.offset("CardLeaderClassesEnd") - image.offset(
            "CardLeaderClasses"
        )
        self.assertEqual(length, constants["NUM_CARD_LEADERS"])
        self.assertEqual(length, len(EXPECTED_BLOCKS))
        art = (REPO_ROOT / "gfx" / "trainer_card" / "badges.2bpp").stat().st_size
        self.assertEqual(
            art,
            constants["NUM_CARD_BLOCKS"] * constants["CARD_TILES_PER_LEADER"] * 16,
            "the art sheet and the block table disagree on the block count; the "
            "sheet carries the leader blocks PLUS CARD_BLOCK_UNKNOWN",
        )

    def test_kanto_blocks_are_in_badge_bit_order(self) -> None:
        """The half of the table that vanilla code still assumes positionally.

        RogueCardBlockForSlot and RogueCardLeaderForBadgeBit both fall back to
        "block index == badge bit index" when no lineup has been rolled, so this
        ordering is load-bearing until Phase 7, not merely cosmetic.
        """
        constants = parse_rgbds_constants(REPO_ROOT / "constants" / "ram_constants.asm")
        for bit_name, block in (
            ("BIT_BOULDERBADGE", 0), ("BIT_CASCADEBADGE", 1),
            ("BIT_THUNDERBADGE", 2), ("BIT_RAINBOWBADGE", 3),
            ("BIT_SOULBADGE", 4), ("BIT_MARSHBADGE", 5),
            ("BIT_VOLCANOBADGE", 6), ("BIT_EARTHBADGE", 7),
        ):
            with self.subTest(badge=bit_name):
                self.assertEqual(constants[bit_name], block)


class TrainerCardSourceContractTest(unittest.TestCase):
    """The two call sites that make the defeat order exact rather than approximate.

    A sync only at card-open time would still render, but would collapse two
    badges earned between card views into badge-bit order. The lobby call is
    what guarantees at most one new badge per sync.
    """

    def test_lobby_exit_syncs_the_slot_array(self) -> None:
        """The sync must happen in the lobby path, BEFORE the stage is picked.

        This used to read only the first blank-line-separated paragraph of
        SelectAndPatchLobbyExit, which made it a test of comment layout as much
        as of call order: Phase 7 added the gym-lineup roll above the sync, with
        its own comment block, and the test failed while the contract it exists
        to protect was untouched.

        What actually matters is that the sync runs before _PickNextStage can
        set another badge, so that is what is checked now - the two calls in
        order, anywhere in the routine.
        """
        source = (
            REPO_ROOT / "custom_functions" / "random_stage_selection.asm"
        ).read_text(encoding="utf-8")
        body = source.split("SelectAndPatchLobbyExit::", 1)[1]
        sync = re.search(r"^\tcall\s+RogueSyncBadgeSlots\s*$", body, re.M)
        pick = re.search(r"^\tcall\s+_PickNextStage\s*$", body, re.M)
        self.assertIsNotNone(sync, "SelectAndPatchLobbyExit no longer syncs the slot array")
        self.assertIsNotNone(pick, "SelectAndPatchLobbyExit no longer picks the next stage")
        self.assertLess(
            sync.start(), pick.start(),
            "the badge sync must run BEFORE _PickNextStage, or two badges earned "
            "between syncs collapse into badge-bit order",
        )

    def test_trainer_info_blits_per_slot(self) -> None:
        source = (
            REPO_ROOT / "engine" / "menus" / "start_sub_menus.asm"
        ).read_text(encoding="utf-8")
        body = source.split("DrawTrainerInfo:", 1)[1]
        self.assertRegex(body, r"farcall\s+RogueBlitCardBadges")
        self.assertNotRegex(
            body,
            r"ld\s+bc,\s*8\s*\*\s*8\s*tiles",
            "the single 64-tile badge blit is back; it can only draw the Kanto "
            "eight in badge-bit order",
        )

    def test_draw_badges_asks_for_a_slot_mask(self) -> None:
        source = (
            REPO_ROOT / "engine" / "menus" / "draw_badges.asm"
        ).read_text(encoding="utf-8")
        self.assertRegex(source, r"farcall\s+RogueCardEarnedSlotMask")
        self.assertNotRegex(
            re.sub(r";.*", "", source),
            r"ld\s+a,\s*\[wObtainedBadges\]",
            "DrawBadges is reading the badge bitfield again; slots fill in "
            "defeat order and badge bits are set in scattered order",
        )


class TrainerCardSlotSyncSmokeTest(HarnessTestCase):
    """RogueSyncBadgeSlots against the real ROM.

    Each method gets its own boot, so the harness's repeated-invocation ceiling
    (see test_party_specs.py) is not a factor: no method calls more than three
    times.
    """

    def setUp(self) -> None:
        super().setUp()
        self.classes = parse_trainer_class_indexes(TRAINER_CONSTANTS)

    def _sync(self) -> list[int]:
        h = self.harness
        assert h is not None
        h.park_before_hijack()
        h.call_routine("RogueSyncBadgeSlots")
        return h.read_bytes("wBadgeSlotOrder", NUM_BADGES)

    def _seed(self, badges: int, lineup=None) -> None:
        h = self.harness
        assert h is not None
        h.write8("wObtainedBadges", badges)
        for index in range(NUM_BADGES):
            h.write8("wRunGymLineup", 0, offset=index)
        for index, value in (lineup or {}).items():
            h.write8("wRunGymLineup", value, offset=index)

    def test_no_badges_clears_a_previous_runs_array(self) -> None:
        """There is no run-start hook; a zero badge byte is what resets this."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        for index in range(NUM_BADGES):
            h.write8("wBadgeSlotOrder", self.classes["CLAIR"], offset=index)
        self._seed(0)
        self.assertEqual(self._sync(), [0] * NUM_BADGES)

    def test_slots_fill_in_defeat_order_not_badge_bit_order(self) -> None:
        """The property the whole phase exists for.

        Marsh (bit 5) is earned first and Cascade (bit 1) second, so Sabrina
        must hold slot 0 even though her badge bit is the higher one.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        self._seed(0)
        self._sync()

        self._seed(1 << 5)
        first = self._sync()
        self.assertEqual(first[0], self.classes["SABRINA"])
        self.assertEqual(first[1:], [0] * (NUM_BADGES - 1))

        self._seed((1 << 5) | (1 << 1))
        second = self._sync()
        self.assertEqual(
            second[:2], [self.classes["SABRINA"], self.classes["MISTY"]]
        )
        self.assertEqual(second[2:], [0] * (NUM_BADGES - 2))

    def test_sync_is_idempotent(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        self._seed(0)
        self._sync()
        self._seed((1 << 0) | (1 << 3))
        once = self._sync()
        twice = self._sync()
        self.assertEqual(once, twice)
        self.assertEqual(
            once[:2], [self.classes["BROCK"], self.classes["ERIKA"]]
        )
        self.assertEqual(once[2:], [0] * (NUM_BADGES - 2))

    def test_sync_never_touches_the_gym_choice(self) -> None:
        """Reveals live in wGymChoice since 2026-10-09 (the gym choice).

        The lobby sync runs on every return, after routes too, so it must leave
        the latched pair and its reveal alone, with and without a new badge.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        latched = 0x80 | 0x40 | (6 << 3) | 4     # doors 4/6, door 2 revealed
        h.write8("wGymChoice", latched)
        self._seed(0)
        self._sync()
        self.assertEqual(h.read8("wGymChoice"), latched)
        self._seed(1 << 5)
        self._sync()
        self.assertEqual(h.read8("wGymChoice"), latched)

    def test_winning_a_badge_clears_the_gym_choice(self) -> None:
        """RogueAwardCurrentGymBadge: the next gym cycle latches a fresh pair,
        so a reveal covers the gym it was bought for and no further."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        h.write8("wObtainedBadges", 0)
        h.write8("wRogueCurGymBadgeMask", 1 << 6)
        h.write8("wGymChoice", 0x80 | 0x40 | (6 << 3) | 4)
        h.park_before_hijack()
        h.call_routine("RogueAwardCurrentGymBadge")
        self.assertEqual(h.read8("wObtainedBadges"), 1 << 6)
        self.assertEqual(h.read8("wGymChoice"), 0)

    def test_a_rolled_lineup_overrides_the_kanto_default(self) -> None:
        """Phase 7's contract, proven now so Phase 7 only has to roll the array.

        _PickNextGym picks a random unset BADGE BIT and Phase 7 maps that bit
        through wRunGymLineup, so badge bit 3 must resolve to whoever the lineup
        put at index 3 - here Morty, not Erika.
        """
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        self._seed(0)
        self._sync()
        self._seed(1 << 3, lineup={3: self.classes["MORTY"]})
        slots = self._sync()
        self.assertEqual(slots[0], self.classes["MORTY"])
        self.assertEqual(slots[1:], [0] * (NUM_BADGES - 1))


class UnknownBlockContractTest(unittest.TestCase):
    """CARD_BLOCK_UNKNOWN is a block of its own, holding real "?" art.

    It used to be GIOVANNI's block, which worked for free because his vanilla
    face IS the "?" glyph. The next-gym reveal separated the two: a queued
    Giovanni would otherwise draw the same thing as an unknown slot.
    """

    def test_unknown_block_is_not_any_leaders_block(self) -> None:
        """The whole point of the split; folding it back in is the regression."""
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        unknown = constants["CARD_BLOCK_UNKNOWN"]
        self.assertGreaterEqual(unknown, constants["NUM_CARD_LEADERS"])
        self.assertLess(unknown, constants["NUM_CARD_BLOCKS"])

        # The resolver's scan is bounded by NUM_CARD_LEADERS, so no class may
        # resolve to the "?" block by landing at that index in the table.
        image = Image("pokered")
        start = image.offset("CardLeaderClasses")
        end = image.offset("CardLeaderClassesEnd")
        self.assertEqual(end - start, constants["NUM_CARD_LEADERS"])
        self.assertLess(
            constants["NUM_CARD_LEADERS"],
            constants["NUM_CARD_BLOCKS"],
            "the sheet must carry one more block than there are leaders",
        )

    def test_giovanni_keeps_a_leader_block_of_his_own(self) -> None:
        """So real portrait art has somewhere to go without touching the '?'."""
        classes = parse_trainer_class_indexes(TRAINER_CONSTANTS)
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        image = Image("pokered")
        start = image.offset("CardLeaderClasses")
        end = image.offset("CardLeaderClassesEnd")
        blocks = list(image.rom[start:end])
        self.assertIn(classes["GIOVANNI"], blocks)
        self.assertNotEqual(
            blocks.index(classes["GIOVANNI"]), constants["CARD_BLOCK_UNKNOWN"]
        )

    def test_unknown_blocks_art_is_the_glyph_in_both_halves(self) -> None:
        """Guard against pointing the '?' at a blank or half-built block.

        Both halves, deliberately: the badge half is reachable when a recorded
        class is missing from CardLeaderClasses, and that slot is earned, so
        DrawBadges draws the badge. A "?" there beats a spurious Earth Badge.
        """
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        block = constants["CARD_BLOCK_UNKNOWN"]
        stride = constants["CARD_TILES_PER_LEADER"] * 16
        art = (REPO_ROOT / "gfx" / "trainer_card" / "badges.2bpp").read_bytes()
        self.assertEqual(art, art[:constants["NUM_CARD_BLOCKS"] * stride])
        base = block * stride
        face = art[base:base + stride // 2]
        badge = art[base + stride // 2:base + stride]
        self.assertGreater(
            len(set(face)), 1, "the '?' block's face half is blank"
        )
        self.assertEqual(face, badge)


class LeaderNameArtTest(unittest.TestCase):
    """The name sheet is addressed by the same block index as the badge sheet."""

    def test_sheet_has_one_strip_per_block(self) -> None:
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        art = (REPO_ROOT / "gfx" / "trainer_card" / "leader_names.2bpp").read_bytes()
        self.assertEqual(
            len(art),
            constants["NUM_CARD_BLOCKS"] * constants["CARD_NAME_TILES"] * 16,
            "leader_names.png and badges.png disagree on the block count; "
            "re-run tools/make_leader_names.py",
        )

    def test_the_unknown_blocks_strip_is_blank(self) -> None:
        """An unrevealed slot must not leak a name beside its question mark."""
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        stride = constants["CARD_NAME_TILES"] * 16
        art = (REPO_ROOT / "gfx" / "trainer_card" / "leader_names.2bpp").read_bytes()
        base = constants["CARD_BLOCK_UNKNOWN"] * stride
        self.assertEqual(set(art[base:base + stride]), {0})

    def test_every_leader_block_has_a_name(self) -> None:
        """A blank strip would render as empty space, not as an obvious bug."""
        constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        stride = constants["CARD_NAME_TILES"] * 16
        art = (REPO_ROOT / "gfx" / "trainer_card" / "leader_names.2bpp").read_bytes()
        for block in range(constants["NUM_CARD_LEADERS"]):
            with self.subTest(block=block, leader=EXPECTED_BLOCKS[block]):
                strip = art[block * stride:(block + 1) * stride]
                self.assertNotEqual(set(strip), {0}, "strip is blank")


class TrainerCardBlockChoiceSmokeTest(HarnessTestCase):
    """Which block RogueCardBlockForSlot picks for each of the eight slots.

    Read off hooks rather than returned values; see the module docstring.
    """

    def setUp(self) -> None:
        super().setUp()
        self.classes = parse_trainer_class_indexes(TRAINER_CONSTANTS)
        self.constants = parse_rgbds_constants(TRAINER_CONSTANTS)
        self.maps = parse_map_constants(REPO_ROOT / "constants" / "map_constants.asm")

    def _blocks(
        self, badges: int, choice=None, gym_next: bool = True, lineup=None, entered=None
    ) -> list[int]:
        """Drive the real blit and return the block chosen for slots 0-7.

        choice = (door 1 slot, door 2 slot, revealed) is written to wGymChoice
        (latched); None leaves it unlatched. gym_next sets BIT_ROGUE_GYM_NEXT.
        entered = the gym map the player stands in (hCurMap), by name. None leaves
        the boot's own map, which is not a gym, as in the lobby.
        """
        h = self.harness
        assert h is not None
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        chosen: list[int] = []

        h.write8("wObtainedBadges", badges)
        flags = h.read8("wRogueFlagsBitfield") & 0xFE
        h.write8("wRogueFlagsBitfield", flags | (1 if gym_next else 0))
        if choice is None:
            h.write8("wGymChoice", 0)
        else:
            door1, door2, revealed = choice
            h.write8("wGymChoice", 0x80 | (0x40 if revealed else 0) | (door2 << 3) | door1)
        if entered is not None:
            h.write8("hCurMap", self.maps[entered])
        for index in range(NUM_BADGES):
            h.write8("wRunGymLineup", 0, offset=index)
        for index, value in (lineup or {}).items():
            h.write8("wRunGymLineup", value, offset=index)

        # Seed wBadgeSlotOrder to AGREE with wObtainedBadges, so the sync inside
        # the blit records nothing new and the slots under test are exact.
        recorded = [
            (lineup or {}).get(bit) or self.classes[EXPECTED_BLOCKS[bit]]
            for bit in range(NUM_BADGES)
            if badges & (1 << bit)
        ]
        for index in range(NUM_BADGES):
            value = recorded[index] if index < len(recorded) else 0
            h.write8("wBadgeSlotOrder", value, offset=index)

        h.hook_flag(
            "RogueCardBlockForSlot.found",
            lambda: chosen.append(h.pyboy.register_file.C),
        )
        h.hook_flag(
            "RogueCardBlockForSlot.unknown", lambda: chosen.append(unknown)
        )
        h.park_before_hijack()
        # DrawTrainerInfo runs the blit between DisableLCD and EnableLCD, and the
        # blit's own contract requires it. With the LCD on, the copy outlasts
        # VBlank and every VRAM write that falls in mode 3 is dropped, so what
        # the strips read back depended on where in the frame each byte landed:
        # door 2's strip came back as a mix of Sabrina's tiles and stale ones.
        lcdc = h.pyboy.memory[0xFF40]
        h.pyboy.memory[0xFF40] = lcdc & 0x7F
        try:
            h.call_routine("RogueBlitCardBadges")
        finally:
            h.pyboy.memory[0xFF40] = lcdc
        # A ninth hit is door 1's name strip resolve, a tenth door 2's; each must
        # agree with the face it names.
        names = chosen[NUM_BADGES:]
        self.name_block = names[0] if names else None
        self.name_blocks = names
        return chosen[:NUM_BADGES]

    def _strip(self, block: int) -> bytes:
        """The ROM bytes of one leader's name strip (LeaderNameTileGraphics)."""
        h = self.harness
        assert h is not None
        bank, address = h.symbols.get("LeaderNameTileGraphics")
        size = self.constants["CARD_NAME_TILES"] * 16
        start = bank * 0x4000 + (address - 0x4000) + block * size
        return h.rom_path.read_bytes()[start : start + size]

    def _vram_strip(self, tile: int) -> bytes:
        h = self.harness
        assert h is not None
        start = 0x9000 + tile * 16
        return bytes(h.pyboy.memory[start : start + self.constants["CARD_NAME_TILES"] * 16])

    def _drawn_name_cells(self) -> dict[int, list[int]]:
        """Run RogueCardRevealedSlotForDraw against a blank badge area and return,
        per slot, the three name-column tiles it left in wTileMap (non-blank only)."""
        h = self.harness
        assert h is not None
        width = 20
        cells = {}
        for slot in range(NUM_BADGES):
            row = 11 if slot < 4 else 14
            cells[slot] = row * width + 3 + 4 * (slot & 3)
        for offset in cells.values():
            for i in range(3):
                h.write8("wTileMap", 0x7F, offset=offset + i)
        # call_routine does not hand back the routine's registers, so door 1's
        # slot (returned in e) is read where it is found: the LAST first-empty
        # resolve is RogueCardRevealedSlot's, after the door-2 test's own.
        found: list[int] = []
        h.hook_flag("RogueCardFirstEmptySlot.found",
                    lambda: found.append(h.pyboy.register_file.C))
        h.park_before_hijack()
        h.call_routine("RogueCardRevealedSlotForDraw")
        self.door1_slot = found[-1] if found else None
        drawn = {}
        for slot, offset in cells.items():
            tiles = [h.read8("wTileMap", offset=offset + i) for i in range(3)]
            if tiles != [0x7F] * 3:
                drawn[slot] = tiles
        return drawn

    def block(self, name: str) -> int:
        return EXPECTED_BLOCKS.index(name)

    def test_every_unearned_slot_draws_the_question_mark(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(self._blocks(badges=0), [unknown] * NUM_BADGES)

    def test_earned_slots_keep_their_leader_and_the_rest_stay_hidden(self) -> None:
        """Sabrina beaten first: her block in slot 0, seven question marks."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=1 << 5),
            [self.block("SABRINA")] + [unknown] * (NUM_BADGES - 1),
        )

    def test_door_1s_gym_shows_in_the_next_slot(self) -> None:
        """Door 1 of a pair is always revealed: Erika (slot 3) behind door 1,
        Sabrina (slot 5) hidden behind door 2. One face, named Erika."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=0, choice=(3, 5, False)),
            [self.block("ERIKA")] + [unknown] * (NUM_BADGES - 1),
        )
        self.assertEqual(self.name_block, self.block("ERIKA"))

    def test_door_2s_gym_takes_the_next_slot_once_entered(self) -> None:
        """Misty (slot 1) behind door 1, Erika (slot 3) hidden behind door 2, and
        the player walked through door 2: the card shows and names Erika, the
        leader being faced, rather than door 1's Misty."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=0, choice=(1, 3, False), entered="CELADON_GYM"),
            [self.block("ERIKA")] + [unknown] * (NUM_BADGES - 1),
        )
        self.assertEqual(self.name_blocks, [self.block("ERIKA")])
        self.assertEqual(self._drawn_name_cells(), {})
        self.assertEqual(self.door1_slot, 0)

    def test_entered_door_2_uses_the_rolled_gym_after_a_win(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        blocks = self._blocks(
            badges=1, choice=(1, 3, False), lineup={3: self.classes["MORTY"]},
            entered="ECRUTEAK_GYM",
        )
        self.assertEqual(blocks[:3], [
            self.block("BROCK"), self.block("MORTY"), self.constants["CARD_BLOCK_UNKNOWN"]
        ])
        self.assertEqual(self.name_blocks, [self.block("MORTY")])
        self.assertEqual(self._drawn_name_cells(), {})
        self.assertEqual(self.door1_slot, 1)

    def test_door_1s_gym_moves_behind_an_entered_door_2(self) -> None:
        """Door 2 revealed and entered: the faced gym (Erika) leads, and door 1's
        gym (Misty) follows in the next slot, as the other door of the pair."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=0, choice=(1, 3, True), entered="CELADON_GYM"),
            [self.block("ERIKA"), self.block("MISTY")] + [unknown] * (NUM_BADGES - 2),
        )
        self.assertEqual(self.name_blocks, [self.block("ERIKA"), self.block("MISTY")])

    def test_door_1s_gym_keeps_the_next_slot_when_entered(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=0, choice=(1, 3, False), entered="CERULEAN_GYM"),
            [self.block("MISTY")] + [unknown] * (NUM_BADGES - 1),
        )
        self.assertEqual(self.name_blocks, [self.block("MISTY")])

    def test_a_paid_reveal_shows_door_2s_gym_in_the_following_slot(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=0, choice=(3, 5, True)),
            [self.block("ERIKA"), self.block("SABRINA")] + [unknown] * (NUM_BADGES - 2),
        )
        # Both doors named (2026-11-18): door 1's strip, then door 2's.
        self.assertEqual(self.name_blocks, [self.block("ERIKA"), self.block("SABRINA")])

    def test_both_revealed_names_reach_vram_and_the_screen(self) -> None:
        """Door 2 revealed: Sabrina's strip lands at CARD_NAME2_VRAM_TILE beside
        Erika's at CARD_NAME_VRAM_TILE, and the draw step points slot 1's name
        cell at it while DrawBadges' own countdown still names slot 0."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        first = self.constants["CARD_NAME_VRAM_TILE"]
        second = self.constants["CARD_NAME_VRAM_TILE"] + self.constants["CARD_NAME_TILES"]
        self._blocks(badges=0, choice=(3, 5, True))
        self.assertEqual(self._vram_strip(first), self._strip(self.block("ERIKA")))
        self.assertEqual(self._vram_strip(second), self._strip(self.block("SABRINA")))
        self.assertEqual(self._drawn_name_cells(), {1: [second, second + 1, second + 2]})
        self.assertEqual(self.door1_slot, 0, "door 1's slot for DrawBadges")

    def test_an_unrevealed_door_2_draws_and_blits_no_second_name(self) -> None:
        """Door 2 still hidden: one strip blitted, and no extra name cell written,
        so the second strip's tiles are never left showing a stale leader."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        self._blocks(badges=0, choice=(3, 5, False))
        self.assertEqual(self.name_blocks, [self.block("ERIKA")])
        self.assertEqual(self._drawn_name_cells(), {})

    def test_the_single_last_door_gets_exactly_one_name(self) -> None:
        """One gym left (Koga): revealed, it is named once, never as a door 2."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        badges = 0xFF & ~(1 << 4)
        self._blocks(badges=badges, choice=(4, 4, True))
        self.assertEqual(self.name_blocks, [self.block("KOGA")])
        self.assertEqual(self._drawn_name_cells(), {})

    def test_door_2_name_follows_earned_badges_onto_the_second_row(self) -> None:
        """Three badges earned: door 1 names slot 3, door 2 slot 4, which is the
        first cell of the second badge row."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        second = self.constants["CARD_NAME_VRAM_TILE"] + self.constants["CARD_NAME_TILES"]
        self._blocks(badges=(1 << 0) | (1 << 1) | (1 << 2), choice=(3, 5, True))
        self.assertEqual(self._drawn_name_cells(), {4: [second, second + 1, second + 2]})
        self.assertEqual(self.door1_slot, 3)

    def test_only_the_final_single_door_starts_hidden(self) -> None:
        """Only gym 8 needs foresight to show its portrait and name."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        for badges, card_slot in ((0b00000111, 3), (0b11001111, 6), (0b11101111, 7)):
            for revealed in (False, True):
                with self.subTest(card_slot=card_slot, revealed=revealed):
                    blocks = self._blocks(badges=badges, choice=(4, 4, revealed))
                    if card_slot == 7 and not revealed:
                        self.assertEqual(blocks[card_slot], self.constants["CARD_BLOCK_UNKNOWN"])
                        self.assertEqual(self.name_blocks, [])
                        continue
                    self.assertEqual(blocks[card_slot], self.block("KOGA"))
                    self.assertEqual(self.name_blocks, [self.block("KOGA")])

    def test_nothing_names_a_leader_when_nothing_is_revealed(self) -> None:
        """No reveal means no name blit at all, so no name can linger in VRAM."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        self._blocks(badges=1 << 5)
        self.assertIsNone(self.name_block)
        self._blocks(badges=0, choice=(3, 5, True), gym_next=False)
        self.assertIsNone(self.name_block)

    def test_reveal_lands_on_the_next_slot_not_the_badge_bit(self) -> None:
        """Two badges earned, so door 1's gym belongs in slot 2 (and door 2's in
        slot 3) whatever their badge bits (4 and 6). Slots 0-1 come back in badge
        bit order because _blocks seeds the array cold; see
        test_slots_fill_in_defeat_order_not_badge_bit_order for defeat order."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        blocks = self._blocks(badges=(1 << 5) | (1 << 1), choice=(4, 6, True))
        self.assertEqual(
            blocks[:4],
            [self.block("MISTY"), self.block("SABRINA"), self.block("KOGA"), self.block("BLAINE")],
        )
        self.assertEqual(blocks[4:], [unknown] * (NUM_BADGES - 4))

    def test_nothing_is_revealed_while_a_route_is_queued(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(
            self._blocks(badges=0, choice=(3, 5, True), gym_next=False),
            [unknown] * NUM_BADGES,
        )

    def test_reveal_follows_a_rolled_lineup(self) -> None:
        """MORTY in lineup slot 3: door 1 on slot 3 must reveal Morty."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        blocks = self._blocks(badges=0, choice=(3, 5, False), lineup={3: self.classes["MORTY"]})
        self.assertEqual(blocks[0], self.block("MORTY"))

    def test_shuffled_kanto_leader_reveals_the_slot_holding_him(self) -> None:
        """Brock in slot 1, Falkner in slot 0: door 1 on slot 1 reveals BROCK."""
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        blocks = self._blocks(
            badges=0, choice=(1, 0, False),
            lineup={0: self.classes["FALKNER"], 1: self.classes["BROCK"]},
        )
        self.assertEqual(blocks[0], self.block("BROCK"))

    def test_an_unlatched_gym_visit_reveals_nothing(self) -> None:
        h = self.harness
        assert h is not None
        h.boot_fight2(seed=1)
        unknown = self.constants["CARD_BLOCK_UNKNOWN"]
        self.assertEqual(self._blocks(badges=0, choice=None), [unknown] * NUM_BADGES)


if __name__ == "__main__":
    unittest.main(verbosity=2)
