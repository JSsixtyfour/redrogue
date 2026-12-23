"""AI_OVERHAUL_PLAN.md follow-up F18: Phase 7 (fair play) had ZERO scenario
fixtures. It cannot get any through ai_scenarios.json either: as that phase's
own "honest, load-bearing finding" records, clearing AI_OMNISCIENT on T0/T1
currently has no observable effect on move SCORING at all - AIGetPlayerMoveN's
only consumer (AIPlayerWouldKO/AIHealWouldStillDie, ai_threat.asm) is reached
only through AI_THREAT (T3-only) or AIShouldSwitch's emergency trigger
(T2+), which were omniscient until 2026-09-29. Since then no tier is: every
tier reads the per-party-member revealed mask plus a visible-type guess, and
omniscience is the per-class AIOmniscientClasses opt-in (FINAL_AI). Before
that change there was no board where a
score-array assertion could distinguish "fair play worked" from "fair play is
wired up but nothing reads it yet". The mechanism itself has to be tested
directly against the routine, which is what this file does.

AIGetPlayerMoveN takes its slot argument in `a`, which makes it a genuinely
different testing problem from everything else in this backfill: `a` cannot
survive Bankswitch's own first instruction (`ldh a, [hLoadedROMBank]`)
inbound, so call_routine's normal ROMX path (which always routes through
Bankswitch) would destroy the argument before the routine's own first
instruction ever runs - the exact reason this routine cannot be farcalled in
real gameplay either (see its own header, ai_accessors.asm). Verified the same
way it was originally verified when Phase 7 shipped: map the target bank
directly (mirroring call_routine's own bank-restore step) and jump straight
to the routine, bypassing Bankswitch entirely, then hook the routine's own
`.exit` label (kept in the shipped file for exactly this) to capture `a`
before the `ret` that would otherwise carry it back into a caller context
this test does not have.
"""

from __future__ import annotations

import io
from pathlib import Path
import unittest

from harness import RedRogueHarness
from source_constants import (
    parse_rgbds_constants,
    parse_trainer_constants,
)


REPO_ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = Path(__file__).resolve().parent / "artifacts"


def call_a_preserving(harness: RedRogueHarness, label: str, a_value: int) -> int:
    """Invokes a ROMX routine that takes its argument in `a`, bypassing the
    farcall/call_routine machinery that would destroy it inbound. Returns the
    value of `a` at the routine's own `.exit` label, then restores emulator
    state - the whole call is a side-effect-free probe, like
    probe_routine_until, not a normal call_routine completion.
    """
    harness.park_before_hijack()
    baseline = io.BytesIO()
    harness.save_state(baseline)
    bank, address = harness.symbols.get(label)
    exit_bank, exit_address = harness.symbols.get(f"{label}.exit")
    result: dict[str, int] = {}

    def capture(_context) -> None:
        result["a"] = harness.pyboy.register_file.A

    harness.pyboy.hook_register(exit_bank, exit_address, capture, None)
    try:
        # A return-address sentinel MUST be on the stack before the hijack,
        # matching probe_routine_until's own convention - without it, the
        # routine's own `ret` after .exit pops whatever garbage happens to be
        # on the stack from the parked VBlank context and jumps there, which
        # can burn the rest of the current tick() frame churning through
        # unrelated memory-as-instructions before PyBoy ever returns control
        # (confirmed: the hook fires correctly and instantly either way, but
        # omitting this sentinel made a single tick() call hang for the full
        # 30-second watchdog in the script that found this bug).
        return_address = 0x3FFF
        stack_pointer = (harness.pyboy.register_file.SP - 2) & 0xFFFF
        harness.pyboy.memory[stack_pointer] = return_address & 0xFF
        harness.pyboy.memory[stack_pointer + 1] = return_address >> 8
        harness.pyboy.register_file.SP = stack_pointer
        harness.pyboy.memory[0x2000] = bank
        harness.write8("hLoadedROMBank", bank)
        harness.pyboy.register_file.A = a_value
        harness.pyboy.register_file.PC = address
        harness.wait_until(lambda: "a" in result, f"{label}.exit", limit=300)
    finally:
        harness.pyboy.hook_deregister(exit_bank, exit_address)
        harness.load_state(baseline)
    return result["a"]


class AIGetPlayerMoveNTest(unittest.TestCase):
    """E1 (2026-11-18): a guessed slot holds the strongest move of its type the species can
    carry by its level and the run's TM ceiling (data/battle/ai_guess_learnset_*.asm). With no
    badges the ceiling is 1 (Poke/Great Ball TMs). L50 Snorlax: Hyper Beam (learned at 50
    since the 2026-11-19 learnset revision; Double-Edge at 46); L50 Persian: Hyper Beam
    (learned at 50)."""
    harness: RedRogueHarness | None = None
    SNORLAX_GUESS = "HYPER_BEAM"

    def setUp(self) -> None:
        self.harness = RedRogueHarness(REPO_ROOT, ARTIFACTS)
        self.species = parse_rgbds_constants(
            REPO_ROOT / "constants" / "pokemon_constants.asm"
        )
        self.moves = parse_rgbds_constants(
            REPO_ROOT / "constants" / "move_constants.asm"
        )
        self.trainers = parse_trainer_constants(
            REPO_ROOT / "constants" / "trainer_constants.asm"
        )

    def tearDown(self) -> None:
        if self.harness is not None:
            self.harness.close()

    def mon(self, species: str, moves: list[str]) -> dict[str, object]:
        return {
            "species": self.species[species],
            "level": 50,
            "moves": [self.moves[name] for name in moves],
        }

    def boot(self, ai_tier: int, player_moves: list[str]) -> None:
        assert self.harness is not None
        self.harness.inject_fight2_spec(
            [self.mon("SNORLAX", player_moves)],
            [self.mon("RATTATA", ["TACKLE"])],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=ai_tier,
        )
        self.harness.boot_fight2(seed=1)

    def prime_seen_moves(self, slots: list[int], party_slot: int = 0) -> None:
        """Mark move slots revealed for one player party member, clearing the
        rest of wAISeenPlayerMoveMask - the sparse state AIGetPlayerMoveN's
        fair-play branch must handle correctly."""
        assert self.harness is not None
        self.harness.reveal_player_moves(party_slot, slots, clear=True)

    def test_fair_play_tier_reads_only_revealed_moves(self) -> None:
        # The revealed set is sparse - slot 1 revealed (GROWL), slot 0 not.
        # Unseen slot 0 returns the visible-type guess (Snorlax is Normal ->
        # its learnset's best, SNORLAX_GUESS), never the real unrevealed TACKLE;
        # unseen slot 2 has no guess at all.
        assert self.harness is not None
        self.boot(ai_tier=1, player_moves=["TACKLE", "GROWL", "SPLASH"])
        growl = self.moves["GROWL"]
        self.prime_seen_moves([1])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 0),
                         self.moves[self.SNORLAX_GUESS])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1), growl)

    def test_top_tier_is_fair_play_too(self) -> None:
        # 2026-09-29: T3 lost omniscience. Identical revealed-mask state as the
        # test above must give identical answers - the real unrevealed SPLASH
        # in slot 2 stays hidden.
        assert self.harness is not None
        self.boot(ai_tier=3, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.prime_seen_moves([1])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 0),
                         self.moves[self.SNORLAX_GUESS])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1),
                         self.moves["GROWL"])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 2), 0)

    def test_t0_is_also_fair_play(self) -> None:
        # Nothing revealed: only the type guess for slot 0 (mono-Normal gets
        # no second guess in slot 1), and the real moves stay hidden.
        assert self.harness is not None
        self.boot(ai_tier=0, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.prime_seen_moves([])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 0),
                         self.moves[self.SNORLAX_GUESS])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1), 0)

    def menu_swap(self, first: int, second: int) -> None:
        """What SwapMovesInMenu does to the moves, then its AI hook (1-based)."""
        assert self.harness is not None
        h = self.harness
        moves = h.read_bytes("wBattleMonMoves", 4)
        moves[first - 1], moves[second - 1] = moves[second - 1], moves[first - 1]
        for index, move in enumerate(moves):
            h.write8("wBattleMonMoves", move, offset=index)
        h.write8("wMenuItemToSwap", first)
        h.write8("hCurrentMenuItem", second)
        h.park_before_hijack()
        h.call_routine("AISwapRevealedMoveSlots")

    def test_move_reorder_keeps_the_revealed_move_known(self) -> None:
        # Codex follow-up R2: reveal Tackle in slot 0, then swap slots 1<->2 in
        # the battle menu. Tackle (now slot 1) stays known; Growl, which moved
        # into slot 0 unseen, must not become known.
        assert self.harness is not None
        self.boot(ai_tier=1, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.prime_seen_moves([0])
        self.menu_swap(1, 2)
        self.assertEqual(self.harness.revealed_player_moves(0), [1])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1),
                         self.moves["TACKLE"])

    def test_move_reorder_of_two_revealed_moves_changes_nothing(self) -> None:
        assert self.harness is not None
        self.boot(ai_tier=1, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.prime_seen_moves([0, 1])
        self.menu_swap(1, 2)
        self.assertEqual(self.harness.revealed_player_moves(0), [0, 1])

    def test_move_reorder_on_an_odd_party_slot_leaves_the_neighbour_alone(self) -> None:
        assert self.harness is not None
        self.boot(ai_tier=1, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.harness.reveal_player_moves(0, [2], clear=True)
        self.harness.reveal_player_moves(1, [0])
        self.harness.write8("wPlayerMonNumber", 1)
        self.menu_swap(1, 3)
        self.assertEqual(self.harness.revealed_player_moves(1), [2])
        self.assertEqual(self.harness.revealed_player_moves(0), [2])

    def test_dual_type_guesses_one_move_per_visible_type(self) -> None:
        # Charizard (Fire/Flying) at 50: Flamethrower (38) for Fire, Wing Attack (36)
        # for Flying. Fire Blast is a Master Ball TM, above the no-badge ceiling.
        assert self.harness is not None
        self.boot_player("CHARIZARD", 50, ["SPLASH", "GROWL"], [])
        self.assertEqual(self.believed(), self.ids("FLAMETHROWER", "WING_ATTACK", "", ""))

    def test_a_type_the_species_cannot_attack_with_gets_no_guess(self) -> None:
        # E1: Gyarados (Water/Flying) learns no damaging Flying move here (Fly is two-turn,
        # excluded), so only the Water slot is guessed. The old type table feared Drill Peck.
        self.boot_player("GYARADOS", 50, ["SPLASH", "GROWL", "LEER"], [])
        self.assertEqual(self.believed(), self.ids("HYDRO_PUMP", "", "", ""))

    def badges(self, count: int) -> None:
        assert self.harness is not None
        self.harness.write8("wObtainedBadges", (1 << count) - 1)

    def test_tm_ceiling_rises_with_badges(self) -> None:
        # Starmie at 45 (Hydro Pump comes at 47): with no badges only Great Ball TMs count,
        # so Waterfall; at AI_GUESS_MASTER_BADGES (3) the Master Ball TM Surf is presumed.
        self.boot_player("STARMIE", 45, ["SPLASH", "GROWL"], [])
        self.badges(2)
        self.assertEqual(self.believed()[0], self.moves["WATERFALL"])
        self.badges(3)
        self.assertEqual(self.believed()[0], self.moves["SURF"])

    def test_level_up_moves_need_no_ceiling(self) -> None:
        # Past its learn level Hydro Pump is presumed with no badges at all.
        self.boot_player("STARMIE", 47, ["SPLASH", "GROWL"], [])
        self.badges(0)
        self.assertEqual(self.believed()[0], self.moves["HYDRO_PUMP"])

    def test_empty_slot_gets_no_guess(self) -> None:
        # A one-move Gyarados must not carry a phantom slot-1 attack forever.
        assert self.harness is not None
        self.harness.inject_fight2_spec(
            [{"species": self.species["GYARADOS"], "level": 50,
              "moves": [self.moves["SPLASH"]]}],
            [self.mon("RATTATA", ["TACKLE"])],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=3,
        )
        self.harness.boot_fight2(seed=1)
        self.prime_seen_moves([])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1), 0)

    def boot_player(self, species: str, level: int, moves: list[str], revealed: list[int]) -> None:
        assert self.harness is not None
        self.harness.inject_fight2_spec(
            [{"species": self.species[species], "level": level,
              "moves": [self.moves[m] for m in moves]}],
            [self.mon("RATTATA", ["TACKLE"])],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=3,
        )
        self.harness.boot_fight2(seed=1)
        self.prime_seen_moves(revealed)

    def believed(self) -> list[int]:
        assert self.harness is not None
        return [call_a_preserving(self.harness, "AIGetPlayerMoveN", slot) for slot in range(4)]

    def ids(self, *names: str) -> list[int]:
        return [self.moves[name] if name else 0 for name in names]

    def test_off_type_reveal_keeps_the_guess(self) -> None:
        # The Erika board: Mr. Mime showed Thunderbolt in slot 0. Showing an
        # off-type move says nothing about Psychic, so the next unrevealed slot
        # still holds the guess, not the real Fire Punch.
        self.boot_player("MR_MIME", 50, ["THUNDERBOLT", "FIRE_PUNCH", "BARRIER", "LIGHT_SCREEN"], [0])
        self.assertEqual(self.believed(), self.ids("THUNDERBOLT", "PSYCHIC_M", "", ""))

    def test_guess_skips_a_revealed_earlier_slot(self) -> None:
        # Slots 0 and 2 shown, both off type: slot 1 takes the guess, slot 3 nothing.
        self.boot_player("MR_MIME", 50, ["THUNDERBOLT", "FIRE_PUNCH", "ICE_PUNCH", "BARRIER"], [0, 2])
        self.assertEqual(self.believed(), self.ids("THUNDERBOLT", "PSYCHIC_M", "ICE_PUNCH", ""))

    def test_revealed_stab_ends_the_guess(self) -> None:
        # Confusion shows a Psychic move, however weak: no guess on top of it.
        self.boot_player("MR_MIME", 50, ["CONFUSION", "THUNDERBOLT", "BARRIER", "LIGHT_SCREEN"], [0])
        self.assertEqual(self.believed(), self.ids("CONFUSION", "", "", ""))

    def test_revealed_status_move_of_the_type_keeps_the_guess(self) -> None:
        # Hypnosis is Psychic-type but deals no damage, so it is no substitute.
        self.boot_player("MR_MIME", 50, ["HYPNOSIS", "THUNDERBOLT", "BARRIER", "LIGHT_SCREEN"], [0])
        self.assertEqual(self.believed(), self.ids("HYPNOSIS", "PSYCHIC_M", "", ""))

    def test_fully_revealed_moveset_has_no_guess(self) -> None:
        moves = ["THUNDERBOLT", "FIRE_PUNCH", "ICE_PUNCH", "BARRIER"]
        self.boot_player("MR_MIME", 50, moves, [0, 1, 2, 3])
        self.assertEqual(self.believed(), self.ids(*moves))

    def test_dual_type_keeps_both_guesses_past_an_off_type_reveal(self) -> None:
        self.boot_player("CHARIZARD", 50, ["MEGA_PUNCH", "GROWL", "LEER"], [0])
        self.assertEqual(self.believed(), self.ids("MEGA_PUNCH", "FLAMETHROWER", "WING_ATTACK", ""))

    def test_dual_type_strikes_only_the_revealed_type(self) -> None:
        # Slot 0 shows Fire, so the first unrevealed slot holds the Flying guess.
        self.boot_player("CHARIZARD", 50, ["EMBER", "GROWL"], [0])
        self.assertEqual(self.believed(), self.ids("EMBER", "WING_ATTACK", "", ""))

    def test_low_level_assumes_an_early_tm(self) -> None:
        # Squirtle at 10 has Bubble (9) and learns Water Gun at 14, but Water Gun is also
        # an early TM, so the stronger move is presumed (tables rebuilt 2026-12-23).
        self.boot_player("SQUIRTLE", 10, ["TACKLE", "TAIL_WHIP"], [])
        self.assertEqual(self.believed(), self.ids("WATER_GUN", "", "", ""))

    def test_level_gate_boundary(self) -> None:
        # Mr. Mime learns Psychic at 39: at 38 its best Psychic move is Psybeam (28).
        self.boot_player("MR_MIME", 38, ["BARRIER"], [])
        self.assertEqual(self.believed(), self.ids("PSYBEAM", "", "", ""))

    def test_level_gate_opens_at_the_learn_level(self) -> None:
        self.boot_player("MR_MIME", 39, ["BARRIER"], [])
        self.assertEqual(self.believed(), self.ids("PSYCHIC_M", "", "", ""))

    # --- CP3 (2026-11-12): the high-crit move a species learns by level-up ----
    def test_crit_guess_takes_the_slot_after_the_stab_guess(self) -> None:
        # Persian (mono Normal, Slash at 34): slot 0 holds the STAB guess, slot 1
        # the crit move. Nothing beyond that.
        self.boot_player("PERSIAN", 50, ["TACKLE", "GROWL", "LEER", "SPLASH"], [])
        self.assertEqual(self.believed(), self.ids("HYPER_BEAM", "SLASH", "", ""))

    def test_crit_guess_waits_for_the_learn_level(self) -> None:
        self.boot_player("PERSIAN", 33, ["TACKLE", "GROWL", "LEER", "SPLASH"], [])
        assert self.harness is not None
        self.assertEqual(self.believed()[1], 0)
        self.harness.write8("wBattleMonLevel", 34)
        self.assertEqual(self.believed()[1], self.moves["SLASH"])

    def test_crit_guess_comes_after_both_stab_guesses(self) -> None:
        # Charizard (Fire/Flying) at 50: slot 0 Fire, slot 1 Flying, slot 2 Slash.
        self.boot_player("CHARIZARD", 50, ["GROWL", "LEER", "SPLASH", "SMOKESCREEN"], [])
        believed = self.believed()
        self.assertEqual(believed[2], self.moves["SLASH"])
        self.assertEqual(believed[3], 0)
        self.assertNotIn(self.moves["SLASH"], believed[:2])

    def test_a_revealed_stab_move_frees_a_slot_for_the_crit_guess(self) -> None:
        # Persian showed Tackle (Normal): no STAB guess is left, so slot 1 is Slash.
        self.boot_player("PERSIAN", 50, ["TACKLE", "GROWL", "LEER", "SPLASH"], [0])
        self.assertEqual(self.believed(), self.ids("TACKLE", "SLASH", "", ""))

    def test_a_species_without_a_high_crit_move_gets_no_crit_guess(self) -> None:
        self.boot_player("SNORLAX", 50, ["TACKLE", "GROWL", "LEER", "SPLASH"], [])
        self.assertEqual(self.believed(), self.ids(self.SNORLAX_GUESS, "", "", ""))

    def test_empty_slots_get_no_crit_guess(self) -> None:
        self.boot_player("PERSIAN", 50, ["TACKLE"], [])
        self.assertEqual(self.believed(), self.ids("HYPER_BEAM", "", "", ""))

    def test_revealed_moves_do_not_follow_a_player_switch(self) -> None:
        # Review F6 (2026-09-29): moves revealed by party member 0 must not be
        # reported for party member 1. The old slot-indexed buffer did.
        assert self.harness is not None
        self.boot(ai_tier=1, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.prime_seen_moves([0, 1], party_slot=0)
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1),
                         self.moves["GROWL"])
        self.harness.write8("wPlayerMonNumber", 1)
        # Member 1 revealed nothing: slot 0 is back to the type guess, and
        # member 0's GROWL does not carry over into slot 1.
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 0),
                         self.moves[self.SNORLAX_GUESS])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1), 0)
        self.harness.reveal_player_moves(1, [0])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 0),
                         self.moves["TACKLE"])
        # Switching member 0 back in: what it revealed earlier is still known
        # (the mask is per party slot and cleared only at battle start).
        self.harness.write8("wPlayerMonNumber", 0)
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1),
                         self.moves["GROWL"])


    def test_a_transformed_mons_copied_moves_are_known(self) -> None:
        # They are a copy of one of the AI's own mons' moves: nothing to guess.
        assert self.harness is not None
        self.boot(ai_tier=1, player_moves=["TACKLE", "GROWL", "SPLASH"])
        self.prime_seen_moves([])
        self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", 1), 0)
        self.harness.write8("wPlayerBattleStatus3", 1 << 3)  # TRANSFORMED
        for slot, name in enumerate(("TACKLE", "GROWL", "SPLASH")):
            self.assertEqual(call_a_preserving(self.harness, "AIGetPlayerMoveN", slot), self.moves[name])


class AITrackSeenPlayerMoveTest(unittest.TestCase):
    harness: RedRogueHarness | None = None

    def setUp(self) -> None:
        self.harness = RedRogueHarness(REPO_ROOT, ARTIFACTS)
        self.species = parse_rgbds_constants(
            REPO_ROOT / "constants" / "pokemon_constants.asm"
        )
        self.moves = parse_rgbds_constants(
            REPO_ROOT / "constants" / "move_constants.asm"
        )
        self.trainers = parse_trainer_constants(
            REPO_ROOT / "constants" / "trainer_constants.asm"
        )

    def tearDown(self) -> None:
        if self.harness is not None:
            self.harness.close()

    def test_records_the_move_at_its_real_moveset_slot(self) -> None:
        # AITrackSeenPlayerMove takes no register input (reads
        # wPlayerSelectedMove directly), so it is safely callable via the
        # normal call_routine path unlike AIGetPlayerMoveN above.
        assert self.harness is not None
        self.harness.inject_fight2_spec(
            [{
                "species": self.species["SNORLAX"], "level": 50,
                "moves": [self.moves[name] for name in
                          ("TACKLE", "GROWL", "SPLASH", "BODY_SLAM")],
            }],
            [{"species": self.species["RATTATA"], "level": 50,
              "moves": [self.moves["TACKLE"]]}],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=1,
        )
        self.harness.boot_fight2(seed=1)
        splash = self.moves["SPLASH"]  # real moveset slot 2
        self.harness.write8("wPlayerSelectedMove", splash)
        self.harness.call_routine("AITrackSeenPlayerMove")
        self.assertEqual(self.harness.revealed_player_moves(0), [2],
                         "must land in slot 2, not slot 0")
        self.assertEqual(self.harness.read_bytes("wAISeenPlayerMoveMask", 4),
                         [0b0100, 0, 0, 0])
        # An odd party slot writes the high nibble of the same byte.
        self.harness.write8("wPlayerMonNumber", 1)
        self.harness.park_before_hijack()
        self.harness.call_routine("AITrackSeenPlayerMove")
        self.assertEqual(self.harness.revealed_player_moves(1), [2])
        self.assertEqual(self.harness.read_bytes("wAISeenPlayerMoveMask", 4),
                         [0b0100_0100, 0, 0, 0])

    def test_a_transformed_mon_marks_none_of_its_real_slots(self) -> None:
        # Transform's slots hold OUR mon's moves and revert on a switch: a bit set for one
        # would mark the real slot's move, which was never shown (2026-11-24).
        assert self.harness is not None
        h = self.harness
        h.inject_fight2_spec(
            [{"species": self.species["MEW"], "level": 50,
              "moves": [self.moves[n] for n in ("TRANSFORM", "PSYCHIC_M", "SURF", "THUNDERBOLT")]}],
            [{"species": self.species["RATTATA"], "level": 50, "moves": [self.moves["TACKLE"]]}],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=1)
        h.boot_fight2(seed=1)
        for status3, expected in ((1 << 3, []), (0, [2])):
            h.write8("wAISeenPlayerMoveMask", 0)
            h.write8("wPlayerBattleStatus3", status3)
            h.write8("wPlayerSelectedMove", self.moves["SURF"])
            h.park_before_hijack()
            h.call_routine("AITrackSeenPlayerMove")
            self.assertEqual(h.revealed_player_moves(0), expected, f"status3 {status3:#x}")

    def test_zero_selected_move_is_never_recorded(self) -> None:
        # wPlayerSelectedMove == 0 is never a real move (the old buffer's "nothing
        # revealed" sentinel - the routine must bail rather than ever writing
        # 0 as if it meant something was recorded there.
        assert self.harness is not None
        self.harness.inject_fight2_spec(
            [{"species": self.species["SNORLAX"], "level": 50,
              "moves": [self.moves["TACKLE"]]}],
            [{"species": self.species["RATTATA"], "level": 50,
              "moves": [self.moves["TACKLE"]]}],
            trainer_class=self.trainers["COOLTRAINER_M"], ai_tier=1,
        )
        self.harness.boot_fight2(seed=1)
        self.harness.write8("wPlayerSelectedMove", 0)
        self.harness.call_routine("AITrackSeenPlayerMove")
        recorded = self.harness.read_bytes("wAISeenPlayerMoveMask", 4)
        self.assertEqual(recorded, [0, 0, 0, 0])


if __name__ == "__main__":
    unittest.main(verbosity=2)
