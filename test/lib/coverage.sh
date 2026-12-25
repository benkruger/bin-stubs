#!/usr/bin/env bash

mark_script() {
  local repo="$1" points="$2" path="$3" id="$4"
  cp "$repo/$path" "$points/$id.sh"
  shfmt --to-json <"$points/$id.sh" | jq -r '
    def first_of($kind):
      if length > 0 then {kind: $kind, from: .[0].Pos.Offset, to: .[0].End.Offset, line: .[0].Pos.Line} else empty end;
    [.. | objects
      | if .Type? == "FuncDecl" then ([.Body.Cmd.Stmts // [.Body]][0] | first_of("function"))
        elif has("Then") then (.Then | first_of("branch"))
        elif has("Patterns") then ((.Stmts // []) | first_of("case"))
        elif has("Do") then (.Do | first_of("loop"))
        else empty end]
    | unique_by(.from) | sort_by(-.from)[] | [.from, .to, .line, .kind] | @tsv' |
    LC_ALL=C perl -e '
      my ($id, $points, $path) = @ARGV;
      open my $in, "<", "$points/$id.sh" or die "$path: $!";
      my $text = do { local $/; <$in> };
      open my $out, ">", "$points/$id.tsv" or die "$path: $!";
      my @lines = split /\n/, $text, -1;
      while (my $row = <STDIN>) {
        chomp $row;
        my ($from, $to, $line, $kind) = split /\t/, $row;
        my $hit = "$id." . ++$count;
        my $first = substr $text, $from, $to - $from;
        my $mark = "echo $hit >>\"\${BIN_HITS-/dev/null}\"";
        if ($first =~ /\$\?/) {
          die "$path:$line: this opens by leaving with \$?, so nothing can record it\n" if $first =~ /^(?:return|exit)\b/;
          substr($text, $to, 0) = "\n$mark\n";
        } else {
          substr($text, $from, 0) = "$mark\n";
        }
        my $shown = $lines[$line - 1];
        $shown =~ s/^\s+|\s+$//g;
        print $out "$hit\t$path\t$line\t$kind\t$shown\n";
      }
      print $text;' "$id" "$points" "$path" >"$points/$id.new" || return 1
  shfmt -i 2 -ci "$points/$id.new" >"$repo/$path"
}

mark_repo() {
  local repo="$1" points="$2" path sum id=0 known pids=() pid
  local -A first=()
  mkdir -p "$points"
  while IFS= read -r -d '' path; do
    [ ! -L "$repo/$path" ] || continue
    IFS= read -r known <"$repo/$path" || continue
    [ "$known" = '#!/usr/bin/env bash' ] || continue
    sum="$(cksum <"$repo/$path")"
    if [ -n "${first[$sum]-}" ]; then
      printf '%s\t%s\n' "${first[$sum]}" "$path" >>"$points/same"
      continue
    fi
    first[$sum]="$path"
    id=$((id + 1))
    mark_script "$repo" "$points" "$path" "$id" &
    pids+=("$!")
  done < <(git -C "$repo" ls-files -z -- bin tests checks .githooks ':!tests/run')
  for pid in "${pids[@]}"; do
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
  mark_repo "$repo" "$dir/points" || return 1
  git -C "$repo" add -A
  git -C "$repo" commit -q -m marked
}

marked_scripts() {
  local dir="${BIN_TEST_SHARED:-}/marked" tries=0
  [ -f "${BIN_TEST_SHARED:-}/every-test" ] || return 0
  if mkdir "$dir" 2>/dev/null; then
    if (set -e && marked_repo "$dir") >"$dir/log" 2>&1; then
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
  export BIN_HITS="$dir/hits"
  BIN_STUBS="$dir/bin-stubs"
}

untested() {
  local dir="$1"
  LC_ALL=C sort -u "$dir/hits" >"$dir/reached"
  cat "$dir/points"/*.tsv | awk -F '\t' 'NR == FNR { hit[$1] = 1; next } !($1 in hit)' "$dir/reached" -
}

coverage_findings() {
  local dir="$1" listed="$2"
  untested "$dir" >"$dir/untested"
  awk -F '\t' '
    FILENAME == ARGV[1] { allowed[$0]++; next }
    allowed[$2 "\t" $5] > 0 { allowed[$2 "\t" $5]--; next }
    { print $2 ":" $3 ": no test runs this " $4 ": " $5 }
    END {
      for (key in allowed) for (i = 0; i < allowed[key]; i++) {
        split(key, part, "\t")
        print part[1] ": a test runs this now, or it is gone; take it off test/untested: " part[2]
      }
    }
  ' "$listed" "$dir/untested" | LC_ALL=C sort
}

added_gaps() {
  local repo="$1" old
  old="$(git -C "$repo" show main:test/untested 2>/dev/null)" || return 0
  LC_ALL=C comm -13 <(printf '%s\n' "$old" | LC_ALL=C sort) <(LC_ALL=C sort "$repo/test/untested")
}

scripts_covered() {
  local dir="${BIN_TEST_SHARED:-}/marked" findings
  [ -f "$dir/done" ] || return 0
  say "the tests run every function, branch, case and loop of the scripts but the gaps test/untested lists"
  findings="$(coverage_findings "$dir" "$HERE/untested")"
  if [ -n "$findings" ]; then
    printf '%s\n' "$findings" >&2
    die "test each with a normal case, or delete it if no normal repo runs it"
  fi
  stop_spin "✓"
}

test_untested_shrinks() {
  say "test/untested only loses lines"
  local repo
  assert_eq "$(added_gaps "$HERE/..")" "" "the lines this branch adds to test/untested"
  repo="$(new_repo)"
  mkdir "$repo/test"
  printf 'bin/a\tone\nbin/a\ttwo\n' >"$repo/test/untested"
  git -C "$repo" add test
  git -C "$repo" commit -q -m gaps
  printf 'bin/a\ttwo\n' >"$repo/test/untested"
  assert_eq "$(added_gaps "$repo")" "" "a list that lost a line"
  printf 'bin/a\ttwo\nbin/a\ttwo\n' >"$repo/test/untested"
  assert_eq "$(added_gaps "$repo")" $'bin/a\ttwo' "a list that gained a line"
}

test_coverage() {
  say "the coverage check names each function, branch, case and loop no test ran, and changes nothing a script does"
  local repo dir="$WORK/marked" listed="$WORK/listed-gaps"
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
SCRIPT
  cp "$repo/bin/tool" "$repo/bin/twin"
  chmod +x "$repo/bin/tool" "$repo/bin/twin"
  git -C "$repo" add bin
  mark_repo "$repo" "$dir/points"
  cmp "$repo/bin/tool" "$repo/bin/twin" || die "two scripts that were the same are not"
  : >"$listed"
  export BIN_HITS="$dir/hits"
  assert_eq "$("$repo/bin/tool" a)" $'left 3\ncase a' "what a marked script prints"
  assert_eq "$(coverage_findings "$dir" "$listed")" "bin/tool:14: no test runs this case: b) echo \"case b\" ;;
bin/tool:16: no test runs this loop: for name in \"\${@:2}\"; do echo \"\$name\"; done
bin/tool:3: no test runs this function: unused() { echo unused; }
bin/tool:5: no test runs this branch: echo never
bin/tool:7: no test runs this branch: echo never either" "the planted gaps"
  untested "$dir" | cut -f 2,5 >"$listed"
  assert_eq "$(coverage_findings "$dir" "$listed")" "" "gaps the list holds"
  "$repo/bin/twin" b >/dev/null
  assert_eq "$(coverage_findings "$dir" "$listed")" \
    "bin/tool: a test runs this now, or it is gone; take it off test/untested: b) echo \"case b\" ;;" "a listed gap a test now runs"
}
