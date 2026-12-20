#!/usr/bin/env python3
"""Public API baseline.

Dumps the public symbol graphs of the package and reduces the modules a client
can import to one sorted text list per module: every public declaration and
every protocol conformance. The lists for this platform are compared with the
committed baseline in Docs/API/<platform>; any difference fails, so every API
change is reviewed in the diff of that baseline. It also fails when a public
declaration has no documentation comment, and when the comment of a function,
initializer or subscript leaves out its parameters (`- Parameter`,
`- Parameters`), its result (`- Returns`) or what it throws (`- Throws`).

Usage:
  python3 Tools/API/api.py               # compare with the baseline
  python3 Tools/API/api.py --update      # rewrite the baseline after a deliberate change
  python3 Tools/API/api.py --out DIR     # also write the current lists to DIR (CI keeps them)

The modules are the library products and the modules they re-export with
@_exported. Package-internal modules use `package` access and have no public
symbols. Symbols that Swift synthesizes from protocol extensions (for example
`!=` from Equatable) are left out: they follow from the conformances, which are
listed, and their spelling changes between compilers.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
PLATFORM = 'macos' if sys.platform == 'darwin' else 'linux'
MODULES = {
    'linux': ['SwiftMathModel', 'SwiftMathNative', 'SwiftMathML', 'SwiftMathLanguageService', 'SwiftMathEditing', 'SwiftMathReference', 'SwiftMathTypst', 'SwiftMathOMML', 'SwiftMathODF'],
    'macos': ['SwiftMathModel', 'SwiftMathNative', 'SwiftMathQuartz', 'SwiftMathML', 'SwiftMathSwiftUI', 'SwiftMathLanguageService', 'SwiftMathEditing', 'SwiftMathReference', 'SwiftMathTypst', 'SwiftMathOMML', 'SwiftMathODF'],
}[PLATFORM]
BASELINE = os.path.join(ROOT, 'Docs', 'API', PLATFORM)
# Marker conformances the compiler adds on its own; Sendable already implies SendableMetatype.
IMPLIED = {'Swift.SendableMetatype', 'Swift.Copyable', 'Swift.Escapable', 'Swift.BitwiseCopyable'}


def dump_graphs():
    out = subprocess.run(['swift', 'package', '--package-path', ROOT, 'dump-symbol-graph',
                          '--minimum-access-level', 'public'], capture_output=True, text=True)
    if out.returncode != 0:
        sys.exit(out.stdout + out.stderr)
    match = re.search(r'Files written to (.+)', out.stdout + out.stderr)
    if not match:
        sys.exit('dump-symbol-graph did not say where it wrote the graphs:\n' + out.stdout + out.stderr)
    return match.group(1).strip()


def declaration(symbol):
    text = ''.join(f['spelling'] for f in symbol.get('declarationFragments', []))
    text = re.sub(r'\s+', ' ', text).strip()
    constraints = symbol.get('swiftExtension', {}).get('constraints', [])
    if constraints:
        text += ' where ' + ', '.join(
            f"{c['lhs']} {':' if c['kind'] == 'conformance' else '=='} {c['rhs']}" for c in constraints)
    for item in symbol.get('availability', []):
        if item.get('isUnconditionallyDeprecated') or 'deprecated' in item:
            text += ' [deprecated]'
            break
    return text


CALLABLE = {'swift.func', 'swift.method', 'swift.type.method', 'swift.init', 'swift.subscript',
            'swift.type.subscript'}
# Witnesses of standard protocols, whose meaning the protocol documents.
WITNESSES = {'init(from:)', 'encode(to:)', 'hash(into:)'}


def missing_sections(symbol):
    """The callout sections a callable's documentation comment leaves out."""
    if symbol['kind']['identifier'] not in CALLABLE or symbol['pathComponents'][-1] in WITNESSES:
        return []
    doc = '\n'.join(line['text'] for line in symbol['docComment'].get('lines', []))
    signature = symbol.get('functionSignature', {})
    missing = []
    if signature.get('parameters') and not re.search(r'^\s*- Parameters?\b', doc, re.M):
        missing.append('Parameters')
    returns = ''.join(f['spelling'] for f in signature.get('returns', []))
    if symbol['kind']['identifier'] != 'swift.init' and returns not in ('', '()', 'Void') \
            and not re.search(r'^\s*- Returns:', doc, re.M):
        missing.append('Returns')
    declaration = ''.join(f['spelling'] for f in symbol.get('declarationFragments', []))
    if re.search(r'\bthrows\b', declaration) and not re.search(r'^\s*- Throws:', doc, re.M):
        missing.append('Throws')
    return missing


def module_lines(directory, module, undocumented):
    with open(os.path.join(directory, module + '.symbols.json')) as handle:
        graph = json.load(handle)
    names = {}
    lines = set()
    for symbol in graph['symbols']:
        precise = symbol['identifier']['precise']
        path = '.'.join(symbol['pathComponents'])
        names[precise] = path
        if '::SYNTHESIZED::' in precise:
            continue
        lines.add(f'{path}: {declaration(symbol)}')
        # Declarations the compiler writes (Codable, memberwise) have no location.
        location = symbol.get('location')
        if location and not symbol.get('docComment'):
            file = location['uri'].split('/Sources/')[-1]
            undocumented.add(f"Sources/{file}:{location['position']['line'] + 1}: {path}")
        elif location and (missing := missing_sections(symbol)):
            file = location['uri'].split('/Sources/')[-1]
            undocumented.add(f"Sources/{file}:{location['position']['line'] + 1}: {path} "
                             f"(no {', '.join(missing)})")
    for relation in graph['relationships']:
        if relation['kind'] != 'conformsTo' or '::SYNTHESIZED::' in relation['source']:
            continue
        source = names.get(relation['source'])
        if source is None:
            continue
        target = names.get(relation['target']) or relation.get('targetFallback') or relation['target']
        if target in IMPLIED:
            continue
        lines.add(f'{source}: conforms to {target}')
    return sorted(lines)


def main():
    update = '--update' in sys.argv
    out = sys.argv[sys.argv.index('--out') + 1] if '--out' in sys.argv else None
    directory = dump_graphs()
    failed = False
    undocumented = set()
    for module in MODULES:
        lines = module_lines(directory, module, undocumented)
        text = ''.join(line + '\n' for line in lines)
        path = os.path.join(BASELINE, module + '.txt')
        if out:
            os.makedirs(out, exist_ok=True)
            with open(os.path.join(out, module + '.txt'), 'w') as handle:
                handle.write(text)
        if update:
            os.makedirs(BASELINE, exist_ok=True)
            with open(path, 'w') as handle:
                handle.write(text)
            print(f'{module}: {len(lines)} lines written to {os.path.relpath(path, ROOT)}')
            continue
        old = open(path).read().splitlines() if os.path.exists(path) else []
        added = sorted(set(lines) - set(old))
        removed = sorted(set(old) - set(lines))
        if not added and not removed:
            print(f'{module}: {len(lines)} lines, as recorded')
            continue
        failed = True
        print(f'{module}: the public API differs from {os.path.relpath(path, ROOT)}')
        for line in removed:
            print(f'  - {line}')
        for line in added:
            print(f'  + {line}')
    if undocumented:
        print(f'{len(undocumented)} public declarations have no documentation comment, '
              'or one without the sections of its parameters, result or errors:')
        for line in sorted(undocumented):
            print(f'  {line}')
        failed = True
    if failed:
        sys.exit('\nIf the change is deliberate, run `python3 Tools/API/api.py --update` on this platform, '
                 'note it in CHANGELOG.md and commit the baseline. Removed or changed lines break clients.')


if __name__ == '__main__':
    main()
