# AGENTS.md — SAHA Engineering Agent Operating Rules

**Project:** Saha — football-field discovery, booking and management in Iraq and Türkiye  
**Audience:** Codex and any coding agent working in this repository  
**Status:** Engineering instructions; founder-approved product rules live in the referenced specifications  
**Last updated:** 2026-11-17

> Read this file **before writing or changing code**. Do not treat this file as authorization to invent unresolved business policies, payment integrations, legal requirements, provider credentials, or production readiness.

## 1. Mission and scope

Build a production-oriented, secure, testable Saha MVP consisting of:

- **Customer app:** Flutter for iOS and Android.
- **Venue owner dashboard:** Next.js, responsive web.
- **Saha Super Admin dashboard:** Next.js, responsive web.
- **Backend:** Supabase PostgreSQL, Auth, Storage, Realtime where appropriate, server-side trusted functions, transactional jobs/outbox.
- **Markets:** Iraq (IQD; `Asia/Baghdad`) and Türkiye (TRY; `Europe/Istanbul`), with separate market configurations.
- **UI languages:** Arabic (RTL), Turkish, English; system-language detection, English fallback, user override independent of market.

Deliver incrementally. Never claim an integration, security guarantee, workflow, or feature is complete if it is only mocked or partially implemented.

## 2. Required reading and authoritative documents

Read the following documents **in order**, and create a concise requirements map before implementation:

1. `00_MASTER_PROJECT_CONTEXT.md` — project context and foundational decisions.
2. `01_PRODUCT_REQUIREMENTS.md` — functional and business scope.
3. `02_CUSTOMER_APP_SPECIFICATION.md` — Flutter customer journeys.
4. `03_VENUE_OWNER_DASHBOARD-2.md` — owner-facing flows (actual repository filename).
5. `04_SUPER_ADMIN_DASHBOARD.md` — platform administration.
6. `05_BOOKING_AND_PAYMENT_ENGINE.md` — booking, holds, payment evidence and refunds.
7. **`06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`** — authoritative updated subscription/promo specification.
8. **`07_DATABASE_AND_BACKEND_v2.1.md`** — authoritative updated backend and data specification.
9. `08_ROLES_PERMISSIONS_SECURITY.md` — roles, RLS and security.
10. `09_UI_UX_DESIGN_SYSTEM.md` — visuals, accessibility, localization, responsive rules.
11. `10_NOTIFICATIONS_AND_REVIEWS.md` — notifications, reviews and moderation.
12. `11_TECHNICAL_ARCHITECTURE.md` — technical boundaries and integrations.
13. `12_TESTING_AND_ACCEPTANCE_CRITERIA.md` — acceptance and adversarial test cases.
14. `13_DEVELOPMENT_ROADMAP.md` — milestones and delivery sequencing.
15. **`14_PENDING_DECISIONS.md`** — **31 resolved founder decisions**, plus genuinely open operational/legal/vendor dependencies.

**Do not use** `06_SUBSCRIPTIONS_AND_DISCOUNTS.md` or `07_DATABASE_AND_BACKEND.md` as the controlling versions when their versioned successors exist. The founder explicitly approved `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` and `07_DATABASE_AND_BACKEND_v2.1.md`; stale in-file draft labels do not revoke that approval. Historical blueprint, TXT, ZIP and question files are background only and may contain superseded decisions. `00_MASTER_PROJECT_CONTEXT_AR.md` is mentioned historically but is not present in this repository.

### Conflict-resolution procedure

1. **Explicit, latest founder-approved decision** controls over older conflicting product text.
2. Within the same approval tier, use the **newest explicitly approved version**; in particular use files 06 v2.0 and 07 v2.1.
3. Approved product/business behavior controls over suggested technical approaches; technical design must implement it safely.
4. Examples, mockups, fixtures, and old blueprints never override approved rules.
5. If two approved rules genuinely conflict, **stop only the affected feature**, document the conflict with file/section references in `docs/DECISION_BLOCKERS.md`, propose alternatives, and request founder resolution. Continue independent, unblocked work.
6. Do **not** silently select a policy, change a fee, broaden permissions, relax a safeguard, or reinterpret a deadline.
7. Once resolved, update impacted specs, tests, migrations and docs together; keep an audit trail of the resolution.

**Important:** The name `14_PENDING_DECISIONS.md` is historical. Its D01–D31 are **RESOLVED**, not 31 questions to ask again. Its OPEN items are validation/configuration dependencies, not license to fabricate answers.

## 3. Non-negotiable domain invariants

### 3.1 Independent physical fields and markets

- **One physical field = one bookable venue listing = one independently subscribed field.** `venues.id` is the canonical field identity. A single owner may own several fields; never combine their inventory, ratings, prices, trial or subscription into a complex-wide entitlement.
- Each field has its own opening hours, blocks, photos, booking inventory, payout/receiving information, moderation status, trial and subscription.
- Market and currency are properties of the **field**, not inferred from the user's phone prefix, language, device or physical location.
- Store monetary amounts in integer **minor units**: IQD dinars and TRY kuruş. Do not use floating-point arithmetic for money.
- Persist UTC instants and field-local timezone metadata; handle DST ambiguous/nonexistent local times explicitly.

### 3.2 Discovery, identity and booking

- Anonymous browsing is allowed. Require verified phone OTP to finalize a customer booking; enforce OTP rate limits server-side.
- Search ranking combines proximity, rating and availability; **no paid placement in MVP**.
- Bookings use aligned **60-minute slots**, with 1–3 consecutive hours per booking, at least 30 minutes ahead, through the **end of the 14th calendar day** in the field's timezone.
- Inventory claims must be **atomic**, including customer holds, manual/phone bookings, blocked hours and reschedules. Do not implement double-booking prevention using client-side checks or a non-locking `SELECT`.
- Initial customer hold: 15 minutes for every eligible start at least 30 minutes away (D38 supersedes the former near-start 5-minute hold). Receipt successfully accepted before expiry preserves the slot pending owner review.
- Rejected receipt: protect slot for a **30-minute retry**; then release if no valid replacement. Underpayment correction has a separate 30-minute window and at most two additional receipt attempts, per booking specification.
- **Only verified receipt of actual funds** permits owner confirmation. An uploaded screenshot alone does not confirm payment. Never auto-confirm or auto-cancel merely because owner review is overdue; escalate as specified.
- One active booking/customer; expired initial holds do not trigger a booking cooldown (D37). Any separate fraud restriction must follow the booking spec and its evidence-review requirements.

### 3.3 Customer-to-owner payments, refunds and changes

- Customer pays **directly to the field owner**, either **50% deposit** or **100% upfront** by bank transfer. Saha does **not** receive these booking payments and takes **no booking commission** in MVP.
- Customer may request a change only at least **3 hours** before the original booking, subject to one successful change, owner approval and atomic availability; preserve original slot until the approved replacement completes.
- Customer cancellation at least 3 hours before start: refund **100% of actually verified customer payment**. Later cancellation ordinarily does not qualify unless an explicitly authorized exception applies.
- Owner cannot unilaterally cancel a confirmed paid app booking. Refund disputes use a **dedicated limited chat**, with Super Admin intervention.
- Never auto-mark a refund complete due to customer silence. Maintain proof, evidence, outstanding balance, deadlines and immutable financial ledger.

### 3.4 Field subscriptions and promotional codes

- First **calendar month** after first publication is the field's only free trial. Never reset trial on transfer, republish or owner change.
- Market defaults: **30,000 IQD/field/month** in Iraq and **1,250 TRY/field/month** in Türkiye; configurable prospectively with admin reason/audit.
- Field owner pays subscription **to Saha** by bank transfer; **only Super Admin** verifies and approves the funds. No fabricated Saha bank details.
- Renewal only after expiry; 3-day grace; no new app/manual bookings after grace for the affected field, while existing booking/refund workflows remain available. Follow approved calendar-month anchoring and late-renewal rules.
- Customer promo codes apply **only to 100% upfront app bookings**; not 50% deposits or manual bookings. One code per booking; scope, expiry, one confirmed redemption/customer, funding source, owner consent for field-funded codes, and immutable terms after first confirmed use must be enforced server-side.
- Saha-funded discount reimbursements are distinct from customer transfers and subscriptions; honor eligibility, weekly field-specific settlement, dispute freezes, refunds and same-field debt offsets.

### 3.5 Reviews, support and pilot (latest founder decisions)

- Public field reviews: only after a verified **completed** booking; 1–5 stars + text (max **1,000 characters**); one immutable review/eligible booking. Manual booking reviews require verified phone, explicit linkage and confirmed completion. Public reviewer display: first name + surname initial.
- Hiding policy-violating **text alone** does not remove valid stars from average; proven fraudulent review removes stars too. No reviews: show an honest empty state, not `0.0`.
- Customer reminders at **24h and 2h** before match, skipping already-past reminders; optional match reminders may be disabled, but essential in-app transactional notifications remain.
- Themes: system-following light/dark from launch with manual override. Languages: device default on first launch, English fallback, manual override. Country switch is independent of account/language and restores last selected city **per country**.
- Pilot is **public in Iraq and Türkiye simultaneously**, with **no fixed field count**. Only approved/activated fields are bookable. Show empty cities with helpful messaging.
- Support: FAQ + ticket creation/status tracking, threaded user/admin replies, up to **3 images/ticket**, reopen at any time; support chat is ticket-scoped and **separate** from refund disputes.
- Support ticket priority is auto-assigned; Super Admin override requires reason/audit. Target **first response**: urgent 30m (24/7), medium 4h, normal 24h (both counted during country-specific business hours). Initial support hours: **10:00–22:00 daily** per market; Super Admin can adjust independently with audit. New hours apply prospectively to remaining SLA time, not accrued time.
- Support intake should remain available during maintenance where technically feasible. Do not falsely acknowledge unreceived tickets; implement retry/queue behavior as appropriate.
- Closed support tickets may receive private 1–5 star rating and optional comment. After reopening and re-closing, a new rating version can supersede the old one while preserving history. Admin support analytics include SLA compliance, response times, ratings and filters by market, date range and priority.
- Pilot expansion requires a **Super Admin readiness decision** informed by booking, payment, technical incident and support reports; **no mandatory numeric gate**.

## 4. Roles, access and security boundaries

- MVP roles: **Customer**, **Venue Owner**, **Saha Super Admin**. One Super Admin initially; no staff/support/finance/market manager roles in MVP. A single owner account may control multiple individually authorized fields.
- Apply Supabase **RLS** plus trusted server-side authorization for every read/write, including nested ownership, receipts, support attachments, chat, financial data, and admin actions. Never trust a role, price, owner ID, booking state, or payment amount sent by the client.
- Super Admin: mandatory **TOTP MFA**, 10 one-time recovery codes, short inactivity/absolute session limits, verified recovery procedure; no SMS/email-only MFA bypass. Owner phone changes require old+new verification or documented admin recovery.
- Use private storage for transfer proofs, refund evidence, ticket images and identity-sensitive files; signed short-lived access, MIME/size/malware validation and least privilege. Follow document-specific limits.
- Audit admin overrides, subscription approvals, price/market configuration changes, ownership transfers, moderation and sensitive financial decisions with actor, reason, timestamp and before/after state. Do not permit clients to rewrite audit or ledger history.
- Apply idempotency keys, database transactions, safe retry semantics, rate limiting, concurrency controls, durable outbox and observable scheduled jobs.
- Never put service-role keys, payment credentials, SMS credentials, private secrets or production user data into git, screenshots, logs, fixtures or documentation.
- Customer deletion must respect market-specific legal retention and dispute holds. Never assert regulatory compliance without legal review.

## 5. Implementation architecture and repository layout

The following is a **suggested structure**, not a mandate to replace an existing healthy repository:

```text
saha/
├── AGENTS.md
├── docs/                         # Approved specifications and engineering notes
│   ├── DECISION_BLOCKERS.md
│   ├── IMPLEMENTATION_STATUS.md
│   └── REQUIREMENTS_TRACEABILITY.md
├── apps/
│   ├── customer/                 # Flutter (iOS/Android)
│   ├── owner-web/                # Next.js owner dashboard
│   └── admin-web/                # Next.js Super Admin dashboard
├── packages/                     # Shared TS types/contracts where useful
├── supabase/
│   ├── migrations/               # Forward-only, reviewed schema migrations
│   ├── functions/                # Trusted server/edge entrypoints
│   ├── tests/                    # DB/RLS/transaction tests
│   └── seed.sql                  # Synthetic non-production test data only
├── tests/                        # E2E, integration, concurrency, contract
└── .env.example                  # Placeholder names, NEVER actual secrets
```

Do not force Flutter into a TypeScript package or pretend TypeScript types can be directly imported into Dart. Define versioned API contracts, generate/maintain matching Dart and TypeScript models, and test serialization compatibility.

Prefer the smallest maintainable number of apps and packages. Keep business logic and security checks in trusted backend boundaries; UI may display derived state but is not the source of truth.

## 6. Required workflow for every agent task

1. **Inspect:** Read this file, relevant specs, existing code, migrations and tests. Identify current repo state; do not overwrite user changes.
2. **Scope:** State the specific feature, impacted markets/roles, dependencies, invariants and acceptance criteria. Cite relevant specification filenames/sections in the implementation note.
3. **Check blockers:** Distinguish approved behavior from `14_PENDING_DECISIONS.md` OPEN operational dependencies. If a live integration lacks verified credentials/provider/legality, implement an interface and clearly labeled safe test adapter only; do not represent it as production-ready.
4. **Plan:** Prefer a small vertical slice (migration + RLS + server operation + UI + tests) over a broad untested scaffold. Follow `13_DEVELOPMENT_ROADMAP.md` dependencies.
5. **Implement:** Write readable, typed, modular code; enforce business rules server-side; use migrations and explicit error codes. Keep translation keys and RTL behavior consistent.
6. **Test:** Execute applicable unit, integration, RLS, concurrency, UI and E2E tests. Add tests for the changed rule, failure path and cross-market isolation.
7. **Review:** Check permissions, idempotency, timezones, currency minor units, audit, privacy, error states, accessibility and regressions.
8. **Report:** Summarize files changed, functionality actually working, tests run/results, assumptions, open blockers and next recommended task. Update `docs/IMPLEMENTATION_STATUS.md` and traceability map.

**Do not** run destructive resets, wipe databases, overwrite existing migrations, force-push, deploy production, or process real payments without explicit authorization and appropriate safeguards.

## 7. Milestones and sequencing

Use `13_DEVELOPMENT_ROADMAP.md` as the detailed source. At a minimum:

1. **Foundation:** requirements traceability, repo structure, environment validation, CI, localization/theme, market configuration, error handling, observability.
2. **Identity and authorization:** customer OTP abstraction, owner and Super Admin auth, MFA, field-scoped roles, RLS and audit.
3. **Independent-field onboarding:** field CRUD, owner application, admin review, media, schedules, pricing, publication, trial/subscription lifecycle.
4. **Booking engine:** atomic inventory, holds, manual bookings, payment evidence, verification, receipt retries, confirmations, cancellations and changes.
5. **Money and governance:** subscriptions, refund/dispute cases, promos, reimbursements, admin overrides and immutable ledgers.
6. **Experience and operations:** Flutter discovery/booking, owner dashboard, admin dashboard, notifications, reviews, support center/SLA, reporting.
7. **Hardening and pilot:** concurrency/security/E2E/accessibility tests, market-specific validation, verified vendor setup, operational runbooks, limited live pilot and admin readiness report.

Build dependency-safe vertical slices; these headings are not permission to defer security until milestone 7.

## 8. Mandatory acceptance and regression checks

At a minimum, verify these scenarios with automated tests where practical:

- Two customers attempt to hold the same slot concurrently; exactly one succeeds.
- Manual booking collides with customer hold, closure or reschedule; no overlap is committed.
- Receipt upload races hold expiry; deadline and transaction determine a single consistent result.
- Rejected receipt retry window expires correctly; uploaded proof never auto-confirms money.
- Deposit/full payment and discounts compute correctly in IQD and TRY minor units, including rounding.
- Refund is based on verified paid amount; customer silence cannot auto-complete it.
- Field A's expired subscription cannot disable bookings for the same owner's field B.
- Admin subscription payment verification cannot be performed by owner or customer.
- Field-funded promo requires explicit consent; deposit/manual promo attempts are rejected.
- Ownership transfer revokes former owner's operational permissions immediately.
- Private proofs/support attachments cannot be fetched across customers, owners or markets without authorization.
- Reviews cannot be submitted without completed linked booking; fraud moderation changes averages correctly.
- RTL Arabic, Turkish, English fallback, theme override and per-country city memory work.
- Urgent support SLA runs 24/7; medium/low pause outside 10:00–22:00 local hours; prospective support-hours changes do not rewrite accrued time.
- Support ticket reopening, rating-version history, priority override audit and ticket-specific access work.
- All retryable requests and scheduled jobs are idempotent; logs redact secrets and sensitive evidence.

For full coverage and test identifiers, see `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`.

## 9. Open launch dependencies — do not fabricate

`14_PENDING_DECISIONS.md` contains the current authoritative OPEN list. In particular, do not invent or assume:

- SMS/OTP provider availability, sender registration, deliverability or country-specific costs.
- Saha's real subscription receiving bank account/IBAN, or any field owner's real receiving account.
- Legal advice, consumer cancellation law, tax/invoicing classification, privacy notices, retention periods, or cross-border data-transfer compliance for Iraq/Türkiye.
- Apple/Google app-store approval, notification permissions/delivery guarantees, operational support staffing or verified production infrastructure capacity.
- Real bank transfer verification APIs, automatic refunds or bank payouts where the approved MVP uses manual evidence/verification.
- Any missing numerical thresholds, administrative policies or provider terms not explicitly approved.

Use clear feature flags, configuration validation and `NOT_CONFIGURED`/safe-failure states for integrations that cannot operate until validated. A demo adapter must never silently accept production funds or bypass owner/admin verification.

## 10. Definition of done

A feature is **done** only when:

- Behavior matches the latest approved requirements and does not contradict other documents.
- Database changes are migration-based and include relevant indexes, constraints, RLS and rollback/repair guidance where feasible.
- Authorization, concurrency, audit, idempotency, error handling and data privacy are enforced at trusted boundaries.
- User-facing states cover loading, empty, success, retry and failure; accessibility, localization and responsive behavior are checked.
- Automated tests cover core success and failure paths and have been run; unresolved tests are explicitly reported.
- Documentation, environment examples, API contracts and requirements traceability are updated.
- Any production-blocking vendor/legal/operational dependencies are clearly marked **BLOCKED**, not marked complete.

## 11. First response expected from Codex

Before generating a large codebase, Codex should:

1. Confirm which of the required specification files are present and which are missing.
2. Identify the repository's current implementation state and existing conventions.
3. Produce a concise **requirements/conflict matrix** and list of genuine blockers, highlighting superseded 06/07 versions and D01–D31 as resolved.
4. Propose the **first small, testable implementation milestone** from the approved roadmap.
5. Begin that milestone only after checking that its prerequisites are satisfied; ask targeted questions solely for blockers that cannot safely be deferred.

**Primary operating rule:** Implement approved Saha decisions faithfully. Never substitute a plausible guess for an unapproved product rule, and never sacrifice money safety, slot integrity or privacy for speed.
