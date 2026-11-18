# SAHA — 05_BOOKING_AND_PAYMENT_ENGINE.md
## Booking, Holds, Transfers, Rescheduling, Cancellations, Refunds & Disputes

**Status:** DRAFT — awaiting founder review (not yet approved)  
**Version:** 1.0 | **Date:** 2026-11-17  
**Language:** English  
**Product:** Saha (Iraq / Türkiye)  
**Depends on:** Approved `00_MASTER_PROJECT_CONTEXT.md` and `01_PRODUCT_REQUIREMENTS.md`  
**Next related documents:** `07_DATABASE_AND_BACKEND.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`

> **Implementation directive to Codex:** Do not turn a draft proposal into an approved business rule. In this document, **APPROVED** identifies decisions previously accepted by the founder; **DESIGN PROPOSAL** identifies suggested engineering implementation, subject to architecture review; **OPEN** identifies questions that must not be guessed. Payment proofs are not equivalent to receipt of money. The booking calendar and financial ledgers must remain safe under concurrency and retries.

---

# 1. Purpose and scope

Specify the business invariants, state transitions, time limits, authority boundaries, exception paths, events and acceptance tests for:

1. Searching bookable times and creating temporary holds.
2. Choosing direct-to-venue payment destinations and payment amounts.
3. Uploading and reviewing transfer receipts.
4. Expiring holds, replacing rejected receipts, and handling late-arriving transfers.
5. Creating manual bookings in the same calendar.
6. Confirming, rescheduling, cancelling and completing bookings.
7. Determining refund eligibility, tracking installments, disputes and evidence.
8. Handling safety incidents, restrictions and administrator interventions.

**Out of scope:** Saha subscription payment verification, customer promo reimbursement settlement, full SQL/RLS design and detailed screen design. These have their own files. This engine must integrate with promo code rules in `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`.

# 2. Non-negotiable approved business invariants

| ID | Invariant | Status |
|---|---|---|
| INV-01 | Customer booking money goes directly to the venue owner, never automatically through Saha. | APPROVED |
| INV-02 | Customer may choose **50% deposit or 100% upfront**, not arbitrary partial deposit. | APPROVED |
| INV-03 | Receipt upload does **not** prove funds arrived; owner must verify actual funds before confirmation. | APPROVED |
| INV-04 | One pitch cannot have overlapping confirmed bookings, live temporary holds, manual bookings or reserved reschedule candidates. | APPROVED principle |
| INV-05 | Customer may browse without login; OTP verification is required to complete a booking. | APPROVED |
| INV-06 | Bookable durations are contiguous **1, 2 or 3 hours**, aligned to whole-hour starts; no buffer. | APPROVED |
| INV-07 | Bookable horizon is **14 days**, with minimum **30 minutes** before start. | APPROVED |
| INV-08 | Initial hold lasts **15 min** when match start is more than 60 min away; **5 min** when match starts in 30–60 min. | APPROVED |
| INV-09 | Initial hold is protected beyond initial deadline only when the receipt upload is successfully registered by the server before deadline. | APPROVED |
| INV-10 | After owner rejects receipt, protect slot for **30 min** for replacement; then cancel/release if none uploaded. | APPROVED |
| INV-11 | One active initial hold per customer; 3 expired holds in rolling 24 h cause 24 h hold-creation restriction, with reasoned Super Admin override. | APPROVED |
| INV-12 | Cancellation at least **3 hours** before start qualifies for full refund of **actual amount paid**; later cancellation generally nonrefundable except approved exceptions. | APPROVED |
| INV-13 | At most one **successful** reschedule per booking; one active request; request at least 3 h before original start; owner response window **30 min**. | APPROVED |
| INV-14 | Original booking remains protected until new time is approved; failed/expired reschedule cannot silently remove it. | APPROVED |
| INV-15 | Owner cannot unilaterally cancel confirmed paid app booking; admin-mediated exception with reason, customer notice and audit. | APPROVED |
| INV-16 | Refund proof is not customer confirmation of receipt; 48 h customer silence never auto-confirms refund. | APPROVED |
| INV-17 | Owner must execute approved/verified refund within **24 h**; noncompliance may block new bookings on affected pitch, not unrelated pitches. | APPROVED |
| INV-18 | Unsafe/unusable pitch incident requires evidence and Super Admin review; affected future bookings may be cancelled and refunded. | APPROVED |
| INV-19 | Customer promo code only eligible for **100% upfront** and one code per booking; discount cannot make payable total zero. | APPROVED |
| INV-20 | All monetary changes, privileged overrides, cancellations and disputes require durable audit. | APPROVED |

# 3. Terminology and core records

- **Venue:** Subscribed business containing one or more pitches.
- **Pitch:** Independently bookable playing field.
- **Slot:** Half-open time interval `[start_at, end_at)` in UTC. Adjacent bookings that share an endpoint are allowed.
- **Hold:** Exclusive temporary reservation that has not yet been confirmed.
- **Initial hold:** Hold before successful timely receipt upload.
- **Receipt review hold:** Protected reservation after timely receipt upload, pending actual-funds verification.
- **Receipt retry window:** Protected reservation after rejection, allowing a replacement receipt for 30 minutes.
- **Confirmed booking:** Owner has verified sufficient actual funds and accepted the booking.
- **Manual booking:** Venue-created booking from offline phone/walk-in/other channel; same calendar collision rules.
- **Payment destination:** Owner receiving account/wallet, selected by customer.
- **Destination snapshot:** Immutable record of selected transfer details at hold creation.
- **Customer transfer:** Evidence and verified money amount related to a booking; multiple attempts may exist.
- **Late-transfer case:** Financial case for money reportedly transferred after original hold expired; does not reserve a slot.
- **Refund case:** A claim/obligation to return actual money paid, with installment tracking.
- **Dispute:** Contested transfer, refund, cancellation or related outcome, adjudicated by Super Admin.

**DESIGN PROPOSAL:** Use distinct `booking`, `hold`, `transfer`, `receipt`, `reschedule_request`, `refund_case`, `refund_installment`, `dispute`, `restriction` and `audit_event` entities. Do not store all statuses in one field.

# 4. Time, currency and money rules

## 4.1 Clock and timezone
- Use authoritative server time for all cutoff calculations.
- Store instants as UTC timestamps; present pitch-local time in venue's IANA timezone.
- For Iraq use IQD; for Türkiye use TRY. No currency conversion in the booking engine.
- Match cutoff comparisons use the **scheduled start instant** of the relevant confirmed booking.
- A hold deadline is immutable once created; do not extend it merely because client clock, network or app changed.

## 4.2 Pricing snapshot
**APPROVED:** Pitch has a configured fixed hourly price. Booking duration is 1–3 hours. Changes to pitch price must not change already confirmed bookings.

**DESIGN PROPOSAL:** At hold creation, persist `hourly_price`, `duration_hours`, `original_total`, `discount_amount`, `payable_total`, `payment_choice`, `required_upfront`, `currency`, `pitch_id`, `start_at`, `end_at`, `payment_destination_snapshot_id`, `price_version`, and eligible promo snapshot. For a 50% deposit, compute `required_upfront = payable_total × 0.5` with market-specific integer-minor-unit rounding; for 100%, `required_upfront = payable_total`. **OPEN:** Precise rounding conventions for odd IQD amounts and other edge cases; settle before production.

**APPROVED:** No arbitrary partial deposit. If customer switches from discounted 100% payment to 50%, remove promo, restore original price and explain the change before proceeding. Promo is consumed only upon confirmed booking.

## 4.3 Financial separations
- `amount_requested` is not `amount_verified`.
- `amount_claimed_in_receipt` is not `amount_received`.
- `amount_paid_by_customer` is not `refund_paid`.
- `refund_due` must not exceed the actual verified customer payment, after subtracting prior verified refunds.
- No customer money may be offset against Saha promo reimbursement fraud debts.
- Do not mark booking `fully_paid` if only deposit verified; distinguish **booking confirmed** from **full price settled**.

# 5. Booking and payment state machines

## 5.1 Booking lifecycle — proposed internal representation

| State | Meaning | Slot reserved? |
|---|---|---|
| `HOLD_AWAITING_RECEIPT` | Initial hold, deadline active. | Yes |
| `HOLD_RECEIPT_UNDER_REVIEW` | Timely receipt registered; owner must verify actual funds. | Yes |
| `HOLD_RECEIPT_REJECTED_RETRY` | Receipt rejected; 30-minute replacement deadline. | Yes |
| `HOLD_UNDERPAYMENT` | Owner verified insufficient funds; awaiting remainder. | Yes, while authorized resolution is pending |
| `CONFIRMED` | Required funds verified; booking accepted. | Yes |
| `CANCELLED` | Booking cancelled with reason and financial disposition. | No, except separate protected refund workflows |
| `COMPLETED` | Match time ended; booking considered completed. | Past interval |
| `EXPIRED` | Initial hold or receipt-retry deadline elapsed. | No |
| `ADMIN_CANCELLED` | Admin-authorized cancellation with evidence/reason. | No |
| `NO_SHOW` | **Optional display/event annotation**, not a replacement for completion. | Past interval |

**DESIGN PROPOSAL:** Store hold states separately from booking lifecycle (`booking_holds` + `bookings`) to avoid ambiguous `EXPIRED` confirmed bookings. Table above is a *conceptual combined view*, not mandated SQL enum.

**OPEN — material:** The exact timeout for an underpayment correction while slot remains protected has not been approved. **Do not create an indefinite hold** or silently apply the 30-minute rejected-receipt rule to underpayment. Block implementation of this transition pending founder decision.

## 5.2 Transfer verification states

| State | Meaning |
|---|---|
| `AWAITING_PROOF` | No timely proof registered. |
| `PROOF_SUBMITTED` | Receipt stored privately; actual transfer unverified. |
| `REJECTED` | Owner rejected proof with reason; replacement window opened. |
| `VERIFIED_PARTIAL` | Actual funds verified but less than required amount. |
| `VERIFIED_REQUIRED` | Required upfront amount verified. |
| `OVERPAID` | Actual verified funds exceed required upfront/total; excess reconciliation needed. |
| `DISPUTED` | Customer contests owner's verification or nonreceipt. |

**DESIGN PROPOSAL:** `verified_received_amount` should be an append-only sum of verified transfer ledger entries, not a field set from customer-submitted proof.

## 5.3 Refund case states

`REQUESTED` → `ELIGIBILITY_REVIEW` → (`APPROVED` | `DENIED`) → `AWAITING_OWNER_PAYMENT` → `PARTIALLY_PAID` → `OWNER_MARKED_PAID` → (`CUSTOMER_CONFIRMED` | `CUSTOMER_DISPUTED`) → `RESOLVED`.

Additional exceptional states: `ESCALATED`, `ADMIN_ADJUDICATED`, `CLOSED`. These are **DESIGN PROPOSAL** names; use separate adjudication and payment substatus if needed. `OWNER_MARKED_PAID` must never mean customer has confirmed funds.

## 5.4 Transition matrix (authoritative business intent)

| From → To | Trigger / actor | Guard | Audit / side effect |
|---|---|---|---|
| Available → Initial hold | Verified customer | Lead time, duration, subscription/restriction and no collision; 1 active hold rule | Price/destination snapshot, expiry, operation ID |
| Initial hold → Receipt review | Customer receipt registered | Server receives full upload before deadline | Keep interval reserved; notify owner |
| Initial hold → Expired | Scheduled job or next transaction | Deadline elapsed; no timely registered receipt | Release interval; count expiry toward abuse restriction |
| Receipt review → Retry | Owner rejects | Reason mandatory | 30-min deadline, customer notification |
| Retry → Receipt review | Customer submits replacement | Server receipt time before retry deadline | Keep reserved; append receipt history |
| Retry → Expired | Scheduled job | Deadline elapsed without replacement | Release interval; financial case if money reportedly sent |
| Receipt review → Confirmed | Owner verifies actual receipt | Verified amount >= required upfront; authorized owner | Immutable verification event; notify customer |
| Receipt review → Underpayment | Owner verifies partial | Verified amount below required upfront | Request difference; retain audit; timeout OPEN |
| Confirmed → Cancelled | Customer / Super Admin | Policy and permissions satisfied | Refund eligibility snapshot; notify; free future slot |
| Confirmed → Confirmed with new time | Owner approves reschedule | Request valid, new slot reserved, money delta reconciled | Atomic switch; count 1 successful reschedule |
| Confirmed → Completed | Server event | Match end reached | Enable eligible review; notify after 1 h |
| Confirmed → Admin-cancelled | Super Admin | Approved emergency or exceptional case | Reason, refund workflow, notifications |

**No transition:** receipt upload → confirmed without verified funds; expired hold → confirmed; owner directly → cancel paid confirmed booking; refund proof → customer confirmed without customer action.

# 6. Availability and atomic hold creation

## 6.1 Eligibility checks — APPROVED
Before issuing a hold:
1. Customer phone verified through OTP.
2. Venue and pitch approved, published and available for booking.
3. Venue subscription not beyond grace; pitch/venue not restricted from new bookings.
4. Time is in configured opening hours and not blocked.
5. Start aligned to whole hour; duration 1–3 consecutive hours.
6. Start at least 30 minutes from authoritative current time, and within 14-day horizon.
7. No overlapping live hold, confirmed app booking, manual booking or pending reschedule candidate.
8. Customer has no other active initial hold and no active hold-abuse restriction.
9. Transfer destination enabled at hold creation and selected from venue-owned configured destinations.

## 6.2 Transaction boundary — DESIGN PROPOSAL
`create_booking_hold(customer_id, pitch_id, start_at, duration, payment_choice, promo_code?, destination_id, idempotency_key)` executes server-side:

1. Authenticate/authorize and validate input.
2. Lock relevant pitch calendar interval or use a database-level exclusion constraint on active time claims.
3. Validate all rules inside transaction.
4. Compute price and immutable payment destination snapshot.
5. Insert hold and associated **time claim** atomically.
6. Commit, return hold ID, server timestamp and deadline.
7. Enqueue notification asynchronously after commit.

**Never** do “check available → separate insert” in two independent client calls. A `SELECT` alone without a locking/exclusion strategy is not sufficient.

**Recommended DB model:** A single canonical `pitch_time_claims` table with `(pitch_id, tstzrange(start_at,end_at,'[)'))` and an exclusion constraint for active claims. When a claim is released, transition it out of the active constraint or remove the active claim while retaining immutable history. Reschedule candidates also acquire time claims. Confirmed booking conversion changes claim ownership without releasing it between transactions.

## 6.3 Hold abuse
- Count expired initial holds in rolling 24 h. On third expiry, block new initial holds for 24 h.
- Restriction is account-based, server-side, and audited.
- Super Admin can lift/override with recorded reason.
- **OPEN:** Whether retry-window expiry counts as an “expired hold” for the three-expiry restriction; safest default is not to silently decide.

# 7. Receipt submission and owner review

## 7.1 Receipt upload
- Receipt image/file stored in private Supabase Storage with strict access.
- Save content metadata, uploader, server `received_at`, related hold, transfer method and operation ID.
- Upload considered on time **only if complete and registered** before hold/retry deadline; a started-but-unfinished upload does not extend time.
- Network retry: query operation status by idempotency key first. If no completed registration before deadline, reject as late.
- Original receipt never overwritten; replacement creates a new record and links to earlier attempt.

## 7.2 Owner decision
Owner sees selected payment destination snapshot, amount due, customer-submitted receipt, transfer reference, and booking details. Owner checks real account/wallet receipt **outside Saha**, then:

- **Approve** only when verified actual funds meet upfront requirement.
- **Reject** proof with a mandatory reason; opens 30-minute retry window.
- **Mark partial** when verified amount is insufficient; request difference and do not confirm.
- **Record overpayment** and reconcile excess against outstanding booking balance or return amount beyond total price.

Every action records actor, venue, amount, evidence, timestamp and reason where required.

## 7.3 Escalation
Escalate unreviewed receipts at **earlier of**:
- 30 minutes after receipt upload, or
- 60 minutes before match start.

If uploaded with less than 60 minutes to match, escalate immediately. Send owner reminders and Super Admin alert. **Never auto-confirm** because a review timer elapsed.

**DESIGN PROPOSAL:** Keep `review_escalated_at` to avoid duplicate escalations. Further reminder cadence is `[OPEN]`.

# 8. Transfer destinations and evidence

## 8.1 Destination setup
- Türkiye: owner IBAN and beneficiary information.
- Iraq: multiple supported direct bank/wallet transfer methods, configured by Super Admin and selected by owner.
- Owner may have multiple enabled destinations; customer chooses exactly one.
- Adding/editing sensitive destination fields requires fresh owner OTP.
- No Super Admin preapproval for owner destination edits; existing booking snapshot remains unchanged.

## 8.2 Snapshot and reconciliation
At hold creation save destination ID, method, display account details, beneficiary and method-specific instructions in immutable snapshot. Customer receipt references this snapshot; if owner later disables/changes destination, the old snapshot remains for dispute resolution.

**OPEN:** Iraqi payment-provider catalog and per-method data validation; do not invent bank fields or assume a provider API.

# 9. Late-transfer financial cases

## 9.1 Trigger
A customer claims to have transferred funds but the initial hold expired before a timely receipt registration, or money is received only after release.

## 9.2 Mandatory behavior — APPROVED
1. **Do not** reactivate expired hold or retroactively confirm original slot.
2. The slot remains available for other customers.
3. Open separate financial case linked to old hold, with customer evidence.
4. Owner verifies whether money actually arrived and responds within **24 h** of case creation.
5. If money arrived, resolve via verified refund, or a **new** booking if a suitable slot is still available **and customer consents**.
6. If owner denies receipt, customer can dispute and add timestamped evidence.
7. At 24 h without response, escalate to Super Admin; do not auto-close.
8. Admin adjudication records reason, evidence, outcome and notice.

**DESIGN PROPOSAL:** `late_transfer_cases` have distinct financial case ID, `original_hold_id`, `claimed_amount`, `verified_amount`, evidence list, response deadline and adjudication. A new booking gets a new ID; never mutate expired hold into confirmed.

# 10. Manual bookings

- Owner can enter bookings received by phone, WhatsApp or in person.
- Manual booking occupies the same pitch/time claim system as app holds and confirmed bookings.
- Owner cannot create manual booking over active app hold, app booking, reschedule candidate or another manual booking.
- Manual bookings have an origin/channel flag and owner-entered customer/contact details only where necessary.
- Manual booking creation/change/cancellation is audited.
- Subscription/restriction rules that block **new** bookings must apply to manual bookings as well, or they can be bypassed.

**OPEN:** Detailed manual-booking payment handling and cancellation policies (do not automatically apply app transfer/refund workflow to offline payments without founder approval).

# 11. Customer cancellation

## 11.1 Eligibility — APPROVED
- Customer cancellation request **>= 3 hours before original scheduled start**: full refund of **actual verified amount paid**.
- Customer cancellation request **< 3 hours before start**: normally no refund, unless exception approved by Super Admin.
- For 50% deposit, refund the amount actually received (e.g., deposit), **not** the full booking price.
- For 100% payment with discount, refund the **actual discounted amount paid**, not undiscounted price.
- Cancellation creates a financial disposition even if slot is released immediately.

## 11.2 Proposed implementation
- Record server timestamp of cancellation request; use it to determine cutoff, even if later review occurs after cutoff.
- Record reason, policy version, eligibility, original booking price, actual verified payments, refund due, and any promo effects.
- Notify owner and customer.
- On eligible cancellation, create refund case, while release of future time claim is performed transactionally.
- For ineligible cancellation, mark `refund_due=0` unless an admin exception grants an amount.

**OPEN:** If a request is submitted exactly at the 3-hour boundary, use `>=` (explicitly specified); if it is created on a client offline and delivered later, server receipt time controls unless a separately approved offline policy exists.

# 12. Rescheduling

## 12.1 Approved rules
- Customer may have **one successful reschedule** for a booking.
- Only **one active reschedule request** at a time.
- Request must be made at least **3 hours before original start**.
- Owner has **30 minutes** to accept/reject proposed slot.
- Original confirmed slot remains reserved until successful reschedule.
- Proposed slot must be available and reserved provisionally, preventing other bookings.
- If rejected, expired or unsuccessful, original booking remains unchanged.
- Difference in price must be reconciled as applicable, with verified transfer/refund evidence.

## 12.2 Atomic transition — DESIGN PROPOSAL
1. Create request with original booking snapshot and proposed new interval.
2. Acquire a second temporary time claim for proposed interval for 30 minutes.
3. Notify owner.
4. On owner approval, validate request still active, candidate claim still valid and all money-related prerequisites satisfied.
5. In **one transaction**, update booking start/end/price snapshot, move canonical claim to proposed interval, release original claim, close request and increment successful-reschedule count.
6. On reject/expiry, release only candidate claim; original remains.

**OPEN — material:** How long to hold proposed slot if price difference requires a new transfer, and whether owner approval is provisional pending verification. Do not treat approval as paid confirmation.

**OPEN — material:** Coupon behavior on a discounted booking when reschedule changes price; do not reapply code silently.

# 13. Refunds and customer confirmation

## 13.1 Sources of refund obligation
- Eligible customer cancellation.
- Super Admin-approved cancellation of confirmed paid booking.
- Unsafe/unusable pitch cancellation.
- Verified overpayment above booking total.
- Verified late-transfer case where no new booking is agreed.
- Any other Super Admin-approved exception with documented reason.

## 13.2 Workflow — APPROVED
1. Create refund case with original booking/financial case and reason.
2. Determine amount based on **verified money actually received**, minus already refunded amount.
3. Owner sends money directly to customer and uploads proof; partial installments permitted.
4. Each installment records amount, currency, destination, proof, owner, time and customer confirmation/dispute.
5. Customer explicitly confirms receipt or disputes it.
6. If customer remains silent **48 hours**, send reminders/escalate; **do not auto-confirm**.
7. Super Admin reviews evidence and can adjudicate disputes.
8. Owner must complete approved refund within **24 hours** after verified/approved refund obligation; overdue cases escalate and may restrict **new bookings for affected pitch only**.
9. Owner can process refunds, upload proof and respond to disputes **even while pitch is suspended**.

## 13.3 Refund math
**DESIGN PROPOSAL:**
`verified_customer_paid = sum(verified incoming transfers related to case)`
`verified_refunded = sum(refund installments with verified completion)`
`remaining_refund_due = max(0, approved_refund_total - verified_refunded)`

Never double-count a refund installment solely because the owner uploaded the same proof twice. A claimed installment pending customer confirmation remains a distinct pending status.

**OPEN:** Exact legal/payment operational mechanism for independently proving refund receipt when customer disputes owner proof. Super Admin adjudicates; do not automatically mark received based only on owner upload.

# 14. Refund-only chat and disputes

- A limited chat thread is opened only in connection with an active refund case; not a general customer-owner messenger in MVP.
- Messages, attachments and timestamps are preserved with appropriate access controls.
- Super Admin can review a dispute, request evidence, decide outcome and document reasoning.
- Disputes about customer transfer nonreceipt, refund nonreceipt, unsafe-pitch claims and related financial cases must be linked to their underlying records.
- Evidence may be images/PDF, transfer reference, amount, date and notes. Preserve originals; additions timestamped.
- No automatic closure because customer is silent.
- Admin actions that alter financial obligation require a recorded reason and audit event.

# 15. Unsafe pitch, emergency cancellation and restrictions

## 15.1 Safety incident
- Owner reports unusable/unsafe pitch with evidence.
- Super Admin reviews and may mark pitch unsafe.
- Existing confirmed future bookings affected by genuine safety issue may be cancelled by Super Admin and qualify for full refund of actual paid amount.
- Owner must complete resulting approved refund within **24 h**.
- Customer is notified with reason, amount and refund status.
- False emergency claims may trigger penalties, with evidence, audit and appeal.

## 15.2 Distinguish restriction types
| Restriction | New bookings | Existing confirmed bookings | Owner refund actions |
|---|---|---|---|
| Subscription beyond grace | Block new app/manual bookings | Preserve | Allow |
| Pitch-specific refund noncompliance | Block affected pitch only | Preserve unless separately adjudicated | Allow |
| Administrative/financial pitch suspension | Block affected pitch only | Preserve | Allow |
| Unsafe/unusable pitch | Block affected pitch | Super Admin may cancel affected future bookings | Allow |
| Venue-wide admin suspension | Block relevant new bookings | Follow explicit admin safety/financial decision | Allow financial remediation |

A suspended pitch cannot have ordinary pitch information edited by owner, but can still be viewed and used for refund/dispute resolution.

# 16. Notifications and deadlines

| Event | Customer | Owner | Super Admin |
|---|---|---|---|
| Hold created | Countdown and payment instructions | Optional operational view | — |
| Receipt timely submitted | Under-review status | Dashboard/Web Push | — |
| Receipt rejected | Reason + 30-min retry countdown | Recorded | — |
| Receipt review overdue | Under-review status | Reminder | Escalate at earlier 30 min post-upload / 60 min pre-match |
| Booking confirmed | Confirmation + pitch/contact/map | Confirmed status | — |
| Initial/retry hold expired | Expiration notice | Slot freed | Abuse threshold if reached |
| Reschedule requested | Pending status | Action required within 30 min | Escalation if dispute |
| Reschedule approved/rejected | Updated booking or original retained | Status | — |
| Cancellation/refund | Amount and case status | Action + deadline | Overdue/disputed escalation |
| Customer refund dispute | Case status | Response requested | Evidence review |
| Unsafe pitch | Cancellation/refund and safety reason | Incident status | Approval/review |
| Booking completed | Review invitation 1 h later | Completed | — |

**APPROVED:** Customer mobile Push/in-app, owner dashboard/Web Push, Super Admin dashboard/Web Push/email for important cases. SMS used for OTP.

**DESIGN PROPOSAL:** Use an outbox and idempotent notification delivery. Delivery failure must never change booking/payment state.

# 17. Server-side commands and access (DESIGN PROPOSAL)

These are *illustrative operations*, not approved API signatures:

| Command | Allowed actor | Important guards |
|---|---|---|
| `get_availability` | Public | Market, approved venue, published pitch |
| `create_hold` | OTP-verified customer | Calendar lock, 30-min lead, 14-day horizon, abuse checks |
| `submit_receipt` | Booking customer | Correct hold, registered before deadline, private evidence |
| `review_receipt` | Owning venue admin | Correct venue, verified actual funds, reason for rejection |
| `report_late_transfer` | Booking customer | Expired hold, immutable evidence |
| `resolve_late_transfer` | Venue admin / Super Admin | Evidence, 24-h response, consent for new booking |
| `create_manual_booking` | Owning venue admin | Same calendar conflicts and new-booking restrictions |
| `request_reschedule` | Booking customer | >=3 h, 1 active request, candidate time claim |
| `decide_reschedule` | Owning venue admin | 30-min deadline, funds/price delta safeguards |
| `cancel_booking` | Customer / authorized Super Admin | Time policy, reason, refund computation |
| `record_refund_installment` | Owning venue admin | Refund case, max remaining, proof |
| `confirm_refund_receipt` | Customer | Explicit confirmation of installment/case |
| `dispute_refund` | Customer | Evidence and case ownership |
| `adjudicate_dispute` | Super Admin | Recorded reason and evidence |
| `report_unsafe_pitch` | Owning venue admin | Evidence |
| `resolve_unsafe_pitch` | Super Admin | Reason, impacted bookings and refund obligations |

**DESIGN PROPOSAL:** Each mutation returns `operation_id`, `resource_id`, authoritative status and timestamps. Use idempotency keys on any retried mutation.

# 18. Concurrency, security and failure recovery

1. **Time claim exclusivity:** DB-level exclusion/transaction lock; no client-side-only availability validation.
2. **Idempotency:** Unique operation key scoped to actor/action; same request yields same result. Do not create duplicate bookings, receipts, approvals or refund installments.
3. **Retries:** After network timeout, client queries operation status before retrying; never assumes failure or success.
4. **Deadline processing:** Scheduled expiry job is a cleanup mechanism; **every read/write transaction must also treat expired holds as inactive**, so late cron execution cannot block slots indefinitely.
5. **Race: receipt vs expiry:** server commit/registration timestamp determines outcome; only one transition wins.
6. **Race: owner approve vs reject:** compare-and-set/row lock ensures exactly one terminal decision per receipt attempt.
7. **Race: reschedule vs another booking:** candidate claim must be exclusive and released on timeout.
8. **Authorization:** Customers can access only own booking/evidence; venue admin only assigned venue; Super Admin privileged. Private Storage, signed short-lived URLs as appropriate.
9. **Audit:** Record actor, role, event, old/new status, reason, related resource IDs, operation ID and server timestamp. Financial ledger changes append-only.
10. **Data integrity:** Foreign keys, amount nonnegativity, immutable payment destination snapshots, exact market currency, verified transaction references.
11. **Privacy:** Minimize phone/account data in logs and notifications; avoid public receipt URLs.
12. **Observability:** Track expired holds, duplicate attempt rate, payment-review backlog, refunds overdue, disputed cases and calendar-conflict rejections.

# 19. Acceptance scenarios for Codex / QA

| Test ID | Scenario | Expected outcome |
|---|---|---|
| AT-01 | Two customers create hold for same pitch/time concurrently | Exactly one succeeds; no overlapping claims |
| AT-02 | Two-hour hold overlaps second hour of another booking | Reject overlapping hold |
| AT-03 | Adjacent bookings `[18,19)` and `[19,20)` | Both allowed |
| AT-04 | Start 29m59s from server now | Reject |
| AT-05 | Start exactly 30m away, on whole-hour boundary | Allow if all other guards pass; 5-min hold |
| AT-06 | Start 60m away | 5-min hold |
| AT-07 | Start 60m01s away | 15-min hold |
| AT-08 | Receipt upload started before deadline, registered after | Initial hold expires; no automatic reservation |
| AT-09 | Receipt registered before deadline, owner takes longer than 15m | Slot remains reserved, escalations sent |
| AT-10 | Owner rejects receipt; replacement uploaded within 30m | Review resumes; same slot protected |
| AT-11 | Owner rejects receipt; no replacement in 30m | Cancel/release |
| AT-12 | Receipt upload but owner never verifies money | Never confirm automatically |
| AT-13 | Customer 3 expired initial holds within rolling 24h | 24-h hold block, override audited |
| AT-14 | Customer chooses 50% deposit with promo code | Promo removed; original price restored |
| AT-15 | Customer chooses 100% and promo reduces payable to zero | Reject code/booking combination |
| AT-16 | Underpayment verified | No booking confirmation; request difference; timeout OPEN |
| AT-17 | Customer transfers after expired hold | Separate late-transfer case; no retroactive confirmation |
| AT-18 | Owner doesn't answer late-transfer case for 24h | Escalate Super Admin; do not close |
| AT-19 | Manual booking collides with app hold | Reject manual booking |
| AT-20 | Owner price changes after confirmation | Confirmed booking price unchanged |
| AT-21 | Customer cancels exactly 3h before start | Refund eligible |
| AT-22 | Customer cancels 2h59m before start | No automatic refund absent approved exception |
| AT-23 | 50% deposit customer cancels eligible booking | Refund actual deposit, not total price |
| AT-24 | 100% discounted booking cancelled eligible | Refund actual discounted amount; coordinate promo reversal |
| AT-25 | Owner attempts direct paid confirmed booking cancellation | Deny; require Super Admin-mediated flow |
| AT-26 | Reschedule request at >=3h, candidate available | Candidate held 30m, original still held |
| AT-27 | Reschedule rejected/expired | Original booking unchanged; candidate released |
| AT-28 | Second successful reschedule attempt | Reject |
| AT-29 | Refund proof uploaded; customer silent 48h | No automatic confirmation; escalate |
| AT-30 | Duplicate refund installment request retried | Exactly one installment recorded |
| AT-31 | Pitch restricted for overdue refund | New bookings blocked for that pitch; refunds still accessible |
| AT-32 | Other pitch in same venue not restricted | Booking remains available if otherwise eligible |
| AT-33 | Unsafe pitch incident approved | Affected bookings handled via admin cancellation/refund; no silent cancellation |
| AT-34 | Unauthorized owner requests another venue's receipt | Access denied |
| AT-35 | Owner edits payment destination after hold | Original booking snapshot unchanged |
| AT-36 | Server expiry job delayed | Expired hold does not block availability or become confirmable |
| AT-37 | Owner approves receipt simultaneously on two sessions | One state transition, one confirmation event |
| AT-38 | Booking completes at match end including no-show | Review eligible; reminder 1h later |
| AT-39 | Subscription beyond grace | New manual/app bookings blocked; existing refunds manageable |
| AT-40 | Currency mismatch between market and booking | Reject invalid transfer/price record |

# 20. Open issues requiring founder/operational decision

**Do not implement guessed behavior for these:**

| ID | Open issue | Why it matters | Proposed owner |
|---|---|---|---|
| OPEN-BPE-01 | Time limit and maximum retry count for **verified underpayment** while the slot is held | Otherwise potentially indefinite protected time | Founder |
| OPEN-BPE-02 | Whether a rejected-receipt retry expiry counts toward 3 expired initial holds | Anti-abuse correctness | Founder |
| OPEN-BPE-03 | How to handle a reschedule with **price difference**: duration of payment hold and approval conditions | Avoid unpaid slot transfer | Founder |
| OPEN-BPE-04 | How promo discount behaves when a discounted confirmed booking is rescheduled | Coupon/accounting integrity | Founder |
| OPEN-BPE-05 | Exact rounding for 50% deposit where price is not evenly divisible in smallest unit | Financial reconciliation | Finance/Product |
| OPEN-BPE-06 | Which Iraqi bank/wallet methods and exact receiving account fields | Real payment instructions | Market/Operations |
| OPEN-BPE-07 | Manual booking payments/refunds when collected offline | Avoid mixing app and offline obligations | Founder |
| OPEN-BPE-08 | Operational standard for proof of actual refund receipt in contested cases | Fair adjudication | Operations/Legal |
| OPEN-BPE-09 | Local consumer protection, cancellation and retention requirements in Iraq and Türkiye | Legal launch readiness | Legal |
| OPEN-BPE-10 | Maximum protected receipt-review duration if owner never acts and match passes | Calendar/consumer fairness | Founder |
| OPEN-BPE-11 | Additional reminder cadence after first receipt escalation | Operational clarity | Operations |
| OPEN-BPE-12 | Reschedule behavior when proposed slot is within 30 minutes of start or after the original match starts | Time-boundary correctness | Founder |

**Resolution policy:** Put every item into `14_PENDING_DECISIONS.md`. Do not mark it resolved by writing plausible code. A development milestone involving an open financial rule cannot ship until it is approved.

# 21. Founder review checklist

- [ ] All approved booking windows, limits and holds are accurate.
- [ ] Customer direct-transfer and owner verification rules are accurate.
- [ ] Refund cutoff and amounts are accurate.
- [ ] Reschedule rules and protections are accurate.
- [ ] Manual bookings share the calendar.
- [ ] Admin/owner cancellation authority is correct.
- [ ] Fraud, evidence, suspension and escalation safeguards are adequate.
- [ ] OPEN questions are correctly identified.
- [ ] Approve this file, or return corrections.

---

**End of `05_BOOKING_AND_PAYMENT_ENGINE.md` — Draft for founder review.**
