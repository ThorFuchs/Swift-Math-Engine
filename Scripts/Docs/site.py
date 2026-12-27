#!/usr/bin/env python3
"""Assembles the documentation site from DocC archives and one source checkout.

The site is one static directory, served below /<pathPrefix>/ (GitHub Pages of
a project repository):

    index.html, site.css, site.js   the landing page, from Docs/Site
    <Module>/                       one DocC archive per product, built with
                                    --hosting-base-path <pathPrefix>/<Module>
    chemistry/                      every example of the engine's own reference
                                    of \\ce and \\pu, if the source has it
    papers/                         the PDFs of Docs/Papers, if the source has them
    quickstart/                     what the quick start wrote when it ran
    assets/                         identity, screenshots, formula drawings
    build-info.json                 version, tag, commit and every route

Everything that describes the package (version, products, articles, papers,
formula drawings, export samples) comes from the source checkout that was
documented, so that a release's site shows only what that release contains.
The page template, styles and identity come from the tooling checkout.

Docs/Site/site.json configures the content; Docs/DOCS-SITE.md explains it.
Scripts/Docs/site.sh runs this script after building the archives.
"""
import argparse
import datetime
import hashlib
import html
import json
import os
import re
import shutil
import subprocess
import sys
import zlib


class SiteError(Exception):
    pass


def read(path):
    with open(path, encoding='utf-8') as f:
        return f.read()


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)


def sha256(path):
    digest = hashlib.sha256()
    with open(path, 'rb') as f:
        for block in iter(lambda: f.read(1 << 20), b''):
            digest.update(block)
    return digest.hexdigest()


def esc(text):
    return html.escape(text, quote=True)


def match_version(root, spec):
    path = os.path.join(root, spec['file'])
    found = re.search(spec['pattern'], read(path))
    if not found:
        raise SiteError(f'{spec["file"]}: no match for {spec["pattern"]}')
    return found.group(1)


def inline_text(fragments):
    """Plain text of a DocC inline content list (abstracts)."""
    out = []
    for item in fragments or []:
        kind = item.get('type')
        if kind == 'text':
            out.append(item.get('text', ''))
        elif kind == 'codeVoice':
            out.append(item.get('code', ''))
        elif 'inlineContent' in item:
            out.append(inline_text(item['inlineContent']))
        elif kind == 'reference':
            out.append(item.get('overridingTitle') or item.get('identifier', '').rsplit('/', 1)[-1])
    return ''.join(out)


# ---------------------------------------------------------------------------
# Template: <!-- if:NAME --> … <!-- endif:NAME -->, <!-- if-not:NAME --> …
# <!-- endif-not:NAME -->, and {{placeholder}}. Blocks of different names may
# nest; an unknown placeholder or an unbalanced block is an error.

BLOCK = re.compile(r'[ \t]*<!-- (if|if-not):([^ ]+) -->\n?(.*?)[ \t]*<!-- end\1:\2 -->\n?', re.S)
PLACEHOLDER = re.compile(r'\{\{([^{}]+)\}\}')


def render_template(text, flags, resolve):
    while True:
        new = BLOCK.sub(lambda m: m.group(3) if (m.group(2) in flags) == (m.group(1) == 'if') else '', text)
        if new == text:
            break
        text = new
    left = re.search(r'<!-- (end)?(if|if-not)[:-][^>]*-->', text)
    if left:
        raise SiteError(f'unbalanced template block: {left.group(0)}')

    def substitute(m):
        value = resolve(m.group(1).strip())
        if value is None:
            raise SiteError(f'unknown placeholder {{{{{m.group(1)}}}}}')
        return value
    return PLACEHOLDER.sub(substitute, text)


# ---------------------------------------------------------------------------

class Site:
    def __init__(self, args):
        self.args = args
        self.tooling = os.path.abspath(args.tooling)
        self.source = os.path.abspath(args.source)
        self.out = os.path.abspath(args.out)
        self.config = json.loads(read(os.path.join(self.tooling, args.config)))
        self.prefix = '/' + self.config['pathPrefix'].strip('/') + '/'
        self.repo_url = f'https://github.com/{self.config["repository"]}'
        self.version = match_version(self.source, self.config['version'])
        self.katex = match_version(self.source, self.config['katexVersion']) if 'katexVersion' in self.config else ''
        self.flags = {args.mode}
        self.values = {}
        self.routes = {}
        self.articles = []
        self.papers = []
        self.assets = []
        self.pages = {}

    # -- DocC archives --------------------------------------------------------
    def docc(self):
        listed = os.path.join(self.args.archives, 'modules.txt')
        built = [line.strip() for line in read(listed).splitlines() if line.strip()]
        if not built:
            raise SiteError('no DocC archive was built')
        known = [m['name'] for m in self.config['modules']]
        unknown = [m for m in built if m not in known]
        if unknown:
            raise SiteError(f'archives without an entry in site.json: {", ".join(unknown)}')
        self.modules = [m for m in self.config['modules'] if m['name'] in built]
        theme = json.loads(read(os.path.join(self.tooling, self.config['docc']['theme'])))
        header = read(os.path.join(self.tooling, self.config['docc']['header']))
        for module in self.modules:
            name = module['name']
            archive = os.path.join(self.args.archives, f'{name}.doccarchive')
            target = os.path.join(self.out, name)
            shutil.copytree(archive, target)
            base = read(os.path.join(target, 'index.html'))
            expected = f'var baseUrl = "{self.prefix}{name}/"'
            if expected not in base:
                raise SiteError(f'{name}: archive is not built for {self.prefix}{name}/ (docs.sh needs DOCS_HOSTING_BASE)')
            # The site's colours and quick navigation, over the catalog's own theme.
            theme_path = os.path.join(target, 'theme-settings.json')
            own = json.loads(read(theme_path)) if os.path.exists(theme_path) else {}
            write(theme_path, json.dumps(deep_merge(own, theme), indent=2) + '\n')
            # A bar above DocC's navigation that leads back to the landing page.
            bar = render_template(header, self.flags, self.value)
            template = f'<template id="custom-header">{bar}</template>'
            for folder, _, files in os.walk(target):
                for file in files:
                    if file.endswith('.html'):
                        path = os.path.join(folder, file)
                        page = read(path)
                        if 'id="custom-header"' not in page:
                            page = re.sub(r'(<body[^>]*>)', lambda m: m.group(1) + template, page, count=1)
                            # DocC's own icon gives way to the project's mark.
                            page = re.sub(r'<link rel="icon" href="[^"]*/favicon\.ico">',
                                          f'<link rel="icon" href="{self.prefix}assets/favicon.svg" type="image/svg+xml">', page)
                        write(path, page)
            lower = name.lower()
            data = os.path.join(target, 'data', 'documentation', f'{lower}.json')
            if not os.path.exists(data):
                raise SiteError(f'{name}: no documentation/{lower} in the archive')
            page = json.loads(read(data))
            route = f'{name}/documentation/{lower}/'
            if not os.path.exists(os.path.join(self.out, route, 'index.html')):
                raise SiteError(f'{name}: {route} has no static index.html')
            module['route'] = route
            module['abstract'] = inline_text(page.get('abstract'))
            module['title'] = page.get('metadata', {}).get('title', name)
            self.routes[name] = route
            self.flags.add(f'module:{name}')

        for entry in self.config.get('articles', []):
            name, file = entry['module'], entry['file']
            if name not in self.routes:
                continue
            lower = file.lower()
            data = os.path.join(self.out, name, 'data', 'documentation', name.lower(), f'{lower}.json')
            if not os.path.exists(data):
                continue
            page = json.loads(read(data))
            route = f'{name}/documentation/{name.lower()}/{lower}/'
            if not os.path.exists(os.path.join(self.out, route, 'index.html')):
                raise SiteError(f'{name}/{file}: {route} has no static index.html')
            self.articles.append({
                'module': name, 'file': file, 'route': route,
                'title': page.get('metadata', {}).get('title', file),
                'abstract': inline_text(page.get('abstract')),
            })
            self.routes[f'{name}/{file}'] = route
            self.flags.add(f'article:{name}/{file}')
        if self.articles:
            self.flags.add('articles')

    # -- Files from the tooling and the source --------------------------------
    def copy_tooling(self):
        for asset in self.config.get('assets', []):
            shutil.copy2(os.path.join(self.tooling, asset), os.path.join(self.out, os.path.basename(asset)))
        # The project's mark (site.json "favicon") is the favicon of every page.
        favicon = os.path.join(self.tooling, self.config.get('favicon') or
                               os.path.join(os.path.dirname(self.config['template']), 'favicon.svg'))
        if os.path.exists(favicon):
            os.makedirs(os.path.join(self.out, 'assets'), exist_ok=True)
            shutil.copy2(favicon, os.path.join(self.out, 'assets', 'favicon.svg'))
        for entry in self.config.get('toolingFiles', []):
            source = os.path.join(self.tooling, entry['from'])
            target = os.path.join(self.out, entry['to'])
            if os.path.isdir(source):
                shutil.copytree(source, target)
            else:
                os.makedirs(os.path.dirname(target), exist_ok=True)
                shutil.copy2(source, target)

    def papers_section(self):
        spec = self.config.get('papers')
        if not spec:
            return
        folder = os.path.join(self.source, spec['directory'])
        present = [p for p in spec['files'] if os.path.exists(os.path.join(folder, p['file']))]
        if not present:
            return
        if len(present) != len(spec['files']):
            missing = [p['file'] for p in spec['files'] if p not in present]
            raise SiteError(f'{spec["directory"]} lacks {", ".join(missing)}')
        readme = read(os.path.join(self.source, spec['readme']))
        meta = parse_paper_readme(readme)
        os.makedirs(os.path.join(self.out, 'papers'), exist_ok=True)
        for paper in present:
            source = os.path.join(folder, paper['file'])
            target = os.path.join(self.out, 'papers', paper['file'])
            shutil.copy2(source, target)
            data = open(source, 'rb').read()
            self.papers.append({
                **paper, 'path': f'papers/{paper["file"]}', 'bytes': len(data),
                'pages': pdf_pages(data),
                'sha256': hashlib.sha256(data).hexdigest(),
                'source': os.path.join(spec['directory'], paper['file']),
            })
        self.paper = meta
        self.flags.add('papers')

    # -- Output of the documented revision ------------------------------------
    def drawings(self):
        spec = self.config['drawings']
        target = os.path.join(self.out, 'assets', 'drawings')
        os.makedirs(target, exist_ok=True)
        self.drawn = {}
        for formula in spec['formulas']:
            sizes = None
            for scheme, color in spec['colors'].items():
                svg = self.cli(['render', '--format', 'svg', '--font', formula['font'], '--color', color]
                               + spec['options'], formula['tex'])
                path = os.path.join(target, f'{formula["name"]}-{scheme}.svg')
                write(path, svg)
                found = re.search(r'<svg[^>]*\bwidth="([\d.]+)"[^>]*\bheight="([\d.]+)"', svg)
                if not found:
                    raise SiteError(f'drawing {formula["name"]}: no SVG size')
                sizes = (float(found.group(1)), float(found.group(2)))
            self.drawn[formula['name']] = (formula, sizes)

    def reference(self):
        """A page with every example of a catalogue in the source: its input,
        a sentence on it and its drawing. A release without the catalogue has
        no such page, and the landing page does not mention it."""
        spec = self.config.get('reference')
        catalogue = spec and os.path.join(self.source, spec['catalogue'])
        if not spec or not os.path.exists(catalogue):
            return
        name = spec['name']
        contents = json.loads(read(catalogue))
        target = os.path.join(self.out, 'assets', 'drawings', name)
        os.makedirs(target, exist_ok=True)
        cards, sections, menu, count = {}, [], [], 0
        for section in (s for page in contents['pages'] for s in page['sections']):
            anchor = slug(section['title'])
            menu.append(f'<a href="#{anchor}">{esc(section["title"])}</a>')
            groups = []
            for group in section['groups']:
                figures = []
                for example in group['examples']:
                    count += 1
                    cards[example['source']] = self.example(spec, name, count, example)
                    figures.append(cards[example['source']])
                groups.append(f'<h3>{esc(group["title"])}</h3>\n<div class="examples">\n' + '\n'.join(figures) + '\n</div>')
            sections.append(f'<section id="{anchor}" class="chapter" aria-labelledby="{anchor}-title">\n'
                            f'<h2 id="{anchor}-title">{esc(section["title"])}</h2>\n' + '\n'.join(groups) + '\n</section>')
        missing = [source for source in spec['highlights'] if source not in cards]
        if missing:
            raise SiteError(f'{spec["catalogue"]} lacks the highlights {", ".join(missing)}')
        self.values.update({
            f'{name}_sections': '\n'.join(sections), f'{name}_menu': '\n'.join(menu), f'{name}_count': str(count),
            f'{name}_highlights': '\n'.join(cards[source] for source in spec['highlights']),
        })
        self.flags.add(name)
        self.pages[name] = {'route': f'{name}/', 'examples': count}

    def example(self, spec, name, number, example):
        for scheme, color in self.config['drawings']['colors'].items():
            svg = self.cli(['render', '--format', 'svg', '--font', spec['font'], '--color', color] + spec['options']
                           + (['--display'] if example['mode'] == 'display' else []), example['source'])
            found = re.search(r'<svg[^>]*\bwidth="([\d.]+)"[^>]*\bheight="([\d.]+)"', svg)
            if not found:
                raise SiteError(f'{name}: no SVG size for {example["source"]}')
            write(os.path.join(self.out, 'assets', 'drawings', name, f'{number}-{scheme}.svg'), svg)
        width, height = (round(float(value)) for value in found.groups())
        base = f'{self.prefix}assets/drawings/{name}/{number}'
        text = re.sub(r'`([^`]+)`', r'<code>\1</code>', esc(example['explanation']))
        return (f'<figure><div class="drawn"><picture><source media="(prefers-color-scheme: dark)" srcset="{base}-dark.svg">'
                f'<img src="{base}-light.svg" width="{width}" height="{height}" loading="lazy" '
                f'alt="Drawing of {esc(example["source"])}"></picture></div>'
                f'<figcaption><code>{esc(example["source"])}</code><span>{text}</span></figcaption></figure>')

    def exports(self):
        spec = self.config['exports']
        cards = []
        self.export_formats = []
        for entry in spec['formats']:
            if entry['module'] not in self.routes:
                continue
            result = subprocess.run([self.args.cli, 'render', '--format', entry['format'], '--display'],
                                    input=spec['tex'], capture_output=True, text=True)
            if result.returncode != 0:
                raise SiteError(f'swift-math render --format {entry["format"]} failed: {result.stderr.strip()}')
            warnings = result.stderr.strip()
            status = 'approximated: ' + warnings if warnings else 'exact'
            self.export_formats.append(entry['format'])
            cards.append(
                f'<section class="export" aria-label="{esc(entry["label"])}"><header>'
                f'<a href="{self.routes[entry["module"]]}">{esc(entry["label"])}</a><span>{esc(status)}</span></header>'
                f'<pre><code>{esc(result.stdout.strip())}</code></pre></section>')
        intro = (f'<p class="note">The output of <code>swift-math render --display</code> for '
                 f'<code>{esc(spec["tex"])}</code> in {self.values["version"]}, as written while this site was built:</p>')
        self.values['exports'] = intro + '\n'.join(cards)

    def cli(self, arguments, stdin):
        result = subprocess.run([self.args.cli] + arguments, input=stdin, capture_output=True, text=True)
        if result.returncode != 0:
            raise SiteError(f'swift-math {" ".join(arguments)} failed: {result.stderr.strip()}')
        return result.stdout

    def quickstart(self):
        spec = self.config['quickStart']
        target = os.path.join(self.out, 'quickstart')
        os.makedirs(target, exist_ok=True)
        for name in spec['publish']:
            source = os.path.join(self.args.quickstart_output, name)
            if not os.path.exists(source) or os.path.getsize(source) == 0:
                raise SiteError(f'the quick start did not write {name}')
            shutil.copy2(source, os.path.join(target, name))
        self.values['quickstart_code'] = esc(read(os.path.join(self.tooling, spec['source'])).rstrip())
        self.values['quickstart_path'] = spec['package']

    def release_assets(self):
        # A release can be published before the tested image and checksum arrive.
        if self.args.mode != 'release' or not self.args.release_assets:
            return
        assets = {item['name']: item['url'] for item in json.loads(read(self.args.release_assets))}
        base = f'{self.repo_url}/releases/download/{self.args.tag}/'
        for rule in self.config.get('releaseAssets', []):
            name = rule['name'].format(version=self.version)
            checksum = name + '.sha256'
            if assets.get(name) == base + name and assets.get(checksum) == base + checksum:
                self.flags.add(f'asset:{rule["flag"]}')
                self.values[rule['flag']] = esc(assets[name])
                self.values[rule['flag'] + '-checksum'] = esc(assets[checksum])

    # -- Values for the template ---------------------------------------------
    def value(self, key):
        if key in self.values:
            return self.values[key]
        kind, _, name = key.partition(':')
        if kind in ('doc', 'article'):
            if name not in self.routes:
                raise SiteError(f'{{{{{key}}}}}: {name} is not part of this build; wrap it in <!-- if:{"module" if kind == "doc" else "article"}:{name} -->')
            return self.routes[name]
        if kind == 'drawing':
            return self.picture_drawing(name)
        if kind == 'shot':
            return self.picture_shot(name)
        return None

    def picture_drawing(self, name):
        if name not in self.drawn:
            raise SiteError(f'no drawing named {name} in site.json')
        formula, (width, height) = self.drawn[name]
        return (f'<picture><source media="(prefers-color-scheme: dark)" srcset="assets/drawings/{name}-dark.svg">'
                f'<img src="assets/drawings/{name}-light.svg" width="{round(width)}" height="{round(height)}" '
                f'alt="{esc(formula["alt"])}" title="{esc(formula["tex"])}"></picture>')

    def picture_shot(self, name):
        light = f'assets/gallery/{name}-light.png'
        if not os.path.exists(os.path.join(self.out, light)):
            raise SiteError(f'no screenshot {light}')
        return (f'<picture><source media="(prefers-color-scheme: dark)" srcset="assets/gallery/{name}-dark.png">'
                f'<img src="{light}" alt="The {esc(name)} screen of SwiftMath Gallery" loading="lazy"></picture>')

    def base_values(self):
        a = self.args
        sha = a.sha
        release_url = a.release_url or f'{self.repo_url}/tree/{sha}'
        self.values.update({
            'title': esc(self.config['title']),
            'repository': esc(self.config['repository']),
            'repo_url': self.repo_url,
            # A preview shows the revision it documents next to the version it carries.
            'version': esc(self.version if a.mode == 'release' else f'{self.version}+{sha[:7]}'),
            'package_version': esc(self.version),
            'katex_version': esc(self.katex),
            'tag': esc(a.tag or ''),
            'sha': sha,
            'sha_short': sha[:7],
            'source_tree': f'{self.repo_url}/tree/{sha}',
            'source_blob': f'{self.repo_url}/blob/{sha}',
            'tooling_blob': f'{self.repo_url}/blob/{a.tooling_sha}',
            'default_branch': esc(a.default_branch),
            'release_url': esc(release_url),
            'release_date': esc(format_date(a.release_date)) if a.release_date else '',
            'build_date': format_date(a.build_time),
            'site_root': self.prefix,
            'preview_note': ' (preview of an unreleased revision)' if a.mode == 'preview' else '',
            'package_line': esc(f'.package(url: "{self.repo_url}.git", from: "{self.version}")'),
        })
        self.values['research_link'] = ''

    def finish_values(self):
        cards = []
        for module in self.modules:
            cards.append(
                f'      <li><a href="{module["route"]}"><strong>{esc(module["name"])}</strong>'
                f'<span class="abstract">{esc(module["abstract"])}</span>'
                f'<span class="meta">{esc(module["platforms"])} · <code>{esc(module["entry"])}</code></span></a></li>')
        self.values['module_cards'] = '\n'.join(cards)
        self.values['module_count'] = number_word(len(self.modules)).capitalize()
        self.values['article_cards'] = '\n'.join(
            f'      <li><a href="{a["route"]}"><strong>{esc(a["title"])}</strong><span>{esc(a["abstract"])}</span>'
            f'<span>In <code>{esc(a["module"])}</code></span></a></li>' for a in self.articles)
        if self.papers:
            p = self.paper
            self.values.update({
                'paper_title': esc(p['title']), 'paper_abstract': esc(p['abstract']),
                'paper_version': esc(p['version']), 'paper_date': esc(p['date']),
                'paper_author': esc(p['author']), 'paper_revision': esc(p['revision'][:7]),
                'paper_revision_url': esc(p['revision_url']),
                'paper_files': '\n'.join(
                    f'        <li><a href="{x["path"]}" type="application/pdf"><strong>{esc(x["label"])} (PDF)</strong>'
                    f'<span>{x["pages"]} pages, {x["bytes"] / 1e6:.1f} MB · {esc(x["note"])}</span></a></li>'
                    for x in self.papers),
            })
        if self.papers or self.articles:
            self.flags.add('research')

    def build(self):
        if os.path.exists(self.out):
            shutil.rmtree(self.out)
        os.makedirs(self.out)
        self.base_values()
        self.papers_section()
        self.docc_prepare()
        self.copy_tooling()
        self.drawings()
        self.reference()
        self.quickstart()
        self.release_assets()
        self.exports()
        self.finish_values()
        page = render_template(read(os.path.join(self.tooling, self.config['template'])), self.flags, self.value)
        write(os.path.join(self.out, 'index.html'), page)
        for page in self.pages.values():
            template = read(os.path.join(self.tooling, self.config['reference']['template']))
            write(os.path.join(self.out, page['route'], 'index.html'), render_template(template, self.flags, self.value))
        write(os.path.join(self.out, '404.html'), not_found_page(self))
        self.build_info()

    def docc_prepare(self):
        # The DocC bar links to the research section only when the site has one.
        if self.papers or self.has_articles_in_source():
            self.values['research_link'] = f'<a href="{self.prefix}#research" style="color:#fff">Research</a>'
        self.docc()

    def has_articles_in_source(self):
        for entry in self.config.get('articles', []):
            name = entry['module']
            if os.path.exists(os.path.join(self.source, 'Sources', name, f'{name}.docc', f'{entry["file"]}.md')):
                return True
        return False

    def build_info(self):
        a = self.args
        info = {
            'project': self.config['title'],
            'repository': self.config['repository'],
            'mode': a.mode,
            'version': self.version,
            'tag': a.tag or None,
            'commit': a.sha,
            'releaseURL': a.release_url or None,
            'releaseDate': a.release_date or None,
            'toolingCommit': a.tooling_sha,
            'built': a.build_time,
            'pathPrefix': self.prefix,
            'katexVersion': self.katex,
            'modules': {m['name']: m['route'] for m in self.modules},
            'articles': {f'{x["module"]}/{x["file"]}': x['route'] for x in self.articles},
            'papers': [{'path': x['path'], 'source': x['source'], 'sha256': x['sha256'], 'pages': x['pages']} for x in self.papers],
            'paper': self.paper if self.papers else None,
            'pages': self.pages,
            'exports': self.export_formats,
            'releaseAssets': sorted(f[len('asset:'):] for f in self.flags if f.startswith('asset:')),
        }
        write(os.path.join(self.out, 'build-info.json'), json.dumps(info, indent=2) + '\n')


def pdf_pages(data):
    """Pages of a PDF: page objects, also inside compressed object streams."""
    page = re.compile(rb'/Type\s*/Page(?![s\w])')
    count = len(page.findall(data))
    for stream in re.finditer(rb'stream\r?\n(.*?)\r?\nendstream', data, re.S):
        try:
            count += len(page.findall(zlib.decompress(stream.group(1))))
        except zlib.error:
            pass
    return count


def deep_merge(base, over):
    merged = dict(base)
    for key, value in over.items():
        merged[key] = deep_merge(merged[key], value) if isinstance(value, dict) and isinstance(merged.get(key), dict) else value
    return merged


def parse_paper_readme(text):
    title = re.search(r'^# (.+)$', text, re.M)
    body = text[title.end():].strip() if title else text
    abstract = body.split('\n\n', 1)[0].strip()
    version = re.search(r'\*\*Version:\*\*\s*paper\s+([^,\n]+),\s*([^\n]+)', text)
    author = re.search(r'\*\*Author:\*\*\s*([^\n]+)', text)
    revision = re.search(r'revision \[`([0-9a-f]{7,40})`\]\((https://github\.com/[^)\s]+)\)', text)
    if not (title and version and author and revision):
        raise SiteError('Docs/Papers/README.md: title, **Version:**, **Author:** or the studied revision not found')
    full = re.search(r'/tree/([0-9a-f]{40})', revision.group(2))
    return {
        'title': title.group(1).strip(), 'abstract': abstract,
        'version': version.group(1).strip(), 'date': version.group(2).strip(),
        'author': author.group(1).strip(),
        'revision': full.group(1) if full else revision.group(1), 'revision_url': revision.group(2),
    }


def format_date(stamp):
    day = datetime.datetime.fromisoformat(stamp.replace('Z', '+00:00'))
    return f'{day.day} {day.strftime("%B %Y")}'


def slug(title):
    return re.sub(r'[^a-z0-9]+', '-', title.lower()).strip('-')


def number_word(n):
    words = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']
    return words[n] if n < len(words) else str(n)


def not_found_page(site):
    return f'''<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Page not found · {site.values["title"]}</title>
<link rel="stylesheet" href="{site.prefix}site.css"><link rel="icon" href="{site.prefix}assets/favicon.svg" type="image/svg+xml"></head>
<body><main id="main" class="band"><div class="wrap">
<h1>Page not found</h1>
<p class="lead">This address is not part of the documentation for {site.values["title"]} {site.values["version"]}. A page may have moved between releases.</p>
<p class="actions"><a class="button primary" href="{site.prefix}">Home</a> <a class="button" href="{site.prefix}#reference">API reference</a></p>
</div></main></body></html>
'''


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    parser.add_argument('--tooling', required=True, help='checkout with Docs/Site and this script')
    parser.add_argument('--tooling-sha', required=True)
    parser.add_argument('--source', required=True, help='checkout that was documented')
    parser.add_argument('--sha', required=True, help='commit of the source checkout')
    parser.add_argument('--archives', required=True, help='output directory of Scripts/CI/docs.sh')
    parser.add_argument('--cli', required=True, help='swift-math built from the source checkout')
    parser.add_argument('--quickstart-output', required=True)
    parser.add_argument('--out', required=True)
    parser.add_argument('--mode', choices=['release', 'preview'], required=True)
    parser.add_argument('--tag', default='')
    parser.add_argument('--release-url', default='')
    parser.add_argument('--release-date', default='')
    parser.add_argument('--release-assets', default='', help='JSON list of {name, url}')
    parser.add_argument('--default-branch', default='main')
    parser.add_argument('--build-time', default=datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ'))
    parser.add_argument('--config', default='Docs/Site/site.json')
    args = parser.parse_args(argv)
    if args.mode == 'release' and not (args.tag and args.release_url and args.release_date):
        parser.error('--mode release needs --tag, --release-url and --release-date')
    try:
        site = Site(args)
        if args.mode == 'release' and site.version != args.tag.lstrip('v'):
            raise SiteError(f'the source says version {site.version}, but the release is {args.tag}')
        site.build()
    except SiteError as error:
        print(f'error: {error}', file=sys.stderr)
        return 1
    print(f'site for {site.version} ({args.mode}, {args.sha[:7]}) in {args.out}: '
          f'{len(site.modules)} modules, {len(site.articles)} articles, {len(site.papers)} papers')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
