# SAHA — 01 PRODUCT REQUIREMENTS SPECIFICATION (PRD)

**Project:** Saha (ساحة)  
**Status:** DRAFT — for founder review; NOT approved yet  
**Version:** 0.1 | **Date:** 2026-11-17  
**Language:** English (the approved `00_MASTER_PROJECT_CONTEXT.md` is English).  
**Sources:** Approved `00_MASTER_PROJECT_CONTEXT.md`, `SAHA_MASTER_BLUEPRINT_v2_COMPLETE.md`, `SAHA_NEW_DECISIONS_Q01_Q52.md`, and `SAHA_OPEN_ITEMS_AFTER_Q52.md`.  
**Owner:** Saha founder. **Consumers:** Product, design, engineering, QA, Codex.

> **IMPLEMENTATION RULE:** “Approved” below means the business decision is approved, **not** that this draft file has been approved. `[OPEN]` is not a license to improvise. For conflicting historical descriptions, use the latest explicit founder decision. This PRD states WHAT must happen; detailed transitions, API, SQL, RLS and UI belong in subsequent documents. All money, bookings, customer evidence and access-control changes require server-side authorization and auditability.

## 1. Product scope and operating principles

Saha is a two-sided marketplace for discovering and reserving football pitches and managing venues. **Launch publicly and simultaneously in Iraq and Türkiye**, without an artificial limit on the number of venues. Customers use **Flutter on iOS/Android**; venue owners and Saha Super Admin use **Next.js web dashboards**; backend is **Supabase (PostgreSQL, Auth, Storage, Realtime)**.

**Non-negotiable principles**
1. Saha earns **monthly venue subscriptions**, not booking commissions or customer service fees (tax obligations to be reviewed separately).
2. Customer booking payments go **directly to the venue owner**. Saha does not automatically capture them.
3. Uploading a transfer receipt is **not** verification of funds. Only the venue owner verifies customer booking transfers. Only Super Admin verifies owner subscription transfers to Saha.
4. No double-bookings: the server/database is the authority; all active app holds, confirmed app bookings, manual bookings and temporary reschedule holds must conflict correctly.
5. Confirmed bookings, payment evidence, refunds, disputes, subscription decisions and ownership transfers must remain traceable.
6. No paid ranking/Featured venues in MVP; customers can browse without login.
7. Multi-market, multi-language, RTL/LTR and per-market currency must be first-class requirements.

## 2. Actors, permissions and accounts

| ID | Requirement | Acceptance intent |
|---|---|---|
| ACT-01 | Customer can browse anonymously; phone OTP required to complete a booking. | Anonymous users cannot create a paid booking without OTP. |
| ACT-02 | One verified customer account (+964 or +90) can access either market; selected market independent of phone prefix and language. | Switching country does not require another customer account. |
| ACT-03 | One venue-admin account per venue in MVP; no venue staff accounts. An owner may manage multiple venues. | Owner only sees assigned venues. |
| ACT-04 | One Super Admin account in MVP; no separate Support/Finance/Market roles yet. | Super Admin controls platform decisions; role extensibility is preserved. |
| ACT-05 | Super Admin login requires email/password, TOTP MFA and recovery codes. | Without valid MFA no privileged session. |
| ACT-06 | Changing owner phone requires fresh verification of old and new numbers; if old number unavailable, Super Admin performs documented recovery after identity/venue relationship review. | No email-only automatic recovery. |
| ACT-07 | After approved owner phone change, invalidate other device sessions; retain verified current session and notify. | Old device sessions no longer operate. |
| ACT-08 | Customer account deletion/anonymization must respect applicable retention for bookings, finance and disputes in each market. | Personal data minimized while required legal records retained. |

All access must be enforced with backend checks and Supabase RLS, not merely hidden controls.

## 3. Market, localization and search

| ID | Requirement |
|---|---|
| MKT-01 | Launch markets: Iraq and Türkiye; public venue onboarding, subject to venue approval. |
| MKT-02 | Languages: Arabic, Turkish, English; RTL Arabic, LTR Turkish/English; allow explicit language switching. |
| MKT-03 | Device location may suggest a country and prioritize nearby pitches; user may override market, city or district. |
| MKT-04 | Iraq booking prices in IQD; Türkiye prices in TRY. No automatic FX conversion or cross-currency settlement. |
| MKT-05 | Browse venue/pitch photos, facilities, price, address, map, phone and live availability without sign-in. |
| MKT-06 | Smart listing ranking combines proximity, customer ratings and actual slot availability; no single-factor distance-only ranking. |
| MKT-07 | No paid Featured or premium venue placement in MVP; owner cannot purchase ranking position. |
| MKT-08 | If location permission denied, rely on chosen city/district. |
| MKT-09 | Search filters must reflect venue/pitch attributes and available time; exact filter inventory should be locked in customer-app spec rather than fabricated here. |

**[OPEN]** Exact ranking weights, city/district reference data, and final search filter inventory.

## 4. Venue onboarding, approval and pitch management

| ID | Requirement |
|---|---|
| VEN-01 | Any owner can register and prepare a venue; venue cannot appear in public search or accept new bookings until Super Admin approval. |
| VEN-02 | Approval application requires venue name, address, map location, contact phone, pitch photos, hourly price and operating hours. |
| VEN-03 | Proof of ownership and physical visit are **not mandatory for every onboarding**; approval is administrative, not a guarantee of ownership. |
| VEN-04 | Model **venue** and **pitch** separately: one venue can contain multiple pitches, each with its own price, availability and media. |
| VEN-05 | Venue name, address and map location changes after approval require Super Admin review; retain published old values until approved. |
| VEN-06 | Owner may edit pitch photos, hourly price and opening hours without preapproval, provided booked times are not modified. |
| VEN-07 | Each pitch allows at most 10 photos and 1 video; photos publish immediately; video requires Super Admin approval before public display. |
| VEN-08 | Venue/pitch logo is not mandatory. Owner can reorder, remove and choose cover photo. |
| VEN-09 | Hourly pitch price is fixed per hour as configured for the pitch; no dynamic per-customer pricing in MVP. |
| VEN-10 | An owner can manage multiple venues, but each venue maintains its own subscription and records. |

**[OPEN]** File size/format limits, moderation escalation and precise venue facilities taxonomy. Do not invent numeric upload caps.

## 5. Operating hours, availability and calendar

| ID | Requirement |
|---|---|
| CAL-01 | Venue/pitch can operate across 24 hours; owner sets normal start/end hours and closes unwanted slots. |
| CAL-02 | Bookable units are 60 minutes aligned to whole-hour boundaries; consecutive 1–3-hour bookings allowed. |
| CAL-03 | Booking horizon: up to 14 days in advance; minimum lead time: 30 minutes before start. |
| CAL-04 | No mandatory gap/buffer between consecutive bookings. |
| CAL-05 | Owner may block an hour, multiple hours or a whole day with a reason and may reopen only if no conflicts. |
| CAL-06 | Editing opening hours or price cannot alter time/price snapshots of existing confirmed bookings. |
| CAL-07 | Manual bookings (walk-in, phone, WhatsApp) and app bookings use the same authoritative calendar. |
| CAL-08 | Owner dashboard calendar supports day/week/month; week is default. |
| CAL-09 | Availability is validated atomically at hold creation and at other transitions that reserve time; UI display is not a lock. |
| CAL-10 | After reconnecting, client refetches authoritative availability before resuming Realtime updates. |

## 6. Booking hold and confirmation

**Critical states must be designed in `05_BOOKING_AND_PAYMENT_ENGINE.md`; this is the approved product behavior.**

| ID | Requirement |
|---|---|
| BKG-01 | Customer selects pitch, date, contiguous 1–3-hour interval, and either 50% deposit or 100% upfront transfer. |
| BKG-02 | If start is **more than 60 minutes away**, initial hold is **15 minutes**. If start is **30–60 minutes away**, initial hold is **5 minutes**. Under 30 minutes, cannot create a new booking. |
| BKG-03 | Initial hold expires unless the receipt is fully uploaded and registered **before** the server-side deadline; beginning an upload before deadline is insufficient. |
| BKG-04 | Once a validly timed receipt is uploaded, keep slot reserved during owner verification even after the initial 5/15-minute deadline. |
| BKG-05 | If owner rejects a receipt, preserve the slot for a **30-minute** reupload window; absent a new receipt in time, automatically cancel/release. |
| BKG-06 | Owner must verify receipt of actual funds before booking becomes confirmed; no automatic confirmation on upload or timeout. |
| BKG-07 | One active initial hold per customer; 3 expired holds in a rolling 24 hours trigger a 24-hour hold-creation block; Super Admin may override with documented reason. |
| BKG-08 | First successful atomic hold wins a collision; multi-hour holds must block all overlapping hours. |
| BKG-09 | Customer sees confirmation screen after owner approval, including pitch, date/time, address, map location, phone and payment status. |
| BKG-10 | Booking can be placed at any allowed clock time within owner-configured hours, not restricted to conventional daytime. |
| BKG-11 | Booking status, transfer status, refund status and disputes must not be conflated into one Boolean. |

## 7. Customer booking payments and transfer verification

| ID | Requirement |
|---|---|
| PAY-01 | Customer transfers **directly** to venue owner, not to Saha. No automated gateway in MVP. |
| PAY-02 | Allowed payment choices: exactly **50% deposit** or **100% full price**, not an arbitrary partial deposit. Remaining deposit balance is due to venue per agreed process. |
| PAY-03 | Türkiye: owner IBAN/beneficiary details; Iraq: multiple admin-enabled local bank/wallet transfer methods, with owner-configured receiving destinations. |
| PAY-04 | Super Admin can add/enable/disable supported Iraqi transfer methods; owners choose destinations among enabled methods. |
| PAY-05 | Owner may add/modify/enable/disable multiple destinations; adding or changing sensitive destination details requires fresh owner OTP; no advance Super Admin approval. |
| PAY-06 | Customer chooses one receiving destination; save an **immutable snapshot** when hold is created. Subsequent owner edits must not rewrite booking payment instructions. |
| PAY-07 | Owner can approve/reject uploaded proof only after checking actual receipt of money; rejection must include reason and support 30-minute reupload rule. |
| PAY-08 | Underpayment: request missing amount; no confirmed/paid state until required amount is verified. |
| PAY-09 | Overpayment: apply extra first toward outstanding booking balance, then refund/reconcile amount above full booking total, with ledger evidence. |
| PAY-10 | Unreviewed receipts trigger owner reminders and Super Admin escalation at the earlier of **30 minutes after receipt upload** or **60 minutes before match**; upload less than 60 minutes before start escalates immediately. |
| PAY-11 | Never auto-confirm payment just because owner is silent. |
| PAY-12 | Idempotent receipt upload and owner approval, including retry after network loss and simultaneous approval attempts from multiple devices. |
| PAY-13 | If actual transfer arrives after hold expiry without timely registered proof, release slot and open **separate late-transfer financial case**; never revive expired booking automatically. |
| PAY-14 | Late-transfer case: owner responds within **24 hours**, otherwise escalate; outcome is verified refund or a new booking with customer consent if slot available. |
| PAY-15 | Customer can dispute owner's assertion that funds never arrived and submit evidence (images/PDF, reference, date, amount, notes). Original evidence is immutable; supplemental evidence is timestamped. |

**[OPEN]** Precise Iraqi provider list, account fields, validation and legal limits.

## 8. Cancellation, rescheduling, refunds and disputes

| ID | Requirement |
|---|---|
| REF-01 | Customer cancellation **at least 3 hours before** booking start qualifies for refund of **100% of money actually paid**; later cancellation generally does not, except approved exception. |
| REF-02 | Customer may successfully reschedule a booking **once**, with at most one active request. Request must be made at least 3 hours before original start. |
| REF-03 | Preserve original slot while owner reviews proposed new slot; reserve proposed slot temporarily for up to **30 minutes** pending owner decision. |
| REF-04 | If reschedule fails or expires, original confirmed booking remains intact. Price difference is paid or refunded with evidence if reschedule succeeds. |
| REF-05 | Owner cannot unilaterally cancel a confirmed paid app booking; Super Admin-mediated, reasoned process required. |
| REF-06 | Owner-initiated changes to confirmed booking time, when allowed by admin-mediated policy, require reason, customer notification and audit. |
| REF-07 | Owner refunds directly and uploads proof. Customer confirms receipt or disputes. Refund installments allowed, each recorded, without exceeding amount due. |
| REF-08 | Customer silence after **48 hours** does **not** auto-confirm receipt; remind and escalate instead. |
| REF-09 | Refund-specific short chat opens only for the refund issue; Super Admin may review dispute evidence and decide. |
| REF-10 | Once refund is approved and funds/obligation verified, owner has **24 hours** to complete refund with proof. |
| REF-11 | Failure to comply with refund deadline can suspend **new bookings on affected pitch only**, while preserving management of confirmed bookings and showing booking unavailable. |
| REF-12 | Emergency unsafe/unusable pitch: owner reports with evidence; Super Admin reviews, may cancel affected future bookings and initiate full refunds within 24 hours of admin decision. |
| REF-13 | Administrative/financial suspension alone does not cancel already confirmed bookings; unsafe-pitch suspension may require cancellation/refunds. |
| REF-14 | False emergency reporting penalties require substantiated evidence, recorded decision and appeal path. |
| REF-15 | Cancellation/refund rights must not be lost merely because an on-time request is awaiting administrative processing. |

**[OPEN]** Coupon treatment if an already-confirmed discounted booking is rescheduled and its price changes; do not infer.

## 9. Venue subscriptions and restrictions

| ID | Requirement |
|---|---|
| SUB-01 | Exactly **one monthly subscription per venue**, regardless of pitch count. |
| SUB-02 | Super Admin sets default monthly price separately in IQD and TRY and may override any individual venue price. Actual prices are `[OPEN]`. |
| SUB-03 | First month free starts when venue is approved and published. |
| SUB-04 | Send expiry reminders **3 days and 1 day** before expiration. |
| SUB-05 | **3-day grace period** after expiry; once grace ends, prevent new app and manual bookings but keep access to existing confirmed bookings and administrative obligations. |
| SUB-06 | Late renewal anchors to prior subscription expiration, accounting for days elapsed; it does not restart a full month from late payment date. |
| SUB-07 | Owner transfers subscription payment to Saha receiving destination; **only Super Admin** verifies actual funds and approves/rejects proof. |
| SUB-08 | Super Admin may grant, reduce, clear or otherwise adjust subscription days, with reason and audit. |
| SUB-09 | Customer promo codes do not apply to venue subscription fees; subscription coupons deferred. |
| SUB-10 | Subscription restrictions and pitch-specific refund/safety restrictions must remain separately identifiable. |

## 10. Customer promo codes

| ID | Requirement |
|---|---|
| PRO-01 | Only Super Admin creates/manages customer booking promo codes. |
| PRO-02 | Codes can be percentage or fixed-value, with optional maximum discount cap and optional minimum **original** booking value. |
| PRO-03 | Every code has a mandatory expiry date. Scope may be global, country, city, venue or selected pitches. |
| PRO-04 | One code per booking; no stacking. Each customer may use each code once; no mandatory global usage cap. |
| PRO-05 | Discount must **never reduce booking payable total to zero**. |
| PRO-06 | Promo codes work **only for 100% upfront payment**, never for 50% deposit. Switching to deposit removes code, restores original price and notifies customer; does not consume use. |
| PRO-07 | Consume customer’s one-time use **on confirmed booking**, not on code entry/hold. |
| PRO-08 | On refund-eligible cancellation, restore code-use eligibility if code still active/unexpired/applicable; not restored for nonqualifying cancellation. |
| PRO-09 | Super Admin selects funding party: Saha-funded or venue-funded. Venue-funded activation requires **explicit consent from each affected venue owner**. |
| PRO-10 | After first confirmed use, code's discount financial terms and funding party become immutable; Super Admin can deactivate and create replacement. |
| PRO-11 | Deactivation blocks future uses only; preserve discount snapshots on already confirmed bookings. |

**[OPEN]** How venue-funded campaign consent expires/withdraws; precise coupon rescheduling recalculation rule.

## 11. Saha-funded reimbursements, settlements and fraud

| ID | Requirement |
|---|---|
| SET-01 | Saha-funded promo discount creates a **potential** reimbursement to venue, not an instant payment and not a venue subscription credit. |
| SET-02 | Reimbursement becomes eligible **24 hours after match end**, provided no cancellation, refund or dispute blocks it. |
| SET-03 | Aggregate eligible reimbursements in **weekly settlement cycles (every 7 days)** with per-venue ledger and traceable disbursement. |
| SET-04 | Complaint/dispute freezes the affected reimbursement only until Super Admin adjudication; do not automatically cancel merely because complaint was filed. |
| SET-05 | Venue can challenge a reimbursement calculation with reason/evidence; freeze **disputed portion only**, pay undisputed portions on schedule. |
| SET-06 | Super Admin can freeze specific suspicious reimbursements with documented reasons and Audit Log; unrelated reimbursements continue. |
| SET-07 | On refund-eligible cancellation, customer receives only money actually paid; cancel unpaid Saha reimbursement. If already paid to venue, create recoverable venue debt and reconcile. |
| SET-08 | Overdue reimbursement triggers recurring internal alerts/escalation and visible owner status/due date; do not automatically suspend campaigns. |
| SET-09 | Substantiated fraud: cancel fraudulent reimbursement liabilities, seek return of amounts wrongly paid, allow proportionate Super Admin suspension of venue or affected pitches, preserve evidence and appeal. |
| SET-10 | Unpaid fraud debt recorded in venue ledger and can be offset against **future Saha-funded reimbursements**; Super Admin may suspend venue for non-settlement. Never divert customer refunds or customer funds to recover this debt. |
| SET-11 | Super Admin can correct/reduce/waive debt with reasons, evidence and immutable prior/new values in audit ledger. |
| SET-12 | Fraud appeal: **one formal appeal per decision**, within **14 calendar days from notification**. Super Admin decision due within **7 calendar days of submission**. |
| SET-13 | Sanctions/freeze remain active during appeal unless Super Admin modifies/lifts them based on new evidence; appeal alone does not stay enforcement. |
| SET-14 | After formal appeal closes, Super Admin retains authority to correct factual/accounting mistakes discovered later, with full audit history. |

**[OPEN]** Actual bank/wallet method and operational workflow for Saha paying reimbursements, settlement confirmation, and reconciliation.

## 12. Suspensions and operational continuity

| ID | Requirement |
|---|---|
| RST-01 | Suspended pitch accepts no new bookings and owner cannot edit pitch details; owner can still view pitch and historical bookings. |
| RST-02 | During suspension owner **can** process refunds, upload refund proof and respond to refund disputes. |
| RST-03 | Suspending one pitch does not automatically suspend other pitches; venue-wide suspension is a distinct Super Admin action. |
| RST-04 | Existing confirmed bookings remain valid under administrative/financial suspension; safety/unusable condition may require admin cancellation and refunds. |
| RST-05 | All suspensions/reinstatements require reason, scope, timestamp, actor and audit trail. |

## 13. Ownership transfer

| ID | Requirement |
|---|---|
| OWN-01 | Ownership transfer is supported in MVP **only with Super Admin approval**. |
| OWN-02 | Incoming owner must have a verified account; both current and incoming owners must explicitly consent; Super Admin checks identities and relationship/authority. |
| OWN-03 | Sale/assignment contract is not universally mandatory, but Super Admin can request documents case-by-case. |
| OWN-04 | Before approval review existing bookings, debts, refunds and disputes; document responsibility and obtain required consents. Transfer cannot erase debt or automatically transfer legal liability. |
| OWN-05 | Preserve venue, pitches, legitimate reviews, booking history and confirmed bookings; confirmed booking time, price and recorded payments unchanged. Notify affected customers of management change. |
| OWN-06 | Existing venue subscription remains active until its original expiry, with no new subscription fee solely due to transfer. |
| OWN-07 | After execution, revoke former owner's access to transferred venue while preserving their account and permissions for other venues. Prior financial obligations handled by separate secure process. |
| OWN-08 | Rejected/incomplete request can be corrected, supplemented and resubmitted; current owner retains control throughout. |
| OWN-09 | Current owner may withdraw pending transfer before final approval and execution; reversal after execution requires new approved transfer. |
| OWN-10 | Incoming owner rejection closes current request and notifies current owner; new request can be created later. |
| OWN-11 | Every request, evidence, consent, rejection, withdrawal, approval and permission change is auditable. |

## 14. Reviews, notifications and owner/admin dashboards

| ID | Requirement |
|---|---|
| REV-01 | One rating per eligible **completed** booking by the actual customer: 1–5 stars plus text, no images, no later edits. |
| REV-02 | Booking automatically becomes completed after scheduled match end, including no-show; review reminder **1 hour** after end. |
| REV-03 | Reviews can be reported to Super Admin; any moderation decision is recorded. |
| NTF-01 | Customer: in-app and mobile Push. Venue owner: dashboard and Web Push. Super Admin: dashboard, Web Push and email for critical cases. OTP via SMS. |
| NTF-02 | Booking, receipt review, rejection, confirmation, cancellation, reschedule, refund, subscription, suspension, dispute, transfer and promo decisions must notify affected actors as applicable. |
| NTF-03 | Delivery failure does not imply financial success, booking confirmation or customer refund receipt. |
| DSH-01 | Owner dashboard: today's/upcoming bookings, pending approvals, verified money received, subscription status, attention items, calendar, manual bookings, payment destinations, refunds and disputes. |
| DSH-02 | Super Admin dashboard: venue approvals, subscription verification, market settings, video moderation, promo management, reimbursements, fraud/appeals, refund disputes, safety incidents, restrictions, ownership transfer and audit. |

## 15. Security, privacy and resilience

| ID | Requirement |
|---|---|
| SEC-01 | RLS and privileged backend enforcement for every tenant-scoped table, evidence file and financial action. |
| SEC-02 | Store sensitive receipts/dispute evidence in private Storage; customer, relevant venue owner and authorized Super Admin only. |
| SEC-03 | Preserve original financial evidence and timestamped supplemental evidence; avoid silent overwrite/delete of history. |
| SEC-04 | Audit log for subscription approvals/overrides, booking admin changes, refunds, promo financial decisions, suspensions, appeals and ownership transfers. |
| SEC-05 | Use server time for deadlines, UTC for instants and venue-local display for scheduled match times. |
| SEC-06 | Idempotency keys for receipts, approvals, transfers, refunds, reschedules and settlement operations. |
| SEC-07 | Safe concurrency at database transaction level for all slot reservation and state-changing operations. |
| SEC-08 | SMS OTP abuse/rate limits, session revocation and mandatory Super Admin MFA. |
| SEC-09 | Apply market-specific data privacy/retention requirements; minimize exposed personal data. |
| SEC-10 | Validate actual Supabase backup/recovery capability for chosen plan before production. Advanced DR project can be deferred; basic data protection cannot. |

## 16. MVP exclusions and future capabilities

**Not in MVP:** venue staff accounts; separate Support/Finance/Market admin roles; paid featured rankings; automatic booking payment processing; venue subscription coupon codes; automatic foreign exchange; speculative premium placement. Future features must be approved separately before implementation.

## 17. Primary user journeys

### J1 — Customer reserves and pays
Browse anonymously → select market/city/pitch/time → OTP → atomic hold → choose 50% or 100% and owner payment destination → transfer directly → upload proof within hold → owner verifies funds → confirmed booking → customer sees details and reminders.

### J2 — Receipt rejected
Hold → timely receipt → owner rejects with reason → protected 30-minute reupload window → new receipt → owner rechecks; if no replacement in 30 minutes, cancel/release. No silent confirmation.

### J3 — Late transfer
Initial hold expires without registered receipt → slot released → customer reports actual transfer → financial case with evidence → owner checks within 24 hours → refund or new booking with explicit customer consent, or dispute escalated to Super Admin.

### J4 — Customer cancellation and refund
Customer requests cancellation → evaluate timestamp vs 3-hour cutoff → if eligible calculate **actual paid** amount → owner returns money directly with evidence → customer confirms or disputes → escalate if late/nonresponsive. No auto-confirm from silence.

### J5 — Venue subscription
Owner submits transfer proof to Saha → Super Admin verifies receipt → approves/rejects with audit → renew based on previous expiry; after 3-day grace no new bookings until resolved.

### J6 — Saha-funded coupon
Super Admin creates scoped coupon → customer chooses full payment and eligible code → confirmed booking consumes one use → match ends → 24-hour dispute-free eligibility → weekly venue reimbursement; freeze disputed amounts, preserve other payouts.

### J7 — Ownership transfer
Current owner requests transfer → verified new owner explicitly accepts → Super Admin reviews identity and financial obligations → approves and executes atomically → former owner's venue permissions revoked → subscription/bookings preserved → customers notified. Withdrawal/rejection before execution leaves venue unchanged.

## 18. Release-level acceptance gates

1. No overlapping app holds, manual bookings, confirmed bookings or reschedule holds for same pitch/time even under concurrent requests.
2. Upload before deadline preserves slot; upload after deadline does not.
3. Receipt upload never by itself marks booking paid/confirmed.
4. 50%/100% pricing and coupon eligibility calculate correctly and do not produce free bookings.
5. Refund amount never exceeds money actually paid; refund silence never auto-confirms.
6. Expired subscriptions block only new bookings after grace; existing booking obligations remain manageable.
7. Venue/pitch restrictions are correctly scoped and auditable.
8. Owner cannot access another venue's records, receipts or customer data; Super Admin MFA mandatory.
9. Venue ownership transfer does not lose bookings, alter subscription expiry or leak former-owner access.
10. English, Turkish and Arabic including RTL and timezone/currency boundaries pass end-to-end QA.
11. Promo reimbursements are not paid prematurely, duplicated, or taken from customer refund money.
12. All financial decisions and overrides have audit entries and idempotent retries.
13. Unapproved venues cannot appear publicly or accept bookings.
14. Emergency cancellation and refund pathways function even while a pitch is suspended.
15. Saha launch blockers (legal/payment provider/SMS/backup) have explicit signoff.

Detailed automated test cases will be authored in `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`.

## 19. Open decisions and implementation dependencies

| Priority | Item | Handling |
|---|---|---|
| P0 | Monthly subscription default price per market (IQD and TRY) | Founder decision before charging owners |
| P0 | Actual Iraqi transfer methods and account fields | Local payment research/verification before live payment UI |
| P0 | Legal terms, taxation/invoicing, refund/ownership liability, retention for Iraq and Türkiye | Legal review before launch |
| P0 | SMS OTP provider, delivery and costs in both markets | Vendor validation before production |
| P0 | Supabase plan backup and restore guarantees | Validate and test before production |
| P1 | Coupon on reschedule with changed price | Founder decision before enabling coupon-reschedule combination |
| P1 | Venue-funded campaign consent duration/withdrawal | Founder decision before campaigns launch |
| P1 | Saha-funded reimbursement payout and reconciliation mechanics | Operational/finance specification before first payout |
| P1 | Ranking weights, detailed filters, upload limits | Design/engineering specification, not invented policy |
| P1 | Final DB schema, exclusion constraints, RLS, APIs and state machines | `07_DATABASE_AND_BACKEND.md` and `05_BOOKING_AND_PAYMENT_ENGINE.md` |

## 20. Document handoff and change control

- **Approved context:** `00_MASTER_PROJECT_CONTEXT.md` (founder explicitly approved the English version).
- **This file:** `01_PRODUCT_REQUIREMENTS.md` — **awaiting founder review**.
- **Next in review order:** `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, then the app/dashboard and technical documents.
- All unresolved questions must be copied into `14_PENDING_DECISIONS.md` with status/owner/priority.
- Codex must not infer unapproved financial, refund, coupon, liability or access-control policy.
- When later founder-approved decisions supersede a requirement, record revision and update dependent documents and tests. Do not silently change historical decisions.

**Founder review checklist**
- [ ] Scope and launch markets correct
- [ ] Actors and access correct
- [ ] Venue/pitch distinction correct
- [ ] Hold, payment and refund policy correct
- [ ] Subscription, coupon and settlement policy correct
- [ ] Ownership transfer policy correct
- [ ] Open items correctly identified
- [ ] Approve this PRD or request edits

---
**End of draft.**
