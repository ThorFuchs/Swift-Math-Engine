#!/usr/bin/env python3
import json, pathlib, sys
out = pathlib.Path(sys.argv[1]); commit = sys.argv[2]
pins = json.loads((out / 'client-Package.resolved').read_text())['pins']
expected = {
 'swift-math-engine': ('https://github.com/ThorFuchs/Swift-Math-Engine.git', commit),
 'swift-crypto': ('https://github.com/apple/swift-crypto.git', 'b0b1963823fe828065ef49c09c8c9489f43cf7be'),
 'swift-asn1': ('https://github.com/apple/swift-asn1.git', '97fd57437fc94cfa6b62f2b8f84c50f433534e17'),
}
assert len(pins) == len(expected)
for pin in pins:
    location, revision = expected[pin['identity']]
    assert pin['location'] == location and pin['state']['revision'] == revision
assert (out / 'client-checkout.log').read_text().strip() == commit
log = (out / 'client-run.log').read_text()
for line in ('ordinary=compiled mode=inline core=exported utf8=exact', 'ordinary=compiled mode=display core=exported utf8=exact', 'malformed=rejected same-engine=recovered', 'scoped=verified generated-relation=verified presentation=exported core-macro=refused unauthenticated=refused'):
    assert line in log, line
build = (out / 'client-build.log').read_text()
for forbidden in ('RhoeMathLayout', 'RhoeMathAppleFonts', 'RhoeMathQuartz', 'RhoeMathFontData', 'RhoeMathOpenTypeResources', 'RhoeMathKaTeXResources', 'SwiftUI', 'CoreText', 'Quartz'):
    assert forbidden not in build, forbidden
link = (out / 'client-linkage.log').read_text()
for forbidden in ('CoreText', 'Quartz', 'SwiftUI'):
    assert forbidden not in link, forbidden
print('Exact client revision and three package origins/pins matched; four outcome records and portable build/link controls passed')
