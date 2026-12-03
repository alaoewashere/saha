# SAHA implementation plan

Status: Phases 0 and 1 are implemented locally. The approved schema subset for isolated `saha-publishing-dev` is installed; Production was not changed. Phase 2 requires separate founder approval. The approved product stack is Flutter iOS/Android, two Next.js/TypeScript dashboards, and Supabase PostgreSQL/Auth/Storage/Realtime where appropriate. Iraq and Türkiye remain separate market configurations; `venues.id` identifies one physical field.

> **Founder-approved Super Admin authentication amendment (2026-11-20):** The later approved email/password + one-of-three reusable high-entropy code flow supersedes the TOTP/AAL2 Super Admin login and RLS wording below. The pending forward-only migration `202611200004_super_admin_access_codes.sql` binds short-lived application authorization to the exact authenticated user and Supabase Auth session. It does not claim AAL2. This amendment does not change customer or Venue Owner authentication, and does not authorize hosted deployment.

## First publication work map (2026-11-25)

| Requirement | Authority | Local implementation | Current boundary |
| --- | --- | --- | --- |
| Only a Super Admin publishes and every decision has a reason/audit trail | 04; 07 v2.1; 08 | Session-checked Server Action calls a Super Admin-only RPC; the database transaction records reason and verification references | RPC is installed in isolated development; no Super Admin account is provisioned yet |
| A published field is visible in customer discovery | 02; 07 v2.1 | The RPC changes the canonical venue publication state used by anonymous discovery RLS | Customer and admin must point to the same project; development project currently has no users or venues |
| Each field's one-time trial starts on first publication and never resets | 06 v2.0; 07 v2.1; D14 | Subscription and venue state change atomically; republication requires the existing term and does not restart the trial | Payment/renewal workflow remains separate |
| Verify owner, listing data, hours, photos, duplicates, market/city and subscription before publication | 03; 04; 06; 07 | Database-side readiness checks; shared ClamAV scanning before venue publication/photo release and before booking-receipt acceptance/access; concise human payment-destination check recorded by an audited RPC | The media-scan enforcement migration is applied to Development. ClamAV with current signatures on both web hosts and the customer app scan endpoint still need deployment/configuration |
| Keep the new publishing project isolated from Primary/Production | Supabase migration policy; repository instructions | Dedicated project-scoped MCP and development-only customer build flag | New project has no SAHA schema or Super Admin account yet |

## Repository architecture

```text
apps/customer/          Flutter app, ARB localization, Material themes, iOS/Android hosts
apps/owner-web/         Next.js App Router, TypeScript strict, owner UI
apps/admin-web/         Next.js App Router, TypeScript strict, admin UI
packages/localization/  Shared web foundation strings and locale rules
supabase/               Local CLI config, future forward migrations/functions/tests
tests/                  Future contract, end-to-end and concurrency suites
docs/                   Audit, traceability, blockers, ADRs, implementation status
.github/workflows/      Automated foundation checks
```

Do not share TypeScript source directly with Dart. Later define versioned JSON/OpenAPI contracts, generate or maintain typed Dart/TypeScript clients, and run serialization contract tests. Keep privileged operations in trusted backend boundaries. Dashboards use server rendering by default and isolated client controls for preferences and interactive forms. Flutter separates feature presentation, application actions, domain types and data adapters once real features start.

## Phases and dependencies

| Phase                                      | Depends on                 | Deliverables                                                                                                                                                           | Exit / acceptance                                                                                                                                           |
| ------------------------------------------ | -------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 0 Foundation                               | Approved scope             | Three app scaffolds; local-only Supabase config; docs, env templates, CI, locale/theme foundation                                                                      | Web builds/lint/types/tests; Flutter analyze/test and available platform build; no production connection or business logic.                                 |
| 1 Identity + data boundary                 | 0, approved contracts      | Market/city configuration; profiles; owner-field membership; customer phone OTP client integration; admin TOTP/MFA and ten one-time recovery codes; audit; initial RLS | Cross-market and owner-field access denial tests, MFA/recovery tests, anonymous browsing boundary; no privileged client writes.                             |
| 2 Field onboarding + discovery             | 1                          | Independent field CRUD; media; schedule/pricing; admin approval/activation; Flutter search/map/list and per-country city memory                                        | One owner manages multiple independent fields; only activated fields discoverable/bookable; empty cities honest; timezone/currency tests.                   |
| 3 Inventory + holds                        | 2                          | UTC/local slot model; 14-calendar-day horizon; transactional exclusion-based claims; holds, manual blocks/bookings, idempotency                                        | Competing claims commit exactly once; DST, lead-time, duration, hold expiry and cross-field tests.                                                          |
| 4 Customer transfer verification + booking | 3, O01/O03 for live        | Private receipt storage; immutable price/destination snapshot; owner verification and retry/underpayment flows; admin escalation; confirmation                         | Screenshot alone cannot confirm; only verified actual funds; races and deadlines deterministic; partial-funds policy blocker resolved before affected path. |
| 5 Changes, refunds + disputes              | 4, legal review for launch | Atomic reschedule; cancellation; verified-payment refund ledger; evidence and restricted dispute chat; admin exceptions                                                | Original claim protected until replacement commit; refunds never exceed verified paid; silence never auto-completes; audit preserved.                       |
| 6 Field subscription lifecycle             | 2, trusted admin           | Per-field trial, prospective price config, transfer evidence, admin approval, grace/restrictions                                                                       | Field A state never controls field B; only admin verifies Saha funds; calendar month and grace tests.                                                       |
| 7 Promotions + reimbursements              | 4–6                        | Eligibility, consent, immutable terms/redemptions, field-specific weekly settlement, debt offsets                                                                      | Deposit/manual ineligible; one redemption/customer; partial refund adjusts reimbursement; ledger reconciles.                                                |
| 8 Notifications, reviews + support         | 4–7, O02/O07–O12           | Transactional outbox, 24h/2h reminders, review moderation, FAQ/tickets/replies/SLA/ratings/analytics                                                                   | Delivery retries idempotent; review eligibility/averages correct; ticket access and prospective SLA accounting tested.                                      |
| 9 Hardening + pilot readiness              | 1–8, O01–O15               | Accessibility/RTL, load/security/backup drills, app distribution, monitoring, operational readiness report                                                             | Tests and incident drills evidenced; Super Admin records expansion decision with no numeric gate; external dependencies cleared by owners.                  |

Phase ordering may use small vertical slices, but every slice includes schema, RLS, trusted action, UI and adversarial tests. Security and monitoring are not deferred to Phase 9.

## Phase 0 exact scope and acceptance

Create pnpm workspace for two strict TypeScript Next.js apps; scaffold Flutter Android/iOS; create local Supabase CLI config with no app schema, business functions or production link; add ARB and web locale strings for ar/tr/en with RTL and English fallback; provide light/dark themes that follow system and support overrides; add env templates containing placeholders only; add lint, formatting, unit/widget tests and CI; establish audit/traceability/blocker/ADR/README. Validate on installed toolchains and report actual results. No booking/payment/subscription/refund implementation, database migration, deployment, production secrets, commit or push.

## Phase 1 delivered locally

`supabase/migrations/202611180001_phase1_identity_foundation.sql` is the historical identity foundation and initially defined AAL2/TOTP Super Admin authorization. That Super Admin login rule is superseded by the founder-approved forward-only access-code migration described above; the customer and Venue Owner identity flows are unchanged. The access-code migration remains local and pending. Flutter uses public Supabase configuration supplied only at runtime and supports anonymous entry plus phone OTP. The owner dashboard uses Supabase Auth SSR/browser clients and queries only memberships allowed by RLS.

Local acceptance covers static SQL security invariants, recovery-code generation/format, OTP anonymous UI fallback, strict type/lint/build checks, and Flutter analyze/widget tests. Live OTP delivery and database policy behavior still require a separately approved remote migration and provider/Auth configuration; no cloud operation is included in this phase's local completion.

## Security and database design for later phases

- `venues.id` is canonical independent field key; each field owns its market, timezone, minor-unit currency, schedule, trial, subscription, media, owner receiving account reference and inventory. A field-owner membership table permits one owner to manage many fields while revoking transfer access immediately.
- Use forward-only migrations. RLS on every exposed table; private schemas for financial ledgers and internal jobs. Auth identities never grant roles from client claims. Trusted transactions verify field ownership, role, market, state, amount and idempotency key.
- Time claims should have database-enforced non-overlap on `(venue_id, tstzrange)` for active claims, transactionally covering customer holds, manual bookings, blocks and reschedule candidates. Persist UTC instants plus field IANA timezone and local-time intent, with explicit DST ambiguity handling.
- Financial data uses integer minor units, immutable snapshots and append-only ledgers. Customer-to-owner transfers and owner-to-Saha subscriptions are different flows. Uploaded proof is evidence, not verification. Restrict proof/evidence storage and short-lived signed access. Never expose service-role keys to apps.
- Outbox events in the same transaction as state changes; idempotent workers with retry and dead-letter visibility for reminders, escalations, expiry and settlement. Reconcile scheduled jobs against authoritative database state.
- Support messages, refund disputes, public reviews and private support ratings use separate tables, policies and retention. Audit admin overrides with actor, reason, timestamp and before/after values.
- Add database/RLS/concurrency tests, contract tests, Flutter widget/integration tests, dashboard E2E and accessibility checks at the phase where each behavior is built. Observability redacts sensitive proof and credentials; backups/restores and incident runbooks are release gates.

## Dependency controls

Do not run live OTP, money flows or publication without corresponding O dependencies. Resolve the underpayment partial-funds policy before implementing its terminal transition. Record ADRs for technical choices, and request founder approval for business-policy changes. No automatic advancement past Phase 0.
