# Actual original SwiftUI tests, donor/destination view rendering, and an exact-revision external client.
mkdir -p "$out/swiftui-original"
unset RHOE_D_CAPTURE_CONTEXT
stage swiftui-original env RHOE_D_EVIDENCE_DIRECTORY="$out/swiftui-original" swift test --skip-build --jobs 2 --filter SwiftUISurfaceTests
stage swiftui-original-verify python3 Scripts/SM02.4.3/verify_original_tests.py "$out"

uioracle="$RUNNER_TEMP/sm0243-donor-oracle"
uioraclebuild="$RUNNER_TEMP/sm0243-donor-build"
stage swiftui-oracle-source python3 Scripts/SM02.4.3/build_oracle.py "$workspace" "$uioracle"
if [ -f "$uioracle/oracle-source-ledger.json" ]; then cp "$uioracle/oracle-source-ledger.json" "$out/swiftui-oracle-source-ledger.json"; fi
stage swiftui-oracle-build swift build --package-path "$uioracle" --scratch-path "$uioraclebuild" --jobs 2 --product SwiftUIWitness

uiclient="$RUNNER_TEMP/sm0243-client"
uiclientbuild="$RUNNER_TEMP/sm0243-client-build"
mkdir -p "$uiclient/Sources/SwiftUIWitness"
cat > "$uiclient/Package.swift" <<UICLIENT
// swift-tools-version: 6.4
import PackageDescription
let package = Package(name:"SM0243ExternalClient", platforms:[.macOS("27.0")], dependencies:[
 .package(url:"https://github.com/ThorFuchs/Swift-Math-Engine.git",revision:"$GITHUB_SHA")
], targets:[.executableTarget(name:"SwiftUIWitness",dependencies:[
 .product(name:"SwiftMathSwiftUI",package:"Swift-Math-Engine"),
 .product(name:"SwiftMathNative",package:"Swift-Math-Engine"),
 .product(name:"RhoeMathModel",package:"Swift-Math-Engine")
])], swiftLanguageModes:[.v6])
UICLIENT
stage swiftui-client-constraint python3 "$workspace/Scripts/SM02.4.3-R1/constrain.py" "$uiclient/Package.swift"
cp Docs/SM02.4.3/DonorWitness/main.swift.txt "$uiclient/Sources/SwiftUIWitness/main.swift"
cp "$uiclient/Package.swift" "$out/swiftui-client-Package.swift"
cp "$uiclient/Sources/SwiftUIWitness/main.swift" "$out/swiftui-client-main.swift"
cd "$uiclient" || exit 1
if client_prepare swiftui-client "$uiclientbuild" && \
   client_stage swiftui-client-build swift build --verbose --jobs 2 --scratch-path "$uiclientbuild" --force-resolved-versions && \
   client_guard swiftui-client "$uiclientbuild" after-build && \
   client_stage swiftui-client-graph swift package --scratch-path "$uiclientbuild" --force-resolved-versions show-dependencies --format json && \
   client_guard swiftui-client "$uiclientbuild" after-graph && \
   client_stage swiftui-client-checkout git -C "$uiclientbuild/checkouts/Swift-Math-Engine" rev-parse HEAD; then
 uibinary="$uiclientbuild/$(swift build --scratch-path "$uiclientbuild" --force-resolved-versions --show-bin-path | sed "s|^$uiclientbuild/||")/SwiftUIWitness"
 client_stage swiftui-client-linkage otool -L "$uibinary" || status=1
 cd "$workspace" || exit 1
 if client_stage swiftui-donor "$uioraclebuild/debug/SwiftUIWitness" "$out/swiftui-donor" && \
    client_stage swiftui-client "$uibinary" "$out/swiftui-client" && \
    client_guard swiftui-client "$uiclientbuild" after-execution; then
   cp "$client_root/Package.resolved" "$out/swiftui-client-Package.resolved"
   stage swiftui-reader-build swiftc Scripts/SM02.4.3/ArtifactReader.swift -o "$RUNNER_TEMP/sm0243-artifact-reader"
   stage swiftui-reader-donor "$RUNNER_TEMP/sm0243-artifact-reader" "$out/swiftui-donor"
   stage swiftui-reader-client "$RUNNER_TEMP/sm0243-artifact-reader" "$out/swiftui-client"
   stage swiftui-compare python3 Scripts/SM02.4.3/compare_ui.py "$out/swiftui-donor" "$out/swiftui-client" "$out/swiftui-comparison.json"
   stage swiftui-client-verify python3 Scripts/SM02.4.3/verify_client.py "$out" "$GITHUB_SHA"
   client_guard swiftui-client "$uiclientbuild" final || status=1
 fi
else status=1; fi
cd "$workspace" || exit 1
