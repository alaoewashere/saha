#!/bin/sh
set -eu

# Runs only against a throwaway local database named saha_identity_lifecycle_*.
# Seed the marked fixture as the local bootstrap role, then set PGUSER=postgres.
# Requires PGHOST to be an absolute Unix-socket directory; no URI/TCP target is accepted.
case "${PGHOST-}" in
  /*) ;;
  *) echo "BLOCKED: PGHOST must be an absolute local Unix-socket directory" >&2; exit 2 ;;
esac
case "${PGDATABASE-}" in
  saha_identity_lifecycle_*) ;;
  *) echo "BLOCKED: PGDATABASE must start with saha_identity_lifecycle_" >&2; exit 2 ;;
esac
if [ -n "${PGHOSTADDR-}" ] || [ -n "${PGSERVICE-}" ] || [ -n "${PGSERVICEFILE-}" ]; then
  echo "BLOCKED: TCP or service-file connection overrides are not allowed" >&2
  exit 2
fi
if [ "${PGUSER-}" != postgres ]; then
  echo "BLOCKED: PGUSER must be the isolated migration role postgres" >&2
  exit 2
fi

psql_local() {
  psql -X -q -v ON_ERROR_STOP=1 -At -d "$PGDATABASE" "$@"
}

fixture_count=$(psql_local -c "SELECT count(*) FROM auth.users WHERE id IN (
  'c8100000-0000-4000-8000-000000000002',
  'c8100000-0000-4000-8000-000000000003'
);")
if [ "$fixture_count" != 2 ]; then
  echo "BLOCKED: exact competing successor fixtures are not pre-seeded" >&2
  exit 2
fi
active_target=$(psql_local -c "SELECT count(*) FROM public.platform_roles
  WHERE user_id = 'd1000000-0000-4000-8000-000000000001'
    AND role = 'super_admin' AND revoked_at IS NULL;")
if [ "$active_target" != 1 ]; then
  echo "BLOCKED: expected isolated active outgoing Super Admin is absent" >&2
  exit 2
fi

run_transition() {
  operation_id=$1
  successor_id=$2
  psql_local -c "SELECT app_private.prepare_super_admin_identity_retirement(
    '$operation_id',
    'd1000000-0000-4000-8000-000000000001',
    '$successor_id',
    'concurrent idempotency test', 'local-test-change-reference'
  );" 2>/dev/null
}

umask 077
first_out=''
second_out=''
cleanup_outputs() {
  case "${first_out-}" in *saha-idlife-first.*) unlink "$first_out" 2>/dev/null || true ;; esac
  case "${second_out-}" in *saha-idlife-second.*) unlink "$second_out" 2>/dev/null || true ;; esac
}
trap cleanup_outputs EXIT HUP INT TERM
first_out=$(mktemp "${TMPDIR:-/tmp}/saha-idlife-first.XXXXXX")
second_out=$(mktemp "${TMPDIR:-/tmp}/saha-idlife-second.XXXXXX")
case "$first_out:$second_out" in
  *saha-idlife-first.*:*saha-idlife-second.*) ;;
  *) echo "BLOCKED: concurrent output paths failed validation" >&2; exit 2 ;;
esac
umask 077
run_transition c8400000-0000-4000-8000-000000000001 c8100000-0000-4000-8000-000000000002 >"$first_out" & first_pid=$!
run_transition c8400000-0000-4000-8000-000000000002 c8100000-0000-4000-8000-000000000003 >"$second_out" & second_pid=$!
first_status=0
second_status=0
wait "$first_pid" || first_status=$?
wait "$second_pid" || second_status=$?
if { [ "$first_status" -eq 0 ] && [ "$second_status" -eq 0 ]; } || { [ "$first_status" -ne 0 ] && [ "$second_status" -ne 0 ]; }; then
  echo "FAIL: competing handovers did not yield exactly one winner" >&2
  exit 1
fi
winner_output=$first_out
if [ "$first_status" -ne 0 ]; then winner_output=$second_out; fi
if [ "$(cat "$winner_output")" != auth_delete_pending ]; then
  echo "FAIL: winning concurrent handover returned an unexpected stage" >&2
  exit 1
fi

assertions=$(psql_local <<'SQL'
SELECT (SELECT count(*) FROM app_private.identity_lifecycle_operations
        WHERE operation_id IN ('c8400000-0000-4000-8000-000000000001', 'c8400000-0000-4000-8000-000000000002')
          AND stage = 'auth_delete_pending') = 1
   AND (SELECT count(*) FROM app_private.platform_role_history
        WHERE operation_id IN ('c8400000-0000-4000-8000-000000000001', 'c8400000-0000-4000-8000-000000000002')
          AND event_type = 'handover') = 1
   AND (SELECT count(*) FROM public.platform_roles
        WHERE role = 'super_admin' AND revoked_at IS NULL) = 1
   AND EXISTS (SELECT 1 FROM public.platform_roles
               WHERE user_id IN ('c8100000-0000-4000-8000-000000000002', 'c8100000-0000-4000-8000-000000000003')
                 AND role = 'super_admin' AND revoked_at IS NULL);
SQL
)
if [ "$assertions" != t ]; then
  echo "FAIL: concurrent calls left inconsistent role/history state" >&2
  exit 1
fi
echo "PASS: competing handovers serialized to one operation and one active successor"
echo "NOTE: fixture rows remain only in this disposable test database; discard that database after the suite."
