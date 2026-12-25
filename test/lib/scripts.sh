#!/usr/bin/env bash

script_findings() {
  local root="$1" list="$WORK/script-files" path first hit bare own
  bare="(\\\$\\(|\`)[[:space:]]*mk[t]emp([[:space:]][^)\`]*)?[[:space:]]*(\\)|\`)"
  own="(^|[^A-Za-z0-9_])(mk[t]emp|TMP[D]IR)([^A-Za-z0-9_]|\$)"
  own+="|(^|[[:space:]\"'=(:<>[-])(/private|/var)?/t[m]p(/|[^A-Za-z0-9_.-]|\$)"
  own+="|(^|[^A-Za-z0-9_])trap[[:space:]].*[[:space:]]EX[I]T([^A-Za-z0-9_]|\$)"
  if ! git -C "$root" ls-files -z --cached --others --exclude-standard >"$list"; then
    echo "git could not list the repo's files"
    return 0
  fi
  while IFS= read -r -d '' path; do
    if [ ! -f "$root/$path" ] || [ -L "$root/$path" ]; then
      continue
    fi
    first=""
    IFS= read -r first <"$root/$path" || true
    case "$first" in
      "#!/usr/bin/env bash") ;;
      "#!"*)
        echo "$path: shebang is $first"
        continue
        ;;
      *) continue ;;
    esac
    case "$path" in
      bin/lib/tmp.sh) ;;
      test/*)
        hit="$(grep -nE "$bare" "$root/$path" | grep -v XXXXXX | head -n 1 | cut -d: -f1)" || true
        [ -z "$hit" ] || echo "$path:$hit: a temp file made with no template lands outside the run folder on macOS"
        ;;
      *)
        hit="$(grep -nE "$own" "$root/$path" | head -n 1 | cut -d: -f1)" || true
        [ -z "$hit" ] || echo "$path:$hit: handles a temp file itself; take temp files and exit work from bin/lib/tmp.sh"
        ;;
    esac
  done <"$list"
}

test_script_rules() {
  say "every script here is bash and takes its temp files from bin/lib/tmp.sh"
  local repo found maker=mktemp form
  found="$(script_findings "$BIN_STUBS")"
  [ -z "$found" ] || die "$found"
  repo="$(new_repo)"
  keep "$repo"
  mkdir -p "$repo/test" "$repo/bin/lib"
  cp "$BIN_STUBS/bin/lib/tmp.sh" "$repo/bin/lib/tmp.sh"
  echo "one" >"$repo/bin/tool"
  assert_eq "$(script_findings "$repo")" "" "a repo of clean scripts"
  mkdir -p "$WORK/git-all"
  cat >"$WORK/git-all/git" <<EOF
#!/usr/bin/env bash
for arg in "\$@"; do
  [ "\$arg" != ls-files ] || exit 128
done
exec "$(command -v git)" "\$@"
EOF
  chmod +x "$WORK/git-all/git"
  found="$(
    PATH="$WORK/git-all:$PATH"
    script_findings "$repo" 2>/dev/null
  )"
  assert_eq "$found" "git could not list the repo's files" "a repo listing that failed"
  printf '#!/bin/sh\necho posix\n' >"$repo/bin/posix"
  assert_eq "$(script_findings "$repo")" "bin/posix: shebang is #!/bin/sh" "a script that is not bash"
  rm "$repo/bin/posix"
  for form in "\$($maker)" "\$($maker -t probe)" "\$( $maker -q )" "\`$maker -d\`"; do
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "log=\"$form\"" "rm -rf \"\$log\"" >"$repo/test/scratch"
    assert_eq "$(script_findings "$repo")" \
      "test/scratch:3: a temp file made with no template lands outside the run folder on macOS" \
      "a test script whose temp file has no template: $form"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "log=\"\$($maker -t probe.XXXXXX)\"" "rm -f \"\$log\"" \
    >"$repo/test/scratch"
  assert_eq "$(script_findings "$repo")" "" "a test script whose temp file has a template"
  rm "$repo/test/scratch"
  for form in "log=\"\$($maker -t probe.XXXXXX)\"" "log=\"\${TMPDIR:-.}/probe\"" "log=/tmp/probe" "log=\"/private/tmp/probe\"" \
    "echo hi >/tmp/probe" "trap 'rm -f probe' EXIT"; do
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' "$form" >"$repo/bin/scratch"
    assert_eq "$(script_findings "$repo")" \
      "bin/scratch:3: handles a temp file itself; take temp files and exit work from bin/lib/tmp.sh" \
      "a script that handles a temp file itself: $form"
  done
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\$0\")/lib/tmp.sh\"" "log=\"\$(tmp_file probe)\"" \
    "cache=\"\$PWD/tmp/cache\"" "trap 'exit 130' INT TERM" "echo \"\$log \$cache\"" >"$repo/bin/scratch"
  assert_eq "$(script_findings "$repo")" "" "a script that takes its temp files from the helper"
  rm "$repo/bin/scratch"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/harness.sh\"" 'start_work' \
    "mktemp \"\${TMPDIR:?}/tool.XXXXXX\" >/dev/null" >"$WORK/leaves-tmp"
  chmod +x "$WORK/leaves-tmp"
  in_run "$WORK/work-tmp" expect_ok "$WORK/leaves-tmp"
  [ -z "$(left_in "$WORK/work-tmp")" ] || die "a test's tool left temp files: $(left_in "$WORK/work-tmp")"
}
