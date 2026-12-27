#!/usr/bin/env python3
"""OpenDocument formula gate: MathML 3 schema, ODF 1.4 schema, LibreOffice and the ledger.

Usage: python3 Tools/Coverage/odf.py <results.jsonl> --schemas DIR [--libreoffice] [--update]

<results.jsonl> comes from ODFCoverageProbe; DIR holds the MathML 3 RELAX NG schema
(mathml3*.rng) and the OpenDocument 1.4 schema (OpenDocument-v1.4-schema.rng) that
odf.sh downloads. The gate fails when
  * an input that the TeX compiler accepts has no ODF output,
  * an output is not valid MathML 3 (W3C RELAX NG schema),
  * an output declares a namespace other than MathML on its root, carries a style,
    class or data attribute, or uses an element, attribute or annotation encoding
    outside the closed vocabulary of the exporter,
  * a text document that embeds the outputs as formula objects (draw:object holding
    math:math, as in a flat ODF document) is not valid against the ODF 1.4 schema,
  * with --libreoffice: LibreOffice (soffice) reads the StarMath annotation of an
    output into different characters than the MathML presentation holds, or does not
    read it at all. LibreOffice prefers the annotation to the presentation (ADR 0004),
    so this checks what LibreOffice users see,
  * the fidelity ledger Docs/Coverage/ledger-odf.json differs from this run.
A surface, documentation example or fixture of the corpus is exact when every
input of it that compiles renders as exact ODF in every mode; approximate when
one of them is approximate. An intended change is recorded with --update.
Needs lxml; --libreoffice needs soffice with the Math module.
"""
import collections, glob, html, html.entities, json, os, re, shutil, subprocess, sys, tempfile, unicodedata
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
LEDGER = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage', 'ledger-odf.json'))
GROUPS = (('surface', 'surfaces'), ('doc', 'docs'), ('fixture', 'fixtures'), ('katex-test', 'katexTests'), ('chemistry', 'chemistry'))
SHOWN = 15
BATCH = 1000
# soffice stops converting silently after about 250 files in one call.
OFFICE_BATCH = 200
MML = 'http://www.w3.org/1998/Math/MathML'
ROOT = '<math xmlns="' + MML + '"'

# The exporter's vocabulary: every element and attribute it writes.
ELEMENTS = set('''math semantics annotation mrow mi mn mo mtext mspace mfrac msqrt mroot msub msup msubsup
    munder mover munderover mmultiscripts mprescripts none mtable mtr mtd mstyle mphantom menclose'''.split())
ATTRIBUTES = {'math': {'display'}, 'annotation': {'encoding'}, 'mi': {'mathvariant'}, 'mtext': {'mathvariant'},
              'mo': {'fence', 'stretchy', 'separator', 'largeop', 'movablelimits'}, 'mfrac': {'linethickness'},
              'mover': {'accent'}, 'munder': {'accentunder'}, 'mspace': {'width'}, 'menclose': {'notation'},
              'mstyle': {'mathcolor', 'mathbackground', 'mathsize'}, 'mtable': {'columnalign', 'columnspacing'}}
ENCODINGS = ['StarMath 5.0', 'application/x-tex']
TOKENS = {'mi', 'mn', 'mo', 'mtext', 'ms'}

ODF_DOCUMENT = ('<office:document xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" '
                'xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" '
                'xmlns:draw="urn:oasis:names:tc:opendocument:xmlns:drawing:1.0" '
                'xmlns:svg="urn:oasis:names:tc:opendocument:xmlns:svg-compatible:1.0" '
                'office:version="1.4" office:mimetype="application/vnd.oasis.opendocument.text">'
                '<office:body><office:text>\n')
ODF_FRAME = ('<text:p><draw:frame draw:name="Formula{n}" text:anchor-type="as-char" svg:width="1cm" svg:height="1cm">'
             '<draw:object>{math}</draw:object></draw:frame></text:p>\n')


def mathml_schema(directory):
    from lxml import etree
    return etree.RelaxNG(etree.parse(os.path.join(directory, 'mathml3.rng')))


def odf_schema(directory):
    from lxml import etree
    return etree.RelaxNG(etree.parse(os.path.join(directory, 'OpenDocument-v1.4-schema.rng')))


def check_batch(args):
    """items: [(index, math)]. Returns {index: message} for invalid outputs."""
    directory, items = args
    from lxml import etree
    rng = mathml_schema(directory)
    problems = {}
    for index, math in items:
        try:
            tree = etree.fromstring(math.encode())
        except etree.XMLSyntaxError as error:
            problems[index] = 'not well-formed: ' + str(error)
            continue
        message = lint(tree, math)
        if message:
            problems[index] = message
        elif not rng.validate(tree):
            problems[index] = 'MathML 3: ' + str(rng.error_log.last_error)
    return problems


def lint(tree, math):
    if not math.startswith(ROOT) or math.count('xmlns') != 1:
        return 'declares a namespace other than MathML on <math>'
    if tree.tag != '{%s}math' % MML:
        return 'root is not <math>'
    semantics = list(tree)
    if len(semantics) != 1 or semantics[0].tag != '{%s}semantics' % MML:
        return 'not exactly one <semantics> in <math>'
    encodings = [a.get('encoding') for a in semantics[0][1:]]
    if encodings != ENCODINGS or any(a.tag != '{%s}annotation' % MML for a in semantics[0][1:]):
        return 'annotations are not StarMath 5.0 and TeX: ' + repr(encodings)
    for node in tree.iter():
        if not isinstance(node.tag, str):
            return 'comment or processing instruction'
        namespace, _, name = node.tag[1:].partition('}')
        if namespace != MML or name not in ELEMENTS:
            return 'element outside the vocabulary: ' + name
        for attribute in node.attrib:
            if attribute not in ATTRIBUTES.get(name, ()):
                return f'attribute outside the vocabulary: {name}@{attribute}'
    return None


def check_package(directory, maths):
    """Embeds the outputs as formula objects of one flat text document and validates it."""
    from lxml import etree
    rng = odf_schema(directory)
    text = ODF_DOCUMENT
    for n, math in enumerate(maths):
        text += ODF_FRAME.format(n=n + 1, math=math)
    text += '</office:text></office:body></office:document>\n'
    tree = etree.fromstring(text.encode())
    if rng.validate(tree):
        return None
    return str(rng.error_log.last_error)


# LibreOffice round trip ------------------------------------------------------------

def entities(text):
    """LibreOffice writes HTML entities such as &infin; into its MathML; resolve them."""
    keep = ('lt', 'gt', 'amp', 'quot', 'apos')
    return re.sub(r'&([A-Za-z][A-Za-z0-9]*);',
                  lambda m: m.group(0) if m.group(1) in keep else html.entities.html5.get(m.group(1) + ';', m.group(0)),
                  text)


# Characters LibreOffice writes for the same symbol: combining accents for the spacing
# ones of the presentation, a plain bar for the divides sign, a hyphen for the minus.
SAME = {'\u0332': '_', '\u20d7': '\u2192', '\u20d1': '\u21c0', '\u2223': '|', '-': '\u2212'}


def characters(tree):
    from lxml import etree
    text = ''.join(n.text or '' for n in tree.iter()
                   if isinstance(n.tag, str) and etree.QName(n).localname in TOKENS)
    text = unicodedata.normalize('NFC', text)
    return collections.Counter(SAME.get(c, c) for c in text
                               if not (c.isspace() or unicodedata.category(c) in ('Zs', 'Cf', 'Cc')))


def office_batch(args):
    """items: [(index, math, starMath)]. Returns {index: message}."""
    work, number, items = args
    from lxml import etree
    folder = os.path.join(work, str(number))
    os.makedirs(os.path.join(folder, 'in'))
    for n, (_, _, star) in enumerate(items):
        # Only the annotation: a presentation would hide an annotation LibreOffice cannot read.
        with open(os.path.join(folder, 'in', f'{n:05d}.mml'), 'w', encoding='utf-8') as f:
            f.write(ROOT + '><semantics><mrow/><annotation encoding="StarMath 5.0">'
                    + html.escape(star, quote=False) + '</annotation></semantics></math>')
    def convert(attempt):
        out = os.path.join(folder, f'out{attempt}')
        run = subprocess.run(['soffice', '-env:UserInstallation=file://' + os.path.join(folder, f'profile{attempt}'),
                              '--headless', '--convert-to', 'mml', '--outdir', out]
                             + sorted(glob.glob(os.path.join(folder, 'in', '*.mml'))),
                             stdout=subprocess.DEVNULL, stderr=subprocess.PIPE, timeout=1800)
        return out, run
    out, run = convert(0)
    if not os.path.isdir(out) or not os.listdir(out):
        # soffice converted nothing at all: the process failed, not a formula. Say so,
        # with its status and error output, and start it once more; every formula is
        # still checked below, and a second failure is reported per formula.
        detail = run.stderr.decode('utf-8', 'replace').strip().splitlines()[-3:]
        print(f'odf: soffice (batch {number}, {len(items)} files) converted nothing, status {run.returncode}'
              + (': ' + ' | '.join(detail) if detail else '') + '; running the batch again', flush=True)
        out, run = convert(1)
    problems = {}
    for n, (index, math, _) in enumerate(items):
        path = os.path.join(out, f'{n:05d}.mml')
        if not os.path.exists(path):
            problems[index] = 'LibreOffice wrote no MathML'
            continue
        theirs = characters(etree.fromstring(entities(open(path, encoding='utf-8').read()).encode()))
        ours = characters(etree.fromstring(math.encode()))
        if theirs != ours:
            missing, extra = ''.join((ours - theirs).elements()), ''.join((theirs - ours).elements())
            problems[index] = f'LibreOffice reads other characters: missing {missing!r}, extra {extra!r}'
    shutil.rmtree(folder, ignore_errors=True)
    return problems


def check_office(accepted):
    if not shutil.which('soffice'):
        sys.exit('odf: --libreoffice needs soffice on PATH')
    items = [(i, r['body'], r['starMath']) for i, r in enumerate(accepted) if r['starMath'].strip()]
    work = tempfile.mkdtemp(prefix='swift-math-odf-')
    batches = [(work, n, items[a:a + OFFICE_BATCH]) for n, a in enumerate(range(0, len(items), OFFICE_BATCH))]
    problems = {}
    try:
        with ThreadPoolExecutor(os.cpu_count() or 2) as pool:
            for found in pool.map(office_batch, batches):
                problems.update(found)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    return len(items), problems


# Ledger ----------------------------------------------------------------------------

def ledger_entries(results):
    status = {}
    for r in results:
        if r['ok']:
            status[(r['source'], r['mode'])] = r['fidelity']
    entries = {g: {} for g, _ in GROUPS}
    for line in open(os.path.join(HERE, 'corpus.jsonl')):
        c = json.loads(line)
        modes = [status[(c['source'], m)] for m in c['modes'] if (c['source'], m) in status]
        e = entries[c['group']].setdefault(c['key'], dict(label=c['label'], status=None, example=None))
        if not modes:
            continue
        here = 'exact' if all(m == 'exact' for m in modes) else 'approximate'
        if e['status'] is None or (e['status'] == 'exact' and here == 'approximate'):
            e.update(status=here, example=c['source'])
    for group in entries.values():
        for e in group.values():
            if e['status'] is None:
                e['status'] = 'rejected'
    return entries


def ledger_text(entries):
    summary = {}
    for group, name in GROUPS:
        c = collections.Counter(e['status'] for e in entries[group].values())
        summary[name] = {'exact': c['exact'], 'approximate': c['approximate'], 'total': len(entries[group])}
    lines = ['{', '"summary": ' + json.dumps(summary) + ',']
    for i, (group, name) in enumerate(GROUPS):
        rows = sorted(entries[group].items(), key=lambda kv: kv[1]['label'])
        lines.append(f'"{name}": [')
        lines.append(',\n'.join(json.dumps(dict(key=k, label=e['label'], status=e['status'], example=e['example']),
                                           ensure_ascii=False) for k, e in rows))
        lines.append(']' + (',' if i < len(GROUPS) - 1 else ''))
    lines.append('}')
    return '\n'.join(lines) + '\n', summary


def report(status, problems, accepted, what):
    if not problems:
        return status
    print(f'odf: {len(problems)} outputs {what}')
    for index, message in sorted(problems.items())[:SHOWN]:
        r = accepted[index]
        print(f'    {r["mode"]}: {r["source"][:80]} -- {message[:200]}')
    return 1


def main():
    args, update, office, schemas = sys.argv[1:], False, False, None
    if '--update' in args:
        args.remove('--update'); update = True
    if '--libreoffice' in args:
        args.remove('--libreoffice'); office = True
    if '--schemas' in args:
        i = args.index('--schemas'); schemas = args[i + 1]; del args[i:i + 2]
    if len(args) != 1 or not schemas:
        sys.exit(__doc__)
    mathml_schema(schemas)  # fails early when the schemas do not load

    results = [json.loads(line) for line in open(args[0])]
    status = 0
    unexported = [r for r in results if not r['ok'] and r['stage'] != 'source']
    if unexported:
        status = 1
        print(f'odf: {len(unexported)} accepted inputs have no ODF output')
        for r in unexported[:SHOWN]:
            print(f'    {r["mode"]}: {r["source"][:120]} -- {r["message"][:160]}')

    accepted = [r for r in results if r['ok']]
    items = list(enumerate(r['body'] for r in accepted))
    batches = [(schemas, items[a:a + BATCH]) for a in range(0, len(items), BATCH)]
    problems = {}
    with ProcessPoolExecutor(os.cpu_count() or 2) as pool:
        for found in pool.map(check_batch, batches):
            problems.update(found)
    status = report(status, problems, accepted, 'are not valid MathML 3 in the closed vocabulary')
    if not problems:
        print(f'odf: {len(accepted)} outputs are valid MathML 3; vocabulary closed')

    # The ODF schema takes any markup inside math:math; one document checks the embedding.
    fixtures = {json.loads(line)['source'] for line in open(os.path.join(HERE, 'corpus.jsonl'))
                if json.loads(line)['group'] == 'fixture'}
    embedded = [r['body'] for r in accepted if r['source'] in fixtures]
    message = check_package(schemas, embedded)
    if message:
        status = 1
        print(f'odf: a text document with {len(embedded)} formula objects is invalid ODF 1.4: {message[:300]}')
    else:
        print(f'odf: a text document with {len(embedded)} formula objects is valid ODF 1.4')

    if office:
        read, problems = check_office(accepted)
        status = report(status, problems, accepted, 'read differently by LibreOffice')
        if not problems:
            print(f'odf: LibreOffice reads all {read} StarMath annotations into the same characters')

    exact = sum(r['fidelity'] == 'exact' for r in accepted)
    print(f'odf: {exact} of {len(accepted)} outputs exact ({100 * exact / max(1, len(accepted)):.1f} %)')
    features = collections.Counter(f for r in accepted for f in r.get('approximations') or [])
    print('odf: approximations ' + ', '.join(f'{k} {v}' for k, v in features.most_common()))

    text, summary = ledger_text(ledger_entries(results))
    for name, s in summary.items():
        print(f'odf: {name} {s["exact"]} exact, {s["approximate"]} approximate of {s["total"]}')
    if update:
        open(LEDGER, 'w').write(text)
        print(f'odf: wrote {os.path.relpath(LEDGER)}')
    elif not os.path.exists(LEDGER) or open(LEDGER).read() != text:
        status = 1
        old = json.load(open(LEDGER)) if os.path.exists(LEDGER) else {}
        new = json.loads(text)
        print('odf: fidelity differs from the ledger; record it with --update if intended')
        for group, name in GROUPS:
            before = {e['key']: e['status'] for e in old.get(name, [])}
            for e in new[name]:
                if before.get(e['key']) != e['status']:
                    print(f'    {name}: {e["label"][:80]}: {before.get(e["key"])} -> {e["status"]}')
    sys.exit(status)


if __name__ == '__main__':
    main()
