#!/bin/sh
set -eu
cd "$(dirname "$0")/../.."
PG_BIN=${PG_BIN:-/opt/homebrew/opt/postgresql@17/bin}
cluster=$(mktemp -d /tmp/saha-booking-validation.XXXXXX)
cleanup() {
 "$PG_BIN/pg_ctl" -D "$cluster/data" stop -m fast >/dev/null 2>&1 || true
 # Retain test logs on failures; never remove an unverified directory.
}
trap cleanup EXIT INT TERM
"$PG_BIN/initdb" -D "$cluster/data" -U bootstrap -A trust >/dev/null
mkdir "$cluster/socket"
"$PG_BIN/pg_ctl" -D "$cluster/data" -l "$cluster/server.log" -o "-c listen_addresses='' -c unix_socket_directories='$cluster/socket' -c unix_socket_permissions=0700" start >/dev/null
export PGHOST="$cluster/socket" PGUSER=bootstrap PGDATABASE=postgres
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 <<'SQL' >/dev/null
CREATE ROLE postgres LOGIN CREATEROLE BYPASSRLS;
ALTER DATABASE postgres OWNER TO postgres;
GRANT ALL ON SCHEMA public TO postgres;
SQL
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/phase1_auth_fixture.sql >/dev/null
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 <<'SQL' >/dev/null
ALTER FUNCTION public.rls_auto_enable() OWNER TO postgres;
GRANT anon,authenticated,service_role TO postgres WITH ADMIN OPTION;
GRANT INSERT,UPDATE,DELETE ON auth.users,auth.sessions,auth.mfa_factors TO postgres;
CREATE SCHEMA storage AUTHORIZATION postgres;
CREATE TABLE storage.buckets(id text PRIMARY KEY,name text,public boolean,file_size_limit bigint,allowed_mime_types text[]);
CREATE TABLE storage.objects(id uuid DEFAULT gen_random_uuid(),name text,bucket_id text);
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT ALL ON storage.buckets,storage.objects TO postgres;
GRANT USAGE ON SCHEMA storage TO authenticated;
GRANT SELECT,INSERT,UPDATE,DELETE ON storage.objects TO authenticated;
ALTER TABLE storage.objects OWNER TO postgres;
SQL
export PGUSER=postgres
for migration in supabase/migrations/202611*.sql; do
 "$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -1 -f "$migration" >"$cluster/migration.log" 2>&1 || { tail -n 15 "$cluster/migration.log"; exit 1; }
done
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/super_admin_access_codes.sql
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/synthetic_super_admin_cleanup.sql
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/booking_management.sql
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/booking_workflow.sql
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/customer_discovery.sql
# Two independent sessions compete for exactly the same physical slot.
"$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/booking_concurrency_fixture.sql >/dev/null
set +e
("$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/booking_concurrency_request.sql >"$cluster/race1.log" 2>&1) & first=$!
("$PG_BIN/psql" -X -v ON_ERROR_STOP=1 -f supabase/tests/booking_concurrency_request.sql >"$cluster/race2.log" 2>&1) & second=$!
wait "$first"; a=$?
wait "$second"; b=$?
set -e
if { [ "$a" -eq 0 ] && [ "$b" -ne 0 ]; } || { [ "$a" -ne 0 ] && [ "$b" -eq 0 ]; }; then
 count=$("$PG_BIN/psql" -X -At -c "SELECT count(*) FROM public.booking_slot_claims WHERE venue_id='f3000000-0000-4000-8000-000000000001'")
 [ "$count" = 1 ] || exit 1
 echo 'PASS: exactly one concurrent reservation committed'
else cat "$cluster/race1.log" "$cluster/race2.log"; exit 1; fi
echo "PASS: full fresh-cluster migration chain and booking integration suite; logs: $cluster"
