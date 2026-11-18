# SAHA — 11_TECHNICAL_ARCHITECTURE.md
## Production-Oriented Architecture, Domain Boundaries, Data Integrity, Security and Deployment

**Version:** 1.0  
**Date:** 2026-11-17  
**Status:** DRAFT — founder review required before treating architectural proposals as final  
**Language:** English  
**Approved stack:** Flutter customer mobile apps; Next.js owner and Super Admin web dashboards; Supabase backend (PostgreSQL, Auth, Storage, Realtime and trusted server functions).  
**Markets:** Iraq (IQD; `Asia/Baghdad`) and Türkiye (TRY; `Europe/Istanbul`).  
**Cross-reference:** `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `02_CUSTOMER_APP_SPECIFICATION.md`, `03_VENUE_OWNER_DASHBOARD.md`, `04_SUPER_ADMIN_DASHBOARD.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`, `07_DATABASE_AND_BACKEND_v2.1.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `09_UI_UX_DESIGN_SYSTEM.md`, `10_NOTIFICATIONS_AND_REVIEWS.md`, `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`, `13_DEVELOPMENT_ROADMAP.md`, `14_PENDING_DECISIONS.md`, `AGENTS.md`.

> **Codex implementation instruction:** Distinguish **APPROVED** founder decisions from **PROPOSED** technical choices and **OPEN** operational/legal decisions. Do not silently invent financial rules, payment providers, booking state transitions or owner permissions. A later founder decision overrides older contradictory documents: **one physical football field = one independently bookable public listing = one independent monthly subscription**. The legacy database table `venues` denotes an individual field, not a parent facility; do not create a nested `pitches` hierarchy. This document does not authorize automatic confirmation of bank transfers.

---

# 1. Executive architecture

SAHA is a multi-market, multi-tenant marketplace with three user experiences and one trusted transactional backend.

```mermaid
flowchart TD
  C[Flutter customer app] --> API[Trusted API / Supabase Edge Functions]
  O[Next.js field-owner dashboard] --> API
  A[Next.js Super Admin dashboard] --> API
  C --> R[Authorized read-only Supabase queries]
  O --> R
  A --> R
  API --> DB[(Supabase PostgreSQL)]
  API --> ST[(Supabase private/public Storage)]
  DB --> OUT[Transactional outbox]
  OUT --> WORK[Workers and scheduled jobs]
  WORK --> PUSH[Mobile / Web Push]
  WORK --> MAIL[Critical admin email]
  WORK --> SMS[SMS OTP provider]
  WORK --> API
  API --> AUD[Immutable audit / financial ledgers]
```

**APPROVED:** Flutter for customer iOS/Android; Next.js for both web dashboards; Supabase for backend; customer transfers directly to field owner, subscription payments go to Saha, Saha-funded reimbursements go from Saha to field owner. **PROPOSED:** Use a TypeScript monorepo for web/backend and a Flutter app in the same repository, with a versioned API contract, domain service boundaries, and a Postgres transactional outbox. The approved stack does not require microservices.

## 1.1 Core invariants

1. One `venues.id` = one independent football field with its own calendar, price, owner relationship, subscription, trial, status, ratings and payment destination.
2. An owner account can manage multiple fields; entitlement is checked **for the selected field**, never at owner-account level.
3. All booking/hold/manual-booking/reschedule conflicts are resolved atomically in PostgreSQL, not in the UI.
4. Every money value is integer minor units: IQD integer dinars; TRY integer kuruş. Never use JavaScript floats for financial arithmetic.
5. Customer booking money is **not Saha revenue**; only verified subscriptions are Saha subscription revenue. Saha-funded reimbursements are separate outflows.
6. Uploaded proof does not imply money received. Customer transfers are verified by field owner; Saha subscription transfers by Super Admin only.
7. Privileged financial actions use trusted server endpoints, authorization, idempotency, audit, immutable evidence and ledger entries.
8. Expired/suspended field A must not disable unrelated field B; no cross-field debt offset without separately approved policy.
9. Notifications and push delivery never authorize or mutate underlying financial state.
10. Privacy, payment provider and legal compliance are market-specific and require external validation before launch.

# 2. Repository structure — PROPOSED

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
      lib/app/ lib/core/ lib/features/
      test/ integration_test/
      android/ ios/
    owner_web/
      src/app/ src/features/ src/components/ src/lib/
      tests/
    admin_web/
      src/app/ src/features/ src/components/ src/lib/
      tests/
  packages/
    api-contracts/
    domain-types/
    validation/
    money-time/
    design-tokens/
    ui-web/
    i18n/
    eslint-config/
    tsconfig/
  supabase/
    config.toml
    migrations/
    seed/
    functions/
      booking-create-hold/
      booking-upload-proof/
      booking-review-proof/
      booking-cancel/
      booking-reschedule/
      subscription-review/
      promo-validate/
      reimbursement-settle/
      admin-decisions/
      notification-dispatch/
    tests/
  workers/
    deadline-scheduler/
    notification-outbox/
    reconciliation/
  infra/
    ci/ monitoring/ runbooks/
  scripts/
    generate-types/
    check-contracts/
```

**PROPOSED:** `pnpm` workspace for TypeScript, Dart/Flutter toolchain separately, shared JSON/OpenAPI schemas for cross-platform contracts. Avoid importing backend service-role modules into any client bundle. Do not depend on Flutter being able to import TypeScript directly; generate Dart DTOs or validate against the same schema.

# 3. Domain ownership and module boundaries

| Domain | Owns | May read | Must not own |
|---|---|---|---|
| Identity & Access | OTP, memberships, sessions, MFA, permissions | Field/account references | Financial approval |
| Field Catalog | Individual field listing, media, features, approved edits | Owner, subscription entitlement | Booking money |
| Availability | Hours, closures, canonical slot inventory | Bookings and field status | Receipt verification |
| Booking | Holds, app/manual bookings, reschedules, lifecycle | Catalog, availability, verified payment result | Subscription collection |
| Booking Payments | Owner receiving destination snapshots, proof and owner verification | Booking totals | Saha subscription revenue |
| Refunds & Disputes | Obligations, proof, customer confirmation, admin adjudication | Verified customer payments | Fraud reimbursement debt |
| Subscriptions | Per-field trial, term, grace, owner→Saha proof, admin verification | Field publication | Customer payment confirmation |
| Promotions | Customer promo eligibility, scope, consent, immutable booking snapshot | Booking, field, customer | Subscription discounts |
| Reimbursements | Saha-funded entitlements, freeze, settlement, debt | Booking completion/refunds | Customer refund money |
| Reviews | Booking-linked immutable stars/text, field aggregation | Completed booking | General messaging |
| Notifications | Inbox, push/email/SMS OTP delivery, reminders | Domain events | Business state mutation |
| Trust & Safety | Sanctions, fraud, appeals, ownership transfer | Audit, evidence | Rewriting financial history |
| Audit & Compliance | Immutable actor/evidence/event log, retention holds | All domains via restricted access | Product state decisions |

**PROPOSED rule:** Domain mutations must be invoked through explicit commands; never update booking, subscription or financial state directly from a generic admin table editor.

# 4. Identity, authentication and authorization

## 4.1 Identity model

- **APPROVED:** Browsing anonymous; phone OTP verification required when completing a booking. One verified customer account may use both markets regardless of phone prefix/language.
- **APPROVED:** One field-owner admin per field; one owner may have many field memberships; one Super Admin account for MVP; no staff/support/finance/market admin roles in MVP.
- **APPROVED:** Owner phone change verifies old and new numbers; if old inaccessible, documented Super Admin recovery; revoke other sessions after change.
- **APPROVED:** Super Admin email/password + mandatory TOTP MFA, 10 single-use recovery codes, identity-verified recovery if all factors lost, no SMS/email-only MFA bypass.
- **APPROVED:** Super Admin sessions: 15min inactivity / 12h absolute; owner: 24h inactivity; customer: renewable up to 30 days. OTP: 5min validity, 5 wrong attempts, 60sec resend, max 5 SMS/phone/hour plus IP/device controls.

## 4.2 Authorization matrix

| Action | Anonymous | Customer | Current field owner | Super Admin |
|---|---|---|---|---|
| Read published fields/availability | Yes | Yes | Yes | Yes |
| Create booking hold | No verified booking completion | Own verified booking flow | No impersonation | Exceptional controlled operation only |
| Verify customer→owner funds | No | No | **Own field only** | Case adjudication only; not routine |
| Manage own field hours/photos/price | No | No | Yes, subject to booked-slot restrictions | Controlled override |
| Approve field publication/restricted edits/video | No | No | No | Yes |
| Verify owner→Saha subscription receipt | No | No | No | **Yes only** |
| Create customer promo | No | No | No | **Yes only** |
| Consent to field-funded promo | No | No | **Own field only** | Cannot fabricate owner consent |
| Execute Saha→owner reimbursement payout | No | No | No | **Yes only** |
| Review completed booking | No | Own eligible booking only | No | No fabricated review |
| Transfer field ownership | No | No | Consent/initiate own field | Final approval after both consents |
| Review audit/evidence | No | Narrow own case | Narrow own field case | Scoped privileged access |

**RLS defense in depth:** Tables require explicit deny-by-default policies; use `auth.uid()` plus membership lookup and server-side verification. Avoid relying on JWT custom claims that may remain stale after ownership transfer; recheck current membership in the database for sensitive actions. Service-role credentials stay exclusively on trusted servers.

# 5. Canonical field model and tenant isolation

**APPROVED mapping:** `venues.id` is canonical `field_id`; each row represents one physical football field. `venue_id` in dependent tables references that one field. No parent `facilities`→`pitches` booking hierarchy, no shared subscription for multiple fields. Any legacy `pitch_id` must be a strict one-to-one alias, not a second independent resource.

**PROPOSED relational skeleton:**

```text
users / auth.users
  ├── field_owner_memberships (user_id, venue_id, active)
  └── customer_profiles
venues (id, market_id, city_id, owner..., publication_state, timezone)
  ├── venue_subscriptions (venue_id UNIQUE)
  ├── field_media / field_features / field_blocks
  ├── field_opening_hours
  ├── field_payment_destinations
  ├── bookings (venue_id)
  ├── field_reviews (venue_id)
  ├── promo_field_consents (venue_id)
  ├── reimbursement_entries (venue_id)
  ├── field_restrictions (venue_id)
  └── audit_events (venue_id)
```

Use schema/table names in `07_DATABASE_AND_BACKEND_v2.1.md` as the database design authority **once its revised version is approved**; names above are conceptual and may need reconciliation. Do not generate contradictory migrations from different document versions. Enforce FK integrity and non-null field identity on all field-scoped financial and entitlement rows.

## 5.1 Field status gates

A field is newly bookable only if: published/approved, not blocked by applicable safety/fraud/refund restriction, within active subscription/trial/grace entitlement, requested slot valid and available, and required payment destination is operational. Grace allows new bookings until its end; after grace no app **or manual** new bookings for that field. Existing confirmed bookings/refund/dispute workflows remain operable. A financial suspension alone does not auto-cancel confirmed bookings.

# 6. Time, availability and concurrency

## 6.1 Time representation

- **APPROVED:** 60-minute aligned slots, 1–3 contiguous hours; minimum 30min before match; booking through end of 14th calendar day in **field-local** timezone.
- Store canonical instants as UTC `timestamptz`; retain `timezone_id`, original local date/time and selected UTC offset as immutable booking snapshots for support/audit.
- Handle repeated local hours by separate offset/instant identity and reject nonexistent local hours. If timezone rules change, preserve booked UTC instants.
- Owner may define 24h schedule, close specific unbooked slots, never alter already booked inventory.

## 6.2 Atomic slot claims — PROPOSED implementation

Prefer one authoritative reservation/slot-claim table with database-enforced exclusion/uniqueness for overlapping active claims, or a canonical 60min slot inventory with unique `(venue_id, starts_at_utc)` active ownership. Holds, manual bookings, confirmed bookings and proposed reschedule candidates all claim the **same inventory**.

```sql
-- Illustrative concept, NOT a ready-to-run migration:
-- slot_claims(venue_id, starts_at_utc, claim_kind, booking_id,
--             hold_expires_at, state, unique active slot ownership)
-- One transaction locks/checks all requested slots, claims all or none.
-- Release/reassignment must be atomic and idempotent.
```

**Do not rely solely on `SELECT` then `INSERT` without a DB constraint/lock**: two customers may book simultaneously. For 2–3h bookings, acquire slot locks in deterministic chronological order to avoid deadlocks. Use short DB transactions; upload scans and external network calls must happen outside locks, with verified registration deadline rules handled atomically.

## 6.3 Booking lifecycle

```mermaid
stateDiagram-v2
  [*] --> Held
  Held --> Expired: hold deadline / no registered proof
  Held --> PendingOwner: scanned proof registered in time
  PendingOwner --> Confirmed: owner verifies actual funds
  PendingOwner --> Retry: owner rejects receipt
  Retry --> PendingOwner: replacement proof within 30m
  Retry --> Cancelled: retry expires
  PendingOwner --> Underpayment: verified amount insufficient
  Underpayment --> PendingOwner: correction proof in 30m
  Underpayment --> Escalated: unresolved case
  PendingOwner --> Escalated: owner review deadline
  Escalated --> Confirmed: valid owner verification
  Confirmed --> Completed: legitimate match completion
  Confirmed --> Cancelled: authorized cancellation
```

Diagram simplifies exceptional cases; actual transition guards must follow approved booking engine document. **Never auto-confirm or auto-cancel** merely because owner failed to review, including when match ends. Escalate to Super Admin.

## 6.4 Hold and proof clocks

- Initial hold **15min** when match start >60min away; **5min** when match start is 30–60min away.
- A successfully registered, security-scanned proof **before hold expiry** protects slot while owner reviews. Receipt registration is server-authoritative.
- Rejected receipt → 30min protected retry, then release; this timeout **does not** count toward hold-abuse limit.
- Underpayment → 30min correction and max **2 additional** receipt attempts; keep slot protected as specified.
- One active initial hold per customer; 3 expired initial holds/rolling 24h → 24h hold creation restriction; admin override requires reason/audit.
- Escalation earlier of receipt upload +30min or match start −60min; immediate if upload inside 60min. Match end unresolved → Super Admin escalation without auto-confirm/cancel.
- All timers scheduled in UTC; recompute from DB, never trust browser countdown or push delivery.

# 7. Payments, receipts and financial boundaries

## 7.1 Money flows

| Flow | Sender → recipient | Who verifies actual receipt? | Financial ownership |
|---|---|---|---|
| Booking 50% deposit / 100% full | Customer → field owner | Field owner | Owner/customer booking ledger |
| Customer refund | Field owner → customer | Customer confirmation or Super Admin adjudication | Refund obligation ledger |
| Monthly field subscription | Field owner → Saha | **Super Admin only** | Saha subscription revenue |
| Saha-funded promo reimbursement | Saha → field owner | Super Admin payout + reconciliation | Saha reimbursement expense |

**APPROVED:** No Saha booking commission, customer service fee, or automatic payment gateway in MVP. Show owner beneficiary and IBAN/wallet destination, then upload receipt. A screenshot never substitutes for verification of actual funds. Customer and owner financial destination snapshots must be immutable once payment instructions are issued.

## 7.2 Currency math

Use `bigint`/integer minor units and explicit currency code. For a 50% deposit: `deposit = ceil(total_minor_units / 2)`, `balance = total - deposit`. Percentage promo: exact integer arithmetic and half-up rounding to minor unit; final payable must be >0. Never use floats, cross-market aggregation or an exchange rate without approved FX policy. Snapshot original price, duration, discount, owner destination, funding party and amount owed at booking confirmation.

## 7.3 Receipt security and proof lifecycle

- Private proof/evidence: JPG/PNG/PDF <=10MB; field photos JPG/PNG/WebP <=10MB, max 10; field video MP4 <=100MB, max 1, admin moderation required.
- Server verifies actual file signature/MIME, size and malware scan before accepting evidence; unscanned receipt is invalid.
- Use short-lived authenticated upload grants; private storage buckets; object hash, uploader, timestamps, scan result and immutable evidence reference.
- Avoid public evidence URLs and exposing personal financial data in notifications.
- Duplicate proof/duplicate callback must not create a second payment verification or booking.
- Overpayment: apply to remaining balance then track excess refund; underpayment handled via correction flow.
- Late transfer after expired hold does not resurrect booking; separate financial case, owner responds within 24h or escalate; resolution by refund or customer-consented fresh booking with availability.

# 8. Booking changes, cancellation and refunds

- Customer reschedule only if >=3h before original start, max one **successful** reschedule and one active request. Original slot stays protected while proposed slot is reserved; owner has 30min to decide.
- If proposed price increases, customer has 15min to upload difference proof; owner verifies actual funds before atomic finalization. Failure leaves original booking unchanged.
- Preserve original **absolute promo discount** only if new slot remains within original promo scope; otherwise reject reschedule.
- Customer cancellation >=3h before match → 100% of **verified actual customer payment** refundable; <3h ordinarily no refund unless documented Super Admin exception.
- Field owner cannot unilaterally cancel confirmed paid app booking; unsafe/unusable field intervention requires Super Admin evidence/decision and full applicable refund.
- Refund due within 24h of approved/verified obligation. Owner transfers directly to customer and uploads proof. Customer confirms or disputes; 48h silence **never auto-confirms**. Super Admin adjudicates disputes, never auto-closes them.
- Refund installments and total must never exceed actual verified customer payment. Overdue refund may block new bookings on **affected field only**. Refund-only short chat is permitted; no general chat.

**PROPOSED:** Use an append-only `refund_ledger` plus case state machine and payment-proof snapshots; protect against race between cancellation, reschedule and refund with row locks and transition version checks.

# 9. Field subscription engine

## 9.1 Approved rules

- **30,000 IQD per independent field/month** in Iraq; **1,250 TRY per independent field/month** in Türkiye. Super Admin can change future market defaults and apply field-specific overrides with reason/audit.
- First **calendar month free per field** from first publication; never restart trial on republish, owner transfer or reactivation.
- One subscription term and original day-of-month anchor per field (Jan31→Feb28→Mar31), reminders 3 days and 1 day before expiry.
- Renewal only **after** expiry; 3-day grace; after grace block new app/manual bookings for affected field, not existing bookings/refunds.
- Renewal <=30 days late anchors to **previous expiry** (delayed days consumed); >30 days late starts new term at new payment/approval date, no inactive-period backpay and no second trial.
- Owner transfers to **Saha receiving account**; only Super Admin verifies actual receipt and approves/rejects. Upload alone does not activate. All manual activation, days/price override, approval/rejection and exceptional actions require audit and reason as applicable.

## 9.2 Entitlement API — PROPOSED

`getFieldBookingEntitlement(field_id, at_utc)` returns `{allowed, state, term_start, term_end, grace_end, restriction_codes, policy_version}` from a trusted backend. Do not cache authorization across a mutation; recheck inside booking/manual booking transaction. An owner-level “active subscription” boolean is prohibited.

# 10. Customer promotions and reimbursement engine

- Super Admin alone creates promo codes: percentage/fixed, optional cap/min original booking amount, mandatory expiry, global/country/city/**individual field** scope, one code/booking, one confirmed use/customer/code, no stacking, payable >0.
- Eligible **only** for 100% upfront app booking; not deposit/manual. Switching to deposit removes promo with user-visible recalculation.
- Promo eligibility locks when receipt successfully registered before expiry, even if owner approves later. Consume redemption only upon booking confirmation; failed booking does not consume.
- Field-funded campaign requires explicit consent **per affected independent field**; withdrawal prospective, preserving confirmed bookings and successfully uploaded receipts before withdrawal.
- Funding/financial terms immutable after first confirmed use; customer promo never discounts field subscription.
- On refund-eligible cancellation, restore one-time use only if code remains active, unexpired and applicable.
- Saha-funded reimbursement potentially matures 24h after match end when no blocking cancellation/refund/dispute; cancelled bookings without refund ineligible.
- Weekly settlement every 7 days anchored to first settlement **for each field**. Only Super Admin pays Saha→owner with transfer proof. Freeze disputed portion only.
- Partial customer refund reduces reimbursement proportional to fraction of verified customer payment refunded. Already-paid overage/fraud becomes immutable field-attributed debt, offset only against **future Saha-funded reimbursements for that field**, never customer money or unrelated fields. Admin corrections/waivers require reason/audit.

**PROPOSED:** Separate immutable `promotion_redemptions`, `reimbursement_ledger`, `settlement_batches`, `payout_proofs`, `field_debts`, `debt_offsets`. Reconcile ledger sums to external bank transfer statements; do not silently net subscription charges with reimbursement.

# 11. Reviews and notifications

## 11.1 Reviews

**APPROVED:** Only actual completed booking customer can submit one immutable review per booking, text + integer 1–5 stars, no images/editing. Review belongs to played field; equal weight across eligible field reviews. Zero reviews → “No reviews yet”, not zero average. No paid ranking; smart distance+rating+availability ranking weights remain unspecified.

**PROPOSED DB:** Unique `(booking_id)` review constraint, server-verified booking completion and ownership, immutable review content, moderation decision trail. Do not permit anonymous or unverifiable manual booking reviews while that policy is OPEN. Moderated-hidden review denominator and display-name privacy are OPEN.

## 11.2 Notification architecture

**APPROVED channels:** Customer Flutter inbox/mobile push; owner Next.js inbox/Web Push; Super Admin inbox/Web Push plus email for critical incidents; SMS OTP. No marketing SMS/WhatsApp in MVP.

**PROPOSED:** A transactional outbox in same DB commit as business event; worker creates recipient-scoped inbox and attempts push/email. Retry transient delivery failures; never replay business transaction. Ownership transfer revokes former owner's new operational notifications. Deep links recheck authorization. Every event includes field identity. Exact booking reminder offsets are **OPEN** (24h/2h is only a proposal in document 10); subscription 3d/1d offsets are approved.

# 12. API contracts and trust boundaries

**PROPOSED API style:** Versioned JSON HTTPS endpoints exposed via Supabase Edge Functions or Next.js trusted server handlers, using shared schema validation. Keep a consistent error envelope and idempotency semantics. Read-only catalog may use RLS-protected Supabase queries; sensitive mutations must go through trusted commands.

| Endpoint / command | Actor | Key validation |
|---|---|---|
| `GET /v1/fields` | Public | Published-only, market/area filters, no private data |
| `GET /v1/fields/{id}/availability` | Public | Field-local horizon, entitlement, no private booking data |
| `POST /v1/bookings/holds` | Verified customer | One active hold, slot locks, limits, entitlement |
| `POST /v1/bookings/{id}/receipt` | Booking customer | Deadline, scan, evidence ownership, idempotency |
| `POST /v1/bookings/{id}/verify` | Current field owner | Actual funds, field membership, state transition |
| `POST /v1/bookings/{id}/reject-receipt` | Current field owner | Reason, retry deadline, audit |
| `POST /v1/bookings/{id}/reschedule` | Booking customer | >=3h, max 1 successful, candidate slots |
| `POST /v1/reschedules/{id}/decision` | Current field owner | 30min decision, payment-difference guard |
| `POST /v1/bookings/{id}/cancel` | Customer / authorized admin | 3h policy, verified refund basis |
| `POST /v1/refunds/{id}/proof` | Current field owner | Evidence scan, obligation cap |
| `POST /v1/refunds/{id}/dispute` | Booking customer | Authz, no silence auto-confirm |
| `POST /v1/fields/{id}/manual-bookings` | Current field owner | Same inventory and subscription gate |
| `POST /v1/subscriptions/{fieldId}/proof` | Current field owner | Post-expiry only, Saha receiving snapshot |
| `POST /v1/admin/subscriptions/{id}/decision` | Super Admin | Actual Saha receipt, MFA, reason, audit |
| `POST /v1/admin/fields/{id}/publish` | Super Admin | First-publication trial once |
| `POST /v1/admin/promotions` | Super Admin | Scope, expiry, consent, funding |
| `POST /v1/admin/settlements/{id}/payout` | Super Admin | Eligibility, transfer proof, immutable ledger |
| `POST /v1/reviews` | Completed booking customer | One per booking, 1–5 stars, text, immutable |
| `POST /v1/admin/ownership-transfers/{id}/decide` | Super Admin | Both consents, liability allocation, atomic revoke |

**PROPOSED response errors:** `AUTH_REQUIRED`, `FORBIDDEN`, `FIELD_UNAVAILABLE`, `SUBSCRIPTION_EXPIRED`, `SLOT_CONFLICT`, `HOLD_EXPIRED`, `RECEIPT_SCAN_PENDING`, `RECEIPT_INVALID`, `RETRY_LIMIT`, `INVALID_TRANSITION`, `AMOUNT_MISMATCH`, `PROMO_INELIGIBLE`, `RATE_LIMITED`, `IDEMPOTENCY_CONFLICT`, `REVIEW_NOT_ELIGIBLE`. Return safe localized user messages through client catalogs, not raw DB errors.

# 13. Idempotency, audit and transactional integrity

1. Every high-impact command accepts stable client-generated idempotency key bound to actor, operation and request hash; repeat with same payload returns original result; same key with different payload fails.
2. Database transaction performs authorization, current-state/version check, slot/ledger mutation, audit event and outbox insertion atomically.
3. External bank verification is **human-confirmed** in MVP; never infer verified funds from screenshot, OCR, SMS or push.
4. Use append-only financial events and compensating entries. Do not update/delete already paid settlement or verified transfer history.
5. Record actor, role, market, field, reason, prior/new state, evidence hash, timestamp, request/correlation ID and policy version for sensitive actions.
6. Use Postgres constraints for unique review/field subscription/slot claim, FK integrity and nonnegative monetary balances.
7. Keep failed attempts and rejected proofs in audit history with restricted visibility.
8. Background jobs must be restart-safe, retry-safe and bounded; use advisory locks or claim/lease patterns for single execution where needed.
9. Scheduled transitions must re-read authoritative DB state; stale jobs cannot expire a renewed subscription or a corrected receipt.
10. No user, owner or Super Admin should be able to bypass financial rules via direct table update in frontend.

# 14. Security and privacy engineering

**PROPOSED baseline:** OWASP ASVS-aligned secure development, threat modeling for financial flows, least-privilege Supabase service roles, row-level security, environment-separated credentials, encrypted backups and secret rotation.

- Enforce HTTPS/TLS, secure cookies for web, mobile secure storage for refresh tokens, CSRF defense for cookie-authenticated mutations and CSP for Next.js.
- Strong rate limits on OTP, holds, proof upload, promo redemption, refund disputes and admin login; combine account/IP/device signals without relying solely on IP.
- Separate public media from private receipts/IDs/refund evidence; use short-lived signed URLs after authorization and scan validation.
- Scan uploaded files before publication/acceptance, hash originals, prevent path traversal, enforce per-object ACL.
- Validate ownership on every field-scoped query/mutation; invalidate memberships and push subscriptions immediately after transfer.
- Restrict logging of PII, OTP, IBANs, wallet IDs and proof contents; redact errors and traces.
- Super Admin security recovery requires documented identity verification and audit; no email/SMS-only bypass.
- Account deletion: delete/anonymize personal data where appropriate, retain finance/booking evidence under applicable market law and legal holds; legal retention periods remain **OPEN pending local review**.
- Iraq/Türkiye cross-border data transfer, tax, invoicing, SMS and payment-provider compliance require qualified review before launch.

## 14.1 Threat scenarios to test

| Threat | Required defense |
|---|---|
| Double booking during concurrent holds | DB-enforced atomic inventory uniqueness |
| Owner verifies another field's receipt | Membership + field-bound booking guard |
| Owner activates own Saha subscription | Super Admin-only trusted approval |
| Reused receipt for multiple bookings | Evidence hash/risk signal + distinct verified transfer reference; human review |
| Stolen JWT after ownership transfer | DB membership recheck and session revocation |
| Replay payout webhook/command | Idempotency, immutable ledger and proof verification |
| Expired hold revived by late proof | Server deadline and separate late-transfer case |
| Admin cancels paid booking without evidence | Restricted transition, reason, audit, refund obligation |
| Cross-field debt offset | Ledger field-scoped constraint and settlement guard |
| Public signed URL leaks proof | Short expiry, private bucket, authz, log redaction |
| Push notification grants access | Re-authenticate/authorize deep link |
| Customer fakes completed booking review | Trusted completion + booking ownership + unique constraint |

# 15. Background workers and schedules

| Job | Trigger | Safe behavior |
|---|---|---|
| Initial hold expiry | `hold_expires_at` | Release only if still initial held without timely registered proof |
| Rejected receipt retry expiry | 30min after rejection | Release protected slot, do not increment initial hold abuse counter |
| Underpayment correction expiry | 30min deadline | Apply approved escalation/release policy; no auto-verification |
| Owner receipt review escalation | Earlier of upload+30min / start−60min | Notify owner/admin; never auto-confirm/cancel |
| Match-ended unreviewed scan | Match end | Escalate Super Admin; keep financial case unresolved |
| Reschedule owner decision timeout | 30min | Preserve original booking, release proposed slot |
| Difference upload timeout | 15min | Preserve original booking, release candidate |
| Subscription reminders | 3d and 1d pre-expiry | Per field; dedupe and recalculate after override |
| Subscription grace expiration | 3d after expiry | Block new bookings for only field; preserve existing |
| Refund overdue alert | 24h obligation deadline | Escalate/restrict only affected field as authorized |
| Refund proof follow-up | 48h silence | Remind/escalate; never auto-confirm |
| Reimbursement eligibility | 24h after match end | Recheck cancellation/refund/dispute |
| Reimbursement settlement | 7-day field anchor | Generate field-scoped payable items, no automatic transfer |
| Fraud appeal deadline | 14 calendar days | Mark filing window; do not auto-adjudicate |
| Fraud appeal admin SLA | 7 calendar days after submission | Escalate overdue, no auto-decision |
| Notification dispatch | Durable outbox | At-least-once delivery with dedupe |
| Reconciliation | Scheduled/admin-triggered | Detect mismatch, never invent bank verification |

**PROPOSED:** Use Supabase scheduled functions/Postgres cron or a dedicated managed worker; choose based on availability, cost and operational reliability. Store job lease, attempts, errors, next retry and dead-letter status. All deadlines computed from UTC instants with local-calendar policy where specified.

# 16. Realtime and cache strategy

- **PROPOSED:** Supabase Realtime for owner action queue, field calendar changes, customer booking status and admin urgent inbox; treat events as invalidation hints and refetch authoritative server state.
- No client-side optimistic confirmation of booking/payment/subscription/refund/payout.
- Public field catalog may use short-lived caching with invalidation on publication, suspension, price or hours changes; availability must be freshly verified during hold creation.
- Avoid leaking private booking records through Realtime subscriptions; enforce RLS and recipient filtering.
- After reconnect, refresh booking state, server deadlines, subscription entitlement and pending proof status before allowing actions.
- Cache keys include market, locale, field and relevant authorization scope; never cache private owner/admin data in shared public caches.

# 17. Observability, backups and operations

**PROPOSED instrumentation:** Structured logs with `correlation_id`, `domain_event_id`, `field_id`, `booking_id` (where relevant), market and safe actor pseudonym; distributed tracing for trusted APIs, outbox lag and DB contention; no raw OTP/IBAN/evidence in logs.

**Minimum operational dashboards:**
- Booking hold conflict rate, expired/rejected/underpayment counts, owner review escalation age.
- Subscription receipt queue, verified revenue **by currency**, grace expirations, erroneous cross-field entitlement checks.
- Refund overdue/dispute age and actual verified customer funds outstanding.
- Reimbursement eligible/frozen/paid, per-field settlement lag and debt offsets.
- Push/email delivery failures, dead-letter queue and OTP rate-limit events.
- Review eligibility rejection rate, uniqueness violations, rating reconciliation drift.
- DB latency, transaction deadlocks, job retries, backup freshness and storage scan failures.

**PROPOSED recovery:** Automated encrypted DB backups and point-in-time recovery if available; encrypted private object backup strategy, restore drills, documented RPO/RTO to be decided, incident response and breach notification runbooks. Verify backups include financial audit and evidence references consistently.

# 18. Environments, CI/CD and migrations

**PROPOSED:** Separate local, staging and production Supabase projects and separate web deployments. Flutter builds configured per environment without embedding service-role credentials. Protect production with branch approvals and least-privilege deploy credentials.

**CI gates:**
1. Format/lint and strict TypeScript/Dart analysis.
2. Dependency and secret scans; license/security checks.
3. PostgreSQL migration lint, clean-database migration replay, RLS tests and generated types consistency.
4. Domain unit tests for money, dates, subscription anchor, promo and refund math.
5. Transactional integration tests with real Postgres constraints, concurrent slot claims and idempotency.
6. Next.js UI tests and Flutter widget/integration tests for AR/TR/EN, RTL and accessibility.
7. API contract tests and static checks that privileged service-role keys are not bundled.
8. Staging smoke tests and rollback rehearsal before production.

**Migration policy:** Forward-only, reviewed SQL migrations; destructive changes need explicit backfill and rollback/compensation plan. Preserve immutable financial history. Reconcile older `pitches` references to `venues.id` field identity before generating production schema. Never deploy contradictory v2.0/v2.1 database definitions simultaneously.

# 19. Testing strategy and acceptance matrix

| ID | Priority | Acceptance criterion |
|---|---|---|
| ARCH-001 | P0 | One owner manages three fields with three independent subscription entitlements. |
| ARCH-002 | P0 | Field A expiry never blocks entitled field B. |
| ARCH-003 | P0 | Database has no bookable child-pitch hierarchy under shared subscription. |
| ARCH-004 | P0 | Two concurrent requests cannot claim same field/time slot. |
| ARCH-005 | P0 | Multi-hour hold claims all slots atomically or none. |
| ARCH-006 | P0 | Manual booking conflicts with app holds/confirmed/reschedule candidates. |
| ARCH-007 | P0 | 14th local calendar day and DST ambiguous/nonexistent hour rules pass. |
| ARCH-008 | P0 | Initial 15/5min hold deadlines are server authoritative. |
| ARCH-009 | P0 | Timely scanned receipt protects slot until valid decision. |
| ARCH-010 | P0 | Rejected proof 30min timeout excludes initial-hold abuse counter. |
| ARCH-011 | P0 | Underpayment 30min and max two additional attempts enforced. |
| ARCH-012 | P0 | Owner review escalation never auto-confirms/cancels. |
| ARCH-013 | P0 | Late transfer cannot resurrect expired booking. |
| ARCH-014 | P0 | Booking owner verifies customer funds; Super Admin verifies Saha subscription funds. |
| ARCH-015 | P0 | Upload-only proof cannot activate booking/subscription. |
| ARCH-016 | P0 | IQD/TRY integer-minor-unit arithmetic and 50% ceil pass. |
| ARCH-017 | P0 | Promo only full upfront, consumed only on confirmation, scoped per field. |
| ARCH-018 | P0 | Venue-funded promo consent never leaks between sibling fields. |
| ARCH-019 | P0 | Customer reschedule preserves original on failed difference payment. |
| ARCH-020 | P0 | >=3h cancellation refund is 100% verified customer money. |
| ARCH-021 | P0 | Refund silence 48h never auto-confirms; disputes never auto-close. |
| ARCH-022 | P0 | Refund sum cannot exceed verified customer payment. |
| ARCH-023 | P0 | Trial starts on first field publication only once. |
| ARCH-024 | P0 | Renewal only after expiry; 3-day grace; <=30d late prior anchor. |
| ARCH-025 | P0 | Jan31→Feb28→Mar31 monthly subscription anchor preserved. |
| ARCH-026 | P0 | >30d late reactivation does not charge inactive backpay or restart trial. |
| ARCH-027 | P0 | Saha-funded reimbursement matures 24h after match, settles every 7d per field. |
| ARCH-028 | P0 | Payout requires Super Admin action and actual transfer proof. |
| ARCH-029 | P0 | Fraud debt offsets only same-field future Saha reimbursements. |
| ARCH-030 | P0 | Immutable paid ledger retained after correction/debt. |
| ARCH-031 | P0 | Fraud appeal 14d filing / 7d decision workflow enforced. |
| ARCH-032 | P0 | Field transfer needs both consents, admin approval and atomic membership revoke. |
| ARCH-033 | P0 | Owner cannot access another field's private booking or evidence. |
| ARCH-034 | P0 | Super Admin password+TOTP and recovery code/session rules enforced. |
| ARCH-035 | P0 | Sensitive actions enforce RLS + server authz even with direct API calls. |
| ARCH-036 | P0 | Private proof upload scanned; no public evidence URL. |
| ARCH-037 | P0 | One completed booking creates at most one immutable 1–5-star text review. |
| ARCH-038 | P0 | Review average computed per independent field; no-review state not zero. |
| ARCH-039 | P0 | Outbox replay cannot duplicate business mutation or recipient inbox item. |
| ARCH-040 | P0 | Owner transfer stops future operational push to former owner. |
| ARCH-041 | P0 | Financial commands are idempotent and append immutable audit events. |
| ARCH-042 | P0 | Failed provider notification never changes booking/refund/subscription state. |
| ARCH-043 | P0 | Production browser/mobile bundles contain no service-role secrets. |
| ARCH-044 | P0 | Admin financial reports separate customer→owner transfers from Saha revenue. |
| ARCH-045 | P1 | AR RTL, TR and EN supported in app and dashboards. |
| ARCH-046 | P1 | Monitoring identifies missed jobs, stale holds and financial reconciliation mismatches. |
| ARCH-047 | P1 | Staging restore drill verifies financial audit/evidence consistency. |
| ARCH-048 | P1 | CI blocks unsafe migrations, RLS regression and failing contract tests. |

# 20. Implementation phases — PROPOSED

| Phase | Deliverables | Exit gate |
|---|---|---|
| 0. Decisions & contracts | Resolve document precedence, schema, market settings, open questions | Approved migration/API contracts |
| 1. Foundation | Monorepo, CI, Supabase projects, Auth, RLS, MFA, i18n, design tokens | Security tests green |
| 2. Field catalog | Independent fields, onboarding, media scanning, approvals, owner membership | Field identity tests green |
| 3. Inventory & booking | Calendar, atomic slots, holds, manual booking, proof lifecycle | Concurrency and deadline tests green |
| 4. Finance & subscriptions | Owner receipt review, refund cases, per-field subscription proofs, grace | Money authority/entitlement tests green |
| 5. Customer UX | Flutter discovery, booking, receipts, cancellation/reschedule, reviews | End-to-end customer tests green |
| 6. Admin operations | Admin queues, promotions, reimbursements, fraud, ownership transfer | Financial audit and case tests green |
| 7. Notifications & hardening | Outbox, push, reminders, accessibility, observability, backup drills | Security/operational readiness green |
| 8. Market launch | Iraq/Türkiye provider, tax, privacy and receiving account validation | External launch gates satisfied |

**PROPOSED:** Ship a single-field end-to-end vertical slice first, then prove multi-field isolation before adding promotional settlement complexity. Avoid building all screens against mock finance logic and deferring DB constraints until late development.

# 21. Open decisions and external launch blockers

These are **not** silently approved by this architecture:

1. **OPEN:** Exact customer match reminder offsets (24h/2h in document 10 is a proposal).
2. **OPEN:** Review text length, author display privacy, manual booking review eligibility and hidden-review rating denominator.
3. **OPEN:** Exact ranking weights for distance/rating/availability; no paid featured ranking in MVP.
4. **OPEN:** Actual Saha subscription receiving account details in Iraq/Türkiye; do not invent IBAN/wallet numbers.
5. **EXTERNAL:** Operational availability of ZainCash, Qi Card, Iraqi bank transfers, SMS OTP, mobile push/Web Push and financial settlement rails.
6. **EXTERNAL:** Iraq/Türkiye legal review of refunds, consumer terms, taxes/invoices, privacy, data retention and cross-border transfers.
7. **PROPOSED:** Specific deployment provider, worker runtime, monitoring stack, backup RPO/RTO, database lock implementation and mobile push provider.
8. **DOCUMENT VERSION GATE:** `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` and `07_DATABASE_AND_BACKEND_v2.1.md` incorporate independent-field updates but remain pending explicit founder approval. Reconcile/approve before treating them as canonical migration authority.
9. **DOCUMENT VERSION GATE:** Older approved files may contain legacy multi-pitch terminology; later founder-approved independent-field rule takes precedence. Perform cross-document consistency audit before coding.
10. **OPEN:** Whether an underpayment correction timeout releases a slot immediately or requires a separate escalation path when funds have partially arrived; do not implement an irreversible refund/cancellation rule without confirmation from booking-engine authority.

# 22. Codex handoff and definition of done

Before writing code, Codex should:

- Read `AGENTS.md`, this architecture and all founder-approved specs; build a requirements traceability matrix.
- Flag conflicting versions and pending decisions; do not assume an old approved document overrides a later explicit founder decision.
- Produce a proposed schema/migration plan, RLS matrix, API contracts and end-to-end sequence diagrams for founder review.
- Prioritize authoritative state machines, concurrency and financial ledgers over visual polish.
- Implement vertical slices with real database constraints, tests, secure evidence storage and audit.
- Keep every independent field's subscription, calendar, price, reviews, promo consent and reimbursement attribution isolated.
- Never simulate successful bank verification in production or mark uploaded receipts as paid.
- Deliver setup instructions, env var inventory (without secrets), migration scripts, test commands, runbooks and deployment checklist.

**Definition of done for an MVP feature:** Approved policy implemented; authz/RLS tests; concurrent/idempotent state tests; correct market money/time; localized accessible UI; audit/outbox; error/retry handling; monitoring; documented operations; no open blocker hidden in code.

# 23. Founder review checklist

- [ ] Approve the proposed monorepo, API, domain boundaries and worker architecture.
- [ ] Approve the `venues.id` = individual football field canonical model and no child `pitches` hierarchy.
- [ ] Approve proposed DB-enforced slot-claim implementation approach.
- [ ] Approve trusted command endpoints and idempotency/audit conventions.
- [ ] Approve notification outbox and scheduled job strategy.
- [ ] Approve deployment, CI, testing and monitoring approach.
- [ ] Resolve or explicitly defer OPEN product decisions and external launch blockers.
- [ ] Reconcile and approve revised 06/07 specifications before generating final migrations.
- [ ] Explicitly approve `11_TECHNICAL_ARCHITECTURE.md` or request changes.

---

**End of document.** This file is a complete implementation-oriented draft, **not yet founder-approved**. Approved Saha business rules remain authoritative; proposed technology choices require review.
