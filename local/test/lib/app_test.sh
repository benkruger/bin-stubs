#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load gate

test_app_start() {
  say "an app's script starts in its app, and stops when the toolchain or the packages do not match"
  local repo app
  gate_repo
  gate_helpers "$repo/bin/_root"
  gate_script "$repo/bin/_root/show" <<'EOF'
printf "%s\n" "$PWD" "$root" "${here##*/}"
EOF
  cp "$repo/bin/_root/show" "$app/bin/show"
  expect_ok "$app/bin/show"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' "$app" "$app" bin)" "where an app's script starts"
  expect_ok "$repo/bin/_root/show"
  assert_eq "$(sed -n 2p "${LAST_LOG}")" "${app%/app}" "where the root app's script starts"
  cat >"$app/bin/lib/toolchain.sh" <<'EOF'
#!/usr/bin/env bash
toolchain_check() { echo "toolchain of ${1##*/}"; return 1; }
EOF
  saying "$app/bin/dependencies" "echo \"packages: \$1\"" 'exit 1'
  gate_script "$app/bin/step" <<<$'ready\necho ran'
  run_log env CI="" "$app/bin/step"
  assert_rc 1 "a script on another toolchain"
  assert_eq "$(cat "${LAST_LOG}")" "toolchain of app" "what a script on another toolchain did"
  run_log env CI=1 "$app/bin/step"
  assert_rc 1 "a script in CI with no packages"
  assert_eq "$(cat "${LAST_LOG}")" "packages: --check" "what a script in CI did"
  expect_ok env CI="" FLOW_CHECKED_APP="$app" "$app/bin/step"
  assert_eq "$(cat "${LAST_LOG}")" "ran" "what a script did once bin/ci had made its checks"
}

test_app_files() {
  say "an app's script lists its own files it is named, or all of them"
  local repo app
  gate_repo
  gate_helpers "$repo/bin/_root"
  mkdir "$repo/web"
  printf '%s\n' . web >"$repo/.apps"
  printf 'a\n' | tee "$repo/kept.txt" "$repo/web/other.txt" >"$repo/notes.md"
  git -C "$repo" add kept.txt
  printf 'new\n' >"$repo/new.txt"
  gate_script "$repo/bin/_root/format" <<'EOF'
is_text() { [[ "$1" == *.txt ]]; }
list_files is_text "$@"
check_only || echo fixing
printf "%s\n" ${FILES[@]+"${FILES[@]}"}
EOF
  expect_ok "$repo/bin/_root/format"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' new.txt kept.txt)" "the files a script given none lists"
  expect_ok "$repo/bin/_root/format" --fix --changed kept.txt notes.md web
  assert_eq "$(cat "${LAST_LOG}")" "$(printf '%s\n' fixing kept.txt)" "the files a script is named"
  run_log "$repo/bin/_root/format" --al
  assert_rc 2 "a flag no script takes"
  assert_eq "$(cat "${LAST_LOG}")" "bin/format: unknown flag: --al" "what a script says of a flag it does not take"
}

test_app_temp() {
  say "a script's temp files go when it ends, and the folder it keeps stays"
  local repo app home="$WORK/temp-home" kept
  gate_repo
  mkdir "$home"
  gate_script "$app/bin/step" <<'EOF'
: >"$(tmp_file)"
: >"$(tmp_dir)/one"
mktemp "$TMPDIR/tool.XXXXXX" >/dev/null
kept_dir
EOF
  expect_ok env TMPDIR="$home" "$app/bin/step"
  kept="$(cat "${LAST_LOG}")"
  assert_eq "$(left_in "$home")" "./${kept##*/} " "what a script left in the temp folder"
}

run_tests test_app_start test_app_files test_app_temp
