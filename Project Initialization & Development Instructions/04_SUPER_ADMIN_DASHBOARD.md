# SAHA — 04_SUPER_ADMIN_DASHBOARD.md
## Next.js Super Admin Dashboard — Product, Operations, Finance, Security and Acceptance Specification

**Version:** 1.0 | **Date:** 2026-11-17  
**Status:** DRAFT FOR FOUNDER REVIEW — not yet approved as a standalone document  
**Language:** English  
**Architecture:** Next.js (Super Admin web), Supabase Auth/PostgreSQL/Storage/Realtime, trusted backend services  
**Markets:** Iraq (IQD, `Asia/Baghdad`) and Türkiye (TRY, `Europe/Istanbul`)  
**Dependencies:** `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `02_CUSTOMER_APP_SPECIFICATION.md`, `03_VENUE_OWNER_DASHBOARD.md` (founder-approved independent-field revision), `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` (revision pending review), `07_DATABASE_AND_BACKEND_v2.1.md` (revision pending review), `08_ROLES_PERMISSIONS_SECURITY.md`.

> **Codex:** Implement the approved founder business rules; this document's navigation, screen layout and component structure are **PROPOSED UX/TECH** until the founder approves this document. Financial, permission and booking changes must be enforced by trusted transactional backend operations, not browser controls. The newest founder decision supersedes older multi-pitch venue descriptions: **one physical football field = one independently listed and subscribed entity**. The legacy database name `venues` may identify one independent field, not a sports complex with child pitches. Never grant multiple fields a shared subscription.

> **FOUNDER-APPROVED AUTH UPDATE (2026-11-20):** Super Admin login is email/password followed by one of three private reusable access codes. This supersedes the older TOTP/recovery-code text below. Codes are hashed server-side, bound to the exact authenticated user and Auth session, rate-limited, revocable, and never represented as AAL2. Session and single-active-admin rules remain in force.

---

## 1. Mission and MVP scope

The Super Admin dashboard is Saha's central operational control plane for independent football fields, customers, owners, bookings, subscription receipts, customer promotions, Saha-funded reimbursement settlements, refunds, disputes, fraud, ownership transfers, policy configuration and audit. The MVP has **one Super Admin account** with platform-wide privileges. Future Support/Finance/Market roles may be modeled but must not be active or granted permissions now.

**APPROVED principles**
1. Saha launches for Iraq and Türkiye; each market has independent currency, receiving methods, operational settings and legal requirements.
2. Each independently listed football field has its **own** subscription, trial, publication status, booking calendar, restrictions and history. One owner may manage multiple fields.
3. Customer booking money goes **customer → field owner**, verified by that owner. Super Admin **does not routinely approve customer receipts**.
4. Owner subscription money goes **owner → Saha**, verified **only by Super Admin**.
5. Saha-funded promotion reimbursement goes **Saha → field owner**, paid **only by Super Admin** with payout proof.
6. Refund money goes **field owner → customer**; Super Admin adjudicates disputed or exceptional cases.
7. All decisions affecting money, access, publication, availability or ownership require appropriate reasons, audit trails and immutable financial evidence.
8. No booking commission, customer service fee, paid ranking, or general-purpose customer/owner chat in MVP.

## 2. Admin navigation and screen inventory — PROPOSED UX

| ID | Route suggestion | Screen | Purpose |
|---|---|---|---|
| ADM-01 | `/admin/login` | Secure sign-in | Email/password, then one of three private access codes |
| ADM-02 | `/admin` | Command center | KPI cards, alerts, escalations |
| ADM-03 | `/admin/fields` | Football-field registry | Search, filter, inspect independent listings |
| ADM-04 | `/admin/field-applications` | Onboarding approvals | Review new field applications |
| ADM-05 | `/admin/field-change-requests` | Listing change approvals | Name/address/map requests |
| ADM-06 | `/admin/media-review` | Video moderation | Approve/reject pitch video |
| ADM-07 | `/admin/owners` | Owner accounts | Identity, memberships, account recovery |
| ADM-08 | `/admin/customers` | Customer support & privacy | Limited lawful customer administration |
| ADM-09 | `/admin/bookings` | Booking oversight | Audit bookings, holds and manual reservations |
| ADM-10 | `/admin/payment-cases` | Payment escalations | Owner inaction, late transfers, disputes |
| ADM-11 | `/admin/refunds` | Refund and cancellation cases | Admin adjudication and exceptions |
| ADM-12 | `/admin/subscriptions` | Field subscriptions | Terms, trial/grace, receipt queue, overrides |
| ADM-13 | `/admin/receiving-accounts` | Saha subscription destinations | Country-specific verified Saha accounts |
| ADM-14 | `/admin/promotions` | Customer promo campaigns | Create, consent, activate/deactivate |
| ADM-15 | `/admin/reimbursements` | Saha reimbursement ledger | Eligibility, freezes, disputes, settlements |
| ADM-16 | `/admin/settlements` | Weekly payout operations | Prepare, transfer, attach proof, reconcile |
| ADM-17 | `/admin/fraud` | Fraud investigations | Evidence, findings, sanctions, debts |
| ADM-18 | `/admin/appeals` | Fraud appeals | Receive, decide, audit |
| ADM-19 | `/admin/ownership-transfers` | Field ownership transfers | Consent, identity, liability, execute |
| ADM-20 | `/admin/restrictions` | Field/customer restrictions | Suspension, hold-abuse overrides, safety |
| ADM-21 | `/admin/notifications` | Alerts and delivery | Inbox, templates, delivery failures |
| ADM-22 | `/admin/reports` | Market/field finance & performance | Reporting and controlled export |
| ADM-23 | `/admin/audit` | Immutable audit explorer | Actor, reason, before/after, evidence |
| ADM-24 | `/admin/settings` | Market and policy configuration | Prices, methods, locales, controls |
| ADM-25 | `/admin/security` | MFA, recovery, sessions | Secure account maintenance |
| ADM-26 | `/admin/privacy` | Retention/deletion/legal holds | Market-specific privacy workflows |

**PROPOSED:** Desktop sidebar grouped as Operations, Finance, Trust & Safety, Configuration and Audit. Every detail page has field ID, market, owner, current restrictions, relevant timeline and links to related cases.

## 3. Authentication and Super Admin security — APPROVED

- Exactly **one active Super Admin** in MVP; authenticate with email/password and one of exactly three high-entropy reusable access codes. No password-only privileged session.
- Store only salted password-grade verifiers. Code authorization must be short-lived, bound to the authenticated user and current Auth session, rate-limited, audited, and revocable. Never represent it as Supabase AAL2 or TOTP.
- Rotation invalidates previous codes and code-authorized sessions. If all codes are lost, only the documented identity-verified database-owner recovery procedure may reset code authorization; no email-only bypass.
- Super Admin sessions expire after **15 minutes inactivity** and **12 hours absolute**; security resets revoke sessions.
- Step-up verification for highly sensitive operations is **PROPOSED TECH**, with short reauthentication windows, and does not replace mandatory MFA.
- Prevent account enumeration, rate-limit attempts, secure cookies, CSRF protections, origin checking, device/session logs and incident alerting.
- OTP used for customer/owner actions: 5-minute validity, 5 incorrect attempts, 60-second resend cooldown, 5 SMS per phone per hour, plus IP/device rate limits.
- Require server-side role check and current session assurance on every privileged mutation. Never trust browser-visible role or client-supplied market/field scope.

**PROPOSED UX:** Security screen supports access-code rotation and successor-code preparation with confirmation and clear forced-logout effects.

## 4. Command center — ADM-02

**Required operational summaries:**
- Field applications awaiting approval; pending restricted profile changes; videos awaiting moderation.
- Booking receipt reviews escalated from owners; cases where match has ended without owner verification.
- Pending subscription proofs and subscriptions approaching expiry/grace termination.
- Refunds due/overdue, unresolved disputes, emergency/unsafe field reports.
- Saha-funded reimbursements maturing, frozen, payable, overdue or awaiting proof.
- Fraud cases, appeal deadlines, ownership transfer approvals, and high-severity security events.

**PROPOSED metrics:** Published/active fields per market, trial/paid/grace/expired fields, booking volume, verified subscription revenue (IQD and TRY **separately**), refund liability cases, payout queue aging. Distinguish **reported**, **verified**, **due**, **paid** and **disputed** amounts.

**PROPOSED UX:** Priority-based queue with due time, responsible role, field, market and next action; show data freshness and refresh after reconnect.

## 5. Independent football-field registry — ADM-03

**APPROVED data model:** Each field is one listing with independent price, calendar, photos/video, reviews, payment destinations, subscription, trial, renewal, restrictions and owner relationship. A field owner can manage multiple listings; **there is no parent facility subscription or multiple child pitches under one subscription**.

**Admin capabilities:**
- Search/filter fields by market, city, district, owner, publication, trial/subscription, restrictions and applications.
- View public listing data, private authorized administration data, approval history, independent subscription state, booking inventory, reviews and audit timeline.
- Publish/unpublish or suspend/reinstate only with authorized transition, documented reason and audit.
- Review exceptional incidents and apply field-specific restrictions without disabling other fields owned by the same person, unless separately justified account-wide action.
- Do not edit historical confirmed booking prices or times through listing edits.

**PROPOSED:** Account-level owner page links to each field separately, never shows one shared “subscription active” toggle for all fields.

## 6. Field onboarding and publication — ADM-04

Two approved onboarding paths:
1. Owner applies and Super Admin reviews, approves and creates/links owner account and independent field listing.
2. Owner self-registers and submits field details/photos/features; field stays unpublished until approval.

**Review checklist:** field name, address/map pin, city/area/market, contact, verified owner account, field photos, fixed hourly price, operating hours, required payment destination setup, duplicate/suspicious listing signals and subscription/trial readiness.

- Proof of ownership or physical visit is **not mandatory for every applicant**; request extra evidence when warranted.
- Approve/reject/request changes with reason, timestamp and reviewer.
- Initial **free calendar month per field** starts on first publication, not draft creation. Re-publication and ownership transfer do not restart trial.
- The first-publication approval action releases every current pitch photo after true-file-type, size and malware checks. The database commits the published field, trial and public photo metadata together; a failed scan, upload or release leaves the field unpublished.
- Public browsing and booking only after publication and relevant entitlement checks.
- **Temporary D39 publication exception:** While owner SMS/OTP is unavailable, an authenticated Super Admin must independently check the field's payment destination through a trusted source, explicitly attest, and record a non-sensitive reason in immutable audit history. An unverified owner phone always requires this current manual-check record for publication, regardless of the separate owner payment-edit OTP setting. That setting was false in Development read-back on 2026-12-01 and was not changed by D39. The phone stays unverified; active owner assignment, verified account, media scanning, listing, hours, market/city, duplicate and subscription/trial checks remain required. Customer booking OTP is unchanged.

**PROPOSED:** Side-by-side listing preview and checklist, with independent publish action only after preconditions pass.

## 7. Restricted profile edits and video moderation — ADM-05/06

- Field **name, address and map location** changes require Super Admin review; previous public values remain until approved.
- Field photos, fixed hourly price and opening hours can be changed by owner without preapproval, but cannot invalidate booked intervals or rewrite confirmed booking snapshots.
- At most **10 photos** and **1 video** per field. Photos can publish after security validation/scanning; **video requires Super Admin approval**.
- Photos JPG/PNG/WebP ≤10 MB, MP4 video ≤100 MB, private evidence JPG/PNG/PDF ≤10 MB.
- Malware scanning, real content-type and size validation occur **before acceptance/exposure**. Unscanned proof cannot be accepted as payment evidence.
- Video rejection includes reason; original submissions and decisions remain auditable.

## 8. Owner and customer account administration — ADM-07/08

### Owners
- View owner memberships across independent fields; one active admin per field.
- Handle old-phone-lost recovery with documented identity and field-relationship verification; no email-only auto-recovery.
- Normal phone change verifies old and new numbers; after approval revoke other sessions, preserve newly verified current session, notify owner.
- Ownership transfer must not implicitly grant access to unrelated fields.

### Customers
- Public browsing without sign-in; phone OTP required to complete booking.
- Support +964/+90 customer accounts across either market; language/phone prefix does not force market.
- Customer deletion/anonymization requests must respect market-specific lawful retention of bookings, payment records and disputes.
- Limit private customer data access to specific support/legal purpose; record administrative access where appropriate.
- Super Admin cannot fabricate a customer review or silently rewrite an immutable review.

## 9. Booking oversight and time safety — ADM-09

**APPROVED:**
- Bookable intervals are contiguous 1–3 hours in 60-minute aligned slots; no gap.
- Minimum 30 minutes before start. Horizon through **end of 14th local calendar day ahead**.
- Initial hold 15 minutes for every eligible start at least 30 minutes away (D38).
- Timely uploaded/registered proof protects slot during owner review.
- Rejected receipt retry: 30 minutes protected. Its expiry **does not** count toward 3 initial hold expiries.
- Underpayment correction: 30 minutes, maximum **2 additional receipt attempts**, slot protected.
- Expired initial holds do not trigger a customer booking restriction (D37); no Super Admin override is needed.
- Manual reservations share same conflict-free inventory and subscription entitlement.
- Repeated local hour shows distinct offset instances; nonexistent local time rejected; confirmed UTC instants preserved.

**Admin oversight:** View state transitions, server deadlines, availability conflict events, manual bookings, customer holds and reasoned restrictions. Never “force confirm” without valid financial/authorization process.

## 10. Customer transfer escalations and late transfers — ADM-10

**Authority separation:** Owner verifies **customer → owner** money. Super Admin oversees disputes and owner inaction, but does not routinely mark customer receipts verified without a documented exceptional adjudication workflow.

**Escalation:**
- Owner receipt review escalates at earlier of **30 minutes after receipt upload** or **60 minutes before match**; upload already within 60 minutes escalates immediately.
- If owner still has not reviewed when match ends, escalate to Super Admin; **never automatically confirm or cancel**.
- Late transfer after expired hold does not resurrect booking; create separate financial case. Owner responds within **24h**, otherwise escalate.
- Late-transfer resolution: documented refund or **new booking with customer consent** and fresh slot availability.
- Customer can dispute nonreceipt with timestamped supplemental evidence; original evidence remains immutable.

**PROPOSED:** Case workbench displays original and supplemental proof, immutable destination snapshot, verified transfer amounts, owner/customer assertions, countdowns, related bookings and decision history.

## 11. Cancellations, refunds and disputes — ADM-11

- Customer cancellation at least **3h** before scheduled start qualifies for **100% of verified customer payment** refunded, not original list price.
- Less than 3h normally nonrefundable except Super Admin-authorized documented exception.
- Owner **cannot unilaterally cancel confirmed paid app booking**. Emergency/unsafe field report requires evidence and Super Admin decision.
- Owner refunds **directly to customer**; approved obligation due within **24h**, installments and proofs tracked. Total refunds ≤ verified customer payment.
- Owner refund proof does not prove customer received money. Customer may confirm/dispute. **48h silence never auto-confirms**; remind/escalate.
- Disputed proof requires Super Admin review; **never auto-close** case.
- Refund-only short chat is limited to that refund/dispute; no general-purpose chat.
- Overdue refund may block **new bookings on affected field only**. Existing confirmed bookings and owner refund/dispute operations remain accessible.
- Administrative/financial suspension does not automatically cancel existing confirmed bookings; unsafe-field intervention may require admin cancellation and full refund within 24h of decision.
- Every exceptional decision requires reason, evidence, customer notice and audit.

**PROPOSED:** Separate “Adjudicate refund” from “Verify customer received money”; keep verified customer payments, obligations, submitted proofs and confirmed refunds as distinct ledger values.

## 12. Field subscription operations — ADM-12/13

### 12.1 Pricing — APPROVED
- One subscription **per independently listed field**; owner with three fields owes three distinct fees.
- Market default **30,000 IQD per Iraqi field per month** and **1,250 TRY per Turkish field per month**.
- Super Admin can update market defaults prospectively and override individual field pricing with mandatory reason and audit.
- First free calendar month starts at first field publication; one trial per field, no second trial after transfer/reactivation.
- Renewal only after expiry; reminders at 3 days and 1 day before.
- 3-day grace after expiry; after grace block new **app and manual bookings for that field**, preserve existing bookings/refunds.
- Renewal ≤30 days late anchored to prior expiry with original day-of-month anchor (Jan31→Feb28→Mar31). >30 days late: new term starts at new payment/approval date; no inactive-period back-pay or free trial.
- Super Admin may grant, reduce, clear or override days/terms with reason and immutable audit.

### 12.2 Subscription payment review — APPROVED
1. Owner chooses **that field's** renewal, transfers money **owner → Saha** to verified market receiving destination, uploads proof.
2. Admin checks actual Saha bank/wallet receipt, amount, reference, field ID and prior payments.
3. Admin approves/rejects with recorded reason where required; rejection provides actionable feedback.
4. Backend atomically records verification, updates **only that field's** entitlement and writes audit.
5. Receipt submission alone **never** activates the field; duplicate proof or click cannot create double renewal.

**EXTERNAL VALIDATION:** Saha receiving accounts for both markets must be configured and verified before launch; do not invent receiving numbers.

### 12.3 Receiving method configuration
- Türkiye: bank/IBAN where legally/operationally supported.
- Iraq owner **customer-payment** destinations: ZainCash, Qi Card, Iraqi bank transfer, with Super Admin able to add supported types. Owner destination changes require fresh OTP, no advance Super Admin approval.
- Saha's **own subscription receiving methods** are a separate configuration from owner receiving methods; never mix them.
- Provider availability, beneficiary requirements, SMS support and legal/tax rules require country-specific validation.

## 13. Customer promo campaign administration — ADM-14

**APPROVED:**
- **Only Super Admin** creates and manages customer booking promo codes; owners do not create them.
- Percent or fixed amount, optional discount cap, optional minimum **original** booking value, **mandatory expiry**, and scope global/market/city/**individual field**.
- One code per booking, one confirmed use per customer/code; no stacking and final payable >0.
- Promos apply **only to 100% upfront app bookings**, not 50% deposits or manual bookings.
- Percentage discounts use exact integer-minor-unit arithmetic, nearest unit with half-up ties; 50% deposit rounds up, though deposit bookings are not promo-eligible.
- Code use consumed **only when booking confirmed**, not on entry/hold/proof upload.
- If proof registered before promo expiry, eligibility is protected during later owner verification; failure does not consume code.
- Refund-eligible cancellation may restore one-use eligibility if code still active/unexpired/applicable; nonqualifying cancellation does not.
- Funding party: **Saha** or **individual field owner**. Venue-funded requires explicit consent **for each affected independent field**; consent withdrawal prospective, preserving bookings with receipt successfully uploaded before withdrawal and confirmed bookings.
- After first confirmed use, financial terms/funder immutable; deactivation affects future uses only.
- Customer promo codes never discount owner subscriptions.

**PROPOSED:** Campaign builder previews affected fields, required owner consents, maximum exposure where configured, sample price math and immutable campaign version history.

## 14. Saha-funded reimbursements — ADM-15/16

### 14.1 Eligibility — APPROVED
- Saha-funded discount creates **potential** field-attributed reimbursement, not instant cash.
- Eligible **24h after match ends** if no cancellation, refund or dispute blocks it. Cancelled bookings without refunds are **not eligible**.
- Weekly settlement every **7 days anchored to first settlement for that independent field**.
- Only Super Admin executes Saha → owner payout; record transfer proof before marking paid.
- Freeze only disputed/suspicious items or portions; unrelated reimbursements proceed.
- Owner may challenge reimbursement calculation with reason/evidence; Super Admin adjudicates.
- If a customer receives partial refund, reduce reimbursement **proportionally to fraction of verified customer payment refunded**.
- Already-paid overcompensation or substantiated fraud creates traceable **field-attributed venue debt** and may be offset against **future Saha-funded reimbursements**, never customer funds.
- Retain original payout transaction; append adjustment/debt/offset entries instead of rewriting history.
- After a dispute closes, Super Admin decides pay/cancel with reason.

### 14.2 Settlement execution
1. Build due batch for a single field's 7-day anchor.
2. Validate maturity, dispute status, frozen portions, verified customer payment/refunds and outstanding permitted offsets.
3. Present gross, withheld, debt offset and net payable in original currency.
4. Admin approves payout, transfers via verified Saha payout destination/process, uploads proof.
5. Trusted backend marks paid after evidence and reconciliation, records idempotency/audit.
6. Notify owner and expose immutable statement.

**PROPOSED:** Batch operations may group display/transfer logistics by owner, but **must not pool entitlement, apply cross-field debt offsets or erase field-level statements** without separately approved policy.

## 15. Fraud, sanctions and debt — ADM-17

- Flag suspected fake receipts, duplicate proof, reimbursement abuse, false safety reports or other documented anomalies.
- A suspicious receipt or expired retry **does not automatically impose fraud restriction**. Super Admin reviews evidence, records reason and decision before applying sanctions.
- Sanctions can target a field, account or relevant scope with documented proportional justification; unrelated fields remain unaffected unless separately sanctioned.
- Field-specific financial restrictions and account-level security restrictions are separate.
- Fraud debt adjustment/reduction/waiver requires reason, evidence and immutable prior/new amounts.
- Already-paid reimbursement later found fraudulent remains as immutable historical payout plus recoverable debt and future reimbursement offset.
- Customer money/refunds are never used to settle Saha reimbursement debt.

## 16. Formal fraud appeals — ADM-18

**APPROVED:**
- **One formal appeal per fraud decision**, filed within **14 calendar days** from recorded decision and when in-app notice is made available.
- Calculate deadlines in affected market's local timezone, retain UTC audit instants.
- Super Admin must decide within **7 calendar days** after submission.
- Appeal does not automatically stay sanctions; Super Admin may adjust/lift them with reason/evidence.
- After closure, Super Admin may correct newly discovered factual/accounting errors with append-only audit, without silently rewriting prior decision.

**PROPOSED:** Appeals queue shows deadline, evidence, sanction impact, owner response and signed decision rationale.

## 17. Field ownership transfer — ADM-19

**APPROVED workflow:**
1. Current owner initiates transfer of **one independently listed field**.
2. Incoming owner has a verified account and explicitly consents; current owner explicitly consents.
3. Super Admin verifies identity, authority and relationship; supporting sale agreement optional unless requested.
4. Review and document outstanding refunds, debts, disputes, historical liabilities and allocation between parties; **Super Admin approves liability allocation** before execution.
5. Admin approves/rejects with reason; backend executes membership change **atomically**.
6. Preserve field's confirmed bookings, review history, subscription expiry, trial consumption, financial/audit records.
7. Revoke previous owner's operational access to transferred field immediately; their other fields are unchanged.
8. Previous owner may access narrowly scoped read-only **their own historical financial records** without customer sensitive data.
9. Notify affected parties/customers as appropriate; no new free trial or subscription reset.

**PROPOSED:** Transfer preview explicitly names the single field ID, not a facility or owner's whole portfolio.

## 18. Restrictions, abuse and safety — ADM-20

- Expired initial holds do not trigger a customer booking restriction (D37). Evidence-based fraud restrictions remain separately reviewed and reasoned.
- Unpaid refund after approved 24h obligation may block **new bookings on affected field only**.
- Expired subscription after grace blocks new app/manual bookings for **that field**.
- Suspended field owner cannot edit restricted field details or take new bookings, but can view history and handle refunds/disputes.
- Suspension of one field does not automatically suspend owner's other fields.
- Unsafe/unusable field incident may require admin-mediated cancellation and refunds; administrative/financial suspension alone preserves existing confirmed bookings.
- Reason, evidence, actor, scope, start/end, notices, appeal path and audit required for restriction transitions.

## 19. Ratings, reviews and public integrity

- One immutable text + 1–5-star review per **completed real booking**; no photos and no post-submission edits.
- Review belongs to **the independent field actually played**. There is no multi-pitch parent venue rating.
- Field rating is average of **all individual eligible reviews equally**; when none, show localized “No reviews yet,” never zero-star average.
- Super Admin may investigate abuse with documented moderation action; no fabricated reviews or retroactive reassignment.
- Smart listing ranking combines distance, rating and availability. No paid featured/premium placement in MVP.

## 20. Notifications and operational escalations — ADM-21

**APPROVED channels:** Super Admin dashboard inbox, Web Push and email for critical events; OTP via SMS for customers/owners. Push/email failure never changes underlying case or financial state.

| Event | Priority | Admin action |
|---|---|---|
| New field application | Normal | Review |
| Pending restricted field edit/video | Normal | Approve/reject |
| Subscription proof submitted | High | Verify actual Saha receipt |
| Subscription grace ending | High | Review outstanding |
| Owner silent on receipt review | High | Investigate/escalate |
| Match ended with unresolved receipt | Critical | Resolve without auto-confirm/cancel |
| Late transfer owner response overdue | High | Financial case |
| Refund overdue/disputed | Critical | Adjudicate |
| Unsafe field report | Critical | Safety review |
| Reimbursement maturity/payout due | High | Settlement |
| Frozen reimbursement dispute | High | Decide affected portion |
| Fraud finding/appeal deadline | High | Review |
| Ownership transfer pending | High | Review liabilities/consents |
| MFA recovery/security event | Critical | Secure recovery |

**PROPOSED TECH:** Durable outbox, delivery deduplication, retries, per-market templates, delivery status and a manual resend action that does not replay business mutations.

## 21. Market configuration — ADM-24

**APPROVED editable policy surfaces:**
- Iraq/Türkiye separate markets, IQD integer dinars and TRY integer kuruş; never use floating point for money.
- Monthly subscription defaults 30,000 IQD and 1,250 TRY **per independent field**; prospectively editable with audited field-specific overrides.
- Supported Iraqi customer receiving method types: ZainCash, Qi Card, Iraqi bank transfer; add/disable providers after operational validation.
- Separate Saha receiving destinations per market for subscription money.
- Country/city/area reference data, enabled field listing status and localized public labels.
- Customer discount code scope, funding, expiry and consent management.
- Legal/tax/invoicing/retention/transfer settings must be **market-specific** and cannot be claimed legally complete before qualified local review.

**Not approved for arbitrary admin editing without change control:** fundamental 3h refund cutoff, 15min holds (D38), 30min retry, 14-day booking horizon, one successful reschedule, 50% deposit, privileged access controls and core payment authority. Treat these as versioned product policies; any change needs founder decision and migration/test updates.

## 22. Reports, financial reconciliation and exports — ADM-22

- Independent-field counts and subscription status by market; owner portfolio drill-down.
- Subscription **verified** receipts vs uploaded/pending proofs; refunds and outstanding obligations.
- Customer booking volume and **owner-verified** booking transfers, never counted as Saha subscription revenue.
- Saha-funded reimbursement pending/eligible/frozen/paid/debt/offset; audit payout proof.
- Financial exports by currency, market, field, date and actor; never combine IQD and TRY into one amount without explicit exchange conversion (not MVP).
- Retain immutable accounting events and corrections. **EXTERNAL VALIDATION:** legal accounting, tax/invoicing, financial retention and export requirements for Iraq/Türkiye.

## 23. Privacy, evidence and retention — ADM-26

- Separate public catalog from private customer PII, payment receipts, refund proofs, owner identity, appeal documents and audit.
- Private evidence JPG/PNG/PDF ≤10 MB, malware/type/size scanned **before acceptance**. Original evidence immutable; supplements timestamped.
- Market-specific retention, deletion/anonymization, legal hold for open disputes and lawful cross-border transfer rules.
- Super Admin access must be purpose-limited, logged for sensitive operations and never exposed through public Supabase APIs.
- Customer account deletion must minimize personal data while preserving legally required booking/finance/dispute records.
- Qualified local legal review for Iraq and Türkiye **required before launch**; this document does not assert compliance.

## 24. Backend/API contracts — PROPOSED TECH

| Operation | Admin action | Required backend guard |
|---|---|---|
| `approveFieldApplication` | Publish independent field | MFA, preconditions, initial trial once, audit |
| `decideFieldChangeRequest` | Accept/reject restricted edit | Previous live values preserved until approval |
| `moderateFieldVideo` | Approve/reject video | Scanned file, reason/audit |
| `decideSubscriptionProof` | Verify Saha receipt | Actual funds, field-specific term, idempotency |
| `overrideFieldSubscription` | Change price/days | Reason, immutable before/after |
| `configureMarketPaymentMethod` | Enable provider type | Provider validation, audit |
| `decideCustomerPaymentDispute` | Exceptional case decision | Owner money authority, evidence, audit |
| `decideExceptionalCancellation` | Cancel paid confirmed booking | Safety/exception reason, refund obligation, notices |
| `decideRefundDispute` | Adjudicate refund | Actual verified funds cap, no silent closure |
| `createPromoCampaign` | Define customer promo | Scope, currency, immutable terms, owner consent |
| `decideReimbursementDispute` | Release/freeze affected entries | No unrelated freeze |
| `executeReimbursementPayout` | Saha transfer | Verified eligibility, proof, field-level ledger |
| `recordFraudDecision` | Sanction/debt | Evidence, scope, reason, appeal notice |
| `decideFraudAppeal` | Decide one formal appeal | Deadline, no hidden state rewrite |
| `executeFieldOwnershipTransfer` | Change owner | Both consents, verified recipient, liabilities, atomic membership |
| `setRestriction` | Restrict field/account | Scope, reason, customer obligations preserved |
| `recoverOwnerPhone` | Identity-verified owner recovery | Documented evidence, session revocation |
| `recoverSuperAdminMFA` | Exceptional recovery | Identity-verified procedure, no SMS/email-only bypass |

**Security invariants:** Every mutation uses role/session/MFA checks, narrow backend transaction, scoped idempotency key, immutable audit event, relevant evidence and atomic authorization. RLS must enforce resource isolation even if a frontend route is bypassed. Do not expose service-role keys to browsers.

## 25. Suggested Next.js implementation — PROPOSED TECH

```text
apps/admin-web/
  app/
    [locale]/
      admin/
        login/
        (dashboard)/
          page.tsx
          fields/
          field-applications/
          field-change-requests/
          media-review/
          owners/
          customers/
          bookings/
          payment-cases/
          refunds/
          subscriptions/
          receiving-accounts/
          promotions/
          reimbursements/
          settlements/
          fraud/
          appeals/
          ownership-transfers/
          restrictions/
          notifications/
          reports/
          audit/
          settings/
          security/
          privacy/
  features/
    auth-mfa/
    field-registry/
    onboarding/
    booking-oversight/
    subscriptions/
    promotions/
    settlements/
    refunds/
    trust-safety/
    ownership-transfer/
    audit/
    market-config/
  components/
    layout/
    data-tables/
    case-workbench/
    financial-ledger/
    evidence-viewer/
    audit-timeline/
  lib/
    supabase/
    authz/
    api/
    i18n/
    money/
    timezone/
    validation/
  tests/
    unit/
    integration/
    e2e/
```

**PROPOSED:** Next.js App Router, TypeScript strict mode, typed database contracts, server-side data access boundaries, schema validation, accessible UI, event outbox and reconciliation workers. No browser writes directly to privileged finance/audit tables.

## 26. Acceptance tests — Super Admin MVP

| ID | Priority | Expected result |
|---|---|---|
| ADM-T01 | P0 | Super Admin cannot enter privileged dashboard without password and one valid private access code. |
| ADM-T02 | P0 | Wrong, throttled, expired, revoked, rotated, or other-session codes do not authorize access. |
| ADM-T03 | P0 | Code recovery requires documented identity verification and privileged audited recovery; no email-only bypass. |
| ADM-T04 | P0 | Session expires at 15min inactivity or 12h absolute. |
| ADM-T05 | P0 | Owner cannot access Super Admin routes/API even by direct URL. |
| ADM-T06 | P0 | One owner can manage three independent fields, each with a separate subscription. |
| ADM-T07 | P0 | Field A renewal never activates field B. |
| ADM-T08 | P0 | Field A expired after grace blocks only its new app/manual bookings. |
| ADM-T09 | P0 | Application approval publishes one independent field, releases every current photo after file/security checks, and starts its one-time trial atomically; any failed photo check/release leaves the field unpublished. |
| ADM-T10 | P0 | Re-publication or ownership transfer never restarts trial. |
| ADM-T11 | P0 | Field name/address/map edit remains pending until admin approval. |
| ADM-T12 | P0 | First publication releases every current photo after scan; later photo changes follow the release flow; video requires admin approval. |
| ADM-T13 | P0 | Upload limits/real type/malware scan reject invalid evidence/media. |
| ADM-T14 | P0 | Super Admin subscription approval requires actual Saha funds verified, not proof alone. |
| ADM-T15 | P0 | Subscription price defaults are 30,000 IQD/1,250 TRY per field with audited override. |
| ADM-T16 | P0 | Renewal only after expiry; 3-day grace, 3/1-day reminders. |
| ADM-T17 | P0 | Renewal ≤30d late anchored to prior expiry; >30d starts new term without second trial. |
| ADM-T18 | P0 | Original Jan31 monthly anchor resumes Mar31 after Feb adjustment. |
| ADM-T19 | P0 | Admin cannot silently confirm customer→owner payment merely from uploaded proof. |
| ADM-T20 | P0 | Unreviewed receipt escalates at earlier of 30min after upload/60min before match. |
| ADM-T21 | P0 | Receipt still unresolved after match end is escalated, never auto-confirmed/cancelled. |
| ADM-T22 | P0 | Rejected proof retry is 30min and expiry excluded from initial-hold restriction count. |
| ADM-T23 | P0 | Underpayment correction is 30min, max 2 additional receipt attempts. |
| ADM-T24 | P0 | Three expired initial holds do not block new booking creation after the customer has no active booking. |
| ADM-T25 | P0 | No overlapping app/manual/hold/reschedule slot claims for same field. |
| ADM-T26 | P0 | Exceptional paid booking cancellation requires admin reason/evidence and refund handling. |
| ADM-T27 | P0 | 3h customer cancellation cutoff refunds actual verified customer payment. |
| ADM-T28 | P0 | Refund installments never exceed verified customer payment. |
| ADM-T29 | P0 | Customer silence 48h never auto-confirms refund; disputed proof never auto-closes. |
| ADM-T30 | P0 | Overdue refund restriction affects only the relevant field's new bookings. |
| ADM-T31 | P0 | Admin-created promo only for 100% upfront app booking, never deposit/manual. |
| ADM-T32 | P0 | Promo eligibility locked by timely receipt before expiry; consumed only on confirmation. |
| ADM-T33 | P0 | Venue-funded consent is separate for each field and withdrawal prospective. |
| ADM-T34 | P0 | Promo financial terms/funder immutable after first confirmed use. |
| ADM-T35 | P0 | Reimbursement matures 24h after match end if eligible, excluding cancelled without refund. |
| ADM-T36 | P0 | Settlement every 7 days anchored to first settlement for each independent field. |
| ADM-T37 | P0 | Only Super Admin marks reimbursement paid after recording actual transfer proof. |
| ADM-T38 | P0 | Disputed reimbursement freezes only affected entry/portion. |
| ADM-T39 | P0 | Partial refund reduces reimbursement proportionally; paid overage becomes debt. |
| ADM-T40 | P0 | Fraud debt offset uses only future Saha reimbursements, never customer funds. |
| ADM-T41 | P0 | Fraud restriction requires evidence/reason/admin decision, not automatic suspicion. |
| ADM-T42 | P0 | One formal appeal within 14 local calendar days, decision within 7 days. |
| ADM-T43 | P0 | Ownership transfer requires both consents, verified new owner, liability allocation, admin approval. |
| ADM-T44 | P0 | Transfer preserves booking/subscription/history, revokes old operations, permits limited non-PII historic finance. |
| ADM-T45 | P0 | Suspended field still permits refund/dispute obligations; other fields unaffected. |
| ADM-T46 | P0 | Review attaches to actual independent field; no fabricated or editable review. |
| ADM-T47 | P0 | IQD and TRY remain separate integer-minor-unit ledgers, never floats. |
| ADM-T48 | P0 | All privileged financial/ownership actions are idempotent, transactional and audited. |
| ADM-T49 | P0 | Sensitive evidence and customer PII never exposed through public queries. |
| ADM-T50 | P0 | Server enforces timezone booking horizon and DST duplicate/nonexistent hours. |
| ADM-T51 | P1 | Arabic RTL, Turkish and English render correctly in all admin screens. |
| ADM-T52 | P1 | Inbox/push/email delivery failures do not change business state. |
| ADM-T53 | P1 | Reports distinguish verified Saha revenue from customer-to-owner transfers. |
| ADM-T54 | P1 | Command center shows deadlines, aged queues and last refresh time. |
| ADM-T55 | P1 | Browser reconnect refetches authoritative state before sensitive actions. |
| ADM-T56 | P1 | Critical admin decisions are keyboard accessible and screen-reader usable. |

## 27. End-to-end operational journeys

**J1 — Approve independent field:** Review applicant → verify completeness → approve → publish one field → start its own first-month trial → notify owner.

**J2 — Review subscription receipt:** Owner uploads proof for field A → admin verifies actual Saha funds → approve → only field A entitlement extends → audit.

**J3 — Owner receipt inaction:** Owner does not verify customer transfer → threshold escalation → admin examines evidence/contacts owner → records case outcome without automatic payment confirmation.

**J4 — Exceptional cancellation:** Unsafe field report → inspect evidence and affected bookings → admin decision → customer notice → authorized refund obligations → owner proof/customer confirmation or dispute.

**J5 — Launch venue-funded campaign:** Define promo for selected independent fields → request explicit consent for each → activate eligible scope → preserve existing timely-uploaded bookings after prospective withdrawal.

**J6 — Settle Saha reimbursement:** Mature eligible entries → inspect freezes/offsets → transfer Saha funds → upload proof → mark paid with immutable ledger and owner notice.

**J7 — Resolve fraud:** Investigate evidence → record proportionate sanction/debt → notify → one formal appeal within 14 days → decide within 7 days → audit corrections.

**J8 — Transfer a field:** Verify both parties and liabilities → approve atomic transfer of one field → preserve subscription/history → revoke old owner's operational access → limited historical financial read-only.

**J9 — Restore owner phone access:** Old phone lost → identity/field relationship review → supervised recovery → verify new phone → revoke other sessions → notify and audit.

**J10 — Configure a market:** Validate Iraq/Türkiye payment method and Saha receiving account → apply audited configuration → test provider operation before enabling.

## 28. Delivery phases — PROPOSED

| Phase | Work | Exit gate |
|---|---|---|
| A | Admin auth, MFA, session security, audit base | P0 security tests pass |
| B | Field registry, onboarding, profile/video approvals | Field independence and publication tests pass |
| C | Subscription proof verification, pricing, trial/grace | No cross-field activation |
| D | Booking oversight, escalations, refunds and safety | No false payment verification or unauthorized cancellation |
| E | Promo builder, consent, reimbursement and settlement | Financial ledger and payout tests pass |
| F | Fraud, appeals, ownership transfers, restrictions | Atomic transitions and evidence/audit complete |
| G | Reports, notifications, market config, privacy | Legal/provider validation and operational pilot |

**External launch gates:** Local legal review (Iraq/Türkiye), verified Saha receiving accounts, Iraqi customer payment provider feasibility, SMS OTP provider tests, malware scanning, Web Push compatibility, backup/restore testing, financial reconciliation and security penetration review.

## 29. Founder review checklist

- [ ] Approve 26-screen navigation and proposed work queues.
- [ ] Approve overview cards, prioritization and reports.
- [ ] Confirm field onboarding/approval and restricted-edit/video moderation workflows.
- [ ] Confirm owner recovery and customer privacy administration.
- [ ] Confirm subscription receipt verification and field-level overrides.
- [ ] Confirm customer promo builder, field consent and Saha reimbursement settlement workflow.
- [ ] Confirm booking escalation, exceptional cancellation/refund and safety processes.
- [ ] Confirm fraud, appeal, sanctions and field ownership transfer screens.
- [ ] Confirm market configuration and audit/security UI.
- [ ] Approve this document as a whole or request targeted changes.

**Document approval:** Pending explicit founder acceptance. Existing founder-approved decisions are preserved, including **independent subscription per football field**.
