#!/usr/bin/env python3
"""Bild -> LaTeX: schickt jedes Testbild an ein Modell und schreibt results/<name>.jsonl.
Nur Standardbibliothek. Aufruf:
  python3 run.py anthropic claude-opus-5-5      (braucht ANTHROPIC_API_KEY)
  python3 run.py openai gpt-6.3-astra           (braucht OPENAI_API_KEY)
  python3 run.py gemini gemini-4-argon          (braucht GEMINI_API_KEY)
  python3 run.py fm pcc                         (macOS 27, fm-CLI; 'pcc' oder 'on-device')
Bereits erledigte IDs werden übersprungen, ein Abbruch kann also einfach neu gestartet werden."""
import sys, os, json, time, base64, subprocess, urllib.request, urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
PROMPT = ("Transcribe the handwritten mathematical expression in this image into LaTeX. "
          "Reply with the LaTeX only: no $ or \\( \\) delimiters, no code fences, no explanation.")

def post(url, headers, body, timeout=180):
    req = urllib.request.Request(url, data=json.dumps(body).encode(), headers={"content-type": "application/json", **headers})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)

def anthropic(model, png):
    b = post("https://api.anthropic.com/v1/messages",
             {"x-api-key": os.environ["ANTHROPIC_API_KEY"], "anthropic-version": "2023-06-01"},
             {"model": model, "max_tokens": 1024, "messages": [{"role": "user", "content": [
                 {"type": "image", "source": {"type": "base64", "media_type": "image/png", "data": png}},
                 {"type": "text", "text": PROMPT}]}]})
    return "".join(c.get("text", "") for c in b["content"] if c["type"] == "text"), b.get("usage")

def openai(model, png):
    b = post("https://api.openai.com/v1/responses",
             {"authorization": "Bearer " + os.environ["OPENAI_API_KEY"]},
             {"model": model, "input": [{"role": "user", "content": [
                 {"type": "input_image", "image_url": "data:image/png;base64," + png},
                 {"type": "input_text", "text": PROMPT}]}]})
    out = [c["text"] for o in b.get("output", []) if o.get("type") == "message" for c in o["content"] if c.get("type") == "output_text"]
    return "".join(out), b.get("usage")

def gemini(model, png):
    b = post(f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
             {"x-goog-api-key": os.environ["GEMINI_API_KEY"]},
             {"contents": [{"role": "user", "parts": [
                 {"inline_data": {"mime_type": "image/png", "data": png}}, {"text": PROMPT}]}]})
    parts = b["candidates"][0]["content"].get("parts", [])
    return "".join(p.get("text", "") for p in parts if not p.get("thought")), b.get("usageMetadata")

def fm(model, png_path):
    args = ["fm", "respond", "--image", png_path, PROMPT]
    if model == "pcc":
        args[2:2] = ["--model", "pcc"]
    p = subprocess.run(args, capture_output=True, text=True, timeout=300)
    if p.returncode != 0:
        raise RuntimeError((p.stderr or p.stdout).strip()[:500])
    return p.stdout.strip(), None

def main():
    backend, model = sys.argv[1], sys.argv[2]
    limit = int(sys.argv[3]) if len(sys.argv) > 3 else None
    corpus = json.load(open(os.path.join(HERE, "corpus.json")))[:limit]
    os.makedirs(os.path.join(HERE, "results"), exist_ok=True)
    out = os.path.join(HERE, "results", f"{backend}-{model}.jsonl")
    done = set()
    if os.path.exists(out):
        done = {json.loads(l)["id"] for l in open(out) if l.strip() and "error" not in json.loads(l)}
    with open(out, "a") as f:
        for i, s in enumerate(corpus):
            if s["id"] in done:
                continue
            path = os.path.join(HERE, "img", s["id"] + ".png")
            rec = {"id": s["id"], "backend": backend, "model": model}
            t0 = time.time()
            for attempt in range(4):
                try:
                    if backend == "fm":
                        text, usage = fm(model, path)
                    else:
                        png = base64.b64encode(open(path, "rb").read()).decode()
                        text, usage = globals()[backend](model, png)
                    rec.update(output=text, usage=usage); rec.pop("error", None)
                    break
                except urllib.error.HTTPError as e:
                    rec["error"] = f"HTTP {e.code}: {e.read()[:300].decode(errors='replace')}"
                    if e.code not in (429, 500, 502, 503, 529): break
                except Exception as e:
                    rec["error"] = repr(e)[:500]
                time.sleep(5 * 2 ** attempt)
            rec["seconds"] = round(time.time() - t0, 2)
            f.write(json.dumps(rec, ensure_ascii=False) + "\n"); f.flush()
            print(f"[{i+1}/{len(corpus)}] {s['id']} {'ERR ' + rec['error'][:80] if 'error' in rec else rec['output'][:70]}", flush=True)

if __name__ == "__main__":
    main()
