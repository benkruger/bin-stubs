#!/usr/bin/env bash

sentinel_repo() {
  local app
  repo="$(work_repo)"
  keep "$repo"
  copy_bin "$repo"
  stub_suite "$repo"
  mkdir -p "$repo/shared/src"
  printf 'one\n' >"$repo/shared/src/one"
  for app in one two; do
    mkdir -p "$repo/$app/test"
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' >"$repo/$app/test/run"
    chmod +x "$repo/$app/test/run"
  done
  printf '../shared\n' >"$repo/one/.ci-inputs"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "two apps"
  expect_ok "$repo/bin/ci"
}

ci_rows() {
  expect_ok "$repo/bin/ci"
  assert_eq "$(row_of one "$(summary)") $(row_of two "$(summary)")" "$1" "$2"
}

test_sentinels() {
  say "bin/ci skips an app until its folder, a folder it lists or a lockfile above it changes"
  local repo
  sentinel_repo
  ci_rows "SKIP SKIP" "two apps nothing changed"
  printf 'one\n' >"$repo/one/notes"
  ci_rows "PASS SKIP" "a new file in one app"
  printf 'two\n' >"$repo/one/notes"
  ci_rows "PASS SKIP" "an edit in one app"
  printf 'one\n' >"$repo/one/other"
  ci_rows "PASS SKIP" "a second new file in one app"
  rm "$repo/one/notes"
  ci_rows "PASS SKIP" "a deleted file in one app"
  printf 'two\n' >"$repo/shared/src/one"
  ci_rows "PASS SKIP" "an edit in a folder one app lists"
  printf 'new\n' >"$repo/shared/src/new"
  ci_rows "PASS SKIP" "a new file in a folder one app lists"
  printf '../shared\n../two' >"$repo/one/.ci-inputs"
  ci_rows "PASS SKIP" "a second folder on one app's list"
  printf 'host 1 5\n' >"$repo/two/.ci-timeout"
  ci_rows "SKIP SKIP" "a saved time in an app another lists"
  printf 'one\n' >"$repo/two/notes"
  ci_rows "PASS PASS" "an edit in an app another lists"
  printf '{ "lockfileVersion": 3 }\n' >"$repo/package-lock.json"
  ci_rows "PASS PASS" "a lockfile above two apps"
  printf 'notes\n' >"$repo/README.md"
  ci_rows "SKIP SKIP" "a page above two apps"
  printf '../gone\n' >"$repo/one/.ci-inputs"
  expect_fail "$repo/bin/ci"
  grep -qxF "bin/ci: .ci-inputs lists ../gone, which does not exist" "${LAST_LOG}" || die "a list naming a missing folder was not refused"
}

fingerprint_in() {
  (
    cd "$1"
    GATE_FROM="${2:-$BIN_STUBS/bin/_shell/ci}"
    # shellcheck source=../../bin/lib/tree-sentinel.sh
    . "$BIN_STUBS/bin/lib/tree-sentinel.sh"
    tree_hash
  )
}

test_root_hash() {
  say "a root app's hash leaves out the docs and the other apps, unless it lists them"
  local repo before path
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/src" "$repo/web/test" "$repo/.claude" "$repo/checks"
  printf '%s\n' '#!/usr/bin/env bash' >"$repo/web/test/run"
  chmod +x "$repo/web/test/run"
  export ROOT_APP=1
  before="$(fingerprint_in "$repo")"
  for path in README.md CLAUDE.md .claude/guide.md checks/notes.md web/one; do
    printf 'one\n' >"$repo/$path"
    assert_eq "$(fingerprint_in "$repo")" "$before" "a root app's hash after a new $path"
  done
  printf 'one\n' >"$repo/src/one"
  [ "$(fingerprint_in "$repo")" != "$before" ] || die "a root app's hash missed its own src/one"
  printf 'web\nREADME.md\n' >"$repo/.ci-inputs"
  for path in web/one README.md; do
    before="$(fingerprint_in "$repo")"
    printf 'two\n' >"$repo/$path"
    [ "$(fingerprint_in "$repo")" != "$before" ] || die "a root app's hash missed $path, which it lists"
  done
  unset ROOT_APP
}

test_hash_places() {
  say "an app's hash is the same in every worktree of its repo, and differs by app, toolchain and pin"
  local repo tree before
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/one" "$repo/two" "$repo/shared"
  printf 'one\n' | tee "$repo/one/file" "$repo/two/file" "$repo/shared/file" >/dev/null
  printf '../shared\n' | tee "$repo/one/.ci-inputs" "$repo/two/.ci-inputs" >/dev/null
  printf '26\n' >"$repo/.nvmrc"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m apps
  tree="$repo/.worktrees/one"
  git -C "$repo" worktree add -q "$tree"
  before="$(fingerprint_in "$repo/one")"
  assert_eq "$(fingerprint_in "$tree/one")" "$before" "an app's hash in a worktree"
  [ "$(fingerprint_in "$repo/two")" != "$before" ] || die "two apps holding the same files got one hash"
  [ "$(fingerprint_in "$repo/one" "$BIN_STUBS/bin/_python/ci")" != "$before" ] || die "an app's hash missed the bin/ scripts that check it"
  [ "$(TOOLCHAIN_VERSION=two fingerprint_in "$repo/one")" != "$before" ] || die "an app's hash missed its toolchain's version"
  printf '27\n' >"$repo/.nvmrc"
  [ "$(fingerprint_in "$repo/one")" != "$before" ] || die "an app's hash missed the toolchain pin above it"
}

test_rust_channel() {
  say "Rust's toolchain check keeps the version a named channel stands for"
  local stubs="$WORK/rustc-stub" app="$WORK/rs"
  mkdir -p "$stubs" "$app"
  printf '[toolchain]\nchannel = "stable"\n' >"$app/rust-toolchain.toml"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "rustc 1.99.0 (abc 2099-01-01)"' >"$stubs/rustc"
  chmod +x "$stubs/rustc"
  assert_eq "$(PATH="$stubs:$PATH" bash -c '. "$1" && toolchain_check "$2" && printf "%s\n" "${TOOLCHAIN_VERSION:-}"' _ \
    "$BIN_STUBS/bin/_rust/lib/toolchain.sh" "$app")" "rustc 1.99.0 (abc 2099-01-01)" "the version a named channel stands for"
}
