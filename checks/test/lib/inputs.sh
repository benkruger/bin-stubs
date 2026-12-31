#!/usr/bin/env bash

load language seeds

section_named() {
  local lang="$1" app
  committed_app
  changed_checks "$app" "$lang"
  twinless "$app" "$lang"
  deleted_change "$app" "$lang"
}

section_refusals() {
  local lang="$1" app script top="$WORK/top"
  committed_app
  for script in ci format lint test; do
    run_log leaf "$app" "$lang" "$script" --al
    assert_rc 2 "$lang $script given an unknown flag"
    grep -qxF "bin/$script: unknown flag: --al" "${LAST_LOG}" || die "$lang $script did not name the flag it refused"
  done
  expect_ok leaf "$app" "$lang" ci --changed
  [ ! -s "${LAST_LOG}" ] || die "$lang ci --changed ran its steps with nothing changed"
  [ "$lang" != shell ] || return 0
  top="$(new_repo)"
  copy_bin "$top"
  seed_of "$lang" "$top"
  rm -f "$top"/*.lock
  [ "$lang" != ios ] || printf '%s\n' '// swift-tools-version: 6.0' 'import PackageDescription' '' 'let package = Package(' \
    '    name: "App",' '    dependencies: [.package(url: "https://example.com/dep.git", from: "1.0.0")],' \
    '    targets: [.target(name: "App")]' ')' >"$top/Package.swift"
  for script in ci "ci --changed"; do
    read -r -a script <<<"$script"
    CI=1 expect_fail leaf "$top" "$lang" "${script[@]}"
    grep -qE "gate RED \(main\) — packages are not installed \(above\)\.$" "${LAST_LOG}" ||
      die "$lang ${script[*]} at the top of a fresh checkout did not ask for its packages"
  done
}
