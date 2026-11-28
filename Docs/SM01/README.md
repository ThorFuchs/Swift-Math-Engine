# SM01 bootstrap: review in progress

## SM00 approval and merge receipt

Control Tower supplied `SM00_APPROVED` and authorized SM01. PR [#1](https://github.com/ThorFuchs/Swift-Math-Engine/pull/1) was checked before transition: base `58d98f4d38041ea29d84839062d95548e4882268`, head `824e302b91c9b263867c6952d58d41cf473121b0`, tree `2c1491c7065039f293bf25a0974c42fe7cf57406`. It was marked ready and merged with method `merge` and the expected-head guard. The resulting main commit is `a5b8cc859a6d14a41f702ad5ed3a71f3ac9062e3`; its first parent is the expected base, second parent is the approved head, and its tree is exactly `2c1491c7065039f293bf25a0974c42fe7cf57406`. The SM01 branch starts at that merge.

## Scope and provisional evidence

The sole product, `SwiftMathBootstrap`, checks exact bytes against a lowercase SHA-256 expectation. Invalid expectations throw `FixtureIntegrity.Error.malformedExpectedSHA256Hex`; valid but different hashes return false. `SwiftMathDigest` has package access and no product. Its implementation selects CryptoKit on Apple and the Crypto product on Linux. Only byte arrays and strings appear in the product API. SM02 must explicitly decide the bootstrap utility's eventual disposition. This is not mathematical behavior.

The frozen seven vector IDs and expected values are in `SM01_ACCEPTANCE.md` and `Tests/SwiftMathDigestTests`. The tests also exercise direct CryptoKit comparison, repeated calls, chunk sizes 1, 55, 56, 63, 64, 65 and 4096, byte-exact Unicode and binary cases, and leading-zero serialization. Bootstrap tests cover matching, changed bytes, bad lengths, nonhex, uppercase, Unicode and trailing newline, followed by a valid input. The test-first log shows missing API compile errors before implementation.

`Evidence/local` preserves a non-hosted engineering check on a MacBookPro18,2: macOS 27.3 build 26C5035r, Xcode 27.2 build 27B48, SDK 27.2, Apple Swift 6.4.2 (swiftlang-6.4.2.1.9 clang-2100.4.1.1), arm64. The local test run executed four XCTest methods, zero failures and zero skips, including all seven CryptoKit vectors. These logs were captured from the working tree, not a clean exact-commit hosted checkout, and are not qualification receipts. The initial red command was `swift test --scratch-path /private/tmp/sm01-red-build --cache-path /private/tmp/sm01-spm-cache`; its Swift build failed as expected. A shell variable assignment after the command also failed, so its wrapper exit is not a clean independent exit record. The passing command was `swift test --force-resolved-versions --scratch-path /private/tmp/sm01-red-build --cache-path /private/tmp/sm01-spm-cache`. The dump and dependency graph are local observations only.

| Evidence file | SHA-256 |
|---|---|
| `test-first-red.log` | `6a611103aaf93edb7b1f4327bcf24e5c173bac10eef65e1da436b521933e92a3` |
| `test-macos-engineering.log` | `84c726ed99034f812baddb6b6d065b414cd367ffaaf40279e7735e2b123befd1` |
| `dump-package.json` | `7f894cc682b0e501a82a47a1e3a0580dba22b011eabd501d77709037b600bc13` |
| `dependencies.json` | `d30230a797e3eb69d272f2fc89bbe8280c32d56004cd78b2e4add5d382d15dbd` |

## Hosted gates

The Linux workflow is an attempt using the official Swift 6.4.2 Bookworm amd64 image pinned by manifest digest; it preserves command, stage, raw test, client, graph and environment files as a private Actions artifact even on failure. A successful job requires separate reconciliation of its actual receipt and source identity; the workflow alone does not confer acceptance. Hosted macOS requires independently granted runner access and an actual supported SDK/toolchain. No macOS runner authorization or receipt has been established here. The joined digest comparison cannot run until both qualifying receipts exist. No local result substitutes for either gate.

A separate local client resolved the published initial candidate `7d38e5d30fd99d636cdaf4a494c57183251bc1ca` from GitHub. Its first attempt failed because the client omitted the required macOS 27 platform; adding that platform produced a successful match, changed-byte mismatch and typed malformed rejection. The client manifest, source, resolved pins and both logs are retained below. This is a local check of the initial candidate, not a hosted receipt for a later revision.

| Client evidence | SHA-256 |
|---|---|
| `client-first-attempt.log` | `bc7d9dacbabf4a0b7b639b8cbf1422710c38d763bdac102d923055626d4e7` |
| `client-corrected.log` | `21ab34e25b99ab79bddf9a8376f5a8f368cdf2d35079781ac73b87f9374e0c7a` |
| `client-Package.swift.txt` | `dc57e951318a441433e22cdd54fd309821742b1b75bfb944c48039d86e58403d` |
| `client-main.swift.txt` | `9fac63d498b4b6faeb30bbe7b2de95e2fd27187575d2654565d31060fceb6001` |
| `client-Package.resolved.json` | `d3ea14f6fd09b0066a26f03316371e664c2f40caf995e79575467bf2e83d4cc1` |

The hosted Linux attempt [46144593667](https://github.com/ThorFuchs/Swift-Math-Engine/actions/runs/46144593667) at `085637127f656ad9cf8fc586426aadc0446a187a` failed overall. Its pinned Debian 12 x86_64 Swift 6.4.2 build and four XCTest methods passed; all seven Swift Crypto vectors matched the expectations, and the remote-revision client printed all three expected outcomes. Git's container ownership guard prevented commit/tree and clean-state verification, and Python was missing for the pin checker (exit 127), so this is not a qualifying receipt. The raw uploaded artifact has `SHA256SUMS` SHA-256 `8f3ce847d995867955cae33aecc603fc2f69561fda520aed7a595b562332881c`. All listed hashes were checked after download. This revision adds a narrowly scoped safe-directory configuration and replaces the Python pin checker with Swift; a new exact-revision run is required. The earlier attempt 46144453151 also failed and remains on Actions.
