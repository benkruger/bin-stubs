#!/usr/bin/env bash

PER_LANGUAGE=(smoke root toolchain testbar changed_plants ci_plants unsafe
  format_plants lint_plants build_plants test_plants source_rules node_warnings named refusals strays docs)

repeated_sections() {
  local tests="$1" section langs
  while read -r section langs; do
    case " ${PER_LANGUAGE[*]} " in
      *" $section "*) ;;
      *) echo "section_$section runs for $langs; PER_LANGUAGE does not list it, so test it in one language" ;;
    esac
  done < <(find "$tests" -name '*_test.sh' -type f -exec sed -n 's/^language_sections //p' {} + |
    awk '{ for (i = 2; i <= NF; i++) print $i, $1 }' | sort -u |
    awk '{ langs[$1] = langs[$1] " " $2; n[$1]++ } END { for (s in n) if (n[s] > 1) print s langs[s] }' | sort)
}

test_sections_once() {
  say "a section two languages run is one PER_LANGUAGE lists"
  local plant="$WORK/tests"
  assert_eq "$(repeated_sections "$BIN_STUBS/test")" "" "the sections this repo repeats"
  mkdir -p "$plant"
  printf 'language_sections typescript smoke audit\n' >"$plant/one_test.sh"
  printf 'language_sections python smoke audit\n' >"$plant/two_test.sh"
  assert_eq "$(repeated_sections "$plant")" \
    "section_audit runs for python typescript; PER_LANGUAGE does not list it, so test it in one language" \
    "a planted second copy"
}

fresh_app() {
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/$lang"
  mkdir -p "$app"
  copy_bin "$repo"
  seed_of "$lang" "$app"
}

build_template() {
  local work="$WORK"
  WORK="$1/template"
  mkdir -p "$WORK"
  fresh_app
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --all
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "$lang app"
  TEMPLATE="$repo"
  WORK="$work"
}

shared_template() {
  local dir="$BIN_TEST_SHARED/template-$lang" tries=0
  if mkdir "$dir" 2>/dev/null; then
    if (
      build_template "$dir"
      printf '%s\n' "$TEMPLATE" >"$dir/repo.new"
      mv "$dir/repo.new" "$dir/repo"
    ) >"$dir/build.log" 2>&1; then
      :
    else
      : >"$dir/failed"
    fi
  fi
  while [ ! -f "$dir/repo" ]; do
    [ ! -f "$dir/failed" ] || die "the shared $lang app did not build: $(cat "$dir/build.log")"
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || die "the shared $lang app was not built after 300s: $(cat "$dir/build.log")"
    sleep 1
  done
  TEMPLATE="$(cat "$dir/repo")"
}

ensure_template() {
  local repo app
  [ -n "${TEMPLATE:-}" ] || committed_app
}

committed_app() {
  local copy
  if [ -z "${TEMPLATE:-}" ]; then
    if [ -n "${BIN_TEST_SHARED:-}" ] && [ -d "$BIN_TEST_SHARED" ]; then
      shared_template
    else
      build_template "$WORK"
    fi
  fi
  copy="$WORK"
  if [ -n "${BIN_TEST_SHARED:-}" ] && [ "${TEMPLATE#"$BIN_TEST_SHARED"/}" != "$TEMPLATE" ]; then
    mkdir -p "$BIN_TEST_SHARED/copies"
    copy="$BIN_TEST_SHARED/copies"
  fi
  copy="$(mktemp -d "$copy/copy.XXXXXX")"
  rmdir "$copy"
  clone_dir "${TEMPLATE%/*}" "$copy"
  [ "${copy#"$WORK"/}" != "$copy" ] || litter "$copy"
  repo="$copy/${TEMPLATE##*/}"
  keep "$repo"
  app="$repo/$lang"
}

leaf_only() {
  local only="$1" bin step rc=0
  shift
  bin="$(git -C "$1" rev-parse --show-toplevel)/bin/_$2"
  for step in format lint build test; do
    [ "$step" != "$only" ] || continue
    mv "$bin/$step" "$bin/$step.kept"
    printf '%s\n' '#!/usr/bin/env bash' >"$bin/$step"
    chmod +x "$bin/$step"
  done
  leaf "$@" || rc=$?
  for step in format lint build test; do
    [ "$step" = "$only" ] || mv "$bin/$step.kept" "$bin/$step"
  done
  return "$rc"
}

test_leaf_only() {
  say "a test of one step runs the real bin/ci with that step alone, then puts the others back"
  local app="$WORK/alone" bin="$WORK/alone/bin/_shell" step
  mkdir -p "$bin"
  git init -q "$app"
  for step in format lint build test; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $step" "[ $step != lint ]" >"$bin/$step"
    chmod +x "$bin/$step"
  done
  cat >"$bin/ci" <<'EOF'
#!/usr/bin/env bash
rc=0
for step in format lint build test; do
  "${BASH_SOURCE[0]%/*}/$step" || rc=1
done
exit "$rc"
EOF
  chmod +x "$bin/ci"
  cp -R "$bin" "$WORK/before"
  expect_ok leaf_only test "$app" shell ci --force
  assert_eq "$(cat "${LAST_LOG}")" "test" "the step that ran when only test was named"
  expect_fail leaf_only lint "$app" shell ci --force
  assert_eq "$(cat "${LAST_LOG}")" "lint" "the step that ran when only lint was named"
  diff -r "$WORK/before" "$bin" || die "running one step left the others changed"
}

section_sentinels() {
  local repo app saved tests step mode
  fresh_app
  case "$lang" in
    ios | shell) ;;
    *)
      expect_fail leaf "$app" "$lang" ci
      grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ci ran without its packages"
      expect_fail leaf "$app" "$lang" test
      grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang test ran without its packages"
      expect_ok leaf "$app" "$lang" ci --changed --files
      ;;
  esac
  expect_ok leaf "$app" "$lang" dependencies
  case "$lang" in
    typescript | javascript | svelte)
      cp "$app/package-lock.json" "$WORK/lock.keep"
      jq '.packages |= with_entries(if .key | startswith("node_modules/") then .value.version = "99.0.0" else . end)' \
        "$WORK/lock.keep" >"$app/package-lock.json"
      expect_fail leaf "$app" "$lang" test
      grep -q "node_modules does not match package-lock.json; run bin/dependencies" "${LAST_LOG}" ||
        die "$lang ran on packages its lockfile does not pin"
      mv "$WORK/lock.keep" "$app/package-lock.json"
      ;;
  esac
  expect_fail leaf "$app" "$lang" ci
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed unformatted code"
  formatted "$app" "$lang" && die "$lang ci rewrote the source"
  expect_ok leaf "$app" "$lang" format --all
  formatted "$app" "$lang" || die "$lang format did not rewrite the source"
  expect_ok leaf "$app" "$lang" ci
  grep -q "bin/ci: \[1/4\] format" "${LAST_LOG}" || die "$lang did not print the format step"
  grep -q "bin/ci: \[4/4\] test" "${LAST_LOG}" || die "$lang did not print the test step"
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang first run did not write a sentinel"
  green_tally "$app" "$lang"
  saved="$(passes_of "$repo")"
  assert_eq "$(sed -E 's/-[0-9a-f]{64}$//' <<<"$saved" | sort -u | tr '\n' ' ')" "./build ./format ./lint ./test " \
    "the passes $lang saved, each named by its step and hash"
  npm_config_registry=http://127.0.0.1:1/ expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" && die "$lang second run rewrote the sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang skip changed the hash"
  echo "sibling" >"$repo/NOTES.txt"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" && die "$lang sibling edit rewrote the sentinel"
  assert_eq "$(passes_of "$repo")" "$saved" "$lang sibling edit changed the hash"
  printf '\n' >>"$repo/bin/_$lang/build"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang kept its saved pass after its own script changed"
  tests="$(passes_of "$repo" | grep -F ./test-)"
  red_file "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci
  assert_eq "$(passes_of "$repo" | grep -F ./test-)" "$tests" "$lang saved a pass for the step that failed"
  expect_fail leaf "$app" "$lang" ci
  for step in "1/4] format" "2/4] lint" "3/4] build"; do
    grep -qF "[$step ✓ (unchanged since it passed)" "${LAST_LOG}" || die "$lang reran [$step on the tree it passed"
  done
  grep -qF "[4/4] test ✗" "${LAST_LOG}" || die "$lang did not rerun the step that failed"
  expect_fail leaf "$app" "$lang" ci --force
  grep -qF "(unchanged since it passed)" "${LAST_LOG}" && die "$lang --force skipped a step"
  rm -f "$app/tests/red.test.ts" "$app/tests/red.test.js" "$app/tests/test_red.py" \
    "$app/test/red_test.rb" "$app/tests/red.rs" "$app/Tests/AppTests/RedTests.swift" "$app/red" "$app/test/red_test.sh"
  if orphan_file "$app" "$lang"; then
    expect_fail leaf "$app" "$lang" ci
    grep -q "bin/test: no source for test" "${LAST_LOG}" || die "$lang passed a test with no source"
    case "$lang" in
      javascript | python)
        grep -q "bin/test: no source for test tests/orphan_test" "${LAST_LOG}" ||
          die "$lang passed a test its runner names *_test with no source"
        ;;
    esac
    rm -f "$app/tests/orphan.test.ts" "$app/tests/orphan.test.js" "$app/tests/test_orphan.py" \
      "$app/test/orphan_test.rb" "$app/tests/orphan_test.js" "$app/tests/orphan_test.py"
  fi
  mode="$(mode_file_of "$lang")"
  [ -f "$app/$mode" ] || printf 'notes\n' >"$app/$mode"
  cp "$repo/bin/_$lang/test" "$WORK/test.keep"
  awk -v m="$mode" '{ print } !done && /^\. .*\/lib\/start\.sh"$/ { print "chmod +x " m; done = 1 }' \
    "$WORK/test.keep" >"$repo/bin/_$lang/test"
  expect_ok leaf "$app" "$lang" ci --force
  grep -q "no sentinel: " "${LAST_LOG}" || die "$lang --force saved a pass for a file its own run changed"
  [ -x "$app/$mode" ] || die "$lang test step did not change $mode during the run"
  expect_ok leaf "$app" "$lang" ci
  grep -q "sentinel written" "${LAST_LOG}" || die "$lang did not write once its files held still"
  cat "$WORK/test.keep" >"$repo/bin/_$lang/test"
  chmod -x "$app/$mode"
  [ -n "$(passes_of "$repo")" ] || die "$lang kept no saved pass"
  expect_ok leaf "$app" "$lang" ci --clean
  [ -z "$(passes_of "$repo")" ] || die "$lang --clean left a saved pass"
  git -C "$repo" symbolic-ref HEAD refs/heads/unborn
  expect_ok leaf "$app" "$lang" ci --clean
  grep -qx "bin/ci: cleaned every saved pass" "${LAST_LOG}" || die "$lang ci did not run on a branch with no commits"
  git -C "$repo" symbolic-ref HEAD refs/heads/main
}

section_changed() {
  local repo app
  committed_app
  deleted_change "$app" "$lang"
  unformat "$app" "$lang"
  expect_ok leaf "$app" "$lang" ci --changed --files
  assert_eq "$(cat "${LAST_LOG}")" "$(source_of "$lang")" "$lang ci --changed --files"
  expect_fail leaf "$app" "$lang" format --check "$(dirname "$(source_of "$lang")")"
  formatted "$app" "$lang" && die "$lang format --check rewrote a file in the folder it was given"
  expect_ok leaf "$app" "$lang" format
  formatted "$app" "$lang" || die "$lang format skipped an edited tracked file"
  unformat "$app" "$lang"
  expect_fail leaf_only format "$app" "$lang" ci --changed
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci --changed passed an unformatted file"
  formatted "$app" "$lang" && die "$lang ci --changed rewrote the edited file"
  expect_ok leaf "$app" "$lang" format --all
  : >"$WORK/listings"
  formatted_edit "$app" "$lang"
  PATH="$(listing_counter):$PATH" LISTING_LOG="$WORK/listings" expect_ok leaf "$app" "$lang" ci --changed
  assert_eq "$(sort "$WORK/listings" | tr '\n' ' ')" "diff others " "the times $lang ci --changed listed the changed files"
  formatted_edit "$app" "$lang"
  unformat "$app" "$lang"
  git -C "$repo" commit -q -a -m "$lang unformatted"
  expect_fail leaf_only format "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci passed a committed unformatted file"
  formatted "$app" "$lang" && die "$lang ci rewrote a committed file"
  red_file "$app" "$lang"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "step 'format' failed" "${LAST_LOG}" || die "$lang ci did not report its format step failing"
  grep -q "step 'test' failed" "${LAST_LOG}" || die "$lang ci stopped at its first failing step"
}

section_changed_files() {
  local repo app
  committed_app
  changed_readers "$app" "$lang"
  changed_checks "$app" "$lang"
  twinless "$app" "$lang"
}

test_sections_run() {
  say "a test file runs every section"
  local name unrun=""
  while IFS= read -r name; do
    grep -rqE "^language_sections .* ${name#section_}( |\$)" "$HERE/bin" || unrun+=" $name"
  done < <(compgen -A function section_)
  assert_eq "$unrun" "" "the sections no test file runs"
}

section_whole() {
  local repo app
  committed_app
  whole_app "$app" "$lang"
}

section_source_rules() {
  local repo app
  committed_app
  source_rules "$app" "$lang"
}

section_coverage() {
  local repo app
  committed_app
  coverage_gap "$app" "$lang"
}

section_toolchain() {
  local repo app pin script
  committed_app
  if pin="$(pin_file_of "$lang")"; then
    pin="$app/$pin"
    cp "$pin" "$pin.keep"
    if [ "$lang" = "rust" ]; then
      printf '[toolchain]\nchannel = "1.0.0"\n' >"$pin"
    else
      echo "1.0.0" >"$pin"
    fi
    CI="" expect_fail leaf "$app" "$lang" ci --force
    grep -q "toolchain: " "${LAST_LOG}" || die "$lang did not enforce its toolchain pin"
    case "$lang" in
      typescript | javascript | svelte)
        CI="" expect_fail leaf "$app" "$lang" ci --changed
        grep -q "toolchain: " "${LAST_LOG}" || die "$lang bin/ci --changed did not enforce its toolchain pin"
        for script in format lint build test dependencies open qa; do
          CI="" expect_fail leaf "$app" "$lang" "$script"
          grep -q "toolchain: " "${LAST_LOG}" || die "$lang bin/$script did not enforce its toolchain pin"
        done
        nvm_stub "$WORK/nvm"
        CI="" NVM_DIR="$WORK/nvm" expect_ok leaf "$app" "$lang" build
        ;;
    esac
    rm "$pin"
    CI="" expect_fail leaf "$app" "$lang" ci --force
    grep -q "toolchain: ${pin##*/} is missing" "${LAST_LOG}" || die "$lang ran with no toolchain pin"
    mv "$pin.keep" "$pin"
  fi
  case "$lang" in
    typescript | javascript | svelte)
      node_pins "$app" "$lang"
      cp "$app/package.json" "$app/package.json.keep"
      (cd "$app" && npm pkg set packageManager=npm@1.0.0)
      expect_fail leaf "$app" "$lang" ci --force
      grep -q "but package.json pins 1.0.0" "${LAST_LOG}" || die "$lang did not enforce its npm pin"
      (cd "$app" && npm pkg set packageManager=pnpm@10.0.0)
      expect_fail leaf "$app" "$lang" ci --force
      grep -q "package.json pins pnpm@10.0.0; pin npm" "${LAST_LOG}" || die "$lang let a package manager other than npm through"
      (cd "$app" && npm pkg delete packageManager)
      expect_fail leaf "$app" "$lang" ci --force
      grep -q "package.json pins no packageManager; pin npm" "${LAST_LOG}" || die "$lang ran with no package manager pinned"
      mv "$app/package.json.keep" "$app/package.json"
      ;;
  esac
}

section_testbar() {
  local repo app
  committed_app
  sourceless "$app" "$lang"
  measured_nothing "$app" "$lang"
  changed_scope "$app" "$lang"
  coverage_gap "$app" "$lang"
  env_overrides "$app" "$lang"
  shebang_scripts "$app" "$lang"
}

section_modules() {
  local repo app
  committed_app
  module_tree "$app" "$lang"
}

section_advisories() {
  local repo app
  fresh_app
  brakeman_plant "$app"
  expect_fail leaf "$app" "$lang" dependencies
  grep -q "Command Injection" "${LAST_LOG}" || die "rails bin/dependencies let a Brakeman warning through"
  rm -r "$app/app/controllers"
  hold_back "$repo" rake
  echo "gem 'rake', '12.3.2'" >>"$app/Gemfile"
  : >"$WORK/advisory-db.marker"
  REAL_AUDIT=1 expect_fail leaf "$app" "$lang" dependencies
  grep -q "Name: rake" "${LAST_LOG}" || die "rails bin/dependencies let a gem with an advisory through"
  [ "${BUNDLER_AUDIT_DB:-}/.git/FETCH_HEAD" -nt "$WORK/advisory-db.marker" ] ||
    die "rails bin/dependencies updated an advisory database other sections share"
  mkdir -p "$app/config"
  printf '%s\n' '---' 'ignore:' '  - CVE-2020-8130' >"$app/config/bundler-audit.yml"
  REAL_AUDIT=1 expect_ok leaf "$app" "$lang" dependencies
}

section_audit() {
  local repo app
  committed_app
  audit_on_skip "$app" "$lang"
  export REAL_AUDIT=1
  (cd "$app" && npm pkg set dependencies.lodash=4.17.20)
  hold_back "$repo" lodash
  rm "$app/package-lock.json"
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ci ran with a package missing"
  expect_ok leaf "$app" "$lang" dependencies
  expect_fail leaf "$app" "$lang" ci --force
  grep -q "npm audit found a moderate or worse advisory" "${LAST_LOG}" ||
    die "$lang let a package with an advisory through"
  grep -qE "^lodash +" "${LAST_LOG}" || die "$lang audit failed without naming lodash's advisory"
}

silent_server() {
  local tries=0
  perl -MIO::Socket::INET -e '
    my $server = IO::Socket::INET->new(LocalAddr => "127.0.0.1", Listen => 50) or die "listen: $!\n";
    open my $out, ">", "$ARGV[0].new" or die "$ARGV[0]: $!\n";
    print $out $server->sockport;
    close $out;
    rename "$ARGV[0].new", $ARGV[0];
    alarm 300;
    my @held;
    while (my $client = $server->accept) { push @held, $client }' "$WORK/silent-port" >/dev/null 2>&1 &
  SILENT_PID=$!
  until [ -s "$WORK/silent-port" ]; do
    tries=$((tries + 1))
    [ "$tries" -le 300 ] || die "the silent server did not start"
    sleep 0.1
  done
  SILENT_URL="http://127.0.0.1:$(<"$WORK/silent-port")/"
}

test_dependencies_silent() {
  say "bin/dependencies stops waiting on a server that never answers"
  local repo rc=0 stubs="$WORK/silent-stubs"
  repo="$(new_repo)"
  keep "$repo"
  copy_bin "$repo"
  mkdir -p "$repo/api" "$stubs"
  printf '[package]\nname = "api"\nversion = "0.1.0"\nedition = "2021"\n' >"$repo/api/Cargo.toml"
  silent_server
  cat >"$stubs/cargo" <<EOF
#!/usr/bin/env bash
echo "npm waits \$(npm config get fetch-timeout)ms, then retries \$(npm config get fetch-retries) time(s)"
echo "Bundler retries \$BUNDLE_RETRY time(s)"
git ls-remote "${SILENT_URL}pack.git"
EOF
  chmod +x "$stubs/cargo"
  LAST_LOG="$WORK/silent-dependencies"
  within 100 env PATH="$stubs:$PATH" "$repo/bin/dependencies" >"${LAST_LOG}" 2>&1 || rc=$?
  kill "$SILENT_PID"
  assert_eq "$rc" 1 "bin/dependencies with a git server that never answers"
  grep -q "Operation too slow" "${LAST_LOG}" || die "bin/dependencies did not say git's server was too slow"
  grep -qxF "npm waits 120000ms, then retries 1 time(s)" "${LAST_LOG}" || die "bin/dependencies left npm its own long wait"
  grep -qxF "Bundler retries 0 time(s)" "${LAST_LOG}" || die "bin/dependencies left Bundler its own long wait"
}

test_dependencies_no_git() {
  say "bin/dependencies installs a Node app outside a git checkout, as in a Docker build"
  local repo="$WORK/no git" stubs="$WORK/no-git-stubs" log="$WORK/no-git.log" lang
  mkdir -p "$repo" "$stubs"
  copy_bin "$repo"
  make_stub "$stubs" npm
  for lang in typescript svelte javascript; do
    stub_npm_install "$repo/$lang"
    mkdir -p "$repo/$lang/node_modules/.bin"
    printf '{ "name": "app" }\n' >"$repo/$lang/package.json"
  done
  make_stub "$repo/javascript/node_modules/.bin" biome
  printf '{}\n' | tee "$repo/biome.json" >"$repo/typescript/tsconfig.json"
  for lang in typescript svelte javascript; do
    : >"$log"
    expect_ok env CI=1 PATH="$stubs:$PATH" STUB_LOG="$log" APP_DIR="$repo/$lang" "$repo/bin/_$lang/dependencies"
    grep -qx "npm update" "$log" || die "$lang bin/dependencies updated nothing outside a git checkout"
  done
  grep -qx "biome migrate --write" "$log" || die "javascript bin/dependencies left biome.json above the app as it was"
}

section_spaced() {
  local repo app
  ensure_template
  mkdir -p "$WORK/with space"
  repo="$WORK/with space/${TEMPLATE##*/}"
  clone_dir "$TEMPLATE" "$repo"
  keep "$repo"
  app="$repo/$lang"
  expect_ok leaf "$app" "$lang" test --all
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang test failed in a folder with a space"
}

section_root() {
  ensure_template
  root_section "$lang"
}

xcode_app() {
  local stubs="$WORK/xcodebuild-stub" real
  calls="$WORK/xcodebuild-calls"
  real="$(command -v xcodebuild)"
  mkdir -p "$stubs"
  cat >"$stubs/xcodebuild" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$calls"
exec "$real" "\$@"
EOF
  chmod +x "$stubs/xcodebuild"
  PATH="$stubs:$PATH"
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/$lang"
  copy_bin "$repo"
  seed_xcode "$app" "$(xcode_dependency "$WORK/Dep")"
}

section_xcode() {
  local repo app calls leaked
  unset IOS_DESTINATION
  xcode_app
  expect_fail leaf "$app" "$lang" build
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "ios built an Xcode project without its packages"
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --all
  mv "$app/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme" "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "xcode app"
  in_run "$WORK/xcode-tmp" expect_ok leaf "$app" "$lang" ci
  leaked="$(scripts_left "$WORK/xcode-tmp")"
  [ -z "$leaked" ] || die "ios ci left temp files: $leaked"
  grep -q -- "-showdestinations .*xcode-test" "$calls" ||
    die "ios test looked up its destination in the build step's derived data, which the build step holds"
  IOS_DESTINATION="platform=macOS,arch=$(uname -m)"
  export IOS_DESTINATION
  printf 'public func warned() -> Int {\n  var unused = 1\n  return 2\n}\n' >"$app/Sources/App/Warned.swift"
  expect_fail leaf "$app" "$lang" build
  grep -qE "Warned\.swift:[0-9]+:[0-9]+: .*initialization of variable 'unused' was never used" "${LAST_LOG}" || die "ios let a compiler warning through an Xcode project build"
  rm "$app/Sources/App/Warned.swift"
  printf 'public func untested() -> Int {\n  1\n}\n' >"$app/Sources/App/Untested.swift"
  expect_fail leaf "$app" "$lang" test
  grep -q "FAIL: line coverage is under 100%" "${LAST_LOG}" || die "ios passed an Xcode project source below its coverage bar"
  grep -q "Untested.swift: 0%" "${LAST_LOG}" || die "ios did not name the Xcode project source below its coverage bar"
  expect_fail leaf "$(cd "$app" && pwd -P)" "$lang" test
  grep -q "Untested.swift: 0%" "${LAST_LOG}" || die "ios matched no coverage row for an app reached by its real path"
  rm "$app/Sources/App/Untested.swift"
  printf '%s\n' 'import Testing' '' '@Test func warned() {' '  var unused = 1' '  #expect(true)' '}' \
    >"$app/Tests/AppTests/WarnedTests.swift"
  expect_fail leaf "$app" "$lang" test
  grep -qE "WarnedTests\.swift:[0-9]+:[0-9]+: .*initialization of variable 'unused' was never used" "${LAST_LOG}" || die "ios let a compiler warning in an Xcode project's test through"
  rm "$app/Tests/AppTests/WarnedTests.swift"
}

section_xcode_packages() {
  local repo app calls
  xcode_app
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --all
  printf '\n' >>"$WORK/Dep/Package.swift"
  git -C "$WORK/Dep" -c user.email=dep@example.com -c user.name=dep commit -q -am "dep 2.0.0"
  git -C "$WORK/Dep" tag 2.0.0
  expect_ok leaf "$app" "$lang" dependencies
  grep -q '"version" : "2.0.0"' "$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" ||
    die "ios dependencies left an Xcode project's package on an older version"
  grep -qF 'requirement = {kind = upToNextMajorVersion; minimumVersion = 2.0.0; }' "$app/App.xcodeproj/project.pbxproj" ||
    die "ios dependencies left an Xcode project asking for its package's older version"
  stale_xcode_pins "$app" "$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
  cp "$app/App.xcodeproj/project.pbxproj" "$WORK/pbxproj.pinned"
  perl -pi -e 's|(repositoryURL = ")[^"]*(";)|${1}https://example.com/acme/Other.git$2|' "$app/App.xcodeproj/project.pbxproj"
  expect_fail leaf "$app" "$lang" lint --all
  grep -q "packages: other is not in Package.resolved" "${LAST_LOG}" ||
    die "ios passed an Xcode package reference Package.resolved does not pin"
  perl -pi -e 's|(repositoryURL = ")[^"]*(";)|${1}file:///nonexistent/Gone$2|' "$app/App.xcodeproj/project.pbxproj"
  expect_fail leaf "$app" "$lang" dependencies
  [ -f "$app/App.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved" ] ||
    die "ios dependencies lost Package.resolved when resolving failed"
  [ -f "$app/.build/xcode-packages/workspace-state.json" ] || die "ios dependencies lost its packages' state when resolving failed"
  mv "$WORK/pbxproj.pinned" "$app/App.xcodeproj/project.pbxproj"
  expect_ok leaf "$app" "$lang" lint --all
  mkdir -p "$app/App.xcworkspace"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<Workspace version = "1.0">' \
    '   <FileRef location = "group:App.xcodeproj"></FileRef>' '</Workspace>' >"$app/App.xcworkspace/contents.xcworkspacedata"
  expect_ok leaf "$app" "$lang" dependencies
  grep -q '"version" : "2.0.0"' "$app/App.xcworkspace/xcshareddata/swiftpm/Package.resolved" ||
    die "ios dependencies did not resolve an Xcode workspace's packages"
  stale_xcode_pins "$app" "$app/App.xcworkspace/xcshareddata/swiftpm/Package.resolved"
}

section_xcode_schemes() {
  local repo app calls bare setting
  xcode_app
  IOS_DESTINATION="platform=macOS,arch=$(uname -m)"
  export IOS_DESTINATION
  expect_ok leaf "$app" "$lang" dependencies
  expect_ok leaf "$app" "$lang" format --all
  mv "$app/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme" "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme"
  cp "$app/App.xcodeproj/project.pbxproj" "$WORK/pbxproj.keep"
  for setting in SWIFT GCC; do
    cp "$WORK/pbxproj.keep" "$app/App.xcodeproj/project.pbxproj"
    perl -pi -e "s/ ${setting}_TREAT_WARNINGS_AS_ERRORS = YES;//g" "$app/App.xcodeproj/project.pbxproj"
    expect_fail leaf "$app" "$lang" build
    grep -q "bin/build: AppTests does not set SWIFT_TREAT_WARNINGS_AS_ERRORS" "${LAST_LOG}" ||
      die "ios let an Xcode project build without ${setting}_TREAT_WARNINGS_AS_ERRORS"
  done
  perl -pe 's/^(\s*)0A0000000000000000000008( = .*? name = )App(;.*)productReference = \w+;(.*)/$&\n${1}0B0000000000000000000008${2}Extra$3$4/;
    s/ targets = \(/$&0B0000000000000000000008, /' "$WORK/pbxproj.keep" >"$app/App.xcodeproj/project.pbxproj"
  expect_fail leaf "$app" "$lang" build
  grep -qxF "bin/build: no shared scheme builds or tests the target Extra; add it to one" "${LAST_LOG}" ||
    die "ios let an Xcode target no scheme builds through"
  perl -pe 's/0A0000000000000000000008/0B0000000000000000000008/g; s/BlueprintName = "App"/BlueprintName = "Extra"/g; s/App\.framework/Extra.framework/g' \
    "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme" >"$app/App.xcodeproj/xcshareddata/xcschemes/Extra.xcscheme"
  mv "$app/App.xcodeproj/xcshareddata/xcschemes/Main.xcscheme" "$app/App.xcodeproj/xcshareddata/xcschemes/App.xcscheme"
  : >"$calls"
  run_log leaf "$app" "$lang" build
  grep -q "^build -quiet .*-scheme App " "$calls" || die "ios left out the app's own scheme"
  grep -q "^build -quiet .*-scheme Extra " "$calls" || die "ios did not build a scheme that holds a target the app's own scheme leaves out"
  bare="$(grep -v -e '-derivedDataPath' -e '^-version$' "$calls" || true)"
  [ -z "$bare" ] || die "ios ran xcodebuild with no build folder: $bare"
}

stale_xcode_pins() {
  local app="$1" resolved="$2"
  cp "$resolved" "$WORK/xcode-resolved.keep"
  perl -pi -e 's/("revision"\s*:\s*")[0-9a-f]+/${1}0000000000000000000000000000000000000000/' "$resolved"
  expect_fail leaf "$app" "$lang" lint --all
  grep -q "not fetched at the versions Package.resolved pins" "${LAST_LOG}" ||
    die "ios passed Xcode package checkouts ${resolved##*/App.} does not pin"
  mv "$WORK/xcode-resolved.keep" "$resolved"
}

own_advisory_db() {
  local shared="$HOME/.local/share/ruby-advisory-db"
  export BUNDLER_AUDIT_DB="$WORK/ruby-advisory-db"
  [ ! -d "$shared" ] || copy_dir "$shared" "$BUNDLER_AUDIT_DB"
}

run_section() {
  WORK="$WORK/$1"
  mkdir -p "$WORK"
  cd "$WORK" || return
  case "$lang:$1" in
    rails:*) own_advisory_db ;;
    *:toolchain | *:sentinels | *:audit) ;;
    typescript:* | javascript:* | svelte:*) export CHECKED_STEPS=1 ;;
  esac
  "section_$1" "$lang"
}

language_sections() {
  local leaked section
  lang="$1"
  shift
  if [ "$lang" = ios ] && ! on_mac; then
    for section in "$@"; do
      mac_only "ios: $section" || true
    done
    return 0
  fi
  say "$lang: $*"
  run_all "$WORK/logs" run_section "$@"
  leaked="$(scripts_left "$BIN_TMP_RUN")"
  [ -z "$leaked" ] || die "$lang scripts left temp files behind: $leaked"
  stop_spin "✓"
}

sections_case() {
  local fake script="$WORK/sections-$1-$2"
  fake="$(fake_uname "$1")"
  printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"$HERE/lib/suite.sh\"" \
    'section_probe() { echo "probe ran"; }' 'section_other() { echo "other ran"; }' \
    "language_sections $2 probe other" >"$script"
  chmod +x "$script"
  run_log env PATH="$fake:$PATH" "$script"
}

test_sections_ios_on_mac() {
  say "on a Mac the ios sections run and print no skip line"
  sections_case Darwin ios
  assert_rc 0 "ios sections on a Mac"
  grep -qx "probe ran" "${LAST_LOG}" || die "the ios probe section did not run on a Mac"
  grep -qx "other ran" "${LAST_LOG}" || die "the other ios section did not run on a Mac"
  ! grep -q "not a Mac" "${LAST_LOG}" || die "ios sections printed a skip line on a Mac"
}

test_sections_ios_off_mac() {
  say "off a Mac the ios sections skip, one line each, and pass"
  sections_case Linux ios
  assert_rc 0 "ios sections on Linux"
  ! grep -q " ran$" "${LAST_LOG}" || die "an ios section ran on Linux"
  grep -qx "ios: probe: skipped, the computer is not a Mac" "${LAST_LOG}" || die "no skip line for the probe section"
  grep -qx "ios: other: skipped, the computer is not a Mac" "${LAST_LOG}" || die "no skip line for the other section"
  assert_eq "$(grep -c "not a Mac" "${LAST_LOG}")" 2 "skip lines for two ios sections"
}

test_sections_shell_off_mac() {
  say "off a Mac the shell sections still run"
  sections_case Linux shell
  assert_rc 0 "shell sections on Linux"
  grep -qx "probe ran" "${LAST_LOG}" || die "the shell probe section did not run on Linux"
  grep -qx "other ran" "${LAST_LOG}" || die "the other shell section did not run on Linux"
}
