import hashlib,json,shutil,subprocess,sys,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2];FIX=ROOT/'Tests/Fixtures/RC1';SCRIPT=ROOT/'Tools/RC1/restore_mathml_reader_fixtures.py'
def run(root,fixtures=FIX):return subprocess.run([sys.executable,'-B',str(SCRIPT),'--root',str(root),'--fixture-dir',str(fixtures)],capture_output=True,text=True)
class MathMLReaderFixtures(unittest.TestCase):
 def test_all_exact_and_idempotent(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d);p=run(root);self.assertEqual(p.returncode,0,p.stderr)
   for r in json.loads((FIX/'MATHML_READERS_MANIFEST.json').read_bytes())['members']:
    f=root/r['path'];self.assertEqual(f.stat().st_size,r['bytes']);self.assertEqual(hashlib.sha256(f.read_bytes()).hexdigest(),r['sha256'])
   p=run(root);self.assertEqual(p.returncode,0,p.stderr);self.assertEqual(json.loads(p.stdout)['newFiles'],0)
 def test_existing_difference_refused_without_partial_install(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d);p=root/'Evidence/Local/W01/B/B18/KSource01/Inputs/A18_REFERENCE_CONTROLS_ORIGINAL.json';p.parent.mkdir(parents=True);p.write_bytes(b'preserve')
   self.assertNotEqual(run(root).returncode,0);self.assertEqual(p.read_bytes(),b'preserve');self.assertFalse((root/'Research').exists())
 def test_corrupt_archive_and_symlink_refused(self):
  with tempfile.TemporaryDirectory() as d:
   root=Path(d)/'root';fixtures=Path(d)/'fixture';shutil.copytree(FIX,fixtures);p=fixtures/'S0-MathML-Readers.tar.gz';p.write_bytes(p.read_bytes()+b'X')
   self.assertNotEqual(run(root,fixtures).returncode,0);self.assertFalse(root.exists())
  with tempfile.TemporaryDirectory() as d:
   root=Path(d)/'root';root.mkdir();other=Path(d)/'outside';other.mkdir();(root/'Research').symlink_to(other,target_is_directory=True)
   self.assertNotEqual(run(root).returncode,0);self.assertEqual(list(other.iterdir()),[]);self.assertFalse((root/'Evidence').exists())
if __name__=='__main__':unittest.main(verbosity=2)
