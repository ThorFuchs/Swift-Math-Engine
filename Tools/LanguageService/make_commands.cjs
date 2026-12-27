#!/usr/bin/env node
// Builds Sources/SwiftMathLanguageService/Resources/katex-commands.json, the
// command table behind completion, signature help and hover.
//
// It reads KaTeX 0.19.1's own tables (functions, symbols, macros and
// environments) out of the pinned distribution, and the examples, notes and
// section of each command out of the two pinned documentation pages:
//
//     node Tools/LanguageService/make_commands.cjs
//
// The distribution keeps these tables private, so the script evaluates a copy
// of katex.js with one added line that hands them out. Nothing else changes.
'use strict';
const fs = require('fs'), path = require('path'), vm = require('vm');

const ROOT = path.resolve(__dirname, '..', '..');
const KATEX = path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1');
const OUT = path.join(ROOT, 'Sources', 'SwiftMathLanguageService', 'Resources', 'katex-commands.json');

const MHCHEM_NOTES = {
  '\\ce': 'A chemical formula or reaction in the notation of mhchem',
  '\\pu': 'A number with its unit in the notation of mhchem',
};

function tables() {
  const anchor = 'const functions = _functions;';
  let code = fs.readFileSync(path.join(KATEX, 'Distribution', 'katex.js'), 'utf8');
  if (code.split(anchor).length !== 2) throw new Error('katex.js changed: anchor not found once');
  code = code.replace(anchor, anchor + '\nglobalThis.__tables = { _functions, _macros, symbols, _environments, mhchem: new Set() };');
  const sandbox = { globalThis: {}, self: {}, window: undefined, document: undefined, console };
  sandbox.globalThis = sandbox;
  const module = { exports: {} };
  vm.runInNewContext(code, Object.assign(sandbox, { module, exports: module.exports }));
  if (!sandbox.__tables) throw new Error('KaTeX tables not exported');
  // KaTeX's mhchem extension, which the engine has built in, adds \ce and \pu to the macros.
  const imported = 'import katex from "katex";';
  const mhchem = fs.readFileSync(path.join(KATEX, 'Source', 'contrib', 'mhchem', 'mhchem.js'), 'utf8').replace(/^\uFEFF/, '');
  if (mhchem.split(imported).length !== 2) throw new Error('mhchem.js changed: import not found once');
  vm.runInNewContext(mhchem.replace(imported, ''), { katex: { __defineMacro: (name, body) => {
    // A macro in JavaScript does not show its arguments; both take one.
    sandbox.__tables._macros[name] = body;
    if (typeof body === 'function') sandbox.__tables.mhchem.add(name);
  } } });
  return sandbox.__tables;
}

// HTML entities, which code spans keep; backslashes in them are literal.
function entities(code) {
  return code.replace(/&nbsp;/g, ' ').replace(/&#124;/g, '|').replace(/&#92;/g, '\\').replace(/&amp;/g, '&')
    .replace(/&lt;/g, '<').replace(/&gt;/g, '>');
}

// Markdown table cells outside code: undo the page's escapes.
function unescape(cell) {
  return cell.replace(/<br>/g, '\n').replace(/&nbsp;/g, ' ').replace(/&#124;/g, '|').replace(/&#92;/g, '\\')
    .replace(/<\/?code>/g, '`').replace(/\\([\\`*_{}\[\]()#+\-.!|$&%'"~^=<>,:; ])/g, '$1').trim();
}

// support_table.md: one row per command, with an example or a comment.
function supportTable() {
  const rows = new Map();
  const text = fs.readFileSync(path.join(KATEX, 'Docs', 'support_table.md'), 'utf8');
  for (const line of text.split('\n')) {
    if (!line.startsWith('|') || line.startsWith('|:') || line.startsWith('|Symbol')) continue;
    const cells = line.slice(1).split('|');
    if (cells.length < 3) continue;
    const name = unescape(cells[0]);
    if (!name.startsWith('\\') || /\s/.test(name.slice(1)) && name !== '\\ ') continue;
    const rendered = cells[1], rest = cells.slice(2).join('|').replace(/\|\s*$/, '');
    const unsupported = /Not supported/.test(rendered);
    // An example is the cell's code, lines joined by <br>; the rest is a note.
    const codes = [...rest.matchAll(/`([^`]+)`|<code>(.*?)<\/code>/g)].map(m => entities(m[1] ?? m[2]));
    const leading = rest.match(/^\s*((?:(?:`[^`]+`|<code>.*?<\/code>)(?:<br>(?:&nbsp;)*)?)+)/);
    const example = !unsupported && leading
      ? [...leading[1].matchAll(/`([^`]+)`|<code>(.*?)<\/code>/g)].map(m => entities(m[1] ?? m[2])).join('\n') : null;
    const remainder = leading && !unsupported ? rest.slice(leading[0].length) : rest;
    let note = remainder.replace(/<br>|&nbsp;/g, ' ').replace(/`([^`]*)`|<code>(.*?)<\/code>/g, (_, a, b) => entities(a ?? b))
      .replace(/\[([^\]]+)\]\([^)]+\)/g, '$1').replace(/&amp;/g, '&').replace(/\s+/g, ' ').trim();
    if (unsupported) note = note ? 'Not supported: ' + note.replace(/^see/i, 'see') : 'Not supported';
    const row = { unsupported, example: example || null, note: note || null };
    if (!rows.has(name)) rows.set(name, row);
  }
  return rows;
}

// supported.md: the section of each command. A heading that names a command
// wins; otherwise the section that lists it alone or whose examples most
// often start with it, then
// the first that uses it at all.
function sections() {
  const heading = new Map(), leading = new Map(), anywhere = new Map();
  const count = (map, name, title, weight = 1) => {
    if (!map.has(name)) map.set(name, new Map());
    const m = map.get(name);
    m.set(title, (m.get(title) || 0) + weight);
  };
  let section = null, subsection = null;
  const text = fs.readFileSync(path.join(KATEX, 'Docs', 'supported.md'), 'utf8');
  for (const line of text.split('\n')) {
    if (line.startsWith('## ')) { section = line.slice(3).trim(); subsection = null; continue; }
    if (line.startsWith('### ')) {
      subsection = line.slice(4).trim();
      if (subsection.startsWith('\\')) heading.set(subsection, section);
      continue;
    }
    if (!section) continue;
    const title = subsection && !subsection.startsWith('\\') ? subsection : section;
    for (const m of line.matchAll(/`([^`]+)`/g)) {
      const lead = m[1].match(/^\\(?:[a-zA-Z]+|[^a-zA-Z\s])/);
      // A code span that is the command alone is where the page lists it.
      if (lead) count(leading, lead[0], title, m[1].trim() === lead[0] ? 10 : 1);
      for (const c of m[1].matchAll(/\\(?:[a-zA-Z]+|[^a-zA-Z\s])/g)) count(anywhere, c[0], title);
      for (const e of m[1].matchAll(/\\begin\{([^}]+)\}/g)) count(leading, '{' + e[1] + '}', title);
    }
  }
  const best = m => [...m.entries()].reduce((a, b) => (b[1] > a[1] ? b : a))[0];
  const result = new Map();
  for (const [name, m] of anywhere) result.set(name, best(m));
  for (const [name, m] of leading) result.set(name, best(m));
  for (const [name, title] of heading) result.set(name, title);
  return result;
}

// A macro's arguments: its highest #n, or, for a macro that only hands over
// to another command (\\@ifstar\\A\\B, or one name), that command's.
// How often the documentation's examples use each command and environment,
// from the coverage corpus; completion ranks by it.
function usage() {
  const uses = new Map();
  const corpus = fs.readFileSync(path.join(ROOT, 'Tools', 'Coverage', 'corpus.jsonl'), 'utf8');
  for (const line of corpus.split('\n')) {
    if (!line) continue;
    const r = JSON.parse(line);
    if (r.group !== 'doc') continue;
    for (const c of r.source.matchAll(/\\(?:[a-zA-Z]+|[^a-zA-Z\s])/g)) uses.set(c[0], (uses.get(c[0]) || 0) + 1);
    for (const e of r.source.matchAll(/\\begin\{([^}]+)\}/g)) uses.set('{' + e[1] + '}', (uses.get('{' + e[1] + '}') || 0) + 1);
  }
  return uses;
}

function macroArgs(body, resolve) {
  if (typeof body !== 'string') return null;
  const alias = body.trim().match(/^(?:\\@ifstar\\[a-zA-Z@]+)?(\\[a-zA-Z@]+)$/);
  if (alias && !body.includes('#')) return resolve(alias[1]);
  let n = 0;
  for (const m of body.matchAll(/#(\d)/g)) n = Math.max(n, +m[1]);
  return n;
}

function main() {
  const { _functions, _macros, symbols, _environments, mhchem } = tables();
  const docs = supportTable(), where = sections(), uses = usage();
  const commands = new Map();
  const entry = name => {
    if (!commands.has(name)) commands.set(name, { name, kind: null, modes: [] });
    return commands.get(name);
  };
  const addMode = (e, mode) => { if (!e.modes.includes(mode)) e.modes.push(mode); };
  for (const mode of ['math', 'text']) {
    for (const [name, sym] of Object.entries(symbols[mode])) {
      if (!name.startsWith('\\')) continue;
      const e = entry(name);
      e.kind = e.kind ?? 'symbol';
      addMode(e, mode);
      if (sym.replace && !e.character) e.character = sym.replace;
      if (mode === 'math' && sym.group) e.class = sym.group;
    }
  }
  for (const [name, spec] of Object.entries(_functions)) {
    if (!name.startsWith('\\')) continue;
    const e = entry(name);
    e.kind = 'function';
    e.arguments = spec.numArgs || 0;
    e.optionalArguments = spec.numOptionalArgs || 0;
    if (spec.argTypes && spec.argTypes.some(Boolean)) e.argumentTypes = spec.argTypes.map(t => t || 'original');
    e.modes = [];
    if (spec.allowedInMath !== false) addMode(e, 'math');
    if (spec.allowedInText) addMode(e, 'text');
  }
  for (const [name, body] of Object.entries(_macros)) {
    if (!name.startsWith('\\')) continue;
    const e = entry(name);
    if (e.kind) continue;
    e.kind = 'macro';
    const n = mhchem.has(name) ? 1 : macroArgs(body, function resolve(target, depth = 0) {
      if (_functions[target]) return _functions[target].numArgs || 0;
      const next = _macros[target];
      return depth < 4 && typeof next === 'string' ? macroArgs(next, t => resolve(t, depth + 1)) : null;
    });
    if (n !== null) e.arguments = n;
    addMode(e, 'math');
  }
  const environments = Object.entries(_environments).map(([name, spec]) => {
    const d = { name, arguments: spec.numArgs || 0 };
    if (spec.argTypes && spec.argTypes.some(Boolean)) d.argumentTypes = spec.argTypes.map(t => t || 'original');
    const s = where.get('{' + name + '}');
    if (s) d.section = s;
    if (uses.get('{' + name + '}')) d.uses = uses.get('{' + name + '}');
    return d;
  }).sort((a, b) => a.name < b.name ? -1 : 1);
  for (const [name, row] of docs) {
    if (row.unsupported && !commands.has(name)) { entry(name).kind = 'unsupported'; }
  }
  const list = [...commands.values()]
    .filter(e => !e.name.includes('@') && e.kind)
    .map(e => {
      const row = docs.get(e.name);
      const out = { name: e.name, kind: e.kind };
      if (e.kind !== 'unsupported') out.modes = e.modes.sort();
      if (e.arguments !== undefined) out.arguments = e.arguments;
      if (e.optionalArguments) out.optionalArguments = e.optionalArguments;
      if (e.argumentTypes) out.argumentTypes = e.argumentTypes;
      if (e.character) out.character = e.character;
      if (e.class) out.class = e.class;
      if (where.has(e.name)) out.section = where.get(e.name);
      if (row && row.example && e.kind !== 'unsupported') out.example = row.example;
      // The page's note on these says that KaTeX needs the extension for them.
      if (MHCHEM_NOTES[e.name]) out.note = MHCHEM_NOTES[e.name];
      else if (row && row.note) out.note = row.note;
      if (uses.get(e.name) && e.kind !== 'unsupported') out.uses = uses.get(e.name);
      return out;
    })
    .sort((a, b) => a.name < b.name ? -1 : a.name > b.name ? 1 : 0);
  const doc = { katex: '0.19.1', commands: list, environments };
  fs.writeFileSync(OUT, JSON.stringify(doc, null, 0).replace(/\},\{/g, '},\n{') + '\n');
  const kinds = {};
  for (const c of list) kinds[c.kind] = (kinds[c.kind] || 0) + 1;
  console.log(`${list.length} commands ${JSON.stringify(kinds)}, ${environments.length} environments -> ${path.relative(ROOT, OUT)}`);
}

main();
