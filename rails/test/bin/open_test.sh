#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"

taken() {
  stubbed STUB_TAKEN=1 "$@"
  assert_rc 1 "rails bin/open on a port in use"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/open: port 4001 is in use; stop the program there, or give this one another port with --port" "what rails bin/open says"
  ! grep -qE "^(bundle exec rails|open) " "$log" || die "rails bin/open went on after it said the port is in use"
}

test_open_rails() {
  say "rails bin/open"
  local app stubs log asked
  stub_app bundle curl open
  cat >>"$stubs/bundle" <<'EOF'
[ "$1" = exec ] || exit 0
for ((i = 0; i < 50 && ${STUB_SERVES:-0}; i++)); do
  ! grep -q "^open " "$STUB_LOG" || exit 0
  sleep 0.1
done
EOF
  printf '%s\n' "[ -n \"\${STUB_TAKEN:-}\" ] || grep -q '^bundle exec rails ' \"\$STUB_LOG\" || exit 7" \
    "[ -z \"\${STUB_DOWN:-}\" ]" >>"$stubs/curl"
  stubbed STUB_SERVES=1 PORT=4001 "$app/bin/open"
  assert_rc 0 "rails bin/open"
  grep -qx "bundle exec rails server -b 127.0.0.1 -p 4001" "$log" || die "rails bin/open ran the wrong command"
  grep -qx "open http://127.0.0.1:4001" "$log" || die "rails bin/open never opened the browser"
  stubbed STUB_DOWN=1 "$app/bin/open"
  sleep 0.7
  asked="$(grep -c "^curl " "$log" || true)"
  sleep 1.2
  assert_eq "$(grep -c "^curl " "$log" || true)" "$asked" "how often bin/open asks for the page of a server that ended"
  taken PORT=4001 "$app/bin/open"
  taken "$app/bin/open" --port 4001
  taken "$app/bin/open" --port=4001
}

run_tests test_open_rails
