#!/usr/bin/env bash
set -euo pipefail
workspace="${GITHUB_WORKSPACE:?}"; out="${RUNNER_TEMP:?}/sm0243-r1-focused"; client="$RUNNER_TEMP/r1-focused-client"; scratch="$RUNNER_TEMP/r1-focused-build"
mkdir -p "$out" "$client/Sources/Client"
{ printf 'commit=%s\ntree=%s\ngithub_sha=%s\nrunner_os=%s\n' "$(git rev-parse HEAD)" "$(git rev-parse HEAD^{tree})" "$GITHUB_SHA" "$RUNNER_OS"; swift --version; python3 --version; uname -a; } > "$out/environment.log" 2>&1
python3 "$workspace/Scripts/SM02.4.3-R1/test_pins.py" > "$out/unit-tests.log" 2>&1
cat > "$client/Package.swift" <<CLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"FocusedClient", platforms:[.macOS("27.0")], dependencies:[
 .package(url:"https://github.com/ThorFuchs/Swift-Math-Engine.git",revision:"$GITHUB_SHA"),
 .package(url:"https://github.com/apple/swift-asn1.git",exact:"1.7.5")
], targets:[.executableTarget(name:"Client",dependencies:[.product(name:"SwiftMathStructural",package:"Swift-Math-Engine")])])
CLIENT
cat > "$client/Sources/Client/main.swift" <<'SWIFT'
import SwiftMathStructural
print("focused-client=ok")
SWIFT
cp "$client/Package.swift" "$out/Package.swift"; cp "$client/Sources/Client/main.swift" "$out/main.swift"
cd "$client"
swift package --scratch-path "$scratch" resolve > "$out/resolve.log" 2>&1
cp Package.resolved "$out/Package.resolved.before"
python3 "$workspace/Scripts/SM02.4.3-R1/pins.py" Package.resolved "$scratch" "$GITHUB_SHA" > "$out/admission-before.json"
swift build --scratch-path "$scratch" --force-resolved-versions --jobs 2 --verbose > "$out/build.log" 2>&1
python3 "$workspace/Scripts/SM02.4.3-R1/pins.py" Package.resolved "$scratch" "$GITHUB_SHA" --expected-lock "$out/Package.resolved.before" > "$out/admission-after-build.json"
swift package --scratch-path "$scratch" --force-resolved-versions show-dependencies --format json > "$out/graph.json" 2> "$out/graph.err"
python3 "$workspace/Scripts/SM02.4.3-R1/pins.py" Package.resolved "$scratch" "$GITHUB_SHA" --expected-lock "$out/Package.resolved.before" > "$out/admission-after-graph.json"
swift run --scratch-path "$scratch" --force-resolved-versions --skip-build Client > "$out/run.log" 2>&1
python3 "$workspace/Scripts/SM02.4.3-R1/pins.py" Package.resolved "$scratch" "$GITHUB_SHA" --expected-lock "$out/Package.resolved.before" > "$out/admission-after-run.json"
cmp Package.resolved "$out/Package.resolved.before";cp Package.resolved "$out/Package.resolved.after"
grep -Fx 'focused-client=ok' "$out/run.log"
if grep -E '\.product\(name:[[:space:]]*"SwiftASN1"' "$client/Package.swift"; then exit 1; fi
cd "$out"; find . -type f ! -name SHA256SUMS -print | LC_ALL=C sort | while read -r p; do if command -v sha256sum >/dev/null; then sha256sum "$p"; else shasum -a 256 "$p"; fi; done > SHA256SUMS
