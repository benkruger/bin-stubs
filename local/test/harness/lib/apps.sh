#!/usr/bin/env bash

leaf() {
  local script="$1"
  shift
  case "${CHECKED_STEPS:-} $script" in
    "1 format" | "1 lint" | "1 build" | "1 test") local -x FLOW_CHECKED_APP="$app" ;;
  esac
  (cd "$app" && "$(scripts_in "$app")/$script" "$@")
}

leaf_only() {
  local only="$1" bin step kept rc=0
  shift
  bin="$(scripts_in "$app")"
  kept="$(mktemp -d "$WORK/steps.XXXXXX")"
  for step in format lint build test; do
    [ "$step" != "$only" ] || continue
    mv "$bin/$step" "$kept/$step"
    saying "$bin/$step"
  done
  leaf "$@" || rc=$?
  for step in format lint build test; do
    [ "$step" = "$only" ] || mv "$kept/$step" "$bin/$step"
  done
  return "$rc"
}

seed_of() {
  add_app "$1" "${lang:?}"
  (cd "$SHIPPED/$lang" && git ls-files -z --cached --others --exclude-standard -- . ':!bin' ':!.claude' ':!.ci-timeout' \
    ':![Tt]est*/bin/*' ':![Tt]est*/harness' | tar --null -T - -cf -) | tar -xf - -C "$1"
  [ -z "${OWN_SCRIPT:-}" ] || cp "$SHIPPED/$lang/bin/$OWN_SCRIPT" "$1/bin/$OWN_SCRIPT"
}

installed() {
  local packages
  for packages in node_modules .venv; do
    [ ! -e "$APP/$packages" ] || clone_dir "$APP/$packages" "$1/$packages"
  done
}

fresh_app() {
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/$lang"
  seed_of "$app"
}

build_template() {
  local work="$WORK"
  WORK="$1/template"
  mkdir -p "$WORK"
  fresh_app
  installed "$app"
  save_all "$lang app"
  TEMPLATE="$repo"
  WORK="$work"
}

shared_template() {
  local dir="$BIN_TEST_SHARED/template" tries=0
  if mkdir "$dir" 2>/dev/null; then
    (
      build_template "$dir"
      printf '%s\n' "$TEMPLATE" >"$dir/repo.new"
      mv "$dir/repo.new" "$dir/repo"
    ) >"$dir/build.log" 2>&1 || : >"$dir/failed"
  fi
  while [ ! -f "$dir/repo" ]; do
    [ ! -f "$dir/failed" ] || die "the shared $lang app did not build: $(cat "$dir/build.log")"
    tries=$((tries + 1))
    [ "$tries" -le 600 ] || die "the shared $lang app was not built after 60s: $(cat "$dir/build.log")"
    sleep 0.1
  done
  TEMPLATE="$(cat "$dir/repo")"
}

ensure_template() {
  [ -z "${TEMPLATE:-}" ] || return 0
  if [ -d "${BIN_TEST_SHARED:-}" ]; then
    shared_template
  else
    build_template "$WORK"
  fi
}

committed_app() {
  local copy="$WORK"
  ensure_template
  if [ -n "${BIN_TEST_SHARED:-}" ]; then
    mkdir -p "$BIN_TEST_SHARED/copies"
    copy="$BIN_TEST_SHARED/copies"
  fi
  copy="$(mktemp -d "$copy/copy.XXXXXX")"
  rmdir "$copy"
  clone_dir "${TEMPLATE%/*}" "$copy"
  litter "$copy"
  repo="$copy/${TEMPLATE##*/}"
  keep "$repo"
  app="$repo/$lang"
}

put_back() {
  git -C "$repo" reset -q --hard
  git -C "$repo" clean -q -f -d
}

save_all() {
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "$1"
}

said() { grep -qF -- "$1" "${LAST_LOG}" || die "$lang: ${2:-did not say: $1}"; }

unsaid() { ! grep -qF -- "$1" "${LAST_LOG}" || die "$lang: ${2:-said: $1}"; }

cut_short() {
  local tool="$1" when="$2" script="$3" stubs="$WORK/cut-short" home="$WORK/cut-short-tmp"
  mkdir -p "$home"
  saying "$stubs/$tool" "case \"\$*\" in" "  $when ;;" 'esac' "exec \"$(command -v "$tool")\" \"\$@\""
  run_log env TMPDIR="$home" PATH="$stubs:$PATH" "${OWN_GROUP[@]}" "$(scripts_in "$app")/$script" "${@:4}"
  [ "$LAST_RC" -ne 0 ] || die "$lang $script passed a run cut short"
  [ -z "$(left_in "$home")" ] || die "$lang $script left temp files when cut short: $(left_in "$home")"
}

ranges_match() {
  local file="$1" pattern
  shift
  for pattern in "$@"; do
    grep -qE -- "$pattern" "$file" || die "${file##*/} has no line like $pattern: $(cat "$file")"
  done
}

toolchain_probe() {
  CI="" FLOW_CHECKED_APP="" NVM_DIR="$WORK/no-nvm" bash -c 'set -euo pipefail; . "$1"; "$2" "$3"' _ \
    "$BIN_STUBS/$lang/bin/lib/toolchain.sh" "$1" "$2"
}

sources_case() {
  local lib="$BIN_STUBS/$1" dir="$WORK/sources" pair got want=""
  shift
  mkdir -p "$dir"
  git -C "$dir" init -q
  for pair in "$@"; do
    mkdir -p "$dir/$(dirname "${pair%% *}")" "$dir/$(dirname "${pair#* }")"
    printf '%s\n' '#!/usr/bin/env bash' 'echo source' >"$dir/${pair%% *}"
    : >"$dir/${pair#* }"
    want+="${pair%% *} > ${pair#* } < ${pair%% *}"$'\n'
  done
  got="$(cd "$dir" && bash -c '. "$1"; shift; for pair in "$@"; do
    printf "%s > %s < %s\n" "${pair%% *}" "$(test_for_source "${pair%% *}")" "$(source_for_test "${pair#* }")"; done' \
    _ "$lib" "$@")"
  assert_eq "$got"$'\n' "$want" "the twins $lib maps"
}
