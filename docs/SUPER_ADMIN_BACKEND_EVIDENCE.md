# Super Admin backend evidence — 2026-11-30

## Target and migration

- Target is Development project `saha-publishing-dev` (`aqoqjretewnlmigaeqnf`), PostgreSQL 17.12. The migration was sent through the Supabase connection explicitly linked to that project. Production was not queried or changed.
- The prior booking migration is present in the Development ledger as `20261126135224_202611200002_booking_management`. The local SQL hash is `02d59c6c5e797949066973be58e27f4912bd38d7c81f4bd45879575ccbe1312c`.
- One additive migration was applied: `supabase/migrations/20261130160000_super_admin_operations.sql`.
- Local SHA-256: `1bdb6f58079c376fa5a403454555c0ac571a05d48cfff6e8a9ce96550fc6642d`.
- Development ledger entry: `20261130141309_super_admin_operations`.
- Pre-migration Development backup: `/Users/iconicali/.saha-backups/saha-publishing-dev-super-admin-pre-migration-20261130T133619Z.dump`, 955,104 bytes, SHA-256 `13cc35426d575d36dfa61087ba2ddbcf18b8bba2253f2e2ff1de21adae67c810`. `pg_restore --list` succeeded with 939 entries.
- Before apply, the complete SQL ran in a transaction and was rolled back. All migration preconditions and its end-of-migration assertions passed. The apply then succeeded through the Development project connection.

## Security checklist

| Requirement | Result | Evidence |
| --- | --- | --- |
| Fixed `search_path` | Pass | Post-apply catalog check: all 23 new functions have a fixed `search_path`. RPCs and triggers use an empty path and schema-qualified references. |
| Revoke `EXECUTE` from `PUBLIC` and `anon` | Pass | Catalog ACL check: 0 of 23 new functions grant execution to `PUBLIC`; 0 of 23 are executable by `anon`. The check also found 0 executable by `service_role`. Authenticated users receive only the intended RPC/helper grants. |
| `auth.uid()` and Super Admin authorization | Pass | Migration assertion checked all 17 admin RPC definitions for both `auth.uid()` and `app_private.is_super_admin()`. Post-apply readback: 17/17. Customer review submission separately verifies the active customer session. |
| Row-level security | Pass | RLS is enabled on all five new tables: customer suspensions, refund cases, booking disputes, venue reviews, and admin notifications. Table grants are constrained by policies; privileged writes run through security-definer RPCs. |
| Audit written in the same transaction | Pass | Each of the eight business mutation RPCs writes `audit_events` in its own database transaction. If the audit insert fails, the operation rolls back. The post-apply function-definition check found audit writes in all eight mutation RPCs. |
| No secrets in audit text | Pass | Mutation reasons pass through `app_private.safe_admin_text`; audit read uses the same redaction helper. A live read-only check redacted password, secret, email, and account-number examples. Mutation before/after JSON contains operational state, not credentials or payment destination values. |

## Workflows and data boundaries

- Booking decisions are available through `admin_list_bookings` and `admin_decide_booking`. Confirmation requires a verified payment amount. Cancellation can create a refund case only from a verified amount and notifies the customer and field owner. Decisions are audited.
- Customer suspension and unsuspension are available through `admin_set_customer_suspension`. The operation updates the Auth ban and revokes active sessions atomically with its audit. Accounts with active platform roles or field memberships are ineligible.
- Subscription listing uses `admin_list_subscriptions`; `admin_extend_trial` adds exactly seven days to an active trial and requires a reason.
- Refund cases are bounded by the verified payment amount. Decisions and disputes notify both the customer and field owner. These records do not transfer money.
- Reviews are immutable after submission; moderators can hide or show a review with a required reason and audit event.
- The notifications feed is populated for waiting applications, booking payment submissions, and subscription payment proofs. Existing waiting applications and proofs are backfilled idempotently.
- `admin_list_audit_events` exposes redacted reasons rather than raw audit text.
- Booking and subscription analytics are separate invoker-security views grouped by market and currency. Values in IQD and TRY are never combined.

## Verification limits

Development enforces one active Super Admin. The existing authorized account was used for the authenticated test session rather than replacing it or creating a second active administrator. Credentials remain only in the Git-ignored `apps/admin-web/.env.local`; Playwright storageState is outside the repository at `/Users/iconicali/.saha-secrets/playwright/super-admin-development.json` with mode `0600`. No account handover or security-policy weakening was performed. The live route captures cover reads; mutation paths have not been exercised against existing customer or owner records.

The attached prompt's section 11 test plan was reviewed. Repository tests assert privileged RPC authorization/auditing and market-currency grouping at source level, but do not execute the section 11 end-to-end mutations. Those live mutation checks remain unverified because Development has no isolated Super Admin test account or disposable fixture set; using current customers/owners would change real Development records, and temporarily transferring the sole administrator role would risk access and violate the current security boundary.

## Live Development integration check — 2026-11-30

The founder signed in through the local admin app and verified an existing access code. The live browser session opened the protected dashboard on Development. The initial live Bookings read failed because `auth.users.email` is `varchar` while `admin_list_bookings` declared a `text` result. Forward migration `20261130160001_fix_admin_bookings_email_type.sql` casts that column to `text`; the live Bookings page then displayed four real rows, including a confirmed booking with a verified IQD 10,000 payment. The initial Reports read failed because its security-invoker subscription view lacked underlying table grants. Forward migration `20261130160002_grant_admin_subscription_analytics_reads.sql` grants `SELECT` on those two source tables to `authenticated`, whose existing RLS SELECT policies require `app_private.is_super_admin()`. The live Reports page then displayed booking and subscription totals by IQ/IQD; the Activity log loaded with access codes redacted.

The two corrective migrations and a third, `20261130160003_fix_admin_customers_email_type.sql` (SHA-256 `0763a8e4b4abe4f2d011c60a412350b2ba0e4ed62b9ab6c957df04fb5ed2d2e2`), were applied only to `saha-publishing-dev` (`aqoqjretewnlmigaeqnf`), building on the existing pre-migration Development backup noted above. The third casts `auth.users.email` to `text` for the customer-list RPC. No Production project was accessed. The live browser read check also reached People, Support, Notifications, and Money without an unavailable screen.

Playwright signed in with the existing admin password and one access code, saved a private storageState, and passed eight protected route smoke checks: Home, Bookings, Customers, Money, Support, Notifications, Analytics, and Activity. It captured 144 authenticated live screenshots and 144 reference screenshots across 16 screens, three locale/theme variants, and three viewports, with zero capture failures. Paired images and the remaining visual gaps are in `docs/screenshots/super-admin/`.

The final authenticated capture set contains 135 live/reference pairs across 15 screens, three locale/theme variants, and three viewports, with zero capture failures. Root checks rerun after the final UI edits: typecheck passed; lint passed with three warnings in unchanged Owner web files; production build passed; all 63 repository tests passed. The signed-in browser session and Playwright storageState are separate.

## Section 11 test plan status

| Test | Result | Evidence / limit |
| --- | --- | --- |
| Only an active Super Admin can call each function; owner, customer, and anonymous actors are refused | Partial | Source tests and post-apply catalog checks cover all 17 new admin RPCs' `auth.uid()` and Super Admin checks. The three negative actor types were not invoked against Development. |
| Every decision writes its reason to audit without secrets | Partial | Source tests verify same-transaction audit writes across all eight mutation RPCs and reason redaction; the prior live read-only redaction probe passed. No live decision was made against a real record. |
| Publishing is refused if owner, hours, three photos, or bank check is missing | Not run | No disposable field fixture was available for this authenticated workflow test. |
| First free month is granted once, including after republishing | Not run | No disposable owner/field subscription fixture was available. |
| Payment verification renews from the previous expiry | Not run | Would require mutating a real subscription/payment record or creating a disposable fixture. |
| Refund decision notifies customer and field owner | Not run | No open Development refund case; no synthetic case was created. |
| Hidden reviews disappear from the customer app | Not run | No Development review fixture; no real review was hidden. |
| IQD and TRY are never combined in totals | Pass (source and read) | The market views group by `(market_id, currency_code)`; the live Analytics page renders distinct IQD and TRY cards and market rows. Current Development totals are zero. |
| City availability changes are audited | Partial | The existing city-availability RPC requires a reason and writes an audit event; no city setting was changed in this run. |

The dedicated Development test account was not created because the project's single-active-Super-Admin rule would require an administrator handover. The existing authorized Super Admin account was retained; the protected read routes and screenshots were tested with its Playwright storageState. No business test rows were created or removed. The authenticated 15-screen capture passed at all requested screenshot sizes. A separate 360px and 720px CSS-viewport sweep covered all 15 screens with no horizontal overflow or login redirects; the phone More sheet opened and exposed the Reports link. The owner-row audit initially counted a visually hidden “Details unavailable” fallback in the DOM; it is not a visible error state.
