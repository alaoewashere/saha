# SAHA — 10_NOTIFICATIONS_AND_REVIEWS.md
## Transactional Notifications, Reminders, Delivery Infrastructure, Field Ratings and Reviews

**Version:** 1.0  
**Date:** 2026-11-17  
**Status:** DRAFT FOR FOUNDER REVIEW — this document is not yet approved  
**Language:** English  
**Platforms:** Flutter customer app, Next.js field-owner dashboard, Next.js Super Admin dashboard  
**Markets:** Iraq (IQD, `Asia/Baghdad`) and Türkiye (TRY, `Europe/Istanbul`)  
**Languages:** Arabic (`ar`, RTL), Turkish (`tr`), English (`en`)  
**Dependencies:** `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `02_CUSTOMER_APP_SPECIFICATION.md`, `03_VENUE_OWNER_DASHBOARD.md`, `04_SUPER_ADMIN_DASHBOARD.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`, `07_DATABASE_AND_BACKEND_v2.1.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `09_UI_UX_DESIGN_SYSTEM.md`.

> **Codex rule:** APPROVED = previously founder-approved business decision; PROPOSED = engineering/UI recommendation requiring no implied new founder business policy; OPEN = pending operational/legal or product decision. **One physical football field is one independently listed and subscribed resource.** The legacy `venue_id` database key, where used, denotes exactly one football field, not a parent complex. One owner can manage multiple fields. A notification must never itself change booking, payment, subscription or refund state.

---

# 1. Scope and non-goals

This file defines **transactional notifications**, in-app inboxes, web push, optional mobile push, critical Super Admin email alerts, SMS OTP, delivery reliability, escalation and reminders; and **completed-booking-only ratings and immutable text reviews**.

**APPROVED**
- Customers: mobile app/in-app notifications and push where available; owners: Next.js dashboard notifications and Web Push; Super Admin: dashboard notifications, Web Push and email for critical events.
- OTP phone verification uses SMS for account/booking security, not marketing.
- Initial release focuses on transactional alerts and reminders; **no SMS/WhatsApp marketing**.
- Reviews: **one text review with 1–5 stars per completed actual booking**, no images, cannot edit after posting.
- Reviews belong to **the specific independent football field** played; average is across all individual eligible reviews for that field equally. No parent venue rating.
- No paid featured/promoted listing ranking in MVP; ratings participate in smart mixed ranking alongside distance and availability.
- Notifications must reflect actual server state, not be used as evidence of funds received.
- Every field has independent subscriptions, trials, grace, restrictions and notification targets; never notify the wrong field owner.

**NON-GOALS:** General customer↔owner chat, marketing campaigns, WhatsApp broadcast, paid notifications, AI-generated reviews, review editing, automated fraud sanctions from review content, and changing financial policy in a notification template.

# 2. Terminology and entity scoping

| Term | Meaning |
|---|---|
| `field_id` | Conceptual ID of one independently listed football field |
| `venue_id` | Legacy canonical database ID for that same field; 1:1 with `field_id` |
| `owner_id` | Account managing one or more independent fields |
| `booking_id` | One booking for one field and local scheduled time range |
| `notification_event_id` | Immutable business event that triggered delivery |
| `notification_id` | Recipient-specific inbox item |
| `delivery_attempt_id` | One provider/channel delivery attempt |
| `review_id` | Immutable review from one eligible completed booking |
| `subscription_id` | Subscription of exactly one field, never of owner portfolio |

**APPROVED:** An owner with fields A and B may receive a combined inbox, but every item must identify the field. Expiry of A does not trigger expiry warnings or booking restrictions for B.

# 3. Channel policy and recipient matrix

| Recipient | In-app inbox | Push | Email | SMS |
|---|---|---|---|---|
| Customer | Flutter inbox | Mobile push if permitted | Not required for MVP | OTP only; other transactional SMS not assumed |
| Field owner | Next.js inbox | Web Push if permission/browser supports | Not required for routine MVP | OTP/security only |
| Super Admin | Next.js inbox | Web Push if permission/browser supports | Critical operational/security events | Not a routine alert channel |

**PROPOSED:** Treat inbox as durable source of user-facing history; push/email are delivery hints. Users can deny push permission without losing the inbox or transactional rights. Ask push permission after demonstrating value/context, not immediately at launch.

**APPROVED:** No SMS/WhatsApp promotional campaigns in MVP. Do not silently convert business alerts into paid SMS or marketing messages.

# 4. Event taxonomy and priority

**PROPOSED classification**
- `critical`: security, safety, unresolved payment at match end, disputed/overdue refund, financial fraud incident.
- `high`: receipt rejected, correction deadline, pending owner verification, subscription grace ending, transfer decisions, payout due.
- `normal`: booking confirmed, reschedule result, field approved, reminder, review eligibility.
- `low`: optional informational product notices.

**PROPOSED delivery expectations:** Persist the inbox item in the same durable event flow as the business transaction. Attempt critical/high push promptly with retries. Avoid promising a fixed push arrival time; mobile OS/browser and provider delivery are not guaranteed. A deadline is calculated server-side whether or not a notification arrives.

# 5. Customer event catalog

| Event code | Trigger (authoritative) | Message / action | Channels |
|---|---|---|---|
| `CUS_BOOKING_HOLD_CREATED` | Server successfully creates hold | Field, local start/end, upload receipt before hold expiry | In-app; optional push |
| `CUS_HOLD_EXPIRING` | Active initial hold nearing deadline | Remaining time, upload proof CTA | In-app; optional push |
| `CUS_HOLD_EXPIRED` | Server releases initial hold | Reservation expired; select new time | In-app; optional push |
| `CUS_RECEIPT_ACCEPTED_FOR_REVIEW` | Scanned proof registered in time | Pending owner confirmation, not yet paid/confirmed | In-app; optional push |
| `CUS_RECEIPT_REJECTED` | Owner rejects proof with reason | Reason, protected 30min replacement deadline | In-app + push |
| `CUS_UNDERPAYMENT_CORRECTION` | Verified underpayment case | Exact remaining amount, 30min correction, attempts left | In-app + push |
| `CUS_RETRY_EXPIRED` | 30min retry/correction expires | Hold released if applicable, next steps | In-app + push |
| `CUS_BOOKING_CONFIRMED` | Owner verifies actual transfer and server confirms | Field name, time, paid/deposit/balance, contact, address/map | In-app + push |
| `CUS_BOOKING_REMINDER` | Confirmed upcoming match | Field, local time, navigation/contact | In-app + push |
| `CUS_RESCHEDULE_REQUESTED` | Customer request accepted for review | Original booking remains protected; pending owner | In-app |
| `CUS_RESCHEDULE_APPROVED_PENDING_DIFFERENCE` | Owner approves with higher price | Transfer difference, 15min deadline, owner verification required | In-app + push |
| `CUS_RESCHEDULE_APPROVED` | Atomic reschedule finalization | Updated local time and field details | In-app + push |
| `CUS_RESCHEDULE_REJECTED` | Owner rejects / times out | Original booking remains, reason | In-app + push |
| `CUS_CANCELLATION_RECORDED` | Authorized cancellation | Refund eligibility and verified paid amount | In-app + push |
| `CUS_REFUND_DUE` | Approved refund obligation | Amount, owner responsibility, 24h due | In-app + push |
| `CUS_REFUND_PROOF_UPLOADED` | Owner submits scanned refund proof | Review and confirm/dispute; no auto-confirm | In-app + push |
| `CUS_REFUND_CASE_UPDATED` | Dispute or admin decision | Accurate current case status and next action | In-app + push |
| `CUS_BOOKING_COMPLETED` | Booking completed by trusted lifecycle | Review available (if eligible) | In-app |
| `CUS_REVIEW_ELIGIBLE` | Review eligibility exists and no review yet | Optional rate/review CTA | In-app; optional push |
| `CUS_REVIEW_SUBMITTED` | Valid immutable review persisted | Thank-you, view review | In-app |
| `CUS_FIELD_SAFETY_CHANGE` | Admin intervention affects confirmed match | Clear cancellation/refund/next steps | In-app + push |
| `CUS_ACCOUNT_SECURITY` | Verified phone/session/security change | Security alert and recovery guidance | In-app + push |

**Important:** Do not send a “Booking confirmed” event at receipt upload. Do not send a review invitation for cancelled, unverified, pending, or merely held bookings.

# 6. Owner event catalog

| Event code | Trigger | Owner action | Channels |
|---|---|---|---|
| `OWN_FIELD_APPROVED` | Super Admin publishes independent field | Check live listing and trial | Dashboard + Web Push |
| `OWN_FIELD_REJECTED` | Admin rejects application | Review reason and fix | Dashboard + Web Push |
| `OWN_FIELD_CHANGE_DECIDED` | Name/address/map edit decided | View applied or rejected changes | Dashboard + Web Push |
| `OWN_FIELD_VIDEO_DECIDED` | Video moderation result | View reason/status | Dashboard |
| `OWN_BOOKING_RECEIPT_SUBMITTED` | Customer scanned receipt registered | Verify actual owner funds / reject | Dashboard + Web Push |
| `OWN_RECEIPT_REVIEW_ESCALATING` | Server escalation threshold reached | Review urgently; admin informed | Dashboard + Web Push |
| `OWN_RECEIPT_RETRY_SUBMITTED` | Customer resubmits proof | Review new evidence | Dashboard + Web Push |
| `OWN_BOOKING_CONFIRMED` | Booking verified/confirmed | View calendar | Dashboard |
| `OWN_RESCHEDULE_REQUEST` | Customer requests change ≥3h before start | Decide within 30min | Dashboard + Web Push |
| `OWN_PRICE_DIFFERENCE_PROOF` | Customer uploads difference | Verify before atomic reschedule | Dashboard + Web Push |
| `OWN_BOOKING_REMINDER` | Upcoming confirmed match | Prepare field | Dashboard; optional Web Push |
| `OWN_CANCELLATION_REFUND_DUE` | Customer qualifies for refund | Refund direct, upload proof within 24h | Dashboard + Web Push |
| `OWN_REFUND_DISPUTED` | Customer disputes refund proof | Respond to refund-only case | Dashboard + Web Push |
| `OWN_SUBSCRIPTION_REMINDER_3D` | Field term 3 days from expiry | Review expiry; renewal only after expiry | Dashboard + Web Push |
| `OWN_SUBSCRIPTION_REMINDER_1D` | Field term 1 day from expiry | Prepare renewal | Dashboard + Web Push |
| `OWN_SUBSCRIPTION_EXPIRED_GRACE` | Individual field enters 3-day grace | Submit renewal after expiry | Dashboard + Web Push |
| `OWN_SUBSCRIPTION_GRACE_ENDED` | Field entitlement blocks new bookings | Renew; existing booking/refund work remains | Dashboard + Web Push |
| `OWN_SUBSCRIPTION_PROOF_DECIDED` | Super Admin approves/rejects actual Saha payment | See that field's independent term | Dashboard + Web Push |
| `OWN_PROMO_CONSENT_REQUEST` | Admin proposes venue-funded campaign for field | Accept/decline per field | Dashboard + Web Push |
| `OWN_PROMO_CONSENT_WITHDRAWN` | Owner withdraws prospectively | View protected existing bookings | Dashboard |
| `OWN_REIMBURSEMENT_ELIGIBLE` | Saha-funded discount matures 24h after match | View field statement | Dashboard |
| `OWN_REIMBURSEMENT_PAID` | Super Admin paid Saha→owner with proof | View transfer proof and statement | Dashboard + Web Push |
| `OWN_REIMBURSEMENT_DISPUTED` | Admin freezes/decides affected amount | Inspect case | Dashboard + Web Push |
| `OWN_FRAUD_DECISION` | Documented admin fraud decision | See reason, scope and appeal path | Dashboard + Web Push |
| `OWN_FRAUD_APPEAL_DEADLINE` | Formal appeal window nearing close | File one appeal if eligible | Dashboard + Web Push |
| `OWN_FRAUD_APPEAL_DECIDED` | Admin decision within 7 calendar days | View outcome | Dashboard + Web Push |
| `OWN_TRANSFER_REQUEST` | Field ownership transfer consent required | Accept/reject for named field | Dashboard + Web Push |
| `OWN_TRANSFER_DECIDED` | Admin executes/rejects transfer | Review field access and history | Dashboard + Web Push |
| `OWN_SECURITY_CHANGE` | Phone/account access updated | Review security change | Dashboard + Web Push |

**Field scoping:** Each owner notification includes field name/ID. For an owner with multiple fields, group/filter inbox by field; subscription notices for field A cannot imply owner portfolio B is expired.

# 7. Super Admin event catalog

| Event | Condition | Priority | Channels |
|---|---|---|---|
| New field application | Independent field pending review | Normal | Dashboard |
| Restricted field edit/video | Owner submits review-required change | Normal | Dashboard |
| Subscription proof submitted | Owner→Saha proof ready for verification | High | Dashboard + Web Push |
| Subscription grace nearing end | Individual field unresolved | High | Dashboard + Web Push |
| Owner customer receipt review overdue | Earlier of upload+30min / match−60min | High | Dashboard + Web Push |
| Customer proof uploaded within 60min of match | Immediate escalation | High | Dashboard + Web Push |
| Match ends with unreviewed receipt | No auto-confirm/cancel | Critical | Dashboard + Web Push + email |
| Late customer transfer response overdue | Owner silent after 24h | High | Dashboard + Web Push |
| Refund proof disputed | Customer contests receipt | Critical | Dashboard + Web Push + email |
| Approved refund overdue | Owner missed 24h obligation | Critical | Dashboard + Web Push + email |
| Safety/unusable field report | Potential booked-match impact | Critical | Dashboard + Web Push + email |
| Reimbursement settlement due | Field's 7-day settlement anchor | High | Dashboard + Web Push |
| Reimbursement dispute/freeze | Affected entries/portion | High | Dashboard + Web Push |
| Fraud case/appeal | Investigation or deadline | High | Dashboard + Web Push |
| Field ownership transfer | Both consents/admin review needed | High | Dashboard + Web Push |
| Super Admin MFA/recovery incident | Security event | Critical | Dashboard + Web Push + email |

**PROPOSED:** Allow admin to acknowledge or assign queue status (single admin now), but acknowledgment does not close business case or stop contractual deadlines.

# 8. Approved reminders and deadline semantics

## 8.1 Subscription reminders
- Exactly **3 days** and **1 day** before each independent field's expiry.
- First free **calendar month** starts from that field's first publication.
- After expiry, **3-day grace**. New app/manual bookings blocked after grace, not existing confirmed booking work.
- Renewal only after expiry; reminders must not contain an “Pay now” action that contradicts renewal timing. Use “Review subscription / Prepare renewal” before expiry.
- Renewal within 30 days late anchors to previous expiry; >30 days late starts at new payment/approval date with no new free trial.
- Reminders computed per field in field-local timezone; avoid duplicate reminders after retries or owner changes.

## 8.2 Booking reminders
**APPROVED:** Transactional reminders are in MVP. **OPEN PRODUCT DETAIL:** Exact booking reminder offsets (e.g. 24h/3h/1h) have not been confirmed by founder. Do not silently invent binding schedule.  
**PROPOSED DEFAULT for founder review:** 24 hours and 2 hours before confirmed booking start, but skip reminders when lead time is shorter or booking cancelled. The user may opt out of optional reminder push where permitted, while critical transactional inbox updates remain available.

## 8.3 Receipt/hold deadlines
- Initial hold: 15min for every eligible start at least 30min away (D38).
- Receipt uploaded before hold expiry and registered after scanning protects slot pending owner verification.
- Rejected receipt: 30min protected replacement window. Timeout releases the slot and does not create an account-level booking cooldown (D37).
- Underpayment: 30min correction, max 2 additional receipt attempts.
- Owner verification escalation: earlier of 30min after receipt upload or 60min before match; immediate when uploaded inside 60min. If unresolved after match end, Super Admin escalation; **never auto-confirm/cancel**.
- Customer reschedule: owner decision within 30min; if additional money required, 15min difference-proof window and owner verifies funds before finalizing.
- Refund due: 24h after approved/verified obligation; 48h customer silence never confirms refund.
- Fraud formal appeal: once per decision within 14 local calendar days from decision and available notice; admin decision within 7 local calendar days after appeal submission.

**PROPOSED:** Deadline reminders can be sent shortly before expiry, but scheduler must not mutate deadline, auto-confirm payments or extend holds as a side effect of notification failure.

# 9. Notification content and localization

## 9.1 Template contract
Every template includes:
- `event_code`, `template_version`, recipient role and locale.
- Localized title, concise body, accessible action label.
- Safe dynamic variables: field display name, booking reference, localized start time, verified amount and currency, deadline, relevant status.
- Deep link to authorized screen (customer booking, owner field case, admin case).
- Privacy classification and channel eligibility.
- Explicit state caveat when relevant: “Receipt uploaded; awaiting owner verification.”

**APPROVED:** Arabic RTL, Turkish and English. Market/language/phone prefix are independent; a +964 number can browse Turkish fields and vice versa. Money stays in original market currency; IQD integer dinars, TRY integer kuruş.

## 9.2 Example strings (PROPOSED copy, subject to language review)

| Code | Arabic | Turkish | English |
|---|---|---|---|
| Booking confirmed | تم تأكيد حجزك في {field} يوم {date} الساعة {time}. | {field} rezervasyonunuz {date} {time} için onaylandı. | Your booking at {field} is confirmed for {date} at {time}. |
| Pending verification | تم استلام وصل التحويل، وننتظر تأكيد صاحب الملعب. | Dekontunuz alındı; saha sahibinin onayı bekleniyor. | Receipt received; awaiting field owner verification. |
| Receipt rejected | تم رفض الوصل. يمكنك رفع وصل جديد قبل {deadline}. | Dekont reddedildi. {deadline} öncesinde yenisini yükleyin. | Receipt rejected. Upload a replacement before {deadline}. |
| Subscription expiring | اشتراك {field} ينتهي في {date}. | {field} aboneliği {date} tarihinde sona eriyor. | {field} subscription expires on {date}. |
| Refund proof | أرسل صاحب الملعب إثبات الاسترجاع. يرجى التأكيد أو الاعتراض. | Saha sahibi iade dekontu yükledi. Onaylayın veya itiraz edin. | Owner submitted refund proof. Confirm or dispute receipt. |
| Review invitation | اكتمل حجزك في {field}. قيّم تجربتك إذا رغبت. | {field} rezervasyonunuz tamamlandı. Deneyiminizi değerlendirin. | Your booking at {field} is complete. Rate your experience. |

**Privacy:** Push/email previews should not reveal full phone, IBAN, identity documents, receipt URLs or dispute evidence. Sensitive detail is viewed only after authenticated deep-link navigation.

# 10. Inbox experience and preferences

**Customer Flutter inbox (PROPOSED):**
- Tabs/filters: All, Bookings, Payments & Refunds, Reminders, Account.
- Each item: title, field, localized timestamp, unread marker, status and one actionable deep link.
- Notifications remain visible even if mobile push denied.
- Deep link requires valid authorization; if signed out, authenticate then route safely.
- Show read/unread and archived states, but archive never deletes audit history or cancels obligations.

**Owner Next.js inbox (PROPOSED):**
- Filter by independent field, urgency, unread and type.
- Field switcher retains identity across navigation.
- Highlight receipt verification, refund deadlines, subscription expiry and customer reschedule requests.
- Multiple fields under one account are not conflated; no single account-wide subscription state.

**Super Admin inbox (PROPOSED):**
- Queue by priority, market, independent field, case type, deadline and last update.
- Acknowledgment and business decision are separate operations.
- Critical email links require MFA-authenticated session; email is never a privileged approval channel.

**Preferences (PROPOSED):** Per-channel push opt-in, language, optional reminder controls. Never let user disable legally required in-app transaction history or suppress a pending refund obligation by muting notifications.

# 11. Delivery architecture — PROPOSED TECH

Use a durable transactional outbox, per-recipient inbox and per-channel delivery attempt log.

```text
Trusted business transaction
  ├── commit booking/payment/subscription/review state
  ├── append immutable domain event + audit
  └── insert notification_outbox row (same transaction)
          ↓
    Outbox worker / scheduled job
          ├── resolve current authorized recipient(s)
          ├── render locale-specific template
          ├── create recipient inbox item (idempotent)
          ├── send push / web push / critical admin email
          └── record delivery attempts + retries
```

**Proposed tables:**
- `notification_outbox(id, domain_event_id, event_code, field_id, booking_id, case_id, payload_minimal, occurred_at, available_at, status, attempts, last_error)`
- `notifications(id, recipient_user_id, field_id, event_code, title_key, body_key, safe_variables, deep_link, priority, created_at, read_at, archived_at)`
- `notification_deliveries(id, notification_id, channel, provider_message_id, attempt_no, status, sent_at, delivered_at, failure_reason)`
- `push_devices(id, user_id, platform, token_ciphertext, permission_state, last_seen_at, revoked_at)`
- `web_push_subscriptions(id, user_id, endpoint_ciphertext, p256dh_ciphertext, auth_ciphertext, last_seen_at, revoked_at)`
- `notification_preferences(user_id, locale, optional_reminders_enabled, mobile_push_enabled, web_push_enabled)`
- `notification_templates(event_code, locale, version, title_template, body_template, action_label, enabled)`
- `scheduled_notification_jobs(id, field_id, subject_id, event_code, scheduled_for, state, dedupe_key)`
- `notification_audit(id, actor_id, action, target_id, occurred_at, reason)`

**Data minimization:** The outbox should store identifiers and safe event snapshots, not full bank account numbers or identity documents. Provider tokens/secrets are encrypted; private proof paths are never included in push payloads.

## 11.1 Delivery invariants
1. Business state commits without waiting on push provider success.
2. One domain event may create multiple recipient inbox entries, but one recipient/event pair must not duplicate on retries.
3. Delivery attempts are **at least once**; use idempotency keys and provider deduplication where supported.
4. A recipient's authorization to view a field/booking/case is rechecked on deep-link open; never rely on stale push recipient permissions.
5. After ownership transfer, stop sending new field-owner notifications to former owner; retain only their lawful historic financial visibility.
6. A cancelled booking must suppress future booking reminders; subscription reminders use current field term, not stale date snapshots.
7. Backfill/replay must never send duplicate deadline reminders or mutate financial state.
8. Timezone and clock drift handled by trusted UTC scheduler and field-local date calculations.
9. Expired/invalid push tokens removed or disabled after provider feedback; no infinite retry loops.
10. Critical failures surface to Super Admin delivery monitoring, not silent false “delivered” labels.

## 11.2 Retry policy (PROPOSED)
- Transient provider failure: exponential backoff with jitter and capped attempts; use dead-letter queue after repeated failures.
- Permanent failure (revoked permission, invalid token): stop that channel and retain inbox item.
- Rate-limit/coalesce low-value repeated events, but **never** collapse distinct proof rejections, financial decisions or audit-significant events.
- Web Push and mobile push depend on browser/OS permissions and device capabilities; never promise guaranteed lock-screen delivery.
- Security/financial notification email to Super Admin must not include sensitive proof attachments.

# 12. Review eligibility and immutable lifecycle

**APPROVED:**
- A customer may review only after **an actual booking is completed**.
- One review per completed booking; star rating integer **1–5** plus text comment.
- No images or video in reviews.
- Submitted reviews **cannot be edited** by customer.
- Review is attributed to the **individual football field** played. An owner with 3 fields gets 3 separate review pools; no shared facility aggregate.
- Only genuine customers who completed a booking can review; no guest reviews without booking.
- Rating for a field = arithmetic mean of all individual eligible review ratings, **equal weight per review**. If zero reviews, display “No reviews yet,” not 0.0 stars.

**PROPOSED:** Use `reviews.booking_id UNIQUE`, `customer_id`, `venue_id` (canonical independent field), `rating SMALLINT CHECK (rating BETWEEN 1 AND 5)`, `text`, `created_at`, moderation visibility metadata and immutable source-booking completion snapshot.

**PROPOSED guard:** Require meaningful nonempty text, trim whitespace, cap text length to 1,000 Unicode characters and use server-side abuse filtering. This exact length limit is a **design proposal**, not a founder-approved policy.

# 13. Review submission flow

1. Trusted booking engine marks booking **completed**; ensure it was a legitimate fulfilled booking, not cancelled/refunded before play.
2. Backend computes `can_review` for the authenticated booking customer and ensures no existing review.
3. Customer sees “Rate this field” in booking details and optional transactional review invitation.
4. Customer selects 1–5 stars and enters text; accessible labels explain star choice.
5. Server validates completed booking, customer ownership, field match, uniqueness, text limits and abuse/safety rules.
6. Database transaction inserts review exactly once; duplicate submits return existing result, not second review.
7. UI shows immutable published review and no edit button.
8. Field's rating/count are recomputed or updated transactionally; ranking refreshes without paid boosts.

**IMPORTANT:** Review may not be submitted merely because scheduled start/end passed if completion status is not authoritative. Manual booking review eligibility requires an authenticated real customer and verified completed booking; **OPEN PRODUCT DETAIL** whether unpaid/cash manual bookings can ever become eligible. Until resolved, do not allow anonymous or unverifiable manual reviews.

# 14. Ratings aggregation and search

- One completed booking produces at most one eligible review, and that review counts exactly once.
- `rating_average = SUM(eligible_rating) / COUNT(eligible_reviews)` for the **individual field**. No owner-level or complex-level weighting.
- Preserve unrounded precision in backend calculations; round only for UI presentation using consistent rule (**PROPOSED** one decimal place).
- Display rating count alongside average. When count=0, show “No reviews yet”.
- Smart ranking uses distance + field rating + availability; no paid featured/premium ranking in MVP.
- Do not claim ranking weights are approved; exact weights belong to ranking technical specification.
- Review sorting **PROPOSED:** newest first, optionally highest/lowest rating filters. Do not hide low ratings simply to improve average.

# 15. Review moderation and integrity

**APPROVED principle:** Reviews must be authentic, booking-linked and immutable to the customer. The Super Admin has platform-level moderation authority, but exact content policy and appeals workflow require a separate reviewed policy.

**PROPOSED moderation controls:**
- Detect spam, harassment, private phone numbers, bank details and other sensitive data.
- Flag potentially abusive reviews for Super Admin; do not automatically punish owner/customer solely based on one low rating.
- Moderation actions (`visible`, `hidden_for_policy`, `restored`) recorded as append-only decisions with reason, reviewer, timestamp and original immutable text.
- Never rewrite review stars/text to sanitize; hide with reason if policy requires.
- Whether hidden reviews remain in public rating denominator is **OPEN PRODUCT DECISION**; do not silently choose a rule that changes public ratings.
- Provide abuse reporting without general customer-owner chat; exact reporting UI is **PROPOSED**.
- A review cannot be moved to another field after publication; corrections to mistaken booking-field association require investigated administrative data repair with audit, not user edit.

# 16. Fraud and financial boundary protections

- Notification messages cannot approve/reject transfer receipts, confirm funds, activate subscriptions, mark refunds received or pay reimbursements.
- Owner customer-payment verification and Super Admin subscription-payment verification are distinct authorities and separate notification templates.
- Subscription notices must specify **individual field**, amount/currency and term; never “all your fields active” because one payment was approved.
- Customer refund disputes and reimbursement fraud appeals use separate case IDs and notifications.
- Super Admin fraud appeal window: one appeal within 14 calendar days of decision and in-app notice availability; admin response within 7 calendar days.
- Customer silence for 48h after owner refund proof does not confirm receipt; send follow-up/escalate without changing state.
- Late customer transfer after expired hold does not resurrect booking; notification must direct user to refund/new-booking resolution.
- Saha-funded reimbursement eligibility starts 24h after match end, settlement every 7 days per field; notification is informational only.
- Restrict field-specific alerts to authorized current owner; a restriction on field A does not mislabel field B.

# 17. Operational observability and support

**PROPOSED metrics:**
- Outbox backlog age and volume, delivery success/failure per channel, invalid token rate, inbox creation latency.
- Event-to-notification delay percentiles, critical-event failure count, duplicate suppression count.
- OTP provider success/error and rate-limit counts (without exposing OTP content).
- Scheduled reminder job execution, skipped reminders due to cancellation/term changes, stale owner recipient prevention.
- Review submission attempts, rejected ineligible attempts, average/count reconciliation drift, moderation queue age.
- Per-market operational dashboards without cross-currency money aggregation.

**PROPOSED support tools:** Safe requeue by event ID; view delivery attempts and errors; preview localized template; test push subscription; reconcile missed inbox items. Replaying notifications never replays original booking/payment transaction.

# 18. Privacy, consent, retention and compliance

- Ask for mobile/Web Push permission contextually and respect OS/browser denial.
- Transactional inbox is necessary product functionality; optional reminders may have separate controls.
- Customer phone numbers used for OTP/security, not unsolicited marketing.
- Push payloads exclude full IBANs, wallet identifiers, receipt URLs, identity evidence and private chat text.
- Store device tokens and Web Push credentials encrypted and scoped to authenticated user.
- On account deletion, revoke push tokens and apply market-specific retention/anonymization rules; legally required booking/payment/dispute records may remain.
- Review author display name/privacy approach is **OPEN PRODUCT DETAIL**; avoid exposing phone number or full legal name by default.
- Data retention periods, consent rules, cross-border notification providers and Iraq/Türkiye privacy compliance require local legal review before production.

# 19. Proposed Flutter / Next.js implementation

```text
packages/
  notification-contracts/
    events.ts
    payloads.ts
    template-keys.ts
  localization/
    ar.json
    tr.json
    en.json
apps/
  customer-flutter/lib/features/
    notifications/
      data/
      domain/
      presentation/
    reviews/
      data/
      domain/
      presentation/
  owner-web/src/features/
    notification-center/
    field-review-summary/
  admin-web/src/features/
    notification-operations/
    review-moderation/
supabase/
  migrations/
    notification_outbox.sql
    notification_inbox.sql
    notification_deliveries.sql
    review_integrity.sql
  functions/
    notification-dispatch/
    reminder-scheduler/
    review-submit/
  tests/
    notifications/
    reviews/
```

**PROPOSED TECH:** Share event names and template keys across web/backend; generate typed Dart equivalents or maintain contract tests for Flutter. Provider credentials remain server-side. Supabase RLS must isolate inbox by recipient and reviews by authorized mutation rules. Admin actions use trusted service functions with audited authority.

# 20. Acceptance tests — NOTIF-T01 through NOTIF-T44

| ID | Priority | Expected result |
|---|---|---|
| NOTIF-T01 | P0 | A customer receives a durable in-app item after booking confirmation. |
| NOTIF-T02 | P0 | Receipt upload says pending verification, never confirmed/paid. |
| NOTIF-T03 | P0 | Push failure does not roll back or alter booking state. |
| NOTIF-T04 | P0 | A field A subscription alert never implies field B is expired. |
| NOTIF-T05 | P0 | Owner with several fields can filter inbox per independent field. |
| NOTIF-T06 | P0 | Subscription reminders fire 3d and 1d before each field expiry, once each. |
| NOTIF-T07 | P0 | Before expiry, subscription reminder does not offer prohibited early renewal. |
| NOTIF-T08 | P0 | After 3-day grace, only affected field stops accepting new bookings. |
| NOTIF-T09 | P0 | Customer rejection notification includes reason and 30min retry deadline. |
| NOTIF-T10 | P0 | Underpayment notice shows correct amount and correction window. |
| NOTIF-T11 | P0 | Owner review escalation follows earlier of upload+30min or match−60min. |
| NOTIF-T12 | P0 | Receipt uploaded within 60min escalates immediately. |
| NOTIF-T13 | P0 | Unreviewed receipt at match end alerts admin without auto-confirm/cancel. |
| NOTIF-T14 | P0 | Customer reschedule owner decision and 15min difference deadlines are accurate. |
| NOTIF-T15 | P0 | Cancelled booking does not receive upcoming match reminder. |
| NOTIF-T16 | P0 | Customer refund proof alert permits confirm/dispute, no silence auto-confirm. |
| NOTIF-T17 | P0 | Overdue 24h refund alerts admin and affected owner. |
| NOTIF-T18 | P0 | Critical admin email contains no sensitive private proof. |
| NOTIF-T19 | P0 | Former owner stops receiving new operational alerts after field transfer. |
| NOTIF-T20 | P0 | Unauthorized deep link denies access even if push was previously received. |
| NOTIF-T21 | P0 | Duplicate outbox delivery does not create duplicate inbox items. |
| NOTIF-T22 | P0 | Provider retry does not repeat original business transaction. |
| NOTIF-T23 | P0 | Invalid push token is retired; inbox item remains available. |
| NOTIF-T24 | P0 | Arabic RTL notifications display phone/reference/IBAN safely LTR. |
| NOTIF-T25 | P0 | Iraqi/Turkish amounts retain correct original currency/minor-unit formatting. |
| NOTIF-T26 | P0 | All deadline displays use field-local time with UTC authority. |
| NOTIF-T27 | P0 | OTP never appears in notification inbox or provider logs. |
| NOTIF-T28 | P0 | SMS OTP obeys 5min expiry, 5 attempts, 60sec resend, hourly rate limit. |
| NOTIF-T29 | P0 | Customer without completed booking cannot submit review. |
| NOTIF-T30 | P0 | Completed booking permits at most one review, even under concurrent submit. |
| NOTIF-T31 | P0 | Rating must be integer 1–5 with text; no images. |
| NOTIF-T32 | P0 | Submitted review cannot be edited by customer. |
| NOTIF-T33 | P0 | Review belongs to booked independent field, not owner portfolio. |
| NOTIF-T34 | P0 | Rating average equally weights all eligible individual reviews for field. |
| NOTIF-T35 | P0 | Field with no reviews shows “No reviews yet,” not 0 stars. |
| NOTIF-T36 | P0 | Cancelled/held/unverified booking cannot trigger review eligibility. |
| NOTIF-T37 | P0 | Customer cannot review a different owner's booking. |
| NOTIF-T38 | P0 | Owner cannot fabricate or edit customer review. |
| NOTIF-T39 | P0 | Review moderation preserves original immutable content and audited decision. |
| NOTIF-T40 | P0 | No customer SMS/WhatsApp marketing workflow exists in MVP. |
| NOTIF-T41 | P1 | User who denies push still receives durable inbox items. |
| NOTIF-T42 | P1 | Arabic/Turkish/English templates render with accessible labels. |
| NOTIF-T43 | P1 | Review invite appears only after trusted completion event. |
| NOTIF-T44 | P1 | Replaying event safely requeues notification, never financial state change. |

# 21. Founder review checklist / unresolved details

**Previously approved rules are preserved. The following require review rather than assumed approval:**
1. **OPEN:** Exact booking reminder offsets. Proposal: 24h and 2h before match; skip if too close/cancelled.
2. **OPEN:** Minimum/maximum review text length; proposal: meaningful nonempty text, 1,000 Unicode characters maximum.
3. **OPEN:** Whether a verified completed **manual** booking can generate a customer review; proposal: only when a real authenticated customer is linked and completion verified.
4. **OPEN:** How hidden/moderated reviews affect public rating denominator; propose documented policy before moderation feature ships.
5. **OPEN:** Review author display name/privacy; proposal: non-identifying display name and no phone number.
6. **OPEN:** Optional reminder push preferences and whether dark-mode inbox styling is in launch scope.
7. **EXTERNAL:** Iraq/Türkiye SMS, push/Web Push provider availability, consent and data retention requirements.
8. **FOUNDER APPROVAL:** Confirm proposed notification priority/copy, review UX, owner/admin inbox design, and this complete document.

**Approval status:** DRAFT. Do not mark this file approved until founder explicitly says so.

---

**End of file.**
