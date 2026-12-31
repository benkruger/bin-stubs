#!/usr/bin/env bash

export REPO_IGNORE=$'.venv/\nbuild/'
export SOURCE=src/add.py TWIN=tests/test_add.py
export LINT=src/unused.py LINT_FIND=F841
export LINT_BODY=$'def unused() -> None:\n    value = 1'
export EXTRA=src/extra.py EXTRA_TWIN=tests/test_extra.py
export EXTRA_BODY=$'def extra() -> int:\n    return 1'

notebook() {
  jq -n '{cells: [{cell_type: "code", execution_count: null, metadata: {}, outputs: [],
    source: ["import os\n", "x=1\n"]}], metadata: {language_info: {name: "python"}}, nbformat: 4,
    nbformat_minor: 5}' >"${app:?}/notes.ipynb"
}

outside_tool() {
  local module="$1" script="$2" stubs="$WORK/global-tools" tool
  cp "$app/pyproject.toml" "$WORK/pyproject.keep"
  cp "$app/uv.lock" "$WORK/uvlock.keep"
  perl -0pi -e 's/dev = \[[^]]*\]/dev = []/' "$app/pyproject.toml"
  expect_ok leaf dependencies
  for tool in ruff mypy pytest; do
    saying "$stubs/$tool" 'exit 0'
  done
  PATH="$stubs:$PATH" expect_fail leaf "$script"
  said "No module named $module" "$script ran a $module outside the app's environment"
  mv "$WORK/pyproject.keep" "$app/pyproject.toml"
  mv "$WORK/uvlock.keep" "$app/uv.lock"
  expect_ok leaf dependencies
}

outside_src() {
  mv "$app/src/add.py" "$app/add.py"
  rmdir "$app/src"
  save_all "no src"
}

clean_audit uv audit
