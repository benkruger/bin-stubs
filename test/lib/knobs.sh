#!/usr/bin/env bash

KNOBS=(BIN_KNOB_APPS BIN_KNOB_FILES BIN_KNOB_STEPS BIN_KNOB_BATCHES BIN_KNOB_TESTS BIN_KNOB_TOOLS)

untuned() {
  local name drop=()
  for name in "${KNOBS[@]}"; do
    drop+=(-u "$name")
  done
  env "${drop[@]}" BIN_KNOBS_READ=1 "$@"
}

on_cpus() {
  local stub="$1"
  shift
  untuned PATH="$stub:$PATH" "$@"
}

most_at_once() {
  sort -n "$RUNNING.counts" | tail -n 1 | tr -d ' '
}

within() {
  local seconds="$1"
  shift
  perl -e 'my $limit = shift;
    my $pid = fork;
    die "fork: $!\n" unless defined $pid;
    if (!$pid) { setpgrp(0, 0); exec @ARGV; exit 127 }
    $SIG{ALRM} = sub { kill "KILL", -$pid; exit 142 };
    alarm $limit;
    waitpid $pid, 0;
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "$seconds" "$@"
}

counting_tool() {
  cat >"$1" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
touch "$RUNNING/$$"
sleep 0.5
find "$RUNNING" -type f | wc -l >>"$RUNNING.counts"
rm "$RUNNING/$$"
EOF
  chmod +x "$1"
}
