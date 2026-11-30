# SM02.4.3 — Optional SwiftUI adapter

This increment preserves the sealed donor's two SwiftUI views and original
three-file test/support suite. The `SwiftMathSwiftUI` product aliases
`RhoeMathSwiftUI` only on macOS. Its direct target edges are
`RhoeMathModel` and `RhoeMathQuartz`; the portable structural closure
is unchanged.

The views consume an already-created immutable Quartz PDF artifact. They do
not retain a live font owner. Preserve its viewport, coordinate conversion,
baselines, appearance, accessibility, outcome binding and refusal semantics.

The hosted test-first RED at revision `c3d5c35310a0fe622603336c719be922a23d063a`
observed the absent adapter source; raw receipt SHA-256
`94af765476dc8ba27fa2bce9f3b1dc6b41d7737409f352336f7d05cf1f3562bf`.
The preceding incomplete RED harness attempt remains separately preserved.

`ImportLedger.json` records all five donor objects; all are byte-identical.
The original three XCTest methods and compiled support examples are retained.
The private historical input remains absent and its test deferred.

Offscreen `ImageRenderer` qualification is actual native drawing, not
live GUI evidence. Math Lab, feature expansion and complete SM03/RC1
equivalence remain outside scope.
