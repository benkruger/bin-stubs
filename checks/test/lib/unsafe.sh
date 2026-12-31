#!/usr/bin/env bash

load language seeds

section_unsafe() {
  local lang="$1" app tool name real stubs="$WORK/unsafe-stubs" run words
  committed_app
  case "$lang" in
    python) tool=uv name="uv audit" ;;
    rust) tool=cargo name="cargo audit" ;;
    rails) tool=bundle name="bundler-audit" ;;
  esac
  real="$(command -v "$tool")"
  mkdir -p "$stubs"
  cat >"$stubs/$tool" <<EOF
#!/usr/bin/env bash
case " \$* " in
  " audit "* | *" bundler-audit "*)
    echo "1 vulnerability found!"
    exit 1
    ;;
esac
exec "$real" "\$@"
EOF
  chmod +x "$stubs/$tool"
  for run in ci "ci again" "ci --changed"; do
    [ "$run" != "ci --changed" ] || printf '\nMore.\n' >>"$app/README.md"
    read -r -a words <<<"${run% again}"
    PATH="$stubs:$PATH" expect_fail leaf "$app" "$lang" "${words[@]}"
    grep -qxF "bin/ci: gate RED (main) — $name found an unsafe package (above)." "${LAST_LOG}" ||
      die "$lang bin/${words[*]} passed an unsafe package"
  done
}
