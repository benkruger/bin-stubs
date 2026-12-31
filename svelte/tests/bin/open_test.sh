#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../harness/suite.sh
. "$(dirname "${BASH_SOURCE[0]}")/../harness/suite.sh"
load apps

test_open() {
  say "svelte bin/open"
  local app log
  open_app
  stubbed "$app/bin/open"
  assert_rc 0 "svelte bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "svelte bin/open ran the wrong command"
}

test_open_real() {
  say "bin/open starts a real app on 127.0.0.1, its page loads and the browser is sent to it"
  local app port stubs="$WORK/no-window" name
  committed_app
  npm_set scripts.dev=vite
  plant vite.config.js 'import { svelte } from "@sveltejs/vite-plugin-svelte";' 'import { defineConfig } from "vite";' '' \
    'export default defineConfig({ plugins: [svelte()] });'
  plant index.html '<!doctype html>' '<html lang="en">' '  <head><title>Opened</title></head>' \
    '  <body><script type="module" src="/src/main.js"></script></body>' '</html>'
  plant src/main.js 'import { mount } from "svelte";' 'import Add from "./Add.svelte";' '' \
    'mount(Add, { target: document.body, props: { a: 1, b: 2 } });'
  for name in open xdg-open osascript; do
    saying "$stubs/$name" "echo window >>\"$WORK/windows\""
  done
  printf '%s\n' "require(\"node:fs\").writeFileSync(\"$WORK/opened\", process.argv.at(-1));" >"$WORK/browser.js"
  port="$(node -e 'const s = require("node:net").createServer().listen(0, "127.0.0.1", () => {
    console.log(s.address().port);
    s.close();
  });')"
  cat >"$WORK/visit" <<EOF
#!/usr/bin/env bash
set -euo pipefail
trap 'trap "" TERM; kill 0; wait' EXIT
page="http://127.0.0.1:$port"
tail -f /dev/null | "$app/bin/open" --port "$port" --strictPort &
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
  BROWSER="$WORK/browser.js" PATH="$stubs:$PATH" expect_ok "${OWN_GROUP[@]}" bash "$WORK/visit"
  grep -q "<title>Opened</title>" "$WORK/page.html" || die "bin/open served another page"
  grep -q "/src/Add.svelte" "$WORK/main.js" || die "bin/open did not serve the app's script"
  grep -q "svelte[/_]internal" "$WORK/add.js" || die "bin/open did not compile the app's component"
  assert_eq "$(cat "$WORK/opened")" "http://127.0.0.1:$port/" "the page bin/open sent the browser to"
  [ ! -e "$WORK/windows" ] || die "the test opened a browser window"
  ! curl -s -o /dev/null "http://127.0.0.1:$port/" || die "the server still runs after the test"
}

run_tests test_open test_open_real
