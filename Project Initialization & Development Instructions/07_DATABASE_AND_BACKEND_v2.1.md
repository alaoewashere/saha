# SAHA — 07_DATABASE_AND_BACKEND.md
## Supabase/PostgreSQL Data Model, Security, Booking Transactions and Backend Contracts

**Status:** REVISED DRAFT — founder-approved independent-field model; awaiting review of integrated update  
**Version:** 2.1 — independent football-field subscriptions; retains OPEN-DB-01 through OPEN-DB-18  
**Date:** 2026-11-17  
**Language:** English  
**Architecture:** Flutter customer apps; Next.js owner and Super Admin dashboards; Supabase Auth, PostgreSQL, Storage and backend functions.

**Approved dependencies:** `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`, `08_ROLES_PERMISSIONS_SECURITY.md`.

> **For Codex:** This document is a technical design proposal, not an instruction to fabricate unapproved policy. **APPROVED** denotes a prior founder decision; **PROPOSED** denotes engineering design; **EXTERNAL VALIDATION** denotes country-specific legal, provider or implementation verification still required. Build migrations, tests and APIs in stages. All OPEN-DB-01 through OPEN-DB-18 founder choices are resolved. No financial workflow should ship before external legal, payment-provider, security and operational verification. Use least privilege and database transactions for all business-critical mutations.

---


> **Terminology compatibility for this revision:** The original draft uses `pitch_id`, “pitch”, and `venue_id` in several booking, refund, media and audit examples. Under the new founder decision these refer to **the same standalone football-field listing**; they are **not two bookable tiers**. Implement one canonical field inventory key (`venue_id`) and translate any legacy `pitch_id` fields through a strict 1:1 compatibility layer. Do not create a child-pitch subscription bypass.

## 1. Architecture and responsibility boundaries

- **Flutter:** Public browsing, OTP verification, availability, booking, transfer receipt upload, cancellation/reschedule, refund cases, reviews, push notifications.
- **Next.js Owner Dashboard:** Venue application, pitches/media, opening hours, manual bookings, receipt verification, refund proof, subscription renewal, promo consent, reimbursement ledger and disputes.
- **Next.js Super Admin Dashboard:** Approvals, subscriptions, customer promo creation, reimbursements, fraud, appeals, ownership transfers, safety interventions, audit.
- **Supabase Auth:** Customer phone OTP; Venue Owner Google OAuth and passwordless email magic-link sign-in/self-registration (D35–D36); and Super Admin email/password. Owner registration creates an Auth identity only, never a role or venue membership. Opening an email link confirms the address; Google OAuth uses the provider's verified identity. Owner contact/phone verification for sensitive actions remains separate.
- **SUPERSEDED FOUNDER AUTH UPDATE (2026-11-20):** Super Admin authorization is email/password + one of three private reusable access codes. This update replaces the TOTP/recovery-code references in this backend specification for Super Admin dashboard authorization only. Access-code authorization is not AAL2. Customer and Venue Owner authentication are unchanged.
- **FOUNDER-APPROVED UPDATE (2026-11-25, D35):** Venue Owners use one-time email magic links for sign-in and self-registration. This supersedes D33 only on the owner sign-in method; an Auth identity alone still grants no owner role or venue membership. Customer authentication, owner phone verification for sensitive actions, and Super Admin authentication are unchanged.
- **FOUNDER-APPROVED UPDATE (2026-11-25, D36):** Google OAuth is an additional Venue Owner sign-in and self-registration method. Provider credentials and allowed callback URLs must be configured in Supabase; OAuth-created identities still receive no owner role or venue membership until the existing application review/linking rules are satisfied.
- **PostgreSQL:** Source of truth for permissions, inventory, booking state, financial ledgers, restrictions and audit.
- **Supabase Storage:** Private transfer/refund/subscription/appeal evidence; published pitch media under approved visibility rules.
- **Trusted backend:** Narrow SECURITY DEFINER RPCs and/or authenticated server/Edge Functions. Never trust client-supplied verified amounts, owner role, subscription status or calculated prices.
- **Scheduled workers:** Hold expiry, owner review escalations, subscription reminders/grace enforcement, booking completion, reimbursement maturation, weekly settlement preparation, overdue/refund/appeal notifications.

**APPROVED:** Iraq and Türkiye are distinct market configurations, with IQD and TRY respectively; customer phone country does not determine selected market. Store all event instants in UTC; display in venue-local time. Languages: Arabic, Turkish and English, with RTL support where appropriate.

### 1.1 Separation of money

1. Customer booking transfer: **customer → venue owner**, owner verifies actual receipt.
2. Customer refund: **venue owner → customer**, customer confirms or Super Admin adjudicates.
3. Field subscription transfer: **field owner → Saha**, **Super Admin alone** verifies.
4. Saha-funded promo reimbursement: **Saha → venue owner**, separately tracked and settled every seven days when eligible.

Do not introduce an automatic customer booking gateway, Saha booking commission, or customer service fee in MVP.

## 2. Data conventions

### Approved market and price configuration (OPEN-DB-01, 04, 05)

- Monthly subscription is **per individual football field/listing**, not per multi-field owner or facility. Initial market defaults: **Iraq 30,000 IQD** and **Türkiye 1,250 TRY**; first month free. The Super Admin can change market defaults prospectively and override a specific football field with an audited reason.
- Saha's own subscription receiving destinations must be configured and operationally verified **before launch**; never invent an IBAN or Iraqi receiving account.
- Keep market-specific configurable tax/invoice, consumer-rights, privacy, retention, deletion, localization and cross-border transfer policies. Require a documented Iraq and Türkiye legal review before launch. No blanket legal-compliance claim.
- All money fields use integer minor units: IQD 1 unit = 1 dinar; TRY 1 unit = 1 kuruş. Do not round through floats. A 50% deposit is `ceil(total_minor / 2)` and remaining payment is `total_minor - deposit_minor`. For percentage discounts use exact rational arithmetic and nearest minor unit with half-up ties. Reject fixed/percentage discounts leaving payable <= 0.



**PROPOSED conventions:**

- IDs: UUID primary keys (`gen_random_uuid()`); never use user-visible sequential IDs as authorization tokens.
- Instants: `timestamptz` UTC; date-only business fields paired with IANA timezone.
- Money: `bigint` in **currency minor units** plus ISO currency code; do not use floating point for money. **APPROVED:** IQD uses integer dinars (zero decimals); TRY uses integer kuruş (two decimals). The 50% deposit rounds **up** to the next minor unit and the balance is the exact remainder. Percentage discount rounds to nearest minor unit, half ties upward. Fixed discounts must leave payable amount strictly positive. Promo codes apply only to 100% upfront payment, never 50% deposit.
- Status: constrained `text` + CHECK or PostgreSQL enums, backed by transition functions; migrations must preserve history.
- Soft deletion/anonymization for records subject to retention; append-only evidence, money and audit histories.
- Every venue-scoped row carries `venue_id` where helpful for fast RLS, but cross-check foreign keys so `pitch_id` cannot refer to a different venue.
- Every mutation uses server-generated `created_at`, `updated_at` and actor/operation identifiers.
- Idempotency keys are scoped to authenticated actor and operation type; same key with different request payload is rejected.
- Prefer typed generated database models and explicit API contracts shared with Flutter/Next.js through versioned schemas.

### 2.1 Suggested namespaces

- `public`: Client-safe catalog views and strictly controlled tables/functions.
- `app_private`: Internal tables and privileged helper functions, without general client grants.
- `audit`: Append-only audit events and privileged access.
- `ops`: Job cursors, outbox, settlement run state and idempotency records.

**PROPOSED:** Final schema exposure must be verified against Supabase API configuration; a private schema name alone does not enforce privacy.

## 3. Market, users and memberships

| Table | Key columns | Purpose and constraints |
|---|---|---|
| `markets` | `id`, `country_code`, `currency`, `timezone_default`, `is_enabled` | Independent Iraq/Türkiye settings; one currency per market |
| `cities` | `id`, `market_id`, `name_localized`, `is_active` | Initial cities include Baghdad, Istanbul and Yalova |
| `areas` | `id`, `city_id`, `name_localized` | Neighborhood/area filters |
| `profiles` | `user_id` FK auth.users, `display_name`, `phone_e164`, `phone_verified_at`, `locale`, `deleted_at` | Private account metadata |
| `platform_roles` | `user_id`, `role`, `granted_at`, `revoked_at` | Only one active `super_admin` in MVP |
| `venue_memberships` | `id`, `venue_id`, `user_id`, `role`, `active_from`, `active_until` | One active field admin **per independent field listing**, owner may own multiple fields |
| `ownership_transfer_requests` | `id`, `venue_id`, `from_user_id`, `to_user_id`, `status`, `consents`, `admin_decision`, `executed_at` | Atomic transfer, both parties' consent, Super Admin approval |
| `account_deletion_requests` | `id`, `user_id`, `requested_at`, `status`, `processed_at` | Market-law compliant deletion/anonymization |
| `identity_recovery_cases` | `id`, `user_id`, `type`, `status`, `admin_id`, `evidence_refs` | Manual lost-phone recovery; no email-only owner bypass |

**APPROVED:** Public browsing without account; OTP required to complete booking. Owner phone destination changes require fresh OTP. Super Admin uses email/password + three private reusable access codes under the superseding 2026-11-20 founder decision. No staff roles in MVP.

**Constraints:** Unique active `(venue_id, role='venue_admin')`; unique active Super Admin account. Avoid relying solely on JWT role claims after membership transfer or revocation.

## 4. Independent football-field catalog — REVISED FOUNDER DECISION

**APPROVED (supersedes earlier multi-pitch venue model):** Each physical football field is **one standalone listing**, with its **own subscription**, publication/trial, price, schedule, availability, booking inventory, media, ratings, restrictions and financial records. A single owner account may manage many independent listings, but paying for one field **never** activates another. Do not implement a facility/venue containing multiple separately bookable pitches under a single subscription.

**Canonical MVP model:** Retain `venues` as the database name for an **individual field listing** to minimize cross-document migration risk; `venue_id` now always identifies one football field. Do **not** expose a second child `pitches` inventory hierarchy in the MVP. If historical integrations require `pitch_id`, enforce a strict 1:1 alias to the same field identity and reject additional child pitches. Prefer migrating to `field_id` in future only with an explicit compatibility plan. `owner_id`/membership can connect many listings to one account.

| Table | Key columns | Behavior |
|---|---|---|
| `venues` | `id`, `owner_account_id?`, `market_id`, `city_id`, `area_id`, `name`, `address`, `lat`, `lng`, `phone`, `status`, `published_at`, `timezone`, `hourly_price_minor`, `currency` | **One row = one physical football field = one independently subscribed listing** |
| `venue_applications` | `id`, `venue_id`, `submitted_by`, `status`, `reviewed_by`, `reviewed_at`, `reason` | Independent approval/publication per field |
| `venue_change_requests` | `id`, `venue_id`, `field_changes`, `status`, `requested_by`, `reviewed_by` | Name/address/map edits require admin approval per field |
| `field_media` | `id`, `venue_id`, `kind`, `storage_path`, `position`, `approval_status` | Up to 10 photos and 1 video **per independent field**; video requires approval |
| `field_features` | `venue_id`, `feature_key` | Searchable amenities per field |
| `venue_opening_rules` | `id`, `venue_id`, `weekday`, `local_start`, `local_end`, `effective_dates` | Independent field opening hours; 24-hour operation possible |
| `field_blocks` | `id`, `venue_id`, `start_at`, `end_at`, `reason`, `created_by` | Closures cannot displace existing bookings |
| `field_reviews` | `id`, `booking_id` UNIQUE, `customer_id`, `venue_id`, `rating`, `text`, `created_at` | One immutable completed-booking review for the actual field |

**Migration note:** Previous draft tables `pitches`, `pitch_media`, `pitch_features`, `pitch_blocks`, `pitch_reviews` are superseded as independent child-resource models. Existing implementations should migrate safely: retain booking IDs and immutable financial history, map each existing physical pitch to its **own** field listing and subscription, and never silently combine/split subscriptions or charge owners without a reviewed migration plan. No destructive migration without a data audit and founder approval.

**APPROVED (OPEN-DB-16, adapted to independent listings):** Each review belongs to the actual **individual football field** played. Each review contributes equally to that field's rating. One text review and 1–5 stars per completed booking; no editing. Show “No reviews” rather than 0 stars if none. There is no facility-level aggregation across separately subscribed fields.

**PROPOSED:** Immutable moderation events, PostGIS proximity search if supported, and smart ranking based on distance, field rating and availability. Exact ranking weights remain a design decision. Photos may publish after mandatory validation/scanning without admin preapproval; videos require Super Admin approval.

## 5. Availability and canonical time claims

### Approved calendar horizon and timezone rules (OPEN-DB-18)

- Determine the pitch's **local calendar date** from the authoritative server instant and the pitch IANA timezone. The latest eligible start is the end of the **14th local calendar day** after the current local date (inclusive), not a rolling 336-hour limit. Example: on Dec 1 local time, slots on Dec 15 may be offered through the last valid local slot that day; Dec 16 is outside the horizon. The earliest start is at least 30 actual minutes from server now.
- Default venue IANA timezones: `Europe/Istanbul` (Türkiye) and `Asia/Baghdad` (Iraq). Store immutable start/end UTC instants, the venue timezone identifier, local display date/time and UTC offset snapshots for audit. Never use a hard-coded +03:00 conversion.
- Reject nonexistent local wall-clock times. If a wall-clock hour repeats, expose both distinct UTC slots with explicit UTC offsets or first/second occurrence labels; booking selection must submit the **specific UTC instant**, never ambiguous local text.
- Confirmed bookings retain their original UTC start/end instants even if timezone database rules change later. Show changed local rendering transparently without silently moving the booking. A one-hour slot is exactly 60 elapsed minutes; contiguous 1–3 hour bookings remain actual elapsed hours. Database overlap constraints operate on UTC intervals.
- Store the tzdb version if available for debugging and test month-end, leap year, repeated/nonexistent time, exact 30-minute lead and end-of-horizon boundaries.



**APPROVED:** 60-minute aligned starts; contiguous bookings of 1, 2 or 3 hours; up to 14 days ahead; at least 30 minutes before match; no buffer. Owner hours and specific blocks apply. App and manual bookings must never overlap. A customer may have one active booking; expired holds do not trigger an account-level booking restriction (D37). Keep expiry events for history and analytics.

### 5.1 Proposed inventory model

`pitch_time_claims`:

- `id`, `pitch_id`, `venue_id`, `start_at`, `end_at`, `claim_range`, `claim_type` (`hold`, `booking`, `manual`, `reschedule_candidate`), `claim_owner_id`, `status` (`active`, `released`), `expires_at`, `created_at`, `released_at`.
- `claim_range` generated from `[start_at,end_at)`; adjacent intervals are allowed.
- A **database exclusion constraint** rejects overlapping active claims for the same pitch, using GiST / `btree_gist`.
- `pitch_blocks` also need to prevent claims in blocked intervals. Either put blocks into the same canonical claim table or enforce a transactionally locked cross-table check. **Do not** enforce cross-table conflict with an ordinary non-locking SELECT.

Illustrative DDL fragment (**not full production migration**):

```sql
CREATE EXTENSION IF NOT EXISTS btree_gist;

CREATE TABLE pitch_time_claims (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  pitch_id uuid NOT NULL REFERENCES pitches(id),
  start_at timestamptz NOT NULL,
  end_at timestamptz NOT NULL,
  status text NOT NULL CHECK (status IN ('active','released')),
  claim_type text NOT NULL CHECK (
    claim_type IN ('hold','booking','manual','reschedule_candidate','block')
  ),
  owner_record_id uuid NOT NULL,
  claim_range tstzrange GENERATED ALWAYS AS
    (tstzrange(start_at, end_at, '[)')) STORED,
  CHECK (end_at > start_at),
  EXCLUDE USING gist (pitch_id WITH =, claim_range WITH &&)
    WHERE (status = 'active')
);
```

**Important:** This sample is schematic. `owner_record_id` needs referential validation by claim type, and the production schema must resolve foreign-key modeling, retention, block representation, partitioning, permission grants and index maintenance. A live claim past its deadline remains physically `active` until a transaction releases it; `create_hold` must transactionally expire stale claims before acquiring the interval. A read-only availability query can *display* expired claims as inactive but cannot alone guarantee insertion success.

### 5.2 Atomic hold transaction

`create_hold(customer_id, pitch_id, start_at, duration_hours, payment_choice, promo?, destination_id, idempotency_key)`:

1. Verify caller identity and OTP; confirm pitch belongs to approved/published venue.
2. Evaluate venue subscription/grace, pitch restrictions, hours, blocks, horizon and lead time with server clock.
3. Lock relevant pitch/inventory row (or equivalent serializable transaction); release expired claims and validate no active overlap.
4. Enforce one active customer booking; expired holds do not create a booking restriction (D37).
5. Calculate server-side price, deposit/full choice and promo eligibility; snapshot receiving destination.
6. Create booking hold, time claim, payment intent metadata and idempotency record **atomically**.
7. Commit; enqueue notification using outbox.

**Hold deadlines:** If match start is **more than 60 minutes** away: 15 minutes; if **30–60 minutes** away: 5 minutes. At exactly 60 minutes, use 5 minutes. Successful receipt must be fully uploaded **and registered** before deadline.

**APPROVED (OPEN-DB-12; D37):** A 30-minute rejected-receipt retry timeout is recorded separately. Expired holds do not create account-level booking cooldowns. Suspected fraudulent receipts require Super Admin evidence review before fraud-based account restrictions.

## 6. Booking, holds and reschedule schema

### Approved hold, receipt and reschedule edge cases (OPEN-DB-02, 06, 12)

- Initial hold deadline is 15 minutes for every eligible start at least 30 minutes away (D38). Upload completion means the evidence passed scanning and was durably registered before deadline, not merely that upload started.
- Owner rejection opens a separate 30-minute replacement window; preserve claim. If it expires, release claim and log `receipt_retry_expired`. No hold expiry creates an account-level cooldown (D37). Fraud restrictions require Super Admin review of evidence and reason.
- For a verified underpayment, open a 30-minute correction window with **two** additional upload attempts maximum. Do not confirm until verified paid amount meets required upfront. Keep claim while window valid; escalate unresolved owner verification if match ends; never silently confirm/cancel on match end.
- A customer may successfully reschedule once, at least three hours before start, subject to owner approval and a 30-minute candidate hold. If the new booking costs more, permit 15 minutes for the difference receipt; only atomically swap old/new claims after funds are verified. Failure preserves original booking and its slot. Preserve original absolute promo discount; reject change when candidate falls outside original promo scope.



| Table | Key columns | Purpose |
|---|---|---|
| `booking_holds` | `id`, `customer_id`, `pitch_id`, `start_at`, `end_at`, `expires_at`, `status`, `time_claim_id`, `price_snapshot_id`, `destination_snapshot_id` | Initial/review/retry hold lifecycle |
| `bookings` | `id`, `customer_id`, `venue_id`, `pitch_id`, `start_at`, `end_at`, `status`, `origin`, `confirmed_at`, `completed_at`, `successful_reschedules` | Confirmed app/manual booking record |
| `booking_price_snapshots` | `id`, `original_total_minor`, `discount_minor`, `payable_total_minor`, `required_upfront_minor`, `currency`, `duration_hours`, `payment_choice`, `promo_snapshot_id` | Immutable commercial terms |
| `reschedule_requests` | `id`, `booking_id`, `requested_by`, `new_start_at`, `new_end_at`, `candidate_claim_id`, `expires_at`, `status`, `owner_decision_at` | Original booking remains reserved until approved |
| `booking_events` | `id`, `booking_id`, `event_type`, `actor_id`, `payload`, `created_at` | Immutable transition timeline |
| `manual_booking_contacts` | `booking_id`, `contact_name`, `contact_phone` | Minimal private manual booking contact data |
| `hold_restrictions` | `id`, `customer_id`, `reason`, `starts_at`, `ends_at`, `overridden_by`, `override_reason` | Abuse prevention |

**APPROVED:** Receipt upload extends protection while owner reviews; rejection gives **30 minutes** to submit a replacement, otherwise release. Owner review escalation at earlier of 30 minutes after receipt upload or 60 minutes before match, immediate if receipt arrives within 60 minutes. Never auto-confirm. A booking is confirmed only when the owner verifies actual required funds.

**PROPOSED:** Keep hold and booking lifecycle separate. Use a `booking_id` created at hold time or on confirmation consistently; prefer a stable customer-facing reference linked to an immutable hold history. State transitions must be compare-and-set under row lock.

**APPROVED (OPEN-DB-02, 06):** Underpayment correction gets 30 minutes and at most two additional receipt-upload attempts; keep the slot protected. If owner review remains pending after the match ends, escalate to Super Admin without automatic confirmation/cancellation. For a reschedule price increase, allow 15 minutes to transfer and upload proof, and finalize only after funds are verified. On failure release the candidate and preserve the original booking. Preserve the original **absolute** promo discount on a valid reschedule; if the new slot is outside the promo scope, reject the reschedule and keep the original booking.

## 7. Payment destinations and booking transfers

### Approved payment channels and manual booking records (OPEN-DB-03, 11)

- Türkiye owner destinations use IBAN. Iraq owner destinations may use ZainCash, Qi Card or Iraqi bank transfer, with admin-configurable additional types after verification of real provider support. Fresh OTP required on add/edit, method-specific validation and immutable booking destination snapshots. Customers transfer directly to owners; Saha does not receive customer booking payments.
- Manual/phone booking payment state is one of `cash`, `direct_transfer`, `unpaid`; retain evidence/amount and payer information only as needed. Manual cash refund requires an immutable refund transaction and owner handover declaration; customer acknowledgement is optional, not a prerequisite for logging the refund. **No promo codes on manual bookings in MVP.** Manual booking inventory uses the same exclusion constraint as app bookings.



| Table | Key columns | Purpose |
|---|---|---|
| `venue_payment_destinations` | `id`, `venue_id`, `market_id`, `method`, `beneficiary_name`, `encrypted_account_data`, `is_active`, `verified_otp_at` | Owner receiving options; fresh OTP for changes |
| `booking_destination_snapshots` | `id`, `booking_hold_id`, `destination_id`, `method`, `beneficiary`, `account_display_snapshot`, `encrypted_details`, `created_at` | Immutable transfer instructions for this booking |
| `booking_transfer_receipts` | `id`, `hold_id`, `attempt_no`, `storage_path`, `uploaded_by`, `registered_at`, `review_status`, `rejection_reason` | Append-only receipt versions |
| `booking_transfer_ledger` | `id`, `booking_or_case_id`, `source_receipt_id`, `verified_amount_minor`, `currency`, `verified_by`, `verified_at`, `external_reference_hash` | Actual owner-verified received funds |
| `late_transfer_cases` | `id`, `expired_hold_id`, `customer_id`, `claimed_amount_minor`, `verified_amount_minor`, `status`, `owner_response_due_at`, `admin_decision` | Money sent after slot released |
| `transfer_disputes` | `id`, `booking_id?`, `late_transfer_case_id?`, `customer_id`, `status`, `evidence_refs`, `admin_decision` | Customer contests nonreceipt |

**APPROVED:** Türkiye uses IBAN; Iraq uses configured bank/wallet methods. Owner may add/edit payment destinations after fresh OTP without Super Admin preapproval. Existing booking snapshots must not change. Underpayment requires difference before confirmation. Overpayment applies toward outstanding total and excess above total is refunded. Late transfer after expiry creates a financial case; **does not revive hold**; owner responds within 24 hours or escalates. New booking using received funds requires customer consent and new availability check.

**TEMPORARY FOUNDER DIRECTION (D39, 2026-12-01):** Because secure owner SMS/OTP is currently unavailable, a Super Admin may use a separately audited, field-scoped manual payment check as the publication prerequisite. The immutable verification record marks `owner_phone_verification_bypassed`; it retains a null owner OTP timestamp and never changes Auth/profile phone-verification state. The RPC requires an explicit confirmation, current detail-version match, active owner assignment with a confirmed email or phone, approved owner application, and a non-sensitive method/reason. Publication requires this record for every destination whose owner phone is unverified, independent of the owner payment-edit OTP setting. Development read-back on 2026-12-01 showed that separate setting is false and D39 does not alter it. Existing publication, media-scan, subscription/trial and listing checks and customer booking OTP remain unchanged; Cloud Phone Auth remains disabled.

**PROPOSED:** Encrypt full receiving details at rest where appropriate, expose only necessary masked fields outside an authorized booking flow, and retain original immutable evidence. Store verified transfer reference hashes to flag possible reuse, with manual review for legitimate shared references.

**APPROVED (OPEN-DB-03):** Iraq destination method choices: ZainCash, Qi Card and Iraqi bank transfer; Super Admin can add further methods. Fresh owner OTP and provider-specific account/recipient validation are mandatory on create/change; no Super Admin preapproval of each change. **EXTERNAL VALIDATION:** Verify real provider capabilities, settlement rules, destination field formats and operating permissions before enabling each method.

## 8. Refunds, disputes and refund-only chat

| Table | Key columns | Purpose |
|---|---|---|
| `refund_cases` | `id`, `booking_id?`, `late_transfer_case_id?`, `customer_id`, `venue_id`, `approved_amount_minor`, `currency`, `reason`, `status`, `due_at`, `approved_by` | Authorized refund obligation |
| `refund_installments` | `id`, `refund_case_id`, `amount_minor`, `storage_path`, `owner_marked_paid_at`, `customer_confirmed_at`, `status` | Partial refund proof/confirmation |
| `refund_disputes` | `id`, `refund_case_id`, `opened_by`, `reason`, `status`, `resolved_by`, `resolution_reason` | Contested refunds |
| `refund_chat_messages` | `id`, `refund_case_id`, `sender_id`, `body`, `attachment_id?`, `created_at` | Refund-context-only messaging |
| `case_evidence` | `id`, `case_type`, `case_id`, `storage_path`, `uploaded_by`, `created_at`, `content_hash` | Append-only proof |

**APPROVED:** Customer cancellation **>=3 hours** before match qualifies for 100% refund of **verified money actually paid**. Later cancellation normally has no refund unless approved exception. Owner cannot unilaterally cancel confirmed paid booking; Super Admin may adjudicate emergency/unusable pitch and refunds. Approved refund must be executed within 24 hours. Customer silence for 48 hours is **not** confirmation. Overdue refund may block new bookings on **affected pitch only**; refunds/disputes remain accessible while suspended.

**PROPOSED financial checks:**

- `refund_approved_amount <= verified_customer_paid - already_verified_refunded` (subject to adjustments in append-only ledger).
- Installment amounts positive and total cannot exceed remaining approved obligation.
- Owner-uploaded proof sets `owner_marked_paid`, not `customer_confirmed`.
- Customer explicitly confirms or disputes; Super Admin can adjudicate with evidence.
- Refund-only chat is visible solely to customer, authorized venue owner and Super Admin.

**APPROVED (OPEN-DB-10, 14):** Refund proof contested by customer requires Super Admin evidence review and must never auto-close. Exceptional refund decisions require evidence and documented Super Admin reason. Total actual refunded must never exceed verified customer payments. A partial refund reduces Saha-funded promo reimbursement in proportion to `verified_customer_payment_refunded / total_verified_customer_payment` (calculate with deterministic minor-unit rounding and ledger reconciliation); already-paid overcompensation becomes venue debt offset only against future Saha reimbursements. A cancelled booking with no customer refund does not qualify for Saha-funded reimbursement. **EXTERNAL VALIDATION:** Country-specific consumer/refund rules and evidence retention remain prelaunch legal checks.

### Field-level entitlement invariant — APPROVED

- `venues.id` is the **independent field ID** throughout this document; every subscription, renewal proof, override, grace restriction and reminder is scoped to exactly that `venue_id`.
- The unique constraint on `venue_subscriptions(venue_id)` enforces one subscription **per field**. It must **not** be unique on `owner_id`, nor on a grouping/facility identifier.
- Owner with three listed fields has three independent trials, subscription terms and payment requests. Subscription of field A never enables booking on field B.
- Booking creation (customer and manual) checks the **specific booked field's** active/trial/grace entitlement, publication state and restrictions atomically.
- Field A may be expired/restricted while field B remains active. Do not block unrelated fields merely because one field has overdue subscription.
- Market defaults remain **30,000 IQD/month per Iraqi field** and **1,250 TRY/month per Turkish field**; first calendar month free **for each field on first publication**.
- Refund, promo consent, Saha-funded reimbursement, settlements and fraud debt are attributed to the **specific field**. An owner may see an account-wide summary, but the ledger must retain field-level attribution; do not cross-apply credits/debts between fields without separately approved policy.

## 9. Subscription data model

### Approved subscription price and calendar arithmetic (OPEN-DB-01, 08)

- One subscription per independently listed football field, first calendar month trial from that field’s publication, with initial market defaults IQD 30,000/month or TRY 1,250/month. Super Admin may set future market price policies and individual-field overrides with reasons. Venue owner renews only after term expiry; only Super Admin confirms Saha received funds and activates renewal.
- Store the **original calendar day-of-month anchor** (e.g. 31). For consecutive monthly terms, use that anchor and clamp to the last valid day of short months, then restore the anchor in longer months (Jan 31 → Feb 28/29 → Mar 31). Do not permanently change the anchor to 28.
- Grace lasts 3 days after expiry; reminders 3 and 1 day before expiry. Renewal **up to and including 30 days late** starts from prior expiry, so delayed days are included/deducted and are not granted free. If **more than 30 days late**, new paid term starts at new payment verification/approval instant, without charging inactive historical months and without a second free trial. Super Admin day adjustment/override requires reason and audit. Store approval instant, period boundaries and anchor separately.



| Table | Key columns | Purpose |
|---|---|---|
| `subscription_price_policies` | `id`, `market_id`, `monthly_price_minor`, `currency`, `effective_from`, `effective_to` | Market default; amounts APPROVED |
| `venue_subscription_overrides` | `id`, `venue_id`, `monthly_price_minor`, `effective_from`, `created_by`, `reason` | Field-specific override |
| `venue_subscriptions` | `id`, `venue_id` UNIQUE, `trial_started_at`, `term_start_at`, `term_end_at`, `grace_ends_at`, `state_version` | One per independently listed field |
| `subscription_payment_requests` | `id`, `venue_id`, `charge_snapshot_minor`, `currency`, `saha_destination_snapshot`, `status` | Owner renewal request |
| `subscription_payment_proofs` | `id`, `request_id`, `storage_path`, `submitted_by`, `submitted_at`, `review_status` | Immutable proof attempts |
| `subscription_verifications` | `id`, `request_id`, `verified_by`, `verified_at`, `verified_amount_minor`, `external_reference_hash`, `decision`, `reason` | Super Admin-only approval |
| `subscription_adjustments` | `id`, `venue_id`, `old_end_at`, `new_end_at`, `delta_days`, `reason`, `admin_id` | Manual entitlement adjustment |
| `subscription_reminder_events` | `id`, `venue_id`, `term_end_at`, `kind`, `queued_at` | Idempotent 3-day/1-day reminders |

**APPROVED:** First month free from approval/publication; reminders 3 and 1 days before expiry; 3-day grace; after grace block new app/manual bookings but preserve confirmed obligations. Renewal anchors to **previous expiry**, so late days are deducted. Only Super Admin verifies Saha receipt and may override days with reason and audit. Subscription promo discounts are not MVP.

**APPROVED:** Market prices, calendar-month anchor and late-renewal rules are specified above. Saha receiving accounts require operational configuration before launch; tax/invoicing require per-market legal review. Never auto-activate on receipt upload.

## 10. Promo codes, consent and redemption

### Approved promotion lifecycle (OPEN-DB-05, 07, 17)

- Customer promos are available **only** for full upfront (100%) bookings, never 50% deposits or manual bookings. One code per booking and one redemption per customer/code, with nonzero payable amount, explicit validity window and market/city/venue/pitch scope.
- If a valid promo was selected and the customer **successfully uploaded a valid payment receipt before promo expiry**, preserve eligibility while owner reviews after expiry. Consume redemption only on confirmed booking. A failed/expired/unconfirmed booking does not consume the code.
- Venue-funded campaign requires explicit owner consent to a versioned funding/terms snapshot. Withdrawal applies prospectively; bookings whose receipts were successfully registered before withdrawal remain eligible, but failed bookings never consume codes. Consent lasts until campaign end or withdrawal.
- After first confirmed redemption, funder and commercial campaign terms are immutable; disable future use prospectively rather than editing historic financial obligations. Protect one-use constraints with database uniqueness and serializable/row-locked transactions.



| Table | Key columns | Purpose |
|---|---|---|
| `promo_codes` | `id`, `code_normalized`, `funding_party`, `discount_kind`, `discount_value`, `max_discount_minor?`, `min_original_minor?`, `expires_at`, `status`, `first_confirmed_use_at` | Super Admin-owned financial terms |
| `promo_scopes` | `id`, `promo_id`, `scope_kind`, `market_id?`, `city_id?`, `venue_id?`, `pitch_id?` | Global/country/city/venue/pitch applicability |
| `venue_promo_consents` | `id`, `promo_id`, `venue_id`, `owner_id`, `terms_snapshot`, `consented_at`, `status` | Required explicit venue-funded consent |
| `booking_promo_snapshots` | `id`, `booking_price_snapshot_id`, `promo_id`, `funding_party`, `discount_minor`, `scope_snapshot` | Confirmed financial terms |
| `promo_redemptions` | `id`, `promo_id`, `customer_id`, `booking_id`, `consumed_at`, `restored_at`, `restoration_reason` | Once per customer/code, with auditable restoration |

**APPROVED:** Only Super Admin creates promo codes; percentage/fixed, optional cap/minimum original total, mandatory expiry, scoped global→pitch; one per booking; one use per customer per code; only **100% upfront payment**; payable total must remain positive. Code consumed only when booking confirmed. On refund-eligible cancellation restore use **if code remains active, unexpired and applicable**. After first confirmed use, funding party and discount terms cannot change. Venue-funded code requires explicit owner consent.

**PROPOSED:** A database transaction must atomically confirm booking + consume redemption. A partial unique index for active redemptions and a ledger of restoration events prevents simultaneous duplicate use. Never delete a consumed redemption to “restore” it without history.

**APPROVED:** Pending receipt review, consent withdrawal, reschedule promo treatment and currency rounding follow the explicit OPEN-DB-05/06/07/17 rules above.

## 11. Saha-funded reimbursement and fraud ledgers

### Approved Saha-funded reimbursement and fraud accounting (OPEN-DB-09, 10, 17)

- Only Super Admin authorizes and records actual Saha→venue reimbursement transfers. Settlement is every **seven days per venue**, anchored to that venue's first settlement. Payment proof is mandatory before status `paid`; distinct `prepared`, `authorized`, `sent`, `paid_verified` states avoid conflating intent and proof.
- A reimbursement matures 24 hours after match end only when the booking is eligible and has no blocking refund/cancellation/dispute. Freeze **only affected** reimbursement items, not an entire unrelated settlement. When a reimbursement dispute closes, Super Admin explicitly decides `pay` or `cancel` and records a reason; closure alone does not auto-pay.
- On partial customer refund, proportionally reduce promo reimbursement using verified refunded/verified paid ratio and exact integer arithmetic. A cancelled booking with no refund is **not** eligible for Saha-funded reimbursement. Exceptional refunds need evidence and Super Admin reason; never refund more than customer verified payments.
- If excess reimbursement was already paid (later refund or proven fraud), preserve original immutable payout, append a venue debt entry and offset it **only** against future Saha reimbursement payables, never customer payments or subscription funds. Every payout, reversal, offset and settlement inclusion must use database-level unique idempotency keys and atomic transactions; UI button disabling alone is insufficient.



| Table | Key columns | Purpose |
|---|---|---|
| `reimbursement_entries` | `id`, `booking_id` UNIQUE, `venue_id`, `discount_minor`, `currency`, `eligible_at`, `state`, `frozen_minor`, `paid_minor` | One Saha-funded entitlement per booking |
| `reimbursement_disputes` | `id`, `entry_id`, `opened_by`, `disputed_minor`, `status`, `admin_resolution` | Venue challenge or customer-linked dispute |
| `reimbursement_freezes` | `id`, `entry_id`, `amount_minor`, `reason`, `created_by`, `released_at` | Freeze only affected amount |
| `settlement_batches` | `id`, `venue_id`, `currency`, `period_start`, `period_end`, `status`, `gross_minor`, `offset_minor`, `net_minor` | Every-seven-day settlement |
| `settlement_items` | `id`, `batch_id`, `entry_id`, `amount_minor` | Unique active inclusion; no double payout |
| `reimbursement_payouts` | `id`, `batch_id`, `amount_minor`, `external_reference`, `proof_path`, `sent_at`, `reconciled_at` | Saha→venue payout tracking |
| `fraud_cases` | `id`, `venue_id`, `status`, `evidence_refs`, `decision`, `decided_by`, `decided_at` | Investigation and sanctions |
| `fraud_debts` | `id`, `venue_id`, `source_case_id`, `original_minor`, `remaining_minor`, `currency` | Recover already-paid fraudulent reimbursement |
| `fraud_debt_events` | `id`, `debt_id`, `kind`, `amount_minor`, `reason`, `actor_id` | Append-only offset/repayment/waiver history |
| `fraud_appeals` | `id`, `fraud_case_id`, `venue_id`, `submitted_at`, `decision_due_at`, `status`, `decision` | One formal appeal per fraud decision |

**APPROVED:** Saha-funded reimbursement becomes eligible **24h after match end**, if no cancellation/refund/blocking dispute; weekly settlement **every 7 days**. Freeze only disputed/suspicious portions; unrelated sums continue. If eligible cancellation occurs before payout, cancel reimbursement; after payout, create venue debt/recovery. Debt offsets only against **future Saha reimbursements**, never customer booking/refund money. Fraud appeal once within 14 calendar days; Super Admin decision within 7 calendar days; appeal does not automatically lift sanctions.

**PROPOSED:** Split entitlement, freeze, payout and debt into append-only ledgers with derived balances. For weekly settlement, lock candidate entries and debts in one transaction, reserve eligible unfrozen amounts, then execute actual bank transfer through separately authorized finance process. `sent` is not `reconciled`.

**APPROVED:** Settlement anchor, Super Admin verification, proportional refunds, consent and appeal notification trigger follow OPEN-DB-09/10/15/17. **EXTERNAL VALIDATION:** actual payout rails and country-specific legal/tax treatment before launch.

## 12. Restrictions and audit

### Approved appeals, ownership transfer and financial controls (OPEN-DB-12, 15, 17)

- Fraud-related restrictions require evidence and Super Admin decision; rejected-receipt timeout alone is not proof of fraud. A formal appeal may be filed once within **14 local calendar days** after the fraud decision is recorded **and** in-app notice is made available; Super Admin must decide within **7 calendar days**, with UTC event and market-local deadline snapshots. No automatic appeal approval or automatic sanction stay.
- Venue transfer requires both parties' consent, incoming owner verification, documented allocation of historical liabilities between parties and Super Admin approval **before execution**. Revoke former owner's operational venue access atomically. Former owner may retain tightly scoped **read-only historical financial records of their own tenure** with sensitive customer information redacted; never grant continued access to customer records, bookings management or new owner finances.
- Enforce unique operation scope + idempotency key + payload hash, immutable ledger/audit rows, `SELECT ... FOR UPDATE`/appropriate transaction isolation, unique settlement item and payout references. Fraud reimbursement debt is an append-only liability and future reimbursement offset, not deletion/edit of historic payout.



| Table | Key columns | Purpose |
|---|---|---|
| `resource_restrictions` | `id`, `scope_kind`, `venue_id?`, `pitch_id?`, `customer_id?`, `reason_kind`, `starts_at`, `ends_at?`, `created_by`, `lifted_by`, `lift_reason` | Distinct safety/fraud/refund/subscription restrictions |
| `audit_events` | `id`, `actor_id`, `actor_role`, `event_type`, `resource_type`, `resource_id`, `venue_id?`, `before`, `after`, `reason`, `evidence_refs`, `occurred_at`, `operation_id` | Immutable privileged action log |
| `idempotency_operations` | `id`, `actor_id`, `operation_type`, `idempotency_key`, `request_hash`, `response_ref`, `status` | Exactly-once effects for retried calls |
| `notification_outbox` | `id`, `event_type`, `recipient_id`, `payload_minimal`, `dedupe_key`, `created_at`, `delivered_at`, `attempts` | Transactional reliable notification |
| `job_runs` | `id`, `job_name`, `cursor`, `started_at`, `finished_at`, `status` | Observability and retry safety |

**APPROVED:** Subscription lapse blocks new bookings for that individual field after grace; overdue refund can block only affected pitch; unsafe pitch restriction may trigger Super Admin cancellation of future bookings; fraud sanction must be scoped and reasoned. Existing confirmed bookings are not silently cancelled by administrative/financial suspension. Refund/dispute remediation remains available.

**PROPOSED:** Every high-risk mutation creates an audit event in the same transaction; ordinary clients cannot update/delete audit records. Separate financial correction entries rather than editing historical ledger values.

## 13. RLS and authorization matrix

**APPROVED role model:** Anonymous, customer, one active owner/admin per independent field listing, one `super_admin` globally. No staff roles. Backend worker is a technical identity, not a user role.

| Data/operation | Anonymous | Customer | Venue admin | Super Admin |
|---|---|---|---|---|
| Approved published venue/pitch catalog | Read | Read | Read | Read/all |
| Own profile | — | Own read/update | Own profile | Restricted support |
| Holds/bookings | — | Own | Own venue | Authorized admin |
| Customer receipts | — | Own | Own venue | Dispute review |
| Verify booking transfer | — | — | Own venue | Adjudicate exceptional dispute |
| Venue payment destinations | — | Selected active booking snapshot | Own venue manage with fresh OTP | Authorized |
| Manual booking | — | — | Own venue | Exceptional audited action |
| Subscription proof upload | — | — | Own venue | Read |
| Subscription approval | — | — | **Denied** | **Only approver** |
| Promo creation/deactivation | — | — | **Denied** | **Only manager** |
| Venue-funded promo consent | — | — | Own venue | Review |
| Reimbursement ledger | — | — | Own venue | All |
| Fraud decisions/debt adjustments | — | — | **Denied** | **Only decider** |
| Refund chat | — | Own case | Own venue case | Authorized |
| Ownership transfer execution | — | — | Consent/request | **Only final approver** |
| Full audit log | — | — | Limited own activity | All |

### 13.1 RLS implementation rules

1. Enable RLS for every client-exposed table and Storage bucket.
2. Public access only via minimal approved catalog views; no public bank details, receipts or personal booking records.
3. Check `auth.uid()` against current membership in database for every venue-scoped operation; do not rely only on JWT after ownership transfer.
4. Financial ledger/status tables are **read-only or inaccessible** to ordinary clients; writes go through tightly scoped trusted operations.
5. `SECURITY DEFINER` functions use fixed `search_path`, explicit `EXECUTE` grants, internal role checks and validated IDs.
6. Storage access mirrors booking customer, current venue membership and privileged dispute scope; use short-lived signed URLs.
7. Service-role secrets are server-only; never ship to Flutter, browser, public environment variables or client bundles.
8. Role checks occur inside the same transaction as state checks and financial mutations.
9. Avoid overly broad `OR is_super_admin()` policies on every table; use privileged views/functions and audited support access where appropriate.
10. Test with actual anon/authenticated tokens, not only database owner/service-role tests.

**PROPOSED RLS helper examples:** `is_super_admin(auth.uid())`, `owns_venue(auth.uid(), venue_id)`, `is_booking_customer(auth.uid(), booking_id)`, `can_view_refund_case(auth.uid(), case_id)`. Helpers must not leak row existence across tenants.

## 14. Trusted backend API/RPC surface

These are illustrative command contracts, **not finalized URLs or SQL signatures**.

| Command | Actor | Transactional invariants |
|---|---|---|
| `get_public_availability` | Anyone | No private claims/customer data returned |
| `create_booking_hold` | OTP-verified customer | Subscription + restrictions + atomic claim + price snapshot |
| `register_transfer_receipt` | Booking customer | Full upload registered before deadline; append-only proof |
| `review_booking_transfer` | Assigned venue owner | Verified actual funds; no auto-confirm |
| `expire_booking_hold` | Worker/trusted backend | Compare-and-set, release claim, record abuse expiry |
| `create_manual_booking` | Assigned owner | Same atomic inventory + restriction checks |
| `request_reschedule` | Booking customer | >=3h, 1 active request, 30-min candidate claim |
| `decide_reschedule` | Assigned owner | Atomic original→new claim, verified financial delta |
| `cancel_booking` | Customer or authorized admin | >=3h refund rule, owner paid-cancel prohibition |
| `record_refund_installment` | Assigned owner | Remaining amount and evidence |
| `confirm_or_dispute_refund` | Customer | Explicit customer action; silence never confirms |
| `submit_subscription_proof` | Assigned owner | Proof only; no entitlement change |
| `verify_subscription_payment` | Super Admin | Verify Saha funds; one renewal credit; audit |
| `override_subscription_days` | Super Admin | Reason + old/new expiry + audit |
| `create_or_update_promo` | Super Admin | Funding immutability after first use |
| `record_promo_consent` | Assigned owner | Explicit terms-version consent |
| `confirm_booking_and_redeem_promo` | Assigned owner/trusted flow | Owner funds verification + unique redemption |
| `compute_reimbursement_eligibility` | Worker | 24h after match, no blocking case |
| `prepare_weekly_settlement` | Privileged worker | Eligible, unfrozen, no double inclusion |
| `record_payout_and_reconcile` | Authorized admin operation | Separate sent and verified status |
| `decide_fraud_case` | Super Admin | Evidence, debt/restrictions, audit |
| `submit_fraud_appeal` | Affected owner | One appeal within 14 days |
| `execute_ownership_transfer` | Super Admin | Both consents + atomic membership swap |
| `change_owner_phone` | Verified owner/admin recovery | Old/new OTP or manual recovery; revoke other sessions |

### 14.1 Common API requirements

- Request: validated typed payload, operation/idempotency key, authenticated caller; never trust actor IDs supplied by client.
- Response: resource ID, authoritative status, server timestamp, next action/deadline, stable error code.
- Error codes: `AUTH_REQUIRED`, `OTP_REQUIRED`, `FORBIDDEN`, `VENUE_NOT_APPROVED`, `SUBSCRIPTION_RESTRICTED`, `PITCH_RESTRICTED`, `SLOT_CONFLICT`, `HOLD_EXPIRED`, `PAYMENT_UNVERIFIED`, `PROMO_INELIGIBLE`, `RATE_LIMITED`, `STATE_CONFLICT`, `POLICY_UNRESOLVED`.
- Errors must not reveal another user's booking details or bank information.
- Financial mutation must write audit and ledger entries atomically; notifications dispatched after commit.

## 15. Scheduling and reliable processing

| Worker | Trigger | Safety rule |
|---|---|---|
| `expire_holds` | Frequent scheduled run | Deadline enforced in transactional commands even if job late |
| `expire_reschedule_candidates` | Frequent scheduled run | Release candidate only; preserve original booking |
| `review_receipt_escalations` | Deadline/periodic | Earlier of 30m after upload or 60m before match; never auto-confirm |
| `complete_bookings` | Match end | Completion, review eligibility, one-hour review reminder |
| `subscription_entitlement_checks` | Periodic | Grace cutoff enforced by booking transaction regardless of job timing |
| `subscription_reminders` | 3d/1d before expiry | Dedupe per venue/term/reminder kind |
| `refund_overdue_checks` | Periodic | 24h deadline; pitch-specific new-booking restriction if applied |
| `reimbursement_maturation` | 24h after match end | No blocking cancellation/refund/dispute |
| `weekly_settlement_preparation` | Every 7 days | Lock entries; freeze only affected portions; no double payout |
| `fraud_appeal_deadlines` | Daily/periodic | 14d filing and 7d decision; no auto-approval |
| `notification_dispatch` | Outbox polling | Retries and dedupe; never modifies financial state |

**PROPOSED:** Schedule workers via supported Supabase cron/Edge Function infrastructure or equivalent controlled service. Keep job permissions narrow and all jobs idempotent. **APPROVED (OPEN-DB-09, 15):** Seven-day settlement cadence is anchored to the first settlement for each venue, with exact UTC instants stored. Appeals open for 14 market-local calendar days from the time the decision is recorded and the in-app notice is available; Super Admin decision due within seven calendar days. Audit both local deadline derivation and UTC instants.

## 16. Security, evidence and privacy

### Approved authentication, uploads and data governance (OPEN-DB-04, 13, 14)

- Super Admin access-code recovery: retain the three reusable codes only as salted password-grade verifiers; if all are lost, allow only the documented identity-verified database-owner recovery procedure, never email-only recovery. Enforce Super Admin sessions 15 minutes inactivity and 12 hours absolute lifetime; venue owner sessions 24 hours inactivity; customer renewable sessions at most 30 days. Revoke code authorization after credential reset, logout, rotation, or role revocation.
- OTP: five-minute expiry, at most five incorrect attempts per challenge, minimum 60 seconds between resends, at most five SMS per phone per hour, plus IP/device limits. Test SMS provider delivery and fraud controls in both Iraq and Türkiye before release.
- Images: JPG/PNG/WebP up to 10 MB; pitch videos MP4 up to 100 MB; payment/refund/subscription/appeal evidence JPG/PNG/PDF up to 10 MB. Validate actual content type, size and malware **before** accepting or exposing; quarantined/unscanned file cannot become a valid receipt. Private signed URLs with strict ownership and expiry. Public images only after approved venue publication; pitch video needs approval.
- Disputed refund evidence never auto-resolves; Super Admin adjudicates. Define retention periods by verified market-specific legal policies, with litigation/legal hold for open cases and immutable evidence audit. Iraq/Türkiye tax, privacy, data transfer, invoicing and consumer law need country-specific counsel sign-off before launch.



- All transfer, refund, subscription, fraud and transfer-of-ownership evidence is private and append-only.
- First venue publication releases every current photo in the same approved action after true-file-type, size, checksum, and malware validation. The field, first-publication trial, and public photo metadata commit together; failed scanning, upload, or release leaves the field unpublished. Public pitch photos may be served only after venue/pitch publication; videos require Super Admin approval.
- Max 10 pitch photos and one video per pitch; size/type limits are **APPROVED**: pitch images JPG/PNG/WebP up to 10 MB; pitch videos MP4 up to 100 MB; receipts and case evidence JPG/PNG/PDF up to 10 MB.
- Generate private signed URLs only after authorization; do not store permanent public receipt URLs.
- Enforce content type, file size, checksum and path ownership; mandatory malware scanning and true-file-type validation **before** accepting or exposing evidence. Unscanned uploads are never valid payment proof.
- Redact sensitive bank account, phone and identity details in logs/notifications.
- Super Admin password plus private access-code authorization required; owner payment destination edit needs fresh OTP.
- Owner lost-phone recovery requires manual Super Admin review; phone change revokes other sessions while retaining verified current session.
- On approved ownership transfer, revoke old owner's venue membership immediately; other venue access remains.
- Customer account deletion/anonymization must preserve legally required booking/payment records; Iraq/Türkiye retention, tax, privacy, invoicing and cross-border transfers require market-specific legal review before launch. Implement per-market retention settings, legal holds and export/deletion workflows; do not assert compliance before counsel signs off.
- Maintain migration/backups/restore procedures; production secrets stored in managed secret storage.

## 17. Performance and indexes

**PROPOSED minimum indexes:**

- `pitch_time_claims` GiST exclusion on active `(pitch_id, claim_range)`; index by expiry for cleanup.
- `pitches(venue_id, status)` and `venues(market_id, city_id, status)`.
- `venue_memberships(user_id, venue_id)` filtered active; unique active owner per venue.
- `bookings(customer_id, start_at DESC)`, `(venue_id, start_at)`, `(pitch_id, start_at)`.
- `booking_holds(customer_id, status, expires_at)`, `(pitch_id, expires_at)`.
- `booking_transfer_receipts(hold_id, registered_at DESC)`.
- `refund_cases(venue_id, status, due_at)` and `(customer_id, created_at DESC)`.
- `venue_subscriptions(venue_id)` unique, `(term_end_at)`.
- `promo_codes(code_normalized)` unique; redemption uniqueness by customer/code with restoration-aware design.
- `reimbursement_entries(venue_id, state, eligible_at)`; unique booking entitlement.
- `settlement_items(entry_id)` for non-duplicated active inclusion.
- `notification_outbox(delivered_at, created_at)` and unique `dedupe_key` where applicable.
- `audit_events(venue_id, occurred_at DESC)`, `(resource_type, resource_id, occurred_at)`.

**PROPOSED:** Use materialized/derived availability projections for fast discovery, but never as booking source of truth. Monitor slow queries, lock waits, claim conflicts, retry rates and backlog. Partition audit/outbox tables only after real scale measurements justify it.

## 18. Migrations and rollout plan

1. **Foundation:** Markets/cities/areas, profiles, roles/memberships, venues/pitches, RLS, audit and outbox.
2. **Catalog:** Venue applications/approval, change requests, media, hours, blocks, published public views.
3. **Inventory:** Canonical claims, booking holds, expiry, manual booking, concurrency and abuse restrictions.
4. **Payments:** Destination snapshots, receipts, verified transfer ledger, owner review, late-transfer cases.
5. **Lifecycle:** Confirmations, cancellation, refunds, disputes, reschedule candidate claims and completion.
6. **Subscriptions:** Per-field trial, market prices, proof review, grace and renewal.
7. **Promos:** Codes, scopes, venue consent, redemption and cancellation restoration.
8. **Reimbursements:** Maturation, freezes, settlement batches, payout ledger, fraud and appeals.
9. **Hardening:** Negative RLS tests, multi-market timezone tests, race/load tests, backups, recovery and observability.

Each stage should include: migration up/down strategy, seed fixtures without production secrets, generated TypeScript/Dart types where appropriate, integration tests with actual RLS roles, and deployment/rollback notes. Do not write all financial logic in frontend code.

## 19. Acceptance tests

| ID | Test | Expected result |
|---|---|---|
| DB-T01 | Anonymous reads approved pitch | Public fields only |
| DB-T02 | Anonymous reads receipt or private account data | Denied |
| DB-T03 | Customer A queries customer B booking | Denied by RLS |
| DB-T04 | Owner A queries venue B | Denied |
| DB-T05 | Same owner manages two assigned venues | Both accessible, no cross-scope mutation |
| DB-T06 | Two simultaneous holds same pitch/time | Exactly one succeeds |
| DB-T07 | Adjacent 18–19 and 19–20 claims | Both allowed |
| DB-T08 | Two-hour booking overlaps second hour | Rejected |
| DB-T09 | Manual booking overlaps live app hold | Rejected |
| DB-T10 | Blocked pitch interval overlaps hold | Rejected |
| DB-T11 | Hold created at exactly 60-minute lead | 15-minute deadline (D38) |
| DB-T12 | Hold created >60-minute lead | 15-minute deadline |
| DB-T13 | Receipt starts uploading before deadline but registers after | Hold expires; no confirmation |
| DB-T14 | Receipt registered on time, owner delays | Protected claim, escalation; no auto-confirm |
| DB-T15 | Rejected receipt replaced within 30 minutes | Remains protected and under review |
| DB-T16 | Rejected receipt not replaced | Released after deadline |
| DB-T17 | Owner approves without actual verified funds | Forbidden |
| DB-T18 | Underpayment verified | Cannot confirm; 30-minute correction window and two proof attempts |
| DB-T19 | Transfer after expired hold | Separate financial case; no old claim revival |
| DB-T20 | Customer cancels exactly 3 hours before start | Refund eligible for verified paid amount |
| DB-T21 | Owner tries unilateral paid confirmed cancellation | Denied |
| DB-T22 | Reschedule candidate expires | Original claim preserved |
| DB-T23 | Two concurrent reschedule approvals | At most one successful atomic transition |
| DB-T24 | Refund proof uploaded and customer silent 48h | No auto-confirmation |
| DB-T25 | Refund installment retried | No double ledger entry |
| DB-T26 | Owner tries to approve subscription transfer to Saha | Denied |
| DB-T27 | Super Admin approves same subscription proof twice | One renewal credit |
| DB-T28 | Subscription grace ends, worker delayed | New manual/app booking still denied |
| DB-T29 | Promo on 50% deposit | Ineligible; original price restored |
| DB-T30 | Promo reduces payable to zero | Rejected |
| DB-T31 | Two confirmations consume same customer/code | Only one active redemption |
| DB-T32 | Venue-funded promo lacks consent | Ineligible |
| DB-T33 | Saha-funded match ends, 23h elapsed | Not eligible for reimbursement |
| DB-T34 | 24h elapsed without blocking event | Eligible for next weekly settlement |
| DB-T35 | Dispute freezes one reimbursement | Other eligible entries unaffected |
| DB-T36 | Weekly settlement job retries | No duplicate settlement item/payout |
| DB-T37 | Eligible cancellation after reimbursement paid | Venue recovery debt recorded; customer funds untouched |
| DB-T38 | Fraud debt offset | Only future Saha reimbursements |
| DB-T39 | Formal appeal filed twice | Second rejected; one per decision |
| DB-T40 | Owner transfer executed | Old owner access revoked; other venues retained |
| DB-T41 | Owner payment destination changed | Existing booking destination snapshot unchanged |
| DB-T42 | Service role key in client build | Test fails; deployment blocked |
| DB-T43 | Super Admin financial override without reason | Rejected |
| DB-T44 | Customer account deletion request | Required retained records handled by approved legal policy |
| DB-T45 | Suspended pitch has refund pending | Refund/dispute operations still allowed |
| DB-T46 | Iraq/Türkiye markets switched | No currency conversion or cross-tenant access |

### 19.1 Additional acceptance tests for resolved decisions

| ID | Scenario | Required outcome |
|---|---|---|
| DB-T47 | IQD odd-value 50% deposit | Deposit rounds up one dinar; balance is exact remainder |
| DB-T48 | TRY percentage discount at half-kuruş | Half-up deterministic integer rounding |
| DB-T49 | Underpayment correction exceeds two extra proofs or 30 minutes | No confirmation; state transitions safely and claim follows policy |
| DB-T50 | Receipt review unresolved after match ends | Escalate to Super Admin, never auto-confirm/cancel |
| DB-T51 | Promo receipt uploaded before expiry, approved afterward | Original eligibility honored and one redemption on confirmation |
| DB-T52 | Venue withdraws consent after valid receipt upload | Existing eligible booking protected; future applications rejected |
| DB-T53 | Booking fails after promo validation | No promo redemption consumed |
| DB-T54 | Reschedule price difference proof misses 15-minute window | Candidate released; original booking/claim preserved |
| DB-T55 | Reschedule to outside promo scope | Rejected; original booking remains |
| DB-T56 | Jan 31 monthly anchor through February and March | Feb clamps; March restores day 31 |
| DB-T57 | Subscription renewed 31 days late | New term starts at verification, no retroactive inactive-month charge or second trial |
| DB-T58 | Refund after Saha reimbursement paid | Immutable original payout plus future-only reimbursement offset debt |
| DB-T59 | Reimbursement dispute closed without payout decision | Not paid until documented Super Admin decision |
| DB-T60 | Repeated payout request same idempotency key | Exactly one financial effect at DB level |
| DB-T61 | Rejected receipt retry expires | Releases the slot; no account-level cooldown is created |
| DB-T62 | Fraud restriction requested without admin evidence review | Denied |
| DB-T63 | Previous Super Admin code after rotation | Rejected; all prior codes and active code sessions are invalidated |
| DB-T64 | OTP sixth incorrect attempt or resend <60s | Rate limited |
| DB-T65 | Receipt uploaded but malware scan pending | Cannot register as valid payment proof |
| DB-T66 | Ownership transfer with unallocated historical liabilities | Cannot execute |
| DB-T67 | Previous owner views post-transfer customer data | Denied; only redacted own historical financial records allowed |
| DB-T68 | Two reviews from two pitches, scores 1 and 5 | Venue rating 3.0, each review equally weighted |
| DB-T69 | Current date Dec 1, booking Dec 15 23:00 local | Eligible if slot exists; Dec 16 ineligible |
| DB-T70 | Repeated wall-clock hour | Two separately selectable UTC slots with offsets |
| DB-T71 | Nonexistent wall-clock time | Rejected |
| DB-T72 | Timezone rule changes after confirmation | Stored UTC booking instants unchanged |
| DB-T73 | Manual cash refund | Transaction and handover declaration required; customer acknowledgment optional |
| DB-T74 | Disputed refund proof | Remains pending Super Admin review; no auto-close |

## 20. Resolved OPEN-DB decision register and external launch gates

All 18 founder decisions are **APPROVED**. No `OPEN-DB-01`–`OPEN-DB-18` remains an unanswered business question. This register preserves traceability to prior specifications and `14_PENDING_DECISIONS.md`; mark these IDs **RESOLVED** there rather than deleting their history.

| ID | Approved decision | Implementation reference |
|---|---|---|
| OPEN-DB-01 | **Superseded scope:** independent football-field subscription: IQD 30,000 / TRY 1,250 monthly defaults; configurable overrides; receiving accounts configured before launch | §§2,9 |
| OPEN-DB-02 | Underpayment 30 minutes and two further proof attempts; match-end unresolved review escalates without auto-decision | §§5–7 |
| OPEN-DB-03 | Iraq ZainCash/Qi Card/bank transfer, provider validation and fresh OTP | §7 |
| OPEN-DB-04 | Market-specific legal/tax/privacy/retention/data-transfer configuration and prelaunch legal review | §§2,16 |
| OPEN-DB-05 | IQD dinar/TRY kuruş integer money, deposit ceil, percentage half-up, promo only on full payment | §§2,10 |
| OPEN-DB-06 | Reschedule difference 15-minute proof window; original claim preserved; absolute promo retained if scope valid | §6 |
| OPEN-DB-07 | Promo receipt-before-expiry locks eligibility; consent withdrawal prospective | §10 |
| OPEN-DB-08 | Original calendar month anchor; ≤30d late renewal from old expiry; >30d from new approval | §9 |
| OPEN-DB-09 | Super Admin-only reimbursement, seven-day per-venue settlement anchor, payout proof | §11 |
| OPEN-DB-10 | Proportional partial-refund reimbursement adjustment, cancellation exclusions, immutable debt offset | §§8,11 |
| OPEN-DB-11 | Manual booking cash/transfer/unpaid; logged cash refunds; no manual promo | §7 |
| OPEN-DB-12 | Evidence-based fraud decisions; expired-hold cooldown removed by D37 | §§5,12 |
| OPEN-DB-13 | Three high-entropy reusable Super Admin access codes, verified recovery, OTP/session limits | §16; superseded by founder decision 2026-11-20 |
| OPEN-DB-14 | File types/sizes, mandatory scan, admin refund adjudication, market retention/legal hold | §§8,16 |
| OPEN-DB-15 | 14-local-day fraud appeal and 7-day admin response; ownership transfer liabilities and limited history | §12 |
| OPEN-DB-16 | Reviews tied to actual pitch; venue rating equal-weight per individual review | §4 |
| OPEN-DB-17 | Paid fraud reimbursement debt, admin dispute payout decision, DB-level dedupe, pre-withdrawal receipt protection | §§10–12 |
| OPEN-DB-18 | End of 14th venue-local calendar day; explicit repeated-hour slots; preserve booked UTC instants | §5 |

**External validation / launch gates (not reopened founder decisions):** Verify payment providers and Saha receiving accounts; obtain Iraq/Türkiye legal sign-off on tax, privacy, consumer/refund rules, invoicing, retention and transfers; perform SMS-provider and security testing; review production schema, triggers, transaction isolation and signed-URL/scan pipeline. Engineering design choices marked PROPOSED remain subject to code review and tests.

### Additional independent-field acceptance tests — DB-F01 through DB-F12

| ID | Assertion |
|---|---|
| DB-F01 | One owner can register three independent fields without creating a parent facility subscription. |
| DB-F02 | Each field has its own unique `venue_subscriptions(venue_id)` record. |
| DB-F03 | Paying field A's renewal never extends field B's entitlement. |
| DB-F04 | Expired field A blocks its new customer and manual bookings while active field B remains bookable. |
| DB-F05 | Trial starts separately on first publication of each field; transfer/republication does not restart it. |
| DB-F06 | Each field has its own fixed hourly price, hours, media and calendar; no child pitch hierarchy. |
| DB-F07 | Booking slot conflicts are isolated by physical field ID, not owner account. |
| DB-F08 | Reviews attach to exactly one physical field and are never averaged into a parent facility score. |
| DB-F09 | Owner can manage several fields from one account but cannot read other owners' records. |
| DB-F10 | Field-specific refund restrictions do not affect the owner's unrelated fields. |
| DB-F11 | Subscription payment, audit and reimbursement ledger entries retain field identity after ownership transfer. |
| DB-F12 | API rejects attempts to create additional bookable child pitches under a subscribed field. |

## 21. Founder review checklist

- [ ] Each independently listed football field has exactly one subscription, and no subscription unlocks another field.
- [ ] Calendar time claims prevent all manual/app/hold/reschedule overlaps atomically.
- [ ] Booking transfers, refunds, subscriptions and reimbursements are separated.
- [ ] Owner vs Super Admin payment-verification authority is correct.
- [ ] All promo, subscription and reimbursement deadlines match approved policy.
- [ ] RLS, private evidence, MFA, OTP, audit and ownership transfer are adequately scoped.
- [ ] Technical SQL/API examples are correctly identified as proposals, not production-ready migrations.
- [ ] All 18 resolved decisions are traceable; external launch gates remain explicit.
- [ ] Founder approves this document or requests revisions.

---

**End of consolidated draft v2.0 — `07_DATABASE_AND_BACKEND.md`.**
