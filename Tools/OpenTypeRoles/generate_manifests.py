#!/usr/bin/env python3
"""Derive the IBM Plex Math W24-W26 resource manifests from the STIX Two ones.

Every manifest keeps its source, logical-map and policy content; only the
physical font block, the role-file references, the revision names and the
predecessor manifest hashes change. Usage:

  generate_manifests.py RESOURCES_DIR PLEX_MATH.otf

writes IBMPLEXMATH-*-MANIFEST.json into RESOURCES_DIR next to the role files
written by generate_roles.py, and prints each file's SHA-256. Run with python3 -I.
"""
import hashlib, json, os, sys
from fontTools.ttLib import TTFont

CHAIN = ["W24-MANIFEST.json", "W25-MANIFEST.json", "W26-ACCENT-MANIFEST.json",
         "W26-DECORATION-MANIFEST.json", "W26-DOTLESS-MANIFEST.json"]
PREFIX = "IBMPLEXMATH-"


def sha(path):
    return hashlib.sha256(open(path, "rb").read()).hexdigest()


def main():
    resources, font_path = sys.argv[1], sys.argv[2]
    font_bytes = open(font_path, "rb").read()
    t = TTFont(font_path)
    math = t.reader["MATH"]
    gsub = t.reader["GSUB"]
    font_block = {
        "bytes": len(font_bytes), "faceIndex": 0, "features": [], "glyphCount": t["maxp"].numGlyphs,
        "mathSHA256": hashlib.sha256(math).hexdigest(), "path": os.path.basename(font_path),
        "sha256": hashlib.sha256(font_bytes).hexdigest(), "unitsPerEm": t["head"].unitsPerEm, "variations": [],
    }
    accent_path = os.path.join(resources, PREFIX + "W26-ACCENT-ROLES.json")
    decoration_path = os.path.join(resources, PREFIX + "W26-DECORATION-ROLES.json")
    accent = json.load(open(accent_path))
    decoration = json.load(open(decoration_path))
    renamed = {}  # STIX manifest SHA-256 -> Plex manifest SHA-256
    for name in CHAIN:
        stix_path = os.path.join(resources, name)
        doc = json.load(open(stix_path))
        doc["font"] = font_block
        doc["revision"] = doc["revision"].replace("STIXTwoMath", "IBMPlexMath")
        if "physicalRoles" in doc:
            doc["physicalRoles"] = {
                "GSUBSHA256": hashlib.sha256(gsub).hexdigest(), "path": os.path.basename(accent_path),
                "physicalClosureCount": accent["physicalClosureCount"], "revision": accent["revision"],
                "sha256": sha(accent_path)}
        if "decorationRoles" in doc:
            doc["decorationRoles"] = {
                "path": os.path.basename(decoration_path), "physicalGlyphCount": decoration["physicalGlyphCount"],
                "revision": decoration["revision"], "sha256": sha(decoration_path)}
        predecessor = doc.get("predecessor")
        if isinstance(predecessor, dict) and predecessor.get("manifestSHA256") in renamed:
            predecessor["manifestSHA256"] = renamed[predecessor["manifestSHA256"]]
        out = os.path.join(resources, PREFIX + name)
        with open(out, "w") as f:
            json.dump(doc, f, indent=2, sort_keys=True, ensure_ascii=False)
            f.write("\n")
        renamed[sha(stix_path)] = sha(out)
        print(os.path.basename(out), doc["revision"], sha(out))


if __name__ == "__main__":
    main()
