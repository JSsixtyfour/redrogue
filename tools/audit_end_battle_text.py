#!/usr/bin/env python3
"""Audit every trainer end-battle text for the "NAME: " prefix overflow.

PrintEndBattleText (home/trainers.asm) prints TrainerEndBattleText, which is
`text_far _TrainerNameText` ("<NAME>: ") followed by the trainer's own end
text ON THE SAME LINE. So the first line of that text has only
18 - (len(name) + 2) columns, not 18. `KAREN: Well, aren't you` is 23 and
wraps mid-word on screen, and nothing in the build notices.

It also checks two things that break the same texts:
  - every rendered line fits 18 columns
  - the text ends in `prompt`, not `done`. The end text is printed mid-battle
    and nothing waits afterwards, so with `done` the prize-money box draws
    straight over it (the ProceduralForest.asm note documents this).

Sources, both resolved through `text_far` to the body in text/ or data/text/:
  1. `trainer EVENT, n, Before, END, After` headers in scripts/*.asm. The
     class is the map object the header serves: header k of a
     `def_trainers S` block is object S + k in data/maps/objects/<Map>.asm.
  2. `ld hl, END / ld de, LOSE / call SaveEndBattleTextPointers` sites. The
     class is the nearest `OPP_X` loaded in the same routine.

Name widths follow SaveTrainerName: TrainerNamePointers' short names where the
row has one, else TrainerNames. The rival classes print wRivalName, counted
as 7 (the player-name cap).

A `text_asm` end text must continue the active end-battle text stream by
returning a text pointer in hl. Calling PrintText from inside that handler
opens another box and erases the name prefix, so the audit rejects it. Other
dynamic handlers are listed as INFO, as is any text whose class could not be
resolved (a wild legendary's `trainer` header has no prefix at all).

Maps nothing can reach (gen_event_constants.py's reachable_maps, the graph the
event layout is built from) are listed under DEAD and do not fail the audit.

Exit status is 1 if anything is flagged, so it can gate a handoff.
  python tools/audit_end_battle_text.py            # the to-do table
  python tools/audit_end_battle_text.py --all      # every text, passing too
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WIDTH = 18
RIVAL_CLASSES = {"RIVAL1", "RIVAL2", "RIVAL3", "RIVAL_MINIBOSS"}
NAME_LEN = 7  # <PLAYER>, <RIVAL>, wRivalName, wPlayerName
# The stages' `.MiniBoss` branches all lead to MiniBossEndBattleText
# (custom_functions/miniboss_text.asm), which picks one of these by who was
# offered. Each is measured once, against its own class's name.
MINIBOSS_TEXTS = {"RIVAL_MINIBOSS": "_Route22Rival1DefeatedText",
                  "GIOVANNI_MINIBOSS": "_GiovanniMiniBossEndBattleText",
                  "RED_MINIBOSS": "_RedMiniBossEndBattleText",
                  "GREEN_MINIBOSS": "_GreenMiniBossEndBattleText"}
# text_ram buffers whose width is known well enough to count.
RAM_WIDTH = {"wPlayerName": NAME_LEN, "wRivalName": NAME_LEN,
             "wNameBuffer": 10, "wStringBuffer": 10}
TOKEN_WIDTH = {"<PLAYER>": NAME_LEN, "<RIVAL>": NAME_LEN, "<USER>": 10,
               "<TARGET>": 10, "#": 4}
# charmap multi-character glyphs that print as ONE tile.
ONE_TILE = ["'d", "'l", "'m", "'r", "'s", "'t", "'v", "<PK>", "<MN>", "<……>"]


def strip(line):
    out, quoted = [], False
    for ch in line:
        if ch == '"':
            quoted = not quoted
        if ch == ";" and not quoted:
            break
        out.append(ch)
    return "".join(out).strip()


def width(s):
    n = 0
    i = 0
    while i < len(s):
        for tok, w in TOKEN_WIDTH.items():
            if s.startswith(tok, i):
                n += w
                i += len(tok)
                break
        else:
            for tok in ONE_TILE:
                if s.startswith(tok, i):
                    n += 1
                    i += len(tok)
                    break
            else:
                if s[i] == "@":
                    return n  # string terminator
                n += 1
                i += 1
    return n


def asm_files(*dirs):
    for d in dirs:
        yield from sorted((ROOT / d).rglob("*.asm"))


def class_names():
    classes = []
    for raw in (ROOT / "constants/trainer_constants.asm").read_text(encoding="utf-8").splitlines():
        m = re.match(r"\s*trainer_const\s+(\w+)", strip(raw))
        if m:
            classes.append(m.group(1))
    # TrainerNamePointers rows, in class order after NOBODY.
    ptr_text = (ROOT / "data/trainers/name_pointers.asm").read_text(encoding="utf-8")
    shorts = dict(re.findall(r"^(\.\w+):\s*db\s+\"([^\"]*)\"", ptr_text, re.M))
    rows = re.findall(r"^\s*dw\s+(\S+)", ptr_text, re.M)
    longs = re.findall(r'^\s*li\s+"([^"]*)"',
                       (ROOT / "data/trainers/names.asm").read_text(encoding="utf-8"), re.M)
    names = {}
    for i, cls in enumerate(classes[1:]):  # classes[0] is NOBODY
        if cls in RIVAL_CLASSES:
            names[cls] = ("<RIVAL>", NAME_LEN)
            continue
        row = rows[i] if i < len(rows) else "wTrainerName"
        text = shorts[row].rstrip("@") if row in shorts else (longs[i] if i < len(longs) else "?")
        names[cls] = (text, width(text))
    return names


def label_index():
    """label -> (path, line number) for every label in the text-bearing trees."""
    idx = {}
    for path in asm_files("scripts", "text", "data/text", "engine", "custom_functions", "home"):
        scope = None
        for n, raw in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines()):
            m = re.match(r"^([A-Za-z_]\w*)::?", raw)
            if m:
                scope = m.group(1)
                idx.setdefault(scope, (path, n))
                continue
            m = re.match(r"^(\.\w+):?", raw)
            if m and scope:
                idx.setdefault(scope + m.group(1), (path, n))
    return idx


def body_at(idx, label, depth=0):
    """Resolve a label to ("text", [commands]) / ("asm", None) / (None, why)."""
    if label not in idx or depth > 3:
        return None, f"label {label} not found"
    path, n = idx[label]
    lines = path.read_text(encoding="utf-8", errors="replace").splitlines()[n + 1:]
    first = None
    for raw in lines:
        code = strip(raw)
        if code:
            first = code
            break
    if first is None:
        return None, "empty"
    if first.startswith("text_far"):
        return body_at(idx, first.split()[1], depth + 1)
    if first.startswith("text_asm"):
        cmds = []
        started = False
        for raw in lines:
            code = strip(raw)
            if not code:
                continue
            if not started:
                started = code.startswith("text_asm")
                continue
            # local labels end the handler with or without a colon (`.Vanilla`)
            if re.match(r"^(?:[A-Za-z_]\w*::?|\.\w+:{0,2})$", code):
                break
            cmds.append(code)
        return "asm", cmds
    cmds = []
    for raw in lines:
        code = strip(raw)
        if not code:
            continue
        if re.match(r"^[A-Za-z_][\w.]*::?$", code):
            break
        m = re.match(r'^(text|line|cont|para|next)\s+"(.*)"$', code)
        if m:
            cmds.append((m.group(1), m.group(2)))
            continue
        m = re.match(r"^text_ram\s+(\w+)", code)
        if m:
            cmds.append(("ram", m.group(1)))
            continue
        if code in ("prompt", "done", "text_end"):
            cmds.append((code, None))
            if code != "text_end":
                break
            continue
        m = re.match(r"^(text_decimal|text_bcd)", code)
        if m:
            cmds.append(("ram", "?num"))
            continue
    return "text", cmds


def handler_targets(label, cmds):
    """Every text a `text_asm` handler can hand back: each `ld hl, X` directly
    followed by a `ret` (conditional or not). `ld hl, Table / call Pick` is a
    table dispatch and yields nothing, so it stays a hand check."""
    targets = []
    for code, nxt in zip(cmds, cmds[1:]):
        m = re.match(r"ld hl, ([.\w]+)$", code)
        if m and re.match(r"^ret\b", nxt):
            t = m.group(1)
            targets.append(label.split(".")[0] + t if t.startswith(".") else t)
    return targets


def wrapper_holds(idx, label):
    """True if the wrapper at label holds the text on screen after its
    `text_far` in place of a `prompt`: a sound command (waits for the jingle),
    `text_promptbutton`, or a `text_asm` continuation (Rocket Hideout's
    SetEvent + `.prompt_end`), which is left to that continuation."""
    path, n = idx[label]
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines()[n + 1:]:
        code = strip(raw)
        if re.match(r"^(?:[A-Za-z_]\w*::?|\.\w+:{0,2})$", code):
            return False
        if code.startswith(("sound_", "text_promptbutton", "text_asm")):
            return True
    return False


def measure(cmds, prefix):
    """Return (list of problems, terminator)."""
    problems, lines = [], []
    cur, first_line, vague = 0, True, False
    for op, arg in cmds:
        if op in ("line", "cont", "para", "next"):
            lines.append((cur, first_line, vague))
            first_line = op == "para" and False
            cur, vague = 0, False
            cur += width(arg)
        elif op == "text":
            cur += width(arg)
        elif op == "ram":
            if arg in RAM_WIDTH:
                cur += RAM_WIDTH[arg]
            else:
                vague = True
    lines.append((cur, first_line, vague))
    # only the very first rendered line carries the prefix
    for i, (w, _first, vague) in enumerate(lines):
        limit = WIDTH - prefix if i == 0 else WIDTH
        if w > limit:
            where = "line 1 (after the name prefix)" if i == 0 else f"line {i + 1}"
            problems.append(f"{where} is {w} wide, max {limit}" + (" (+var)" if vague else ""))
    term = next((op for op, _ in reversed(cmds) if op in ("prompt", "done")), None)
    if term != "prompt":
        problems.append(f"ends in {term or 'text_end'}, needs prompt")
    return problems


def trainer_header_sources():
    out = []
    for path in asm_files("scripts"):
        mapname = path.stem
        obj = ROOT / "data/maps/objects" / f"{mapname}.asm"
        objects = []
        if obj.exists():
            for raw in obj.read_text(encoding="utf-8").splitlines():
                code = strip(raw)
                if code.startswith("object_event"):
                    m = re.search(r"OPP_(\w+)", code)
                    objects.append(m.group(1) if m else None)
        start, k = None, 0
        for n, raw in enumerate(path.read_text(encoding="utf-8", errors="replace").splitlines()):
            code = strip(raw)
            m = re.match(r"def_trainers(?:\s+(\d+))?$", code)
            if m:
                start, k = int(m.group(1) or 1), 0
                continue
            m = re.match(r"trainer\s+\w+\s*,\s*\w+\s*,\s*\w+\s*,\s*(\w+)", code)
            if m:
                cls = None
                if start is not None and 0 <= start - 1 + k < len(objects):
                    cls = objects[start - 1 + k]
                out.append((f"{path.relative_to(ROOT)}:{n + 1}", m.group(1), cls))
                k += 1
    return out


def save_pointer_sources():
    out = []
    for path in asm_files("scripts", "custom_functions", "engine"):
        lines = path.read_text(encoding="utf-8", errors="replace").splitlines()
        for n, raw in enumerate(lines):
            if "call SaveEndBattleTextPointers" not in strip(raw):
                continue
            label = None
            for back in range(n - 1, max(n - 4, -1), -1):
                m = re.match(r"ld hl, ([.\w]+)", strip(lines[back]))
                if m:
                    label = m.group(1)
                    if label.startswith("."):
                        for owner in range(back - 1, -1, -1):
                            scope = re.match(r"^([A-Za-z_]\w*)::?", strip(lines[owner]))
                            if scope:
                                label = scope.group(1) + label
                                break
                    break
            cls = None
            for near in list(range(n + 1, min(n + 25, len(lines)))) + list(range(n - 1, max(n - 25, -1), -1)):
                code = strip(lines[near])
                m = re.search(r"\bOPP_(\w+)", code)
                if m:
                    cls = m.group(1)
                    break
                if re.match(r"^[A-Za-z_]\w*::?$", code):  # left the routine
                    if near > n:
                        continue
                    break
            if label:
                out.append((f"{path.relative_to(ROOT)}:{n + 1}", label, cls))
    return out


def dead_script_stems():
    """Script stems whose map no warp, connection or stage table reaches."""
    sys.path.insert(0, str(ROOT / "tools"))
    import gen_event_constants  # the one reachability oracle the repo has
    seen, obj_map = gen_event_constants.reachable_maps()
    return {stem for stem, const in obj_map.items() if const not in seen}


def main(argv):
    sys.stdout.reconfigure(encoding="utf-8")
    show_all = "--all" in argv
    names, idx = class_names(), label_index()
    dead = dead_script_stems()
    flagged, info, ok, dead_hits = [], [], 0, []
    seen = set()
    sources = []
    for where, label, cls in trainer_header_sources() + save_pointer_sources():
        if (label, cls) in seen:
            continue
        seen.add((label, cls))
        kind, cmds = body_at(idx, label)
        targets = []
        if kind == "asm" and "call PrintText" not in cmds:
            # The gym badge and mini-boss handlers `ld hl, X / ret`: X is what
            # prints after the name prefix, so measure it like any other body.
            # Skipping it hid every Johto leader's Crystal-length first line
            # ("FALKNER: …Darn! My Dad's", 2026-10-29).
            targets = [t for t in handler_targets(label, cmds) if t in idx]
        if targets:
            for t in targets:
                if t.endswith(".MiniBoss"):
                    continue  # measured below, per boss
                tkind, tcmds = body_at(idx, t)
                sources.append((where, f"{label} -> {t}", cls, tkind, tcmds, wrapper_holds(idx, t)))
        else:
            sources.append((where, label, cls, kind, cmds, False))
    picker = (ROOT / "custom_functions/miniboss_text.asm").read_text(encoding="utf-8")
    for cls, label in MINIBOSS_TEXTS.items():
        assert label in picker, f"MiniBossEndBattleText no longer uses {label}"
        kind, cmds = body_at(idx, label)
        sources.append(("custom_functions/miniboss_text.asm", label, cls, kind, cmds, False))
    for where, label, cls, kind, cmds, jingle in sources:
        name, nlen = names.get(cls, ("?", 13)) if cls else ("?", 0)
        prefix = nlen + 2
        if kind == "asm":
            if "call PrintText" in cmds:
                flagged.append((where, label, name, [
                    "text_asm calls PrintText, which redraws the box and erases the name prefix"
                ]))
            elif "ret" in cmds:
                info.append((where, label, name, "text_asm handler continues the active text stream"))
            else:
                info.append((where, label, name, "text_asm handler - dynamic text, check by hand"))
            continue
        if kind is None:
            info.append((where, label, name, cmds))
            continue
        problems = measure(cmds, prefix)
        if jingle:
            problems = [p for p in problems if "needs prompt" not in p]
        # A body must open with `text`. TextCommandProcessor reads the first
        # byte as a command, and any byte >= TX_SOUND_POKEDEX_RATING goes to
        # TextCommand_SOUND, so `line "Impossible!"` played its $4F and every
        # letter as sound effects and garbled the victory music (Mansion 1F
        # burglar, 2026-10-06).
        if cmds and cmds[0][0] in ("line", "cont", "para", "next"):
            problems.append(f"opens with `{cmds[0][0]}`, not `text`: the text engine "
                            "plays its bytes as sound commands")
        # A speaker tag of its own doubles the engine's: "LANCE: LANCE: What?!"
        first = next((arg for op, arg in cmds if op == "text"), "")
        if re.match(r"^[A-Z][A-Z.]*: ", first):
            problems.append(f"starts with its own speaker tag {first.split(':')[0]!r}; "
                            "the engine already prints the name")
        if cls is None:
            # No OPP_ class resolved: a wild legendary's `trainer` header (no
            # name prefix at all) or a script whose class is loaded far from
            # the pointer save. Not measurable, so a hand check, not a flag.
            info.append((where, label, "?", "class unresolved - check by hand"
                         + (": " + "; ".join(problems) if problems else "")))
            continue
        if problems and Path(where.split(":")[0]).stem in dead:
            dead_hits.append((where, label, name, problems))
        elif problems:
            flagged.append((where, label, name, problems))
        else:
            ok += 1
            if show_all:
                print(f"ok    {label} ({name})")
    for where, label, name, problems in flagged:
        print(f"FIX   {label}  [{name}: prefix {len(name) + 2 if name != '<RIVAL>' else 9}]  {where}")
        for p in problems:
            print(f"        - {p}")
    for where, label, name, why in info:
        print(f"INFO  {label}  [{name}]  {where}: {why}")
    for where, label, name, problems in dead_hits:
        print(f"DEAD  {label}  [{name}]  {where}: unreachable map - " + "; ".join(problems))
    print(f"\n{len(flagged)} to fix, {ok} ok, {len(info)} info, {len(dead_hits)} on dead maps")
    return 1 if flagged else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
