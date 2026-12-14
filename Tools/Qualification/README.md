# Runtime qualification

The package declares macOS 15 and iOS 18 as its floors, but it needs Xcode 27 to build, and Xcode 27 runs only on newer systems. The CI workflow therefore compiles for the floors without running there. This directory closes that gap: the probes are built with Xcode 27 for the floors and then run on a machine with macOS 15 and in an iOS 18 Simulator.

## What runs

| Probe | Checks |
| --- | --- |
| `CoverageProbe` | Every corpus input through `MathMLEngine`, against the MathML ledger and golden corpus (`Tools/Coverage/run.sh`). |
| `NativeCoverageProbe` | Every corpus input through `FormulaRenderer` as PDF with the KaTeX fonts, OpenType and IBM Plex, against the native ledgers and golden corpus (`Tools/Coverage/native.py`). The golden hash covers the drawing of the display list, so Core Text measurements must match those on the current system. |
| `RuntimeQualificationProbe` | PNG, SVG and PDF output on every backend, decoded again with ImageIO and Core Graphics, and `MathView` drawn with SwiftUI's `ImageRenderer`. |

The golden files are recorded on the current system. A difference on a floor system means that the engine draws differently there, and fails the run.

## Running

```bash
bash Tools/Qualification/build.sh macos probes-macos.tar.gz
bash Tools/Qualification/build.sh ios-simulator probes-ios.tar.gz
```

These need Xcode 27. They print the minimum system recorded in each binary. Copy an archive to the floor system, with a checkout of the same commit, and run:

```bash
bash Tools/Qualification/run.sh macos probes-macos.tar.gz
bash Tools/Qualification/run.sh ios-simulator probes-ios.tar.gz
```

For the simulator, the script creates and boots a simulator with the oldest installed iOS 18 runtime and runs the probes in it with `xcrun simctl spawn`. Python 3 is needed; Swift is not.

The `Runtime qualification` workflow does this for pull requests and on `main` when the change touches the probes, the corpus or the code they run (`Scripts/CI/changed-areas.py`), and on request: one job builds on the `xcode-27` image, two jobs run on the `macos-15` image, natively and in the simulator.
