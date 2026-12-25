#!/usr/bin/env bash

section_build_plants() {
  local lang="$1" app msg
  committed_app
  case "$lang" in
    shell)
      cat >"$app/loose" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
echo "$1"
EOF
      chmod -x "$app/loose"
      expect_fail leaf "$app" "$lang" ci --force
      grep -q "loose has a shebang but is not executable" "${LAST_LOG}" || die "shell let a script that cannot run through"
      rm "$app/loose"
      mkdir -p "$app/lib"
      printf '%s\n' '#!/usr/bin/env bash' 'helper() { echo hi; }' >"$app/lib/helper.sh"
      printf '%s\n' '#!/usr/bin/env bash' 'quiet() { echo quiet; }' >"$app/_run_quiet"
      mkdir -p "$app/tests"
      printf '%s\n' '#!/usr/bin/env bash' 'helper() { echo hi; }' >"$app/tests/lib.sh"
      expect_ok forgetting leaf "$app" "$lang" build
      rm -r "${app:?}/lib" "$app/_run_quiet" "$app/tests"
      printf '%s\n' '#!/usr/bin/env bash' 'if true; then' '  echo x' >"$app/broken"
      chmod +x "$app/broken"
      expect_fail leaf "$app" "$lang" build
      grep -q "broken: line [0-9]*: syntax error" "${LAST_LOG}" || die "shell build let a script bash cannot parse through"
      rm "$app/broken"
      cat >"$app/digits" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
shopt -s extglob
case "${1:-}" in
  +([0-9])) echo number ;;
  *) echo other ;;
esac
EOF
      chmod +x "$app/digits"
      expect_ok leaf "$app" "$lang" build
      grep -v shopt "$app/digits" >"$WORK/digits"
      cat "$WORK/digits" >"$app/digits"
      expect_fail leaf "$app" "$lang" build
      grep -q "digits: line [0-9]*: syntax error" "${LAST_LOG}" ||
        die "shell build passed an extglob pattern its script never turns on"
      rm "$app/digits"
      mv "$app/test/run" "$WORK/run.keep"
      expect_fail leaf "$app" "$lang" build
      grep -qxF "bin/build: no executable test/run" "${LAST_LOG}" || die "shell build passed an app with no test/run"
      mv "$WORK/run.keep" "$app/test/run"
      ;;
    svelte) svelte_build_plants "$app" ;;
    typescript)
      expect_ok forgetting leaf "$app" "$lang" build
      assert_eq "$(find "$app" -mindepth 1 -maxdepth 1 -type d -empty)" "" "the empty folders $lang build left in the app"
      cp "$app/tsconfig.json" "$app/tsconfig.app.json"
      cp "$app/tsconfig.json" "$WORK/tsconfig.keep"
      printf '{ "files": [], "references": [{ "path": "./tsconfig.app.json" }] }\n' >"$app/tsconfig.json"
      expect_fail leaf "$app" "$lang" build
      grep -q "src/add.ts is outside tsconfig's files" "${LAST_LOG}" || die "$lang let a tsconfig that lists no files through"
      mv "$WORK/tsconfig.keep" "$app/tsconfig.json"
      rm "$app/tsconfig.app.json"
      cp "$app/package.json" "$WORK/package.keep"
      (cd "$app" && npm pkg set "scripts.build=echo the-build-script-ran && false")
      expect_fail leaf "$app" "$lang" build
      grep -qx "the-build-script-ran" "${LAST_LOG}" || die "$lang build skipped the package's build script"
      (cd "$app" && npm pkg set scripts.build=true)
      cp "$app/tsconfig.json" "$WORK/tsconfig.keep"
      jq '.compilerOptions += { strict: false, noImplicitAny: false, noCheck: true } | .exclude = ["tests"]' \
        "$WORK/tsconfig.keep" >"$app/tsconfig.json"
      expect_fail leaf "$app" "$lang" build
      for msg in "strict is not true" "noImplicitAny is false" "noCheck is true"; do
        grep -q "tsconfig turns type checking down: $msg" "${LAST_LOG}" || die "$lang let tsconfig turn type checking down: $msg"
      done
      grep -q "tests/add.test.ts is outside tsconfig's files" "${LAST_LOG}" || die "$lang let tsconfig leave a file unchecked"
      mv "$WORK/tsconfig.keep" "$app/tsconfig.json"
      mv "$WORK/package.keep" "$app/package.json"
      cp "$app/tsconfig.json" "$WORK/tsconfig.keep"
      jq '.extends = "./gone.json"' "$WORK/tsconfig.keep" >"$app/tsconfig.json"
      expect_fail leaf "$app" "$lang" build
      grep -q "gone.json" "${LAST_LOG}" || die "$lang build did not name the config tsconfig.json is missing"
      mv "$WORK/tsconfig.keep" "$app/tsconfig.json"
      printf 'export const typed: number = "text";\n' >"$app/src/typed.ts"
      expect_fail leaf "$app" "$lang" build
      grep -q "src/typed.ts([0-9,]*): error TS2322" "${LAST_LOG}" || die "$lang build let a type error through"
      rm "$app/src/typed.ts"
      incremental_configs "$app" "$lang"
      ;;
    javascript)
      cp "$app/package.json" "$WORK/package.keep"
      (cd "$app" && npm pkg set "scripts.build=echo the-build-script-ran")
      printf '%s\n' 'export const broken = (;' >"$app/src/broken.js"
      expect_fail leaf "$app" "$lang" build --all
      grep -qx "the-build-script-ran" "${LAST_LOG}" || die "$lang build skipped the package's build script"
      grep -q "src/broken.js:1" "${LAST_LOG}" || die "$lang build did not name the file node cannot parse"
      grep -q "SyntaxError" "${LAST_LOG}" || die "$lang build let a build script stand in for node --check"
      mv "$WORK/package.keep" "$app/package.json"
      rm "$app/src/broken.js"
      expect_ok forgetting leaf "$app" "$lang" build src/index.js
      jsx_scripts "$app"
      cp "$app/package.json" "$WORK/package.keep"
      (cd "$app" && npm pkg set "scripts.build=echo the-build-script-ran && false")
      expect_fail leaf "$app" "$lang" build src/index.js
      grep -qx "the-build-script-ran" "${LAST_LOG}" || die "$lang build skipped the package's failing build script"
      mv "$WORK/package.keep" "$app/package.json"
      ;;
    ios)
      printf 'public func warned() -> Int {\n  var unused = 1\n  return 2\n}\n' >"$app/Sources/App/Warned.swift"
      expect_fail leaf "$app" "$lang" build
      grep -qE "Warned\.swift:[0-9]+:[0-9]+: .*initialization of variable 'unused' was never used" "${LAST_LOG}" || die "$lang let a compiler warning through"
      rm "$app/Sources/App/Warned.swift"
      cp "$app/Package.swift" "$WORK/package.keep"
      perl -0pi -e 's/^([ \t]*)(\.target\(name: "App"\),\n)/$1$2$1.target(name: "CLib"),\n/m' "$app/Package.swift"
      mkdir -p "$app/Sources/CLib/include"
      printf 'int clib(int x);\n' >"$app/Sources/CLib/include/clib.h"
      printf '#include "clib.h"\n\n#warning "unfinished"\n\nint clib(int x) {\n  return x;\n}\n' >"$app/Sources/CLib/clib.c"
      expect_fail leaf "$app" "$lang" build
      grep -q "clib.c:3:2: .*-Werror,-W#warnings" "${LAST_LOG}" || die "ios let a C warning through a Swift package build"
      rm -r "$app/Sources/CLib"
      for setting in 'swiftSettings: [.treatAllWarnings(as: .warning)]' 'swiftSettings: [.treatWarning("Unused", as: .warning)]' \
        'swiftSettings: [.unsafeFlags(["-no-warnings-as-errors"])]' 'cSettings: [.unsafeFlags(["-Wno-unused"])]' 'cSettings: [.disableWarning("unused")]'; do
        SETTING="$setting" perl -pe 's/target\(name: "App"\)/target(name: "App", $ENV{SETTING})/; s/(swift-tools-version: ).*/${1}6.2/' \
          "$WORK/package.keep" >"$app/Package.swift"
        expect_fail leaf "$app" "$lang" build
        grep -q "bin/build: App sets .* in Package.swift, which lets a warning pass; remove it" "${LAST_LOG}" ||
          die "ios built a package that sets $setting"
      done
      perl -pe 's/target\(name: "App"\)/target(name: "App", swiftSettings: [.define("KEPT")])/' "$WORK/package.keep" >"$app/Package.swift"
      expect_ok leaf "$app" "$lang" build
      mv "$WORK/package.keep" "$app/Package.swift"
      ios_remote_packages "$app"
      ;;
    python)
      mkdir -p "$WORK/uv-stub"
      cat >"$WORK/uv-stub/uv" <<EOF
#!/usr/bin/env bash
set -euo pipefail
case " \$* " in
  *" -m mypy "*)
    mkdir -p .mypy_cache
    : >.mypy_cache/half-written
    git ls-files --others --exclude-standard >>"$WORK/seen"
    rm .mypy_cache/half-written
    ;;
esac
exec "$(command -v uv)" "\$@"
EOF
      chmod +x "$WORK/uv-stub/uv"
      rm -rf "$app/.mypy_cache"
      PATH="$WORK/uv-stub:$PATH" expect_ok leaf "$app" "$lang" build
      assert_eq "$(cat "$WORK/seen")" "" "the files git shows while the first mypy run writes its cache"
      printf 'def untyped(a):\n    return a\n' >"$app/src/untyped.py"
      expect_fail leaf "$app" "$lang" build
      grep -q "untyped.py:1: error: Function is missing a type annotation" "${LAST_LOG}" ||
        die "$lang let an untyped function through"
      rm "$app/src/untyped.py"
      printf 'def add(a: int, b: int) -> int: ...\n' >"$app/src/add.pyi"
      expect_ok leaf "$app" "$lang" build
      printf 'def add(a, b): ...\n' >"$app/src/add.pyi"
      expect_fail leaf "$app" "$lang" build
      grep -q "add.pyi:1: error: Function is missing a type annotation" "${LAST_LOG}" || die "$lang build skipped a stub"
      rm "$app/src/add.pyi"
      printf 'value = 0\n\n\ndef late() -> int:\n    value = 1\n    global value\n    return value\n' >"$app/src/late.py"
      expect_fail leaf "$app" "$lang" build
      grep -q "name 'value' is assigned to before global declaration" "${LAST_LOG}" ||
        die "$lang build let a file Python cannot compile through"
      rm "$app/src/late.py"
      mv "$app/src" "$app/lib"
      mkdir -p "$app/build/x"
      printf 'def (\n' >"$app/build/x/broken.py"
      expect_ok leaf "$app" "$lang" build
      rm -r "$app/build"
      mv "$app/lib" "$app/src"
      cp "$app/pyproject.toml" "$WORK/pyproject.keep"
      perl -0pi -e 's/(dev = \[)/$1"six", /' "$app/pyproject.toml"
      grep -q 'dev = \["six", ' "$app/pyproject.toml" || die "$lang dependency plant did not land"
      expect_fail leaf "$app" "$lang" build
      grep -q "does not match pyproject.toml" "${LAST_LOG}" || die "$lang ran on a lockfile its manifest has moved past"
      mv "$WORK/pyproject.keep" "$app/pyproject.toml"
      python_outside_tool "$app" mypy build
      python_packages "$app"
      ;;
    rust)
      rust_member "$app" '#[must_use]' 'pub fn broken() -> i32 {' '    "x"' '}'
      expect_fail leaf "$app" "$lang" build
      grep -q "mismatched types" "${LAST_LOG}" || die "$lang build skipped a workspace member"
      rust_member_gone "$app"
      cp "$app/Cargo.toml" "$WORK/cargo.keep"
      printf 'licence = "MIT"\n' >>"$app/Cargo.toml"
      expect_fail leaf "$app" "$lang" build
      grep -qxF "bin/build: cargo printed a warning (above); a warning fails the gate" "${LAST_LOG}" ||
        die "$lang build let cargo's own warning through"
      mv "$WORK/cargo.keep" "$app/Cargo.toml"
      ;;
    rails)
      printf '%s\n' '# frozen_string_literal: true' '' 'class Wrong' 'end' >"$app/app/models/misnamed.rb"
      expect_fail leaf "$app" "$lang" build
      grep -q "misnamed.rb to define constant Misnamed" "${LAST_LOG}" || die "$lang build let a file Zeitwerk cannot load through"
      rm "$app/app/models/misnamed.rb"
      rails_cut_short "$app" build
      ;;
  esac
}
