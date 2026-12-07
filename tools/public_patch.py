#!/usr/bin/env python3
"""Build the public release's BPS patches and its GitHub Release package (FOLLOWUPS #116).

    python3 tools/public_patch.py --rom ~/redrogue_release_<sha>/pokered.gbc --version 1.0.0 \\
        --base ~/pokered_clean/pokered.gbc --base ~/pokered_clean/pokeblue.gbc \\
        --base ~/pokeyellow_clean/pokeyellow.gbc [--expect-sha256 <sha256>]

The public gets patches, never the ROM: they apply one to their own clean
Pokemon Red, Blue or Yellow (US/Europe) at Rom Patcher JS or with Flips. A BPS
patch is tied to one base ROM's checksum, so there is one patch per base, and
every one of them produces the same game: the release Red ROM (pokered.gbc).
Never Debug and never the Blue build: the playtest patcher's "red" patch was
found to target the Debug ROM (release audit, 2026-12-04), and this tool
refuses that ROM.

Each --base is recognised by its SHA-1 (BASES below). Clean bases do not need
dumped cartridges: pret builds them byte for byte (github.com/pret/pokered:
make red, make blue; github.com/pret/pokeyellow: make).

Writes builds/public/RedRogue_<version>_<commit>/:
    RedRogue_<version>_for_<Game>.bps   one patch per base (BPS carries source, target and patch CRC32s)
    RELEASE_NOTES.md                    the GitHub Release body: which patch, how to apply, checksums
    save/save-convert-<hash>.js         the save converter for the ROM's save schema, built by the
                                        frozen tree's own tools/save_compat/build_package.py
    manifest.json                       commit, hashes, sizes, save schema and converter, verification

tools/public_site.py then adds the package to the play page (the redrogue-play
repo, GitHub Pages): in-browser patching and the save converter.

Each patch is encoded with the playtest bot's encoder and proved with
release_patch_check.py's independent decoder: applying it to its base must give
back the ROM byte for byte, or nothing is written. Run release_patch_check.py
on each patch afterwards for the audit record, then boot its output.

Optional: a GitHub Release tagged v<version> with every .bps attached
and RELEASE_NOTES.md as its description.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import re
import subprocess
import sys
import zlib
from datetime import datetime, timezone
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from release_patch_check import PatchError, apply_bps  # noqa: E402  (independent decoder)

REPO = Path(__file__).resolve().parents[1]
OUT_ROOT = REPO / "builds" / "public"

# Clean bases, by SHA-1, in the order the release lists them. No-Intro names:
# "Pokemon - <Game> Version (USA, Europe)" (Red and Blue are SGB Enhanced, Yellow is the
# Special Pikachu Edition). Red and Blue match the playtest bot's bases.
BASES = {
    "ea9bcae617fdf159b045185467ae58b2e4a48b9a": ("Red", "Pokémon Red Version (USA, Europe)"),
    "d7037c83e1ae5b39bde3c30787637ba1d4c48ce2": ("Blue", "Pokémon Blue Version (USA, Europe)"),
    "cc7d03262ebfaf2f06772c1a480c7d9d5f4a38e1": ("Yellow", "Pokémon Yellow Version (USA, Europe)"),
}
OUTPUT_NAME = "Pokemon Red Rogue.gbc"
PATCHER_URL = "https://www.marcrobledo.com/RomPatcher.js/"
FLIPS_URL = "https://github.com/Alcaro/Flips/releases"
REPO_URL = "https://github.com/JSsixtyfour/redrogue"
SITE_URL = "https://jssixtyfour.github.io/redrogue-play/"   # the play page: patch + save converter (tools/public_site.py)

# --- BPS encoder: the playtest bot's (redrogue-playtest services/patch.py), unchanged ---
# Greedy: runs matching the base at the same offset, then runs found elsewhere in
# the base, then literal bytes. Plenty for a 2 MiB Game Boy ROM.

SOURCE_READ, TARGET_READ, SOURCE_COPY, TARGET_COPY = range(4)
_SAME_OFFSET_MIN = 4   # shorter matching runs cost more as commands than as literals
_KEY = 16              # bytes hashed to find a run elsewhere in the source
_STRIDE = 4            # index every 4th source offset; keeps the index small


def _number(value: int) -> bytes:
    out = bytearray()
    while True:
        x = value & 0x7F
        value >>= 7
        if value == 0:
            out.append(0x80 | x)
            return bytes(out)
        out.append(x)
        value -= 1


def _run_length(a: bytes, i: int, b: bytes, j: int, limit: int) -> int:
    n = 0
    while n < limit and a[i + n] == b[j + n]:
        n += 1
    return n


def create_bps(source: bytes, target: bytes) -> bytes:
    index: dict[bytes, int] = {}
    for s in range(0, len(source) - _KEY + 1, _STRIDE):
        index.setdefault(source[s:s + _KEY], s)

    out = bytearray(b"BPS1")
    out += _number(len(source)) + _number(len(target)) + _number(0)  # no metadata
    literal_start = None
    source_rel = 0

    def flush(end: int) -> None:
        nonlocal literal_start
        if literal_start is not None:
            out.extend(_number(((end - literal_start - 1) << 2) | TARGET_READ))
            out.extend(target[literal_start:end])
            literal_start = None

    i, n = 0, len(target)
    while i < n:
        if i < len(source):
            run = _run_length(target, i, source, i, min(n, len(source)) - i)
            if run >= _SAME_OFFSET_MIN:
                flush(i)
                out.extend(_number(((run - 1) << 2) | SOURCE_READ))
                i += run
                continue
        s = index.get(target[i:i + _KEY]) if i + _KEY <= n else None
        if s is not None:
            run = _run_length(target, i, source, s, min(n - i, len(source) - s))
            flush(i)
            out.extend(_number(((run - 1) << 2) | SOURCE_COPY))
            delta = s - source_rel
            out.extend(_number((abs(delta) << 1) | (delta < 0)))
            source_rel = s + run
            i += run
            continue
        if literal_start is None:
            literal_start = i
        i += 1
    flush(n)

    out += zlib.crc32(source).to_bytes(4, "little")
    out += zlib.crc32(target).to_bytes(4, "little")
    out += zlib.crc32(out).to_bytes(4, "little")
    return bytes(out)


# --- checks ---------------------------------------------------------------------------

class PublicPatchError(Exception):
    pass


def crc32(data: bytes) -> str:
    return f"{zlib.crc32(data):08x}"


def check_release_rom(rom_path: Path, rom: bytes, expect_sha256: str | None) -> None:
    """The ROM must be the release Red build: named pokered.gbc, its .sym beside it
    without Debug-only symbols, and not the same bytes as a Debug ROM beside it."""
    if rom_path.name != "pokered.gbc":
        raise PublicPatchError(f"{rom_path.name}: only the release Red ROM (pokered.gbc) is published")
    sym = rom_path.with_suffix(".sym")
    if not sym.is_file():
        raise PublicPatchError(f"{sym} is missing: it proves the ROM is the release build, not Debug")
    if re.search(r"^\S+ Debug2", sym.read_text(errors="replace"), re.MULTILINE):
        raise PublicPatchError(f"{sym} has Debug-only symbols: this is a Debug build")
    debug = rom_path.with_name("pokeblue_debug.gbc")
    if debug.is_file() and debug.read_bytes() == rom:
        raise PublicPatchError(f"{rom_path} is byte-identical to {debug.name}")
    if expect_sha256 and hashlib.sha256(rom).hexdigest() != expect_sha256.lower():
        raise PublicPatchError(f"{rom_path} sha256 {hashlib.sha256(rom).hexdigest()}, expected {expect_sha256}")


def commit_of(rom_path: Path) -> tuple[str, bool]:
    """(short commit, tree clean) of the git checkout holding the ROM."""
    def git(*args: str) -> subprocess.CompletedProcess:
        return subprocess.run(["git", *args], cwd=rom_path.parent, capture_output=True, text=True)
    head = git("rev-parse", "--short", "HEAD")
    if head.returncode != 0:
        raise PublicPatchError(f"{rom_path.parent} is not a git checkout: the release must name its commit")
    return head.stdout.strip(), git("diff", "--quiet", "HEAD", "--").returncode == 0


# --- package --------------------------------------------------------------------------

def patch_name(version: str, game: str) -> str:
    return f"RedRogue_{version}_for_{game}.bps"


def release_notes(version: str, commit: str, rom: bytes, patches: list[dict]) -> str:
    choices = "\n".join(f"| {p['base_name']} | **{p['patch_name']}** | `{p['base_crc32']}` |" for p in patches)
    names = [p["game"] for p in patches]
    games = names[0] if len(names) == 1 else ", ".join(names[:-1]) + " or " + names[-1]
    return f"""\
Pokémon Red Rogue {version} is a patch for Pokémon {games}. It does not include the game: you apply it to your own copy.

## Which patch

Pick the patch for the game you have. Every patch gives the same Red Rogue.

| Your game | Download | Its CRC32 |
|---|---|---|
{choices}

Each patch works only on that exact game and version, and refuses any other with a checksum error. Japanese releases and already-patched ROMs will not work.

## How to play

The easiest way: open the **[Red Rogue page]({SITE_URL})**, pick your game, drop in your ROM and press **Apply patch**. It runs in your browser, on phones too; nothing is uploaded. Save the result as **{OUTPUT_NAME}** and open it in an emulator. See [Recommended Playing Methods]({REPO_URL}#recommended-playing-methods).

To patch it yourself instead, download the patch for your game, then apply it at [Rom Patcher JS]({PATCHER_URL}) or with [Flips]({FLIPS_URL}) (**Apply Patch**, pick the patch, then your ROM).

Red Rogue runs on Game Boy, Super Game Boy and Game Boy Color. Game Boy Color is recommended: some features need it.

## Check your result (optional)

Whichever patch you used, the result is:

| | |
|---|---|
| File | {OUTPUT_NAME} ({len(rom):,} bytes) |
| CRC32 | `{crc32(rom)}` |
| SHA-1 | `{hashlib.sha1(rom).hexdigest()}` |
| SHA-256 | `{hashlib.sha256(rom).hexdigest()}` |

## Saves

Your emulator keeps the save beside the ROM under the same name (for example `Pokemon Red Rogue.sav`). Keep the ROM's name when you update to a later version and your save comes with it.

### Updating from an earlier version

Before loading an older save in this version, drop it into **Convert your save** on the [Red Rogue page]({SITE_URL}). It runs in your browser and tells you whether your save needs converting. If it does, you get a new save file to use and your old one is left untouched. Back up your save first.

Built from commit `{commit}`. Battle rules that differ from Red and Blue: [Battle changes]({REPO_URL}/blob/master/docs/BATTLE_CHANGES.md).
"""


def entry(data: bytes, name: str) -> dict:
    return {"name": name, "size": len(data), "crc32": crc32(data),
            "sha1": hashlib.sha1(data).hexdigest(), "sha256": hashlib.sha256(data).hexdigest()}


def build_converter(tree: Path, out_dir: Path) -> dict:
    """The save converter for the ROM's own save schema: built by the frozen tree's own
    build_package.py, so its target schema is the one the ROM was built with, not this
    checkout's. Returns the manifest's "save" entry (paths relative to the package)."""
    script = tree / "tools" / "save_compat" / "build_package.py"
    constants = tree / "constants" / "save_constants.asm"
    if not script.is_file() or not constants.is_file():
        raise PublicPatchError(f"{tree} has no save converter builder: cannot build the save converter")
    out_dir.mkdir(parents=True, exist_ok=True)
    run = subprocess.run([sys.executable, str(script), "--out", str(out_dir)], capture_output=True, text=True)
    if run.returncode != 0 or not run.stdout.strip():
        raise PublicPatchError(f"the save converter did not build: {(run.stderr or run.stdout).strip()[-800:]}")
    path = out_dir / run.stdout.strip().splitlines()[-1]
    schema = re.search(r"DEF SAVE_SCHEMA_ID EQU (\d+)", constants.read_text(encoding="utf-8"))
    if not path.is_file() or not schema:
        raise PublicPatchError("the save converter build gave no package or no schema id")
    return {"schema": int(schema.group(1)), "converter": f"save/{path.name}",
            "converter_sha256": hashlib.sha256(path.read_bytes()).hexdigest()}


def build(rom_path: Path, base_paths: list[Path], version: str, expect_sha256: str | None,
          out_root: Path = OUT_ROOT, allow_dirty: bool = False) -> Path:
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.\-]*", version):
        raise PublicPatchError(f"version {version!r}: use letters, digits, dots and dashes, e.g. 1.0.0")
    if not base_paths:
        raise PublicPatchError("give at least one --base")
    bases: dict[str, bytes] = {}
    for path in base_paths:
        data = path.read_bytes()
        digest = hashlib.sha1(data).hexdigest()
        if digest not in BASES:
            raise PublicPatchError(f"{path} SHA-1 {digest} is not a clean Pokemon Red, Blue or Yellow (UE)")
        if digest in bases:
            raise PublicPatchError(f"{path} is the same base as another --base")
        bases[digest] = data
    rom = rom_path.read_bytes()
    check_release_rom(rom_path, rom, expect_sha256)
    commit, clean = commit_of(rom_path)
    if not clean and not allow_dirty:
        raise PublicPatchError(f"{rom_path.parent} has uncommitted changes: the ROM may not match commit {commit}")

    built = []
    for digest in (d for d in BASES if d in bases):      # BASES order: Red, Blue, Yellow
        game, base_name = BASES[digest]
        base = bases[digest]
        patch = create_bps(base, rom)
        try:
            rebuilt = apply_bps(patch, base)
        except PatchError as error:
            raise PublicPatchError(f"the new {game} patch does not apply: {error}") from error
        if rebuilt != rom:
            raise PublicPatchError(f"the new {game} patch does not rebuild the ROM byte for byte")
        built.append({"game": game, "base_name": base_name, "base_crc32": crc32(base),
                      "patch_name": patch_name(version, game), "patch": patch, "base": base})

    out = out_root / f"RedRogue_{version}_{commit}"
    if out.exists():
        for p in built:
            old = out / p["patch_name"]
            if old.exists() and old.read_bytes() != p["patch"]:
                raise PublicPatchError(f"{out} already holds a different {p['game']} patch; never overwritten")
    out.mkdir(parents=True, exist_ok=True)
    save = build_converter(rom_path.parent, out / "save")   # content-named: a rebuild never replaces bytes
    for p in built:
        (out / p["patch_name"]).write_bytes(p["patch"])
    (out / "RELEASE_NOTES.md").write_text(release_notes(version, commit, rom, built),
                                          encoding="utf-8", newline="\n")
    manifest = {
        "version": version,
        "tag": f"v{version}",
        "commit": commit,
        "tree_clean": clean,
        "created": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "rom": entry(rom, str(rom_path)),
        "patches": [{"game": p["game"], "base": entry(p["base"], p["base_name"]),
                     "patch": entry(p["patch"], p["patch_name"])} for p in built],
        "save": save,
        "verified": "applying each patch to its base gives the ROM byte for byte (release_patch_check decoder)",
    }
    (out / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8", newline="\n")
    return out


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--rom", type=Path, required=True, help="the frozen candidate's pokered.gbc")
    parser.add_argument("--base", type=Path, action="append", required=True,
                        help="a clean Pokemon Red, Blue or Yellow (UE), recognised by SHA-1; repeat for each")
    parser.add_argument("--version", required=True, help="the public version, e.g. 1.0.0 (tag v1.0.0)")
    parser.add_argument("--expect-sha256", help="the qualified ROM's sha256 from the release audit")
    parser.add_argument("--allow-dirty", action="store_true", help="package a ROM from an uncommitted tree (tests only)")
    args = parser.parse_args()
    try:
        out = build(args.rom, args.base, args.version, args.expect_sha256, allow_dirty=args.allow_dirty)
    except (PublicPatchError, OSError) as error:
        print(f"FAIL: {error}")
        return 1
    manifest = json.loads((out / "manifest.json").read_text(encoding="utf-8"))
    print(f"package: {out}")
    for p in manifest["patches"]:
        print(f"patch:   {p['patch']['name']} ({p['patch']['size']:,} B), base CRC32 {p['base']['crc32']}")
    print(f"rom:     sha256 {manifest['rom']['sha256']} (commit {manifest['commit']})")
    print("PASS: every patch rebuilds the release Red ROM byte for byte")
    return 0


if __name__ == "__main__":
    sys.exit(main())
