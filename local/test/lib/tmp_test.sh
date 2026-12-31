#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

ROOT="$(cd /tmp && pwd -P)"

tmp_repo() {
  repo="$(empty_repo)"
  git -C "$repo" commit -q --allow-empty -m init
  home="$(home_of "$repo")"
  base="${home%/*}"
  litter "$base"
  [ ! -e "$base" ] || die "a command that made no temp file left $base"
}

tmp_probe() {
  saying "$WORK/$1" 'set -euo pipefail' ". \"$LOCAL/lib/tmp.sh\"" "$(cat)"
}

field() { awk -v k="$1" '$1 == k { print $2; exit }' "$2"; }

test_home() {
  say "each checkout has one home under the temp root"
  local repo home base twin
  tmp_repo
  [[ "$home" =~ ^$ROOT/${repo##*/}-[0-9a-f]{8}/main$ ]] || die "the root checkout's home is $home"
  git -C "$repo" worktree add -q -b feature "$repo/.worktrees/feature"
  assert_eq "$(home_of "$repo/.worktrees/feature")" "$base/feature" "a branch folder's home"
  assert_eq "$(at "$repo" with_lib tmp tmp_home .worktrees/feature)" "$base/feature" "a branch folder's home, asked from the root"
  mkdir "$WORK/twin"
  cp -R "$repo" "$WORK/twin/"
  twin="$(home_of "$WORK/twin/${repo##*/}")"
  [ "$twin" != "$home" ] || die "two repos with one name share a home"
}

test_run() {
  say "one run folder per command: children share it, each deletes its own files, the owner deletes the rest"
  local repo home base out="$WORK/run.out" run child
  export OUT="$out"
  tmp_repo
  tmp_probe child <<'EOF'
printf 'child-run %s\nchild-file %s\n' "$BIN_TMP_RUN" "$(tmp_file child)" >>"$OUT"
EOF
  tmp_probe owner <<'EOF'
made="$(tmp_file made)"
printf 'run %s\nmade %s\ntools %s\n' "$BIN_TMP_RUN" "$made" "$TMPDIR" >"$OUT"
"${0%/*}/child"
[ -f "$made" ] || echo "child-took the-owner's-file" >>"$OUT"
exit 7
EOF
  run_log at "$repo" "$WORK/owner"
  assert_rc 7 "a script's own exit status"
  run="$(field run "$out")"
  child="$(field child-file "$out")"
  [[ "$run" =~ ^$home/[0-9]+$ ]] || die "the run folder is $run, not a numbered folder in $home"
  [[ "$(field made "$out")" == "$run"/*/made.?????? ]] || die "the owner's temp file is $(field made "$out")"
  assert_eq "$(field tools "$out")" "$run" "where tools are told to put temp files"
  assert_eq "$(field child-run "$out")" "$run" "the run folder a child uses"
  [[ "$child" == "$run"/*/child.?????? ]] || die "a child's temp file is $child"
  ! grep '^child-took' "$out" || die "a child deleted its owner's file"
  [ ! -e "$base" ] || die "the owner left $(left_in "$base")"

  tmp_probe first <<'EOF'
tmp_file first >/dev/null
exec "${0%/*}/child"
EOF
  expect_ok at "$repo" "$WORK/first"
  [ ! -e "$base" ] || die "the script a run's owner handed over to left $(left_in "$base")"
}

test_handed_down() {
  say "a run folder whose owner is gone is left alone"
  local repo home base dead
  tmp_repo
  tmp_probe show <<'EOF'
printf '%s\n' "$BIN_TMP_RUN"
EOF
  (exit 0) &
  dead=$!
  wait "$dead"
  mkdir "$WORK/run"
  expect_ok at "$repo" env BIN_TMP_HOME="$home" BIN_TMP_RUN="$home" BIN_TMP_OWNER="$dead" "$WORK/show"
  [[ "$(cat "$LAST_LOG")" =~ ^$home/[0-9]+$ ]] || die "a script used a dead run's folder"
}

test_sweep() {
  say "a new run deletes dead runs and week-old kept files, and keeps the rest"
  local repo home base dead made
  tmp_repo
  tmp_probe keeper <<'EOF'
tmp_keep fixture
EOF
  (exit 0) &
  dead=$!
  wait "$dead"
  mkdir -p "$home/$dead/$dead" "$home/$$/1" "$home/kept/old" "$home/kept/new"
  touch -t 200001010000 "$home/kept/old"
  expect_ok at "$repo" "$WORK/keeper"
  made="$(cat "$LAST_LOG")"
  [[ "$made" == "$home"/kept/fixture.?????? ]] && [ -d "$made" ] || die "a kept folder did not outlive its run: $made"
  assert_eq "$(left_in "$home")" "./$$ ./$$/1 ./kept ./kept/${made##*/} ./kept/new " "what a run leaves in its home"
}

test_refuses() {
  say "a script stops when it cannot make its folder, and refuses a delete outside its homes"
  local repo home base path
  tmp_repo
  tmp_probe make <<'EOF'
tmp_file made
EOF
  : >"$base"
  run_log at "$repo" "$WORK/make"
  assert_rc 1 "a script that cannot make its temp folder"
  grep -qE "^make: could not make $home/[0-9]+$" "$LAST_LOG" || die "a script that cannot make its temp folder did not say so"
  rm "$base"
  tmp_probe keep <<'EOF'
mkdir "$BIN_TMP_HOME/kept"
chmod a-w "$BIN_TMP_HOME/kept"
trap 'chmod u+w "$BIN_TMP_HOME/kept"; _tmp_exit' EXIT
tmp_keep fixture
EOF
  run_log at "$repo" "$WORK/keep"
  assert_eq "$(cat "$LAST_LOG")" "keep: could not make a folder in $home/kept" "a script that cannot keep a folder"
  tmp_probe remove <<'EOF'
_tmp_remove "$1"
EOF
  mkdir -p "$WORK/precious/kept"
  for path in "$WORK/precious" "$home/../.." "$base" "$ROOT/other/main"; do
    run_log at "$repo" "$WORK/remove" "$path"
    assert_rc 1 "deleting $path"
    assert_eq "$(cat "$LAST_LOG")" "remove: refused to delete $path" "what a delete of $path said"
  done
  [ -d "$WORK/precious/kept" ] || die "a refused delete deleted"
}

test_stop() {
  say "tmp_stop stops everything a script started, waits until it is gone and kills what stays"
  local repo home base
  tmp_repo
  tmp_probe stopper <<'EOF'
set -m
(sleep 30 & wait) &
set +m
sleep 30 &
(
  trap "" TERM
  sleep 30
) &
sleep 0.5
started="$(_tmp_started | tr '\n' ' ')"
tmp_stop 1
for pid in $started; do
  ! kill -0 -- "$pid" 2>/dev/null || echo "$pid is still running"
done
tmp_stop 1
echo "stopped $(wc -w <<<"$started" | tr -d ' ')"
EOF
  run_log at "$repo" "$WORK/stopper"
  assert_rc 0 "a script that stops what it started"
  ! grep "still running" "$LAST_LOG" || die "tmp_stop left a program running"
  [[ "$(tail -n 1 "$LAST_LOG")" =~ ^stopped\ ([6-9]|1[0-9])$ ]] || die "tmp_stop did not see everything the script started"
}

test_wipe_drop() {
  say "tmp_wipe deletes one checkout's home and tmp_drop only the home of the branch it is given"
  local repo home base
  tmp_repo
  git -C "$repo" worktree add -q -b feature "$repo/.worktrees/feature"
  mkdir -p "$base/main/kept/a" "$base/feature/kept/a" "$base/landed/kept/a"
  at "$repo" with_lib tmp tmp_drop landed
  assert_eq "$(ls "$base")" $'feature\nmain' "the homes tmp_drop keeps"
  at "$repo" with_lib tmp tmp_wipe "$repo/.worktrees/feature"
  assert_eq "$(ls "$base")" main "the homes tmp_wipe keeps"
}

run_tests test_home test_run test_handed_down test_sweep test_refuses test_stop test_wipe_drop
