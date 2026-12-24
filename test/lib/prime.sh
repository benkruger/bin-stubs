#!/usr/bin/env bash

prime_copy_command() {
  local skill="$1" from="$2" repo="$3" block
  block="$(awk '
    /^ *```bash$/ { on = 1; body = ""; next }
    /^ *```$/ { if (on && body ~ /copy-list/) printf "%s", body; on = 0; next }
    on { sub(/^   /, ""); body = body $0 "\n" }
  ' "$skill")"
  block="${block//<B>/$from}"
  block="${block//<W>\/clone/$repo}"
  printf '%s' "${block//<languages>/shell}"
}

prime_copy_tree() {
  (cd "$1" && find . -path ./.git -prune -o -type f -print | LC_ALL=C sort)
}

prime_unset_order() {
  awk '
    /^### / { on = /^### 5\. / }
    on && /config --unset/ { unset = NR }
    on && /Copy bin-stubs.s files in/ { copy = NR }
    END { print (unset && copy && unset < copy ? "before" : "after") }
  ' "$1"
}

test_prime_hooks_path() {
  say "the prime skill drops a repo's own hooks path before the hook that refuses to is copied in"
  hook_blocks "this git setting or variable" "git -C /repo config --unset core.hooksPath"
  assert_eq "$(prime_unset_order "$BIN_STUBS/.claude/skills/prime/SKILL.md")" "before" "where the skill drops the hooks path"
  printf '%s\n' "### 5. Land" "1. Copy bin-stubs's files in" "2. git config --unset core.hooksPath" >"$WORK/late-skill.md"
  assert_eq "$(prime_unset_order "$WORK/late-skill.md")" "after" "where a skill that drops it too late does so"
}

test_prime_copy() {
  say "the copy command in the prime skill gives a repo the files the list names, as shipped"
  local skill="$BIN_STUBS/.claude/skills/prime/SKILL.md" repo twin short command
  repo="$(new_repo)"
  keep "$repo"
  command="$(prime_copy_command "$skill" "$BIN_STUBS" "$repo")"
  [ -n "$command" ] || die "the prime skill holds no copy command"
  case "$command" in *'<'[A-Z]'>'*) die "the copy command names a folder the test does not fill in: $command" ;; esac
  expect_ok bash -c "$command"
  assert_eq "$(copy_list_guard "$repo")" "" "what the guards say of the files the skill's command copied"
  [ ! -e "$repo/bin/_python" ] || die "the skill's command gave a shell repo another language's scripts"

  twin="$(new_repo)"
  copy_listed "$twin" . shell
  assert_eq "$(prime_copy_tree "$repo")" "$(prime_copy_tree "$twin")" "the files the skill's command copied"
  assert_eq "$(sed 1d "$repo/tests/copy-list")" "$(sed 1d "$twin/tests/copy-list")" "the list the skill's command wrote"

  short="$(new_repo)"
  cat >"$WORK/planted-skill.md" <<'EOF'
```bash
mkdir -p "<W>/clone/tests"
"<B>/bin/copy-list" <languages> >"<W>/clone/tests/copy-list"
while IFS=$'\t' read -r sum mode group target source; do
  [ -n "$source" ] || continue
  [ "$target" != bin/ci ] || continue
  mkdir -p "<W>/clone/$(dirname "$target")"
  cp -p "<B>/$source" "<W>/clone/$target"
done <"<W>/clone/tests/copy-list"
chmod -x "<W>/clone/bin/start"
```
EOF
  expect_ok bash -c "$(prime_copy_command "$WORK/planted-skill.md" "$BIN_STUBS" "$short")"
  assert_eq "$(copy_list_guard "$short")" "$(printf 'guards: %s; prime this repo again\n' \
    "bin/ci: missing" "bin/start: not executable")" "what the guards say of a copy command that skips a file and drops a mode"
}
