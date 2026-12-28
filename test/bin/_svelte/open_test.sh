#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load language open

test_open_svelte() {
  say "svelte bin/open"
  local repo stubs home log
  open_repo
  run_log env PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" svelte
  assert_rc 0 "svelte bin/open"
  grep -qx "npm run dev -- --host 127.0.0.1 --open" "$log" || die "svelte bin/open ran the wrong command"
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

run_tests test_open_svelte test_open_real
