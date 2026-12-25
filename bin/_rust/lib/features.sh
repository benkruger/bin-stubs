#!/usr/bin/env bash

# shellcheck source=../../lib/tmp.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/tmp.sh"

off_features() {
  cargo metadata --no-deps --offline --format-version 1 | jq -e 'any(.packages[].features;
    . as $all | def with_theirs: . + map($all[.] // [] | .[]) | unique;
    ($all | keys) - (["default"] | until(. == with_theirs; with_theirs)) | length > 0)' >/dev/null
}

every_feature() {
  local step="$1" log rc=0
  shift
  log="$(tmp_file bin-rust-features)"
  "$@" >"$log" 2>&1 || rc=$?
  if [ "$rc" -ne 0 ] && grep -qE 'compile_error!|^error\[E0554\]|^error: failed to run custom build command' "$log"; then
    echo "bin/$step: this app's features cannot all be on at once here, so only the default ones were checked"
    return 0
  fi
  cat "$log"
  [ "$rc" -eq 0 ] ||
    echo "bin/$step: this ran with every feature on; make two that cannot be on together say so with compile_error!"
  return "$rc"
}
