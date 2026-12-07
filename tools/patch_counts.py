#!/usr/bin/env python3
"""How many times each patch was applied on the play page and the playtest page.

Both pages count a successful patch on a public counter (abacus.jasoncameron.dev), one counter
per page, version and game, named by their countName(): "<page>.<version id>.<game>", with any
character outside [A-Za-z0-9_.-] turned into "_" and at most 64 characters. The counter service
cannot list its counters, so this reads each page's builds.json and asks for every name it could
have made. The playtest page's builds.json is read from GitHub, since the playtest bot adds builds
there directly and a local clone falls behind. Reading a counter also keeps it alive: a counter nobody touches for 6 months expires.

    python3 tools/patch_counts.py
    python3 tools/patch_counts.py --play ../redrogue-play --test ../redrogue-patcher-git/p/c8f97b34e020
(each of --play/--test is a folder holding builds.json, or a URL of a builds.json)
"""
import argparse
import json
import re
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

COUNTER = "https://abacus.jasoncameron.dev/get/redrogue-patch-counts/"
REPO = Path(__file__).resolve().parent.parent


def count_name(page, version, game):
    """The pages' countName(), exactly."""
    return re.sub(r"[^A-Za-z0-9_.-]", "_", f"{page}.{version}.{game or 'any'}")[:64]


TEST_BUILDS = "https://raw.githubusercontent.com/JSsixtyfour/redrogue-patcher/main/p/c8f97b34e020/builds.json"


def load_builds(where):
    """builds.json's builds from a URL or a folder; None if there is none."""
    if where.startswith("https://"):
        with urllib.request.urlopen(where + "?t=" + str(int(time.time())), timeout=15) as response:
            return json.load(response)["builds"]
    path = Path(where) / "builds.json"
    return json.loads(path.read_text(encoding="utf-8"))["builds"] if path.is_file() else None


def read_count(name):
    """The counter's value; 0 if nobody has patched with it yet."""
    for attempt in range(5):
        try:
            with urllib.request.urlopen(COUNTER + name, timeout=15) as response:
                return json.load(response)["value"]
        except urllib.error.HTTPError as err:
            if err.code == 404:
                return 0
            if err.code == 429:  # 30 requests per 10 seconds
                time.sleep(3)
                continue
            raise
    raise RuntimeError(f"counter service kept refusing {name}")


def page_rows(page, builds):
    for build in builds:
        patches = build.get("patches") or [{"game": None}]
        for patch in patches:
            yield build["label"], patch.get("game") or "any", count_name(page, build["id"], patch.get("game"))


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--play", default=str(REPO.parent / "redrogue-play"),
                        help="the public play page's builds.json: its folder or URL")
    parser.add_argument("--test", default=TEST_BUILDS,
                        help="the playtest page's builds.json: its folder or URL")
    args = parser.parse_args()

    total = 0
    for page, title, folder in (("play", "Public play page", args.play), ("test", "Playtest page", args.test)):
        print(f"\n{title}")
        builds = load_builds(folder)
        if builds is None:
            print(f"  no builds.json at {folder}; skipped")
            continue
        rows = list(page_rows(page, builds))
        if not rows:
            print("  no versions published yet")
        page_total = 0
        for label, game, name in rows:
            value = read_count(name)
            page_total += value
            print(f"  {label:<28} {game:<7} {value:>6}")
            time.sleep(0.35)
        print(f"  {'total':<36} {page_total:>6}")
        total += page_total
    print(f"\nAll patches: {total}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
