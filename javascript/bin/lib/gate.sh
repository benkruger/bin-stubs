#!/usr/bin/env bash

# shellcheck source=app.sh
. "${BASH_SOURCE[0]%/*}/app.sh"

AUDIT_TOOL=""
AUDIT_FINDS="an unsafe package"

before_steps() { return 0; }
after_steps() { return 0; }
warned() { return 1; }

tally() {
  awk '$1 == "bin/test:" && $2 ~ /^[0-9]+$/ && $3 == "passed" && NF == 3 { n = $2 } END { if (n != "") print n " passed" }' "$1"
}

red() {
  echo "bin/ci: gate RED ($BRANCH) — $1 (above)." >&2
  exit 1
}

tree_hash() {
  local index prefix tree out=(':(glob)**/.ci-timeout')
  if [ "${#OTHER_APPS[@]}" -gt 0 ]; then
    out+=(CLAUDE.md README.md ':(glob).claude/**/*.md' "${OTHER_APPS[@]#:(exclude)}")
  fi
  index="$(tmp_file)"
  prefix="$(git rev-parse --show-prefix)" || return
  cp "$(git rev-parse --path-format=absolute --git-path index)" "$index" || return
  GIT_INDEX_FILE="$index" git add -A -- . ${OTHER_APPS[@]+"${OTHER_APPS[@]}"} || return
  GIT_INDEX_FILE="$index" git rm -r -f -q --cached --ignore-unmatch -- "${out[@]}" || return
  tree="$(GIT_INDEX_FILE="$index" git write-tree --prefix="$prefix")" || return
  git hash-object --stdin <<<"$tree ${TOOLCHAIN_VERSION:-}"
}

start_job() {
  local name="$1" rc=0
  shift
  (
    trap : TERM
    "$@" >"$tmp/$name.log" 2>&1 || rc=$?
    echo "$rc" >"$tmp/$name.rc"
  ) &
}

start_audit() {
  [ -z "$AUDIT_TOOL" ] || start_job audit audit_packages
}

hold_audit() {
  local rc=0
  [ -z "$AUDIT_TOOL" ] || read -r rc <"$tmp/audit.rc"
  [ "$rc" -ne 0 ] || return 0
  cat "$tmp/audit.log" >&2
  if grep -qiE '[0-9]+ (known |[a-z]+ severity )?vulnerabilit|^vulnerabilities found' "$tmp/audit.log"; then
    red "$AUDIT_TOOL found $AUDIT_FINDS"
  elif grep -qE 'network timeout at:|Response timeout while|Idle timeout reached|ETIMEDOUT|ENOTFOUND|EAI_AGAIN|error sending request for url|Could not resolve host' "$tmp/audit.log"; then
    red "the network did not answer $AUDIT_TOOL"
  fi
  red "$AUDIT_TOOL could not run"
}

run_steps() {
  local step rc at=0 failed=()
  for step in "${STEPS[@]}"; do
    while [ "$(jobs -rp | wc -l)" -ge "${BIN_KNOB_STEPS:-4}" ]; do
      sleep 0.1
    done
    case "$step" in
      format) start_job format "$here/format" ${FIX[@]+"${FIX[@]}"} ${NAMED[@]+"${NAMED[@]}"} ;;
      lint) start_job lint "$here/lint" ${NAMED[@]+"${NAMED[@]}"} ;;
      build) start_job build "$here/build" ;;
      test) start_job "test" "$here/test" ${TESTS[@]+"${TESTS[@]}"} ;;
    esac
  done
  [ "$EVERY_STEP" -eq 0 ] || start_audit
  wait
  for step in "${STEPS[@]}"; do
    at=$((at + 1))
    read -r rc <"$tmp/$step.rc"
    if [ "$rc" -eq 0 ] && warned "$tmp/$step.log"; then
      echo "bin/ci: step '$step' printed a warning (above); a warning fails the gate" >>"$tmp/$step.log"
      rc=1
    fi
    if [ "$rc" -eq 0 ]; then
      echo "bin/ci: [$at/${#STEPS[@]}] $step ✓"
    else
      echo "bin/ci: [$at/${#STEPS[@]}] $step ✗"
      failed+=("$step")
    fi
  done
  for step in ${failed[@]+"${failed[@]}"}; do
    cat "$tmp/$step.log" >&2
    echo "bin/ci: gate RED ($BRANCH) — step '$step' failed (above)." >&2
  done
  [ "$EVERY_STEP" -eq 0 ] || hold_audit
  [ "${#failed[@]}" -eq 0 ] || exit 1
}

changed_paths() {
  {
    git diff -z --name-only --no-renames --relative HEAD -- . ${OTHER_APPS[@]+"${OTHER_APPS[@]}"}
    git ls-files -z --others --exclude-standard -- . ${OTHER_APPS[@]+"${OTHER_APPS[@]}"}
  } | tr '\0' '\n' | awk '!/(^|\/)\.ci-timeout$/'
}

name_changed() {
  local listing path
  listing="$(changed_paths)"
  [ -n "$listing" ] || exit 0
  NAMED=(--changed)
  TESTS=(--changed)
  while IFS= read -r path; do
    if [ -f "$path" ]; then
      NAMED+=("$path")
    else
      TESTS=()
    fi
  done <<<"$listing"
  [ "${#TESTS[@]}" -eq 0 ] || TESTS=("${NAMED[@]}")
}

run_ci() {
  local arg step force=0 changed=0 full=0 hash="" saved="" said
  FIX=()
  NAMED=()
  STEPS=()
  EVERY_STEP=0
  for arg in "$@"; do
    case "$arg" in
      --force) force=1 ;;
      --changed) changed=1 ;;
      --fix) FIX=(--fix) ;;
      --format | --lint | --build | --test) STEPS+=("${arg#--}") ;;
      -*)
        echo "bin/ci: unknown flag: $arg" >&2
        exit 2
        ;;
      *) NAMED+=("$arg") ;;
    esac
  done
  if [ "${#STEPS[@]}" -eq 0 ]; then
    EVERY_STEP=1
    STEPS=(format lint build test)
  fi
  for step in "${!STEPS[@]}"; do
    [ -x "$here/${STEPS[$step]}" ] || unset "STEPS[$step]"
  done
  [ "${#STEPS[@]}" -gt 0 ] || exit 0
  [ "$changed$EVERY_STEP${#NAMED[@]}" != 010 ] || full=1
  TESTS=(${NAMED[@]+"${NAMED[@]}"})
  if [ "${#NAMED[@]}" -gt 0 ]; then
    [ "$EVERY_STEP" -eq 0 ] || TESTS=(--changed "${NAMED[@]}")
  elif [ "$changed" -eq 1 ]; then
    name_changed
  fi
  BRANCH="$(git branch --show-current)"
  trap 'trap "" TERM; kill 0; wait; exit 130' INT TERM

  if declare -F toolchain_check >/dev/null && [ -z "${CI:-}" ]; then
    toolchain_check "$root" || red "the toolchain does not match its pin"
  fi
  if [ "$full" -eq 1 ]; then
    hash="$(tree_hash)"
    saved="$(git -C "$here" rev-parse --show-prefix)"
    saved="${saved%/}"
    saved="$(git rev-parse --path-format=absolute --git-common-dir)/ci-passes/${saved//\//_}-$hash"
    if [ "$force" -eq 0 ] && [ -f "$saved" ]; then
      touch "$saved"
      start_audit
      wait
      hold_audit
      return 0
    fi
  fi
  if declare -F packages_check >/dev/null; then
    packages_check "$root" || red "packages are not installed"
  fi
  export FLOW_CHECKED_APP="$root"

  echo "═══ ${root##*/} ════════════════════════════════════"
  [ "$full" -eq 0 ] || before_steps
  run_steps
  said="$([ ! -f "$tmp/test.log" ] || tally "$tmp/test.log")"
  said="${said:+ — $said}"
  if [ "$full" -eq 1 ]; then
    after_steps
    if [ "$(tree_hash)" = "$hash" ]; then
      mkdir -p "${saved%/*}"
      : >"$saved"
      find "${saved%/*}" -type f -mtime +30 -exec rm -f {} +
    else
      said+=" — no sentinel: a file the steps read changed during the run"
    fi
  fi
  echo "bin/ci: gate green ($BRANCH)$said."
}
