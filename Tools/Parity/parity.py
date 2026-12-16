#!/usr/bin/env python3
"""KaTeX parity gate (macOS only).

Usage: python3 Tools/Parity/parity.py [--update]

Takes one sample per command surface, documentation example and fixture: the
example the native KaTeX-font ledger records as covered. ParityProbe measures
each sample with KaTeX 0.19.1 itself (Swift-KaTeX: struts from its HTML for
height and depth, the WebKit layout for the width of inline formulas) and with
the engine's KaTeX-font backend, in ems.

A sample matches when width, height and depth each differ by at most TOLERANCE
ems. The result is compared with Docs/Coverage/parity-katex-fonts.json: the gate
fails when a recorded match no longer matches, and when a new match is not
recorded, so that every gain is recorded in the change that makes it. With
--update, or when there is no ledger yet, the ledger is written from this run.
When the gate fails, it also prints this run's ledger, gzipped and in base64,
so that the ledger can be recorded from the CI log on a machine without
WebKit: python3 Tools/Parity/parity.py --from-log LOG writes it.

A sample that differs is a fallback, not a difference, when KaTeX cannot
describe what it draws: the formula has a character the KaTeX fonts have no
glyph for (katex-font-coverage.txt), which the browser draws in a fallback
font, or KaTeX reports a character without metrics. Formulas KaTeX breaks
into lines compare by width only.
"""
import base64, gzip, json, os, statistics, subprocess, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.normpath(os.path.join(HERE, '..', '..'))
COVERAGE = os.path.join(REPO, 'Docs', 'Coverage')
LEDGER = os.path.join(COVERAGE, 'parity-katex-fonts.json')
TOLERANCE = 0.01

def font_coverage():
    covered = set()
    for line in open(os.path.join(HERE, 'katex-font-coverage.txt')):
        line = line.strip()
        if not line or line.startswith('#'):
            continue
        first, _, last = line.partition('-')
        covered.update(range(int(first, 16), int(last or first, 16) + 1))
    return covered

COVERED = font_coverage()

def outside_fonts(source):
    """Whether the source has a character the KaTeX fonts have no glyph for."""
    return any(ord(ch) > 0x7E and ord(ch) not in COVERED for ch in source)
GROUPS = (('surface', 'surfaces'), ('doc', 'docs'), ('fixture', 'fixtures'), ('katex-test', 'katexTests'))

def samples():
    """One covered example per key, with the modes the corpus gives it."""
    modes = {}
    for line in open(os.path.join(REPO, 'Tools', 'Coverage', 'corpus.jsonl')):
        c = json.loads(line)
        modes.setdefault((c['key'], c['source']), c['modes'])
    native = json.load(open(os.path.join(COVERAGE, 'ledger-native-katex-fonts.json')))
    out = []
    for group, name in GROUPS:
        for e in native[name]:
            if e['status'] == 'covered':
                out.append(dict(group=group, key=e['key'], label=e['label'], source=e['example'],
                                modes=modes.get((e['key'], e['example']), ['inline', 'display'])))
    return out

def probe(sample_rows, work):
    subprocess.run(['swift', 'build', '-c', 'release', '--package-path', HERE, '--product', 'ParityProbe'], check=True)
    bin_path = subprocess.run(['swift', 'build', '-c', 'release', '--package-path', HERE, '--show-bin-path'],
                              check=True, capture_output=True, text=True).stdout.strip()
    samples_path, results_path = os.path.join(work, 'samples.jsonl'), os.path.join(work, 'results.jsonl')
    with open(samples_path, 'w') as f:
        for s in sample_rows:
            f.write(json.dumps({k: s[k] for k in ('group', 'key', 'source', 'modes')}) + '\n')
    subprocess.run([os.path.join(bin_path, 'ParityProbe'), samples_path, results_path], check=True)
    return [json.loads(line) for line in open(results_path)]

def classify(r):
    if r.get('katexError', '').startswith('KaTeX rejects'):
        return 'katex-rejects', None
    if r.get('katexError'):
        return 'unmeasured', None
    if r.get('oursError') or not r.get('ours'):
        return 'ours-fails', None
    k, o = r['katex'], r['ours']
    # KaTeX's lines are bases of their own: only the width compares.
    delta = {} if k.get('lines') else {'height': o['height'] - k['height'], 'depth': o['depth'] - k['depth']}
    if k.get('width') is not None:
        delta['width'] = o['width'] - k['width']
    if not delta:
        return 'unmeasured', None
    worst = max(abs(v) for v in delta.values())
    if worst <= TOLERANCE:
        return 'match', {d: round(v, 4) for d, v in delta.items()}
    # KaTeX measures a character it has no metrics for as empty.
    fallback = k.get('fallback') or outside_fonts(r['source'])
    return ('fallback' if fallback else 'differs'), {d: round(v, 4) for d, v in delta.items()}

LOG_MARK = 'parity-ledger-gzip-base64:'

def from_log(path):
    """Writes the ledger printed in a failed run's CI log."""
    chunks = [line.split(LOG_MARK, 1)[1].strip() for line in open(path, encoding='utf-8') if LOG_MARK in line]
    if not chunks:
        print(f"no ledger in {path}"); return 1
    ledger = json.loads(gzip.decompress(base64.b64decode(''.join(chunks))))
    with open(LEDGER, 'w') as f:
        json.dump(ledger, f, indent=1, ensure_ascii=False); f.write('\n')
    print(f"wrote {os.path.relpath(LEDGER, REPO)} from {path}")
    return 0

def print_ledger(ledger):
    data = base64.b64encode(gzip.compress(json.dumps(ledger, ensure_ascii=False).encode(), mtime=0)).decode()
    for i in range(0, len(data), 4000):
        print(LOG_MARK + data[i:i + 4000])

def main():
    if sys.argv[1:2] == ['--from-log']:
        return from_log(sys.argv[2])
    update = '--update' in sys.argv[1:]
    rows = samples()
    labels = {(s['group'], s['key']): s['label'] for s in rows}
    work = os.path.join(os.environ.get('RUNNER_TEMP') or tempfile.mkdtemp(), 'swift-math-parity')
    os.makedirs(work, exist_ok=True)
    results = probe(rows, work)
    entries, deltas = [], {'width': [], 'height': [], 'depth': []}
    for r in results:
        status, delta = classify(r)
        entry = dict(group=r['group'], key=r['key'], label=labels[(r['group'], r['key'])], source=r['source'],
                     mode=r.get('mode'), status=status)
        if delta:
            entry['delta'] = delta
            for d, v in delta.items():
                deltas[d].append(abs(v))
        if r.get('oursError') or r.get('katexError'):
            entry['error'] = r.get('oursError') or r['katexError']
        elif status == 'unmeasured':
            entry['error'] = "KaTeX's lines are separate bases; only an inline width compares"
        entries.append(entry)
    entries.sort(key=lambda e: (e['group'], e['key']))
    counts = {}
    for e in entries:
        counts[e['status']] = counts.get(e['status'], 0) + 1
    measured = counts.get('match', 0) + counts.get('differs', 0)
    print(f"KaTeX parity, KaTeX fonts, tolerance {TOLERANCE} em: {len(entries)} samples")
    for status in ('match', 'differs', 'fallback', 'ours-fails', 'katex-rejects', 'unmeasured'):
        print(f"  {status:14} {counts.get(status, 0)}")
    if measured:
        print(f"  match rate     {100 * counts.get('match', 0) / measured:.1f} % of measured samples")
    for d, values in deltas.items():
        if values:
            q = statistics.quantiles(values, n=100) if len(values) > 1 else values * 99
            print(f"  |d {d:6}| median {statistics.median(values):.4f}  p90 {q[89]:.4f}  p99 {q[98]:.4f}  max {max(values):.4f} em")
    worst = sorted((e for e in entries if e['status'] == 'differs'),
                   key=lambda e: -max(abs(v) for v in e['delta'].values()))[:30]
    if worst:
        print("  largest differences:")
        for e in worst:
            print(f"    {json.dumps(e['delta'])}  {e['mode']:7} {e['source'][:80]}")
    ledger = dict(tolerance=TOLERANCE, summary=counts, entries=entries)
    with open(os.path.join(work, 'parity-katex-fonts.json'), 'w') as f:
        json.dump(ledger, f, indent=1, ensure_ascii=False); f.write('\n')
    if counts.get('katex-rejects', 0) + counts.get('unmeasured', 0) > len(entries) // 10:
        # Every sample is an example KaTeX accepts; this many failures is a broken probe.
        print("more than a tenth of the samples are unmeasured or rejected by KaTeX; the probe is broken")
        for e in [e for e in entries if e['status'] in ('katex-rejects', 'unmeasured')][:10]:
            print(f"    {e.get('error')}  {e['source'][:60]}")
        return 1
    if update or not os.path.exists(LEDGER):
        with open(LEDGER, 'w') as f:
            json.dump(ledger, f, indent=1, ensure_ascii=False); f.write('\n')
        print(f"wrote {os.path.relpath(LEDGER, REPO)}")
        return 0
    recorded = {(e['group'], e['key']): e['status'] for e in json.load(open(LEDGER))['entries']}
    now = {(e['group'], e['key']): e['status'] for e in entries}
    lost = sorted(k for k, s in recorded.items() if s == 'match' and now.get(k) != 'match')
    gained = sorted(k for k, s in now.items() if s == 'match' and recorded.get(k) != 'match')
    for k in lost:
        print(f"  no longer matches: {labels.get(k, k[1])}")
    for k in gained:
        print(f"  newly matches (unrecorded): {labels.get(k, k[1])}")
    if lost or gained:
        print("parity changed; run with --update and commit the ledger if the change is intended")
        print_ledger(ledger)
        return 1
    print("parity as recorded")
    return 0

if __name__ == '__main__':
    sys.exit(main())
