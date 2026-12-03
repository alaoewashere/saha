# SAHA — 00 MASTER PROJECT CONTEXT

**Status:** Draft for founder review (not yet approved as final)  
**Version:** 0.1  
**Updated:** 2026-11-17  
**Audience:** Founder, product/design/engineering team, Codex  
**Purpose:** Define what SAHA is, why it exists, its scope, markets, operating model, confirmed constraints, and document hierarchy. Detailed rules live in subsequent specifications.

> **IMPORTANT FOR CODEX:** This is context, not permission to invent product decisions. Preserve confirmed requirements, label unresolved matters `[OPEN]`, and ask before implementing business rules that affect money, bookings, access, or legal liability. Later approved decisions supersede earlier contradictory statements. The current master blueprint is the evidence source for detailed rules.

## 1. Product identity

**Product name:** Saha (ساحة).  
**Product category:** Two-sided football-pitch discovery, booking, and venue-management platform.  
**Launch markets:** Iraq and Türkiye, publicly in both countries from the first launch.  
**Primary customer experience:** Mobile application for iOS and Android.  
**Primary operator experience:** Web dashboards for venue owners and Saha Super Admin.

Saha enables customers to discover football pitches, inspect prices and open time slots, reserve time, pay a deposit or the full price **directly to the venue owner**, and track their booking. It enables owners to publish/manage facilities, pitches, availability, manual and app bookings, payment evidence, refunds, and subscriptions. Saha administration approves venues, verifies **venue subscription payments to Saha**, resolves disputes, and enforces platform policies.

### 1.1 Problem statement

- Customers need a consistent way to find real, bookable football pitches and avoid phone/message-based uncertainty.
- Venue owners need a shared calendar for walk-in/phone bookings and app bookings, with collision prevention and payment verification.
- The platform must support local manual bank/wallet transfer workflows where automated payment processing is not available.

### 1.2 Intended outcomes (not invented numerical targets)

- Customers can browse without signing in, then verify their phone when booking.
- Owners can reliably accept bookings without double-booking.
- Booking and payment status reflect **verified funds**, not merely an uploaded screenshot.
- Platform decisions and financial adjustments are auditable.
- The product operates in Arabic, Turkish, and English, with correct RTL/LTR support.

No conversion, revenue, traffic, or growth targets have been approved; such metrics remain planning inputs, not product promises.

## 2. Markets, language, currency and identity

| Dimension | Approved direction |
|---|---|
| Launch geography | Iraq and Türkiye together; public launch, not invite-only |
| Market selection | User may select/change market; location may suggest it but does not lock it |
| Account vs market | Phone number prefix or UI language does not determine the selected market |
| Supported customer phone identities | +964 and +90; a verified account may access either market |
| Languages | Arabic, Turkish, English |
| Layout | RTL Arabic; LTR Turkish/English; language switch supported |
| Booking currency | IQD in Iraq, TRY in Türkiye |
| FX | No automatic currency conversion across markets |
| Times | Store instants in UTC; present venue-local time and timezone explicitly |

Taxes, invoicing, retention, and legal responsibilities must be checked separately for each market. Do not assume Iraq and Türkiye have identical regulations.

## 3. Product surfaces and approved technology

| Surface | Technology | Purpose |
|---|---|---|
| Customer mobile app | **Flutter** | Discovery, booking, payments evidence, booking management, notifications, reviews |
| Venue-owner dashboard | **Next.js** | Venue/pitch setup, calendar, transfer verification, subscriptions, refunds, reporting |
| Super Admin dashboard | **Next.js** | Venue approval, policy/market administration, subscription verification, disputes, fraud, audits |
| Backend and database | **Supabase** | PostgreSQL, Auth, Storage, Realtime; server-side privileged operations where needed |

Technology above is approved. Monorepo layout, hosting strategy, SMS provider, specific notification provider, SQL schema, and deployment details are **proposals or `[OPEN]`** until their technical documents are reviewed. Realtime updates do not replace authoritative server transactions.

## 4. Actors and MVP access model

### 4.1 Customer

- May browse venues, prices, and availability without creating an account.
- Must complete phone OTP verification to finalize a booking.
- May view own bookings, submit payment proof, request eligible cancellation/reschedule/refund, and review completed bookings.

### 4.2 Venue owner / Venue Admin

- One administrative owner account per venue in MVP; **no staff role** at launch.
- Manages venue and its multiple pitches, schedules, manual bookings, transfer destinations, booking payment verification, and customer refunds.
- Venue subscription payments to Saha are **not self-approved**; only Super Admin verifies receipt.
- An account may be associated with other venues; transfer of one venue must not disable access to unrelated venues.

### 4.3 Saha Super Admin

- One full-access Super Admin account at MVP; no separate Support/Finance/Market Manager roles yet.
- Uses email/password with mandatory TOTP MFA and recovery codes.
- Approves venues, reviews video submissions, verifies owner subscription transfers, handles disputes/restrictions, manages customer promo codes and reimbursement processes, and records reasons in an audit trail.

**Authorization is enforced on the server and in RLS, not merely by hidden UI elements.**

## 5. Business model and financial boundary

**Saha's approved revenue model is a monthly subscription per venue/facility**, regardless of how many pitches that venue contains. There is no platform commission on customer bookings and no Saha customer service fee in the MVP. The Super Admin can set country-specific default monthly prices and override a specific venue's price. **The actual IQD and TRY subscription amounts are `[OPEN]`.**

Newly approved/published venues receive a one-month free period. A three-day grace period follows expiry; after grace, new bookings are blocked but existing confirmed bookings remain manageable. Renewals are anchored to the previous expiry; Super Admin can adjust days with documented reasons.

### 5.1 Customer payment is not Saha subscription payment

- Customer booking funds transfer **directly to the venue owner**, not to Saha.
- Customer chooses **50% deposit or 100% upfront**. Deposit balance is paid at the venue under the established policy.
- Owner manually verifies actual receipt before booking confirmation; an uploaded receipt is not proof of settlement by itself.
- Venue owner transfers their **subscription fee to Saha**, and only Super Admin verifies that fee.
- Customer promo codes apply to eligible bookings, **not venue subscription invoices**.
- Saha-funded promo discounts can create a separate **reimbursement payable from Saha to the venue**; these are tracked and settled weekly, subject to eligibility and fraud/dispute holds.

Never combine customer booking funds, Saha subscription receipts, and promo reimbursement liabilities in a single ambiguous ledger.

## 6. Venue and pitch structure

**Venue/facility** is the subscription, ownership, and operational entity. A venue can contain multiple **pitches**, each with its own availability and pricing. Do not model each pitch as a separate subscribing venue.

- Any owner may register and prepare a venue; it is not public/bookable until Super Admin approval.
- Initial submission includes basic venue identity, address/map location, contact, pitch photos, prices, and operating hours. No mandatory proof of ownership or mandatory in-person inspection for all applicants.
- After approval, changing venue name/address/map location requires Super Admin approval; existing public values remain until approved.
- Routine pitch photo, hourly price, and availability edits can take effect without admin preapproval, subject to protections for confirmed bookings.
- Per pitch: maximum **10 photos and 1 video**. Photos publish without preapproval; video requires Super Admin approval. No venue logo required in MVP.
- Pitch suspension affects that pitch by default, not every pitch in the venue; restrictions and exception workflows must be modeled explicitly.

## 7. Booking lifecycle — high-level context

1. Customer browses venues, available slots, prices and details without login.
2. Customer verifies phone when committing to booking.
3. Customer selects a continuous **1–3 hour** booking using 60-minute aligned slots, at most **14 days** in advance and at least **30 minutes** before start.
4. Server atomically checks availability and places a temporary hold for **15 minutes** at every eligible start time (30 minutes or more ahead); the near-start 5-minute hold is superseded by founder decision D38.
5. Customer chooses 50% or 100% transfer and receives a snapshot of the owner's selected payment destination; uploads receipt before hold deadline.
6. Receipt uploaded in time keeps slot reserved while owner checks actual funds. Rejected receipt allows **30 minutes** for corrected proof; failure releases slot.
7. Booking becomes confirmed **only when owner verifies receipt of required funds**. Confirmation shows details/contact/location.
8. Manual venue bookings and app bookings share one collision-safe calendar; Realtime is for display updates, not booking authority.
9. Cancellation/reschedule/refund paths follow detailed policies in `05_BOOKING_AND_PAYMENT_ENGINE.md` once authored.

The booking engine must be transactional and idempotent. Expired holds cannot be revived by late payment; a separate financial case handles money sent after expiry.

## 8. Essential customer and owner policies

- Customer cancellation at least **3 hours** before start: full refund of **amount actually paid**. Later cancellations are normally nonrefundable except approved exceptions.
- One successful reschedule per booking; one active reschedule request; original slot protected until new slot confirmed; owner has 30 minutes to decide the alternative.
- Venue owner cannot unilaterally cancel a paid, confirmed app booking; escalation and documented Super Admin workflow required.
- Refunds are paid by the responsible venue owner directly, with evidence, customer confirmation/dispute, and Super Admin escalation. Customer silence does not equal refund confirmation.
- Ratings: **1–5 stars plus immutable text, no images**, available only after an actually completed booking. Match end marks booking completed even if customer was a no-show; review reminder one hour later.
- Ranking uses proximity + ratings + availability; no paid featured/premium ranking in MVP.

## 9. Promo codes, settlements, and integrity

- Super Admin exclusively creates/manages customer booking promo codes.
- Codes can be fixed or percentage, optionally capped, with mandatory expiry, optional minimum booking value, and geographic/venue/pitch scope.
- One use per customer per code, one code per booking; never reduce payable booking total to zero.
- Promo codes work **only for 100% upfront payment**, never 50% deposit. Changing to deposit removes the code.
- Funding is either **Saha-funded** or **venue-funded**. Venue-funded campaigns require explicit consent from each affected venue before activation.
- Saha-funded reimbursement is eligible **24 hours after the match ends**, if not cancelled/refunded/disputed, then enters a **7-day weekly settlement cycle**.
- Disputed/suspicious reimbursements can be frozen individually while undisputed amounts continue. Fraud-related debts, offsets, sanctions and appeals require auditable ledgers and reasons.
- Venue fraud appeal: **one formal appeal per decision**, filed within **14 calendar days of notification**; Super Admin decision within **7 calendar days of filing**. Sanctions remain during review unless Super Admin modifies them based on evidence.

Precise accounting and fraud state machines belong in `06_SUBSCRIPTIONS_AND_DISCOUNTS.md` and `07_DATABASE_AND_BACKEND.md`.

## 10. Venue ownership transfer

Ownership transfer is allowed only after **Super Admin approval**, identity/authority checks, and explicit consent from both owners. A sale contract is not mandatory for every transfer, though extra documentation may be requested.

- Venue profile, pitches, legitimate reviews, historical records, and existing **confirmed bookings** remain intact; customers are notified of management change.
- Existing venue subscription continues to its original expiration date, without a new transfer fee or reset.
- Existing debts, refunds, and disputes must be documented, allocated with valid necessary consents, and handled without harming customer rights. Transfer does not erase obligations or automatically assign legal liabilities.
- Former owner retains their account and unrelated venues but loses all access to the transferred venue after execution.
- Rejected/incomplete transfer requests can be corrected and resubmitted; current owner remains in control.
- Current owner may withdraw before final approval and execution.
- If incoming owner rejects, close that request; a new request may be made later.
- Every approval, rejection, cancellation, consent and access change is audited.

## 11. Notifications, privacy, security and reliability principles

- Customer: in-app and mobile push; venue owner: dashboard and Web Push; Super Admin: dashboard, Web Push, and email for critical events; OTP via SMS.
- Notification delivery must never itself trigger confirmation of payment or other privileged state changes.
- Receipts, refund evidence and dispute files are private and restricted to authorized parties.
- Protect phone identities, enforce OTP rate limits, log sensitive admin decisions, and apply least-privilege RLS.
- Customer account deletion/anonymization must respect market-specific legal retention obligations for financial/dispute records.
- Implement idempotency for sensitive commands, server timestamps for deadlines, atomic overlap prevention, and reconnect reconciliation.
- Supabase backup/restore capabilities and recovery procedures must be verified for the selected plan before launch; advanced DR design may follow later.

## 12. MVP scope boundaries

### Included at launch

- Public Iraq/Türkiye discovery, pitch details and availability.
- Flutter customer booking, OTP, manual transfer proof, booking lifecycle and reviews.
- Next.js owner operations, manual calendar bookings, payment verification, subscription management and refunds.
- Next.js Super Admin venue approval, subscription verification, disputes, media approval, customer promo campaigns, fraud controls and ownership transfer.
- Multilingual UI and secure audit trails.

### Explicitly not MVP / deferred

- Venue staff accounts and additional specialized Saha admin roles.
- Paid Featured/Premium venue ranking or buying a higher search position.
- Automatic customer payment gateway capture as the authoritative booking flow.
- Promo codes for venue-owner subscription payments.
- Optional future features discussed elsewhere are not commitments unless separately approved.

## 13. Source-of-truth and document navigation

The documentation set is planned as follows:

| File | Responsibility |
|---|---|
| `00_MASTER_PROJECT_CONTEXT.md` | Product identity, context, boundaries, glossary, global rules (this file) |
| `01_PRODUCT_REQUIREMENTS.md` | Feature requirements and approved business rules |
| `02_CUSTOMER_APP_SPECIFICATION.md` | Flutter customer flows and screens |
| `03_VENUE_OWNER_DASHBOARD.md` | Owner web dashboard |
| `04_SUPER_ADMIN_DASHBOARD.md` | Super Admin web dashboard |
| `05_BOOKING_AND_PAYMENT_ENGINE.md` | Booking, holds, receipts, reschedules, refunds, state machines |
| `06_SUBSCRIPTIONS_AND_DISCOUNTS.md` | Venue subscriptions, promo codes, funding, reimbursements, fraud |
| `07_DATABASE_AND_BACKEND.md` | PostgreSQL schema, APIs, RLS, storage, jobs |
| `08_ROLES_PERMISSIONS_SECURITY.md` | Roles, permissions, auth, security controls |
| `09_UI_UX_DESIGN_SYSTEM.md` | Visual design, accessibility, localization, UX conventions |
| `10_NOTIFICATIONS_AND_REVIEWS.md` | Notification triggers and review rules |
| `11_TECHNICAL_ARCHITECTURE.md` | Application architecture and integrations |
| `12_TESTING_AND_ACCEPTANCE_CRITERIA.md` | Acceptance tests, edge cases, nonfunctional verification |
| `13_DEVELOPMENT_ROADMAP.md` | Delivery sequence and dependencies |
| `14_PENDING_DECISIONS.md` | Unresolved product, legal and vendor decisions |
| `AGENTS.md` | Codex implementation instructions and guardrails |

**Document precedence:** (1) latest explicit founder-approved decision, (2) approved specific-domain spec, (3) approved product requirements, (4) this context, (5) earlier blueprint/history. When documents conflict, flag and resolve before implementation. A draft spec cannot silently override an approved decision.

**Status:** Only this `00` file is being drafted in this workflow; the other 15 named documents are **not yet delivered or approved** merely because they are listed here.

## 14. Known unresolved decisions and external checks

These are not permission for Codex to make assumptions:

1. `[OPEN / BUSINESS]` Default monthly subscription price in IQD and TRY.
2. `[OPEN / MARKET]` Supported Iraqi bank/wallet destinations, exact payment fields, operating limitations.
3. `[OPEN / LEGAL]` Tax, invoicing, privacy, record-retention and ownership-transfer legal arrangements for each country.
4. `[OPEN / PRODUCT]` Discount treatment when a confirmed discounted booking is rescheduled and price changes.
5. `[OPEN / PRODUCT]` Venue-funded promo consent expiry/withdrawal rules.
6. `[OPEN / OPERATIONS]` Operational payout and reconciliation mechanics for Saha-funded reimbursements.
7. `[OPEN / INTEGRATION]` SMS OTP provider and push/email services in both countries.
8. `[OPEN / ENGINEERING]` Final database constraints, state transitions, ranking weights, media limits, deployment and backup approach.

Track detailed status and owner in `14_PENDING_DECISIONS.md` when authored. Until then, use `SAHA_OPEN_ITEMS_AFTER_Q52.md` as the available checklist.

## 15. Glossary

| Term | Meaning |
|---|---|
| **Venue / منشأة** | Facility/business with one subscription, one owner-admin role in MVP, potentially multiple pitches |
| **Pitch / ملعب** | Individual bookable football field within a venue |
| **Customer / عميل** | End user who discovers and books pitches |
| **Hold / حجز مؤقت** | Atomic, time-limited protection of a requested slot before final confirmation |
| **Receipt / إيصال** | Customer-submitted evidence of transfer; not itself proof that funds arrived |
| **Confirmed booking** | Booking for which required transferred funds were verified by owner |
| **Subscription** | Monthly fee owed by venue to Saha; separate from customer booking payments |
| **Promo reimbursement** | Saha-funded discount amount owed to venue after eligibility checks |
| **Super Admin** | Platform administrator with privileged approval and audit responsibilities |
| **Audit Log** | Append-only record of sensitive actions, evidence and reasons |
| **MVP** | Approved initial product scope, not a placeholder for all imaginable features |

## 16. Review checklist for the founder

- [ ] Product identity, markets, language and currency are correct.
- [ ] Revenue model and payment custody are accurately separated.
- [ ] Venue vs pitch distinction and user roles are correct.
- [ ] MVP scope and deferred items are accurate.
- [ ] Ownership transfer and financial risk are described correctly.
- [ ] `[OPEN]` items are truly unresolved; no business decision was invented.

**Review outcome:** Pending founder approval. Once approved, proceed to `01_PRODUCT_REQUIREMENTS.md` without reasking already decided questions.
