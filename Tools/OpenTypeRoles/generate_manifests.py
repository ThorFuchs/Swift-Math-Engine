#!/usr/bin/env python3
"""Derive a face's resource manifest from the STIX Two Math one.

Each OpenType math face has one manifest, LAYOUT-MANIFEST.json for STIX Two
Math and <PREFIX>LAYOUT-MANIFEST.json for the others. It names the font, the
shared logical map and the face's two role files. The derived manifest keeps
the source, logical-map and policy content of the STIX one; only the font
block, the role-file references and the revision change. Usage:

  generate_manifests.py RESOURCES_DIR FONT.otf --prefix IBMPlexMath

writes IBMPLEXMATH-LAYOUT-MANIFEST.json into RESOURCES_DIR next to the role
files written by generate_roles.py, and prints its SHA-256. Run with python3 -I.
"""
import argparse, hashlib, json, os
from fontTools.ttLib import TTFont


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def main():
    p = argparse.ArgumentParser()
    p.add_argument("resources")
    p.add_argument("font")
    p.add_argument("--prefix", required=True)
    args = p.parse_args()
    resources, font_path, prefix = args.resources, args.font, args.prefix.upper() + "-"
    font_bytes = open(font_path, "rb").read()
    t = TTFont(font_path)
    math = t.reader["MATH"]
    gsub = t.reader["GSUB"]
    accent_path = os.path.join(resources, prefix + "ACCENT-ROLES.json")
    decoration_path = os.path.join(resources, prefix + "DECORATION-ROLES.json")
    accent = json.load(open(accent_path))
    decoration = json.load(open(decoration_path))
    doc = json.load(open(os.path.join(resources, "LAYOUT-MANIFEST.json")))
    doc["font"] = {
        "bytes": len(font_bytes), "faceIndex": 0, "features": [], "glyphCount": t["maxp"].numGlyphs,
        "mathSHA256": hashlib.sha256(math).hexdigest(), "path": os.path.basename(font_path),
        "sha256": hashlib.sha256(font_bytes).hexdigest(), "unitsPerEm": t["head"].unitsPerEm, "variations": [],
    }
    doc["revision"] = doc["revision"].replace("STIXTwoMath", args.prefix)
    doc["physicalRoles"] = {
        "GSUBSHA256": hashlib.sha256(gsub).hexdigest(), "path": os.path.basename(accent_path),
        "physicalClosureCount": accent["physicalClosureCount"], "revision": accent["revision"],
        "sha256": sha(accent_path)}
    doc["decorationRoles"] = {
        "path": os.path.basename(decoration_path), "physicalGlyphCount": decoration["physicalGlyphCount"],
        "revision": decoration["revision"], "sha256": sha(decoration_path)}
    out = os.path.join(resources, prefix + "LAYOUT-MANIFEST.json")
    with open(out, "w") as f:
        json.dump(doc, f, indent=2, sort_keys=True, ensure_ascii=False)
        f.write("\n")
    print(os.path.basename(out), doc["revision"], sha(out))


if __name__ == "__main__":
    main()
