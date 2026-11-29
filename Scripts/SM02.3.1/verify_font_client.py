#!/usr/bin/env python3
"""Verify the separate exact-revision font consumer and its dependency closure."""
import json,pathlib,sys
out=pathlib.Path(sys.argv[1]);commit=sys.argv[2]
pins=json.loads((out/'font-client-Package.resolved').read_text())['pins']
expected={'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',commit),'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17')}
assert len(pins)==len(expected)
for pin in pins:assert (pin['location'],pin['state']['revision'])==expected[pin['identity']]
assert (out/'font-client-checkout.log').read_text().strip()==commit
log=(out/'font-client-run.log').read_text()
for line in ('font-bundle=katex-and-stix-verified sfnt=verified','font-decoder=verified glyph=3300 advance=681 changed-font=refused'):assert line in log
build=(out/'font-client-build.log').read_text()
for forbidden in ('RhoeMathLayout','RhoeMathAppleFonts','RhoeMathQuartz','SwiftUI','CoreText','Quartz'):assert forbidden not in build,forbidden
for forbidden in ('CoreText','Quartz','SwiftUI'):assert forbidden not in (out/'font-client-linkage.log').read_text()
print('Exact-revision external font consumer resolved pins, verified resources and refused altered bytes without native/layout dependencies.')
