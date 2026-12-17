"""Directed autoplay errands (FOLLOWUPS #87).

`--errands pc,rental,lobby,roompc,roomshop,roomdecor` (or `all`) sends the
agent to features a natural run never operates: the bridge-room PC, the rental
official, the lobby's rolled NPCs, the Dorm's Room PC, the Credit Exchange's
room vendor and the Dorm's furniture. Each enabled errand fires once per run,
at its first eligible visit, and drives its menus with real presses only.
Without the flag nothing here runs and no random stream is drawn, so default
runs stay frame-identical.

An errand is (a goal the overworld walks to, a menu script answered one press
at a time). It ends when the overworld polls again. The party and current box
are snapshotted at the start and compared at the end against the errand's
contract; a violation is reported as an anomaly, never a crash. A failing
errand ends the errand, not the run.
"""
from __future__ import annotations

import random
import re
from dataclasses import dataclass, field
from pathlib import Path

ERRAND_KINDS = ("pc", "rental", "lobby", "roompc", "roomshop", "roomdecor")
BOXMON_STRUCT_LENGTH = 0x21
PARTYMON_STRUCT_LENGTH = 0x2C
NAME_LENGTH = 11
ERRAND_BUDGET = 400  # presses before the errand backs out with B


def parse_errands(text: str | None) -> frozenset[str]:
    """`pc,rental` -> {"pc", "rental"}; `all` -> every kind; None/'' -> none."""
    if not text:
        return frozenset()
    kinds = {part.strip() for part in text.split(",") if part.strip()}
    if "all" in kinds:
        return frozenset(ERRAND_KINDS)
    unknown = kinds - set(ERRAND_KINDS)
    if unknown:
        raise ValueError(f"unknown errand kind(s) {sorted(unknown)}; choose from {ERRAND_KINDS} or all")
    return frozenset(kinds)


def bridge_pc_tiles(root: Path) -> dict[str, list[tuple[int, int]]]:
    """Map constant name -> the tiles of its OpenBridgeBillsPC hidden events.

    Read from data/events/hidden_events.asm: the X,Y of each entry is the tile
    the player faces, standing at (X, Y+1) facing up. The first entry at a
    coordinate wins in the game, so later duplicates are dropped here too."""
    tiles: dict[str, list[tuple[int, int]]] = {}
    seen: dict[str, set[tuple[int, int]]] = {}
    current = None
    entry = re.compile(r"^\s*hidden_(?:event|text_predef)\s+(\d+),\s*(\d+),\s*(\w+)")
    for line in (root / "data/events/hidden_events.asm").read_text(encoding="utf-8").splitlines():
        line = line.split(";", 1)[0]
        header = re.match(r"^\s*hidden_events_for\s+(\w+)", line)
        if header:
            current = header.group(1)
            continue
        match = entry.match(line)
        if not match or current is None:
            continue
        x, y, routine = int(match.group(1)), int(match.group(2)), match.group(3)
        if (x, y) in seen.setdefault(current, set()):
            continue
        seen[current].add((x, y))
        if routine == "OpenBridgeBillsPC":
            tiles.setdefault(current, []).append((x, y))
    return tiles


def map_text_id(root: Path, script: str, name: str) -> int:
    """A map's TEXT_* value: its row in that script's def_text_pointers table (from 1)."""
    source = (root / script).read_text(encoding="utf-8")
    table = source.split("def_text_pointers", 1)[1]
    return re.findall(r"^\s*dw_const\s+\w+,\s*(TEXT_\w+)", table, re.M).index(name) + 1


def roster_identity(h) -> dict[str, object]:
    """The party and current box as order-free multisets of whole mon records
    (struct + nickname), plus their counts. Deposit-then-withdraw and swaps
    leave this unchanged; a lost, duplicated or altered mon does not."""
    def records(count_label, mons_label, struct_length, nicks_label, capacity):
        count = h.read8(count_label)
        if count > capacity:
            return count, ("<count out of range>",)
        if not count:
            return 0, ()  # PyBoy refuses a zero-length read
        mons = h.read_bytes(mons_label, struct_length * count)
        nicks = h.read_bytes(nicks_label, NAME_LENGTH * count)
        return count, tuple(sorted(
            bytes(mons[i * struct_length:(i + 1) * struct_length]) + bytes(nicks[i * NAME_LENGTH:(i + 1) * NAME_LENGTH])
            for i in range(count)))
    party_count, party = records("wPartyCount", "wPartyMons", PARTYMON_STRUCT_LENGTH, "wPartyMonNicks", 6)
    box_count, box = records("wBoxCount", "wBoxMons", BOXMON_STRUCT_LENGTH, "wBoxMonNicks", 20)
    return {"party_count": party_count, "party": party, "box_count": box_count, "box": box}


def combined_mons(identity: dict[str, object]) -> tuple[bytes, ...]:
    """Party + box records reduced to the shared box_struct prefix and the
    nickname, so a mon moved between party and box still matches itself."""
    def core(record: bytes, struct_length: int) -> bytes:
        # box_struct is the party struct's first $21 bytes. Byte 3 (box level)
        # is rewritten from the party level on deposit, so it is left out.
        return record[:3] + record[4:BOXMON_STRUCT_LENGTH] + record[struct_length:]
    mons = [core(r, PARTYMON_STRUCT_LENGTH) for r in identity["party"] if isinstance(r, bytes)]
    mons += [core(r, BOXMON_STRUCT_LENGTH) for r in identity["box"] if isinstance(r, bytes)]
    return tuple(sorted(mons))


@dataclass
class DirectedErrand:
    """One errand in progress. Subclasses set `kind` and answer `button`."""

    kind: str
    run_index: int
    start_frame: int
    before: dict[str, object]
    attempt: int = 0  # this run's attempt number (an errand may run ATTEMPTS times)
    target: str = ""  # which target, for an errand kind with several (lobby NPCs)
    presses: int = 0
    notes: list[str] = field(default_factory=list)
    reached: set[str] = field(default_factory=set)  # milestones, for the report

    ATTEMPTS = 1  # times per run
    BUDGET = ERRAND_BUDGET

    def __post_init__(self):  # the dataclass __init__ calls a subclass's only if the base has one
        pass

    def begin(self, agent) -> None:
        """Called once the errand exists, in the overworld, before its first press."""

    def extra_violations(self, agent) -> list[str]:
        """Contract checks beyond the roster, run when the errand ends."""
        return []

    def button(self, agent) -> str:
        raise NotImplementedError

    def next_button(self, agent) -> str:
        self.presses += 1
        if self.presses > self.BUDGET:
            self.reached.add("budget_exhausted")
            return "b"
        return self.button(agent)

    def contract_violations(self, after: dict[str, object]) -> list[str]:
        """Default contract: no mon gained, lost or changed, wherever it sits."""
        problems = []
        if after["party_count"] < 1:
            problems.append("party is empty")
        if combined_mons(after) != combined_mons(self.before):
            problems.append("party+box mon records changed "
                            f"(party {self.before['party_count']}->{after['party_count']}, "
                            f"box {self.before['box_count']}->{after['box_count']})")
        return problems


# Bill's PC (engine/pokemon/bills_pc.asm): hCurrentMenuItem 0-5 are party
# rows, 6-25 the 5x4 box grid. Mirrors MoveBillsPCCursor{Up,Down,Left,Right}.
PARTY_LENGTH = 6
BOX_COLUMNS = 5
MONS_PER_BOX = 20
PARTY_SUBMENU = {"swap": 0, "deposit": 1, "stats": 2}  # .partyActionMenu
BOX_SUBMENU = {"swap": 0, "withdraw": 1, "stats": 2}  # .noPendingSwap (RELEASE=3 is never chosen)


def bills_pc_moves(item: int, party_count: int) -> dict[str, int]:
    """Where each d-pad press takes the Bill's PC cursor from `item`."""
    moves = {}
    if item < PARTY_LENGTH:
        if item > 0:
            moves["up"] = item - 1
        if item + 1 < party_count:
            moves["down"] = item + 1
        if item < 4:  # BillsPCBoxRowStartMenuItems
            moves["right"] = PARTY_LENGTH + BOX_COLUMNS * item
        return moves
    slot = item - PARTY_LENGTH
    row, column = divmod(slot, BOX_COLUMNS)
    if slot >= BOX_COLUMNS:
        moves["up"] = item - BOX_COLUMNS
    if slot < MONS_PER_BOX - BOX_COLUMNS:
        moves["down"] = item + BOX_COLUMNS
    moves["left"] = item - 1 if column else min(row, party_count - 1)
    if column < BOX_COLUMNS - 1:
        moves["right"] = item + 1
    return moves


def bills_pc_route(start: int, target: int, party_count: int) -> str | None:
    """First press of a shortest cursor path, or None when already there."""
    if start == target:
        return None
    frontier, first = [start], {start: None}
    while frontier:
        nxt = []
        for item in frontier:
            for button, step in bills_pc_moves(item, party_count).items():
                if step not in first:
                    first[step] = first[item] or button
                    if step == target:
                        return first[step]
                    nxt.append(step)
        frontier = nxt
    return None


def bills_pc_tasks(party_count: int, box_count: int) -> list[tuple[str, list[tuple]]]:
    """The Bill's PC errand's work, in order, for this roster. Every task
    leaves the roster as it found it (swaps are done twice). Never RELEASE."""
    p, n = party_count, box_count
    tasks = []
    if p >= 2 and n < MONS_PER_BOX:
        last = p - 1
        tasks.append(("deposit", [("cursor", last), ("a",), ("sub", PARTY_SUBMENU["deposit"])]))
        tasks.append(("withdraw", [("cursor", PARTY_LENGTH + n), ("a",), ("sub", BOX_SUBMENU["withdraw"])]))
    tasks.append(("party_stats", [("cursor", 0), ("a",), ("sub", PARTY_SUBMENU["stats"])]))
    if p >= 2:
        swap = [("cursor", 0), ("a",), ("sub", PARTY_SUBMENU["swap"]), ("cursor", 1), ("a",)]
        tasks.append(("swap_party", swap + swap))
    if n >= 1:
        cross = [("cursor", p - 1), ("a",), ("sub", PARTY_SUBMENU["swap"]), ("cursor", PARTY_LENGTH), ("a",)]
        tasks.append(("swap_party_box", cross + cross))
        tasks.append(("box_stats", [("cursor", PARTY_LENGTH), ("a",), ("sub", BOX_SUBMENU["stats"])]))
    if n >= 2:
        swap = [("cursor", PARTY_LENGTH), ("a",), ("sub", BOX_SUBMENU["swap"]), ("cursor", PARTY_LENGTH + 1), ("a",)]
        tasks.append(("swap_box", swap + swap))
    return tasks


class BridgePCErrand(DirectedErrand):
    """A bridge room's PC: BILL's PC, then each of bills_pc_tasks, then out.

    Context comes from who polls the joypad (agent.last_wait_caller, recorded
    only while an errand runs): the box grid polls from BillsPC_.inputLoop,
    its SWAP/DEPOSIT/STATS boxes and the PC main menu from HandleMenuInput
    (which one: agent.last_menu_caller), anything else is text, answered A.
    A task whose screen does not appear within a few presses is skipped and
    noted, so a refused action (box full, last mon) cannot trap the errand."""

    MISMATCH_LIMIT = 6

    def __post_init__(self):
        self.entered_bills = False
        self.tasks: list[tuple[str, list[tuple]]] | None = None
        self.task_index = 0
        self.step_index = 0
        self.mismatches = 0

    def context(self, agent) -> str:
        waiter = agent.last_wait_caller
        if waiter.startswith("BillsPC_.inputLoop"):
            return "grid"
        if waiter.startswith("HandleMenuInput"):
            caller = agent.last_menu_caller
            if caller.startswith("PCMainMenu"):
                return "pc_menu"
            if caller.startswith("BillsPC_"):
                return "submenu"
        return "text"

    def skip_task(self, why: str) -> None:
        self.notes.append(f"{self.tasks[self.task_index][0]}: {why}")
        self.task_index += 1
        self.step_index = 0
        self.mismatches = 0

    def button(self, agent) -> str:
        where = self.context(agent)
        cursor = agent.h.read8("hCurrentMenuItem")
        if where == "text":
            return "a"
        if where == "pc_menu":
            self.reached.add("pc_main_menu")
            if self.entered_bills:
                return "b"  # LOG OFF
            if cursor:
                return "up"
            self.entered_bills = True
            return "a"  # BILL's PC is the first row
        if self.tasks is None:
            if where != "grid":
                return "b"
            self.reached.add("grid")
            self.tasks = bills_pc_tasks(agent.h.read8("wPartyCount"), agent.h.read8("wBoxCount"))
        while self.task_index < len(self.tasks):
            name, steps = self.tasks[self.task_index]
            if self.step_index >= len(steps):
                self.reached.add(name)
                self.task_index += 1
                self.step_index = 0
                self.mismatches = 0
                continue
            step = steps[self.step_index]
            wanted = "submenu" if step[0] == "sub" else "grid"
            if where != wanted:
                self.mismatches += 1
                if self.mismatches > self.MISMATCH_LIMIT:
                    self.skip_task(f"expected {wanted} at step {self.step_index}, saw {where}")
                    return "b"  # back to the grid
                return "b" if where == "submenu" else "a"
            self.mismatches = 0
            if step[0] == "cursor":
                route = bills_pc_route(cursor, step[1], agent.h.read8("wPartyCount"))
                if route is None:
                    self.step_index += 1
                    continue
                return route
            if step[0] == "a":
                self.step_index += 1
                return "a"
            # ("sub", row): pick that row of the SWAP/DEPOSIT/STATS box.
            if cursor == step[1]:
                self.step_index += 1
                return "a"
            return "down" if cursor < step[1] else "up"
        return "b"  # all done: cancel any pending SWAP, then leave the grid


class RentalErrand(DirectedErrand):
    """The rental official (lobby, or the Forest Rest House): the first
    attempt of a run answers the offer NO, the second YES (RentalInteraction:
    offer text, then a YES/NO box over the money box). Text-only outcomes
    (unavailable, already used, party/box full, no money) end the errand
    without a choice; the report's `reached` says which happened."""

    ATTEMPTS = 2

    def button(self, agent) -> str:
        if agent.last_wait_caller.startswith("HandleMenuInput"):
            self.reached.add("offer")
            want = 1 if self.attempt == 0 else 0  # NO, then YES
            cursor = agent.h.read8("hCurrentMenuItem")
            if cursor != want:
                return "down" if cursor < want else "up"
            self.reached.add("declined" if want else "accepted")
            return "a"
        return "a"

    def contract_violations(self, after: dict[str, object]) -> list[str]:
        return gain_violations(self, after, "accepted" in self.reached)


def gain_violations(errand: DirectedErrand, after: dict[str, object], may_gain: bool) -> list[str]:
    """Contract for an errand that may add one mon (a rental, a purchase):
    nothing owned is lost or altered, and at most one mon arrives, only
    after a YES."""
    from collections import Counter
    before, now = Counter(combined_mons(errand.before)), Counter(combined_mons(after))
    lost, gained = before - now, now - before
    problems = []
    if lost:
        problems.append(f"{sum(lost.values())} owned mon record(s) lost or changed")
    if gained:
        errand.reached.add("delivered")
        if not may_gain:
            problems.append("a mon arrived without a YES")
        if sum(gained.values()) > 1:
            problems.append(f"{sum(gained.values())} mons arrived at once")
    return problems


class ForestRentalErrand(RentalErrand):
    """The Forest Rest House's rental official: its own schedule, so the
    lobby's two attempts never use up the forest's (the rest house has
    ProceduralForestRestHouse_Script and its own RentalInteraction caller)."""


def routine_of(label: str) -> str:
    """'RoomPC.descTableSet+$3' -> 'RoomPC'."""
    return label.split("+", 1)[0].split(".", 1)[0]


def choose(agent) -> str:
    """A on a menu row, forgetting which menu that was. The menu hook sits on
    HandleMenuInput, but a party menu enters through HandleMenuInput_
    (HandlePartyMenuInput) and leaves last_menu_caller as it was, so a stale
    caller would make the party menu look like the box just answered. A menu
    that does not refresh the caller now reads as unknown, and gets B."""
    agent.last_menu_caller = ""
    return "a"


# Lobby NPCs (scripts/IndigoPlateauLobby.asm), in visit order. The four NPCs
# are rolled per visit by PCPsychicSetup; the door signs are bg events.
LOBBY_TARGETS = {
    "psychic": "TEXT_PC_PSYCHIC",
    "salesman": "TEXT_PC_POKEMON_SALESMAN",
    "trader": "TEXT_PC_TRADER_SUPER_NERD",
    "tutor": "TEXT_PC_MOVE_TUTOR",
    "sign1": "TEXT_PC_DOOR1_SIGN",
    "sign2": "TEXT_PC_DOOR2_SIGN",
}
YES, NO = 0, 1  # YesNoChoice rows


class LobbyNPCErrand(DirectedErrand):
    """One lobby NPC or door sign, each at most once per run.

    The NPCs all ask through YesNoChoice (a DisplayTwoOptionMenu box over the
    money box). The first box gets this target's answer: the psychic YES
    (reveals the next leader for money), the salesman NO on a session's first
    run and YES after (buys one mon), the trader NO (a YES trades a mon away),
    the tutor YES and then B at its party menu (no move taught). Any later
    YES/NO box (a nickname offer) gets NO, and any other menu gets B, so no
    menu this errand does not know can pick a mon. Signs are text only."""

    ATTEMPTS = len(LOBBY_TARGETS)

    def __post_init__(self):
        self.answered = False

    def first_answer(self) -> int:
        if self.target == "salesman":
            return YES if self.run_index > 1 else NO
        return {"psychic": YES, "tutor": YES}.get(self.target, NO)

    def button(self, agent) -> str:
        if not agent.last_wait_caller.startswith("HandleMenuInput"):
            return "a"
        if getattr(agent, "party_menu_waiting", False):  # HandlePartyMenuInput's own hook
            self.reached.add("party_menu")
            agent.party_menu_waiting = False  # answered here, as menu_goal_step would
            return "b"
        if routine_of(agent.last_menu_caller) != "DisplayTwoOptionMenu":
            self.reached.add(f"menu:{routine_of(agent.last_menu_caller) or 'unknown'}")
            return "b"
        want = NO if self.answered else self.first_answer()
        cursor = agent.h.read8("hCurrentMenuItem")
        if cursor != want:
            return "down" if cursor < want else "up"
        if not self.answered:
            self.reached.add("accepted" if want == YES else "declined")
            self.answered = True
        else:
            self.reached.add("later_no")
        return choose(agent)

    def contract_violations(self, after: dict[str, object]) -> list[str]:
        return gain_violations(self, after, self.target == "salesman" and "accepted" in self.reached)


# Room PC (custom_functions/room_pc.asm). Top rows: KEY ITEMS 0, FURNITURE 1,
# DECORATIONS 2, RECORDS 3, CHALLENGES 4, TOGGLES 5 when Johto or the Time Warp
# is active, then LOG OFF at wMaxMenuItem.
ROOM_TOP_ROWS = {"key_items": 0, "furniture": 1, "decorations": 2, "records": 3, "challenges": 4, "toggles": 5}
ROOM_VISIT_ROUTINES = {"key_items": "PlayerPCMenu", "records": "RoomRecordsMenu",
                       "challenges": "RunChallengesMenu", "toggles": "RogueGroupToggleMenu"}
ROOM_FURNITURE_ROWS = {"f_pc": 0, "f_top": 1, "f_mid": 2, "f_bot": 3}
# Decoration slot -> (area row, the area's first slot). An area with one live
# slot opens the doll list; more open a SPOT picker first.
ROOM_DECOR_AREAS = {0: (4, 0), 1: (3, 1), 2: (1, 2), 3: (2, 3), 4: (2, 3), 5: (2, 3), 6: (0, 6), 7: (0, 6)}
ROOM_PICK_VENDOR = {"f_top": "RoomVendorTopIds", "f_mid": "RoomVendorMiddleIds", "f_pc": "RoomVendorDeskIds",
                    "f_bot": "RoomVendorPlantIds"}  # d* keys: RoomVendorPalsIds
ROOM_RECORDS_ROWS = (0, 1)  # RUN TIMES, FURTHEST RUNS (the HoF viewer and SPECIAL FORMS are left alone)


def room_vendor_ids(root: Path) -> dict[str, list[int]]:
    """RoomVendor*Ids tables (custom_functions/room_vendor.asm): a count byte,
    then the owned-bit piece id of list entries 1..count."""
    tables: dict[str, list[int]] = {}
    current, wanted = None, 0
    for line in (root / "custom_functions/room_vendor.asm").read_text(encoding="utf-8").splitlines():
        line = line.split(";", 1)[0].strip()
        label = re.match(r"^(RoomVendor\w+Ids):", line)
        if label:
            current, wanted = label.group(1), -1
            tables[current] = []
            continue
        if current is None or not line.startswith("db "):
            if current is not None and line:
                current = None
            continue
        values = [int(value) for value in re.findall(r"\b\d+\b", line[3:])]
        if wanted < 0:
            wanted, values = values[0], values[1:]
        tables[current].extend(values)
        if len(tables[current]) >= wanted:
            current = None
    return tables


def read_save_sram(h, label: str, length: int) -> list[int]:
    """Read save-bank SRAM, then put the mapper back where the game keeps it
    between accesses (RAM bank 0, RAM disabled; room_pc.asm's file header).
    The cartridge is MBC3, so the bank register touches RAM only."""
    memory, start = h.pyboy.memory, h.address(label)
    memory[0x0000] = 0x0A
    memory[0x4000] = 1
    try:
        return list(memory[start:start + length])
    finally:
        memory[0x4000] = 0
        memory[0x0000] = 0


def room_state(h) -> list[int]:
    """sRoomFurniture (2 bytes) then sRoomDecorSlots (8)."""
    return read_save_sram(h, "sRoomFurniture", 2) + read_save_sram(h, "sRoomDecorSlots", 8)


def room_owned(h) -> list[int]:
    """The 8 owned-bit bytes: sRoomOwned (pieces 0-31), sRoomOwnedExt (32-63)."""
    return read_save_sram(h, "sRoomOwned", 4) + read_save_sram(h, "sRoomOwnedExt", 4)


def is_owned(owned: list[int], piece: int) -> bool:
    return bool(owned[piece >> 3] >> (piece & 7) & 1)


def room_current_choice(state: list[int], key: str) -> int:
    """The table index the room currently holds for a pick key (sram.asm)."""
    b0, b1 = state[0], state[1]
    if key == "f_top":
        return b0 & 0x0F
    if key == "f_mid":
        return (b0 >> 4) & 0x07
    if key == "f_pc":
        return b1 & 0x01
    if key == "f_bot":
        return 0 if not b0 & 0x80 else (2 if b1 & 0x02 else 1)
    return state[2 + int(key[1:])]  # dN: decoration slot N


def room_with_choice(state: list[int], key: str, choice: int) -> list[int]:
    """`state` after picking table index `choice`: room_current_choice's inverse.
    Every other field keeps its value, which is the point of the comparison."""
    state = list(state)
    if key == "f_top":
        state[0] = state[0] & 0xF0 | choice
    elif key == "f_mid":
        state[0] = state[0] & 0x8F | choice << 4
    elif key == "f_pc":
        state[1] = state[1] & 0xFE | choice
    elif key == "f_bot":
        state[0] = state[0] & 0x7F | (0x80 if choice else 0)
        state[1] = state[1] & 0xFD | (0x02 if choice == 2 else 0)
    else:
        state[2 + int(key[1:])] = choice
    return state


def live_decor_slots(state: list[int]) -> list[int]:
    """The decoration slots this furniture leaves usable (RoomDecorMiddleSpotPicker,
    RoomDecorPcSpotPicker): a table holds three dolls, the spaceship two, a long desk two."""
    middle = {2: [3, 4, 5], 3: [3, 4, 5], 5: [3, 4]}.get(room_current_choice(state, "f_mid"), [3])
    return [0, 1, 2, *middle, 6, *([7] if room_current_choice(state, "f_pc") else [])]


def room_pick_row(choice: int, ids: list[int], owned: list[int]) -> int | None:
    """The visible row of table index `choice` in a filtered pick list
    (RoomPickRealIndex inverted): entry 0 always shows, entry k>0 shows when
    its piece id is owned. None when the choice is not shown."""
    if choice == 0:
        return 0
    if choice > len(ids) or not is_owned(owned, ids[choice - 1]):
        return None
    return 1 + sum(is_owned(owned, piece) for piece in ids[:choice - 1])


# What the Dorm should look like for a room state (custom_functions/room_decor.asm):
# the wOverworldMap cells each furniture table fills, and the decoration spots.
ROOM_TOP_CELLS, ROOM_MIDDLE_CELLS = (35, 36, 45), (54, 55, 56, 64)
ROOM_BOTTOM_CELL, ROOM_PC_CELLS = 66, (33, 34)


def decor_spots(state: list[int]) -> dict[int, tuple[int, int]]:
    """Live decoration slot -> its (x, y) step, per RoomPatchSprites."""
    top, middle = room_current_choice(state, "f_top"), room_current_choice(state, "f_mid")
    desk = room_current_choice(state, "f_pc")
    table = middle in (2, 3)
    spots = {0: (1, 6), 1: (6, 7), 2: (5 if top == 8 else 6, 1),
             3: (2 if table else 3 if middle == 5 else 4, 4),
             4: (5, 4) if table else (3, 5), 5: (5, 5), 6: (1, 0) if desk else (1, 1), 7: (2, 0)}
    return {slot: spots[slot] for slot in live_decor_slots(state)}


def room_view_problems(agent, state: list[int]) -> list[str]:
    """Compare the loaded Dorm with `state`: block cells, decoration sprites and
    the background map the player sees. A choice that saved but did not redraw
    (RoomStampBlocks, RoomPatchSprites or RedrawMapView skipped) fails here."""
    h, memory = agent.h, agent.h.pyboy.memory

    def table(label: str, start: int, length: int) -> list[int]:
        bank, address = h.symbols.get(label)
        return list(memory[bank, address + start:address + start + length])

    middle, bottom = room_current_choice(state, "f_mid"), room_current_choice(state, "f_bot")
    cells = dict(zip(ROOM_TOP_CELLS, table("RoomTopBlockTable", 3 * room_current_choice(state, "f_top"), 3)))
    cells.update(zip(ROOM_MIDDLE_CELLS, table("RoomMiddleBlockTable", 4 * middle, 4)))
    cells.update(zip(ROOM_PC_CELLS, table("RoomPCBlockTable", 2 * room_current_choice(state, "f_pc"), 2)))
    cells[ROOM_BOTTOM_CELL] = table("RoomBottomBlockTable", bottom, 1)[0]
    problems = [f"map cell {cell} holds block {h.read8('wOverworldMap', cell)}, expected {block}"
                for cell, block in sorted(cells.items()) if h.read8("wOverworldMap", cell) != block]
    spots = decor_spots(state)
    for slot in range(8):
        base = (slot + 1) * 16
        picture = h.read8("wSpriteStateData1", base)
        doll = state[2 + slot] if slot in spots else 0
        expected = table("DecorationSpriteTable", doll - 1, 1)[0] if doll else 0
        if picture != expected:
            problems.append(f"decoration slot {slot} shows picture {picture}, expected {expected}")
        elif expected:
            at = (h.read8("wSpriteStateData2", base + 5) - 4, h.read8("wSpriteStateData2", base + 4) - 4)
            if at != spots[slot]:
                problems.append(f"decoration slot {slot} stands at {at}, expected {spots[slot]}")
    view = h.read8("wMapViewVRAMPointer") | h.read8("wMapViewVRAMPointer", 1) << 8
    tiles = h.read_bytes("wTileMap", 20 * 18)
    row0, column0 = divmod(view - 0x9800, 32)
    stale = sum(memory[0, 0x9800 + (row0 + y) % 32 * 32 + (column0 + x) % 32] != tiles[y * 20 + x]
                for y in range(18) for x in range(20))
    if stale:
        problems.append(f"{stale} visible background tiles were not redrawn")
    return problems


@dataclass
class RoomTask:
    """One thing to do at the Room PC: open a top-level row and leave it
    (`key` None), or pick table index `choice` for a pick key (f_* or dN)."""

    name: str
    menu: str  # a ROOM_TOP_ROWS key
    key: str | None = None
    choice: int = 0


class RoomMenuErrand(DirectedErrand):
    """Works through a list of RoomTasks at the Dorm's Room PC, then LOGS OFF.

    A submenu stays open after a choice, so the driver navigates from whichever
    menu is on screen toward the current task, and backs out with B when the
    task is elsewhere. A pick counts only once the next menu shows that
    sRoomFurniture/sRoomDecorSlots hold exactly the expected bytes, and a visit
    only once its own menu was seen. (Until 2026-12-16 a visit counted when the
    top menu came back: the submenus had moved behind RoomRunMenu, the errand
    no longer recognized them, and it reported every visit without one choice.)"""

    BUDGET = 1500
    PRESS_LIMIT = 150  # per task

    def __post_init__(self):
        self.tasks: list[RoomTask] = []
        self.index = 0
        self.task_presses = 0
        self.opened = False  # the current visit task's row was chosen
        self.picked = False  # the current pick task's row was chosen
        self.area = -1  # the DECORATIONS row last opened
        self.records_row = 0
        self.expected: list[int] = []
        self.owned: list[int] = []
        self.problems: list[str] = []

    def plan(self, agent) -> list[RoomTask]:
        raise NotImplementedError

    def begin(self, agent) -> None:
        self.expected, self.owned = room_state(agent.h), room_owned(agent.h)
        self.tasks = self.plan(agent)

    def contract_violations(self, after: dict[str, object]) -> list[str]:
        # The Dorm between runs follows the rogue reset, which empties the
        # party, so the base contract's empty-party check does not apply.
        if combined_mons(after) != combined_mons(self.before):
            return ["party+box mon records changed"]
        return []

    def extra_violations(self, agent) -> list[str]:
        problems = list(self.problems)
        if self.index < len(self.tasks):
            problems.append("unfinished: " + ", ".join(task.name for task in self.tasks[self.index:]))
        after, owned = room_state(agent.h), room_owned(agent.h)
        if after != self.expected:
            problems.append(f"room bytes {after}, expected {self.expected}")
        if owned != self.owned:
            problems.append(f"owned bits changed {self.owned} -> {owned}")
        if agent.h.read8("hCurMap") == agent.dorm:
            problems += room_view_problems(agent, after)
        return problems

    def context(self, agent) -> str:
        if not agent.last_wait_caller.startswith("HandleMenuInput"):
            return "text"
        return {"RoomPC": "top", "RoomFurnitureMenu": "furniture", "RoomDecorationsMenu": "decorations",
                "RoomDrawPickList": "pick"}.get(routine_of(agent.last_menu_caller), "other")

    def advance(self) -> None:
        self.index += 1
        self.task_presses = 0
        self.opened = self.picked = False
        self.records_row = 0

    def settle_pick(self, agent) -> None:
        """A menu is back after a choice: the room must hold it, and only it."""
        task = self.tasks[self.index]
        self.expected = room_with_choice(self.expected, task.key, task.choice)
        actual = room_state(agent.h)
        if actual == self.expected:
            self.reached.add(task.name)
            self.reached.add(f"picked:{task.key}")
        else:
            self.problems.append(f"{task.name}: room bytes {actual}, expected {self.expected}")
            self.expected = actual  # report each wrong pick once
        self.advance()

    def toward(self, agent, cursor: int, row: int) -> str:
        if cursor != row:
            return "down" if cursor < row else "up"
        return choose(agent)

    def button(self, agent) -> str:
        where = self.context(agent)
        if where == "text":
            return "a"
        h = agent.h
        cursor = h.read8("hCurrentMenuItem")
        if self.picked:
            self.settle_pick(agent)
        self.task_presses += 1
        if self.index < len(self.tasks) and self.task_presses > self.PRESS_LIMIT:
            self.problems.append(f"{self.tasks[self.index].name}: press limit")
            self.advance()
        if where == "top":
            return self.top_button(agent, cursor)
        task = self.tasks[self.index] if self.index < len(self.tasks) else None
        if where == "other":
            return self.visit_button(agent, task, cursor)
        if task is None or task.key is None or where not in (task.menu, "pick"):
            return "b"
        if where == "furniture":
            return self.toward(agent, cursor, ROOM_FURNITURE_ROWS[task.key])
        area, first = ROOM_DECOR_AREAS[int(task.key[1:])] if task.menu == "decorations" else (-1, 0)
        if where == "decorations":
            self.area = cursor
            return self.toward(agent, cursor, area)
        if not h.read8("wBuffer", 27) | h.read8("wBuffer", 28):  # unfiltered: a SPOT picker
            if area < 0 or self.area != area:
                return "b"
            self.reached.add("spot_picker")
            return self.toward(agent, cursor, int(task.key[1:]) - first)
        ids = agent.room_vendor_ids[ROOM_PICK_VENDOR.get(task.key, "RoomVendorPalsIds")]
        target = room_pick_row(task.choice, ids, h.read_bytes("wBuffer", 8, offset=19))
        if target is None:
            self.problems.append(f"{task.name}: choice {task.choice} is not in the list")
            self.advance()
            return "b"
        row = h.read8("wBuffer", 14) + cursor  # scroll offset + window row
        self.picked = row == target
        return self.toward(agent, row, target)

    def top_button(self, agent, cursor: int) -> str:
        self.reached.add("top_menu")
        log_off = agent.h.read8("wMaxMenuItem")
        if self.index < len(self.tasks) and self.opened and self.tasks[self.index].key is None:
            self.problems.append(f"{self.tasks[self.index].name}: its menu never appeared")
            self.advance()
        if (self.index < len(self.tasks) and self.tasks[self.index].menu == "toggles"
                and log_off <= ROOM_TOP_ROWS["toggles"]):
            self.advance()  # no TOGGLES row before Johto or the Time Warp
        if self.index >= len(self.tasks):
            if cursor == log_off:
                self.reached.add("log_off")
            return self.toward(agent, cursor, log_off)
        row = ROOM_TOP_ROWS[self.tasks[self.index].menu]
        self.opened = cursor == row
        return self.toward(agent, cursor, row)

    def visit_button(self, agent, task: RoomTask | None, cursor: int) -> str:
        """KEY ITEMS, RECORDS, CHALLENGES and TOGGLES: look, change nothing, leave."""
        if (task is None or task.key is not None
                or routine_of(agent.last_menu_caller) != ROOM_VISIT_ROUTINES[task.menu]):
            return "b"
        if task.menu == "records" and self.records_row < len(ROOM_RECORDS_ROWS):
            want = ROOM_RECORDS_ROWS[self.records_row]
            if cursor == want:
                self.records_row += 1
                self.reached.add(f"records:{want}")
            return self.toward(agent, cursor, want)
        self.reached.add(task.name)
        self.advance()
        return "b"


class RoomPCErrand(RoomMenuErrand):
    """Opens every Room PC row and re-picks what the room already holds, so the
    room must be unchanged at the end. CHALLENGES and TOGGLES are only opened
    (changing them would change the run); KEY ITEMS likewise."""

    def plan(self, agent) -> list[RoomTask]:
        tasks = [RoomTask("key_items", "key_items")]
        picks = [("furniture", key) for key in ROOM_FURNITURE_ROWS]
        picks += [("decorations", f"d{slot}") for slot in live_decor_slots(self.expected)]
        for menu, key in picks:
            choice = room_current_choice(self.expected, key)
            ids = agent.room_vendor_ids[ROOM_PICK_VENDOR.get(key, "RoomVendorPalsIds")]
            if room_pick_row(choice, ids, self.owned) is None:
                self.problems.append(f"{key}: the room shows choice {choice}, which is not owned")
                continue
            tasks.append(RoomTask(f"keep_{key}", menu, key, choice))
        return tasks + [RoomTask(menu, menu) for menu in ("records", "challenges", "toggles")]


class RoomDecorErrand(RoomMenuErrand):
    """Redecorates with owned pieces: each furniture category that has another
    owned choice changes, then every spot that furniture leaves gets a
    different doll. The first doll is also removed and put back."""

    def plan(self, agent) -> list[RoomTask]:
        rng = random.Random(f"roomdecor/{agent.report.seed}/{self.run_index}")
        tasks = room_decor_plan(self.expected, self.owned, agent.room_vendor_ids, rng)
        if not tasks:
            self.notes.append("nothing owned to place")
        return tasks


def room_decor_plan(state: list[int], owned: list[int], ids: dict[str, list[int]], rng) -> list[RoomTask]:
    """Furniture first (it decides the live spots), then dolls."""
    def choices(key: str) -> list[int]:
        pieces = ids[ROOM_PICK_VENDOR.get(key, "RoomVendorPalsIds")]
        now = room_current_choice(state, key)
        return [index for index, piece in enumerate(pieces, 1) if is_owned(owned, piece) and index != now]
    tasks = []
    for key in ROOM_FURNITURE_ROWS:
        options = choices(key)
        if options:
            choice = rng.choice(options)
            tasks.append(RoomTask(f"furnish_{key}", "furniture", key, choice))
            state = room_with_choice(state, key, choice)
    removed = False
    for slot in live_decor_slots(state):
        key = f"d{slot}"
        options = choices(key)
        if not options:
            continue
        choice = rng.choice(options)
        tasks.append(RoomTask(f"place_{key}", "decorations", key, choice))
        if not removed:
            removed = True
            tasks += [RoomTask("remove_doll", "decorations", key, 0),
                      RoomTask("replace_doll", "decorations", key, choice)]
        state = room_with_choice(state, key, choice)
    return tasks


# The Credit Exchange's room vendor (custom_functions/room_vendor.asm).
ROOM_SHOP_CATEGORIES = ("Top", "Middle", "Desk", "Plant", "Pals")  # its menu rows
ROOM_SHOP_PALS = ROOM_SHOP_CATEGORIES.index("Pals")
ROOM_SHOP_PURCHASES = 3  # per errand


@dataclass(frozen=True)
class RoomPiece:
    category: int  # menu row
    row: int  # list row
    piece: int  # owned bit
    price: int  # credits


def room_catalog(root: Path) -> list[RoomPiece]:
    """Every piece on sale, from the vendor's *Ids and *Prices tables."""
    ids = room_vendor_ids(root)
    prices: dict[str, list[int]] = {}
    current = None
    for line in (root / "custom_functions/room_vendor.asm").read_text(encoding="utf-8").splitlines():
        line = line.split(";", 1)[0].strip()
        label = re.match(r"^RoomVendor(\w+)Prices:", line)
        price = re.match(r"^bcd2\s+(\d+)$", line)
        if label:
            current = label.group(1)
            prices[current] = []
        elif price and current:
            prices[current].append(int(price.group(1)))
        elif line:
            current = None
    catalog = []
    for category, name in enumerate(ROOM_SHOP_CATEGORIES):
        pieces = ids[f"RoomVendor{name}Ids"]
        if len(pieces) != len(prices[name]):
            raise ValueError(f"{name}: {len(pieces)} pieces but {len(prices[name])} prices")
        catalog += [RoomPiece(category, row, piece, price)
                    for row, (piece, price) in enumerate(zip(pieces, prices[name]))]
    return catalog


def room_shop_plan(catalog: list[RoomPiece], credits: int, owned: list[int], rng) -> list[tuple[str, RoomPiece]]:
    """The counter's work in order: the refusals this balance allows (already
    owned, too dear), a NO and a B at the confirmation, purchases, then the
    first purchase again, which must now be refused."""
    tries = []
    unowned = [piece for piece in catalog if not is_owned(owned, piece.piece)]
    held = [piece for piece in catalog if is_owned(owned, piece.piece)]
    if held:
        tries.append(("owned", rng.choice(held)))
    dear = [piece for piece in unowned if piece.price > credits]
    if dear:
        tries.append(("too_dear", rng.choice(dear)))
    affordable = [piece for piece in unowned if piece.price <= credits]
    if affordable:
        tries += [("decline", rng.choice(affordable)), ("cancel", rng.choice(affordable))]
    bought: list[RoomPiece] = []
    while affordable and len(bought) < ROOM_SHOP_PURCHASES:
        # Furniture, then a doll, then either: both kinds reach the Dorm.
        wanted = [piece for piece in affordable if (piece.category == ROOM_SHOP_PALS) == (len(bought) == 1)]
        piece = rng.choice(affordable if len(bought) > 1 else wanted or affordable)
        bought.append(piece)
        tries.append(("buy", piece))
        credits -= piece.price
        affordable = [other for other in affordable if other.price <= credits and other not in bought]
    if bought:
        tries.append(("owned", bought[0]))
        left = [piece for piece in unowned if piece not in bought and piece.price > credits]
        if left and not dear:
            tries.append(("too_dear", rng.choice(left)))
    return tries


def read_credits(h) -> int:
    """wPlayerCoins, two BCD bytes."""
    high, low = h.read_bytes("wPlayerCoins", 2)
    return int(f"{high:02x}{low:02x}")


class RoomShopErrand(DirectedErrand):
    """The Credit Exchange's room vendor: room_shop_plan's tries, then out.

    After each try the list is back on screen, and the balance and all 64
    owned bits must be exactly what that try allows: a purchase takes the price
    and sets one bit; a refusal, a NO or a B changes nothing. A refusal must
    also never reach the confirmation box, and a purchase must."""

    BUDGET = 1500
    OFFERED = ("decline", "cancel", "buy")  # tries that reach the YES/NO box

    def __post_init__(self):
        self.tries: list[tuple[str, RoomPiece]] = []
        self.index = 0
        self.category = -1  # the category row last opened
        self.picked = self.prompted = False
        self.credits = 0
        self.owned: list[int] = []
        self.problems: list[str] = []

    def begin(self, agent) -> None:
        self.credits, self.owned = read_credits(agent.h), room_owned(agent.h)
        rng = random.Random(f"roomshop/{agent.report.seed}/{self.run_index}")
        self.tries = room_shop_plan(agent.room_catalog, self.credits, self.owned, rng)
        self.notes.append(f"{self.credits} credits")

    def contract_violations(self, after: dict[str, object]) -> list[str]:
        if combined_mons(after) != combined_mons(self.before):  # an empty party is normal here
            return ["party+box mon records changed"]
        return []

    def check_state(self, agent, what: str) -> bool:
        credits, owned = read_credits(agent.h), room_owned(agent.h)
        good = True
        if credits != self.credits:
            self.problems.append(f"{what}: {credits} credits, expected {self.credits}")
            good = False
        if owned != self.owned:
            changed = [piece for piece in range(64) if is_owned(owned, piece) != is_owned(self.owned, piece)]
            self.problems.append(f"{what}: owned bits {changed} are not as expected")
            good = False
        self.credits, self.owned = credits, owned  # report each fault once
        return good

    def settle(self, agent) -> None:
        act, piece = self.tries[self.index]
        what = f"{act} piece {piece.piece} at {piece.price}"
        if act == "buy":
            self.credits -= piece.price
            self.owned = list(self.owned)
            self.owned[piece.piece >> 3] |= 1 << (piece.piece & 7)
        good = self.check_state(agent, what)
        if self.prompted != (act in self.OFFERED):
            self.problems.append(f"{what}: the confirmation box was {'shown' if self.prompted else 'not shown'}")
            good = False
        if good:
            self.reached.add(act)
            if act == "buy":
                self.notes.append(f"bought piece {piece.piece} for {piece.price}")
        self.index += 1
        self.picked = self.prompted = False

    def extra_violations(self, agent) -> list[str]:
        if self.index < len(self.tries):
            self.problems.append("unfinished: " + ", ".join(act for act, _ in self.tries[self.index:]))
        self.check_state(agent, "on leaving")
        return self.problems

    def button(self, agent) -> str:
        if not agent.last_wait_caller.startswith("HandleMenuInput"):
            return "a"
        cursor = agent.h.read8("hCurrentMenuItem")
        routine = routine_of(agent.last_menu_caller)
        if routine == "DisplayTwoOptionMenu":
            act = self.tries[self.index][0] if self.picked and self.index < len(self.tries) else ""
            self.prompted = True
            if act == "cancel":
                return "b"
            want = YES if act == "buy" else NO
            return choose(agent) if cursor == want else ("down" if cursor < want else "up")
        if routine not in ("RoomVendorMenu", "RoomDrawPickList"):
            return "b"
        if self.picked:
            self.settle(agent)
        target = self.tries[self.index][1] if self.index < len(self.tries) else None
        if routine == "RoomVendorMenu":
            self.reached.add("vendor_menu")
            if target is None:
                return "b"
            self.category = cursor
            if cursor == target.category:
                return choose(agent)
            return "down" if cursor < target.category else "up"
        if target is None or target.category != self.category:
            return "b"
        row = agent.h.read8("wBuffer", 14) + cursor  # scroll offset + window row
        if row == target.row:
            self.picked = True
            return choose(agent)
        return "down" if row < target.row else "up"


ERRAND_CLASSES = {"pc": BridgePCErrand, "rental": RentalErrand, "rental_forest": ForestRentalErrand,
                  "lobby": LobbyNPCErrand, "roompc": RoomPCErrand, "roomshop": RoomShopErrand,
                  "roomdecor": RoomDecorErrand}
# Flag kinds that also enable internal kinds.
IMPLIED_KINDS = {"rental": ("rental_forest",)}


def expand_kinds(kinds: frozenset[str]) -> frozenset[str]:
    return frozenset(kinds).union(*(IMPLIED_KINDS.get(kind, ()) for kind in kinds))
