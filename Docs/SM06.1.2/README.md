# SM06.1.2 — Linux ARM64 development verification

The existing Linux SVG implementation was built and run at commit `c6c2dd1f005135e6ae3c8b9900a40e87aa8b844d`, tree `fcaacb9d8ab19fe7443dec477715be7b7a7f5b0d`. This report is documentation of that tested revision; it does not change or relabel the tested source.

## Environment and dependency

The existing `swift-ci-linux` VM ran Ubuntu 24.04.5 LTS on AArch64. Tests ran in an existing Swift 6.4.2 ARM64 image, `sha256:23d9b28ad97fb1cf1999edc3a0cb265ee915ed42299a9344e7173d5a6d2b05f4`, with two CPUs and a 6 GiB memory limit. The VM already had the FreeType runtime; development headers and `pkg-config` were installed in the temporary test container, not on the VM. The loaded FreeType runtime reported 2.13.2; the Ubuntu ARM64 package was `2.13.2+dfsg-1ubuntu0.2`. The shared library was an AArch64 ELF object and `ldd` resolved `swift-math` to `libfreetype.so.6`.

For an Ubuntu development environment, the system build prerequisites are `libfreetype6-dev` and `pkg-config`:

```sh
sudo apt-get install libfreetype6-dev pkg-config
```

FreeType is linked as a system library, not vendored. Its dual-license choice, attribution and distribution obligations are described in [SM06.1.1](../SM06.1.1/README.md); the existing bundled font identities and notices are unchanged.

## Functional results

The ARM64 run passed 32 selected tests: five FreeType-provider tests, three public SVG tests, four CLI tests and 20 structural regressions. These include the two layout profiles, symbols, nested fractions, radicals, scripts, operators, delimiters, accents, caller macros, glyph identities, dimensions, view boxes, empty and malformed inputs, and the closed-owner refusal. Both CLI profile commands produced standalone SVG.

A separate SwiftPM executable importing only `SwiftMathEngine` resolved the exact candidate revision and successfully rendered a caller-macro expression through both profiles, using one retained compilation and two SVG outputs per layout. Its fresh consumer resolution selected Swift Crypto 5.2.0 and SwiftASN1 1.7.6. The candidate checkout and its tracked lockfile stayed clean and retained SwiftASN1 1.7.5; the consumer's independently resolved version is not a change to the candidate pin.

For `\frac{x}{\sqrt{2}}+y^2`, the ARM64 KaTeX and OpenType SVGs were each byte-identical to their Linux x86_64 counterparts. XML root attributes and path sequences also matched, and both ARM64 outputs were rasterized and visually inspected. This is a finite comparison, not a general claim of cross-platform pixel identity.

- KaTeX SVG SHA-256: `2613948a1b9694a714206472fee211bcb7bc3ce6466a2434476d803c44eb4aa8`
- OpenType SVG SHA-256: `d9360a5cc3867852c2240d665e37b971c909ab19bfbb7efad3e669a4f713b611`
- Comparison record SHA-256: `e576f17b34d93b4375115b2d37b1ef791d611e6cadc3139f03eda6a5ba81fa5a`
- ARM64 test and first consumer attempt log SHA-256: `e4b9780fa2334ee6e3fd7c05cac98ba857b84bfb851eff76e619084a3a3c0195`
- Successful consumer log SHA-256: `1b8d57b6f40974349a8fd5eec953fbfbfbd2c96cbabf8b7d3d336ca4dc6bf192`

The first test-container attempt stopped because `cc` was absent; the existing `clang` was used in the next attempt. That run passed the tests and generated the SVGs, but its first external-consumer clone was stopped by Git's ownership check. A separate container-local Git trust configuration allowed the independent consumer to run; no repository security setting was changed. The attempts remain distinguishable in the retained logs.

Linux PNG/PDF, arbitrary custom fonts and OpenType text layout remain unavailable in this increment. WASI remains deferred under CT-D10. These are development results, not release admission or full cross-platform equivalence.
