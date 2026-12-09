# Changelog

This project uses [semantic versioning](https://semver.org). Before 1.0.0, any minor release may change the public API.

## Unreleased

### Source profile

- The public profile now tries every internal grammar in turn: the standard grammar, all shared macro grammars, the macro built-in, definition and structure grammars, and for inline formulas the text grammars. It also falls back when an accepted source fails in MathML export, or in native projection or layout. This covers 1,874 of KaTeX 0.19.1's 2,918 command surfaces, up from 1,838.

### Documentation

- `Docs/COVERAGE-PLAN.md` lists what has to be built for full KaTeX 0.19.1 coverage.

## 0.1.0 (2026-12-09)

First tagged release. It is an early development release, made so that clients can depend on a version range.

### Platforms

- Deployment floors are now macOS 15 and iOS 18. They were macOS 27.
- Linux builds `SwiftMathStructural`.
- A CI workflow runs on every push. It tests on Linux and macOS, and it builds an outside client at the macOS 15 and iOS 18 floors, including an iOS Simulator build.

### Products and naming

- All modules are named `SwiftMath*`, and every product has the name of its module. The `RhoeMath*` names are gone.
- There are three products:
  - `SwiftMathStructural`: `MathMLEngine`, TeX to Presentation MathML, on every platform.
  - `SwiftMathNative`: `HeadlessEngine`, TeX to PDF, PNG or MathML, on macOS and iOS.
  - `SwiftMathSwiftUI`: `MathDisplayListView`, on macOS and iOS. It re-exports `SwiftMathNative`.
- All other modules are internal to the package.

### Source profile

- There is one public source profile. The standard math grammar runs first. If it rejects the source, the macro and text grammar runs. The versioned profiles and routes are internal.
- `HeadlessRequest(tex:…)` creates a request on this profile.

### Dependencies

- `swift-crypto` is required `from: "5.2.0"`, not exactly 5.2.0. It is linked only on Linux.
