# SM01-Q qualification

The Control Tower accepted candidate `68882323d56808dd41abe355f496c44a976bcb29`, tree `58f6637212a02845fdb85c9d57ddc558b0530889`, at source-review level and authorized qualification closure. Production source files and dependency versions remain unchanged in the harness amendments.

## Destination macOS access

The destination repository's own [xcode-27 probe](https://github.com/ThorFuchs/Swift-Math-Engine/actions/runs/46153419702/job/141004764427) succeeded without changing account or billing settings. GitHub assigned `xcode-27-arm64`, image `20261123.0387.2`, macOS 27.0.1 build 26A434, Xcode 27.1, and Apple Swift 6.4 (`swiftlang-6.4.0.34.1 clang-2100.3.34.1`). The downloaded `gh run view --log` output SHA-256 is `4add0a60b2962b64dd9ef7586997c75c70859720ac55601cf64d7ab1f4bc8ca6`. The probe is runner-access evidence, not the final package test.

## Qualification plan

`Scripts/SM01/plan.json` freezes the four test method identities and seven independent expected digests. Each job records separately the SwiftPM discovery and execution outputs, all stage commands, exit statuses and raw evidence, clean source and lock before/after, exact revision/tree, provider, remote client origin, exact dependency pins, client checkout, package and client graphs, verbose build and link commands, object lists, executable symbols and public symbol graph. The macOS digest tests print direct CryptoKit bytes and compare them with the adapter. `validate.swift` refuses absent or duplicate tests, changed digests, unexpected providers, incorrect package origin or dependency pins, exposed provider types and unexpected client compile/link closure. Client credentials are scoped to the destination repository and are not written into receipts. Each private Actions artifact contains an SHA-256 index. `join.py` separately rechecks the two artifacts against a caller-supplied commit and tree and the frozen plan; it does not turn an unavailable lane into a pass.

During harness preparation the receipt validator was exercised with a synthetic discovery list and earlier Linux logs, plus a local direct-CryptoKit test log. Negative controls for a missing test, changed digest and wrong dependency origin each refused the evidence. These checks are harness development evidence, not hosted qualification of a later commit. Earlier hosted attempts and their artifacts remain available on Actions.

## Paired attempt at `cb80d7a`

The [macOS run](https://github.com/ThorFuchs/Swift-Math-Engine/actions/runs/46154235923/job/141007225262) passed, while the [Linux run](https://github.com/ThorFuchs/Swift-Math-Engine/actions/runs/46154235880/job/141007225273) failed its harness checks. Linux build, four tests, all seven vectors and client outcomes passed, but the checkout check used lowercase on a case-sensitive filesystem and the target-object check omitted Swift Build's `-t.build` spelling. Its uploaded `SHA256SUMS` file hashes to `f15ee132396c5af70a67359ba6f0dae16169f51ecbf6fa7c77aec03cc09584d6`; the macOS index hashes to `8dc26f283420006b328224c277961536f899c6c405f2b63d161a50687dd9f564`. Both artifacts were downloaded and verified. The amended validator accepts the captured Linux objects and rejects a synthetic removal of BoringSSL objects. Both lanes must rerun at the amended commit; neither earlier result is relabeled.
