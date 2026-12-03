# SAHA — 12_TESTING_AND_ACCEPTANCE_CRITERIA.md
## End-to-End Quality Strategy, Test Matrix, Release Gates and Acceptance Contracts

**Version:** 1.0  
**Date:** 2026-11-17  
**Status:** DRAFT FOR FOUNDER REVIEW  
**Language:** English  
**Products:** Flutter customer application (iOS/Android); Next.js owner dashboard; Next.js Super Admin dashboard; Supabase backend  
**Markets:** Iraq (IQD, Asia/Baghdad) and Türkiye (TRY, Europe/Istanbul)  
**Related:** `00_MASTER_PROJECT_CONTEXT.md` through `11_TECHNICAL_ARCHITECTURE.md`, especially `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`, `07_DATABASE_AND_BACKEND_v2.1.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `10_NOTIFICATIONS_AND_REVIEWS.md`.

> **Authority:** Founder-approved business decisions override test examples and proposed engineering targets. This file defines how to verify them. **One physical football field = one independent listing = one independent subscription.** In the database, `venue_id` is the canonical identifier of exactly one field. Do not build a multi-pitch parent/child subscription model. This document remains DRAFT until explicitly approved.

---

# 1. Purpose and quality philosophy

Codex and human reviewers must not mark a feature "done" merely because a screen renders or a happy-path API returns 200. A feature is accepted only when its authorization, concurrency, financial arithmetic, localization, audit, failure recovery, and real user workflow are verified.

Quality objectives:
1. Prevent double booking and accidental release of legitimately protected inventory.
2. Prevent fabricated payment confirmations, cross-field financial contamination and unapproved money movements.
3. Enforce market-specific currency/timezone behavior without client-side trust.
4. Ensure independent field subscriptions and correct role isolation.
5. Provide honest and accessible UI states across Flutter and Next.js.
6. Make retries, outages and scheduled jobs safe and idempotent.
7. Protect receipts, personal data, evidence and audit history.
8. Preserve review authenticity and immutable customer feedback.

**PROPOSED engineering standards** (not founder business decisions): deterministic test fixtures, automated CI gates, isolated staging, explicit risk-based release approvals, and measured nonfunctional performance/security thresholds.

# 2. Test taxonomy

| Layer | Scope | Preferred automation | Release role |
|---|---|---|---|
| Static checks | Formatting, lint, type checks, secret scanning | Every PR | Mandatory |
| Unit | Pricing, dates, state transitions, permissions helpers | Every PR | Mandatory |
| Property-based | Invariants across generated dates/amounts/state sequences | Every PR/nightly | Mandatory for financial/inventory core |
| Database | Constraints, migrations, RLS, triggers, transaction semantics | Every PR | Mandatory |
| Contract | Flutter/web ↔ trusted API ↔ event payloads | Every PR | Mandatory |
| Integration | Supabase Auth, DB, Storage, functions, jobs, notification outbox | Every PR | Mandatory |
| Concurrency | Multiple customers/owners/jobs racing for same slot | Nightly + release | Mandatory |
| End-to-end | Customer booking, owner review, admin decision | Release candidate | Mandatory |
| UI/visual | Responsive, RTL, dark/light if shipped, accessibility | PR + release | Mandatory |
| Security | Auth bypass, IDOR, RLS, uploads, secrets, session/MFA | Continuous + prelaunch | Mandatory |
| Operational | Recovery, retry, backup restore, alerts, provider failures | Prelaunch + periodic | Mandatory |
| Manual UAT | Founder/field owner/customer workflows in each market | Release candidate | Mandatory |

Tests should be tagged `P0` (must pass before release), `P1` (high priority), `P2` (enhancement). A P0 failure blocks launch even if it is rare.

# 3. Test environment and fixtures

## 3.1 Environments
- **Local:** Supabase local stack and emulated/test adapters for OTP, push, email and receipt scanning.
- **CI ephemeral:** Isolated PostgreSQL/Supabase schema seeded from migrations; no production secrets or real transfer destinations.
- **Staging:** Production-like deployments, synthetic customers/owners/admin, test-only payment destination labels, no actual customer funds.
- **Production:** Smoke checks limited to safe reads and synthetic/nonfinancial actions explicitly authorized by operations; never create real payable obligations casually.

**PROPOSED:** CI starts from an empty database and applies every migration in order. A second migration test upgrades a copy of the last released schema. Include rollback/forward-recovery rehearsal; do not assume all PostgreSQL migrations are safely reversible.

## 3.2 Required fixtures
- Iraq Baghdad field `IQ-A` with 30,000 IQD monthly subscription; Iraq second field `IQ-B` under same owner.
- Türkiye Istanbul field `TR-A` with 1,250 TRY monthly subscription; Yalova field `TR-B`.
- At least two owners, two customers, one Super Admin, plus anonymous session.
- One owner managing `IQ-A` and `IQ-B` to test independent field state.
- First-publication trial, active, expired, grace, suspended and transferred fields.
- Confirmed, manual, held, receipt-pending, rejected, underpaid, cancelled, refunded, disputed and completed bookings.
- Promo code scopes: global, market, city, independent field; owner-funded and Saha-funded.
- Cases with a partially refunded Saha-funded promo and previously paid reimbursement debt.
- Time fixtures: leap day, Jan 31 monthly anchor, midnight, repeated DST local hour, nonexistent DST local hour, timezone rule changes.
- File fixtures: valid JPEG/PNG/WebP photos, MP4 video, valid JPG/PNG/PDF receipts, invalid MIME, oversize, malware-positive and scan-timeout files.
- Arabic RTL, Turkish, English; device push permission denied/granted; slow/offline connections.

Never use real bank credentials, personal identity evidence, phone numbers or customer receipts in fixtures.

# 4. Canonical test invariants (P0)

**INV-01 — Independent field:** `venues.id` identifies one field. Each field has its own subscription, calendar, price, media, reviews, restrictions and payment destination. Owner portfolio is not a booking resource.

**INV-02 — Inventory exclusivity:** At most one active inventory claimant per field + UTC-aligned hour, including active initial hold, protected receipt review, manual booking, confirmed booking and protected reschedule candidate. Released/expired holds do not block new claims.

**INV-03 — Server authority:** No client can directly set `confirmed`, `paid`, `subscription_active`, `refund_received` or `reimbursement_paid`.

**INV-04 — Transfer destination:** Customer pays field owner; owner pays Saha subscription; Saha pays owner reimbursements. No mixing of ledgers or beneficiaries.

**INV-05 — Verified money:** Uploaded/scanned proof is evidence for review, not confirmation of actual transfer. Only authorized verifier may record verification.

**INV-06 — Currency:** IQD amounts are integer dinars; TRY amounts integer kuruş. Arithmetic is integer and never sums mixed currencies.

**INV-07 — Time:** Booking uses field-local IANA timezone for date/horizon and UTC instants for slot exclusivity.

**INV-08 — No silent state changes:** Notification delivery, push failure, customer silence or scheduler retries cannot confirm funds or refunds.

**INV-09 — Audit:** Financial/admin overrides, owner-sensitive changes, sanctions, decisions and ownership transfer retain reason, actor, time and immutable before/after records.

**INV-10 — Reviews:** Only completed actual booking, one immutable text+1–5-star review per booking and individual field.

**INV-11 — Scope:** Owner/admin RLS and trusted API checks prevent unauthorized cross-field or cross-customer reads and writes.

**INV-12 — Existing bookings:** Subscription expiry/suspension does not automatically erase already confirmed bookings or prevent lawful refund/dispute handling.

# 5. Customer discovery and identity acceptance tests

| ID | Priority | Scenario and expected result |
|---|---|---|
| CUS-001 | P0 | Anonymous user opens home, searches, views field price, details and available slots without login. |
| CUS-002 | P0 | Completing a booking requires valid verified phone OTP; browsing does not. |
| CUS-003 | P0 | OTP expires in 5 minutes; expired token rejected server-side. |
| CUS-004 | P0 | Five incorrect OTP attempts enforce server-side limit. |
| CUS-005 | P0 | Resend blocked for 60 seconds; max five SMS/phone/hour plus IP/device throttles. |
| CUS-006 | P0 | User's +964/+90 prefix does not automatically force Iraq/Türkiye market. |
| CUS-007 | P0 | Language change Arabic/Turkish/English does not change selected market. |
| CUS-008 | P0 | Search filters area, price, rating, date/time and available slots work independently and combined. |
| CUS-009 | P0 | If location permission denied, selected city/area drives discovery. |
| CUS-010 | P0 | No paid Featured/Premium listing boosts appear in MVP. |
| CUS-011 | P1 | No-review field shows “No reviews yet”, not an invented zero-star average. |
| CUS-012 | P0 | Field A card never combines inventory or price from same owner's field B. |
| CUS-013 | P0 | Published name/address/map changes remain old public values until admin approval. |
| CUS-014 | P0 | Unpublished, ineligible, expired-after-grace or suspended field cannot accept new booking. |
| CUS-015 | P0 | Deletion request follows market retention rules; financial/legal records retained only as required. |

# 6. Availability and booking engine tests

| ID | Priority | Scenario and expected result |
|---|---|---|
| BOOK-001 | P0 | Select 1, 2 or 3 contiguous 60-minute slots; valid request accepted if inventory free. |
| BOOK-002 | P0 | Four hours, 30-minute slot or noncontiguous range rejected. |
| BOOK-003 | P0 | Start <30min away rejected; exactly 30min boundary handled consistently. |
| BOOK-004 | P0 | Field-local 14th calendar day is included through its end; day 15 rejected. |
| BOOK-005 | P0 | A rolling 336-hour interpretation must not replace calendar-day rule. |
| BOOK-006 | P0 | Same field/time concurrent holds: exactly one wins, other gets conflict. |
| BOOK-007 | P0 | Same owner, different field, same hour: both may be booked independently. |
| BOOK-008 | P0 | Manual booking conflicts atomically with customer hold and confirmed booking. |
| BOOK-009 | P0 | Owner closure conflicts with booked/held slots and cannot overwrite them. |
| BOOK-010 | P0 | Owner can set general open hours, including 24h, and close only unbooked slots. |
| BOOK-011 | P0 | Hold lasts 15min if start >60min away. |
| BOOK-012 | P0 | Hold lasts 5min if start 30–60min away. |
| BOOK-013 | P0 | Receipt successfully scanned/registered before hold deadline protects slot pending review. |
| BOOK-014 | P0 | Late or unscanned receipt cannot retroactively extend an expired hold. |
| BOOK-015 | P0 | Initial hold expiry releases slot; subsequent customer can claim it. |
| BOOK-016 | P0 | One active initial hold/customer enforced across all fields. |
| BOOK-017 | P0 | Three expired initial holds within 24h do not block a new hold when no active booking remains. |
| BOOK-018 | P0 | A legacy `booking_hold_restriction_active` response explains the 3-expired-holds reason, not a connection issue. |
| BOOK-019 | P0 | Hold expiry events remain historical/analytics data and do not control booking eligibility. |
| BOOK-020 | P0 | Owner rejecting receipt creates protected 30min replacement window. |
| BOOK-021 | P0 | No replacement by deadline cancels/relinquishes slot atomically. |
| BOOK-022 | P0 | Underpayment opens 30min correction, maximum 2 additional receipt attempts. |
| BOOK-023 | P0 | Owner review escalation at earlier of upload+30min or match−60min. |
| BOOK-024 | P0 | Upload within 60min of match causes immediate escalation. |
| BOOK-025 | P0 | Unreviewed receipt at match end escalates, never auto-confirms/cancels. |
| BOOK-026 | P0 | Owner verifies actual funds before booking transitions to confirmed. |
| BOOK-027 | P0 | Retry of confirmation RPC cannot double-book, duplicate ledger or emit duplicate event. |
| BOOK-028 | P0 | Customer receives correct field details, phone, address and map after confirmation. |
| BOOK-029 | P0 | DST nonexistent local time rejected; repeated local time distinguished by UTC offset. |
| BOOK-030 | P0 | Timezone rules update does not shift persisted original UTC booking instant. |
| BOOK-031 | P0 | Race between expiry job and scanned receipt registration is deterministic and atomic. |
| BOOK-032 | P0 | Race between reschedule candidate hold and new booking prevents double allocation. |

# 7. Money, transfer receipts and payment tests

| ID | Priority | Scenario and expected result |
|---|---|---|
| PAY-001 | P0 | Customer can choose exactly 50% deposit or 100% upfront direct owner transfer. |
| PAY-002 | P0 | Odd minor-unit price deposit rounds up; remainder equals total minus deposit. |
| PAY-003 | P0 | All monetary values stored as integer minor units; floats never used for settlement. |
| PAY-004 | P0 | Iraq price and receipt use IQD; Türkiye price and receipt use TRY. |
| PAY-005 | P0 | Customer checkout displays correct individual field owner's beneficiary/destination. |
| PAY-006 | P0 | Missing/unverified destination blocks transfer checkout; no fabricated IBAN. |
| PAY-007 | P0 | Uploading proof yields pending verification, not paid/confirmed. |
| PAY-008 | P0 | Invalid MIME, oversized >10MB, malware-positive or unscanned proof rejected. |
| PAY-009 | P0 | Owner may approve/reject customer receipt; unrelated owner cannot. |
| PAY-010 | P0 | Super Admin subscription approval cannot be performed by field owner. |
| PAY-011 | P0 | Underpayment cannot silently become full payment. |
| PAY-012 | P0 | Overpayment applies outstanding balance; excess tracked for refund. |
| PAY-013 | P0 | Late transfer after expired hold does not resurrect original booking. |
| PAY-014 | P0 | Late-transfer case prompts owner response within 24h or admin escalation. |
| PAY-015 | P0 | Late-transfer resolution uses refund or new booking only with consent and fresh availability. |
| PAY-016 | P0 | Manual booking can record cash/direct transfer/unpaid, no promo. |
| PAY-017 | P0 | Manual cash refund tracks handover declaration and optional customer acknowledgment. |
| PAY-018 | P0 | Financial records are append-only; correction adds entries rather than rewriting past transfers. |
| PAY-019 | P0 | Replayed proof upload or webhook/event cannot duplicate verified amount. |
| PAY-020 | P0 | No booking payment is represented as a transfer to Saha. |

# 8. Cancellation, rescheduling and refund tests

| ID | Priority | Scenario and expected result |
|---|---|---|
| REF-001 | P0 | Customer cancellation ≥3h before start creates obligation for 100% actual verified customer money. |
| REF-002 | P0 | Customer cancellation <3h normally has no refund; admin exception requires reason/evidence/audit. |
| REF-003 | P0 | Boundary exactly 3h uses consistent server UTC comparison. |
| REF-004 | P0 | Owner cannot unilaterally cancel confirmed paid app booking. |
| REF-005 | P0 | Safety/unusable field admin cancellation requires evidence, reason and full refund. |
| REF-006 | P0 | Owner refund proof does not automatically mean customer received money. |
| REF-007 | P0 | 48h customer silence never auto-confirms refund or closes disputed proof. |
| REF-008 | P0 | Customer can confirm or dispute refund proof; admin can adjudicate with evidence. |
| REF-009 | P0 | Approved refund obligation due within 24h; overdue escalates and may restrict affected field's new bookings. |
| REF-010 | P0 | Total refund installments cannot exceed actual verified customer payment. |
| REF-011 | P0 | Refund-only chat unavailable for general messages. |
| REF-012 | P0 | Customer reschedule request requires ≥3h before original start. |
| REF-013 | P0 | Only one successful customer reschedule and one active request permitted. |
| REF-014 | P0 | Owner has 30min to decide; original slot remains protected while pending. |
| REF-015 | P0 | Candidate slot is protected from other bookings during request. |
| REF-016 | P0 | Higher-price change requires 15min difference transfer/proof and owner verification. |
| REF-017 | P0 | Failed difference payment or approval leaves original booking intact. |
| REF-018 | P0 | Preserve absolute original promo discount if candidate within original promo scope. |
| REF-019 | P0 | Reject candidate outside original promo scope; no silent discount re-pricing. |
| REF-020 | P0 | All refund/override/booking-change decisions include actor, reason and audit. |

# 9. Independent subscriptions and owner onboarding

| ID | Priority | Scenario and expected result |
|---|---|---|
| SUB-001 | P0 | One owner may manage two independently subscribed fields with separate terms. |
| SUB-002 | P0 | Iraq default is 30,000 IQD/month/field, Türkiye 1,250 TRY/month/field. |
| SUB-003 | P0 | Market default change applies prospectively, not retroactively to past obligations. |
| SUB-004 | P0 | Per-field override requires Super Admin reason/audit and correct field. |
| SUB-005 | P0 | First free calendar month starts on field's first publication, not owner account creation. |
| SUB-006 | P0 | Ownership transfer/republish never grants a second first-month trial. |
| SUB-007 | P0 | Month-end anchor Jan31→Feb28→Mar31 handled by original day-of-month anchor. |
| SUB-008 | P0 | Owner cannot renew before expiry. |
| SUB-009 | P0 | Reminders generated 3d and 1d before expiry for each field. |
| SUB-010 | P0 | Three-day grace preserves booking ability as policy defines; after grace new app/manual bookings blocked only on affected field. |
| SUB-011 | P0 | Existing confirmed booking/refund/dispute workflows remain accessible after expiry. |
| SUB-012 | P0 | Renewal ≤30 days late starts from previous expiry; late days deducted. |
| SUB-013 | P0 | Renewal >30 days late begins at new payment/approval date without backpay inactive days or new trial. |
| SUB-014 | P0 | Owner pays Saha receiving account and uploads proof; no auto-activation. |
| SUB-015 | P0 | Only Super Admin verifies actual Saha funds and approves/rejects subscription proof. |
| SUB-016 | P0 | Admin manual activation/day add/remove/clear requires reason and immutable audit. |
| SUB-017 | P0 | Field A suspension or expiry does not block valid field B. |
| SUB-018 | P0 | Owner self-registration/application keeps field pending until admin approves publication. |
| SUB-019 | P0 | Admin can create owner+field through application path; each field separately approved. |
| SUB-020 | P0 | Field subscription state is not stored as one owner-wide entitlement. |

# 10. Customer promotions and Saha reimbursements

| ID | Priority | Scenario and expected result |
|---|---|---|
| PROMO-001 | P0 | Only Super Admin creates/manages customer promo codes. |
| PROMO-002 | P0 | One promo per booking; no stacking. |
| PROMO-003 | P0 | Promo applies only to 100% upfront app bookings, not deposit/manual. |
| PROMO-004 | P0 | Switching full upfront to deposit removes promo and recalculates full price. |
| PROMO-005 | P0 | Percentage discounts round half-up to minor currency unit. |
| PROMO-006 | P0 | Discount never makes payable amount zero/negative. |
| PROMO-007 | P0 | Scope enforces market, city, field, mandatory expiry and minimum original amount. |
| PROMO-008 | P0 | One confirmed redemption per customer/code; unconfirmed booking does not consume. |
| PROMO-009 | P0 | Valid receipt registered before expiry locks eligibility pending later owner review. |
| PROMO-010 | P0 | Owner-funded promo requires explicit consent for each affected field. |
| PROMO-011 | P0 | Consent withdrawal prospective; protects already confirmed and timely uploaded receipt cases. |
| PROMO-012 | P0 | Funder/terms immutable after first confirmed use. |
| PROMO-013 | P0 | Eligible refund cancellation restores redemption only if code still active/valid/applicable. |
| PROMO-014 | P0 | Saha-funded reimbursement eligible 24h after match end if no cancellation/refund/dispute. |
| PROMO-015 | P0 | Cancelled booking without refund remains ineligible for reimbursement. |
| PROMO-016 | P0 | Settlement every 7 days anchored to each field's first settlement. |
| PROMO-017 | P0 | Only Super Admin transfers Saha→owner and marks paid after proof. |
| PROMO-018 | P0 | Fraud/dispute freezes only affected reimbursement portion, not unrelated entries. |
| PROMO-019 | P0 | Partial customer refund reduces reimbursement proportionally to verified customer payment refunded. |
| PROMO-020 | P0 | Already-paid overcompensation records immutable field debt; prior payout not rewritten. |
| PROMO-021 | P0 | Debt offsets only future Saha-funded reimbursements of same field, never customer money or unrelated field. |
| PROMO-022 | P0 | Admin debt waive/correct/reduce requires reason and prior/new immutable ledger values. |
| PROMO-023 | P0 | Formal fraud appeal once per decision within 14 calendar days; admin decision within 7 calendar days. |
| PROMO-024 | P0 | Appeal does not automatically lift field sanction; admin decision can adjust it. |

# 11. Roles, RLS, security and audit tests

| ID | Priority | Scenario and expected result |
|---|---|---|
| SEC-001 | P0 | Anonymous session reads only public published field data. |
| SEC-002 | P0 | Customer cannot read another customer's private booking, proof or refund chat. |
| SEC-003 | P0 | Owner A cannot read/write owner B's fields, bookings or private documents. |
| SEC-004 | P0 | Owner with fields A/B can operate only their authorized fields; field-specific actions require field ID. |
| SEC-005 | P0 | Customer cannot set booking `confirmed` or `paid` through direct Supabase mutation. |
| SEC-006 | P0 | Owner cannot set subscription `active`, issue admin override or approve Saha reimbursement. |
| SEC-007 | P0 | Super Admin uses email/password + mandatory TOTP MFA. |
| SEC-008 | P0 | Ten single-use recovery codes cannot be reused. |
| SEC-009 | P0 | Lost MFA cannot be bypassed with SMS/email alone; identity-verified recovery required. |
| SEC-010 | P0 | Admin session expires after 15min inactivity or 12h absolute. |
| SEC-011 | P0 | Owner session inactivity expiry 24h; customer renewable session up to 30d. |
| SEC-012 | P0 | Owner phone change verifies old and new; inaccessible old phone uses admin recovery. |
| SEC-013 | P0 | Phone change revokes other sessions as policy requires. |
| SEC-014 | P0 | Private receipts/evidence never accessible via public storage URL. |
| SEC-015 | P0 | Server enforces upload MIME, size, malware scan and authorized access. |
| SEC-016 | P0 | Field photos max 10, approved video max 1; video approval required. |
| SEC-017 | P0 | Financial/admin audit is append-only with actor, reason, before/after and timestamp. |
| SEC-018 | P0 | API rejects forged JWT, cross-tenant `venue_id`, stale role or replayed approval. |
| SEC-019 | P0 | Field ownership transfer requires outgoing/incoming consent, incoming verification, admin liability review and approval. |
| SEC-020 | P0 | Transfer revokes outgoing owner operational access immediately while preserving narrow lawful historical finance view. |
| SEC-021 | P0 | Suspended field cannot edit listing or accept new bookings; refund/dispute actions remain available. |
| SEC-022 | P0 | Secrets, OTP codes, private evidence and service-role keys never appear in client bundles or logs. |
| SEC-023 | P0 | SQL RLS tests run under real role identities, not only service-role bypass. |
| SEC-024 | P0 | Direct RPC and UI pathways enforce same policy and cannot bypass via altered payload. |

# 12. Notifications and reviews tests

| ID | Priority | Scenario and expected result |
|---|---|---|
| NOTIF-001 | P0 | Domain event and outbox entry committed atomically. |
| NOTIF-002 | P0 | Duplicate worker delivery creates one inbox item per recipient/event. |
| NOTIF-003 | P0 | Push/Web Push failure does not alter booking/payment state. |
| NOTIF-004 | P0 | Customer push denied still receives durable in-app inbox notification. |
| NOTIF-005 | P0 | Receipt upload notification says pending owner verification, not paid. |
| NOTIF-006 | P0 | Wrong field owner never receives another field's private proof notification. |
| NOTIF-007 | P0 | Critical admin alerts reach dashboard and attempt configured Web Push/email. |
| NOTIF-008 | P0 | Cancelled booking suppresses future match reminders. |
| NOTIF-009 | P0 | Owner transfer revokes old owner's future operational notifications. |
| NOTIF-010 | P0 | Arabic RTL, Turkish and English templates preserve currency and phone/IBAN direction. |
| NOTIF-011 | P0 | No SMS/WhatsApp marketing workflow ships. |
| REV-001 | P0 | Only completed actual booking customer can create review. |
| REV-002 | P0 | One review per booking enforced by DB uniqueness under concurrent submissions. |
| REV-003 | P0 | Rating is integer 1–5 and text only; no images. |
| REV-004 | P0 | Customer cannot edit review after submission. |
| REV-005 | P0 | Review attaches to booked individual field, not owner portfolio. |
| REV-006 | P0 | All eligible field reviews weighted equally in average. |
| REV-007 | P0 | Zero reviews display “No reviews yet”. |
| REV-008 | P0 | Moderation retains original immutable review and audited decision. |
| REV-009 | P0 | Held, cancelled, pending or unverifiable manual booking cannot fabricate review eligibility. |
| REV-010 | P1 | Replayed review invite does not create review or duplicate notifications. |

**OPEN product decisions** inherited from document 10: precise match reminder offsets, review length, verified manual booking review eligibility, hidden review rating denominator and public author identity. Tests for these must be finalized once founder resolves them; do not silently turn proposals into approved policy.

# 13. Localization, accessibility and responsive testing

| ID | Priority | Expected result |
|---|---|---|
| UX-001 | P0 | Full Arabic RTL navigation, booking, refund and admin flows render correctly. |
| UX-002 | P0 | Phone/IBAN/URLs remain correctly LTR within Arabic UI. |
| UX-003 | P0 | Turkish dotted/dotless I and other special letters render/search correctly. |
| UX-004 | P0 | IQD integer dinar and TRY integer kuruş formatting remains correct for locale. |
| UX-005 | P0 | Field-local timezone shown; DST offset distinguishes repeated local times. |
| UX-006 | P0 | Flutter app supports iOS/Android safe areas and keyboard overlay. |
| UX-007 | P0 | Owner/admin urgent actions work on narrow mobile browsers. |
| UX-008 | P0 | WCAG 2.2 AA contrast, focus visibility, screen reader semantics and keyboard access validated. |
| UX-009 | P0 | 200% browser zoom / large mobile text does not hide money or primary CTA. |
| UX-010 | P1 | Reduced motion setting respected; no unsafe flashing. |
| UX-011 | P0 | Loading/empty/error states do not invent availability, prices or paid status. |
| UX-012 | P0 | Checkout discloses beneficiary, total, deposit/full and any balance clearly. |
| UX-013 | P0 | A screen refresh never silently changes selected field or currency. |
| UX-014 | P1 | Light/dark mode parity if dark mode is included in launch. |
| UX-015 | P1 | Screenshot regression set covers AR/TR/EN and mobile/tablet/desktop. |

# 14. Concurrency and property-based tests

## 14.1 Mandatory race scenarios
Run each scenario with barriers that force competing operations to the same database boundary, not merely sequential API calls:
1. Two customers hold same field/time.
2. Customer hold versus owner manual booking.
3. Owner closes slot versus active booking confirmation.
4. Initial hold expiry versus receipt scan completion.
5. Receipt rejection versus owner approval racing.
6. Retry expiry versus customer replacement proof.
7. Underpayment correction deadline versus last valid upload.
8. Reschedule candidate versus unrelated booking.
9. Reschedule finalization versus original booking cancellation.
10. Subscription expiry/grace scheduler versus admin renewal approval.
11. Promo last allowed redemption versus two concurrent checkouts.
12. Promo consent withdrawal versus successfully registered receipt.
13. Refund installment versus concurrent admin correction.
14. Reimbursement payout versus refund-triggered proportional clawback.
15. Ownership transfer versus former owner approving receipt.
16. Notification worker replay versus outbox dispatch.

**Expected:** At most one valid state transition per logical operation; unique inventory, consistent immutable ledgers, correct error/retry response, no cross-field effects.

## 14.2 Property-based assertions
For random valid price `P` in positive minor units: `deposit = ceil(P/2)`, `balance = P - deposit`, `deposit + balance = P`, and neither amount negative.

For every booking: `end_utc > start_utc`, duration in `{60,120,180}` minutes, no overlapping claimed hourly inventory for same `venue_id`.

For any refund: `sum(verified_refund_installments) <= sum(actual_verified_customer_payments)`.

For any field: subscription entitlement derived only from that field's subscription events; never from another field's active state.

For every promo: final payable >0, one confirmed redemption/customer/code, discount within configured cap/scope.

For any review: one `booking_id` unique, rating in [1,5], completed booking and same field/customer.

# 15. Reliability, jobs, backups and failure injection

| ID | Priority | Fault injection and expected behavior |
|---|---|---|
| OPS-001 | P0 | Crash after business commit but before notification dispatch: outbox retries without duplicate state. |
| OPS-002 | P0 | Crash before transaction commit: no half-booked inventory or orphaned verified payment. |
| OPS-003 | P0 | Storage scanner unavailable: receipt remains unaccepted, no false protected hold. |
| OPS-004 | P0 | Push provider unavailable: inbox survives, deadlines unchanged. |
| OPS-005 | P0 | Subscription job executes twice: no duplicate expiry/renewal ledger. |
| OPS-006 | P0 | Clock drift/client time manipulation cannot extend hold. |
| OPS-007 | P0 | Payment verification response timeout + retry does not double-confirm. |
| OPS-008 | P0 | Admin payout response timeout + retry does not double-pay or double-mark paid. |
| OPS-009 | P0 | Stale owner session after ownership transfer cannot act on field. |
| OPS-010 | P0 | Database backup restoration rehearsal preserves audit, balances and booking inventory. |
| OPS-011 | P0 | Restore point and recovery procedure documented and tested without exposing customer secrets. |
| OPS-012 | P1 | Temporary network loss preserves form drafts and resumes with authoritative status. |
| OPS-013 | P0 | Delayed background job processes overdue states in deterministic order and audits transitions. |
| OPS-014 | P0 | Production secrets cannot be loaded in test environment; fake providers clearly labeled. |

# 16. Nonfunctional targets — PROPOSED, not founder-approved SLAs

These are candidate engineering budgets to measure on representative staging traffic; they do not imply guaranteed provider delivery.

| Metric | Proposed initial target | Verification |
|---|---|---|
| Public field list API | p95 <= 800ms under expected load | Load test with realistic pagination |
| Slot availability API | p95 <= 700ms under expected load | Concurrent calendar reads |
| Booking hold transaction | p95 <= 1,200ms excluding external provider | Contention/load test |
| Owner action API | p95 <= 1,000ms excluding scanning | Authenticated API test |
| Critical event inbox persistence | Within same business transaction/outbox | Transaction assertions |
| Background job lag | Monitor p95 and alert on growing backlog | Synthetic queued events |
| Mobile cold start | Benchmark on representative low/mid-range device | Device profiling |
| Accessibility | WCAG 2.2 AA web and equivalent Flutter checks | Automated + manual audit |
| Error monitoring | P0 state-transition exceptions always surfaced | Alert injection |
| Recovery | Defined RPO/RTO after infrastructure choice | Backup/restore rehearsal |

**OPEN:** Exact user-scale/concurrency targets, target devices, RPO/RTO and availability SLOs must be chosen from launch capacity and budget. Do not hardcode unapproved performance guarantees in customer-facing text.

# 17. CI/CD pipeline and release controls

## 17.1 Suggested pipeline
```text
PR opened
  -> format/lint/typecheck
  -> secret/dependency/static security scan
  -> Flutter unit/widget tests
  -> Next.js unit/component tests
  -> start isolated Supabase/Postgres
  -> apply migrations from empty DB
  -> database constraints + RLS tests
  -> backend unit/integration/property tests
  -> contract tests (Flutter/web/API/event schemas)
  -> build all products
  -> smoke E2E and visual checks
  -> PR review + merge gate

Nightly / pre-release
  -> full E2E across roles and markets
  -> forced concurrency/race suite
  -> accessibility/RTL/mobile device matrix
  -> performance/load/security checks
  -> backup/restore and scheduler retry rehearsal
  -> staging UAT signoff
```

## 17.2 Definition of Done (every feature)
- [ ] Requirement links to approved business source and acceptance IDs.
- [ ] UI, API, DB constraints and RLS enforce same rule.
- [ ] Positive, negative, boundary and concurrency tests pass.
- [ ] Currency, timezone, Arabic RTL, Turkish and English considered.
- [ ] Retry/idempotency and offline/timeout recovery tested.
- [ ] Private data redaction and audit events verified.
- [ ] User-facing errors are actionable and nonmisleading.
- [ ] Telemetry/alerts cover high-risk failure modes.
- [ ] Product owner has reviewed any OPEN business decision.
- [ ] No P0 failures, unresolved high-risk security defects or migration drift.

# 18. Release gates and signoff

**Gate A — Build readiness:** migrations reproducible, core modules compile, RLS denies unauthorized actions, secrets isolated.

**Gate B — Financial/inventory safety:** all P0 BOOK/PAY/REF/SUB/PROMO/SEC cases pass; concurrency and ledger reconciliation verified.

**Gate C — Customer/owner/admin E2E:** real three-role journeys pass in Iraq and Türkiye with synthetic money and scanned test receipts.

**Gate D — Accessibility/localization:** AR/TR/EN and field-local times, money formats, RTL and responsive critical workflows pass.

**Gate E — Operations/legal:** backup recovery, monitoring, escalation, incident runbook, security review and market-specific legal/tax/payment/retention reviews completed.

**Gate F — Founder UAT:** founder explicitly accepts release candidate; unresolved OPEN policies documented with launch-blocking classification. No unapproved proposal silently becomes product behavior.

**P0 blocker policy:** A P0 test failing, flaky without root-cause disposition, or absent for a core invariant blocks release. Security or financial defects cannot be waived merely by UI acceptance.

# 19. End-to-end founder acceptance journeys

### Journey A — Anonymous Iraq booking with deposit
1. Open Flutter anonymously, select Iraq/Baghdad and one field.
2. View IQD hourly price and available 1-hour slot.
3. Choose 50% deposit; verify OTP only at completion.
4. Create valid hold, view field owner's receiving account, transfer externally and upload scanned receipt.
5. Observe pending owner verification, never confirmed yet.
6. Owner verifies actual funds, booking confirms; customer sees details and remaining balance.
7. Booking completes; customer leaves immutable 1–5-star text review.

### Journey B — Türkiye full upfront + promo
1. Select Türkiye/Istanbul independently of UI language.
2. Choose 2-hour booking and full transfer in TRY minor-unit-safe calculation.
3. Apply eligible single promo with mandatory expiry and correct scope.
4. Upload receipt before expiry; owner approves after promo expiry, eligibility remains locked.
5. Booking confirms; one redemption recorded, no double-use.
6. If Saha-funded, reimbursement eligibility starts 24h after match end and follows field-specific 7-day settlement.

### Journey C — Rejected proof and expiry
1. Customer creates hold and uploads proof in time.
2. Owner rejects with reason; slot stays protected for 30min.
3. Customer uploads replacement in time; review resumes.
4. In separate branch, no replacement before deadline: slot released, no abuse strike from rejected retry expiry.

### Journey D — Reschedule with higher price
1. Confirmed customer requests new available slot ≥3h before original start.
2. Owner approves within 30min; original booking remains protected.
3. Customer transfers/uploads price difference within 15min.
4. Owner verifies difference; atomic reschedule succeeds.
5. Separate failure branch leaves original booking unchanged.

### Journey E — Refund dispute
1. Customer cancels ≥3h before start.
2. Refund obligation equals 100% actual verified customer payment.
3. Owner transfers refund directly and uploads proof within 24h.
4. Customer disputes proof; Super Admin reviews.
5. After 48h customer silence in alternative branch, refund is **not** auto-confirmed.

### Journey F — Multi-field owner subscription isolation
1. Owner manages `IQ-A` and `IQ-B`.
2. `IQ-A` enters grace then expires; `IQ-B` remains active.
3. New bookings on A blocked after grace; new bookings on B continue.
4. Owner pays Saha for A and uploads proof; only Super Admin approves A.
5. B subscription term remains unchanged.

### Journey G — Super Admin campaign and reimbursement
1. Admin creates scoped promo, owner explicitly consents to venue-funded variant per field.
2. In Saha-funded variant, booking completes and eligibility matures after 24h.
3. Admin reviews 7-day settlement, uploads payout proof and marks paid.
4. Partial refund creates proportional adjustment; already-paid overcompensation records same-field debt only.
5. Other fields' payouts and all customer refund funds remain untouched.

### Journey H — Field ownership transfer
1. Outgoing and incoming owners explicitly consent; incoming identity verified.
2. Super Admin reviews liabilities and approves transfer of one field.
3. Bookings, reviews, subscription and trial history remain intact.
4. Outgoing owner loses operational access immediately and receives no new private field alerts.
5. Other fields owned by either party are unaffected.

### Journey I — Safety suspension
1. Super Admin suspends one field with reason/evidence.
2. No new bookings or listing edits allowed on that field.
3. Existing confirmed bookings remain unless safety/unusable cancellation is explicitly decided with full refund.
4. Owner can continue refund/dispute resolution; other fields unaffected.

### Journey J — Security and cross-market isolation
1. Admin signs in with password+TOTP; sessions expire at required limits.
2. Customer and owner attempt direct cross-tenant Supabase reads/writes; all denied.
3. Test Arabic RTL, Turkish formatting, Iraq/Türkiye currency and field timezone behavior.
4. Confirm no public receipt URLs, no service-role secret leakage and complete audit trail.

# 20. Traceability and reporting template

Each test case must be represented in the test registry with:
- Test ID and feature/requirement source
- Approval classification (APPROVED/PROPOSED/OPEN)
- Owner/team and test layer
- Setup fixture and initial state
- Action/inputs (including market, field, locale and timezone)
- Expected DB rows, UI state, event, audit and money/inventory invariant
- Evidence: CI link, logs with secrets redacted, screenshot/video if relevant
- Result: pass/fail/blocked/flaky, date, build commit and issue reference

**Suggested report:**
```text
Release candidate:
Commit / migration version:
Market matrix: Iraq / Türkiye
Client matrix: iOS / Android / Owner Web / Admin Web
P0 total / passed / failed / blocked:
P1 total / passed / failed / blocked:
Concurrency suite:
RLS/security suite:
Financial reconciliation:
Accessibility + RTL:
Known OPEN decisions:
Legal/operational signoffs:
Founder UAT decision:
```

# 21. Outstanding decisions and external validation

The test plan must not silently finalize these:
1. Booking reminder offsets (proposal in file 10: 24h and 2h before start).
2. Review text length, verified manual booking review eligibility, hidden-review rating denominator and public author identity.
3. Performance SLOs, expected concurrent users, supported device baseline and backup RPO/RTO.
4. Country-specific legal, tax, invoice, privacy/retention and cross-border provider review.
5. Saha receiving bank/account details and provider support in Iraq/Türkiye; no invented accounts.
6. Exact risk/abuse moderation thresholds beyond founder-approved hold/OTP restrictions.
7. Any mismatch between legacy documents and revised independent-field model must be reconciled before final Codex package.

**Document approval:** Pending explicit founder approval. Once approved, use this as the QA gate specification, while preserving the OPEN flags above.

---

**End of file.**
