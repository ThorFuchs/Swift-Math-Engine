# SM00 architecture review

Start with the [target architecture and API proposal](ARCHITECTURE.md), then review the [migration phases and custody](MIGRATION.md), [platform and CI plan](PLATFORMS.md) and [independent comparison contract](EQUIVALENCE.md).

| Artifact | Review use |
|---|---|
| [Proposed Package.swift](Package.proposed.swift.txt) and [product graph](ProductGraph.json) | Inactive product manifest, target closures and later adapter boundaries |
| [Donor target inventory](DonorTargets.json) and [Swift source inventory](SwiftSourceInventory.jsonl) | Declared and actual dependencies, public declarations, platform imports and test membership |
| [Complete migration file map](MigrationFiles.tsv) and [inventory example](inventory_donor.py.txt) | Disposition, Git identity, selected content hashes and destination for every sealed tree path |
| [Qualification inputs](QualificationInputs.json) and [reader candidates](ReaderCandidates.jsonl) | Exact pins, restoration groups, independent receipt references, 14 skip dispositions and remaining reader reconciliation |
| [Receipt comparator example](compare_receipts.py.txt) | Passive comparison for independently produced SM03 receipts. Case-specific recorders remain an SM03 deliverable. |
| [Validation](VALIDATION.md) | Scope and results of SM00 verification |

Architecture review needs a decision on the structural SHA-256 boundary, native session lifetime, the timing of the physical target split, authorization for hosted Mac runners and the rights/notice inventory before distribution. SM01 starts after architecture approval. SM03 independently establishes migrated behavior before development authority moves in SM04.
