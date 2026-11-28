#!/usr/bin/env bash
set -uo pipefail
root=${GITHUB_WORKSPACE:?}
out="${RUNNER_TEMP:?}/sm01-q-evidence"
scratch="${RUNNER_TEMP}/sm01-q-build"
client="${RUNNER_TEMP}/sm01-q-client"
clientbuild="${RUNNER_TEMP}/sm01-q-client-build"
mkdir -p "$out" "$scratch" "$client" "$out/symbols"
cd "$root" || exit 1
failed=0
stage() {
  local name=$1; shift
  printf '%q ' "$@" > "$out/$name.command"; printf '\n' >> "$out/$name.command"
  "$@" > "$out/$name.log" 2>&1
  local rc=$?
  printf '%s\n' "$rc" > "$out/$name.exit"
  if [ "$rc" -ne 0 ]; then failed=1; fi
}
if [ "${RUNNER_OS:-}" = Linux ]; then
  platform=linux; provider='Swift Crypto'; target=x86_64-unknown-linux-gnu
  hash() { sha256sum "$@"; }
else
  platform=macos; provider=CryptoKit; target=arm64-apple-macosx27.0
  hash() { shasum -a 256 "$@"; }
fi
{
  printf 'run_id=%s attempt=%s job=%s runner_os=%s runner_arch=%s image_os=%s image_version=%s\n' "${GITHUB_RUN_ID:-}" "${GITHUB_RUN_ATTEMPT:-}" "${GITHUB_JOB:-}" "${RUNNER_OS:-}" "${RUNNER_ARCH:-}" "${ImageOS:-}" "${ImageVersion:-}"
  printf 'commit='; git rev-parse HEAD
  printf 'tree='; git rev-parse 'HEAD^{tree}'
  printf 'github_sha=%s provider=%s\n' "${GITHUB_SHA:-}" "$provider"
  uname -a
  swift --version
  if [ "$platform" = linux ]; then cat /etc/os-release; else
    sw_vers; xcode-select -p; xcodebuild -version; xcrun --sdk macosx --show-sdk-path
    xcrun --sdk macosx --show-sdk-version; xcrun --sdk macosx --show-sdk-build-version
  fi
} > "$out/environment.log" 2>&1
stage source-before git status --porcelain --untracked-files=all
[ ! -s "$out/source-before.log" ] || failed=1
[ "$(git rev-parse HEAD)" = "${GITHUB_SHA:-}" ] || failed=1
if [ "$platform" = linux ]; then swift --version | grep -F 'Swift version 6.4.2' >/dev/null || failed=1
else
  swift --version | grep -E 'Apple Swift version 6\.4([. ]|$)' >/dev/null || failed=1
  [ "$(uname -m)" = arm64 ] || failed=1
  sdk_version=$(xcrun --sdk macosx --show-sdk-version)
  [ "${sdk_version%%.*}" -ge 27 ] || failed=1
fi
cp Package.resolved "$out/Package.resolved.before"
hash Package.resolved > "$out/lock-before.hash"
stage dump swift package --scratch-path "$scratch" dump-package
stage resolve swift package --scratch-path "$scratch" --force-resolved-versions resolve
stage graph swift package --scratch-path "$scratch" show-dependencies --format json
stage build swift build -v --scratch-path "$scratch" --force-resolved-versions
stage discover swift test list --scratch-path "$scratch" --force-resolved-versions
stage test swift test --scratch-path "$scratch" --force-resolved-versions
stage binpath swift build --scratch-path "$scratch" --show-bin-path
binpath=$(tail -n 1 "$out/binpath.log")
if [ "$platform" = macos ]; then
  stage symbols swift symbolgraph-extract -module-name SwiftMathBootstrap -I "$binpath" -I "$binpath/Modules" -target "$target" -sdk "$(xcrun --sdk macosx --show-sdk-path)" -minimum-access-level public -output-dir "$out/symbols" -pretty-print
else
  stage symbols swift symbolgraph-extract -module-name SwiftMathBootstrap -I "$binpath" -I "$binpath/Modules" -target "$target" -minimum-access-level public -output-dir "$out/symbols" -pretty-print
fi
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
cd "$client" || exit 1
stage client-build swift build -v --scratch-path "$clientbuild"
cp Package.resolved "$out/client-Package.resolved" || failed=1
stage client-resolve swift package --scratch-path "$clientbuild" --force-resolved-versions resolve
cmp -s Package.resolved "$out/client-Package.resolved" || failed=1
stage client-run swift run --scratch-path "$clientbuild" --force-resolved-versions IndependentConsumer
stage client-graph swift package --scratch-path "$clientbuild" show-dependencies --format json
stage client-checkout git -C "$clientbuild/checkouts/Swift-Math-Engine" rev-parse HEAD
[ "$(cat "$out/client-checkout.log")" = "$GITHUB_SHA" ] || failed=1
stage client-binpath swift build --scratch-path "$clientbuild" --show-bin-path
clientbin=$(tail -n 1 "$out/client-binpath.log")/IndependentConsumer
if [ "$platform" = macos ]; then stage client-linked otool -L "$clientbin"; else stage client-linked ldd "$clientbin"; fi
stage client-symbols nm -g "$clientbin"
find "$scratch" -type f \( -name '*.o' -o -name '*.a' -o -name '*.swiftmodule' \) | LC_ALL=C sort > "$out/build-objects.list"
find "$clientbuild" -type f \( -name '*.o' -o -name '*.a' -o -name '*.swiftmodule' \) | LC_ALL=C sort > "$out/client-objects.list"
cd "$root" || exit 1
stage source-after git status --porcelain --untracked-files=all
[ ! -s "$out/source-after.log" ] || failed=1
stage tracked-diff git diff --exit-code
[ "$(git rev-parse HEAD)" = "$GITHUB_SHA" ] || failed=1
cp Package.resolved "$out/Package.resolved.after"
hash Package.resolved > "$out/lock-after.hash"
cmp -s "$out/Package.resolved.before" "$out/Package.resolved.after" || failed=1
stage validate swift "$root/Scripts/SM01/validate.swift" "$root" "$out" "$platform" "$GITHUB_SHA"
printf '%s\n' "$failed" > "$out/overall.exit"
(cd "$out" && find . -type f ! -name SHA256SUMS -print | LC_ALL=C sort | while IFS= read -r f; do hash "$f"; done > SHA256SUMS)
exit "$failed"
