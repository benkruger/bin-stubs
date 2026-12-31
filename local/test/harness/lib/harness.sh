#!/usr/bin/env bash

unset BIN_TMP_HOME BIN_TMP_RUN BIN_TMP_OWNER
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
  if [ -n "$SPIN_PID" ]; then
    kill "$SPIN_PID" 2>/dev/null || true
    wait "$SPIN_PID" 2>/dev/null || true
    SPIN_PID=
    if [ -n "$mark" ]; then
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
  if [ -f "${LAST_LOG:-}" ]; then
    echo "----- log -----" >&2
    cat "${LAST_LOG}" >&2
  fi
  local kept
  if [ -d "${KEEP:-}" ] && kept="$(mktemp -d /tmp/fixture.XXXXXX)" && mv "$KEEP" "$kept/"; then
    echo "fixture: $kept/${KEEP##*/}" >&2
  fi
  exit 1
}

keep() { KEEP="$1"; }

run_log() {
  LAST_LOG="$(mktemp "$WORK/run-log.XXXXXX")"
  if "$@" >"${LAST_LOG}" 2>&1; then
    LAST_RC=0
  else
    LAST_RC=$?
  fi
}

message() {
  printf '%s\n\ntl;dr\n\nA test needs it.\n\n- notes.md: One more line.\n' "$1"
}

assert_rc() {
  [ "${LAST_RC}" -eq "$1" ] || die "exit ${LAST_RC}, expected $1 — ${2:-command}"
}

assert_eq() {
  [ "$1" = "$2" ] || die "expected [$2] got [$1]${3:+ — $3}"
}

row_of() { awk -v n="$1" '$1 == n { print $3; exit }' <<<"$2"; }

saying() {
  mkdir -p "${1%/*}"
  printf '%s\n' '#!/usr/bin/env bash' "${@:2}" >"$1"
  chmod +x "$1"
}

answering() {
  saying "$1/$2" "if [ \"\${1:-}\" = \"$3\" ]; then" "  $4" '  exit 0' 'fi' "exec \"$(command -v "$2")\" \"\$@\""
}

clean_audit() {
  saying "$WORK/audits/$1" "case \"\${REAL_AUDIT:-} \$* \" in" "  \" $2 \"*) exit 0 ;;" 'esac' \
    "exec \"$(command -v "$1")\" \"\$@\""
  [[ "$PATH" == "$WORK/audits:"* ]] || PATH="$WORK/audits:$PATH"
}

clone_dir() {
  perl -e 'exit($^O eq "darwin" && syscall(462, -2, $ARGV[0], -2, $ARGV[1], 0) == 0 ? 0 : 1)' "$1" "$2" 2>/dev/null ||
    cp -R "$1" "$2"
}

scripts_in() {
  if [ -d "$1/bin/_root" ]; then
    printf '%s/bin/_root\n' "$1"
  else
    printf '%s/bin\n' "$1"
  fi
}

add_app() {
  local dir="$1" lang="$2" top name to
  mkdir -p "$dir"
  top="$(git -C "$dir" rev-parse --show-toplevel)"
  name="$(git -C "$dir" rev-parse --show-prefix)"
  to="${name}bin"
  [ -n "$name" ] || to=bin/_root
  mkdir -p "$top/$to"
  cp -RL "$SHIPPED/$lang/bin/." "$top/$to/"
  rm -f "$top/$to/${OWN_SCRIPT:-none}"
  printf '%s\n' "${name:-./}" | sed 's|/$||' >>"$top/.apps"
  (cd "$top" && find "$to" -type f | sed 's/$/ linguist-vendored/') >>"$top/.gitattributes"
}

give_bin() {
  mkdir -p "$2"
  cp -RL "$SHIPPED/$1/bin" "$2/bin"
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

export OWN_GROUP=(perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV")

in_run() {
  local dir="$1"
  shift
  mkdir -p "$dir"
  TMPDIR="$dir" "$@"
}

left_in() {
  [ ! -d "$1" ] || (cd "$1" && find . -mindepth 1 | LC_ALL=C sort | tr '\n' ' ')
}

scripts_left() {
  [ ! -d "$1" ] || (cd "$1" && find . -mindepth 1 -maxdepth 1 -name 'bin.*' | LC_ALL=C sort | tr '\n' ' ')
}

start_work() {
  WORK="$(cd "$(mktemp -d /tmp/tests.XXXXXX)" && pwd -P)"
  trap 'stop_spin; sweep_work' EXIT
  export NODE_COMPILE_CACHE="$WORK/node-compile-cache"
  export TMPDIR="$WORK/tmp"
  mkdir "$TMPDIR"
  set -o errtrace
  shopt -s inherit_errexit
  trap 'echo "FAIL: ${SAY:-suite}: line $LINENO exited $?: $BASH_COMMAND" >&2' ERR
}

empty_repo() {
  local d
  d="$(mktemp -d "$WORK/repo.XXXXXX")"
  git -C "$d" init -q -b main
  printf '[user]\n\temail = bin-stubs@example.com\n\tname = bin-stubs\n' >>"$d/.git/config"
  printf '%s\n' "$d"
}

new_repo() {
  local d
  d="$(empty_repo)"
  printf '%s\n' "${REPO_IGNORE:-}" >"$d/.gitignore"
  printf '%s\n' "${REPO_ATTRIBUTES:-}" >"$d/.gitattributes"
  : >"$d/.apps"
  git -C "$d" add .apps .gitignore .gitattributes
  git -C "$d" commit -q -m init
  printf '%s\n' "$d"
}

work_repo() {
  local repo
  repo="$(new_repo)"
  git -C "$repo" switch -q -c work
  printf '%s\n' "$repo"
}

expect_ok() {
  run_log "$@"
  assert_rc 0 "$*"
}

expect_fail() {
  run_log "$@"
  [ "${LAST_RC}" -ne 0 ] || die "expected failure: $*"
}

says() {
  local want="$1" what="$2"
  shift 2
  run_log "$@"
  [ "${LAST_RC}" -ne 0 ] || die "$what passed"
  grep -qF "$want" "${LAST_LOG}" || die "$what did not say \"$want\""
}

on_mac() { [ "$(uname -s)" = Darwin ]; }

mac_only() {
  on_mac && return 0
  printf '%s: skipped, the computer is not a Mac\n' "$1"
  return 1
}

summary() { tail -n 20 "${LAST_LOG}"; }

run_all() {
  local logs="$1" runner="$2" name rc failed=0 i=0 pids=()
  shift 2
  mkdir -p "$logs"
  for name in "$@"; do
    rm -f "$logs/$name.rc"
    recorded "$logs/$name.rc" "$runner" "$name" >"$logs/$name" 2>&1 &
    pids+=("$!")
  done
  for name in "$@"; do
    rc=0
    job_passed "$logs/$name.rc" "${pids[$i]}" || rc=$?
    i=$((i + 1))
    cat "$logs/$name"
    [ "$rc" -eq 0 ] || failed=1
  done
  return "$failed"
}
