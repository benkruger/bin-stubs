#!/usr/bin/env bash

load seeds_svelte

make_stub() {
  cat >"$1/$2" <<'EOF'
#!/usr/bin/env bash
printf '%s %s\n' "$(basename "$0")" "$*" >>"$STUB_LOG"
EOF
  chmod +x "$1/$2"
}

open_repo() {
  local lang tool
  repo="$(new_repo)"
  keep "$repo"
  stubs="$repo/.stubs"
  home="$repo/.home"
  log="$repo/stub.log"
  mkdir -p "$stubs" "$home"
  for tool in npm bundle curl open; do
    make_stub "$stubs" "$tool"
  done
  server_stubs
  copy_bin "$repo"
  for lang in typescript svelte javascript rails; do
    stub_npm_install "$repo/$lang"
  done
  stub_svelte "$repo/svelte"
  for lang in typescript javascript; do
    printf '{ "packageManager": "npm@11.0.0", "devDependencies": { "vite": "8.0.0" } }\n' >"$repo/$lang/package.json"
  done
  printf '{ "packageManager": "npm@11.0.0", "devDependencies": { "svelte": "5.0.0", "vite": "8.0.0" } }\n' >"$repo/svelte/package.json"
  node --version | tee "$repo/typescript/.nvmrc" "$repo/javascript/.nvmrc" >"$repo/svelte/.nvmrc"
  printf '{}\n' >"$repo/typescript/tsconfig.json"
  printf "source 'https://rubygems.org'\n" >"$repo/rails/Gemfile"
}

listing() {
  jq -n --arg dev "$2" '$ARGS.positional | map({(.): "1"}) | {packageManager: "npm@11.0.0", scripts: {dev: $dev}, devDependencies: (add // {})}' \
    --args "${@:3}" >"$1/package.json"
}

server_stubs() {
  local tool
  for tool in npm bundle; do
    cat >>"$stubs/$tool" <<'EOF'
case "$1" in run | exec) ;; --version) echo 11.0.0 && exit 0 ;; *) exit 0 ;; esac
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
  run_log env PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" "$lang" "$@"
  assert_rc 1 "bin/open that should say $want"
  grep -qxF "bin/open: $want" "${LAST_LOG}" || die "bin/open did not say: $want"
  ! grep -qE "^(npm run|bundle exec rails|open) " "$log" || die "bin/open went on after it said: $want"
}

port_taken() {
  STUB_TAKEN=1 not_opened "port 4001 is in use; stop the program there, or give this one another port with --port" "$@"
}

server_ended() {
  local asked
  : >"$log"
  run_log env STUB_DOWN=1 PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" "$1"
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
  run_log env STUB_SERVES="$serves" PATH="$stubs:$PATH" HOME="$home" STUB_LOG="$log" "$repo/bin/open" typescript "$@"
  assert_rc 0 "bin/open that should run $want"
  grep -qxF "npm run dev -- $want" "$log" || die "bin/open ran $(cat "$log") in place of $want"
  [ -z "$page" ] || grep -qxF "open $page" "$log" || die "bin/open never opened $page"
}
