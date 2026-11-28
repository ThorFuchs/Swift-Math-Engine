#!/usr/bin/env bash
set -uo pipefail
root=${GITHUB_WORKSPACE:?}
out="${RUNNER_TEMP:?}/sm01-evidence"
scratch="${RUNNER_TEMP}/sm01-scratch"
client="${RUNNER_TEMP}/sm01-client"
mkdir -p "$out" "$scratch" "$client"
cd "$root"
failed=0
stage() {
  local name=$1; shift
  printf '%q ' "$@" > "$out/$name.command"; printf '\n' >> "$out/$name.command"
  "$@" > "$out/$name.log" 2>&1
  local rc=$?
  printf '%s\n' "$rc" > "$out/$name.exit"
  if [ "$rc" -ne 0 ]; then failed=1; fi
}
{
  printf 'commit='; git rev-parse HEAD
  printf 'tree='; git rev-parse 'HEAD^{tree}'
  printf 'github_sha=%s\nrunner_os=%s\nrunner_arch=%s\nimage_os=%s\nimage_version=%s\n' "${GITHUB_SHA:-}" "${RUNNER_OS:-}" "${RUNNER_ARCH:-}" "${ImageOS:-}" "${ImageVersion:-}"
  uname -a
  cat /etc/os-release
  swift --version
  git status --porcelain
  sha256sum Package.resolved
} > "$out/environment.log" 2>&1
[ "$(git rev-parse HEAD)" = "${GITHUB_SHA:-}" ] || failed=1
[ -z "$(git status --porcelain)" ] || failed=1
swift --version | grep -F 'Swift version 6.4.2' >/dev/null || failed=1
cp Package.resolved "$out/Package.resolved.before"
stage dump swift package --scratch-path "$scratch" dump-package
stage resolve swift package --scratch-path "$scratch" --force-resolved-versions resolve
stage graph swift package --scratch-path "$scratch" show-dependencies --format json
stage build swift build --scratch-path "$scratch" --force-resolved-versions
stage test swift test --scratch-path "$scratch" --force-resolved-versions
cmp -s Package.resolved "$out/Package.resolved.before" || failed=1
git diff --exit-code > "$out/tracked-diff.log" 2>&1 || failed=1
cat > "$client/Package.swift" <<CLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "IndependentConsumer", platforms: [.macOS("27.0")], dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", revision: "${GITHUB_SHA}")
], targets: [.executableTarget(name: "IndependentConsumer", dependencies: [
    .product(name: "SwiftMathBootstrap", package: "Swift-Math-Engine")
])])
CLIENT
mkdir -p "$client/Sources/IndependentConsumer"
cat > "$client/Sources/IndependentConsumer/main.swift" <<'SWIFT'
import SwiftMathBootstrap
let expected = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
guard try FixtureIntegrity.matches(bytes: [0x61, 0x62, 0x63], expectedSHA256Hex: expected) else { fatalError("match") }
guard try !FixtureIntegrity.matches(bytes: [0x61, 0x62, 0x64], expectedSHA256Hex: expected) else { fatalError("changed") }
do { _ = try FixtureIntegrity.matches(bytes: [], expectedSHA256Hex: "bad"); fatalError("malformed accepted") }
catch FixtureIntegrity.Error.malformedExpectedSHA256Hex { print("SM01_CLIENT match=true changed=false malformed=typed-rejection") }
SWIFT
cp "$client/Package.swift" "$out/client-Package.swift"
cp "$client/Sources/IndependentConsumer/main.swift" "$out/client-main.swift"
cd "$client"
stage client-build swift build --scratch-path "${RUNNER_TEMP}/sm01-client-build"
stage client-run swift run --scratch-path "${RUNNER_TEMP}/sm01-client-build" IndependentConsumer
stage client-graph swift package --scratch-path "${RUNNER_TEMP}/sm01-client-build" show-dependencies --format json
[ -f Package.resolved ] && cp Package.resolved "$out/client-Package.resolved"
cd "$root"
cat > "$out/check-client-pins.swift" <<'SWIFTCHECK'
import Foundation
func pins(_ path: String) throws -> [String: [String: String]] {
    let json = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: path))) as! [String: Any]
    let entries = json["pins"] as! [[String: Any]]
    return Dictionary(uniqueKeysWithValues: entries.map { ($0["identity"] as! String, $0["state"] as! [String: String]) })
}
let base = try pins(CommandLine.arguments[1])
let clientPins = try pins(CommandLine.arguments[2])
for (identity, state) in base {
    guard clientPins[identity] == state else { fatalError("dependency pin mismatch: \(identity)") }
}
guard clientPins["swift-math-engine"]?["revision"] == CommandLine.arguments[3] else { fatalError("candidate revision mismatch") }
print("client revision and transitive pins match")
SWIFTCHECK
stage client-pins swift "$out/check-client-pins.swift" "$out/Package.resolved.before" "$out/client-Package.resolved" "$GITHUB_SHA"
if ! grep -q 'SM01_CLIENT match=true changed=false malformed=typed-rejection' "$out/client-run.log"; then failed=1; fi
if [ "$(grep -c 'SM01_VECTOR id=' "$out/test.log")" -ne 7 ]; then failed=1; fi
printf '%s\n' "$failed" > "$out/overall.exit"
(cd "$out" && sha256sum * > SHA256SUMS)
exit "$failed"
