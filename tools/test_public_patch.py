"""Tests for tools/public_patch.py and tools/public_site.py over synthetic ROMs in a temporary tree.

    python3 -m unittest tools/test_public_patch.py      (from the repo root)
"""

from __future__ import annotations

import random
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import public_patch  # noqa: E402
import public_site  # noqa: E402
from release_patch_check import apply_bps  # noqa: E402


FAKE_BUILDER = """\
import argparse, pathlib
p = argparse.ArgumentParser(); p.add_argument("--out", type=pathlib.Path); a = p.parse_args()
a.out.mkdir(parents=True, exist_ok=True)
(a.out / "save-convert-abc123.js").write_text("window.RRSaveConvert = {};")
print("save-convert-abc123.js")
"""


def synthetic(seed: int, size: int) -> bytes:
    rng = random.Random(seed)
    return bytes(rng.randrange(256) for _ in range(size))


class RoundTrip(unittest.TestCase):
    def test_encoder_and_independent_decoder_agree(self):
        source = synthetic(1, 1 << 14)
        target = bytearray(source + source[:4096])   # grows, like 1 MiB -> 2 MiB
        target[100:120] = b"\xff" * 20                # literal run
        target[9000:9064] = source[300:364]           # copy from elsewhere
        patch = public_patch.create_bps(source, bytes(target))
        self.assertEqual(apply_bps(patch, source), bytes(target))


class Fixture(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        self.cand = self.root / "cand"
        self.cand.mkdir()
        self.base = self.root / "base.gb"           # "Red"
        self.base.write_bytes(synthetic(2, 1 << 13))
        self.base2 = self.root / "base2.gb"         # "Yellow"
        self.base2.write_bytes(synthetic(3, 1 << 13))
        self.bases = [self.base]
        self.rom = self.cand / "pokered.gbc"
        self.rom.write_bytes(synthetic(2, 1 << 13)[:-64] + b"\x01" * 2048)
        (self.cand / "pokered.sym").write_text("00:0150 Init\n")
        # A stand-in for the frozen tree's converter builder: same CLI, prints the file name.
        (self.cand / "constants").mkdir()
        (self.cand / "constants" / "save_constants.asm").write_text("DEF SAVE_SCHEMA_ID EQU 27\n")
        (self.cand / "tools" / "save_compat").mkdir(parents=True)
        (self.cand / "tools" / "save_compat" / "build_package.py").write_text(FAKE_BUILDER)
        for cmd in (["init", "-q"], ["add", "."], ["-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qm", "c"]):
            subprocess.run(["git", *cmd], cwd=self.cand, check=True, capture_output=True)
        sha1 = public_patch.hashlib.sha1
        patcher = mock.patch.object(public_patch, "BASES", {
            sha1(self.base.read_bytes()).hexdigest(): ("Red", "Red (UE)"),
            sha1(self.base2.read_bytes()).hexdigest(): ("Yellow", "Yellow (UE)"),
        })
        patcher.start()
        self.addCleanup(patcher.stop)

    def tearDown(self):
        self.tmp.cleanup()

    def build(self, **kw):
        return public_patch.build(self.rom, self.bases, kw.pop("version", "1.0.0"), kw.pop("expect", None),
                                  out_root=self.root / "out", **kw)


class Package(Fixture):
    def test_writes_a_proven_package(self):
        out = self.build()
        patch = (out / "RedRogue_1.0.0_for_Red.bps").read_bytes()
        self.assertEqual(apply_bps(patch, self.base.read_bytes()), self.rom.read_bytes())
        notes = (out / "RELEASE_NOTES.md").read_text(encoding="utf-8")
        self.assertIn(public_patch.crc32(self.base.read_bytes()), notes)
        self.assertIn(public_patch.crc32(self.rom.read_bytes()), notes)
        manifest = public_patch.json.loads((out / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["save"]["schema"], 27)
        self.assertEqual(manifest["save"]["converter"], "save/save-convert-abc123.js")
        self.assertTrue((out / "save" / "save-convert-abc123.js").is_file())
        self.assertIn(public_patch.SITE_URL, notes)
        self.assertEqual(self.build(), out)        # same bytes again: allowed

    def test_one_patch_per_base_all_give_the_same_rom(self):
        self.bases = [self.base2, self.base]         # order given does not matter
        out = self.build()
        rom = self.rom.read_bytes()
        for game, base in (("Red", self.base), ("Yellow", self.base2)):
            patch = (out / f"RedRogue_1.0.0_for_{game}.bps").read_bytes()
            self.assertEqual(apply_bps(patch, base.read_bytes()), rom)
        notes = (out / "RELEASE_NOTES.md").read_text(encoding="utf-8")
        self.assertIn("Pokémon Red or Yellow", notes)
        self.assertLess(notes.index("for_Red"), notes.index("for_Yellow"))

    def test_refuses_duplicate_base(self):
        self.bases = [self.base, self.base]
        with self.assertRaisesRegex(public_patch.PublicPatchError, "same base"):
            self.build()

    def test_refuses_wrong_base(self):
        self.base.write_bytes(b"\x00" * 64)
        with self.assertRaisesRegex(public_patch.PublicPatchError, "not a clean"):
            self.build()

    def test_refuses_debug_symbols(self):
        (self.cand / "pokered.sym").write_text("05:4000 Debug2AILabel\n")
        with self.assertRaisesRegex(public_patch.PublicPatchError, "Debug"):
            self.build(allow_dirty=True)

    def test_refuses_rom_equal_to_debug(self):
        (self.cand / "pokeblue_debug.gbc").write_bytes(self.rom.read_bytes())
        with self.assertRaisesRegex(public_patch.PublicPatchError, "byte-identical"):
            self.build(allow_dirty=True)

    def test_refuses_other_rom_names(self):
        self.rom = self.rom.rename(self.cand / "pokeblue_debug.gbc")
        with self.assertRaisesRegex(public_patch.PublicPatchError, "only the release Red"):
            self.build()

    def test_refuses_sha256_mismatch_and_dirty_tree(self):
        with self.assertRaisesRegex(public_patch.PublicPatchError, "expected"):
            self.build(expect="0" * 64)
        self.rom.write_bytes(self.rom.read_bytes() + b"\x00")
        with self.assertRaisesRegex(public_patch.PublicPatchError, "uncommitted"):
            self.build()

    def test_never_overwrites_a_different_package(self):
        self.build()
        self.rom.write_bytes(self.rom.read_bytes()[:-1] + b"\x02")
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qam", "d"],
                       cwd=self.cand, check=True, capture_output=True)
        out_root = self.root / "out"
        (out_root / f"RedRogue_1.0.0_{public_patch.commit_of(self.rom)[0]}").mkdir()
        (out_root / f"RedRogue_1.0.0_{public_patch.commit_of(self.rom)[0]}" / "RedRogue_1.0.0_for_Red.bps").write_bytes(b"x")
        with self.assertRaisesRegex(public_patch.PublicPatchError, "never overwritten"):
            self.build()

    def test_refuses_a_tree_without_a_converter_builder(self):
        (self.cand / "tools" / "save_compat" / "build_package.py").unlink()
        with self.assertRaisesRegex(public_patch.PublicPatchError, "save converter"):
            self.build(allow_dirty=True)


class Site(Fixture):
    """tools/public_site.py over packages built by public_patch, into a stand-in play page repo."""

    def setUp(self):
        super().setUp()
        self.site = self.root / "play"
        self.site.mkdir()
        (self.site / "index.html").write_text("<!DOCTYPE html>")

    def site_add(self, out, notes=""):
        return public_site.add(out, self.site, notes)

    def listing(self):
        return public_site.json.loads((self.site / "builds.json").read_text(encoding="utf-8"))["builds"]

    def test_lists_newest_first_with_patches_and_converter(self):
        self.bases = [self.base, self.base2]
        first = self.build(version="1.0.0")
        self.site_add(first)
        self.rom.write_bytes(self.rom.read_bytes()[:-1] + b"\x07")
        subprocess.run(["git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-qam", "d"],
                       cwd=self.cand, check=True, capture_output=True)
        self.site_add(self.build(version="1.1.0"), notes="New gym")
        builds = self.listing()
        self.assertEqual([b["id"] for b in builds], ["1.1.0", "1.0.0"])
        newest = builds[0]
        self.assertEqual(newest["notes"], "New gym")
        self.assertEqual([p["game"] for p in newest["patches"]], ["red", "yellow"])
        self.assertEqual(newest["patches"][0]["crc32"], public_patch.crc32(self.base.read_bytes()))
        self.assertEqual(newest["save"]["schema"], 27)
        self.assertEqual(newest["save"]["target_rom_sha256"], public_patch.hashlib.sha256(self.rom.read_bytes()).hexdigest())
        # The listed patch, as the page serves it, rebuilds that version's ROM from the base.
        patch = (self.site / newest["patches"][0]["file"]).read_bytes()
        self.assertEqual(apply_bps(patch, self.base.read_bytes()), self.rom.read_bytes())
        self.assertTrue((self.site / "save" / "save-convert-abc123.js").is_file())
        self.site_add(first)                             # the same package again: no change
        self.assertEqual(len(self.listing()), 2)

    def test_refuses_a_tampered_converter_or_patch(self):
        out = self.build()
        (out / "save" / "save-convert-abc123.js").write_text("evil")
        with self.assertRaisesRegex(public_site.SiteError, "SHA-256"):
            self.site_add(out)
        out = self.build(version="1.0.1")
        (out / "RedRogue_1.0.1_for_Red.bps").write_bytes(b"evil")
        with self.assertRaisesRegex(public_site.SiteError, "SHA-256"):
            self.site_add(out)
        self.assertFalse((self.site / "builds.json").exists())   # nothing listed after a refusal

    def test_refuses_a_version_listed_with_other_contents(self):
        out = self.build()
        self.site_add(out)
        manifest = public_site.json.loads((out / "manifest.json").read_text(encoding="utf-8"))
        manifest["rom"]["sha256"] = "0" * 64
        (out / "manifest.json").write_text(public_site.json.dumps(manifest))
        with self.assertRaisesRegex(public_site.SiteError, "already listed"):
            self.site_add(out)

    def test_refuses_a_folder_that_is_not_the_play_page(self):
        (self.site / "index.html").unlink()
        with self.assertRaisesRegex(public_site.SiteError, "not the play page"):
            self.site_add(self.build())


if __name__ == "__main__":
    unittest.main()
