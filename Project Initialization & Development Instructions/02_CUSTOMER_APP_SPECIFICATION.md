# SAHA — 02_CUSTOMER_APP_SPECIFICATION.md
## Flutter iOS/Android Customer Application — Product, Screens, User Journeys and Acceptance Criteria

**Status:** DRAFT FOR FOUNDER REVIEW — not yet approved as a standalone document  
**Version:** 1.0  
**Date:** 2026-11-17  
**Language:** English  
**Target:** Flutter for iOS and Android; Supabase backend (PostgreSQL, Auth, Storage, Realtime and trusted server functions)  
**Source of truth:** Approved founder decisions and `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS.md`, `07_DATABASE_AND_BACKEND.md` v2.0 and `08_ROLES_PERMISSIONS_SECURITY.md`.

> **Codex instruction:** This is a customer-app specification, not permission to invent business rules. Treat explicit **APPROVED** requirements as binding. Items labeled **PROPOSED UX** are implementation suggestions requiring design/founder sign-off. Items labeled **EXTERNAL VALIDATION** require operational, legal, provider or App Store/Play Store checks. If documents conflict, prefer the latest explicit founder-approved decision; surface conflicts rather than silently choosing. Financial state and inventory must always be server-authoritative. Do not implement a client-only booking or payment confirmation.

---

## 1. Purpose and boundaries

Saha helps customers find and reserve football pitches in **Iraq and Türkiye**. Customers browse freely, choose a pitch and available 1–3-hour interval, transfer **50% deposit or 100% of the price directly to the venue owner**, upload proof and wait for the owner to verify actual receipt. Saha does not collect booking money, charge booking commissions or operate an automated booking-payment gateway in MVP.

**Customer MVP includes:** public discovery, market/city selection, venue/pitch detail, availability, booking hold, payment instructions and proof, OTP identity, booking status, cancellations, one successful reschedule, refund cases/disputes, review submission, account/settings, notifications, and account deletion.

**Not in MVP:** paid featured ranking, in-app credit card checkout, Apple Pay/Google Pay booking checkout, wallet balance, automated bank-payment verification, customer-to-owner general-purpose chat, customer promo codes for deposit bookings, customer photos in reviews, editing submitted reviews, staff accounts, customer subscription purchase, and social/community features.

### 1.1 Actors and access

- **Anonymous visitor:** can browse published venues, pitches, prices, ratings and available slots without an account; cannot finalize a booking or access private booking data.
- **OTP-verified customer:** can create holds/bookings and manage only their own data.
- **Venue admin:** reviews payment and booking changes in a separate Next.js dashboard; customer app only displays resulting authoritative statuses.
- **Saha Super Admin:** resolves exceptional disputes in a separate Next.js dashboard; customer app presents case status and relevant messages.

One customer identity can use both countries. Phone prefix, device location and language do **not** force market selection.

## 2. Markets, locale, accessibility and time

| Setting | Iraq | Türkiye |
|---|---|---|
| Market code | `IQ` | `TR` |
| Currency | IQD; integer dinars | TRY; integer kuruş internally, formatted in lira |
| IANA timezone | `Asia/Baghdad` | `Europe/Istanbul` |
| Initial city | Baghdad | Istanbul, Yalova |
| Payment destinations | Enabled owner-provided ZainCash, Qi Card and Iraqi bank transfer methods | Owner-provided bank IBAN and beneficiary |

**APPROVED:** Support Arabic, Turkish and English with proper RTL for Arabic. Language choice is independent of country. All server event instants are stored in UTC and displayed in the **pitch/venue timezone** for booking-related information. No automatic FX conversion between markets. Preserve original currency and price snapshot on an existing booking if user switches markets.

**PROPOSED UX:** First launch offers market selection (or a nonbinding location-based suggestion), language selection and city/area choice. Persist preferences locally and, when signed in, in the customer profile. Switching market resets discovery filters and search results, **not** existing bookings or account. Always show a visible currency indicator on prices and a timezone label on booking confirmation.

**Accessibility requirements:** scalable text, semantic labels, screen-reader-readable prices and statuses, 44–48 logical-pixel touch targets, visible focus, accessible contrast, keyboard support where appropriate, non-color-only state indicators, and understandable upload/progress/error announcements. RTL must reverse directional layout where appropriate without corrupting phone numbers, IBANs or timestamps.

### 2.1 Exact booking horizon and DST rules — APPROVED OPEN-DB-18

- A new booking may start no earlier than **30 minutes from server current time**.
- The maximum selectable booking date is **the end of the 14th calendar day ahead in the pitch's local timezone**, not a rolling 336-hour cutoff. Example: if today locally is December 1, December 15 remains selectable through its final valid local slot.
- Slots start at local whole-hour boundaries; each reserved hour represents **60 elapsed minutes**. Bookings may contain 1, 2 or 3 contiguous hours. No mandatory buffer.
- Reject nonexistent local clock times if timezone rules skip an hour.
- If a local hour repeats, show **two distinguishable choices**, with offset/instance information (e.g., first/second occurrence) and unique UTC instants. Never merge or deduplicate them by local label alone.
- Already confirmed bookings retain their original UTC start/end instants if timezone rules subsequently change. Display the current corresponding local time clearly; do not silently rewrite the booking.
- Server validates all boundaries; the client calendar is only a projection of server availability.

## 3. Navigation and information architecture

**PROPOSED UX navigation (founder can revise labels/structure without changing policy):**

| Area | Primary content | Login requirement |
|---|---|---|
| Explore | Search, location, discovery cards, filters, map/list | No |
| Bookings | Upcoming, pending, completed, cancelled; booking detail | Yes |
| Notifications | Customer alerts and action reminders | Yes for private alerts |
| Profile | Language, market, account, help, deletion | Mostly yes |

**Deep-linkable routes (logical, not literal Flutter paths):** `explore`, `search-results`, `venue/:id`, `pitch/:id`, `availability/:pitchId`, `booking/review`, `booking/payment`, `booking/receipt`, `booking/:id`, `booking/:id/reschedule`, `booking/:id/cancel`, `refund/:id`, `refund/:id/chat`, `review/:bookingId`, `notifications`, `profile`, `verify-phone`, `account/delete`.

**PROPOSED UX:** A booking-in-progress may prompt OTP at finalization; after verification restore the selected pitch/time/price and **revalidate availability** before creating a hold. Never claim that a slot is reserved while the user is only browsing or authenticating.

## 4. Screen inventory and requirements

### C01 — Launch / locale / market

**Show:** Saha identity, language selection (`ar`, `tr`, `en`), Iraq/Türkiye market selector, city selector, optional location permission explanation. Do not require sign-in. If location permission is declined, manual city/area selection remains fully functional. No location permission is necessary for booking.

**Actions:** select market, select city/area, allow/deny location, continue to Explore. Use country-specific currencies and payment methods after market selection. **PROPOSED UX:** do not repeatedly ask for location permission after denial; provide Settings entry to retry.

### C02 — Explore / home

**Show:** current market and city/area, search field, smart-ranked venue/pitch cards with cover photo, name, area, starting hourly price, rating or “No reviews yet”, and live availability indicator. Show skeleton/loading, empty and offline states.

**Ranking APPROVED:** mix proximity, reviews and actual availability; no paid placement or premium ranking. Exact ranking weights are backend configuration and are **not** decided here. If location denied, rank using chosen city/area without inventing GPS coordinates. Availability must be derived from server-authoritative claims, not local cache alone.

**Actions:** search, switch city/area/market, open filters, open venue/pitch, optionally toggle map/list. **PROPOSED UX:** map/list toggle and card layout are design choices, not new mandatory product features.

### C03 — Search and filters

**APPROVED filters:** area/neighborhood, price range, rating, date/time, and only pitches with available slots. Results remain scoped to selected market and currency. Clear filters, display active filter chips, and show an explanatory empty result with reset action.

**PROPOSED UX:** search venue names and areas; sort is primarily smart ranking. Do not add paid ranking. Use a debounced search request, cancel stale requests, and show data refresh state. Filter by server-validated availability for the selected time and duration, not merely by whether any future slot exists.

### C04 — Venue detail

**Show:** venue name, approved address/map position, contact phone, city/area, photos, list of individual pitches, each pitch's hourly price, amenities, rating, review count and availability. No logo required. Venue can contain multiple pitches; customer must choose a **specific pitch**.

**APPROVED reviews:** review belongs to the **pitch actually played**; venue aggregate rating weights all individual eligible reviews equally, rather than averaging pitch averages equally. A venue/pitch with zero reviews shows “No reviews yet,” never `0/5` as a rating.

**Actions:** select pitch, inspect gallery/features/reviews, view map/directions, contact venue using displayed public phone, continue to availability. Published photos may appear immediately; pitch video appears only after Super Admin approval. **PROPOSED UX:** gallery supports up to 10 pitch photos and one approved video.

### C05 — Pitch detail and calendar

**Show:** specific pitch, price per 60-minute hour, venue address, features, image/video gallery, available start times and contiguous 1/2/3-hour choices. Show unavailable slots as disabled with generic reason; never expose another customer's name or booking.

**Calendar:** display venue-local date and time. Honor opening hours (including overnight schedules), owner closures, existing app holds, confirmed bookings, manual bookings, reschedule candidate holds, subscription restrictions and safety/refund restrictions. Realtime may improve freshness but is never the authority.

**Actions:** change date, duration, start time; continue to booking review. Revalidate availability at hold creation. If stale, show `SLOT_CONFLICT`, preserve choices when possible and offer refreshed alternatives. **PROPOSED UX:** show a clearly labeled time offset for ambiguous repeated DST hours.

### C06 — Booking review / payment choice

**Show:** venue, pitch, local start/end and timezone, 1–3-hour duration, original hourly price and total, currency, 50% deposit or 100% upfront option, amount to transfer now, balance due at venue (deposit case), and cancellation/reschedule policy. All amounts must be fetched/calculated by backend; UI previews are informational.

**APPROVED calculations:** IQD minor unit = 1 dinar; TRY minor unit = 1 kuruş. For deposit, upfront amount is `ceil(full_total_minor / 2)` and remaining amount is exact difference. Promo discount percentages use integer/rational half-up rounding. A promo must leave payable total strictly positive.

**Promo codes:** customer promo codes apply **only to full upfront payment**. Entering a code while 50% deposit is selected is disallowed with explanation. Switching a discounted full-payment selection to deposit removes the promo and restores original price without consuming a use. Only one code per booking; no stacking.

**Actions:** choose payment option, apply/remove promo, review policies, continue. Require OTP-verified customer identity before creating hold. **Never** imply a payment occurred merely because a promo was applied.

### C07 — Phone OTP and account access

**Show:** phone number with country code, verification code input, resend countdown, error and recovery guidance. Allow +964 and +90 identities while keeping market independent.

**APPROVED security:** OTP expires after 5 minutes; max 5 incorrect attempts per code; resend interval 60 seconds; max 5 SMS per phone per hour, plus backend IP/device abuse limits. Provider reliability must be tested for both countries. Do not expose whether another person owns a phone number.

**Actions:** request OTP, verify, resend when permitted, return to booking. OTP verification is required to finalize booking; browsing remains anonymous. Customer sessions may renew up to 30 days, subject to security revocation. Do not store OTP in logs/analytics or display it in screenshots captured by the app.

**PROPOSED UX:** if account creation is implicit upon first OTP, show a concise privacy/account notice before verification. Profile name can be collected when needed for a usable booking, without requiring it to browse.

### C08 — Active hold and transfer instructions

**Critical principle:** creating a hold reserves the interval temporarily; it does **not** confirm a booking or verify a transfer.

**APPROVED initial deadlines:**

| Lead time at hold creation | Initial hold lifetime |
|---|---|
| More than 60 minutes before start | 15 minutes |
| Exactly 30–60 minutes before start | 5 minutes |
| Less than 30 minutes before start | New hold prohibited |

**Show:** server-derived hold deadline/countdown, selected immutable owner payment destination snapshot, beneficiary/account details, amount and currency, booking reference, transfer instructions, upload action and a clear statement that the owner verifies actual funds. Türkiye: IBAN. Iraq: only currently enabled configured methods (ZainCash, Qi Card, Iraqi bank transfer); display method-specific validated fields. **EXTERNAL VALIDATION:** operational method availability and validation must be tested before activation.

**Actions:** copy account/IBAN and amount, choose receiving method before hold creation, upload transfer receipt, view hold status. The destination selected for a hold is immutable even if the owner later changes their account. A change requires a new eligible hold; do not silently redirect money.

**Countdown safety:** server deadline is authoritative. UI countdown must reconcile server time offset, app background/resume and network reconnection. Starting upload before deadline is insufficient: file must pass server validation and be **fully registered** before deadline. Never automatically extend an initial hold because an upload is in progress.

### C09 — Receipt upload / verification pending

**Allowed:** JPG, PNG or PDF; max **10 MB** per file. Server must verify actual type, size and malware safety **before accepting/exposing** it. A file awaiting scan is not valid proof and does not satisfy the initial hold deadline. Use private Storage and authorized signed access. Provide progress, cancellation/retry and explicit server registration acknowledgement.

**After successful registration:** hold remains protected while venue owner reviews. Show “Awaiting venue confirmation,” uploaded timestamp, amount claimed and a nonfinancial pending status. Do not display “Paid” or “Confirmed” until owner verifies funds.

**Owner review escalation:** earlier of 30 minutes after proof upload or 60 minutes before match; if upload occurs within 60 minutes of match, escalate immediately. If owner remains silent past match end, escalate to Super Admin **without** automatically confirming or cancelling. Customer sees “Under review / escalated” and support context.

**Rejected receipt:** show mandatory owner rejection reason and 30-minute replacement deadline while slot stays protected. If replacement proof is not successfully registered in time, cancel hold and release slot. Expired holds do not create an account-level booking cooldown (D37).

**Underpayment:** show verified amount, missing amount, 30-minute correction window and at most **2 additional proof attempts**. No confirmation until required funds verified. If correction fails, follow backend financial case/refund handling without inventing a successful booking.

**Overpayment:** explain that verified excess first covers remaining booking balance; any amount above full booking total requires a refund/reconciliation case. Never show money as automatically refunded.

### C10 — Booking success / confirmed detail

**Show only after owner verification:** confirmation ID, pitch and venue, start/end in venue timezone, duration, original total, discount (if any), amount verified received, remaining venue balance (if deposit), status `Confirmed` / `Paid` as appropriate, address, map, phone, payment receipt timeline, cancellation deadline and reschedule eligibility. “Paid” must reflect verified money actually received; for a deposit, do not imply the full booking price is paid.

**Actions:** view details, open directions, contact venue, request reschedule (if eligible), cancel (if eligible or with clear no-refund notice), access refund cases. **PROPOSED UX:** allow adding event to device calendar and sharing non-sensitive booking details; do not include payment account data in shared text.

### C11 — My bookings

**Tabs PROPOSED UX:** `Action needed`, `Upcoming`, `Past`, `Cancelled`. Backend statuses are more detailed than these display groups; do not flatten financial, receipt, refund and dispute states into one boolean.

Each card displays venue/pitch, local date/time, duration, price/currency and precise current status. Include initial holds awaiting receipt, receipt review, rejected receipts, confirmed bookings, reschedule requests, refund obligations and late-transfer cases. Pending items must be accessible across app restarts and devices.

**Actions:** open detail, resume eligible receipt upload, correct receipt, request reschedule, cancel, track refund, review completed eligible booking. When offline, label cached information as potentially outdated and disable irreversible actions requiring live validation.

### C12 — Customer cancellation

**APPROVED:** at **least 3 hours** before booking start, customer cancellation qualifies for refund of **100% of verified customer payment** (deposit or full). Less than 3 hours normally yields no automatic refund; approved exceptional cases require Super Admin evidence/reason. Compare server current UTC instant with immutable booking start UTC instant. A request submitted on time retains its eligibility while awaiting processing.

**Show:** clear refund eligibility, verified amount, estimated obligation, currency, confirmation step, and statement that refund is made **by venue owner directly**, not automatically by Saha. Show no-refund warning before a late cancellation. Do not suggest refund of unpaid remaining balance or of Saha-funded promo reimbursement.

**Actions:** confirm cancellation, view created refund case, track refund proof/verification. Cancellation must atomically update booking state and inventory according to backend rules. Customer never directly modifies ledger balances.

### C13 — Reschedule request

**APPROVED:** customer can successfully reschedule a booking **once**, only if at least 3 hours remain before the original start; one active request at a time. New interval must be available and within allowed duration/horizon. Proposed slot is held for **30 minutes** while owner decides; original confirmed slot remains protected. If declined, expired or otherwise unsuccessful, original booking remains unchanged.

**Show:** old and new date/time/pitch, new total, original absolute promo discount, net price difference and next action. Preserve the original **absolute promo discount amount**, not recompute a percentage against new price. If new slot falls outside promo scope, reject the reschedule request and preserve original booking. Do not consume a second promo use.

**Payment difference:** if customer owes more, allow **15 minutes** to transfer/upload proof; finalize change only after actual funds are verified. If required payment or approval fails, keep original booking/slot unchanged. If new price is lower, create documented refund obligation for the difference; do not claim immediate payout. Backend coordinates the candidate claim and original claim atomically.

**Actions:** choose eligible new slot, submit owner approval request, pay/upload difference if instructed, track owner decision, cancel active request if permitted by backend. A successful reschedule increments the single-use counter only after atomic completion.

### C14 — Refund case and dispute

**Show:** booking/case reference, reason, approved obligation, amount paid by owner, remaining amount, due date (24 hours after approved obligation), each installment, private proof status, customer confirmation/dispute status and chronological timeline. Refund money travels **owner → customer**.

**Actions:** explicitly confirm receipt of an installment, dispute nonreceipt or amount, upload supporting evidence, open refund-only case chat. Customer silence after **48 hours** is **not** confirmation; show reminder/escalation status. Super Admin reviews disputed proof and decides; no automatic case closure solely due to owner proof or customer inactivity.

**APPROVED limits:** total refunded cannot exceed verified customer money paid. Owner can pay in installments with separate records. Even if venue/pitch is suspended, customer must retain refund/dispute access. An overdue refund may block **new bookings on the affected pitch only**, not erase existing bookings.

**Refund chat:** exists **only in refund context**, accessible to booking customer, assigned venue owner and authorized Super Admin; no general-purpose chat. Messages and attachments follow case retention and audit rules.

### C15 — Late transfer / payment disagreement

If transfer occurs after initial hold expired and slot released, **do not revive** the expired booking. Show a separate late-transfer financial case with original booking reference, evidence, owner response due within 24 hours and possible outcomes: verified refund or **new booking with explicit customer consent and fresh availability validation**. Allow customer to dispute owner nonreceipt and attach transaction reference, date, amount and proof.

### C16 — Promo code entry and status

**APPROVED:** only Super Admin creates customer promo codes; percent/fixed discounts with optional caps/minimum original value, mandatory expiry and scope (global, market, city, venue or pitch). One code per booking, one use per customer per code, no stacking, full upfront only, payable total strictly positive.

**Locking rules:** eligibility is preserved if valid payment proof was successfully registered **before promo expiry**, even if owner verifies afterward. Promo use is consumed only on confirmed booking. Failed/expired holds do not consume use. Refund-eligible cancellation restores use only if the promo is still valid and applicable. Deactivation and venue-funded consent withdrawal are prospective: protect bookings with successfully uploaded receipts before withdrawal; do not consume on failed booking. Never show funding party as an additional customer charge.

**UI:** show clear eligibility errors (`EXPIRED`, `NOT_APPLICABLE`, `FULL_PAYMENT_REQUIRED`, `ALREADY_USED`, `MINIMUM_NOT_MET`, `WOULD_ZERO_TOTAL`), original amount, discount, final total and applied code. Do not infer that a pending code is redeemed.

### C17 — Completed booking and review

**APPROVED:** only customer who **actually completed** a booking may submit one review for that specific pitch, with 1–5 stars and text; no images; submitted review cannot be edited. One review per completed booking. Send review reminder **one hour after match end**, subject to backend completion eligibility.

**Show:** pitch/venue, match date, star selector, text entry, submission confirmation and immutable posted review. **PROPOSED UX:** require nonempty review text if the product requirement is interpreted as rating plus text; backend validation should follow the final approved wording, not invent a minimum character count. Do not allow a review for cancelled/no-show/uncompleted booking merely because scheduled end time passed.

### C18 — Notifications

**Customer channels:** in-app and mobile push; SMS used for OTP, not marketing. Notification inbox must be readable even if push permission is denied. Do not leak bank account details or sensitive evidence into push previews.

| Event | Expected customer communication |
|---|---|
| Hold created / approaching deadline | Countdown and receipt action |
| Hold expired | Slot released; clear reason |
| Receipt uploaded | Awaiting owner verification |
| Receipt rejected | Reason and 30-minute retry deadline |
| Underpayment | Missing amount, attempts and deadline |
| Owner review delayed/escalated | Pending/escalated, no false confirmation |
| Booking confirmed | Date/time/pitch, details link |
| Reschedule requested/approved/declined/expired | Current authoritative booking state |
| Cancellation / refund obligation | Amount and case link |
| Refund proof / installment / dispute decision | Confirm/dispute action and case status |
| Late transfer case | Case update and owner response deadline |
| Match completed | Review eligibility and one-hour reminder |
| Security / account changes | Relevant account alert |

**Implementation:** notifications are produced from committed backend events through outbox/worker; delivery must never itself confirm payment, consume promo or mutate booking state. Dedupe retries, deep-link to authorized resource, and fetch fresh data when opened.

### C19 — Profile, privacy and account deletion

**Show:** verified phone, display name, language, market/city preferences, notification settings, privacy/help information, session/security guidance and delete-account request. Do not expose full owner payment destination history outside authorized booking context.

**Account deletion APPROVED:** customer can request deletion. Personal information is deleted or anonymized where appropriate while booking/payment/dispute records are retained only as legally necessary under **market-specific reviewed retention policy**. Do not promise instant irreversible deletion of records required by law. Explain pending obligations and next steps. **EXTERNAL VALIDATION:** Iraq/Türkiye privacy, consumer, invoicing, financial record retention and cross-border data transfer require legal review before launch.

### C20 — Help and exceptional states

Provide accessible support entry for booking/payment issues, late transfers, exceptional cancellation/refund disputes and account access. General-purpose customer-owner chat is not in MVP; only refund-case chat is approved. Customer can see case ID, status and what action is required without contacting an unknown third party.

---

## 5. End-to-end customer journeys

### J01 — Anonymous discovery → verified booking

1. Select market/city/language without account.
2. Browse venues and select a specific pitch and available 1–3-hour interval.
3. Review exact server-calculated price and choose 50% deposit or 100% upfront; optionally apply eligible promo **only** with full payment.
4. Verify phone via OTP before booking finalization; revalidate selected slot afterward.
5. Trusted backend creates an atomic initial hold with immutable price and destination snapshots; client shows the 15-minute server deadline (D38).
6. Customer transfers directly to owner and uploads permitted receipt; file must pass validation and register before deadline.
7. Slot stays protected pending owner review. Customer sees pending, not confirmed.
8. Owner verifies actual funds. If sufficient, backend confirms booking and redeems eligible promo exactly once.
9. Customer receives confirmation, contact/address/map, verified amount and any deposit balance.

### J02 — Rejected or insufficient payment proof

1. Owner rejects proof with reason; backend opens 30-minute retry window and preserves slot.
2. Customer uploads replacement before deadline; if not, the slot releases. The expiry does not create a customer booking cooldown (D37).
3. For verified underpayment, show difference, 30-minute correction window and at most two additional proof attempts.
4. If match passes without owner decision, escalate to Super Admin without auto-confirm/cancel.
5. If customer money arrives after expired hold, handle via late-transfer case, not booking resurrection.

### J03 — Cancellation and refund

1. Customer opens confirmed booking and sees exact refund eligibility using original UTC start.
2. Customer confirms cancellation; backend determines eligibility based on server time.
3. Eligible cancellation creates refund obligation equal to verified customer funds, not unpaid balance or promo subsidy.
4. Owner refunds directly, uploads installment proof; customer confirms receipt or disputes.
5. If disputed, Super Admin reviews evidence; silence does not auto-confirm; refund case remains accessible during restrictions.

### J04 — One reschedule

1. At least three hours before original start, customer requests a new available interval.
2. Backend protects original and holds candidate for up to 30 minutes; owner decides.
3. New price and original absolute promo discount are shown; out-of-scope promo move is rejected.
4. If additional transfer is due, customer has 15 minutes to upload proof and change finalizes only after verification.
5. On failure/expiry/decline, original booking and original claim remain intact; only successful atomic change consumes the single reschedule allowance.

### J05 — Completed match → review

1. Backend marks booking completed according to authoritative lifecycle.
2. One hour after match end, notify customer to review if eligible.
3. Customer rates the actual pitch 1–5 and submits text once.
4. Review becomes immutable; pitch rating and equal-per-review venue aggregate update.

### J06 — Network loss / app background

1. Preserve non-sensitive navigation context locally; never assume hold extended.
2. On resume, fetch server time, booking state, deadlines, destination snapshot and availability.
3. If action response was lost, retry with same idempotency key or fetch operation result; never create duplicate holds, uploads, refunds or promo redemption.
4. Explain any state changed while offline; disable irreversible actions until online and authenticated.

## 6. UI state model and mapping

The app must distinguish **inventory**, **booking**, **payment**, **refund**, **promo**, and **dispute** statuses. A single `isPaid` or `isBooked` boolean is insufficient.

| Customer label | Backend meaning | Customer action |
|---|---|---|
| Awaiting transfer proof | Initial hold active | Upload valid receipt before server deadline |
| Receipt under review | Proof registered; owner verification pending | Track status; no duplicate transfer assumed |
| Proof rejected | Protected retry window active | Replace proof within 30 minutes |
| Additional payment required | Underpayment verified | Transfer/upload difference within 30 minutes, max 2 attempts |
| Escalated for review | Owner did not act by escalation threshold / match passed | Track admin case; no auto-confirm |
| Confirmed — deposit verified | Owner verified 50% required deposit | View remaining venue balance |
| Confirmed — fully paid | Owner verified full payable booking amount | View booking details |
| Reschedule pending | Original confirmed; candidate temporarily held | Track owner/payment decision |
| Cancellation recorded | Booking cancelled per policy | Track refund if eligible |
| Refund awaiting owner | Approved direct refund obligation | Monitor 24-hour deadline |
| Refund proof awaiting confirmation | Owner uploaded proof | Confirm actual receipt or dispute |
| Refund disputed | Super Admin review required | View evidence and refund-only chat |
| Completed | Match ended and booking eligible for completion | Review once if allowed |
| Hold expired | Initial deadline missed; interval released | Choose a new available slot |
| Late transfer case | Funds may have been sent after released hold | Track owner response and resolution |

**Status copy:** do not equate “receipt uploaded” with “paid”; do not equate “refund proof uploaded” with “refund received”; do not equate “owner unresponsive” with “confirmed.” Use explicit timestamps and next-action deadlines.

## 7. Client data contracts (illustrative, not final API signatures)

**Read models** should include authoritative server timestamps and locale-independent IDs. Suggested Flutter DTOs:

```text
Market: id, countryCode, currencyCode, timezone, enabledMethods
VenueSummary: id, marketId, cityId, name, addressSummary, location, rating?, reviewCount, published
PitchSummary: id, venueId, name, hourlyPriceMinor, currency, features, media, rating?, reviewCount
AvailabilitySlot: pitchId, startsAtUtc, endsAtUtc, venueTimezone, localLabel, utcOffset, available, durationHours
BookingQuote: pitchId, startsAtUtc, durationHours, originalTotalMinor, discountMinor,
              payableMinor, upfrontMinor, remainingMinor, currency, paymentChoice,
              promoEligibility, expiresAt?
Hold: id, bookingReference, status, expiresAtUtc, serverNowUtc, destinationSnapshot, quoteSnapshot
Receipt: id, bookingId, status, registeredAtUtc, scanStatus, rejectionReason?, retryDeadlineUtc?
BookingDetail: id, customerId, pitchId, venueId, startsAtUtc, endsAtUtc, status,
               paymentStatus, verifiedCustomerPaidMinor, balanceMinor, quoteSnapshot,
               successfulReschedules, refundCaseIds, updatedAtUtc
RefundCase: id, bookingId, approvedMinor, paidMinor, remainingMinor, status, dueAtUtc, installments
ReviewEligibility: bookingId, pitchId, completed, alreadyReviewed, canReview
Notification: id, eventType, resourceId, titleKey, bodyKey, createdAtUtc, readAtUtc?
```

**Mutations:** use backend endpoints/RPCs defined in `07_DATABASE_AND_BACKEND.md`: `get_public_availability`, `create_booking_hold`, `register_transfer_receipt`, `request_reschedule`, `cancel_booking`, `confirm_or_dispute_refund`, `submit_review` (proposed name), `submit_fraud_or_payment_evidence` (proposed name), `request_account_deletion` (proposed name). Server calculates prices, permissions, eligibility, claim locks and transitions.

**Error mapping:** `AUTH_REQUIRED`, `OTP_REQUIRED`, `FORBIDDEN`, `VENUE_NOT_APPROVED`, `SUBSCRIPTION_RESTRICTED`, `PITCH_RESTRICTED`, `SLOT_CONFLICT`, `HOLD_EXPIRED`, `PAYMENT_UNVERIFIED`, `PROMO_INELIGIBLE`, `RATE_LIMITED`, `STATE_CONFLICT`, `UPLOAD_REJECTED`, `CASE_UNDER_REVIEW`, `NETWORK_UNAVAILABLE`. Codes not yet in backend contract are **PROPOSED** and must be synchronized, not assumed already implemented.

## 8. Architecture guidance for Flutter — PROPOSED ENGINEERING DESIGN

**Recommended modular feature structure:**

```text
lib/
  app/                 # app entry, routing, localization, theme, environment
  core/                # auth/session, networking, errors, time, money, secure storage
  features/
    onboarding/
    discovery/
    venues/
    availability/
    booking/
    payments/
    reschedule/
    refunds/
    promotions/
    reviews/
    notifications/
    profile/
  shared/              # reusable widgets, accessibility, formatting, design tokens
```

Use a single chosen state-management approach consistently (Riverpod, Bloc or equivalent after engineering review). Define repository interfaces and typed models; isolate Supabase SDK and HTTP calls from UI. Never embed Supabase service-role credentials in mobile app. Store access tokens using platform-appropriate secure storage; do not persist receipt images unencrypted indefinitely. Minimize local PII and analytics payloads.

**Realtime strategy:** subscribe only to authorized booking/status changes; on reconnect or app resume, refetch authoritative state. Never let a push event or Realtime notification directly mutate financial truth. Use server-generated deadlines and reconcile device clock drift. Format money with locale-aware presentation but integer minor-unit math; never convert IQD/TRY through floating-point arithmetic.

**File upload strategy:** obtain authorized upload capability, enforce client-side hints, upload to private temporary location, wait for server-side malware/actual MIME validation and explicit receipt registration; show failure and permit safe retry with idempotency. A client upload-complete event is not proof acceptance.

**Analytics/privacy:** track high-level funnel events (market selected, search, slot selected, hold created, receipt registered, booking confirmed, refund requested, review submitted) without raw OTPs, full bank details, evidence contents or unnecessary customer identifiers. Obtain required consent under reviewed market policy.

## 9. Security, fraud and privacy guardrails

- Supabase RLS and trusted backend enforce customer-only access to own bookings, receipts, reviews, cases and notifications.
- Public catalog endpoints never reveal private customer identities, active hold owners or bank accounts.
- Payment destination details are visible only when necessary for an authorized booking and are snapshotted immutably.
- Receipt, refund and dispute attachments remain private; signed URLs are short-lived and authorization-scoped.
- Enforce rate limits for OTP, hold creation, receipt upload, promo attempts and dispute actions server-side.
- One active booking per customer is enforced. Expired initial holds do not block the customer from making another booking once no active booking remains (D37).
- If a legacy backend returns `booking_hold_restriction_active`, explain that 3 booking holds expired in the last 24 hours; never display it as a connection failure.
- Fraud-related restriction is never imposed solely by an unreviewed allegation: Super Admin must review evidence and record reason.
- Security-critical session/credential reset revokes sessions according to backend policy. Customer renewable session up to 30 days; do not invent an indefinite login.
- Financial operations use idempotency and atomic DB transactions. UI tap debouncing alone is insufficient.
- Retention and data-transfer controls require Iraq/Türkiye legal review before production.

## 10. Performance, offline behavior and resilience

**PROPOSED UX targets (non-binding until performance budget approval):** initial screen should show usable skeleton immediately; prioritize thumbnail compression and lazy gallery loading; cache public catalog data with explicit freshness; paginate reviews and booking history; keep search requests cancelable. Use appropriate image resizing, caching and bandwidth-aware loading.

**Offline:** allow viewing clearly labeled cached public catalog and previously fetched own booking summaries only if privacy-safe; prohibit hold creation, receipt registration, payment confirmation, cancellation, reschedule or refund confirmation while offline. On reconnect, refetch before enabling actions. Handle backgrounding during 15-minute holds carefully; server expiration is final.

**Edge cases:** OTP expires during flow; simultaneous slot selection; owner changes destination after hold; upload finishes after hold deadline; pending malware scan; owner silent beyond match; underpayment; overpayment; deposit/full switch with promo; app timezone different from pitch; local repeated hour; stale push/deep link; refund installments; deleted/disabled venue; subscription lapse; suspended pitch; customer account deletion with open dispute.

## 11. Acceptance tests / QA matrix

| ID | Scenario | Required outcome |
|---|---|---|
| APP-001 | Open app without login | Browse published venues and prices |
| APP-002 | Deny GPS permission | Manual city/area works |
| APP-003 | Switch Iraq ↔ Türkiye | Correct IQD/TRY, timezone and methods; existing bookings unchanged |
| APP-004 | Switch Arabic/Turkish/English | Correct localization and RTL/LTR |
| APP-005 | Search by area, price, rating, date/time, availability | Filters applied accurately |
| APP-006 | Venue with no reviews | “No reviews yet,” not 0/5 |
| APP-007 | Venue with multiple pitches | Individual pitch selection, price and inventory |
| APP-008 | Two customers select same slot | At most one hold succeeds |
| APP-009 | Select 2–3 contiguous hours | Entire interval reserved, overlaps rejected |
| APP-010 | Start less than 30 minutes away | Booking unavailable |
| APP-011 | Select last valid slot on 14th local calendar day | Accepted if otherwise eligible |
| APP-012 | Select day 15 | Rejected |
| APP-013 | Nonexistent local hour | Never offered/accepted |
| APP-014 | Repeated local hour | Two distinct offset-labeled UTC choices |
| APP-015 | Existing booking after timezone-rule update | Original UTC instants unchanged |
| APP-016 | Initial hold at exactly 60-minute lead | 15-minute deadline (D38) |
| APP-017 | Initial hold with >60-minute lead | 15-minute deadline |
| APP-018 | Receipt upload begins before but registers after expiry | Hold expires, no confirmation |
| APP-019 | Receipt pending scan at deadline | Does not count as valid registration |
| APP-020 | Valid receipt registered before deadline | Slot protected pending owner decision |
| APP-021 | Owner rejects proof | 30-minute replacement countdown and reason |
| APP-022 | Retry window expires | Slot released; no customer booking cooldown |
| APP-023 | Underpayment | 30-minute correction, max 2 additional attempts |
| APP-024 | Owner silent past match end | Escalated, never auto-confirmed/cancelled |
| APP-025 | 50% deposit on odd minor-unit total | Upfront ceil-half; remainder exact |
| APP-026 | Promo with deposit choice | Promo unavailable; original price restored |
| APP-027 | Valid full-payment promo | Server discount shown, not consumed before confirmation |
| APP-028 | Proof uploaded before promo expiry, approved later | Discount eligibility retained |
| APP-029 | Venue promo consent withdrawn after proof | Earlier registered booking protected |
| APP-030 | Failed hold with promo | Customer code use not consumed |
| APP-031 | Confirmed deposit booking | Shows verified deposit and remaining balance |
| APP-032 | Confirmed full booking | Shows correct fully verified amount |
| APP-033 | Customer cancels exactly 3 hours prior | 100% verified customer payment refund eligible |
| APP-034 | Customer cancels later | No automatic refund, exceptional path visible |
| APP-035 | Refund proof uploaded | Not auto-confirmed as received |
| APP-036 | Customer silent 48h after refund proof | No automatic confirmation/closure |
| APP-037 | Refund disputed | Case and refund-only chat available |
| APP-038 | Reschedule requested <3h prior | Denied |
| APP-039 | Reschedule candidate expires | Original confirmed booking intact |
| APP-040 | Price difference owed on reschedule | 15-minute proof window; no change until verified |
| APP-041 | Reschedule outside original promo scope | Rejected, original retained |
| APP-042 | Second successful reschedule attempted | Denied |
| APP-043 | Late transfer after hold expired | Separate case; no slot resurrection |
| APP-044 | Match completed and review submitted | One immutable 1–5-star text review for played pitch |
| APP-045 | Attempt review before completion | Denied |
| APP-046 | Attempt edit or second review | Denied |
| APP-047 | Push permission denied | In-app inbox still usable |
| APP-048 | User A accesses User B booking/receipt | Denied by backend/RLS |
| APP-049 | App resumes after network loss | Refetches authoritative deadlines and states |
| APP-050 | Double-tap financial/booking action | Idempotent single server effect |
| APP-051 | Three expired initial holds in rolling 24h | No booking cooldown; show a clear reason if a legacy backend returns the retired restriction code |
| APP-052 | Venue/pitch suspended | New booking disabled; existing refunds accessible |
| APP-053 | Account deletion requested | Clear process, legally required records retained per reviewed policy |
| APP-054 | Receipt JPG/PNG/PDF >10MB or unsafe | Rejected; never treated as registered proof |
| APP-055 | Owner changes bank destination after hold | Customer's existing immutable snapshot unchanged |
| APP-056 | Saha-funded discount and cancellation | Customer refund based on verified payment only, not Saha reimbursement |

## 12. Development phases and handoff

**Phase A — foundation:** localization, markets, anonymous browsing, navigation, session/OTP, error handling, secure API layer, public catalog and RLS tests.

**Phase B — discovery:** search/filter, venue/pitch detail, map/directions, ratings, timezone-aware calendar and authoritative availability.

**Phase C — booking and payments:** quote, payment choice, promos, atomic hold, destination snapshot, receipt validation/registration, pending/rejected/underpaid/confirmed statuses, notification inbox.

**Phase D — after-booking:** booking history, cancellation/refunds/disputes, one reschedule, late-transfer cases, completion/reviews, profile/account deletion.

**Phase E — hardening:** multi-market end-to-end tests, DST simulations, financial idempotency, abuse restrictions, offline/reconnect tests, accessibility, security/privacy review, store readiness and country-specific operational verification.

Each phase requires a testable vertical slice, mock fixtures where external provider integration is unavailable, and no client-side bypass of backend authority. Do not mark a phase production-ready until the corresponding backend flows and role-scoped RLS tests pass.

## 13. Dependencies and validation before production

| Dependency | Owner | Required verification |
|---|---|---|
| Booking, refund and promo transitions | Backend/QA | Match approved `05`, `06`, `07` specs and concurrency tests |
| Supabase RLS and private evidence | Backend/security | Negative cross-user tests and signed URL checks |
| OTP vendor | Operations/security | Delivery, rate limits, costs and reliability in Iraq/Türkiye |
| Iraqi payment methods | Operations | Actual support, required fields and validation for ZainCash, Qi Card, bank transfers |
| Türkiye IBAN handling | Operations/security | Validated destination entry and secure display |
| Tax, privacy, refund rights and retention | Qualified local counsel | Iraq/Türkiye legal review before launch |
| Push notifications and deep links | Mobile/backend | Platform permissions, delivery and safe data handling |
| App Store / Play Store | Release team | Current policies, privacy declarations and permission descriptions |
| Design system | Product/design | Final tokens, components and screen mockups in `09_UI_UX_DESIGN_SYSTEM.md` |

**No remaining OPEN-DB-01 through OPEN-DB-18 founder decisions:** all are approved and incorporated into `07_DATABASE_AND_BACKEND.md` v2.0. External validations and explicitly proposed UX choices are not equivalent to unapproved database decisions. If a design question materially changes business behavior, ask the founder rather than assume.

## 14. Founder review checklist

- [ ] Anonymous discovery, market switching, language/RTL and search match intended MVP.
- [ ] Every customer screen and state clearly separates proof upload, fund verification, booking confirmation and refunds.
- [ ] Hold deadlines, retry windows, underpayment, escalation and late transfers match approved policies.
- [ ] Deposit/full payment, currency rounding and promo restrictions are correct.
- [ ] Cancellation, one reschedule, refund installments/disputes and review eligibility are accurate.
- [ ] Exact 14th-calendar-day horizon, repeated/nonexistent local times and immutable UTC confirmed times are correct.
- [ ] Security, privacy, notification and offline behavior are sufficient for implementation.
- [ ] Proposed UX choices are reviewed without accidentally changing approved product rules.
- [ ] Founder explicitly approves this file or requests revisions.

---

**End of draft — `02_CUSTOMER_APP_SPECIFICATION.md`**
