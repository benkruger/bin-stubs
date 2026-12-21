#!/usr/bin/env bash

SPIN_PID=

spin_label() {
  local label="$1" i=0 frames="|/-\\"
  while :; do
    printf '\rbin/ci: %s %s ' "$label" "${frames:i++%4:1}"
    sleep 0.1
  done
}

stop_spin() {
  local mark="${1:-}"
  if [ -n "${SPIN_PID:-}" ]; then
    kill "$SPIN_PID" 2>/dev/null || true
    wait "$SPIN_PID" 2>/dev/null || true
    SPIN_PID=
    if [ -n "$mark" ] && [ -n "${SAY:-}" ]; then
      if [ -t 1 ]; then
        printf '\rbin/ci: %s %s\033[K\n' "$SAY" "$mark"
      else
        printf 'bin/ci: %s %s\n' "$SAY" "$mark"
      fi
    fi
  fi
}

say() {
  stop_spin "✓"
  SAY="$1"
  if [ -t 1 ]; then
    spin_label "$SAY" &
    SPIN_PID=$!
  else
    printf 'bin/ci: %s\n' "$SAY"
  fi
}

die() {
  stop_spin "✗"
  echo "FAIL: ${SAY:-suite}: $*" >&2
  if [ -n "${LAST_LOG:-}" ] && [ -f "${LAST_LOG}" ]; then
    echo "----- log -----" >&2
    cat "${LAST_LOG}" >&2
  fi
  local kept
  if [ -n "${KEEP:-}" ] && [ -d "$KEEP" ] && kept="$(BIN_TMP_HOME="$FIXTURE_HOME" tmp_keep fixture)" && mv "$KEEP" "$kept/"; then
    echo "fixture: $kept/${KEEP##*/}" >&2
  fi
  exit 1
}

keep() { KEEP="$1"; }

run_log() {
  LAST_LOG="$(mktemp "${WORK:?}/run-log.XXXXXX")"
  if "$@" >"${LAST_LOG}" 2>&1; then
    LAST_RC=0
  else
    LAST_RC=$?
  fi
}

hook_on() {
  LAST_LOG="$(mktemp "$WORK/hook.XXXXXX")"
  if jq -n --arg c "$1" "{tool_input:{command:\$c}}" |
    "$HERE/../.claude/hooks/require-bin" >"${LAST_LOG}" 2>&1; then
    LAST_RC=0
  else
    LAST_RC=$?
  fi
}

assert_rc() {
  [ "${LAST_RC}" -eq "$1" ] || die "exit ${LAST_RC}, expected $1 — ${2:-command}"
}

assert_eq() {
  [ "$1" = "$2" ] || die "expected [$2] got [$1]${3:+ — $3}"
}

row_of() {
  awk -v n="$1" '$1 == n { gsub(/\r/, "", $3); print $3; exit }' <<<"$2"
}

copy_dir() {
  mkdir -p "$2"
  cp -cR "$1/." "$2/" 2>/dev/null || cp -R "$1/." "$2/"
}

GATE_PATHS='["bin/**","tests/guards","tests/lib/**","tests/run",".claude/settings.json",".claude/settings.local.json"'
GATE_PATHS+=',".claude/hooks/**",".githooks/**"]'

prime_settings() {
  jq --argjson paths "$GATE_PATHS" '.permissions.deny += [$paths[] | "Edit(/\(.))", "Edit(/.worktrees/*/\(.))"]' \
    "${BASH_SOURCE[0]%/*}/../../.claude/settings.json"
}

prime_attributes() {
  local path name
  while IFS= read -r path; do
    case "$path" in
      .claude/settings*) ;;
      'bin/**')
        for name in "${BASH_SOURCE[0]%/*}"/../../bin/*; do
          case "${name##*/}" in
            _* | lib) ;;
            *) printf 'bin/%s linguist-vendored\n' "${name##*/}" ;;
          esac
        done
        printf '%s linguist-vendored\n' 'bin/_*' 'bin/_*/**' 'bin/lib/**'
        ;;
      *) printf '%s linguist-vendored\n' "$path" ;;
    esac
  done < <(jq -r '.[]' <<<"$GATE_PATHS")
}

shared_rules() {
  local file
  for file in "$1"/.claude/rules/*.md; do
    case "${file##*/}" in
      bin-stubs-*) ;;
      *) [ ! -f "$file" ] || printf '%s\n' "$file" ;;
    esac
  done
}

prime_repo() {
  local root="${BASH_SOURCE[0]%/*}/../.." path
  printf '# Project\n' >"$1/CLAUDE.md"
  for path in .claude/hooks .claude/skills .githooks tests; do
    copy_dir "$root/$path" "$1/$path"
  done
  mkdir -p "$1/.claude/rules"
  while IFS= read -r path; do
    cp "$path" "$1/.claude/rules/"
  done < <(shared_rules "$root")
  prime_settings >"$1/.claude/settings.json"
  prime_attributes >"$1/.gitattributes"
}

stub_suite() {
  mkdir -p "$1/tests"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$1/tests/run"
  cp "$1/tests/run" "$1/tests/guards"
  chmod +x "$1/tests/run" "$1/tests/guards"
}

stub_npm_install() {
  mkdir -p "$1/node_modules"
  printf '{ "lockfileVersion": 3, "packages": {} }\n' >"$1/package-lock.json"
  cp "$1/package-lock.json" "$1/node_modules/.package-lock.json"
}

passes_of() {
  local store
  store="$(git -C "$1" rev-parse --path-format=absolute --git-common-dir)/ci-passes"
  [ ! -d "$store" ] || (cd "$store" && find . -type f | LC_ALL=C sort)
}

litter() { printf '%s\n' "$1" >>"$WORK/litter"; }

sweep_work() {
  local path
  while IFS= read -r path; do
    rm -rf "$path"
  done < <(find "$WORK" -name litter -type f -exec cat {} + 2>/dev/null)
  rm -rf "$WORK"
}

ALONE=(env -u BIN_TMP_HOME -u BIN_TMP_RUN -u BIN_TMP_OWNER)

alone() { "${ALONE[@]}" "$@"; }

in_run() {
  local dir="$1"
  shift
  mkdir -p "$dir"
  BIN_TMP_RUN="$dir" BIN_TMP_OWNER="$$" TMPDIR="$dir" "$@"
}

left_in() {
  [ ! -d "$1" ] || (cd "$1" && find . -mindepth 1 | LC_ALL=C sort | tr '\n' ' ')
}

scripts_left() {
  [ ! -d "$1" ] || (cd "$1" && find . -mindepth 1 -maxdepth 2 -path './[0-9]*' | LC_ALL=C sort | tr '\n' ' ')
}

start_work() {
  # shellcheck source=../../bin/lib/tmp.sh
  . "${BASH_SOURCE[0]%/*}/../../bin/lib/tmp.sh"
  FIXTURE_HOME="$BIN_TMP_HOME"
  WORK="$(tmp_dir tests)"
  export NODE_COMPILE_CACHE="$WORK/node-compile-cache"
  tmp_nest "$WORK/tmp" "$WORK/home"
  tmp_on_exit 'stop_spin; sweep_work'
  set -o errtrace
  shopt -s inherit_errexit
  trap 'echo "FAIL: ${SAY:-suite}: line $LINENO exited $?: $BASH_COMMAND" >&2' ERR
}

new_repo() {
  local d
  d="$(mktemp -d "$WORK/repo.XXXXXX")"
  git -C "$d" init -q -b main
  printf '[user]\n\temail = bin-stubs@example.com\n\tname = bin-stubs\n' >>"$d/.git/config"
  cat >"$d/.gitignore" <<'EOF'
node_modules/
.venv/
vendor/
target/
.build/
dist/
build/
coverage/
.bundle/
EOF
  prime_attributes >"$d/.gitattributes"
  git -C "$d" add .gitignore .gitattributes
  git -C "$d" commit -q -m init
  printf '%s\n' "$d"
}

expect_ok() {
  run_log "$@"
  assert_rc 0 "$*"
}

expect_fail() {
  run_log "$@"
  [ "${LAST_RC}" -ne 0 ] || die "expected failure: $*"
}

on_mac() { [ "$(uname -s)" = Darwin ]; }

mac_only() {
  on_mac && return 0
  printf '%s: skipped, the computer is not a Mac\n' "$1"
  return 1
}

fake_uname() {
  local fake="$WORK/uname-$1"
  mkdir -p "$fake"
  printf '%s\n' '#!/usr/bin/env bash' "echo $1" >"$fake/uname"
  chmod +x "$fake/uname"
  printf '%s\n' "$fake"
}

mac_only_case() {
  local fake script="$WORK/mac-only-$1"
  fake="$(fake_uname "$1")"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/harness.sh\"" 'mac_only test_named' >"$script"
  chmod +x "$script"
  run_log env PATH="$fake:$PATH" "$script"
}

test_mac_only_on_mac() {
  say "on a Mac a Mac-only test runs and prints nothing"
  mac_only_case Darwin
  assert_rc 0 "mac_only on a Mac"
  assert_eq "$(cat "${LAST_LOG}")" "" "what mac_only prints on a Mac"
}

test_mac_only_off_mac() {
  say "off a Mac a Mac-only test prints one skip line"
  mac_only_case Linux
  assert_rc 1 "mac_only on Linux"
  assert_eq "$(cat "${LAST_LOG}")" "test_named: skipped, the computer is not a Mac" "what mac_only prints on Linux"
}

summary() { tail -n 20 "${LAST_LOG}"; }

run_all() {
  local logs="$1" runner="$2" name rc failed=0 i=0 pids=()
  shift 2
  mkdir -p "$logs"
  knob tests
  rm -f "$logs/slots"
  pool_open "$KNOB" "$logs/slots"
  for name in "$@"; do
    if [ "$POOL" -gt 0 ]; then
      pooled "$runner" "$name" >"$logs/$name" 2>&1 &
    else
      "$runner" "$name" >"$logs/$name" 2>&1 &
    fi
    pids+=("$!")
  done
  for name in "$@"; do
    rc=0
    wait "${pids[$i]}" || rc=$?
    i=$((i + 1))
    cat "$logs/$name"
    [ "$rc" -eq 0 ] || failed=1
  done
  POOL=0
  return "$failed"
}
