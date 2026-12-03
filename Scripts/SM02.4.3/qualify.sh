#!/usr/bin/env bash
set -uo pipefail
workspace="${GITHUB_WORKSPACE:?}"
out="${RUNNER_TEMP:?}/sm02-4-3-evidence"
root="${RUNNER_TEMP:?}/sm02-4-2-input-root"
mkdir -p "$out"
status=0
stage() {
  local name="$1"; shift
  printf '%q ' "$@" > "$out/$name.command"; printf '\n' >> "$out/$name.command"
  "$@" > "$out/$name.log" 2>&1
  local result=$?
  printf '%s\n' "$result" > "$out/$name.exit"
  printf 'SM02_STAGE %s exit=%s\n' "$name" "$result"
  if [ "$result" -ne 0 ]; then status=1; fi
}
source Scripts/SM02.4.3-R1/client-admission.inc
{
 printf 'commit=%s\ntree=%s\ngithub_sha=%s\n' "$(git rev-parse HEAD)" "$(git rev-parse HEAD^{tree})" "${GITHUB_SHA:-unknown}"
 printf 'run_id=%s\nrun_attempt=%s\nrunner_os=%s\nrunner_arch=%s\nimage_os=%s\nimage_version=%s\n' "${GITHUB_RUN_ID:-unknown}" "${GITHUB_RUN_ATTEMPT:-unknown}" "${RUNNER_OS:-unknown}" "${RUNNER_ARCH:-unknown}" "${ImageOS:-unknown}" "${ImageVersion:-unknown}"
 uname -srm
 swift --version
 python3 --version
 if command -v xcodebuild >/dev/null 2>&1; then sw_vers; xcodebuild -version; xcrun --show-sdk-version; fi
} > "$out/environment.log" 2>&1
cp Package.resolved "$out/Package.resolved.before"
stage source-before git status --porcelain --untracked-files=all
stage pin-tests python3 -B Scripts/SM02.4.3-R1/test_pins.py
stage entrypoints python3 -B Scripts/SM02.4.3-R1/check_entrypoints.py
stage manifest-tests python3 -B Scripts/SM02.4.3-R1/test_manifests.py
stage imports python3 Scripts/SM02.2/verify_imports.py
stage transformations python3 Scripts/SM02.2/verify_transformations.py
stage font-imports python3 Scripts/SM02.3.1/transform.py
stage font-tests python3 Scripts/SM02.4.1/verify_prior_tests.py
stage layout-imports python3 Scripts/SM02.3.2/verify_imports.py --tracked
stage native-imports python3 Scripts/SM02.4.1/verify_imports.py
stage render-imports python3 Scripts/SM02.4.2/verify_imports.py --tracked
stage swiftui-imports python3 Scripts/SM02.4.3/verify_imports.py --tracked
stage xml-diagnostic swift Scripts/SM02.2/xml-diagnostic.swift
stage restore python3 Scripts/SM02.2/restore.py --root "$root" --evidence "$out/restore-details"
if [ "$(cat "$out/restore.exit")" = 0 ]; then
 stage graph swift package show-dependencies --format json
 stage dump swift package dump-package
 stage target-closure python3 Scripts/SM02.2/validate_graph.py "$out/dump.log"
 stage font-targets python3 Scripts/SM02.3.1/validate_targets.py "$out/dump.log"
 stage layout-targets python3 Scripts/SM02.3.2/verify_targets.py "$out/dump.log"
 if [ "$RUNNER_OS" = macOS ]; then target_platform=macos; else target_platform=linux; fi
 stage native-targets python3 Scripts/SM02.4.1/verify_targets.py "$out/dump.log" "$target_platform"
 stage render-targets python3 Scripts/SM02.4.2/verify_targets.py "$out/dump.log" "$target_platform"
 stage swiftui-targets python3 Scripts/SM02.4.3/verify_targets.py "$out/dump.log" "$target_platform"
 stage build swift build --jobs 2
 stage discover swift test --jobs 2 list
 mkdir -p "$out/w25-output" "$out/m12-output" "$out/m13-output" "$out/m25-output" "$out/m26-output" "$out/lexer-audit" "$out/macro-audit" "$out/macro-public" "$out/macro-presentation"
 export RHOE_ZERO_LEXER_DIR="$out/lexer-audit"
 export RHOE_S2_MACRO_AUDIT_DIR="$out/macro-audit"
 export RHOE_S2_MACRO_PUBLIC_MATRIX_DIR="$out/macro-public"
 export RHOE_S2_MACRO_ARTIFACT_DIR="$out/macro-presentation"
 ln -s "$root/Evidence" Evidence || status=1
 mkdir -p Research/MathML/M02/Evidence
 ln -s "$root/Research/MathML/M02/Evidence/E13-joined-primary-frameworks" Research/MathML/M02/Evidence/E13-joined-primary-frameworks || status=1
 mkdir -p "$out/m02-output" "$out/m03-output" "$out/m05-output" "$out/m07-output"
 for lane in M02 M03 M05 M07; do
   mkdir -p "Research/MathML/$lane/Evidence"
   lower=$(printf '%s' "$lane" | tr '[:upper:]' '[:lower:]')
   ln -s "$out/$lower-output" "Research/MathML/$lane/Evidence/output" || status=1
 done
 export RHOE_M02_EVIDENCE_DIR="$PWD/Research/MathML/M02/Evidence/output"
 export RHOE_M03_EVIDENCE_DIR="$PWD/Research/MathML/M03/Evidence/output"
 export RHOE_M05_EVIDENCE_DIR="$PWD/Research/MathML/M05/Evidence/output"
 export RHOE_M07_EVIDENCE_DIR="$PWD/Research/MathML/M07/Evidence/output"
 mkdir -p Research/MathML/M12/Evidence
 ln -s "$root/Research/MathML/M12/Evidence/Local" Research/MathML/M12/Evidence/Local || status=1
 export RHOE_M12_EVIDENCE_ROOT="$out/m12-output"
 export RHOE_M13_EVIDENCE_ROOT="$out/m13-output"
 export RHOE_M25_EVIDENCE_ROOT="$out/m25-output"
 export RHOE_M26_EVIDENCE_ROOT="$out/m26-output"
 export RHOE_B25_SEEDS="$PWD/Launch/W25/proposals/STRUCTURAL_SEEDS.json"
 export RHOE_B25_EVIDENCE_ROOT="$out/w25-output"
 export SM023_FIXTURE_ROOT="$root"
 export SM0232_DISPLAY_OUTPUT="$out/display-witness"
 if [ "$RUNNER_OS" = macOS ]; then
   stage test bash Scripts/SM02.4.2/run_partitioned_tests.sh "$out"
 else
   stage test swift test --jobs 2 --xunit-output "$out/test-results.xml" --skip testIndependentTeXMathitRawVersusEffectiveAndExactGroupScriptRootBoundaries
 fi
 stage stream-controls python3 Scripts/SM02.3.0/verify_stream.py "$out"
 stage font-observation python3 Scripts/SM02.3.1/verify_observation.py "$out"
 if [ "$RUNNER_OS" = macOS ]; then platform=macos; else platform=linux; fi
 stage membership python3 Scripts/SM02.4.3/membership.py "$out" "$platform"
 if [ "$RUNNER_OS" = macOS ]; then stage partition-controls python3 Scripts/SM02.4.2/verify_partition.py "$out"; fi
 stage native-tests python3 Scripts/SM02.4.1/verify_native_tests.py "$out" "$platform"
 stage reader-coverage python3 Scripts/SM02.3.2/verify_coverage.py "$out" "$platform"
 mutation="${RUNNER_TEMP}/sm02-3-2-mutation-root"
 if mkdir -p "$mutation/Evidence/Archive" "$mutation/Evidence/Admission/E18/K201" && \
    cp "$root/Evidence/Archive/INDEX.json" "$mutation/Evidence/Archive/INDEX.json" && \
    cp "$root/Evidence/Admission/E18/K201/sources.jsonl" "$mutation/Evidence/Admission/E18/K201/sources.jsonl" && \
    rm Evidence && ln -s "$mutation/Evidence" Evidence; then
   stage caller-mutation bash Scripts/SM02.3.2/run_caller_mutation.sh "$out" "$mutation" "$platform"
   if cp "$root/Evidence/Admission/E18/K201/sources.jsonl" "$mutation/Evidence/Admission/E18/K201/sources.jsonl"; then
     stage caller-mutation-during bash Scripts/SM02.3.2/run_caller_mutation.sh "$out" "$mutation" "$platform" "" during
   else
     status=1
     stage caller-mutation-during false
   fi
   rm Evidence || status=1
   ln -s "$root/Evidence" Evidence || status=1
 else
   status=1
   stage caller-mutation false
   stage caller-mutation-during false
 fi
 stage caller-source-after python3 Scripts/SM02.3.2/verify_pristine_k201.py "$root/Evidence/Admission/E18/K201/sources.jsonl"
 rm Evidence
 rm Research/MathML/M02/Evidence/E13-joined-primary-frameworks
 for lane in M02 M03 M05 M07; do rm "Research/MathML/$lane/Evidence/output"; rmdir "Research/MathML/$lane/Evidence"; done
 rmdir Research/MathML/M03 Research/MathML/M05 Research/MathML/M07
 rm Research/MathML/M12/Evidence/Local
 rmdir Research/MathML/M12/Evidence
 if [ "$RUNNER_OS" = macOS ]; then
   stage native-oracle-source python3 Scripts/SM02.4.1/build_oracle.py "$workspace" "$RUNNER_TEMP/sm0241-donor-oracle"
   oracle="$RUNNER_TEMP/sm0241-donor-oracle"
   oraclebuild="$RUNNER_TEMP/sm0241-donor-build"
   stage native-oracle-build swift build --package-path "$oracle" --scratch-path "$oraclebuild" --jobs 2
   if [ -f "$oracle/oracle-source-ledger.json" ]; then cp "$oracle/oracle-source-ledger.json" "$out/native-oracle-source-ledger.json"; fi
   nativeclient="$RUNNER_TEMP/sm0241-native-client"
   nativebuild="$RUNNER_TEMP/sm0241-native-build"
   mkdir -p "$nativeclient/Sources/LiveWitness"
   cat > "$nativeclient/Package.swift" <<NATIVECLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"SM0241NativeClient", platforms:[.macOS("27.0")],dependencies:[.package(url:"https://github.com/ThorFuchs/Swift-Math-Engine.git",revision:"$GITHUB_SHA")],targets:[
 .executableTarget(name:"LiveWitness",dependencies:[
  .product(name:"RhoeMath",package:"Swift-Math-Engine"), .product(name:"RhoeMathModel",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathCatalog",package:"Swift-Math-Engine"), .product(name:"RhoeMathTeX",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathNotation",package:"Swift-Math-Engine"), .product(name:"RhoeMathFontData",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathAppleFonts",package:"Swift-Math-Engine"), .product(name:"RhoeMathNativeContracts",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathOpenTypeResources",package:"Swift-Math-Engine"), .product(name:"RhoeMathLayout",package:"Swift-Math-Engine")
 ])
],swiftLanguageModes:[.v6])
NATIVECLIENT
 stage native-client-constraint python3 "$workspace/Scripts/SM02.4.3-R1/constrain.py" "$nativeclient/Package.swift"
   cp Docs/SM02.4.1/DonorWitness/main.swift.txt "$nativeclient/Sources/LiveWitness/main.swift"
   cp "$nativeclient/Package.swift" "$out/native-client-Package.swift"
   cd "$nativeclient" || exit 1
   if client_prepare native-client "$nativebuild" && \
      client_stage native-client-build swift build --verbose --jobs 2 --scratch-path "$nativebuild" --force-resolved-versions && \
      client_guard native-client "$nativebuild" after-build && \
      client_stage native-client-graph swift package --scratch-path "$nativebuild" --force-resolved-versions show-dependencies --format json && \
      client_guard native-client "$nativebuild" after-graph && \
      client_stage native-client-checkout git -C "$nativebuild/checkouts/Swift-Math-Engine" rev-parse HEAD; then
     nativebinary="$nativebuild/$(swift build --scratch-path "$nativebuild" --force-resolved-versions --show-bin-path | sed "s|^$nativebuild/||")/LiveWitness"
     client_stage native-client-linkage otool -L "$nativebinary" || status=1
     cd "$workspace" || exit 1
     if client_stage native-donor-live "$oraclebuild/debug/LiveWitness" && \
        client_stage native-destination-live "$nativebinary" && \
        client_guard native-client "$nativebuild" after-execution; then
       cp "$client_root/Package.resolved" "$out/native-client-Package.resolved"
       stage native-live-compare python3 Scripts/SM02.4.1/compare_live.py "$out/native-donor-live.log" "$out/native-destination-live.log" "$out/native-live-comparison.json"
       stage native-client-verify python3 Scripts/SM02.4.1/verify_native_client.py "$out" "$GITHUB_SHA"
       client_guard native-client "$nativebuild" final || status=1
     fi
   else status=1; fi
   cd "$workspace" || exit 1
   stage donor-comparison bash Scripts/SM02.2/run_oracle.sh "$out"
   stage worker-debug python3 Scripts/SM02.2/worker_matrix.py --configuration debug --output "$out/workers/debug"
   stage worker-release-build swift build --configuration release --build-tests --jobs 2 -Xswiftc -enable-testing
   if [ "$(cat "$out/worker-release-build.exit")" = 0 ]; then
     stage worker-release python3 Scripts/SM02.2/worker_matrix.py --configuration release --output "$out/workers/release"
     stage worker-compare python3 Scripts/SM02.2/compare_workers.py "$out/workers"
     source Scripts/SM02.4.3-R1/mac-render-qualification.inc
   fi
 fi
 client="${RUNNER_TEMP}/sm02-2-client"
 clientbuild="${RUNNER_TEMP}/sm02-2-client-build"
 mkdir -p "$client/Sources/StructuralConsumer"
 cat > "$client/Package.swift" <<CLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "StructuralConsumer", platforms: [.macOS("27.0")], dependencies: [
 .package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", revision: "${GITHUB_SHA}")
], targets: [.executableTarget(name: "StructuralConsumer", dependencies: [
 .product(name: "SwiftMathStructural", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathModel", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathCatalog", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathMathML", package: "Swift-Math-Engine")
])])
CLIENT
 stage client-constraint python3 "$workspace/Scripts/SM02.4.3-R1/constrain.py" "$client/Package.swift"
 cp "$workspace/Scripts/SM02.2/StructuralClient/main.swift" "$client/Sources/StructuralConsumer/main.swift"
 cp "$client/Package.swift" "$out/client-Package.swift"
 cp "$client/Sources/StructuralConsumer/main.swift" "$out/client-main.swift"
 cd "$client" || exit 1
 if client_prepare client "$clientbuild" && \
    client_stage client-build swift build --verbose --jobs 2 --scratch-path "$clientbuild" --force-resolved-versions && \
    client_guard client "$clientbuild" after-build && \
    client_stage client-graph swift package --scratch-path "$clientbuild" --force-resolved-versions show-dependencies --format json && \
    client_guard client "$clientbuild" after-graph && \
    client_stage client-checkout git -C "$clientbuild/checkouts/Swift-Math-Engine" rev-parse HEAD && \
    client_stage client-run swift run --jobs 2 --scratch-path "$clientbuild" --force-resolved-versions StructuralConsumer && \
    client_guard client "$clientbuild" after-execution; then
   cp "$client_root/Package.resolved" "$out/client-Package.resolved"
   binary="$clientbuild/$(swift build --scratch-path "$clientbuild" --force-resolved-versions --show-bin-path | sed "s|^$clientbuild/||")/StructuralConsumer"
   if [ "$RUNNER_OS" = macOS ]; then stage client-linkage otool -L "$binary"; else stage client-linkage ldd "$binary"; fi
   cd "$workspace" || exit 1
   stage client-verify python3 Scripts/SM02.2/verify_client.py "$out" "$GITHUB_SHA"
   client_guard client "$clientbuild" final || status=1
 else status=1; fi
 cd "$workspace" || exit 1
 fontclient="${RUNNER_TEMP}/sm0231-font-client"
 fontbuild="${RUNNER_TEMP}/sm0231-font-build"
 mkdir -p "$fontclient/Sources/FontConsumer"
 cat > "$fontclient/Package.swift" <<FONTCLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "FontConsumer", platforms: [.macOS("27.0")], dependencies: [
 .package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", revision: "${GITHUB_SHA}")
], targets: [.executableTarget(name: "FontConsumer", dependencies: [
 .product(name: "RhoeMathModel", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathFontData", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathKaTeXResources", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathOpenTypeResources", package: "Swift-Math-Engine")
])])
FONTCLIENT
 stage font-client-constraint python3 "$workspace/Scripts/SM02.4.3-R1/constrain.py" "$fontclient/Package.swift"
 cp "$workspace/Scripts/SM02.3.1/FontConsumer/main.swift" "$fontclient/Sources/FontConsumer/main.swift"
 cp "$fontclient/Package.swift" "$out/font-client-Package.swift"
 cp "$fontclient/Sources/FontConsumer/main.swift" "$out/font-client-main.swift"
 cd "$fontclient" || exit 1
 if client_prepare font-client "$fontbuild" && \
    client_stage font-client-build swift build --verbose --jobs 2 --scratch-path "$fontbuild" --force-resolved-versions && \
    client_guard font-client "$fontbuild" after-build && \
    client_stage font-client-graph swift package --scratch-path "$fontbuild" --force-resolved-versions show-dependencies --format json && \
    client_guard font-client "$fontbuild" after-graph && \
    client_stage font-client-checkout git -C "$fontbuild/checkouts/Swift-Math-Engine" rev-parse HEAD; then
   fontsource="$fontbuild/checkouts/Swift-Math-Engine/Sources/RhoeMathKaTeXResources/Resources/Fonts/KaTeX_Main-Regular.ttf"
   if client_stage font-client-source python3 "$workspace/Scripts/SM02.3.1/verify_katex_file.py" "$fontsource" && \
      client_stage font-client-run env SM0231_KATEX_SOURCE="$fontsource" swift run --jobs 2 --scratch-path "$fontbuild" --force-resolved-versions FontConsumer && \
      client_guard font-client "$fontbuild" after-execution; then
     cp "$client_root/Package.resolved" "$out/font-client-Package.resolved"
     fontbinary="$fontbuild/$(swift build --scratch-path "$fontbuild" --force-resolved-versions --show-bin-path | sed "s|^$fontbuild/||")/FontConsumer"
     if [ "$RUNNER_OS" = macOS ]; then stage font-client-linkage otool -L "$fontbinary"; else stage font-client-linkage ldd "$fontbinary"; fi
     cd "$workspace" || exit 1
     stage font-client-verify python3 Scripts/SM02.3.1/verify_font_client.py "$out" "$GITHUB_SHA"
     client_guard font-client "$fontbuild" final || status=1
   fi
 else status=1; fi
 cd "$workspace" || exit 1
 fixtureclient="${RUNNER_TEMP}/sm0232-fixture-client"
 fixturebuild="${RUNNER_TEMP}/sm0232-fixture-build"
 mkdir -p "$fixtureclient/Sources/FixtureConsumer"
 cat > "$fixtureclient/Package.swift" <<FIXTURECLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "FixtureConsumer", platforms: [.macOS("27.0")], dependencies: [
 .package(url: "https://github.com/ThorFuchs/Swift-Math-Engine.git", revision: "${GITHUB_SHA}")
], targets: [.executableTarget(name: "FixtureConsumer", dependencies: [
 .product(name: "RhoeMathFixtureKit", package: "Swift-Math-Engine"),
 .product(name: "RhoeMathLayout", package: "Swift-Math-Engine")
])])
FIXTURECLIENT
 stage fixture-client-constraint python3 "$workspace/Scripts/SM02.4.3-R1/constrain.py" "$fixtureclient/Package.swift"
 cp "$workspace/Scripts/SM02.3.2/FixtureConsumer/main.swift" "$fixtureclient/Sources/FixtureConsumer/main.swift"
 cp "$fixtureclient/Package.swift" "$out/fixture-client-Package.swift"
 cp "$fixtureclient/Sources/FixtureConsumer/main.swift" "$out/fixture-client-main.swift"
 cd "$fixtureclient" || exit 1
 if client_prepare fixture-client "$fixturebuild" && \
    client_stage fixture-client-build swift build --verbose --jobs 2 --scratch-path "$fixturebuild" --force-resolved-versions && \
    client_guard fixture-client "$fixturebuild" after-build && \
    client_stage fixture-client-graph swift package --scratch-path "$fixturebuild" --force-resolved-versions show-dependencies --format json && \
    client_guard fixture-client "$fixturebuild" after-graph && \
    client_stage fixture-client-checkout git -C "$fixturebuild/checkouts/Swift-Math-Engine" rev-parse HEAD && \
    client_stage fixture-client-run swift run --jobs 2 --scratch-path "$fixturebuild" --force-resolved-versions FixtureConsumer && \
    client_guard fixture-client "$fixturebuild" after-execution; then
   cp "$client_root/Package.resolved" "$out/fixture-client-Package.resolved"
   fixturebinary="$fixturebuild/$(swift build --scratch-path "$fixturebuild" --force-resolved-versions --show-bin-path | sed "s|^$fixturebuild/||")/FixtureConsumer"
   if [ "$RUNNER_OS" = macOS ]; then stage fixture-client-linkage otool -L "$fixturebinary"; else stage fixture-client-linkage ldd "$fixturebinary"; fi
   cd "$workspace" || exit 1
   stage fixture-client-verify python3 Scripts/SM02.3.2/verify_fixture_client.py "$out" "$GITHUB_SHA"
   client_guard fixture-client "$fixturebuild" final || status=1
 else status=1; fi
 cd "$workspace" || exit 1
 if [ "$RUNNER_OS" = macOS ]; then source Scripts/SM02.4.3/mac-qualification.inc; fi
fi
cp Package.resolved "$out/Package.resolved.after"
stage source-after git status --porcelain --untracked-files=all
if ! cmp -s "$out/Package.resolved.before" "$out/Package.resolved.after"; then status=1; fi
if [ -s "$out/source-before.log" ] || [ -s "$out/source-after.log" ]; then status=1; fi
printf '%s\n' "$status" > "$out/overall.exit"
python3 - "$out" <<'PYHASH'
import hashlib, pathlib, sys
root = pathlib.Path(sys.argv[1])
with (root / 'SHA256SUMS').open('w') as index:
    for path in sorted(root.rglob('*')):
        if path.is_file() and path.name != 'SHA256SUMS':
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            index.write(digest + '  ' + str(path.relative_to(root)) + '\n')
PYHASH
exit "$status"
