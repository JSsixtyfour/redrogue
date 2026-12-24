"""Shared by record.py and replay.py: one way to build the emulator, so a replay is the same machine.

A session is the ROM, the save it started from and every button press with its frame number. PyBoy is
deterministic and the cartridge (MBC3, no clock chip) has no real-time input, so that is enough to
play the whole session again with any tracking attached.
"""
from __future__ import annotations

import hashlib
import io
import json
import os
from pathlib import Path

from pyboy import PyBoy

BUTTONS = ("a", "b", "select", "start", "up", "down", "left", "right")
SRAM_BANKS, SRAM_SIZE = 4, 0x8000
CHECK_EVERY = 600  # frames between RAM hashes
HOME = Path(os.environ.get("REDROGUE_RECORDINGS", Path.home() / "redrogue_recordings"))


def load_symbols(path: Path) -> dict[str, tuple[int, int]]:
    symbols: dict[str, tuple[int, int]] = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        location, _, name = line.partition(" ")
        if len(location) == 7 and location[2] == ":":
            symbols.setdefault(name.strip(), (int(location[:2], 16), int(location[3:], 16)))
    return symbols


def dmg_rom(data: bytes) -> bytes:
    """The ROM with its Color flag cleared, as pyboy_smoke/harness.py does: cgb=False alone does not force DMG."""
    rom = bytearray(data)
    rom[0x143] = 0
    check = 0
    for value in rom[0x134:0x14D]:
        check = (check - value - 1) & 0xFF
    rom[0x14D] = check
    total = (sum(rom) - rom[0x14E] - rom[0x14F]) & 0xFFFF
    rom[0x14E], rom[0x14F] = total >> 8, total & 0xFF
    return bytes(rom)


def make_emulator(rom: bytes, symbols: dict[str, tuple[int, int]], save: bytes, *, cgb: bool, sound: bool) -> PyBoy:
    pyboy = PyBoy(io.BytesIO(rom if cgb else dmg_rom(rom)), window="null", cgb=cgb, sound_emulated=sound,
                  ram_file=io.BytesIO(save), log_level="CRITICAL")
    pyboy.set_emulation_speed(0)  # the caller does the pacing
    if cgb:
        fix_speed_flag(pyboy, rom, symbols)
    return pyboy


def fix_speed_flag(pyboy: PyBoy, rom: bytes, symbols: dict[str, tuple[int, int]]) -> None:
    """PyBoy 2.7 misreports the CPU speed after a switch, so the game runs at the wrong speed.
    Same fix as RedRogueHarness._install_key1_speed_fix, which has the details."""
    bank, entry = symbols["ToggleCPUSpeed"]
    base = bank * 0x4000 + (entry - 0x4000 if bank else entry)
    stop = rom[base:base + 64].find(b"\x10\x00")
    if stop < 0:
        raise ValueError("ToggleCPUSpeed has no STOP; the speed fix needs updating")
    was_double = [False]

    def on_entry(_context) -> None:
        was_double[0] = bool(pyboy.memory[0xFF4D] & 0x80)

    def after_stop(_context) -> None:
        pyboy.memory[0xFF4D] = 0x7E if was_double[0] else 0xFE

    pyboy.hook_register(bank, entry, on_entry, None)
    pyboy.hook_register(bank, entry + stop + 2, after_stop, None)


def ram_hash(pyboy: PyBoy) -> str:
    memory = pyboy.memory
    return hashlib.sha1(bytes(memory[0xC000:0xE000]) + bytes(memory[0xFF80:0xFFFF])).hexdigest()[:16]


def read_save(pyboy: PyBoy) -> bytes:
    # PyBoy 2.7 refuses a slice that includes a bank's last byte, so that byte is read by itself.
    return b"".join(bytes([*pyboy.memory[bank, 0xA000:0xBFFF], pyboy.memory[bank, 0xBFFF]])
                    for bank in range(SRAM_BANKS))


def write_atomic(path: Path, data: bytes) -> None:
    temporary = path.with_name(path.name + ".tmp")
    temporary.write_bytes(data)
    os.replace(temporary, path)


def read_jsonl(path: Path) -> list:
    """Every whole line; a line cut short by a crash is dropped."""
    rows = []
    for line in path.read_text(encoding="utf-8").splitlines() if path.exists() else []:
        try:
            rows.append(json.loads(line))
        except ValueError:
            break
    return rows
