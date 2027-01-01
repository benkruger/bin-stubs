#!/usr/bin/env bash

migrate() {
  : >"$log"
  run_log env -u PGHOST -u PGHOSTADDR -u PGSERVICE PGDATABASE=app PATH="$repo/.stubs:$PATH" STUB_LOG="$log" "$@" "$app/bin/migrate"
}

test_migrate() {
  say "${lang:?} bin/migrate applies the release in data/ to a database on this computer, and to no other"
  local repo app log
  repo="$(new_repo)"
  keep "$repo"
  app="$repo/$lang"
  log="$repo/stub.log"
  give_bin "$lang" "$app"
  saying "$repo/.stubs/psql" "{ echo \"\$PGDATABASE \$*\"; cat release.sql; } >>\"\$STUB_LOG\"" "exit \"\${STUB_RC:-0}\""
  migrate
  assert_rc 1 "$lang bin/migrate with no data folder"
  assert_eq "$(cat "${LAST_LOG}")" "bin/migrate: no data/release.sql in the app or at the top of the repo" "what it said"
  mkdir "$repo/data"
  echo "the repo's release" >"$repo/data/release.sql"
  migrate PGHOST=localhost
  assert_rc 0 "$lang bin/migrate with data at the top of the repo"
  assert_eq "$(cat "$log")" $'app --no-psqlrc --set=ON_ERROR_STOP=1 --echo-all --file=release.sql\nthe repo\'s release' "what it ran"
  mkdir "$app/data"
  echo "the app's release" >"$app/data/release.sql"
  migrate
  assert_rc 0 "$lang bin/migrate with data in the app"
  grep -qx "the app's release" "$log" || die "$lang bin/migrate left the app's own release out"
  migrate STUB_RC=3
  assert_rc 3 "$lang bin/migrate with a release that fails"
  migrate PGHOST=db.example.com
  assert_rc 1 "$lang bin/migrate on another computer"
  assert_eq "$(cat "${LAST_LOG}")" \
    "bin/migrate: db.example.com is not this computer; only a deploy changes another one's database" "what it said"
  [ ! -s "$log" ] || die "$lang bin/migrate connected to another computer"
  migrate PGDATABASE=
  assert_rc 1 "$lang bin/migrate with no database named"
  assert_eq "$(cat "${LAST_LOG}")" "bin/migrate: set PGDATABASE to the name of the app's database" "what it said"
}
