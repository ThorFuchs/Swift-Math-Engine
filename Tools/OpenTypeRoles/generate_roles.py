#!/usr/bin/env python3
"""Derive the W26 accent and decoration role inventories from an OpenType MATH font.

The Swift validators (OpenTypeAccentRoleInventory, OpenTypeDecorationRoleInventory)
recompute every field they read from the actual font, so these files only
declare what the font already contains. Usage:

  generate_roles.py FONT --prefix IBMPlexMath --out DIR     write both role files
  generate_roles.py FONT --check-accents A.json --check-decorations D.json
                                                           compare the validated
                                                           fields of existing files

Requires fontTools. Run with python3 -I.
"""
import argparse, hashlib, json, sys
from fontTools.ttLib import TTFont

# OpenTypeW26DecorationContract.decorationScalars, in the order of the STIX file.
DECORATIONS = [
    ("overbrace", 9182), ("underbrace", 9183), ("overbracket", 9140), ("underbracket", 9141),
    ("overgroup", 9184), ("undergroup", 9185), ("overleftarrow", 8592), ("underleftarrow", 8592),
    ("overrightarrow", 8594), ("underrightarrow", 8594), ("overleftrightarrow", 8596),
    ("underleftrightarrow", 8596), ("Overrightarrow", 8658), ("overleftharpoon", 8636),
    ("overrightharpoon", 8640),
]
ROLE_FOR_TAG = {"dtls": "aboveAccentDotlessBase", "flac": "flattenedAboveAccentChosenMark"}
BASE_HEIGHT_POLICY = "W26.E.post-dtls-ink-top.v1"


class Font:
    def __init__(self, path):
        self.bytes = open(path, "rb").read()
        self.sha256 = hashlib.sha256(self.bytes).hexdigest()
        self.t = TTFont(path)
        self.order = self.t.getGlyphOrder()
        self.gid = {n: i for i, n in enumerate(self.order)}
        self.cmap = self.t.getBestCmap()
        self.hmtx = self.t["hmtx"].metrics
        m = self.t["MATH"].table
        self.math = m
        gi = m.MathGlyphInfo
        self.italic = self._valued(gi.MathItalicsCorrectionInfo, "ItalicsCorrection") if gi and gi.MathItalicsCorrectionInfo else {}
        self.top = self._valued(gi.MathTopAccentAttachment, "TopAccentAttachment") if gi and gi.MathTopAccentAttachment else {}
        ext = gi.ExtendedShapeCoverage if gi else None
        self.extended = set(ext.glyphs) if ext else set()
        mv = m.MathVariants
        self.overlap = mv.MinConnectorOverlap
        self.vert = dict(zip(mv.VertGlyphCoverage.glyphs, mv.VertGlyphConstruction)) if mv.VertGlyphCoverage else {}
        self.horiz = dict(zip(mv.HorizGlyphCoverage.glyphs, mv.HorizGlyphConstruction)) if mv.HorizGlyphCoverage else {}
        self.flattened = m.MathConstants.FlattenedAccentBaseHeight.Value

    @staticmethod
    def _valued(table, field):
        cov = (table.Coverage if field == "ItalicsCorrection" else table.TopAccentCoverage).glyphs
        records = getattr(table, field)
        # A device table is rejected only for glyphs a role file declares.
        return {name: (rec.Value, rec.DeviceTable is not None) for name, rec in zip(cov, records)}

    def physical(self, gid, extended):
        name = self.order[gid]
        adv, lsb = self.hmtx[name]
        rec = {"advance": adv, "leftSideBearing": lsb,
               "italicCorrection": None, "topAccentAttachment": None}
        for key, table in (("italicCorrection", self.italic), ("topAccentAttachment", self.top)):
            if name in table:
                value, device = table[name]
                if device:
                    raise SystemExit(f"device table on {name}: not supported by the validators")
                rec[key] = {"deviceOffset": 0, "value": value}
        if extended:
            rec["extendedShape"] = name in self.extended
        return rec

    def construction(self, name, horizontal):
        c = (self.horiz if horizontal else self.vert).get(name)
        if c is None:
            return None
        variants = [{"advance": v.AdvanceMeasurement, "glyph": self.gid[v.VariantGlyph]}
                    for v in c.MathGlyphVariantRecord]
        assembly = None
        if c.GlyphAssembly is not None:
            a = c.GlyphAssembly
            if a.ItalicsCorrection.DeviceTable is not None:
                raise SystemExit("assembly device table: not supported")
            assembly = {"deviceOffset": 0, "italicCorrection": a.ItalicsCorrection.Value,
                        "parts": [{"endConnector": p.EndConnectorLength, "flags": p.PartFlags,
                                   "fullAdvance": p.FullAdvance, "glyph": self.gid[p.glyph],
                                   "startConnector": p.StartConnectorLength} for p in a.PartRecords]}
        return {"assembly": assembly, "variants": variants}

    def closure_of(self, name):
        ids = {self.gid[name]}
        for horizontal in (True, False):
            c = self.construction(name, horizontal)
            if c:
                ids.update(v["glyph"] for v in c["variants"])
                ids.update(p["glyph"] for p in (c["assembly"] or {}).get("parts", []))
        return ids

    def accent_lookups(self):
        """dtls/flac SingleSubst lookups active in the math script's default language."""
        g = self.t["GSUB"].table
        math = [s for s in g.ScriptList.ScriptRecord if s.ScriptTag == "math"]
        if not math:
            raise SystemExit("no GSUB math script")
        lang = math[0].Script.DefaultLangSys
        active = set(lang.FeatureIndex)
        out = []
        for index, rec in enumerate(g.FeatureList.FeatureRecord):
            if rec.FeatureTag not in ROLE_FOR_TAG:
                continue
            if index not in active and lang.ReqFeatureIndex != index:
                continue
            for lookup_index in rec.Feature.LookupListIndex:
                lookup = g.LookupList.Lookup[lookup_index]
                if lookup.LookupType != 1 or lookup.LookupFlag != 0:
                    raise SystemExit(f"{rec.FeatureTag}: not an unflagged SingleSubst")
                pairs = []
                for sub in lookup.SubTable:
                    # Coverage order, which is glyph order (the validator reads it that way).
                    for source in sorted(sub.mapping, key=lambda n: self.gid[n]):
                        pairs.append([self.gid[source], self.gid[sub.mapping[source]]])
                out.append({"tag": rec.FeatureTag, "featureIndex": index, "lookupIndex": lookup_index,
                            "required": lang.ReqFeatureIndex == index, "pairs": pairs})
        return out


def accent_roles(font, revision):
    lookups = font.accent_lookups()
    roles, expected = [], set()
    for tag in ("dtls", "flac"):
        selected = [l for l in lookups if l["tag"] == tag]
        if not selected:
            continue
        first = selected[0]
        roles.append({"featureIndex": first["featureIndex"], "lookupIndex": first["lookupIndex"],
                      "pairs": first["pairs"], "required": first["required"],
                      "role": ROLE_FOR_TAG[tag], "tag": tag})
        for source, substitute in first["pairs"]:
            expected.update(font.closure_of(font.order[source]))
            expected.update(font.closure_of(font.order[substitute]))
    closure = []
    for gid in sorted(expected):
        rec = font.physical(gid, extended=True)
        rec["glyphID"] = gid
        closure.append(rec)
    return {
        "baseHeightPolicy": {"comparison": "strictGreaterThan", "revision": BASE_HEIGHT_POLICY,
                             "thresholdFontDesignUnits": font.flattened},
        "fontSHA256": font.sha256,
        "physicalClosure": closure,
        "physicalClosureCount": len(closure),
        "revision": revision,
        "roles": roles,
    }


def decoration_roles(font, revision):
    roles, expected, overlap = [], set(), font.overlap
    for command, scalar in DECORATIONS:
        name = font.cmap.get(scalar)
        if name is None:
            raise SystemExit(f"{command}: U+{scalar:04X} not in cmap")
        construction = font.construction(name, horizontal=True)
        if construction is None:
            raise SystemExit(f"{command}: no horizontal construction")
        ids = {font.gid[name]} | {v["glyph"] for v in construction["variants"]}
        ids |= {p["glyph"] for p in (construction["assembly"] or {}).get("parts", [])}
        if construction["assembly"] is None:
            del construction["assembly"]
        roles.append({"command": command, "glyph": font.gid[name], "horizontalConstruction": construction,
                      "logicalScalar": scalar, "rawPhysicalGlyphs": sorted(ids)})
        expected |= ids
    physical = []
    for gid in sorted(expected):
        rec = font.physical(gid, extended=False)
        rec["glyph"] = gid
        physical.append(rec)
    return {"fontSHA256": font.sha256, "minimumConnectorOverlap": overlap,
            "physicalGlyphCount": len(physical), "physicalGlyphs": physical,
            "revision": revision, "roles": roles}


def strip_none(o):
    if isinstance(o, dict):
        return {k: strip_none(v) for k, v in o.items() if v is not None}
    if isinstance(o, list):
        return [strip_none(v) for v in o]
    return o


ACCENT_FIELDS = {"physicalClosure": ["glyphID", "advance", "leftSideBearing", "italicCorrection",
                                     "topAccentAttachment", "extendedShape"],
                 "roles": ["role", "tag", "featureIndex", "lookupIndex", "required", "pairs"]}
DECORATION_FIELDS = {"physicalGlyphs": ["glyph", "advance", "leftSideBearing", "italicCorrection",
                                        "topAccentAttachment"],
                     "roles": ["command", "logicalScalar", "glyph", "horizontalConstruction", "rawPhysicalGlyphs"]}


def validated(doc, fields, scalars):
    out = {k: doc.get(k) for k in scalars}
    if "baseHeightPolicy" in out:
        out["baseHeightPolicy"] = {k: out["baseHeightPolicy"][k]
                                   for k in ("revision", "comparison", "thresholdFontDesignUnits")}
    for key, keep in fields.items():
        out[key] = [strip_none({k: item.get(k) for k in keep}) for item in doc[key]]
    return out


def check(generated, existing_path, fields, scalars):
    existing = json.load(open(existing_path))
    a = validated(generated, fields, scalars)
    b = validated(existing, fields, scalars)
    if "horizontalConstruction" in str(fields):
        for role in b["roles"]:
            hc = role["horizontalConstruction"]
            hc["variants"] = [{"advance": v["advance"], "glyph": v["glyph"]} for v in hc["variants"]]
            if hc.get("assembly"):
                hc["assembly"] = {k: hc["assembly"][k] for k in ("deviceOffset", "italicCorrection", "parts")}
                hc["assembly"]["parts"] = [{k: p[k] for k in ("endConnector", "flags", "fullAdvance", "glyph", "startConnector")}
                                           for p in hc["assembly"]["parts"]]
    if a != b:
        for key in a:
            if a[key] != b[key]:
                print(f"MISMATCH {existing_path}: {key}")
        return False
    print(f"OK {existing_path}: validated fields match")
    return True


def main():
    p = argparse.ArgumentParser()
    p.add_argument("font")
    p.add_argument("--prefix", help="file and revision prefix, e.g. IBMPlexMath")
    p.add_argument("--out")
    p.add_argument("--check-accents")
    p.add_argument("--check-decorations")
    args = p.parse_args()
    font = Font(args.font)
    if args.check_accents or args.check_decorations:
        ok = True
        if args.check_accents:
            rev = json.load(open(args.check_accents))["revision"]
            ok &= check(accent_roles(font, rev), args.check_accents, ACCENT_FIELDS,
                        ["revision", "fontSHA256", "physicalClosureCount", "baseHeightPolicy"])
        if args.check_decorations:
            rev = json.load(open(args.check_decorations))["revision"]
            ok &= check(decoration_roles(font, rev), args.check_decorations, DECORATION_FIELDS,
                        ["revision", "fontSHA256", "minimumConnectorOverlap", "physicalGlyphCount"])
        sys.exit(0 if ok else 1)
    if not (args.prefix and args.out):
        p.error("--prefix and --out are required to write files")
    for kind, build in (("ACCENT-ROLES", accent_roles), ("DECORATION-ROLES", decoration_roles)):
        revision = f"E26.{args.prefix}.{kind.split('-')[0].lower()}-roles.v1"
        doc = build(font, revision)
        path = f"{args.out}/{args.prefix.upper()}-W26-{kind}.json"
        with open(path, "w") as f:
            json.dump(doc, f, indent=2, sort_keys=True)
            f.write("\n")
        print(path, hashlib.sha256(open(path, "rb").read()).hexdigest())


if __name__ == "__main__":
    main()
