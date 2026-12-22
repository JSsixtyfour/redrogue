#!/usr/bin/env python3
"""Run the smoke suite from a copy of the tree on WSL's own filesystem.

The repo lives on /mnt/c, where every file open and stat crosses WSL's 9P bridge
to Windows. Measured 2026-12-22, the same 1711 smoke tests on the same ROM took
278 s from /mnt/c and 164 s from a native copy (CPU use 245% vs 439% on 6
cores), so `make smoke` runs here instead:

1. Sync: copy the files the tests can see into a per-checkout mirror under
   ~/.cache/redrogue_smoke/. Only files whose size or mtime changed since the
   last sync are copied. The list is git's tracked and untracked-but-not-ignored files, which
   carries uncommitted edits, plus the ignored build outputs the tests read: the
   two ROMs with .sym and .map, the converted graphics under gfx/, and the built
   tools at the top of tools/. Files that left the list since the last sync are
   deleted from the mirror, so a removed test module cannot keep running there.
2. Git: the mirror is a full-history clone whose HEAD is moved to the checkout's
   HEAD each time, with its index reset to that commit and the checkout's
   filemode/autocrlf settings. Helpers that run
   `git show`, `git archive` or `git diff` then see the same commit and the
   same uncommitted changes as the checkout.
3. Run tools/pyboy_smoke/run_smoke.py there with the given arguments. Artifacts
   the run writes under tools/pyboy_smoke/artifacts/ are copied back to the
   checkout afterwards.

A lock serializes runs that share one mirror; a second run waits for the first.
The mirror is also a snapshot: a rebuild in the checkout during a run cannot mix
two builds into it. REDROGUE_SMOKE_MIRROR=0, or a checkout outside /mnt/, runs
in place as before.
"""
from __future__ import annotations

from concurrent.futures import ThreadPoolExecutor
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import time

SRC = Path(__file__).resolve().parents[1]
RUNNER = Path("tools/pyboy_smoke/run_smoke.py")
ARTIFACTS = Path("tools/pyboy_smoke/artifacts")
MANIFEST = ".git/smoke_mirror_files.json"  # inside .git, so git status never lists it
ROMS = ("pokered", "pokeblue_debug", "pokeblue_debug_ball_colors")
# Ignored build outputs the tests read. `glob` pathspecs: * stops at a slash.
BUILT_PATHSPECS = [
    *(f":(glob)gfx/**/*.{ext}" for ext in ("2bpp", "1bpp", "lz", "dim", "pic", "tilemap")),
    ":(glob)tools/*",
    *(f"{rom}.{ext}" for rom in ROMS for ext in ("gbc", "sym", "map")),
]


def git(*args: str, cwd: Path, **kwargs) -> subprocess.CompletedProcess:
    return subprocess.run(["git", *args], cwd=cwd, check=True, **kwargs)


def listed(*args: str) -> set[str]:
    out = git("ls-files", "-z", *args, cwd=SRC, capture_output=True).stdout
    return {os.fsdecode(name) for name in out.split(b"\0") if name}


def absolute_report_args(args: list[str]) -> list[str]:
    """--report is resolved from the caller's directory, not the mirror's."""
    out, i = [], 0
    while i < len(args):
        arg = args[i]
        if arg == "--report" and i + 1 < len(args):
            out += [arg, str(Path(args[i + 1]).resolve())]
            i += 2
            continue
        if arg.startswith("--report="):
            arg = "--report=" + str(Path(arg.split("=", 1)[1]).resolve())
        out.append(arg)
        i += 1
    return out


def stat_signature(path: Path) -> list[int] | None:
    try:
        st = path.stat()
    except OSError:
        return None
    return [st.st_size, st.st_mtime_ns]


def sync(mirror: Path) -> None:
    started = time.perf_counter()
    if not (mirror / ".git").is_dir():
        print(f"smoke mirror: cloning {SRC} into {mirror} (first run only)", flush=True)
        mirror.parent.mkdir(parents=True, exist_ok=True)
        git("clone", "-q", "--no-checkout", str(SRC), str(mirror), cwd=mirror.parent)
        # The checkout's view of its files: /mnt/c reports every file as mode
        # 755 (its .git/config has filemode=false), and Windows git checks it
        # out with CRLF line endings (autocrlf=true). Without these two the
        # mirror reported all 4736 tracked files as modified.
        git("config", "core.filemode", "false", cwd=mirror)
        git("config", "core.autocrlf", "true", cwd=mirror)
    git("fetch", "-q", "--no-tags", str(SRC), "HEAD", cwd=mirror)
    git("update-ref", "--no-deref", "HEAD", "FETCH_HEAD", cwd=mirror)

    files = listed("--cached", "--others", "--exclude-standard")
    files |= listed("--others", "--ignored", "--exclude-standard", "--", *BUILT_PATHSPECS)
    manifest_path = mirror / MANIFEST
    try:
        previous = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        previous = {}

    # One stat costs ~1.7 ms over /mnt/c, so 8.5k files took 14 s serially
    # (rsync spent 50 s); 32 threads overlap the latency: ~2 s (measured).
    names = sorted(files)
    with ThreadPoolExecutor(32) as pool:
        signatures = dict(zip(names, pool.map(lambda name: stat_signature(SRC / name), names)))
    # A tracked file deleted in the checkout is still listed (it is in the index).
    current = {name: sig for name, sig in signatures.items() if sig is not None}
    for gone in set(previous) - set(current):
        (mirror / gone).unlink(missing_ok=True)
    changed = [name for name, sig in current.items()
               if previous.get(name) != sig or not (mirror / name).exists()]

    def copy(name: str) -> None:
        target = mirror / name
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(SRC / name, target)  # keeps mtime: the harness compares ROM and .sym times

    with ThreadPoolExecutor(32) as pool:
        list(pool.map(copy, changed))
    manifest_path.write_text(json.dumps(current), encoding="utf-8")
    git("reset", "-q", cwd=mirror)  # index = HEAD, refreshed against the copied files
    print(f"smoke mirror: {len(changed)} of {len(current)} files changed, synced in "
          f"{time.perf_counter() - started:.1f}s ({mirror})", flush=True)


def copy_back_artifacts(mirror: Path, since: float) -> int:
    copied = 0
    root = mirror / ARTIFACTS
    if not root.is_dir():
        return 0
    for path in root.rglob("*"):
        if path.is_file() and path.stat().st_mtime >= since:
            target = SRC / path.relative_to(mirror)
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, target)
            copied += 1
    return copied


def main() -> int:
    args = absolute_report_args(sys.argv[1:])
    if os.environ.get("REDROGUE_SMOKE_MIRROR") == "0" or not str(SRC).startswith("/mnt/"):
        return subprocess.run([sys.executable, str(SRC / RUNNER), *args], cwd=SRC).returncode

    tag = hashlib.sha1(str(SRC).encode()).hexdigest()[:8]
    mirror = Path.home() / ".cache" / "redrogue_smoke" / f"{SRC.name}-{tag}"
    mirror.parent.mkdir(parents=True, exist_ok=True)
    with open(mirror.parent / f"{mirror.name}.lock", "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            print("smoke mirror: another smoke run is using this mirror; waiting for it", flush=True)
            fcntl.flock(lock, fcntl.LOCK_EX)
        sync(mirror)
        started = time.time()
        result = subprocess.run([sys.executable, str(mirror / RUNNER), *args], cwd=mirror)
        copied = copy_back_artifacts(mirror, started)
        if copied:
            print(f"smoke mirror: copied {copied} artifact files back to {SRC / ARTIFACTS}")
    return result.returncode


if __name__ == "__main__":
    raise SystemExit(main())
