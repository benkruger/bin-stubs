#!/usr/bin/env bash

# shellcheck source=../lib/passes.sh
. "${BASH_SOURCE[0]%/*}/passes.sh"
# shellcheck source=../lib/steps.sh
. "${BASH_SOURCE[0]%/*}/steps.sh"
# shellcheck source=../lib/advisories.sh
. "${BASH_SOURCE[0]%/*}/advisories.sh"

GATE_FROM="${here:?}/ci"
AUDIT_TOOL=""
AUDIT_FINDS="an unsafe package"
CHANGED_TESTS=twins
CHECK_WHOLE=0
RETEST_DELETED=0
STEP_WARNINGS=""
BUILD_FLAGS=()
TEST_FLAGS=()

needs_twin() { return 0; }
setup_files() { return 0; }
before_steps() { return 0; }
after_steps() { return 0; }

gate_red() {
  echo "bin/ci: gate RED ($BRANCH) — $1 (above)." >&2
  exit 1
}

check_toolchain() {
  [ -z "${CI:-}" ] && declare -F toolchain_check >/dev/null || return 0
  toolchain_check "$root" || gate_red "the toolchain does not match its pin"
}

check_packages() {
  declare -F packages_check >/dev/null || return 0
  packages_check "$root" || gate_red "packages are not installed"
  export FLOW_CHECKED_APP="$root"
}

start_audit() {
  [ -z "$AUDIT_TOOL" ] || audit_start
}

hold_audit() {
  [ -z "$AUDIT_TOOL" ] || audit_held "$AUDIT_TOOL" "$BRANCH" "$AUDIT_FINDS"
}

open_run() {
  echo ""
  echo "═══ $(basename "$root") ════════════════════════════════════"
  GATE_LOG="$(tmp_file bin-ci)"
}

end_steps() {
  local red=0
  finish_steps || red=1
  [ "$red" -ne 0 ] || "$@"
  hold_audit || red=1
  [ "$red" -eq 0 ] || exit 1
}

add_test() {
  local held
  for held in ${TESTS[@]+"${TESTS[@]}"}; do
    [ "$held" != "$1" ] || return 0
  done
  TESTS+=("$1")
}

pair_tests() {
  local path twin gone missing=0
  setup_files
  gone="$(deleted_twin_findings)"
  for path in ${CHANGED[@]+"${CHANGED[@]}"}; do
    if is_source "$path"; then
      twin="$(test_for_source "$path")"
      if [ ! -f "$twin" ] && needs_twin "$path"; then
        echo "bin/ci: no mirrored test for $path → $twin" >&2
        missing=1
      elif [ -f "$twin" ] && [ "$CHANGED_TESTS" = twins ]; then
        add_test "$twin"
      else
        add_test "$path"
      fi
    elif is_test "$path" || is_stray_test "$path"; then
      add_test "$path"
    fi
  done
  [ -z "$gone" ] || printf '%s\n' "$gone" >&2
  [ "$missing" -eq 0 ] && [ -z "$gone" ] || exit 1
}

changed_run() {
  local listing deleted path passed checked=()
  check_packages
  diff_listing || exit 1
  listing="$(lang_changed_files)"
  deleted="$(deleted_paths)"
  [ -n "$listing$deleted" ] || return 0
  CHANGED=()
  TESTS=()
  while IFS= read -r path; do
    [ -z "$path" ] || CHANGED+=("$path")
  done <<<"$listing"
  if [ "$CHANGED_TESTS" != whole ]; then
    pair_tests
    [ -n "$listing" ] || [ "$RETEST_DELETED" -eq 1 ] || return 0
  fi

  open_run
  start_audit
  steps_init 1 "" "$GATE_LOG" "$BRANCH" "$STEP_WARNINGS" --no-record
  checked=(${CHANGED[@]+"${CHANGED[@]}"})
  [ "$CHECK_WHOLE" -eq 0 ] || checked=(--all)
  if [ "${#checked[@]}" -gt 0 ]; then
    start_step format "$here/format" --check "${checked[@]}"
    start_step lint "$here/lint" "${checked[@]}"
  else
    start_step format true
    start_step lint true
  fi
  start_step build "$here/build" ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"}
  if [ "$CHANGED_TESTS" = whole ] || { [ -n "$deleted" ] && [ "$RETEST_DELETED" -eq 1 ]; }; then
    start_step test "$here/test" ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"}
  elif [ "${#TESTS[@]}" -gt 0 ]; then
    start_step test "$here/test" "${TESTS[@]}"
  else
    start_step test true
  fi
  end_steps true
  passed="$(tally "$GATE_LOG")"
  echo "bin/ci: gate green ($BRANCH)${passed:+ — $passed}."
}

full_run() {
  local force="$1" hash
  ROOT_APP=""
  ! at_repo_root || ROOT_APP=1
  # shellcheck source=../lib/tree-sentinel.sh
  . "$here/../lib/tree-sentinel.sh"
  hash="$(tree_hash)"
  if [ "$force" -eq 0 ] && passes_held "$hash" format lint build test; then
    start_audit
    hold_audit || exit 1
    return 0
  fi

  open_run
  check_packages
  before_steps
  start_audit
  steps_init "$force" "$hash" "$GATE_LOG" "$BRANCH" "$STEP_WARNINGS"
  start_step format "$here/format" --check --all
  start_step lint "$here/lint" --all
  start_step build "$here/build" ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"}
  start_step test "$here/test" ${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"}
  end_steps after_steps
  say_green "$(tally "$GATE_LOG")"
}

run_ci() {
  local arg force=0 clean=0 changed=0 files_only=0
  for arg in "$@"; do
    case "$arg" in
      --force) force=1 ;;
      --clean) clean=1 ;;
      --changed) changed=1 ;;
      --files) files_only=1 ;;
      *)
        echo "bin/ci: unknown argument: $arg" >&2
        exit 2
        ;;
    esac
  done
  if [ "$files_only" -eq 1 ]; then
    if [ "$changed" -eq 0 ]; then
      echo "bin/ci: --files requires --changed" >&2
      exit 2
    fi
    lang_changed_files || exit 1
    return 0
  fi

  BRANCH="$(git symbolic-ref -q --short HEAD || git rev-parse --abbrev-ref HEAD)"
  if [ "$clean" -eq 1 ]; then
    passes_clean
    echo "bin/ci: cleaned every saved pass"
    return 0
  fi
  check_toolchain
  if [ "$changed" -eq 1 ]; then
    changed_run
  else
    full_run "$force"
  fi
}
