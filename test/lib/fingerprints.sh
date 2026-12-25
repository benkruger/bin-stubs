#!/usr/bin/env bash

home_configs_hashed() {
  local repo="$1" home="$WORK/home-configs" spec lang app path before
  for lang in python rails; do
    cp "$repo/bin/_typescript/hashprobe" "$repo/bin/_$lang/hashprobe"
  done
  mkdir -p "$repo/py" "$repo/rb"
  printf 'one = 1\n' >"$repo/py/one.py"
  printf 'ONE = 1\n' >"$repo/rb/one.rb"
  for spec in "shell tool xdg/shellcheckrc" "rust api cargo/config.toml" "rust api xdg/rustfmt/rustfmt.toml" \
    "python py xdg/ruff/ruff.toml" "python py xdg/mypy/config" "rails rb xdg/rubocop/config.yml"; do
    read -r lang app path <<<"$spec"
    before="$(cd "$repo/$app" && XDG_CONFIG_HOME="$home/xdg" CARGO_HOME="$home/cargo" "../bin/_$lang/hashprobe")"
    mkdir -p "$(dirname "$home/$path")"
    printf 'x = 1\n' >>"$home/$path"
    [ "$(cd "$repo/$app" && XDG_CONFIG_HOME="$home/xdg" CARGO_HOME="$home/cargo" "../bin/_$lang/hashprobe")" != "$before" ] ||
      die "a $lang app's hash missed a change to $path, which its tools read from the home folder"
  done
}

outside_inputs_hashed() {
  local repo="$1" lang before
  for lang in rust ios shell; do
    cp "$repo/bin/_typescript/hashprobe" "$repo/bin/_$lang/hashprobe"
  done
  mkdir -p "$repo/api/src" "$repo/shared/src" "$repo/other/src" "$repo/tool/test" "$repo/lib" \
    "$repo/mob/Sources/App" "$repo/SharedKit/Sources/Kit"
  printf '%s\n' '[package]' 'name = "api"' '' '[dependencies]' 'shared = { path = "../shared" }' >"$repo/api/Cargo.toml"
  printf '%s\n' '[package]' 'name = "shared"' '' '[dependencies.other]' 'path = "../other"' >"$repo/shared/Cargo.toml"
  printf '%s\n' '[package]' 'name = "other"' >"$repo/other/Cargo.toml"
  printf 'pub fn one() {}\n' >"$repo/other/src/lib.rs"
  for lang in api shared qkey vend/ws/crate_a vend/ws/crates/bar; do
    mkdir -p "$repo/$lang/src"
    printf 'pub fn one() {}\n' >"$repo/$lang/src/lib.rs"
  done
  before="$(cd "$repo/api" && ../bin/_rust/hashprobe)"
  [ "$(cd "$repo/api" && ../bin/_rust/hashprobe)" = "$before" ] || die "a Rust app's hash changed with nothing changed"
  printf 'pub fn two() {}\n' >"$repo/other/src/lib.rs"
  [ "$(cd "$repo/api" && ../bin/_rust/hashprobe)" != "$before" ] ||
    die "a Rust app's hash missed a change to its path dependency's path dependency"
  mkdir -p "$repo/qkey/src" "$repo/vend/ws/crate_a/src" "$repo/vend/ws/crates/bar/src" "$repo/far"
  printf '%s\n' '' '[dependencies.qkey]' '"path" = "../qkey"' '' '[dev-dependencies]' \
    'crate_a = { path = "../vend/ws/crate_a" }' >>"$repo/api/Cargo.toml"
  printf '%s\n' '[package]' 'name = "qkey"' >"$repo/qkey/Cargo.toml"
  printf '%s\n' '[workspace]' 'members = ["crate_a", "crates/bar"]' '' '[workspace.dependencies]' \
    'bar = { path = "crates/bar" }' >"$repo/vend/ws/Cargo.toml"
  printf '%s\n' '[package]' 'name = "crate_a"' '' '[dependencies]' 'bar = { workspace = true }' \
    >"$repo/vend/ws/crate_a/Cargo.toml"
  printf '%s\n' '[package]' 'name = "bar"' >"$repo/vend/ws/crates/bar/Cargo.toml"
  printf '%s\n' '#![doc = include_str!("../../notes.md")]' '#[path = "../../far/away.rs"]' 'mod away;' \
    >"$repo/api/src/lib.rs"
  mkdir -p "$repo/common" "$repo/lib2" "$repo/far/away"
  printf '%s\n' '[package]' 'name = "qkey"' 'build = "../common/build.rs"' '' '[lib]' 'path = "../lib2/lib.rs"' \
    >"$repo/qkey/Cargo.toml"
  printf 'mod util;\n' >"$repo/lib2/lib.rs"
  printf 'mod deeper;\n' >"$repo/far/away.rs"
  for lang in qkey/src/lib.rs vend/ws/crates/bar/src/lib.rs notes.md far/away.rs far/away/deeper.rs common/build.rs \
    lib2/lib.rs lib2/util.rs; do
    printf 'one\n' >>"$repo/$lang"
    before="$(cd "$repo/api" && ../bin/_rust/hashprobe)"
    [ "$(cd "$repo/api" && ../bin/_rust/hashprobe)" = "$before" ] || die "a Rust app's hash changed with nothing changed"
    printf 'two\n' >>"$repo/$lang"
    [ "$(cd "$repo/api" && ../bin/_rust/hashprobe)" != "$before" ] ||
      die "a Rust app's hash missed a change to $lang, which it reads from outside its folder"
  done
  [ ! -e "$repo/api/Cargo.lock" ] || die "hashing a Rust app wrote its Cargo.lock"
  outside_locks_hashed "$repo"
  cat >"$repo/tool/test/run" <<'EOF'
#!/usr/bin/env bash
. ../../lib/env.sh
. "$(dirname "$0")/../../lib/more.sh"
SCRIPT_DIR=$( cd -- "$( dirname -- "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )
source "$SCRIPT_DIR/../../lib/idiom.sh"
REAL="$(dirname "$(realpath "$0")")"
. "$REAL/../../lib/real.sh"
LIB="$(cd "$(dirname "$0")/../../lib" && pwd)"
. "$LIB/sub.sh"
declare -r D="$(dirname "$0")"
. "$D/../../lib/declared.sh"
. "$(dirname "$0")/../../lib/my lib/spaced.sh"
EOF
  mkdir -p "$repo/lib/my lib"
  cat >"$repo/lib/sub.sh" <<'EOF'
. "$(dirname "$0")/../../lib/nested.sh"
EOF
  for lang in env more idiom real declared nested "my lib/spaced"; do
    printf 'one=1\n' >"$repo/lib/$lang.sh"
  done
  for lang in env more idiom real sub declared nested "my lib/spaced"; do
    before="$(cd "$repo/tool" && ../bin/_shell/hashprobe)"
    printf 'three=3\n' >>"$repo/lib/$lang.sh"
    [ "$(cd "$repo/tool" && ../bin/_shell/hashprobe)" != "$before" ] ||
      die "a shell app's hash missed a change to lib/$lang.sh, which its test sources"
  done
  cat >"$repo/mob/Package.swift" <<'EOF'
// swift-tools-version:5.9
import PackageDescription
let package = Package(name: "Mob", dependencies: [.package(path: "../SharedKit")], targets: [.target(name: "App")])
EOF
  printf 'public let kit = 1\n' >"$repo/SharedKit/Sources/Kit/Kit.swift"
  printf 'public let extra = 1\n' >"$repo/lib/Extra.swift"
  ln -s ../../../lib/Extra.swift "$repo/mob/Sources/App/Extra.swift"
  mkdir -p "$repo/mob/Mob.xcworkspace" "$repo/mob/Mob.xcodeproj" "$repo/WsKit" "$repo/Shared"
  printf '<Workspace>\n<FileRef location = "group:../WsKit">\n</FileRef>\n</Workspace>\n' \
    >"$repo/mob/Mob.xcworkspace/contents.xcworkspacedata"
  printf '{ objects = { A = {isa = PBXFileReference; path = ../Shared/Util.swift; sourceTree = SOURCE_ROOT; }; }; }\n' \
    >"$repo/mob/Mob.xcodeproj/project.pbxproj"
  printf 'public let ws = 1\n' >"$repo/WsKit/Ws.swift"
  printf 'public let util = 1\n' >"$repo/Shared/Util.swift"
  for lang in SharedKit/Sources/Kit/Kit.swift lib/Extra.swift WsKit/Ws.swift Shared/Util.swift; do
    before="$(cd "$repo/mob" && ../bin/_ios/hashprobe)"
    printf 'public let more = 2\n' >>"$repo/$lang"
    [ "$(cd "$repo/mob" && ../bin/_ios/hashprobe)" != "$before" ] ||
      die "an iOS app's hash missed a change to $lang, which it reads from outside its folder"
  done
}

changes_hash() {
  local app="$1" lang="$2" file="$3" before probe
  probe="$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/hashprobe"
  before="$(cd "$app" && "$probe")"
  [ "$(cd "$app" && "$probe")" = "$before" ] || die "a $lang app's hash changed with nothing changed"
  printf '\n' >>"$file"
  [ "$(cd "$app" && "$probe")" != "$before" ]
}

hash_probes() {
  local repo="$1" lang
  copy_bin "$repo"
  for lang in typescript svelte javascript python rails rust ios shell; do
    printf '%s\n' '#!/usr/bin/env bash' 'set -euo pipefail' ". \"\$(dirname \"\$0\")/../lib/tree-sentinel.sh\"" tree_hash \
      >"$repo/bin/_$lang/hashprobe"
    chmod +x "$repo/bin/_$lang/hashprobe"
  done
}

reruns() {
  changes_hash "$@" || die "a $2 app's hash missed a change to $3"
}

skips() {
  ! changes_hash "$@" || die "a $2 app's hash took in $3, which it does not read"
}

never_repeats() {
  local app="$1" lang="$2" what="$3" probe
  probe="$(git -C "$app" rev-parse --show-toplevel)/bin/_$lang/hashprobe"
  [ "$(cd "$app" && "$probe")" != "$(cd "$app" && "$probe")" ] || die "$what left a $lang app a hash that repeats"
}

root_plants() {
  local repo="$1" lang="$2"
  case "$lang" in
    rust)
      printf '%s\n' '[package]' 'name = "app"' '' '[dependencies]' 'member = { path = "member" }' '' '[workspace]' \
        'exclude = ["member", "stranger"]' >"$repo/Cargo.toml"
      printf '%s\n' '[package]' 'name = "member"' >"$repo/member/Cargo.toml"
      printf '%s\n' '[package]' 'name = "stranger"' >"$repo/stranger/Cargo.toml"
      printf 'pub fn one() {}\n' | tee "$repo/member/src/lib.rs" "$repo/stranger/src/lib.rs" >/dev/null
      if [ -n "${3:-}" ]; then
        printf 'pub const DOC: &str = include_str!("../%s");\n' README.md CLAUDE.md .claude/guide.md checks/notes.md
      else
        printf 'pub fn one() {}\n'
      fi >"$repo/src/lib.rs"
      ;;
    python)
      printf '%s\n' 'version = 1' 'requires-python = ">=3.12"' '' '[[package]]' 'name = "app"' 'version = "0.1.0"' \
        'source = { virtual = "." }' 'dependencies = [{ name = "member" }]' '' '[[package]]' 'name = "member"' \
        'version = "0.1.0"' 'source = { editable = "member" }' >"$repo/uv.lock"
      printf '[project]\nname = "app"\n' | tee "$repo/pyproject.toml" "$repo/member/pyproject.toml" \
        "$repo/stranger/pyproject.toml" >/dev/null
      ;;
    rails)
      printf 'gem "member", path: "member"\n' >"$repo/Gemfile"
      printf '%s\n' 'PATH' '  remote: member' '  specs:' '    member (0.1.0)' '' 'PLATFORMS' '  ruby' '' 'DEPENDENCIES' \
        '  member!' >"$repo/Gemfile.lock"
      : >"$repo/member/Gemfile"
      : >"$repo/stranger/Gemfile"
      ;;
    ios)
      printf 'let package = Package(name: "App", dependencies: [.package(path: "member")])\n' >"$repo/Package.swift"
      printf 'let package = Package(name: "Kit")\n' | tee "$repo/member/Package.swift" "$repo/stranger/Package.swift" >/dev/null
      ;;
    typescript | svelte)
      mkdir -p "$repo/node_modules/.bin"
      printf '%s\n' '#!/usr/bin/env bash' "printf '%s\n' \"\$PWD/src/one\" \"\$PWD/member/src/one\"" \
        >"$repo/node_modules/.bin/tsc"
      chmod +x "$repo/node_modules/.bin/tsc"
      printf '{ "name": "app" }\n' | tee "$repo/package.json" "$repo/member/package.json" "$repo/stranger/package.json" >/dev/null
      printf '{}\n' >"$repo/tsconfig.json"
      ;;
    javascript)
      printf '{ "name": "app", "workspaces": ["member"] }\n' >"$repo/package.json"
      printf '{ "name": "member" }\n' | tee "$repo/member/package.json" "$repo/stranger/package.json" >/dev/null
      printf '%s\n' '{ "name": "app", "lockfileVersion": 3, "packages": { "": { "name": "app" },' \
        '"member": { "name": "member" }, "node_modules/member": { "resolved": "member", "link": true } } }' \
        >"$repo/package-lock.json"
      ;;
  esac
}

test_root_reads() {
  say "a root app's hash covers the docs and nested app folders its steps read, and no other"
  local repo lang doc
  for lang in rust python rails ios typescript svelte javascript; do
    repo="$(new_repo)"
    keep "$repo"
    hash_probes "$repo"
    mkdir -p "$repo/src" "$repo/member/src" "$repo/stranger/src" "$repo/.claude" "$repo/checks"
    printf 'one\n' | tee "$repo/src/one" "$repo/member/src/one" "$repo/stranger/src/one" "$repo/README.md" "$repo/CLAUDE.md" \
      "$repo/.claude/guide.md" "$repo/checks/notes.md" "$repo/member/.ci-timeout" >/dev/null
    root_plants "$repo" "$lang"
    export ROOT_APP=1
    reruns "$repo" "$lang" "$repo/src/one"
    reruns "$repo" "$lang" "$repo/member/src/one"
    skips "$repo" "$lang" "$repo/stranger/src/one"
    skips "$repo" "$lang" "$repo/member/.ci-timeout"
    for doc in README.md CLAUDE.md .claude/guide.md checks/notes.md; do
      skips "$repo" "$lang" "$repo/$doc"
    done
    if [ "$lang" = rust ]; then
      root_plants "$repo" rust docs
      for doc in README.md CLAUDE.md .claude/guide.md checks/notes.md; do
        reruns "$repo" rust "$repo/$doc"
      done
    fi
    unset ROOT_APP
  done
}

test_rust_includes() {
  say "a Rust app's hash covers the files outside it that its include macros name, in any form, and no other"
  local repo file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  mkdir -p "$repo/api/src" "$repo/shared"
  printf '%s\n' '[package]' 'name = "api"' >"$repo/api/Cargo.toml"
  for file in manifest joined raw code.rs table braces unread listed; do
    printf 'one\n' >"$repo/shared/$file"
  done
  cat >"$repo/api/build.rs" <<'EOF'
fn main() {}
EOF
  cat >"$repo/api/src/lib.rs" <<'EOF'
// include_str!("../../shared/unread")
/* one /* two */ include_str!("../../shared/unread") */
include!(concat!(env!("OUT_DIR"), "/made.rs"));
pub const SHOWN: &str = "include_str!(\"../../shared/unread\")";
pub fn quote<'a>(text: &'a str) -> bool { text.starts_with('"') }
pub const LISTED: &str = "../../shared/listed";
EOF
  for file in unread listed; do
    skips "$repo/api" rust "$repo/shared/$file"
  done
  cat >>"$repo/api/src/lib.rs" <<'EOF'
pub const A: &str = include_str!(concat!(env!("CARGO_MANIFEST_DIR"), "/../shared/manifest"));
pub const B: &[u8] = include_bytes!(concat!("../../", "shared/", "joined",));
pub const C: &str = include_str!(r#"../../shared/raw"#);
include! { "../../shared/braces" }
#[cfg_attr(unix, path = "../../shared/code.rs")]
mod code;
EOF
  for file in manifest joined raw code.rs braces; do
    reruns "$repo/api" rust "$repo/shared/$file"
  done
  for file in unread table listed; do
    skips "$repo/api" rust "$repo/shared/$file"
  done
  printf "macro_rules! table { (\$name:literal) => { include_str!(\$name) }; }\n" >"$repo/api/src/macros.rs"
  printf 'pub const T: &str = table!("../../shared/table");\n' >"$repo/api/src/uses.rs"
  reruns "$repo/api" rust "$repo/shared/table"
  mkdir -p "$repo/shared/cases" "$repo/api/src/cases"
  printf 'one\n' | tee "$repo/shared/cases/one.txt" "$repo/shared/cases/two.txt" "$repo/api/src/cases/one.txt" >/dev/null
  cat >"$repo/api/src/cases.rs" <<'EOF'
macro_rules! near { ($name:literal) => { include_str!(concat!("cases/", $name, ".txt")) }; }
macro_rules! far { ($name:literal) => { include_str!(concat!("../../shared/cases/", $name, ".txt")) }; }
macro_rules! tests { ($name:ident) => { include_str!(concat!("cases/", stringify!($name), ".txt")) }; }
pub const O: [&str; 3] = [near!("one"), far!("one"), tests!(one)];
EOF
  reruns "$repo/api" rust "$repo/shared/cases/one.txt"
  skips "$repo/api" rust "$repo/shared/unread"
  cat >"$repo/api/src/cases.rs" <<'EOF'
macro_rules! tests { ($name:ident) => { include_str!(concat!("../../shared/cases/", stringify!($name), ".txt")) }; }
pub const O: &str = tests!(two);
EOF
  reruns "$repo/api" rust "$repo/shared/cases/two.txt"
  skips "$repo/api" rust "$repo/shared/unread"
  cat >"$repo/api/src/cases.rs" <<'EOF'
macro_rules! both { ($dir:literal, $name:literal) => { include_str!(concat!($dir, "/", $name)) }; }
macro_rules! named { ($name:ident) => { include_str!(concat!(stringify!($name), ".txt")) }; }
pub const O: [&str; 2] = [both!("cases", "one.txt"), named!(one)];
pub const ROOT: &str = "/";
EOF
  rm "$repo/api/src/macros.rs" "$repo/api/src/uses.rs"
  {
    printf 'pub fn save() -> String {\n  let path = "%s";\n  #[cfg(unix)]\n' "$repo/shared/unread"
    printf '  let (one, path) = (1, "%s");\n  path.into()\n}\n' "$repo/shared/unread"
  } >"$repo/api/src/save.rs"
  skips "$repo/api" rust "$repo/shared/unread"
  skips "$repo/api" rust "$repo/shared/cases/two.txt"
  printf 'pub const P: &str = both!("../../shared/cases", "two.txt");\n' >>"$repo/api/src/cases.rs"
  reruns "$repo/api" rust "$repo/shared/cases/two.txt"
  skips "$repo/api" rust "$repo/shared/unread"
  rm "$repo/api/src/cases.rs"
  printf 'pub const N: &str = include_str!(concat!("names/", env!("CARGO_PKG_NAME"), ".txt"));\n' >"$repo/api/src/name.rs"
  skips "$repo/api" rust "$repo/shared/cases/one.txt"
  printf 'pub const N: &str = include_str!(concat!("../../shared/cases/", env!("CARGO_PKG_NAME"), ".txt"));\n' >"$repo/api/src/name.rs"
  reruns "$repo/api" rust "$repo/shared/cases/one.txt"
  skips "$repo/api" rust "$repo/shared/unread"
  mkdir -p "$repo/api/tests/bad"
  printf '[package]\nname = = "bad"\n' >"$repo/api/tests/bad/Cargo.toml"
  skips "$repo/api" rust "$repo/shared/unread"
  printf '[package]\nname = = "bad"\n\n[dependencies]\none = { path = "../../../shared/one" }\n' >"$repo/api/tests/bad/Cargo.toml"
  never_repeats "$repo/api" rust "a manifest that may name a crate outside the app, and cannot be read,"
  rm "$repo/api/tests/bad/Cargo.toml"
  printf 'pub const G: &str = include_str!(env!("MADE_BY_BUILD"));\n' >"$repo/api/src/guess.rs"
  never_repeats "$repo/api" rust "an include nothing could resolve"
}

test_env_files() {
  say "an app's hash covers the ignored .env files its steps load, and no other ignored file"
  local repo lang
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  printf '%s\n' '.env*' .DS_Store 'log/' 'made/' >>"$repo/.gitignore"
  for lang in javascript svelte typescript python rust rails shell; do
    mkdir -p "$repo/$lang/log" "$repo/$lang/made" "$repo/$lang/node_modules/.bin"
    printf 'ONE=1\n' >"$repo/$lang/.env"
    printf '%s\n' '#!/usr/bin/env bash' >"$repo/$lang/node_modules/.bin/tsc"
    chmod +x "$repo/$lang/node_modules/.bin/tsc"
  done
  printf '{ "scripts": { "test": "node --test" } }\n' |
    tee "$repo/javascript/package.json" "$repo/svelte/package.json" "$repo/typescript/package.json" >/dev/null
  printf '[package]\nname = "app"\n' >"$repo/rust/Cargo.toml"
  mkdir -p "$repo/rust/src"
  printf 'pub fn one() {}\n' >"$repo/rust/src/lib.rs"
  printf 'version = 1\n' | tee "$repo/python/uv.lock" "$repo/rust/Cargo.lock" >/dev/null
  : >"$repo/rails/Gemfile"
  printf 'GEM\n  specs:\n    rake (1.0)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  rake\n' >"$repo/rails/Gemfile.lock"
  printf '%s\n' '#!/usr/bin/env bash' 'echo one >made/out' >"$repo/shell/tool"
  for lang in javascript svelte typescript python rust rails shell; do
    skips "$repo/$lang" "$lang" "$repo/$lang/.env"
    skips "$repo/$lang" "$lang" "$repo/.env.local"
  done

  for lang in javascript svelte typescript; do
    printf '{ "scripts": { "test": "ONE=1 node --env-file=.env --env-file-if-exists \x27.env.late\x27 --test" } }\n' \
      >"$repo/$lang/package.json"
    reruns "$repo/$lang" "$lang" "$repo/$lang/.env"
    reruns "$repo/$lang" "$lang" "$repo/$lang/.env.late"
    skips "$repo/$lang" "$lang" "$repo/$lang/.env.unread"
    printf '{ "devDependencies": { "vitest": "latest" } }\n' >"$repo/$lang/package.json"
    reruns "$repo/$lang" "$lang" "$repo/$lang/.env.test"
    printf '{ "name": "app" }\n' >"$repo/$lang/package.json"
    skips "$repo/$lang" "$lang" "$repo/$lang/.env"
    printf 'process.loadEnvFile();\n' >"$repo/$lang/load.js"
  done
  printf '\n[[package]]\nname = "python-dotenv"\nversion = "1.0.0"\n' >>"$repo/python/uv.lock"
  printf '\n[[package]]\nname = "dotenvy"\nversion = "0.15.0"\n' >>"$repo/rust/Cargo.lock"
  printf 'GEM\n  specs:\n    dotenv (3.1.0)\n\nPLATFORMS\n  ruby\n\nDEPENDENCIES\n  dotenv\n' >"$repo/rails/Gemfile.lock"
  printf '%s\n' '#!/usr/bin/env bash' 'source .env' 'echo one >made/out' "cat \"\$(dirname \"\$0\")/made/out\"" >"$repo/shell/tool"
  for lang in javascript svelte typescript python rust rails shell; do
    reruns "$repo/$lang" "$lang" "$repo/$lang/.env"
    [ "$lang" = shell ] || reruns "$repo/$lang" "$lang" "$repo/.env.local"
    skips "$repo/$lang" "$lang" "$repo/.DS_Store"
    skips "$repo/$lang" "$lang" "$repo/$lang/.DS_Store"
    skips "$repo/$lang" "$lang" "$repo/$lang/log/test.log"
    skips "$repo/$lang" "$lang" "$repo/$lang/made/out"
  done
}

test_xcode_groups() {
  mac_only test_xcode_groups || return 0
  say "an Xcode app's hash finds each file reference through the folders of the groups that hold it"
  local repo file
  repo="$(new_repo)"
  keep "$repo"
  hash_probes "$repo"
  mkdir -p "$repo/apps/mob/App.xcodeproj" "$repo/apps/shared" "$repo/shared" "$repo/apps/Kit/Sources"
  for file in apps/shared/Util.swift shared/Util.swift apps/shared/Root.swift shared/Built.swift apps/Kit/Sources/Kit.swift \
    apps/shared/unread.swift; do
    printf 'let one = 1\n' >"$repo/$file"
  done
  printf 'let package = Package(name: "Kit")\n' >"$repo/apps/Kit/Package.swift"
  cat >"$repo/apps/mob/App.xcodeproj/project.pbxproj" <<'EOF'
// !$*UTF8*$!
{
	archiveVersion = 1;
	objects = {
		A1 = {isa = PBXProject; mainGroup = A2; projectDirPath = ""; projectRoot = ""; };
		A2 = {isa = PBXGroup; children = (A3, A6, A7, A8, ); sourceTree = "<group>"; };
		A3 /* App */ = {isa = PBXGroup; children = (A4, A5, A9, ); path = App; sourceTree = "<group>"; };
		A4 /* Views */ = {isa = PBXGroup; children = (B1, ); name = Views; sourceTree = "<group>"; };
		B1 = {isa = PBXFileReference; path = ../../shared/Util.swift; sourceTree = "<group>"; };
		A5 = {isa = PBXFileReference; path = ../shared/Root.swift; sourceTree = SOURCE_ROOT; };
		A6 = {isa = PBXFileReference; path = ../../shared/Built.swift; sourceTree = BUILT_PRODUCTS_DIR; };
		A7 = {isa = PBXFileReference; path = ../shared/Gone.swift; sourceTree = "<group>"; };
		A8 = {isa = PBXFileReference; path = usr/lib/libz.tbd; sourceTree = SDKROOT; };
		A9 = {isa = XCLocalSwiftPackageReference; relativePath = ../Kit; };
	};
	rootObject = A1;
}
EOF
  for file in shared/Util.swift shared/Root.swift Kit/Sources/Kit.swift; do
    reruns "$repo/apps/mob" ios "$repo/apps/$file"
  done
  for file in shared/Util.swift shared/Built.swift apps/shared/unread.swift; do
    skips "$repo/apps/mob" ios "$repo/$file"
  done
  reruns "$repo/apps/mob" ios "$repo/apps/shared/Gone.swift"
  mkdir -p "$repo/apps/deep/ios/App.xcodeproj"
  cat >"$repo/apps/deep/ios/App.xcodeproj/project.pbxproj" <<'EOF'
{
	objects = {
		A1 = {isa = PBXProject; mainGroup = A2; projectDirPath = ../..; projectRoot = ""; };
		A2 = {isa = PBXGroup; children = (A3, ); sourceTree = "<group>"; };
		A3 = {isa = PBXFileReference; path = shared/Util.swift; sourceTree = "<group>"; };
		A4 = {isa = PBXFileSystemSynchronizedBuildFileExceptionSet; membershipExceptions = (Info.plist, ); target = A5; };
	};
	rootObject = A1;
}
EOF
  reruns "$repo/apps/deep/ios" ios "$repo/apps/shared/Util.swift"
  skips "$repo/apps/deep/ios" ios "$repo/apps/shared/unread.swift"
  printf 'ONE = 1\n' | tee "$repo/shared/base.xcconfig" "$repo/shared/deep.xcconfig" "$repo/shared/unread.xcconfig" >/dev/null
  printf '// #include "../../shared/unread.xcconfig"\nTWO = 2\n' >"$repo/apps/mob/App.xcconfig"
  skips "$repo/apps/mob" ios "$repo/shared/base.xcconfig"
  printf '#include "../../shared/base.xcconfig"\n#include? "../../shared/late.xcconfig"\n' >>"$repo/apps/mob/App.xcconfig"
  printf '#include "deep.xcconfig"\n' >"$repo/shared/base.xcconfig"
  for file in base deep late; do
    reruns "$repo/apps/mob" ios "$repo/shared/$file.xcconfig"
  done
  skips "$repo/apps/mob" ios "$repo/shared/unread.xcconfig"
  mkdir -p "$repo/apps/mob/Tests/Bad.xcodeproj"
  printf 'objects = {\n' >"$repo/apps/mob/Tests/Bad.xcodeproj/project.pbxproj"
  skips "$repo/apps/mob" ios "$repo/shared/unread.xcconfig"
  printf 'objects = { path = ../../shared/Util.swift;\n' >"$repo/apps/mob/Tests/Bad.xcodeproj/project.pbxproj"
  never_repeats "$repo/apps/mob" ios "a project that may name files outside the app, and plutil cannot read,"
}

outside_locks_hashed() {
  local repo="$1" lang
  for lang in python rails; do
    cp "$repo/bin/_typescript/hashprobe" "$repo/bin/_$lang/hashprobe"
  done
  mkdir -p "$repo/pyapp" "$repo/pyshared/src" "$repo/pyunused" "$repo/pyws/member" "$repo/rbapp" "$repo/rbshared/lib" \
    "$repo/jsshared" "$repo/tsshared"
  printf '%s\n' 'version = 1' 'requires-python = ">=3.12"' '' '[[package]]' 'name = "pyapp"' 'version = "0.1.0"' \
    'source = { editable = "." }' 'dependencies = [{ name = "pyshared" }]' '' '[[package]]' 'name = "pyshared"' \
    'version = "0.1.0"' 'source = { editable = "../pyshared" }' '' '[[package]]' 'name = "pyunused"' 'version = "0.1.0"' \
    'source = { editable = "../pyunused" }' >"$repo/pyapp/uv.lock"
  printf 'one = 1\n' | tee "$repo/pyapp/app.py" "$repo/pyshared/src/shared.py" "$repo/pyunused/unused.py" \
    "$repo/pyws/member/member.py" >/dev/null
  printf '%s\n' 'version = 1' '' '[[package]]' 'name = "member"' 'version = "0.1.0"' \
    'source = { editable = "member" }' >"$repo/pyws/uv.lock"
  printf '3.9\n' >"$repo/pyapp/.python-version"
  changes_hash "$repo/pyapp" python "$repo/pyshared/src/shared.py" ||
    die "a Python app's hash missed a change to the uv path source it depends on"
  if changes_hash "$repo/pyapp" python "$repo/pyunused/unused.py"; then
    die "a Python app's hash took in a uv path source it does not depend on"
  fi
  changes_hash "$repo/pyws/member" python "$repo/pyws/uv.lock" ||
    die "a Python workspace member's hash missed a change to the workspace's uv.lock"
  printf '%s\n' 'PATH' '  remote: ../rbshared' '  specs:' '    rbshared (0.1.0)' '' 'PLATFORMS' '  ruby' '' \
    'DEPENDENCIES' '  rbshared!' >"$repo/rbapp/Gemfile.lock"
  printf 'gem "rbshared", path: "../rbshared"\n' >"$repo/rbapp/Gemfile"
  printf 'ONE = 1\n' | tee "$repo/rbapp/app.rb" "$repo/rbshared/lib/rbshared.rb" >/dev/null
  changes_hash "$repo/rbapp" rails "$repo/rbshared/lib/rbshared.rb" ||
    die "a Rails app's hash missed a change to a path gem in its Gemfile.lock"
  printf 'gem "x", git: "https://example.invalid/x.git"\n' >>"$repo/rbapp/Gemfile"
  printf '%s\n' '' 'GIT' '  remote: https://example.invalid/x.git' '  revision: 0123456789abcdef0123456789abcdef01234567' \
    '  specs:' '    x (1.0)' >>"$repo/rbapp/Gemfile.lock"
  lang="$repo/bundle/ruby/$(ruby -e 'print RbConfig::CONFIG["ruby_version"]')/bundler/gems/x-0123456789ab/lib"
  mkdir -p "$lang"
  printf 'X = 1\n' >"$lang/x.rb"
  if BUNDLE_PATH="$repo/bundle" changes_hash "$repo/rbapp" rails "$lang/x.rb"; then
    die "a Rails app's hash took in a git gem's checkout, which its Gemfile.lock pins by revision"
  fi
  printf '%s\n' '{ "name": "app", "lockfileVersion": 3, "packages": { "": { "name": "app" },' \
    '"../jsshared": { "name": "jsshared" }, "node_modules/jsshared": { "resolved": "../jsshared", "link": true } } }' \
    >"$repo/javascript/package-lock.json"
  printf 'export const one = 1;\n' | tee "$repo/jsshared/index.js" "$repo/tsshared/half.ts" >/dev/null
  changes_hash "$repo/javascript" javascript "$repo/jsshared/index.js" ||
    die "a JavaScript app's hash missed a change to a folder its package-lock.json links"
  changes_hash "$repo/javascript" javascript "$repo/.mocharc.yml" ||
    die "a JavaScript app's hash missed a change to a Mocha config above it"
  TSC_LISTS="$repo/tsshared/half.ts" changes_hash "$repo/typescript" typescript "$repo/tsshared/half.ts" ||
    die "a TypeScript app's hash missed a change to a file tsc reads from outside its folder"
  changes_hash "$repo/typescript" typescript "$repo/.gitattributes" ||
    die "a TypeScript app's hash missed a change to .gitattributes, which names the generated files its lint leaves out"
}

tool_inputs_hashed() {
  local repo="$1" stubs="$WORK/tool-stubs" before rc
  mkdir -p "$stubs" "$repo/rs"
  sed 's#/\.\./lib/#/lib/#' "$repo/bin/_typescript/hashprobe" >"$repo/bin/hashprobe"
  chmod +x "$repo/bin/hashprobe"
  printf '.shellcheckrc\n' >>"$repo/.gitignore"
  printf 'enable=all\n' >"$repo/.shellcheckrc"
  for rc in "$repo/.shellcheckrc" "$(dirname "$repo")/.shellcheckrc"; do
    before="$(cd "$repo" && PATH="$stubs:$PATH" bin/hashprobe)"
    printf 'disable=SC2034\n' >>"$rc"
    [ "$(cd "$repo" && PATH="$stubs:$PATH" bin/hashprobe)" != "$before" ] ||
      die "the suite's hash missed a change to $rc, which the guards' shellcheck reads"
  done
  rm "$(dirname "$repo")/.shellcheckrc"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "ShellCheck version: 1.0"' >"$stubs/shellcheck"
  chmod +x "$stubs/shellcheck"
  before="$(cd "$repo" && PATH="$stubs:$PATH" bin/hashprobe)"
  mv "$stubs/shellcheck" "$stubs/shellcheck.old"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "ShellCheck version: 2.0"' >"$stubs/shellcheck"
  chmod +x "$stubs/shellcheck"
  [ "$(cd "$repo" && PATH="$stubs:$PATH" bin/hashprobe)" != "$before" ] ||
    die "the suite's hash missed a newly installed shellcheck"
  printf '[toolchain]\nchannel = "stable"\n' >"$repo/rs/rust-toolchain.toml"
  printf '%s\n' '#!/usr/bin/env bash' 'echo "rustc 1.99.0 (abc 2099-01-01)"' >"$stubs/rustc"
  chmod +x "$stubs/rustc"
  [ "$(PATH="$stubs:$PATH" bash -c '. "$1" && toolchain_check "$2" && printf "%s\n" "${TOOLCHAIN_VERSION:-}"' _ \
    "$repo/bin/_rust/lib/toolchain.sh" "$repo/rs")" = "rustc 1.99.0 (abc 2099-01-01)" ] ||
    die "Rust's toolchain_check kept no version for a named channel"
  before="$(cd "$repo/rs" && TOOLCHAIN_VERSION=one ../bin/_rust/hashprobe)"
  [ "$(cd "$repo/rs" && TOOLCHAIN_VERSION=two ../bin/_rust/hashprobe)" != "$before" ] ||
    die "a Rust app's hash missed the active toolchain's version"
  rm -r "$repo/rs" "$repo/.shellcheckrc" "$repo/bin/hashprobe"
}
