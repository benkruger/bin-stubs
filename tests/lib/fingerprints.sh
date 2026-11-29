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
  before="$(cd "$repo/api" && ../bin/_rust/hashprobe)"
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
  for lang in qkey/src/lib.rs vend/ws/crates/bar/src/lib.rs notes.md far/away.rs; do
    printf 'one\n' >"$repo/$lang"
    before="$(cd "$repo/api" && ../bin/_rust/hashprobe)"
    printf 'two\n' >>"$repo/$lang"
    [ "$(cd "$repo/api" && ../bin/_rust/hashprobe)" != "$before" ] ||
      die "a Rust app's hash missed a change to $lang, which it reads from outside its folder"
  done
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
  printf 'A = {isa = PBXFileReference; path = ../Shared/Util.swift; sourceTree = SOURCE_ROOT; };\n' \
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
