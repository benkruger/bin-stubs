#!/usr/bin/env bash

export COMMENT_FOUND="a comment"
export SKIP_FOUND="a test that does not run"

found_lines() {
  sed -nE "s#^guards: ($1:[0-9]+): $2.*#\1#p" "${LAST_LOG}" | sort -u -t: -k1,1 -k2,2n | sed "s#^$1:##" | tr '\n' ' ' |
    sed 's/ $//'
}

assert_found() {
  assert_eq "$(found_lines "$1" "$2")" "$3" "the lines of $1 reported as: $2"
}

forms_repo() {
  repo="$(bare_guards)"
  keep "$repo"
}

unignored() {
  run_log "$1/tests/guards"
  sed -n 's/^guards: \.gitignore does not ignore \([^ ]*\).*/\1/p' "${LAST_LOG}" | tr '\n' ' '
}

jsx_forms() {
  sed -e "s,@,/,g" >"$1/Page.js" <<'EOF'
export const Page = () => <p>See https://example.com and it's fine</p>;
export const less = (a, b) => a < b && b / 2 > 1;
export const Link = () => <a href="https://example.com">home</a>;
export const slash = (ok, x) => (/\/\/ it's/.test(x) ? half(ok) / 2 / 1 : 0);
@@ flagged
EOF
  cp "$1/Page.js" "$1/Page.jsx"
  cp "$1/Page.js" "$1/Page.mjs"
  cp "$1/Page.js" "$1/Page.tsx"
  sed -e "s,@,/,g" >"$1/Pick.tsx" <<'EOF'
const same = <T,>(v: T) => v;
export const Pair = () => (
  <Select
    @@ flagged
    options={o}
    link="https://example.com"
    @* flagged *@
  >
    It's https://example.com
  </Select>
);
export const Icon = () => (
  <path
    d="M0 0
      L1 1"
    fill="none"
    @@ flagged
    stroke={same(1)}
  />
);
EOF
}

bare_guards() {
  local repo
  repo="$(new_repo)"
  copy_listed "$repo" '^(tests/(guards$|lib/)|bin/lib/(tmp\.sh|cpus\.sh|newest\.sh|(ranges|toml)\.pl)$)'
  printf '%s\n' "$repo"
}

plant() {
  mkdir -p "$(dirname "$1")"
  printf '%s\n' "${@:2}" >"$1"
}

finds() {
  local tool="$1" file="$2" want="$3"
  assert_eq "$(perl "$BIN_STUBS/tests/lib/$tool.pl" "$file" | sed "s|^$file:||" | tr '\n' ' ')" "$want" "what $tool.pl finds in ${file##*/}"
}
