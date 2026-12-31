#!/usr/bin/env bash

takes_rubocop() {
  ! [[ "$1" =~ ^db/[^/]*schema\.rb$ ]] && [[ $'\n'"$TARGET_FILES"$'\n' == *$'\n'"$1"$'\n'* ]]
}

rubocop_command() {
  FILES=()
  RUBOCOP=(bundle exec rubocop --no-parallel --enable-pending-cops --format quiet --display-cop-names)
  if [ "$ALL_FILES" -eq 1 ] && [ "${#OTHER_APPS[@]}" -eq 0 ] && ! compgen -G "db/*schema.rb" >/dev/null; then
    return 0
  fi
  TARGET_FILES="$(bundle exec rubocop --list-target-files)" || return 1
  pick_files takes_rubocop
  RUBOCOP+=(--force-exclusion ${FILES[@]+"${FILES[@]}"})
  [ "${#FILES[@]}" -gt 0 ] || RUBOCOP=()
}

is_source() {
  case "$1" in
    app/*.rb | lib/*.rb) return 0 ;;
    *) return 1 ;;
  esac
}

is_test() {
  case "$1" in
    test/system/* | test/dummy/* | test/fixtures/*) return 1 ;;
    test/*_test.rb) return 0 ;;
    *) return 1 ;;
  esac
}

minitest_file() {
  LC_ALL=C grep -qE '^[[:space:]]*(class .*<.*(Mini[Tt]est::|TestCase|IntegrationTest)|(require(_relative)?|load)[ (].*(test_helper|minitest))' "$1"
}

is_stray_test() {
  case "$1" in
    test/* | vendor/*) return 1 ;;
    *_test.rb) ! is_source "$1" && minitest_file "$1" ;;
    *) return 1 ;;
  esac
}

test_for_source() {
  local rel="${1#app/}"
  echo "test/${rel%.rb}_test.rb"
}

source_for_test() {
  local rel="${1#test/}"
  rel="${rel%_test.rb}.rb"
  case "$rel" in
    lib/*)
      if [ ! -f "$rel" ] && [ -f "app/$rel" ]; then
        rel="app/$rel"
      fi
      printf '%s\n' "$rel"
      ;;
    *) printf 'app/%s\n' "$rel" ;;
  esac
}
