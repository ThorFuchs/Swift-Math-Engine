# SM08.0 — Integrated product development baseline

This is ordinary product integration, not release admission or a replacement for the existing historical qualification records. The accepted Linux PNG/PDF commit `880c19b7bbcf457f3df55d99dc100dc4f758de72` already contains all of the current compositional compiler branch (`d9d85a83eef65eeb0bbc037873f587cdcd3a3f01`) and descends from the sealed SM02.4.3 baseline (`d0f90d37aa96b7ddb2282ab6d58f6e2597c1745c`). No compiler, public API or rendering commits need to be cherry-picked or merged again.

The inherited sequence includes the public facade (`9e011ae`), caller macro sources (`7ec6800`), bounded MathML Core (`5f671c7`), shared-display-list SVG (`83d76a9`), Linux FreeType SVG (`c6c2dd1`) and Linux Cairo PNG/PDF (`880c19b`). This baseline adds a cross-platform integrated consumer test, updates the standalone macro consumer to exercise both physical profiles, and reconciles the product documentation. The production compiler, Apple CoreText/Quartz paths, Linux FreeType/Cairo paths, package products and bundled resources are inherited unchanged.

## Product and dependency boundaries

`SwiftMathEngine`, `SwiftMathUI` and `swift-math` remain the primary public products. `SwiftMathUI` is declared when the package manifest runs on macOS and wraps the existing Apple SwiftUI adapter; the earlier `SwiftMathSwiftUI` product remains available. `SwiftMathStructural` remains a separate structural product without the Linux physical renderer. On Linux, the public engine's physical route uses `SwiftMathFreeType`, the system FreeType and Cairo libraries, the existing layout targets and the portable SVG serializer. On Apple platforms, the public physical route uses the existing native font and Quartz owners.

The package pins Swift Crypto 5.2.0; the tracked lockfile pins SwiftASN1 1.7.5. The separately resolved ARM64 consumer recorded in [SM06.1.2](../SM06.1.2/README.md) selected SwiftASN1 1.7.6. That observation does not update the repository pin. Installation and licensing requirements for the Linux system libraries and bundled fonts are in [SM06.2](../SM06.2/README.md).

## Remaining product work

1. **Native iOS/iPadOS integration:** execute a real iOS consumer and view on supported devices or simulators, address the package test scheme's macOS-only XML test dependencies, and verify baseline, accessibility, appearance and Dynamic Type behavior. Prior generic simulator and unsigned-device builds are compile evidence only.
2. **Mathematical language and composition:** replace remaining finite profile-specific admissions with general compiler, macro, notation and layout behavior; retain scope, provenance, resource budgets and explicit refusals for unsupported forms. Existing passing examples are finite witnesses, not complete KaTeX coverage.
3. **Per-node colors and presentation styles:** carry validated style intent through compilation and notation to MathML and the shared display list. `MathLayoutOptions.foreground` currently applies one color to the output, not individual nodes.
4. **OpenType text layout:** connect the existing verified text-face and layout contracts to the Linux physical route; Linux currently rejects OpenType text intent explicitly. Keep the existing Apple implementation and pinned font identities.
5. **General custom OpenType-MATH fonts:** introduce explicit font identities, validation, lifetime and deterministic fallback rules through the existing provider boundary. The current Apple byte provider is restricted to pinned STIX identities; Linux rejects custom providers.
6. **Expanded MathML Core:** extend the explicitly selected Core policy and its compatibility tests while preserving typed unsupported and resource-identity failures. Presentation MathML must never be silently relabeled as Core.

WASI remains deferred under [CT-D10](../CT-D10/README.md). Performance work is deferred. Historical setup residuals remain explicit: seven M05 tests previously stopped before assertions because their evidence directory was not configured, and two incremental-digest tests previously stopped in setup because the restored original fixtures were absent. This integration does not reopen those inputs or represent their assertions as passing.
