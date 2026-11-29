#!/usr/bin/env python3
import json,pathlib,sys
root=pathlib.Path(sys.argv[1]);commit=sys.argv[2]
pins=json.loads((root/'native-client-Package.resolved').read_text())['pins'];expected={'swift-math-engine':('https://github.com/ThorFuchs/Swift-Math-Engine.git',commit),'swift-crypto':('https://github.com/apple/swift-crypto.git','b0b1963823fe828065ef49c09c8c9489f43cf7be'),'swift-asn1':('https://github.com/apple/swift-asn1.git','97fd57437fc94cfa6b62f2b8f84c50f433534e17')}
assert len(pins)==3
for p in pins:assert (p['location'],p['state']['revision'])==expected[p['identity']]
assert (root/'native-client-checkout.log').read_text().strip()==commit
build=(root/'native-client-build.log').read_text();graph=(root/'native-client-graph.log').read_text();link=(root/'native-client-linkage.log').read_text()
for forbidden in ('RhoeMathQuartz','RhoeMathHeadless','RhoeMathSwiftUI','RhoeMathLab'):
 assert forbidden not in build and forbidden not in graph and forbidden not in link,forbidden
result=json.loads((root/'native-live-comparison.json').read_text());assert result['result']=='byte-identical' and result['recordCount']==30
print('exact destination revision and dependency pins; independent real native client; 30 fresh donor/destination observations; native renderer and UI targets absent')
