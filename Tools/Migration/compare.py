#!/usr/bin/env python3
"""Compare the SVG output of the baseline release and the migrated build (#20).

Usage: python3 Tools/Migration/compare.py <render.json> [--expected FILE] [--identical FONT ...]

Everything outside the path data must be byte-identical, and both builds must
accept and reject the same inputs. Paths are compared as geometry: a closing
line that returns to the subpath's start right before Z is dropped on both
sides, because Swift-Typography reports contours without it and Z draws it.
The segment structure must then match. Coordinate differences are counted and
listed per font; fonts named with --identical must have none.

--expected names a file of recorded changes, one `font/case` per line: the
formulas whose SVG may differ outside the path data, because the migration
changed the output there on purpose (M3 on Core Text: text positions and
metrics now come exactly from font units, see ADR 0005). The set of formulas
that differ must equal the recorded set; the path data of every formula is
still compared as above.
"""
import collections, json, re, sys

TOKEN = re.compile(r'[MLCQZ]|-?\d+(?:\.\d+)?(?:e-?\d+)?')
ARITY = {'M': 2, 'L': 2, 'C': 6, 'Q': 4, 'Z': 0}


def subpaths(data):
    tokens, i, result = TOKEN.findall(data), 0, []
    while i < len(tokens):
        command = tokens[i]
        n = ARITY[command]
        values = tuple(float(x) for x in tokens[i + 1:i + 1 + n])
        i += 1 + n
        if command == 'M':
            result.append([])
        result[-1].append((command, values))
    return result


def canonical(data, counter):
    result = []
    for sub in subpaths(data):
        start = sub[0][1]
        if len(sub) > 2 and sub[-1][0] == 'Z' and sub[-2][0] == 'L' and sub[-2][1] == start:
            del sub[-2]
            counter['closing lines dropped'] += 1
        result.append(sub)
    return result


def main():
    args = sys.argv[1:]
    identical = set(args[args.index('--identical') + 1:]) if '--identical' in args else set()
    expected = set()
    if '--expected' in args:
        with open(args[args.index('--expected') + 1]) as f:
            expected = {line.strip() for line in f if line.strip() and not line.startswith('#')}
    changed = set()
    runs = json.load(open(args[0]))
    stats, deltas, failures = collections.Counter(), collections.Counter(), []
    for key, value in sorted(runs.items()):
        font = key.split('/')[0]
        (base_status, base, _), (stage_status, stage, _) = value['base'], value['migrated']
        if base_status != stage_status:
            failures.append(f'{key}: status {base_status} → {stage_status}')
            continue
        if base_status != 0:
            stats[(font, 'rejected by both')] += 1
            continue
        paths_a, paths_b = re.findall(r' d="([^"]*)"', base), re.findall(r' d="([^"]*)"', stage)
        if len(paths_a) != len(paths_b):
            failures.append(f'{key}: path count {len(paths_a)} → {len(paths_b)}')
            continue
        outside_a, outside_b = re.sub(r' d="[^"]*"', '', base), re.sub(r' d="[^"]*"', '', stage)
        if outside_a != outside_b:
            changed.add(key)
            if key not in expected:
                at = next(i for i, (x, y) in enumerate(zip(outside_a + '\0', outside_b + '\1')) if x != y)
                failures.append(f'{key}: SVG differs outside path data at {at}: '
                                f'{outside_a[max(0, at - 40):at + 40]!r} → {outside_b[max(0, at - 40):at + 40]!r}')
                continue
        same = True
        for a, b in zip(paths_a, paths_b):
            ca, cb = canonical(a, stats), canonical(b, collections.Counter())
            if [[e[0] for e in s] for s in ca] != [[e[0] for e in s] for s in cb]:
                failures.append(f'{key}: segment structure differs')
                same = None
                break
            for sa, sb in zip(ca, cb):
                for ea, eb in zip(sa, sb):
                    for x, y in zip(ea[1], eb[1]):
                        if x != y:
                            same = False
                            deltas[(font, round(abs(x - y), 4))] += 1
        if same is not None:
            stats[(font, 'geometry identical' if same else 'coordinates differ')] += 1
    print('| font | rendered, geometry identical | rendered, coordinates differ | rejected by both | coordinate deltas (pt: count) |')
    print('|---|---|---|---|---|')
    for font in ('katex', 'stix', 'plex'):
        ds = sorted((d, n) for (f, d), n in deltas.items() if f == font)
        shown = ', '.join(f'{d:g}: {n}' for d, n in ds) or '—'
        print(f"| {font} | {stats[(font, 'geometry identical')]} | {stats[(font, 'coordinates differ')]} "
              f"| {stats[(font, 'rejected by both')]} | {shown} |")
        if font in identical and ds:
            failures.append(f'{font}: {sum(n for _, n in ds)} coordinates differ')
    print(f"\nRedundant closing lines dropped by Swift-Typography: {stats['closing lines dropped']}")
    if expected:
        print(f'Recorded changes outside the path data: {len(changed & expected)} of {len(expected)}')
        for key in sorted(expected - changed):
            failures.append(f'{key}: recorded as changed, but identical to the baseline')
    if failures:
        print('\nFAIL')
        for f in failures:
            print('-', f)
        sys.exit(1)
    print('PASS')


if __name__ == '__main__':
    main()
