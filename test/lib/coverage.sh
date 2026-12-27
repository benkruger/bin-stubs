#!/usr/bin/env bash

mark_script() {
  local repo="$1" points="$2" path="$3" id="$4"
  cp "$repo/$path" "$points/$id.sh"
  if [ "${path%.pl}" != "$path" ]; then
    LC_ALL=C perl "$HERE/lib/mark.pl" perl "$id" "$points" "$path" >"$repo/$path"
    return
  fi
  shfmt --to-json <"$points/$id.sh" | jq -r '
    def first_of($kind):
      if length > 0 then {kind: $kind, from: .[0].Pos.Offset, to: .[0].End.Offset, line: .[0].Pos.Line} else empty end;
    def word: if (.Parts | length) == 1 then .Parts[0].Value // "" else "" end;
    def programs:
      . as $args | [range(length) | select($args[.] | word | test("^(.*/)?perl$"))][0] as $perl
      | if $perl == null then empty else
          range($perl + 1; length - 1) | select($args[.] | word | test("^-[A-Za-z0-9]*e$")) | $args[. + 1].Parts[0]
          | {kind: (if .Type == "SglQuoted" then "perl" else "unquoted" end), from: (.Pos.Offset + 1), to: (.End.Offset - 1),
              line: .Pos.Line}
        end;
    def text: [.. | objects | select(.Type? == "Lit" or .Type? == "SglQuoted") | .Value // ""] | add // "";
    def program_at($args; $takes):
      if . >= ($args | length) then empty
      elif ($args[.] | text | startswith("-")) and ($args[.].Parts | length) > 0 then
        . + 1 + ($takes[$args[.] | text] // 0) | program_at($args; $takes)
      else . end;
    def filters($tool; $takes; $marks):
      . as $args | [range(length) | select($args[.] | word == $tool)][0] as $at
      | if $at == null then empty else
          ($at + 1 | program_at($args; $takes)) as $program | $args[$program] | (.Parts | length) as $parts | .Parts[0]
          | if $parts == 1 and .Type == "SglQuoted" then
              {kind: $tool, from: (.Pos.Offset + 1), to: (.End.Offset - 1), line: .Pos.Line},
              ($args[$at] | {kind: ($tool + "word"), from: .Pos.Offset, to: .End.Offset, line: .Pos.Line})
            elif $args[$program] | text | test($marks) then {kind: "unquoted", from: .Pos.Offset, to: .End.Offset, line: .Pos.Line}
            else empty end
        end;
    def inside($kind): {kind: $kind, from: (.Pos.Offset + 1), to: (.End.Offset - 1), line: .Pos.Line};
    def snippets($tool; $flag; $kind):
      . as $args | [range(length) | select($args[.] | word == $tool)][0] as $at
      | if $at == null then empty else
          range($at + 1; length - 1) | select($args[.] | word == $flag) | $args[. + 1].Parts[]
          | if .Type == "SglQuoted" then inside($kind) elif .Type == "DblQuoted" and all(.Parts[]?; .Type == "ParamExp") then empty
            else {kind: "unquoted", from: .Pos.Offset, to: .End.Offset, line: .Pos.Line} end
        end;
    def heredocs:
      . as $stmt | .Redirs[]? | select(.Hdoc)
      | {kind: {JS: "node", PY: "python", RB: "ruby", RUBY: "ruby", PERL: "perl"}[.Word | word], from: .Hdoc.Pos.Offset,
          to: .Hdoc.End.Offset, line: .Hdoc.Pos.Line}
      | if .kind == null and ($stmt.Cmd.Args[0] | word) != "cat" then .kind = "unnamed" else . end | select(.kind);
    [.. | objects
      | heredocs, (select(.Type? == "SglQuoted" and (.Value // "" | test("\\bconst [A-Za-z{\\[]"))) | inside("node")),
        (if .Type? == "FuncDecl" then ([.Body.Cmd.Stmts // [.Body]][0] | first_of("function"))
        elif has("Then") then (.Then | first_of("branch"))
        elif has("Patterns") then ((.Stmts // []) | first_of("case"))
        elif has("Do") then (.Do | first_of("loop"))
        else empty end), ((.Args? // empty) | programs, snippets("node"; "-e"; "node"),
          snippets("ruby"; "-e"; "ruby"), snippets("python3"; "-c"; "python"), filters("awk"; {"-v": 1, "-F": 1}; "[{]"),
          filters("jq"; {"--arg": 2, "--argjson": 2, "--slurpfile": 2, "--rawfile": 2}; "\\b(if|def|reduce|foreach)\\b"))]
    | map(select(.kind != "awkword")) | unique_by([.from, .kind == "jqword"]) | sort_by([-.from, .to])[] | [.from, .to, .line, .kind] | @tsv' |
    LC_ALL=C perl "$HERE/lib/mark.pl" bash "$id" "$points" "$path" >"$points/$id.new" || return 1
  shfmt -i 2 -ci "$points/$id.new" >"$repo/$path"
}

mark_repo() {
  local repo="$1" points="$2" wanted="$3" path sum id=0 known pids=() pid
  local -A first=() asked=()
  mkdir -p "$points"
  if [ "$wanted" != --all ]; then
    while IFS= read -r path; do
      asked[$(cksum <"$repo/$path")]=1
    done <<<"$wanted"
  fi
  cp "$HERE/lib/hit.pl" "${points%/*}/hits.pl"
  cp "$HERE/lib/hit_jq.sh" "${points%/*}/hits.jq"
  chmod +x "${points%/*}/hits.jq"
  while IFS= read -r -d '' path; do
    [ ! -L "$repo/$path" ] || continue
    IFS= read -r known <"$repo/$path" || continue
    [ "$known" = '#!/usr/bin/env bash' ] || [ "${path%.pl}" != "$path" ] || continue
    sum="$(cksum <"$repo/$path")"
    [ "$wanted" = --all ] || [ -n "${asked[$sum]-}" ] || continue
    if [ -n "${first[$sum]-}" ]; then
      printf '%s\t%s\n' "${first[$sum]}" "$path" >>"$points/same"
      continue
    fi
    first[$sum]="$path"
    id=$((id + 1))
    mark_script "$repo" "$points" "$path" "$id" &
    pids+=("$!")
  done < <(git -C "$repo" ls-files -z -- bin tests checks .githooks .claude/hooks .claude/skills ':!tests/run')
  for pid in ${pids[@]+"${pids[@]}"}; do
    wait "$pid" || return 1
  done
  [ ! -f "$points/same" ] || while IFS=$'\t' read -r known path; do
    cat "$repo/$known" >"$repo/$path"
  done <"$points/same"
}

marked_repo() {
  local dir="$1" repo="$1/bin-stubs" path
  mkdir "$repo"
  (
    cd "$BIN_STUBS" || exit
    git ls-files -z --cached --others --exclude-standard | while IFS= read -r -d '' path; do
      if [ -e "$path" ] || [ -L "$path" ]; then printf '%s\0' "$path"; fi
    done | tar --null -T - -cf -
  ) | tar -xf - -C "$repo"
  git -C "$repo" init -q -b main
  git -C "$repo" config user.email bin-stubs@example.com
  git -C "$repo" config user.name bin-stubs
  git -C "$repo" add -A
  mark_repo "$repo" "$dir/points" "$(<"$BIN_TEST_SHARED/sources")" || return 1
  git -C "$repo" add -A
  git -C "$repo" commit -q -m marked
}

marked_scripts() {
  local dir="${BIN_TEST_SHARED:-}/marked" tries=0
  [ -f "${BIN_TEST_SHARED:-}/sources" ] || return 0
  if mkdir "$dir" 2>/dev/null; then
    if (set -e && marked_repo "$dir" && shipped_lists "$dir/bin-stubs" "$dir") >"$dir/log" 2>&1; then
      : >"$dir/hits"
      : >"$dir/done"
    else
      : >"$dir/failed"
    fi
  fi
  while [ ! -f "$dir/done" ]; do
    if [ -f "$dir/failed" ] || [ "$tries" -gt 1200 ]; then
      echo "FAIL: the scripts could not be marked for coverage: $(cat "$dir/log")" >&2
      exit 1
    fi
    tries=$((tries + 1))
    sleep 0.1
  done
  export HITS="$dir/hits"
  BIN_STUBS="$dir/bin-stubs"
}

coverage_findings() {
  local dir="$1"
  LC_ALL=C sort -u "$dir/hits" >"$dir/reached"
  find "$dir/points" -name '*.tsv' -exec cat {} + | awk -F '\t' 'FILENAME == ARGV[1] { hit[$1] = 1; next }
    !($1 in hit) { print $2 ":" $3 ": no test runs this " $4 ": " $5 }' "$dir/reached" - | LC_ALL=C sort
}

scripts_covered() {
  local dir="${BIN_TEST_SHARED:-}/marked" findings
  [ -f "$dir/done" ] || return 0
  say "the tests run every function, branch, case and loop of the scripts"
  findings="$(coverage_findings "$dir")"
  if [ -n "$findings" ]; then
    printf '%s\n' "$findings" >&2
    die "test each with a normal case, or delete it if no normal repo runs it"
  fi
  stop_spin "✓"
}

test_coverage() {
  say "the coverage check names each function, branch, case and loop no test ran, and changes nothing a script does"
  local repo dir="$WORK/marked"
  repo="$(new_repo)"
  mkdir -p "$repo/bin" "$dir"
  cat >"$repo/bin/tool" <<'SCRIPT'
#!/usr/bin/env bash
set -euo pipefail
unused() { echo unused; }
if false; then
  echo never
elif (exit 3); then
  echo never either
else
  rc=$?
  echo "left $rc"
fi
case "$1" in
  a) echo "case a" ;;
  b) echo "case b" ;;
esac
for name in "${@:2}"; do echo "$name"; done
perl -e '
  my %seen = map { $_ => 1 } @ARGV;
  if ($seen{b}) { print "saw b\n" }
  print "saw @{[ sort keys %seen ]}\n";' "$1"
perl "$(dirname "$0")/part.pl"
awk -F ':' '{ if ($1 == "a") print "awk a"
  else print "awk left" }' <<<"$1"
jq -nr --arg name "$1" 'if $name == "a" then "jq a"
  else "jq left" end'
perl - "$1" <<'PERL'
if ($ARGV[0] eq "a") { print "heredoc a\n" }
else { print "heredoc left\n" }
PERL
node -e '
  const say = (text) => console.log(text);
  if (process.argv[1] === "a") say("node a");
  else say("node left");
  say(process.argv[1] === "a" ? "node a" :
    "node left");' "$1"
ruby - "$1" <<'RB'
puts "ruby a" if ARGV[0] == "a"
puts "ruby left" unless ARGV[0] == "a"
RB
python3 - "$1" <<'PY'
import sys
if sys.argv[1] == "a":
    print("python a")
else:
    print("python left")
PY
child() { echo "child $1"; }
export -f child
bash -ec 'child "$1"' _ "$1"
SCRIPT
  printf '%s\n' 'use strict;' 'use warnings;' 'sub used { return "part" }' 'sub idle { return 1 }' 'print used(), "\n";' >"$repo/bin/part.pl"
  cp "$repo/bin/tool" "$repo/bin/twin"
  chmod +x "$repo/bin/tool" "$repo/bin/twin"
  git -C "$repo" add bin
  cp -R "$repo" "$WORK/one"
  mark_repo "$WORK/one" "$WORK/one-marked/points" bin/part.pl
  [ "$(cut -f 2 "$WORK/one-marked/points"/*.tsv | sort -u)" = bin/part.pl ] || die "a script the run was not given was marked"
  cmp "$repo/bin/tool" "$WORK/one/bin/tool" || die "a script the run was not given was changed"
  mark_repo "$repo" "$dir/points" --all
  cmp "$repo/bin/tool" "$repo/bin/twin" || die "two scripts that were the same are not"
  export HITS="$dir/hits"
  assert_eq "$("$repo/bin/tool" a)" $'left 3\ncase a\nsaw a\npart\nawk a\njq a\nheredoc a\nnode a\nnode a\nruby a\npython a\nchild a' "what a marked script prints"
  assert_eq "$(coverage_findings "$dir")" "bin/part.pl:4: no test runs this function: sub idle { return 1 }
bin/tool:14: no test runs this case: b) echo \"case b\" ;;
bin/tool:16: no test runs this loop: for name in \"\${@:2}\"; do echo \"\$name\"; done
bin/tool:19: no test runs this branch: if (\$seen{b}) { print \"saw b\\n\" }
bin/tool:23: no test runs this branch: else print \"awk left\" }' <<<\"\$1\"
bin/tool:25: no test runs this branch: else \"jq left\" end'
bin/tool:28: no test runs this branch: else { print \"heredoc left\\n\" }
bin/tool:33: no test runs this branch: else say(\"node left\");
bin/tool:35: no test runs this branch: \"node left\");' \"\$1\"
bin/tool:38: no test runs this branch: puts \"ruby left\" unless ARGV[0] == \"a\"
bin/tool:3: no test runs this function: unused() { echo unused; }
bin/tool:45: no test runs this branch: print(\"python left\")
bin/tool:5: no test runs this branch: echo never
bin/tool:7: no test runs this branch: echo never either" "the planted gaps"
  "$repo/bin/twin" b one >/dev/null
  assert_eq "$(coverage_findings "$dir" | cut -d: -f 2 | tr '\n' ' ')" "4 3 5 7 " "the gaps left once a test runs the case, the loop and each language's branch"
  printf '%s\n' '#!/usr/bin/env bash' "python3 - <<'EOF'" 'print(1)' 'EOF' >"$repo/bin/unnamed"
  git -C "$repo" add bin/unnamed
  if mark_script "$repo" "$dir/points" bin/unnamed 9 2>"$dir/said"; then
    die "the coverage check passed a program whose language it does not know"
  fi
  assert_eq "$(cat "$dir/said")" "bin/unnamed:3: end this heredoc with JS, PERL, PY or RB, so coverage knows its language" \
    "what a program in no named language says"
}
