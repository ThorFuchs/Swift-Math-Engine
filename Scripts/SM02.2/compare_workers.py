#!/usr/bin/env python3
import json, pathlib, sys
root=pathlib.Path(sys.argv[1]); debug=json.loads((root/'debug/summary.json').read_text()); release=json.loads((root/'release/summary.json').read_text())
assert debug['source']==release['source'] and len(debug['rows'])==len(release['rows'])==16
key=lambda row:(row['case'],row['stackMode'])
a={key(r):(r['semantic'],r['draftSHA256']) for r in debug['rows']}; b={key(r):(r['semantic'],r['draftSHA256']) for r in release['rows']}
assert len(a)==len(b)==16 and a==b
for case in {k[0] for k in a}: assert a[(case,'small')]==a[(case,'natural')]
print('32 isolated worker observations: debug/release and small/natural semantic bytes match')
