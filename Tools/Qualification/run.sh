#!/usr/bin/env bash
# Runs the qualification probes built by build.sh on this system: the MathML
# coverage gate, the native coverage gate with all three backends against the
# golden corpus, and the output and SwiftUI checks.
#
#   bash Tools/Qualification/run.sh macos <archive.tar.gz>
#   bash Tools/Qualification/run.sh ios-simulator <archive.tar.gz>
#
# For ios-simulator it creates and boots a simulator with the oldest installed
# iOS 18 runtime and runs each probe in it with `xcrun simctl spawn`.
set -euo pipefail
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
platform="${1:?platform: macos or ios-simulator}" archive="${2:?archive path}"
cd "$repo"
dir="$(mktemp -d)"
tar -C "$dir" -xzf "$archive"
sw_vers
launch=""
if [ "$platform" = ios-simulator ]; then
  read -r runtime device < <(xcrun simctl list runtimes -j | python3 -c '
import json, sys
runtimes = [r for r in json.load(sys.stdin)["runtimes"]
            if r.get("isAvailable") and r["platform"] == "iOS" and r["version"].startswith("18.")]
if not runtimes:
    sys.exit("no iOS 18 simulator runtime is installed")
r = min(runtimes, key=lambda r: [int(p) for p in r["version"].split(".")])
phones = [d["identifier"] for d in r["supportedDeviceTypes"] if d.get("productFamily") == "iPhone"]
print(r["identifier"], phones[0])')
  echo "runtime $runtime, device $device"
  udid="$(xcrun simctl create qualification "$device" "$runtime")"
  trap 'xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true; xcrun simctl delete "$udid" || true' EXIT
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b
  launch="xcrun simctl spawn $udid"
  $launch sw_vers || true
fi
status=0
echo "::group::Output formats and SwiftUI"
$launch "$dir/RuntimeQualificationProbe" || status=1
echo "::endgroup::"
echo "::group::MathML coverage and golden corpus"
COVERAGE_PROBE="$dir/CoverageProbe" PROBE_LAUNCH="$launch" bash Tools/Coverage/run.sh || status=1
echo "::endgroup::"
echo "::group::Native coverage and golden corpus"
NATIVE_PROBE="$dir/NativeCoverageProbe" PROBE_LAUNCH="$launch" python3 Tools/Coverage/native.py || status=1
echo "::endgroup::"
exit $status
