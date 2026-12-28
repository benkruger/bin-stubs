#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../../lib/suite.sh"
load inputs knobs language lint_plants twins

test_shell_lint_batches() {
  say "shell bin/lint runs shellcheck on every CPU and prints each batch whole, in order"
  local lang=shell repo app stub="$WORK/two-cpus" name
  fresh_app
  fake_cpus "$stub" 2
  for name in aa bb cc dd; do
    printf '%s\n' '#!/usr/bin/env bash' "echo $name" >"$app/$name"
    chmod +x "$app/$name"
  done
  cat >"$stub/shellcheck" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
: >"$MEET/$$"
for _ in $(seq 1 100); do
  [ "$(find "$MEET" -type f | wc -l)" -lt 2 ] || break
  sleep 0.1
done
[ "$(find "$MEET" -type f | wc -l)" -ge 2 ] || echo "shellcheck ran one batch at a time"
shift 3
printf 'checked %s\n' "$@"
case " $* " in
  *" cc "*)
    sleep 0.3
    exit 1
    ;;
esac
exit 2
EOF
  chmod +x "$stub/shellcheck"
  export MEET="$WORK/meet"
  mkdir "$MEET"
  run_log on_cpus "$stub" APP_DIR="$app" "$repo/bin/_shell/lint" --all
  assert_rc 2 "shell bin/lint with one batch that exits 1 and one that exits 2"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf 'checked %s\n' aa add bb cc dd test/add_test.sh test/run)" "what shell bin/lint printed"
  fake_cpus "$stub" 1
  rm -r "$MEET"
  mkdir "$MEET"
  run_log on_cpus "$stub" BIN_KNOB_BATCHES=2 APP_DIR="$app" "$repo/bin/_shell/lint" --all
  unset MEET
  assert_rc 2 "shell bin/lint on one core with its batches knob at 2"
  assert_eq "$(cat "${LAST_LOG}")" "$(printf 'checked %s\n' aa add bb cc dd test/add_test.sh test/run)" \
    "what shell bin/lint printed with its batches knob at 2"
}

language_sections shell lint_plants named refusals
run_tests test_shell_lint_batches
