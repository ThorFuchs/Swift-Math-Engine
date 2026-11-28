"""Exercise exact restoration and corruption refusal without touching the checkout."""
import hashlib,json,shutil,subprocess,sys,tempfile,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]; SCRIPT=ROOT/'Tools/RC1/restore_o301_fixture.py'; FIXTURES=ROOT/'Tests/Fixtures/RC1'
def run(root,fixtures=FIXTURES):return subprocess.run([sys.executable,'-B',str(SCRIPT),'--root',str(root),'--fixture-dir',str(fixtures)],capture_output=True,text=True)
class PortableO301(unittest.TestCase):
    def test_exact_and_idempotent_restore(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);first=run(root);self.assertEqual(first.returncode,0,first.stderr)
            corpus=root/'Evidence/Admission/E19/O301/sources.jsonl';self.assertEqual(corpus.stat().st_size,7418322)
            self.assertEqual(hashlib.sha256(corpus.read_bytes()).hexdigest(),'4136bd6d7cf5259cbf80e9c90c564e1313a8eb08e6c80fc57809fd3ae4c32b88')
            self.assertEqual(run(root).returncode,0)
            rows=json.loads((root/'Evidence/Archive/INDEX.json').read_text())['files'];self.assertEqual(sum(r['path']=='Evidence/Admission/E19/O301/sources.jsonl' for r in rows),1)
    def test_existing_mismatch_refuses_without_overwrite(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);p=root/'Evidence/Admission/E19/O301/sources.jsonl';p.parent.mkdir(parents=True);p.write_bytes(b'preserve')
            result=run(root);self.assertNotEqual(result.returncode,0);self.assertEqual(p.read_bytes(),b'preserve');self.assertFalse((root/'Evidence/Archive/INDEX.json').exists())
    def test_corrupt_compressed_input_refuses_before_writing(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d);f=root/'fixtures';shutil.copytree(FIXTURES,f);p=f/'E19-O301.jsonl.gz';b=bytearray(p.read_bytes());b[len(b)//2]^=1;p.write_bytes(b)
            dest=root/'checkout';result=run(dest,f);self.assertNotEqual(result.returncode,0);self.assertFalse((dest/'Evidence').exists())
    def test_symlink_escape_refuses(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)/'checkout';root.mkdir();external=Path(d)/'other';external.mkdir();(root/'Evidence').symlink_to(external,target_is_directory=True)
            result=run(root);self.assertNotEqual(result.returncode,0);self.assertEqual(list(external.iterdir()),[])
if __name__=='__main__':unittest.main(verbosity=2)
