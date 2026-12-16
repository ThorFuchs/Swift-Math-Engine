#!/usr/bin/env python3
"""Checks that ThirdParty/KaTeX-0.19.1 holds exactly the files PIN.json lists,
byte for byte. `--update` rewrites the digests after a deliberate KaTeX bump."""
import hashlib
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'ThirdParty', 'KaTeX-0.19.1')
PIN = os.path.join(ROOT, 'PIN.json')
LOCAL = {'PIN.json', 'Docs/README.md'}


def actual():
    files = []
    for directory, _, names in os.walk(ROOT):
        for name in names:
            path = os.path.join(directory, name)
            relative = os.path.relpath(path, ROOT).replace(os.sep, '/')
            if relative in LOCAL:
                continue
            data = open(path, 'rb').read()
            files.append({'path': relative, 'bytes': len(data), 'sha256': hashlib.sha256(data).hexdigest()})
    return sorted(files, key=lambda entry: entry['path'])


def main():
    pin = json.load(open(PIN))
    files = actual()
    if '--update' in sys.argv:
        pin['files'] = files
        with open(PIN, 'w') as handle:
            handle.write(json.dumps(pin, indent=2) + '\n')
        print(f'katex-pin: recorded {len(files)} files')
        return 0
    expected = {entry['path']: entry for entry in pin['files']}
    found = {entry['path']: entry for entry in files}
    problems = [f'missing: {path}' for path in sorted(expected.keys() - found.keys())]
    problems += [f'not pinned: {path}' for path in sorted(found.keys() - expected.keys())]
    problems += [f'changed: {path}' for path in sorted(expected.keys() & found.keys()) if expected[path] != found[path]]
    for problem in problems:
        print(f'katex-pin: {problem}', file=sys.stderr)
    if problems:
        return 1
    print(f"katex-pin: {len(files)} files match KaTeX {pin['version']} ({pin['commit'][:7]})")
    return 0


if __name__ == '__main__':
    sys.exit(main())
