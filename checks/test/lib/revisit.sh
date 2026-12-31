#!/usr/bin/env bash

check_case() {
  local name="$1" stubs="$WORK/date-stubs" pin holder
  say "checks/$name passes before its revisit date and fails from it"
  grep -qE '^pins=[a-z0-9@/._-]+$' "$BIN_STUBS/checks/$name" || die "checks/$name names no pin"
  grep -qE '^revisit=[0-9]{4}-[0-9]{2}-[0-9]{2}$' "$BIN_STUBS/checks/$name" || die "checks/$name holds no revisit date"
  saying "$stubs/date" 'echo 2000-01-01'
  expect_ok env PATH="$stubs:$PATH" "$BIN_STUBS/checks/$name"
  saying "$stubs/date" 'echo 2999-01-01'
  run_log env PATH="$stubs:$PATH" "$BIN_STUBS/checks/$name"
  assert_rc 1 "checks/$name past its revisit date"
  grep -q "^checks/$name: revisit date .* reached" "${LAST_LOG}" || die "checks/$name did not say its date was reached"
  holder="$(grep -oE '[a-z]+/package\.json' "${LAST_LOG}" | head -n 1)"
  while IFS= read -r pin; do
    grep -qF "\"$pin\": " "$BIN_STUBS/${holder:-no file}" || die "checks/$name sends the reader to ${holder:-no file}, which does not hold the $pin pin"
  done < <(sed -n 's/^pins=//p' "$BIN_STUBS/checks/$name")
}
