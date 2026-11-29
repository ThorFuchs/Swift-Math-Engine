# SM02.3.2 — layout and fixture migration candidate

The owner's scoped authorization covers the 44 `RhoeMathLayout`, 36
`RhoeMathFixtureKit`, and two `RhoeMathContractFixtures` files, along with
required tests, notices and qualification inputs. The donor is immutable commit
`591a1745c4243d28b460c33d2fa47d94f05fbd51`, tree
`b3dfe605a0668d522fbda513040958b39028c9ce`. See `RIGHTS.md`.

`ImportLedger.json` identifies each of the 82 original files. Eighty files are
byte-identical. The two digest adaptations are reconstructed from the exact
donor blobs by `Scripts/SM02.3.2-transform.py` and documented in
`TransformationLedger.json`. Both layout implementations remain in their
original shared module. No native font provider or renderer is introduced.
`InputNoticeLedger.json` records five required historical test inputs and two
donor-referenced license paths. The admitted existing fonts, dependency pins,
structural product closure, and Linux KaTeX bundle limitation remain unchanged.

`TestImportCandidates.json` records 59 original test sources; the independent
provider imports, 23 XML lookups in three MathML test sources, and one portable
test slice are reconstructed by `Scripts/SM02.3.2/verify_imports.py`.
`TestDisposition.json` retains the full
339-source inventory and clearly marks new sources pending hosted qualification.
Two portable-looking layout files still require original helpers that depend on
the unadmitted Apple font provider. The portable method of the mixed Lab test is
retained; its three Lab-resource methods remain deferred. The mixed native
font-provider test remains deferred. Historical test
assertions were not removed to bypass those dependencies.

The test-first reader controls exercise the actual migrated two-pass reader:
the two original K201/O301 inputs and their frozen lengths and digests; changed,
truncated, and oversized input; callback error propagation; and mutation during
the second pass with a caller that publishes only after successful completion.
A Linux-only control also preserves the original missing-local Git fallback
refusals; the original macOS Git fallback tests remain unchanged.
The unchanged K201 historical replay and macOS O301 worker tests are retained.
The K201 replay publishes its ledger after the actual reader returns. Separate
isolated process-interposition controls mutate disposable K201 copies immediately
before the second open and after the first 65,536 second-pass bytes have been
read. Each runs the unchanged historical caller and requires a hash refusal with
no replay ledger publication. Local macOS preflight passed; both hosted
executions remain required.

`GeometryComparison.json` records ten unchanged fixed-geometry tests run on an
independent donor source snapshot and on the destination. These are numerical
kernel observations; they are not evidence of native preparation, rendering, or
complete SM03 equivalence. The external fixture consumer validates the real
bundled admission and both layout revision identities; it does not fabricate an
authenticated prepared font owner or claim physical rendering.

The dedicated hosted workflows carry forward the prior structural, digest,
streaming, font, fixture-restoration, isolated-worker, donor comparison and
external-client checks, and add exact membership, K201 replay, O301 worker and
fixture-client evidence. A reviewable candidate is not qualified until both
independent exact-revision hosted receipts are joined and preserved.
