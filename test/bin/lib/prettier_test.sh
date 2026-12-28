#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"

formats() {
  local app="$1"
  shift
  (cd "$app" && bash -c 'set -euo pipefail; lib="$1"; shift
    . "$lib/files.sh"; . "$lib/workspace.sh"; . "$lib/prettier.sh"; prettier_files "$@"' format "$BIN_STUBS/bin/lib" "$@")
}

test_prettier_files() {
  say "bin/format hands Prettier every file but Markdown, and fails when Prettier does"
  local app
  app="$(new_repo)"
  keep "$app"
  mkdir -p "$app/node_modules/.bin"
  printf 'node_modules/\n' >"$app/.gitignore"
  printf 'one\n' | tee "$app/a.ts" >"$app/notes.md"
  cat >"$app/node_modules/.bin/prettier" <<'EOF'
#!/usr/bin/env bash
echo "prettier $*"
[ "$1" = --write ]
EOF
  chmod +x "$app/node_modules/.bin/prettier"
  expect_ok formats "$app" a.ts notes.md
  assert_eq "$(cat "${LAST_LOG}")" "prettier --write --ignore-unknown --log-level=warn a.ts" "the files Prettier rewrote"
  expect_fail formats "$app" --check a.ts
  assert_eq "$(cat "${LAST_LOG}")" "prettier --check --ignore-unknown --log-level=warn a.ts" "the files Prettier checked"
  expect_ok formats "$app" notes.md
  assert_eq "$(cat "${LAST_LOG}")" "" "what Prettier ran on for Markdown alone"
}

run_tests test_prettier_files
