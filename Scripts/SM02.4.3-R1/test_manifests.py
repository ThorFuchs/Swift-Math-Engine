#!/usr/bin/env python3
"""Conserve all generated clients' exact original product declarations."""
import hashlib,json,pathlib,re,sys,unittest
sys.dont_write_bytecode=True
import constrain
root=pathlib.Path(__file__).resolve().parents[2]
base='71ed2387d0fa472fd869747a3f72d4fd60261fe6';commit='d821c08d32ace043506c3442a0c5d084b44ee248'
cases=[('native-client','Scripts/SM02.4.3/qualify.sh','NATIVECLIENT'),('client','Scripts/SM02.4.3/qualify.sh','CLIENT'),('font-client','Scripts/SM02.4.3/qualify.sh','FONTCLIENT'),('fixture-client','Scripts/SM02.4.3/qualify.sh','FIXTURECLIENT'),('render-client','Scripts/SM02.4.2/mac-qualification.inc','NATIVECLIENT42'),('swiftui-client','Scripts/SM02.4.3/mac-qualification.inc','UICLIENT')]
def manifest(text,tag):
 m=re.search(r'<<'+tag+r'\n(.*?)\n'+tag+r'\n',text,re.S);assert m,tag
 return m.group(1).replace('${GITHUB_SHA}',commit).replace('$GITHUB_SHA',commit)
class ManifestConservation(unittest.TestCase):
 def test_prior_render_helper_is_byte_identical(self):
  data=(root/'Scripts/SM02.4.2/mac-qualification.inc').read_bytes()
  blob=hashlib.sha1(b'blob '+str(len(data)).encode()+b'\0'+data).hexdigest()
  self.assertEqual(blob,'2484439277dd6e0c954fab11b334da352753deae')
 def test_all_six_products_and_manifests(self):
  for name,path,tag in cases:
   with self.subTest(client=name):
    inventory=json.loads((root/'Docs/SM02.4.3-R1/ClientManifests.json').read_text());self.assertEqual(inventory['base'],base)
    record=inventory['clients'][name];self.assertEqual((record['source'],record['delimiter']),(path,tag))
    old=record['template'].replace('${GITHUB_SHA}',commit).replace('$GITHUB_SHA',commit);candidate_path='Scripts/SM02.4.3-R1/mac-render-qualification.inc' if name=='render-client' else path;new=manifest((root/candidate_path).read_text(),tag)
    self.assertEqual(new,old)
    constrained=constrain.constrain(new)
    self.assertEqual(re.findall(r'\.product\(name\s*:\s*"([^"]+)"',constrained),re.findall(r'\.product\(name\s*:\s*"([^"]+)"',old))
    self.assertEqual(constrained.count('https://github.com/apple/swift-asn1.git'),1)
    self.assertNotIn('.product(name:"SwiftASN1"',constrained)
if __name__=='__main__':unittest.main()
