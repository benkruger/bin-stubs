#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections

test_python_dependencies_no_install() {
  say "Python's bin/dependencies never lets uv download a Python"
  local stubs="$WORK/no-install" app="$WORK/no-install-app"
  mkdir -p "$stubs"
  git init -q "$app"
  cat >"$stubs/uv" <<'EOF'
#!/usr/bin/env bash
printf 'uv %s UV_PYTHON_DOWNLOADS=%s\n' "$*" "${UV_PYTHON_DOWNLOADS:-}"
[ "$1 $2" != "python find" ] || exit 1
EOF
  chmod +x "$stubs/uv"
  give_bin python "$app"
  printf '3.99\n' >"$app/.python-version"
  run_log env -u CI -u UV_PYTHON_DOWNLOADS HOME="$app" PATH="$stubs:$PATH" "$app/bin/dependencies"
  assert_rc 1 "Python dependencies with no Python that matches the pin"
  grep -q "no installed Python matches .python-version (3.99)" "${LAST_LOG}" ||
    die "Python bin/dependencies ran without the pinned Python"
  grep -q "^uv sync" "${LAST_LOG}" && die "Python bin/dependencies synced before checking the pinned Python"
  : >"$app/pyproject.toml"
  run_log env CI=1 HOME="$app" PATH="$stubs:$PATH" "$app/bin/dependencies"
  assert_rc 0 "Python dependencies in CI with a stand-in uv"
  grep -q "^uv sync .* UV_PYTHON_DOWNLOADS=never$" "${LAST_LOG}" || die "Python bin/dependencies let uv download a Python"
}

test_python_dependencies_once() {
  say "Python's bin/dependencies never re-checks what its update just installed"
  local stubs="$WORK/deps-once" app="$WORK/deps-once-app" calls="$WORK/deps-once-calls"
  mkdir -p "$stubs"
  git init -q "$app"
  : >"$app/pyproject.toml"
  give_bin python "$app"
  saying "$stubs/uv" "printf 'uv %s\\n' \"\$*\" >>\"\$STUB_LOG\""
  expect_ok env STUB_LOG="$calls" CI=1 HOME="$app" PATH="$stubs:$PATH" "$app/bin/dependencies"
  assert_eq "$(cat "$calls")" $'uv sync --upgrade --compile-bytecode' "the tools Python bin/dependencies ran"
}

test_python_newest() {
  say "Python packages move past their ranges to their newest version, but for one a check holds back"
  local app="$WORK/api"
  git init -q "$app"
  cat >"$app/pyproject.toml" <<'EOF'
[project]
name = "api"
version = "0.1.0"
requires-python = ">=3.12"
dependencies = [
  "packaging==23.0",
  "idna<3",
  "attrs>=20",
]

[dependency-groups]
dev = ["iniconfig==1.1.1"]
EOF
  give_bin python "$app"
  expect_ok env CI=1 HELD=idna "$app/bin/dependencies"
  ranges_match "$app/pyproject.toml" '"packaging>=(2[4-9]|[3-9][0-9])' '"idna<3"' '"attrs>=20"' \
    '"iniconfig>=([2-9]|[1-9][0-9])'
}

test_python_put_back() {
  say "Python's bin/dependencies puts back pyproject.toml and uv.lock when the newest versions do not install"
  local app="$WORK/api" stubs="$WORK/stubs" had
  git init -q "$app"
  give_bin python "$app"
  saying "$stubs/uv" 'cat pyproject.toml' 'echo new >uv.lock' 'exit 1'
  for had in "" old; do
    printf '%s\n' '[project]' 'dependencies = ["idna==2.0"]' >"$app/pyproject.toml"
    [ -z "$had" ] || printf 'old\n' >"$app/uv.lock"
    expect_fail env CI=1 PATH="$stubs:$PATH" "$app/bin/dependencies"
    grep -qx 'dependencies = \["idna"\]' "${LAST_LOG}" || die "the install did not see the newest ranges"
    grep -q "the newest versions do not install together (above), so pyproject.toml is as it was" "${LAST_LOG}" ||
      die "a failed move to the newest versions did not say so"
    ranges_match "$app/pyproject.toml" '"idna==2\.0"'
    assert_eq "$(cat "$app/uv.lock" 2>/dev/null)" "$had" "uv.lock after a failed move"
  done
}

test_python_audit() {
  say "uv audit passes a safe lockfile, names an unsafe package, and says when it got no answer or could not run"
  local app="$WORK/api" stubs="$WORK/stubs"
  export REAL_AUDIT=1
  git init -q "$app"
  give_bin python "$app"
  printf '%s\n' '[project]' 'name = "app"' 'version = "0.1.0"' 'requires-python = ">=3.12"' >"$app/pyproject.toml"
  printf '%s\n' 'version = 1' 'revision = 3' 'requires-python = ">=3.12"' '' '[[package]]' 'name = "app"' \
    'version = "0.1.0"' 'source = { virtual = "." }' >"$app/uv.lock"
  expect_ok "$app/bin/dependencies" --audit
  printf '%s\n' 'dependencies = [{ name = "requests" }]' '' '[[package]]' 'name = "requests"' 'version = "2.19.0"' \
    'source = { registry = "https://pypi.org/simple" }' >>"$app/uv.lock"
  says "bin/dependencies: uv audit found an unsafe package (above)" "an unsafe package" "$app/bin/dependencies" --audit
  HTTPS_PROXY=http://127.0.0.1:9 says "bin/dependencies: the network did not answer uv audit (above)" "an audit with no network" \
    "$app/bin/dependencies" --audit
  saying "$stubs/uv" 'exit 1'
  PATH="$stubs:$PATH" says "bin/dependencies: uv audit could not run (above)" "an audit that breaks" "$app/bin/dependencies" --audit
}

toml_kinds() {
  perl -e 'require shift; print join(" ", map { "$_->{path}[0]=$_->{type}" } toml_file(shift)), "\n"' \
    "$BIN_STUBS/python/bin/lib/toml.pl" "$1"
}

test_toml_forms() {
  say "the TOML reader reads every kind of key and value, and refuses a line with no key or a version with no quotes"
  local file="$WORK/a.toml"
  printf '%s\n' "'a' = '''x'''" '"b" = 1.5' 'c = true' 'd = """' 'x' '"""' "e = 'y'" >"$file"
  assert_eq "$(toml_kinds "$file")" "a=string b=float c=bool d=string e=string" "the kinds in a TOML file"
  printf '= 1\n' >"$file"
  says "line 1: no key" "a line with no key" toml_kinds "$file"
  printf 'version = 1.0.0\n' >"$file"
  says "line 1: no value" "an unquoted version" toml_kinds "$file"
}

run_sections installs
run_tests test_python_dependencies_no_install test_python_dependencies_once test_python_newest test_python_put_back test_python_audit test_toml_forms
