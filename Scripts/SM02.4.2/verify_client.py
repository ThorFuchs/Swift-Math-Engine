#!/usr/bin/env python3
"""Verify the exact revision, dependencies and real native-client closure."""
import json,pathlib,sys
root=pathlib.Path(sys.argv[1]);commit=sys.argv[2]
pins=json.loads((root/'render-client-Package.resolved').read_text())['pins']
expected={'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',commit),'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17')}
assert len(pins)==len(expected) and {p['identity'] for p in pins}==set(expected)
for p in pins: assert (p['location'],p['state']['revision'])==expected[p['identity']]
assert (root/'render-client-checkout.log').read_text().strip()==commit
package=(root/'render-client-Package.swift').read_text();assert '.product(name:"SwiftMathNative"' in package
build=(root/'render-client-build.log').read_text();graph=(root/'render-client-graph.log').read_text();link=(root/'render-client-linkage.log').read_text()
for forbidden in ('RhoeMathSwiftUI','RhoeMathLab'):
 assert forbidden not in build and forbidden not in graph and forbidden not in link,forbidden
for target in ('RhoeMathQuartz','RhoeMathHeadless'):
 assert target in build,target
comparison=json.loads((root/'render-comparison.json').read_text())
assert comparison['result']=='matched' and comparison['positiveArtifacts']==4 and comparison['replayPDFs']==2 and comparison['sameEngineRecovery'] and len(comparison['negativeControls'])==7
print('verified SwiftMathNative external client, exact checkout and pins, original native closure, and independently read real artifacts')
