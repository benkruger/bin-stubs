#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load open

scripts_not_opened() {
  local script
  for script in "next dev & node worker.js" "concurrently 'next dev' 'node worker.js'" \
    "npm run pages" "run-p pages worker" "npm-run-all --parallel npm:pages worker"; do
    listing "$app" "$script" next
    jq '.scripts += {pages: "next dev", worker: "node worker.js"}' "$app/package.json" >"$WORK/pages.json"
    mv "$WORK/pages.json" "$app/package.json"
    not_opened "the dev script does not end with its server, so the server would not get 127.0.0.1 and could listen on every network; put the server in the last command" typescript
  done
}

test_open_servers() {
  say "bin/open gives each dev server its own words for 127.0.0.1 and refuses one it does not know"
  local repo stubs home log app name
  open_repo
  app="$repo/typescript"
  for name in vite astro nuxt @angular/cli webpack-dev-server parcel @rsbuild/core @rspack/cli gatsby @vue/cli-service vitepress; do
    listing "$app" "node dev.js" "$name" typescript
    opened "--host 127.0.0.1 --open --port 4000" "" --port 4000
  done
  for name in vite "node_modules/.bin/vite dev" "cross-env NODE_ENV=x astro dev" "ng serve" "webpack serve" "vue-cli-service serve"; do
    listing "$app" "$name" next vite
    opened "--host 127.0.0.1 --open" ""
  done
  listing "$app" "node dev.js" next vite
  opened "--host 127.0.0.1 --open" ""
  listing "$app" "PORT=4005 next dev" next
  PORT=4001 opened "--hostname 127.0.0.1" http://127.0.0.1:4005
  opened "--hostname 127.0.0.1 -p 4002" http://127.0.0.1:4002 -p 4002
  server_ended typescript
  listing "$app" "next dev" next vite
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  PORT=4001 opened "--hostname 127.0.0.1 --port 4001" http://127.0.0.1:4001
  opened "--hostname 127.0.0.1 -p 4002" http://127.0.0.1:4002 -p 4002
  opened "--hostname 127.0.0.1 --port=4003" http://127.0.0.1:4003 --port=4003
  listing "$app" "next dev --port 4004" next
  opened "--hostname 127.0.0.1" http://127.0.0.1:4004
  listing "$app" "PORT=\${PORT:-4007} next dev" next
  opened "--hostname 127.0.0.1" http://127.0.0.1:4007
  PORT=4001 opened "--hostname 127.0.0.1" http://127.0.0.1:4001
  listing "$app" "mkdir -p .cache && next dev" next
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  listing "$app" "next dev" next
  PORT=4001 port_taken typescript
  port_taken typescript --port 4001
  scripts_not_opened
  listing "$app" "npm run build && node dev.js" vite
  jq '.scripts.build = "vite build"' "$app/package.json" >"$WORK/pages.json"
  mv "$WORK/pages.json" "$app/package.json"
  opened "--host 127.0.0.1 --open" ""
  listing "$app" "node server.js" typescript
  : >"$log"
  run_log env PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" typescript
  assert_rc 1 "bin/open on an app that lists no dev server"
  grep -q "^bin/open: package.json lists no dev server bin/open can keep to 127.0.0.1" "${LAST_LOG}" ||
    die "bin/open did not name the missing dev server"
  ! grep -q "npm run dev" "$log" || die "bin/open started a server that listens on every network"
  mkdir "$repo/shared"
  listing "$repo/shared" "" next
  export FLOW_CHECKED_APP="$app" FLOW_PACKAGES_HOME="$repo/shared"
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  unset FLOW_CHECKED_APP FLOW_PACKAGES_HOME
}

run_tests test_open_servers
