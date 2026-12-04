#!/usr/bin/env bash
set -uo pipefail
workspace="${GITHUB_WORKSPACE:?}"
out="${RUNNER_TEMP:?}/sm0243-preflight"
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
  git rev-parse HEAD HEAD^{tree}; swift --version; sw_vers; xcodebuild -version; xcrun --show-sdk-version
  printf 'run=%s attempt=%s image=%s\n' "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT" "${ImageVersion:-unknown}"
} > "$out/environment.log" 2>&1
cp Package.resolved "$out/Package.resolved.before"
stage source-before git status --porcelain --untracked-files=all
stage entrypoints python3 -B Scripts/SM02.4.3-R1/check_entrypoints.py
stage imports python3 Scripts/SM02.4.3/verify_imports.py --tracked
stage dump swift package dump-package
stage targets python3 Scripts/SM02.4.3/verify_targets.py "$out/dump.log" macos
stage build-tests swift test --jobs 2 --list-tests
if [ "$status" -eq 0 ]; then
  source Scripts/SM02.4.3/mac-qualification.inc
fi
cp Package.resolved "$out/Package.resolved.after"
stage lockfile cmp "$out/Package.resolved.before" "$out/Package.resolved.after"
stage source-after git status --porcelain --untracked-files=all
if [ -s "$out/source-before.log" ] || [ -s "$out/source-after.log" ]; then status=1; fi
exit "$status"
