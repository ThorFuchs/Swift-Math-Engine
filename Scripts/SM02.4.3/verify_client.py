#!/usr/bin/env python3
"""Verify the independently resolved exact-revision SwiftUI consumer."""
import json,pathlib,sys
r=pathlib.Path(sys.argv[1]);commit=sys.argv[2]
pins=json.loads((r/'swiftui-client-Package.resolved').read_text())['pins']
expected={'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',commit),'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17')}
assert len(pins)==len(expected) and {x['identity'] for x in pins}==set(expected)
for x in pins:assert (x['location'],x['state']['revision'])==expected[x['identity']]
assert (r/'swiftui-client-checkout.log').read_text().strip()==commit
package=(r/'swiftui-client-Package.swift').read_text()
for product in ('SwiftMathSwiftUI','SwiftMathNative','RhoeMathModel'):assert '.product(name:"'+product+'"' in package
build=(r/'swiftui-client-build.log').read_text();graph=(r/'swiftui-client-graph.log').read_text();link=(r/'swiftui-client-linkage.log').read_text()
for target in ('RhoeMathSwiftUI','RhoeMathHeadless'):assert target in build
for forbidden in ('RhoeMathFixtureKit','RhoeMathContractFixtures','RhoeMathNativeContractFixtures','RhoeMathLab'):
 assert forbidden not in build and forbidden not in graph and forbidden not in link,forbidden
assert 'SwiftUI' in link
assert 'SM0243_CONSUMER actual SwiftUI offscreen direct/formula drawings=8; unsupported artifact refused' in (r/'swiftui-client.log').read_text()
comparison=json.loads((r/'swiftui-comparison.json').read_text());assert comparison['result']=='matched' and comparison['cases']==8
print('exact-revision external SwiftUI consumer pins, runtime linkage and offscreen outputs verified')
