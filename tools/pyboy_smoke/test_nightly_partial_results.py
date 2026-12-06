"""Preserve evidence when a batch stops; never invent a failing seed."""
import json
from pathlib import Path
import subprocess
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch, Mock

import menu_fuzz
import start_menu_fuzz
import nightly
import integration_endless_journey as endless


class PartialResultsTest(unittest.TestCase):
    def test_interruption_keeps_completed_and_unfinished_seeds(self):
        def interrupted(*args, **kwargs):
            yield {'seed': 11, 'outcome': 'ok', 'frames': 9000, 'hit': [], 'anomalies': []}
            raise RuntimeError('simulated interruption')
        with tempfile.TemporaryDirectory() as folder, \
                patch.object(start_menu_fuzz, 'ARTIFACTS', Path(folder)), \
                patch.object(start_menu_fuzz, 'watched_labels', return_value={}), \
                patch.object(start_menu_fuzz.run_autoplay, 'run_all', interrupted):
            with self.assertRaisesRegex(RuntimeError, 'interruption'):
                start_menu_fuzz.main(['--seeds', '11,12', '--jobs', '1'])
            data = json.loads((Path(folder) / 'start_menu_fuzz.json').read_text())
            self.assertEqual(data['completed_seeds'], [11])
            self.assertEqual(data['unfinished_seeds'], [12])
            self.assertEqual(data['outcomes'], {'ok': 1})

    def test_batch_timeout_preserves_findings_without_false_replay(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            process = Mock(pid=123)
            def wait(timeout=None):
                if timeout is not None:
                    (root / 'start_menu_fuzz.json').write_text(json.dumps({
                        'outcomes': {'error': 1}, 'findings': {'actual error': [11]},
                        'completed_seeds': [11], 'unfinished_seeds': [12]}))
                    raise subprocess.TimeoutExpired('fake', timeout)
                return -9
            process.wait.side_effect = wait
            with patch.object(menu_fuzz, 'ARTIFACTS', root), \
                    patch.object(menu_fuzz, 'TOOLS', ('start_menu_fuzz',)), \
                    patch.object(menu_fuzz.subprocess, 'Popen', return_value=process), \
                    patch.object(menu_fuzz.os, 'killpg', create=True):
                self.assertEqual(menu_fuzz.main(['--seeds', '11,12']), 1)
            result = nightly.menu_fuzz_findings(root / 'menu_fuzz.json')
            actual, incomplete = result['findings']
            self.assertEqual(actual['seed'], 11)
            self.assertIsNone(incomplete['seed'])
            self.assertIsNone(incomplete['replay'])
            self.assertIn('1 completed, 1 unfinished', incomplete['what'])
            self.assertIn('unfinished seeds [12]', incomplete['what'])
            data = json.loads((root / 'menu_fuzz.json').read_text())
            self.assertEqual(data['tools']['start_menu_fuzz']['unfinished_seeds'], [12])


class EndlessRetryTest(unittest.TestCase):
    def exercise(self, outcomes):
        case = endless.EndlessJourneyIntegrationTest('test_two_acceptances_with_natural_intervening_circuit')
        case.seed = 31
        agents = [SimpleNamespace(report=SimpleNamespace(outcome=o, detail=o,
                   stages_cleared=16, battles_won=54), continuation_frames=[1, 2],
                   champion_entries=[1], first_stage={'depth': 2}) for o in outcomes]
        case.journey = Mock(side_effect=agents)
        case.prepare = Mock(side_effect=lambda seed: setattr(case, 'seed', seed))
        return case

    def test_clean_loss_retries_but_requires_second_continuation(self):
        case = self.exercise(['blackout', 'completed'])
        case.test_two_acceptances_with_natural_intervening_circuit()
        case.prepare.assert_called_once_with(32)

    def test_stall_is_not_retried(self):
        case = self.exercise(['stalled'])
        with self.assertRaises(AssertionError):
            case.test_two_acceptances_with_natural_intervening_circuit()
        case.prepare.assert_not_called()

    def test_three_losses_fail_coverage(self):
        case = self.exercise(['blackout'] * 3)
        with self.assertRaises(AssertionError):
            case.test_two_acceptances_with_natural_intervening_circuit()
        self.assertEqual(case.journey.call_count, 3)


if __name__ == '__main__':
    unittest.main()
