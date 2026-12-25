#!/usr/bin/env bash

# shellcheck source=toolchain.sh
. "$(dirname "${BASH_SOURCE[0]}")/toolchain.sh"

xcode_projects() {
  local project
  if [[ "$1" == *.xcodeproj ]]; then
    printf '%s\n' "$1"
    return 0
  fi
  while IFS= read -r project; do
    [[ "$project" == */Pods/* ]] || printf '%s\n' "${project%/project.pbxproj}"
  done < <(workspace_projects "$1")
}

xcode_schemes() {
  local place scheme
  {
    printf '%s\n' "$1"
    xcode_projects "$1"
  } | sort -u | while IFS= read -r place; do
    for scheme in "$place"/xcshareddata/xcschemes/*.xcscheme; do
      [ ! -f "$scheme" ] || printf '%s\n' "$scheme"
    done
  done
}

xcode_scheme() {
  local name="${1%.*}" schemes
  schemes="$(xcode_schemes "$1" | sed 's|.*/||; s|\.xcscheme$||')"
  if [ -n "$schemes" ] && [[ "$schemes" != *$'\n'* ]]; then
    name="$schemes"
  fi
  printf '%s\n' "$name"
}

xcode_left_out() {
  local only="${1:-}" container="${XCODE_ARGS[1]}" scheme project plan named projects=()
  named="$(xcode_schemes "$container" | while IFS= read -r scheme; do
    [ -z "$only" ] || [ "${scheme##*/}" = "$only.xcscheme" ] || continue
    perl -ne 'print "$1\n" while /\bBlueprintName\s*=\s*"([^"]*)"/g' "$scheme"
    while IFS= read -r plan; do
      plan="$(dirname "${scheme%/xcshareddata/*}")/$plan"
      [ ! -f "$plan" ] || jq -r '.testTargets[]?.target.name' "$plan"
    done < <(perl -ne 'print "$1\n" while /\breference\s*=\s*"container:([^"]*)"/g' "$scheme")
  done)"
  [ -n "$named" ] || return 0
  while IFS= read -r project; do
    projects+=("$project")
  done < <(xcode_projects "$container")
  for project in ${projects[@]+"${projects[@]}"}; do
    plutil -convert json -o - "$project/project.pbxproj"
  done | jq -rs --arg named "$named" '
    def file: (.path // .name // "") | split("/") | last;
    [.[].objects | . as $all | .[] | select((.isa // "") | test("^PBX(Native|Aggregate|Legacy)Target$"))
      | {
          name,
          native: (.isa == "PBXNativeTarget"),
          product: ($all[.productReference // ""] // {} | file),
          needs: [.dependencies[]? | $all[.] | $all[.target // ""].name // .name // $all[.targetProxy // ""].remoteInfo],
          files: [.buildPhases[]? | $all[.].files[]? | $all[.] | $all[.fileRef // ""] // empty | file]
        }] as $targets
    | def reached: . as $names
        | [$targets[] | select(.name | IN($names[]))] as $on
        | $names + [$on[].needs[]] + [$targets[] | select(.product != "" and (.product | IN($on[].files[]))) | .name] | unique;
    ($named | split("\n") | unique | until(. == reached; reached)) as $built
    | $targets[] | select(.native and (.name | IN($built[]) | not)) | .name'
}

xcode_container() {
  local found
  for found in *.xcworkspace *.xcodeproj; do
    [ -e "$found" ] || continue
    case "$found" in
      *.xcworkspace) XCODE_ARGS=(-workspace "$found") ;;
      *) XCODE_ARGS=(-project "$found") ;;
    esac
    XCODE_ARGS+=(-scheme "$(xcode_scheme "$found")" -clonedSourcePackagesDirPath "$PWD/.build/xcode-packages")
    return 0
  done
  return 1
}

XCODE_ASIDE=""
XCODE_MOVED=()

xcode_put_back() {
  local at
  for at in ${XCODE_MOVED[@]+"${!XCODE_MOVED[@]}"}; do
    [ ! -e "$XCODE_ASIDE/$at" ] || mv "$XCODE_ASIDE/$at" "${XCODE_MOVED[$at]}" || true
  done
}

xcode_set_aside() {
  local file at state="$PWD/.build/xcode-packages/workspace-state.json"
  XCODE_MOVED=()
  while IFS= read -r -d '' file; do
    XCODE_MOVED+=("$file")
  done < <(find "${XCODE_ARGS[1]}" -path '*/xcshareddata/swiftpm/Package.resolved' -print0)
  [ ! -f "$state" ] || XCODE_MOVED+=("$state")
  for at in ${XCODE_MOVED[@]+"${!XCODE_MOVED[@]}"}; do
    mv "${XCODE_MOVED[$at]}" "$XCODE_ASIDE/$at" || return 1
  done
}

xcode_pins_aside() {
  if xcode_set_aside && "$@"; then
    return 0
  fi
  xcode_put_back
  return 1
}

xcode_destination() {
  local derived="$1" destination
  if [ -n "${IOS_DESTINATION:-}" ]; then
    printf '%s\n' "$IOS_DESTINATION"
    return 0
  fi
  destination="$(xcodebuild -showdestinations "${XCODE_ARGS[@]}" -disableAutomaticPackageResolution -derivedDataPath "$derived" 2>/dev/null |
    awk '/Ineligible destinations/ { exit }
      match($0, /\{ platform:(iOS Simulator|macOS), (arch:[^,]+, )?id:[0-9A-F-]+,/) {
        found = substr($0, RSTART, RLENGTH)
        arch = ""
        if (match(found, /arch:[^,]+/)) arch = ",arch=" substr(found, RSTART + 5, RLENGTH - 5)
        sub(/.*id:/, "", found)
        sub(/,$/, "", found)
        print "id=" found arch
        exit
      }')"
  if [ -z "$destination" ]; then
    echo "xcodebuild lists no iOS Simulator or Mac to run ${XCODE_ARGS[3]} on; set IOS_DESTINATION" >&2
    return 1
  fi
  printf '%s\n' "$destination"
}

xcode_loose_targets() {
  xcodebuild -showBuildSettings -json "${XCODE_ARGS[@]}" -disableAutomaticPackageResolution \
    -derivedDataPath "$PWD/.build/xcode-build" build-for-testing |
    jq -r '.[] | select(.buildSettings.PROJECT_FILE_PATH | test("/(Pods|\\.build|SourcePackages)/") | not)
      | select(.buildSettings.SWIFT_TREAT_WARNINGS_AS_ERRORS != "YES" or .buildSettings.GCC_TREAT_WARNINGS_AS_ERRORS != "YES")
      | .target'
}
