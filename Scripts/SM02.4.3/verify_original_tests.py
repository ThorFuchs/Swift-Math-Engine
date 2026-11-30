#!/usr/bin/env python3
"""Reconcile the unchanged donor SwiftUI XCTest assertions and captured outputs."""
import hashlib,json,pathlib,re,sys
root=pathlib.Path(sys.argv[1]);log=(root/'swiftui-original.log').read_text()
expected={'testVectorSurfaceSizeAndLightDarkForeground','testActualFirstAndLastBaselineAlignment','testOutcomeBindingAndExplicitDrawingAvailability'}
events=re.findall(r"Test Case '-\[(?:[\w]+\.)?SwiftUISurfaceTests (test\w+)\]' (started|passed|failed|skipped)",log)
for status in ('started','passed'):assert {name for name,s in events if s==status}==expected and sum(s==status for _,s in events)==3,(status,events)
assert not [x for x in events if x[1] in ('failed','skipped')]
d=root/'swiftui-original';names={'swiftui-light.png','swiftui-dark.png','swiftui-first-baseline.png','swiftui-last-baseline.png'}
assert {p.name for p in d.iterdir() if p.is_file()}==names
rows={p.name:hashlib.sha256(p.read_bytes()).hexdigest() for p in sorted(d.iterdir())};assert all((d/n).stat().st_size>0 for n in names)
out={'schema':'SM02.4.3.original-tests.v1','result':'passed','methods':sorted(expected),'pngSHA256':rows,'scope':'Original XCTest assertions and actual offscreen native images; no live GUI claim.'}
(root/'swiftui-original-tests.json').write_text(json.dumps(out,sort_keys=True,indent=2)+'\n')
print('original SwiftUI test membership and four captured PNGs verified')
