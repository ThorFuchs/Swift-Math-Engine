# SM00 validation record

- GitHub reports both repositories private. Destination main was independently queried at bootstrap 58d98f4d38041ea29d84839062d95548e4882268. The donor merge and both parent identities and the qualified/sealed tree match the admission receipt. Its local carrier member and the Q, QC and LC ZIPs reproduce their original SHA-256 identities. See [QualificationInputs.json](QualificationInputs.json).
- Evaluated both the sealed and proposed manifests using swift package dump-package with Apple Swift 6.4.2 and macOS SDK 27.2 on arm64. The proposed graph has 16 targets and 10 products. Each product closure was recomputed, and both recorded target graphs are acyclic. The seven-target structural closure excludes native physical targets. The source graph still has the catalog digest seam on Linux.
- Compared all 14,466 migration paths, object IDs, file modes and sizes with the exact sealed Git tree. Scanned declared and standalone target paths for 653 Swift files, 791 potential reader lines and 2,605 content hashes. Checked the 44 W01 payload lengths and hashes against the original byte contract. Reconciled 281 original fixture identities across the five restoration groups, 38 literal test-reader entries and 14 skip dispositions from the reviewed dependency and skip records. The inventory routine reproduced all four generated inventory files byte for byte.
- Exercised eight synthetic cases for the passive receipt comparator. Equal observations with an exact producer alias returned exit 0. A geometry difference and a numeric type difference returned exit 1. Unexecuted status, empty case membership, invalid artifact hash, geometry alias and wrong source identity returned exit 2.
- SM00 assessed manifest definitions and existing reviewed evidence. Fresh destination compilation, runtime producers, original fixture restoration into the destination and comparative execution belong to SM01–SM03. Linux portability, native runner admission and external-client use are open gates.

To reproduce the file and source inventories, obtain the exact sealed tree in a private Git object store. In a separate clean donor checkout run swift package dump-package and save its JSON. Copy QualificationInputs.json into an empty scratch directory, then run:

```sh
python3 inventory_donor.py.txt /path/to/donor.git /path/to/package.json /path/to/scratch
```

Use the same manifest host/platform and compare DonorTargets.json, MigrationFiles.tsv, SwiftSourceInventory.jsonl and ReaderCandidates.jsonl. The replay needs access to the sealed tree and its selected blobs. The published inventories contain identity and lexical information under private review.

## SM00-R closeout checks

- Evaluated the two revised inactive SwiftPM sketches using Apple Swift 6.4.2 and macOS SDK 27.2. For this manifest-only check, substituted a syntactically valid dummy version in temporary copies. The tracked sketches retain the SM01 decision marker. Dependency resolution, compilation and runtime execution belong to SM01.
- Matched the evaluated manifests to the graph. The SM01 sketch has four targets including two test targets and one product. The SM02 mathematical sketch has 17 targets and 10 products. Checked all transitive product closures, both acyclic graphs, the four production digest edges, the Linux-only Crypto product edge and the eight-target structural closure. The SwiftMathNative alias still resolves to RhoeMathHeadless.
- Recomputed all seven documented known-answer hashes outside the future Swift adapter and validated repository-local document links. Verified the reviewed path inventory, Swift import inventory, fixture records and passive comparator are byte-identical to the reviewed architecture head.
