# Mechanical changes

All 43 imported production sources remain byte-identical. The destination's `SwiftMathStructural` is a new composition of the existing compiler and exporter: it passes validated documents and authenticated macro results through the existing entry points, without reparsing or manufacturing authority.

The imported test `Tests/RhoeMathTeXTests/W25StructuralSourceMatrixTests.swift` replaces only `import CryptoKit` with a conditional import of Apple Swift Crypto on Linux and CryptoKit elsewhere. Donor blob: `d863575d189aae79b79fe494785709377593bca5`. Destination blob: `9ca2ccde7b8f5823eb2bd6077c95c7808207ff81`. The test retains its original literal expected SHA-256, 78 seed identities, assertions, source/projection calls, output and explicit record-only status. Crypto is a test-only direct dependency on Linux; it does not use the destination's digest wrapper as its oracle. Cross-host execution remains pending.
