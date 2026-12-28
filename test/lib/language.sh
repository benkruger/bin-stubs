#!/usr/bin/env bash

load node_gate plants root seeds

fresh_app() {
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/${lang:?}"
  mkdir -p "$app"
  copy_bin "$repo"
  seed_of "$lang" "$app"
}

build_template() {
  local work="$WORK"
  WORK="$1/template"
  mkdir -p "$WORK"
  fresh_app
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --all
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "$lang app"
  TEMPLATE="$repo"
  WORK="$work"
}

shared_template() {
  local dir="$BIN_TEST_SHARED/template-$lang" tries=0
  if mkdir "$dir" 2>/dev/null; then
    (
      build_template "$dir"
      printf '%s\n' "$TEMPLATE" >"$dir/repo.new"
      mv "$dir/repo.new" "$dir/repo"
    ) >"$dir/build.log" 2>&1 || : >"$dir/failed"
  fi
  while [ ! -f "$dir/repo" ]; do
    [ ! -f "$dir/failed" ] || die "the shared $lang app did not build: $(cat "$dir/build.log")"
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || die "the shared $lang app was not built after 300s: $(cat "$dir/build.log")"
    sleep 1
  done
  TEMPLATE="$(cat "$dir/repo")"
}

ensure_template() {
  local repo app
  [ -n "${TEMPLATE:-}" ] || committed_app
}

committed_app() {
  local copy
  if [ -z "${TEMPLATE:-}" ]; then
    if [ -d "${BIN_TEST_SHARED:-}" ]; then
      shared_template
    else
      build_template "$WORK"
    fi
  fi
  copy="$WORK"
  if [ -n "${BIN_TEST_SHARED:-}" ] && [ "${TEMPLATE#"$BIN_TEST_SHARED"/}" != "$TEMPLATE" ]; then
    mkdir -p "$BIN_TEST_SHARED/copies"
    copy="$BIN_TEST_SHARED/copies"
  fi
  copy="$(mktemp -d "$copy/copy.XXXXXX")"
  rmdir "$copy"
  clone_dir "${TEMPLATE%/*}" "$copy"
  [ "${copy#"$WORK"/}" != "$copy" ] || litter "$copy"
  repo="$copy/${TEMPLATE##*/}"
  keep "$repo"
  app="$repo/$lang"
}

leaf_only() {
  local only="$1" bin step rc=0
  shift
  bin="$(git -C "$1" rev-parse --show-toplevel)/bin/_$2"
  for step in format lint build test; do
    [ "$step" != "$only" ] || continue
    mv "$bin/$step" "$bin/$step.kept"
    saying "$bin/$step"
  done
  leaf "$@" || rc=$?
  for step in format lint build test; do
    [ "$step" = "$only" ] || mv "$bin/$step.kept" "$bin/$step"
  done
  return "$rc"
}

section_source_rules() {
  local repo app
  committed_app
  source_rules "$app" "$lang"
}

section_toolchain() {
  local repo app pin script
  committed_app
  pin="$app/$(pin_file_of "$lang")"
  cp "$pin" "$pin.keep"
  if [ "$lang" = "rust" ]; then
    printf '[toolchain]\nchannel = "1.0.0"\n' >"$pin"
  else
    echo "1.0.0" >"$pin"
  fi
  CI="" expect_fail leaf "$app" "$lang" ci --force
  grep -q "toolchain: " "${LAST_LOG}" || die "$lang did not enforce its toolchain pin"
  grep -qxF "bin/ci: gate RED (main) — the toolchain does not match its pin (above)." "${LAST_LOG}" ||
    die "$lang ci did not say its toolchain does not match"
  if [ "$lang" = typescript ]; then
    CI="" expect_fail leaf "$app" "$lang" ci --changed
    grep -q "toolchain: " "${LAST_LOG}" || die "$lang bin/ci --changed did not enforce its toolchain pin"
    for script in format lint build test dependencies open qa; do
      CI="" expect_fail leaf "$app" "$lang" "$script"
      grep -q "toolchain: " "${LAST_LOG}" || die "$lang bin/$script did not enforce its toolchain pin"
    done
    nvm_stub "$WORK/nvm"
    CI="" NVM_DIR="$WORK/nvm" expect_ok leaf "$app" "$lang" build
  fi
  rm "$pin"
  CI="" expect_fail leaf "$app" "$lang" ci --force
  grep -q "toolchain: ${pin##*/} is missing" "${LAST_LOG}" || die "$lang ran with no toolchain pin"
  mv "$pin.keep" "$pin"
  [ "$lang" = typescript ] || return 0
  node_pins "$app" "$lang"
  (cd "$app" && npm pkg set packageManager=npm@1.0.0)
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "but package.json pins 1.0.0" "${LAST_LOG}" || die "$lang did not enforce its npm pin"
  (cd "$app" && npm pkg set packageManager=pnpm@10.0.0)
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "package.json pins pnpm@10.0.0; pin npm" "${LAST_LOG}" || die "$lang let a package manager other than npm through"
  (cd "$app" && npm pkg delete packageManager)
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "package.json pins no packageManager; pin npm" "${LAST_LOG}" || die "$lang ran with no package manager pinned"
}

section_testbar() {
  local repo app
  committed_app
  sourceless "$app" "$lang"
  measured_nothing "$app" "$lang"
  changed_scope "$app" "$lang"
  coverage_gap "$app" "$lang"
  env_overrides "$app" "$lang"
  shebang_scripts "$app" "$lang"
}

section_root() {
  ensure_template
  root_section "$lang"
}
