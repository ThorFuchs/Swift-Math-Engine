#!/usr/bin/env bash
set -uo pipefail
workspace=${GITHUB_WORKSPACE:?}; out=${1:?}; base="${RUNNER_TEMP:?}/sm02-2-oracle"; donor="$base/donor"; destination="$base/destination"
mkdir -p "$donor" "$destination/Sources/SemanticProbe"
python3 Scripts/SM02.2/prepare_oracle.py "$donor" > "$out/donor-source-check.log" 2>&1 || exit 1
cat > "$donor/Package.swift" <<'DONOR'
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"OriginalOracle", platforms:[.macOS("27.0")], targets:[
 .target(name:"RhoeMathModel",resources:[.process("Resources")]),
 .target(name:"RhoeMathNotation",dependencies:["RhoeMathModel"]),
 .target(name:"RhoeMathCatalog",dependencies:["RhoeMathModel"],resources:[.process("Resources")]),
 .target(name:"RhoeMathTeX",dependencies:["RhoeMathModel","RhoeMathCatalog","RhoeMathNotation"]),
 .target(name:"RhoeMathMathML",dependencies:["RhoeMathModel","RhoeMathCatalog"]),
 .executableTarget(name:"SemanticProbe",dependencies:["RhoeMathModel","RhoeMathCatalog","RhoeMathTeX","RhoeMathMathML"])
],swiftLanguageModes:[.v6])
DONOR
mkdir -p "$donor/Sources/SemanticProbe"
cp "$workspace/Scripts/SM02.2/SemanticProbe/main.swift" "$donor/Sources/SemanticProbe/main.swift"
cp "$donor/Sources/SemanticProbe/main.swift" "$destination/Sources/SemanticProbe/main.swift"
cat > "$destination/Package.swift" <<CLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"DestinationOracle", platforms:[.macOS("27.0")], dependencies:[
 .package(url:"https://github.com/ThorFuchs/Swift-Math-Engine.git", revision:"${GITHUB_SHA}")
],targets:[.executableTarget(name:"SemanticProbe",dependencies:[
 .product(name:"RhoeMathModel",package:"Swift-Math-Engine"),
 .product(name:"RhoeMathCatalog",package:"Swift-Math-Engine"),
 .product(name:"RhoeMathTeX",package:"Swift-Math-Engine"),
 .product(name:"RhoeMathMathML",package:"Swift-Math-Engine")
])])
CLIENT
cp "$donor/Package.swift" "$out/donor-oracle-Package.swift"
cp "$destination/Package.swift" "$out/destination-oracle-Package.swift"
cp "$workspace/Scripts/SM02.2/SemanticProbe/main.swift" "$out/oracle-main.swift"
(cd "$donor" && SM02_SEMANTIC_OUTPUT="$out/donor-serialized" swift run --jobs 2 SemanticProbe) > "$out/donor-oracle.log" 2>&1
rc=$?; printf '%s\n' "$rc" > "$out/donor-oracle.exit"; [ "$rc" -eq 0 ] || exit "$rc"
(cd "$destination" && SM02_SEMANTIC_OUTPUT="$out/destination-serialized" swift run --jobs 2 SemanticProbe) > "$out/destination-oracle.log" 2>&1
rc=$?; printf '%s\n' "$rc" > "$out/destination-oracle.exit"; [ "$rc" -eq 0 ] || exit "$rc"
cp "$destination/Package.resolved" "$out/destination-oracle-Package.resolved"
python3 "$workspace/Scripts/SM02.2/compare_semantics.py" "$out"
