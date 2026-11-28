"""Check exact K201 restore, joint O301 compatibility and refusal boundaries."""
import hashlib,shutil,subprocess,sys,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2];FIX=ROOT/'Tests/Fixtures/RC1';K=ROOT/'Tools/RC1/restore_k201_fixture.py';O=ROOT/'Tools/RC1/restore_o301_fixture.py'
def run(script,root,fixtures=FIX):return subprocess.run([sys.executable,'-B',str(script),'--root',str(root),'--fixture-dir',str(fixtures)],capture_output=True,text=True)
class PortableK201(unittest.TestCase):
 def test_exact_idempotent_and_o301_compatible(self):
  with tempfile.TemporaryDirectory() as d:
   r=Path(d);x=run(K,r);self.assertEqual(x.returncode,0,x.stderr)
   p=r/'Evidence/Admission/E18/K201/sources.jsonl';self.assertEqual(p.stat().st_size,132095485)
   h=hashlib.sha256()
   with p.open('rb') as f:
    for b in iter(lambda:f.read(1024*1024),b''):h.update(b)
   self.assertEqual(h.hexdigest(),'86a0753c9efc4dd328869fcdea63b61419760ed2c806ba7ac81eb147adbcc9f6')
   self.assertEqual(run(K,r).returncode,0);index=r/'Evidence/Archive/INDEX.json';before=index.read_bytes()
   x=run(O,r);self.assertEqual(x.returncode,0,x.stderr);self.assertEqual(index.read_bytes(),before)
 def test_one_record_existing_index_refuses_without_overwrite(self):
  with tempfile.TemporaryDirectory() as d:
   r=Path(d);self.assertEqual(run(O,r).returncode,0);i=r/'Evidence/Archive/INDEX.json';old=i.read_bytes();x=run(K,r)
   self.assertNotEqual(x.returncode,0);self.assertEqual(i.read_bytes(),old);self.assertFalse((r/'Evidence/Admission/E18/K201/sources.jsonl').exists())
 def test_corrupt_input_refuses_without_writing(self):
  with tempfile.TemporaryDirectory() as d:
   r=Path(d);f=r/'fixture';shutil.copytree(FIX,f);p=f/'E18-K201.jsonl.gz';b=bytearray(p.read_bytes());b[len(b)//2]^=1;p.write_bytes(b);out=r/'checkout'
   self.assertNotEqual(run(K,out,f).returncode,0);self.assertFalse((out/'Evidence').exists())
 def test_existing_different_corpus_and_symlink_refused(self):
  with tempfile.TemporaryDirectory() as d:
   r=Path(d);p=r/'Evidence/Admission/E18/K201/sources.jsonl';p.parent.mkdir(parents=True);p.write_bytes(b'preserve')
   self.assertNotEqual(run(K,r).returncode,0);self.assertEqual(p.read_bytes(),b'preserve');self.assertFalse((r/'Evidence/Archive/INDEX.json').exists())
  with tempfile.TemporaryDirectory() as d:
   r=Path(d)/'checkout';r.mkdir();other=Path(d)/'other';other.mkdir();(r/'Evidence').symlink_to(other,target_is_directory=True)
   self.assertNotEqual(run(K,r).returncode,0);self.assertEqual(list(other.iterdir()),[])
if __name__=='__main__':unittest.main(verbosity=2)
