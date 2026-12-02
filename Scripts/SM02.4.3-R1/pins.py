#!/usr/bin/env python3
"""Admit actual external-client resolutions and the associated Git checkouts."""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys

class AdmissionError(ValueError):
    pass

def require(condition, message):
    if not condition:
        raise AdmissionError(message)

def validate_pins(document, engine):
    require(bool(re.fullmatch(r'[0-9a-f]{40}', engine)), 'invalid engine revision')
    expected={
      'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',engine,None),
      'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be','5.2.0'),
      'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17','1.7.5'),
    }
    require(document.get('version')==3 and isinstance(document.get('pins'),list),'invalid lockfile format')
    rows=document['pins']; require(len(rows)==len(expected),'unexpected number of pins')
    result={}
    for row in rows:
        require(isinstance(row,dict),'invalid pin')
        identity=row.get('identity'); require(identity in expected and identity not in result,'unexpected or duplicate pin: '+str(identity))
        location,revision,version=expected[identity];state=row.get('state')
        require(row.get('kind')=='remoteSourceControl' and row.get('location')==location and isinstance(state,dict),'wrong origin or kind: '+identity)
        require(state.get('revision')==revision and (version is None or state.get('version')==version),'wrong revision or version: '+identity)
        if version is None: require(state.get('version') is None and state.get('branch') is None,'engine must resolve exact revision')
        result[identity]=row
    require(set(result)==set(expected),'missing pin')
    return result

def checkout_revision(path):
    try:
        return subprocess.check_output(['git','-C',str(path),'rev-parse','--verify','HEAD'],text=True,stderr=subprocess.PIPE).strip()
    except (OSError,subprocess.CalledProcessError) as error:
        raise AdmissionError('checkout unavailable: '+str(path)) from error

def verify_checkouts(pins, scratch):
    names={'swift-math-engine':'Swift-Math-Engine','swift-crypto':'swift-crypto','swift-asn1':'swift-asn1'}
    observed={}
    for identity,name in names.items():
        revision=checkout_revision(scratch/'checkouts'/name)
        require(revision==pins[identity]['state']['revision'],'checkout mismatch: '+identity)
        observed[identity]=revision
    return observed

def main():
    parser=argparse.ArgumentParser();parser.add_argument('lock',type=pathlib.Path);parser.add_argument('scratch',type=pathlib.Path);parser.add_argument('engine');parser.add_argument('--expected-lock',type=pathlib.Path)
    args=parser.parse_args();raw=args.lock.read_bytes()
    if args.expected_lock is not None: require(raw==args.expected_lock.read_bytes(),'resolved lockfile changed after admission')
    admitted=validate_pins(json.loads(raw),args.engine);checkouts=verify_checkouts(admitted,args.scratch)
    print(json.dumps({'schema':'SM02.4.3-R1.pin-admission.v1','status':'admitted','lockSHA256':hashlib.sha256(raw).hexdigest(),'pins':admitted,'checkouts':checkouts},sort_keys=True,indent=2))
if __name__=='__main__':
    try: main()
    except (AdmissionError,ValueError,OSError,json.JSONDecodeError) as error:
        print('PIN_ADMISSION_REFUSED: '+str(error),file=sys.stderr);sys.exit(1)
