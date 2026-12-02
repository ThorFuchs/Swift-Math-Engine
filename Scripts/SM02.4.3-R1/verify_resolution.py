#!/usr/bin/env python3
"""Join mandatory external-client resolution evidence without editing it."""
import hashlib,json,pathlib,re,sys
sys.dont_write_bytecode=True
import pins
root=pathlib.Path(sys.argv[1]);platform=sys.argv[2];commit=sys.argv[3]
assert platform in ('linux','macos')
products={
 'native-client':['RhoeMath','RhoeMathModel','RhoeMathCatalog','RhoeMathTeX','RhoeMathNotation','RhoeMathFontData','RhoeMathAppleFonts','RhoeMathNativeContracts','RhoeMathOpenTypeResources','RhoeMathLayout'],
 'client':['SwiftMathStructural','RhoeMathModel','RhoeMathCatalog','RhoeMathMathML'],
 'font-client':['RhoeMathModel','RhoeMathFontData','RhoeMathKaTeXResources','RhoeMathOpenTypeResources'],
 'fixture-client':['RhoeMathFixtureKit','RhoeMathLayout'],
 'render-client':['SwiftMathNative','RhoeMathModel','RhoeMathQuartz','RhoeMathCatalog','RhoeMathAppleFonts','RhoeMathOpenTypeResources','RhoeMathNativeContracts'],
 'swiftui-client':['SwiftMathSwiftUI','SwiftMathNative','RhoeMathModel'],
}
selected=['client','font-client','fixture-client']+(['native-client','render-client','swiftui-client'] if platform=='macos' else [])
assert (root/'pin-tests.exit').read_text().strip()=='0'
result={}
for name in selected:
 for stage in ('constraint','resolve','admit','resolution-after-build','resolution-after-graph','resolution-after-execution','resolution-final','verify'):
  stem=name+'-'+stage
  assert (root/(stem+'.exit')).read_text().strip()=='0',stem
  assert (root/(stem+'.log')).is_file() and (root/(stem+'.command')).is_file(),stem
 manifest=(root/(name+'-Package.swift')).read_text()
 assert manifest.count('https://github.com/apple/swift-asn1.git')==1
 assert re.search(r'\.package\(url\s*:\s*"https://github\.com/apple/swift-asn1\.git"\s*,\s*exact\s*:\s*"1\.7\.5"\s*\)',manifest)
 assert re.findall(r'\.product\(name\s*:\s*"([^"]+)"',manifest)==products[name]
 before=(root/(name+'-Package.resolved.before')).read_bytes();after=(root/(name+'-Package.resolved')).read_bytes();assert before==after
 admitted=pins.validate_pins(json.loads(before),commit);lockhash=hashlib.sha256(before).hexdigest()
 expected={k:v['state']['revision'] for k,v in admitted.items()}
 for stage in ('admit','resolution-after-build','resolution-after-graph','resolution-after-execution','resolution-final'):
  observed=json.loads((root/(name+'-'+stage+'.log')).read_text());assert observed['status']=='admitted' and observed['pins']==admitted and observed['checkouts']==expected and observed['lockSHA256']==lockhash
 for stage in ('build','graph'):
  assert '--force-resolved-versions' in (root/(name+'-'+stage+'.command')).read_text()
 result[name]={'manifestSHA256':hashlib.sha256(manifest.encode()).hexdigest(),'lockSHA256':lockhash,'products':products[name],'checkouts':expected}
print(json.dumps({'schema':'SM02.4.3-R1.resolution-evidence.v1','platform':platform,'commit':commit,'result':'verified','clients':result},sort_keys=True,indent=2))
