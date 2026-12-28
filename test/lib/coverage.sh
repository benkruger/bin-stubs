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
