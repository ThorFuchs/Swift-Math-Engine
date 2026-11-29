#!/usr/bin/env python3
"""Check native target placement and exact dependency edges."""
import json,pathlib,sys
raw=pathlib.Path(sys.argv[1]).read_text();j,_=json.JSONDecoder().raw_decode(raw[raw.index('{'):]);platform=sys.argv[2];assert platform in ('linux','macos')
t={x['name']:x for x in j['targets']};p={x['name']:x for x in j['products']}
native={'RhoeMathNativeContracts','RhoeMathAppleFonts','RhoeMathNativeContractFixtures','RhoeMathNativeContractTests','RhoeMathAppleFontsTests'}
if platform=='linux':
 assert not native&set(t) and not {'RhoeMathNativeContracts','RhoeMathAppleFonts'}&set(p)
 assert len(t['RhoeMathLayoutTests']['exclude'])==48
 assert all(x.get('byName',[None])[0] not in native for x in t['RhoeMathLayoutTests']['dependencies'])
else:
 expected={'RhoeMathNativeContracts':{'RhoeMathModel'},'RhoeMathAppleFonts':{'RhoeMathModel','RhoeMathFontData','RhoeMathNativeContracts','RhoeMathKaTeXResources','SwiftMathDigest'},'RhoeMathNativeContractFixtures':{'RhoeMathModel','RhoeMathNativeContracts','RhoeMathContractFixtures','RhoeMathKaTeXResources'},'RhoeMathNativeContractTests':{'RhoeMathModel','RhoeMathNativeContracts','RhoeMathContractFixtures','RhoeMathNativeContractFixtures'},'RhoeMathAppleFontsTests':{'RhoeMathModel','RhoeMathFontData','RhoeMathAppleFonts','RhoeMathOpenTypeResources'}}
 for name,deps in expected.items():assert {x['byName'][0] for x in t[name]['dependencies']}==deps,name
 assert p['RhoeMathNativeContracts']['targets']==['RhoeMathNativeContracts'] and p['RhoeMathAppleFonts']['targets']==['RhoeMathAppleFonts'] and not t['RhoeMathLayoutTests']['exclude']
 assert 'RhoeMathAppleFonts' in {x.get('byName',[None])[0] for x in t['RhoeMathFoundationOpenTypeContractTests']['dependencies']}
print('verified native platform ownership, dependency edges and Linux isolation:',platform)
