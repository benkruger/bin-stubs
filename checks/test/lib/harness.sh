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

clone_dir() {
  perl -e 'exit($^O eq "darwin" && syscall(462, -2, $ARGV[0], -2, $ARGV[1], 0) == 0 ? 0 : 1)' "$1" "$2" 2>/dev/null ||
    cp -R "$1" "$2"
}

SHIPPED="${BASH_SOURCE[0]%/*}/../../.."
export LANGUAGES=(typescript svelte javascript python rails rust ios shell)

listed() {
  local wanted="$1" langs=" every ${*:2} " sum mode group target source
  IFS= read -r sum
  printf '%s\n' "$sum"
  while IFS=$'\t' read -r sum mode group target source; do
    [[ "$target" =~ $wanted ]] || continue
    [ "$#" -eq 1 ] || [[ "$langs" == *" $group "* ]] || continue
    printf '%s\t%s\t%s\t%s\t%s\n' "$sum" "$mode" "$group" "$target" "$source"
  done
}

copy_files() {
  local repo="$1" list="$2" target source dir at="" batch=()
  while IFS=$'\t' read -r _ _ _ target source; do
    [ -n "$source" ] || continue
    dir="."
    [ "$target" = "${target%/*}" ] || dir="${target%/*}"
    if [ "$dir" != "$at" ]; then
      [ "${#batch[@]}" -eq 0 ] || cp "${batch[@]}" "$repo/$at/"
      mkdir -p "$repo/$dir"
      at="$dir"
      batch=()
    fi
    batch+=("$SHIPPED/$source")
  done <"$list"
  [ "${#batch[@]}" -eq 0 ] || cp "${batch[@]}" "$repo/$at/"
}

copy_listed() {
  local repo="$1"
  shift
  mkdir -p "$repo/checks"
  listed "$@" <"$LISTED" >"$repo/checks/copy-list"
  copy_files "$repo" "$repo/checks/copy-list"
}

copy_bin() { copy_files "$1" <(listed '^bin/' <"$LISTED"); }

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
  cp -R "$SHIPPED/$lang/bin/." "$top/$to/"
  rm -f "$top/$to/rails"
  printf '%s\n' "${name:-./}" | sed 's|/$||' >>"$top/.apps"
  awk -v from="$lang/bin/" -v to="$to/" 'index($4, from) == 1 { print to substr($4, length(from) + 1) " linguist-vendored" }' \
    "$LISTED" >>"$top/.gitattributes"
}

give_bin() {
  mkdir -p "$2"
  cp -R "$SHIPPED/$1/bin" "$2/bin"
}

prime_settings() { "$SHIPPED/bin/copy-list" --settings "$@"; }

prime_repo() {
  local repo="$1"
  shift
  printf '# Project\n' >"$repo/CLAUDE.md"
  printf '%s\n' shell typescript svelte python ruby rust swift >"$repo/.languages"
  printf 'checks\n' >>"$repo/.apps"
  copy_listed "$repo" . "$@"
  prime_settings "$@" >"$repo/.claude/settings.json"
  "$SHIPPED/bin/copy-list" --attributes "$@" >"$repo/.gitattributes"
}

stub_suite() {
  rm -rf "$1/checks/bin"
  saying "$1/checks/bin/ci" 'set -euo pipefail' 'echo "checks passed"'
  saying "$1/checks/bin/guards" 'OUTPUT_DIRS=(node_modules dist .venv)'
  printf 'checks\n' >>"$1/.apps"
}

shell_app() {
  saying "$1/test/run" "echo \"ran ${1##*/} with: \$*\""
  add_app "$1" shell
}

stub_npm_install() {
  mkdir -p "$1/node_modules"
  printf '{ "lockfileVersion": 3, "packages": {} }\n' >"$1/package-lock.json"
  cp "$1/package-lock.json" "$1/node_modules/.package-lock.json"
}

clean_audits() {
  local tool real
  mkdir -p "$WORK/audits"
  for tool in uv cargo bundle; do
    real="$(command -v "$tool")"
    cat >"$WORK/audits/$tool" <<EOF
#!/usr/bin/env bash
case "\${REAL_AUDIT:-} \$* " in
  " audit "* | " exec bundler-audit "*) exit 0 ;;
esac
exec "$real" "\$@"
EOF
    chmod +x "$WORK/audits/$tool"
  done
  real="$(command -v npm)"
  PATH="$WORK/audits:$PATH"
  cat >"$WORK/audits/npm" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = audit ] && [ -z "\${REAL_AUDIT:-}" ]; then
  echo "found 0 vulnerabilities"
  exit 0
fi
exec "$real" "\$@"
EOF
  chmod +x "$WORK/audits/npm"
}

shipped_shellcheck() {
  local real
  real="$(command -v shellcheck)"
  mkdir -p "$WORK/shellcheck"
  cat >"$WORK/shellcheck/shellcheck" <<STUB
#!/usr/bin/env bash
real="$real" shipped="$SHIPPED"
STUB
  cat >>"$WORK/shellcheck/shellcheck" <<'STUB'
rcs=("$HOME/.shellcheckrc" "${XDG_CONFIG_HOME:-$HOME/.config}/shellcheckrc")
for path in "$@"; do
  [[ "$path" == /* ]] || path="$PWD/$path"
  while [ -n "$path" ]; do
    path="${path%/*}"
    rcs+=("$path/.shellcheckrc" "$path/shellcheckrc")
  done
done
for path in "${rcs[@]}"; do
  [ ! -f "$path" ] || exec "$real" "$@"
done
args=() dropped=0 left=0
as_shipped() {
  local rest="/$1" twin
  while [[ "$rest" == */* ]]; do
    rest="${rest#*/}"
    for twin in "$shipped/$rest" "$shipped"/*/bin/"$rest"; do
      [ ! -f "$twin" ] || ! cmp -s "$1" "$twin" || return 0
    done
  done
  return 1
}
for path in "$@"; do
  if [ ! -f "$path" ]; then
    args+=("$path")
  elif as_shipped "$path"; then
    dropped=1
  else
    args+=("$path")
    left=1
  fi
done
[ "$dropped" -eq 0 ] || [ "$left" -eq 1 ] || exit 0
exec "$real" "${args[@]}"
STUB
  chmod +x "$WORK/shellcheck/shellcheck"
  PATH="$WORK/shellcheck:$PATH"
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

shipped_lists() {
  "$1/bin/copy-list" >"$2/listed" &&
    "$1/bin/copy-list" --attributes >"$2/attributes" &&
    "$1/bin/copy-list" --ignore >"$2/ignore"
}

start_work() {
  local lists="${BIN_TEST_SHARED:-}/marked"
  WORK="$(cd "$(mktemp -d /tmp/tests.XXXXXX)" && pwd -P)"
  trap 'stop_spin; sweep_work' EXIT
  if [ "$SHIPPED" != "$lists/bin-stubs" ]; then
    lists="$WORK"
    shipped_lists "$SHIPPED" "$lists"
  fi
  LISTED="$lists/listed"
  REPO_ATTRIBUTES="$(<"$lists/attributes")"
  REPO_IGNORE="$(<"$lists/ignore")"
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
  printf '%s\n' "$REPO_IGNORE" vendor/ .bundle/ >"$d/.gitignore"
  printf '%s\n' "$REPO_ATTRIBUTES" >"$d/.gitattributes"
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
