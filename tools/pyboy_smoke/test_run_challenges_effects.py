"""Run challenge effects with NO witch accepted: each run bit alone must be enough.

Where a witch twin exists the effect code is shared (the run bit sits beside the
witch test), so these pin the new run-only sites and the run/witch stacking.
Runs inside isolated_routine_calls, which restores the machine on exit.
"""
from contextlib import contextmanager

from routine_session import isolated_routine_calls
from source_constants import parse_rgbds_constants
from test_smoke import HarnessTestCase, REPO_ROOT

RAM = parse_rgbds_constants(REPO_ROOT / "constants" / "ram_constants.asm")
ROUND_BATTLES = parse_rgbds_constants(REPO_ROOT / "constants" / "round_constants.asm")["ROUND_BATTLES"]
MOVES = parse_rgbds_constants(REPO_ROOT / "constants" / "move_constants.asm")
GROUPS = parse_rgbds_constants(REPO_ROOT / "constants" / "rogue_species_groups.asm")
TYPES = parse_rgbds_constants(REPO_ROOT / "constants" / "type_constants.asm")
TOGGLES = parse_rgbds_constants(REPO_ROOT / "constants" / "toggle_constants.asm")
TRANSFORMED = 1 << parse_rgbds_constants(REPO_ROOT / "constants" / "battle_constants.asm")["TRANSFORMED"]


def bcd_bytes(value: int) -> list[int]:
    digits = f"{value:06d}"
    return [int(digits[2 * i:2 * i + 2], 16) for i in range(3)]


def bcd_value(data: list[int]) -> int:
    return int("".join(f"{b:02x}" for b in data))


class RunChallengeEffectsTest(HarnessTestCase):
    def setUp(self) -> None:
        super().setUp()
        h = self.harness
        h.boot_to_lobby()
        self.session = isolated_routine_calls(h)
        self.session.__enter__()
        flags = h.read8("wRogueFlagsBitfield")
        h.write8("wRogueFlagsBitfield", flags & ~(1 << RAM["BIT_WITCH_ACCEPTED"]))
        self.choose()

    def tearDown(self) -> None:
        try:
            self.session.__exit__(None, None, None)
        finally:
            super().tearDown()

    def choose(self, *ids: int) -> None:
        mask = sum(1 << i for i in ids)
        self.harness.write8("wRunChallenges", mask & 0xFF)
        self.harness.write8("wRunChallenges", mask >> 8, offset=1)

    def test_less_money_takes_a_quarter_of_the_payout(self) -> None:
        h = self.harness
        for total in (0, 4, 7, 100, 1000, 2503, 99999):
            for on in (False, True):
                with self.subTest(total=total, on=on):
                    self.choose(*([RAM["RUN_CH_LESS_MONEY"]] if on else []))
                    h.write8("wMoneyMatchState", 0)
                    for i, b in enumerate(bcd_bytes(total)):
                        h.write8("wAmountMoneyWon", b, offset=i)
                    h.call_routine("WitchApplyMoneyEffects", limit=200000)
                    got = bcd_value(h.read_bytes("wAmountMoneyWon", 3))
                    self.assertEqual(got, total - total // 4 if on else total)

    def test_pricier_items_add_a_quarter_before_the_discount(self) -> None:
        h = self.harness
        discount = 1 << (RAM["PRIZE_CHEAP_ITEMS"] - 9)
        for earned in (False, True):
            h.write8("wWitchPrizesEarned", discount if earned else 0, offset=1)
            for on in (False, True):
                for total in (0, 3, 10, 250, 1500, 99999):
                    with self.subTest(earned=earned, on=on, total=total):
                        self.choose(*([RAM["RUN_CH_PRICIER_ITEMS"]] if on else []))
                        for i, b in enumerate(bcd_bytes(total)):
                            h.write8("hMoney", b, offset=i)
                        h.call_routine("RogueWitchDiscountBuyPrice")
                        want = total + total // 4 if on else total
                        if earned:
                            want -= want // 10
                        self.assertEqual(bcd_value(h.read_bytes("hMoney", 3)), want)

    def test_mart_buy_list_price_carries_pricier_items_and_the_discount(self) -> None:
        # The buy list, the quantity box, the quote and the payment all read the unit price
        # GetListEntryPrice leaves in hItemPrice, so the modifiers belong there. A sale lists
        # through ITEMLISTMENU and keeps the plain price; hMoney (the BCD work area) survives.
        h = self.harness
        lists = parse_rgbds_constants(REPO_ROOT / "constants" / "list_constants.asm")
        items = parse_rgbds_constants(REPO_ROOT / "constants" / "item_constants.asm")
        _, prices = h.symbols.get("ItemPrices")
        h.write8("wItemPrices", prices & 0xFF)
        h.write8("wItemPrices", prices >> 8, offset=1)
        cases = (("REVIVE", items["REVIVE"], 1500), ("SUPER_POTION", items["SUPER_POTION"], 450),
                 ("TM01", 0xC9, 4000))  # machine prices use a separate tier table
        discount = 1 << (RAM["PRIZE_CHEAP_ITEMS"] - 9)
        for earned in (False, True):
            h.write8("wWitchPrizesEarned", discount if earned else 0, offset=1)
            for on in (False, True):
                self.choose(*([RAM["RUN_CH_PRICIER_ITEMS"]] if on else []))
                for list_id in (lists["PRICEDITEMLISTMENU"], lists["ITEMLISTMENU"]):
                    for name, item, unit in cases:
                        with self.subTest(earned=earned, on=on, list_id=list_id, item=name):
                            h.write8("wListMenuID", list_id)
                            h.write8("wCurItem", item)
                            for i, b in enumerate(bcd_bytes(123456)):
                                h.write8("hMoney", b, offset=i)
                            h.call_routine("GetListEntryPrice")
                            want = unit
                            buying = list_id == lists["PRICEDITEMLISTMENU"]
                            if buying:
                                want = want + want // 4 if on else want
                                want = want - want // 10 if earned else want
                            self.assertEqual(bcd_value(h.read_bytes("hItemPrice", 3)), want)
                            self.assertEqual(bcd_value(h.read_bytes("hMoney", 3)), 123456)
                            # Sales switch to the same quantity box after selection.
                            h.write8("wListMenuID", lists["PRICEDITEMLISTMENU"])
                            h.write8("hHalveItemPrices", int(not buying))
                            qty = 1 if name == "TM01" else 3
                            h.write8("wItemQuantity", qty)
                            h.call_routine("CalculateItemQuantityPrice")
                            total = want * qty if buying else unit * qty // 2
                            self.assertEqual(bcd_value(h.read_bytes("hMoney", 3)), total)

    def test_turn_limit_counts_down_from_six_plus_round_beside_a_witch_party_limit(self) -> None:
        h = self.harness
        h.write8("wRogueFlagsBitfield", h.read8("wRogueFlagsBitfield") | (1 << RAM["BIT_WITCH_ACCEPTED"]))
        h.write8("wWitchChallenge", RAM["CHALLENGE_PARTY_LIMIT"])
        h.write8("wPartyLimit", 4)                    # the UNION a witch turn limit would overwrite
        self.choose(RAM["RUN_CH_TURN_LIMIT"])
        for rnd in (0, 1, 5, 8):
            with self.subTest(round=rnd):
                h.write8("wBattleCount", rnd * ROUND_BATTLES + 3)
                h.call_routine("WitchInitTurnLimit")
                self.assertEqual(h.read8("wRunTurnsLeft"), 6 + rnd)
                self.assertEqual(h.read8("wPartyLimit"), 4, "the witch's party limit was clobbered")
        # The countdown: every turn with turns left only decrements (no drain, no text).
        for left in (2, 1):
            h.write8("wLinkState", 0)
            h.write8("wRunTurnsLeft", left + 1)
            h.call_routine("HandleTurnLimitDrain", limit=200000)
            self.assertEqual(h.read8("wRunTurnsLeft"), left)
            self.assertEqual(h.read8("wPartyLimit"), 4)

    def test_full_parties_never_shrink_a_team(self) -> None:
        h = self.harness
        sizes = {False: set(), True: set()}
        h.write8("wMoneyMatchState", 0)
        for on in (False, True):
            self.choose(*([RAM["RUN_CH_FULL_PARTIES"]] if on else []))
            for seed in range(40):
                h.write8("wBattleCount", ROUND_BATTLES + 1)           # a normal route trainer
                h.write8("wEndlessDepth", 0)
                h.call_routine("RogueBattleRound")
                h.call_routine("GetRandRoster", limit=200000)
                sizes[on].add(h.read8("wEnemyPartyCount"))
                h.pyboy.memory[0xFF04] = seed & 0xFF                  # DIV: perturb the RNG a little
        self.assertGreater(len(sizes[False]), 1, "no shrink seen without the challenge; the test is vacuous")
        self.assertEqual(len(sizes[True]), 1, f"sizes with FULL PARTIES: {sorted(sizes[True])}")
        self.assertEqual(sizes[True], {max(sizes[False])})

    # Pattern for the effect tests below: set the run bit, provoke the effect through
    # the routine play runs, assert the measured value against the same call with
    # the bit off. Each must fail with its effect hook nopped (mutation check).

    def spend_pp(self, pp: int, *, turn: int = 0, slot: int = 2, party_pos: int = 1) -> tuple[int, int]:
        """DecrementPP for one use of `slot` by the side whose turn it is, both copies
        starting at `pp`; returns (battle copy, party struct) afterwards."""
        h = self.harness
        mon, party, index, selected, number = (
            ("wEnemyMonPP", "wEnemyMon1PP", "wEnemyMoveListIndex", "wEnemySelectedMove", "wEnemyMonPartyPos")
            if turn else
            ("wBattleMonPP", "wPartyMon1PP", "wPlayerMoveListIndex", "wPlayerSelectedMove", "wPlayerMonNumber"))
        stride = h.address("wPartyMon2") - h.address("wPartyMon1")
        h.write8(mon, pp, offset=slot)
        h.write8(party, pp, offset=party_pos * stride + slot)
        h.write8(index, slot)
        h.write8(selected, MOVES["TACKLE"])
        h.write8(number, party_pos)
        h.write8("hWhoseTurn", turn)
        h.write8("hIsInBattle", 2)
        de = h.address(selected)
        h.pyboy.register_file.D, h.pyboy.register_file.E = de >> 8, de & 0xFF
        h.call_routine("DecrementPP")
        return h.read8(mon, offset=slot), h.read8(party, offset=party_pos * stride + slot)

    def test_double_pp_burns_two_pp_from_both_copies(self) -> None:
        h = self.harness
        for label in ("wPlayerBattleStatus1", "wEnemyBattleStatus1"):
            for offset in range(3):
                h.write8(label, 0, offset=offset)
        # (start PP, want off, want on); bits 6-7 are PP Ups and must survive.
        cases = ((10, 9, 8), (2, 1, 0), (1, 0, 0), (0xC5, 0xC4, 0xC3), (0x41, 0x40, 0x40))
        for start, off, on_ in cases:
            for on in (False, True):
                with self.subTest(pp=hex(start), on=on):
                    self.choose(*([RAM["RUN_CH_DOUBLE_PP"]] if on else []))
                    want = on_ if on else off
                    self.assertEqual(self.spend_pp(start), (want, want))
        self.choose(RAM["RUN_CH_DOUBLE_PP"])
        with self.subTest("the enemy is not handicapped"):
            self.assertEqual(self.spend_pp(10, turn=1), (9, 9))
        with self.subTest("transformed: only the battle copy is spent"):
            h.write8("wPlayerBattleStatus3", TRANSFORMED)
            self.assertEqual(self.spend_pp(10), (8, 10))
            h.write8("wPlayerBattleStatus3", 0)

    def carry_after(self, label: str) -> bool:
        flags = self.harness.call_routine(label, capture=lambda h: h.pyboy.register_file.F)
        return bool(flags & 0x10)

    @contextmanager
    def hooked(self, label: str, callback):
        pyboy = self.harness.pyboy
        bank, address = self.harness.symbols.get(label)
        pyboy.hook_register(bank, address, callback, None)
        try:
            yield
        finally:
            pyboy.hook_deregister(bank, address)

    def test_slowed_halves_player_speed_and_the_ai_knows(self) -> None:
        h = self.harness
        h.write8("wLinkState", 0)
        for on in (False, True):
            for start, halved in ((800, 400), (301, 150), (1, 1)):
                with self.subTest(on=on, start=start):
                    self.choose(*([RAM["RUN_CH_SLOWED"]] if on else []))
                    h.write8("wBattleMonSpeed", start >> 8)
                    h.write8("wBattleMonSpeed", start & 0xFF, offset=1)
                    h.call_routine("HalvePlayerSpeedIfSluggish")
                    got = int.from_bytes(bytes(h.read_bytes("wBattleMonSpeed", 2)), "big")
                    self.assertEqual(got, halved if on else start)
                    self.assertEqual(self.carry_after("AIPlayerSluggish"), on)

    def test_no_healing_refuses_medicine_outside_battle_only(self) -> None:
        h = self.harness
        for on in (False, True):
            for battle in (0, 1):
                with self.subTest(on=on, battle=battle):
                    self.choose(*([RAM["RUN_CH_NO_HEALING"]] if on else []))
                    h.write8("hIsInBattle", battle)
                    self.assertEqual(self.carry_after("RogueWitchBlockHealing"), on and battle == 0)
        h.write8("hIsInBattle", 0)

    def test_higher_levels_adds_about_a_tenth(self) -> None:
        h = self.harness
        for level, boosted in ((1, 2), (5, 6), (50, 55), (100, 110), (250, 255)):
            for on in (False, True):
                with self.subTest(level=level, on=on):
                    self.choose(*([RAM["RUN_CH_HIGHER_LEVELS"]] if on else []))
                    h.write8("wCurEnemyLevel", level)
                    h.call_routine("RogueApplyWitchLevelBonus")
                    self.assertEqual(h.read8("wCurEnemyLevel"), boosted if on else level)

    def test_rarer_foes_rolls_one_class_rarer(self) -> None:
        h = self.harness
        top = GROUPS["RARITY_TIER_MASTERBALL"] + 1
        h.write8("wEndlessDepth", 0)
        regs = h.pyboy.register_file
        seen: list[int] = []

        def set_class(_context) -> None:              # call_routine itself uses b
            regs.B = cls

        with self.hooked("GetRandMon", set_class),                 self.hooked("RogueRollGroupForTier", lambda _: seen.append(regs.B)):
            for on in (False, True):
                self.choose(*([RAM["RUN_CH_RARER_FOES"]] if on else []))
                for cls in (4, 3, 2, 1):          # 4 = pokeball .. 1 = masterball
                    with self.subTest(on=on, cls=cls):
                        seen.clear()
                        regs.D = 1
                        h.call_routine("GetRandMon", limit=200000)
                        want = max(cls - 1, 1) if on else cls
                        self.assertEqual(seen[:1], [top - want])

    def test_reduced_rarity_takes_the_penalty_off_reward_luck(self) -> None:
        h = self.harness
        penalty = RAM["CHALLENGE_REDUCED_RARITY_PENALTY"]
        for offset in range(2):
            h.write8("wWitchPrizesEarned", 0, offset=offset)
        down = h.symbols.get("RewardClassWidthsDown")[1]
        regs = h.pyboy.register_file
        seen: list[tuple[int, int]] = []
        got = {}
        with self.hooked("RollSpreadClass", lambda _: seen.append((regs.HL, regs.B))):
            for on in (False, True):
                self.choose(*([RAM["RUN_CH_REDUCED_RARITY"]] if on else []))
                seen.clear()
                regs.C = 0
                h.call_routine("Random_Pokemon_Selection", limit=200000)
                got[on] = seen[0]
        base_table, base_bonus = got[False]
        self.assertNotEqual(base_table, down, "the reverse ladder was used with the challenge off")
        self.assertLess(base_bonus, penalty, "fixture drifted: the bonus now covers the penalty")
        self.assertEqual(got[True], (down, penalty - base_bonus))

    def test_no_random_item_hides_the_dojo_item(self) -> None:
        h = self.harness
        index = TOGGLES["TOGGLE_FIGHTING_DOJO_RANDOM_ITEM"]
        byte, bit = index // 8, 1 << (index % 8)       # set bit = hidden
        for on in (False, True):
            with self.subTest(on=on):
                self.choose(*([RAM["RUN_CH_NO_RANDOM_ITEM"]] if on else []))
                before = h.read8("wToggleableObjectFlags", offset=byte)
                # Start from the opposite state, so a routine that did nothing fails.
                h.write8("wToggleableObjectFlags", (before & ~bit) if on else (before | bit), offset=byte)
                h.call_routine("FightingDojoShowRandomItem", limit=200000)
                self.assertEqual(bool(h.read8("wToggleableObjectFlags", offset=byte) & bit), on)

    def self_damage(self, move_type: str, *, repeat: int, max_hp: int = 200) -> list[int]:
        """HP amounts the post-move challenges take for one executed move that dealt
        100 damage. ApplyWitchSelfDamage animates and prints, so it is intercepted
        at entry: bc is recorded and it returns "still standing"."""
        h = self.harness
        h.write8("wLinkState", 0)
        h.write8("wBridgeRepeatState", repeat)        # 1 = a new move, 2 = repeated
        h.write8("wPlayerMoveType", TYPES[move_type])
        h.write8("wMoveMissed", 0)
        for label, value in (("wDamage", 100), ("wBattleMonMaxHP", max_hp), ("wBattleMonHP", max_hp)):
            h.write8(label, value >> 8)
            h.write8(label, value & 0xFF, offset=1)
        taken: list[int] = []
        regs = h.pyboy.register_file
        ret_at = h.symbols.get("HandlePostPlayerMoveWitchEffects.noPostEffect")[1]

        def intercept(_context) -> None:
            taken.append(regs.B << 8 | regs.C)
            regs.PC = ret_at

        with self.hooked("ApplyWitchSelfDamage", intercept):
            h.call_routine("HandlePostPlayerMoveWitchEffects", limit=200000)
        return taken

    def test_same_move_costs_an_eighth_on_a_repeat_only(self) -> None:
        for on in (False, True):
            self.choose(*([RAM["RUN_CH_SAME_MOVE"]] if on else []))
            for repeat in (1, 2):
                with self.subTest(on=on, repeat=repeat):
                    want = [25] if on and repeat == 2 else []
                    self.assertEqual(self.self_damage("NORMAL", repeat=repeat), want)
        with self.subTest("minimum 1"):
            self.assertEqual(self.self_damage("NORMAL", repeat=2, max_hp=7), [1])

    def test_each_recoil_hits_only_its_own_category(self) -> None:
        for name, hurts in (("RUN_CH_RECOIL_PHYSICAL", "NORMAL"), ("RUN_CH_RECOIL_SPECIAL", "FIRE")):
            for on in (False, True):
                self.choose(*([RAM[name]] if on else []))
                for move_type in ("NORMAL", "FIRE"):
                    with self.subTest(challenge=name, on=on, move_type=move_type):
                        want = [25] if on and move_type == hurts else []
                        self.assertEqual(self.self_damage(move_type, repeat=1), want)
