"""Reads the balance inputs straight from the assembly source.

Nothing here is a guess or a copy: every number the model uses comes from the
same file the ROM is built from, so a knob edited in the .asm is picked up on
the next model run with no second place to update. Anything that cannot be
parsed raises, rather than silently falling back to a default.

Stdlib only; runs under Windows python and WSL python3 alike.
"""

from __future__ import annotations

import json
import re
import sys
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "pyboy_smoke"))
from source_constants import parse_rgbds_constants  # noqa: E402

NUM_RARITY_TIERS = 5          # pokeball, greatball, ultraball, masterball, uber
TIER_UBER = 4
GROUPS = ("KANTO", "JOHTO", "WARP")

_NUM = r"(?:0x[0-9A-Fa-f]+|\$[0-9A-Fa-f]+|%[01]+|\d+)"


def _int(tok: str) -> int:
    tok = tok.strip()
    if tok.startswith("$"):
        return int(tok[1:], 16)
    if tok.startswith("%"):
        return int(tok[1:], 2)
    return int(tok, 0) if tok.lower().startswith("0x") else int(tok)


def _code(line: str) -> str:
    return line.split(";", 1)[0].strip()


def _lines(rel: str) -> list[str]:
    return (ROOT / rel).read_text(encoding="utf-8").splitlines()


# --- knobs -------------------------------------------------------------------

# What-if round shape, e.g. {"ROUTE_BATTLES": 4, "GYM_TRAINER_BATTLES": 3}.
# Replaces those DEFs' values before parsing, so every constant derived from
# them (ROUND_BATTLES, the steps, the battlecounts, the balance knobs built on
# them) follows. Empty = the source as written.
ROUND_OVERRIDES: dict[str, int] = {}


def load_round_constants() -> dict[str, int]:
    """constants/round_constants.asm: the round shape on wBattleCount."""
    path = ROOT / "constants" / "round_constants.asm"
    if not ROUND_OVERRIDES:
        return parse_rgbds_constants(path)
    import tempfile
    text = path.read_text(encoding="utf-8")
    for name, value in ROUND_OVERRIDES.items():
        text, n = re.subn(rf"^(DEF {name}\s+EQU\s+)\S+", rf"\g<1>{value}", text, flags=re.M)
        if n != 1:
            raise ValueError(f"round override: DEF {name} not found in {path.name}")
    with tempfile.TemporaryDirectory() as tmp:
        tmp_path = Path(tmp) / path.name
        tmp_path.write_text(text, encoding="utf-8")
        return parse_rgbds_constants(tmp_path)


def load_knobs() -> dict[str, int]:
    """Every integer DEF in constants/balance_constants.asm, plus the round
    shape (round_constants.asm), which its DEFs are allowed to reference."""
    rounds = load_round_constants()
    return {**rounds, **parse_rgbds_constants(ROOT / "constants" / "balance_constants.asm", rounds)}


def _db_after_label(rel: str, label: str) -> list[int]:
    """Numeric `db` bytes from `label:` to the next label (comments ignored)."""
    out: list[int] = []
    inside = False
    for raw in _lines(rel):
        code = _code(raw)
        if not inside:
            if re.match(rf"^{re.escape(label)}::?$", code):
                inside = True
            continue
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*::?$", code):
            break
        if code.startswith("db "):
            for tok in code[3:].split(","):
                if not re.fullmatch(_NUM, tok.strip()):
                    raise ValueError(f"{rel}: non-numeric db byte {tok!r} under {label}")
                out.append(_int(tok))
    if not inside:
        raise ValueError(f"{rel}: label {label} not found")
    return out


# --- trainer level tables ----------------------------------------------------

@dataclass(frozen=True)
class LevelBlock:
    level_range: int
    min_level: int
    counts: tuple[int, int, int, int]        # pokeball, greatball, ultraball, masterball
    final_bonus: int
    final_counts: tuple[int, int, int, int]


def _blocks(label: str) -> list[LevelBlock]:
    raw = _db_after_label("data/balance/trainer_levels.asm", label)
    if len(raw) % 11:
        raise ValueError(f"{label}: {len(raw)} bytes is not a whole number of 11-byte blocks")
    return [LevelBlock(raw[i], raw[i + 1], tuple(raw[i + 2:i + 6]), raw[i + 6], tuple(raw[i + 7:i + 11]))
            for i in range(0, len(raw), 11)]


@dataclass
class Tables:
    route: list[LevelBlock]
    gym: list[LevelBlock]
    wild: list[int]
    wild_boss: list[int]
    wild_boss_master_widths: list[int]


def _db_in_macro(rel: str, name: str) -> list[int]:
    """Numeric `db` bytes between `MACRO name` and its ENDM."""
    out: list[int] = []
    inside = False
    for raw in _lines(rel):
        code = _code(raw)
        if not inside:
            inside = code == f"MACRO {name}"
            continue
        if code == "ENDM":
            return out
        if code.startswith("db "):
            out += [_int(tok) for tok in code[3:].split(",")]
    raise ValueError(f"{rel}: MACRO {name} not found or unterminated")


def _wild_levels() -> list[int]:
    """The wild_area_levels macro, after checking both tables still emit it
    (a typed-out copy at either label would drift from the model unseen)."""
    for rel, label in (("data/balance/wild_levels.asm", "PCWildLevelTable"),
                       ("custom_functions/procedural_facility_gen.asm", "PFacFakeWildLevelTable")):
        lines = [_code(l) for l in _lines(rel)]
        at = lines.index(f"{label}:")
        if not lines[at + 1].startswith("wild_area_levels"):
            raise ValueError(f"{rel}: {label} no longer emits wild_area_levels")
    return _db_in_macro("constants/balance_constants.asm", "wild_area_levels")


def reward_class_rows() -> list[tuple[int, int]]:
    """reward_class_width_rows (balance_constants.asm): (pokeball, great) widths per
    round 0-8; ultra is the rest. Read by RewardLadderRow (random_pokemon_selection.asm)."""
    rows, inside = [], False
    for line in _lines("constants/balance_constants.asm"):
        code = _code(line)
        if code == "MACRO reward_class_width_rows":
            inside = True
        elif inside and code == "ENDM":
            return rows
        elif inside and code.startswith("reward_class_widths "):
            poke, great = (_int(t) for t in code.split(None, 1)[1].split(","))
            rows.append((poke, great))
    raise ValueError("MACRO reward_class_width_rows not found or unterminated")


def load_tables() -> Tables:
    return Tables(
        route=_blocks("trainer_difficulty_settings"),
        gym=_blocks("trainer_difficulty_settings_gym"),
        wild=_wild_levels(),
        wild_boss=_db_after_label("data/balance/wild_boss_levels.asm", "PCBossLevelTable"),
        wild_boss_master_widths=_db_after_label("data/balance/wild_boss_levels.asm", "PCBossMasterWidths"),
    )


# --- species -----------------------------------------------------------------

EVOLVE_LEVEL, EVOLVE_ITEM, EVOLVE_TRADE = 1, 2, 3


@dataclass
class Species:
    name: str
    internal_id: int
    base_exp: int
    growth: str
    # (method, min level, target species name); item evolutions keep their
    # min-level byte (1), exactly as EvolveMonByLevel reads it.
    evos: list[tuple[int, int, str]] = field(default_factory=list)
    base_species: str = ""
    form: int = 0
    display_name: str = ""
    form_group: str | None = None
    # The stone (item constant name) of each ITEM entry in `evos`, else "".
    evo_items: list[str] = field(default_factory=list)

    def __post_init__(self):
        if not self.base_species:
            self.base_species = self.name.split("#", 1)[0]
        if not self.display_name:
            self.display_name = self.name


def species_key(base: str, form: int = 0) -> str:
    """Stable string identity; ordinary species retain their existing names."""
    return f"{base}#{form}" if form else base


def load_eevee_branches() -> list[str]:
    """RogueRollEeveeBranch's exact source outcomes, including target forms."""
    branches = []
    inside = False
    for raw in _lines("custom_functions/func_forms.asm"):
        code = _code(raw)
        if code == "EeveeBranches:":
            inside = True
        elif code == "EeveeBranchesEnd:":
            break
        elif inside and code.startswith("db "):
            branches.append(_entry_identity([part.strip() for part in code[3:].split(",")]))
    if len(branches) != 8:
        raise ValueError(f"EeveeBranches: expected 8 masked-random outcomes, got {len(branches)}")
    return branches


def _entry_identity(args: list[str]) -> str:
    """A pool/rarity row's explicit form, stripping only pool control bits."""
    form = 0
    if len(args) > 1:
        spec = args[1].strip()
        if spec not in {"POOL_FORM_ROLL", "POOL_FORM_ROLL_KEEP", "POOL_FORM_BASE"}:
            parts = [p.strip().strip("()") for p in spec.split("|")]
            values = [_int(p) for p in parts if p != "POOL_FORM_KEEP"]
            if len(values) != 1:
                raise ValueError(f"unparsed pool form: {spec!r}")
            form = values[0] & 3
    return species_key(args[0], form)


_EVO_ITEMS: dict[str, list[str]] = {}  # label -> stone name per entry, "" if none


def _evolution_lists(lines: list[str]) -> dict[str, list[tuple[int, int, str]]]:
    """Parse only the evolution prefix; an explicit zero is finality."""
    out: dict[str, list[tuple[int, int, str]]] = {}
    current = None
    for raw in lines:
        code = _code(raw)
        match = re.match(r"^(\w+(?:Form)?EvosMoves):$", code)
        if match:
            current = match.group(1)
            out[current] = []
            _EVO_ITEMS[current] = []
            continue
        if current is None or not code:
            continue
        if code == "db 0":
            current = None
            continue
        form = 0
        if code.startswith("evo_"):
            op, args = code.split(None, 1)
            method = {"evo_level_form": "EVOLVE_LEVEL", "evo_item_form": "EVOLVE_ITEM",
                      "evo_trade_form": "EVOLVE_TRADE"}.get(op)
            if method is None:
                raise ValueError(f"unknown evolution macro: {code!r}")
            parts = [p.strip() for p in args.split(",")]
            form = _int(parts.pop(0))
            parts.insert(0, method)
        elif code.startswith("db "):
            parts = [p.strip() for p in code[3:].split(",")]
        else:
            raise ValueError(f"unparsed evolution line under {current}: {code!r}")
        method = {"EVOLVE_LEVEL": EVOLVE_LEVEL, "EVOLVE_ITEM": EVOLVE_ITEM,
                  "EVOLVE_TRADE": EVOLVE_TRADE}.get(parts[0])
        if method is None:
            raise ValueError(f"unparsed evolution line under {current}: {code!r}")
        level = _int(parts[2] if method == EVOLVE_ITEM else parts[1])
        out[current].append((method, level, species_key(parts[-1], form)))
        _EVO_ITEMS[current].append(parts[1] if method == EVOLVE_ITEM else "")
    return out


def _base_stats() -> dict[str, tuple[int, str]]:
    out: dict[str, tuple[int, str]] = {}
    for path in sorted((ROOT / "data" / "pokemon" / "base_stats").glob("*.asm")):
        text = path.read_text(encoding="utf-8")
        dex = re.search(r"db\s+DEX_([A-Z0-9_]+)", text)
        exp = re.search(r"db\s+(\d+)\s*;\s*base exp", text)
        growth = re.search(r"db\s+(GROWTH_[A-Z_]+)", text)
        if not (dex and exp and growth):
            raise ValueError(f"{path.name}: missing dex id, base exp or growth rate")
        out[dex.group(1)] = (int(exp.group(1)), growth.group(1))
    return out


def load_species() -> dict[str, Species]:
    ids = parse_rgbds_constants(ROOT / "constants" / "pokemon_constants.asm")
    # First name per id wins: later DEF aliases (RESTLESS_SOUL EQU MAROWAK,
    # STARTER1 EQU CHARMANDER) must not shadow the species' own const.
    by_id: dict[int, str] = {}
    for k, v in ids.items():
        if k != "NO_MON":
            by_id.setdefault(v, k)
    stats = _base_stats()

    # EvosMovesPointerTable is positional: entry k is internal id k + 1.
    lines = _lines("data/pokemon/evos_moves.asm")
    pointers: list[str] = []
    in_table = False
    for raw in lines:
        code = _code(raw)
        if code.startswith("EvosMovesPointerTable"):
            in_table = True
            continue
        if in_table:
            m = re.match(r"^dw\s+([A-Za-z0-9_]+)$", code)
            if m:
                pointers.append(m.group(1))
            elif code and not code.startswith(("table_width", "assert_table_length")):
                break

    evos_by_label = _evolution_lists(lines)

    out: dict[str, Species] = {}
    for k, label in enumerate(pointers):
        iid = k + 1
        name = by_id.get(iid)
        if name is None or name not in stats:
            continue                     # MissingNo slots
        exp, growth = stats[name]
        out[name] = Species(name, iid, exp, growth, list(evos_by_label.get(label, [])),
                            base_species=name, display_name=name,
                            evo_items=list(_EVO_ITEMS.get(label, [])))

    # Only assembled records and the authoritative pointer table participate.
    form_table = _lines("data/pokemon/form_evos_moves.asm")
    form_lists = {}
    for raw in form_table:
        inc = re.match(r'INCLUDE "([^"]+)"', _code(raw))
        if inc:
            form_lists.update(_evolution_lists(_lines(inc.group(1))))
    pointers = {}
    pending = None
    for raw in form_table:
        code = _code(raw)
        pair = re.fullmatch(r"db (\w+),\s*(\d+)", code)
        if pair:
            pending = species_key(pair.group(1), int(pair.group(2)))
        elif pending and code.startswith("dw "):
            pointers[pending] = code[3:].strip()
            pending = None
    johto_pairs = set()
    inside = False
    for raw in _lines("data/pokemon/forms.asm"):
        code = _code(raw)
        if code == "FormJohtoPairs::":
            inside = True
        elif code == "FormJohtoPairsEnd::":
            inside = False
        elif inside and code.startswith("db "):
            johto_pairs.add(_entry_identity([p.strip() for p in code[3:].split(",")]))
    for raw in _lines("data/pokemon/forms.asm"):
        inc = re.match(r'INCLUDE "([^"]+)"', _code(raw))
        if not inc:
            continue
        text = "\n".join(_lines(inc.group(1)))
        pair = re.search(r"form_record\s+(\w+),\s*(\d+)", text)
        exp = re.search(r"db\s+(\d+)\s*;\s*base exp", text)
        growth = re.search(r"db\s+(GROWTH_[A-Z_]+)", text)
        if not (pair and exp and growth):
            raise ValueError(f"{inc.group(1)}: incomplete form record")
        base, form = pair.group(1), int(pair.group(2))
        key = species_key(base, form)
        if key not in pointers or pointers[key] not in form_lists:
            raise ValueError(f"{key}: missing authoritative form evolution list")
        display = re.search(r'dname\s+"([^"]+)"', text)
        out[key] = Species(key, out[base].internal_id, int(exp.group(1)), growth.group(1),
                           list(form_lists[pointers[key]]), base, form,
                           display.group(1) if display else key,
                           "JOHTO" if key in johto_pairs else "WARP",
                           list(_EVO_ITEMS[pointers[key]]))
    return out


def trainer_families(species):
    """Lowest internal ID in each connected evolution graph, including forms."""
    ids = {k: v.internal_id for k, v in species.items()}
    parent = list(range(256))

    def root(i):
        while parent[i] != i:
            i = parent[i]
        return i

    for k, mon in species.items():
        for _, _, target in mon.evos:
            a, b = root(ids[k]), root(ids[target])
            parent[max(a, b)] = min(a, b)
    return {k: root(i) for k, i in ids.items()}


# --- rarity pools (GetRandMon / Random_Pokemon_Selection) --------------------

@dataclass
class Tier:
    base: list[str]      # rollable base forms
    all: list[str]       # base + _Evos, used only for classification
    # Direct picks after `.defaultEvos:` but before _Evos: rolled only with Johto
    # AND Warp on (RarityJohtoWarp / RarityWarpJohto in rarity.asm).
    conditional: list[str] = field(default_factory=list)


def load_rarity() -> dict[str, list[Tier]]:
    """{group: [tier 0..4]} from engine/pokemon/rarity.asm."""
    lists: dict[str, list[str]] = {}
    evos_at: dict[str, int] = {}
    evos_end: dict[str, int] = {}
    current: str | None = None
    for raw in _lines("engine/pokemon/rarity.asm"):
        code = _code(raw)
        if current and code == '.defaultEvos:':
            evos_at[current] = len(lists[current])
            continue
        if current and code.endswith('_Evos:'):
            evos_end[current] = len(lists.get(current, []))
        m = re.match(r"^((?:Kanto|Johto|Warp)[A-Za-z]+?)(_Evos|_End)?:$", code)
        if m:
            base, suffix = m.group(1), m.group(2)
            if suffix is None:
                current = base
                lists.setdefault(base, [])
            elif suffix == "_Evos":
                evos_at.setdefault(base, len(lists.get(base, [])))
                current = base
            else:
                current = None
            continue
        if current and code.startswith("rarity_mon "):
            # Every explicit form contributes one pick, just like a species.
            lists[current].append(_entry_identity([p.strip() for p in code[len("rarity_mon "):].split(",")]))

    tier_names = ("Pokeball", "Greatball", "Ultraball", "Masterball", "Uber")
    out: dict[str, list[Tier]] = {}
    for group, prefix in zip(GROUPS, ("Kanto", "Johto", "Warp")):
        tiers = []
        for t in tier_names:
            species = lists.get(prefix + t, [])
            n_base = evos_at.get(prefix + t, len(species))
            n_direct = evos_end.get(prefix + t, n_base)
            tiers.append(Tier(species[:n_base], species, species[n_base:n_direct]))
        out[group] = tiers
    kanto_total = sum(len(t.all) for t in out["KANTO"])
    if kanto_total != 152:
        raise ValueError(f"rarity.asm Kanto pool parsed as {kanto_total} species, expected 152 (conditional Mankey)")
    return out


# Johto + Warp moves these lines out of Poke Ball (RarityJohtoWarp /
# RogueClassifySpecies): Swinub's to Great Ball, Teddiursa's to Master Ball.
BOOSTED_ROOT_TIER = {'SWINUB': 1, 'TEDDIURSA': 3}
BOOSTED_ROOTS = tuple(BOOSTED_ROOT_TIER)
BOOSTED_FAMILY = {'SWINUB': 1, 'PILOSWINE': 1, 'MAMOSWINE': 1,
                  'TEDDIURSA': 3, 'URSARING': 3}


def base_species_for_tier(rarity, group, tier, groups):
    """Effective direct picks, including RogueGetTierEntry's conditional view."""
    picks = rarity[group][tier].base
    if group == 'KANTO' and 'WARP' in groups:
        if tier == 0:
            return [species for species in picks if species != 'MANKEY']
        return picks + rarity[group][tier].conditional
    if group == 'WARP' and {'JOHTO', 'WARP'} <= set(groups):
        return picks + rarity[group][tier].conditional
    if group == 'JOHTO' and {'JOHTO', 'WARP'} <= set(groups):
        if tier == 0:
            return [species for species in picks if species not in BOOSTED_ROOTS]
        return picks + [root for root, t in BOOSTED_ROOT_TIER.items() if t == tier]
    return picks


def classify(rarity: dict[str, list[Tier]], species: str, groups=()) -> tuple[str, int] | None:
    """RogueClassifySpecies classifies the base ID, ignoring nonzero-form rows.

    An incoming form still has its base species ID in the ROM. Only form-zero
    rarity records establish that ID's group/tier; a Warp form row must never
    make the base species into a Warp-only species.
    """
    species = species.split("#", 1)[0]
    for group in GROUPS:
        for t, tier in enumerate(rarity[group]):
            if species in tier.all:
                if species in ('MANKEY', 'PRIMEAPE') and 'WARP' in groups:
                    return group, 2
                if species in BOOSTED_FAMILY and {'JOHTO', 'WARP'} <= set(groups):
                    return group, BOOSTED_FAMILY[species]
                return group, t
    return None


# --- trainer pools and spec records -----------------------------------------

def load_pools() -> dict[str, dict[str, list[str]]]:
    """{POOL_X: {KANTO: [...], JOHTO: [...], WARP: [...]}} from data/trainers/pools.asm,
    plus the gym leaders' banded pools {POOL_BAND_<Leader>_<Ace|Fod|Off><band>: ...}
    from data/trainers/band_pools.asm (a `band_same` alias maps to its twin's
    runs). Entries are canonical species/form string identities."""
    consts = parse_rgbds_constants(ROOT / "data" / "trainers" / "pools.asm")
    # Macro bodies (`trainer_pool BandPool_\1`, `const POOL_BAND_\1`) are not rows.
    order = [line.split("trainer_pool", 1)[1].strip()
             for line in (_code(r) for r in _lines("data/trainers/pools.asm"))
             if line.startswith("trainer_pool ") and "\\" not in line]
    pool_ids = sorted((v, k) for k, v in consts.items()
                      if k.startswith("POOL_") and "\\" not in k and not k.startswith("POOL_BAND_"))
    if len(pool_ids) != len(order):
        raise ValueError(f"pools.asm: {len(pool_ids)} POOL_ ids but {len(order)} TrainerPoolTable rows")

    runs: dict[str, dict[str, list[str]]] = {label: {g: [] for g in GROUPS} for label in order}
    current: tuple[str, str] | None = None
    for raw in _lines("data/trainers/pools.asm"):
        code = _code(raw)
        m = re.match(r"^([A-Za-z0-9]+Pool)(_Johto|_Warp|_End)?:$", code)
        if m and m.group(1) in runs:
            suffix = m.group(2)
            current = None if suffix == "_End" else (m.group(1), {None: "KANTO", "_Johto": "JOHTO", "_Warp": "WARP"}[suffix])
            continue
        if current and code.startswith("pool_mon "):
            runs[current[0]][current[1]].append(_entry_identity([p.strip() for p in code[len("pool_mon "):].split(",")]))
    out = {name: runs[label] for (_, name), label in zip(pool_ids, order)}

    band: dict[str, dict[str, list[str]]] = {}
    name, grp = None, "KANTO"
    for raw in _lines("data/trainers/band_pools.asm"):
        code = _code(raw)
        if not code:
            continue
        op, _, arg = code.partition(" ")
        args = [a.strip() for a in arg.split(",")]
        if op == "band_pool":
            name, grp = args[0], "KANTO"
            band[name] = {g: [] for g in GROUPS}
        elif op == "band_same":
            band[args[0]] = band[args[1]]
        elif op == "band_johto":
            grp = "JOHTO"
        elif op == "band_warp":
            grp = "WARP"
        elif op == "band_end":
            name = None
        elif op in ("band_mon", "band_ace") and name:
            band[name][grp].append(_entry_identity(args))
    out.update({f"POOL_BAND_{n}": r for n, r in band.items()})
    return out


@dataclass(frozen=True)
class LeaderRecord:
    """A gym leader on the banded design: pools are POOL_BAND_<name>_<Ace|Fod|Off><band>."""
    name: str
    late_flags: str       # extra BIT_PSPEC_* expression applied from round 7


@dataclass(frozen=True)
class E4Record:
    name: str  # PARTY_ROSTER.md prefix; pools POOL_BAND_<name>_Ace1 / _Fod1


def load_spec_records() -> tuple[list[LeaderRecord], list[E4Record]]:
    leaders, e4 = [], []
    for raw in _lines("data/trainers/party_specs.asm"):
        code = _code(raw)
        if code.startswith("gym_leader_records "):
            args = [a.strip() for a in code.split(None, 1)[1].split(",")]
            leaders.append(LeaderRecord(*args[:2]))
        elif code.startswith("e4_member_records "):
            e4.append(E4Record(code.split(None, 1)[1].strip()))
    return leaders, e4


# --- money -------------------------------------------------------------------

def load_money_bases(knobs: dict[str, int]) -> dict[str, int]:
    """{TRAINER_CLASS: base money}. Row i of the pic table is class i + 1."""
    classes: list[str] = []
    for raw in _lines("constants/trainer_constants.asm"):
        m = re.match(r"^trainer_const\s+([A-Z0-9_]+)", _code(raw))
        if m:
            classes.append(m.group(1))
    rows: list[int] = []
    for raw in _lines("data/trainers/pic_pointers_money.asm"):
        m = re.match(r"^pic_money\s+[A-Za-z0-9_]+\s*,\s*([A-Za-z0-9_$]+)$", _code(raw))
        if m:
            tok = m.group(1)
            rows.append(knobs[tok] if tok in knobs else _int(tok))
    if len(rows) != len(classes) - 1:
        raise ValueError(f"pic_pointers_money.asm has {len(rows)} rows for {len(classes) - 1} classes")
    return {cls: rows[i] for i, cls in enumerate(classes[1:])}


# --- growth ------------------------------------------------------------------

def load_item_prices() -> dict[str, int]:
    """{ITEM_NAME: price} from data/items/prices.asm. `bcd3 NNNN  ; ITEM` rows
    are already decimal literals, so no BCD decode is needed here."""
    out: dict[str, int] = {}
    for raw in _lines("data/items/prices.asm"):
        m = re.match(r"^\s*bcd3\s+(\d+)\s*;\s*([A-Z0-9_]+)\s*$", raw)
        if m:
            out[m.group(2)] = int(m.group(1))
    if "FULL_RESTORE" not in out or "REVIVE" not in out:
        raise ValueError("data/items/prices.asm: FULL_RESTORE or REVIVE price not found")
    return out


def load_bridge_gifts() -> dict[str, list[str]]:
    """{giver list label: [gift kind per entry]} from engine/events/bridge_gift_menu.asm
    (each giver's list: `db count` then `gift_entry KIND, ...`). Kinds are the
    GIFT_* names without the prefix: MON, MON_EVOLVE, ITEM, TEACH_MOVE, SPECIAL,
    GLOBAL_EFFECT, SELECTED_EFFECT, and REWARD_RARITY for the global effect
    BRIDGE_EFFECT_REWARD_RARITY (the Fan Club's +51 stage-reward luck)."""
    out: dict[str, list[str]] = {}
    cur = None
    for raw in _lines("engine/events/bridge_gift_menu.asm"):
        m = re.match(r"^(\w+GiftList):", raw)
        if m:
            cur = m.group(1)
            out[cur] = []
            continue
        if cur is None:
            continue
        line = raw.split(";")[0].strip()
        if not line or line.startswith("db "):
            continue
        m = re.match(r"gift_entry\s+GIFT_(\w+)\s*,\s*(\w+)", line)
        if m:
            # The Fan Club's reward-rarity effect keeps its argument: the model
            # needs to know when it is on offer (Simulator.bridge_visit).
            kind = m.group(1)
            out[cur].append("REWARD_RARITY" if m.group(2) == "BRIDGE_EFFECT_REWARD_RARITY" else kind)
        else:
            cur = None
    out = {k: v for k, v in out.items() if v}
    if not out:
        raise ValueError("bridge_gift_menu.asm: no gift lists found")
    return out


def load_credit_prices() -> dict[str, int]:
    """{ITEM_NAME: credits} from data/items/prices.asm's CreditItemPrices block
    (the Credit Exchange key-item seller; upgrade costs live elsewhere)."""
    out: dict[str, int] = {}
    inside = False
    for raw in _lines("data/items/prices.asm"):
        if raw.startswith("CreditItemPrices"):
            inside = True
            continue
        if inside:
            m = re.match(r"^\s*bcd3\s+(\d+)\s*;\s*([A-Z0-9_]+)\s*$", raw)
            if not m:
                break
            out[m.group(2)] = int(m.group(1))
    if not out:
        raise ValueError("data/items/prices.asm: CreditItemPrices not found or empty")
    return out


def load_growth_rates() -> dict[str, tuple[int, int, int, int, int]]:
    names = [n for n, _ in sorted(((k, v) for k, v in parse_rgbds_constants(
        ROOT / "constants" / "pokemon_data_constants.asm").items() if k.startswith("GROWTH_")), key=lambda kv: kv[1])]
    rows = []
    for raw in _lines("data/growth_rates.asm"):
        m = re.match(r"^growth_rate\s+(.+)$", _code(raw))
        if m:
            rows.append(tuple(int(x) for x in m.group(1).split(",")))
    if len(rows) != len(names):
        raise ValueError(f"growth_rates.asm: {len(rows)} rows for {len(names)} GROWTH_ constants")
    return dict(zip(names, rows))


# --- measured inputs (not source) -------------------------------------------

WILD_PATHS = Path(__file__).resolve().parent / "data" / "wild_paths.json"
WILD_AREA_TYPES = ("cave", "forest", "cemetery", "facility")   # WildAreaTypeMaps order


def load_wild_paths() -> dict[str, dict[str, list[int]]]:
    """Encounter-rolling steps per layout, per wild-area type, as measured on
    ROM-generated layouts by measure_wild_paths.py. The one input here that is
    a MEASUREMENT rather than source: re-run that tool after changing a
    generator. {type: {"beeline": [...], "full": [...], "unreachable": n}}."""
    raw = json.loads(WILD_PATHS.read_text(encoding="utf-8"))
    missing = [t for t in WILD_AREA_TYPES if not raw.get(t, {}).get("full")]
    if missing:
        raise ValueError(f"{WILD_PATHS.name}: no measured layouts for {missing}")
    return raw


# --- bundle ------------------------------------------------------------------

@dataclass
class GameData:
    @property
    def families(self):
        if not hasattr(self, "_families"):
            self._families = trainer_families(self.species)
        return self._families

    knobs: dict[str, int]
    tables: Tables
    species: dict[str, Species]
    rarity: dict[str, list[Tier]]
    pools: dict[str, dict[str, list[str]]]
    leaders: list[LeaderRecord]
    e4: list[E4Record]
    money: dict[str, int]
    growth: dict[str, tuple[int, int, int, int, int]]
    constants: dict[str, int]
    item_prices: dict[str, int]
    wild_paths: dict[str, dict[str, list[int]]]
    bridge_gifts: dict[str, list[str]] = field(default_factory=dict)
    eevee_branches: list[str] = field(default_factory=list)
    endless_rows: tuple[int, ...] = ()
    # AITierByRound rows (one per DIFFICULTY_* value, one byte per round) and
    # AITierCeiling (one per DIFFICULTY_* value), engine/battle/ai/ai_core.asm.
    ai_tier_rows: tuple[tuple[int, ...], ...] = ()
    ai_tier_ceiling: tuple[int, ...] = ()
    # BossAITierByRound (WildBossArmAI), None = no AI (the wild random draw).
    boss_ai_rows: tuple[tuple[int | None, ...], ...] = ()


AI_CORE = "engine/battle/ai/ai_core.asm"


def load_ai_tiers() -> tuple[tuple[tuple[int, ...], ...], tuple[int, ...]]:
    """AIResolveTier's two tables: the base tier per difficulty row and round,
    and each difficulty's ceiling (AI_TIER_* names resolved from ai_constants)."""
    tiers = parse_rgbds_constants(ROOT / "constants" / "ai_constants.asm", load_round_constants())
    rows: list[tuple[int, ...]] = []
    ceiling: list[int] = []
    target = None
    for raw in _lines(AI_CORE):
        code = _code(raw)
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*::?$", code):
            target = {"AITierByRound": rows, "AITierCeiling": ceiling}.get(code.rstrip(":"))
            continue
        if target is None or not code.startswith("db "):
            continue
        toks = [t.strip() for t in code[3:].split(",")]
        vals = [_int(t) if re.fullmatch(_NUM, t) else tiers[t] for t in toks]
        if target is rows:
            rows.append(tuple(vals))
        else:
            ceiling.extend(vals)
    if not rows or len(ceiling) != len(rows):
        raise ValueError(f"{AI_CORE}: AITierByRound/AITierCeiling not parsed ({len(rows)} rows, {len(ceiling)} ceilings)")
    return tuple(rows), tuple(ceiling)


BOSS_AI = "engine/battle/init_battle_variables.asm"


def load_boss_ai_tiers() -> tuple[tuple[int | None, ...], ...]:
    """BossAITierByRound (WildBossArmAI): the wild-area boss's AI tier per difficulty
    row and round, None = NO_BOSS_AI (the wild random move draw)."""
    consts = parse_rgbds_constants(ROOT / "constants" / "ai_constants.asm", load_round_constants())
    rows: list[tuple[int | None, ...]] = []
    inside = False
    for raw in _lines(BOSS_AI):
        code = _code(raw)
        if re.match(r"^[A-Za-z_][A-Za-z0-9_]*::?$", code):
            inside = code.rstrip(":") == "BossAITierByRound"
            continue
        if not inside or not code.startswith("db "):
            continue
        vals = []
        for tok in (t.strip() for t in code[3:].split(",")):
            v = _int(tok) if re.fullmatch(_NUM, tok) else consts["NO_BOSS_AI"] if tok == "B_NONE" else consts[tok]
            vals.append(None if v == consts["NO_BOSS_AI"] else v)
        rows.append(tuple(vals))
    if not rows:
        raise ValueError(f"{BOSS_AI}: BossAITierByRound not parsed")
    return tuple(rows)


ENDLESS_LEVELS = "data/balance/endless_levels.asm"


def load_endless_rows() -> tuple[int, ...]:
    """EndlessLevelRows (data/balance/endless_levels.asm): the cumulative Endless
    level bonus per global round from ENDLESS_FIRST_ROUND."""
    text = (ROOT / ENDLESS_LEVELS).read_text()
    body = text[text.index("EndlessLevelRows:"):]
    rows: list[int] = []
    for line in body.splitlines()[1:]:
        line = line.split(";")[0].strip()
        if not line.startswith("db "):
            break
        rows += [int(v) for v in line[3:].split(",")]
    return tuple(rows)


def load_all() -> GameData:
    knobs = load_knobs()
    leaders, e4 = load_spec_records()
    consts = {}
    # The last two hold the wild-area residents' odds (model.wild_area_trainers).
    for rel in ("constants/ram_constants.asm", "constants/party_spec_constants.asm",
                "constants/cave_ladder_site_constants.asm", "custom_functions/facility_subroom.asm"):
        consts.update(parse_rgbds_constants(ROOT / rel, load_round_constants()))
    data = GameData(
        knobs=knobs,
        tables=load_tables(),
        species=load_species(),
        rarity=load_rarity(),
        pools=load_pools(),
        leaders=leaders,
        e4=e4,
        money=load_money_bases(knobs),
        growth=load_growth_rates(),
        constants=consts,
        item_prices=load_item_prices(),
        wild_paths=load_wild_paths(),
        bridge_gifts=load_bridge_gifts(),
        eevee_branches=load_eevee_branches(),
        endless_rows=load_endless_rows(),
    )
    data.ai_tier_rows, data.ai_tier_ceiling = load_ai_tiers()
    data.boss_ai_rows = load_boss_ai_tiers()
    _validate(data)
    return data


def _validate(d: GameData) -> None:
    """Every species name the model can reach must resolve to base stats."""
    names: set[str] = set()
    names.update(d.eevee_branches)
    for tiers in d.rarity.values():
        for t in tiers:
            names.update(t.all)
    for runs in d.pools.values():
        for lst in runs.values():
            names.update(lst)
    for sp in list(d.species.values()):
        names.update(target for _, _, target in sp.evos)
    missing = sorted(n for n in names if n not in d.species)
    if missing:
        raise ValueError(f"species with no base stats / evos entry: {missing}")
    if len(d.tables.route) != len(d.tables.gym):
        raise ValueError("route and gym level tables have different round counts")


if __name__ == "__main__":
    g = load_all()
    print(f"knobs {len(g.knobs)}, species {len(g.species)}, pools {len(g.pools)}, "
          f"leaders {len(g.leaders)}, e4 {len(g.e4)}, rounds {len(g.tables.route)}")
    for grp, tiers in g.rarity.items():
        print(grp, [len(t.base) for t in tiers])
