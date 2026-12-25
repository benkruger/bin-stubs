#!/usr/bin/env bash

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
  for script in ci format lint; do
    run_log leaf "$app" "$lang" "$script" --al
    assert_rc 2 "$lang $script given an unknown flag"
    grep -qxF "bin/$script: unknown argument: --al" "${LAST_LOG}" || die "$lang $script did not name the flag it refused"
  done
  run_log leaf "$app" "$lang" ci --files
  assert_rc 2 "$lang ci --files alone"
  grep -qxF "bin/ci: --files requires --changed" "${LAST_LOG}" || die "$lang ci took --files without --changed"
  for script in format lint "ci --changed"; do
    read -r -a script <<<"$script"
    expect_ok leaf "$app" "$lang" "${script[@]}"
    ! grep -q "═══" "${LAST_LOG}" || die "$lang ${script[*]} ran its steps with nothing changed"
  done
  expect_ok leaf "$app" "$lang" ci --clean
  grep -qxF "bin/ci: cleaned every saved pass" "${LAST_LOG}" || die "$lang ci --clean did not say what it did"
  [ "$lang" != shell ] || return 0
  top="$(new_repo)"
  copy_bin "$top"
  seed_of "$lang" "$top"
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
