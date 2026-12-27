#!/usr/bin/env bash

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN_STUBS="$(cd "$HERE/.." && pwd)"
# shellcheck source=../../bin/lib/cpus.sh
. "$BIN_STUBS/bin/lib/cpus.sh"
# shellcheck source=harness.sh
. "$HERE/lib/harness.sh"
# shellcheck source=coverage.sh
. "$HERE/lib/coverage.sh"
# shellcheck source=seeds.sh
. "$HERE/lib/seeds.sh"
# shellcheck source=seeds_node.sh
. "$HERE/lib/seeds_node.sh"
# shellcheck source=seeds_svelte.sh
. "$HERE/lib/seeds_svelte.sh"
# shellcheck source=svelte_plants.sh
. "$HERE/lib/svelte_plants.sh"
# shellcheck source=configs.sh
. "$HERE/lib/configs.sh"
# shellcheck source=dispatch.sh
. "$HERE/lib/dispatch.sh"
# shellcheck source=gate.sh
. "$HERE/lib/gate.sh"
# shellcheck source=ci_time.sh
. "$HERE/lib/ci_time.sh"
# shellcheck source=fingerprints.sh
. "$HERE/lib/fingerprints.sh"
# shellcheck source=root.sh
. "$HERE/lib/root.sh"
# shellcheck source=guards.sh
. "$HERE/lib/guards.sh"
# shellcheck source=guard_forms.sh
. "$HERE/lib/guard_forms.sh"
# shellcheck source=skip_plants.sh
. "$HERE/lib/skip_plants.sh"
# shellcheck source=commit.sh
. "$HERE/lib/commit.sh"
# shellcheck source=workflow.sh
. "$HERE/lib/workflow.sh"
# shellcheck source=hook_forms.sh
. "$HERE/lib/hook_forms.sh"
# shellcheck source=xcode.sh
. "$HERE/lib/xcode.sh"
# shellcheck source=plants.sh
. "$HERE/lib/plants.sh"
# shellcheck source=core.sh
. "$HERE/lib/core.sh"
# shellcheck source=scripts.sh
. "$HERE/lib/scripts.sh"
# shellcheck source=rules.sh
. "$HERE/lib/rules.sh"
# shellcheck source=language.sh
. "$HERE/lib/language.sh"
# shellcheck source=twins.sh
. "$HERE/lib/twins.sh"
# shellcheck source=knobs.sh
. "$HERE/lib/knobs.sh"
# shellcheck source=tune.sh
. "$HERE/lib/tune.sh"
# shellcheck source=lint_plants.sh
. "$HERE/lib/lint_plants.sh"
# shellcheck source=build_plants.sh
. "$HERE/lib/build_plants.sh"
# shellcheck source=test_plants.sh
. "$HERE/lib/test_plants.sh"
# shellcheck source=format_plants.sh
. "$HERE/lib/format_plants.sh"
# shellcheck source=ci_plants.sh
. "$HERE/lib/ci_plants.sh"
# shellcheck source=smoke.sh
. "$HERE/lib/smoke.sh"
# shellcheck source=same_checks.sh
. "$HERE/lib/same_checks.sh"
# shellcheck source=changed_plants.sh
. "$HERE/lib/changed_plants.sh"
# shellcheck source=changed_ci.sh
. "$HERE/lib/changed_ci.sh"
# shellcheck source=tmp.sh
. "$HERE/lib/tmp.sh"
# shellcheck source=copy_list.sh
. "$HERE/lib/copy_list.sh"
# shellcheck source=primed.sh
. "$HERE/lib/primed.sh"
# shellcheck source=survey.sh
. "$HERE/lib/survey.sh"
# shellcheck source=prime.sh
. "$HERE/lib/prime.sh"
# shellcheck source=own_venv.sh
. "$HERE/lib/own_venv.sh"
# shellcheck source=workspaces.sh
. "$HERE/lib/workspaces.sh"
# shellcheck source=built.sh
. "$HERE/lib/built.sh"
# shellcheck source=test_options.sh
. "$HERE/lib/test_options.sh"
# shellcheck source=node_helpers.sh
. "$HERE/lib/node_helpers.sh"
# shellcheck source=node_files.sh
. "$HERE/lib/node_files.sh"
# shellcheck source=node_gate.sh
. "$HERE/lib/node_gate.sh"
# shellcheck source=node_sources.sh
. "$HERE/lib/node_sources.sh"
# shellcheck source=open.sh
. "$HERE/lib/open.sh"
# shellcheck source=inputs.sh
. "$HERE/lib/inputs.sh"
# shellcheck source=language_cases.sh
. "$HERE/lib/language_cases.sh"
# shellcheck source=perl_cases.sh
. "$HERE/lib/perl_cases.sh"
# shellcheck source=repo_cases.sh
. "$HERE/lib/repo_cases.sh"
# shellcheck source=newest.sh
. "$HERE/lib/newest.sh"
# shellcheck source=advisories.sh
. "$HERE/lib/advisories.sh"
# shellcheck source=full_audit.sh
. "$HERE/lib/full_audit.sh"
unset APP_DIR FLOW_CHECKED_APP ROOT_APP
marked_scripts
SHIPPED="$BIN_STUBS"
start_work
export UV_CACHE_DIR="${UV_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/uv}"
export XDG_CACHE_HOME="$WORK/cache"
clean_audits
shipped_shellcheck

NESTED="${IN_SUITE:-}"
export IN_SUITE=1

first_time() {
  [ -z "$NESTED" ] && [ -d "${BIN_TEST_SHARED:-}" ] || return 0
  mkdir "$BIN_TEST_SHARED/ran-$1" 2>/dev/null
}

run_test() {
  first_time "$1" || return 0
  WORK="$WORK/$1"
  mkdir -p "$WORK"
  cd "$WORK" || return
  "$1"
}

run_tests() {
  run_all "$WORK/logs" run_test "$@"
}
