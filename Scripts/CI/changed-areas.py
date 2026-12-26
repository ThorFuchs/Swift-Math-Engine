#!/usr/bin/env python3
"""Decides which macOS jobs a change needs.

The macOS runners are scarce, so the CI workflows start a macOS job only when a
change touches something that job checks. Everything that is the same on every
platform (the parser, the MathML and Typst output, the language service, the
golden corpus on Linux) is tested on Linux on every change anyway.

Each area below is a list of (pattern, needed) rules; the first pattern that
matches a changed path decides, and a path no rule matches needs the job. So a
new directory runs everything until a rule says otherwise. Patterns use
fnmatch, where `*` also matches `/`.

In CI (GITHUB_EVENT_NAME, GITHUB_EVENT_PATH, GITHUB_OUTPUT set):
  pull_request  the files between the base and the head of the pull request
  push          the files between the previous and the pushed commit
  anything else (workflow_dispatch) every area is needed
When the changed files cannot be determined, every area is needed.

Locally:  python3 Scripts/CI/changed-areas.py --files PATH...
          python3 Scripts/CI/changed-areas.py --diff BASE HEAD
"""
import fnmatch
import json
import os
import subprocess
import sys

# Modules that the native renderer (SwiftMathNative and its closure) does not
# use: the portable products, the Linux backend and the test fixtures.
NOT_NATIVE = [
    'Sources/SwiftMathTypst/*', 'Sources/SwiftMathOMML/*', 'Sources/SwiftMathODF/*', 'Sources/SwiftMathLanguageService/*', 'Sources/SwiftMathEditing/*',
    'Sources/SwiftMathReference/*', 'Sources/SwiftMathBootstrap/*', 'Sources/SwiftMathCLI/*',
    'Sources/SwiftMathFreeType/*', 'Sources/CCairo/*', 'Sources/CFreeType/*',
    'Sources/SwiftMathContractFixtures/*', 'Sources/SwiftMathNativeContractFixtures/*',
    'Sources/SwiftMathFixtureKit/*', 'Sources/*.docc/*',
]
# Files of the Linux-only gates: Typst, OMML and ODF export and the FreeType goldens.
LINUX_GATES = [
    'Tools/Coverage/typst*', 'Tools/Coverage/TypstProbe/*', 'Tools/Coverage/freetype.sh',
    'Tools/Coverage/FreeTypeProbe/*', 'Docs/Coverage/*typst*',
    'Tools/Coverage/omml*', 'Tools/Coverage/OMMLProbe/*', 'Docs/Coverage/*omml*',
    'Tools/Coverage/odf*', 'Tools/Coverage/ODFProbe/*', 'Docs/Coverage/*odf*',
]
# Never needed on macOS: documentation, repository housekeeping, the Linux checks,
# and the packaging of the finished programs, which cli-programs.yml checks itself.
HOUSEKEEPING = [
    '*.md', 'LICENSE', 'NOTICE', '.gitignore', '.spi.yml',
    'Scripts/CI/crash-sites.py', 'Scripts/CI/changed-areas.py', 'Scripts/CI/docs.sh', 'Scripts/Docs/*',
    'Scripts/CLI/*', 'ThirdParty/StaticLinux/*',
]


def rules(needed, not_needed):
    return [(p, True) for p in needed] + [(p, False) for p in not_needed]


AREAS = {
    # "macOS 15 / iOS 18 floors": package tests on Apple Foundation, Core Text
    # and Quartz, the floor client, the macOS API baseline and DocC.
    'apple': rules(
        ['.github/workflows/ci.yml', 'Sources/*', 'Tests/*', 'Package.swift', 'Package.resolved',
         'Tools/API/*', 'Docs/API/*'],
        ['.github/*', 'Tools/*', 'Docs/*', 'Examples/*'] + HOUSEKEEPING),
    # "Native KaTeX coverage gate": the native renderer against the native ledgers.
    'native': rules(['.github/workflows/ci.yml'], ['.github/*'] + NOT_NATIVE + LINUX_GATES) + rules(
        ['Sources/*', 'Package.swift', 'Package.resolved', 'Tools/Coverage/native.py',
         'Tools/Coverage/NativeProbe/*', 'Tools/Coverage/corpus.jsonl', 'Tools/Coverage/ledger.py',
         'Tools/Coverage/golden.py', 'Docs/Coverage/*'],
        ['Tools/*', 'Docs/*', 'Tests/*', 'Scripts/*', 'Examples/*'] + HOUSEKEEPING),
    # "KaTeX parity": the KaTeX-font backend against KaTeX in WebKit.
    'parity': rules(['.github/workflows/ci.yml'], ['.github/*'] + NOT_NATIVE + LINUX_GATES) + rules(
        ['Sources/*', 'Package.swift', 'Package.resolved', 'Tools/Parity/*', 'Tools/Coverage/corpus.jsonl',
         'Docs/Coverage/*'],
        ['Tools/*', 'Docs/*', 'Tests/*', 'Scripts/*', 'Examples/*'] + HOUSEKEEPING),
    # "SwiftMath Gallery": the example app on macOS and iOS (SwiftMathSwiftUI,
    # SwiftMathEditing and SwiftMathReference with what they use).
    'gallery': [('Examples/SwiftMathGallery/*.md', False)] + rules(
                     ['.github/workflows/ci.yml', 'Examples/SwiftMathGallery/*'],
                     ['.github/*', 'Sources/SwiftMathTypst/*', 'Sources/SwiftMathOMML/*', 'Sources/SwiftMathODF/*', 'Sources/SwiftMathBootstrap/*', 'Sources/SwiftMathCLI/*',
                      'Sources/SwiftMathFreeType/*', 'Sources/CCairo/*', 'Sources/CFreeType/*',
                      'Sources/SwiftMathContractFixtures/*', 'Sources/SwiftMathNativeContractFixtures/*',
                      'Sources/SwiftMathFixtureKit/*', 'Sources/*.docc/*']) + rules(
        ['Sources/*', 'Package.swift', 'Package.resolved'],
        ['Tools/*', 'Docs/*', 'Tests/*', 'Scripts/*', 'Examples/*'] + HOUSEKEEPING),
    # "Runtime qualification": the MathML, native and SwiftUI probes on macOS 15
    # and the iOS 18 Simulator. Needs SwiftMathML and SwiftMathSwiftUI as well.
    'qualification': rules(['.github/workflows/qualification.yml', 'Sources/SwiftMathML/*',
                            'Sources/SwiftMathSwiftUI/*', 'Tools/Coverage/Probe/*', 'Tools/Coverage/run.sh'],
                           ['.github/*'] + NOT_NATIVE + LINUX_GATES) + rules(
        ['Sources/*', 'Package.swift', 'Package.resolved', 'Tools/Qualification/*', 'Tools/Coverage/*',
         'Docs/Coverage/*'],
        ['Tools/*', 'Docs/*', 'Tests/*', 'Scripts/*', 'Examples/*'] + HOUSEKEEPING),
}


def needs(area, path):
    # The site job checks all catalogs with the Apple graphs. A SwiftUI
    # article alone does not require the floor clients or runtime probes.
    if fnmatch.fnmatchcase(path, 'Sources/*.docc/*'):
        return False
    for pattern, needed in AREAS[area]:
        if fnmatch.fnmatchcase(path, pattern):
            return needed
    return True


def decide(files):
    """Maps each area to the first file that needs it, or None."""
    if files is None:
        return {area: '(changed files unknown)' for area in AREAS}
    return {area: next((f for f in files if needs(area, f)), None) for area in AREAS}


def git_diff(base, head):
    try:
        out = subprocess.run(['git', 'diff', '--name-only', '--no-renames', '-z', f'{base}...{head}'],
                             check=True, capture_output=True, text=True).stdout
    except subprocess.CalledProcessError as error:
        print(f'::warning::git diff {base}...{head} failed, running every macOS job: {error.stderr.strip()}')
        return None
    return [line for line in out.split("\0") if line]


def changed_files_from_event():
    event_name = os.environ.get('GITHUB_EVENT_NAME', '')
    try:
        event = json.load(open(os.environ['GITHUB_EVENT_PATH']))
    except (KeyError, OSError, ValueError):
        return None
    if event_name == 'pull_request':
        return git_diff(event['pull_request']['base']['sha'], event['pull_request']['head']['sha'])
    if event_name == 'push':
        before = event.get('before', '')
        if not before or set(before) == {'0'} or event.get('forced'):
            return None
        return git_diff(before, event['after'])
    return None


def main(argv):
    if argv[:1] == ['--files']:
        files = argv[1:]
    elif argv[:1] == ['--diff'] and len(argv) == 3:
        files = git_diff(argv[1], argv[2])
    else:
        files = changed_files_from_event()
    decision = decide(files)
    lines = []
    for area, reason in decision.items():
        lines.append(f'{area}={"true" if reason else "false"}')
        print(f'{area:14} {"needed, first file: " + reason if reason else "not needed"}')
    if files is not None:
        print(f'{len(files)} changed files')
    if os.environ.get('GITHUB_OUTPUT'):
        with open(os.environ['GITHUB_OUTPUT'], 'a') as f:
            f.write('\n'.join(lines) + '\n')
    if os.environ.get('GITHUB_STEP_SUMMARY'):
        with open(os.environ['GITHUB_STEP_SUMMARY'], 'a') as f:
            f.write('| macOS job area | Runs | Because of |\n| --- | --- | --- |\n')
            for area, reason in decision.items():
                f.write(f'| {area} | {"yes" if reason else "no"} | {reason or ""} |\n')


if __name__ == '__main__':
    main(sys.argv[1:])
