#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../lib/suite.sh"
load guards

language_findings_of() {
  run_log "$1/tests/guards"
  sed -n 's/^guards: \(.*\) is not in \.languages; .*$/\1/p' "${LAST_LOG}"
}

test_new_languages() {
  say "guards fail a file or a pasted program in a language .languages does not list"
  local repo plant name planted=() kinds=(app.py:python app.rb:ruby app.js:javascript app.ts:typescript app.pl:perl
    App.svelte:svelte App.vue:vue app.rs:rust App.swift:swift app.go:go App.java:java App.kt:kotlin app.php:php
    app.lua:lua app.c:c app.cpp:c++ App.cs:c# App.m:objective-c app.dart:dart app.ex:elixir App.scala:scala
    app.hs:haskell app.jl:julia app.r:r "app.vb:visual basic" app.zig:zig)
  forms_repo
  expect_fail "$repo/tests/guards"
  grep -qx "guards: .languages is missing; list each language the repo uses, one a line" "${LAST_LOG}" ||
    die "a repo with no .languages was not told to write one"
  printf 'shell\n' >"$repo/.languages"
  printf 'a,b\n' >"$repo/data.csv"
  printf 'Notes.\n' >"$repo/NOTES"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' 'perl tool.pl; python3 -m http.server' >"$repo/deploy"
  chmod +x "$repo/deploy"
  assert_eq "$(language_findings_of "$repo")" "" "a repo in the one language it lists"

  for plant in "${kinds[@]}"; do
    printf 'x\n' >"$repo/${plant%%:*}"
    planted+=("${plant%%:*}: ${plant#*:}")
  done
  printf '%s\n' '#!/usr/bin/env ruby' >"$repo/serve"
  name=perl
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "$name -pe 1 notes.md" "echo 1 | python3 -c 1" >"$repo/deploy"
  assert_eq "$(language_findings_of "$repo" | LC_ALL=C sort)" \
    "$(printf '%s\n' "${planted[@]}" "serve: ruby" "deploy:3: perl" "deploy:4: python" | LC_ALL=C sort)" \
    "new languages in files and pasted programs"
  printf '%s\n' shell typescript >"$repo/.languages"
  ! grep -qE '^app\.[jt]s:' <<<"$(language_findings_of "$repo")" || die "a TypeScript repo's JavaScript config file was failed"
  mkdir -p "$repo/tests"
  printf 'bin-stubs 0\nsum\t-\tevery\tapp.go\tapp.go\n' >"$repo/tests/copy-list"
  ! grep -q '^app\.go:' <<<"$(language_findings_of "$repo")" || die "a file bin-stubs gave the repo was failed"
}

run_tests test_new_languages
