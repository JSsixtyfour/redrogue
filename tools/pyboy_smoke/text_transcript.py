"""The text a player sees, read back from the screen.

`screen_rows` and `text_box_rows` decode wTileMap; `Transcript` follows the
message box over a run. Used by audit_bot_transcript_text.py. Anything with
the harness's read_bytes (a RedRogueHarness, or a second emulator wrapped the
same way) works with the two readers.
"""
from __future__ import annotations

from collections.abc import Callable

from audit_stage_defeat_text import reverse_charmap

SCREEN_WIDTH, SCREEN_HEIGHT = 20, 18
TILE_OVERRIDES = {0x6D: ":", 0x6E: ":L", 0x70: "to", 0x73: "ID", 0x74: "№", 0x75: "…",
                  0xE1: "PK", 0xE2: "MN", 0xF0: "¥", 0xED: "▶", 0xEE: ""}
BOX_TOP_LEFT, BOX_BOTTOM_LEFT = 0x79, 0x7D
TX_END = 0x50


def _tile_table() -> list[str]:
    chars = reverse_charmap()
    table = []
    for tile in range(256):
        name = chars.get(tile, "") if tile >= 0x7F else ""
        if name.startswith("<") and name != "<ED>":
            name = ""  # HUD glyphs
        table.append(TILE_OVERRIDES.get(tile, name or " "))
    return table


TILES = _tile_table()


def tile_text(tiles) -> str:
    return " ".join("".join(TILES[t] for t in tiles).split())


def screen_rows(harness) -> list[str]:
    """The whole screen's text, blank rows dropped."""
    tiles = harness.read_bytes("wTileMap", SCREEN_WIDTH * SCREEN_HEIGHT)
    rows = (tile_text(tiles[y * SCREEN_WIDTH:(y + 1) * SCREEN_WIDTH]) for y in range(SCREEN_HEIGHT))
    return [row for row in rows if row]


def text_box_rows(harness) -> list[str]:
    """The text inside the message box (rows 12-17), or [] if it is not up."""
    tiles = harness.read_bytes("wTileMap", SCREEN_WIDTH * 6, SCREEN_WIDTH * 12)
    if tiles[0] != BOX_TOP_LEFT or tiles[SCREEN_WIDTH * 5] != BOX_BOTTOM_LEFT:
        return []
    rows = (tile_text(tiles[y * SCREEN_WIDTH + 1:(y + 1) * SCREEN_WIDTH - 1]) for y in range(1, 5))
    return [row for row in rows if row]


class Transcript:
    """The message box's contents over time. A box seen while still printing, or
    after a one-line scroll, extends the last entry instead of repeating it."""

    def __init__(self, on_line: Callable[[str], None] | None = None):
        self.entries: list[list[str]] = []
        self.on_line = on_line

    def add(self, rows: list[str]) -> None:
        if not rows:
            return
        last = self.entries[-1] if self.entries else []
        if last[-len(rows):] == rows:
            return
        if last and " ".join(rows).startswith(" ".join(last)):
            self.entries[-1] = list(rows)
        elif last and len(rows) > 1 and rows[0] == last[-1]:
            last.extend(rows[1:])
        elif len(last) > 1 and len(rows) > 1 and rows[0] == last[-2] and rows[1].startswith(last[-1]):
            last[-1:] = rows[1:]
        else:
            self.entries.append(list(rows))
        if self.on_line:
            self.on_line(" ".join(self.entries[-1]))

    def lines(self) -> list[str]:
        return [" ".join(entry) for entry in self.entries]

    def clear(self) -> None:
        self.entries.clear()

    def install(self, harness) -> None:
        """Sample at every wait for a button and at the end of every text."""
        sample = lambda _context: self.add(text_box_rows(harness))

        def text_end(_context) -> None:
            if harness.pyboy.memory[harness.pyboy.register_file.HL] == TX_END:
                self.add(text_box_rows(harness))

        harness.register_hook("WaitForTextScrollButtonPress", sample)
        harness.register_hook("ManualTextScroll", sample)
        harness.register_hook("NextTextCommand", text_end)
