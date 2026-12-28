#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../lib/suite.sh"
load twins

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

silent_server() {
  local tries=0
  perl -MIO::Socket::INET -e '
    my $server = IO::Socket::INET->new(LocalAddr => "127.0.0.1", Listen => 50) or die "listen: $!\n";
    open my $out, ">", "$ARGV[0].new" or die "$ARGV[0]: $!\n";
    print $out $server->sockport;
    close $out;
    rename "$ARGV[0].new", $ARGV[0];
    alarm 300;
    my @held;
    while (my $client = $server->accept) { push @held, $client }' "$WORK/silent-port" >/dev/null 2>&1 &
  SILENT_PID=$!
  until [ -s "$WORK/silent-port" ]; do
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || die "the silent server did not start"
    sleep 0.1
  done
  SILENT_URL="http://127.0.0.1:$(<"$WORK/silent-port")/"
}

test_dependencies_silent() {
  say "bin/dependencies stops waiting on a server that never answers"
  local repo rc=0 stubs="$WORK/silent-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/api" "$stubs"
  printf '[package]\nname = "api"\nversion = "0.1.0"\nedition = "2021"\n' >"$repo/api/Cargo.toml"
  silent_server
  cat >"$stubs/cargo" <<EOF
#!/usr/bin/env bash
[ "\$1" != metadata ] || exec echo '{"packages":[]}'
echo "npm waits \$(npm config get fetch-timeout)ms, then retries \$(npm config get fetch-retries) time(s)"
echo "Bundler retries \$BUNDLE_RETRY time(s)"
git ls-remote "${SILENT_URL}pack.git"
EOF
  chmod +x "$stubs/cargo"
  LAST_LOG="$WORK/silent-dependencies"
  within 100 env PATH="$stubs:$PATH" "$repo/bin/dependencies" >"${LAST_LOG}" 2>&1 || rc=$?
  kill "$SILENT_PID"
  assert_eq "$rc" 1 "bin/dependencies with a git server that never answers"
  grep -q "Operation too slow" "${LAST_LOG}" || die "bin/dependencies did not say git's server was too slow"
  grep -qxF "npm waits 120000ms, then retries 1 time(s)" "${LAST_LOG}" || die "bin/dependencies left npm its own long wait"
  grep -qxF "Bundler retries 0 time(s)" "${LAST_LOG}" || die "bin/dependencies left Bundler its own long wait"
}

test_wrapper_dependencies() { wrapper_case dependencies; }

run_tests test_wrapper_dependencies test_dependencies_silent
