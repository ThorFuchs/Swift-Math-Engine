#!/usr/bin/env python3
"""Bewertet results/*.jsonl gegen corpus.json (normalizedLabel aus MathWriting).
Jeder Lauf wird nur über die Bilder bewertet, die er bearbeitet hat (n).
Metriken: exakt nach Normalisierung (ExpRate), <=1 und <=2 Token-Fehler, Token-Fehlerrate."""
import sys, os, re, json, glob

HERE = os.path.dirname(os.path.abspath(__file__))
FUNCS = "sin cos tan cot sec csc arcsin arccos arctan sinh cosh tanh log ln lg exp lim sup inf max min det dim ker deg arg gcd mod Pr hom".split()
ALIAS = {r"\dfrac": r"\frac", r"\tfrac": r"\frac", r"\to": r"\rightarrow", r"\gets": r"\leftarrow",
         r"\le": r"\leq", r"\ge": r"\geq", r"\ne": r"\neq", r"\leqslant": r"\leq", r"\geqslant": r"\geq",
         r"\lbrace": r"\{", r"\rbrace": r"\}", r"\lvert": "|", r"\rvert": "|", r"\vert": "|", r"\mid": "|",
         r"\|": "||", r"\Vert": "||", r"\lVert": "||", r"\rVert": "||", r"\bar": r"\overline", r"\ldots": "...",
         r"\dots": "...", r"\dotsc": "...", r"\cdotp": r"\cdot", r"\land": r"\wedge", r"\lor": r"\vee",
         r"\lnot": r"\neg", r"\implies": r"\Rightarrow", r"\iff": r"\Leftrightarrow", r"\varepsilon": r"\epsilon",
         r"\vartheta": r"\theta", r"\varphi": r"\phi", r"\emptyset": r"\varnothing", r"\colon": ":",
         r"\lbrack": "[", r"\rbrack": "]", r"\langle": r"\langle", r"\prime": "'", r"\ast": "*"}
DROP = {r"\left", r"\right", r"\big", r"\Big", r"\bigg", r"\Bigg", r"\bigl", r"\bigr", r"\Bigl", r"\Bigr",
        r"\biggl", r"\biggr", r"\displaystyle", r"\textstyle", r"\,", r"\;", r"\:", r"\!", r"\ ", r"\quad", r"\qquad", "~"}
WRAP = {r"\mathrm", r"\operatorname", r"\text", r"\mathit", r"\textrm", r"\mathbf", r"\boldsymbol", r"\mathnormal"}

def tokens(s):
    s = s.strip()
    s = re.sub(r"^```[a-z]*\n?|```$", "", s).strip()
    s = re.sub(r"^\$+|\$+$", "", s).strip()
    s = re.sub(r"^\\[\[(]|\\[\])]$", "", s).strip()
    toks = re.findall(r"\\[a-zA-Z]+|\\.|\S", s)
    out = []
    i = 0
    while i < len(toks):
        t = ALIAS.get(toks[i], toks[i])
        if t in DROP:
            i += 1; continue
        if t in WRAP and i + 1 < len(toks) and toks[i + 1] == "{":   # \mathrm{d} -> d ; keep braces' content
            i += 1; continue
        if t.startswith("\\") and t[1:] in FUNCS:
            out.extend(t[1:]); i += 1; continue
        if t == "." and out[-2:] == [".", "."] and False:
            pass
        out.append(t); i += 1
    return [t for t in out if t not in "{}"]   # loose: braces ignored

def lev(a, b):
    prev = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        cur = [i]
        for j, y in enumerate(b, 1):
            cur.append(min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x != y)))
        prev = cur
    return prev[-1]

def main():
    corpus = {s["id"]: s for s in json.load(open(os.path.join(HERE, "corpus.json")))}
    rows = []
    for f in sorted(glob.glob(os.path.join(HERE, "results", "*.jsonl"))):
        recs = {}
        for l in open(f):
            if l.strip():
                r = json.loads(l); recs[r["id"]] = r
        ids = [sid for sid in corpus if sid in recs]      # only the images this run attempted
        n = len(ids); ok = e1 = e2 = errs = 0; dist = tot = 0; secs = []
        detail = []
        for sid in ids:
            s = corpus[sid]
            r = recs.get(sid)
            gt = tokens(s["normalized"])
            if not r or "error" in r:
                errs += 1; d = len(gt); pred = None
            else:
                pred = tokens(r["output"]); d = lev(pred, gt); secs.append(r.get("seconds", 0))
            ok += d == 0; e1 += d <= 1; e2 += d <= 2; dist += d; tot += len(gt)
            detail.append({"id": sid, "gt": s["normalized"], "out": r and r.get("output"), "dist": d})
        name = os.path.basename(f)[:-6]
        json.dump(detail, open(os.path.join(HERE, "results", name + ".scored.json"), "w"), indent=1, ensure_ascii=False)
        secs.sort()
        rows.append((name, n, errs, 100 * ok / max(n, 1), 100 * e1 / max(n, 1), 100 * e2 / max(n, 1), 100 * dist / max(tot, 1), secs[len(secs) // 2] if secs else 0))
    print(f"{'Modell':34} {'n':>4} {'Fehl':>5} {'exakt%':>7} {'<=1%':>6} {'<=2%':>6} {'TokErr%':>8} {'Median s':>9}")
    for r in rows:
        print(f"{r[0]:34} {r[1]:4} {r[2]:5} {r[3]:7.1f} {r[4]:6.1f} {r[5]:6.1f} {r[6]:8.1f} {r[7]:9.1f}")

if __name__ == "__main__":
    main()
