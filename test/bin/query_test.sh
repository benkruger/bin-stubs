#!/usr/bin/env bash
set -euo pipefail
# shellcheck source=../lib/suite.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/../lib/suite.sh"

test_query() {
  say "query"
  local stubs log want conn
  stubs="$WORK/query-stubs"
  log="$WORK/query.log"
  mkdir -p "$stubs"
  cat >"$stubs/psql" <<'EOF'
#!/usr/bin/env bash
if [ "$3" = --tuples-only ]; then
  [ -z "${STUB_LOG:-}" ] || printf '%s\n' "$*" >"$STUB_LOG.writes"
  printf '%s\n' "$QUERY_WRITES"
  exit 0
fi
printf 'psql %s\n' "$*" >>"$STUB_LOG"
EOF
  chmod +x "$stubs/psql"
  run_log "$BIN_STUBS/bin/query"
  assert_rc 2 "bin/query with no statement"
  run_log "$BIN_STUBS/bin/query" "select 1" "select 2"
  assert_rc 2 "bin/query with two statements"
  : >"$log"
  run_log env QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" '\! touch pwned'
  assert_rc 2 "bin/query with a psql backslash command"
  grep -q "takes one statement that reads" "${LAST_LOG}" || die "bin/query ran a psql backslash command"
  [ ! -s "$log" ] || die "bin/query handed a backslash command to psql"
  for want in "BEGIN READ WRITE; SELECT 1" "START TRANSACTION READ WRITE" "SET TRANSACTION READ WRITE" \
    "select 1; select 2" "select '' as x; commit" "insert into t values (1)" "/* x; */ begin" \
    $'select 1; -- a\ncommit' "select 1; /* a */ commit" "select 1; 'x'"; do
    run_log env QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "$want"
    assert_rc 2 "bin/query with: $want"
    grep -q "takes one statement that reads" "${LAST_LOG}" || die "bin/query ran: $want"
    [ ! -s "$log" ] || die "bin/query handed psql: $want"
  done
  for want in "select ';' as x;" "with t as (select 1) select * from t" "(select 1)" \
    "-- note"$'\n'"select 1" "select \"a;b\" from t" \
    "select 1; -- every row" "select 1; /* every row; */" $'select 1; -- a\n-- b\n' "/* first */ select 1;"; do
    : >"$log"
    run_log env QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "$want"
    assert_rc 0 "bin/query with: $want"
  done
  : >"$log"
  run_log env QUERY_WRITES="app can change t" PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 1 "bin/query as a role that can write"
  grep -qx "app can change t" "${LAST_LOG}" || die "bin/query did not say what the role can change"
  grep -q "set PGUSER to a role that can only read" "${LAST_LOG}" || die "bin/query ran as a role that can write"
  [ ! -s "$log" ] || die "bin/query ran a statement as a role that can write"
  want="every role can create objects in schema public; have its owner run REVOKE CREATE ON SCHEMA public FROM PUBLIC"
  run_log env QUERY_WRITES="$want" PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 1 "bin/query where every role can create objects"
  grep -qxF "$want" "${LAST_LOG}" || die "bin/query did not name the schema every role can create objects in"
  if grep -q "set PGUSER" "${LAST_LOG}"; then
    die "bin/query asked for another role where every role can create objects"
  fi
  run_log env QUERY_WRITES="$want"$'\n'"app can change t" PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  grep -q "set PGUSER to a role that can only read" "${LAST_LOG}" || die "bin/query hid that the role itself can write"
  run_log env QUERY_WRITES= PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 1 "bin/query with no answer on what the role can change"
  [ ! -s "$log" ] || die "bin/query ran a statement for a role it had to refuse"
  run_log env -u PGOPTIONS QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  assert_rc 0 "bin/query"
  conn="client_encoding=UTF8 options='-c default_transaction_read_only=on -c standard_conforming_strings=on'"
  grep -qxF "psql --no-psqlrc --set=ON_ERROR_STOP=1 --dbname=$conn --command select 1" "$log" ||
    die "bin/query did not connect read-only and in UTF-8 through options a service file cannot override"
  grep -qF -- "--dbname=$conn" "$log.writes" || die "bin/query judged the role on another connection"
  grep -q "WHERE pg_has_role(m.oid, 'MEMBER')" "$log.writes" ||
    die "bin/query judged only the role it connects as, not every role it can SET ROLE to"
  for want in "m.rolname IN ('pg_execute_server_program', 'pg_write_server_files')" \
    "has_database_privilege(m.oid, current_database(), 'CREATE')" "has_schema_privilege(m.oid, n.oid, 'CREATE')" \
    "has_schema_privilege('public', n.oid, 'CREATE')" "' FROM PUBLIC'" \
    "c.relowner = m.oid" "'INSERT, UPDATE, DELETE, TRUNCATE, TRIGGER'" "has_any_column_privilege(m.oid, c.oid, 'INSERT, UPDATE')" \
    "has_sequence_privilege(m.oid, c.oid, 'USAGE, UPDATE')"; do
    grep -qF "$want" "$log.writes" || die "bin/query does not check: $want"
  done
  : >"$log"
  run_log env PGOPTIONS="-c default_transaction_read_only=off" QUERY_WRITES=none PATH="$stubs:$PATH" STUB_LOG="$log" "$BIN_STUBS/bin/query" "select 1"
  grep -qF "options='-c default_transaction_read_only=off -c default_transaction_read_only=on -c standard_conforming_strings=on'" "$log" ||
    die "a PGOPTIONS that turns writes on was not overridden"
}

run_tests test_query
