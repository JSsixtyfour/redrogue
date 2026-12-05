#!/usr/bin/env python3
"""Which map IDs can the game reach, and how many ROM bytes do the rest hold?

Reachability is a conservative static closure (it can only over-report
reachable maps, never under-report):
  roots  - every map constant referenced from code or data outside the map
           system's own per-map files and fixed per-map tables (stage tables,
           scripted warps, Fly/blackout points, procedural dispatch...).
           References under engine/debug/ are tracked as separate debug roots.
  edges  - warp_event destinations, map connections, and a map constant named
           in another map's script file (scripts/<Map>.asm).
A comparison such as `cp SOME_MAP` also counts as a root: that makes the
closure larger, which is the safe direction for a deletion candidate list.

Bytes are attributed from a .sym file: every ROM label whose name starts with a
map's label (longest match, leading "_" ignored, the next character not a
lowercase letter or digit) is charged up to the next label in its bank. That is
the map's own header, blocks, script, text pointers, objects, text and wild data.
Shared assets (e.g. one block file used by several maps) carry another label
and are not counted, so per-map figures are lower bounds of what a removal
frees and upper bounds of nothing. Fixed-table slots (MapHeaderPointers etc.)
must stay, so real savings are these bytes minus a dummy header stub.

Each map lands in one tier:
  entry  - named by code that writes a warp destination (ENTRY_FILES), or by a
           script of a map that is itself an entry: the game sends you there.
  door   - reached only through a vanilla warp tile or map connection from an
           entry map (e.g. a stage gym's door to its city). Whether that door
           can be used in Red Rogue is a gameplay question the tool cannot see.
  keyed  - only mentioned by per-map data (hidden events, palettes, toggles...),
           the generous closure above: no code sends you there.
  none   - not mentioned anywhere outside the fixed tables.

Usage: tools/map_reachability.py [--sym pokeblue.sym] [--markdown]
"""
import argparse
import re
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Files that list every map by design; a mention there is not a way in.
FIXED_TABLES = {
    "constants/map_constants.asm",
    "data/maps/map_header_banks.asm",
    "data/maps/map_header_pointers.asm",
    "data/maps/songs.asm",
    "data/maps/sprite_sets.asm",
    "data/maps/toggleable_objects.asm",
    "data/maps/town_map_entries.asm",
    "data/maps/town_map_order.asm",
    "data/maps/names.asm",
    "data/wild/grass_water.asm",
}
# Code that writes a warp destination, or the stage/dispatch tables it reads.
# A map named here is somewhere the game deliberately sends the player.
ENTRY_FILES = {
    "custom_functions/random_stage_selection.asm",
    "custom_functions/endless.asm",
    "custom_functions/final_sequence.asm",
    "custom_functions/bridge_selection.asm",
    "custom_functions/miniboss.asm",
    "custom_functions/procedural_stage_hooks.asm",
    "custom_functions/wild_area_selection.asm",
    "engine/events/black_out.asm",
    "engine/events/set_blackout_map.asm",
    "engine/events/hidden_events/safari_game.asm",
    "engine/menus/main_menu.asm",
    "engine/movie/oak_speech/oak_speech.asm",
    "engine/overworld/player_state.asm",
    "engine/overworld/special_warps.asm",
    "home/overworld.asm",
}

SKIP_DIRS = ("builds/", "tmp/", "tools/", ".claude/", ".git/", "vc/")


def map_constants():
    out = []
    for line in (ROOT / "constants/map_constants.asm").read_text().splitlines():
        m = re.match(r"\s*map_const\s+(\w+)", line)
        if m:
            out.append(m.group(1))
    return out


def headers():
    """{CONST: label}, {CONST: [connected CONST]}"""
    label, conns = {}, defaultdict(list)
    for p in (ROOT / "data/maps/headers").glob("*.asm"):
        cur = None
        for line in p.read_text().splitlines():
            m = re.match(r"\s*map_header\s+(\w+),\s*(\w+)", line)
            if m:
                cur = m.group(2)
                label[cur] = m.group(1)
            m = re.match(r"\s*connection\s+\w+,\s*\w+,\s*(\w+)", line)
            if m and cur:
                conns[cur].append(m.group(1))
    return label, conns


def warps(label_of):
    out = defaultdict(list)
    const_of = {v: k for k, v in label_of.items()}
    for p in (ROOT / "data/maps/objects").glob("*.asm"):
        src = const_of.get(p.stem)
        for line in p.read_text().splitlines():
            m = re.match(r"\s*warp_event\s+[^,]+,\s*[^,]+,\s*(\w+)", line)
            if m and src:
                out[src].append(m.group(1))
    return out


def code_refs(consts, label_of):
    """{CONST: {"roots": set(files), "debug": set(files), "from_maps": set(CONST)}}"""
    script_owner = {f"scripts/{lab}.asm": c for c, lab in label_of.items()}
    words = re.compile(r"\b(" + "|".join(sorted(consts, key=len, reverse=True)) + r")\b")
    refs = defaultdict(lambda: {"roots": set(), "debug": set(), "from_maps": set()})
    for p in ROOT.rglob("*.asm"):
        rel = p.relative_to(ROOT).as_posix()
        if rel.startswith(SKIP_DIRS) or rel in FIXED_TABLES:
            continue
        if rel.startswith(("data/maps/headers/", "data/maps/objects/")):
            continue
        text = p.read_text(errors="replace")
        text = "\n".join(line.split(";", 1)[0] for line in text.splitlines())
        owner = script_owner.get(rel)
        for c in set(words.findall(text)):
            if owner == c:
                continue
            if owner:
                refs[c]["from_maps"].add(owner)
            elif rel.startswith("engine/debug/"):
                refs[c]["debug"].add(rel)
            else:
                refs[c]["roots"].add(rel)
    return refs


def closure(roots, edges):
    seen, todo = set(roots), list(roots)
    while todo:
        m = todo.pop()
        for n in edges.get(m, ()):
            if n not in seen:
                seen.add(n)
                todo.append(n)
    return seen


def sym_bytes(sym_path, labels):
    """{label: {bank: bytes}} by longest map-label prefix."""
    by_bank = defaultdict(list)
    for line in sym_path.read_text().splitlines():
        m = re.match(r"([0-9a-f]{2}):([0-9a-f]{4}) (\S+)", line)
        if m:
            bank, addr = int(m.group(1), 16), int(m.group(2), 16)
            if addr < 0x8000:
                by_bank[bank].append((addr, m.group(3)))
    ordered = sorted(labels, key=len, reverse=True)
    out = defaultdict(lambda: defaultdict(int))
    for bank, syms in by_bank.items():
        syms.sort()
        end = 0x4000 if bank == 0 else 0x8000
        for i, (addr, name) in enumerate(syms):
            nxt = next((a for a, _ in syms[i + 1:] if a > addr), end)
            base = name.split(".", 1)[0].lstrip("_")
            for lab in ordered:
                if base.startswith(lab) and (len(base) == len(lab) or not re.match(r"[a-z0-9]", base[len(lab)])):
                    out[lab][bank] += min(nxt - addr, 0x1000)
                    break
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--sym", default="pokeblue.sym")
    ap.add_argument("--markdown", action="store_true")
    args = ap.parse_args()
    consts = map_constants()
    label_of, conns = headers()
    w = warps(label_of)
    refs = code_refs(consts, label_of)
    script_edges, door_edges = defaultdict(list), defaultdict(list)
    for c in consts:
        door_edges[c] += [d for d in w.get(c, []) if d != "LAST_MAP"] + conns.get(c, [])
    for c, r in refs.items():
        for src in r["from_maps"]:
            script_edges[src].append(c)
    all_edges = defaultdict(list)
    for e in (script_edges, door_edges):
        for k, v in e.items():
            all_edges[k] += v
    entry_roots = {c for c, r in refs.items() if r["roots"] & ENTRY_FILES}
    entry = closure(entry_roots, script_edges)
    # door tier: BFS with parents so each map names the door it hangs off
    parent, todo = {}, list(entry)
    seen = set(entry)
    while todo:
        m = todo.pop(0)
        for n in all_edges.get(m, ()):
            if n not in seen:
                seen.add(n)
                parent[n] = m
                todo.append(n)
    keyed = closure({c for c, r in refs.items() if r["roots"] or r["debug"]}, all_edges) - seen
    sizes = sym_bytes(ROOT / args.sym, set(label_of.values()))
    rows = []
    for i, c in enumerate(consts):
        if c in entry:
            continue
        tier = "door" if c in seen else "keyed" if c in keyed else "none"
        via = parent.get(c, "")
        if tier == "keyed":
            via = ", ".join(sorted(refs[c]["roots"] | refs[c]["debug"]))[:60]
        lab = label_of.get(c)
        banks = sizes.get(lab, {}) if lab else {}
        rows.append((i, c, lab or "-", tier, via, sum(banks.values()),
                     ", ".join(f"${b:02X}:{n}" for b, n in sorted(banks.items()))))
    if args.markdown:
        print("| ID | Constant | Tier | Via | Bytes | Bytes by bank |")
        print("|---:|---|---|---|---:|---|")
        for i, c, lab, t, via, n, b in rows:
            print(f"| `${i:02X}` | `{c}` | {t} | {via} | {n:,} | {b} |")
    else:
        for i, c, lab, t, via, n, b in rows:
            print(f"${i:02X} {c:32s} {t:6s} {via[:34]:34s} {n:6d}  {b}")
    print(f"\n{len(consts)} map ids; {len(entry)} entry maps")
    for t in ("door", "keyed", "none"):
        sel = [r for r in rows if r[3] == t]
        print(f"  {t:6s}: {len(sel):3d} maps, {sum(r[5] for r in sel):7,d} B attributed")


if __name__ == "__main__":
    main()
