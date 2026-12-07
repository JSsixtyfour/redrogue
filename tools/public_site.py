#!/usr/bin/env python3
"""Add a published public release to the save converter page (site/, GitHub Pages).

    python3 tools/public_site.py builds/public/RedRogue_<version>_<commit>

Run it after the GitHub Release v<version> is live: the page links to it. It
copies the package's save converter into site/save/ (content-named, so an
existing file is never replaced by different bytes) and puts the release at
the top of site/releases.json. The page converts saves for the newest release
listed. Commit and push site/ and the Pages workflow publishes it.

Refuses a package whose manifest has no converter, a converter whose SHA-256
does not match the manifest, and a version already listed with different
contents. Listing the same package again changes nothing.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]
SITE = REPO / "site"
REPO_URL = "https://github.com/JSsixtyfour/redrogue"


class SiteError(Exception):
    pass


def release_entry(manifest: dict) -> dict:
    save = manifest.get("save") or {}
    return {
        "version": manifest["version"],
        "tag": manifest["tag"],
        "date": manifest["created"][:10],
        "commit": manifest["commit"],
        "release_url": f"{REPO_URL}/releases/tag/{manifest['tag']}",
        "rom_sha256": manifest["rom"]["sha256"],
        "save": {"schema": save.get("schema"), "converter": save.get("converter"),
                 "converter_sha256": save.get("converter_sha256")},
    }


def add(package: Path, site: Path = SITE) -> dict:
    manifest = json.loads((package / "manifest.json").read_text(encoding="utf-8"))
    entry = release_entry(manifest)
    save = entry["save"]
    if not save["converter"]:
        raise SiteError(f"{package} has no save converter; rebuild it with tools/public_patch.py")
    source = package / save["converter"]
    data = source.read_bytes()
    if hashlib.sha256(data).hexdigest() != save["converter_sha256"]:
        raise SiteError(f"{source} does not match the manifest's SHA-256")

    listing = site / "releases.json"
    releases = json.loads(listing.read_text(encoding="utf-8"))["releases"] if listing.is_file() else []
    same = [r for r in releases if r["version"] == entry["version"]]
    if same:
        old = dict(same[0], date=entry["date"])
        if old != entry:
            raise SiteError(f"version {entry['version']} is already listed with different contents")
        return same[0]

    target = site / save["converter"]
    if target.exists() and target.read_bytes() != data:
        raise SiteError(f"{target} exists with different bytes")
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(data)
    releases.insert(0, entry)
    listing.write_text(json.dumps({"releases": releases}, indent=2, ensure_ascii=False) + "\n",
                       encoding="utf-8", newline="\n")
    return entry


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("package", type=Path, help="a tools/public_patch.py package folder")
    args = parser.parse_args()
    try:
        entry = add(args.package)
    except (SiteError, OSError, KeyError, json.JSONDecodeError) as error:
        print(f"FAIL: {error}")
        return 1
    print(f"site/releases.json lists {entry['tag']} (save schema {entry['save']['schema']}, "
          f"converter {entry['save']['converter']})")
    print("Commit and push site/ to publish it.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
