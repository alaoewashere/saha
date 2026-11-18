# SAHA — 13_DEVELOPMENT_ROADMAP.md
## Implementation Roadmap, Milestones, Dependencies, Definition of Done and Codex Execution Plan

**Version:** 1.0  
**Date:** 2026-11-17  
**Status:** DRAFT — awaiting explicit founder approval  
**Audience:** Founder, Codex, engineering, design, QA, operations  
**Stack:** Flutter customer app; Next.js owner/admin dashboards; Supabase PostgreSQL/Auth/Storage/Realtime/trusted functions  
**Launch markets:** Iraq (Baghdad, IQD) and Türkiye (Istanbul, Yalova, TRY)  
**Languages:** Arabic (RTL), Turkish, English  
**Related specifications:** `00_MASTER_PROJECT_CONTEXT.md` through `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`; forthcoming `14_PENDING_DECISIONS.md` and `AGENTS.md`.

> **Non-negotiable model:** One physical football field = one public listing = one independently managed booking inventory = one independent monthly subscription. Database `venues.id` is the canonical field identifier (`venue_id` means one field). One owner account can manage several independently subscribed fields. Do **not** introduce a sports-complex parent subscription or child-pitch architecture. Preserve founder-approved business rules over any proposed roadmap sequencing.

---

# 1. Purpose and delivery philosophy

This roadmap tells Codex **what to build first, why, how to validate it, and what must be completed before moving on**. It is a dependency-driven plan, not a promise of launch dates. Do not start with decorative screens or parallel feature development before core inventory, authorization and money invariants exist.

Guiding principles:
- Ship a working vertical slice before expanding breadth.
- Database constraints, RLS and trusted server transitions precede production UI mutations.
- Keep customer-to-owner booking transfers, owner-to-Saha subscriptions and Saha-to-owner reimbursements in separate financial flows.
- Avoid invented policy: unresolved decisions go into `14_PENDING_DECISIONS.md`, not into hidden implementation defaults.
- Implement both markets through explicit configuration, not currency inferred from locale or phone prefix.
- Every milestone ends with automated tests, a human-verifiable demo and an evidence-backed acceptance gate.
- Preserve immutable financial/audit history; correct errors with compensating records.
- Build owner and Super Admin operational paths before exposing a public checkout that requires them.

**Approval taxonomy**
- **APPROVED:** Previously founder-approved product/business rule.
- **PROPOSED:** Engineering organization, sequence, estimated effort, UI implementation detail.
- **OPEN:** Unresolved founder/operational/legal decision; may block specific launch functionality.

# 2. Target architecture and repo topology — PROPOSED

Use a single monorepo with clearly separated deployable apps and shared contracts. Tooling is a recommendation; do not assume a specific package manager or CI host has already been approved.

```text
saha/
  AGENTS.md
  README.md
  docs/
    00_MASTER_PROJECT_CONTEXT.md
    01_PRODUCT_REQUIREMENTS.md
    02_CUSTOMER_APP_SPECIFICATION.md
    03_VENUE_OWNER_DASHBOARD.md
    04_SUPER_ADMIN_DASHBOARD.md
    05_BOOKING_AND_PAYMENT_ENGINE.md
    06_SUBSCRIPTIONS_AND_DISCOUNTS.md
    07_DATABASE_AND_BACKEND.md
    08_ROLES_PERMISSIONS_SECURITY.md
    09_UI_UX_DESIGN_SYSTEM.md
    10_NOTIFICATIONS_AND_REVIEWS.md
    11_TECHNICAL_ARCHITECTURE.md
    12_TESTING_AND_ACCEPTANCE_CRITERIA.md
    13_DEVELOPMENT_ROADMAP.md
    14_PENDING_DECISIONS.md
  apps/
    customer_flutter/
    owner_web/
    admin_web/
  packages/
    contracts/
    ui_web/
    design_tokens/
    localization/
    testing/
  supabase/
    migrations/
    seed.sql
    functions/
    tests/
  scripts/
  .github/workflows/
```

**Historical note (superseded):** The updated independent-field drafts `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` and `07_DATABASE_AND_BACKEND_v2.1.md` had not yet been explicitly approved when this roadmap was written. Its instruction to seek approval for those revisions is no longer current.

**Approval update (2026-11-18):** The founder explicitly approved `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` and `07_DATABASE_AND_BACKEND_v2.1.md` as controlling for their respective domains. See `../docs/DOCUMENTATION_AUDIT.md` for the filename crosswalk. Historical roadmap content is otherwise preserved.

# 3. Dependency graph and critical path

```mermaid
flowchart TD
  A[Phase 0: Spec audit and unresolved decisions] --> B[Phase 1: Repo, environments and CI]
  B --> C[Phase 2: Database, Auth, RLS, Storage]
  C --> D[Phase 3: Field catalog and onboarding]
  D --> E[Phase 4: Availability and atomic booking holds]
  E --> F[Phase 5: Transfer receipt review and booking confirmation]
  F --> G[Phase 6: Owner operational dashboard]
  F --> H[Phase 7: Flutter customer booking journey]
  G --> I[Phase 8: Changes, cancellation, refunds and disputes]
  H --> I
  C --> J[Phase 9: Independent subscriptions and admin finance]
  D --> J
  I --> K[Phase 10: Promotions and Saha reimbursements]
  J --> K
  K --> L[Phase 11: Notifications, reviews and moderation]
  L --> M[Phase 12: Security, accessibility, reliability hardening]
  M --> N[Phase 13: Staging UAT, launch readiness and release]
```

Some implementation work can overlap after contracts stabilize, but **no phase is considered complete until its gate passes**. Subscription entitlement checks must be integrated with field availability and checkout before public booking is enabled, even if the full subscription management UI is built later.

# 4. Phase 0 — Specification freeze and founder decisions

**Goal:** Make Codex work from one coherent source of truth.

**Tasks**
1. Inventory all 16 document names, versions, approvals and pending decisions.
2. Confirm the independent-field model in every spec; identify and remove contradictory parent-complex/child-pitch assumptions.
3. Obtain explicit approval for revised `06` and `07` before marking them final.
4. Produce `14_PENDING_DECISIONS.md` with owner, priority, default-not-assumed, dependency and launch impact for each unresolved choice.
5. Establish a precedence rule: latest explicitly approved founder decision > approved product spec > technical proposal > example/test fixture.
6. Review the 09 design tokens and 10 notification/review OPEN flags; distinguish document approval from approval of explicitly unresolved options.
7. Check market-specific legal, tax, refund, bank-transfer and privacy prerequisites.
8. Write a short architecture decision record (ADR) for canonical `venue_id` as one field.
9. Create a traceability matrix linking requirements to acceptance test IDs.

**Deliverables:** Approved spec manifest, contradiction register, pending-decision register, ADRs, implementation-ready MVP scope.

**Exit gate:** No unresolved contradictory business rules in the code path to be built; OPEN items are either resolved or explicitly gated/feature-flagged. No production schema generation based on unapproved `06`/`07` revisions.

# 5. Phase 1 — Repository, environments and CI foundation

**Goal:** Establish a repeatable build and test environment before feature code.

**Tasks**
- Initialize monorepo, app scaffolds, shared type contracts and environment templates.
- Create Flutter iOS/Android app and Next.js owner/admin shells with route protection.
- Configure Supabase local development and separate staging/production projects.
- Set up database migrations and seed fixtures for both markets and multiple independent fields per owner.
- Add lint, format, type checks, unit tests, migration tests, secret scans and CI.
- Establish typed API error envelope, correlation IDs, idempotency key convention and server clock source.
- Configure observability: structured redacted logs, error reporting and health checks.
- Add localization scaffolding (`ar`, `tr`, `en`) and semantic design token packages.
- Document environment variable handling; service-role keys never enter client bundles.

**Deliverables:** All three apps boot locally; Supabase migrations apply from empty DB; CI runs tests; sample field list loads from seeded data.

**Exit gate:** Clean reproducible builds; no leaked secrets; CI rejects failing migrations, lint or tests.

# 6. Phase 2 — Identity, database core, RLS and private media

**Goal:** Build a secure persistence foundation.

**Tasks**
- Implement account/role model: anonymous customer browsing, phone OTP for booking, one owner per field, one Super Admin.
- Configure OTP: 5-minute validity, five wrong attempts, 60-second resend, five SMS/phone/hour plus IP/device limits.
- Implement admin email/password + mandatory TOTP, ten single-use recovery codes, identity-verified lost-MFA recovery (no SMS/email-only bypass).
- Enforce session limits: admin 15min inactivity / 12h absolute; owner 24h inactivity; customer renewable up to 30d.
- Build canonical independent field schema, per-field subscription records, inventory, booking, transfer proofs, financial ledgers, audit and outbox foundations.
- Add DB constraints, foreign keys, unique indexes, check constraints and RLS policies.
- Build server-side role/field ownership checks on every sensitive RPC/edge function.
- Implement private receipt/evidence storage, signed access, MIME/size/malware scan pipeline.
- Validate photos JPG/PNG/WebP ≤10MB, videos MP4 ≤100MB, receipt/evidence JPG/PNG/PDF ≤10MB; max 10 photos and one video per field.
- Ensure storage uploads are not accepted as financial evidence until successfully scanned/registered.

**Deliverables:** Migration set, RLS test suite, role-aware auth, secure storage test flow, audit skeleton.

**Exit gate:** Cross-tenant reads/writes fail under real JWT roles; sensitive transitions cannot be performed by direct client DB mutations.

# 7. Phase 3 — Field catalog, applications and Super Admin publication

**Goal:** Owners can apply and manage independent fields; admin can publish them.

**Tasks**
- Implement owner application and self-registration pathways.
- Add independent field profile, location, features, hourly fixed price, opening hours and owner receiving details.
- Support initial markets/cities: Iraq Baghdad; Türkiye Istanbul/Yalova.
- Add per-field publication lifecycle and Super Admin approve/reject actions with reason/audit.
- First free **calendar month** begins at **first field publication**, once per field.
- Photos publish after security scan without preapproval; video requires Super Admin review.
- Published name/address/map edits require admin approval; keep old public values until approved.
- Add field owner switcher and Super Admin registry where each row represents one field.
- Implement anonymous customer listing/detail/search and market/city selection independent of language/phone prefix.
- Add smart mixed ranking inputs (distance, rating, availability) without paid placement. Exact weights remain a technical/policy decision as documented.

**Deliverables:** Live field discovery in both markets, field application approval, media moderation and field management.

**Exit gate:** Owner managing A/B cannot edit unrelated field C; publication and trial are field-scoped; anonymous browsing works.

# 8. Phase 4 — Availability, slot locking and atomic booking holds

**Goal:** Establish trustworthy inventory before checkout.

**Tasks**
- Implement field-local IANA timezone handling and UTC slot storage.
- Generate aligned 60-minute slots, 1–3 contiguous hours, ≥30min lead, through end of 14th field-local calendar day.
- Owner opening hours can span 24h; owner closures cannot affect booked/held slots.
- Enforce one atomic inventory claim per field + UTC hour for active holds, manual bookings, confirmed bookings and reschedule candidates.
- Implement 15min initial hold if match start >60min away, 5min if 30–60min.
- Enforce one active initial hold per customer and three expired initial holds/24h →24h restriction; admin override with reason/audit.
- Implement deterministic expiration workers and idempotent release, avoiding scan/expiry races.
- Integrate field entitlement check: field not bookable if unpublished, suspended or expired after allowed grace.
- Create manual bookings with same slot exclusivity and cash/direct transfer/unpaid statuses; no promos.

**Deliverables:** Calendar API, hold RPC, expiration jobs, owner manual booking RPC, concurrency tests.

**Exit gate:** Two parallel clients cannot acquire same field/time; different fields under same owner remain independent.

# 9. Phase 5 — Direct customer transfers, receipts and confirmation

**Goal:** Complete financial booking lifecycle without claiming Saha processes customer transfers.

**Tasks**
- Price in integer minor units: IQD dinars, TRY kuruş; deposit = ceil(50%); full payment = 100%.
- Present the **specific field owner's** beneficiary and receiving destination; never invent account numbers.
- Add transfer instructions, proof upload, scan, registration and pending owner confirmation.
- Protect slot after valid in-time proof while owner verifies actual funds.
- Owner verifies/rejects proof; rejected proof opens protected 30min replacement window.
- Underpayment correction: 30min, maximum two additional receipt attempts.
- Overpayment: apply to outstanding balance and track excess refund obligation.
- Escalate owner review at earlier of 30min after proof upload or 60min before match; immediately if proof arrives within 60min; if match ends unreviewed escalate Super Admin.
- Never auto-confirm or auto-cancel because owner failed to review.
- Late transfer after expired hold creates separate case, owner response within 24h, refund or new booking only with consent and fresh availability.
- Confirm booking only after owner verifies actual transfer; show full field contact/address/map.

**Deliverables:** Booking checkout API, proof review queue, confirmation flow, evidence audit, escalation jobs.

**Exit gate:** Customer→owner transfers are distinct from owner→Saha subscriptions; receipt upload never marks booking paid.

# 10. Phase 6 — Owner operations dashboard

**Goal:** Owners can actually operate bookings and fields.

**Tasks**
- Overview: today confirmed/completed, upcoming, actions requiring attention, verified vs expected money, field subscription status.
- Calendar day/week views, manual bookings, closures and fixed hourly price.
- Per-field switcher with isolated booking calendar and subscription.
- Owner receipt verification queue with deadlines and reasons for rejection.
- Customer reschedule decision queue; refund obligations, evidence and refund-only chat.
- Photos and field management; name/address/map pending admin approval; video pending admin approval.
- Field-specific subscription, customer promo consent and Saha reimbursement statements.
- Owner notification inbox and Web Push where supported.

**Deliverables:** Owner web dashboard end-to-end for one and multiple independent fields.

**Exit gate:** All owner operational actions enforce backend role/field scope; no owner action can approve their own Saha subscription payment.

# 11. Phase 7 — Flutter customer application vertical slice

**Goal:** A real customer can discover, reserve, pay externally, upload proof and receive verified confirmation.

**Tasks**
- Implement approved design system, AR RTL/TR/EN and market-independent language settings.
- Home, city/area picker, filters, field detail, photo gallery/approved video, availability.
- Anonymous browse, OTP at booking completion.
- Booking 1–3 hours, 50%/100% selection, receipt upload and pending owner confirmation.
- Booking detail/status timeline, field map/address/contact after confirmation.
- Booking history, push/inbox integration, error/offline states and account settings.
- Responsive layouts, safe areas, accessibility, dynamic text, payment copy clarity.
- Avoid assuming push delivery is guaranteed; backend state remains authoritative.

**Deliverables:** Flutter iOS/Android staging builds completing verified booking against staging backend.

**Exit gate:** Founder can complete synthetic booking in Iraq and Türkiye from discovery through owner confirmation.

# 12. Phase 8 — Rescheduling, cancellation, refunds and disputes

**Goal:** Complete lifecycle without damaging booked inventory or verified money.

**Tasks**
- Customer reschedule only ≥3h before original start, one successful reschedule, one active request.
- Owner decides within 30min; protect original and candidate inventory.
- If higher price, customer gets 15min to transfer/upload difference; owner verifies before atomic finalization.
- Preserve absolute original promo discount if new slot within original promo scope; otherwise reject proposed change.
- Customer cancellation ≥3h → refund 100% of actual verified customer money; <3h ordinarily no refund.
- Owner cannot unilaterally cancel confirmed paid app booking; Super Admin safety/unusable intervention requires evidence, reason and full refund.
- Owner transfers refund directly, uploads proof; customer confirms/disputes; 48h silence never auto-confirms.
- Refund due within 24h of approved obligation; overdue escalation/restriction may affect only relevant field.
- Track partial refund installments with ceiling of verified actual customer payments.
- Implement refund-only short chat and Super Admin adjudication.
- Log all overrides and financial state changes immutably.

**Deliverables:** Complete change/cancellation/refund workflows and admin case review.

**Exit gate:** Original booking survives failed reschedule; refund proofs never auto-close on silence; cross-field impact impossible.

# 13. Phase 9 — Independent field subscriptions and admin finance

**Goal:** Owners can maintain one subscription per field, and only Super Admin can verify Saha funds.

**Tasks**
- Defaults: Iraq **30,000 IQD per field/month**, Türkiye **1,250 TRY per field/month**; market default changes prospective, per-field override reason/audit.
- First free calendar month from first publication; no repeat after republish/ownership transfer.
- Monthly original day-of-month anchor, including Jan31→Feb28→Mar31.
- Reminders 3 days and 1 day before expiry; renewal only after expiry.
- Three-day grace; after grace block new app/manual bookings on affected field only, not existing confirmed booking/refund work.
- Owner→Saha direct transfer proof; only Super Admin verifies actual receipt and approves/rejects.
- Renewal ≤30 days late anchored to previous expiry (late days deducted); >30 days late begins new approved payment/activation date without inactive backpay or second trial.
- Admin manual activation, add/remove/clear days and price override require reason and audit.
- Add Super Admin subscription review, field-specific payment history and owner field status.
- Configure actual Saha receiving details per market **only after operational verification**; never invent bank accounts.

**Deliverables:** Independent field entitlement service, subscription owner/admin screens, renewal scheduler, finance audit.

**Exit gate:** Field A expiry/renewal cannot alter field B. No owner can approve their own subscription payment.

# 14. Phase 10 — Customer promotions and Saha reimbursements

**Goal:** Implement controlled acquisition discounts and auditable platform-funded settlements.

**Tasks**
- Only Super Admin creates customer promo codes: percentage/fixed, cap/minimum original amount, mandatory expiry, global/market/city/field scopes.
- One code per booking, one confirmed redemption per customer/code, no stacking; payable >0.
- Only full 100% upfront app bookings; switching to deposit removes promo; no manual-booking promo.
- Percent discount rounds half-up in minor units.
- Field-funded campaign requires explicit per-field owner consent; withdrawal prospective, preserving confirmed and timely proof-uploaded bookings.
- Eligibility locked if valid receipt successfully registered before code expiry, even if owner approves later.
- Consume only at booking confirmation; eligible refund cancellation restores redemption only while code remains valid/active/applicable.
- Terms/funder immutable after first confirmed use.
- Saha-funded reimbursement eligibility at match end +24h if no cancellation/refund/dispute; cancelled booking without refund ineligible.
- Weekly settlement every 7 days anchored to first settlement per field; Super Admin transfers Saha→owner and records proof.
- Freeze only disputed/fraud-flagged portions; proportional reduction on partial verified customer refunds.
- If payout already occurred, retain original and record field debt; offset only future Saha-funded reimbursements for same field, never customer money or another field.
- Admin may correct/reduce/waive debt with immutable prior/new values and reason/audit.
- Fraud sanctions proportionate; formal owner appeal once per decision within 14 calendar days; admin decision within 7 calendar days.
- Implement owner statement and Super Admin reconciliation queues.

**Deliverables:** Promo engine, consent records, redemption constraints, reimbursement ledger, payout queue, debt/appeal workflows.

**Exit gate:** No discount over-redemption, cross-field debt offset or unaudited payout.

# 15. Phase 11 — Notifications, reviews and content moderation

**Goal:** Make state transitions understandable and enable genuine customer feedback.

**Tasks**
- Durable transactional outbox, recipient inbox and delivery attempt logs.
- Flutter customer in-app/mobile push, owner dashboard/Web Push, Super Admin dashboard/Web Push and email for critical events.
- SMS OTP only for identity; no SMS/WhatsApp marketing in MVP.
- Implement receipt/retry/underpayment, confirmation, refund, reschedule, subscription and admin escalation event catalogs.
- Do not infer paid/confirmed state from a delivered notification.
- Owner subscription reminders 3d and 1d before expiry, per field.
- Booking reminder offsets are **OPEN**; do not hardcode proposed 24h/2h as approved without founder decision.
- Reviews: only actual completed booking, one immutable text + 1–5 stars, no images, no editing; tied to individual field.
- Review average equally weights eligible field reviews; zero reviews displays “No reviews yet”.
- Review moderation retains original immutable content and audited visibility decisions.
- Resolve review length, manual booking eligibility, hidden review denominator and public author identity before shipping those policy-sensitive branches.
- Add per-field rating refresh to smart ranking without paid featured boosts.

**Deliverables:** Notification infrastructure, inboxes, scheduled reminders, review submission/aggregation, admin moderation.

**Exit gate:** Duplicate worker execution cannot duplicate messages or business effects; ineligible review attempts fail server-side.

# 16. Phase 12 — Security, performance, accessibility and resilience

**Goal:** Make the system safe enough for real users and financial operations.

**Tasks**
- Run all `12_TESTING_AND_ACCEPTANCE_CRITERIA.md` P0 tests across roles, markets and platforms.
- Perform concurrency race tests: double holds, manual booking conflicts, proof upload vs expiry, reschedule vs booking, renewal vs grace scheduler, payout vs refund, ownership transfer vs old owner action.
- Validate RLS with actual role tokens, not only service-role tests.
- Threat-model OTP abuse, account takeover, admin MFA recovery, file upload scanning, IDOR, replay and financial ledger mutation.
- Validate WCAG 2.2 AA on web and equivalent Flutter accessibility; AR RTL, Turkish, English, 200% zoom, screen readers, keyboard and contrast.
- Test low bandwidth, mobile reconnect, background app resume and push denial.
- Implement backup/restore rehearsals, alerting, dead-letter queues and incident runbooks.
- Load-test representative field availability, holds, receipt reviews and admin queues.
- Run legal/privacy/tax/retention/cross-border provider review for Iraq and Türkiye.
- Verify app store account, developer signing, privacy disclosures and push provider operational readiness.

**Deliverables:** QA evidence report, security findings remediation, restore rehearsal, launch operations runbook.

**Exit gate:** No unresolved P0 failures or high-risk security defects; documented founder and operational signoff.

# 17. Phase 13 — Staging UAT, pilot and launch

**Goal:** Release a verified, supportable MVP rather than an untested feature list.

**Proposed launch sequence:**
1. **Internal alpha:** Synthetic money and seeded fields; all three roles exercise end-to-end flows.
2. **Closed pilot:** A small set of real independently listed fields in a selected launch city; operationally validated transfer destinations; supervised receipts/refunds.
3. **Market validation:** Run the same release gates for Iraq and Türkiye separately; do not assume banking/legal provider parity.
4. **Production release:** Controlled rollout with monitoring and ability to disable new bookings for a field/market safely while preserving confirmed bookings/refund access.
5. **Post-launch stabilization:** Monitor failed holds, owner proof review latency, subscription grace, refunds, payout reconciliation, security and push delivery.

**OPEN:** Pilot city order, participant count, release dates, legal readiness and operational support hours are not founder-approved. Do not invent launch commitments.

**Exit gate:** Founder approves launch, critical workflows have runbooks, on-call responsibility is clear, payment destinations and legal terms are verified, rollback/kill switches are tested.

# 18. MVP scope versus explicitly deferred features

## 18.1 MVP — APPROVED or required to support approved flows
- Flutter customer discovery/booking, anonymous browsing and phone OTP at completion.
- Independent field listing, fixed hourly price, availability, map/location, photos and admin-approved video.
- Next.js owner dashboard, manual bookings, receipt verification, reschedules, refunds and disputes.
- Next.js single Super Admin dashboard, field publication, subscriptions, financial exceptions and audit.
- Direct 50% deposit or 100% full customer→owner transfer; proof review and safe confirmation.
- Independent field subscriptions, free first calendar month, market defaults, grace/renewal and admin approval.
- Customer promo codes, owner consent where field-funded, Saha-funded reimbursement and field-specific debt/fraud handling.
- Transactional notifications, booking reminders (exact offsets pending), genuine immutable reviews.
- Iraq/Türkiye separate market configurations; Arabic/Turkish/English and RTL.
- Security, legal readiness, RLS, idempotency, backups and tests.

## 18.2 Deferred or not authorized to invent
- Paid Featured/Premium ranking.
- Owner staff roles, Support Admin, Finance Admin and Market Manager.
- General-purpose customer-owner chat.
- SMS/WhatsApp marketing.
- Customer promo codes for deposits/manual bookings.
- Subscription discount codes.
- Multi-field parent venue subscriptions or child-pitch hierarchy.
- Automatic payment gateways replacing the approved manual transfer workflow.
- AI review generation, review editing, review images.
- Any new monetization or cancellation policy not explicitly approved.

# 19. Milestone deliverables and acceptance map

| Milestone | Primary output | Mandatory proof |
|---|---|---|
| M0 | Coherent approved spec + OPEN register | Founder approval / contradiction checklist |
| M1 | Repo + CI + local/staging setup | Clean build and migration pipeline |
| M2 | Auth, DB, RLS, storage | Cross-role security and upload tests |
| M3 | Independent field onboarding/catalog | Publication/trial/media approval E2E |
| M4 | Atomic availability/holds | Concurrency race suite |
| M5 | Owner direct transfer and confirmation | Payment/receipt state-machine E2E |
| M6 | Owner operations | Multi-field dashboard UAT |
| M7 | Flutter customer journey | Iraq/Türkiye verified booking E2E |
| M8 | Changes/refunds/disputes | Refund and reschedule invariants |
| M9 | Subscriptions | Independent field expiry/renewal UAT |
| M10 | Promos/reimbursements | Redemption, payout and debt reconciliation |
| M11 | Notifications/reviews | Event replay, authentic review tests |
| M12 | Hardening | P0 QA/security/accessibility/restore signoff |
| M13 | Pilot and release | Founder + operations + legal release approval |

**Proposed planning rule:** Estimate milestones after Phase 0/1 discovery, based on team size and real provider constraints. Do not label invented weeks or deadlines as founder commitments.

# 20. Codex work-package protocol

Each Codex task should be small enough to review and test independently. Use the following ticket template:

```md
## Task: <short action title>
**Milestone:** M<n>
**Spec references:** <document + section>
**Approval status:** APPROVED / PROPOSED / OPEN
**Scope:** <files/modules to change>
**Inputs:** <existing schema, APIs, fixtures>
**Expected behavior:** <positive/negative/boundary cases>
**Security/field scope:** <who can act; which venue_id>
**Currency/timezone impact:** <IQD/TRY; field-local/UTC>
**Idempotency/audit:** <required keys and immutable events>
**Acceptance tests:** <IDs from 12_TESTING...>
**Out of scope:** <explicit exclusions>
**Deliverables:** <code, migrations, tests, docs>
**Definition of done:** <CI, tests, manual verification>
```

**Mandatory Codex execution sequence for each task:**
1. Read `AGENTS.md` and the relevant approved specification sections.
2. Inspect current repo and existing migrations; do not assume empty project.
3. Identify ambiguous/conflicting requirements before editing.
4. State implementation plan and affected contracts.
5. Implement smallest safe change with tests.
6. Run formatting, type checks, relevant unit/DB/RLS/integration tests.
7. Report changed files, test results, migrations, risks and unresolved questions.
8. Do not mark a feature complete if tests were not run or failed.
9. Never make external payments, send real OTP, modify production financial data or deploy production without explicit authorization.

# 21. Parallel work and dependency management

**Can run in parallel after interfaces stabilize:**
- Flutter component library and web design system.
- Localization catalog and accessibility test fixtures.
- Public field listing UI and field catalog read APIs.
- Notification template copy and outbox infrastructure.
- Owner dashboard read-only screens and backend queue read APIs.

**Must be sequenced/controlled:**
- Financial mutations after trusted ledger/role model.
- Public checkout after atomic hold, receipt verification and owner operations.
- Subscription entitlement before allowing field to accept bookings.
- Promo redemption after verified booking confirmation and immutable promo snapshots.
- Reimbursement payout after refund/reconciliation/debt invariants.
- Ownership transfer after session revocation and field-scoped authorization.
- Production launch after operational bank/legal validation.

**Integration rule:** One migration owner or carefully serialized migration review. Parallel agents may write UI packages but must not independently create contradictory database tables or financial state machines.

# 22. Risk register and mitigation

| Risk | Impact | Mitigation | Gate |
|---|---|---|---|
| Legacy parent/child field language | Wrong schema/subscription | Phase 0 reconciliation and ADR | M0 |
| Manual transfer proof forged | False booking confirmation | Owner verifies actual funds, audit and escalation | M5 |
| Double booking under concurrency | Customer harm | DB transactional slot exclusivity and race tests | M4 |
| Cross-field owner access | Privacy/financial loss | RLS, trusted server auth and owner transfer tests | M2/M12 |
| Mixed IQD/TRY arithmetic | Incorrect money | Integer minor units, market-scoped ledger | M5/M10 |
| DST/calendar mistakes | Wrong match time | IANA zone + UTC storage + boundary tests | M4 |
| Subscription wrong scope | Unrelated fields blocked | Field-scoped entitlement and renewal tests | M9 |
| Owner slow receipt verification | Stuck inventory | Timed escalation, no silent auto-confirm | M5 |
| Refund not actually received | Customer dispute | Owner proof + customer decision + admin adjudication | M8 |
| Promo/reimbursement leakage | Saha loss | Consent, immutable ledger, same-field debt offsets | M10 |
| Notification delivery failure | Missed action | Durable inbox/outbox, retries and visible deadlines | M11 |
| Legal/provider availability differences | Launch blocked | Per-market operational/legal gates | M0/M13 |
| Agent invents business decisions | Product drift | OPEN register, AGENTS.md and founder approval | All |

# 23. Release checklist

- [ ] Approved document manifest complete; revised `06` and `07` explicitly resolved.
- [ ] Every independent field has its own `venue_id`, subscription, booking inventory and receiving destination.
- [ ] Anonymous browse and verified OTP booking completion pass.
- [ ] Booking duration, horizon, lead, holds, proof retries and owner escalation pass.
- [ ] All payment flows have correct beneficiaries, integer minor units and verified-money states.
- [ ] Customer reschedules, refunds, disputes and admin interventions pass.
- [ ] Subscription trial, renewal, grace and field isolation pass.
- [ ] Promo, consent, Saha reimbursement, debt and appeal cases pass.
- [ ] Owner and Super Admin RLS, MFA, audit, evidence security and ownership transfer pass.
- [ ] Notification outbox/retry, field routing and completed-booking reviews pass.
- [ ] Flutter iOS/Android and Next.js dashboards pass AR/TR/EN, RTL and accessibility.
- [ ] Backups, restores, monitoring, incident runbooks and rate limits tested.
- [ ] Iraq and Türkiye bank destinations/provider operations validated.
- [ ] Local legal/tax/privacy/retention review complete.
- [ ] No P0 acceptance failures; founder signs off launch.

# 24. Pending decisions and founder review

The following must **not** be assumed decided merely because this roadmap is approved:
1. Explicit approval and full reconciliation of revised `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` and `07_DATABASE_AND_BACKEND_v2.1.md`.
2. Exact booking reminder offsets (document 10 suggests 24h and 2h, but this is OPEN).
3. Review text length, eligibility of verified manual bookings, hidden-review rating denominator and public reviewer identity.
4. Launch city/pilot order, release date, initial venue count and staffing.
5. Production SMS/OTP, Web Push/mobile push, malware scanning and transfer-provider availability by market.
6. Market-specific legal/tax/invoice/privacy/retention and Saha receiving account validation.
7. Concrete production SLOs, traffic estimates, supported minimum devices and backup RPO/RTO.
8. Any remaining discrepancies between older specifications and the independent-field business model.

**Founder approval request:** Review the phase order, MVP boundaries, dependencies and acceptance gates. If approved, mark this roadmap as accepted while preserving the explicit OPEN items.

---

**End of file.**
