#!/usr/bin/env bash

export REPO_IGNORE=$'node_modules/\ndist/\nbuild/\ncoverage/'

before_section() {
  case "$1" in
    toolchain | sentinels | audit | installs | fresh | biome) ;;
    *) export CHECKED_STEPS=1 ;;
  esac
}

npm_set() { (cd "${app:?}" && npm pkg set "$@"); }

plant() {
  mkdir -p "$(dirname "${app:?}/$1")"
  printf '%s\n' "${@:2}" >"$app/$1"
}

holds() {
  local count="$1"
  shift
  expect_ok leaf "test" "$@"
  said "bin/test: coverage bar held on $count source(s)" "test $* did not hold $count source(s)"
}

untwinned() {
  local src="$1" twin="$2"
  shift 2
  expect_fail leaf "test" "$@"
  said "bin/test: no mirrored test for $src → $twin" "test passed $src, which has no twin"
}

stub_app() {
  repo="$(new_repo)"
  keep "$repo"
  stubs="$repo/.stubs"
  log="$repo/stub.log"
  app="$repo/${lang:?}"
  add_app "$app" "$lang"
  mkdir "$app/node_modules"
  printf '{ "lockfileVersion": 3, "packages": {} }\n' | tee "$app/package-lock.json" >"$app/node_modules/.package-lock.json"
  printf '{}\n' >"$app/package.json"
}

stubbed() {
  : >"$log"
  run_log env PATH="$stubs:$PATH" STUB_LOG="$log" "$@"
}

listing() {
  jq -n --arg dev "$1" '$ARGS.positional | map({(.): "1"}) | {packageManager: "npm@11.0.0", scripts: {dev: $dev}, devDependencies: add}' \
    --args "${@:2}" >"$app/package.json"
}

open_app() {
  local tool
  stub_app
  for tool in npm curl open; do
    saying "$stubs/$tool" "printf '$tool %s\\n' \"\$*\" >>\"\$STUB_LOG\""
  done
  cat >>"$stubs/npm" <<'EOF'
case "$1" in run) ;; --version) echo 11.0.0 && exit 0 ;; *) exit 0 ;; esac
for ((i = 0; i < 50 && ${STUB_SERVES:-0}; i++)); do
  ! grep -q "^open " "$STUB_LOG" || exit 0
  sleep 0.1
done
EOF
  printf '%s\n' "[ -n \"\${STUB_TAKEN:-}\" ] || grep -q '^npm run ' \"\$STUB_LOG\" || exit 7" \
    "[ -z \"\${STUB_DOWN:-}\" ]" >>"$stubs/curl"
  node --version >"$app/.nvmrc"
  listing "node dev.js" vite
}

clean_audit npm audit
