# Chemistry reference

`\ce` and `\pu` are a Swift port of KaTeX's mhchem extension (`Sources/SwiftMathTeX/Mhchem*.swift`). This directory makes the reference that the port is tested against.

- `cases.txt` has one argument per line: the command, a space and the argument. The coverage corpus takes these cases too ([Tools/Coverage](../Coverage/README.md)).
- `make_fixture.cjs` runs the pinned `mhchem.js` on these cases and on random ones put together from pieces of the notation. It writes the TeX of each, or `null` for a rejected one, to `Tests/Fixtures/TeX/MHCHEM_REFERENCE.json`.

```bash
node Tools/Chemistry/make_fixture.cjs
swift test --filter MhchemTests
```

More random cases test the port further, without changing the committed fixture:

```bash
node Tools/Chemistry/make_fixture.cjs 150000 7 /tmp/mhchem.json
MHCHEM_FIXTURE=/tmp/mhchem.json swift test --filter MhchemTests
```
