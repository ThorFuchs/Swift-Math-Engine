#!/usr/bin/env python3
"""Compare the destination font observation against the independent donor capture."""
import hashlib,json,pathlib,re,sys
root=pathlib.Path(sys.argv[1]);repo=pathlib.Path(__file__).resolve().parents[2]
provenance=json.loads((repo/'Docs/SM02.3.1/DonorObservationProvenance.json').read_text());observed=repo/'Docs/SM02.3.1/DonorObservation.json';producer=repo/provenance['producerPath']
assert hashlib.sha256(observed.read_bytes()).hexdigest()==provenance['observationSHA256'] and hashlib.sha256(producer.read_bytes()).hexdigest()==provenance['producerSHA256']
expected=json.loads(observed.read_text())
rows=re.findall(r'^SM0231_FONT_ORACLE (\{.*\})$',(root/'test.log').read_text(),re.MULTILINE)
assert len(rows)==1
actual=json.loads(rows[0]);assert actual==expected,(actual,expected)
result={'result':'matched','observation':actual,'authority':'original donor source on macOS; frozen before destination adaptation'}
(root/'font-observation.json').write_text(json.dumps(result,indent=2,sort_keys=True)+'\n')
print('Original donor and destination font hashes, SFNT/MATH metrics, constructions and refusals match.')
