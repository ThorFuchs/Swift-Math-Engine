#!/usr/bin/env bash
set -uo pipefail
out="${RUNNER_TEMP:?}/sm02-2-evidence"
root="${RUNNER_TEMP:?}/sm02-2-input-root"
mkdir -p "$out"
status=0
stage() {
  local name="$1"; shift
  printf '%q ' "$@" > "$out/$name.command"; printf '\n' >> "$out/$name.command"
  "$@" > "$out/$name.log" 2>&1
  local result=$?
  printf '%s\n' "$result" > "$out/$name.exit"
  if [ "$result" -ne 0 ]; then status=1; fi
}
{
 printf 'commit=%s\ntree=%s\ngithub_sha=%s\n' "$(git rev-parse HEAD)" "$(git rev-parse HEAD^{tree})" "${GITHUB_SHA:-unknown}"
 printf 'runner_os=%s\nimage_os=%s\nimage_version=%s\n' "${RUNNER_OS:-unknown}" "${ImageOS:-unknown}" "${ImageVersion:-unknown}"
 uname -a
 swift --version
 if command -v xcodebuild >/dev/null 2>&1; then xcodebuild -version; xcrun --show-sdk-version; fi
} > "$out/environment.log" 2>&1
cp Package.resolved "$out/Package.resolved.before"
stage source-before git status --porcelain --untracked-files=all
stage imports python3 Scripts/SM02.2/verify_imports.py
stage restore python3 Scripts/SM02.2/restore.py --root "$root" --evidence "$out/restore-details"
if [ "$(cat "$out/restore.exit")" = 0 ]; then
 stage graph swift package show-dependencies --format json
 stage build swift build --jobs 2
 stage discover swift test --jobs 2 list
 mkdir -p "$out/w25-output"
 export RHOE_B25_SEEDS="$PWD/Launch/W25/proposals/STRUCTURAL_SEEDS.json"
 export RHOE_B25_EVIDENCE_ROOT="$out/w25-output"
 stage test swift test --jobs 2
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
