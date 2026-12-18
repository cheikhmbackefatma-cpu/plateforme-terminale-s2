#!/usr/bin/env bash
# Lance les migrations et les tests SQL sur un Postgres local jetable.
# Usage : supabase/tests/run.sh  (nécessite postgresql installé)
set -euo pipefail
DIR="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
PGBIN="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"
"$PGBIN/initdb" -D "$TMP/data" -U postgres >/dev/null
"$PGBIN/pg_ctl" -D "$TMP/data" -o "-k $TMP -c listen_addresses=''" -l "$TMP/log" start >/dev/null
trap '"$PGBIN/pg_ctl" -D "$TMP/data" stop -m immediate >/dev/null; rm -rf "$TMP"' EXIT
PSQL=(psql -h "$TMP" -U postgres -d postgres -v ON_ERROR_STOP=1 -q)
"${PSQL[@]}" -f "$DIR/tests/stub_supabase.sql"
for f in "$DIR"/migrations/*.sql; do "${PSQL[@]}" -f "$f"; done
for f in "$DIR"/tests/test_*.sql; do
  echo "== $(basename "$f")"
  "${PSQL[@]}" -c "begin" -f "$f" -c "rollback" || exit 1
done
