#!/usr/bin/env python3
import pathlib,re,sys
out=pathlib.Path(sys.argv[1]); pattern=re.compile(r'^SM02_SEMANTIC id=(\S+) bytes=(\d+) sha256=([0-9a-f]{64})$',re.M)
def read(name):
 rows=pattern.findall((out/name).read_text()); d={x:(int(n),h) for x,n,h in rows};assert len(d)==len(rows)==14,(name,len(rows),len(d));return d
a=read('donor-oracle.log');b=read('destination-oracle.log');assert a==b
print('Fourteen donor and destination serialized compile, export, macro, provenance and refusal outcomes match byte-for-byte by size and SHA-256')
