#!/usr/bin/env bash

section_test_plants() {
  local lang="$1" repo app
  committed_app
  case "$lang" in
    shell)
      mv "$app/test/run" "$WORK/run.keep"
      expect_fail leaf "$app" "$lang" test
      grep -qxF "bin/test: no executable test/run" "${LAST_LOG}" || die "shell test passed an app with no test/run"
      mv "$WORK/run.keep" "$app/test/run"
      ;;
    typescript)
      decoy_coverage "$app" ts
      printf 'import { test } from "vitest";\n\ntest("later");\n' >"$app/tests/later.test.ts"
      printf '%s\n' 'const kept = { unit: { test: { exclude: ["node_modules/**", "tests/later.test.ts"] } } };' '' 'export default kept.unit;' \
        >"$app/vitest.config.ts"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: Vitest never ran tests/later.test.ts; remove the setting that leaves it out" "${LAST_LOG}" ||
        die "$lang passed a run that left a test file out"
      printf 'export default { test: { projects: ["./vitest.unit.config.ts", { test: { name: "later", include: ["tests/later.test.ts"] } }] } };\n' \
        >"$app/vitest.config.ts"
      printf 'export default { test: { name: "unit", include: ["tests/**"], exclude: ["tests/later.test.ts"], testNamePattern: /one/ } };\n' \
        >"$app/vitest.unit.config.ts"
      printf 'import { expect, test } from "vitest";\n\ntest("one", () => {\n  expect(1).toBe(1);\n});\ntest("two", () => {\n  expect(1).toBe(1);\n});\n' \
        >"$app/tests/pair.test.ts"
      expect_fail leaf "$app" "$lang" test --all
      grep -qE "^bin/test: [0-9]+ test\(s\) skipped; make them run or delete them$" "${LAST_LOG}" ||
        die "$lang passed a Vitest project that picks tests by name"
      ! grep -q "Vitest never ran" "${LAST_LOG}" || die "$lang missed a test file only a second Vitest project runs"
      printf 'export default { test: { projects: ["./vitest.unit.config.ts"] } };\n' >"$app/vitest.config.ts"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: Vitest never ran tests/later.test.ts; remove the setting that leaves it out" "${LAST_LOG}" ||
        die "$lang passed a Vitest project that leaves a test file out"
      rm "$app/vitest.config.ts" "$app/vitest.unit.config.ts" "$app/tests/pair.test.ts"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: 1 test(s) marked todo or given no body; write or delete them" "${LAST_LOG}" ||
        die "$lang passed a test with no body"
      mkdir "$app/tests/build"
      mv "$app/tests/later.test.ts" "$app/tests/build/later.test.ts"
      git -C "$app" add -f tests/build
      expect_fail leaf "$app" "$lang" test --all
      assert_eq "$(grep "^bin/test: .*later" "${LAST_LOG}" | grep -v "no source")" \
        "bin/test: tests/build/later.test.ts is in a folder kept for build output, which bin/test does not run; move it" \
        "what $lang bin/test says of a test in a build folder"
      git -C "$app" rm -rqf tests/build
      playwright_plants "$app" "$lang"
      ;;
    javascript)
      expect_ok leaf "$app" "$lang" test --all --test-reporter=tap
      grep -q "^TAP version 13" "${LAST_LOG}" || die "$lang test dropped an option meant for its runner"
      decoy_coverage "$app" js
      cp "$app/package.json" "$WORK/package.keep"
      mocha_stub "$app"
      jq '.scripts.test = "mocha"' "$WORK/package.keep" >"$app/package.json"
      expect_ok leaf "$app" "$lang" test --all
      printf '{ "grep": "x" }\n' >"$app/mocha.settings"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: Mocha runs with grep, which leaves tests out of the run; remove the setting" "${LAST_LOG}" ||
        die "$lang passed a Mocha config that leaves tests out"
      rm -r "$app/node_modules/mocha" "$app/node_modules/.bin/mocha" "$app/mocha.settings"
      mv "$WORK/package.keep" "$app/package.json"
      playwright_plants "$app" "$lang"
      printf '{ bad json\n' >"$app/.c8rc.json"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: missing coverage-summary.json" "${LAST_LOG}" || die "$lang passed a run c8 wrote no coverage for"
      rm "$app/.c8rc.json"
      ;;
    ios)
      printf '%s\n' 'import Testing' '' '@Test func warned() {' '  var unused = 1' '  #expect(true)' '}' \
        >"$app/Tests/AppTests/WarnedTests.swift"
      expect_fail leaf "$app" "$lang" test
      grep -qE "WarnedTests\.swift:[0-9]+:[0-9]+: .*initialization of variable 'unused' was never used" "${LAST_LOG}" || die "$lang let a compiler warning in a test through"
      rm "$app/Tests/AppTests/WarnedTests.swift"
      printf 'public func loadTests() -> Int {\n  1\n}\n' >"$app/Sources/App/LoadTests.swift"
      expect_fail leaf "$app" "$lang" test
      grep -q "LoadTests.swift: 0%" "${LAST_LOG}" || die "$lang let a source named like a test escape coverage"
      rm "$app/Sources/App/LoadTests.swift"
      mkdir -p "$WORK/cut-coverage/stubs"
      cat >"$WORK/cut-coverage/stubs/xcrun" <<EOF
#!/usr/bin/env bash
if [ "\$1 \$2" = "llvm-cov export" ]; then
  kill -INT 0
fi
exec "$(command -v xcrun)" "\$@"
EOF
      chmod +x "$WORK/cut-coverage/stubs/xcrun"
      in_run "$WORK/cut-coverage/tmp" run_log env PATH="$WORK/cut-coverage/stubs:$PATH" APP_DIR="$app" \
        perl -e "setpgrp(0, 0); \$SIG{INT} = 'DEFAULT'; exec @ARGV" "$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/test"
      [ "$LAST_RC" -ne 0 ] || die "$lang test passed a run cut short while exporting coverage"
      [ ! -e "$app/.coverage.json" ] || die "$lang test left its coverage in the app when cut short"
      [ -z "$(scripts_left "$WORK/cut-coverage/tmp")" ] || die "$lang test left temp files when cut short: $(scripts_left "$WORK/cut-coverage/tmp")"
      cp "$app/Package.swift" "$WORK/package.keep"
      perl -0pi -e 's/^([ \t]*)(\.target\(name: "App"\),\n)/$1$2$1.target(name: "Tool"),\n/m' "$app/Package.swift"
      grep -q 'target(name: "Tool")' "$app/Package.swift" || die "ios untested target plant did not land"
      mkdir -p "$app/Sources/Tool"
      printf 'public func tool() -> Int { 1 }\n' >"$app/Sources/Tool/Tool.swift"
      expect_fail leaf "$app" "$lang" test
      grep -qF "Sources/Tool: no coverage row" "${LAST_LOG}" || die "ios passed a target no test links"
      printf 'public protocol Tool {}\n' >"$app/Sources/Tool/Tool.swift"
      perl -pi -e 's/target\(name: "App"\)/target(name: "App", dependencies: ["Tool"])/' "$app/Package.swift"
      expect_ok leaf "$app" "$lang" test
      rm -r "$app/Sources/Tool"
      mv "$WORK/package.keep" "$app/Package.swift"
      printf 'public protocol Greeter {\n  func greet() -> String\n}\n' >"$app/Sources/App/Greeter.swift"
      printf 'public func old() -> Int { 1 }\n' >"$app/Sources/App/Old.swift"
      git -C "$app" add -- Sources/App/Old.swift
      rm "$app/Sources/App/Old.swift"
      expect_ok leaf "$app" "$lang" test
      grep -q "bin/test: coverage bar held on" "${LAST_LOG}" ||
        die "ios failed a declaration-only source or a source deleted from disk"
      git -C "$app" rm -q --cached -- Sources/App/Old.swift
      rm "$app/Sources/App/Greeter.swift"
      expect_ok leaf "$app" "$lang" test --filter 'AppTests|no/such/test'
      grep -q "adds() passed" "${LAST_LOG}" || die "ios dropped a test filter holding a slash"
      ;;
    python)
      expect_fail leaf "$app" "$lang" test --all --no-cov
      grep -q "pytest wrote no coverage report" "${LAST_LOG}" || die "$lang passed a run that measured nothing"
      cp "$app/pyproject.toml" "$WORK/pyproject.keep"
      perl -0pi -e 's/(\[tool\.pytest\.ini_options\]\n)/$1addopts = "--no-cov"\n/' "$app/pyproject.toml"
      grep -q 'addopts = "--no-cov"' "$app/pyproject.toml" || die "$lang addopts plant did not land"
      expect_ok leaf "$app" "$lang" test --all
      grep -q "coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang let the app's pytest options drop coverage"
      mv "$WORK/pyproject.keep" "$app/pyproject.toml"
      python_outside_tool "$app" pytest test --all
      printf 'def helper() -> int:\n    return 1\n' >"$app/src/test_helpers.py"
      expect_fail leaf "$app" "$lang" test --all
      grep -q "no mirrored test for src/test_helpers.py" "${LAST_LOG}" || die "$lang let a source named like a test go untested"
      rm "$app/src/test_helpers.py"
      mkdir -p "$app/src/loose" "$app/tests/loose"
      printf 'def helper() -> int:\n    return 1\n' >"$app/src/loose/helper.py"
      printf 'def test_helper() -> None:\n    assert str(1) == "1"\n' >"$app/tests/loose/test_helper.py"
      expect_fail leaf "$app" "$lang" test --all
      grep -qxF "bin/test: src/loose/helper.py has no coverage row (need 100/100)" "${LAST_LOG}" ||
        die "$lang passed a source its coverage report never listed"
      rm -r "$app/src/loose" "$app/tests/loose"
      cp "$app/tests/test_add.py" "$WORK/test_add.keep"
      printf '%s\n' '' '' 'def test_warns() -> None:' '    import warnings' '' \
        '    warnings.warn("old", DeprecationWarning, stacklevel=1)' >>"$app/tests/test_add.py"
      expect_fail leaf "$app" "$lang" test --all
      grep -q "DeprecationWarning: old" "${LAST_LOG}" || die "$lang test let a warning through"
      mv "$WORK/test_add.keep" "$app/tests/test_add.py"
      python_outside_src "$app" "$repo"
      expect_ok leaf "$app" "$lang" test --all
      grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang test --all missed a source outside src/"
      decoy_coverage "$app" py
      python_inside_src "$app" "$repo"
      ;;
    rust)
      rust_member "$app" '#[must_use]' 'pub fn twice(n: i32) -> i32 {' '    return n * 2;' '}'
      expect_fail leaf "$app" "$lang" test
      grep -q "extra/src/lib.rs" "${LAST_LOG}" || die "$lang coverage skipped a workspace member"
      rust_member_gone "$app"
      expect_ok leaf "$app" "$lang" test src/lib.rs Cargo.toml
      grep -q "coverage bar held" "${LAST_LOG}" || die "$lang test took a path it was handed as a test filter"
      ;;
    rails)
      rails_test_plants "$app"
      ;;
  esac
  case "$lang" in
    typescript | svelte | javascript) ;;
    *) playwright_elsewhere "$app" "$lang" ;;
  esac
}

python_packages() {
  local app="$1" name step
  mkdir "$app/scripts"
  printf '%s\n' '#!/usr/bin/env python3' 'from add import add' '' 'print(add(1, 2))' >"$app/scripts/deploy"
  expect_ok leaf "$app" python build
  for name in billing orders; do
    mkdir "$app/src/$name" "$app/tests/$name"
    printf 'def tax(n: int) -> int:\n    return n * 2\n' >"$app/src/$name/tax.py"
    printf '%s\n' "from $name.tax import tax" '' '' 'def test_tax() -> None:' '    assert tax(1) == 2' >"$app/tests/$name/test_tax.py"
  done
  mkdir -p "$app/docs" "$app/src/load-tests" "$app/src/shop/migrations" "$app/tests/shop/migrations"
  printf 'RATE = 1\n' | tee "$app/conftest.py" "$app/docs/conf.py" >"$app/src/load-tests/rate.py"
  touch "$app/src/billing/__init__.py"
  for step in build test; do
    expect_fail leaf "$app" python "$step"
    assert_eq "$(sed -n "s|^bin/$step: \(.*\)/__init__.py is missing; .*|\1|p" "${LAST_LOG}" | tr '\n' ' ')" \
      "src/orders tests tests/billing tests/orders " "the folders bin/$step says need an __init__.py"
  done
  rm -r "$app/src/load-tests"
  touch "$app/tests/__init__.py" "$app"/{src,tests}/{billing,orders}/__init__.py
  expect_ok leaf "$app" python build
  printf '%s\n' 'class migrations:' '    class Migration:' '        atomic = True' '' '' 'class Migration(migrations.Migration):' \
    '    initial = True' >"$app/src/shop/migrations/0001_initial.py"
  printf '%s\n' 'import importlib' '' '' 'def test_initial() -> None:' \
    '    assert importlib.import_module("shop.migrations.0001_initial").Migration.initial' \
    >"$app/tests/shop/migrations/test_0001_initial.py"
  expect_ok leaf "$app" python test --all
  printf 'import absent\nfrom shop.gone import x\n\nprint(absent, x)\n' >"$app/src/shop/page.py"
  expect_fail leaf "$app" python build
  assert_eq "$(sed -n "s|^bin/build: \(.*\)/__init__.py is missing; .*|\1|p" "${LAST_LOG}" | tr '\n' ' ')" "src/shop src/shop/migrations " \
    "the folders bin/build says need an __init__.py when a module cannot be found"
  rm -r "$app/docs" "$app/scripts" "$app/conftest.py" "$app/tests/__init__.py" "$app"/{src,tests}/{billing,orders,shop}
}

python_outside_src() {
  local app="$1" repo="$2"
  cp "$app/src/add.py" "$WORK/add.keep"
  mv "$app/src/add.py" "$app/add.py"
  rmdir "$app/src"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "no src"
}

python_inside_src() {
  local app="$1" repo="$2"
  mkdir -p "$app/src"
  mv "$WORK/add.keep" "$app/src/add.py"
  rm "$app/add.py"
  git -C "$repo" add -A
  git -C "$repo" commit -q -m "src"
}

rails_system_tests() {
  local app="$1"
  mkdir -p "$app/test/system" "$app/test/fixtures/files" "$app/test/dummy"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class HomeTest < ActiveSupport::TestCase' \
    "  test 'runs only under bin/qa' do" "    flunk 'bin/ci --changed ran a system test'" '  end' 'end' \
    >"$app/test/system/home_test.rb"
  cp "$app/test/system/home_test.rb" "$app/test/fixtures/files/sample_test.rb"
  cp "$app/test/system/home_test.rb" "$app/test/dummy/smoke_test.rb"
}

rails_test_plants() {
  local app="$1" lang=rails
  rails_system_tests "$app"
  mkdir -p "$app/test/integration"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class HomeTest < ActiveSupport::TestCase' \
    "  test 'home' do" '    assert_equal 1, 1' '  end' 'end' >"$app/test/system/home_test.rb"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class FlowTest < ActiveSupport::TestCase' \
    "  test 'flow' do" '    assert_equal 1, 1' '  end' 'end' >"$app/test/integration/flow_test.rb"
  mkdir -p "$app/test/support" "$app/test/fixtures/files"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class HelpersTest < ActiveSupport::TestCase' \
    "  test 'helps' do" '    assert_equal 1, 1' '  end' 'end' >"$app/test/support/helpers_test.rb"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class SampleTest < ActiveSupport::TestCase' \
    "  test 'samples' do" '    assert_equal 1, 1' '  end' 'end' >"$app/test/fixtures/files/sample_test.rb"
  expect_ok leaf "$app" "$lang" test --all
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" ||
    die "$lang test --all failed an integration, system, support or fixture test that has no source"
  rm -r "$app/test/system" "$app/test/integration" "$app/test/support" "$app/test/fixtures" "$app/test/dummy"
  decoy_coverage "$app" rb
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class LaterTest < ActiveSupport::TestCase' \
    "  test 'later' do" "    public_send(:skip, 'later')" '  end' 'end' >"$app/test/later_test.rb"
  expect_fail leaf "$app" "$lang" test --all
  grep -qxF "bin/test: a test was skipped (above); make it run and pass, or delete it" "${LAST_LOG}" ||
    die "$lang test passed a skipped test"
  rm "$app/test/later_test.rb"
  cp "$app/test/test_helper.rb" "$WORK/helper.keep"
  perl -0pi -e "s/(  enable_coverage :branch\n)/\$1  coverage_dir 'elsewhere'\n/" "$app/test/test_helper.rb"
  expect_ok leaf "$app" "$lang" test --all
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" ||
    die "$lang test lost the coverage of an app that names its own coverage folder"
  [ ! -e "$app/coverage" ] && [ ! -e "$app/elsewhere" ] || die "$lang test wrote SimpleCov's results inside the app"
  cp "$WORK/helper.keep" "$app/test/test_helper.rb"
  perl -0pi -e "s/(  enable_coverage :branch\n)/\$1  skip '\/app\/'\n/" "$app/test/test_helper.rb"
  expect_fail leaf "$app" "$lang" test --all
  grep -q "app/models/add.rb has no coverage row" "${LAST_LOG}" || die "$lang let a SimpleCov filter hide a source"
  mv "$WORK/helper.keep" "$app/test/test_helper.rb"
  cp "$app/Gemfile" "$WORK/gemfile.keep"
  cp "$app/Gemfile.lock" "$WORK/lock.keep"
  printf 'gem "json"\n' >>"$app/Gemfile"
  expect_fail leaf "$app" "$lang" test
  grep -q "run bin/dependencies" "${LAST_LOG}" || die "$lang ran on a Gemfile its lockfile does not match"
  cmp -s "$app/Gemfile.lock" "$WORK/lock.keep" || die "$lang rewrote Gemfile.lock outside bin/dependencies"
  mv "$WORK/gemfile.keep" "$app/Gemfile"
  mv "$WORK/lock.keep" "$app/Gemfile.lock"
  printf '%s\n' '# frozen_string_literal: true' '' 'module Warned' '  def self.call' '    unused = 1' '    2' '  end' 'end' \
    >"$app/app/models/warned.rb"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class WarnedTest < ActiveSupport::TestCase' \
    "  test 'returns two' do" '    assert_equal 2, Warned.call' '  end' 'end' >"$app/test/models/warned_test.rb"
  RUBYOPT=-W0 expect_fail leaf "$app" "$lang" test
  grep -q "Ruby warning (no-warnings gate)" "${LAST_LOG}" || die "$lang test let a Ruby warning through"
  printf '%s\n' '# frozen_string_literal: true' '' 'module Warned' '  def self.call' "    warn 'left is negative'" '  end' 'end' \
    >"$app/app/models/warned.rb"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class WarnedTest < ActiveSupport::TestCase' \
    "  test 'says so' do" "    assert_output(nil, \"left is negative\\n\") { Warned.call }" '  end' 'end' >"$app/test/models/warned_test.rb"
  expect_ok leaf "$app" "$lang" test app/models/warned.rb
  rm "$app/app/models/warned.rb" "$app/test/models/warned_test.rb"
  printf '%s\n' 'test:' '  adapter: sqlite3' '  database: db/test.sqlite3' >"$app/config/database.yml"
  expect_fail leaf "$app" "$lang" test
  grep -q "rails (db:test:prepare)" "${LAST_LOG}" || die "$lang tested an app with a database without preparing it"
  rm "$app/config/database.yml"
  mkdir -p "$app/lib" "$app/test/lib"
  printf '%s\n' '# frozen_string_literal: true' '' 'module Greeter' '  def self.call' "    'hi'" '  end' 'end' \
    >"$app/lib/greeter.rb"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" "require_relative '../../lib/greeter'" '' \
    'class GreeterTest < ActiveSupport::TestCase' "  test 'greets' do" "    assert_equal 'hi', Greeter.call" '  end' 'end' \
    >"$app/test/lib/greeter_test.rb"
  expect_ok leaf "$app" "$lang" test lib/greeter.rb
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang test on a lib/ source did not run its twin"
  expect_ok leaf "$app" "$lang" test test/lib/greeter_test.rb
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" || die "$lang test on a lib/ twin did not hold its source"
  rm -r "${app:?}/lib" "$app/test/lib"
  mkdir -p "$app/app/lib" "$app/test/lib"
  printf '%s\n' '# frozen_string_literal: true' '' 'module Wallet' '  def self.call' '    1' '  end' 'end' \
    >"$app/app/lib/wallet.rb"
  printf '%s\n' '# frozen_string_literal: true' '' "require 'test_helper'" '' 'class WalletTest < ActiveSupport::TestCase' \
    "  test 'counts' do" '    assert_equal 1, Wallet.call' '  end' 'end' >"$app/test/lib/wallet_test.rb"
  expect_ok leaf "$app" "$lang" test test/lib/wallet_test.rb
  grep -qxF "bin/test: coverage bar held on 1 source(s)" "${LAST_LOG}" ||
    die "$lang test on an app/lib/ twin did not hold its source"
  expect_ok leaf "$app" "$lang" test --all
  rm -r "${app:?}/app/lib" "$app/test/lib"
}
