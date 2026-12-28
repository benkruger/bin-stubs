#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

test_ios_dependencies_restore() {
  say "iOS bin/dependencies puts the resolved pins back when the resolve fails or is stopped"
  local app="$WORK/ios-deps" stubs="$WORK/ios-deps-stubs" resolved state how
  resolved="$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
  state="$app/.build/xcode-packages/workspace-state.json"
  mkdir -p "$(dirname "$resolved")" "$(dirname "$state")" "$stubs"
  cat >"$stubs/xcodebuild" <<'EOF'
#!/usr/bin/env bash
[ -z "${STOP_PARENT:-}" ] || kill -TERM "$PPID"
exit 1
EOF
  chmod +x "$stubs/xcodebuild"
  for how in failed stopped; do
    printf 'pins\n' >"$resolved"
    printf 'state\n' >"$state"
    if [ "$how" = stopped ]; then
      run_log env STOP_PARENT=1 PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_ios/dependencies"
    else
      run_log env PATH="$stubs:$PATH" APP_DIR="$app" "$BIN_STUBS/bin/_ios/dependencies"
    fi
    [ "${LAST_RC}" -ne 0 ] || die "iOS bin/dependencies passed a resolve that $how"
    [ "$(cat "$resolved" 2>/dev/null)" = pins ] && [ "$(cat "$state" 2>/dev/null)" = state ] ||
      die "iOS bin/dependencies lost Package.resolved or workspace-state.json when the resolve $how"
  done
}

run_tests test_ios_dependencies_restore
