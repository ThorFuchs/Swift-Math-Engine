#!/usr/bin/env node
// Writes Tests/Fixtures/TeX/MHCHEM_REFERENCE.json: arguments of \ce and \pu, each with the TeX
// that KaTeX's own mhchem extension makes of it, or null when it rejects it.
// SwiftMathTeXTests compares the Swift port with it string by string.
//
//     node Tools/Chemistry/make_fixture.cjs [count [seed [output]]]
//
// The arguments are the lines of cases.txt (the command, a space, the
// argument) and `count` random ones put together from pieces of the notation.
// The same count and seed give the same file; other ones, written elsewhere
// and named in MHCHEM_FIXTURE, test the port further.
'use strict';
const fs = require('fs'), path = require('path'), vm = require('vm');

const ROOT = path.resolve(__dirname, '..', '..');
const SOURCE = path.join(ROOT, 'ThirdParty', 'KaTeX-0.19.1', 'Source', 'contrib', 'mhchem', 'mhchem.js');
const count = Number(process.argv[2] ?? 1500), seed = Number(process.argv[3] ?? 1);
const OUT = process.argv[4] ?? path.join(ROOT, 'Tests', 'Fixtures', 'TeX', 'MHCHEM_REFERENCE.json');

const anchor = 'import katex from "katex";';
const code = fs.readFileSync(SOURCE, 'utf8').replace(/^\uFEFF/, '');
if (code.split(anchor).length !== 2) throw new Error('mhchem.js changed: import not found once');
const macros = {};
vm.runInNewContext(code.replace(anchor, ''), { katex: { __defineMacro: (name, body) => { macros[name] = body; } } });

function translate(command, argument) {
  // One token per character, in KaTeX's reversed order, reads back as the argument.
  const tokens = [...argument].map(text => ({ text, loc: { start: 0 } })).reverse();
  let at = argument.length;
  for (const token of tokens) { at -= token.text.length; token.loc.start = at; }
  try { return macros['\\' + command]({ consumeArgs: () => [tokens] }); } catch (error) {
    if (!Array.isArray(error)) throw error; // mhchem.js throws [name, message]
    return null;
  }
}

let state = seed >>> 0;
function random(n) { // mulberry32
  state = (state + 0x6D2B79F5) >>> 0;
  let t = state;
  t = Math.imul(t ^ (t >>> 15), t | 1);
  t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
  return ((t ^ (t >>> 14)) >>> 0) % n;
}
const pieces = {
  ce: ['H', 'O', 'Na', 'Cl', 'Fe', 'x', 'n', 'i', 'a', 'v', 'e', 's', 'p', 'sp', '1s', 'pH', 'iPr', 'M', 'T', 'C', '2', '3', '12', '0.5', '1/2', 'n/2',
    '(1/2)', '1,5', '^', '_', '^2+', '^{2-}', '^-', '^{.}', '^x', "'", '_2', '_{3}', '_{(aq)}', '(aq)', '(s)', '(', ')', '[', ']', '\\{', '\\}',
    '+', '-', '=', '#', '<', '>', '<<', '>>', '+-', '\\pm', '\\approx', '->', '<-', '<->', '<-->', '<=>', '<=>>', '<<=>', '->[x]', '->[H2O][T]',
    '->T[a b]', '->M[\\alpha]', ' ', ' ', ' ', ' ', '  ', '.', '*', '...', ',', ', ', ';', '/', '|', '~', '&', '\\\\', '\\,', '\\ ', '\\ca', '\\ca ',
    '\\alpha', '\\alpha ', '\\alpha{}', '\\Delta', '\\eta^2', '$x$', '$-$', '$2n+1$', '$n$', '$c$', '${a}$', '${$a$}$', '{}', '{a b}', '{text}', '{$x$ y}',
    '\\bond{-}', '\\bond{~--}', '\\bond{...}', '\\frac{H2}{O}', '\\overset{a}{B}', '\\underset{a}{B}', '\\underbrace{H2}_{x}', '\\color{red}', '\\color{red}{H2}',
    '\\color\\red{H2}', '\\ce{H2+}', '\\ce{->}', '\\mathrm{x}', '\\frac{1}{2}', '\\foo', '\\_', '\\%', '^{\\ce{A}}', '_{x,y}', '_{Li,1-2x}', '^{IV}', '^{+II}',
    '+III', 'V', '^{n+}', '^{(2.)-}', '_\\alpha', '^\\alpha ', '^\\mathrm{a}', '_\\mathrm{a}', '_$x$', '^$x$', 'α', 'Ω', '→', '⇌', '≡', '·', '•', '−', '–', '…',
    '@', '?', '!', ':', '"', '\u00A0', '\n', 'Ä', '😀'],
  pu: ['1', '23', '1234', '12345', '1234567', '.', ',', '.5', '1.5', 'e3', 'E-3', 'e{5}', 'x10^3', '*10^{-4}', ' * 10^5', '\\times 10^6', '×10^7', '10^3', '^2', '^{-2}',
    '^-1', '(2)', '(0.12)', '+-', '+/-', '\\pm ', '\\pm', '+', '-', '=', '<', ' ', ' ', ' ', '  ', '/', '//', ' / ', '*', '.', 'm', 'kg', 's', 'mol', 'J', 'x', 'e', 'E',
    '%', '\\%', '\\mu', '\\mu ', '\\mu{}', '\\Omega', '°C', '^oC', '^{o}F', '°F', '{km}', '{m//s}', '{a b}', '{}', '(', ')', '[', ']', '\\{', '\\}', '$x$', 'µ', 'Å', '\\frac{1}{2}'],
};
const cases = fs.readFileSync(path.join(__dirname, 'cases.txt'), 'utf8').split('\n').filter(Boolean).map(line => [line.slice(0, 2), line.slice(3)]);
for (let i = 0; i < count; i++) {
  const command = i % 4 === 3 ? 'pu' : 'ce', from = pieces[command];
  let argument = '';
  for (let n = 1 + random(9); n > 0; n--) argument += from[random(from.length)];
  cases.push([command, argument]);
}
const lines = cases.map(([command, argument]) => [command, argument, translate(command, argument)])
  // mhchem.js can part the halves of a character beyond U+FFFF, which is then no text.
  .filter(([, , tex]) => tex === null || !/\p{Surrogate}/u.test(tex))
  .map(entry => JSON.stringify(entry));
fs.writeFileSync(OUT, '[\n' + lines.join(',\n') + '\n]\n');
console.log(`${lines.length} arguments -> ${OUT}`);
