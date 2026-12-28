#!/usr/bin/env bash

gate_repo() {
  local repo
  repo="$(new_repo)"
  mkdir -p "$repo/bin/_x/lib" "$repo/app"
  copy_dir "$BIN_STUBS/bin/lib" "$repo/bin/lib"
  printf '%s\n' "$repo"
}

gate_script() {
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\${BASH_SOURCE[0]}\")/../lib/start.sh\""
    cat
  } >"$1"
  chmod +x "$1"
}

twins_repo() {
  repo="$(gate_repo)"
  keep "$repo"
  mkdir -p "$repo/app/src" "$repo/app/tests"
  touch "$repo/app/src/one.x" "$repo/app/tests/one.x"
  gate_script "$repo/bin/_x/test" <<'EOF'
. "$here/../lib/c8.sh"
is_source() { [[ "$1" == src/*.x ]]; }
is_test() { [[ "$1" == tests/*.x ]]; }
is_stray_test() { return 1; }
test_for_source() { echo "tests/${1#src/}"; }
source_for_test() { echo "src/${1#tests/}"; }
sources_of_twin() { source_for_test "$1"; }
read_words javascript "$@"
name_targets
collect_twins
printf 'run %s\n' "${TWINS[@]}"
printf '%s\n' "$SUMMARY" >"$COVERAGE_DIR/coverage-summary.json"
short=0
report_twins || short=1
one_source_each || short=1
hold_rows || short=1
exit "$short"
EOF
}
