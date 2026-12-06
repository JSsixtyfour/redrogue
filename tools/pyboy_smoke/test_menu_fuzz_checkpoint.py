"""Interrupted menu campaigns must retain completed work and remain failures."""
import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import menu_fuzz
import nightly

class MenuFuzzCheckpointTest(unittest.TestCase):
    def test_interrupt_preserves_completed_subtest(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            def run(command, **kwargs):
                tool = Path(command[1]).stem
                if tool == "start_menu_fuzz":
                    raise KeyboardInterrupt
                (root / f"{tool}.json").write_text(json.dumps({"findings": {}, "outcomes": {"ok": 1}}))
                return type("Result", (), {"wait": lambda self, timeout=None: 0})()
            with patch.object(menu_fuzz, "ARTIFACTS", root), patch.object(menu_fuzz.subprocess, "Popen", run):
                with self.assertRaises(KeyboardInterrupt):
                    menu_fuzz.main(["--seeds", "1", "--jobs", "1"])
            path = root / "menu_fuzz.json"
            data = json.loads(path.read_text())
            self.assertEqual(data["tools"]["bills_pc_fuzz"]["exit"], 0)
            self.assertEqual(data["pending"], ["start_menu_fuzz", "slot_fuzz"])
            findings = nightly.menu_fuzz_findings(path)["findings"]
            self.assertEqual(len(findings), 2)
            self.assertTrue(all(row["kind"] == "incomplete subtest" for row in findings))
