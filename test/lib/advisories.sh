#!/usr/bin/env bash

audits() {
  local lang="$1" app="$2"
  run_log env REAL_AUDIT=1 bash -c 'set -euo pipefail
    . "$1/bin/lib/tmp.sh"
    . "$1/bin/_$2/lib/toolchain.sh"
    . "$1/bin/lib/advisories.sh"
    cd "$3"
    audit_start
    audit_held "$2 audit" main "an unsafe package"' _ "$BIN_STUBS" "$lang" "$app"
}

test_advisories() {
  say "uv audit and cargo audit pass a safe lockfile, name an unsafe package, and say when they could not run"
  local lang app="$WORK/app"
  mkdir -p "$app"
  printf '%s\n' '[project]' 'name = "app"' 'version = "0.1.0"' 'requires-python = ">=3.12"' >"$app/pyproject.toml"
  printf '%s\n' 'version = 1' 'revision = 3' 'requires-python = ">=3.12"' '' '[[package]]' 'name = "app"' \
    'version = "0.1.0"' 'source = { virtual = "." }' >"$app/uv.lock"
  printf '%s\n' '[package]' 'name = "app"' 'version = "0.1.0"' >"$app/Cargo.toml"
  printf '%s\n' 'version = 4' '' '[[package]]' 'name = "app"' 'version = "0.1.0"' >"$app/Cargo.lock"
  for lang in python rust; do
    audits "$lang" "$app"
    assert_rc 0 "$lang's audit of a safe lockfile"
  done
  printf '%s\n' 'dependencies = [{ name = "requests" }]' '' '[[package]]' 'name = "requests"' 'version = "2.19.0"' \
    'source = { registry = "https://pypi.org/simple" }' >>"$app/uv.lock"
  printf '%s\n' 'dependencies = ["time"]' '' '[[package]]' 'name = "time"' 'version = "0.1.43"' \
    'source = "registry+https://github.com/rust-lang/crates.io-index"' >>"$app/Cargo.lock"
  for lang in python rust; do
    audits "$lang" "$app"
    assert_rc 1 "$lang's audit of an unsafe package"
    grep -qxF "bin/ci: gate RED (main) — $lang audit found an unsafe package (above)." "${LAST_LOG}" ||
      die "$lang's audit did not report an unsafe package: $(cat "${LAST_LOG}")"
    HTTPS_PROXY=http://127.0.0.1:9 audits "$lang" "$app"
    grep -qxF "bin/ci: gate RED (main) — the network did not answer $lang audit (above)." "${LAST_LOG}" ||
      die "$lang's audit did not say the network did not answer: $(cat "${LAST_LOG}")"
  done
  printf 'not a lockfile\n' | tee "$app/uv.lock" >"$app/Cargo.lock"
  for lang in python rust; do
    audits "$lang" "$app"
    assert_rc 1 "$lang's audit of a broken lockfile"
    grep -qxF "bin/ci: gate RED (main) — $lang audit could not run (above)." "${LAST_LOG}" ||
      die "$lang's audit called a broken lockfile an unsafe package: $(cat "${LAST_LOG}")"
  done
}

section_unsafe() {
  local lang="$1" app tool name real stubs="$WORK/unsafe-stubs" run words
  committed_app
  case "$lang" in
    python) tool=uv name="uv audit" ;;
    rust) tool=cargo name="cargo audit" ;;
    rails) tool=bundle name="bundler-audit" ;;
  esac
  real="$(command -v "$tool")"
  mkdir -p "$stubs"
  cat >"$stubs/$tool" <<EOF
#!/usr/bin/env bash
case " \$* " in
  " audit "* | *" bundler-audit "*)
    echo "1 vulnerability found!"
    exit 1
    ;;
esac
exec "$real" "\$@"
EOF
  chmod +x "$stubs/$tool"
  for run in ci "ci again" "ci --changed"; do
    [ "$run" != "ci --changed" ] || printf '\nMore.\n' >>"$app/README.md"
    read -r -a words <<<"${run% again}"
    PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" "${words[@]}"
    grep -qxF "bin/ci: gate RED (main) — $name found an unsafe package (above)." "${LAST_LOG}" ||
      die "$lang bin/${words[*]} passed an unsafe package"
  done
}
