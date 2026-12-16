#!/usr/bin/env python3
"""Turns results/pcc-raw/*.txt (written by pcc.zsh) into results/fm-pcc.jsonl for score.py."""
import os, re, json
HERE = os.path.dirname(os.path.abspath(__file__))
raw = os.path.join(HERE, "results", "pcc-raw")
corpus = json.load(open(os.path.join(HERE, "corpus.json")))
with open(os.path.join(HERE, "results", "fm-pcc.jsonl"), "w") as f:
    for s in corpus:
        p = os.path.join(raw, s["id"] + ".txt")
        if not os.path.exists(p):
            continue
        text = open(p, errors="replace").read()
        text = re.sub(r"\x1b\[[0-9;?]*[A-Za-z]|\x1b\][^\x07]*\x07|[\r\x04\x08]", "", text)
        text = re.sub(r"^\^D", "", text.strip()).strip()
        sec = os.path.join(raw, s["id"] + ".sec")
        rec = {"id": s["id"], "backend": "fm", "model": "pcc",
               "seconds": float(open(sec).read()) if os.path.exists(sec) else 0}
        if "not available" in text or text.lower().startswith("error") or not text:
            rec["error"] = text[:300] or "empty"
        else:
            rec["output"] = text
        f.write(json.dumps(rec, ensure_ascii=False) + "\n")
print("results/fm-pcc.jsonl geschrieben")
