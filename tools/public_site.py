#!/usr/bin/env python3
"""Add a public release package to the public play page (the redrogue-play repo).

    python3 tools/public_site.py builds/public/RedRogue_<version>_<commit> [--site ../redrogue-play]
        [--notes "What's new, one item per line"]

The play page is the playtest patch page made public: players pick their game,
drop in their own ROM and Rom Patcher JS patches it in the browser; the same
page converts saves for an update. It is a static GitHub Pages site deployed
from the redrogue-play repo's main branch, so publishing is: run this, then
commit and push that repo.

This copies the package's patches into <site>/patches/ and its save converter
into <site>/save/, then lists the version at the top of <site>/builds.json, the
same format the playtest bot writes. Files are never replaced by different
bytes, a version already listed with different contents is refused, and
listing the same package again changes nothing. Every patch and the converter
are checked against the package manifest's SHA-256 first.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SITE = REPO.parent / "redrogue-play"


class SiteError(Exception):
    pass


def sha256(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def checked(package: Path, rel: str, want_sha256: str) -> bytes:
    data = (package / rel).read_bytes()
    if sha256(data) != want_sha256:
        raise SiteError(f"{package / rel} does not match the manifest's SHA-256")
    return data


def add(package: Path, site: Path = SITE, notes: str = "") -> dict:
    manifest = json.loads((package / "manifest.json").read_text(encoding="utf-8"))
    save = manifest.get("save") or {}
    if not save.get("converter"):
        raise SiteError(f"{package} has no save converter; rebuild it with tools/public_patch.py")
    files = {save["converter"]: checked(package, save["converter"], save["converter_sha256"])}
    listed = []
    for p in manifest["patches"]:
        name = p["patch"]["name"]
        files[f"patches/{name}"] = checked(package, name, p["patch"]["sha256"])
        listed.append({"game": p["game"].lower(), "file": f"patches/{name}", "crc32": p["base"]["crc32"]})
    entry = {
        "id": manifest["version"],
        "label": manifest["version"],
        "date": manifest["created"][:10],
        "commit": manifest["commit"],
        "notes": notes,
        "patches": listed,
        "save": {"schema": save["schema"], "converter": save["converter"],
                 "converter_sha256": save["converter_sha256"], "target_rom_sha256": manifest["rom"]["sha256"]},
    }

    if not (site / "index.html").is_file():
        raise SiteError(f"{site} is not the play page repo (no index.html)")
    listing = site / "builds.json"
    builds = json.loads(listing.read_text(encoding="utf-8"))["builds"] if listing.is_file() else []
    same = [b for b in builds if b.get("id") == entry["id"]]
    if same:
        if {**same[0], "date": entry["date"], "notes": entry["notes"]} != entry:
            raise SiteError(f"version {entry['id']} is already listed with different contents")
        return same[0]
    for rel, data in files.items():
        target = site / rel
        if target.exists() and target.read_bytes() != data:
            raise SiteError(f"{target} exists with different bytes; not replacing it")
    for rel, data in files.items():            # files first, then the listing that needs them
        target = site / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(data)
    listing.write_text(json.dumps({"builds": [entry, *builds]}, indent=2, ensure_ascii=False) + "\n",
                       encoding="utf-8", newline="\n")
    return entry


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("package", type=Path, help="a tools/public_patch.py package folder")
    parser.add_argument("--site", type=Path, default=SITE, help=f"the redrogue-play checkout (default {SITE})")
    parser.add_argument("--notes", default="", help="the page's \"What's new\" text for this version")
    args = parser.parse_args()
    try:
        entry = add(args.package, args.site, args.notes)
    except (SiteError, OSError, KeyError, json.JSONDecodeError) as error:
        print(f"FAIL: {error}")
        return 1
    print(f"{args.site / 'builds.json'} lists {entry['id']}: "
          f"{', '.join(p['game'] for p in entry['patches'])}; save schema {entry['save']['schema']}")
    print(f"Commit and push {args.site} to publish it.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
