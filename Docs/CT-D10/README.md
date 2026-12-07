# CT-D10 — RC1 platform scope

> Linux SVG, PNG and PDF are now available through the shared display list; see [SM06.2](../SM06.2/README.md). Earlier platform observations below remain historical.

The official RC1 development and acceptance targets are macOS, iOS/iPadOS and Linux. Each target still requires its own applicable implementation, integration and functional verification; inclusion in the target list is not a claim that the current package is complete or qualified on that platform.

WebAssembly/WASI is deferred beyond the current RC1 development and acceptance scope. It is not a required build, test or release gate, and the engine does not currently claim WASI support. Existing portable interfaces, conditional dependencies and historical observations remain intact. The preceding WASI build successes, runtime failures, runtime identities and private traces are historical evidence, not proof either of fundamental incompatibility or of working compiler support. The earlier diagnostic proposal in the SM07.1 notes is superseded by this decision and is not current work.

The structural compiler, notation and MathML closure must remain independent of unnecessary Apple rendering frameworks. The SVG serializer remains portable; its current physical glyph-outline adapter and public physical rendering use Apple-native resources. Linux physical rendering and actual iOS/iPadOS integration remain product work and require their own verification.

WASI may be reconsidered for a concrete consumer need or after functional acceptance. Any later investigation should begin with a minimal runtime reproducer and an appropriate then-current compiler, matching SDK and runtime, rather than reopening the full engine diagnosis first.

## Local development check

With Xcode 27.2 and Apple Swift 6.4.2, the `SwiftMathEngine` and `SwiftMathUI` products built for the iOS simulator, and `SwiftMathUI` built for an unsigned generic iOS device. The simulator build covered arm64 and x86_64; the device build covered arm64. Xcode selected an iOS 15 deployment target for these builds. An availability fallback preserves the unavailable-state view on that target while retaining the existing system view on iOS 17 and later. This does not establish runtime behavior on iOS 15 or physical-device qualification.

Five focused macOS SwiftUI tests passed, including a retained caller-macro expression exported through SVG, PDF and PNG in both layout profiles. An attempted iOS simulator test did not execute: the generated product scheme has no test action, and the package test scheme attempts to build unrelated MathML tests that use `XMLDocument` and `XMLElement`, unavailable in the iOS SDK. The iOS runtime path therefore remains unverified.

The local Linux container daemon was unavailable, so no Linux build or runtime test was performed in this check. Portable SVG serialization does not by itself establish portable font-outline resolution or Linux physical rendering.
