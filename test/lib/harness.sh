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

message() {
  printf '%s\n\ntl;dr\n\nA test needs it.\n\n- notes.md: One more line.\n' "$1"
}

hook_on() {
  LAST_LOG="$(mktemp "$WORK/hook.XXXXXX")"
  if jq -n --arg c "$1" "{tool_input:{command:\$c}}" |
    "$BIN_STUBS/.claude/hooks/require-bin" >"${LAST_LOG}" 2>&1; then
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

clone_dir() {
  perl -e 'exit($^O eq "darwin" && syscall(462, -2, $ARGV[0], -2, $ARGV[1], 0) == 0 ? 0 : 1)' "$1" "$2" 2>/dev/null ||
    cp -cR "$1" "$2" 2>/dev/null || cp -R "$1" "$2"
}

test_clone_dir() {
  say "a copy of a folder is whole, made in one call on a Mac and file by file elsewhere"
  local from="$WORK/original" stubs="$WORK/stubs" how
  mkdir -p "$from/deep" "$stubs/clone" "$stubs/files"
  printf '#!/usr/bin/env bash\n' >"$from/deep/tool"
  chmod +x "$from/deep/tool"
  ln -s deep/tool "$from/link"
  for how in clone files; do
    printf '%s\n' '#!/usr/bin/env bash' "echo ran >>\"$WORK/$how.ran\"" 'exit 1' >"$stubs/$how/tool"
    chmod +x "$stubs/$how/tool"
  done
  mv "$stubs/clone/tool" "$stubs/clone/cp"
  mv "$stubs/files/tool" "$stubs/files/perl"
  ! on_mac || PATH="$stubs/clone:$PATH" clone_dir "$from" "$WORK/clone-copy"
  [ ! -e "$WORK/clone.ran" ] || die "a Mac copied a folder file by file"
  PATH="$stubs/files:$PATH" clone_dir "$from" "$WORK/files-copy"
  [ -e "$WORK/files.ran" ] || die "the copy never tried one call"
  for how in "$WORK"/*-copy; do
    diff -r "$from" "$how" >&2 || die "${how##*/} differs from its folder"
    [ -x "$how/deep/tool" ] && [ -L "$how/link" ] || die "${how##*/} lost a mode or a link"
  done
}

SHIPPED="${BASH_SOURCE[0]%/*}/../.."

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
  mkdir -p "$repo/tests"
  listed "$@" <"$LISTED" >"$repo/tests/copy-list"
  copy_files "$repo" "$repo/tests/copy-list"
}

copy_bin() { copy_files "$1" <(listed '^bin/' "${@:2}" <"$LISTED"); }

prime_settings() { "$SHIPPED/bin/copy-list" --settings "$@"; }

prime_repo() {
  local repo="$1"
  shift
  printf '# Project\n' >"$repo/CLAUDE.md"
  printf '%s\n' shell typescript svelte python ruby rust swift >"$repo/.languages"
  copy_listed "$repo" . "$@"
  prime_settings "$@" >"$repo/.claude/settings.json"
  "$SHIPPED/bin/copy-list" --attributes "$@" >"$repo/.gitattributes"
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

clean_audits() {
  local tool real package
  mkdir -p "$WORK/audits"
  for tool in uv cargo bundle; do
    real="$(command -v "$tool")" || continue
    cat >"$WORK/audits/$tool" <<EOF
#!/usr/bin/env bash
case "\${REAL_AUDIT:-} \$* " in
  " audit "* | " exec bundler-audit "*) exit 0 ;;
esac
exec "$real" "\$@"
EOF
    chmod +x "$WORK/audits/$tool"
  done
  PATH="$WORK/audits:$PATH"
  real="$(command -v npm)" || return 0
  mkdir -p "$WORK/npm/bin"
  package="$(perl -MCwd=abs_path -MFile::Basename=dirname -e 'print dirname(dirname(abs_path($ARGV[0]))), "/package.json"' "$real")"
  [ ! -f "$package" ] || cp "$package" "$WORK/npm/package.json"
  cat >"$WORK/npm/bin/npm" <<EOF
#!/usr/bin/env bash
if [ "\${1:-}" = audit ] && [ -z "\${REAL_AUDIT:-}" ]; then
  echo "found 0 vulnerabilities"
  exit 0
fi
exec "$real" "\$@"
EOF
  chmod +x "$WORK/npm/bin/npm"
  PATH="$WORK/npm/bin:$PATH"
}

shipped_shellcheck() {
  local real
  real="$(command -v shellcheck)" || return 0
  mkdir -p "$WORK/shellcheck"
  cat >"$WORK/shellcheck/shellcheck" <<STUB
#!/usr/bin/env bash
real="$real" shipped="$SHIPPED"
STUB
  cat >>"$WORK/shellcheck/shellcheck" <<'STUB'
dir="$PWD"
rcs=("$HOME/.shellcheckrc" "${XDG_CONFIG_HOME:-$HOME/.config}/shellcheckrc")
while [ -n "$dir" ]; do
  rcs+=("$dir/.shellcheckrc" "$dir/shellcheckrc")
  dir="${dir%/*}"
done
for path in "$@"; do
  rcs+=("${path%/*}/.shellcheckrc" "${path%/*}/shellcheckrc")
done
for path in "${rcs[@]}"; do
  [ ! -f "$path" ] || exec "$real" "$@"
done
args=() dropped=0 left=0
for path in "$@"; do
  if [ ! -f "$path" ]; then
    args+=("$path")
  elif cmp -s "$path" "$shipped/$path"; then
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

test_shipped_shellcheck() {
  say "a test repo's shellcheck leaves the unchanged shipped scripts to this repo's own lint, and no other script"
  mkdir -p bin/lib
  cp "$SHIPPED/bin/lib/tmp.sh" bin/lib/
  expect_ok shellcheck bin/lib/tmp.sh
  [ ! -s "${LAST_LOG}" ] || die "shellcheck ran on a shipped script"
  printf '%s\n' "echo \$1" >>bin/lib/tmp.sh
  expect_fail shellcheck -x bin/lib/tmp.sh
  grep -q "SC2086" "${LAST_LOG}" || die "a shipped script a test changed went unchecked"
  cp "$SHIPPED/bin/lib/tmp.sh" bin/lib/
  printf 'enable=require-variable-braces\n' >.shellcheckrc
  expect_fail shellcheck bin/lib/tmp.sh
  grep -q "SC2250" "${LAST_LOG}" || die "a .shellcheckrc a test planted reached no shipped script"
}

test_fake_npm_version() {
  say "the fake npm holds the real one's package.json, so its version is read, not asked for"
  local npm
  npm="$(command -v npm)"
  mkdir -p "$WORK/named"
  cp -R "${npm%/npm}" "$WORK/named/bin"
  jq '.version = "99.0.0"' "${npm%/bin/npm}/package.json" >"$WORK/named/package.json"
  assert_eq "$(PATH="$WORK/named/bin:$PATH" bash -c '. "$1"; pm_version npm' _ "$BIN_STUBS/bin/_javascript/lib/toolchain.sh")" \
    "99.0.0" "the version the gate reads from the fake npm"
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

shipped_lists() {
  "$1/bin/copy-list" >"$2/listed" &&
    "$1/bin/copy-list" --attributes >"$2/attributes" &&
    "$1/bin/copy-list" --ignore >"$2/ignore"
}

tmp_nest() {
  mkdir -p "$1" "$2"
  BIN_TMP_RUN="$1"
  BIN_TMP_HOME="$2"
  BIN_TMP_OWNER="$$"
  export BIN_TMP_HOME BIN_TMP_RUN BIN_TMP_OWNER TMPDIR="$1"
}

start_work() {
  local lists="${BIN_TEST_SHARED:-}/marked"
  # shellcheck source=../../bin/lib/tmp.sh
  . "${BASH_SOURCE[0]%/*}/../../bin/lib/tmp.sh"
  FIXTURE_HOME="$BIN_TMP_HOME"
  WORK="$(tmp_dir tests)"
  if [ "$SHIPPED" != "$lists/bin-stubs" ]; then
    lists="$WORK"
    shipped_lists "$SHIPPED" "$lists"
  fi
  LISTED="$WORK/listed"
  [ "$lists" = "$WORK" ] || cp "$lists/listed" "$LISTED"
  REPO_ATTRIBUTES="$(<"$lists/attributes")"
  REPO_IGNORE="$(<"$lists/ignore")"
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
  printf '%s\n' "$REPO_IGNORE" vendor/ .bundle/ >"$d/.gitignore"
  printf '%s\n' "$REPO_ATTRIBUTES" >"$d/.gitattributes"
  git -C "$d" add .gitignore .gitattributes
  git -C "$d" commit -q -m init
  printf '%s\n' "$d"
}

work_repo() {
  local repo
  repo="$(new_repo)"
  git -C "$repo" switch -q -c work
  printf '%s\n' "$repo"
}

forgetting() {
  cat >"$WORK/forgets.sh" <<'EOF'
wait() {
  if [ "$BASH_SUBSHELL" -eq 0 ]; then
    builtin wait
    disown -a || true
  fi
  builtin wait "$@"
}
EOF
  BASH_ENV="$WORK/forgets.sh" "$@"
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
    rm -f "$logs/$name.rc"
    if [ "$POOL" -gt 0 ]; then
      pooled recorded "$logs/$name.rc" "$runner" "$name" >"$logs/$name" 2>&1 &
    else
      recorded "$logs/$name.rc" "$runner" "$name" >"$logs/$name" 2>&1 &
    fi
    pids+=("$!")
  done
  for name in "$@"; do
    rc=0
    job_passed "$logs/$name.rc" "${pids[$i]}" || rc=$?
    i=$((i + 1))
    cat "$logs/$name"
    [ "$rc" -eq 0 ] || failed=1
  done
  POOL=0
  return "$failed"
}
