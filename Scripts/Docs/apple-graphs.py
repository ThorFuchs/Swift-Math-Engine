"""Carry public Apple symbol graphs between checkouts, never build products.

Only successful production runs of this repository's site workflow can supply
a previous bundle. Pull requests may consume one but cannot publish one.
"""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import re
import tarfile

MODULES = ('SwiftMathSwiftUI', 'SwiftMathNative')
# These targets are outside the dependency closure of both Apple products.
# A manifest change always invalidates the key. Include unknown targets.
UNRELATED = {'SwiftMathCLI', 'SwiftMathTypst', 'SwiftMathOMML', 'SwiftMathODF',
             'SwiftMathLanguageService', 'SwiftMathEditing', 'SwiftMathReference',
             'SwiftMathFreeType', 'CCairo', 'CFontconfig', 'CFreeType', 'CHarfBuzz'}
PLACEHOLDER = 'file:///__swift_math_sources__/'


def key(source):
    digest = hashlib.sha256(Path(__file__).read_bytes())
    # ls-tree includes modes, paths and blob IDs. DocC converts the current
    # catalog on every build, including changes to articles and tutorials.
    tree = subprocess.check_output(['git', '-C', source, 'ls-tree', '-rz', 'HEAD',
                                    '--', 'Sources'])
    for item in tree.split(b'\0'):
        if not item:
            continue
        path = item.split(b'\t', 1)[1].decode()
        if path.startswith('Sources/') and (path.split('/')[1] in UNRELATED or '.docc/' in path):
            continue
        digest.update(item + b'\0')
    # Include the dependency lockfile and any toolchain-specific manifests.
    manifest = subprocess.check_output(['git', '-C', source, 'ls-tree', '-z', 'HEAD'])
    for item in manifest.split(b'\0'):
        if item and item.split(b'\t', 1)[1].startswith(b'Package'):
            digest.update(item + b'\0')
    return 'apple-xcode27-' + digest.hexdigest()


def trusted(run, repo):
    return (run.get('path') == '.github/workflows/docs-site.yml'
            and run.get('head_repository', {}).get('full_name') == repo
            and run.get('conclusion') == 'success'
            and (run.get('event') == 'release' or
                 (run.get('event') == 'workflow_dispatch' and run.get('head_branch') == 'main')))


def compatible(source, old):
    # A compiled archive is less flexible than a graph. Even an edited
    # tutorial or a theme change invalidates this fallback. Only CLI version
    # metadata can change inside Sources.
    if not re.fullmatch('[a-f0-9]{40}', old):
        return False
    return subprocess.run([
        'git', '-C', source, 'diff', '--quiet', '--no-renames', old, 'HEAD', '--',
        'Sources', 'Package*', 'Docs/Site/theme-settings.json',
        ':(exclude)Sources/SwiftMathCLI/Version.swift'
    ]).returncode == 0


def restore_catalogs(source, archive, old, target):
    """Reuse only two static DocC trees, never unpack the entire site."""
    rev = subprocess.check_output(['git', '-C', source, 'rev-parse', 'HEAD'], text=True).strip()
    if not re.fullmatch('[a-f0-9]{40}', old):
        raise ValueError('Missing source revision')
    with tarfile.open(archive, 'r:') as bundle:
        info = json.load(bundle.extractfile('./build-info.json'))
        if (info['mode'] != 'release' or info['commit'] != old
                or info['repository'] != os.environ['GITHUB_REPOSITORY']
                or info['pathPrefix'] != '/Swift-Math-Engine/'):
            raise ValueError('Unexpected production site')
        for member in bundle:
            path = Path(member.name)
            if member.isdir() or not path.parts or path.parts[0] not in MODULES:
                continue
            if not member.isfile() or '..' in path.parts:
                raise ValueError('Unsafe archive entry')
            output = target / (path.parts[0] + '.doccarchive') / Path(*path.parts[1:])
            output.parent.mkdir(exist_ok=True, parents=True)
            data = bundle.extractfile(member).read()
            if output.suffix == '.html':
                # site.py installs a fresh header for this tag or preview.
                data = re.sub(b'<template id="custom-header">.*?</template>', b'', data, flags=re.S)
            if output.suffix == '.json':
                data = data.replace(old.encode(), rev.encode())
            output.write_bytes(data)
    for module, symbol in zip(MODULES, ('mathview', 'renderresult/renderedformula')):
        page = target / (module + '.doccarchive') / 'data/documentation' / module.lower() / (symbol + '.json')
        link = json.loads(page.read_bytes())['metadata']['remoteSource']['url']
        if f'/blob/{rev}/Sources/' not in link:
            raise ValueError(f'Unexpected source link for {symbol}')


def lookup(name, source):
    repo = os.environ['GITHUB_REPOSITORY']
    def fetch(path):
        return json.loads(subprocess.check_output(['gh', 'api', f'repos/{repo}/actions/{path}']))
    for item in fetch('artifacts?name=' + name)['artifacts']:
        if item['expired'] or item['name'] != name:
            continue
        run_id = item['workflow_run']['id']
        if trusted(fetch(f'runs/{run_id}'), repo):
            return str(run_id), name, ''
    # Bootstrap the graph-based workflow from a successful tagged release.
    # Dispatch runs may document a commit different from their workflow SHA.
    for item in fetch('artifacts?name=github-pages')['artifacts']:
        if item['expired'] or item['name'] != 'github-pages':
            continue
        run_id = item['workflow_run']['id']
        run = fetch(f'runs/{run_id}')
        if trusted(run, repo) and run['event'] == 'release' and compatible(source, run['head_sha']):
            return str(run_id), 'github-pages', run['head_sha']
    return '', name, ''


def transfer(source, graphs, target, exporting):
    # DocC resolves source links relative to the local checkout. Do not retain
    # the producer's path or commit when rendering a different release.
    here = Path(source).resolve().as_uri() + '/'
    old, new = (here, PLACEHOLDER) if exporting else (PLACEHOLDER, here)
    expected = key(source)
    target.mkdir(exist_ok=True, parents=True)
    if not exporting and (graphs / 'identity.txt').read_text() != expected:
        raise ValueError('Apple symbol graph input mismatch')
    for module in MODULES:
        files = [graphs / f'{module}.symbols.json', *graphs.glob(f'{module}@*.symbols.json')]
        for path in files:
            text = path.read_text().replace(old, new)
            data = json.loads(text)
            if path == files[0]:
                info = data['module']
                if (info['name'] != module or info['platform']['vendor'] != 'apple'
                        or not data.get('symbols')):
                    raise ValueError(f'Expected Apple symbols for {module}')
            (target / path.name).write_text(text)
    if exporting:
        (target / 'identity.txt').write_text(expected)


if __name__ == '__main__':
    command, source, *args = sys.argv[1:]
    if command == 'plan':
        name = key(source)
        run, artifact, previous = lookup(name, source)
        print(f'name={artifact}')
        print(f'run={run}')
        print(f'previous={previous}')
    elif command == 'catalogs':
        restore_catalogs(source, Path(args[0]), args[1], Path(args[2]))
    elif command in ('export', 'restore'):
        transfer(source, Path(args[0]), Path(args[1]), command == 'export')
    else:
        sys.exit('Expected plan, export or restore')
