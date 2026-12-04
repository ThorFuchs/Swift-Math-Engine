#!/usr/bin/env python3
"""Pin-admission behavior, including the previous downstream resolution drift."""
import copy
import pathlib
import sys
import subprocess
import tempfile
import unittest
from unittest import mock
sys.path.insert(0,str(pathlib.Path(__file__).parent))
import pins
import constrain
ENGINE='71ed2387d0fa472fd869747a3f72d4fd60261fe6'
def good():
 return {'version':3,'pins':[
  {'identity':'swift-math-engine','kind':'remoteSourceControl','location':'https://github.com/ThorFuchs/Swift-Math-Engine.git','state':{'revision':ENGINE}},
  {'identity':'swift-crypto','kind':'remoteSourceControl','location':'https://github.com/apple/swift-crypto.git','state':{'revision':'b0b1963823fe828065ef49c09c8c9489f43cf7be','version':'5.2.0'}},
  {'identity':'swift-asn1','kind':'remoteSourceControl','location':'https://github.com/apple/swift-asn1.git','state':{'revision':'97fd57437fc94cfa6b62f2b8f84c50f433534e17','version':'1.7.5'}}]}
class PinTests(unittest.TestCase):
 def test_valid(self): self.assertEqual(len(pins.validate_pins(good(),ENGINE)),3)
 def reject(self,obj):
  with self.assertRaises(pins.AdmissionError): pins.validate_pins(obj,ENGINE)
 def test_original_drift_refused(self):
  x=good();x['pins'][2]['state']={'revision':'811e7af3a1829600a9bc34e03ff70d2e849c28c7','version':'1.7.6'};self.reject(x)
 def test_missing_refused(self):
  x=good();x['pins'].pop();self.reject(x)
 def test_duplicate_refused_even_when_count_matches(self):
  x=good();x['pins'][2]=copy.deepcopy(x['pins'][1]);self.reject(x)
 def test_unexpected_refused(self):
  x=good();x['pins'][2]['identity']='unexpected';self.reject(x)
 def test_wrong_origin_refused(self):
  x=good();x['pins'][2]['location']='https://example.invalid/swift-asn1.git';self.reject(x)
 def test_wrong_revision_and_version_refused(self):
  for key in ('revision','version'):
   x=good();x['pins'][2]['state'][key]='wrong';self.reject(x)
 def test_wrong_kind_refused(self):
  x=good();x['pins'][2]['kind']='localSourceControl';self.reject(x)
 def test_checkout_mismatch_refused(self):
  with mock.patch.object(pins,'checkout_revision',return_value='f'*40):
   with self.assertRaises(pins.AdmissionError):pins.verify_checkouts(pins.validate_pins(good(),ENGINE),pathlib.Path('/unused'))
 def test_checkout_match_accepted(self):
  expected=pins.validate_pins(good(),ENGINE)
  with mock.patch.object(pins,'checkout_revision',side_effect=lambda path:expected[path.name.lower()]['state']['revision']):
   pins.verify_checkouts(expected,pathlib.Path('/unused'))
class ConstraintTests(unittest.TestCase):
 def test_exact_root_constraint_without_product(self):
  source='dependencies:[.package(url:"https://github.com/ThorFuchs/Swift-Math-Engine.git",revision:"'+ENGINE+'")], targets:[]'
  result=constrain.constrain(source)
  self.assertIn('.package(url:"https://github.com/apple/swift-asn1.git",exact:"1.7.5")',result)
  self.assertNotIn('.product(name:"SwiftASN1"',result)
 def test_missing_or_existing_constraint_refused(self):
  for source in ('dependencies:[]','swift-asn1'):
   with self.assertRaises(ValueError):constrain.constrain(source)
class AdmissionGateTests(unittest.TestCase):
 def exercise(self, admission, after_build):
  script=pathlib.Path(__file__).with_name('client-admission.inc')
  with tempfile.TemporaryDirectory() as temp:
   root=pathlib.Path(temp); out=root/'out';out.mkdir();(out/'client-constraint.exit').write_text('0\n')
   shell=r"""
set -u
out="$1"; workspace="$2"; GITHUB_SHA=71ed2387d0fa472fd869747a3f72d4fd60261fe6; status=0
stage() {
 local stage_name="$1"; shift
 printf '%s\n' "$stage_name" >> "$out/calls"
 case "$stage_name" in
   client-resolve) echo '{}' > Package.resolved; code=0;;
   client-admit) code="$3";;
   client-resolution-after-build) code="$4";;
   *) code=0;;
 esac
 echo "$code" > "$out/$stage_name.exit"
}
source "$5"
if client_prepare client scratch && client_stage client-build fake-build && client_guard client scratch after-build; then
 client_stage client-run fake-run
fi
"""
   # Pass selected fake outcomes as fixed shell parameters to the stage mock.
   shell=shell.replace('code="$3"','code="${ADMIT_EXIT}"').replace('code="$4"','code="${GUARD_EXIT}"')
   env=dict(__import__('os').environ,ADMIT_EXIT=str(admission),GUARD_EXIT=str(after_build))
   subprocess.run(['bash','-c',shell,'test',str(out),str(root),'unused','unused',str(script)],cwd=root,env=env,check=True)
   return (out/'calls').read_text().splitlines()
 def test_failed_admission_never_builds_or_runs(self):
  calls=self.exercise(1,0);self.assertNotIn('client-build',calls);self.assertNotIn('client-run',calls)
 def test_changed_resolution_after_build_stops_execution(self):
  calls=self.exercise(0,1);self.assertIn('client-build',calls);self.assertNotIn('client-run',calls)
 def test_admitted_unchanged_resolution_runs(self):
  calls=self.exercise(0,0);self.assertIn('client-run',calls)
if __name__=='__main__': unittest.main()
