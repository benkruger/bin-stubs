#!/usr/bin/env bash

listing() {
  jq -n --arg dev "$2" '$ARGS.positional | map({(.): "1"}) | {scripts: {dev: $dev}, devDependencies: (add // {})}' \
    --args "${@:3}" >"$1/package.json"
}

server_stubs() {
  local tool
  for tool in npm bundle; do
    cat >>"$stubs/$tool" <<'EOF'
case "$1" in run | exec) ;; *) exit 0 ;; esac
for ((i = 0; i < 50 && ${STUB_SERVES:-0}; i++)); do
  ! grep -q "^open " "$STUB_LOG" || exit 0
  sleep 0.1
done
EOF
  done
  printf '%s\n' "[ -n \"\${STUB_TAKEN:-}\" ] || grep -qE '^(npm run|bundle exec rails) ' \"\$STUB_LOG\" || exit 7" \
    "[ -z \"\${STUB_DOWN:-}\" ]" >>"$stubs/curl"
}

not_opened() {
  local want="$1" lang="$2"
  shift 2
  : >"$log"
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" "$lang" "$@"
  assert_rc 1 "bin/open that should say $want"
  grep -qxF "bin/open: $want" "${LAST_LOG}" || die "bin/open did not say: $want"
  ! grep -qE "^(npm run|bundle exec rails|open) " "$log" || die "bin/open went on after it said: $want"
}

port_taken() {
  STUB_TAKEN=1 not_opened "port 4001 is in use; stop the program there, or give this one another port with --port" "$@"
}

scripts_not_opened() {
  local script
  for script in "next dev & node worker.js" "next dev | tee log" "next dev &" "(next dev)" "concurrently 'next dev' 'node worker.js'" \
    "npm run pages" "run-p pages worker" "npm-run-all --parallel npm:pages worker"; do
    listing "$app" "$script" next
    jq '.scripts += {pages: "next dev", worker: "node worker.js"}' "$app/package.json" >"$WORK/pages.json"
    mv "$WORK/pages.json" "$app/package.json"
    not_opened "the dev script does not end with its server, so the server would not get 127.0.0.1 and could listen on every network; put the server in the last command, after -- when npm run starts it" typescript
  done
}

server_ended() {
  local asked
  : >"$log"
  run_log env CI=1 STUB_DOWN=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" "$1"
  sleep 0.7
  asked="$(grep -c "^curl " "$log" || true)"
  sleep 1.2
  assert_eq "$(grep -c "^curl " "$log" || true)" "$asked" "how often bin/open asks for the page of a server that ended"
}

opened() {
  local want="$1" page="$2" serves=0
  shift 2
  : >"$log"
  [ -z "$page" ] || serves=1
  run_log env CI=1 STUB_SERVES="$serves" PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" typescript "$@"
  assert_rc 0 "bin/open that should run $want"
  grep -qxF "npm run dev -- $want" "$log" || die "bin/open ran $(cat "$log") in place of $want"
  [ -z "$page" ] || grep -qxF "open $page" "$log" || die "bin/open never opened $page"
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
  listing "$app" "cross-env PORT=4006 node_modules/.bin/next dev" next vite
  opened "--hostname 127.0.0.1" http://127.0.0.1:4006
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
  listing "$app" "next dev -p \$PORT" next
  opened "--hostname 127.0.0.1" http://127.0.0.1:3000
  listing "$app" "next dev -p \$(pick-port)" next
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  listing "$app" "PORT=4008 node api.js & next dev" next
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  listing "$app" "mkdir -p .cache && next dev" next
  opened "--hostname 127.0.0.1 --port 3000" http://127.0.0.1:3000
  listing "$app" "PORT=4009 npm run pages --" next
  jq '.scripts.pages = "next dev"' "$app/package.json" >"$WORK/pages.json"
  mv "$WORK/pages.json" "$app/package.json"
  opened "--hostname 127.0.0.1" http://127.0.0.1:4009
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
  run_log env CI=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" typescript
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

test_open_real() {
  say "bin/open starts a real app on 127.0.0.1, its page loads and the browser is sent to it"
  local lang=svelte repo app port stubs="$WORK/no-window" name
  committed_app
  (cd "$app" && npm pkg set scripts.dev=vite)
  printf '%s\n' 'import { svelte } from "@sveltejs/vite-plugin-svelte";' 'import { defineConfig } from "vite";' '' \
    'export default defineConfig({ plugins: [svelte()] });' >"$app/vite.config.js"
  printf '%s\n' '<!doctype html>' '<html lang="en">' '  <head><title>Opened</title></head>' \
    '  <body><script type="module" src="/src/main.js"></script></body>' '</html>' >"$app/index.html"
  printf '%s\n' 'import { mount } from "svelte";' 'import Add from "./Add.svelte";' '' \
    'mount(Add, { target: document.body, props: { a: 1, b: 2 } });' >"$app/src/main.js"
  mkdir "$stubs"
  printf '%s\n' '#!/usr/bin/env bash' "echo window >>\"$WORK/windows\"" >"$stubs/open"
  chmod +x "$stubs/open"
  for name in xdg-open osascript; do
    cp "$stubs/open" "$stubs/$name"
  done
  printf '%s\n' "require(\"node:fs\").writeFileSync(\"$WORK/opened\", process.argv.at(-1));" >"$WORK/browser.js"
  port="$(node -e 'const s = require("node:net").createServer().listen(0, "127.0.0.1", () => {
    console.log(s.address().port);
    s.close();
  });')"
  cat >"$WORK/visit" <<EOF
#!/usr/bin/env bash
set -euo pipefail
. "$BIN_STUBS/bin/lib/tmp.sh"
tmp_on_exit 'tmp_stop 5'
trap 'exit 130' INT TERM
page="http://127.0.0.1:$port"
tail -f /dev/null | "$repo/bin/open" "$lang" --port "$port" --strictPort &
for ((i = 0; i < 150; i++)); do
  if curl -sf "\$page/" >"$WORK/page.html" && [ -s "$WORK/opened" ]; then
    curl -sf "\$page/src/main.js" >"$WORK/main.js"
    curl -sf "\$page/src/Add.svelte" >"$WORK/add.js"
    exit 0
  fi
  sleep 0.2
done
echo "the page never loaded"
exit 1
EOF
  BROWSER="$WORK/browser.js" PATH="$stubs:$PATH" expect_ok bash "$WORK/visit"
  grep -q "<title>Opened</title>" "$WORK/page.html" || die "bin/open served another page"
  grep -q "/src/Add.svelte" "$WORK/main.js" || die "bin/open did not serve the app's script"
  grep -q "svelte[/_]internal" "$WORK/add.js" || die "bin/open did not compile the app's component"
  assert_eq "$(cat "$WORK/opened")" "http://127.0.0.1:$port/" "the page bin/open sent the browser to"
  [ ! -e "$WORK/windows" ] || die "the test opened a browser window"
  ! curl -s -o /dev/null "http://127.0.0.1:$port/" || die "the server still runs after the test"
}
