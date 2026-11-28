import hashlib,json,shutil,subprocess,sys,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2];FIX=ROOT/'Tests/Fixtures/RC1';SCRIPT=ROOT/'Tools/RC1/restore_additional_fixtures.py'
def run(root,fixtures=FIX): return subprocess.run([sys.executable,'-B',str(SCRIPT),'--root',str(root),'--fixture-dir',str(fixtures)],capture_output=True,text=True)
class AdditionalFixtureTests(unittest.TestCase):
 def test_exact_complete_and_idempotent(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d);a=run(root);self.assertEqual(a.returncode,0,a.stderr)
   for item in json.loads((FIX/'ADDITIONAL_MANIFEST.json').read_bytes())['files']:
    p=root/item['path'];self.assertEqual(p.stat().st_size,item['originalBytes']);self.assertEqual(hashlib.sha256(p.read_bytes()).hexdigest(),item['originalSHA256'])
   b=run(root);self.assertEqual(b.returncode,0,b.stderr);self.assertEqual(json.loads(b.stdout)['newFiles'],0)
 def test_mismatch_preflight_leaves_everything_untouched(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d);p=root/'Evidence/Admission/E21/F02/sources.jsonl';p.parent.mkdir(parents=True);p.write_bytes(b'preserve')
   self.assertNotEqual(run(root).returncode,0);self.assertEqual(p.read_bytes(),b'preserve');self.assertFalse((root/'Evidence/Admission/E10').exists())
 def test_corrupt_fixture_and_symlink_refused(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d)/'root';fixtures=Path(d)/'fixtures';shutil.copytree(FIX,fixtures);p=fixtures/'E19-Unit.gz';p.write_bytes(p.read_bytes()+b'x')
   self.assertNotEqual(run(root,fixtures).returncode,0);self.assertFalse((root/'Evidence').exists())
  with tempfile.TemporaryDirectory() as d:
   root=Path(d)/'root';root.mkdir();other=Path(d)/'other';other.mkdir();(root/'Evidence').symlink_to(other,target_is_directory=True)
   self.assertNotEqual(run(root).returncode,0);self.assertEqual(list(other.iterdir()),[])
if __name__=='__main__':unittest.main(verbosity=2)
