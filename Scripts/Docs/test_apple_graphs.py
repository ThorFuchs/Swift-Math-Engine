"""Offline checks for site builds with relocated Apple symbols."""
import contextlib
import importlib.util
import json
import io
import os
import tarfile
from unittest.mock import patch
from pathlib import Path
import runpy
import subprocess
import tempfile
import unittest

spec = importlib.util.spec_from_file_location('graphs', Path(__file__).with_name('apple-graphs.py'))
graphs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(graphs)


class AppleGraphs(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.source = self.root / 'checkout'
        self.git('init', '-q', str(self.source), cwd=self.root)
        self.commit('Sources/SwiftMathNative/Render.swift')

    def git(self, *args, cwd=None):
        subprocess.run(['git', *args], cwd=cwd or self.source, check=True)

    def commit(self, file):
        path = self.source / file
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('change')
        self.git('add', file)
        self.git('-c', 'user.name=Test', '-c', 'user.email=test@example.invalid',
                 'commit', '-qm', 'fixture')
        return graphs.key(self.source)

    def test_catalog_does_not_schedule_native_tests(self):
        rules = runpy.run_path(str(Path(__file__).parents[1] / 'CI/changed-areas.py'))
        article = 'Sources/SwiftMathSwiftUI/SwiftMathSwiftUI.docc/Intro.md'
        source = 'Sources/SwiftMathSwiftUI/View.swift'
        self.assertFalse(any(rules['decide']([article]).values()))
        self.assertTrue(all(rules['decide']([source, article]).values()))
        before = self.commit(source)
        base = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=self.source, text=True).strip()
        (self.source / article).parent.mkdir(parents=True)
        self.git('mv', source, article)
        self.assertNotEqual(before, self.commit(article))
        with contextlib.chdir(self.source):
            self.assertIn(source, rules['git_diff'](base, 'HEAD'))

    def test_key(self):
        key = graphs.key(self.source)
        for file in ('Sources/SwiftMathNative/API.docc/Intro.md', 'Docs/Site/index.html',
                     'Sources/SwiftMathCLI/Version.swift', 'Docs/Papers/study.pdf'):
            self.assertEqual(self.commit(file), key)
        for file in ('Package.swift', 'Package.resolved', 'Sources/SwiftMathQuartz/Draw.swift',
                     'Sources/SwiftMathSwiftUI/View.swift', 'Sources/NewTarget/New.swift'):
            new = self.commit(file)
            self.assertNotEqual(new, key)
            key = new

    def revision(self):
        return subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=self.source, text=True).strip()

    def test_catalog_match_is_stricter_than_graph_match(self):
        base = self.revision()
        self.commit('Sources/SwiftMathCLI/Version.swift')
        self.assertTrue(graphs.compatible(self.source, base))
        for path in ('Sources/SwiftMathSwiftUI/UI.docc/Intro.md', 'Package.resolved',
                     'Sources/SwiftMathNative/Renderer.swift', 'Docs/Site/theme-settings.json'):
            before = self.revision()
            self.commit(path)
            self.assertFalse(graphs.compatible(self.source, before))

    @patch.dict(os.environ, GITHUB_REPOSITORY='a/b')
    def test_restore_release_catalogs(self):
        old = 'a' * 40
        bundle = self.root / 'artifact.tar'
        new = self.revision()
        out = self.root / 'catalogs'
        with tarfile.open(bundle, 'w') as archive:
            def add(name, content):
                entry = tarfile.TarInfo('./' + name)
                entry.size = len(content)
                archive.addfile(entry, io.BytesIO(content))
            add('build-info.json', json.dumps(dict(repository='a/b', mode='release',
                commit=old, pathPrefix='/Swift-Math-Engine/')).encode())
            add('index.html', b'old landing page')
            for module, symbol in zip(graphs.MODULES, ('mathview', 'renderresult/renderedformula')):
                add(module + '/index.html', b'<body><template id="custom-header">old</template></body>')
                add(f'{module}/data/documentation/{module.lower()}/{symbol}.json',
                    json.dumps({'metadata': {'remoteSource': {'url': f'/blob/{old}/Sources/Foo'}}}).encode())
        graphs.restore_catalogs(self.source, bundle, old, out)
        self.assertEqual(len(list(out.iterdir())), 2)
        for page in out.glob('*/index.html'):
            self.assertEqual(page.read_bytes(), b'<body></body>')
        for data in out.rglob('*.json'):
            self.assertIn(new, data.read_text())
        with self.assertRaises(ValueError):
            graphs.restore_catalogs(self.source, bundle, 'b' * 40, out)

    def test_trust(self):
        run = dict(path='.github/workflows/docs-site.yml', conclusion='success',
                   head_repository={'full_name': 'a/b'}, event='workflow_dispatch', head_branch='main')
        self.assertTrue(graphs.trusted(run, 'a/b'))
        self.assertTrue(graphs.trusted(dict(run, event='release', head_branch='1.1.1'), 'a/b'))
        for change in (dict(event='pull_request'), dict(head_branch='pr'), dict(conclusion='failure'),
                       dict(path='unrelated'), dict(head_repository={'full_name': 'other/fork'})):
            self.assertFalse(graphs.trusted(dict(run, **change), 'a/b'))

    def test_round_trip(self):
        bundle = self.root / 'bundle'
        output = self.root / 'out'
        for module in graphs.MODULES:
            graph = dict(module=dict(name=module, platform={'vendor': 'apple'}),
                         symbols=[{'location': {'uri': self.source.as_uri() + '/Sources/file.swift'}}])
            (self.root / (module + '.symbols.json')).write_text(json.dumps(graph))
        graphs.transfer(self.source, self.root, bundle, True)
        target = self.root / 'consumer'
        self.source.rename(target)
        graphs.transfer(target, bundle, output, False)
        for file in output.glob('*.json'):
            self.assertIn(target.as_uri(), file.read_text())
            self.assertNotIn(self.source.as_uri(), (bundle / file.name).read_text())
        (bundle / 'identity.txt').write_text('wrong')
        with self.assertRaises(ValueError):
            graphs.transfer(target, bundle, output, False)

    def test_missing_and_linux_inputs(self):
        with self.assertRaises(FileNotFoundError):
            graphs.transfer(self.source, self.root, self.root / 'bad', True)
        graph = dict(module=dict(name=graphs.MODULES[0], platform={'vendor': 'unknown'}), symbols=[{}])
        (self.root / (graphs.MODULES[0] + '.symbols.json')).write_text(json.dumps(graph))
        with self.assertRaises(ValueError):
            graphs.transfer(self.source, self.root, self.root / 'bad', True)


if __name__ == '__main__':
    unittest.main()
