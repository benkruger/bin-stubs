#!/usr/bin/env bash

stopped_clean() {
  local what="$1" sig="$2" home="$3" started="$4" pid rc=0 left tries=0
  shift 4
  litter "${home%/*}"
  export PIDS="$WORK/stopped.pids"
  rm -f "$PIDS"
  "${ALONE[@]}" perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV" "$@" >/dev/null 2>&1 &
  pid=$!
  until [ -f "$PIDS" ] && [ "$(wc -l <"$PIDS")" -ge "$started" ]; do
    kill -0 "$pid" 2>/dev/null || die "$what exited before its work started"
    tries=$((tries + 1))
    [ "$tries" -le 600 ] || die "$what did not start its work in 60s"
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
