#!/usr/bin/env python3
"""Lädt den MathWriting-Excerpt (Google, CC BY-NC-SA 4.0), rendert die 100 Testformeln
aus ihren Strokes als PNG nach img/ und schreibt corpus.json. Nur Standardbibliothek."""
import os, io, json, glob, struct, tarfile, zlib, urllib.request, xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
URL = "https://storage.googleapis.com/mathwriting_data/mathwriting-2024-excerpt.tgz"
NS = {"i": "http://www.w3.org/2003/InkML"}

def png(path, w, h, px):
    raw = b"".join(b"\x00" + bytes(px[y * w:(y + 1) * w]) for y in range(h))
    def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 6)) + chunk(b"IEND", b""))

def render(traces, path, target_h=160, max_w=1600, pad=24, r=1.6):
    xs = [p[0] for t in traces for p in t]; ys = [p[1] for t in traces for p in t]
    minx, miny = min(xs), min(ys); w = max(max(xs) - minx, 1); h = max(max(ys) - miny, 1)
    s = min(target_h / h, max_w / w)
    W, H = int(w * s) + 2 * pad, int(h * s) + 2 * pad
    px = bytearray([255]) * (W * H)
    def dot(cx, cy):
        for y in range(int(cy - r - 1), int(cy + r + 2)):
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                if 0 <= x < W and 0 <= y < H and (x - cx) ** 2 + (y - cy) ** 2 <= r * r:
                    px[y * W + x] = 0
    for t in traces:
        q = [((x - minx) * s + pad, (y - miny) * s + pad) for x, y in t]
        dot(*q[0])
        for (x0, y0), (x1, y1) in zip(q, q[1:]):
            n = max(1, int(max(abs(x1 - x0), abs(y1 - y0)) * 2))
            for k in range(1, n + 1):
                dot(x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n)
    png(path, W, H, px)

def main():
    os.makedirs(os.path.join(HERE, "img"), exist_ok=True)
    data = urllib.request.urlopen(URL, timeout=120).read()
    rows = []
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        for m in sorted(tar.getmembers(), key=lambda m: m.name):
            if "/test/" not in m.name or not m.name.endswith(".inkml"):
                continue
            root = ET.parse(tar.extractfile(m)).getroot()
            ann = {a.get("type"): (a.text or "") for a in root.findall("i:annotation", NS)}
            traces = [[tuple(map(float, p.split()[:2])) for p in t.text.strip().split(",") if p.strip()]
                      for t in root.findall("i:trace", NS)]
            render(traces, os.path.join(HERE, "img", ann["sampleId"] + ".png"))
            rows.append({"id": ann["sampleId"], "label": ann.get("label"), "normalized": ann.get("normalizedLabel"),
                         "strokes": len(traces)})
    json.dump(rows, open(os.path.join(HERE, "corpus.json"), "w"), indent=1, ensure_ascii=False)
    print(len(rows), "Formeln gerendert nach img/")

if __name__ == "__main__":
    main()
