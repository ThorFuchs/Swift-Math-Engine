# Test-first record

The unmodified original Quartz and Headless tests and their declared target dependencies were installed in a clean checkout of the sealed base before adding either production target. The first focused `swift test` invocation exited 1 because `Sources/RhoeMathQuartz` was absent. Its diagnostic identified the missing target source directory. This is a dependency-admission RED witness; it is not a claim that an assertion executed.

The six source blobs were then imported without byte changes. A focused local build/test run and exact-revision hosted runs are the corresponding GREEN gates. The raw first-run diagnostic, subsequent local logs, candidate hosted archives, and independent receipts are retained in private custody with hashes. The first local compilation was interrupted to protect a low-space volume; that attempt is retained separately and is not represented as a successful test.
