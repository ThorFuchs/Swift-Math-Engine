# SM01 dependency review (provisional)

The manifest pins [Apple Swift Crypto 5.2.0](https://github.com/apple/swift-crypto/releases/tag/5.2.0), revision `b0b1963823fe828065ef49c09c8c9489f43cf7be`, released 2026-11-24. Its Swift tools minimum is 6.2 and its manifest explicitly configures a Swift 6.4 feature; this is evidence of compatibility intent, not proof of a Linux build. It exposes SHA256 `hash`, incremental `update` and `finalize`. At review the published upstream advisories were patched by 5.2.0. Final admission still depends on the pinned Linux run and complete license/closure review.

`Package.resolved`, SHA-256 `3970e15fac6d5cb9ffa7bca3195a1a05b3bd4338c98e58726c87152eca789742`, resolves:

| Package | Origin | Version | Revision | Role |
|---|---|---|---|---|
| swift-crypto | https://github.com/apple/swift-crypto.git | 5.2.0 | `b0b1963823fe828065ef49c09c8c9489f43cf7be` | Crypto product is linked by the digest target only on Linux |
| swift-asn1 | https://github.com/apple/swift-asn1.git | 1.7.5 | `97fd57437fc94cfa6b62f2b8f84c50f433534e17` | Resolved from package metadata; CryptoExtras dependency, outside declared Crypto product closure |

Swift Crypto's manifest declares the Linux Crypto closure: `Crypto`, `CCryptoBoringSSL`, `CryptoBoringWrapper`, `CXKCP`, and `CXKCPShims`. On macOS the engine links CryptoKit; SwiftPM may still resolve package metadata. Actual linked and artifact membership must be confirmed by hosted build evidence. Swift Crypto vendors BoringSSL at `0226f30467f540a3f62ef48d453f93927da199b6` and XKCP at `11297f5`; see upstream `Sources/CCryptoBoringSSL/hash.txt` and `Sources/CXKCP/vendored-sources.txt`. Swift Crypto's NOTICE also names SwiftNIO derivations and Wycheproof test vectors; those tests are not requested by this package. SwiftASN1's NOTICE names SwiftNIO and Swift OpenAPI Generator script derivations; SwiftASN1 is not an engine product dependency.

The `Notices` directory retains the exact upstream license, NOTICE and contributor files and the BoringSSL license retrieved at its vendored revision, plus XKCP representative public-domain/CC0 header and the Brian Gladman redistribution terms. SHA-256 hashes:

| File | SHA-256 |
|---|---|
| SwiftCrypto-LICENSE.txt | `cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30` |
| SwiftCrypto-NOTICE.txt | `b3ddc2ae068e76b3beb71be03c0400f90090f9469aa491bf7b1ac42320af37b8` |
| SwiftCrypto-CONTRIBUTORS.txt | `8263bf3d1bbf5119302540fda2d68a078fb0e06d3b7ce4773d9ce612ab9396c5` |
| SwiftASN1-LICENSE.txt | `8c6db340475136df3c1201d458fa5755698eace76e510471ecc9d857d6083dac` |
| SwiftASN1-NOTICE.txt | `11dd3b3b783e6ec26098dd38ebc962986ea109b85447e28e62867b83bd0f8c5b` |
| SwiftASN1-CONTRIBUTORS.txt | `fdbfeafbbe12deba9ad4443de0546be862fc367da28ef79807e6564b8e4484eb` |
| BoringSSL-LICENSE.txt | `827c8d8fc207c2392794eef9e00fe246f9f61fdcc132556c275be3dd8c3cd97f` |
| XKCP-KeccakHash.c | `0e2b1e9e9e30e0d7a1042f11ac35d7d7ccd8dd86ac2a48718c863f7a45335064` |
| XKCP-brg_endian.h | `3f819e75718565e36fbb1f6ed31e800b4bd274c81adc81f6da2a5bf51c29cf66` |

Apache-2.0 and the identified permissive notices appear compatible with private use under their terms; binary redistribution requires retaining applicable notices, including Gladman's conditions. This preliminary inventory does not assert a complete file-level license review of the vendored BoringSSL/XKCP closure, nor grant public-distribution approval. Finish that review and tie required notices to actual built artifacts before dependency admission.

## SM01-Q file-level inventory

`VENDORED_FILES.tsv` inventories all 661 tracked files in the pinned Swift Crypto `Sources/CCryptoBoringSSL`, `Sources/CXKCP`, `Sources/CXKCPShims` and `Sources/CryptoBoringWrapper` trees, with each Git blob, size, SHA-256 and observed attribution basis. It is reproducible with `Scripts/SM01/inventory-vendored.py` against a clean exact-revision checkout. Its SHA-256 is `f0864c64a3e5346b822146173401041fbd8edad8df26fa747728240b766ae6ef`. The inventory is a source superset, not a claim that every file compiles or links on a particular architecture. Actual compile commands, object listings and client link/symbol output are collected per hosted run.

The file scan identifies 504 files with Apache headers, three with Apache headers and public-domain attribution, 13 with XKCP CC0 waiver headers, one Gladman notice, one SUPERCOP public-domain attribution, 18 unheadered Fiat files associated with the upstream Fiat license and authors, 113 other BoringSSL files without a recognized header (including 107 generated assembly files), and eight other configuration or metadata files without a recognized header. Absence of a file header is recorded as such rather than treated as an independent license grant. The BoringSSL tree license at its pinned revision covers the BoringSSL distribution; Fiat's own exact upstream license and AUTHORS have been separately retained. Swift Crypto's vendoring removes these Fiat files from the checkout's notice root. The exact upstream `third_party/fiat/METADATA` contains a stale statement calling the license MIT, while its adjacent `LICENSE` and `README.chromium` specify Apache-2.0; this discrepancy is retained for reviewer examination rather than silently normalized.

| Additional upstream file at BoringSSL `0226f30467f540a3f62ef48d453f93927da199b6` | SHA-256 |
|---|---|
| `third_party/fiat/LICENSE` | `9eacbcb81be660840c714a560a9d65ba07913db98dd4baf969f78dd499fdd60f` |
| `third_party/fiat/AUTHORS` | `ad74c036a6afaedc418fed65f171c877c2f74a4c70938a03930aa11c98a20508` |
| `third_party/fiat/METADATA` | `d563e3931e00982741d6bf065385bca046ce5959b2f6a9f98cfd9896f9e9cde2` |
| `third_party/fiat/README.chromium` | `d3d3c831f7db617448fdc141ec854bad560afae8be778bec048c353b5cd7e447` |

The source resolution includes SwiftASN1 for Swift Crypto's package metadata; the Crypto product's declared Linux target closure does not include CryptoExtras or SwiftASN1. Crypto, BoringSSL, the wrapper and XKCP are expected to compile on Linux; their actual build and executable link membership must be read from the per-run verbose build, objects and symbols rather than inferred from the graph. On macOS the engine's conditional dependency omits those targets and uses the system CryptoKit framework. The package distributes its own sources and retained notice files in this private repository; no release binary or public distribution has been produced. Any later binary or source distributor must carry applicable license and notice text, including the Gladman binary redistribution terms and the Fiat attribution, for the components it distributes. Private custody and public visibility remain separate decisions.

The Fiat-Crypto [README at revision `6ccc6638716d4632304baf1adbb5c47c3a12ea6f`](https://github.com/mit-plv/fiat-crypto/blob/6ccc6638716d4632304baf1adbb5c47c3a12ea6f/README.md#license) states that users may choose MIT, Apache-2.0 or BSD-1-Clause. BoringSSL's adjacent LICENSE is byte-identical to that revision's `LICENSE-APACHE`, and its `README.chromium` identifies Apache-2.0; the retained BoringSSL terms and authors are therefore the basis for this private use. The conflicting text in METADATA is retained as historical metadata rather than used as the license text.
