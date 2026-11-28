#!/usr/bin/env bash
set -uo pipefail
root=${GITHUB_WORKSPACE:?}; out="${RUNNER_TEMP:?}/sm02-1-evidence"; scratch="${RUNNER_TEMP}/sm02-1-build"; client="${RUNNER_TEMP}/sm02-1-client"; clientbuild="${RUNNER_TEMP}/sm02-1-client-build"
mkdir -p "$out" "$scratch" "$client"; cd "$root" || exit 1
failed=0
stage() { local name=$1; shift; printf '%q ' "$@" > "$out/$name.command"; printf '\n' >> "$out/$name.command"; "$@" > "$out/$name.log" 2>&1; local rc=$?; printf '%s\n' "$rc" > "$out/$name.exit"; [ "$rc" -eq 0 ] || failed=1; }
if [ "$RUNNER_OS" = Linux ]; then platform=linux; hash() { sha256sum "$@"; }; else platform=macos; hash() { shasum -a 256 "$@"; }; fi
{
 printf 'run_id=%s attempt=%s job=%s runner_os=%s runner_arch=%s image_os=%s image_version=%s\n' "${GITHUB_RUN_ID:-}" "${GITHUB_RUN_ATTEMPT:-}" "${GITHUB_JOB:-}" "$RUNNER_OS" "$RUNNER_ARCH" "${ImageOS:-}" "${ImageVersion:-}"
 printf 'commit='; git rev-parse HEAD; printf 'tree='; git rev-parse 'HEAD^{tree}'; printf 'github_sha=%s\n' "$GITHUB_SHA"; uname -a; swift --version
 if [ "$platform" = linux ]; then cat /etc/os-release; else sw_vers; xcode-select -p; xcodebuild -version; xcrun --sdk macosx --show-sdk-version; xcrun --sdk macosx --show-sdk-build-version; fi
} > "$out/environment.log" 2>&1
stage source-before git status --porcelain --untracked-files=all
[ ! -s "$out/source-before.log" ] || failed=1
[ "$(git rev-parse HEAD)" = "$GITHUB_SHA" ] || failed=1
if [ "$platform" = linux ]; then swift --version | grep -F 'Swift version 6.4.2' >/dev/null || failed=1
else swift --version | grep -E 'Apple Swift version 6\.4([. ]|$)' >/dev/null || failed=1; [ "$(uname -m)" = arm64 ] || failed=1; v=$(xcrun --sdk macosx --show-sdk-version); [ "${v%%.*}" -ge 27 ] || failed=1; fi
cp Package.resolved "$out/Package.resolved.before"
stage imported-files bash Scripts/SM02.1/verify_destinations.sh "$root"
stage dump swift package --scratch-path "$scratch" dump-package
stage resolve swift package --scratch-path "$scratch" --force-resolved-versions resolve
stage graph swift package --scratch-path "$scratch" show-dependencies --format json
stage build swift build --jobs 2 --scratch-path "$scratch" --force-resolved-versions
stage discover swift test list --jobs 2 --scratch-path "$scratch" --force-resolved-versions
stage test swift test --jobs 2 --scratch-path "$scratch" --force-resolved-versions
cat > "$client/Package.swift" <<CLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "FoundationConsumer", platforms: [.macOS("27.0")], dependencies: [
 .package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", revision: "${GITHUB_SHA}")
], targets: [.executableTarget(name: "FoundationConsumer", dependencies: [
 .product(name: "RhoeMathModel", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathCatalog", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathNotation", package: "Swift-Math-Engine")
])])
CLIENT
mkdir -p "$client/Sources/FoundationConsumer"
cat > "$client/Sources/FoundationConsumer/main.swift" <<'SWIFT'
import Foundation
import RhoeMathModel
import RhoeMathCatalog
import RhoeMathNotation
let bytes = try RegistrySnapshot.operatorsAndFunctionsManifestData()
let registry = try RegistrySnapshot.operatorsAndFunctions()
guard !bytes.isEmpty, registry.identity.digest.hex == "8c655283b67e9f8e1e52e939b0815f22e23cf5a6f8ac6cdc2ce098db6598fd59" else { fatalError("bundle") }
let source = try SourceDocument(key: .init(documentID: "external", revision: 1), utf8: Data([0xc3,0xa9]), profile: .katex019)
let span = try source.span(0..<2)
guard try source.slice(span).utf8.elementsEqual([0xc3,0xa9]) else { fatalError("source") }
let request = try CompileRequest(sources: .init(primary: source), registry: registry.identity, mode: .inline)
var builder = NotationBuilder(request: request)
let atom = try builder.append(.atom(text: "é", role: .identifier, atomClass: .ordinary, variant: .italic), origin: .init(spans: [span]))
let document = try builder.finalize(root: atom, compilerRevision: "SM02.1.external")
guard document.draft.sources.primary.key == source.key else { fatalError("notation") }
let binding = try AdmittedNativeBinding(.e18Compatibility)
var bad = try binding.admissionCardData(); bad.append(0)
do { _ = try binding.validateAdmissionCard(bad); fatalError("altered accepted") } catch {}
print("SM02_CLIENT bundle=verified notation=validated source=verified altered=rejected")
SWIFT
cp "$client/Package.swift" "$out/client-Package.swift"; cp "$client/Sources/FoundationConsumer/main.swift" "$out/client-main.swift"
cd "$client" || exit 1
stage client-build swift build --jobs 2 --scratch-path "$clientbuild"
cp Package.resolved "$out/client-Package.resolved" || failed=1
stage client-resolve swift package --scratch-path "$clientbuild" --force-resolved-versions resolve
cmp -s Package.resolved "$out/client-Package.resolved" || failed=1
stage client-run swift run --jobs 2 --scratch-path "$clientbuild" --force-resolved-versions FoundationConsumer
stage client-graph swift package --scratch-path "$clientbuild" show-dependencies --format json
stage client-checkout git -C "$clientbuild/checkouts/Swift-Math-Engine" rev-parse HEAD
[ "$(cat "$out/client-checkout.log")" = "$GITHUB_SHA" ] || failed=1
cd "$root" || exit 1
stage source-after git status --porcelain --untracked-files=all
[ ! -s "$out/source-after.log" ] || failed=1
stage tracked-diff git diff --exit-code
cp Package.resolved "$out/Package.resolved.after"
cmp -s "$out/Package.resolved.before" "$out/Package.resolved.after" || failed=1
[ "$(git rev-parse HEAD)" = "$GITHUB_SHA" ] || failed=1
stage validate swift Scripts/SM02.1/validate.swift "$root" "$out" "$platform" "$GITHUB_SHA"
printf '%s\n' "$failed" > "$out/overall.exit"
(cd "$out" && find . -type f ! -name SHA256SUMS -print | LC_ALL=C sort | while IFS= read -r f; do hash "$f"; done > SHA256SUMS)
exit "$failed"
