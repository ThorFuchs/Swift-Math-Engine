# Mechanical changes

All 43 imported production sources remain byte-identical. The destination's `SwiftMathStructural` composes the existing compiler and exporter: it passes validated documents and authenticated macro results through the existing entry points, without reparsing or manufacturing authority.

Eleven donor test files have qualification-only mechanical edits. `TransformedTests.json` records each donor blob and SHA-256, destination blob and SHA-256, and exact replacement counts. `DonorTransformedTests.tar.gz` preserves the original donor bytes. `Scripts/SM02.2/verify_transformations.py` reconstructs every destination byte from those originals and verifies the complete identities.

Three original CryptoKit imports are conditionally resolved to Apple Swift Crypto on Linux and remain CryptoKit on macOS. The test-only dependency does not use the destination digest wrapper as its oracle. The W25 matrix retains its 78 exact seed identities, literal expected SHA-256, assertions and record-only status.

Nine MathML test files change only the test-side XML attribute reader calls; two of those files also have the conditional CryptoKit import. A hosted Linux literal diagnostic showed that FoundationXML's `attribute(forName:)` returns nil for unqualified attributes on a namespaced element while its attribute list and XPath return the actual values; a missing-attribute control returned nil in all three. On macOS all three readers agreed. The adapter keeps the original named reader on macOS and selects the matching attribute by name from the element's list on Linux. A separate test compares that adapter against independent XPath results, including absence. All original expected values and assertions remain intact. Hosted qualification of the transformed tests is required.

The independent client uses the public `MacroCompilationInspection` and verifies that creating a validated document from unauthenticated inspection is rejected. It never accesses package-only macro state or creates authenticated authority.
