from __future__ import annotations

import hashlib
import io
import json
import logging
import os
from pathlib import Path
import re
from datetime import datetime, timezone
import warnings

logging.disable(logging.WARNING)
warnings.filterwarnings("ignore", message="Using SDL2 binaries from pysdl2-dll.*")

from pyboy import PyBoy


class SymbolTable:
    """Parse RGBDS address symbols while ignoring non-address constant lines."""

    ADDRESS_RE = re.compile(
        r"^(?P<bank>[0-9a-fA-F]{2}):(?P<address>[0-9a-fA-F]{4})\s+(?P<label>\S+)$"
    )

    def __init__(self, path: Path, text: str | None = None):
        self.path = path
        self._symbols: dict[str, tuple[int, int]] = {}
        self._by_bank: dict[int, list[tuple[int, str]]] = {}
        if text is None:
            text = path.read_text(encoding="utf-8")
        for line in text.splitlines():
            match = self.ADDRESS_RE.match(line.strip())
            if match:
                label = match.group("label")
                bank = int(match.group("bank"), 16)
                address = int(match.group("address"), 16)
                self._symbols[label] = (bank, address)
                self._by_bank.setdefault(bank, []).append((address, label))
        for entries in self._by_bank.values():
            entries.sort()

    def copy(self) -> "SymbolTable":
        """A table whose label dict can be changed without touching this one.
        Some tests add fixture labels to h.symbols._symbols; _by_bank is only
        read, so it stays shared."""
        clone = object.__new__(SymbolTable)
        clone.path = self.path
        clone._symbols = dict(self._symbols)
        clone._by_bank = self._by_bank
        return clone

    def get(self, label: str) -> tuple[int, int]:
        try:
            return self._symbols[label]
        except KeyError as error:
            raise KeyError(f"{label!r} is missing from {self.path}") from error

    def bank(self, label: str) -> int:
        return self.get(label)[0]

    def address(self, label: str) -> int:
        return self.get(label)[1]

    def routine_range(self, label: str) -> tuple[int, int, int]:
        """(bank, start, end): from the label up to the next global label."""
        bank, start = self.get(label)
        end = next((address for address, other in self._by_bank.get(bank, ())
                    if address > start and "." not in other), 0x8000)
        return bank, start, end

    def nearest(self, bank: int, address: int) -> str | None:
        candidates = self._by_bank.get(bank, ())
        nearest = None
        for symbol_address, label in candidates:
            if symbol_address > address:
                break
            nearest = (symbol_address, label)
        if nearest is None:
            return None
        symbol_address, label = nearest
        offset = address - symbol_address
        return label if offset == 0 else f"{label}+${offset:x}"


# One entry per ROM stem: (stat signature, rom bytes, rom sha, sym sha, SymbolTable).
# Every harness used to read and hash the 2 MiB ROM and read the .sym twice and
# parse it; across a smoke run that was ~12 GB through WSL's /mnt/c bridge and
# most of the suite's idle CPU (measured 2026-12-22). A worker builds many
# harnesses, so it now reads each pair once and re-reads only if either file's
# size or mtime changes, so a rebuild mid-run is still picked up.
_ARTIFACT_CACHE: dict[str, tuple] = {}


def _load_build_artifacts(rom_path: Path, sym_path: Path):
    """(rom bytearray, rom sha256, sym sha256, private SymbolTable)."""
    signature = tuple((st.st_size, st.st_mtime_ns) for st in (rom_path.stat(), sym_path.stat()))
    entry = _ARTIFACT_CACHE.get(str(rom_path))
    if entry is None or entry[0] != signature:
        rom = rom_path.read_bytes()
        sym = sym_path.read_bytes()
        entry = (signature, rom, hashlib.sha256(rom).hexdigest(),
                 hashlib.sha256(sym).hexdigest(),
                 SymbolTable(sym_path, sym.decode("utf-8")))
        _ARTIFACT_CACHE[str(rom_path)] = entry
    _, rom, rom_sha, sym_sha, table = entry
    return bytearray(rom), rom_sha, sym_sha, table.copy()


# wWildAreaState's "offered this cycle" bits per type (constants/ram_constants.asm:
# bits 0-2 and 7 = WILD_AREA_MASK; WILD_AREA_CAVE/FOREST/CEMETERY are bits 0-2 and
# the facility took bit 7 so old saves keep the count encoding in bits 3-4).
WILD_AREA_OFFER_BITS = {"cave": 0x01, "forest": 0x02, "cemetery": 0x04, "facility": 0x80}
WILD_AREA_OFFER_MASK = 0x87


def fight2_rng_state(seed: int) -> bytes:
    """hRandomAdd, hRandomSub and q[1..8] for an expanded FIGHT 2 seed (>= 100):
    the first 10 bytes of SHA-256 over the seed. Stable across runs and hosts."""
    return hashlib.sha256(b"fight2-seed:%d" % seed).digest()[:10]


class RedRogueHarness:
    TARGET_ROUTE = 0x79  # UNDERGROUND_PATH_WEST_EAST
    LOBBY_MAP = 0xAE  # INDIGO_PLATEAU_LOBBY
    WARP_NO_RETURN = 0xFD
    ROGUE_MAP = 0xFE
    GIOVANNI_TYPE_BITS = 0x20
    FIGHT2_SPEC_MAGIC = 0xD2
    AI_LAYER_NAMES = (
        "REDUNDANT", "BASIC", "TYPES", "SETUP", "SMART",
        "DAMAGE", "THREAT", "PLAN", "RISKY",
    )

    def __init__(
        self,
        repo_root: Path,
        artifacts_dir: Path,
        *,
        sound_emulated: bool = False,
        ram_path: Path | None = None,
        cgb_mode: bool = False,
        rom: str = "pokeblue_debug",
        startup_sensitivity: bool | None = False,
    ):
        """`rom` is the build's file stem: pokeblue_debug (the test build), or
        pokered for build comparisons (compare_builds.py). The
        release builds have no Debug 2 menu, so boot_to_lobby needs the debug one."""
        self.repo_root = repo_root.resolve()
        self.rom_name = rom
        self.rom_path = self.repo_root / f"{rom}.gbc"
        self.sym_path = self.repo_root / f"{rom}.sym"
        if not self.rom_path.is_file() or not self.sym_path.is_file():
            target = {"pokeblue_debug": "blue_debug", "pokered": "red"}.get(rom, rom)
            raise FileNotFoundError(f"{rom}.gbc and {rom}.sym are required; run `make {target}`")
        rom_data, self.rom_sha256, self.sym_sha256, self.symbols = _load_build_artifacts(
            self.rom_path, self.sym_path)
        self._validate_rom_and_symbols(rom_data)
        self._recent_hooks: list[dict[str, object]] = []
        self.hook_errors: list[str] = []  # tracebacks of hook callbacks that raised
        self._registered_hooks: list[tuple[int, int]] = []
        self._hook_callbacks: dict[tuple[int, int], list[object]] = {}
        self.hardware_mode = "CGB" if cgb_mode else "DMG"
        expected_mode = os.environ.get("REDROGUE_PYBOY_EXPECTED_MODE")
        if expected_mode is not None and expected_mode != self.hardware_mode:
            raise ValueError(
                f"test is classified {expected_mode} but requested {self.hardware_mode} mode"
            )

        # PyBoy's cgb=False only declines to force CGB mode. It does not force
        # DMG mode when byte $0143 advertises a CGB-compatible cartridge. The
        # default regression harness therefore uses an in-memory DMG header
        # mirror; opt-in CGB tests retain the authoritative ROM header.
        if not cgb_mode:
            rom_data[0x143] = 0
            header_checksum = 0
            for value in rom_data[0x134:0x14D]:
                header_checksum = (header_checksum - value - 1) & 0xFF
            rom_data[0x14D] = header_checksum
            global_checksum = (
                sum(rom_data) - rom_data[0x14E] - rom_data[0x14F]
            ) & 0xFFFF
            rom_data[0x14E] = global_checksum >> 8
            rom_data[0x14F] = global_checksum & 0xFF
        self._rom_file = io.BytesIO(rom_data)
        self.artifacts_dir = artifacts_dir.resolve()
        self._call_streak = 0
        self._primed_ai_latches = set()
        self._sp_trick_ranges = None
        self._last_call_label = None
        options = {
            "window": "null",
            "sound_emulated": sound_emulated,
            "log_level": "CRITICAL",
            "cgb": cgb_mode,
        }
        if ram_path is None:
            self.pyboy = PyBoy(self._rom_file, **options)
        else:
            with ram_path.resolve().open("rb") as ram_file:
                self.pyboy = PyBoy(
                    self._rom_file, ram_file=ram_file, **options
                )
        if cgb_mode:
            self._install_key1_speed_fix(rom_data)
        # Ordinary regression fixtures choose normal startup at the new steady
        # accessibility screen. None leaves the real input loop for UI tests.
        if "StartupSensitivityChoice.ready" in self.symbols._symbols:
            def choose_startup(_context):
                if startup_sensitivity is not None:
                    target = "enable" if startup_sensitivity else "normal"
                    self.pyboy.register_file.PC = self.address(
                        f"StartupSensitivityChoice.{target}")
            self.register_hook("StartupSensitivityChoice.ready", choose_startup)
        # The cave's deep floor (custom_functions/cave_deep_floor.asm) makes some
        # caves (the run's deep ramp, DeepRampRoll), and every Debug 2 cave, lead to a second floor
        # instead of the premade B1F. Regression fixtures written for the B1F
        # (its ladders, its resident, its cold encounter) get an ordinary cave:
        # an UNDECIDED control pair is decided "not deep" just before the ROM's
        # own decision reads it. Tests of the deep floor set
        # allow_deep_cave_floor = True (they force the pair themselves).
        self.allow_deep_cave_floor = False
        if "CaveDeepAfterFinalize" in self.symbols._symbols:
            def ordinary_cave(_context):
                if self.allow_deep_cave_floor:
                    return
                ctrl = self.address("sProcFacilityGenScratch") + 23
                memory = self.pyboy.memory
                if (memory[1, ctrl], memory[1, ctrl + 1]) == (0x50, 0xAF):   # CAVE_DEEP_UNDECIDED
                    memory[1, ctrl] = 0x00
                    memory[1, ctrl + 1] = 0xFF
            self.register_hook("CaveDeepAfterFinalize", ordinary_cave)
        # The Forest's deep floor is decided in the lobby preload, by the deep ramp (and every
        # Forest under Debug 2, which this harness boots through). Existing Forest
        # fixtures (grotto, rest house, stage events) get an ordinary Forest: the
        # decision's b (1 = deep) is forced to 0 at the label where the ROM reads
        # it, before it moves a grotto encounter or writes the control word. Tests
        # of the Forest's deep floor set allow_deep_forest_floor = True.
        self.allow_deep_forest_floor = False
        if "ForestDeepLobbyDecide.decided" in self.symbols._symbols:
            def ordinary_forest(_context):
                if not self.allow_deep_forest_floor:
                    self.pyboy.register_file.B = 0
            self.register_hook("ForestDeepLobbyDecide.decided", ordinary_forest)
        # The Facility's deep floor, the same way (FacilityDeepLobbyDecide).
        self.allow_deep_facility_floor = False
        if "FacilityDeepLobbyDecide.decided" in self.symbols._symbols:
            def ordinary_facility(_context):
                if not self.allow_deep_facility_floor:
                    self.pyboy.register_file.B = 0
            self.register_hook("FacilityDeepLobbyDecide.decided", ordinary_facility)
        # The Cemetery's two extra floors, by the deep ramp or Debug 2 (CemDeepLobbyDecide).
        # Cemetery fixtures keep their four floors unless a test sets
        # allow_deep_cemetery_floor = True.
        self.allow_deep_cemetery_floor = False
        if "CemDeepLobbyDecide.decided" in self.symbols._symbols:
            def ordinary_cemetery(_context):
                if not self.allow_deep_cemetery_floor:
                    self.pyboy.register_file.B = 0
            self.register_hook("CemDeepLobbyDecide.decided", ordinary_cemetery)
        # AI heuristic execution coverage (AI_BACKLOG L3): with
        # REDROGUE_AI_COVERAGE=<file>, hook every label in ai_heuristics'
        # source-derived inventory and, at close, append one JSON line naming
        # the test and the heuristics it reached. Off by default.
        self._coverage_path = os.environ.get("REDROGUE_AI_COVERAGE")
        self._coverage_hits: set[str] = set()
        self._coverage_detach: list[tuple[tuple[int, int], object]] = []
        if self._coverage_path:
            from ai_heuristics import coverage_labels

            for label in coverage_labels(self.repo_root):
                if label not in self.symbols._symbols:
                    continue  # e.g. the item routines with AI_TRAINER_ITEMS off
                self.register_hook(label, self._coverage_callback(label))

    def _install_key1_speed_fix(self, rom_data: bytearray) -> None:
        """Make KEY1 ($FF4D) bit 7 report the real CPU speed after a switch.

        PyBoy 2.7 stores the raw byte written to KEY1 (`mb.py`: `self.key1 =
        value`) and on STOP does `key1 ^= 0b10000001`. The ROM arms a switch by
        writing $01, so after EVERY switch key1 reads $80: "double speed", even
        when the switch was back to single. Its internal speed flag toggles
        correctly, but the ROM's SetCPUSpeed/SingleCPUSpeed decide from bit 7,
        so from the first switch-down onward they choose wrongly and emulated
        speed stops matching hardware. Measured 2026-09-24: battles ran at
        double speed in PyBoy while BGB read KEY1 $7E (single) at the same point.

        ToggleCPUSpeed is the ROM's only STOP. Its entry bit 7 is the true
        current speed (kept true by this fix), so right after the STOP the
        harness writes what hardware shows: $FE double, $7E single, which is
        what BGB reads there.
        """
        bank, entry = self.symbols.get("ToggleCPUSpeed")
        base = bank * 0x4000 + (entry - 0x4000)
        body = bytes(rom_data[base:base + 64])
        stop = body.find(b"\x10\x00")
        if stop < 0:
            raise ValueError("ToggleCPUSpeed has no STOP; the KEY1 fix needs updating")
        after_stop = entry + stop + 2
        state = {"was_double": False}

        def on_entry(_context) -> None:
            state["was_double"] = bool(self.pyboy.memory[0xFF4D] & 0x80)

        def on_after_stop(_context) -> None:
            self.pyboy.memory[0xFF4D] = 0x7E if state["was_double"] else 0xFE

        self.register_hook("ToggleCPUSpeed", on_entry)
        self.pyboy.hook_register(bank, after_stop, on_after_stop, None)
        self._registered_hooks.append((bank, after_stop))

    def _validate_rom_and_symbols(self, rom_data: bytearray) -> None:
        """Reject obviously stale or structurally incompatible build artifacts."""
        if len(rom_data) == 0 or len(rom_data) % 0x4000:
            raise ValueError(f"invalid ROM size: {len(rom_data)} bytes")
        rom_banks = len(rom_data) // 0x4000
        required = ("Bankswitch", "DebugMenu", "MainInBattleLoop")
        for label in required:
            bank, address = self.symbols.get(label)
            if bank >= rom_banks:
                raise ValueError(
                    f"{self.sym_path.name} places {label} in bank ${bank:02x}, "
                    f"outside the {rom_banks}-bank ROM"
                )
            if bank == 0 and address >= 0x4000:
                raise ValueError(f"invalid ROM0 symbol address for {label}: ${address:04x}")
            if bank and not 0x4000 <= address < 0x8000:
                raise ValueError(f"invalid ROMX symbol address for {label}: ${address:04x}")
        self.symbols.get("wPartySpecies")
        # make writes the ROM after the symbol file. A newer symbol file is a
        # strong indication that these artifacts came from different builds.
        if self.sym_path.stat().st_mtime > self.rom_path.stat().st_mtime + 2:
            raise ValueError(
                f"{self.sym_path.name} is newer than {self.rom_path.name}; "
                f"rebuild {self.rom_path.name} before running PyBoy"
            )

    def _coverage_callback(self, label: str, key: tuple[int, int] | None = None):
        """Records the first hit, then detaches: only reachability is wanted,
        and a hook left on a hot label (AIGetPlayerMoveN runs hundreds of times
        per decision) made a suite ~80x slower (measured 2026-09-30). PyBoy
        cannot deregister a hook from inside its own callback, so the detach is
        queued and done between frames (_drain_coverage). `key` hooks another
        address than the label's own (coverage_inventory.hook_plan)."""
        key = key or self.symbols.get(label)

        def hit(_context) -> None:
            if label not in self._coverage_hits:
                self._coverage_hits.add(label)
                self._coverage_detach.append((key, hit))

        return hit

    def _drain_coverage(self) -> None:
        while self._coverage_detach:
            key, callback = self._coverage_detach.pop()
            callbacks = self._hook_callbacks.get(key, [])
            if callback in callbacks:
                callbacks.remove(callback)
            if not callbacks and key in self._registered_hooks:
                self._registered_hooks.remove(key)
                self._hook_callbacks.pop(key, None)
                self.pyboy.hook_deregister(*key)

    def track_coverage(self, hooks: dict[str, tuple[int, int]]) -> tuple[set[str], list[str]]:
        """Hook each label, at the (bank, address) given for it, until its
        first execution (the same hit-once-and-detach hooks as
        REDROGUE_AI_COVERAGE). Returns the live set of labels hit so far, and
        the labels skipped because their address already holds a hook ($DB)
        put there directly through pyboy.hook_register. Only code may be
        hooked, and no hook next to another: coverage_inventory.hook_plan."""
        skipped = []
        # A hook whose next instruction is another hook wedges PyBoy, so stay
        # 1-3 bytes (one instruction) clear of the hooks already registered
        # (autoplay_screen hooks PlaceString, one byte before PlaceNextChar).
        existing = set(self._hook_callbacks)
        for label, key in hooks.items():
            if key not in self._hook_callbacks and self.pyboy.memory[key[0], key[1]] == 0xDB:
                skipped.append(label)
                continue
            if key not in existing and any((key[0], key[1] + d) in existing for d in (-3, -2, -1, 1, 2, 3)):
                skipped.append(label)
                continue
            self._register_at(key, self._coverage_callback(label, key))
        return self._coverage_hits, skipped

    def _write_coverage(self) -> None:
        import inspect
        import json
        import unittest

        test_id = "unknown"
        for frame in inspect.stack():
            owner = frame.frame.f_locals.get("self")
            if isinstance(owner, unittest.TestCase):
                test_id = owner.id()
                break
        with open(self._coverage_path, "a", encoding="utf-8") as out:
            out.write(json.dumps({"test": test_id, "labels": sorted(self._coverage_hits)}) + "\n")

    def close(self) -> None:
        if self._coverage_path:
            self._write_coverage()
        for bank, address in reversed(self._registered_hooks):
            self.pyboy.hook_deregister(bank, address)
        self._registered_hooks.clear()
        self._hook_callbacks.clear()
        self.pyboy.stop(save=False)

    def register_hook(self, label: str, callback) -> None:
        self._register_at(self.symbols.get(label), callback)

    def _register_at(self, key: tuple[int, int], callback) -> None:
        bank, address = key
        if key in self._hook_callbacks:
            self._hook_callbacks[key].append(callback)
            return
        self._hook_callbacks[key] = [callback]

        def dispatch(context, hook_key=key) -> None:
            for registered_callback in tuple(self._hook_callbacks[hook_key]):
                try:
                    registered_callback(context)
                except Exception:
                    # PyBoy prints a hook's exception and keeps running, so a
                    # broken callback would otherwise surface much later as
                    # something else (a stall). Callers check hook_errors.
                    import traceback

                    self.hook_errors.append(traceback.format_exc(limit=4))
                    raise

        self.pyboy.hook_register(bank, address, dispatch, None)
        self._registered_hooks.append(key)

    def unregister_hook(self, label: str, callback) -> None:
        """Remove only this subscriber, keeping other probes at the same label."""
        key = self.symbols.get(label)
        callbacks = self._hook_callbacks[key]
        callbacks.remove(callback)
        if not callbacks:
            self.pyboy.hook_deregister(*key)
            del self._hook_callbacks[key]
            self._registered_hooks.remove(key)

    def address(self, label: str) -> int:
        return self.symbols.address(label)

    # Every label in the banked WRAM window uses bank 1 ($D000-$DFFF on CGB; the
    # .sym has no labels in banks 2-7). The ROM switches SVBK to other banks for
    # short copies, such as MakeOverworldBGMapAttributes' bank 2 loops, and a
    # frame can end inside one. A flat read then returned that bank's byte:
    # wOptionalEncounterSpecies read 4 instead of Snorlax's $84 in the CGB cold
    # move tests. So these helpers address bank 1 directly on CGB.
    WRAMX_START, WRAMX_END = 0xD000, 0xE000

    def _wram_bank1(self, address: int) -> bool:
        return self.hardware_mode == "CGB" and self.WRAMX_START <= address < self.WRAMX_END

    def read8(self, label: str, offset: int = 0) -> int:
        address = self.address(label) + offset
        if self._wram_bank1(address):
            return self.pyboy.memory[1, address]
        return self.pyboy.memory[address]

    # One-decision AI answers that AIClearDecisionCaches empties at the start of
    # every real decision. call_routine empties them too unless the test wrote
    # one since the previous call (see call_routine).
    AI_DECISION_LATCHES = ("wAIPlayerKOCache", "wAIReliableKOFound")

    def write8(self, label: str, value: int, offset: int = 0) -> None:
        if label in self.AI_DECISION_LATCHES and offset == 0:
            self._primed_ai_latches.add(label)
        address = self.address(label) + offset
        if self._wram_bank1(address):
            self.pyboy.memory[1, address] = value & 0xFF
            return
        self.pyboy.memory[address] = value & 0xFF

    SEEN_MASK_BYTES = 3  # PARTY_LENGTH * NUM_MOVES / 8

    def reveal_player_moves(self, party_slot: int, move_slots, *, clear: bool = False) -> None:
        """Mark move slots as revealed by one player party member.

        Mirrors wAISeenPlayerMoveMask (ram/wram.asm): byte = party_slot // 2,
        odd party slots use the high nibble, bit n = move slot n. clear=True
        zeroes the whole mask first.
        """
        if not 0 <= party_slot <= 5:
            raise ValueError("party_slot must be 0-5")
        if clear:
            for index in range(self.SEEN_MASK_BYTES):
                self.write8("wAISeenPlayerMoveMask", 0, offset=index)
        value = self.read8("wAISeenPlayerMoveMask", offset=party_slot // 2)
        for slot in move_slots:
            if not 0 <= slot <= 3:
                raise ValueError("move slots must be 0-3")
            value |= 1 << (slot + 4 * (party_slot & 1))
        self.write8("wAISeenPlayerMoveMask", value, offset=party_slot // 2)

    def revealed_player_moves(self, party_slot: int) -> list[int]:
        """Move slots currently marked revealed for one player party member."""
        value = self.read8("wAISeenPlayerMoveMask", offset=party_slot // 2)
        nibble = (value >> (4 * (party_slot & 1))) & 0xF
        return [slot for slot in range(4) if nibble & (1 << slot)]

    def seed_rng(self, seed) -> None:
        """Deterministically seed the CMWC RNG state from a 4-element seed.

        This only needs to be reproducible across runs, not statistically
        ideal: the same seed must always produce the same wRandomTable
        contents. wRandomCarry (offset 1) is kept below 253, the generator's
        hard invariant; wRandomIndex (offset 0) is fixed at 1, a valid
        running-generator lag index (1..8); the 8 wRandomQ lag bytes
        (offsets 2..9) accept any byte value and are the TOP byte of a
        32-bit LCG stepped 8 times, so every bit of all four seed bytes
        reaches the table and different seeds give clearly different tables.
        """
        values = [int(value) & 0xFF for value in seed]
        while len(values) < 4:
            values.append(0)
        values = values[:4]

        self.write8("hRandomAdd", values[0])
        self.write8("hRandomSub", values[1])

        index = 1
        carry = values[2] % 253

        # Carry the whole 4-byte seed in 32 bits. Folding it into 16 first
        # would let two distinct corpus seeds collide onto one q table, and
        # since Random_ takes no input from hRandomAdd/hRandomSub those two
        # seeds would then produce an identical stream - silently turning a
        # 128-seed generator corpus into fewer than 128 distinct layouts.
        lcg_state = (
            (values[0] << 24) | (values[1] << 16) | (values[2] << 8) | values[3]
        )
        if lcg_state == 0:
            lcg_state = 0xACE1ACE1

        # Keep the TOP byte. A step mod 2^32 only carries upward, so bit n of
        # the result depends only on input bits 0..n. The old `>> 16` kept
        # bits 16-23, which never see bits 24-31 - exactly where values[0]
        # sits - so seeds differing only in their first element produced the
        # IDENTICAL table (measured 2026-09-25: [0, 11, 17, 23] and
        # [1, 11, 17, 23] rolled the same $9f/$a2/$d1). values[0]'s only other
        # use is hRandomAdd, which Random overwrites and never reads. Bits
        # 24-31 depend on every input bit.
        q_bytes = []
        for _ in range(8):
            lcg_state = (lcg_state * 1103515245 + 12345) & 0xFFFFFFFF
            q_bytes.append((lcg_state >> 24) & 0xFF)

        table = [index, carry] + q_bytes
        for offset, value in enumerate(table):
            self.write8("wRandomTable", value, offset=offset)

    def plant_sentinels(self, values: dict[str, int]) -> dict[str, int]:
        """Write named borrowed-state sentinels and return the expected snapshot."""
        expected = {label: value & 0xFF for label, value in values.items()}
        for label, value in expected.items():
            self.write8(label, value)
        return expected

    def assert_sentinels(self, expected: dict[str, int]) -> None:
        """Fail with every borrowed byte that was not restored by a routine."""
        changed = {
            label: {"expected": value, "actual": self.read8(label)}
            for label, value in expected.items()
            if self.read8(label) != value
        }
        if changed:
            raise AssertionError(f"borrowed state was not restored: {changed}")

    def read_bytes(self, label: str, length: int, offset: int = 0) -> list[int]:
        start = self.address(label) + offset
        if self.hardware_mode != "CGB" or start + length <= self.WRAMX_START or start >= self.WRAMX_END:
            return list(self.pyboy.memory[start : start + length])
        return [
            self.pyboy.memory[1, address] if self._wram_bank1(address) else self.pyboy.memory[address]
            for address in range(start, start + length)
        ]

    def read_sram_bytes(self, label: str, length: int, bank: int = 1) -> list[int]:
        start = self.address(label)
        self.pyboy.memory[0x0000] = 0x0A
        self.pyboy.memory[0x4000] = bank
        values = list(self.pyboy.memory[start : start + length])
        self.pyboy.memory[0x0000] = 0
        return values

    def write_sram_bytes(self, label: str, values, bank: int = 1) -> None:
        start = self.address(label)
        self.pyboy.memory[0x0000] = 0x0A
        self.pyboy.memory[0x4000] = bank
        for offset, value in enumerate(values):
            self.pyboy.memory[start + offset] = value & 0xFF
        self.pyboy.memory[0x0000] = 0

    def save_state(self, file_object) -> None:
        """Save a deterministic trial baseline to an open binary file."""
        self.pyboy.save_state(file_object)

    def load_state(self, file_object) -> None:
        """Restore a trial baseline from an open binary file."""
        file_object.seek(0)
        self.pyboy.load_state(file_object)
        self._call_streak = 0
        self._snapshot_park_registers()

    def tick(self, frames: int = 1, *, render: bool = False) -> None:
        self._park_registers = None  # time moved: the machine is no longer at the park
        for _ in range(frames):
            self.pyboy.tick(render=render)
            if self._coverage_detach:
                self._drain_coverage()

    _PARK_REGISTER_NAMES = ("A", "B", "C", "D", "E", "F", "HL", "PC", "SP")
    _park_registers = None

    def _snapshot_park_registers(self) -> None:
        """Remember the interrupted context's registers at a park (or a loaded state).

        call_routine resumes the parked code with these, not with whatever the test
        wrote into the register file as the callee's inputs. Measured 2026-10-28
        (Crystal audio port): parks now land mid-_UpdateSound, where de is the live
        music-data pointer; a test that set D/E for LoadEnemyFrontSprite before
        call_routine resumed the engine on vFrontPic, ran away and left SP in $C3xx.
        """
        rf = self.pyboy.register_file
        self._park_registers = {name: getattr(rf, name) for name in self._PARK_REGISTER_NAMES}

    def cycle_count(self) -> int:
        """Return PyBoy's current CPU-cycle counter for performance telemetry."""
        counter = getattr(self.pyboy, "_cycles", None)
        if not callable(counter):
            raise RuntimeError("this PyBoy build does not expose the _cycles() counter")
        return int(counter())

    def tap(self, button: str, frames: int = 2) -> None:
        self.pyboy.button_press(button)
        self.tick(frames)
        self.pyboy.button_release(button)
        self.tick(frames)

    def move_tile(self, direction: str) -> None:
        # Deliberately a single short press: holding longer walks TWO tiles and
        # breaks the procedural-stage tests. Door entry needs a longer hold than
        # this, but that belongs in enter_stage_door1, not here.
        self.pyboy.button_press(direction)
        self.tick(20)
        self.pyboy.button_release(direction)
        self.tick(4)

    def wait_until(self, predicate, description: str, limit: int = 2400) -> int:
        for frame in range(limit):
            self.pyboy.tick(render=False)
            if self._coverage_detach:
                self._drain_coverage()
            if predicate():
                return frame
        raise AssertionError(
            f"Timed out waiting for {description} after {limit} frames: "
            f"{json.dumps(self.diagnostic_state(), sort_keys=True)}"
        )

    def hook_flag(self, label: str, action=None) -> dict[str, int]:
        state = {"count": 0}

        def callback(_context) -> None:
            state["count"] += 1
            self._record_hook(label)
            if action is not None:
                action()

        self.register_hook(label, callback)
        state["_callback"] = callback
        return state

    def unhook_flag(self, label: str, state: dict) -> None:
        """Remove a hook_flag subscriber. A loop that calls hook_flag on every
        pass must call this, or each pass adds a callback that runs on every
        later hit: on a label hit every frame (a map script) the run slows
        quadratically (measured 2026-12-06: 4,000 callbacks after 800 Cemetery
        layouts, 15 s per 100 rising to 58 s)."""
        self.unregister_hook(label, state.pop("_callback"))

    def _record_hook(self, label: str) -> None:
        self._recent_hooks.append(
            {"label": label, "frame": self.pyboy.frame_count, "pc": self.pyboy.register_file.PC}
        )
        del self._recent_hooks[:-16]

    def hook_ai_scores(self) -> list[dict[str, object]]:
        """Capture scores plus the move ultimately selected for each AI decision."""
        records: list[dict[str, object]] = []
        decision_counter = {"value": 0}
        pending: dict[str, object] = {
            "active": False,
            "record": None,
            "records": [],
            "layer_snapshots": [],
            "enabled_layers": set(),
            "start_cycle": 0,
        }

        def begin(_context) -> None:
            decision_counter["value"] += 1
            pending["active"] = True
            pending["record"] = None
            pending["records"] = []
            pending["layer_snapshots"] = []
            pending["enabled_layers"] = set()
            pending["start_cycle"] = self.cycle_count()

        def layer_start(_context) -> None:
            if not pending["active"]:
                return
            layer = self.pyboy.register_file.B
            if layer >= len(self.AI_LAYER_NAMES):
                return
            pending["layer_snapshots"].append(
                {"layer": layer, "scores": self.read_bytes("wBuffer", 4)}
            )

        def personality_start(_context) -> None:
            # AIRunPersonality runs after the layer loop at every tier. Without
            # its own snapshot its lean was charged to the last layer slot
            # (RISKY, even where RISKY is disabled): FU5, 2026-11-13.
            if not pending["active"]:
                return
            pending["layer_snapshots"].append(
                {"layer": "PERSONALITY", "scores": self.read_bytes("wBuffer", 4)}
            )

        def layer_return(_context) -> None:
            if not pending["active"]:
                return
            # The dispatcher pushed BC before jumping to the layer. At the
            # shared return seam, saved C/B are the next two stack bytes.
            stack_pointer = self.pyboy.register_file.SP
            layer = self.pyboy.memory[(stack_pointer + 1) & 0xFFFF]
            if layer < len(self.AI_LAYER_NAMES):
                pending["enabled_layers"].add(layer)

        def capture(_context) -> None:
            if not pending["active"]:
                return
            scores = self.read_bytes("wBuffer", 4)
            moves = self.read_bytes("wEnemyMonMoves", 4)
            legal_scores = [score for score, move in zip(scores, moves) if move]
            best_score = min(legal_scores)
            eligible_slots = [
                slot
                for slot, (score, move) in enumerate(zip(scores, moves))
                if move and score == best_score
            ]
            tier = max(0, self.read8("wAITier") - 1)
            snapshots = list(pending["layer_snapshots"])
            layer_trace = []
            for index, snapshot in enumerate(snapshots):
                before = snapshot["scores"]
                after = snapshots[index + 1]["scores"] if index + 1 < len(snapshots) else scores
                layer = snapshot["layer"]
                personality = layer == "PERSONALITY"
                layer_trace.append(
                    {
                        "layer": layer if personality else self.AI_LAYER_NAMES[layer],
                        "enabled": personality or layer in pending["enabled_layers"],
                        "before": before,
                        "after": after,
                        "delta": [new - old for old, new in zip(before, after)],
                    }
                )
            records.append(
                {
                    "scores": scores,
                    "moves": moves,
                    "eligible_slots": eligible_slots,
                    "tier": tier,
                    "decision": decision_counter["value"],
                    "decision_cycles": self.cycle_count() - int(pending["start_cycle"]),
                    "layer_trace": layer_trace,
                    "frame": self.pyboy.frame_count,
                }
            )
            if len(eligible_slots) == 1:
                records[-1]["selected_slot"] = eligible_slots[0]
            pending["record"] = len(records) - 1
            pending["records"].append(len(records) - 1)

        def explosion_veto(_context) -> None:
            # AIExplosionTradeVeto.masked: a = the slots the trade policy forbids
            if pending["record"] is not None:
                records[int(pending["record"])]["explosion_vetoed"] = self.pyboy.register_file.A

        def selected(_context) -> None:
            record_index = pending["record"]
            if record_index is None:
                return
            selection = {
                "selected_slot": self.read8("wEnemyMoveListIndex"),
                "selected_move": self.pyboy.register_file.A,
            }
            for index in pending["records"]:
                records[int(index)].update(selection)
            pending["active"] = False
            pending["record"] = None

        for label, callback in (
            ("AIEnemyTrainerChooseMoves", begin),
            ("AIEnemyTrainerChooseMoves.nextLayer", layer_start),
            ("AIEnemyTrainerChooseMoves.layerReturn", layer_return),
            ("AIEnemyTrainerChooseMoves.layersDone", personality_start),
            ("AIEnemyTrainerChooseMoves.loopFindMinimumEntries", capture),
            ("AIExplosionTradeVeto.masked", explosion_veto),
            ("SelectEnemyMove.done", selected),
            ("MainInBattleLoop.noLinkBattle", selected),
        ):
            self.register_hook(label, callback)
        return records

    def hook_ai_personality_timing(self) -> list[dict[str, object]]:
        """Measure AIRunPersonality exactly through the score-minimum seam."""
        records: list[dict[str, object]] = []
        pending: dict[str, object | None] = {
            "start_cycle": None,
            "trainer_class": None,
            "trainer_no": None,
            "scores_before": None,
        }

        def begin(_context) -> None:
            pending["start_cycle"] = self.cycle_count()
            pending["trainer_class"] = self.read8("wTrainerClass")
            pending["trainer_no"] = self.read8("wTrainerNo")
            pending["scores_before"] = self.read_bytes("wBuffer", 4)

        def finish(_context) -> None:
            start_cycle = pending["start_cycle"]
            trainer_class = pending["trainer_class"]
            trainer_no = pending["trainer_no"]
            scores_before = pending["scores_before"]
            if (
                start_cycle is None
                or trainer_class is None
                or trainer_no is None
                or scores_before is None
            ):
                return
            end_cycle = self.cycle_count()
            records.append(
                {
                    "trainer_class": trainer_class,
                    "trainer_no": trainer_no,
                    "start_cycle": start_cycle,
                    "end_cycle": end_cycle,
                    "cycles": end_cycle - start_cycle,
                    "scores_before": scores_before,
                    "scores_after": self.read_bytes("wBuffer", 4),
                }
            )
            pending["start_cycle"] = None
            pending["trainer_class"] = None
            pending["trainer_no"] = None
            pending["scores_before"] = None

        self.register_hook("AIRunPersonality", begin)
        self.register_hook(
            "AIEnemyTrainerChooseMoves.loopFindMinimumEntries", finish
        )
        return records

    def hook_trainer_ai_calls(self) -> list[dict[str, object]]:
        """Measure the enemy's commit-time AI: AICommitEnemyTurn entry to its
        .done seam, just after TrainerAI returns (ai_turn_plan.asm).

        Since the 2026-10-22 turn plan, TrainerAI runs at commit, before the
        turn-order comparison, so the old enemy-first/player-first caller split
        no longer exists. caller_path is "planned" when the turn was decided
        before the battle menu (the span is then only TrainerAI playing the plan
        back, plus a move choice if the menu freed a locked mon), "unplanned"
        when the whole decision runs here (forced turns, AIPsychicClasses).
        outcome is "item_or_switch" when TrainerAI spent the turn (carry at
        .done), else "move". The plan's own cost, before the menu, is
        probe_ai_switch_latency.py's span, not this one.
        """
        records: list[dict[str, object]] = []
        pending: dict[str, object] = {"active": False}
        planned_bit = 1 << 5  # AI_TURN_PLANNED_BIT (constants/ai_constants.asm)

        def begin(_context) -> None:
            pending["active"] = True
            pending["caller_path"] = (
                "planned" if self.read8("wAITurnPlan") & planned_bit else "unplanned"
            )
            pending["start_cycle"] = self.cycle_count()
            pending["start_frame"] = self.pyboy.frame_count

        def finish(_context) -> None:
            if not pending["active"]:
                return
            end_cycle = self.cycle_count()
            start_cycle = int(pending["start_cycle"])
            carry = bool(self.pyboy.register_file.F & 0x10)
            records.append(
                {
                    "caller_path": pending["caller_path"],
                    "outcome": "item_or_switch" if carry else "move",
                    "start_cycle": start_cycle,
                    "end_cycle": end_cycle,
                    "cycles": end_cycle - start_cycle,
                    "start_frame": int(pending["start_frame"]),
                    "end_frame": self.pyboy.frame_count,
                }
            )
            pending["active"] = False

        self.register_hook("AICommitEnemyTurn", begin)
        self.register_hook("AICommitEnemyTurn.done", finish)
        return records

    def hook_enemy_send_out(self) -> list[dict[str, object]]:
        """Trace replacement selection through EnemySendOut's real farcall path."""
        records: list[dict[str, object]] = []
        pending: dict[str, object] = {}

        def begin(_context) -> None:
            pending.clear()
            pending.update(
                {
                    "frame": self.pyboy.frame_count,
                    "previous_slot": self.read8("wEnemyMonPartyPos"),
                }
            )

        def ranked(_context) -> None:
            pending.update(
                {
                    "best_score": self.read8("wBuffer", 18),
                    "ranked_slot": self.read8("wBuffer", 19),
                }
            )

        def selected(_context) -> None:
            # Post-KO refinement may run several legacy ranking passes. Read
            # the final result after it restores its winning candidate.
            pending["best_score"] = self.read8("wBuffer", 18)
            pending["ranked_slot"] = self.read8("wBuffer", 19)
            pending["selected_slot"] = self.read8("hWhichPokemon")
            records.append(dict(pending))

        self.register_hook("EnemySendOutFirstMon.next", begin)
        # The ranking pass is shared with AIShouldSwitch's better-reserve check
        # (2026-09-29); `begin` resets per send-out, so the last ranking before
        # `selected` is always the send-out's own.
        self.register_hook("AIRankSendOutCandidatesBelow.done", ranked)
        self.register_hook("EnemySendOutFirstMon.next3", selected)
        return records

    def hook_turn_telemetry(self) -> list[dict[str, object]]:
        """Record battle state and CPU cycles at each turn and action seam."""
        records: list[dict[str, object]] = []

        def current() -> dict[str, object] | None:
            return records[-1] if records else None

        def begin(_context) -> None:
            if records and "end_cycle" not in records[-1]:
                records[-1]["end_cycle"] = self.cycle_count()
            records.append(
                {
                    "turn": len(records) + 1,
                    "frame": self.pyboy.frame_count,
                    "start_cycle": self.cycle_count(),
                    "player_hp": self.read_bytes("wBattleMonHP", 2),
                    "enemy_hp": self.read_bytes("wEnemyMonHP", 2),
                    "player_slot": self.read8("wPlayerMonNumber"),
                    "enemy_slot": self.read8("wEnemyMonPartyPos"),
                }
            )

        def choices(_context) -> None:
            record = current()
            if record is not None:
                record["player_move"] = self.read8("wTestBattlePlayerSelectedMove")
                record["enemy_move"] = self.read8("wEnemySelectedMove")

        def player_action(_context) -> None:
            record = current()
            if record is not None:
                record["player_acted"] = True

        def enemy_action(_context) -> None:
            record = current()
            if record is not None:
                record["enemy_acted"] = True

        def finish(_context) -> None:
            record = current()
            if record is not None and "end_cycle" not in record:
                record["end_cycle"] = self.cycle_count()

        for label, callback in (
            ("MainInBattleLoop", begin),
            ("MainInBattleLoop.noLinkBattle", choices),
            ("ExecutePlayerMove", player_action),
            ("ExecuteEnemyMove", enemy_action),
            ("TrainerBattleVictory", finish),
            ("HandlePlayerBlackOut", finish),
        ):
            self.register_hook(label, callback)
        return records

    def inject_fight2_spec(
        self,
        player: list[dict[str, object]],
        enemy: list[dict[str, object]],
        *,
        trainer_class: int,
        ai_tier: int,
    ) -> None:
        """Write a declarative FIGHT 2 team fixture into debug SRAM.

        ⚠ `trainer_class` is an OPPONENT id (OPP_* = class + OPP_ID_OFFSET,
        from source_constants.parse_trainer_constants), NOT the raw class index
        (parse_trainer_class_indexes). .buildInjected stores it in wCurOpponent,
        and the battle derives wTrainerClass by subtracting the offset.

        A raw index used to be accepted silently. Measured 2026-09-25: class 31
        (COOLTRAINER_M) became wTrainerClass 127, TrainerAI read row 127 of a
        63-row TrainerAIPointers table (whatever ROM bytes follow it), jumped to
        $FAC9, ran into $FF00 (rP1 reads $CF = rst $08) and far-called $FF:0000
        into the RST 38 trap. Because the bad row is "whatever follows the
        table", the crash moved with every ROM layout change. Hence the check.
        """
        from source_constants import parse_trainer_constants

        opponent_ids = set(parse_trainer_constants(
            self.repo_root / "constants" / "trainer_constants.asm"
        ).values())
        if trainer_class not in opponent_ids:
            raise ValueError(
                f"trainer_class={trainer_class} is not an OPP_* opponent id; pass "
                "parse_trainer_constants(...)[NAME], not parse_trainer_class_indexes"
            )
        if not 1 <= len(player) <= 6 or not 1 <= len(enemy) <= 6:
            raise ValueError("FIGHT 2 scenarios require 1-6 mons on each side")
        if not 0 <= ai_tier <= 3:
            raise ValueError("AI tier must be 0-3")

        def encode_mon(mon: dict[str, object]) -> list[int]:
            moves = list(mon["moves"])
            if len(moves) > 4:
                raise ValueError("A scenario mon may have at most four moves")
            moves.extend([0] * (4 - len(moves)))
            species = int(mon["species"])
            level = int(mon["level"])
            if not 1 <= species <= 255 or not 1 <= level <= 100:
                raise ValueError("Scenario species and level are out of range")
            return [species, level, *(int(move) for move in moves)]

        entries = player + ([{"species": 1, "level": 1, "moves": []}] * (6 - len(player)))
        entries += enemy + ([{"species": 1, "level": 1, "moves": []}] * (6 - len(enemy)))
        payload = [
            self.FIGHT2_SPEC_MAGIC,
            len(player),
            len(enemy),
            trainer_class,
            ai_tier + 1,
        ]
        for mon in entries:
            payload.extend(encode_mon(mon))
        self.write_sram_bytes("sDebugFight2Spec", payload)

    def boot_debug1(self, destination_map: int) -> None:
        debug_menu = self.hook_flag("DebugMenu")

        self.tick(240)
        self.pyboy.button_press("select")
        for _ in range(300):
            self.tap("start", 1)
            if debug_menu["count"]:
                break
        self.pyboy.button_release("select")
        if not debug_menu["count"]:
            raise AssertionError("DebugMenu was not reached")

        entered = self.hook_flag("SpecialEnterMap")
        overworld = self.hook_flag("OverworldLoop")
        self.tick(30)
        self.tap("down")
        self.tap("down")
        self.tap("a")
        self.wait_until(
            lambda: self.read8("hCurMap") == destination_map,
            "the Debug 1 destination",
            2400,
        )
        # hCurMap is written from wDefaultMap BEFORE the Debug 1 intro dialogue
        # plays, so it is not an "arrived" signal (measured 2026-09-24: the old
        # return point was mid-dialogue). Advance the intro until the special
        # warp actually enters the map, then wait for the overworld loop.
        for _ in range(400):
            if entered["count"]:
                break
            self.tap("a", 4)
            self.tick(8)
        if not entered["count"]:
            raise AssertionError("Debug 1 intro never reached SpecialEnterMap")
        self.wait_until(
            lambda: overworld["count"] > 0,
            "the overworld loop after the Debug 1 intro",
            2400,
        )
        self.tick(180)

    def set_difficulty(self, name: str = "HARD") -> None:
        """Write a LEVELS setting into wOptions2 (DIFFICULTY_<name>). HARD is the
        balance baseline (0% levels, the original AI ladder); a fresh boot is on
        NORMAL, the new-game default, which is -10% since 2026-10-09. Tests that
        derive expected levels from the balance knobs pin HARD after booting.
        Affects what is built AFTER the call, not a battle already set up."""
        from source_constants import parse_rgbds_constants
        ram = parse_rgbds_constants(self.repo_root / "constants" / "ram_constants.asm")
        mask, value = ram["DIFFICULTY_MASK"], ram[f"DIFFICULTY_{name}"]
        self.write8("wOptions2", (self.read8("wOptions2") & ~mask & 0xFF) | value)

    def boot_fight2(self, seed: int = 1) -> None:
        """Seeds 1-99 are typed into the in-ROM prompt, exactly as a player would.
        Seeds 100-65535 (2026-11-12, for wider AI benchmarks) type 1 and then,
        once DebugFight2Entry.seedRNG has run, overwrite the whole CMWC state with
        a deterministic expansion of the seed (fight2_rng_state). Same contract as
        .seedRNG: wRandomIndex 1, wRandomCarry 0 (below 253), any q[] bytes."""
        if not 1 <= seed <= 0xFFFF:
            raise ValueError("FIGHT 2 seed must be in the range 1-65535")
        if seed > 99:
            state = fight2_rng_state(seed)

            def expand_seed() -> None:
                if not expanded:
                    expanded.append(seed)
                    self.write8("hRandomAdd", state[0])
                    self.write8("hRandomSub", state[1])
                    self.write8("wRandomTable", 1)
                    self.write8("wRandomTable", 0, offset=1)
                    for i, value in enumerate(state[2:10]):
                        self.write8("wRandomTable", value, offset=2 + i)

            expanded: list[int] = []
            self.hook_flag("DebugFight2Entry.loop", action=expand_seed)
            seed = 1
        debug_menu = self.hook_flag("DebugMenu")
        quantity_menu = self.hook_flag("DisplayChooseQuantityMenu")
        battle_ready = self.hook_flag("MainInBattleLoop")
        menu_up = self.hook_flag("DisplayBattleMenu")

        self.tick(240)
        self.pyboy.button_press("select")
        for _ in range(300):
            self.tap("start", 1)
            if debug_menu["count"]:
                break
        self.pyboy.button_release("select")
        if not debug_menu["count"]:
            raise AssertionError("DebugMenu was not reached")

        self.tick(30)
        self.tap("down")
        self.tap("a")
        self.wait_until(
            lambda: quantity_menu["count"] >= 1,
            "the FIGHT 2 seed prompt",
            600,
        )
        for _ in range(100):
            current = self.read8("wItemQuantity")
            if current == seed:
                break
            self.tap("up" if current < seed else "down")
        else:
            raise AssertionError(f"Could not select FIGHT 2 seed {seed}")
        self.tap("a")
        for _ in range(300):
            self.tap("a", 1)
            self.tick(15)
            if battle_ready["count"]:
                break
        if not battle_ready["count"]:
            raise AssertionError(
                "FIGHT 2 did not reach the live battle loop: "
                f"{json.dumps(self.diagnostic_state(), sort_keys=True)}"
            )
        # The enemy plans its turn between the loop top and the battle menu
        # (ai_turn_plan.asm, 2026-10-22), for a frame or more. Parking inside
        # that pass hijacked it mid-ranking, with wEnemyMonType/wPlayerMoveType
        # still forged: measured, ReadTrainer then fielded a non-gambler set and
        # OptCycleCheat lost hCurrentMenuItem, while one frame later both
        # passed. Booted means the menu is up and the turn-1 plan is done, so a
        # board set up after boot reaches the AI from turn 2 (or through a hook
        # on AIPlanEnemyTurn). No input is sent: the menu waits on its own.
        if "AIPlanEnemyTurn" in self.symbols._symbols:
            for _ in range(240):
                if menu_up["count"]:
                    break
                self.tick(1)
            else:
                raise AssertionError("FIGHT 2 never reached the battle menu")
        # Leave the CPU somewhere safe to interrupt. The loop above stops on a
        # hook firing, so without this the resume point is whatever instruction
        # the frame boundary happened to land on - see park_before_hijack for the
        # measured case where that difference alone turned three passing tests
        # into a runaway RST 38. Parking HERE rather than only inside
        # call_routine matters for tests that save_state right after booting and
        # replay it: their baseline then already holds a safe PC, so restoring it
        # needs no extra ticking that would advance past what they measure.
        self.park_before_hijack()

    def enable_disposable_sram_consent(self) -> None:
        """Explicit test-only policy, scoped to ConfirmNewGameOverwrite.

        Call only for an SRAM image owned by the test. Ordinary harness boots
        and cancellation tests retain the game's default NO protection.
        Choreography follows test_new_game_consent: advance warning, wait for
        the two-option menu, UP from default NO, then A. Never writes a cursor.
        """
        state = {"active": False, "menu_frame": None, "events": []}
        self.disposable_sram_consent = state

        def observe(kind):
            def callback(_):
                if kind in ("consent_accepted", "initialization_entered", "gameplay_ready") and any(
                        event["kind"] == kind for event in state["events"]):
                    return
                state["events"].append({"kind": kind, "frame": self.pyboy.frame_count})
                if kind == "discard_prompt":
                    state.update(active=True, menu_frame=None, started=self.pyboy.frame_count)
                elif kind in ("consent_accepted", "initialization_entered"):
                    state["active"] = False
            return callback

        for label, kind in (("StartNewGame", "new_game_attempted"),
                            ("ConfirmNewGameOverwrite.prompt", "discard_prompt"),
                            ("ConfirmNewGameOverwrite.invalidate", "consent_accepted"),
                            ("OakSpeech", "initialization_entered"),
                            ("JoypadOverworld", "gameplay_ready")):
            self.register_hook(label, observe(kind))

        def menu_ready(_):
            if state["active"] and state["menu_frame"] is None:
                state["menu_frame"] = self.pyboy.frame_count
        self.register_hook("DisplayTwoOptionMenu.storeCurrentMenuItem", menu_ready)

    def step_disposable_sram_consent(self, press=None) -> bool:
        state = getattr(self, "disposable_sram_consent", None)
        if not state or not state["active"]:
            return False
        now = self.pyboy.frame_count
        if now - state["started"] > 600:
            raise AssertionError("disposable SRAM discard consent did not complete")
        press = press or self.tap
        if state["menu_frame"] is None:
            press("a")
        elif now - state["menu_frame"] < 20:
            self.tick(1)
        else:
            press("up" if self.read8("hCurrentMenuItem") == 1 else "a")
        return True

    def boot_to_lobby(
        self,
        battle_count: int = 11,
        ai_tier: int | None = None,
        encounter_kind: int = 1,
        wild_type: str | None = None,
    ) -> None:
        """wild_type ("cave"/"forest"/"cemetery"/"facility", with encounter_kind
        4) makes the game's own picker choose that type: the other three are
        marked already offered this cycle in wWildAreaState, so the lobby rolls
        and PRELOADS it exactly as in play. For fixtures configured after boot,
        preload_and_enter_wild_area queues a new preload at a lobby-script
        boundary; neither path injects a generator into interrupted VBlank work."""
        if wild_type is not None and wild_type not in WILD_AREA_OFFER_BITS:
            raise ValueError(f"wild_type must be one of {sorted(WILD_AREA_OFFER_BITS)}")
        if not 1 <= battle_count <= 99:
            raise ValueError("Battle count must be 1-99")
        if ai_tier is not None and not 0 <= ai_tier <= 3:
            raise ValueError("AI tier must be 0-3 or None for automatic")
        if not 1 <= encounter_kind <= 4:
            raise ValueError("Encounter kind must be 1 (normal), 2 (bridge), 3 (miniboss), or 4 (wild area)")
        debug_menu = self.hook_flag("DebugMenu")
        # Debug 2 used to prompt for these five values one at a time via
        # DisplayChooseQuantityMenu; the Options/Debug redesign (Phase C)
        # replaced that chain with Debug2ConfigMenu, a labelled config screen
        # sharing engine/menus/options_menu.asm's row engine with the option
        # pages. OptDrawCursor fires once that screen (or either option page)
        # has drawn and is blocked on input, so it is the signal that
        # wBattleCount/wAIDebugTierOverride/wDebug2ForcedDoor1/2 are safe to
        # write directly - .debug2 in debug_party.asm resets all four to their
        # defaults just before the farcall, and nothing touches them again
        # until a row's Cycle routine responds to input we never send.
        debug2_drawn = self.hook_flag("OptDrawCursor")
        # The lobby is not "ready" when a door map first goes non-zero: both
        # doors are set by _PickNextStage EARLY in SelectAndPatchLobbyExit, and
        # the bridge roll, the mini-boss / wild-area roll and the Debug 2
        # forced-door consumption all still run AFTER that. Waiting on the door
        # byte alone therefore returns mid-routine, and how far mid-routine
        # depends on how many cycles the lobby path happens to take - so adding
        # work anywhere in it (Phase 7's gym-lineup roll did exactly this) made
        # tests read a half-finished lobby and fail for no real reason.
        #
        # .noDebug2DoorForce is the single point every path through the tail
        # converges on, so it is an exact completion signal rather than a magic
        # settle count. Debug-build only, which is fine: this whole helper
        # drives the Debug 2 menu and cannot run on a release ROM.
        lobby_exit_done = self.hook_flag("SelectAndPatchLobbyExit.noDebug2DoorForce")

        self.tick(240)
        self.pyboy.button_press("select")
        for _ in range(300):
            self.tap("start", 1)
            if debug_menu["count"]:
                break
        self.pyboy.button_release("select")
        if not debug_menu["count"]:
            raise AssertionError("DebugMenu was not reached")

        self.tick(30)
        self.tap("down")
        self.tap("down")
        self.tap("down")
        self.tap("a")
        config_deadline = self.pyboy.frame_count + 600
        while self.pyboy.frame_count < config_deadline:
            if debug2_drawn["count"] >= 1:
                break
            if not self.step_disposable_sram_consent():
                self.tick(1)
        else:
            raise AssertionError("Timed out waiting for the Debug 2 config screen")

        # STATUS packs into wDebug2ForcedDoor1's top two bits (DBG2_STATUS_MASK
        # in engine/debug/debug2_config.asm); encounter_kind is 1-based to match
        # that screen's displayed numbering (1 NORMAL .. 4 WILD AREA). Neither
        # door index is forced here - callers of this helper have never had a
        # way to pin a specific destination, only the STATUS kind, so both stay
        # at 0 (RANDOM) exactly as the old prompt chain left them.
        self.write8("wBattleCount", battle_count)
        self.write8("wAIDebugTierOverride", 0 if ai_tier is None else ai_tier + 1)
        self.write8("wDebug2ForcedDoor1", (encounter_kind - 1) << 6)
        self.write8("wDebug2ForcedDoor2", 0)
        if wild_type is not None:
            others = sum(bit for name, bit in WILD_AREA_OFFER_BITS.items() if name != wild_type)
            state = self.read8("wWildAreaState")
            self.write8("wWildAreaState", (state & ~WILD_AREA_OFFER_MASK & 0xFF) | others)
        # B and START both exit the row engine from anywhere without touching
        # the bytes just written, since we never move its cursor. Measured: the
        # default 2-frame tap() hold is too short here - OptionsMenuEngine.loop
        # only caught the press on its 3rd held frame in a direct hook trace,
        # so a 2-frame tap can release before the loop ever samples it. 6
        # frames clears that with margin.
        self.tap("start", 6)

        def lobby_ready() -> bool:
            return (
                lobby_exit_done["count"] > 0
                and self.read8("wLobbyDoor1StageMap") != 0
                and self.read8("wSpritePlayerStateData1", 4) != 0
            )

        # This bound is a timeout, not a contract: it only needs to exceed the
        # slowest real lobby entry. Measured 2026-09-15, it had no margin at
        # all. In CGB mode the old 300 ran out at frame 1446 and
        # SelectAndPatchLobbyExit reached .noDebug2DoorForce at frame 1448, so
        # the two CGB tests failed two frames short while the lobby itself had
        # loaded correctly (right map, doors patched, player sprite live).
        # Inlining the RNG into HOME shifted timing just enough to cross it.
        for _ in range(400):
            self.tap("a", 1)
            if lobby_ready():
                break
        if not lobby_ready():
            raise AssertionError("Lobby entry event did not complete")
        if self.read8("hCurMap") != self.LOBBY_MAP:
            raise AssertionError(
                f"Expected lobby map ${self.LOBBY_MAP:02x}, got ${self.read8('hCurMap'):02x}"
            )
        # NOTE (2026-09-15): unlike boot_fight2, this helper does NOT park. It
        # cannot: the loop above stops on a hook firing, and in the lobby every
        # frame boundary lands inside PrepareOAMData ($4ca0, bank 1) - VBlank's
        # ROMX callee - so park_before_hijack's HOME-only PC window
        # ($2034-$20c0) never matches and it times out after 240 frames.
        # Ticking is frame-granular, so no amount of it reaches HOME VBlank here.
        #
        # That leaves every call_routine test built on boot_to_lobby resuming
        # mid-routine with a live stack frame, which is exactly the hazard
        # park_before_hijack documents. It survives only by luck. Measured when
        # the xor-shift RNG was replaced with CMWC: the resume PC stayed at
        # $4ca0 but the stack sat one frame deeper (SP $dfe1 -> $dfdf), because
        # the lobby roll's retry loops consume a different number of Random
        # calls. That two-byte difference alone made call_routine's SP-matched
        # Bankswitch.Return hook fire on the wrong return; the stack ran away
        # from $dfdf down to $ca5d, filling $ca69-$dfe7 with the repeated pushed
        # word, and 70 tests failed reading WRAM that had become stack. Not one
        # WRAM symbol moved and the generator was verified correct in-ROM, so
        # the ROM was innocent - the completion heuristic is the defect.

    def enter_route_door1(self, *, giovanni: bool = False) -> None:
        self.enter_stage_door1(
            self.TARGET_ROUTE,
            description="Underground Path West-East",
            giovanni=giovanni,
        )

    def enter_stage_door1(
        self,
        map_id: int,
        *,
        description: str,
        giovanni: bool = False,
        miniboss_bits: int = 0,
    ) -> None:
        """miniboss_bits: wRogueFlagsBitfield bits 4-6 (type << 4, door 1).

        Walking to the real top door through the NPCs is fragile, so this
        borrows the arrival warp (entry 0, the tile boot_to_lobby leaves the
        player on) and gives it ROGUE_MAP - the same destination the real doors
        have. Warp 0 has door-1 parity, so WarpFound2 takes the real door path:
        it records the lobby in wLastMap, captures wRogueDoor1 and resolves the
        stage from wLobbyDoor1StageMap. Never write map_id here: a raw map takes
        the plain indoor-warp path, which skips all of that and sends LAST_MAP
        stage exits (wild areas) to wherever wLastMap pointed before.
        """
        self.write8("wLobbyDoor1StageMap", map_id)
        self.write8("wWarpEntries", self.ROGUE_MAP, offset=3)

        flags = self.read8("wRogueFlagsBitfield") & 0x0F
        if giovanni:
            flags |= self.GIOVANNI_TYPE_BITS
        flags |= miniboss_bits & 0x70
        self.write8("wRogueFlagsBitfield", flags)
        self.tick(4)
        self.move_tile("up")
        # Step back down onto the warp tile. A warp fires *while the direction is
        # still held*, as the step lands, and how long that takes depends on the
        # boot phase - so a fixed press length is not safe here. This was a
        # hardcoded move_tile("down") until 2026-08-20, when adding the CGB VRAM
        # bank 1 clear to ClearVram shifted init timing and silently broke all 23
        # navigation assertions, while the real build was verified fine on BGB
        # (lobby door -> Rocket B1F -> trainer battle). Measured then: a 20, 24 or
        # 30 frame press never warped; 40 always did. Retry rather than trust any
        # single number, so the next timing shift does not resurrect this.
        for _ in range(6):
            self.pyboy.button_press("down")
            self.tick(40)
            self.pyboy.button_release("down")
            self.tick(6)
            if self.read8("hCurMap") == map_id:
                break
        self.wait_until(
            lambda: self.read8("hCurMap") == map_id,
            f"{description} entry",
            1200,
        )
        self.tick(180)

    def set_event(self, event: int) -> None:
        address = self.address("wEventFlags") + event // 8
        self.pyboy.memory[address] |= 1 << (event % 8)

    def event_is_set(self, event: int) -> bool:
        address = self.address("wEventFlags") + event // 8
        return bool(self.pyboy.memory[address] & (1 << (event % 8)))

    def park_before_hijack(self, limit: int = 240, *, idle: bool = False) -> None:
        """Advance until the CPU is somewhere safe to overwrite PC.

        call_routine and probe_routine_until both hijack PC from wherever the
        previous helper happened to stop ticking. That is only safe if the CPU
        is parked at a quiescent boundary. PyBoy's tick() returns at a frame
        boundary, which USUALLY lands inside the VBlank handler - and every
        existing usage silently depended on that coincidence.

        It is only a coincidence. Measured 2026-09-01: an AISelectSendOut change
        that reached the battle loop 17 frames earlier moved boot_fight2's resume
        point from VBlank.ok+$22 to LoadFrontSpriteByMonIndex+$2 - ordinary main
        loop code, mid-routine, with a live stack frame and a ROM bank it had
        switched to itself. Hijacking PC there and running an unrelated routine
        destroyed the state it resumed into: the three test_laundry_scope tests
        died in a runaway RST 38 with SP walking down into VRAM. The ROM was
        provably innocent - identical party, identical lead, identical
        species/level/HP, and zero symbols changed bank.

        Interrupting VBlank preserves the interrupted stack and bank context,
        but NOT shared scratch RAM live in the interrupted mainline routine.
        In particular, never inject wild-area preload here: FOLLOWUPS #64
        measured it overwriting a live wEvoDataBuffer pointer. Use
        preload_wild_area for the lobby-owned execution path.
        It is NOT a general gameplay context: IME is disabled during interrupt
        service. A hijacked routine must not wait for a frame/VBlank or require
        interrupts to run. Use a real integration path for such routines.
        """
        start = self.address("VBlank")
        end = self.address("DelayFrame")
        if not start < end:
            raise AssertionError(
                "VBlank/DelayFrame are no longer adjacent in HOME; "
                "park_before_hijack needs a new way to bound the handler"
            )
        busy = None
        for _ in range(limit):
            if start <= self.pyboy.register_file.PC < end or self._in_vblank_callee(start, end):
                busy = self._interrupted_mainline_pc(start, end) if idle else None
                if busy is None:
                    self._snapshot_park_registers()
                    return
            self.tick(1)
        raise AssertionError(
            f"CPU never parked inside the VBlank handler "
            f"(${start:04x}-${end - 1:04x}) over an idle mainline within {limit} frames; "
            f"last PC=${self.pyboy.register_file.PC:04x}"
            + (f", interrupted mainline PC=${busy:04x}" if busy is not None else "")
        )

    def _interrupted_mainline_pc(self, start: int, end: int) -> int | None:
        """None when the VBlank parked at is interrupting DelayFrame's halt, else
        the interrupted mainline PC (or -1 when it cannot be located).

        A hijacked callee runs on the parked VBlank's stack, so the mainline it
        interrupted keeps its stack and bank, but not shared scratch it was in the
        middle of using. Measured 2026-11-20: the Multiply/Divide rewrite moved
        boot_to_lobby's park into the lobby's reward roll, mid-FarCopyData of an
        evolution list into wEvoDataBuffer (AllSpeciesCheckFar). The hijacked
        BridgeDoGift wrote a name over the three bytes already copied, and the
        resumed scan ran into WRAM (SP $C398): test_warden_detox,
        test_rental_settlement and test_bridge_intimidate_gift. FOLLOWUPS #64 was
        the same hazard. Only a mainline halted in DelayFrame holds no such state.

        Opt-in (park_before_hijack(idle=True)), not the default: a battle menu's
        input loop is phase-locked to VBlank, so boot_fight2's park lands on
        JoypadLowSensitivity every frame and never on DelayFrame (measured
        2026-11-20, the whole suite failed to park). Use it where the mainline
        has transient work in flight, such as a fresh lobby's reward roll.

        VBlank's vector is a plain `jp VBlank` and its body pushes af/bc/de/hl and
        nothing else, so the interrupted PC is 8 bytes above the body's stack. The
        body's stack starts at SP when parked in the body itself, or just above the
        first word that returns into the body (the _in_vblank_callee test).
        """
        memory = self.pyboy.memory
        regs = self.pyboy.register_file
        sp, pc = regs.SP, regs.PC
        body = None
        if start <= pc < end:
            # The pushes at entry are 4 one-byte opcodes, and the pops end it.
            if pc >= start + 4 and memory[pc] not in (0xE1, 0xD1, 0xC1, 0xF1, 0xD9):
                body = sp
        else:
            for offset in range(0, 32, 2):
                word = memory[(sp + offset) & 0xFFFF] | (memory[(sp + offset + 1) & 0xFFFF] << 8)
                if start + 3 <= word < end and memory[word - 3] == 0xCD:
                    body = (sp + offset + 2) & 0xFFFF
                    break
        if body is None:
            return -1
        interrupted = memory[(body + 8) & 0xFFFF] | (memory[(body + 9) & 0xFFFF] << 8)
        _, delay_start, delay_end = self.symbols.routine_range("DelayFrame")
        if delay_start <= interrupted < delay_end:
            return None
        return interrupted

    def _in_vblank_callee(self, start: int, end: int) -> bool:
        """True when the CPU is inside a routine the VBlank handler called directly.

        Measured 2026-09-24: removing VBlankCopyDouble made the handler shorter,
        and PyBoy's frame boundary moved from the handler's own HOME body into
        Music_DoLowHealthAlarm (bank $08), which the handler calls. That is as
        safe to hijack as the handler body: call_routine restores rROMB,
        hLoadedROMBank, wVBlankSavedROMBank and every register before resuming.
        A stack word only counts as the handler's return address if the byte
        three before it is a CALL opcode ($CD) inside the handler, so data on
        the stack cannot fake it.

        Measured 2026-10-28 (Crystal audio port): the boundary now lands two
        calls deep, in _UpdateSound (bank $1F) under the HOME UpdateSound shim,
        which pushes the saved bank between the two return addresses. So the
        scan reaches 16 words down instead of 4; the CALL-opcode guard is kept.
        """
        memory = self.pyboy.memory
        sp = self.pyboy.register_file.SP
        for offset in range(0, 32, 2):
            word = memory[(sp + offset) & 0xFFFF] | (memory[(sp + offset + 1) & 0xFFFF] << 8)
            if start + 3 <= word < end and memory[word - 3] == 0xCD:
                return True
        return False

    def call_routine(self, label: str, limit: int = 12000, *, nested_vblank: bool = False,
                     capture=None, fresh_decision: bool = True):
        """Call a ROM routine through the engine's bank trampoline.

        PRECONDITION: the CPU must already be parked somewhere safe to
        interrupt - see park_before_hijack. The boot helpers do this for you.
        Deliberately NOT called here: park_before_hijack ticks, and a test that
        has set up an exact machine state immediately before calling a routine
        must not have time advanced underneath it.

        The injected routine must not wait for VBlank/a frame or otherwise
        require interrupts: the defined parking boundary is inside VBlank and
        therefore runs with interrupt servicing unavailable.

        capture(harness), if given, runs at the callee's own return, before the
        parked game runs out the rest of the frame, and call_routine returns
        its result. Read results this way whenever the parked mainline could
        touch them: measured 2026-11-12, a battle-animation timing change moved
        boot_fight2's park so the battle menu's leftover frame rewrote
        hCurrentMenuItem, redrew wTileMap and called UpdateSprites/
        HandleMenuInput after correct callees had returned (test_element_boy_menu,
        test_key_swap_checkpoint, test_lobby_door_headings).

        fresh_decision=False skips the AI cache reset below, for a test that
        chains several calls inside what is one decision in play.
        """
        bank, address = self.symbols.get(label)
        self._assert_parked_machine_sane(label)
        captured = {}
        self._call_streak += 1
        self._last_call_label = label
        # A direct call is a fresh AI decision: real decisions empty the
        # one-decision estimate cache at entry (AIClearDecisionCaches), and a
        # test that edits stats or moves between two direct calls must not read
        # the previous call's answers back (FOLLOWUPS #48, 2026-09-30). The 10
        # bytes are the estimates plus wAIPlayerKOMaxDamage, which follows them.
        if fresh_decision and "wAIEnemyEstimateCache" in self.symbols._symbols:
            span = 10 if "wAIPlayerKOMaxDamage" in self.symbols._symbols else 8
            for offset in range(span):
                self.write8("wAIEnemyEstimateCache", 0, offset=offset)
        # The KO answer has to go with them: clearing wAIPlayerKOMaxDamage alone
        # left a cached YES/NO beside an invalid max, and a previous call's
        # answer decided the next board (measured 2026-11-27: a full-HP
        # Explosion user chose BombTrade in test_ai_plan_matrix). A test that
        # wrote a latch since the last call is priming it on purpose
        # (test_ai_checkpoint_b, test_ai_paralysis_threshold), so that one stays.
        for latch in self.AI_DECISION_LATCHES if fresh_decision else ():
            if latch not in self._primed_ai_latches and latch in self.symbols._symbols:
                self.pyboy.memory[self.address(latch)] = 0  # AI_KO_CACHE_EMPTY / none
        self._primed_ai_latches.clear()
        register_names = self._PARK_REGISTER_NAMES
        saved_registers = {
            name: getattr(self.pyboy.register_file, name) for name in register_names
        }
        # Resume with the park-time registers, not the callee inputs the test wrote
        # since (see _snapshot_park_registers). Only while still at that park.
        park = self._park_registers
        if park and park["PC"] == saved_registers["PC"] and park["SP"] == saved_registers["SP"]:
            saved_registers = dict(park)
        saved_bank = self.read8("hLoadedROMBank")
        # The parking boundary is usually INSIDE VBlank, after VBlank saved the
        # interrupted code's bank in wVBlankSavedROMBank. A callee that lets real
        # VBlanks run (e.g. one that EIs and waits on audio) overwrites that byte,
        # and the parked VBlank would then reti into the interrupted code with the
        # CALLEE's bank mapped. Measured 2026-09-24: parked over bank-$03 code at
        # $4022, the resumed VBlank mapped $2C and ran MoveNames data into a STOP,
        # freezing pyboy.tick() for good (test_move_swap_restores_audio_state...).
        # It only surfaced when a timing change moved the park point off HOME code.
        saved_vblank_bank = self.read8("wVBlankSavedROMBank")
        # The park is usually inside _UpdateSound's channel loop, which keeps its loop
        # index in wCurChannel and the channel pointer in bc. A hijacked PlayMusic,
        # PlayCry or SFX loads channels through LoadChannel, which rewrites
        # wCurChannel; the resumed loop then steps bc for one channel while the index
        # names another (measured 2026-10-29: the credits test's channel 2 ran as
        # channel 4 once and stayed 39 frames late). The game never runs those
        # mid-update, and outside an update the byte is dead scratch, so restore it.
        saved_cur_channel = (self.read8("wCurChannel")
                             if "wCurChannel" in self.symbols._symbols else None)
        # The park can also interrupt mainline Predef between GetPredefPointer
        # storing the target bank in wPredefBank and PredefContinue reading it
        # back. A hijacked callee that runs any predef (e.g. _AddPartyMon)
        # rewrites it, and the resumed Predef maps the wrong bank and jp hl's into
        # data. Measured 2026-11-10: text-only commits moved the park there, and
        # test_witch_party_entry froze pyboy.tick() for good after _AddPartyMon;
        # restoring wPredefBank alone fixed it. The game never runs a predef
        # inside VBlank, and none of these bytes is aliased, so restore them all.
        saved_predef = [(label, size, bytes(self.read_bytes(label, size)))
                        for label, size in (("wPredefID", 7), ("wPredefParentBank", 1),
                                            ("wPredefBank", 1))
                        if label in self.symbols._symbols]
        enter_bank, enter_address = self.symbols.get("Bankswitch")
        return_bank, return_address = self.symbols.get("Bankswitch.Return")
        expected_return_sp = (saved_registers["SP"] - 2) & 0xFFFF
        completed = {"value": False}
        restoring = {"value": False}
        vblank_start = self.address("VBlank")
        vblank_end = self.address("DelayFrame")
        restore_vblank_ime = (
            vblank_start <= saved_registers["PC"] < vblank_end
            or self._in_vblank_callee(vblank_start, vblank_end)
        )
        # Execute an existing HOME DI, intercepting before its next instruction.
        # Init is unsuitable: victory tests hook that entry to skip a reboot.
        # Validate the instruction seam; no ROM bytes or map-copy state change.
        di_bank, copy_address = self.symbols.get(
            "LoadCurrentMapView.copyToVisibleAreaBuffer"
        )
        di_address = copy_address + 2
        if (di_bank != 0
                or list(self.pyboy.memory[copy_address:di_address + 1])
                != [0x54, 0x5D, 0xF3]):
            raise AssertionError("call_routine needs map-copy's HOME DI seam")
        # Nesting depth, not stack position, is what identifies our return.
        #
        # Bankswitch has exactly one entry and reaches .Return exactly once per
        # invocation (`ld bc, .Return / push bc / jp hl`), so entries and
        # returns balance perfectly - including the ones VBlank makes
        # asynchronously, since VBlank calls Random every frame and Random
        # farcalls. Counting them means a nested or interrupt-driven return can
        # never be mistaken for ours.
        #
        # SP alone could not do this. It was a proxy for depth that holds only
        # while the hijack point's stack depth is the one the heuristic was
        # tuned against. Measured 2026-09-15: replacing the RNG left the resume
        # PC identical ($4ca0, inside PrepareOAMData) but the stack one frame
        # deeper (SP $dfe1 -> $dfdf), because the lobby roll's retry loops
        # consume a different number of Random calls. A nested return then
        # matched expected_return_sp, registers were restored mid-flight, and
        # the stack ran away from $dfdf to $ca5d - filling $ca69-$dfe7 with the
        # repeated pushed word and failing 70 tests that then read WRAM which
        # had become stack. Not one WRAM symbol moved; the ROM was innocent.
        #
        # SP is still checked, but now only as a corroborating assertion on a
        # return that depth has already identified as the outer one.
        depth = {"value": 0}

        def entered(_context) -> None:
            depth["value"] += 1

        def returned(_context) -> None:
            depth["value"] -= 1
            # Fire ONCE. wait_until only observes this flag between frames, so
            # without this guard the hook keeps matching for the rest of the
            # frame - and every later match force-restores PC and SP into
            # whatever the CPU is doing by then.
            #
            # That is not hypothetical and it is what the RNG change exposed.
            # VBlank calls Random every frame and Random farcalls, so a
            # Bankswitch.Return arrives ~once a frame forever. Whether one of
            # them happens to land on expected_return_sp is pure stack-depth
            # coincidence: under the old RNG the lobby's returns sat at $dfd9 /
            # $dfdb and never collided, and under CMWC they sit at exactly
            # $dfdd and collide every frame. The repeated restores walked the
            # stack from $dfdf down to $ca5d and failed 70 tests.
            if completed["value"] or restoring["value"]:
                return
            if depth["value"] > 0:
                return
            if self.pyboy.register_file.SP != expected_return_sp:
                return
            # Always restore the interrupted code's ROM bank. It used to be
            # restored only for a ROMX resume, on the theory that a HOME resume
            # could safely inherit the callee's final bank because HOME is
            # always mapped. That is false: HOME code sets up a bank and then
            # calls into it, so resuming in HOME can land on an instruction that
            # needs a bank it already selected.
            #
            # Measured 2026-09-15, and it is a crash rather than a wrong value.
            # park_before_hijack parks wherever the frame boundary falls inside
            # VBlank, and inlining the RNG into HOME made VBlank ~236 cycles
            # shorter, so that boundary moved onto $208b - exactly VBlank's
            # `call Music_DoLowHealthAlarm`, three bytes after it sets
            # hLoadedROMBank/rROMB for that call. Resuming there with the
            # callee's bank still mapped jumped into WardensHouse_Object data in
            # bank $1d, ran it as code, and hit an $ff padding byte: rst $38,
            # stack walking down into VRAM. Nine tests across three files.
            #
            # A test that wants the callee's final bank should assert it from
            # hLoadedROMBank rather than rely on the resume leaking it.
            # The callee's own registers, captured before the restore below
            # erases them, for routines that return a result in a register.
            self.last_call_registers = {
                name: getattr(self.pyboy.register_file, name) for name in register_names
            }
            if capture is not None:
                captured["value"] = capture(self)
            restoring["value"] = True
            if restore_vblank_ime:
                self.pyboy.register_file.PC = di_address
            else:
                # Consecutive calls can resume outside the handler after a
                # frame completes. Do not leave mainline DelayFrame with IME
                # disabled: there is no interrupted RETI to re-enable it.
                restore_after_di(None)

        def restore_after_di(_context) -> None:
            if not restoring["value"] or completed["value"]:
                return
            # FOLLOWUPS #57: CopyVideoData ends with EI. Restoring a paused
            # VBlank with IME still enabled allows nested VBlanks to overwrite
            # wVBlankSavedROMBank. The original handler can then RETI into the
            # wrong ROM bank. Disable interrupts BEFORE restoring its context;
            # its own RETI will enable them again at the proper boundary.
            self.pyboy.memory[0x2000] = saved_bank
            self.write8("hLoadedROMBank", saved_bank)
            self.write8("wVBlankSavedROMBank", saved_vblank_bank)
            if saved_cur_channel is not None:
                self.write8("wCurChannel", saved_cur_channel)
            for label, size, value in saved_predef:
                for offset in range(size):
                    self.write8(label, value[offset], offset=offset)
            restore_vblank_mask()
            for name, value in saved_registers.items():
                setattr(self.pyboy.register_file, name, value)
            completed["value"] = True

        # A callee that EIs (CopyVideoData, FOLLOWUPS #57) let a real VBlank nest
        # inside the parked one. Measured 2026-10-28 (Crystal audio port): parks
        # now land mid-_UpdateSound, so the nested VBlank re-entered the audio
        # engine halfway through its channel loop, and the resumed outer pass ran
        # away (SP $C398, test_final_ai_battle's fusion pic). While a parked VBlank
        # is hijacked, mask the VBlank interrupt; put IE and IF's VBlank bit back
        # exactly before resuming, so the parked handler continues as it was.
        saved_ie = self.pyboy.memory[0xFFFF]
        saved_if_vblank = self.pyboy.memory[0xFF0F] & 1

        def restore_vblank_mask() -> None:
            if mask_vblank:
                self.pyboy.memory[0xFFFF] = saved_ie
                self.pyboy.memory[0xFF0F] = (self.pyboy.memory[0xFF0F] & ~1) | saved_if_vblank

        # nested_vblank=True: the caller enters through its own EI trampoline because
        # the callee needs real frames (test_laundry_scope's move-swap SFX).
        mask_vblank = restore_vblank_ime and not nested_vblank
        if mask_vblank:
            self.pyboy.memory[0xFFFF] = saved_ie & ~1

        self.pyboy.hook_register(di_bank, di_address + 1, restore_after_di, None)
        self.pyboy.hook_register(enter_bank, enter_address, entered, None)
        self.pyboy.hook_register(return_bank, return_address, returned, None)
        try:
            # Route ROM0 and ROMX alike through the real bank trampoline. Its
            # own return label is executable HOME code and is a reliable PyBoy
            # hook point; $3fff padding was not.
            self.pyboy.register_file.B = bank
            self.pyboy.register_file.HL = address
            self.pyboy.register_file.PC = self.address("Bankswitch")
            self.wait_until(lambda: completed["value"], label, limit)
        finally:
            if not completed["value"]:
                restore_vblank_mask()
            self.pyboy.hook_deregister(di_bank, di_address + 1)
            self.pyboy.hook_deregister(enter_bank, enter_address)
            self.pyboy.hook_deregister(return_bank, return_address)
        return captured.get("value")

    # Routines that point SP at a data buffer to copy it with `pop`. A park
    # point inside one legitimately has SP outside the stack.
    SP_TRICK_ROUTINES = (
        "AutoBgMapTransfer", "TransferBgRows", "VBlankCopyBgMap", "VBlankCopy",
        "CopyVideoData", "CopyVideoDataDouble", "CopyVideoDataFinish",
        "LoadCurrentMapView",
        "CopySpinnerTiles",
    )

    def _assert_parked_machine_sane(self, label: str) -> None:
        """Refuse to hijack a park point that an earlier call corrupted.

        After its restore, call_routine lets the parked game run out the rest
        of the frame on the test's edited WRAM, so every call leaves a new park
        point. Measured 2026-10-14 (test_rental_zones): after six calls the park
        point was DetectCollisionBetweenSprites with SP inside wTileMap, and the
        seventh call ran into an illegal opcode that froze pyboy.tick() for
        good, hanging the whole suite. Checked at ENTRY: a bad park point left
        by a test's last call before it restores a baseline is harmless
        (test_procedural_trainer_return does exactly that, every subtest).
        Fix a failure by reloading a saved baseline between calls
        (test_rental_zones.baseline_steps), not by loosening this check.
        """
        sp = self.pyboy.register_file.SP
        stack_top = self.address("wStack")
        if stack_top - 0xFF <= sp <= stack_top:
            return
        pc = self.pyboy.register_file.PC
        bank = 0 if pc < 0x4000 else self.read8("hLoadedROMBank")
        if self._sp_trick_ranges is None:
            self._sp_trick_ranges = [
                self.symbols.routine_range(name) for name in self.SP_TRICK_ROUTINES
                if name in self.symbols._symbols
            ]
        if any(bank == r_bank and start <= pc < end
               for r_bank, start, end in self._sp_trick_ranges):
            return
        raise AssertionError(
            f"call_routine({label!r}) refused: the park point left by "
            f"call_routine({self._last_call_label!r}) is corrupted (SP=${sp:04X} "
            f"outside the stack, PC=${bank:02X}:{pc:04X}), "
            f"{self._call_streak} calls since the last boot or harness.load_state. "
            f"Hijacking it would likely hang. Reload a saved baseline between calls."
        )

    def probe_routine_until(self, label: str, predicate, limit: int = 12000) -> None:
        """Enter a non-waiting routine path, capture a seam, and restore state.

        PRECONDITION: call park_before_hijack(), then apply exact machine-state
        writes without ticking. Like call_routine, the probed path must not wait
        for VBlank/a frame or otherwise require interrupts.
        """
        baseline = io.BytesIO()
        self.save_state(baseline)
        bank, address = self.symbols.get(label)
        return_address = 0x3FFF
        try:
            stack_pointer = (self.pyboy.register_file.SP - 2) & 0xFFFF
            self.pyboy.memory[stack_pointer] = return_address & 0xFF
            self.pyboy.memory[stack_pointer + 1] = return_address >> 8
            self.pyboy.register_file.SP = stack_pointer
            if address >= 0x4000:
                self.pyboy.register_file.B = bank
                self.pyboy.register_file.HL = address
                self.pyboy.register_file.PC = self.address("Bankswitch")
            else:
                self.pyboy.register_file.PC = address
            self.wait_until(predicate, f"{label} probe seam", limit)
        finally:
            self.load_state(baseline)

    def preload_wild_area(self, map_id: int) -> None:
        """Run the lobby's preload call on its NEXT script invocation.

        FOLLOWUPS #64: a VBlank boundary can interrupt LoadEvoListForSpecies
        with a live wEvoDataBuffer pointer. Injecting another generator there
        overwrites the pointer even when registers, stack and banks survive.
        Let that invocation finish. At the next lobby-script entry, select the
        requested fixture doors and start at the ROM's existing preload call,
        skipping selection (which would overwrite caller-supplied stage events).
        The engine owns the stack, interrupt state, call and normal return;
        the rest of lobby initialization runs as usual. No call_routine hijack.
        """
        from source_constants import parse_map_constants
        maps = parse_map_constants(self.repo_root / "constants" / "map_constants.asm")
        entries = {maps[name] for name in (
            "PROCEDURAL_CAVE_1", "PROCEDURAL_FOREST",
            "PROCEDURAL_CEMETERY_1", "PROCEDURAL_FACILITY",
        )}
        if map_id not in entries:
            raise ValueError(f"Not a wild-area entry map: ${map_id:02x}")
        if self.read8("hCurMap") != self.LOBBY_MAP:
            raise AssertionError("Wild-area preload requires the Indigo Plateau Lobby")

        # Resolve the actual farcall from this ROM, not a layout-specific PC.
        # Fail closed if the lobby lifecycle or farcall encoding changes.
        bank, start = self.symbols.get("IndigoPlateauLobby_Script")
        end_bank, end = self.symbols.get("IndigoPlateauLobby_Script.lobbyMusicDone")
        target_bank, target = self.symbols.get("ProcPreloadAssignedWildArea")
        trampoline = self.address("Bankswitch")
        call = bytes((0x06, target_bank, 0x21, target & 255, target >> 8,
                      0xCD, trampoline & 255, trampoline >> 8))
        if bank != end_bank or not 0x4000 <= start < end <= 0x8000:
            raise AssertionError("Lobby preload call is no longer in its expected section")
        offset = bank * 0x4000 + start - 0x4000
        body = self._rom_file.getvalue()[offset:offset + end - start]
        # Both established farcall forms share the same call lifecycle.
        compact = bytes((0xCF, target_bank, target & 255, target >> 8))
        matches = [body.index(encoded) for encoded in (call, compact)
                   if body.count(encoded) == 1]
        if len(matches) != 1:
            raise AssertionError("Expected exactly one lobby preload farcall before lobbyMusicDone")
        preload_pc = start + matches[0]
        state = {"started": False, "returned": False}

        def start_preload(_context) -> None:
            if state["started"]:
                return
            if self.read8("hCurMap") != self.LOBBY_MAP:
                raise AssertionError("Left the lobby before queued preload")
            self.write8("wLobbyDoor1StageMap", map_id)
            self.write8("wLobbyDoor2StageMap", map_id)
            # Make the two arrival warps act as the real doors (see
            # enter_stage_door1): ROGUE_MAP routes through the lobby-door path,
            # which records the lobby as the wild area's LAST_MAP exit target.
            for i in (0, 1):
                self.write8("wWarpEntries", self.ROGUE_MAP, offset=i * 4 + 3)
            state["started"] = True
            self.pyboy.register_file.PC = preload_pc

        def returned(_context) -> None:
            if state["started"]:
                state["returned"] = True

        hooks = (("IndigoPlateauLobby_Script", start_preload),
                 ("RunMapScript.return", returned))
        for label, callback in hooks:
            self.register_hook(label, callback)
        try:
            self.wait_until(lambda: state["returned"], "queued lobby wild-area preload", 2400)
        finally:
            for label, callback in reversed(hooks):
                self.unregister_hook(label, callback)

    def preload_and_enter_wild_area(self, map_id: int, description: str) -> None:
        self.preload_wild_area(map_id)

        baseline = io.BytesIO()
        self.save_state(baseline)
        attempts = []
        # SelectAndPatchLobbyExit can move the passable exit block without
        # changing this two-entry destination table. Search the lobby row from
        # the same post-preload state, nearest positions first, so RNG decides
        # neither which stage is exercised nor whether the smoke can reach it.
        horizontal_offsets = [0]
        for distance in range(1, 7):
            horizontal_offsets.extend((distance, -distance))
        for horizontal_offset in horizontal_offsets:
            self.load_state(baseline)
            direction = "right" if horizontal_offset > 0 else "left"
            for _ in range(abs(horizontal_offset)):
                self.move_tile(direction)
            self.move_tile("up")
            before = (self.read8("wYCoord"), self.read8("wXCoord"))
            for _ in range(6):
                if self.read8("hCurMap") == map_id:
                    break
                self.pyboy.button_press("down")
                self.tick(40)
                self.pyboy.button_release("down")
                self.tick(6)
            attempts.append(
                {
                    "horizontal_offset": horizontal_offset,
                    "before": list(before),
                    "after": [self.read8("wYCoord"), self.read8("wXCoord")],
                    "map": self.read8("hCurMap"),
                }
            )
            if self.read8("hCurMap") == map_id:
                break
        if self.read8("hCurMap") != map_id:
            raise AssertionError(
                f"Could not enter {description} through discovered lobby warps: "
                f"attempts={attempts} {json.dumps(self.diagnostic_state(), sort_keys=True)}"
            )
        self.tick(180)

    def sprite_positions(self, count: int) -> list[list[int]]:
        y_start = self.address("wSprite01StateData2MapY")
        x_start = self.address("wSprite01StateData2MapX")
        return [
            [
                self.pyboy.memory[y_start + index * 16] - 4,
                self.pyboy.memory[x_start + index * 16] - 4,
            ]
            for index in range(count)
        ]

    def warp_entries(self) -> list[list[int]]:
        count = self.read8("wNumberOfWarps")
        raw = self.read_bytes("wWarpEntries", count * 4)
        return [raw[index : index + 4] for index in range(0, len(raw), 4)]

    def diagnostic_state(self) -> dict[str, object]:
        safe = lambda label, offset=0: self.read8(label, offset)
        warp_count = safe("wNumberOfWarps")
        diagnostic_warps: object
        if 1 <= warp_count <= 32:
            diagnostic_warps = self.warp_entries()
        elif warp_count == 0:
            diagnostic_warps = []
        else:
            diagnostic_warps = {"invalid_count": warp_count}
        registers = self.pyboy.register_file
        pc = registers.PC
        loaded_bank = safe("hLoadedROMBank")
        pc_bank = 0 if pc < 0x4000 else loaded_bank
        stack = [self.pyboy.memory[(registers.SP + offset) & 0xFFFF] for offset in range(16)]
        return {
            "rom_sha256": self.rom_sha256,
            "sym_sha256": self.sym_sha256,
            "hardware_mode": self.hardware_mode,
            "frame": self.pyboy.frame_count,
            "cpu": {
                "pc": pc,
                "sp": registers.SP,
                "a": registers.A,
                "b": registers.B,
                "c": registers.C,
                "d": registers.D,
                "e": registers.E,
                "f": registers.F,
                "hl": registers.HL,
                "rom_bank": loaded_bank,
                "location": self.symbols.nearest(pc_bank, pc),
                "stack": stack,
            },
            "recent_hooks": list(self._recent_hooks),
            "map": safe("hCurMap"),
            "position": [safe("wXCoord"), safe("wYCoord")],
            "battle_count": safe("wBattleCount"),
            "rogue_flags": safe("wRogueFlagsBitfield"),
            "route_script": safe("wUndergroundPathRoute5CurScript"),
            "sprite_count": safe("wNumSprites"),
            "warps": diagnostic_warps,
            "sprite_extra": self.read_bytes("wMapSpriteExtraData", 20),
            "rng_state": {
                "add": safe("hRandomAdd"),
                "sub": safe("hRandomSub"),
                "table": self.read_bytes("wRandomTable", 10),
            },
            "player_party": self.read_bytes("wPartySpecies", safe("wPartyCount") + 1),
            "enemy_party": self.read_bytes(
                "wEnemyPartySpecies", safe("wEnemyPartyCount") + 1
            ),
            "key_item_flags": self.read_sram_bytes("sKeyItemsBitfield", 4),
        }

    def write_failure_artifacts(self, test_name: str) -> tuple[Path, Path]:
        self.artifacts_dir.mkdir(parents=True, exist_ok=True)
        safe_name = re.sub(r"[^A-Za-z0-9_.-]+", "_", test_name)
        image_path = self.artifacts_dir / f"{safe_name}.png"
        state_path = self.artifacts_dir / f"{safe_name}.json"
        self.pyboy.tick(render=True)
        self.pyboy.screen.image.save(image_path)
        state_path.write_text(
            json.dumps(self.diagnostic_state(), indent=2, sort_keys=True) + "\n",
            encoding="utf-8",
        )
        self._update_artifact_index(test_name, image_path, state_path)
        return image_path, state_path

    def _update_artifact_index(
        self, test_name: str, image_path: Path, state_path: Path
    ) -> None:
        index_path = self.artifacts_dir / "index.json"
        try:
            index = json.loads(index_path.read_text(encoding="utf-8"))
        except (FileNotFoundError, json.JSONDecodeError):
            index = {"schema_version": 1, "failures": {}}
        index["failures"][test_name] = {
            "recorded_at": datetime.now(timezone.utc).isoformat(),
            "hardware_mode": self.hardware_mode,
            "frame": self.pyboy.frame_count,
            "rom_sha256": self.rom_sha256,
            "sym_sha256": self.sym_sha256,
            "screenshot": image_path.name,
            "state": state_path.name,
        }
        # Per-process temp name: run_smoke.py runs modules in parallel workers.
        temporary = index_path.with_suffix(f".{os.getpid()}.tmp")
        temporary.write_text(
            json.dumps(index, indent=2, sort_keys=True) + "\n", encoding="utf-8"
        )
        temporary.replace(index_path)
