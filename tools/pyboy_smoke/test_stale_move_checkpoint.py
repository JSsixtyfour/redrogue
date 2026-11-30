"""Resume must skip completed cases, retain failures, and reject a changed build."""
import contextlib
import io
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import audit_stale_move_matrix as matrix

class Pool:
    calls = 0
    def __init__(self, *args): pass
    def __enter__(self): return self
    def __exit__(self, *args): pass
    def imap_unordered(self, play, cases):
        for case in cases:
            Pool.calls += 1
            yield {"case": case, "found": ["retained failure"], "thaw": 1, "lookups": 1}

class CheckpointTest(unittest.TestCase):
    def test_resume_preserves_failures_and_rejects_other_rom(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            for suffix in ("gbc", "sym"):
                (root / f"pokeblue_debug.{suffix}").write_bytes(b"fixture")
            path = root / "cases.jsonl"
            args = ["--checkpoint", str(path), "--jobs", "1"]
            Pool.calls = 0
            with patch.object(matrix, "ROOT", root), patch.object(matrix, "HELD", {"frozen": None}), \
                 patch.object(matrix, "ACTIONS", ("HAZE",)), patch.object(matrix.multiprocessing, "Pool", Pool), \
                 contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                self.assertEqual(matrix.main(args), 1)
                self.assertEqual(Pool.calls, 8)
                self.assertEqual(matrix.main(args), 1)
                self.assertEqual(Pool.calls, 8)
                (root / "pokeblue_debug.gbc").write_bytes(b"different")
                with self.assertRaises(SystemExit) as error:
                    matrix.main(args)
                self.assertEqual(error.exception.code, 2)
