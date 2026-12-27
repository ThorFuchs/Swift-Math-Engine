#!/usr/bin/env python3
"""Tests of the documentation site's release decisions, template and checks.

    python3 Scripts/Docs/test_docs_site.py
"""
import importlib.util
import json
import os
import shutil
import sys
import tempfile
import unittest
from types import SimpleNamespace

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name, file):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, file))
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


resolve = load('resolve_release', 'resolve-release.py')
site = load('site', 'site.py')
check = load('check_site', 'check-site.py')


def release(tag, draft=False, prerelease=False, assets=()):
    return {'tag_name': tag, 'draft': draft, 'prerelease': prerelease,
            'html_url': f'https://github.com/o/r/releases/tag/{tag}', 'published_at': '2026-12-18T14:28:30Z',
            'assets': [{'name': a, 'browser_download_url': f'https://example.invalid/{a}'} for a in assets]}


RELEASES = [release('1.1.0-rc.1', prerelease=True), release('1.0.1', assets=['Gallery.dmg']), release('1.0.0'),
            release('1.0.0-rc.3', prerelease=True), release('2.0.0', draft=True)]
SHAS = {'1.0.1': 'a' * 40, '1.0.0': 'b' * 40, '1.1.0': 'c' * 40}


def published(tag, **flags):
    return {'action': 'published', 'release': release(tag, **flags)}


class ReleaseDecisions(unittest.TestCase):
    def decide(self, name, event, ref='refs/tags/x', releases=RELEASES):
        return resolve.decide(name, event, ref, 'main', releases, SHAS.__getitem__)

    def test_newest_stable_release_is_published(self):
        plan = self.decide('release', published('1.0.1'))
        self.assertEqual((plan['deploy'], plan['mode'], plan['tag'], plan['sha']), (True, 'release', '1.0.1', 'a' * 40))
        self.assertEqual(plan['assets'][0]['name'], 'Gallery.dmg')

    def test_older_tag_is_not_published(self):
        with self.assertRaisesRegex(resolve.Rejected, 'not the newest stable release'):
            self.decide('release', published('1.0.0'))

    def test_prerelease_and_draft_are_not_published(self):
        with self.assertRaisesRegex(resolve.Rejected, 'prerelease'):
            self.decide('release', published('1.1.0-rc.1', prerelease=True))
        with self.assertRaisesRegex(resolve.Rejected, 'draft'):
            self.decide('release', published('2.0.0', draft=True))

    def test_prerelease_version_without_flag_is_not_published(self):
        with self.assertRaisesRegex(resolve.Rejected, 'not a stable version'):
            self.decide('release', published('1.1.0-rc.1'))

    def test_edited_release_is_not_published(self):
        with self.assertRaisesRegex(resolve.Rejected, 'not published'):
            self.decide('release', {'action': 'edited', 'release': release('1.0.1')})

    def test_rejections_of_releases_do_not_fail_the_run(self):
        try:
            self.decide('release', published('1.0.0'))
        except resolve.Rejected as rejected:
            self.assertFalse(rejected.fatal)

    def test_manual_rebuild_resolves_current_stable_release(self):
        plan = self.decide('workflow_dispatch', {}, ref='refs/heads/main')
        self.assertEqual((plan['deploy'], plan['tag'], plan['sha']), (True, '1.0.1', 'a' * 40))

    def test_manual_rebuild_from_other_ref_fails(self):
        for ref in ('refs/heads/feature', 'refs/tags/1.0.0'):
            with self.assertRaises(resolve.Rejected) as context:
                self.decide('workflow_dispatch', {}, ref=ref)
            self.assertTrue(context.exception.fatal)

    def test_manual_rebuild_without_stable_release_fails(self):
        with self.assertRaisesRegex(resolve.Rejected, 'no stable release'):
            self.decide('workflow_dispatch', {}, ref='refs/heads/main', releases=[release('1.0.0-rc.1', prerelease=True)])

    def test_pull_request_is_a_preview(self):
        event = {'pull_request': {'number': 7, 'head': {'sha': 'd' * 40}}}
        plan = self.decide('pull_request', event)
        self.assertEqual((plan['build'], plan['deploy'], plan['mode'], plan['sha']), (True, False, 'preview', 'd' * 40))

    def test_highest_version_wins_over_list_order(self):
        newer = [release('1.0.10'), release('1.0.9'), release('1.0.2')]
        self.assertEqual(resolve.latest_stable(newer)['tag_name'], '1.0.10')

    def test_recheck_refuses_stale_builds(self):
        resolve.recheck('1.0.1', 'a' * 40, RELEASES, SHAS.__getitem__)
        with self.assertRaisesRegex(resolve.Rejected, 'no longer the newest'):
            resolve.recheck('1.0.1', 'a' * 40, RELEASES + [release('1.1.0')], SHAS.__getitem__)
        with self.assertRaisesRegex(resolve.Rejected, 'moved'):
            resolve.recheck('1.0.1', 'e' * 40, RELEASES, SHAS.__getitem__)


class GalleryDownloads(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = os.path.abspath(os.path.join(HERE, '..', '..'))
        args = SimpleNamespace(tooling=root, source=root, out=tmp.name, config='Docs/Site/site.json',
                               mode='release', release_assets=os.path.join(tmp.name, 'assets.json'))
        self.page = site.Site(args)
        args.tag = self.page.version
        self.image = f'SwiftMath-Gallery-{args.tag}.dmg'
        self.base = f'{self.page.repo_url}/releases/download/{args.tag}/'
        self.pair = [self.image, self.image + '.sha256']

    def render(self, names, base=None):
        with open(self.page.args.release_assets, 'w') as stream:
            json.dump([{'name': n, 'url': (base or self.base) + n} for n in names], stream)
        self.page.release_assets()
        template = site.read(os.path.join(self.page.tooling, self.page.config['template']))
        return site.render_template(template, self.page.flags, lambda k: self.page.values.get(k, ''))

    def test_matching_pair(self):
        page = self.render(self.pair + ['Other.dmg'])
        for name in self.pair:
            self.assertIn(f'href="{self.base}{name}"', page)
        self.assertIn('href="#gallery-app"', page)
        self.assertNotIn('Other.dmg', page)
        self.assertNotIn('id="gallery-run"', page)

    def test_keep_source_for_partial_or_wrong_release(self):
        for names in ([], self.pair[:1], self.pair[1:], ['Other.dmg', 'Other.dmg.sha256']):
            with self.subTest(names=names):
                page = self.render(names)
                self.assertIn('id="gallery-run"', page)
                self.assertNotIn('href="#gallery-app"', page)
                self.assertNotIn('Download Gallery for Mac', page)
        self.assertNotIn('Download Gallery for Mac', self.render(self.pair, 'https://example.invalid/'))

    def test_preview_keeps_source(self):
        self.page.args.mode = 'preview'
        self.assertIn('id="gallery-run"', self.render(self.pair))


class Reference(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = os.path.abspath(os.path.join(HERE, '..', '..'))
        args = SimpleNamespace(tooling=self.root, source=self.root, out=tmp.name, config='Docs/Site/site.json', mode='preview')
        self.page = site.Site(args)
        self.calls = []

        def cli(arguments, stdin):
            self.calls.append((arguments, stdin))
            return '<svg width="40.4" height="20"/>'
        self.page.cli = cli

    def test_every_example_is_drawn_in_both_schemes_and_explained(self):
        self.page.reference()
        catalogue = json.loads(site.read(os.path.join(self.root, self.page.config['reference']['catalogue'])))
        examples = [e for p in catalogue['pages'] for s in p['sections'] for g in s['groups'] for e in g['examples']]
        self.assertEqual(self.page.pages, {'chemistry': {'route': 'chemistry/', 'examples': len(examples)}})
        self.assertEqual([stdin for _, stdin in self.calls[::2]], [e['source'] for e in examples])
        self.assertEqual(['--display' in a for a, _ in self.calls[::2]], [e['mode'] == 'display' for e in examples])
        text = self.page.values['chemistry_sections']
        self.assertEqual(text.count('<figure>'), len(examples))
        self.assertNotIn('`', text)
        self.assertIn('<code>\\ce{CO2 + C -&gt; 2 CO}</code>', text)
        self.assertIn('id="quantities-and-units"', text)
        self.assertEqual(self.page.values['chemistry_highlights'].count('<figure>'),
                         len(self.page.config['reference']['highlights']))

    def test_a_release_without_the_catalogue_has_no_page(self):
        self.page.source = self.page.out
        self.page.reference()
        self.assertEqual((self.page.pages, self.calls), ({}, []))
        self.assertNotIn('chemistry', self.page.flags)
        template = site.read(os.path.join(self.root, self.page.config['template']))
        self.assertNotIn('chemistry', site.render_template(template, self.page.flags, lambda k: '').lower())

    def test_an_unknown_highlight_fails(self):
        self.page.config['reference']['highlights'] = ['x']
        with self.assertRaisesRegex(site.SiteError, 'lacks the highlights x'):
            self.page.reference()


class Template(unittest.TestCase):
    def render(self, text, flags=(), values=None):
        values = values or {}
        return site.render_template(text, set(flags), values.get)

    def test_blocks_and_placeholders(self):
        text = 'a<!-- if:x -->X{{v}}<!-- endif:x -->b<!-- if-not:x -->N<!-- endif-not:x -->c'
        self.assertEqual(self.render(text, {'x'}, {'v': '1'}), 'aX1bc')
        self.assertEqual(self.render(text, set(), {'v': '1'}), 'abNc')

    def test_nested_blocks(self):
        text = '<!-- if:a -->A<!-- if:b -->B<!-- endif:b --><!-- endif:a -->'
        self.assertEqual(self.render(text, {'a'}), 'A')
        self.assertEqual(self.render(text, {'a', 'b'}), 'AB')
        self.assertEqual(self.render(text, {'b'}), '')

    def test_unknown_placeholder_and_unbalanced_block_fail(self):
        with self.assertRaises(site.SiteError):
            self.render('{{nope}}')
        with self.assertRaises(site.SiteError):
            self.render('<!-- if:a -->open')

    def test_paper_readme(self):
        readme = ('# Inside\n\nAn abstract.\n\n- **Version:** paper 1.0, 21 December 2026\n- **Author:** A. Person\n\n'
                  'Every measurement belongs to engine revision [`9a465d1`](https://github.com/o/r/tree/'
                  + '9a465d1' + '0' * 33 + '), …\n')
        meta = site.parse_paper_readme(readme)
        self.assertEqual((meta['title'], meta['abstract'], meta['version'], meta['date'], meta['author']),
                         ('Inside', 'An abstract.', '1.0', '21 December 2026', 'A. Person'))
        self.assertEqual(meta['revision'], '9a465d1' + '0' * 33)


class Checks(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.mkdtemp()
        self.site = os.path.join(self.dir, 'site')
        route = 'M/documentation/m/'
        files = {
            'index.html': '<meta name="swift-math-docs:version" content="1.0.0"><meta name="swift-math-docs:commit" '
                          f'content="{"a" * 40}"><a href="#x">x</a><p id="x">from: &quot;1.0.0&quot;)</p>'
                          f'<a href="{route}">M</a><img src="pic.svg">',
            '404.html': '<a href="/P/">home</a>', 'pic.svg': '<svg/>',
            'M/index.html': '<script>var baseUrl = "/P/M/"</script><template id="custom-header">Documentation for 1.0.0</template>'
                            '<script src="/P/M/js/a.js"></script>',
            'M/js/a.js': '', 'M/theme-settings.json': '{}', 'M/index/index.json': '{}',
            f'{route}index.html': '<script>var baseUrl = "/P/M/"</script>Documentation for 1.0.0',
            'M/data/documentation/m.json': json.dumps({'references': {
                'doc://m/a': {'url': '/documentation/m/a'}, 'img': {'variants': [{'url': '/images/m/i.png'}]}}}),
            'M/data/documentation/m/a.json': '{}', 'M/images/m/i.png': '',
        }
        for name, text in files.items():
            path = os.path.join(self.site, name)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            open(path, 'w').write(text)
        self.info = {'mode': 'release', 'tag': '1.0.0', 'version': '1.0.0', 'commit': 'a' * 40, 'pathPrefix': '/P/',
                     'modules': {'M': route}, 'articles': {}, 'papers': []}
        self.write_info()

    def tearDown(self):
        shutil.rmtree(self.dir)

    def write_info(self):
        json.dump(self.info, open(os.path.join(self.site, 'build-info.json'), 'w'))

    def run_check(self, *extra):
        return check.main([self.site, *extra])

    def test_clean_site_passes(self):
        self.assertEqual(self.run_check('--expect-version', '1.0.0', '--expect-modules', 'M'), 0)

    def test_missing_asset_fails(self):
        os.remove(os.path.join(self.site, 'pic.svg'))
        self.assertEqual(self.run_check(), 1)

    def test_link_escaping_prefix_fails(self):
        with open(os.path.join(self.site, '404.html'), 'a') as f:
            f.write('<a href="/other/">x</a>')
        self.assertEqual(self.run_check(), 1)

    def test_broken_docc_reference_fails(self):
        os.remove(os.path.join(self.site, 'M/images/m/i.png'))
        self.assertEqual(self.run_check(), 1)

    def test_wrong_version_fails(self):
        self.assertEqual(self.run_check('--expect-version', '1.0.1'), 1)
        self.info['tag'] = '1.0.1'
        self.write_info()
        self.assertEqual(self.run_check(), 1)

    def test_reference_page_shows_every_example(self):
        self.info['pages'] = {'chemistry': {'route': 'chemistry/', 'examples': 2}}
        self.write_info()
        self.assertEqual(self.run_check(), 1)
        os.makedirs(os.path.join(self.site, 'chemistry'))
        path = os.path.join(self.site, 'chemistry', 'index.html')
        open(path, 'w').write('<figure></figure>')
        self.assertEqual(self.run_check(), 1)
        open(path, 'a').write('<figure></figure>')
        self.assertEqual(self.run_check(), 0)

    def test_missing_module_fails(self):
        self.assertEqual(self.run_check('--expect-modules', 'M,N'), 1)


if __name__ == '__main__':
    unittest.main(verbosity=2)
