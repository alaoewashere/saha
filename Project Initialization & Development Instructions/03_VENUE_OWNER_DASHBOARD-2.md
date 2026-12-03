# SAHA — 03_VENUE_OWNER_DASHBOARD.md
## Next.js Venue Owner Dashboard — Complete Functional, UX, Security and Acceptance Specification

**Status:** REVISED DRAFT FOR FOUNDER REVIEW — not approved as a standalone document  
**Version:** 1.1 — founder correction: one subscription per individual football field  
**Date:** 2026-11-17  
**Language:** English  
**Target:** Responsive Next.js web dashboard; Supabase PostgreSQL, Auth, Storage, Realtime and trusted backend operations  
**Markets:** Iraq (IQD, `Asia/Baghdad`) and Türkiye (TRY, `Europe/Istanbul`)  
**Dependencies:** Approved `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `02_CUSTOMER_APP_SPECIFICATION.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`, `07_DATABASE_AND_BACKEND.md` v2.0, `08_ROLES_PERMISSIONS_SECURITY.md`.

> **Codex implementation directive:** This document defines the **venue-owner-facing product** and its interaction with authoritative backend workflows. Existing founder-approved business decisions are marked **APPROVED**. Interface organization, naming, charts, and component architecture marked **PROPOSED UX/TECH** require review; they are not new policy. **EXTERNAL VALIDATION** covers legal, SMS/payment provider, browser and operational dependencies. Never implement financial confirmation, authorization, slot exclusivity or subscription activation solely in Next.js. Use trusted server-side transactions, RLS and audit logs. If another document conflicts, apply the latest explicit founder-approved decision and report the conflict.

---


### Founder-approved field-as-listing correction — 2026-11-17

**SUPERSEDING APPROVED DECISION:** The unit of listing, subscription, publication, trial, calendar, price, booking, rating, restriction and renewal is **one individual football field**. An owner with three fields pays three independent monthly subscriptions (subject to each field’s trial or admin override), not one shared venue subscription. The owner may manage those fields through one account and switch between them. Legacy `venue` / `pitch` naming in API or database is implementation terminology only and **must not imply a parent venue with one subscription for multiple fields**. Migrate schema and RLS accordingly before Codex implementation. All other approved payment, booking, refund, promo and security rules continue to apply per field.

## 1. Purpose, principles and MVP boundaries

Saha's Venue Owner Dashboard enables one verified venue administrator to manage one or more independently subscribed football fields (each a standalone listing). It provides a single place to handle bookings, transfer verification, operating hours, manual reservations, refunds, subscriptions, venue media, campaign consent, reimbursements, alerts and ownership transfer.

**APPROVED:**
- One active owner/admin account **per individual football field** in MVP; one owner account may manage multiple independent fields.
- Each football field is its own standalone bookable listing with its **own monthly subscription**, publication/activation, calendar, hourly price, media, reviews and restrictions. There is no subscription shared by a parent venue and several pitches.
- Owner dashboard is a **web application** built with Next.js. Customer application is Flutter.
- Owner receives booking money **directly**; Saha collects separate field subscription payments and may separately reimburse Saha-funded promotions.
- No owner staff accounts, booking commissions, automated customer payment gateway, paid Featured listings or customer general-purpose chat in MVP.
- Every critical operation is constrained by current membership, venue/pitch state and backend authority.

**Proposed navigation:** Overview; Calendar; Bookings; Payments; Refunds & Disputes; Pitches; Venue Profile; Promotions; Reimbursements; Subscription; Notifications; Settings; Help/Reports. Use a venue switcher when an account owns multiple venues.

## 2. Role and trust model

| Actor | Dashboard capability |
|---|---|
| Unauthenticated | Public owner registration/sign-in only |
| Pending applicant | Complete own venue application and view approval state; no public booking operations |
| Active Venue Admin | Manage only currently assigned venues and permitted operations |
| Suspended/restricted owner | Limited access based on restriction scope; continue mandatory historical/refund/dispute work |
| Former owner after transfer | No operational access; narrowly scoped read-only **own historical financial records** without sensitive customer data |
| Saha Super Admin | Separate admin interface; approves publication, subscription receipts, exceptional cancellations, reimbursements, disputes, transfers and sanctions |

**APPROVED:** Owner cannot self-grant Super Admin privileges, verify their own subscription payment, approve their own venue publication, publish unapproved videos, approve restricted venue-detail edits, or unilaterally cancel a paid confirmed app booking.

**PROPOSED TECH:** Use Supabase Auth sessions, server-side venue membership lookup on every privileged request, route guards for usability, backend RPC/Edge Functions for mutations, and RLS as defense in depth. Never ship a service-role secret to browser code. All owner-visible financial amounts come from server-generated ledgers.

## 3. Account creation, authentication and onboarding

### 3.1 Owner onboarding paths — APPROVED
1. **Application path:** Owner applies to Saha; Super Admin reviews, approves and provisions/links owner account and venue listing.
2. **Self-service path:** Owner signs in or creates an account using Google OAuth or a one-time email magic link, then enters venue and pitch details, verifies contact/phone as required by the workflow, and submits for Super Admin review. Account creation does not grant a venue role or membership. Venue remains unpublished and unbookable until approved and trial/subscription activation.

**Minimum venue application:** venue name, market/city/area, address and map pin, contact phone, initial pitch information, photos, fixed hourly price, opening hours, and any required owner payment destinations. Proof of ownership or physical inspection is not automatically mandatory for every application; admin may request supporting evidence case-by-case.

### 3.2 Owner authentication
- **FOUNDER-APPROVED UPDATE (2026-11-22, D33; owner sign-in method superseded by D35):** Venue owners may self-register. Registration creates only an Auth identity; it grants no owner role, venue membership, publication rights, or Super Admin access. The owner must submit a venue application and wait for Super Admin review and linking/approval before accessing venue operations. This does not change customer phone OTP, owner phone verification for sensitive actions, or Super Admin authentication.
- **FOUNDER-APPROVED UPDATE (2026-11-25, D35):** Venue owners enter an email address and receive a one-time magic link for both sign-in and self-registration. Opening the link confirms the email and authenticates the owner; a new Auth identity may be created, but it grants no owner role or venue membership. Supabase redirects to the owner application flow. This supersedes D33 only on the owner sign-in method; its self-registration and authorization boundaries remain. Customer authentication, owner phone verification for sensitive actions, and Super Admin authentication are unchanged.
- **FOUNDER-APPROVED UPDATE (2026-11-25, D36):** Add Google OAuth as another owner sign-in and self-registration option, alongside D35 email magic links. Google OAuth creates an Auth identity when needed; it grants no owner role, venue membership, publication rights, or Super Admin access. Both methods return new owners to the application flow. Google provider credentials and redirect allow-list entries must be configured in Supabase before OAuth can work.
- **FOUNDER-APPROVED UPDATE (2026-11-22, D34):** After authentication, the owner enters a full name and market-specific contact phone in the onboarding About You step. The authenticated email is already the account identity and is not repeated in that form. The trusted application submission stores the name in the existing `profiles.display_name` field atomically with the application; it does not grant membership or alter review/activation rules.
- Phone verification/OTP for sensitive owner account actions. Payment-destination edits require fresh OTP when the audited `owner_payment_details_otp_required` runtime setting is enabled.
- Adding/changing a booking payment destination requires **fresh OTP when that runtime setting is enabled**.
- Changing owner phone normally verifies **old and new numbers**. If old phone is inaccessible, Super Admin handles documented identity/venue-relationship recovery; no email-only automatic bypass.
- After approved phone change, invalidate other sessions, preserve newly verified current session and notify owner.
- **APPROVED OTP safeguards:** 5-minute code lifetime; 5 incorrect attempts; 60-second resend interval; maximum 5 SMS per phone per hour plus IP/device safeguards. Verify delivery/provider compatibility in both markets.
- **TEMPORARY FOUNDER DIRECTION (D39, 2026-12-01):** Until secure owner SMS/OTP is restored, Super Admin may publish an otherwise eligible field only after independently checking its payment destination and recording the explicit, audited, field-scoped manual exception. This does not verify the owner's phone. It does not change the separate owner payment-edit OTP runtime setting; Development read-back on 2026-12-01 showed that setting is false. Customer booking OTP and all other publication checks remain unchanged.
- **APPROVED owner session:** 24-hour inactivity expiry; revoke on credential or security reset.
- **PROPOSED UX:** Clear device/session list, sign-out-all action and security activity summary.

### 3.3 Onboarding states
`DRAFT` → `SUBMITTED` → `UNDER_REVIEW` → `APPROVED`/`CHANGES_REQUESTED`/`REJECTED` → `PUBLISHED` when activation prerequisites are satisfied.

These labels are **PROPOSED** UI projections of backend states, not independently writable state. Owner may revise a returned application. Approval and publication are Super Admin operations.

### 3.4 First-month trial
**APPROVED:** One free first calendar month per field begins on that field’s initial **publication date**; every independently subscribed field receives its own initial trial and is not restarted by ownership transfer or later renewal. Display trial start, expiry, reminders and next price.

## 4. Information architecture and screen inventory

| ID | Route suggestion | Screen | Key owner actions |
|---|---|---|---|
| OWN-01 | `/owner/login` | Sign-in & verification | Authenticate, OTP, recovery |
| OWN-02 | `/owner/onboarding` | Venue application | Create, save draft, submit, respond |
| OWN-03 | `/owner` | Overview | Review priorities, navigate to tasks |
| OWN-04 | `/owner/calendar` | Calendar | Day/week/month, blocks, manual bookings |
| OWN-05 | `/owner/bookings` | Booking list | Filter, search, inspect |
| OWN-06 | `/owner/bookings/[id]` | Booking details | Verify receipt, view changes, obligations |
| OWN-07 | `/owner/payments` | Customer transfer review | Approve/reject actual receipt, under/overpayment |
| OWN-08 | `/owner/manual-bookings/new` | Manual booking | Reserve pitch, record offline payment |
| OWN-09 | `/owner/change-requests` | Reschedule requests | Approve/reject within protected window |
| OWN-10 | `/owner/refunds` | Refund cases | Process refund, upload proof, track installments |
| OWN-11 | `/owner/disputes` | Disputes | Respond, submit evidence, refund-only chat |
| OWN-12 | `/owner/pitches` | Pitch catalog | Create/edit pitches, visibility/status |
| OWN-13 | `/owner/pitches/[id]` | Pitch details & media | Price, photos, video submission, hours |
| OWN-14 | `/owner/venue` | Venue profile | View/edit approved fields, request restricted changes |
| OWN-15 | `/owner/payment-destinations` | Receiving accounts | Manage verified IBAN/wallet destinations |
| OWN-16 | `/owner/subscription` | Field subscription | View terms, upload renewal receipt |
| OWN-17 | `/owner/promotions` | Campaign consent | Accept/withdraw venue-funded participation |
| OWN-18 | `/owner/reimbursements` | Saha-funded ledger | Review weekly settlement, dispute entries |
| OWN-19 | `/owner/notifications` | Notifications & activity | Review alerts and action links |
| OWN-20 | `/owner/settings` | Profile, locale, security | Update permitted preferences |
| OWN-21 | `/owner/transfer` | Ownership transfer | Request/consent and track admin decision |
| OWN-22 | `/owner/reports` | Financial & utilization reports | View/export permitted aggregates |

**PROPOSED UX:** Sidebar on desktop; accessible compact navigation on mobile. Each route displays current venue name and market; switching venues resets venue-scoped filters and refetches authorization. Never reuse cached private records across venues.

## 5. Overview dashboard — OWN-03

The home screen must answer the owner's operational questions immediately:

1. **Today's activity:** confirmed and completed bookings, next match, occupancy.
2. **Needs action:** new transfer proofs, rejected proof retries, underpayments, reschedule requests, refund deadlines and disputes.
3. **Money:** verified deposit/full transfers **received**, outstanding amounts **expected**, refunds due, and distinct Saha reimbursements.
4. **Subscription:** active/trial/grace/expired state, remaining days, renewal and proof review.
5. **Alerts:** upcoming bookings, recent changes, incidents, restrictions and notifications.

**APPROVED distinction:** “Deposit Received” includes only **actual funds verified by the owner**; “Expected Amounts” are not revenue received. A 50% deposit can confirm a booking without marking the entire booking fully paid.

**PROPOSED cards:** Today's bookings, Upcoming (24h), Awaiting verification, Change requests, Verified receipts, Expected balance, Refunds overdue, Subscription status. Provide a time-stamped “last updated” indicator and refresh/reconnect controls.

**PROPOSED metrics:** Show currency per field, never sum IQD and TRY into one monetary total; if a multi-market owner views aggregate operations, keep currencies separated.

## 6. Calendar and inventory — OWN-04

### 6.1 Calendar modes
- Day, week and month; **week default**.
- Filter by pitch, status and source (app/manual).
- Clearly distinguish confirmed, temporary hold, receipt-under-review, rejected-receipt retry, underpayment, reschedule candidate, manual booking, closed/unavailable and completed.
- Click/tap a slot to inspect status and permitted actions. Realtime updates should not silently overwrite an active form.

### 6.2 Booking time rules — APPROVED
- Every bookable hour is **60 elapsed minutes**, aligned to local whole-hour boundaries.
- Customer may book **1–3 contiguous hours**, no mandatory buffer.
- Minimum **30 minutes** from server now to new booking start.
- Booking horizon extends through the **end of the 14th calendar day ahead** in pitch-local time, not a rolling 336 hours.
- Use IANA timezones (`Asia/Baghdad`, `Europe/Istanbul` defaults). Display two distinct offset/instance options if a local hour repeats; reject nonexistent local hours. Existing confirmed UTC instants never shift due to later timezone rule changes.
- Owner sets recurring opening hours, including overnight/24h operation, and may block specific unbooked hours, multiple hours or whole days with a **reason**.
- Owner cannot close, move, reprice or erase already reserved/confirmed intervals by editing schedule rules.

### 6.3 Inventory concurrency
All holds, manual bookings, confirmed bookings, protected receipt reviews, and proposed reschedule slots share the same **atomic backend conflict protection**. A UI “available” cell is not permission to bypass a failed database reservation.

**PROPOSED UX:** Display conflict message naming pitch and time; offer refresh and alternate slot. Avoid optimistic “booked” success until trusted backend confirms.

## 7. Booking list and booking details — OWN-05/06

**Filters:** venue/pitch, date range, customer booking vs manual, booking state, payment verification, refund/dispute state. Search only within assigned venue; do not expose cross-venue records.

**Booking detail must display:**
- Stable reference, venue/pitch, date/time/timezone, duration, source and lifecycle state.
- Original price snapshot, promo discount if applicable, currency, payment choice (50% deposit or 100%), required upfront, verified received, outstanding balance.
- Selected **immutable payment destination snapshot**, receipt attempts and review history.
- Customer contact only to extent needed to fulfill booking; no public leakage.
- Owner actions permitted for **current** state, each with a clear reason/confirmation step.
- Timeline with customer/owner/admin events, expiry timestamps and dispute indicators.

**APPROVED:** Owner cannot unilaterally cancel a **confirmed paid app booking**. Emergency/unsafe pitch cancellation is a Super Admin-mediated process with reason/evidence, customer notice and refund handling. Do not present an enabled “Cancel paid booking” control.

**PROPOSED:** Provide “Report venue/pitch incident” and “Request Super Admin intervention” rather than a direct destructive action. Any permitted owner-initiated time-change process must require reason, customer notification and audit; do not override customer consent or confirmed slot protection.

## 8. Customer transfer review — OWN-07

### 8.1 Receiving-money authority
Customer → **venue owner** direct transfer. **Only the venue owner** verifies actual customer booking funds against their bank/wallet account. The Super Admin handles disputes/exceptions, not ordinary owner receipt approval. Uploading a receipt is not payment confirmation.

### 8.2 Payment methods
- **Türkiye:** owner bank IBAN and beneficiary.
- **Iraq:** owner-configured **ZainCash, Qi Card, Iraqi bank transfer**; Super Admin can enable additional provider types.
- Payment destination creation/change requires **fresh owner OTP** and provider-specific field validation; **no advance admin approval** of each destination.
- Support multiple active destinations, with provider-specific enabled/disabled state. Preserve an **immutable snapshot** on each existing booking.
- **EXTERNAL VALIDATION:** Confirm real provider availability, receiving identifiers, account-name rules and legal/operational restrictions before launch.

### 8.3 Review queue and decision flow
1. Show receipt upload time, payment reference, destination snapshot, required amount and privately stored evidence.
2. Owner checks **actual received funds** outside Saha against receiving account.
3. Owner records verified amount, transfer reference/date and chooses **Verify/Approve**, **Reject with reason**, or **Record underpayment**.
4. Trusted backend validates owner membership, booking state, current protected slot, amount and idempotency; records append-only financial/audit events.
5. Customer receives status notification; UI refreshes authoritative state.

**APPROVED:** For a timely receipt, the slot remains protected during owner review. Owner must never mark “paid” solely from a receipt image.

### 8.4 Timeouts and escalation
| Scenario | Required behavior |
|---|---|
| Start more than 60 min away | Initial hold **15 min** |
| Start 30–60 min away | Initial hold **15 min** (D38) |
| Receipt registered after hold deadline | No resurrection; late-transfer case if money moved |
| Timely receipt uploaded | Slot protected pending review |
| Owner rejects receipt | Customer gets **30 min** to upload replacement; slot remains held |
| Rejected-receipt retry expires | Cancel/release; **does not** count toward 3-expired-initial-holds restriction |
| Actual funds under required amount | **30 min** correction window; at most **2 additional receipt attempts**; protect slot |
| Owner silent | Escalate at earlier of **30 min after upload** or **60 min before match**; immediately if upload is already within 60 min |
| Match ends before owner decides | Escalate to Super Admin; **never** auto-confirm or auto-cancel |

The owner UI must show the relevant deadline and escalation state without permitting client-side extension.

### 8.5 Overpayments and late transfers
- Verified amount above upfront requirement first covers outstanding booking balance; excess above full price requires traceable refund/reconciliation.
- Money arriving after an expired hold does **not** reactivate the booking. Open a **late-transfer financial case**; owner response due within **24h**, then escalate. Resolution: verified refund or new booking with explicit customer consent and fresh availability check.
- Customer may dispute “funds not received” and provide additional immutable evidence; Super Admin may adjudicate.

### 8.6 Fraud suspicion
An owner may flag suspicious evidence with reason and supporting material. A fraud-related customer restriction requires **Super Admin review and recorded decision**; do not automatically impose it from an owner flag.

## 9. Manual/phone/walk-in bookings — OWN-08

**APPROVED:** Owner can reserve an available pitch for a phone, WhatsApp, walk-in or other offline customer. Manual bookings compete for the **same** pitch inventory as app bookings, cannot overlap and are blocked by field subscription/operational restrictions.

**Form fields:** pitch, local date/offset instance, start/end, duration, customer name/contact as necessary, source, notes, and **payment classification: `CASH`, `DIRECT_TRANSFER`, or `UNPAID`**. Backend records a distinct manual booking identity and actor.

**APPROVED:** **No customer promo codes on manual bookings in MVP.** Cash refund requires financial transaction record and owner's cash handover declaration; customer acknowledgment is optional. Direct transfer and unpaid statuses must not be represented as verified funds without evidence.

**PROPOSED UX:** Show confirmation preview with price and timezone, check collisions atomically, then show calendar entry. Offline/manual bookings do not require pretending customer completed app OTP.

## 10. Reschedule requests — OWN-09

**APPROVED:**
- Customer may request a change at least **3 hours** before original start.
- **One successful reschedule per booking**, at most one active request.
- Original booking/slot remains protected while owner decides.
- Proposed new slot is temporarily protected for up to **30 minutes** while awaiting owner decision.
- Owner approves/rejects; approval does not override availability or payment obligations.
- If the rescheduled booking costs more, customer has **15 minutes** to transfer difference and successfully upload proof; finalize **only after owner verifies actual additional funds**.
- On failed/expired payment or unsuccessful reschedule, preserve original booking and release proposed slot.
- If a refund of price difference is due, use documented financial/refund workflow.
- Preserve original **absolute promo discount** on reschedule; if proposed pitch/date is outside original promo scope, reject change and keep original booking.

**Owner UI:** Compare original vs proposed pitch/date/time/price, exact difference in minor-unit-safe display, promo eligibility, decision countdown and reason field for rejection. Do not show “Rescheduled” until backend commits final transition.

**PROPOSED TECH:** Backend may use provisional acceptance followed by verified-difference settlement; final swap of claims must be atomic. Duplicate approval clicks must be idempotent.

## 11. Cancellation, refunds and disputes — OWN-10/11

### 11.1 Eligibility and authority
- Customer cancellation at least **3 hours** before start: refund **100% of actually verified customer money**, not undiscounted list price.
- Later cancellation ordinarily has no automatic refund unless a documented approved exception applies.
- Owner cannot independently cancel confirmed paid app bookings.
- Super Admin can adjudicate exceptional cancellation/refund, unsafe pitch incidents and disputes, with evidence, reason and audit.
- Refund total across installments must **never exceed verified customer payment**.

### 11.2 Owner refund workflow
1. Open authorized refund case and view verified refundable amount, obligation due date and previous installments.
2. Owner sends money **directly to customer** using agreed transfer/refund method.
3. Owner records amount and uploads transfer proof, with original evidence retained.
4. Customer confirms receipt or disputes; **owner proof alone is not customer acknowledgment**.
5. If customer is silent for **48 hours**, remind/escalate; **never auto-confirm** refund.
6. A disputed refund proof requires Super Admin review; **never auto-close** the case.

**APPROVED:** Owner must execute an approved refund within **24 hours** of approved/verified obligation. Overdue refund may restrict **new bookings on affected pitch only**, not automatically all pitches. Even during restriction, owner can process refunds and disputes.

### 11.3 Refund-only chat
A short case-scoped chat exists **only in the context of a refund/dispute**. It is not a general customer/owner messaging product. Show case timeline, authorized participants, evidence and Super Admin intervention. Prevent messages from leaking into unrelated booking cases.

### 11.4 Safety/unusable pitch
Owner reports incident with description, impacted pitch/time, photos/evidence and mitigation. Super Admin determines cancellation/refund for affected confirmed bookings. Administrative/financial suspension alone **does not** cancel existing confirmed bookings; safety-related action may require case-by-case admin cancellations.

## 12. Venue and pitch management — OWN-12/13/14

### 12.1 Venue profile
**APPROVED:** After publication, changes to venue **name, address and map location** require Super Admin approval; old public values remain until approval. Owner may edit permitted photos, pitch price and hours without preapproval, provided existing booked intervals and price snapshots are preserved.

**PROPOSED UX:** Separate “Live information” and “Pending changes”; preview differences, show review status and rejection reason. Do not apply pending restricted edits to public catalog.

### 12.2 Pitch setup
Each independently listed football field has:
- Name/identifier, facilities, pitch photos/video, fixed **hourly** price, active status.
- Own recurring opening hours, exceptions/closures, and live calendar.
- Booking details and immutable historical snapshots.

**APPROVED:** No logo required. Owner can reorder/delete/change cover photos. Maximum **10 photos and 1 video per pitch**. Photos may publish without admin preapproval; video requires Super Admin approval before public display.

### 12.3 Media safety — APPROVED
| Type | Formats | Maximum | Publication |
|---|---|---:|---|
| Pitch photos | JPG, PNG, WebP | 10 MB/file | After mandatory validation/scanning |
| Pitch video | MP4 | 100 MB/file | After validation **and Super Admin approval** |
| Payment/refund/dispute evidence | JPG, PNG, PDF | 10 MB/file | Private, authorized case access only |

All files require actual MIME/type, size and malware checks **before acceptance or exposure**. An unscanned file cannot count as a valid receipt. Keep private evidence in private storage; public media may be served only after relevant validation/approval.

### 12.4 Editing restrictions
Suspended pitch cannot accept new bookings and owner cannot edit restricted pitch details, but can view history and perform required refunds/dispute responses. Suspension of one pitch does not automatically suspend unrelated pitches.

## 13. Owner payment destinations — OWN-15

**APPROVED:**
- Multiple owner receiving destinations are allowed, subject to enabled market methods.
- Owner adds/changes destinations after **fresh OTP**, without Super Admin preapproval.
- Display beneficiary, provider, masked identifier, enabled status, last verification/update.
- Store each booking's chosen destination **snapshot** immutably; changing/removing a destination does not rewrite historic instructions.
- Prevent exposing full private destination values beyond necessary authorized views.
- Provider-specific validation and operational support require external testing before enabling.

**PROPOSED UX:** Warn about pending holds using a destination before disabling it; disabling affects future selection, not existing booking snapshots.

## 14. Field subscription — OWN-16

### 14.1 Prices, trial and term
**APPROVED:**
- Subscription **per individual football field/listing**. Multiple fields owned by one person each require their own subscription.
- Market default **Iraq 30,000 IQD/month**, **Türkiye 1,250 TRY/month**. Super Admin may prospectively change market defaults and override an individual venue with reason/audit.
- First month **free for each individual field**, starting on that field’s initial publication date.
- Calendar-month renewal with original day-of-month anchor: e.g., Jan 31 → Feb 28 → Mar 31 where applicable.
- Expiry reminders **3 days and 1 day** before end.
- **3-day grace period** after expiry; after grace block new **app and manual** bookings while preserving existing booking/refund management.
- Renewal only **after expiry**, not early.
- Renewal up to **30 days late** anchors to **previous expiry** (elapsed inactive/grace days are not gifted back).
- More than **30 days late**: reactivation term begins on new payment/approval date; no back-pay for inactive period and no second free trial.
- Only **Super Admin** verifies owner → Saha subscription transfer and approves/rejects proof. Owner cannot self-activate.
- Super Admin can add/reduce/clear/override subscription days with mandatory reason and audit.
- Customer promo codes never discount field subscription fees in MVP.

### 14.2 Owner renewal UI
Show status, original anchor, current term, expiry, grace remaining, configured price, market receiving destination, proof upload, pending/rejected/approved decision, and renewal history. Clearly label “Proof submitted — awaiting Saha verification”; never display active solely because owner uploaded a receipt.

**EXTERNAL VALIDATION:** Saha's own receiving accounts in both markets must be configured and operationally verified before launch. Never hardcode fabricated IBAN/wallet details.

## 15. Customer promotions and venue consent — OWN-17

**APPROVED:**
- **Only Super Admin** creates customer booking promo codes.
- Owner can view campaigns relevant to assigned venues, funding source, eligible pitches, terms, expiration and consent status.
- **Venue-funded** campaign requires explicit owner consent per affected venue; consent persists until campaign end or withdrawal.
- Withdrawal applies **prospectively**: protect bookings with receipt successfully uploaded before withdrawal, and already confirmed bookings. Do not retrospectively remove legitimate discounts.
- Customer promo works only for **100% upfront** bookings, not 50% deposit, and never manual bookings.
- Promo consumption occurs on **booking confirmation**, not code entry or receipt upload.
- If a receipt was successfully uploaded before promo expiry, eligibility remains locked while owner reviews even if expiry passes; failed bookings do not consume promo.
- Campaign financial terms/funder cannot be changed after first confirmed use; Super Admin may deactivate prospectively.
- Owner cannot create, edit, fund-switch or directly consume customer promo codes.

**PROPOSED UX:** Consent dialog must identify who funds the discount, applicable scope and maximum exposure terms (where configured). Show effective timestamp and protected prior booking count.

## 16. Saha-funded reimbursements and settlements — OWN-18

### 16.1 Financial separation
Saha-funded promo reimbursements are **Saha → venue owner**, independent of customer → owner booking transfers, owner → Saha subscription transfers and owner → customer refunds. Never net customer money against Saha fraud debt.

### 16.2 Eligibility and cycle — APPROVED
- A Saha-funded promo creates **potential** reimbursement; it becomes eligible **24 hours after match end** only if not blocked by cancellation/refund/dispute.
- A **cancelled booking without a refund is not reimbursement-eligible**.
- Weekly settlement is **every 7 days**, anchored to the **first settlement per independently listed field**, not arbitrary global calendar week.
- **Only Super Admin executes** reimbursement transfer and confirms paid status after recording transfer proof.
- Dispute/fraud freezes **only affected items/portions**; unrelated eligible amounts continue.
- Owner can challenge a calculation with reason/evidence.

### 16.3 Partial refunds and clawbacks — APPROVED
- Partial refund reduces reimbursement **proportionally to verified customer payment refunded**.
- If reimbursement was already paid, overcompensation is recorded as **venue debt** and offset only against **future Saha-funded reimbursements**, never customer payments/refunds.
- If fraud is established after payout, retain immutable original transfer, record venue debt and future-offset ledger.
- After a dispute closes, Super Admin decides payout/cancellation with recorded reason.
- Financial adjustments use atomic, idempotent ledger operations.

### 16.4 Owner ledger UI
Show pending, maturing, eligible, frozen, scheduled, proof-uploaded, paid, adjusted and debt/offset entries with references, currency, booking linkage, dispute reason, payout proof and expected date. Distinguish **expected** from **paid**.

## 17. Fraud, appeals, restrictions and ownership transfer — OWN-21

### 17.1 Fraud cases and appeals
- Owner can view relevant finding, evidence permitted for their role, sanction scope, venue debt and decision notice.
- One formal appeal per fraud decision, filed within **14 calendar days** of recorded decision and available in-app notice, using market-local calendar boundaries (UTC audit instants).
- Super Admin decision due within **7 calendar days** of appeal submission.
- Appeal does not automatically suspend sanctions; Super Admin may change them based on evidence.
- Fraud restriction requires substantiated review and reason/audit; a suspicious receipt alone is not an automatic fraud verdict.

### 17.2 Ownership transfer
**APPROVED:** Current and incoming owners explicitly consent; incoming owner identity/account is verified; Super Admin reviews relationship/authority, outstanding liabilities, bookings, refunds and disputes and **approves** before transfer executes. Supporting sale documents may be requested case-by-case, not universally mandatory.

On successful transfer:
- Preserve venue, pitches, existing bookings, subscription term, legitimate reviews and relevant audit history.
- Revoke former owner's operational membership immediately; other venues remain accessible.
- Former owner may access **only their own historical financial records** via narrowly scoped read-only view, with **no customer sensitive data**.
- Document allocation of historic liabilities between parties and require Super Admin approval before executing.
- Notify affected parties and customers as appropriate; transfer never silently clears debts/refund obligations.

**PROPOSED UX:** Transfer request wizard, verified incoming owner selection, liability summary, dual consent status, admin decision and read-only post-transfer receipt archive.

## 18. Reviews, ratings and customer feedback

**APPROVED:**
- Only customers with a genuinely **completed booking** may submit one immutable text review and 1–5-star rating; no photos or edits.
- Review attaches to the **specific pitch actually played**.
- Venue rating aggregates **all individual eligible reviews equally** across pitches, not equal-weight per-pitch averages.
- With no reviews show “لا توجد تقييمات” / localized “No reviews yet”, **not 0 stars**.
- Owner may read reviews relevant to assigned venue; **cannot edit, fabricate, delete or reassign** customer reviews.
- Super Admin handles exceptional moderation under approved policy.

**PROPOSED UX:** Read-only reviews section on pitch detail and venue profile with average and count; avoid implying that owners can purchase ranking improvements.

## 19. Notifications, alerts and activity — OWN-19

**APPROVED channels:** Owner dashboard notifications and **Web Push** where supported/permission granted. OTP via SMS. Critical state must remain accessible in dashboard even when push is unavailable.

| Event | Priority | Destination |
|---|---|---|
| New receipt uploaded | High | Payment review queue |
| Receipt review escalation | High | Booking detail; Super Admin alerted separately |
| Rejected proof retry/underpayment deadline | High | Booking timeline |
| New reschedule request | High | Change-request detail |
| Refund due/overdue | High | Refund case |
| Refund disputed | High | Refund-only case |
| Upcoming booking | Normal | Calendar/booking |
| Subscription expires in 3/1 days | High | Subscription |
| Subscription proof approved/rejected | High | Subscription |
| Campaign consent request | Normal | Promotions |
| Reimbursement eligible/paid/frozen | Normal/High | Reimbursement ledger |
| Fraud decision/appeal deadline | High | Fraud case |
| Ownership transfer action | High | Transfer detail |
| Venue/pitch restriction or approval | High | Affected resource |

**PROPOSED TECH:** Durable notification inbox, deduplication, read/unread state, idempotent delivery outbox, retry policy, user preference controls for noncritical reminders. No push delivery is proof of financial state transition.

## 20. Reports and accounting views — OWN-22

**PROPOSED UX/TECH:** Daily/weekly/monthly pitch utilization, verified customer transfers, outstanding deposit balances, refund obligations, manual booking classifications, promo-funded discounts, Saha reimbursement receivables, venue debt offsets and subscription payments.

**Required financial labels:**
- **Verified customer money received** vs **claimed receipt amounts**.
- **Expected balance at venue** vs **Saha reimbursement pending**.
- **Refund obligation** vs **refund proof submitted** vs **refund confirmed received**.
- **Subscription payment submitted** vs **Super Admin verified**.
- **Cash manual booking** vs **bank/wallet transfer** vs **unpaid**.

All exported data must be venue-scoped and privacy-minimized. **EXTERNAL VALIDATION:** tax, invoice, financial retention, personal data export and legal documentation requirements require separate Iraq/Türkiye review. This dashboard is not automatically a legally compliant accounting system.

## 21. Design, localization and accessibility

- Responsive Next.js dashboard supporting desktop/tablet/mobile web.
- Arabic (RTL), Turkish and English (LTR); owner chooses language independently of market.
- Venue currency is always IQD or TRY as configured; never silently convert currencies.
- Format integer minor units correctly: IQD whole dinars; TRY two decimal lira amounts.
- Use pitch-local IANA timezone for booking calendars; UTC for server event/audit instants.
- Explicit labels for pending, verified, rejected, expired, refunded and disputed; never rely on color alone.
- Keyboard-accessible dialogs, descriptive field errors, semantic headings, visible focus, readable countdowns and screen-reader status announcements.
- **PROPOSED UX:** Confirm destructive actions with reason and impact preview; use inline task panels for fast operational workflows. Show skeleton, empty, error, offline and stale-data states.
- Display full financial evidence only behind authorized detail screens, not in general overview cards.

## 22. Backend contracts and authoritative operations

**PROPOSED API surface** (names illustrative; use the final schema/API defined by `07_DATABASE_AND_BACKEND.md`):
| Operation | Caller | Invariants |
|---|---|---|
| `getOwnerOverview(venueId)` | Active owner | Venue-scoped verified aggregates |
| `getVenueCalendar(venueId, pitchId, range)` | Active owner | Authoritative slot states |
| `createManualBooking(input, key)` | Active owner | Atomic slot exclusion, entitlement, payment classification |
| `submitVenueApplication(input)` | Applicant | Unpublished until admin approval |
| `updatePitchSettings(input)` | Active owner | No mutation of booked inventory/history |
| `requestVenueProfileChange(input)` | Active owner | Admin review of restricted fields |
| `submitPitchVideo(input)` | Active owner | Validation, admin moderation |
| `addOrChangePaymentDestination(input, otp)` | Active owner | Fresh OTP, immutable booking snapshots |
| `verifyCustomerTransfer(input, key)` | Active owner | Actual funds verified, state transition, audit |
| `rejectCustomerReceipt(input, key)` | Active owner | Reason, protected retry window |
| `recordUnderpayment(input, key)` | Active owner | 30-minute correction, max 2 additional attempts |
| `decideReschedule(input, key)` | Active owner | 30-minute candidate, original protected |
| `submitRefundInstallment(input, key)` | Active owner | Authorized amount, evidence, no self-confirmation |
| `submitSubscriptionProof(input, key)` | Active owner | Super Admin verification required |
| `setVenuePromoConsent(input, key)` | Active owner | Prospective withdrawal/grandfathering |
| `challengeReimbursement(input, key)` | Active owner | Freeze disputed portion only |
| `fileFraudAppeal(input, key)` | Eligible owner | 14-day window, one formal appeal |
| `requestOrConsentOwnershipTransfer(input, key)` | Relevant owner | Dual consent; admin final authority |

**Mandatory controls:**
1. Validate live membership, venue/pitch relationship, subscription/restriction state and permitted transition server-side.
2. All financial, booking and ownership mutations use transactions, scoped idempotency keys and append-only audit/ledger entries.
3. Enforce RLS and object-level access for evidence; never trust owner-supplied verified status/price or client clock.
4. Use storage scanning/type validation before accepting proof or publishing media.
5. Schedule server-side expiry/escalation; never rely on browser tabs, local timers or push delivery.
6. Realtime is advisory: after reconnect, refetch authoritative data before rendering actions.
7. Preserve evidence originals, timestamp supplements and support legal hold for unresolved disputes.
8. All database migrations and exposed functions require explicit review; no arbitrary client SQL writes to privileged tables.

## 23. State, loading, failure and edge-case behavior

| Case | Required owner-facing behavior |
|---|---|
| Two owners/devices approve same receipt | One atomic outcome; repeated key returns same result |
| Owner loses connectivity after clicking approve | Query operation status before retry; never duplicate verification |
| Slot becomes unavailable during manual booking | Backend rejects; refresh calendar, no false success |
| Customer proof uploaded seconds before expiry | Server receipt-registration timestamp decides, not client upload start |
| Proof pending when match ends | Escalate to Super Admin; no automatic confirm/cancel |
| Underpayment correction times out | Follow approved backend expiry/escalation; show case history |
| Refund proof disputed | Keep open for Super Admin; never auto-close |
| Customer silent 48h after refund proof | Reminder/escalation, no assumed receipt |
| Field subscription grace ends | Block new app/manual bookings; preserve historical and refund workflows |
| Suspended pitch | Block new reservations/edits, allow authorized refunds/disputes |
| Owner changes destination mid-booking | Existing booking retains immutable old destination snapshot |
| Owner transfers venue while logged in | Old operational sessions lose access immediately |
| Multiple currencies under one owner | Keep ledgers and aggregates currency-separated |
| Local time repeats or disappears | Show distinct UTC-backed choices or reject invalid local hour |
| Campaign withdrawn after receipt upload | Honor eligible protected booking; no new uses |
| Owner sees zero reviews | Show localized “No reviews yet”, not zero-star score |
| File scan pending or failed | Do not accept receipt or expose media until validated |

## 24. Suggested Next.js project architecture — PROPOSED TECH

```text
apps/owner-web/
  app/
    [locale]/
      owner/
        (auth)/login/
        onboarding/
        (dashboard)/
          page.tsx
          calendar/
          bookings/
          payments/
          manual-bookings/
          change-requests/
          refunds/
          disputes/
          pitches/
          venue/
          payment-destinations/
          subscription/
          promotions/
          reimbursements/
          notifications/
          settings/
          transfer/
          reports/
  components/
    layout/
    overview/
    calendar/
    bookings/
    payments/
    refunds/
    pitches/
    subscription/
    financial/
    shared/
  features/
    auth/
    venue-context/
    bookings/
    transfers/
    refunds/
    subscriptions/
    campaigns/
    reimbursements/
    notifications/
  lib/
    supabase/
    api/
    authz/
    i18n/
    currency/
    time/
    validation/
  tests/
    unit/
    integration/
    e2e/
```

**PROPOSED TECH:** Next.js App Router, TypeScript strict mode, server/client boundary discipline, generated database types, schema-validated forms, TanStack Query or equivalent for refetch/retry, accessible component primitives, localized date/currency utilities and contract tests. Exact library choices are implementation proposals, not founder policy.

## 25. Acceptance criteria — owner dashboard

Each test must validate server authority and owner-visible behavior. Tests marked **[P0]** block release.

| ID | Priority | Scenario and expected outcome |
|---|---|---|
| OWN-T01 | P0 | Owner can view only venues where membership is currently active. |
| OWN-T02 | P0 | One account owning multiple independent fields can switch without leaking cached private records. |
| OWN-T03 | P0 | Pending application cannot publish or accept bookings before admin approval. |
| OWN-T04 | P0 | Initial free month begins on each field’s publication, once per field. |
| OWN-T05 | P0 | Overview distinguishes verified receipts from expected/unverified amounts. |
| OWN-T06 | P0 | Week calendar is default; day/week/month reflect authoritative pitch slots. |
| OWN-T07 | P0 | Manual booking conflicts with active app hold and is atomically rejected. |
| OWN-T08 | P0 | App booking conflicts with manual booking and is atomically rejected. |
| OWN-T09 | P0 | Owner cannot close or reprice an existing booked interval retroactively. |
| OWN-T10 | P0 | New booking start enforces 30-minute lead and 14th local calendar-day horizon. |
| OWN-T11 | P0 | Repeated local hour appears as distinct offset instances; nonexistent hour rejected. |
| OWN-T12 | P0 | Customer receipt upload never auto-verifies actual funds. |
| OWN-T13 | P0 | Only assigned venue owner can approve booking transfer; cross-venue request denied. |
| OWN-T14 | P0 | Owner review escalation triggers at earlier of 30min after upload/60min before start. |
| OWN-T15 | P0 | Unreviewed receipt after match ends escalates; no auto-confirm/cancel. |
| OWN-T16 | P0 | Rejected receipt retains slot for 30min, then releases if no valid replacement. |
| OWN-T17 | P0 | Expired customer holds do not trigger an account-level booking cooldown. |
| OWN-T18 | P0 | Underpayment correction is 30min with at most two additional receipt attempts. |
| OWN-T19 | P0 | Owner payment destination addition/change requires fresh OTP. |
| OWN-T20 | P0 | Existing booking payment destination snapshot does not change after destination edit. |
| OWN-T21 | P0 | Iraq methods support ZainCash, Qi Card, bank transfer subject to provider validation. |
| OWN-T22 | P0 | Owner cannot unilaterally cancel paid confirmed app booking. |
| OWN-T23 | P0 | Owner can report emergency with evidence but Super Admin decides exceptional cancellation. |
| OWN-T24 | P0 | Manual booking records cash/direct transfer/unpaid; promo application is denied. |
| OWN-T25 | P0 | Cash refund requires transaction record and owner handover declaration. |
| OWN-T26 | P0 | Reschedule original booking remains protected until valid final transition. |
| OWN-T27 | P0 | Reschedule price increase has 15min proof deadline and requires owner fund verification. |
| OWN-T28 | P0 | Reschedule preserves absolute discount and rejects out-of-scope promo destination. |
| OWN-T29 | P0 | One successful reschedule per booking; only one active request. |
| OWN-T30 | P0 | Refund total across installments never exceeds verified customer funds. |
| OWN-T31 | P0 | Owner refund proof does not self-confirm customer receipt. |
| OWN-T32 | P0 | 48h customer silence does not auto-close refund case. |
| OWN-T33 | P0 | Disputed refund proof remains open pending Super Admin review. |
| OWN-T34 | P0 | Overdue refund restriction affects new bookings on relevant pitch, not unrelated pitches. |
| OWN-T35 | P0 | Suspended owner can still fulfill refunds and respond to disputes. |
| OWN-T36 | P0 | Venue name/address/map edits await Super Admin; old public values remain. |
| OWN-T37 | P0 | Pitch photos validate/scan before publication; pitch video requires admin approval. |
| OWN-T38 | P0 | Photo/video count and file format/size limits are enforced. |
| OWN-T39 | P0 | Evidence remains private and unscanned evidence cannot count as receipt. |
| OWN-T40 | P0 | Owner sees per-field 30,000 IQD/1,250 TRY default price, or audited override. |
| OWN-T41 | P0 | Subscription renewal is not offered before expiry. |
| OWN-T42 | P0 | Three-day grace allows existing obligations but blocks new bookings after grace. |
| OWN-T43 | P0 | Calendar-month anchor handles Jan31→Feb28→Mar31 correctly. |
| OWN-T44 | P0 | Renewal ≤30d late anchors prior expiry; >30d starts reactivation without second trial. |
| OWN-T45 | P0 | Owner subscription proof never activates venue without Super Admin verification. |
| OWN-T46 | P0 | Owner cannot create promo; venue-funded consent is explicit and withdrawable prospectively. |
| OWN-T47 | P0 | Campaign withdrawal protects bookings with receipt uploaded before withdrawal. |
| OWN-T48 | P0 | Saha-funded reimbursement matures 24h after match and settles every seven days per field anchor. |
| OWN-T49 | P0 | Owner cannot mark Saha reimbursement paid; Super Admin requires payout proof. |
| OWN-T50 | P0 | Dispute freezes only affected reimbursement items, not unrelated eligible entries. |
| OWN-T51 | P0 | Partial refund reduces reimbursement proportionally; paid overage becomes venue debt. |
| OWN-T52 | P0 | Venue debt offset never touches customer booking/refund funds. |
| OWN-T53 | P0 | Formal fraud appeal accepts only one within 14 local calendar days, admin decision due 7 days. |
| OWN-T54 | P0 | Ownership transfer needs both consents, verified incoming owner, liability review and admin approval. |
| OWN-T55 | P0 | Former owner loses operational access but can read only their own non-sensitive historic finance. |
| OWN-T56 | P0 | Owner cannot edit or fabricate completed-booking reviews; venue rating weights individual reviews. |
| OWN-T57 | P0 | Currency formatting uses integer IQD/TRY minor units without floating-point errors. |
| OWN-T58 | P0 | Arabic RTL, Turkish and English remain functional on desktop and mobile. |
| OWN-T59 | P0 | Repeated mutation with same idempotency key cannot duplicate bookings, ledger or approvals. |
| OWN-T60 | P0 | After Realtime reconnect, owner UI refetches authoritative booking and financial states. |
| OWN-T61 | P1 | Overview, queues and notifications support empty, loading, error and offline states. |
| OWN-T62 | P1 | Dashboard and Web Push alerts link to correct venue-scoped resource. |
| OWN-T63 | P1 | Owner reports keep unverified, verified, refund, reimbursement and subscription money separate. |
| OWN-T64 | P1 | Accessible keyboard and screen-reader flows cover critical review/refund actions. |
| OWN-T65 | P1 | Owner's security reset revokes applicable sessions and prevents stale access. |
| OWN-T66 | P1 | Reports export only authorized, privacy-minimized records and preserve market currency. |

## 26. End-to-end owner journeys

### J1 — Apply, launch and start trial
Register/verify → create venue and pitches → submit application → Super Admin reviews → owner sees approval → publication begins one-month trial → owner opens calendar and receives first bookings.

### J2 — Verify customer transfer
New proof alert → inspect booking and private receipt → check actual bank/wallet receipt → record verified amount → backend atomically confirms or enters underpayment path → customer notified → overview received amount updates.

### J3 — Reject bad receipt
Inspect proof → reject with reason → customer 30-minute retry and protected slot → replacement proof arrives → review again; or timer expires and slot released without counting initial-hold restriction.

### J4 — Create manual reservation
Select pitch/time → enter offline customer and cash/direct transfer/unpaid status → server checks inventory and subscription → atomic booking → calendar updated; no promo allowed.

### J5 — Decide change request
Open request → compare original/proposed slots and prices → approve or reject within 30-minute candidate hold → if extra money due, await 15-minute upload and verify funds → finalize atomically; failure keeps original booking.

### J6 — Process refund and dispute
Authorized refund case → owner transfers actual amount → uploads proof → customer confirms or disputes → Super Admin adjudicates if needed → case/ledger status updated; silence never confirms.

### J7 — Renew field subscription
Expiry/grace notice → after expiry owner transfers to Saha → uploads proof → pending verification → Super Admin approves/rejects → term updates with correct calendar anchor and late-renewal rule.

### J8 — Consent to venue-funded campaign
Review campaign funding and scope → explicit consent → eligible bookings use promo → owner withdraws consent → new use blocked, existing timely-uploaded/confirmed booking rights preserved.

### J9 — Review Saha reimbursement
Owner views matured ledger → disputes one line with evidence → affected portion frozen → other eligible amounts continue → Super Admin settles every seven days with proof → owner sees paid/offset history.

### J10 — Transfer venue ownership
Current owner requests → incoming verified owner consents → liabilities reviewed/allocated → Super Admin approves → new membership active, previous owner operational access revoked → historic permitted finance read-only.

## 27. Implementation phases — PROPOSED

| Phase | Deliverable | Exit condition |
|---|---|---|
| P1 | Auth, venue switcher, onboarding, access isolation, basic layout | Owner cannot access another venue |
| P2 | Venue/pitch setup, media validation, schedule/calendar | Published rules and slot conflicts safe |
| P3 | Booking list, receipt review, under/overpayment, manual bookings | Atomic booking and money review verified |
| P4 | Reschedule, refunds, dispute/incident handling | No unauthorized paid cancellation or false refund confirmation |
| P5 | Subscription, promo consent, reimbursement ledger | Financial separation and Super Admin authority preserved |
| P6 | Transfer, fraud appeals, reports, notifications | Access revocation and deadlines tested |
| P7 | Localization, accessibility, load/security tests, pilot | All P0 tests pass and external launch gates cleared |

**EXTERNAL VALIDATION BEFORE LAUNCH:** Iraq/Türkiye legal/tax/privacy/retention review, SMS provider delivery, Iraqi receiving methods, Saha subscription receiving accounts, malware scanning pipeline, Web Push browser compatibility, production backup/restore and security review.

## 28. Founder review checklist

- [ ] Approve overall screen inventory and owner navigation (OWN-01 through OWN-22).
- [ ] Confirm Overview priorities and financial card labels.
- [ ] Confirm calendar presentation and manual booking form.
- [ ] Confirm owner receipt review, rejected proof and underpayment UX.
- [ ] Confirm refund/dispute, owner restrictions and Super Admin escalation surfaces.
- [ ] Confirm pitch management, venue edit approvals and media review presentation.
- [ ] Confirm subscription, campaign consent and reimbursement screens.
- [ ] Confirm ownership transfer, appeal and historic access screens.
- [ ] Confirm proposed reporting/export scope and MVP priority.
- [ ] Approve document as a whole or request specific amendments.

**Approval status:** All cited founder business decisions remain **APPROVED**. This standalone `03_VENUE_OWNER_DASHBOARD.md` document remains **DRAFT FOR FOUNDER REVIEW** until explicitly accepted.
