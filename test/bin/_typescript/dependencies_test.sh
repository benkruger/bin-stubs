#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load language newest seeds

audit_on_skip() {
  local app="$1" lang="$2" stubs="$WORK/audit-stub" real words
  real="$(command -v npm)"
  expect_ok leaf "$app" "$lang" ci
  mkdir -p "$stubs"
  cat >"$stubs/npm" <<EOF
#!/usr/bin/env bash
if [ "\$1" = audit ] && [ -e "$stubs/slow" ]; then
  cat "$stubs/slow"
  exit 1
fi
if [ "\$1" = audit ] && [ -e "$stubs/offline" ]; then
  echo "npm error audit endpoint returned an error"
  exit 1
fi
if [ "\$1" = audit ]; then
  echo "lodash  <=4.17.20  Prototype Pollution"
  echo "1 moderate severity vulnerability"
  exit 1
fi
exec "$real" "\$@"
EOF
  chmod +x "$stubs/npm"
  PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" ci
  grep -q "npm audit found a moderate or worse advisory" "${LAST_LOG}" ||
    die "$lang ci kept an unchanged tree's pass past a new advisory"
  : >"$stubs/offline"
  PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" ci
  grep -q "npm audit could not run" "${LAST_LOG}" || die "$lang ci called a failed npm audit an advisory"
  printf 'npm error network timeout at: https://example.com\n' >"$stubs/slow"
  cp "$app/README.md" "$WORK/readme.keep"
  printf '\nMore.\n' >>"$app/README.md"
  for words in "ci --changed" ci; do
    read -r -a words <<<"$words"
    PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" "${words[@]}"
    grep -q "the network did not answer npm audit" "${LAST_LOG}" || die "$lang ${words[*]} did not say the network did not answer"
  done
  mv "$WORK/readme.keep" "$app/README.md"
  rm "$stubs/offline" "$stubs/slow"
}

section_audit() {
  local repo app
  committed_app
  audit_on_skip "$app" "$lang"
  export REAL_AUDIT=1
  (cd "$app" && npm pkg set dependencies.lodash=4.17.20)
  hold_back "$repo" lodash
  rm "$app/package-lock.json"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ci ran with a package missing"
  expect_ok leaf "$app" "$lang" dependencies
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "npm audit found a moderate or worse advisory" "${LAST_LOG}" ||
    die "$lang let a package with an advisory through"
  grep -qE "^lodash +" "${LAST_LOG}" || die "$lang audit failed without naming lodash's advisory"
}

language_sections typescript audit
