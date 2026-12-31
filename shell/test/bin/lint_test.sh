#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load sections knobs

test_shell_lint_batches() {
  say "shell bin/lint runs shellcheck on every CPU and names every file"
  local app stub="$WORK/two-cpus" name
  fresh_app
  fake_cpus "$stub" 2
  for name in aa bb cc dd; do
    saying "$app/$name" "echo $name"
  done
  cat >"$stub/shellcheck" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
: >"$MEET/$$"
for _ in $(seq 1 100); do
  [ "$(find "$MEET" -type f | wc -l)" -lt 2 ] || break
  sleep 0.1
done
[ "$(find "$MEET" -type f | wc -l)" -ge 2 ] || echo "shellcheck ran one batch at a time"
shift 5
printf 'checked %s\n' "$@"
case " $* " in
  *"/cc "*)
    sleep 0.3
    exit 1
    ;;
esac
exit 2
EOF
  chmod +x "$stub/shellcheck"
  export MEET="$WORK/meet"
  mkdir "$MEET"
  run_log on_cpus "$stub" "$app/bin/lint"
  assert_rc 1 "shell bin/lint with one batch that exits 1 and one that exits 2"
  assert_eq "$(LC_ALL=C sort "${LAST_LOG}")" "$(printf 'checked %s\n' aa add bb cc dd test/add_test.sh test/run)" "what shell bin/lint printed"
  fake_cpus "$stub" 1
  rm -r "$MEET"
  mkdir "$MEET"
  run_log on_cpus "$stub" BIN_KNOB_BATCHES=2 "$app/bin/lint"
  unset MEET
  assert_rc 1 "shell bin/lint on one core with its batches knob at 2"
  assert_eq "$(LC_ALL=C sort "${LAST_LOG}")" "$(printf 'checked %s\n' aa add bb cc dd test/add_test.sh test/run)" \
    "what shell bin/lint printed with its batches knob at 2"
}

test_lint_own_copy() {
  say "shell bin/lint in a branch's folder reads the branch's copy of a sourced script, not main's"
  local repo tree
  repo="$(new_repo)"
  keep "$repo"
  add_app "$repo" shell
  mkdir -p "$repo/lib"
  printf '%s\n' '#!/usr/bin/env bash' 'export other=1' >"$repo/lib/shared.sh"
  saying "$repo/tools/net/go" 'set -euo pipefail' '# shellcheck source=../../lib/shared.sh' \
    ". \"\$(dirname \"\$0\")/../../lib/shared.sh\"" "echo \"\$made\""
  git -C "$repo" add -A
  git -C "$repo" commit -q -m app
  tree="$repo/.worktrees/work"
  git -C "$repo" worktree add -q "$tree"
  printf '%s\n' '#!/usr/bin/env bash' 'export made=1' >"$tree/lib/shared.sh"
  expect_ok "$tree/bin/_root/lint"
  expect_fail "$repo/bin/_root/lint"
  grep -q "In tools/net/go line 5" "${LAST_LOG}" || die "shell bin/lint passed a name main's copy does not set"
}

section_lint_options() {
  local app
  committed_app
  printf '%s\n' "$LINT_BODY" >"$app/$LINT"
  SHELLCHECK_OPTS="-e SC2086" expect_fail leaf lint
  said "$LINT_FIND" "lint let SHELLCHECK_OPTS silence a finding"
  rm "$app/$LINT"
  expect_ok leaf lint
}

run_sections lint_options changed_lint twinless deleted refusals
run_tests test_shell_lint_batches test_lint_own_copy
