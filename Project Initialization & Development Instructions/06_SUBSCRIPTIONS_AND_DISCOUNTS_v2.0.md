# SAHA — 06_SUBSCRIPTIONS_AND_DISCOUNTS.md
## Venue Subscriptions, Customer Promotions, Reimbursements, Financial Integrity and Appeals

**Status:** REVISED DRAFT — updated for founder-approved independent-field model; pending review of this revision  
**Version:** 2.0 — independent-field subscription revision  
**Date:** 2026-11-17  
**Language:** English  
**Depends on:** Founder-approved decisions in `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, and the later independent-field decision; see `07_DATABASE_AND_BACKEND_v2.1.md`  
**Source decisions:** Saha-Q01–Q52, especially Q01–Q04 and Q11–Q43.  
**Related specifications:** `04_SUPER_ADMIN_DASHBOARD.md`, `03_VENUE_OWNER_DASHBOARD.md`, `07_DATABASE_AND_BACKEND.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `10_NOTIFICATIONS_AND_REVIEWS.md`, `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`, `14_PENDING_DECISIONS.md`.

> **Codex instruction:** “APPROVED” denotes a founder-approved business rule. “DESIGN PROPOSAL” is an engineering recommendation and not a new approved policy. “OPEN” denotes a decision or external verification that must be resolved before its dependent feature ships. Do not mix venue subscription payments, customer booking payments and Saha-funded promotional reimbursements. Never assume that a receipt proves funds were received.

---

## FOUNDATIONAL MODEL UPDATE — APPROVED, supersedes prior hierarchy

**One physical football field = one public listing = one independent monthly subscription.** One owner may manage any number of independently listed fields from the same owner account; each field must separately be approved/published, receive its own one-time first-month trial, have its own subscription term and renewal proof, and pass its own entitlement check before accepting app or manual bookings. No parent facility subscription may unlock multiple fields.

**Terminology and schema compatibility:** In this specification, legacy `venue`, `venue_id`, `venue_subscriptions`, `venue_promo_consents` and “per venue” refer to **one independent football-field listing**, **not** to a multi-pitch sports complex. The `pitches` child hierarchy in older drafts is retired for MVP. A legacy `pitch_id` must map 1:1 to the same field/listing; do not create additional bookable children. A single account may own many field/listing rows.

**Financial attribution:** All subscription proofs, overrides, trial dates, grace windows, booking restrictions, campaign consents, reimbursements, settlements, disputes and debts are **field-scoped**. One field's expiry must never deactivate another. An account-wide dashboard may summarize multiple fields but must keep field identity and currency distinct. Any cross-field debt offset or pooled settlement is **not authorized by this document** and needs a separate founder decision.

**Source precedence:** This later founder-approved model overrides the historical venue-with-multiple-pitches model, including conflicting wording or tests elsewhere in this file. The explicit revised requirements below are authoritative.

# 1. Scope, entities and financial boundaries

This specification covers two **different** systems:

1. **Venue subscription billing:** A venue pays Saha a monthly fee to keep its venue bookable. Venue owner transfers funds to **Saha**, uploads proof, and **Super Admin** verifies actual receipt.
2. **Customer booking promotions:** Super Admin issues codes that reduce eligible customer booking prices. The customer pays the venue owner **directly**. If the discount is funded by Saha, Saha later owes the venue a reimbursement after eligibility and settlement checks. If funded by the venue, the venue bears the discount with explicit prior consent.

**APPROVED:** No Saha booking commission and no customer service fee in MVP. Subscription is **per independently listed football field**, not per owner account, facility or group of fields. Subscription promo codes are **not** part of MVP.

## 1.1 Money flows

| Flow | Sender → receiver | Who verifies? | Ledger category |
|---|---|---|---|
| Customer deposit or full booking payment | Customer → venue owner | Venue owner | Booking transfer |
| Customer booking refund | Venue owner → customer | Customer confirms or Super Admin adjudicates | Booking refund |
| Venue subscription fee | Venue owner → Saha | Super Admin only | Subscription receipt |
| Saha-funded promotion reimbursement | Saha → venue owner | Saha operations, recorded disbursement/reconciliation | Promo reimbursement |
| Venue-funded customer promotion | Customer pays discounted amount to venue; venue bears discount | Booking owner verification | Venue-funded discount (not a cash reimbursement) |
| Recovery of fraudulent Saha reimbursement | Venue debt offset against future Saha reimbursements or separate repayment | Super Admin | Fraud debt / recovery |

**Never:** count a booking deposit as subscription income; treat a subscription fee as a booking transfer; use customer refund money to settle a venue’s fraud debt; count an unverified uploaded receipt as received cash; silently net Saha reimbursements against subscription fees.

## 1.2 Core identifiers and records (DESIGN PROPOSAL)

- `venues` (one row = one independent football field; legacy table name), `venue_subscriptions` (one per field), `subscription_price_policies`, `venue_price_overrides` (field-specific; legacy table name).
- `subscription_payment_requests`, `subscription_payment_proofs`, `subscription_payment_verifications`.
- `promo_codes`, `promo_scopes`, `venue_promo_consents`, `booking_promo_snapshots`, `promo_redemptions`.
- `reimbursement_entries`, `reimbursement_disputes`, `reimbursement_freezes`, `settlement_batches`, `settlement_items`, `payout_proofs`.
- `fraud_cases`, `fraud_decisions`, `fraud_debts`, `fraud_appeals`, `debt_adjustments`.
- `audit_events`, `notification_outbox`, `idempotency_operations`.

Final schema, indexes, constraints, RLS and data types belong in `07_DATABASE_AND_BACKEND.md`.

# 2. Venue subscription pricing

## 2.1 Approved pricing model

| ID | Requirement | Status |
|---|---|---|
| SUB-001 | Exactly one monthly subscription per **independently listed football field**; no multi-field umbrella subscription. | APPROVED |
| SUB-002 | Super Admin sets a default monthly subscription price **separately** for Iraq (IQD) and Türkiye (TRY). | APPROVED |
| SUB-003 | Super Admin may override the price for an individual venue. | APPROVED |
| SUB-004 | Adding another independently bookable football field **requires its own subscription**, approval/publication and separate trial/renewal lifecycle. | APPROVED |
| SUB-005 | Venue owner sees current price, subscription state, start/end dates, renewal instructions and history. | APPROVED intent |
| SUB-006 | Saha revenue in MVP is subscription fees only, not commissions/customer service charges. | APPROVED |
| SUB-007 | Customer booking promo codes do **not** reduce subscription fees. | APPROVED |

**APPROVED:** Default monthly fee is **30,000 IQD per field in Iraq** and **1,250 TRY per field in Türkiye**; Super Admin may change market defaults prospectively or override an individual field with audit. Verify Saha receiving accounts operationally before launch.

**DESIGN PROPOSAL:** Store currency and country with every price version and subscription charge snapshot. A field-specific override takes precedence over its market default for future applicable charges. Maintain historical price snapshots so changing policy does not retroactively rewrite prior verified payments. Effective dates and treatment of a price change during an active term need implementation specification.

# 3. Subscription activation, free trial and lifecycle

## 3.1 Approved lifecycle rules

1. Owner registers venue and submits for Super Admin approval.
2. The venue is not publicly bookable until approved/published.
3. **One-month free trial begins when venue is approved and published**, not merely when account is created.
4. Subscription is tracked **per individual football field**. One owner may manage several independently subscribed fields, each with its own initial publication, trial and expiry dates.
5. Notify owner **3 days and 1 day before expiry**.
6. When the paid/trial term expires, enter **3-day grace**. New bookings remain allowed during grace, subject to other restrictions.
7. After grace ends, block **all new bookings**, including manual bookings, for that venue. Do not automatically cancel confirmed bookings.
8. Owner retains access to history and can process outstanding bookings, refunds and disputes.
9. Renewal is anchored to the **previous subscription expiry**, not the date a late renewal is approved. Overdue days count against the renewed term.
10. Super Admin may add, reduce, clear or override subscription days with a **reason and audit entry**.

## 3.2 Proposed status model

| Status | Meaning | New bookings? |
|---|---|---|
| `PENDING_VENUE_APPROVAL` | Venue not yet approved/published. | No |
| `TRIAL_ACTIVE` | Free first-month term active. | Yes |
| `ACTIVE_PAID` | Paid term active. | Yes |
| `GRACE` | Term expired; within 3-day grace. | Yes |
| `EXPIRED_RESTRICTED` | Grace ended; awaiting valid renewal/override. | No |
| `ADMIN_OVERRIDE_ACTIVE` | Super Admin has granted eligible days or exceptional activation. | As specified by approved override |
| `SUSPENDED_OTHER_REASON` | Separate safety, fraud or administrative restriction. | According to separate restriction |

**DESIGN PROPOSAL:** Derive `TRIAL_ACTIVE`, `ACTIVE_PAID`, `GRACE`, and `EXPIRED_RESTRICTED` from `term_start_at`, `term_end_at`, server time and overrides rather than relying only on cron-maintained status. Independent restrictions must be checked in addition to subscription state.

## 3.3 Renewal date examples (illustrative, not price decisions)

**Example A — within grace:** Term ends 10 December. Owner pays and Super Admin approves on 12 December. Next monthly term is anchored to **10 December**, not 12 December. Two elapsed days are included in the renewed term.

**Example B — beyond grace:** Term ends 10 December, grace ends 13 December. Owner pays on 16 December. New bookings were blocked after grace. Renewal must account for elapsed days from prior expiry under the approved anchor rule, rather than resetting the clock from 16 December.

**OPEN:** Exact calendar-month arithmetic for Jan 31/Feb and whether renewals beyond long delinquency retain the old anchor indefinitely; founder/finance should approve. Do not invent a special restart rule.

## 3.4 Time arithmetic

**DESIGN PROPOSAL:** Use the venue market's IANA timezone for displayed subscription dates and explicit server-side UTC instants for cutoff. Store term end instant and use an unambiguous calendar-month addition policy. Use idempotent scheduled checks for reminders and access restriction; transaction-time authorization must also enforce grace expiry even if scheduled jobs are late.

# 4. Subscription transfer proof and Super Admin approval

## 4.1 Roles and sequence — APPROVED

1. Saha displays the current subscription charge and authorized Saha receiving details to owner.
2. Owner transfers funds to Saha **outside the application**.
3. Owner uploads proof with transfer reference, amount and time as available.
4. System records submission as **pending review**, never automatically paid.
5. **Only Super Admin** checks actual funds in Saha's receiving account and approves or rejects the proof.
6. Approved payment applies the relevant subscription term; rejected proof has reason and owner notification.
7. Every approval, rejection and manual override is written to the **Audit Log**, including the actor, reason where applicable, evidence and previous/new state.
8. Owner can view the verification result and subscription dates.

## 4.2 Proposed subscription payment statuses

`AWAITING_TRANSFER` → `PROOF_SUBMITTED` → (`VERIFIED_APPROVED` | `REJECTED`)  
Exceptional: `UNDER_REVIEW`, `DISPUTED`, `ADMIN_ADJUSTED`.

**Critical separation:** A subscription proof uploaded by owner cannot be approved by that owner, even if they are also a venue manager. Booking payment proof verification is a different process with a different receiver.

## 4.3 Security controls (DESIGN PROPOSAL)

- Subscription proofs in private Storage; authorized owner can see their venue’s proof, Super Admin can see all.
- Immutable proof versions and verification records; do not overwrite a rejected proof.
- Double-click/duplicate request idempotency and unique verified transfer references where feasible.
- Verification and renewal extension in one atomic transaction.
- Prevent double-crediting the same real-world transfer across multiple subscription payment requests.
- Preserve original Saha receiving account snapshot used for the payment request.
- Record who changed Saha receiving details and when, with strict privileged authorization.

**OPEN:** Saha's receiving accounts and acceptable payment channels for subscription collection per country; taxes and invoices require market-specific review.

# 5. Subscription reminders, restrictions and admin overrides

| Trigger | Action | Booking effect |
|---|---|---|
| 3 days before term end | Owner notification | None |
| 1 day before term end | Owner notification | None |
| Term end reached | Enter grace; notify | New bookings still allowed |
| Grace expires after 3 days | Restrict new bookings for venue; notify | No new app/manual bookings |
| Owner submits proof | Show pending review; alert Super Admin | Does not auto-reactivate |
| Super Admin approves payment | Apply anchored renewal; notify owner | Reactivate if term now valid and no other restriction |
| Super Admin rejects | Record reason; notify owner | No extension |
| Super Admin grants/reduces days | Reason + old/new values + audit | Re-evaluate entitlement |
| Venue safety/fraud restriction | Independent restriction applies | Renewal alone does not lift it |

**DESIGN PROPOSAL:** Use a restriction evaluator combining venue approval, subscription entitlement, pitch safety, refund-compliance restriction and fraud sanctions. An active subscription cannot override a safety suspension.

**OPEN:** Reminder channel fallback if Web Push unavailable; exact time of day for date-based reminders.

# 6. Customer promotion codes: ownership and lifecycle

## 6.1 Approved control model

- **Only Super Admin** can create, activate, deactivate and administer customer booking promo codes.
- Each code's funding party is exactly **Saha** or **the affected venue**.
- Codes are for **customer booking prices**, not venue subscription invoices.
- Venue-funded codes cannot activate for a venue without its **explicit owner consent**.
- Saha-funded discounts create potential future Saha reimbursement obligations, not instant payouts.
- Super Admin may deactivate a code for **future uses only**; existing confirmed bookings retain their original discount terms.

## 6.2 Proposed promo status model

`DRAFT` → `AWAITING_VENUE_CONSENT` (venue-funded only) → `SCHEDULED` / `ACTIVE` → `INACTIVE` / `EXPIRED`.

**DESIGN PROPOSAL:** A single code may be active for consenting venues and inactive for non-consenting venues, but **OPEN:** whether partial-scope activation is desired. Do not expose a venue-funded discount for a venue lacking explicit consent.

# 7. Promo configuration and eligibility

| ID | Rule | Status |
|---|---|---|
| PRO-001 | Percentage or fixed amount discount. | APPROVED |
| PRO-002 | Optional maximum discount cap. | APPROVED |
| PRO-003 | Optional minimum **original pre-discount** booking amount. | APPROVED |
| PRO-004 | Mandatory expiration date. | APPROVED |
| PRO-005 | Scope may be global, country, city, venue or selected pitches. | APPROVED |
| PRO-006 | Each customer may use a given code **once**. | APPROVED |
| PRO-007 | No mandatory global total redemption cap. | APPROVED |
| PRO-008 | Exactly **one promo code per booking**; no stacking. | APPROVED |
| PRO-009 | Code cannot reduce payable booking total to **zero**. | APPROVED |
| PRO-010 | Code valid **only when customer chooses 100% full upfront payment**. | APPROVED |
| PRO-011 | Code not applicable to 50% deposit bookings. | APPROVED |
| PRO-012 | Changing from full+code to deposit removes code and restores original price with clear customer notice; no code use consumed. | APPROVED |
| PRO-013 | Code redemption is consumed **only when booking becomes confirmed**, not when typed or held. | APPROVED |
| PRO-014 | After first confirmed use, discount value/percentage and funding party become immutable; code may be deactivated/replaced. | APPROVED |
| PRO-015 | Deactivation cannot retroactively alter already confirmed booking discount snapshots. | APPROVED |

## 7.1 Eligibility evaluation (DESIGN PROPOSAL)

Validate **server-side** on application, again on hold creation and finally at confirmation:

1. Code exists, is enabled, not expired, and eligible for the selected venue/pitch and market.
2. Original booking total meets any minimum amount.
3. Payment choice is `FULL_100`.
4. Customer has no prior non-restored confirmed redemption for this code.
5. No other code is applied to booking.
6. Discount math yields `0 < payable_total <= original_total`.
7. If venue-funded, valid explicit consent exists for this venue.
8. Price and funding snapshots remain stable through hold/confirmation according to agreed reservation rules.

**DESIGN PROPOSAL:** Concurrency-safe uniqueness per `(customer_id, promo_code_id)` for **active consumed redemptions**, allowing a carefully controlled restoration record instead of deleting history.

**OPEN:** Whether promo validity is evaluated at hold time or confirmation time if code expires while receipt is under review. Must choose an explicit rule, rather than silently removing a previously displayed discount.

# 8. Promo calculation and price snapshots

**Illustrative formulas, not live prices:**

- `original_total = hourly_rate × booked_hours`
- Percentage: `raw_discount = original_total × percentage / 100`
- Fixed: `raw_discount = fixed_discount_amount`
- If optional cap: `discount = min(raw_discount, cap)`
- `payable_total = original_total − discount`
- Reject if `discount <= 0` where no meaningful discount exists or if `payable_total <= 0`.
- Promo only with 100% payment, therefore `required_upfront = payable_total`.

**DESIGN PROPOSAL:** Store currency-specific integer minor units and a precise rounding rule, as well as an immutable confirmed booking snapshot of original total, code ID, code string, funding party, scope, discount calculation and amount paid. Never recompute confirmed bookings from a modified promo definition.

**OPEN:** Exact rounding conventions and precision for IQD/TRY, including percentage discount rounding and fixed-discount cap handling.

## 8.1 Sample arithmetic (illustrative only)

| Example | Original total | Code | Discount | Customer pays |
|---|---:|---|---:|---:|
| A | 120,000 IQD | 10% | 12,000 IQD | 108,000 IQD |
| B | 1,200 TRY | 100 TRY fixed | 100 TRY | 1,100 TRY |
| C | 200 TRY | 100% | Invalid: would reach zero | Booking cannot use code |

These are **examples only**, not subscription prices or actual venue prices.

# 9. Promo redemption and restoration

## 9.1 Consumption at confirmation — APPROVED

A code entry or temporary booking hold does **not** consume the customer's one use. A successful owner-verified **confirmed booking** consumes it.

**DESIGN PROPOSAL:** Consume redemption in the same transaction as booking confirmation; if the transaction rolls back, neither confirmation nor redemption exists. Ensure simultaneous confirmations cannot consume the same customer/code twice.

## 9.2 Eligible cancellation — APPROVED

If a confirmed booking is cancelled with **refund eligibility**, restore that customer's ability to use the code **only if** the code remains active, unexpired and applicable. If cancellation is nonrefundable, do **not** restore use.

**DESIGN PROPOSAL:** Preserve original redemption record, create explicit restoration event, and mark current eligibility based on event ledger. A restoration does not reactivate an expired/deactivated code.

## 9.3 Other outcomes

- **Code deactivated after confirmation:** Confirmed booking keeps discount; no retroactive price increase.
- **Customer switches payment choice from full to deposit before confirmation:** Remove code, restore price, no redemption consumed.
- **Refund-eligible cancellation of Saha-funded discounted booking:** Customer receives **only verified amount actually paid**. Saha reimbursement obligation is cancelled or recovered if already paid.
- **Rescheduling a discounted confirmed booking with changed price:** **OPEN**. Do not invent recalculation, retention or restoration rules.

# 10. Venue-funded campaigns and consent

**APPROVED:** Every venue included in a venue-funded promotion must give **explicit consent** before code becomes usable on its pitches. Super Admin alone creates and manages codes; owner consent is approval of funding, **not** permission for owner to edit the code.

**DESIGN PROPOSAL — consent record includes:**
- Venue and verified owner ID.
- Promo code and immutable financial terms shown at consent.
- Discount type/value/cap, currency, applicable pitches, date range, original minimum.
- Exact text/terms version, affirmative acceptance, server timestamp and audit actor.
- Status and changes in consent.

**OPEN:** Consent expiry, owner withdrawal rights, whether withdrawal stops only future use, and whether partially consenting venues may activate independently. Until resolved, do not assume consent can be silently revoked retroactively or auto-renewed.

**Financial consequence:** Venue-funded discounts **do not** create Saha-funded reimbursement entries. The venue bears the reduction in customer payment.

# 11. Saha-funded reimbursements: entitlement

## 11.1 Approved timing and conditions

For a **confirmed booking** using a **Saha-funded** promo:

1. Customer transfers discounted payable amount directly to venue owner.
2. The booking occurs and reaches scheduled match end.
3. **24 hours after match end**, the reimbursement becomes **eligible** only if no cancellation, refund or blocking dispute exists.
4. Eligible reimbursement enters the next **weekly settlement (every 7 days)**.
5. Eligibility is **not** instant payment; owner can see expected/eligible/paid status.

If booking has a complaint/dispute, freeze **that booking's** reimbursement pending Super Admin adjudication; a complaint alone does not cancel the amount.

## 11.2 Proposed reimbursement lifecycle

| State | Meaning |
|---|---|
| `POTENTIAL` | Confirmed Saha-funded discounted booking; not yet mature |
| `WAITING_24H` | Match ended; eligibility timer running |
| `ELIGIBLE` | 24h passed, no cancellation/refund/blocking dispute |
| `FROZEN_DISPUTE` | Booking or reimbursement dispute blocks this amount |
| `FROZEN_FRAUD` | Specific suspicious amount frozen by Super Admin |
| `IN_SETTLEMENT` | Included in an open weekly batch |
| `DISBURSEMENT_RECORDED` | Saha marked transfer sent, proof recorded |
| `PAID_RECONCILED` | Payment verified/reconciled |
| `CANCELLED` | Entitlement invalidated by qualifying cancellation/fraud finding |
| `RECOVERY_DUE` | Already paid, but later reversal creates venue debt |

**DESIGN PROPOSAL:** Separate entitlement state from payout state and dispute state to avoid invalid transitions. An `ELIGIBLE` record should not be paid twice.

## 11.3 Reimbursement amount

**DESIGN PROPOSAL:** The Saha-funded discount amount in the confirmed booking snapshot is the starting potential reimbursement, subject to later verified adjustments and eligibility. Do not pay more than the approved Saha-funded discount for the booking. Venue-funded discounts are excluded.

**OPEN:** Treatment of price-difference reschedules with coupons, rounding and exceptional partial refunds. Must be resolved before enabling affected flows.

# 12. Weekly settlement and owner ledger

**APPROVED:** Settlement cycle is **every 7 days**, with separate ledger per venue; no per-booking instant payout. Owner dashboard displays reimbursement amount, eligibility, expected payout and overdue balances.

## 12.1 Settlement batch process (DESIGN PROPOSAL)

1. Run at an approved fixed 7-day cadence (time zone and first anchor are **OPEN**).
2. Select `ELIGIBLE` reimbursement entries not previously paid or included in an unsettled batch.
3. Exclude frozen/disputed/fraud-flagged portions, but **include unrelated undisputed amounts**.
4. Apply permitted fraud-debt offsets **only** against Saha reimbursements, never against customer booking/refund funds.
5. Generate immutable venue settlement statement: gross eligible, frozen, permitted offsets, net payable, currency, booking references and period.
6. Require authorized payout operation to record actual transfer reference, date and proof.
7. Reconcile paid vs scheduled; never assume payout success from upload alone.
8. Expose pending, paid and overdue statuses to venue owner; notify Super Admin on discrepancies.

**OPEN/P1:** Actual reimbursement transfer channels, destination collection/verification, authorization to execute transfers, settlement day/time, minimum payout policy (if any), and reconciliation mechanism. No payment automation may be presumed.

## 12.2 Overdue Saha reimbursement — APPROVED

- Keep overdue payable balance visible to owner, with due date and status.
- Send recurring internal alerts and escalation to Super Admin.
- **Do not automatically suspend promo campaign** solely because Saha owes a late reimbursement.
- Do not erase an overdue liability by deactivating the promo code.

# 13. Reimbursement disputes and selective freezing

## 13.1 Booking-level customer complaint — APPROVED

- Complaint/dispute on a Saha-funded promo booking freezes **that booking's reimbursement**.
- Super Admin reviews evidence and decides release, reduction, cancellation or other documented disposition.
- Complaint **does not automatically void** reimbursement.
- Unrelated booking reimbursements remain eligible for regular payout.

## 13.2 Owner challenges reimbursement — APPROVED

- Owner may dispute reimbursement amount from dashboard with reason and evidence.
- Freeze **disputed portion only**; undisputed portion is paid on schedule.
- Super Admin decides and records evidence, calculation and reason.

## 13.3 Suspicious amount freeze — APPROVED

Super Admin may freeze **specific suspicious reimbursement entries** with documented reason and Audit Log. This does not automatically freeze all reimbursements or suspend an entire venue. Unaffected eligible amounts continue through weekly settlement.

**DESIGN PROPOSAL:** Model `frozen_amount` rather than only `is_frozen` to support partial freezes. Enforce `0 <= frozen_amount <= outstanding_amount` and never allow frozen portions into settlement.

# 14. Cancellation and reimbursement reversal

**APPROVED:** If a Saha-funded discounted booking is cancelled with refund entitlement:

- Customer refund = **actual verified amount paid**, not original undiscounted booking price.
- If reimbursement **not paid**, cancel associated Saha reimbursement obligation.
- If reimbursement **already disbursed**, create venue debt/recovery ledger entry; do not claw back customer refund funds.
- Any customer coupon redemption restoration follows validity rules in section 9.

**DESIGN PROPOSAL:** Use append-only `reimbursement_reversal` event and `venue_recovery_debt` rather than editing historical paid ledger rows. Refund and reimbursement reversal must be coordinated idempotently; later dispute resolution can adjust the amount with another ledger entry.

**OPEN:** Handling of nonrefundable cancellation after match end and disputed partial refunds in reimbursement eligibility; avoid applying a broad automatic reversal not explicitly approved.

# 15. Fraud investigation and sanctions

## 15.1 Proven fraud — APPROVED

If evidence substantiates fraudulent promo reimbursement:

1. Super Admin records investigation, affected bookings, evidence, findings and reason.
2. Cancel **fraudulent** reimbursement liabilities that have not been paid.
3. For already paid fraudulent sums, record recoverable venue debt.
4. Super Admin may impose proportionate suspension on venue or affected pitches, with scope and reason.
5. Owner may formally appeal under the approved appeal policy.
6. Preserve customer refund obligations and already confirmed booking rights, subject to independent safety/adjudication decisions.
7. Record every financial and restriction change in immutable audit history.

## 15.2 Nonrepayment and offsets — APPROVED

- Outstanding proven fraud debt may be offset against **future Saha-funded promo reimbursements**.
- Super Admin may suspend the venue for continued non-settlement.
- **Never** offset against customer refund funds, deposits or booking transfer money.
- Keep a transparent ledger of debt opening, offset, repayment, correction and remaining balance.

## 15.3 Debt correction — APPROVED

Super Admin may correct, reduce or waive debt based on evidence, with reason, old/new amounts and audit trail. Do not erase original decision or payment records.

**DESIGN PROPOSAL:** Each debt adjustment is a separate ledger entry; require privileged MFA session and idempotent approval.

# 16. Fraud appeals

| Rule | Approved requirement |
|---|---|
| Who appeals | Venue owner affected by fraud decision |
| Number | **One formal appeal per fraud decision** |
| Filing deadline | Within **14 calendar days of notification** |
| Decision deadline | Super Admin decision within **7 calendar days of appeal submission** |
| If decision delayed | Notify/escalate internally; no automatic appeal approval |
| Effect on sanctions | Appeal does **not** automatically lift freeze, debt or suspension |
| New evidence | Super Admin may modify/lift sanctions if evidence warrants |
| After formal appeal | Super Admin may still correct factual/accounting errors with new evidence and audit |

**DESIGN PROPOSAL:** Preserve notification timestamp and immutable appeal submission timestamp, all evidence versions, decision, deadline, outcome and audit. Enforce one formal appeal with unique `(fraud_decision_id, venue_id)` key; correction is a separate admin process, not a second appeal.

**OPEN:** Exact “calendar day” timezone interpretation, notification deemed-delivered rule, and appeal accessibility after owner loses access through ownership transfer. These require policy/legal review.

# 17. Pitch/venue restrictions and continuing obligations

**APPROVED:** A suspended pitch cannot receive new bookings and ordinary pitch edits are locked. Owner can still view history and handle refunds, upload refund proof and respond to disputes. Other pitches are unaffected unless separately restricted. Administrative/financial suspension does not by itself invalidate already confirmed bookings. Unsafe/unusable pitch can lead to Super Admin cancellation of affected future bookings and refunds.

**Design separation:** Subscription restriction, refund-compliance restriction, fraud sanction and safety restriction must be distinct reasoned records with explicit `venue_id`/`pitch_id` scope. Paying subscription does not silently remove fraud/safety restrictions; lifting fraud sanction does not silently settle subscription expiry.

# Independent-field subscription implementation contract — APPROVED revision

### Field-scoped pricing and lifecycle
- **Iraq:** 30,000 IQD per field/month. **Türkiye:** 1,250 TRY per field/month. Each field has an independent subscription, and the Super Admin may override that field's price with reason/audit.
- **One-time free first calendar month per field**, starting from the first approval/publication of that field; ownership transfer or republication never resets it.
- Each field receives 3-day and 1-day expiry reminders and its own 3-day grace period. After grace, **new app and manual bookings for that field** are blocked; existing confirmed bookings, refunds and disputes remain manageable.
- Renewal can be submitted **only after the field's expiry**. If paid within 30 days after expiry, renew from the previous expiry using the original day-of-month anchor (Jan 31 → Feb 28 → Mar 31). If more than 30 days late, reactivation starts from the new payment/approval date; no inactive-period back-pay and no second trial.
- A receipt upload **never** activates a field. Only the Super Admin verifies Saha's actual receipt and approves/rejects subscription payment; all overrides require reason and immutable audit.
- Store a unique `venue_subscriptions.venue_id` where `venue_id` is the individual field ID; **never** unique by owner account or parent grouping. Store immutable subscription charge/payment snapshots by field and currency.
- On field ownership transfer, preserve that field's subscription expiry, trial consumption, verified payments and financial history. Other fields belonging to either party are unaffected.

### Field-scoped customer promotions and reimbursement
- Customer codes remain Super Admin-created, valid only for **100% upfront** app bookings; no codes on 50% deposits or manual bookings. One code per booking, one use per customer/code, consumed only after actual transfer verification and booking confirmation.
- Venue-funded campaign consent is now **per independent field**. Owner may consent to field A and refuse field B. Consent withdrawal is prospective; bookings with successfully uploaded receipts before withdrawal remain protected.
- Saha-funded reimbursement is attributed to the **booked field**, matures 24h after match end if eligible, and settles every 7 days anchored to that field's first settlement. Only Super Admin executes payout with transfer proof.
- Freeze only disputed field entries/portions. A partial customer refund reduces reimbursement proportionally to the fraction of verified customer payment refunded; paid overage/fraud becomes traceable field-attributed owner debt and may be offset only against **future Saha reimbursements**. Never offset customer money.
- **PROPOSED TECH:** Keep separate settlement cycles and statements for each field. If the platform later consolidates owner payouts, preserve field-level immutable entries and require separate policy approval for pooling/offsets.

### Mandatory field-independence acceptance tests
| ID | Test |
|---|---|
| SD-F01 | One owner creates three independently listed fields and receives three distinct subscription records. |
| SD-F02 | Payment/renewal of field A never activates field B. |
| SD-F03 | Field A expired after grace blocks its new app/manual bookings while field B remains bookable. |
| SD-F04 | Each field has its own first-publication trial and immutable original renewal anchor. |
| SD-F05 | Field subscription overrides, payment proofs, audits and notifications cannot cross field boundaries. |
| SD-F06 | Owner account can view all assigned fields, but an unrelated owner cannot view their data. |
| SD-F07 | Venue-funded promo consent for field A never implicitly consents for field B. |
| SD-F08 | Saha-funded reimbursement, disputes, frozen portions and debts retain booked-field attribution. |
| SD-F09 | Ownership transfer preserves subscription state for transferred field and leaves others untouched. |
| SD-F10 | Backend rejects a child-pitch subscription bypass or attempt to book unsubscribed field under a subscribed sibling. |
| SD-F11 | Different-field settlements do not net funds or debts without separate approved policy. |
| SD-F12 | Iraqi and Turkish fields use correct integer-minor-unit currency and distinct market prices. |

---

# 18. Super Admin and owner dashboard requirements

## 18.1 Owner dashboard
- Subscription status: trial, paid, grace, restricted; end date and days remaining.
- Default/override price, renewal transfer instructions, proof upload, payment review history.
- Upcoming reminders and actions required.
- Promo campaigns eligible for their venue; consent request/acceptance for venue-funded campaigns.
- Promo reimbursements: potential, eligible, frozen, in settlement, paid, overdue, and linked bookings.
- Reimbursement dispute submission with evidence; visible decision.
- Fraud case, sanctions, debt balance, recovery offsets and appeal deadline where applicable.
- Refund/dispute actions remain available even if pitch is suspended.

## 18.2 Super Admin dashboard
- Per-market subscription defaults, per-venue price overrides and audit.
- Venue subscription proof queue: inspect evidence, verify funds, approve/reject.
- Subscription manual day adjustments with mandatory reason.
- Customer promo code creation, scoping, funding selection, activation/deactivation.
- Venue-funded consent tracking.
- Reimbursement eligibility, selective freezes, weekly batch, payout proof, reconciliation and overdue alerts.
- Fraud investigations, sanctions, recoveries, debt adjustments and appeal queue with 14/7-day deadline indicators.
- Audit log of all privileged changes.

# 19. Notifications and scheduled processing

| Event | Recipient | Timing / action |
|---|---|---|
| Subscription expires soon | Owner | 3 days and 1 day before expiry |
| Subscription enters grace | Owner | At expiry |
| Grace ends | Owner | At 3-day grace cutoff; restrict new bookings |
| Subscription proof submitted | Super Admin | Prompt review |
| Subscription proof approved/rejected | Owner | On decision |
| Subscription manually adjusted | Owner, audit | On action |
| Venue-funded promo consent requested | Owner | On creation/scope inclusion |
| Promo activated/deactivated/expired | Relevant owner/admin | On state change |
| Saha reimbursement becomes eligible | Owner dashboard | 24 h after match end if unblocked |
| Weekly settlement prepared | Super Admin | Every 7 days |
| Settlement paid/reconciled | Owner | On verified payout |
| Reimbursement overdue | Super Admin and owner | Repeated escalation and visible due |
| Reimbursement dispute/freeze | Affected owner and Super Admin | On filing/decision |
| Fraud decision | Owner | Immediately with appeal instructions |
| Fraud appeal deadline | Owner | Reminder before 14-day cutoff, cadence OPEN |
| Fraud appeal decision overdue | Super Admin | 7 calendar days after submission |

**DESIGN PROPOSAL:** Transactional outbox + idempotent scheduled jobs; a missed cron must not grant bookings beyond expired subscription grace or release frozen reimbursements. Never use notification delivery as proof of payment or legal notice without validated policy.

# 20. Server operations and data integrity (DESIGN PROPOSAL)

| Operation | Actor | Key guard |
|---|---|---|
| `get_subscription_entitlement` | Owner / booking service | Server-time term and independent restrictions |
| `submit_subscription_proof` | Venue owner | Correct venue, private evidence, duplicate detection |
| `verify_subscription_payment` | Super Admin | Actual funds checked, unique transfer credit, audit |
| `override_subscription_days` | Super Admin | Mandatory reason, previous/new values |
| `create_promo` | Super Admin | Funding party, scope, expiry, financial validation |
| `record_venue_promo_consent` | Venue owner | Correct venue, exact terms version, explicit action |
| `validate_promo` | Booking service | Market/scope/full-payment/one-use checks |
| `consume_promo` | Booking confirmation transaction | Unique confirmed redemption |
| `restore_promo_use` | Eligible cancellation transaction | Still active, valid and applicable |
| `compute_reimbursement_eligibility` | Scheduled backend | Match end + 24 h, no blocking event |
| `freeze_reimbursement` | Super Admin | Specific amount, reason, audit |
| `dispute_reimbursement` | Venue owner | Own venue, reason/evidence |
| `prepare_weekly_settlement` | Privileged backend | Eligible, unfrozen, unpaid, not in another batch |
| `record_reimbursement_payout` | Authorized Saha finance operation | Proof and idempotency; exact operator role OPEN |
| `adjudicate_fraud` | Super Admin | Evidence, reason, affected entries |
| `adjust_fraud_debt` | Super Admin | Old/new values, evidence, audit |
| `submit_fraud_appeal` | Affected venue owner | 14-day deadline, one per decision |
| `decide_fraud_appeal` | Super Admin | Reasoned decision, deadline tracking |

**Required invariants:**
- Unique confirmed promo redemption for each customer/code unless a qualifying restoration event explicitly restores eligibility.
- Each Saha-funded booking reimbursement entitlement linked to exactly one confirmed booking promo snapshot.
- Settlement item cannot be in two active batches or be disbursed twice.
- Payout evidence does not automatically imply verified receipt.
- No settlement of frozen/disputed portion.
- No automatic offset against customer funds.
- Audit financial amounts as integer minor units with explicit currency and version.
- No access to another venue's finance or promo-consent records.

# 21. Concurrency and failure scenarios

1. **Two confirmation requests with same customer/code:** exactly one confirmed redemption; other rejected or idempotently returned.
2. **Promo expires during hold:** apply only an approved expiration-at-confirmation policy; current behavior OPEN.
3. **Super Admin deactivates code after confirmed use:** old booking snapshot preserved.
4. **Owner rejects consent while code activation runs:** no discount on nonconsenting venue.
5. **Two jobs compute same reimbursement:** one entitlement record, not duplicate liabilities.
6. **Complaint arrives during weekly batch:** freeze affected amount before payout finalization, or create explicit recovery/exception if disbursement already occurred.
7. **Admin freezes only part of reimbursement:** unaffected remainder still eligible.
8. **Payment recorded but reconciliation fails:** keep distinct `sent` vs `reconciled` status; retry safely.
9. **Eligible cancellation after payout:** record reversal/debt, not destructive ledger edit.
10. **Fraud debt offset concurrent with payout:** serialize to avoid double offset.
11. **Subscription proof approved twice:** one credited transfer and one term extension.
12. **Grace cutoff cron delayed:** new booking transaction still rejects after grace.
13. **Owner transfers venue ownership:** venue subscription persists unchanged; finance obligations handled by approved transfer rules, not erased.
14. **Super Admin corrects debt:** historical original debt remains visible in audit.
15. **Owner appeal submitted at boundary:** server timestamp and explicit calendar-day policy determine acceptance.

# 22. QA acceptance tests

| ID | Scenario | Expected result |
|---|---|---|
| SUB-T01 | Approved venue first published | One-month free trial starts; no per-pitch subscription |
| SUB-T02 | Venue has 5 pitches | One subscription invoice only |
| SUB-T03 | Different Iraq/Türkiye venue | IQD/TRY market defaults applied independently |
| SUB-T04 | Field-specific override set | Applicable future charge uses override, audit recorded |
| SUB-T05 | Owner uploads subscription proof | Pending; not auto-activated |
| SUB-T06 | Owner attempts to approve own proof | Forbidden |
| SUB-T07 | Super Admin verifies and approves | One credited payment, anchored renewal, audit |
| SUB-T08 | Same proof approved twice | No double extension |
| SUB-T09 | 3/1-day reminder boundary | Notifications queued once per intended event |
| SUB-T10 | Within 3-day grace | New bookings allowed unless other restriction |
| SUB-T11 | Grace expired | New app/manual bookings blocked; existing refunds accessible |
| SUB-T12 | Renewal 2 days late | Next expiry anchored to previous expiry |
| SUB-T13 | Super Admin adjusts days | Reason required; old/new recorded |
| PRO-T01 | Venue owner tries to create promo | Forbidden |
| PRO-T02 | 50% deposit with code | Code removed, original price shown |
| PRO-T03 | 100% payment with valid code | Discount applied; positive payable total |
| PRO-T04 | Discount would make total zero | Reject |
| PRO-T05 | Second code on booking | Reject stacking |
| PRO-T06 | Code outside selected city/venue/pitch | Reject |
| PRO-T07 | Code expired | Reject new use under approved expiry policy |
| PRO-T08 | Code entered on hold but never confirmed | No redemption consumed |
| PRO-T09 | Confirmed booking | Exactly one customer/code redemption consumed |
| PRO-T10 | Second booking with same customer/code | Reject unless prior use restored |
| PRO-T11 | Refund-eligible cancellation and code still valid | Restore one-use eligibility |
| PRO-T12 | Nonrefundable cancellation | Do not restore |
| PRO-T13 | Code deactivated after confirmation | Existing discount unchanged |
| PRO-T14 | Modify funding/discount after first confirmed use | Forbidden |
| PRO-T15 | Venue-funded campaign without owner consent | Not usable for that venue |
| PRO-T16 | Venue-funded discounted booking | No Saha reimbursement entry |
| REI-T01 | Saha-funded match ends | Reimbursement not eligible immediately |
| REI-T02 | 24h after match, no disputes/refunds | Eligible for next 7-day settlement |
| REI-T03 | Customer dispute exists | Only linked booking reimbursement frozen |
| REI-T04 | Owner disputes 30 of 100 units | 30 frozen; 70 eligible |
| REI-T05 | Super Admin freezes suspicious amount | Reason/audit; unrelated amounts unaffected |
| REI-T06 | Weekly settlement job retried | No duplicate batch item or payout |
| REI-T07 | Refund-eligible cancellation before payout | Cancel potential reimbursement |
| REI-T08 | Refund-eligible cancellation after payout | Record recoverable venue debt |
| REI-T09 | Saha reimbursement overdue | Owner visibility + internal escalation, no auto campaign shutdown |
| FRD-T01 | Fraud proven | Fraudulent liability cancelled, paid portion recoverable |
| FRD-T02 | Fraud debt offset | Only future Saha reimbursement, never customer funds |
| FRD-T03 | Super Admin reduces/waives debt | Evidence, old/new amounts, audit |
| FRD-T04 | Owner files appeal within 14 calendar days | Accept first formal appeal |
| FRD-T05 | Owner files second formal appeal same decision | Reject second formal appeal |
| FRD-T06 | Appeal pending | Sanctions remain unless admin modifies |
| FRD-T07 | No admin decision after 7 calendar days | Alert/escalate; no auto acceptance |
| FRD-T08 | New evidence after closed appeal | Admin may correct documented factual error |

# 23. Open decisions and external dependencies

**The following are NOT approved and MUST NOT be invented by Codex:**

| ID | Priority | Question / dependency | Owner |
|---|---|---|---|
| OPEN-SD-01 | P0 | Exact default monthly subscription prices in IQD and TRY | Founder |
| OPEN-SD-02 | P0 | Saha subscription receiving account(s), supported local channels, taxes/invoices | Operations/Legal |
| OPEN-SD-03 | P0 | Legal/accounting requirements for subscription, promotional funding and reimbursements in both markets | Legal/Finance |
| OPEN-SD-04 | P1 | Actual weekly reimbursement payout method, recipient verification and reconciliation | Operations/Finance |
| OPEN-SD-05 | P1 | Consent expiry/withdrawal and partial-scope activation for venue-funded codes | Founder |
| OPEN-SD-06 | P1 | Promo treatment when confirmed booking is rescheduled and price changes | Founder |
| OPEN-SD-07 | P1 | Promo expiry during pending hold/receipt review | Founder |
| OPEN-SD-08 | P1 | Percentage/fixed discount rounding and deposit rounding rules for IQD/TRY | Finance/Product |
| OPEN-SD-09 | P1 | Subscription renewal arithmetic for month-end dates and very late renewal | Founder/Finance |
| OPEN-SD-10 | P1 | Settlement 7-day cycle anchor/time zone, minimum payout and disbursement authorization | Operations/Finance |
| OPEN-SD-11 | P1 | Calendar-day deadline timezone and deemed-notification rules for fraud appeals | Legal/Product |
| OPEN-SD-12 | P1 | Reimbursement eligibility on nonrefundable cancellations, partial refunds and exceptional disputes | Founder |
| OPEN-SD-13 | P2 | Additional reminder cadence and notification fallback | Operations |
| OPEN-SD-14 | P1 | Whether financial price changes take effect immediately or next subscription term | Founder |

These must be tracked in `14_PENDING_DECISIONS.md`, with owners and release-blocking status. Decisions already approved in Q01–Q52 should not be re-asked.

# 24. Founder review and approval

- [ ] Subscription is per independent football field, with market default + optional field override.
- [ ] Trial, reminders, 3-day grace and anchored renewals are accurate.
- [ ] Super Admin alone verifies subscription funds.
- [ ] Promo codes are customer-only, full-payment-only and created by Super Admin.
- [ ] Venue-funded campaigns require explicit owner consent.
- [ ] Saha-funded reimbursements mature 24h after match and settle every 7 days.
- [ ] Disputes freeze only affected amounts; overdue Saha payouts do not auto-suspend promos.
- [ ] Fraud debt, offsets and appeal 14/7-day deadlines are accurate.
- [ ] Open items are correctly marked and no unapproved policy is silently asserted.
- [ ] Founder approves this document or requests edits.

**End of draft — `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`.**
