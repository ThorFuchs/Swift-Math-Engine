#!/usr/bin/env python3
import json,pathlib,sys
root=pathlib.Path(sys.argv[1]);commit=sys.argv[2]
pins=json.loads((root/'fixture-client-Package.resolved').read_text())['pins']
expected={'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',commit),'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17')}
assert len(pins)==len(expected)
for pin in pins:assert (pin['location'],pin['state']['revision'])==expected[pin['identity']]
assert (root/'fixture-client-checkout.log').read_text().strip()==commit
assert 'fixture-catalog=verified fixture-projection=verified katex-revision=verified opentype-revision=verified' in (root/'fixture-client-run.log').read_text()
build=(root/'fixture-client-build.log').read_text();linkage=(root/'fixture-client-linkage.log').read_text()
for name in ('RhoeMathAppleFonts','RhoeMathQuartz','RhoeMathSwiftUI','RhoeMathNativeContracts'):assert name not in build
for name in ('CoreText','Quartz','SwiftUI'):assert name not in linkage
print('exact revision and dependency pins, real bundled fixture admission, layout identities and no native target linkage verified')
