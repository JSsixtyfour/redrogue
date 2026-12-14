#!/usr/bin/env python3
"""Generate data/trainers/band_pools.asm from data/trainers/PARTY_ROSTER.md.

PARTY_ROSTER.md is the source of truth for every banded trainer pool (gym
leaders today; mini-bosses, wild-area trainers, champions and gamblers as they
move onto the party spec system). Edit the markdown, then run

    python3 tools/gen_party_roster.py            # rewrite band_pools.asm
    python3 tools/gen_party_roster.py --check    # exit 1 if the asm is stale

`make audit` runs --check, so a hand edit to band_pools.asm, or a doc edit that
was never regenerated, fails the audit.

DOC FORMAT (see the doc's own "How to edit" section for the designer's view):

    ## <Section>                 only GENERATED_SECTIONS emit pools
    ### <Prefix> (anything)      Prefix = the asm label prefix, e.g. LtSurge
    <free prose>                 ignored
    **Band <n>...**              n = 1..NUM_BANDS
    - Aces: A, B (johto), C (warp)
    - Aces (round <r>): ...      gym leaders only: replaces Aces for round r
    - Fodder: ...
    - Off-type: ...

An entry is a species name ("Nidoran M", "Mr Mime", "Porygon2") or a form name
("Hisuian Growlithe", "Espeon", "Aqua Tauros"), optionally tagged (johto) or
(warp) to put it in that run; untagged entries are the Kanto run. Listing an
entry twice doubles its odds. Within a run, doc order is asm order.
Run tags are case-insensitive; (time warp) and (timewarp) also mean (warp).

EMITTED SHAPE. Per character, band 1..n, lists in Ace / Fod / Off order, one
`band_pool <Prefix>_<Ace|Fod|Off><band>` each, then the band's round aces as
`band_pool <Prefix>_AceR<round>`. Pool ORDER IS POOL IDS: pools.asm
numbers them in the order this file defines them, so reordering characters or
bands renumbers pools (harmless: specs refer to them by name).

A pool whose entries are identical to an EARLIER pool of the same character is
emitted as `band_same <new>, <earlier>`: an alias costing no bytes.

--from-asm is the one-time bootstrap (2026-10-07): it reads the shipping asm,
not LEADER_REVIEW.md, because the asm had been hand-edited since that sheet was
generated. --prose names a LEADER_REVIEW.md-style file whose per-leader headers
and notes are carried over.

Runs on Python 3.7+ (Git Bash's `py` is 3.7, and only it can read K:).
"""
import argparse
import difflib
import glob
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOC = os.path.join(ROOT, "data", "trainers", "PARTY_ROSTER.md")
OUT = os.path.join(ROOT, "data", "trainers", "band_pools.asm")
CUP_LASS_OUT = os.path.join(ROOT, "data", "trainers", "cup_lass_pools.asm")
POKEMON_CONSTANTS = os.path.join(ROOT, "constants", "pokemon_constants.asm")
FORMS_DIR = os.path.join(ROOT, "data", "pokemon", "forms")
STATS_DIR = os.path.join(ROOT, "data", "pokemon", "base_stats")
RARITY_ASM = os.path.join(ROOT, "engine", "pokemon", "rarity.asm")
EVOS_ASM = os.path.join(ROOT, "data", "pokemon", "evos_moves.asm")
BALANCE_ASM = os.path.join(ROOT, "constants", "balance_constants.asm")
RAM_CONSTANTS = os.path.join(ROOT, "constants", "ram_constants.asm")
TRAINER_LEVELS_ASM = os.path.join(ROOT, "data", "balance", "trainer_levels.asm")

NUM_BANDS = 4
GENERATED_SECTIONS = ("Gym leaders", "Mini-bosses", "Wild-area trainers",
                      "Wild-area residents", "Champions", "Gamblers", "Elite Four")
# doc bullet -> pool kind, in emitted order
LISTS = (("Aces", "Ace"), ("Fodder", "Fod"), ("Off-type", "Off"))
KIND_OF_BULLET = dict(LISTS)
BULLET_OF_KIND = {k: b for b, k in LISTS}
# `- Aces (round <r>):` is a per-round ace list (2026-10-25): banded_round_spec
# uses <Prefix>_AceR<r> for that round instead of the band's Ace<band>. Gym
# leaders only: their round is the gym round, the unit the list is written for.
ROUND_ACE_SECTIONS = ("Gym leaders",)
GROUPS = ("kanto", "johto", "warp")

# Form files whose display name is not "<Region> <Species>".
FORM_FILE_NAMES = {
    "ptaurosaqua": "Aqua Tauros",
    "ptaurosblaze": "Blaze Tauros",
    "ptauroscombat": "Combat Tauros",
    "sandyshocks": "Sandy Shocks",
    "clodsire": "Clodsire",
    "screamtail": "Scream Tail",
}
REGION_PREFIX = {"a": "Alolan", "g": "Galarian", "h": "Hisuian", "p": "Paldean"}


# Gym leaders that only appear with Johto on, so they have no Kanto-only run to
# need a Kanto ace for. Measured 2026-10-07: custom_functions/random_stage_selection.asm
# GymLeaderPool indexes 8-15 (Falkner..Clair) are Johto-only. Janine has no block:
# she draws Koga's pools (2026-10-23), which Kanto-only runs also use.
JOHTO_GATED = ("Falkner", "Bugsy", "Whitney", "Morty", "Chuck", "Jasmine", "Pryce",
               "Clair",
               "KogaE4", "Will", "Karen")  # Elite Four: drawn only with Johto on
# Pinned forms that may sit in the Johto run (band_pools.asm header rule): every
# other pinned form is Time Warp content.
JOHTO_FORMS = (("JOLTEON", 1), ("JOLTEON", 2))  # Espeon, Umbreon
# Minimum Ace base stat total per band (the old LEADER_REVIEW "weak here?" rule).
# Gym leaders only: the floors were set against gym levels.
WEAK_ACE_BST = {2: 360, 3: 430, 4: 470}
# Characters whose pool is fielded AS WRITTEN, never evolved (the Cup Lass:
# RosterEvolvePoolMon skips EvolvePoolMon for her, custom_functions/cup_lass.asm).
# Every entry must still be able to evolve in the run it is listed for (she never
# fields a fully evolved mon), save the species in NO_EVOLVE_SINGLE_STAGE_OK.
NO_EVOLVE = {"CupLass"}
# Single-stage species a NO_EVOLVE character may still field: weak ones only,
# each approved by hand (CUP_LASS_PLAN.md). Empty until that list is approved.
NO_EVOLVE_SINGLE_STAGE_OK = set()
# A NO_EVOLVE character's round window, as (first, last) round-index constants in
# ram_constants.asm, for the "can never count here" lint below.
NO_EVOLVE_ROUNDS = {"CupLass": ("CUP_LASS_FIRST_ROUND", "CUP_LASS_LAST_ROUND")}
# Characters whose pools are NOT band pools (data/trainers/band_pools.asm, bank
# $39, nearly full): written instead as plain species lists to their own file and
# drawn by their own routine. Kanto entries only (the draw has no run groups).
OWN_POOL = {"CupLass": CUP_LASS_OUT}

CURVE_BEGIN = "<!-- BEGIN GENERATED: gym curve -->"
CURVE_END = "<!-- END GENERATED: gym curve -->"


class RosterError(Exception):
    pass


# --- names ---------------------------------------------------------------------

def load_species():
    names = []
    with open(POKEMON_CONSTANTS, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"\s*const\s+([A-Z0-9_]+)", line)
            if m:
                names.append(m.group(1))
    return set(names)


def species_display(const):
    return const.replace("_", " ").title()


def load_forms(species):
    """{(SPECIES, index): display name} from data/pokemon/forms/*.asm."""
    out = {}
    for fn in sorted(os.listdir(FORMS_DIR)):
        if not fn.endswith(".asm"):
            continue
        stem = fn[:-4]
        with open(os.path.join(FORMS_DIR, fn), encoding="utf-8") as f:
            m = re.search(r"form_record\s+([A-Z0-9_]+)\s*,\s*(\d+)", f.read())
        if not m:
            continue
        key = (m.group(1), int(m.group(2)))
        base = m.group(1).replace("_", "").lower()
        if stem in FORM_FILE_NAMES:
            name = FORM_FILE_NAMES[stem]
        elif stem[1:] == base and stem[0] in REGION_PREFIX:
            name = "{} {}".format(REGION_PREFIX[stem[0]], species_display(m.group(1)))
        else:
            name = stem.title()
        if key in out:
            raise RosterError("two form files claim {}: {} and {}".format(key, out[key], name))
        out[key] = name
    return out


class Names:
    def __init__(self):
        self.species = load_species()
        self.forms = load_forms(self.species)
        self.by_name = {}
        for sp in self.species:
            self.by_name[self._key(species_display(sp))] = (sp, None)
        for (sp, idx), name in self.forms.items():
            k = self._key(name)
            if k in self.by_name:
                raise RosterError("form name {!r} collides with a species".format(name))
            self.by_name[k] = (sp, idx)

    @staticmethod
    def _key(name):
        return re.sub(r"[^a-z0-9]", "", name.lower())

    def lookup(self, name):
        hit = self.by_name.get(self._key(name))
        if hit is None:
            raise RosterError("unknown species or form {!r}".format(name))
        return hit

    def display(self, species, form):
        if form is None:
            return species_display(species)
        if (species, form) not in self.forms:
            raise RosterError("no form record {} {}".format(species, form))
        return self.forms[(species, form)]


# --- doc model -----------------------------------------------------------------
#
# characters: list of dicts {section, prefix, header, prose, bands, round_aces}
# bands: {band: {kind: [(species, form, group), ...]}}
# round_aces: {round: [(species, form, group), ...]}, the `- Aces (round r):` lists

def band_rounds(band):
    """The gym rounds a band covers (GYM_BAND_ROUNDS = 2)."""
    return (2 * band - 1, 2 * band)


ENTRY_RE = re.compile(r"^(?P<name>.+?)(?:\s*\((?P<tag>johto|(?:time\s*)?warp)\))?$", re.I)


def parse_doc(text, names):
    chars, section, cur, band = [], None, None, None
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.rstrip()

        def fail(msg):
            raise RosterError("PARTY_ROSTER.md:{}: {}".format(lineno, msg))

        if line.startswith("## "):
            section, cur, band = line[3:].strip(), None, None
            continue
        if line.startswith("### "):
            if section not in GENERATED_SECTIONS:
                cur = None
                continue
            m = re.match(r"###\s+([A-Za-z][A-Za-z0-9]*)\b", line)
            if not m:
                fail("character header must start with an asm prefix: {!r}".format(line))
            if any(c["prefix"] == m.group(1) for c in chars):
                fail("character {} defined twice".format(m.group(1)))
            cur = {"section": section, "prefix": m.group(1), "bands": {}, "round_aces": {}}
            chars.append(cur)
            band = None
            continue
        if cur is None:
            continue
        m = re.match(r"\*\*Band\s+(\d+)\b", line)
        if m:
            band = int(m.group(1))
            if not 1 <= band <= NUM_BANDS:
                fail("band {} out of range 1-{}".format(band, NUM_BANDS))
            if band in cur["bands"]:
                fail("{} band {} defined twice".format(cur["prefix"], band))
            cur["bands"][band] = {}
            continue
        m = re.match(r"-\s+([A-Za-z-]+)(?:\s+\(round\s+(\d+)\))?:\s*(.*)$", line, re.I)
        if m:
            if band is None:
                fail("list outside a **Band n** block")
            bullet, rnd, body = m.group(1), m.group(2), m.group(3)
            if bullet not in KIND_OF_BULLET:
                fail("unknown list {!r} (expected {})".format(
                    bullet, ", ".join(b for b, _ in LISTS)))
            kind = KIND_OF_BULLET[bullet]
            if rnd is not None:
                rnd = int(rnd)
                if kind != "Ace":
                    fail("only Aces can be given per round, not {}".format(bullet))
                if cur["section"] not in ROUND_ACE_SECTIONS:
                    fail("per-round Aces are for gym leaders only")
                if rnd not in band_rounds(band):
                    fail("round {} is not in band {} (rounds {})".format(
                        rnd, band, "-".join(str(r) for r in band_rounds(band))))
                if rnd in cur["round_aces"]:
                    fail("{} lists Aces (round {}) twice".format(cur["prefix"], rnd))
            elif kind in cur["bands"][band]:
                fail("{} band {} lists {} twice".format(cur["prefix"], band, bullet))
            entries = []
            for item in [p.strip() for p in body.split(",") if p.strip()]:
                em = ENTRY_RE.match(item)
                try:
                    species, form = names.lookup(em.group("name"))
                except RosterError as e:
                    fail(str(e))
                tag = (em.group("tag") or "kanto").lower()
                group = "warp" if tag.endswith("warp") else tag
                entries.append((species, form, group))
            if not entries:
                fail("{} band {} {} is empty; delete the line instead".format(
                    cur["prefix"], band, bullet))
            if rnd is not None:
                cur["round_aces"][rnd] = entries
            else:
                cur["bands"][band][kind] = entries
    for c in chars:
        for b, lists in c["bands"].items():
            if "Fod" not in lists:
                raise RosterError("{} band {} has no Fodder list".format(c["prefix"], b))
    return chars


# --- asm emit --------------------------------------------------------------------

ASM_HEADER = """\
; GENERATED by tools/gen_party_roster.py from data/trainers/PARTY_ROSTER.md.
; DO NOT EDIT: change the doc and rerun the tool. `make audit` fails when this
; file and the doc disagree.
;
; Banded trainer pools (BALANCE_PHASE5_PLAN.md workstream F, 2026-09-29; moved
; onto the roster doc 2026-10-07). Per character, per band of GYM_BAND_ROUNDS
; rounds (gyms 1-2, 3-4, 5-6, 7-8):
;   Ace<n>  the last slot's pool. `band_ace` entries are used AS WRITTEN (never
;           evolved), so write the form you want at that band's levels. Listing
;           a species twice doubles its odds.
;   Fod<n>  every other slot. `band_mon` entries are evolved by level, so list
;           base forms.
;   Off<n>  ONE slot per team, and the fallback when a fodder slot finds every
;           on-type species already on the team (see PARTY_GEN_OFFTYPE_SLOT).
;           Also evolved by level.
;   AceR<r> optional, gym leaders: round r's ace pool, used INSTEAD of its
;           band's Ace<n> (the doc's `- Aces (round r):` line).
;
; Each pool has a Kanto run, then `band_johto`, then `band_warp`, then
; `band_warp_johto`, then `band_end`. A run only takes part when its species
; group is on. The Warp run's entries after `band_warp_johto` also need Johto
; on: forms of Johto species and Warp evolutions of Johto lines (Weavile,
; Mamoswine...). The tool sorts them there itself. A form entry
; without an index (e.g. `band_mon GEODUDE`) may still ROLL a form when Time
; Warp is on, exactly like any procedural mon.
;
; `band_same <new>, <earlier>` is an alias for an identical pool: no bytes.
;
; Every list but Fod is optional per band: a band without Ace has no ace slot
; (every slot is fodder), and one without Off has no off-type slot. See
; banded_round_spec in party_specs.asm.
;
; This file is INCLUDEd four times: by party_specs.asm with BAND_POOL_PASS 3
; (which pools exist), then by pools.asm with 0/1/2 (ids, table rows, lists),
; so each pool is written exactly once. Macros: band_pool_macros.asm.
"""


_NEEDS_JOHTO = None


def needs_johto(species, form):
    """True if a Time Warp entry also needs Johto on: a Johto-group species (any
    form: Paldean Wooper, Hisuian Qwilfish, Galarian Slowking, Ursaluna,
    Honchkrow...), Espeon/Umbreon, or a Warp-group species that evolves from a
    Johto-group one (Weavile, Mamoswine, Mismagius, Porygon-Z). These go in the
    run's band_warp_johto tail, which RogueBuildParty drops with Johto off."""
    global _NEEDS_JOHTO
    if _NEEDS_JOHTO is None:
        groups = load_rarity_groups()
        graph = load_evolution_graph()
        warp_of_johto = {to for frm, tos in graph.items() if groups.get(frm) == "johto"
                         for to in tos if groups.get(to) == "warp"}
        _NEEDS_JOHTO = (groups, warp_of_johto)
    groups, warp_of_johto = _NEEDS_JOHTO
    return (groups.get(species) == "johto" or (species, form) in JOHTO_FORMS
            or species in warp_of_johto)


def pool_lines(kind, entries):
    """The body lines of one pool, kanto/johto/warp runs in doc order, except
    that the Warp run's Johto-needing entries move to its band_warp_johto tail."""
    macro = "band_ace" if kind == "Ace" else "band_mon"

    def line(species, form):
        return ("\t{} {}".format(macro, species) if form is None
                else "\t{} {}, {}".format(macro, species, form))

    lines = []
    for group in GROUPS:
        if group == "johto":
            lines.append("\tband_johto")
        elif group == "warp":
            lines.append("\tband_warp")
        run = [(sp, form) for sp, form, g in entries if g == group]
        if group == "warp":
            tail = [e for e in run if needs_johto(*e)]
            lines.extend(line(*e) for e in run if not needs_johto(*e))
            lines.append("\tband_warp_johto")
            lines.extend(line(*e) for e in tail)
        else:
            lines.extend(line(*e) for e in run)
    lines.append("\tband_end")
    return lines


CUP_LASS_HEADER = """\
; GENERATED by tools/gen_party_roster.py from data/trainers/PARTY_ROSTER.md
; ("### CupLass"). DO NOT EDIT: change the doc and rerun the tool; `make audit`
; fails when this file and the doc disagree.
;
; The Cup Lass's pools (CUP_LASS_PLAN.md), one per band she appears in: a count,
; then that many species, drawn uniformly by RosterThemedDraw
; (custom_functions/cup_lass.asm, which INCLUDEs this file in its own section).
; Never evolved, so list the stage she fields. Listing a species twice doubles
; its odds. Not band pools: those live in bank $39, which has no room for these.
"""


def emit_own_pool(c):
    """A NO-band-pool character's file: CupLassPool<band>: db count, species..."""
    out = [CUP_LASS_HEADER]
    for band in sorted(c["bands"]):
        entries = [sp for sp, _, _ in c["bands"][band]["Fod"]]
        out.append("{}Pool{}:".format(c["prefix"], band))
        out.append("\tdb {}".format(len(entries)))
        for i in range(0, len(entries), 6):
            out.append("\tdb " + ", ".join(entries[i:i + 6]))
    out.append("")
    return "\n".join(out)


def lint_own_pool(chars):
    """Own-pool characters: Fodder only, untagged (Kanto) species only, and the
    bands their draw table names."""
    out = []
    for c in chars:
        if c["prefix"] not in OWN_POOL:
            continue
        for band, lists in sorted(c["bands"].items()):
            for kind in lists:
                if kind != "Fod":
                    out.append(("error", "{} band {}: only a Fodder list is drawn".format(c["prefix"], band)))
            for sp, form, g in lists.get("Fod", []):
                if form is not None or g != "kanto":
                    out.append(("error", "{} band {}: {} must be an untagged species (her draw "
                                "has no run groups)".format(c["prefix"], band, sp)))
        if sorted(c["bands"]) != [2, 3, 4]:
            out.append(("error", "{}: bands 2, 3 and 4 are drawn (CupLassBandPools)".format(c["prefix"])))
    return out


def emit_asm(chars):
    out = [ASM_HEADER]
    for c in chars:
        if c["prefix"] in OWN_POOL:
            continue
        out.append("; --- {} {}".format(c["prefix"], "-" * max(3, 72 - len(c["prefix"]))))
        seen = {}  # body tuple -> first pool name, this character only
        for band in sorted(c["bands"]):
            for _, kind in LISTS:
                entries = c["bands"][band].get(kind)
                if entries is None:
                    continue
                name = "{}_{}{}".format(c["prefix"], kind, band)
                body = tuple(pool_lines(kind, entries))
                if body in seen:
                    out.append("\tband_same {}, {}".format(name, seen[body]))
                    continue
                seen[body] = name
                out.append("\tband_pool {}".format(name))
                out.extend(body)
            for rnd in band_rounds(band):
                entries = c["round_aces"].get(rnd)
                if entries is None:
                    continue
                name = "{}_AceR{}".format(c["prefix"], rnd)
                body = tuple(pool_lines("Ace", entries))
                if body in seen:
                    out.append("\tband_same {}, {}".format(name, seen[body]))
                    continue
                seen[body] = name
                out.append("\tband_pool {}".format(name))
                out.extend(body)
        out.append("")
    return "\n".join(out)


# --- asm -> doc bootstrap ---------------------------------------------------------

def parse_asm(text):
    """{prefix: {band: {kind: [(species, form, group)]}}}, in file order."""
    pools, order, cur, group = {}, [], None, None
    for raw in text.splitlines():
        code = raw.split(";", 1)[0].strip()
        if not code:
            continue
        op, _, arg = code.partition(" ")
        args = [a.strip() for a in arg.split(",")] if arg else []
        if op in ("band_pool", "band_same"):
            m = re.match(r"([A-Za-z0-9]+)_(Ace|Fod|Off)(\d)$", args[0])
            if not m:
                raise RosterError("unexpected pool name {}".format(args[0]))
            prefix, kind, band = m.group(1), m.group(2), int(m.group(3))
            if prefix not in pools:
                pools[prefix] = {}
                order.append(prefix)
            slot = pools[prefix].setdefault(band, {})
            if op == "band_same":
                m2 = re.match(r"([A-Za-z0-9]+)_(Ace|Fod|Off)(\d)$", args[1])
                slot[kind] = list(pools[m2.group(1)][int(m2.group(3))][m2.group(2)])
                cur = None
            else:
                cur, group = slot.setdefault(kind, []), "kanto"
        elif op == "band_johto":
            group = "johto"
        elif op == "band_warp":
            group = "warp"
        elif op == "band_warp_johto":
            pass  # still the Warp run; the tail is a sort order, not a doc tag
        elif op == "band_end":
            cur = None
        elif op in ("band_ace", "band_mon"):
            form = int(args[1]) if len(args) > 1 else None
            cur.append((args[0], form, group))
        else:
            raise RosterError("unexpected asm line {!r}".format(raw))
    return [(p, pools[p]) for p in order]


def parse_prose(path):
    """{prefix: (header line, [prose lines])} from a LEADER_REVIEW.md-style file."""
    out, cur = {}, None
    with open(path, encoding="utf-8") as f:
        for raw in f.read().splitlines():
            if raw.startswith("### "):
                m = re.match(r"###\s+([A-Za-z][A-Za-z0-9]*)", raw)
                cur = m.group(1)
                out[cur] = (raw.rstrip(), [])
                continue
            if raw.startswith("## ") or raw.startswith("**"):
                cur = None
                continue
            if cur is not None:
                out[cur][1].append(raw.rstrip())
    return {k: (h, _trim(p)) for k, (h, p) in out.items()}


def _trim(lines):
    while lines and not lines[0]:
        lines = lines[1:]
    while lines and not lines[-1]:
        lines = lines[:-1]
    return lines


def entry_text(names, e):
    species, form, group = e
    text = names.display(species, form)
    return text if group == "kanto" else "{} ({})".format(text, group)


def emit_doc_characters(names, parsed, prose):
    out = []
    for prefix, bands in parsed:
        header, notes = prose.get(prefix, ("### " + prefix, []))
        out.append(header)
        out.append("")
        if notes:
            out.extend(notes)
            out.append("")
        for band in sorted(bands):
            out.append("**Band {}: rounds {}-{}**".format(band, 2 * band - 1, 2 * band))
            for _, kind in LISTS:
                if kind in bands[band]:
                    out.append("- {}: {}".format(BULLET_OF_KIND[kind], ", ".join(
                        entry_text(names, e) for e in bands[band][kind])))
            out.append("")
    return "\n".join(out)


# --- lint -------------------------------------------------------------------------

def load_rarity_groups():
    """{SPECIES: 'kanto'|'johto'|'warp'}: first group whose rarity lists hold it
    (RogueClassifySpecies; mirrors tools/balance/parse.py load_rarity/classify)."""
    lists, cur = {}, None
    with open(RARITY_ASM, encoding="utf-8") as f:
        for raw in f:
            code = raw.split(";", 1)[0].strip()
            m = re.match(r"^((?:Kanto|Johto|Warp)[A-Za-z]+?)(_Evos|_End)?:$", code)
            if m:
                cur = None if m.group(2) == "_End" else m.group(1)
                if cur:
                    lists.setdefault(cur, [])
                continue
            if cur and code.startswith("rarity_mon ") and "," not in code:
                # Species-only classification skips the explicit form pairs.
                lists[cur].append(code[len("rarity_mon "):].strip())
    out = {}
    for group in GROUPS:
        for label, species in sorted(lists.items()):
            if label.lower().startswith(group):
                for sp in species:
                    out.setdefault(sp, group)
    if sum(1 for g in out.values() if g == "kanto") != 151:
        raise RosterError("rarity.asm Kanto lists do not hold 151 species")
    return out


def load_evolution_targets():
    """Everything something else evolves INTO.

    A plain EVOLVE_* entry adds the species name: it keeps the evolving mon's
    form, so every form of that species counts as evolved. A FORM entry adds
    only (species, form index): Murkrow + Dusk Stone -> MURKROW form 1 makes
    Honchkrow an evolution, not plain Murkrow, and Hisuian Qwilfish -> QWILFISH
    form 2 makes Overqwil one, not Qwilfish or Hisuian Qwilfish. Keying form
    entries by species alone flagged those base forms as "not a base form"."""
    out = set()
    # Base lists AND the form blocks: Galarian Farfetch'd's list is now the only
    # thing that names Sirfetch'd (plain Farfetch'd's list is empty).
    files = [EVOS_ASM] + sorted(glob.glob(os.path.join(os.path.dirname(EVOS_ASM), "form_evos_moves", "*.asm")))
    lines = (line for path in files for line in open(path, encoding="utf-8", errors="replace"))
    for line in lines:
        m = re.match(r"^\s+db\s+EVOLVE_(?:LEVEL|TRADE),\s*[^,]+,\s*([A-Z_][A-Z0-9_]*)", line)
        if m:
            out.add(m.group(1))
            continue
        m = re.match(r"^\s+db\s+EVOLVE_ITEM,\s*[^,]+,\s*[^,]+,\s*([A-Z_][A-Z0-9_]*)", line)
        if m:
            out.add(m.group(1))
            continue
        # FORM entries: evo_level_form / evo_trade_form <form>, <level>, <target>
        # and evo_item_form <form>, <item>, <level>, <target>
        m = re.match(r"^\s+evo_(?:level|trade|item)_form\s+(\d+)\s*,\s*(?:[^,]+,\s*){1,2}([A-Z_][A-Z0-9_]*)", line)
        if m:
            out.add((m.group(2), int(m.group(1))))
    return out


STAT_LINE = re.compile(r"^\s*db\s+(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:;.*)?$")


def base_stat_total(species, form):
    """Sum of the first five-number `db` line of the species (or form) file."""
    if form is None:
        fn = None
        for stem in (species.replace("_", "").lower(), species.lower()):  # PORYGON_Z keeps its _
            if os.path.exists(os.path.join(STATS_DIR, stem + ".asm")):
                fn = os.path.join(STATS_DIR, stem + ".asm")
        if fn is None:
            raise RosterError("no base stats file for " + species)
    else:
        fn = None
        for name_fn in sorted(os.listdir(FORMS_DIR)):
            if not name_fn.endswith(".asm"):
                continue
            with open(os.path.join(FORMS_DIR, name_fn), encoding="utf-8") as f:
                m = re.search(r"form_record\s+([A-Z0-9_]+)\s*,\s*(\d+)", f.read())
            if m and (m.group(1), int(m.group(2))) == (species, form):
                fn = os.path.join(FORMS_DIR, name_fn)
        if fn is None:
            raise RosterError("no form file for {} {}".format(species, form))
    with open(fn, encoding="utf-8") as f:
        for line in f:
            m = STAT_LINE.match(line)
            if m:
                return sum(int(g) for g in m.groups())
    raise RosterError("no base stat line in " + os.path.relpath(fn, ROOT))


LIST_NAME = {"Ace": "Aces", "Fod": "Fodder", "Off": "Off-type"}


# The runs an entry's evolution may come from: a Kanto entry is in every run, so
# only a Kanto evolution is always there; a (johto) entry also has Johto's; a
# (warp) entry has Warp's, and Johto's only when Johto is on as well, which the
# lint does not assume.
EVOLUTION_GROUPS_FOR_RUN = {"kanto": ("kanto",), "johto": ("kanto", "johto"),
                            "warp": ("kanto", "warp")}


def lint_not_fully_evolved(where, entries, names, groups, graph):
    """A NO_EVOLVE character's entries must each be able to evolve in their own
    run: Onix (Steelix is Johto content) is fully evolved in a Kanto-only run, so
    it needs (johto). Form entries are not checked: a NO_EVOLVE pool is roster-
    drawn, so a pinned form is already an error (lint_signature_sets)."""
    out = []
    for sp, form, g in entries:
        if form is not None or sp in NO_EVOLVE_SINGLE_STAGE_OK:
            continue
        ok = EVOLUTION_GROUPS_FOR_RUN[g]
        if not any(groups.get(t) in ok for t in graph.get(sp, [])):
            out.append(("error", "{}: {} cannot evolve in the {} run, so it is fully "
                        "evolved there; this character never fields one{}".format(
                            where, names.display(sp, form), g,
                            " (tag it (johto) if only a Johto evolution exists)"
                            if g == "kanto" and graph.get(sp) else "")))
    return out


def final_route_level_max_by_round():
    """[max final-route-trainer level] per round index, at HARD (0%): min + range
    - 1 + the final route trainer's bonus, of each trainer_difficulty_settings
    block (data/balance/trainer_levels.asm). The Cup Lass fights at that step."""
    with open(TRAINER_LEVELS_ASM, encoding="utf-8") as f:
        text = f.read()
    body = text.split("trainer_difficulty_settings:", 1)[1].split("trainer_difficulty_settings_gym:", 1)[0]
    values = [int(v, 0) for v in re.findall(r"^\s*db\s+(0x[0-9A-Fa-f]+|\d+)", body, re.M)]
    return [values[i + 1] + values[i] - 1 + values[i + 6] for i in range(0, len(values) - 10, 11)]


def lint_under_evolved(who, band, where, entries, names):
    """The Cup Lass fields a mon only if another trainer's copy would have evolved
    at its level (RosterEvolvePoolMon). An entry whose trainer evolution level
    (gen_movesets.trainer_evolve_level: level evolutions at their level, stone and
    trade at max(35, level)) is above every level she fields in this band at HARD
    can never be fielded there: a wasted draw. Warning, not error: she redraws."""
    if who not in NO_EVOLVE_ROUNDS:
        return []
    sys.path.insert(0, os.path.join(ROOT, "tools", "pyboy_smoke"))
    from pathlib import Path
    from source_constants import parse_rgbds_constants
    import gen_movesets
    consts = parse_rgbds_constants(Path(RAM_CONSTANTS))
    first, last = (consts[c] for c in NO_EVOLVE_ROUNDS[who])
    rounds = [r for r in (2 * band - 2, 2 * band - 1) if first <= r <= last]
    if not rounds:
        return []
    top = max(final_route_level_max_by_round()[r] for r in rounds)
    out = []
    for sp, form, _ in entries:
        need = gen_movesets.trainer_evolve_level(sp)
        if need > top:
            out.append(("warning", "{}: {} would only count as under-evolved from L{}, but she "
                        "fields at most L{} in this band".format(where, names.display(sp, form), need, top)))
    return out


def lint(chars, names, groups=None, evo_targets=None, bst=None, graph=None):
    """[(severity, message)], severity 'error' or 'warning'. Errors fail the tool."""
    groups = load_rarity_groups() if groups is None else groups
    evo_targets = load_evolution_targets() if evo_targets is None else evo_targets
    graph = load_evolution_graph() if graph is None else graph
    bst = bst or base_stat_total
    out = []
    for c in chars:
        who = c["prefix"]
        for rnd in sorted(c["round_aces"]):
            entries = c["round_aces"][rnd]
            band = (rnd + 1) // 2
            if band not in c["bands"]:
                out.append(("error", "{} Aces (round {}): band {} has no block".format(
                    who, rnd, band)))
            if who not in JOHTO_GATED and not any(g == "kanto" for _, _, g in entries):
                out.append(("error", "{} Aces (round {}): no Kanto (untagged) ace, "
                            "so a Kanto-only run has none".format(who, rnd)))
            for sp, form, g in entries:
                shown = names.display(sp, form)
                if form is not None:
                    if not (g == "warp" or (g == "johto" and (sp, form) in JOHTO_FORMS)):
                        out.append(("error", "{} Aces (round {}): {} is a pinned form, so it "
                                    "must be tagged (warp)".format(who, rnd, shown)))
                    continue
                sg = groups.get(sp)
                if sg == "johto" and g == "kanto":
                    out.append(("error", "{} Aces (round {}): {} is a Johto-group species "
                                "and needs (johto) or (warp)".format(who, rnd, shown)))
                elif sg == "warp" and g != "warp":
                    out.append(("error", "{} Aces (round {}): {} is a Warp-group species "
                                "and needs (warp)".format(who, rnd, shown)))
        for band in sorted(c["bands"]):
            lists = c["bands"][band]
            # Every kind, not only gym leaders: an Ace pool with no eligible
            # entry does NOT drop the ace. PartyGenRollFromPool's .giveUp takes
            # the pool's first entry UNFILTERED, so a Kanto-only run would field
            # Johto/Warp content (rogue_build_party.asm, read 2026-10-07).
            if (who not in JOHTO_GATED
                    and "Ace" in lists
                    and not any(g == "kanto" for _, _, g in lists["Ace"])):
                out.append(("error", "{} band {} Aces: no Kanto (untagged) ace, "
                            "so a Kanto-only run has none".format(who, band)))
            for kind in ("Ace", "Fod", "Off"):
                entries = lists.get(kind)
                if not entries:
                    continue
                where = "{} band {} {}".format(who, band, LIST_NAME[kind])
                counts = {}
                for sp, form, g in entries:
                    counts[(sp, form)] = counts.get((sp, form), 0) + 1
                    shown = names.display(sp, form)
                    if form is not None:
                        ok = g == "warp" or (g == "johto" and (sp, form) in JOHTO_FORMS)
                        if not ok:
                            out.append(("error", "{}: {} is a pinned form, so it must be "
                                        "tagged (warp)".format(where, shown)))
                    else:
                        sg = groups.get(sp)
                        if sg == "johto" and g == "kanto":
                            out.append(("error", "{}: {} is a Johto-group species and "
                                        "needs (johto) or (warp)".format(where, shown)))
                        elif sg == "warp" and g != "warp":
                            out.append(("error", "{}: {} is a Warp-group species and "
                                        "needs (warp)".format(where, shown)))
                    # Gamblers list evolved mons on purpose: a themed, fully
                    # evolved team, each with its own forced set.
                    evolved = sp in evo_targets or (sp, form or 0) in evo_targets
                    if (kind in ("Fod", "Off") and evolved
                            and c["section"] != "Gamblers"
                            and who not in NO_EVOLVE):
                        out.append(("warning", "{}: {} is not a base form".format(where, shown)))
                    if kind == "Ace" and band in WEAK_ACE_BST and c["section"] == "Gym leaders":
                        total = bst(sp, form)
                        if total < WEAK_ACE_BST[band]:
                            out.append(("warning", "{}: {} BST {} is under {} (weak here?)".format(
                                where, shown, total, WEAK_ACE_BST[band])))
                if who in NO_EVOLVE:
                    out.extend(lint_not_fully_evolved(where, entries, names, groups, graph))
                    out.extend(lint_under_evolved(who, band, where, entries, names))
                for (sp, form), n in sorted(counts.items(), key=lambda kv: str(kv[0])):
                    if n > 2:
                        out.append(("warning", "{}: {} is listed {} times".format(
                            where, names.display(sp, form), n)))
    return out


# --- character sets (party roster Phase 6, generalized in Phase 7) ----------------
#
# Any character block may carry a curated-moveset table:
#
#   #### Sets: TIER_GAMBLER | TIER_HARD
#   | Species | Move, Move, Move, Move | Notes |
#
# The heading names the tier bits the records carry (constants/party_spec_constants.asm).
# tools/gen_movesets.py reads every table through load_signature_sets() and writes each
# row into data/trainers/movesets.asm, tagged `; roster <Prefix>`; --check here fails
# when the two disagree, so `make audit` catches a doc edit that was never regenerated
# (tools/catalog_audit.py, also in the audit, checks the whole file against the catalog).
#
# A set reaches a battle only through a mix row whose set_tier_mask shares a bit with
# its tiers. A character's OWN bit (TIER_GAMBLER, TIER_CUP_LASS) is
# asked for only by that character's mix; a corpus grade (TIER_HARD...) also puts the
# set in the shared pool every row with that grade draws from.

MOVE_CONSTANTS = os.path.join(ROOT, "constants", "move_constants.asm")
SPEC_CONSTANTS = os.path.join(ROOT, "constants", "party_spec_constants.asm")
MOVESETS_ASM = os.path.join(ROOT, "data", "trainers", "movesets.asm")
MOVE_DISPLAY = {"PSYCHIC_M": "Psychic"}
# Characters whose species come from the ROSTER path (GetRandRosterLoop), which
# rolls its own forms after the draw, so a pinned form in their pool is lost.
ROSTER_DRAWN = {"Gambler", "CupLass"}
# Sections whose characters carry ONLY a Sets table: no pools, so parse_doc skips
# them and the coverage lint has nothing to check against. "Legendary bosses" is
# Endless's Uber ace (PartyGenLegendaryBossAce), which takes
# TIER_LEGENDARY_BOSS sets directly. Challenge 11 uses the normal slot source.
SETS_ONLY_SECTIONS = ("Legendary bosses",)


def load_moves():
    with open(MOVE_CONSTANTS, encoding="utf-8") as f:
        return {m.group(1) for m in re.finditer(r"^\s*const\s+([A-Z0-9_]+)", f.read(), re.M)}


def load_tier_names():
    with open(SPEC_CONSTANTS, encoding="utf-8") as f:
        return set(re.findall(r"^DEF\s+(TIER_[A-Z0-9_]+)\s+EQU", f.read(), re.M))


def move_const(name, moves):
    key = re.sub(r"[ -]+", "_", name.strip().upper())
    key = {v.upper(): k for k, v in MOVE_DISPLAY.items()}.get(key, key)
    if key not in moves:
        raise RosterError("unknown move {!r}".format(name))
    return key


def parse_signature_sets(text, names, moves=None, tier_names=None):
    """[{prefix, label, tiers, sets: [(SPECIES, (m1, m2, m3, m4))]}] in doc order.
    label is the header's display name ("### Gambler (Gambler's Paradise)")."""
    moves = load_moves() if moves is None else moves
    tier_names = load_tier_names() if tier_names is None else tier_names
    out, section, char, table = [], None, None, None
    sets_only = set()
    for lineno, raw in enumerate(text.splitlines(), 1):
        line = raw.strip()

        def fail(msg):
            raise RosterError("PARTY_ROSTER.md:{}: {}".format(lineno, msg))

        if line.startswith("## "):
            section, char, table = line[3:].strip(), None, None
        elif line.startswith("### "):
            table = None
            m = re.match(r"###\s+([A-Za-z][A-Za-z0-9]*)\b\s*(?:\(([^)]*)\))?", line)
            char = (m.group(1), m.group(2) or m.group(1)) if (
                m and section in GENERATED_SECTIONS + SETS_ONLY_SECTIONS) else None
            if char is not None and section in SETS_ONLY_SECTIONS:
                sets_only.add(char[0])
        elif line.startswith("#### "):
            table = None
            m = re.match(r"####\s+Sets\b\s*:?\s*(.*)$", line, re.I)
            if m:
                if char is None:
                    fail("a Sets table must sit inside a ### character block")
                tiers = [t.strip() for t in m.group(1).split("|") if t.strip()]
                if not tiers:
                    fail("name the set tiers in the heading, e.g. "
                         "'#### Sets: TIER_GAMBLER | TIER_HARD'")
                for t in tiers:
                    if t not in tier_names:
                        fail("unknown tier {!r}".format(t))
                table = {"prefix": char[0], "label": char[1], "tiers": tiers, "sets": [],
                         "sets_only": char[0] in sets_only}
                out.append(table)
        elif table is not None and line.startswith("|"):
            cells = [c.strip() for c in line.strip("|").split("|")]
            if cells[0] == "Species" or not cells[0].strip("-: "):
                continue
            try:
                if len(cells) < 2:
                    raise RosterError("a set row needs | Species | Moves |")
                species, form = names.lookup(cells[0])
                if form is not None:
                    raise RosterError("{} is a form; curated sets are keyed on the species "
                                      "only".format(cells[0]))
                mv = tuple(move_const(m, moves) for m in cells[1].split(",") if m.strip())
                if len(mv) != 4:
                    raise RosterError("{} lists {} moves, not 4".format(cells[0], len(mv)))
            except RosterError as e:
                fail(str(e))
            table["sets"].append((species, mv))
    return out


def own_pool_species(prefix="CupLass"):
    """Every species in an own-pool character's bands (gen_movesets.py tags their
    sets for her)."""
    names = Names()
    chars = {c["prefix"]: c for c in parse_doc(read(DOC), names)}
    return sorted({sp for lists in chars[prefix]["bands"].values() for sp, _, _ in lists.get("Fod", [])})


def load_signature_sets():
    """The doc's character Sets tables, for tools/gen_movesets.py."""
    return parse_signature_sets(read(DOC), Names())


def load_gambler_sets():
    """[(SPECIES, moves)] of the Gambler's table (tests)."""
    return [x for t in load_signature_sets() if t["prefix"] == "Gambler" for x in t["sets"]]


def load_evolution_graph():
    """{SPECIES: [every species it evolves into, by any method]}, from
    EvosMovesPointerTable's order (internal species id order)."""
    sys.path.insert(0, os.path.join(ROOT, "tools", "pyboy_smoke"))
    from pathlib import Path
    from source_constants import parse_rgbds_constants
    ids = parse_rgbds_constants(Path(POKEMON_CONSTANTS))
    by_id = {}
    for name in load_species():
        if name in ids and 0 < ids[name] < 256:
            by_id.setdefault(ids[name], name)
    with open(EVOS_ASM, encoding="utf-8", errors="replace") as f:
        text = f.read()
    table = re.search(r"EvosMovesPointerTable:\n(.*?)assert_table_length", text, re.S)
    labels = re.findall(r"dw\s+(\w+)", table.group(1))
    species_of = {lab: by_id.get(i + 1) for i, lab in enumerate(labels)}
    graph = {}
    for lab, body in re.findall(r"^(\w+EvosMoves):\n(.*?)^\tdb 0", text, re.S | re.M):
        for m in re.finditer(r"db\s+EVOLVE_(?:LEVEL|ITEM|TRADE),([^;\n]*)", body):
            graph.setdefault(species_of.get(lab), []).append(m.group(1).split(",")[-1].strip())
    return graph


def fieldable_species(char, graph):
    """Every species a character can field: Aces as written, Fodder and Off-type
    entries plus everything they evolve into (as written for NO_EVOLVE)."""
    out = set()
    for lists in char["bands"].values():
        for kind, entries in lists.items():
            for sp, _, _ in entries:
                todo = [sp]
                while todo:
                    s = todo.pop()
                    if s not in out:
                        out.add(s)
                        if kind != "Ace" and char["prefix"] not in NO_EVOLVE:
                            todo.extend(graph.get(s, []))
    for entries in char.get("round_aces", {}).values():
        out.update(sp for sp, _, _ in entries)
    return out


def lint_signature_sets(chars, tables, names, graph=None):
    """A character with a Sets table needs a row for every species it can field."""
    out = []
    if not tables:
        return out
    graph = load_evolution_graph() if graph is None else graph
    by_prefix = {c["prefix"]: c for c in chars}
    for t in tables:
        who = t["prefix"]
        char = by_prefix.get(who)
        if t.get("sets_only"):
            continue  # no pools to cover: the species come from elsewhere
        if char is None:
            out.append(("error", "{}: a Sets table but no pools".format(who)))
            continue
        if who in ROSTER_DRAWN:
            for lists in char["bands"].values():
                for sp, form, _ in lists.get("Fod", []):
                    if form is not None:
                        out.append(("error", "{} Fodder: {} is a pinned form; the roster "
                                    "rolls its own forms and a set cannot name one".format(
                                        who, names.display(sp, form))))
        reachable = fieldable_species(char, graph)
        have = {sp for sp, _ in t["sets"]}
        for sp in sorted(reachable - have):
            out.append(("error", "{}: {} can be fielded (pool entry or its evolution) but has "
                        "no row in the Sets table, so it would fall back to its mix's "
                        "fallback source".format(who, species_display(sp))))
        for sp in sorted(have - reachable):
            out.append(("warning", "{}: {} has a set but the pools can never field it".format(
                who, species_display(sp))))
    return out


def tier_expr(tiers):
    return " | ".join(tiers)


def doc_set_records(tables):
    """Sorted [(prefix, SPECIES, moves, tier expression)] the doc implies."""
    return sorted((t["prefix"], sp, tuple(mv), tier_expr(t["tiers"]))
                  for t in tables for sp, mv in t["sets"])


def movesets_roster_records(path=MOVESETS_ASM):
    """Sorted [(prefix, SPECIES, moves, tier expression)] of movesets.asm's
    `; roster <Prefix>` records."""
    out, cur = [], None
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^Moveset_(\w+)::", line)
            if m:
                cur = m.group(1)
                continue
            m = re.match(r"^\s*db\s+(\w+),\s*(\w+),\s*(\w+),\s*(\w+),\s*([^,]+),"
                         r"[^;]*;\s*roster\s+(\w+)", line)
            if m and cur:
                out.append((m.group(6), cur, tuple(m.groups()[:4]), m.group(5).strip()))
    return sorted(out)


# --- generated curve block ----------------------------------------------------------

def load_curve(text=None):
    """{round: (mons, base, step)} from GYM_R<n>_MONS/BASE/STEP literals."""
    if text is None:
        text = read(BALANCE_ASM)
    vals = {}
    for m in re.finditer(r"^DEF\s+GYM_R(\d+)_(MONS|BASE|STEP)\s+EQU\s+(.*?)\s*(?:;.*)?$",
                         text, re.M):
        if not re.match(r"^\d+$", m.group(3)):
            raise RosterError("GYM_R{}_{} is {!r}, not a literal; teach "
                              "gen_party_roster.py before using an expression".format(
                                  m.group(1), m.group(2), m.group(3)))
        vals[(int(m.group(1)), m.group(2))] = int(m.group(3))
    rounds = {}
    for r in range(1, 2 * NUM_BANDS + 1):
        try:
            rounds[r] = tuple(vals[(r, k)] for k in ("MONS", "BASE", "STEP"))
        except KeyError:
            raise RosterError("GYM_R{}_MONS/BASE/STEP missing from "
                              "balance_constants.asm".format(r))
    return rounds


def curve_block(rounds):
    def span(vals):
        return "{}-{}".format(min(vals), max(vals))
    rows = [CURVE_BEGIN,
            "<!-- Rewritten by tools/gen_party_roster.py from GYM_R<n>_MONS/BASE/STEP in "
            "constants/balance_constants.asm. Do not edit by hand. -->",
            "",
            "| Band | Rounds | Team size | Slot 0 L | Ace L |",
            "|---|---|---|---|---|"]
    for band in range(1, NUM_BANDS + 1):
        rs = [2 * band - 1, 2 * band]
        mons = [rounds[r][0] for r in rs]
        base = [rounds[r][1] for r in rs]
        ace = [rounds[r][1] + (rounds[r][0] - 1) * rounds[r][2] for r in rs]
        rows.append("| {} | {}-{} | {} | {} | {} |".format(
            band, rs[0], rs[1], span(mons), span(base), span(ace)))
    rows += ["", CURVE_END]
    return "\n".join(rows)


def splice_curve(doc_text, block):
    """doc_text with the text between (and including) the markers replaced."""
    b, e = doc_text.find(CURVE_BEGIN), doc_text.find(CURVE_END)
    if b < 0 or e < b:
        raise RosterError("PARTY_ROSTER.md has no '{}' ... '{}' block".format(
            CURVE_BEGIN, CURVE_END))
    return doc_text[:b] + block + doc_text[e + len(CURVE_END):]


# --- main ----------------------------------------------------------------------

def read(path):
    with open(path, encoding="utf-8", newline="") as f:
        return f.read()


def write(path, text):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    ap.add_argument("--check", action="store_true",
                    help="exit 1 if band_pools.asm differs from what the doc generates")
    ap.add_argument("--warnings", action="store_true",
                    help="with --check: list every lint warning instead of a count")
    ap.add_argument("--from-asm", metavar="ASM",
                    help="bootstrap: print the doc's character blocks for this asm")
    ap.add_argument("--prose", metavar="MD",
                    help="with --from-asm: carry headers/notes over from this file")
    args = ap.parse_args()
    try:
        names = Names()
        if args.from_asm:
            prose = parse_prose(args.prose) if args.prose else {}
            sys.stdout.write(emit_doc_characters(names, parse_asm(read(args.from_asm)), prose))
            return 0
        doc_text = read(DOC)
        chars = parse_doc(doc_text, names)
        asm = emit_asm(chars)
        findings = lint(chars, names) + lint_own_pool(chars)
        own = {OWN_POOL[c["prefix"]]: emit_own_pool(c) for c in chars if c["prefix"] in OWN_POOL}
        set_tables = parse_signature_sets(doc_text, names)
        findings += lint_signature_sets(chars, set_tables, names)
        sets_stale = movesets_roster_records() != doc_set_records(set_tables)
        new_doc = splice_curve(doc_text, curve_block(load_curve()))
    except RosterError as e:
        print("gen_party_roster: " + str(e), file=sys.stderr)
        return 1
    warnings = [m for sev, m in findings if sev == "warning"]
    # The designer-facing warnings run to ~200 lines on today's doc, so the audit
    # (--check) prints a count unless --warnings asks for the list.
    if not args.check or args.warnings:
        for sev, msg in findings:
            print("gen_party_roster: {}: {}".format(sev, msg), file=sys.stderr)
    elif warnings:
        print("gen_party_roster: {} lint warning(s); run without --check (or with "
              "--warnings) to list them".format(len(warnings)), file=sys.stderr)
    for sev, msg in findings:
        if sev == "error" and args.check and not args.warnings:
            print("gen_party_roster: error: " + msg, file=sys.stderr)
    errors = sum(1 for sev, _ in findings if sev == "error")
    if errors:
        print("gen_party_roster: {} lint error(s); nothing written".format(errors),
              file=sys.stderr)
        return 1
    if args.check:
        bad = False
        current = read(OUT) if os.path.exists(OUT) else ""
        if current != asm:
            sys.stdout.writelines(difflib.unified_diff(
                current.splitlines(True), asm.splitlines(True),
                "band_pools.asm (committed)", "band_pools.asm (from PARTY_ROSTER.md)", n=1))
            print("gen_party_roster: band_pools.asm is stale; run "
                  "`python3 tools/gen_party_roster.py`", file=sys.stderr)
            bad = True
        for path, text in own.items():
            if (read(path) if os.path.exists(path) else "") != text:
                print("gen_party_roster: {} is stale; run `python3 tools/gen_party_roster.py`".format(
                    os.path.relpath(path, ROOT)), file=sys.stderr)
                bad = True
        if new_doc != doc_text:
            sys.stdout.writelines(difflib.unified_diff(
                doc_text.splitlines(True), new_doc.splitlines(True),
                "PARTY_ROSTER.md (committed)", "PARTY_ROSTER.md (regenerated)", n=1))
            print("gen_party_roster: the generated curve block in PARTY_ROSTER.md is stale; "
                  "rerun `python3 tools/gen_party_roster.py`", file=sys.stderr)
            bad = True
        if sets_stale:
            print("gen_party_roster: data/trainers/movesets.asm's `; roster` records differ "
                  "from the doc's Sets tables; run `python3 tools/gen_movesets.py`",
                  file=sys.stderr)
            bad = True
        if bad:
            return 1
        print("gen_party_roster: band_pools.asm, the curve block and the Sets tables "
              "match PARTY_ROSTER.md")
        return 0
    if sets_stale:
        print("gen_party_roster: note: a Sets table changed; also run "
              "`python3 tools/gen_movesets.py`", file=sys.stderr)
    write(OUT, asm)
    for path, text in own.items():
        write(path, text)
    if new_doc != doc_text:
        write(DOC, new_doc)
    print("gen_party_roster: wrote " + os.path.relpath(OUT, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
