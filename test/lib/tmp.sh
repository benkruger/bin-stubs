#!/usr/bin/env bash

tmp_repo() {
  local repo
  repo="$(new_repo)"
  mkdir -p "$repo/bin/lib"
  cp "$BIN_STUBS/bin/lib/tmp.sh" "$repo/bin/lib/tmp.sh"
  cat >"$repo/bin/home" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/tmp.sh"
tmp_home "$@"
EOF
  chmod +x "$repo/bin/home"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "temp helper"
  printf '%s\n' "$repo"
}

tmp_probe() {
  local path="$1/bin/$2"
  {
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail'
    cat <<'EOF'
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
. "$here/lib/tmp.sh"
EOF
    cat
  } >"$path"
  chmod +x "$path"
}

tmp_home_of() {
  local home
  home="$(alone "$1/bin/home")"
  litter "${home%/*}"
  [ ! -e "${home%/*}" ] || die "a command that made no temp file left ${home%/*}"
  printf '%s\n' "$home"
}

field() { awk -v k="$1" '$1 == k { print $2; exit }' "$2"; }

tmp_root() {
  if [ -L /tmp ] && [ -d /private/tmp ]; then
    echo /private/tmp
  else
    echo /tmp
  fi
}

test_tmp_home() {
  say "bin/lib/tmp.sh gives each checkout one home under the temp root"
  local repo home base root twin plain name
  root="$(tmp_root)"
  repo="$(tmp_repo)"
  keep "$repo"
  home="$(tmp_home_of "$repo")"
  base="${home%/*}"
  name="${repo##*/}"
  [[ "$home" =~ ^$root/$name-[0-9a-f]{8}/main$ ]] || die "the root checkout's home is $home"
  git -C "$repo" worktree add -q -b feature "$repo/.worktrees/feature"
  assert_eq "$(alone "$repo/.worktrees/feature/bin/home")" "$base/feature" "a branch folder's home"
  assert_eq "$(alone "$repo/bin/home" "$repo/.worktrees/feature")" "$base/feature" "a branch folder's home, asked from the root"
  mkdir -p "$WORK/side"
  git -C "$repo" worktree add -q -b other "$WORK/side/main"
  [[ "$(alone "$WORK/side/main/bin/home")" =~ ^$base/xmain-[0-9a-f]{8}$ ]] ||
    die "a branch folder named main shares the root checkout's home"
  git -C "$repo" worktree add -q -b odd "$WORK/side/a b"
  [[ "$(alone "$WORK/side/a b/bin/home")" =~ ^$base/xa_b-[0-9a-f]{8}$ ]] ||
    die "a branch folder with a space in its name got $(alone "$WORK/side/a b/bin/home")"
  name="$(printf 'n%.0s' {1..60})"
  git -C "$repo" worktree add -q -b long "$WORK/side/$name"
  [[ "$(alone "$WORK/side/$name/bin/home")" =~ ^$base/x${name:0:24}-[0-9a-f]{8}$ ]] ||
    die "a long branch folder name was not shortened: $(alone "$WORK/side/$name/bin/home")"
  mkdir -p "$WORK/twin"
  cp -R "$repo" "$WORK/twin/"
  twin="$(tmp_home_of "$WORK/twin/${repo##*/}")"
  [ "$twin" != "$home" ] || die "two repos with one name share a home"
  assert_eq "${twin##*/}" "main" "the second repo's home"
  [[ "${twin%/*}" =~ ^$root/${repo##*/}-[0-9a-f]{8}$ ]] || die "the second repo's home is $twin"
  mkdir -p "$WORK/plain/bin"
  cp -R "$repo/bin/." "$WORK/plain/bin/"
  plain="$(tmp_home_of "$WORK/plain")"
  [[ "$plain" =~ ^$root/plain-[0-9a-f]{8}/main$ ]] || die "a folder outside git got $plain"
}

run_case() {
  local shell="$1" repo home out="$WORK/run.out" run made child name=TMP
  name+=DIR
  repo="$(tmp_repo)"
  keep "$repo"
  home="$(tmp_home_of "$repo")"
  tmp_probe "$repo" child <<'EOF'
[ ! -e "$BIN_TMP_RUN/$$" ] || echo "child-made a-folder-before-it-needed-one" >>"$OUT"
mine="$(tmp_file child)"
printf 'child-run %s\nchild-file %s\n' "$BIN_TMP_RUN" "$mine" >>"$OUT"
EOF
  tmp_probe "$repo" owner <<'EOF'
made="$(tmp_file made)"
dir="$(tmp_dir folder)"
tmp_on_exit 'printf "exit-saw %s\n" "$(ls "$dir/..")" >>"$OUT"'
. "$here/lib/tmp.sh"
printf 'run %s\nmade %s\ndir %s\ntools %s\n' "$BIN_TMP_RUN" "$made" "$dir" "$(printenv "$1")" >"$OUT"
"$SHELL_UNDER_TEST" "$here/child"
[ ! -e "$(awk '$1 == "child-file" { print $2 }' "$OUT")" ] || echo "child-left its-file" >>"$OUT"
[ -f "$made" ] || echo "child-took the-owner's-file" >>"$OUT"
(tmp_file inner >/dev/null)
exit 7
EOF
  run_log alone env OUT="$out" SHELL_UNDER_TEST="$shell" "$shell" "$repo/bin/owner" "$name"
  assert_rc 7 "a script's own exit status under $shell"
  run="$(field run "$out")"
  made="$(field made "$out")"
  child="$(field child-file "$out")"
  [[ "$run" =~ ^$home/[0-9]+$ ]] || die "$shell: the run folder is $run, not a numbered folder in $home"
  [[ "$made" =~ ^$run/[0-9]+/made\.[A-Za-z0-9]{6}$ ]] || die "$shell: the owner's temp file is $made"
  [[ "$(field dir "$out")" =~ ^$run/[0-9]+/folder\.[A-Za-z0-9]{6}$ ]] || die "$shell: the owner's temp folder is $(field dir "$out")"
  assert_eq "$(field tools "$out")" "$run" "$shell: where tools are told to put temp files"
  assert_eq "$(field child-run "$out")" "$run" "$shell: the run folder a child uses"
  [[ "$child" =~ ^$run/[0-9]+/child\.[A-Za-z0-9]{6}$ ]] && [ "${child%/*}" != "${made%/*}" ] ||
    die "$shell: a child's temp file is $child"
  ! grep -q '^child-left\|^child-took\|^child-made' "$out" || die "$shell: $(grep '^child-left\|^child-took\|^child-made' "$out")"
  [[ "$(field exit-saw "$out")" == folder.* ]] || die "$shell: the exit work ran after the files were deleted, or not at all"
  assert_eq "$(grep -c '^exit-saw' "$out")" "1" "$shell: times the exit work ran"
  [ ! -e "${home%/*}" ] || die "$shell: the owner left $(cd "${home%/*}" && find . | tr '\n' ' ')"
}

test_tmp_run() {
  say "one run folder per command: children share it, each deletes its own files, the owner deletes the rest"
  run_case bash
  run_case /bin/bash
}

test_tmp_handed_down() {
  say "a run folder handed down is used only while it is real, under the temp root and its owner runs"
  local repo home base out="$WORK/handed.out" nest dead case root
  root="$(tmp_root)"
  repo="$(tmp_repo)"
  keep "$repo"
  home="$(tmp_home_of "$repo")"
  base="${home%/*}"
  tmp_probe "$repo" show <<'EOF'
tmp_file shown >/dev/null
printf 'run %s\n' "$BIN_TMP_RUN" >"$OUT"
EOF
  nest="$base-nest"
  litter "$nest"
  litter "$nest-link"
  mkdir -p "$nest/run"
  ln -s "$nest/run" "$nest-link"
  (exit 0) &
  dead=$!
  wait "$dead"
  run_log env OUT="$out" BIN_TMP_HOME="$home" BIN_TMP_RUN="$nest/run" BIN_TMP_OWNER="$$" "$repo/bin/show"
  assert_rc 0 "a script under a live run"
  assert_eq "$(field run "$out")" "$nest/run" "the run folder a script uses under a live run"
  [ -d "$nest/run" ] && [ -z "$(ls -A "$nest/run")" ] || die "a script under a live run left $(ls -A "$nest/run")"
  [ ! -e "$base" ] || die "a script under a live run made its own home"
  for case in "$nest/run $dead" "$nest/gone $$" "$nest-link $$" "$BIN_STUBS/test/lib $$" "$nest/run x"; do
    case "$BIN_STUBS:$case" in
      "$root"/*:"$BIN_STUBS"/*) continue ;;
    esac
    run_log env OUT="$out" BIN_TMP_HOME="$home" BIN_TMP_RUN="${case% *}" BIN_TMP_OWNER="${case##* }" "$repo/bin/show"
    assert_rc 0 "a script handed ${case% *} with owner ${case##* }"
    [[ "$(field run "$out")" =~ ^$home/[0-9]+$ ]] || die "a script used the run folder ${case% *} with owner ${case##* }"
    [ ! -e "$base" ] || die "a script that started its own run left $base"
  done
  [ -z "$(ls -A "$nest/run")" ] || die "a refused run folder was written to: $(ls -A "$nest/run")"
  [ ! -e "$nest/gone" ] || die "a missing run folder was made"
  ! compgen -G "$BIN_STUBS/test/lib/[0-9]*" >/dev/null || die "a script wrote temp files outside the temp root"
  tmp_probe "$repo" nester <<'EOF'
inner="$(tmp_dir inner)"
tmp_nest "$inner/run" "$inner/home"
"$here/show"
printf 'inner %s\nleft %s\nkept %s\n' "$inner" "$(ls -A "$inner/run")" "$(tmp_keep nested)" >>"$OUT"
EOF
  run_log alone env OUT="$out" "$repo/bin/nester"
  assert_rc 0 "a script that nests a run"
  assert_eq "$(field run "$out")" "$(field inner "$out")/run" "the run folder under a nested run"
  [[ "$(field kept "$out")" == "$(field inner "$out")"/home/kept/nested.?????? ]] ||
    die "a kept folder under a nested run went to $(field kept "$out")"
  assert_eq "$(field left "$out")" "" "what a child leaves in a nested run"
  [ ! -e "$base" ] || die "a script that nested a run left $base"
  tmp_probe "$repo" first <<'EOF'
tmp_file first >/dev/null
exec "$here/show"
EOF
  run_log alone env OUT="$out" "$repo/bin/first"
  assert_rc 0 "a script that hands over with exec"
  [ ! -e "$base" ] || die "the script a run's owner handed over to left $(cd "$base" && find . | tr '\n' ' ')"
}

test_tmp_sweep() {
  say "a new run deletes dead runs and week-old kept files, and keeps the rest"
  local repo home dead out="$WORK/sweep.out"
  repo="$(tmp_repo)"
  keep "$repo"
  home="$(tmp_home_of "$repo")"
  tmp_probe "$repo" keeper <<'EOF'
tmp_keep "$1" >"$OUT"
EOF
  (exit 0) &
  dead=$!
  wait "$dead"
  mkdir -p "$home/$dead/$dead" "$home/$$/1" "$home/kept/old" "$home/kept/new" "$home/notes"
  touch -t 200001010000 "$home/kept/old"
  expect_ok alone env OUT="$out" "$repo/bin/keeper" fixture
  [ ! -e "$home/$dead" ] || die "a dead run's folder was kept"
  [ -d "$home/$$/1" ] || die "a live run's folder was deleted"
  [ ! -e "$home/kept/old" ] || die "a kept folder over a week old was kept"
  [ -d "$home/kept/new" ] || die "a fresh kept folder was deleted"
  [ -d "$home/notes" ] || die "a folder that is no run was deleted"
  [[ "$(cat "$out")" =~ ^$home/kept/fixture\.[A-Za-z0-9]{6}$ ]] && [ -d "$(cat "$out")" ] ||
    die "a kept folder did not outlive its run: $(cat "$out")"
  assert_eq "$(cd "$home" && find . -mindepth 1 -maxdepth 1 | LC_ALL=C sort | tr '\n' ' ')" "./$$ ./kept ./notes " "what a run leaves in its home"
  rm -rf "${home%/*}"
}

test_tmp_refuses() {
  say "bin/lib/tmp.sh refuses a home it does not own and a delete outside its homes"
  local repo home base
  repo="$(tmp_repo)"
  keep "$repo"
  home="$(tmp_home_of "$repo")"
  base="${home%/*}"
  tmp_probe "$repo" make <<'EOF'
tmp_file made
EOF
  mkdir -p "$WORK/elsewhere"
  ln -s "$WORK/elsewhere" "$base"
  run_log alone "$repo/bin/make"
  assert_rc 1 "a script whose home is a link"
  grep -qxF "bin/lib/tmp.sh: $base is not a folder this user owns" "${LAST_LOG}" || die "a home planted as a link was not refused"
  [ -z "$(ls -A "$WORK/elsewhere")" ] || die "a script wrote through a planted link: $(ls -A "$WORK/elsewhere")"
  rm "$base"
  : >"$base"
  run_log alone "$repo/bin/make"
  assert_rc 1 "a script whose home is a file"
  grep -qxF "bin/lib/tmp.sh: $base is not a folder this user owns" "${LAST_LOG}" || die "a home planted as a file was not refused"
  rm "$base"
  tmp_probe "$repo" remove <<'EOF'
_tmp_remove "$1"
EOF
  mkdir -p "$WORK/precious/kept"
  for path in "$WORK/precious" "$home/../../precious" "$base" "$home//kept" /; do
    run_log alone "$repo/bin/remove" "$path"
    assert_rc 1 "deleting $path"
    grep -qxF "bin/lib/tmp.sh: refused to delete $path" "${LAST_LOG}" || die "a delete of $path was not refused"
  done
  [ -d "$WORK/precious/kept" ] || die "a refused delete deleted"
  [ ! -e "$base" ] || die "a refused delete left $base"
}

test_tmp_stop() {
  say "tmp_stop stops everything a script started, waits until it is gone and kills what stays"
  local repo shell out="$WORK/stop.out"
  repo="$(tmp_repo)"
  keep "$repo"
  tmp_home_of "$repo" >/dev/null
  tmp_probe "$repo" stopper <<'EOF'
report() {
  local pid alive=0
  while read -r pid; do
    ! kill -0 "$pid" 2>/dev/null || alive=$((alive + 1))
  done <"$OUT.pids"
  printf '%s %s %s %s\n' "$1" "$((SECONDS - began))" "$(wc -l <"$OUT.pids" | tr -d ' ')" "$alive" >>"$OUT"
}
: >"$OUT"
: >"$OUT.pids"
set -m
(
  sleep 30 &
  echo $! >>"$OUT.pids"
  wait
) &
(
  (
    sleep 30 &
    echo $! >>"$OUT.pids"
  )
  sleep 30
) &
set +m
sleep 30 &
echo $! >>"$OUT.pids"
(
  sleep 30 &
  echo $! >>"$OUT.pids"
  wait
) &
sleep 0.5
began=$SECONDS
tmp_stop 1
report asked
: >"$OUT.pids"
(
  trap "" TERM
  sleep 30 &
  echo $! >>"$OUT.pids"
  wait
) &
sleep 0.5
began=$SECONDS
tmp_stop 1
report ignored
began=$SECONDS
tmp_stop 1
report idle
EOF
  for shell in bash /bin/bash; do
    expect_ok alone env OUT="$out" "$shell" "$repo/bin/stopper"
    [[ "$(grep '^asked' "$out")" =~ ^asked\ [01]\ 4\ 0$ ]] ||
      die "$shell: programs that stop when asked (seconds, started, still running): $(grep '^asked' "$out")"
    [[ "$(grep '^ignored' "$out")" =~ ^ignored\ [123]\ 1\ 0$ ]] ||
      die "$shell: a program that ignores the stop (seconds, started, still running): $(grep '^ignored' "$out")"
    [[ "$(grep '^idle' "$out")" =~ ^idle\ [01]\ 1\ 0$ ]] ||
      die "$shell: a stop with nothing running (seconds, started, still running): $(grep '^idle' "$out")"
  done
}

stopped_clean() {
  local what="$1" sig="$2" home="$3" started="$4" pid rc=0 left
  shift 4
  litter "${home%/*}"
  export PIDS="$WORK/stopped.pids"
  rm -f "$PIDS"
  "${ALONE[@]}" perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV" "$@" >/dev/null 2>&1 &
  pid=$!
  until [ -f "$PIDS" ] && [ "$(wc -l <"$PIDS")" -ge "$started" ]; do
    kill -0 "$pid" 2>/dev/null || die "$what exited before its work started"
    sleep 0.1
  done
  [ -d "$home" ] || die "$what made no temp home at $home"
  kill "-$sig" -- "-$pid"
  wait "$pid" || rc=$?
  assert_eq "$rc" 130 "the exit of $what after SIG$sig"
  ! left="$(ps -o pid= -p "$(paste -sd, - <"$PIDS")")" ||
    die "$what returned after SIG$sig with $(printf '%s\n' "$left" | wc -l | tr -d ' ') process(es) still running"
  unset PIDS
  [ ! -e "${home%/*}" ] || die "$what left temp files after SIG$sig: $(left_in "${home%/*}")"
}

slow_to_stop() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
helper="${BASH_SOURCE[0]%/*}/../lib/tmp.sh"
if [ -f "$helper" ]; then
  . "$helper"
  tmp_file held >/dev/null
  tmp_dir held >/dev/null
  : >"$TMPDIR/a-tool-left-this"
fi
trap 'sleep 1; exit 0' TERM
sleep 60 &
printf '%s\n' "$$" "$!" "$PPID" >>"$PIDS"
wait
EOF
  chmod +x "$1"
}

killed_step() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
. "${BASH_SOURCE[0]%/*}/../lib/tmp.sh"
tmp_file held >/dev/null
tmp_dir held >/dev/null
: >"$TMPDIR/a-tool-left-this"
kill -KILL "$$"
EOF
  chmod +x "$1"
}

test_steps_stop() {
  say "a language's bin/ci cut short, or with a step killed, leaves no process and no temp file"
  local repo lang name app home stubs="$WORK/stop-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_dir "$HERE/../bin" "$repo/bin"
  mkdir -p "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$stubs/npm"
  chmod +x "$stubs/npm"
  home="$(tmp_home "$repo")"
  for lang in typescript javascript python rails rust ios shell; do
    mkdir -p "$repo/$lang"
    printf '%s\n' "$lang" >"$repo/$lang/app.txt"
    for name in format lint build test; do
      slow_to_stop "$repo/bin/_$lang/$name"
    done
    app="$(cd "$repo/$lang" && pwd)"
    stopped_clean "$lang ci" INT "$home" 12 env BIN_KNOB_STEPS=4 PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
    for name in format lint test; do
      printf '%s\n' '#!/usr/bin/env bash' 'exit 0' >"$repo/bin/_$lang/$name"
    done
    killed_step "$repo/bin/_$lang/build"
    run_log alone env PATH="$stubs:$PATH" APP_DIR="$app" FLOW_CHECKED_APP="$app" "$repo/bin/_$lang/ci"
    [ "$LAST_RC" -ne 0 ] || die "$lang ci passed with its build step killed"
    grep -qF "step 'build' failed" "${LAST_LOG}" || die "$lang ci did not report its killed build step"
    [ ! -e "${home%/*}" ] || die "$lang ci left a killed step's temp files: $(left_in "${home%/*}")"
  done
}

test_tmp_wipe_drop() {
  say "tmp_wipe deletes one checkout's home and tmp_drop deletes the homes with no checkout"
  local repo home base
  repo="$(tmp_repo)"
  keep "$repo"
  home="$(tmp_home_of "$repo")"
  base="${home%/*}"
  tmp_probe "$repo" wipe <<'EOF'
tmp_wipe "$@"
EOF
  tmp_probe "$repo" drop <<'EOF'
tmp_drop
EOF
  git -C "$repo" add -A
  git -C "$repo" commit -q -m probes
  git -C "$repo" worktree add -q -b feature "$repo/.worktrees/feature"
  git -C "$repo" worktree add -q -b landed "$repo/.worktrees/landed"
  mkdir -p "$base/main/kept/a" "$base/feature/kept/a" "$base/landed/kept/a" "$base/stray/7"
  git -C "$repo" worktree remove "$repo/.worktrees/landed"
  expect_ok alone "$repo/bin/drop"
  assert_eq "$(cd "$base" && find . -mindepth 1 -maxdepth 1 | LC_ALL=C sort | tr '\n' ' ')" "./feature ./main " "the homes tmp_drop keeps"
  [ -d "$base/main/kept/a" ] && [ -d "$base/feature/kept/a" ] || die "tmp_drop deleted a kept folder of a live checkout"
  expect_ok alone "$repo/bin/wipe" "$repo/.worktrees/feature"
  [ ! -e "$base/feature" ] || die "tmp_wipe left the home it was given"
  [ -d "$base/main/kept/a" ] || die "tmp_wipe deleted another checkout's home"
  expect_ok alone "$repo/.worktrees/feature/bin/wipe"
  [ -d "$base/main/kept/a" ] || die "tmp_wipe with no path deleted another checkout's home"
  expect_ok alone "$repo/bin/wipe"
  [ ! -e "$base" ] || die "tmp_wipe with no path left its own checkout's home"
  mkdir -p "$WORK/plain/bin"
  cp -R "$repo/bin/." "$WORK/plain/bin/"
  home="$(tmp_home_of "$WORK/plain")"
  mkdir -p "${home%/*}/stray/7"
  expect_ok alone "$WORK/plain/bin/drop"
  [ -d "${home%/*}/stray/7" ] || die "tmp_drop deleted homes where git could not list the checkouts"
  rm -rf "${home%/*}"
}
