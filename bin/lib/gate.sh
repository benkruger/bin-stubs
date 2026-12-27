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
EVERY_RUN=()
STEP_WARNINGS=""
BUILD_FLAGS=()
TEST_FLAGS=()

needs_twin() { return 0; }
is_stray_test() { return 1; }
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
  [ "$red" -ne 0 ] || after_steps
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
  local path twin gone
  setup_files
  gone="$(deleted_twin_findings)"
  for path in ${CHANGED[@]+"${CHANGED[@]}"}; do
    if is_source "$path"; then
      twin="$(test_for_source "$path")"
      if [ -f "$twin" ] && [ "$CHANGED_TESTS" = twins ]; then
        add_test "$twin"
      else
        add_test "$path"
      fi
    elif is_test "$path" || is_stray_test "$path"; then
      add_test "$path"
    fi
  done
  if [ -n "$gone" ]; then
    printf '%s\n' "$gone" >&2
    exit 1
  fi
}

changed_lists() {
  local listing deleted path
  check_packages
  diff_listing || exit 1
  listing="$(lang_changed_files)"
  deleted="$(deleted_paths)"
  [ -n "$listing$deleted" ] || exit 0
  CHANGED=()
  while IFS= read -r path; do
    [ -z "$path" ] || CHANGED+=("$path")
  done <<<"$listing"
  [ "$CHECK_WHOLE" -eq 1 ] || FILES=(${CHANGED[@]+"${CHANGED[@]}"})
  [ "$CHANGED_TESTS" != whole ] || return 0
  TESTS=(${EVERY_RUN[@]+"${EVERY_RUN[@]}"})
  pair_tests
  [ "${#TESTS[@]}" -gt 0 ] || TEST_STEP=(true)
}

run_steps() {
  local force="$1" changed="$2" hash="" record=() format=("$here/format" --check) lint=("$here/lint")
  FILES=(--all)
  TESTS=(${TEST_FLAGS[@]+"${TEST_FLAGS[@]}"})
  TEST_STEP=("$here/test")
  if [ "$changed" -eq 1 ]; then
    changed_lists
    record=(--no-record)
  else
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
  fi

  open_run
  check_packages
  before_steps
  start_audit
  steps_init "$force" "$hash" "$GATE_LOG" "$BRANCH" "$STEP_WARNINGS" ${record[@]+"${record[@]}"}
  if [ "${#FILES[@]}" -eq 0 ]; then
    format=(true)
    lint=(true)
  fi
  start_step format "${format[@]}" ${FILES[@]+"${FILES[@]}"}
  start_step lint "${lint[@]}" ${FILES[@]+"${FILES[@]}"}
  start_step build "$here/build" ${BUILD_FLAGS[@]+"${BUILD_FLAGS[@]}"}
  start_step test "${TEST_STEP[@]}" ${TESTS[@]+"${TESTS[@]}"}
  end_steps
  say_green "$(tally "$GATE_LOG")"
}

run_ci() {
  local arg force=0 changed=0 files_only=0
  for arg in "$@"; do
    case "$arg" in
      --force) force=1 ;;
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

  BRANCH="$(git branch --show-current)"
  check_toolchain
  run_steps "$force" "$changed"
}
