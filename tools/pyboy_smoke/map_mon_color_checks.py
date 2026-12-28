"""Shared checks for Pokemon that wear their battle color on a map (CGB).

Independent of the ROM's own table (custom_functions/map_mon_color.asm): the slots
are written out here, and the colors are read back from palette RAM.
"""

from pathlib import Path
import re

from source_constants import parse_map_constants, parse_rgbds_constants

ROOT = Path(__file__).resolve().parents[2]
ARTIFACTS = ROOT / "tools/pyboy_smoke/artifacts"
MAPS = parse_map_constants(ROOT / "constants/map_constants.asm")
MONS = parse_rgbds_constants(ROOT / "constants/pokemon_constants.asm")
SPRITES = parse_rgbds_constants(ROOT / "constants/sprite_constants.asm")
NAMES = {}
for _name, _value in MONS.items():
    NAMES.setdefault(_value, _name)

WHITE, BLACK = (31, 31, 31), (3, 3, 3)
# Battle palette -> the one color of it that shows at overworld shading.
SHOWN = {"MEW": (30, 17, 11), "BLUE": (16, 18, 31), "RED": (31, 17, 0), "CYAN": (16, 26, 31),
         "PURPLE": (25, 15, 31), "BROWN": (29, 18, 10), "GREEN": (17, 31, 11), "PINK": (31, 15, 18),
         "YELLOW": (31, 31, 0), "GRAY": (21, 14, 16)}
# Each palette's darker color, and the sheets that use it (2026-12-24).
DARKER = {"MEW": (11, 5, 14), "BLUE": (0, 1, 25), "RED": (31, 0, 0), "CYAN": (0, 17, 31),
          "PURPLE": (19, 0, 22), "BROWN": (17, 9, 5), "GREEN": (1, 22, 6), "PINK": (31, 0, 6),
          "YELLOW": (28, 14, 0), "GRAY": (10, 9, 12)}
LIGHT_SHEETS = {SPRITES["SPRITE_" + n] for n in (
    "PIKACHU", "RAICHU", "DIGLETT", "DUGTRIO", "JIGGLYPUFF", "DROWZEE", "SHUCKLE", "HITMONCHAN",
    "LICKITUNG", "DRAGONITE", "ZAPDOS", "WOBBUFFET")}
BODY_SHEETS = {SPRITES["SPRITE_" + n] for n in ("MEOWTH", "ELECTRODE", "MEWTWO", "PIDGEY")}
SPECIES_COLOR = {m[2]: m[1] for m in re.finditer(
    r"PAL_(\w+?)MON\s*; (\w+)", (ROOT / "data/pokemon/palettes.asm").read_text())}
SPECIES_COLOR["DELIBIRD"] = "RED"  # scenery only: a sheet with no species behind it
SPECIES_COLOR["WOBBUFFET"] = "BLUE"  # scenery only, like Delibird
ENHANCED = 1 << 6

# map -> {slot: species, or "boss" / "optional" / "scenery"}
SLOTS = {
    "PROCEDURAL_CAVE_1": {1: "boss", 10: "optional"},
    "PROCEDURAL_FOREST": {1: "boss", 8: "optional"},
    "PROCEDURAL_FACILITY": {1: "boss", 13: "optional"},
    "PROCEDURAL_FOREST_GROTTO": {1: "optional"},
    "PROCEDURAL_FACILITY_SUBROOM": {3: "optional"},
    "PROCEDURAL_CAVE_SUBROOM": {4: "scenery", 5: "scenery", 6: "optional"},
}
BY_MAP = {MAPS[name]: slots for name, slots in SLOTS.items()}


def set_enhanced(h, on):
    options = h.read8("wOptions2")
    h.write8("wOptions2", options | ENHANCED if on else options & ~ENHANCED)


def palette(h, index):
    mem, raw = h.pyboy.memory, []
    for offset in range(8):
        mem[0xFF6A] = index * 8 + offset
        raw.append(mem[0xFF6B])
    colors = [raw[i] | raw[i + 1] << 8 for i in range(0, 8, 2)]
    return [(c & 31, c >> 5 & 31, c >> 10 & 31) for c in colors]


def picture(h, slot):
    return h.read8("wSpriteStateData1", slot * 16)


def shown_row(sheet, name):
    if sheet in LIGHT_SHEETS:
        return [WHITE, SHOWN[name], DARKER[name], BLACK]
    return [WHITE, WHITE, DARKER[name] if sheet in BODY_SHEETS else SHOWN[name], BLACK]


def species_color(h, slot, source):
    if source == "boss":
        assert h.read8("wRoguePokemonForm1") == 0, "give a regional boss its own test"
        return SPECIES_COLOR[NAMES[h.read8("wRoguePokemon1")]]
    if source == "optional":
        name = NAMES[h.read8("wOptionalEncounterSpecies")]
        # Special forms, in their battle colors: the Ice pair blue, the rest pink.
        return {"BUTTERFREE": "PINK", "PSYDUCK": "PINK", "GOLDUCK": "PINK", "ONIX": "BLUE", "SNORLAX": "BLUE"}[name]
    if source == "scenery":
        number = picture(h, slot)
        return next(SPECIES_COLOR[n[7:]] for n, v in SPRITES.items()
                    if v == number and n.startswith("SPRITE_") and n[7:] in SPECIES_COLOR)
    return SPECIES_COLOR[source]


def check_map(test, h, slots=None):
    """Every listed Pokemon on the current map wears its color, every absent one
    has none, and nothing else took palettes 5-6. Returns {slot: color name}."""
    slots = BY_MAP.get(h.read8("hCurMap"), {}) if slots is None else slots
    cache, seen, without = h.read_bytes("wBallRarityPal", 16), {}, []
    for slot, source in slots.items():
        if not picture(h, slot):
            test.assertEqual(cache[slot], 0, f"slot {slot} is empty but has a color")
            continue
        name = species_color(h, slot, source)
        if cache[slot] == 0:
            without.append((slot, name))
            continue
        test.assertIn(cache[slot], (5, 6), f"slot {slot}")
        test.assertEqual(palette(h, cache[slot]), shown_row(picture(h, slot), name),
                         f"slot {slot} should be {name}")
        seen[slot] = name
    rows = {tuple(shown_row(picture(h, slot), name)) for slot, name in seen.items()}
    for slot, name in without:
        test.assertEqual(slot, 5, f"slot {slot} ({name}) has no color")
        test.assertEqual(len(rows), 2, "a color was free")
        test.assertNotIn(tuple(shown_row(picture(h, slot), name)), rows, "it could have shared a color")
    for slot in range(1, 15):
        if slot not in slots:
            test.assertNotIn(cache[slot], (4, 5, 6), f"slot {slot} is not a listed Pokemon")
    return seen
