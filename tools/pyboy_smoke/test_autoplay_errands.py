"""Directed errands (FOLLOWUPS #87): flag, source tables, roster contract."""
from pathlib import Path
import random
from types import SimpleNamespace
import unittest

import autoplay_errands as errands
from autoplay import AutoplayAgent

ROOT = Path(__file__).resolve().parents[2]


def party_record(species, box_level, level, nick):
    struct = bytearray(errands.PARTYMON_STRUCT_LENGTH)
    struct[0], struct[3], struct[0x21] = species, box_level, level
    return bytes(struct) + nick.ljust(errands.NAME_LENGTH, b"\x50")


def box_record(party, box_level):
    struct = bytearray(party[:errands.BOXMON_STRUCT_LENGTH])
    struct[3] = box_level
    return bytes(struct) + party[errands.PARTYMON_STRUCT_LENGTH:]


class ParseErrandsTest(unittest.TestCase):
    def test_default_is_none(self):
        self.assertEqual(errands.parse_errands(None), frozenset())
        self.assertEqual(errands.parse_errands(""), frozenset())

    def test_list_and_all(self):
        self.assertEqual(errands.parse_errands("pc, rental"), {"pc", "rental"})
        self.assertEqual(errands.parse_errands("all"), set(errands.ERRAND_KINDS))

    def test_rental_implies_its_forest_schedule(self):
        self.assertEqual(errands.expand_kinds(frozenset({"rental"})), {"rental", "rental_forest"})
        self.assertEqual(errands.expand_kinds(frozenset({"pc"})), {"pc"})
        with self.assertRaises(ValueError):
            errands.parse_errands("rental_forest")  # internal, not a flag value

    def test_unknown_kind_is_refused(self):
        with self.assertRaises(ValueError):
            errands.parse_errands("pc,bogus")


class BridgePCTilesTest(unittest.TestCase):
    def test_reads_bridge_pcs_from_source(self):
        tiles = errands.bridge_pc_tiles(ROOT)
        self.assertIn((2, 1), tiles["OAKS_LAB"])
        self.assertNotIn((0, 1), tiles["OAKS_LAB"])  # the email, not the PC
        self.assertEqual(tiles["SS_ANNE_CAPTAINS_ROOM"], [(5, 5)])
        self.assertNotIn("VIRIDIAN_POKECENTER", tiles)  # an ordinary PC, not a bridge PC


class RosterContractTest(unittest.TestCase):
    def errand(self, before):
        return errands.DirectedErrand(kind="pc", run_index=0, start_frame=0, before=before)

    def identity(self, party, box):
        return {"party_count": len(party), "party": tuple(sorted(party)),
                "box_count": len(box), "box": tuple(sorted(box))}

    def test_deposit_keeps_the_mon(self):
        lead, other = party_record(1, 9, 30, b"A"), party_record(4, 9, 31, b"B")
        before = self.identity([lead, other], [])
        after = self.identity([lead], [box_record(other, 31)])  # box level rewritten
        self.assertEqual(self.errand(before).contract_violations(after), [])

    def test_lost_mon_is_reported(self):
        lead, other = party_record(1, 9, 30, b"A"), party_record(4, 9, 31, b"B")
        before = self.identity([lead, other], [])
        self.assertTrue(self.errand(before).contract_violations(self.identity([lead], [])))

    def test_changed_mon_is_reported(self):
        lead = party_record(1, 9, 30, b"A")
        changed = bytearray(lead)
        changed[0x0C] ^= 1  # a move byte
        before = self.identity([lead], [])
        self.assertTrue(self.errand(before).contract_violations(self.identity([bytes(changed)], [])))


class BillsPCCursorTest(unittest.TestCase):
    def test_moves_mirror_the_rom(self):
        moves = errands.bills_pc_moves
        self.assertEqual(moves(0, 6), {"down": 1, "right": 6})
        self.assertEqual(moves(5, 6), {"up": 4})  # row 5 has no box row to its right
        self.assertNotIn("down", moves(2, 3))  # past the last party mon
        self.assertEqual(moves(11, 6)["left"], 1)  # box row 1, column 0 -> party row 1
        self.assertEqual(moves(16, 2)["left"], 1)  # clamped to the last party mon
        self.assertNotIn("right", moves(10, 6))  # last column
        self.assertNotIn("down", moves(21, 6))  # last box row

    def test_route_reaches_every_slot(self):
        for party in range(1, 7):
            for start in range(party):
                for target in list(range(party)) + list(range(6, 26)):
                    item, presses = start, 0
                    while (button := errands.bills_pc_route(item, target, party)) is not None:
                        item = errands.bills_pc_moves(item, party)[button]
                        presses += 1
                        self.assertLess(presses, 30)
                    self.assertEqual(item, target)

    def test_tasks_never_release_and_respect_the_roster(self):
        names = [name for name, _ in errands.bills_pc_tasks(1, 0)]
        self.assertEqual(names, ["party_stats"])  # no deposit of the last mon
        names = [name for name, _ in errands.bills_pc_tasks(6, 20)]
        self.assertNotIn("deposit", names)  # box full
        for _, steps in errands.bills_pc_tasks(6, 5):
            for step in steps:
                self.assertNotEqual(step, ("sub", 3))  # RELEASE


class DefaultRunsUntouchedTest(unittest.TestCase):
    def test_no_kinds_means_no_goals_and_no_reads(self):
        agent = AutoplayAgent.__new__(AutoplayAgent)
        agent.directed_kinds = frozenset()
        agent.h = SimpleNamespace()  # any read would raise AttributeError
        self.assertEqual(agent.directed_goals(grid=None), [])


class FakeMemory:
    """h.read8 / h.read_bytes over a few labels, for button-sequence tests."""

    def __init__(self, **labels):
        self.labels = {name: bytearray(value if isinstance(value, (bytes, bytearray, list)) else [value])
                       for name, value in labels.items()}

    def read8(self, label, offset=0):
        return self.labels[label][offset]

    def read_bytes(self, label, length, offset=0):
        return list(self.labels[label][offset:offset + length])

    def set(self, label, value, offset=0):
        self.labels[label][offset] = value


def fake_agent(**labels):
    return SimpleNamespace(h=FakeMemory(**labels), last_wait_caller="", last_menu_caller="")


YES_NO = ("HandleMenuInput_+$12", "DisplayTwoOptionMenu.noYesNoSwap+$5")


class LobbyNPCErrandTest(unittest.TestCase):
    def errand(self, target, run_index=1):
        return errands.LobbyNPCErrand(kind="lobby", run_index=run_index, start_frame=0, before={}, target=target)

    def press(self, errand, agent, menu=None, cursor=0):
        agent.last_wait_caller, agent.last_menu_caller = menu or ("JoypadLowSensitivity+$4", "")
        agent.h.set("hCurrentMenuItem", cursor)
        return errand.next_button(agent)

    def test_text_is_answered_a(self):
        agent = fake_agent(hCurrentMenuItem=0)
        self.assertEqual(self.press(self.errand("sign1"), agent), "a")

    def test_psychic_says_yes_then_no_to_any_later_box(self):
        errand, agent = self.errand("psychic"), fake_agent(hCurrentMenuItem=0)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "a")
        self.assertIn("accepted", errand.reached)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "down")
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=1), "a")

    def test_salesman_declines_on_the_first_run_and_buys_later(self):
        errand, agent = self.errand("salesman", run_index=1), fake_agent(hCurrentMenuItem=0)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "down")
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=1), "a")
        self.assertIn("declined", errand.reached)
        errand = self.errand("salesman", run_index=2)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "a")
        self.assertIn("accepted", errand.reached)

    def test_trader_declines(self):
        errand, agent = self.errand("trader"), fake_agent(hCurrentMenuItem=0)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "down")

    def test_tutor_cancels_its_party_menu_and_any_unknown_menu(self):
        errand, agent = self.errand("tutor"), fake_agent(hCurrentMenuItem=0)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "a")
        agent.party_menu_waiting = True  # HandlePartyMenuInput's hook
        self.assertEqual(self.press(errand, agent, ("HandleMenuInput_+$12", ""), cursor=0), "b")
        self.assertIn("party_menu", errand.reached)
        agent.party_menu_waiting = False
        other = ("HandleMenuInput_+$12", "DisplayListMenuID.loop+$3")
        self.assertEqual(self.press(errand, agent, other, cursor=0), "b")

    def test_party_menu_that_skips_the_menu_hook_is_cancelled(self):
        # HandlePartyMenuInput enters HandleMenuInput_ directly, so the hook
        # never refreshes last_menu_caller: the YES/NO caller would be stale.
        errand, agent = self.errand("tutor"), fake_agent(hCurrentMenuItem=0)
        self.assertEqual(self.press(errand, agent, YES_NO, cursor=0), "a")
        self.assertEqual(agent.last_menu_caller, "")
        agent.last_wait_caller = "HandleMenuInput_+$40"  # the party menu polls; caller not refreshed
        self.assertEqual(errand.next_button(agent), "b")

    def test_only_an_accepted_salesman_may_add_a_mon(self):
        mon = party_record(1, 5, 5, b"\x80")
        new = party_record(2, 5, 5, b"\x81")
        before = {"party_count": 1, "party": (mon,), "box_count": 0, "box": ()}
        after = {"party_count": 2, "party": tuple(sorted((mon, new))), "box_count": 0, "box": ()}
        buyer = errands.LobbyNPCErrand(kind="lobby", run_index=2, start_frame=0, before=before, target="salesman")
        buyer.reached.add("accepted")
        self.assertEqual(buyer.contract_violations(after), [])
        psychic = errands.LobbyNPCErrand(kind="lobby", run_index=2, start_frame=0, before=before, target="psychic")
        psychic.reached.add("accepted")
        self.assertEqual(psychic.contract_violations(after), ["a mon arrived without a YES"])


class RoomTablesTest(unittest.TestCase):
    def test_vendor_ids_from_source(self):
        ids = errands.room_vendor_ids(ROOT)
        self.assertEqual(ids["RoomVendorTopIds"], [0, 1, 2, 3, 4, 5, 6, 7, 25])
        self.assertEqual(ids["RoomVendorMiddleIds"], [9, 10, 11, 12, 26])
        self.assertEqual(ids["RoomVendorDeskIds"], [8])
        self.assertEqual(ids["RoomVendorPlantIds"], [13, 61])
        self.assertEqual(len(ids["RoomVendorPalsIds"]), 45)
        self.assertEqual(ids["RoomVendorPalsIds"][:2], [14, 15])
        self.assertEqual(ids["RoomVendorPalsIds"][-1], 60)

    def test_current_choice_decodes_sram(self):
        state = [0x5 | 0x30 | 0x80, 0x01 | 0x02, 0, 0, 0, 7, 0, 0, 9, 0]
        self.assertEqual(errands.room_current_choice(state, "f_top"), 5)
        self.assertEqual(errands.room_current_choice(state, "f_mid"), 3)
        self.assertEqual(errands.room_current_choice(state, "f_pc"), 1)
        self.assertEqual(errands.room_current_choice(state, "f_bot"), 2)  # STATUE
        self.assertEqual(errands.room_current_choice([0, 0x02] + [0] * 8, "f_bot"), 0)  # bit 7 decides
        self.assertEqual(errands.room_current_choice(state, "d3"), 7)
        self.assertEqual(errands.room_current_choice(state, "d6"), 9)

    def test_pick_row_counts_owned_entries_before_the_choice(self):
        ids = [0, 1, 2, 3, 4, 5, 6, 7, 25]  # TOP
        owned = [0b0000_0101, 0, 0, 0b0000_0010, 0, 0, 0, 0]  # pieces 0, 2, 25
        self.assertEqual(errands.room_pick_row(0, ids, owned), 0)  # WALL always shows
        self.assertEqual(errands.room_pick_row(1, ids, owned), 1)  # piece 0
        self.assertEqual(errands.room_pick_row(3, ids, owned), 2)  # piece 2, piece 1 hidden
        self.assertEqual(errands.room_pick_row(9, ids, owned), 3)  # piece 25
        self.assertIsNone(errands.room_pick_row(2, ids, owned))  # piece 1 not owned


class FakeRoom:
    """The Room PC's menus and the vendor's, as the errands see them: a routine
    name per screen, the cursor, and the saved bytes a choice writes. `fault`
    breaks one rule, to prove the errand's own checks notice."""

    def __init__(self, state, owned, credits=0, toggles=False, fault=""):
        self.state, self.owned, self.credits, self.fault = list(state), list(owned), credits, fault
        self.ids = errands.room_vendor_ids(ROOT)
        self.catalog = errands.room_catalog(ROOT)
        self.log_off = 6 if toggles else 5
        self.stack, self.cursor, self.closed = [("RoomPC", None)], 0, False

    def rows(self):
        kind, data = self.stack[-1]
        if kind == "RoomPC":
            return self.log_off + 1
        if kind == "pick":
            return len(self.visible(data))
        return {"RoomFurnitureMenu": 4, "RoomDecorationsMenu": 5, "spots": 3, "RoomRecordsMenu": 5,
                "RoomVendorMenu": 5, "DisplayTwoOptionMenu": 2}.get(kind) or (
                    len([p for p in self.catalog if p.category == data]) if kind == "shelf" else 3)

    def visible(self, key):
        ids = self.ids[errands.ROOM_PICK_VENDOR.get(key, "RoomVendorPalsIds")]
        return [0] + [i for i, piece in enumerate(ids, 1) if errands.is_owned(self.owned, piece)]

    def open(self, kind, data=None):
        self.stack.append((kind, data))
        self.cursor = 0

    def press(self, button):
        kind, data = self.stack[-1]
        if button in ("up", "down"):
            self.cursor = max(0, min(self.rows() - 1, self.cursor + (1 if button == "down" else -1)))
        elif button == "b" or (kind == "RoomPC" and self.cursor == self.log_off):
            self.stack.pop()
            self.cursor = 0
            self.closed = not self.stack
        elif kind == "RoomPC":
            self.open(("PlayerPCMenu", "RoomFurnitureMenu", "RoomDecorationsMenu", "RoomRecordsMenu",
                       "RunChallengesMenu", "RogueGroupToggleMenu")[self.cursor])
        elif kind == "RoomFurnitureMenu":
            self.open("pick", ("f_pc", "f_top", "f_mid", "f_bot")[self.cursor])
        elif kind == "RoomDecorationsMenu":
            live = errands.live_decor_slots(self.state)
            slots = [slot for slot in live if errands.ROOM_DECOR_AREAS[slot][0] == self.cursor]
            self.open("spots", slots) if len(slots) > 1 else self.open("pick", f"d{slots[0]}")
        elif kind == "spots":
            self.open("pick", f"d{data[self.cursor]}")
        elif kind == "pick":
            choice = self.visible(data)[self.cursor]
            if self.fault != "lost write":
                self.state = errands.room_with_choice(self.state, data, choice)
            if self.fault == "neighbour":
                self.state[9] ^= 1
            self.stack.pop()
            self.cursor = 0
        elif kind == "RoomVendorMenu":
            self.open("shelf", self.cursor)
        elif kind == "shelf":
            piece = next(p for p in self.catalog if p.category == data and p.row == self.cursor)
            held = errands.is_owned(self.owned, piece.piece) and self.fault != "resells"
            if not held and piece.price <= self.credits:
                self.open("DisplayTwoOptionMenu", piece)
        elif kind == "DisplayTwoOptionMenu":
            bought = self.cursor == 0 or self.fault == "charges on NO"
            self.stack.pop()
            self.cursor = 0
            if bought:
                self.credits -= data.price + (self.fault == "wrong price")
                bit = data.piece ^ (self.fault == "wrong bit")
                self.owned[bit >> 3] |= 1 << (bit & 7)

    def read8(self, label, offset=0):
        kind = self.stack[-1][0] if self.stack else None
        if label == "hCurrentMenuItem":
            return self.cursor
        if label == "wMaxMenuItem":
            return self.rows() - 1
        if label == "wBuffer" and offset in (27, 28):
            return int(kind == "pick")
        if label == "wBuffer" and offset == 14:
            return 0
        if label == "hCurMap":
            return 1  # not the Dorm: the view is checked against the ROM, not here
        raise AssertionError((label, offset))

    def read_bytes(self, label, length, offset=0):
        if label == "wPlayerCoins":
            text = f"{self.credits:04d}"
            return [int(text[:2], 16), int(text[2:], 16)]
        return self.owned[:length]  # wBuffer + 19: the list's owned snapshot


class RoomErrandCase(unittest.TestCase):
    EMPTY = [0] * 10
    NOTHING, EVERYTHING = [0] * 8, [0xFF] * 7 + [0x3F]

    def drive(self, kind, room, screen):
        """Play the errand against the fake menus; returns (errand, violations)."""
        room.stack = [(screen, None)]
        agent = SimpleNamespace(h=room, last_wait_caller="", last_menu_caller="", dorm=0,
                                room_vendor_ids=room.ids, room_catalog=room.catalog,
                                report=SimpleNamespace(seed=1))
        saved = errands.room_state, errands.room_owned
        errands.room_state, errands.room_owned = (lambda h: list(h.state)), (lambda h: list(h.owned))
        try:
            errand = errands.ERRAND_CLASSES[kind](kind=kind, run_index=2, start_frame=0, before={})
            errand.begin(agent)
            while not room.closed:
                name = {"pick": "RoomDrawPickList", "spots": "RoomDrawPickList",
                        "shelf": "RoomDrawPickList"}.get(room.stack[-1][0], room.stack[-1][0])
                agent.last_wait_caller, agent.last_menu_caller = "HandleMenuInput_+$12", name + ".input+$3"
                room.press(errand.next_button(agent))
                self.assertLess(errand.presses, errand.BUDGET)
            return errand, errand.extra_violations(agent)
        finally:
            errands.room_state, errands.room_owned = saved


class RoomPCErrandTest(RoomErrandCase):
    def test_every_row_is_visited_and_the_room_is_unchanged(self):
        state = [0x05 | 0x20 | 0x80, 0x03, 4, 0, 7, 1, 2, 3, 9, 10]  # tables and a long desk: every spot live
        room = FakeRoom(state, self.EVERYTHING, toggles=True)
        errand, violations = self.drive("roompc", room, "RoomPC")
        self.assertEqual(violations, [])
        self.assertEqual(room.state, state)
        picked = {step for step in errand.reached if step.startswith("picked:")}
        self.assertEqual(picked, {f"picked:{key}" for key in
                                  ("f_pc", "f_top", "f_mid", "f_bot", *(f"d{n}" for n in range(8)))})
        self.assertLessEqual({"key_items", "records:0", "records:1", "challenges", "toggles",
                              "spot_picker", "log_off"}, errand.reached)

    def test_toggles_is_skipped_when_absent(self):
        errand, violations = self.drive("roompc", FakeRoom(self.EMPTY, self.NOTHING), "RoomPC")
        self.assertEqual(violations, [])
        self.assertNotIn("toggles", errand.reached)
        self.assertIn("challenges", errand.reached)

    def test_a_menu_it_does_not_know_is_not_counted(self):
        # The fault this errand had until 2026-12-16: an unrecognized submenu
        # got B, and the visit was still reported as reached.
        saved = dict(errands.ROOM_VISIT_ROUTINES)
        errands.ROOM_VISIT_ROUTINES["challenges"] = "Renamed"
        try:
            errand, violations = self.drive("roompc", FakeRoom(self.EMPTY, self.NOTHING), "RoomPC")
        finally:
            errands.ROOM_VISIT_ROUTINES.update(saved)
        self.assertNotIn("challenges", errand.reached)
        self.assertTrue(any("challenges" in problem for problem in violations), violations)

    def test_a_piece_on_show_that_is_not_owned_is_reported(self):
        room = FakeRoom([0x05, 0] + [0] * 8, self.NOTHING)
        _, violations = self.drive("roompc", room, "RoomPC")
        self.assertIn("f_top: the room shows choice 5, which is not owned", violations)


class RoomDecorErrandTest(RoomErrandCase):
    def test_changes_everything_owned(self):
        room = FakeRoom(self.EMPTY, self.EVERYTHING)
        errand, violations = self.drive("roomdecor", room, "RoomPC")
        self.assertEqual(violations, [])
        self.assertLessEqual({"furnish_f_pc", "furnish_f_top", "furnish_f_mid", "furnish_f_bot",
                              "remove_doll", "replace_doll", "log_off"}, errand.reached)
        for slot in errands.live_decor_slots(room.state):
            self.assertTrue(room.state[2 + slot], f"slot {slot} is empty")

    def test_nothing_owned_just_logs_off(self):
        errand, violations = self.drive("roomdecor", FakeRoom(self.EMPTY, self.NOTHING), "RoomPC")
        self.assertEqual(violations, [])
        self.assertEqual(errand.notes, ["nothing owned to place"])

    def test_a_lost_or_misplaced_write_is_reported(self):
        for fault in ("lost write", "neighbour"):
            with self.subTest(fault):
                _, violations = self.drive("roomdecor", FakeRoom(self.EMPTY, self.EVERYTHING, fault=fault), "RoomPC")
                self.assertTrue(violations)

    def test_choice_codec_round_trips_and_touches_one_field(self):
        base = [0xB5, 0x03, *range(1, 9)]
        for key, count in (("f_top", 10), ("f_mid", 6), ("f_pc", 2), ("f_bot", 3), ("d0", 46), ("d7", 46)):
            for choice in range(count):
                after = errands.room_with_choice(base, key, choice)
                self.assertEqual(errands.room_current_choice(after, key), choice)
                for other in ("f_top", "f_mid", "f_pc", "f_bot", *(f"d{n}" for n in range(8))):
                    if other != key:
                        self.assertEqual(errands.room_current_choice(after, other),
                                         errands.room_current_choice(base, other), (key, choice, other))


class RoomShopErrandTest(RoomErrandCase):
    def shop(self, credits=60, owned=None, fault=""):
        return self.drive("roomshop", FakeRoom(self.EMPTY, owned or self.NOTHING, credits, fault=fault),
                          "RoomVendorMenu")

    def test_buys_and_is_refused(self):
        errand, violations = self.shop()
        self.assertEqual(violations, [])
        self.assertLessEqual({"decline", "cancel", "buy", "owned"}, errand.reached)

    def test_no_credits_means_only_a_refusal(self):
        errand, violations = self.shop(credits=2)
        self.assertEqual(violations, [])
        self.assertEqual(errand.reached, {"vendor_menu", "too_dear"})

    def test_everything_owned_means_only_a_refusal(self):
        errand, violations = self.shop(owned=self.EVERYTHING)
        self.assertEqual(violations, [])
        self.assertEqual(errand.reached, {"vendor_menu", "owned"})

    def test_each_fault_is_reported(self):
        for fault in ("wrong price", "wrong bit", "charges on NO", "resells"):
            with self.subTest(fault):
                self.assertTrue(self.shop(fault=fault)[1])

    def test_catalog_matches_the_source(self):
        catalog = errands.room_catalog(ROOT)
        self.assertEqual(len(catalog), 62)
        self.assertEqual(sorted(piece.piece for piece in catalog), list(range(62)))
        self.assertTrue(all(5 <= piece.price <= 50 for piece in catalog))

    def test_plan_never_overspends(self):
        catalog = errands.room_catalog(ROOT)
        for seed in range(200):
            credits = seed % 70
            plan = errands.room_shop_plan(catalog, credits, self.NOTHING, random.Random(seed))
            bought = [piece for act, piece in plan if act == "buy"]
            self.assertLessEqual(sum(piece.price for piece in bought), credits)
            self.assertEqual(len(set(bought)), len(bought))


class SpecialTrainersTest(unittest.TestCase):
    def agent(self, **labels):
        agent = AutoplayAgent.__new__(AutoplayAgent)
        agent.h = FakeMemory(**labels)
        agent.miniboss_names = {1: "RIVAL", 2: "GIOVANNI", 3: "KARATE", 4: "RED", 5: "GREEN"}
        agent.money_match_active = 0x80
        agent.specials = {"offered": [], "fought": [], "champion": None}
        return agent

    def test_offer_assignment_ignores_previous_packed_type(self):
        agent = self.agent(wRogueFlagsBitfield=0x20, wMiniBossCount=0)
        agent.h.pyboy = SimpleNamespace(register_file=SimpleNamespace(D=0))
        for kind in (1, 2, 3, 4, 5, 5):
            agent.h.pyboy.register_file.D = kind
            agent.note_miniboss_offer(None)
        self.assertEqual(agent.specials["offered"],
                         ["RIVAL", "GIOVANNI", "KARATE", "RED", "GREEN", "GREEN"])

    def test_only_a_resident_lass_is_the_cup_lass(self):
        for state, name, expected in ((0xC0, "LASS", ["CUP_LASS"]), (0, "LASS", []),
                                      (0, "RED_MINIBOSS", ["RED_MINIBOSS"]), (0, "BROCK", []),
                                      (0, "GREEN_CHAMPION", ["GREEN_CHAMPION"])):
            agent = self.agent(wMoneyMatchState=state)
            agent.last_opponent = name
            agent.note_special_battle()
            self.assertEqual(agent.specials["fought"], expected)


if __name__ == "__main__":
    unittest.main()
