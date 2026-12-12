#!/usr/bin/env python3
"""Fail when library sources can trap on input.

Forbidden in Sources/: force unwraps (`x!`), `try!`, `as!`, `fatalError`,
`precondition` and `preconditionFailure`. A line that must keep one says
why in a `// checked:` comment on the same line.
"""
import glob, re, sys

trap = re.compile(r'[A-Za-z0-9_)\]}]!(?!=)|\bfatalError\(|\bprecondition(Failure)?\(')
found = []
for path in sorted(glob.glob('Sources/**/*.swift', recursive=True)):
    for number, line in enumerate(open(path, encoding='utf-8'), 1):
        if '// checked:' in line:
            continue
        code = re.sub(r'#"(.*?)"#', '""', line)
        code = re.sub(r'"(\\.|[^"\\])*"', '""', code).split('//')[0]
        if trap.search(code):
            found.append(f'{path}:{number}: {line.strip()}')
if found:
    print('Sites that can trap (fix them, or say why with // checked:):')
    print('\n'.join(found))
    sys.exit(1)
print('No unchecked trap sites in Sources/.')
