#!/usr/bin/env python3
"""OMML export gate: schema, Word's rules, safety and the fidelity ledger.

Usage: python3 Tools/Coverage/omml.py <results.jsonl> --schemas DIR [--update]

<results.jsonl> comes from OMMLCoverageProbe; DIR holds the WordprocessingML and
Office Math schemas that omml.sh downloads. The gate fails when
  * an input that the TeX compiler accepts has no OMML output,
  * an output is not valid against the schemas, placed in a paragraph of a
    document (w:document/w:body/w:p),
  * an output breaks a rule Word adds to the schema (MS-OI29500, MS-OE376): an
    m:oMath inside another, a w:br in math, more than 64 rows in m:eqArr,
  * an output declares a namespace, or uses an element or attribute outside the
    closed vocabulary of the exporter, so that no source text can become markup,
  * the fidelity ledger Docs/Coverage/ledger-omml.json differs from this run.
A surface, documentation example or fixture of the corpus is exact when every
input of it that compiles renders as exact OMML in every mode; approximate when
one of them is approximate. An intended change is recorded with --update.
Needs lxml.
"""
import collections, json, os, sys
from concurrent.futures import ProcessPoolExecutor

HERE = os.path.dirname(os.path.abspath(__file__))
LEDGER = os.path.normpath(os.path.join(HERE, '..', '..', 'Docs', 'Coverage', 'ledger-omml.json'))
GROUPS = (('surface', 'surfaces'), ('doc', 'docs'), ('fixture', 'fixtures'), ('katex-test', 'katexTests'), ('chemistry', 'chemistry'))
SHOWN = 15
BATCH = 1000
M = 'http://schemas.openxmlformats.org/officeDocument/2006/math'
W = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main'
XML = 'http://www.w3.org/XML/1998/namespace'
DOCUMENT = '<w:document xmlns:w="' + W + '" xmlns:m="' + M + '"><w:body>\n'

# The exporter's vocabulary: every element and attribute it writes.
ELEMENTS = {M: set('''oMathPara oMathParaPr jc oMath r rPr nor sty t ctrlPr f fPr type num den rad radPr degHide deg e
    sSub sSubPr sSup sSupPr sSubSup sSubSupPr sub sup sPre sPrePr limLow limLowPr limUpp limUppPr lim nary naryPr chr limLoc grow
    subHide supHide func funcPr fName d dPr begChr sepChr endChr eqArr eqArrPr m mPr plcHide mcs mc mcPr count mcJc mr
    acc accPr bar barPr pos groupChr groupChrPr vertJc phant phantPr show zeroWid zeroAsc zeroDesc borderBox borderBoxPr
    hideTop hideBot hideLeft hideRight strikeBLTR strikeTLBR strikeH box boxPr opEmu'''.split()),
            W: {'rPr', 'b', 'i', 'color', 'shd'}}
ATTRIBUTES = {(M, 'val'), (W, 'val'), (W, 'color'), (W, 'fill'), (XML, 'space')}


def schema(directory):
    from lxml import etree
    return etree.XMLSchema(etree.parse(os.path.join(directory, 'wml.xsd')))


def check_batch(args):
    """items: [(index, element)]. Returns {index: message} for invalid outputs."""
    directory, items = args
    from lxml import etree
    xsd = schema(directory)
    problems = {}
    lines = {}
    text = DOCUMENT
    for n, (index, element) in enumerate(items):
        lines[n + 2] = index
        text += '<w:p>' + element + '</w:p>\n'
    text += '</w:body></w:document>\n'
    try:
        tree = etree.fromstring(text.encode())
    except etree.XMLSyntaxError as error:
        return {index: 'not well-formed: ' + str(error) for index, _ in items}
    if not xsd.validate(tree):
        for error in xsd.error_log:
            if error.line in lines:
                problems.setdefault(lines[error.line], 'schema: ' + error.message)
    for paragraph, (index, element) in zip(tree[0], items):
        message = lint(paragraph, element)
        if message:
            problems.setdefault(index, message)
    return problems


def lint(paragraph, element):
    if 'xmlns' in element:
        return 'declares a namespace'
    roots = list(paragraph)
    if len(roots) != 1 or roots[0].tag not in ('{%s}oMath' % M, '{%s}oMathPara' % M):
        return 'not exactly one m:oMath or m:oMathPara'
    math = 0
    for node in roots[0].iter():
        if not isinstance(node.tag, str):
            return 'comment or processing instruction'
        namespace, _, name = node.tag[1:].partition('}')
        if name not in ELEMENTS.get(namespace, ()):
            return 'element outside the vocabulary: ' + name
        for attribute in node.attrib:
            namespace, _, name = attribute[1:].partition('}')
            if (namespace, name) not in ATTRIBUTES:
                return 'attribute outside the vocabulary: ' + name
        if node.tag == '{%s}oMath' % M:
            math += 1
        if node.tag == '{%s}eqArr' % M and len([e for e in node if e.tag == '{%s}e' % M]) > 64:
            return 'm:eqArr with more than 64 rows'
    if math != 1:
        return 'm:oMath inside m:oMath'
    return None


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


def main():
    args, update, schemas = sys.argv[1:], False, None
    if '--update' in args:
        args.remove('--update'); update = True
    if '--schemas' in args:
        i = args.index('--schemas'); schemas = args[i + 1]; del args[i:i + 2]
    if len(args) != 1 or not schemas:
        sys.exit(__doc__)
    schema(schemas)  # fails early when the schemas do not load

    results = [json.loads(line) for line in open(args[0])]
    status = 0
    unexported = [r for r in results if not r['ok'] and r['stage'] != 'source']
    if unexported:
        status = 1
        print(f'omml: {len(unexported)} accepted inputs have no OMML output')
        for r in unexported[:SHOWN]:
            print(f'    {r["mode"]}: {r["source"][:120]} -- {r["message"][:160]}')

    accepted = [r for r in results if r['ok']]
    items = list(enumerate(r['body'] for r in accepted))
    batches = [(schemas, items[a:a + BATCH]) for a in range(0, len(items), BATCH)]
    problems = {}
    with ProcessPoolExecutor(os.cpu_count() or 2) as pool:
        for found in pool.map(check_batch, batches):
            problems.update(found)
    if problems:
        status = 1
        print(f'omml: {len(problems)} outputs are invalid for Word')
        for index, message in sorted(problems.items())[:SHOWN]:
            r = accepted[index]
            print(f'    {r["mode"]}: {r["source"][:80]} -- {message[:200]}')
    else:
        print(f'omml: {len(accepted)} outputs are valid against the schemas and Word\'s rules; vocabulary closed')

    exact = sum(r['fidelity'] == 'exact' for r in accepted)
    print(f'omml: {exact} of {len(accepted)} outputs exact ({100 * exact / max(1, len(accepted)):.1f} %)')
    features = collections.Counter(f for r in accepted for f in r.get('approximations') or [])
    print('omml: approximations ' + ', '.join(f'{k} {v}' for k, v in features.most_common()))

    text, summary = ledger_text(ledger_entries(results))
    for name, s in summary.items():
        print(f'omml: {name} {s["exact"]} exact, {s["approximate"]} approximate of {s["total"]}')
    if update:
        open(LEDGER, 'w').write(text)
        print(f'omml: wrote {os.path.relpath(LEDGER)}')
    elif not os.path.exists(LEDGER) or open(LEDGER).read() != text:
        status = 1
        old = json.load(open(LEDGER)) if os.path.exists(LEDGER) else {}
        new = json.loads(text)
        print('omml: fidelity differs from the ledger; record it with --update if intended')
        for group, name in GROUPS:
            before = {e['key']: e['status'] for e in old.get(name, [])}
            for e in new[name]:
                if before.get(e['key']) != e['status']:
                    print(f'    {name}: {e["label"][:80]}: {before.get(e["key"])} -> {e["status"]}')
    sys.exit(status)


if __name__ == '__main__':
    main()
