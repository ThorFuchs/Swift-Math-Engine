# SM00 architecture review

Start with the [accepted conditions](DECISIONS.md), [SM01 bootstrap acceptance](SM01_ACCEPTANCE.md) and [target architecture](ARCHITECTURE.md). Then review [migration and custody](MIGRATION.md), [platforms and CI](PLATFORMS.md) and the [SM03 comparison contract](EQUIVALENCE.md).

| Artifact | Review use |
|---|---|
| [SM01 manifest sketch](Package.SM01.proposed.swift.txt), [SM02 manifest sketch](Package.proposed.swift.txt) and [product graph](ProductGraph.json) | Inactive bootstrap and migration manifests, target closures and later adapter boundaries |
| [Donor target inventory](DonorTargets.json) and [Swift source inventory](SwiftSourceInventory.jsonl) | Declared and actual dependencies, public declarations, platform imports and test membership |
| [Complete migration file map](MigrationFiles.tsv) and [inventory example](inventory_donor.py.txt) | Disposition, Git identity, selected content hashes and destination for every sealed tree path |
| [Qualification inputs](QualificationInputs.json) and [reader candidates](ReaderCandidates.jsonl) | Exact pins, restoration groups, independent receipt references, 14 skip dispositions and remaining reader reconciliation |
| [Receipt comparator example](compare_receipts.py.txt) | SM00 reference for passive receipt comparison. Hardened comparison and case-specific recorders are SM03 deliverables. |
| [Validation](VALIDATION.md) | Scope and results of SM00 verification |

SM00-R records the accepted architecture conditions. SM01 starts after final approval and merge. SM03 independently establishes migrated behavior before development authority moves in SM04.
