#!/usr/bin/env python3
"""Pin-admission behavior, including the previous downstream resolution drift."""
import copy
import pathlib
import sys
import unittest
from unittest import mock
sys.path.insert(0,str(pathlib.Path(__file__).parent))
import pins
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
if __name__=='__main__': unittest.main()
