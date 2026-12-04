#!/usr/bin/env python3
"""Add only an exact root-package constraint to a generated client manifest."""
import pathlib,re,sys

def constrain(source):
    if 'swift-asn1' in source.lower() or 'SwiftASN1' in source:
        raise ValueError('unexpected preexisting SwiftASN1 reference')
    pattern=r'\.package\(url\s*:\s*"https://github\.com/ThorFuchs/Swift-Math-Engine\.git"\s*,\s*revision\s*:\s*"[0-9a-f]{40}"\s*\)'
    matches=list(re.finditer(pattern,source))
    if len(matches)!=1: raise ValueError('expected one exact engine dependency')
    pos=matches[0].end()
    return source[:pos]+',\n .package(url:"https://github.com/apple/swift-asn1.git",exact:"1.7.5")'+source[pos:]

if __name__=='__main__':
    path=pathlib.Path(sys.argv[1]);path.write_text(constrain(path.read_text()))
