# SM01 bootstrap acceptance

**Start gate.** Merge the final approved SM00 documentation PR. Start from that exact main commit, identify the SM01 tested commit and tree, and retain the private sealed donor as the migration authority.

## Package and external client

- Commit an active `Package.swift` with Swift tools 6.4, `swiftLanguageModes: [.v6]` and macOS 27.0 as the minimum Apple deployment target. Use the [SM01 manifest sketch](Package.SM01.proposed.swift.txt) after replacing the decision marker with the reviewed exact version.
- Deliver two source targets and two test targets. `SwiftMathDigest` is package-internal and has no product. `SwiftMathBootstrap` is an opt-in engineering product for exact-byte fixture integrity. Its proposed public operation, `FixtureIntegrity.matches(bytes:expectedSHA256Hex:)`, verifies bytes against a supplied 64-digit lowercase digest. It returns a typed error for a malformed expected digest and a boolean for a well-formed comparison. It exposes Swift byte and text types. Document it as a bootstrap utility and record its eventual disposition in SM02. The digest boundary accepts raw bytes, returns all 32 SHA-256 bytes and supplies deterministic lowercase hex where needed.
- From a separate empty SwiftPM client root, resolve the destination package at the exact tested revision. Import only `SwiftMathBootstrap` and verify a pinned fixture, a changed-byte mismatch and a typed malformed-digest rejection. Run on both hosts. Check the package dependency graph and public signature for the absence of exposed `CryptoKit` or `Crypto` types. Keep any local checkout path override explicit and out of the hosted acceptance client.
- SM01 establishes real fixture integrity, resolution, packaging and CI behavior. Mathematical frontend, layout, display lists, PDF/PNG, structural export, Lab and profile conservation are qualified with production code in SM02 and SM03. The only bootstrap product is the integrity utility. Optional private engineering smoke does not change the hosted gates.

## Digest byte-equivalence controls

Run the same frozen vectors against the adapter on both hosted jobs. Explicitly capture the selected provider, the full 32-byte result and lowercase hex. Use exact byte arrays for Unicode and binary fixtures. On macOS, compare direct CryptoKit results with the adapter for the same vectors. On Linux, compare results from the Swift Crypto-backed adapter with both the pinned expectations and the macOS receipt. Tests exercise exact bytes including embedded zeroes and distinct Unicode sequence spellings. Exercise deterministic chunk boundaries, leading-zero digest serialization and repeated calls. Record vectors and their membership before running the jobs. Keep the expectation generator distinct from the tested adapter.

| Input bytes | Expected SHA-256 hexadecimal |
|---|---|
| Empty | `e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855` |
| ASCII `abc` | `ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad` |
| UTF-8 bytes `c3 a9` | `4a99557e4033c3539de2eb65472017cad5f9557f7a0625a09f1c3f6e2ba69c4c` |
| UTF-8 bytes `65 cc 81` | `bf12767b0f2a56b2190075bae8169f656e3ce8d6357d4aff184bc6c7ea48f9f6` |
| Bytes 0 through 255 in order | `40aff2e9d2d8922e47afd4648e6967497158785fbd1da870e7110266bf944880` |
| ASCII `286` (two initial zero hex digits) | `00328ce57bbc14b33bd6695bc8eb32cdf2fb5f3a7d89ec14a42825e15d39df60` |
| One million ASCII `a` bytes | `cdc76e5c9914fb9281a1c7e284d73e67f1809a48a497200e046d39ccc7112cd0` |

## Dependency resolution and license inventory

1. Review an exact Apple Swift Crypto release and its commit for Swift 6.4 compatibility on the chosen Linux image, the SHA-256 API used and the minimal `Crypto` product closure. Use that exact release in the manifest, commit the resulting `Package.resolved`, and record repository URL, release, commit and pin file hash. Pin transitive resolution and reject drift on fresh checkout in both lanes. Select an upstream-supported release in SM01. [Apple Swift Crypto documentation](https://github.com/apple/swift-crypto)
2. Resolve from the checked-in pin and fail if the resolved file or dependency identities change. SwiftPM may fetch package-level metadata on either host. In the graph, only the Linux target edge links the `Crypto` product. Apple uses CryptoKit directly. Keep implementation provider types behind package access and avoid custom hashing.
3. Record license and NOTICE paths, exact file hashes, attribution, origin and version/revision for Swift Crypto and its resolved and vendored inputs at the selected version. Record which components resolve, build, link and enter each product or CI artifact. Retain required notices. Review license compatibility and private distribution custody before admitting the dependency. This inventory carries no public visibility approval.

## Hosted jobs and receipts

| Gate | Hosted Linux | Independently authorized hosted macOS |
|---|---|---|
| Environment | Pin runner image/digest and exact Swift 6.4 toolchain/build. Record OS/kernel, architecture and command output. | Record runner assignment, image ID, Xcode build, SDK version and build, developer directory, Swift 6.4 compiler/build and actual macOS. Require SDK and deployment support for macOS 27. |
| Checkout and resolution | Fresh destination checkout, exact Git commit and tree. Clean before execution. Use separate scratch and external-client roots, a version-locked dependency resolution and a pinned CI action revision for any action used. | Same evidence and root isolation. Record the independently granted runner access. Verify macOS target values and the CryptoKit provider. |
| Commands | `swift package dump-package`, `swift package --force-resolved-versions resolve`, `swift build`, full bootstrap `swift test`, and the independent client build/run. Capture exact commands, exit codes and per-test outcomes. | Same bootstrap steps, including direct CryptoKit comparison. Test the admitted compiler and SDK, then compare the digest receipts across platforms. |
| Closure | Emit a private receipt and raw logs with hashes after success or failure. Verify commit and resolved dependencies are unchanged. | Same receipt plus provider/SDK evidence. If hosted runner authorization is absent or execution does not finish, explicitly record the pending or failed hosted gate. |

Use a separate joined check on the two actual job receipts. Reconcile exact tested commit/tree, dependency pins, vector IDs, raw digest bytes and hex, expected outcomes and consumer assertions. Return checkout commands, runner/toolchain identities, package dump and lockfile hash, stage exit codes, discovered/executed/skipped test IDs, client outcomes and raw log artifact hashes. Required bootstrap tests and client controls have zero unreviewed skips and must execute on both hosted lanes. Reproduce from clean roots without a source archive, local donor checkout or historical build cache at bootstrap time. Any Studio execution needs an independent, coordinated cross-project reservation with measured free-space and process guards, and keeps its own receipt.

## SM02 and SM03 fixture acquisition

- Begin with the tracked items in [MigrationFiles.tsv](MigrationFiles.tsv) and [QualificationInputs.json](QualificationInputs.json). Source the pinned blobs from the immutable private donor or an authorized recovery carrier by exact object/content identity. Preserve paths, modes, raw bytes and notices for KaTeX 0.19.1, historical 0.19.0 authority, STIX faces, resource tables, cards, baseline corpora and independent oracles. Retain 44 W01 guarded inputs in the original relative layout for W01 validation, and check destination transformations separately.
- Before the first imported test that reads a restored fixture, designate an authorized private carrier or read-only release service and principal for all five groups (30, 6, 243, 1, 1). Publish a private acquisition receipt mapping immutable carrier ID, path, length, SHA-256 and original Git blob where recorded to the consuming reader and restore destination. Verify both the group manifest and each member, reject foreign bytes, symlinks, path escapes, conflicting files and missing members. Keep writes in an owned fresh test root and record each deterministic derived index. Use named, fresh output directories for emitted evidence.
- In SM02, exercise the restoration/read path from an independent clone whose credentials can access only the specified inputs. Reconcile dynamic readers with the existing ledger and explicitly disposition unavailable originals. In SM03, restore the frozen membership independently into donor and candidate roots, verify both closures, exercise unavailable/stale controls, and retain an auditable raw index. Carry the 14 skip dispositions and original negatives. The nine deferred observational audits retain replay paths and keep their deferred status.
- The carriers, access mechanism and permissions must be verified before claiming SM02 or SM03 qualification. Original worktrees, hidden Git objects, workstation archives and previous scratch directories are outside the execution contract.

**Exit.** A standalone review verifies package and product identities, exact dependency resolution with license inventory, both hosted receipts, joined known-answer outcomes and both external-client runs. Record bootstrap acceptance at the tested commit/tree. SM02 imports production behavior only after review of that receipt.
