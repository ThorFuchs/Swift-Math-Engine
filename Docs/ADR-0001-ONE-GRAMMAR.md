# ADR 0001: One grammar per release, profiles only for output

Status: accepted, 2026-12-10. Replaces the F2 plan of a `latest` grammar next to frozen versions ([COVERAGE-PLAN.md](COVERAGE-PLAN.md#f2-one-evolving-grammar-instead-of-new-frozen-versions)).

## Context

The engine grew by freezing every extension as a new source selection: the standard W24 math grammar, the macro selections `symbolsV1` … `structuresV2`, `definitionsV1`/`V2`, `builtinsV1`, `sharedV1` … `sharedV15`, and the text selections `inlineTextV1` … `V4`. Each has its own compiler producer, notation schema version and layout profile. Features are gated by comparing producers in long chains across the compiler, notation, exporter, projectors and layouts (85 references to `sharedV15` alone). The registry is pinned to the W24 digest in about 40 places.

Users see none of this. Since 0.1.0 the public API has one source profile, `latest`, which tries up to 27 internal routes in turn. The frozen selections serve only as regression oracles: tests compare their digest-pinned output.

On the coverage corpus (41,055 inputs, Linux layout probe, text routes not reproduced), the routes that win an input natively are:

| Route | OpenType (STIX Two, IBM Plex) | KaTeX fonts |
| --- | ---: | ---: |
| Standard math | 18,624 | 20,880 |
| Structural OpenType layout | about 2,140 | – |
| `latest` (= sharedV15) | 178 | – |
| sharedV14 | – | 972 |
| Brace labels | 6 | – |
| All other macro routes | 0 | 0 |

The target for RC1 and 1.0 is full KaTeX 0.19.1 syntax. At that point there is one set of supported commands. Versioned grammars buy nothing a user can choose, and every new command costs a new version that touches about 20 files.

## Decision

1. **One grammar and one registry.** The engine has one source grammar, `latest`, and one registry. Both change with the package version, not as named selections. The W24 registry becomes that registry and may grow; its digest changes with each release that adds commands.
2. **Versioning by package release (SemVer).**
   - A patch release fixes bugs. It does not add commands or change correct output.
   - A minor release may add commands. Output of inputs that were already accepted stays the same, except for documented fixes.
   - A major release may change output.

   A result records the package version and the registry digest, so a rendering can be traced to its release.
3. **Profiles only where a user chooses.** The public profiles are outputs and backends:
   - MathML.
   - Native PDF or PNG with the KaTeX fonts, with OpenType (STIX Two Math and Text), or with IBM Plex (Plex Math, Serif, Sans and Mono).

   Render options (F3: `macros`, `trust`, `strict`, `maxExpand`, …) are settings of a request, not profiles.
4. **Regression oracle by data, not code.** A golden corpus replaces the frozen selections as the oracle. For every corpus input it records whether `latest` accepts it, a hash of its MathML, and a hash of its native display list per backend. CI compares every push with it:
   - Any change fails, listing the inputs that changed.
   - An intended change is recorded with `--update` in the same commit, so the diff shows it.
5. **Consolidation before deletion.** Frozen selections are removed only when the golden corpus shows that `latest` produces the same result without them. Inputs that only an older route accepts are folded into `latest` first.

## Consequences

The plan changes as follows.

1. **Golden corpus.** Record MathML and native hashes for the current state and gate CI on them.
2. **Prune routes.** Remove from `latest` the routes that win no input. The golden corpus must not change.
3. **Fold in what remains.**
   - The text routes.
   - The structural and brace-label OpenType layouts.
   - The KaTeX-font gap that makes sharedV14 win over sharedV15.

   Afterwards `latest` is one compile and one layout per backend, with no route list.
4. **Delete the frozen selections.** This removes their producers, schemas, layout profiles, gate chains and the tests that pin them. Tests that check behaviour, not a version, move to `latest`.
   Progress (2026-12-10): the selection enums are down to `latest`; the per-version macro producers, schemas and layout profiles are gone; the historical source registries e05–e23 and the E18, E19 and E21 native admissions are deleted with the tests that loaded them. The runtime reads only the W24 everyday registry. The macro parser's always-on switches, the shared text V7–V11 shaping paths and the archived RC1 test fixtures with their restore chain are gone too. The KaTeX preparation context has the single case `w24EverydaySource`, and its feature predicates are folded into the layout code. The TeX compiler admits only the W24 registry or an ordinary one, and the MathML exporter's support flags for retired selections and its `convergenceW19` target are gone. The empty-fraction validation keeps only its W24 entry. The raw-data pilot is gone. The model's provenance checks know only the W23 and W24 selections. The OpenType layout profiles are down to the four live ones (W24 everyday and three structural). The O1, O3 and W23 OpenType resource selections are gone. On 2026-12-11 the W23 source contract, the exporter's retired presentation policies and the `firstSlice` default initializers went too. What remains of step 4 is the structural resource manifest chain, which is live font data; it is folded into one manifest per face together with custom OpenType fonts, which need such a manifest anyway. Phase A is done: macro expansion runs once before parsing, and `MathMLEngine` and `HeadlessEngine` use the one grammar alone (MathML: 22,260 accepted inputs against 22,134 for the old cascade, none lost). The macro and text compilers, their entry points, source profiles and authority types are gone.
5. **Grow the one grammar.** WP2, WP3, WP4 and WP5 then add commands to the one grammar and registry. The coverage ledgers and the golden corpus record each step.

Phase B is done (2026-12-11): one layout per backend. OpenType runs the shared layout for every formula, and the KaTeX fonts run the text-capable layout. The details are in [COVERAGE-PLAN.md](COVERAGE-PLAN.md#f2-one-evolving-grammar-instead-of-new-frozen-versions).

F2 step 1 (`MacroSelection.latest`) became the one grammar: phase A moved macro expansion before parsing and removed the separate macro compiler, its selection and its producer. The planned second registry next to W24 is dropped.

## Risks

- **Older routes are not strict subsets.** Some inputs may be accepted only by an older selection, or drawn differently by it. The golden corpus shows each such input before anything is deleted.
- **Test churn.** Hundreds of tests check version details. Many are removed rather than rewritten. This is intended, but it is a large change and needs careful review, one route family at a time.
- **Native hash stability.** CoreText measurements can shift slightly between macOS runner images. The native hashes round coordinates to 1/1000 pt. A larger shift shows up as a golden change and is recorded deliberately.
- **Text routes.** The Linux layout probe does not reproduce the text routes, so their share is measured on macOS with the golden corpus.
