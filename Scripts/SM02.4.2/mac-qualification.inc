# Run only after the existing macOS qualification has built Debug and Release tests.
# The original runner expects Xcode's Products layout; point that layout at the
# real SwiftPM-produced test bundles without altering either runner or bundle.
render_scratch="$RUNNER_TEMP/sm0242-worker-products"
mkdir -p "$render_scratch/out/Products" "$out/shared-workers" "$out/headless96"
render_debug=$(swift build --configuration debug --show-bin-path)
render_release=$(swift build --configuration release --show-bin-path)
ln -s "$render_debug" "$render_scratch/out/Products/Debug" || status=1
ln -s "$render_release" "$render_scratch/out/Products/Release" || status=1
stage shared-worker-debug python3 Tools/RC1/run_rm012_worker_matrix.py --scratch-path "$render_scratch" --output "$out/shared-workers/debug" --configuration debug
stage shared-worker-release python3 Tools/RC1/run_rm012_worker_matrix.py --scratch-path "$render_scratch" --output "$out/shared-workers/release" --configuration release
stage headless-96 env RHOE_HEADLESS_CORPUS_DIR="$out/headless96" swift test --skip-build --jobs 2 --filter testPreviouslyBlockedCorpusViaPublicStructuralPath
stage shared-v4 env RHOE_V4_CORPUS_DIR="$out/shared-v4" RHOE_V4_CORPUS_REFERENCE="$workspace/Specs/RC1/S2/SHARED_V4_REFERENCE_CORPUS.json" RHOE_V4_CORPUS_SOURCE="$GITHUB_SHA" swift test --skip-build --jobs 2 --filter testCurrentSharedV4Corpus
render_oracle="$RUNNER_TEMP/sm0242-donor-oracle"
render_build="$RUNNER_TEMP/sm0242-donor-build"
stage render-oracle-source python3 Scripts/SM02.4.2/build_oracle.py "$workspace" "$render_oracle"
if [ -f "$render_oracle/oracle-source-ledger.json" ]; then cp "$render_oracle/oracle-source-ledger.json" "$out/render-oracle-source-ledger.json"; fi
stage render-oracle-build swift build --package-path "$render_oracle" --scratch-path "$render_build" --jobs 2
render_client="$RUNNER_TEMP/sm0242-native-client"
render_client_build="$RUNNER_TEMP/sm0242-native-build"
mkdir -p "$render_client/Sources/RenderWitness"
cat > "$render_client/Package.swift" <<NATIVECLIENT42
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"SM0242NativeClient", platforms:[.macOS("27.0")],dependencies:[.package(url:"https://github.com/ThorFuchs/Swift-Math-Engine.git",revision:"$GITHUB_SHA")],targets:[
 .executableTarget(name:"RenderWitness",dependencies:[
  .product(name:"SwiftMathNative",package:"Swift-Math-Engine"), .product(name:"RhoeMathModel",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathQuartz",package:"Swift-Math-Engine"), .product(name:"RhoeMathCatalog",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathAppleFonts",package:"Swift-Math-Engine"), .product(name:"RhoeMathOpenTypeResources",package:"Swift-Math-Engine"),
  .product(name:"RhoeMathNativeContracts",package:"Swift-Math-Engine")
 ])
],swiftLanguageModes:[.v6])
NATIVECLIENT42
stage render-client-constraint python3 "$workspace/Scripts/SM02.4.3-R1/constrain.py" "$render_client/Package.swift"
cp Docs/SM02.4.2/DonorWitness/main.swift.txt "$render_client/Sources/RenderWitness/main.swift"
cp "$render_client/Package.swift" "$out/render-client-Package.swift"
cp "$render_client/Sources/RenderWitness/main.swift" "$out/render-client-main.swift"
cd "$render_client" || exit 1
if client_prepare render-client "$render_client_build" && \
   client_stage render-client-build swift build --verbose --jobs 2 --scratch-path "$render_client_build" --force-resolved-versions && \
   client_guard render-client "$render_client_build" after-build && \
   client_stage render-client-graph swift package --scratch-path "$render_client_build" --force-resolved-versions show-dependencies --format json && \
   client_guard render-client "$render_client_build" after-graph && \
   client_stage render-client-checkout git -C "$render_client_build/checkouts/Swift-Math-Engine" rev-parse HEAD; then
 render_binary="$render_client_build/$(swift build --scratch-path "$render_client_build" --force-resolved-versions --show-bin-path | sed "s|^$render_client_build/||")/RenderWitness"
 client_stage render-client-linkage otool -L "$render_binary" || status=1
 cd "$workspace" || exit 1
 if client_stage render-donor "$render_build/debug/RenderWitness" "$out/render-donor" && \
    client_stage render-destination "$render_binary" "$out/render-destination" && \
    client_guard render-client "$render_client_build" after-execution; then
   cp "$client_root/Package.resolved" "$out/render-client-Package.resolved"
   stage render-reader-build swiftc Scripts/SM02.4.2/ArtifactReader.swift -o "$RUNNER_TEMP/sm0242-artifact-reader"
   stage render-reader-donor "$RUNNER_TEMP/sm0242-artifact-reader" "$out/render-donor"
   stage render-reader-destination "$RUNNER_TEMP/sm0242-artifact-reader" "$out/render-destination"
   stage render-comparison python3 Scripts/SM02.4.2/compare_render.py "$out/render-donor" "$out/render-destination" "$out/render-comparison.json"
   stage render-client-verify python3 Scripts/SM02.4.2/verify_client.py "$out" "$GITHUB_SHA"
   client_guard render-client "$render_client_build" final || status=1
 fi
else status=1; fi
cd "$workspace" || exit 1
stage shared-evidence-verify python3 Scripts/SM02.4.2/verify_shared.py "$out" "$GITHUB_SHA" "$(git rev-parse HEAD^{tree})"

source Scripts/SM02.4.2/audit-qualification.inc
