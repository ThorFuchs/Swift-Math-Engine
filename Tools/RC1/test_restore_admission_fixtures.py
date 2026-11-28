import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
RESTORER = ROOT / 'Tools/RC1/restore_admission_fixtures.py'


class RestoreAdmissionFixturesTests(unittest.TestCase):
    def test_exact_inputs_and_repeat(self):
        with tempfile.TemporaryDirectory() as folder:
            cmd = [sys.executable, str(RESTORER), '--root', folder]
            first = subprocess.run(cmd, capture_output=True, text=True, check=True)
            again = subprocess.run(cmd, capture_output=True, text=True, check=True)
            self.assertEqual(json.loads(first.stdout)['restored'], 30)
            self.assertEqual(json.loads(again.stdout)['restored'], 0)

    def test_conflicting_evidence_is_preserved(self):
        with tempfile.TemporaryDirectory() as folder:
            path = Path(folder) / 'Evidence/Admission/E03/Native/native-card.json'
            path.parent.mkdir(parents=True)
            path.write_bytes(b'preserve this unrelated file')
            result = subprocess.run([sys.executable, str(RESTORER), '--root', folder], capture_output=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertEqual(path.read_bytes(), b'preserve this unrelated file')
            self.assertEqual(len(list(Path(folder).rglob('*.pdf'))), 0)


if __name__ == '__main__':
    unittest.main()
