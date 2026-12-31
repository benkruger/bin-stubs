#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../../harness/suite.sh"

not_opened() {
  local want="$1"
  shift
  stubbed "$app/bin/open" "$@"
  assert_rc 1 "bin/open that should say $want"
  grep -qxF "bin/open: $want" "${LAST_LOG}" || die "bin/open did not say: $want"
  ! grep -qE "^(npm run|open) " "$log" || die "bin/open went on after it said: $want"
}

port_taken() {
  STUB_TAKEN=1 not_opened "port 4001 is in use; stop the program there, or give this one another port with --port" "$@"
}

server_ended() {
  local asked
  stubbed STUB_DOWN=1 "$app/bin/open"
  sleep 0.7
  asked="$(grep -c "^curl " "$log" || true)"
  sleep 1.2
  assert_eq "$(grep -c "^curl " "$log" || true)" "$asked" "how often bin/open asks for the page of a server that ended"
}

opened() {
  local want="$1" page="$2" serves=0
  shift 2
  [ -z "$page" ] || serves=1
  stubbed STUB_SERVES="$serves" "$app/bin/open" "$@"
  assert_rc 0 "bin/open that should run $want"
  grep -qxF "npm run dev -- $want" "$log" || die "bin/open ran $(cat "$log") in place of $want"
  [ -z "$page" ] || grep -qxF "open $page" "$log" || die "bin/open never opened $page"
}

more_scripts() {
  jq ".scripts += $1" "$app/package.json" >"$WORK/pages.json"
  mv "$WORK/pages.json" "$app/package.json"
}

test_open_servers() {
  say "bin/open gives each dev server its own words for 127.0.0.1 and refuses one it does not know"
  local app log name
  open_app
  for name in vite astro nuxt @angular/cli webpack-dev-server parcel @rsbuild/core @rspack/cli gatsby @vue/cli-service vitepress; do
    listing "node dev.js" "$name" typescript
    opened "--host 127.0.0.1 --open --port 4000" "" --port 4000
  done
  for name in vite "node_modules/.bin/vite dev" "cross-env NODE_ENV=x astro dev" "ng serve" "webpack serve" "vue-cli-service serve"; do
    listing "$name" next vite
    opened "--host 127.0.0.1 --open" ""
  done
  listing "node dev.js" next vite
  opened "--host 127.0.0.1 --open" ""
  listing "npm run build && node dev.js" vite
  more_scripts '{build: "vite build"}'
  opened "--host 127.0.0.1 --open" ""
  listing "node server.js" typescript
  stubbed "$app/bin/open"
  assert_rc 1 "bin/open on an app that lists no dev server"
  grep -q "^bin/open: package.json lists no dev server bin/open can keep to 127.0.0.1" "${LAST_LOG}" ||
    die "bin/open did not name the missing dev server"
  ! grep -q "npm run dev" "$log" || die "bin/open started a server that listens on every network"
}

test_open_next() {
  say "bin/open gives Next its host and port, and opens the page itself"
  local app
  open_app
  listing "PORT=4005 next dev" next
  PORT=4001 opened "--hostname 127.0.0.1" http://127.0.0.1:4005
  opened "--hostname 127.0.0.1 -p 4002" http://127.0.0.1:4002 -p 4002
  server_ended
  listing "next dev" next vite
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  PORT=4001 opened "--hostname 127.0.0.1 --port 4001" http://127.0.0.1:4001
  opened "--hostname 127.0.0.1 -p 4002" http://127.0.0.1:4002 -p 4002
  opened "--hostname 127.0.0.1 --port=4003" http://127.0.0.1:4003 --port=4003
  listing "next dev --port 4004" next
  opened "--hostname 127.0.0.1" http://127.0.0.1:4004
  listing "PORT=\${PORT:-4007} next dev" next
  opened "--hostname 127.0.0.1" http://127.0.0.1:4007
  PORT=4001 opened "--hostname 127.0.0.1" http://127.0.0.1:4001
  listing "mkdir -p .cache && next dev" next
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  listing "next dev" next
  PORT=4001 port_taken
  port_taken --port 4001
}

test_scripts_not_opened() {
  say "bin/open refuses a dev script that does not end with its server"
  local app script
  open_app
  for script in "next dev & node worker.js" "concurrently 'next dev' 'node worker.js'" \
    "npm run pages" "run-p pages worker" "npm-run-all --parallel npm:pages worker"; do
    listing "$script" next
    more_scripts '{pages: "next dev", worker: "node worker.js"}'
    not_opened "the dev script does not end with its server, so the server would not get 127.0.0.1 and could listen on every network; put the server in the last command"
  done
}

run_tests test_open_servers test_open_next test_scripts_not_opened
