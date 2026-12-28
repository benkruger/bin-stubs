#!/usr/bin/env bash

load gate language seeds

wrapper_case() {
  local script="$1" dir="$WORK/wrapper"
  say "bin/$script hands its arguments to the dispatcher as the $script phase"
  mkdir -p "$dir"
  cp "$BIN_STUBS/bin/$script" "$dir/$script"
  printf '%s\n' '#!/usr/bin/env bash' 'printf "dispatch %s\n" "$*"' >"$dir/_dispatch"
  chmod +x "$dir/_dispatch"
  expect_ok "$dir/$script" --one "two words"
  grep -qx "dispatch $script --one two words" "${LAST_LOG}" || die "bin/$script did not hand its arguments to the dispatcher"
}

check_case() {
  local name="$1" stubs="$WORK/date-stubs" pin holder
  say "checks/$name passes before its revisit date and fails from it"
  grep -qE '^pins=[a-z0-9@/._-]+$' "$BIN_STUBS/checks/$name" || die "checks/$name names no pin"
  grep -qE '^revisit=[0-9]{4}-[0-9]{2}-[0-9]{2}$' "$BIN_STUBS/checks/$name" || die "checks/$name holds no revisit date"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'echo 2000-01-01' >"$stubs/date"
  chmod +x "$stubs/date"
  expect_ok env PATH="$stubs:$PATH" "$BIN_STUBS/checks/$name"
  printf '%s\n' '#!/usr/bin/env bash' 'echo 2999-01-01' >"$stubs/date"
  run_log env PATH="$stubs:$PATH" "$BIN_STUBS/checks/$name"
  assert_rc 1 "checks/$name past its revisit date"
  grep -q "^checks/$name: revisit date .* reached" "${LAST_LOG}" || die "checks/$name did not say its date was reached"
  pin="$(sed -n 's/^pins=//p' "$BIN_STUBS/checks/$name")"
  holder="$(grep -oE 'test/lib/[a-z_]+\.sh' "${LAST_LOG}" | head -n 1)"
  grep -qF "\"$pin\": " "$BIN_STUBS/${holder:-no file}" || die "checks/$name sends the reader to ${holder:-no file}, which does not hold the $pin pin"
}

sources_case() {
  local lib="$1" dir="$WORK/sources" pair got want=""
  shift
  rm -rf "$dir"
  mkdir -p "$dir"
  git -C "$dir" init -q
  for pair in "$@"; do
    mkdir -p "$dir/$(dirname "${pair%% *}")" "$dir/$(dirname "${pair#* }")"
    printf '%s\n' '#!/usr/bin/env bash' 'echo source' >"$dir/${pair%% *}"
    : >"$dir/${pair#* }"
    want+="${pair%% *} > ${pair#* } < ${pair%% *}"$'\n'
  done
  got="$(cd "$dir" && bash -c '. "$1"; . "$2"; shift 2; for pair in "$@"; do
    printf "%s > %s < %s\n" "${pair%% *}" "$(test_for_source "${pair%% *}")" "$(source_for_test "${pair#* }")"; done' \
    _ "$BIN_STUBS/bin/lib/apps.sh" "$lib" "$@")"
  assert_eq "$got"$'\n' "$want" "the twins $lib maps"
}

lang_dependencies() {
  local lang="$1" app
  say "$lang bin/dependencies installs what every other script needs"
  fresh_app
  case "$lang" in
    shell) ;;
    *)
      expect_fail leaf "$app" "$lang" test
      grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang test ran without its packages"
      ;;
  esac
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" test
}

fake_cpus() {
  local real
  real="$(command -v getconf)"
  mkdir -p "$1"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "if [ \"\${1:-}\" = _NPROCESSORS_ONLN ]; then" \
    "  echo $2" '  exit 0' 'fi' "exec \"$real\" \"\$@\"" >"$1/getconf"
  chmod +x "$1/getconf"
}
