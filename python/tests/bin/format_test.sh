#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

section_format_plants() {
  local app
  committed_app
  notebook
  expect_fail leaf format notes.ipynb
  said "notes.ipynb" "format skipped a notebook"
  rm "$app/notes.ipynb"
  printf '%s\n' 'import os' '' '' 'def seven() -> int:' '    return 7' >"$app/src/seven.py"
  expect_ok leaf format --fix src/seven.py
  ! grep -q 'import os' "$app/src/seven.py" || die "python format did not apply Ruff's fixes"
  expect_ok leaf format src/seven.py
}

section_root() {
  root_app
  root_steps src py 'x=1' 'import os' $'def untyped(a):\n    return a'
}

run_sections root format_plants
