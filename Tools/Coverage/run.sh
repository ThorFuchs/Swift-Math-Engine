#!/usr/bin/env bash
# KaTeX coverage run. Usage: DONOR=<RhoeMath checkout> bash Tools/Coverage/run.sh <work dir>
# Needs node and a Swift 6.4 toolchain. See Docs/COVERAGE-0.1.0.md.
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; engine="$(cd "$here/../.." && pwd)"
work="$1"; mkdir -p "$work"; cd "$work"
ENGINE="$engine" python3 "$here/build_corpus.py"
node "$here/katex_ref.js" "$DONOR/ThirdParty/KaTeX-0.19.1/Distribution/katex.js" ./candidates.json ./reference.json > katex.log
python3 "$here/select_inputs.py"
# The probe needs package-internal routes, so it builds inside a detached worktree.
rm -rf wt; git -C "$engine" worktree add -q --detach "$work/wt" HEAD
mkdir -p wt/Sources/CoverageProbe; cp "$here/CoverageProbe.swift" wt/Sources/CoverageProbe/main.swift
echo 'package.targets += [.executableTarget(name: "CoverageProbe", dependencies: ["SwiftMathModel", "SwiftMathCatalog", "SwiftMathTeX", "SwiftMathMathML"])]' >> wt/Package.swift
swift build --package-path wt -c release --product CoverageProbe
python3 -c "
import json; d = json.load(open('engine_inputs.json'))
for i in range(6): json.dump(d[i::6], open(f'shard{i}.json', 'w'))"
for i in 0 1 2 3 4 5; do wt/.build/release/CoverageProbe "shard$i.json" "out$i.json" 2>/dev/null & done; wait
python3 "$here/analyze.py"
git -C "$engine" worktree remove --force "$work/wt"
