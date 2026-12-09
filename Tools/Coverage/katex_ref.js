const katex = require(process.argv[2]);
const cands = require(process.argv[3]);
const memo = new Map();
function ok(src, display) {
  const k = (display ? 'D' : 'I') + src;
  if (memo.has(k)) return memo.get(k);
  let r;
  try { katex.renderToString(src, {displayMode: display, throwOnError: true, strict: 'ignore', trust: false, maxExpand: 1000, macros: {}, output: 'mathml'}); r = true; }
  catch (e) { r = false; }
  memo.set(k, r); return r;
}
const out = cands.map(c => ({...c, katexInline: c.display === true ? null : ok(c.source, false), katexDisplay: c.display === false ? null : ok(c.source, true)}));
require('fs').writeFileSync(process.argv[4], JSON.stringify(out));
console.log('checked', out.length, 'unique', memo.size);
