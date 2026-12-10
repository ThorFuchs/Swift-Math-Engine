#!/usr/bin/env python3
"""Add IBM Plex Math glyph measurements to a LayoutProbe measurement dump.

Usage: python3 Tools/Coverage/plex_measurements.py <measurements.json>

`native.py --dump-measurements` observes the STIX and KaTeX glyphs with CoreText
on macOS. For IBM Plex Math this script takes the outline bounds from fontTools
instead, in design units and in the same shape ({g, a, i: [x, y, w, h]}), and
writes them under the key "ibmplex", so that LayoutProbe can lay out the
ibmplex backend on Linux. For STIX Two Math the two sources agree to within
one design unit on all but a handful of glyphs.
"""
import json, os, sys
from fontTools.ttLib import TTFont
from fontTools.pens.boundsPen import BoundsPen

HERE = os.path.dirname(os.path.abspath(__file__))
FONT = os.path.join(HERE, '..', '..', 'Sources', 'SwiftMathOpenTypeResources', 'Resources', 'IBMPlexMath-Regular.otf')

def measure(path):
    font = TTFont(path)
    glyphs, order, hmtx = font.getGlyphSet(), font.getGlyphOrder(), font['hmtx']
    out = []
    for gid, name in enumerate(order):
        pen = BoundsPen(glyphs)
        glyphs[name].draw(pen)
        x0, y0, x1, y1 = pen.bounds or (0, 0, 0, 0)
        out.append(dict(g=gid, a=hmtx[name][0], i=[x0, y0, x1 - x0, y1 - y0]))
    return out

def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    dump = json.load(open(sys.argv[1]))
    dump['ibmplex'] = {'math': measure(FONT)}
    json.dump(dump, open(sys.argv[1], 'w'))

if __name__ == '__main__':
    main()
