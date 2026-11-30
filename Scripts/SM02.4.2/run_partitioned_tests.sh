#!/usr/bin/env bash
# Keep the original cancellation test intact but execute it once on its own;
# its 15-second test-only semaphore can otherwise time out before cancellation.
set -uo pipefail
out="${1:?}"
private_test=testIndependentTeXMathitRawVersusEffectiveAndExactGroupScriptRootBoundaries
cancel_test=headlessCancellationAfterWorkClosesAndDoesNotPublish
printf '%q ' swift test --jobs 2 --xunit-output "$out/test-main.xml" --skip "$private_test" --skip "$cancel_test" > "$out/test-main.command";printf '\n' >> "$out/test-main.command"
swift test --jobs 2 --xunit-output "$out/test-main.xml" --skip "$private_test" --skip "$cancel_test" > "$out/test-main.log" 2>&1
main_result=$?
printf '%s\n' "$main_result" > "$out/test-main.exit"
printf '%q ' swift test --skip-build --jobs 2 --xunit-output "$out/test-cancellation.xml" --filter "$cancel_test" > "$out/test-cancellation.command";printf '\n' >> "$out/test-cancellation.command"
swift test --skip-build --jobs 2 --xunit-output "$out/test-cancellation.xml" --filter "$cancel_test" > "$out/test-cancellation.log" 2>&1
cancel_result=$?
printf '%s\n' "$cancel_result" > "$out/test-cancellation.exit"
python3 Scripts/SM02.4.2/merge_test_evidence.py "$out" > "$out/test-merge.log" 2>&1
merge_result=$?
printf '%s\n' "$merge_result" > "$out/test-merge.exit"
printf 'SM0242_PARTITION main-start\n';cat "$out/test-main.log"
printf '\nSM0242_PARTITION cancellation-start\n';cat "$out/test-cancellation.log"
printf '\nSM0242_PARTITION main-exit=%s cancellation-exit=%s merge-exit=%s\n' "$main_result" "$cancel_result" "$merge_result"
if [ "$main_result" -ne 0 ] || [ "$cancel_result" -ne 0 ] || [ "$merge_result" -ne 0 ]; then exit 1; fi
