# Shared pre-compilation pin and checkout admission for generated client roots.
client_prepare() {
  local name="$1" scratch="$2"
  client_root="$PWD"
  if [ "$(cat "$out/$name-constraint.exit")" != 0 ]; then return 1; fi
  stage "$name-resolve" swift package --scratch-path "$scratch" resolve
  if [ "$(cat "$out/$name-resolve.exit")" != 0 ]; then return 1; fi
  if ! cp Package.resolved "$out/$name-Package.resolved.before"; then status=1; return 1; fi
  stage "$name-admit" python3 "$workspace/Scripts/SM02.4.3-R1/pins.py" Package.resolved "$scratch" "$GITHUB_SHA"
  [ "$(cat "$out/$name-admit.exit")" = 0 ]
}
client_guard() {
  local name="$1" scratch="$2" phase="$3"
  stage "$name-resolution-$phase" python3 "$workspace/Scripts/SM02.4.3-R1/pins.py" "$client_root/Package.resolved" "$scratch" "$GITHUB_SHA" --expected-lock "$out/$name-Package.resolved.before"
  [ "$(cat "$out/$name-resolution-$phase.exit")" = 0 ]
}
client_stage() {
  local name="$1"; stage "$@"
  [ "$(cat "$out/$name.exit")" = 0 ]
}
