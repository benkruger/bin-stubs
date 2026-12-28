#!/usr/bin/env bash

SURVEY_NEEDS=(shellcheck shfmt markdownlint-cli2 rg claude node npm uv ruby bundle cargo rustc cargo-llvm-cov
  cargo-audit xcodebuild xcrun swift)

survey_stubs() {
  local tool
  SURVEY_STUBS="$WORK/survey-tools"
  mkdir -p "$SURVEY_STUBS"
  for tool in "${SURVEY_NEEDS[@]}"; do
    printf '%s\n' '#!/usr/bin/env bash' >"$SURVEY_STUBS/$tool"
    chmod +x "$SURVEY_STUBS/$tool"
  done
  for tool in git perl jq; do
    ln -s "$(command -v "$tool")" "$SURVEY_STUBS/$tool"
  done
}

survey() {
  run_log env PATH="$PATH:$SURVEY_STUBS" "$BIN_STUBS/bin/survey" "$@"
}

survey_part() {
  awk -v title="## $1" '$0 == title { on = 1; next } /^## / { on = 0 } on && NF' "${LAST_LOG}"
}

survey_put() {
  local repo="$1" path
  shift
  for path in "$@"; do
    mkdir -p "$repo/$(dirname "$path")"
    : >"$repo/$path"
  done
}
