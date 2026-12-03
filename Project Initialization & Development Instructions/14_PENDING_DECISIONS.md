# SAHA — Decision Register and Outstanding Launch Dependencies

**Document:** `14_PENDING_DECISIONS.md`  
**Status:** Founder decisions D01–D39 recorded; external verification and implementation dependencies remain OPEN
**Date:** 2026-11-17  
**Scope:** Saha customer application (Flutter), venue owner dashboard and Super Admin dashboard (Next.js), Supabase backend, Iraq and Türkiye markets.

> **Important:** This is a decision register, not a list of unanswered questions. The founder has explicitly approved the decisions below. Do not reopen or override them during implementation without an explicit change request. Remaining OPEN items are operational, legal, vendor, and engineering validations—not implicit permission to invent business policy.

## 1. Approved founder decisions (RESOLVED)

### Reviews, reminders, and identity (01–06)

| ID | Decision | Approved requirement |
|---|---|---|
| D01 | Booking reminders | Send customer match reminders **24 hours** and **2 hours** before the booking start. If a reminder's scheduled time has already passed when the booking is confirmed, skip that reminder; do not send it late. |
| D02 | Review text length | Maximum **1,000 characters** per public venue review. |
| D03 | Eligibility for manual-booking reviews | Permit a review of a manual booking **only** when the customer's phone is verified, the verified customer identity is linked to that specific manual booking, and actual booking completion is established. Otherwise, no review. |
| D04 | Review moderation and rating aggregates | When only policy-violating review **text** is hidden, the valid star rating **continues to count** toward the venue average. When the review is confirmed **fake or fraudulent**, exclude the **entire review including its stars** from the average. Preserve original evidence and moderation/audit history. |
| D05 | Public reviewer name | Display **first name plus first initial of surname** (e.g., `Ali H.`). Never expose phone number or other private contact information. |
| D06 | Optional reminders | Customers may disable **optional match reminders** in settings. Essential transactional notifications must remain available in-app and must not be suppressed by this preference. |

### Appearance, language, and market selection (07–11)

| ID | Decision | Approved requirement |
|---|---|---|
| D07 | Theme support | Support **Light Mode and Dark Mode from the first release**. Default to the device/system appearance; allow the user to manually override the theme. Apply consistently across relevant customer and dashboard interfaces. |
| D08 | Initial app language | On first launch, detect and use the device language when supported. Allow manual language changes at any time. Supported languages: **Arabic, Turkish, English**. Language choice must **not** change the selected country/market. |
| D09 | Unsupported device language | Default to **English** when the device language is unsupported; users can change it manually at any time. |
| D10 | Country switching | Customers can freely switch between **Iraq and Türkiye** inside Saha. Refresh market-specific **currency, cities, and venue listings** without switching their account or chosen UI language. The venue's market determines transaction currency. |
| D11 | City persistence per country | Remember the **last selected city independently for each country**. Switching back to a country restores that country's previously selected city. |

### Pilot launch and discoverability (12–15)

| ID | Decision | Approved requirement |
|---|---|---|
| D12 | Pilot markets | Run the pilot in **Iraq and Türkiye simultaneously**, initially with a limited set of participating venues in each country. |
| D13 | Pilot venue count | **No fixed numerical target or minimum** for pilot venues. Onboard and activate venues gradually as they become ready. |
| D14 | Pilot customer access | The customer app is **publicly accessible** during the pilot. Only **approved and activated** venues may accept bookings. |
| D15 | Empty cities | Show cities even when they have **zero active venues**. Display a clear no-availability empty state and suggest selecting another city; do not misrepresent this as an application error. |

### Support center, tickets, and attachments (16–20)

| ID | Decision | Approved requirement |
|---|---|---|
| D16 | General support experience | Implement **both** (A) an in-app support/contact form that creates tickets visible to Super Admin and (B) a simple **Help Center/FAQ** with ticket submission and status tracking. General support is separate from the **refund-dispute-only** chat. Ticket statuses: new, in progress, waiting for user, resolved, closed. |
| D17 | Support attachments | Allow **up to three images per support ticket**. General ticket attachments do not include PDFs under this decision. Keep financial receipts and sensitive financial evidence in their dedicated secure flows. Restrict access to the ticket participants and authorized administration; validate and scan uploads. |
| D18 | Threaded ticket replies | The customer or venue owner and Saha administration may exchange **two-way replies within the same support ticket**, retaining a complete reply history. This does **not** create general-purpose chat between users. |
| D19 | Reopening tickets | A user may **reopen a closed support ticket at any time**, with **no reopening deadline**. Preserve prior replies and history. |
| D20 | Automatic support priority | Automatically assign ticket priority based on issue type. Super Admin may adjust priority, but must provide a **reason** and create an **Audit Log** entry. |

### Support SLA, operating hours, and service continuity (21–27)

| ID | Decision | Approved requirement |
|---|---|---|
| D21 | Priority-based response targets | Assign a **target time to first response** based on priority. Alert Super Admin when overdue. These are **operational targets, not guaranteed customer response promises**. |
| D22 | Target durations | **High/urgent: 30 minutes; Medium: 4 hours; Low/normal: 24 hours** to first response. |
| D23 | SLA counting model | **High/urgent** target clock runs **24/7**. **Medium and Low** target clocks run **only during configured support operating hours**. |
| D24 | Initial support hours | **10:00–22:00 every day** in both Iraq and Türkiye, interpreted in the **local timezone of each market**. |
| D25 | Editable country-specific support hours | Super Admin can change support operating hours **independently for each country** via the dashboard; record **every change** in the Audit Log. The initial default remains 10:00–22:00 daily. |
| D26 | Effect of support-hours changes | Apply changed hours **prospectively to remaining SLA time** for open tickets. Preserve time already accrued; **do not retroactively recalculate** previously counted time. Audit the change. |
| D27 | Support during maintenance | Keep ticket submission **available during maintenance insofar as infrastructure permits**; handle accepted tickets when service resumes. If connectivity prevents confirmed server receipt, show a truthful pending/error state and retry safely—**never claim a ticket was successfully submitted without acknowledgment**. |

### Support ratings, reporting, and pilot exit (28–31)

| ID | Decision | Approved requirement |
|---|---|---|
| D28 | Support quality ratings | After a support ticket is closed, the customer or venue owner may rate support **1–5 stars**, with an **optional text comment**. Ratings are **internal to Saha**, not public venue ratings. |
| D29 | Updating support ratings | If a ticket is **reopened and subsequently closed again**, its support rating may be updated. Preserve prior rating versions/history. This exception **does not apply** to immutable public venue reviews. |
| D30 | Support analytics | Build a comprehensive **Super Admin support analytics dashboard** including ticket volumes and states, first-response times, target/SLA compliance, support ratings, and filters by **country, time period, and priority**. |
| D31 | Pilot readiness and expansion | **Super Admin** decides whether Saha is ready to expand based on a **readiness report** covering bookings, payments, technical issues, and support performance. **No mandatory fixed numeric thresholds** for expansion. Record the decision and supporting report. |

## 2. Cross-document consistency requirements

The following are previously approved Saha requirements and must remain consistent with decisions D01–D31. They are listed here to prevent a coding agent from implementing the decision register in isolation.

1. **Independent field model:** One physical football field = one independently bookable, independently subscribed `venue` record. One owner account may manage multiple fields. Booking inventory, reviews, subscription/trial, price, operating hours, and restrictions are per field. `venues.id` / `venue_id` identifies one field.
2. **Market separation:** Iraq uses IQD and the Baghdad timezone; Türkiye uses TRY and the Istanbul timezone. Language, phone prefix, account identity, and selected market are distinct concepts. Market-specific payment, legal, pricing, and operational settings must not be conflated.
3. **Platforms:** Flutter customer app; Next.js owner and Super Admin dashboards; Supabase PostgreSQL/Auth/Storage and trusted backend functions. Enforce roles, data access, money, and inventory rules server-side with RLS, transactions, idempotency, audit, and reliable background processing.
4. **Customer booking:** Anonymous venue browsing; verified phone OTP at booking completion. One-hour aligned slots, book 1–3 contiguous hours, minimum 30 minutes before start, and a 14-calendar-day local booking horizon.
5. **Customer payments:** Pay **50% deposit or 100% upfront** by direct bank transfer to the **venue owner's account**; Saha does not collect customer booking funds. Owner verifies actual receipt before confirmation. Hold and receipt retry deadlines remain governed by `05_BOOKING_AND_PAYMENT_ENGINE.md` and the backend spec.
6. **Owner subscriptions:** Subscription per field; first calendar month free on first publication; market defaults **30,000 IQD/field/month** and **1,250 TRY/field/month**; owner transfers subscription money to **Saha**. Only Super Admin verifies subscription funds and approves, with reason/audit for overrides.
7. **Refunds and disputes:** Eligible customer cancellation at least 3 hours before the match returns 100% of verified customer funds; later cancellation generally nonrefundable absent an approved exception. Paid confirmed bookings cannot be unilaterally cancelled by owners. Refund disputes use their **own restricted chat**, separate from general support tickets.
8. **Venue reviews:** Only completed real bookings, one review of 1–5 stars plus text per eligible booking; no photos and no user editing. Review moderation follows D04; the venue's rating aggregates are separate from support-service ratings.
9. **Promotions:** Customer promo codes are separate from owner subscriptions and are valid only for qualifying 100%-upfront app bookings, not deposit or manual bookings. Preserve funder consent and reimbursement ledger rules from approved `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`.
10. **Notifications:** Customer in-app/push; owner dashboard/Web Push; Super Admin dashboard/Web Push and critical email; SMS for OTP. No general marketing SMS/WhatsApp in MVP. D01 and D06 define customer reminder behavior.
11. **Pilot geography:** Initial market city candidates include Baghdad, Istanbul, and Yalova; D12 does not require all three to be fully activated on day one. D13 permits staged activation with no fixed quota.
12. **Security:** Restrict ticket access to the originating customer/owner and authorized admin. Treat attachments and support messages as private user data. Maintain audit history for admin priority edits, support-hours changes, financial decisions, and other privileged operations.

## 3. Open dependencies requiring external verification or explicit later configuration

**These are not unresolved founder choices among D01–D31.** They are execution prerequisites or technical decisions that must be validated before production release. Do not fill them with invented provider credentials, bank details, legal conclusions, or unsupported guarantees.

| ID | Open item | Required action / acceptance evidence | Owner / timing |
|---|---|---|---|
| O01 | SMS/OTP delivery in both countries | Select and test providers/routes for Iraq and Türkiye, including delivery reliability, sender restrictions, costs, fallback, abuse limits, and phone-number normalization. | Engineering + operations; before public bookings |
| O02 | Push notification reliability | Validate APNs/FCM/Web Push permissions, delivery, deduplication, retry behavior, and urgent owner/admin alerts. Avoid treating push delivery as a guaranteed acknowledgment. | Engineering; before pilot |
| O03 | Owner and Saha bank receiving details | Verify real owner bank account information per field and real Saha subscription receiving accounts per market; configure securely. Never invent IBANs or banking identifiers. | Operations + Super Admin; before payments |
| O04 | Local legal/tax/privacy review | Obtain qualified Iraq/Türkiye review for consumer protection, refunds, privacy, consent, data retention, invoicing/tax, payment flows, cross-border processing, and financial record obligations. | Legal/finance; before launch |
| O05 | App Store / Google Play readiness | Confirm developer accounts, policies, privacy disclosures, age requirements, payment policy implications, store listings, testing, and approval. | Product + engineering; before distribution |
| O06 | Pilot field readiness | Verify each field's identity/ownership, location, receiving account, photos, hours, price, subscription/trial state, and ability to confirm payments/refunds before activation. No fixed number required (D13). | Operations; per field |
| O07 | Support staffing and urgent coverage | Arrange actual **24/7 urgent ticket monitoring** capable of aiming for 30-minute first response, plus local-market 10:00–22:00 daily coverage for medium/low. If staffing is not available, report this as an operational readiness risk rather than silently claiming compliance. | Operations; before pilot |
| O08 | Support priority taxonomy | Implement a documented mapping of issue categories to High/Medium/Low, including urgent near-term booking and payment problems; make admin overrides reasoned/audited. Founder has approved the mechanism, not a comprehensive issue taxonomy. | Product + engineering; before pilot |
| O09 | Support SLA semantics and DST | Specify precise first-response event (qualifying human/admin response vs automated acknowledgment), pause behavior while waiting for user, country-local support calendar and DST, ticket reopening behavior, and deterministic SLA calculations; test retroactive-history preservation (D26). Do not change approved target durations. | Engineering + product; before pilot |
| O10 | Maintenance/offline support delivery | Design durable submission/retry with idempotency, clear client-side pending/failed status, and no false receipt claims. Complete unavailability cannot be guaranteed away by policy (D27). | Engineering; before pilot |
| O11 | Ticket attachment security | Validate image formats, size limit, malware scanning, private storage, authorization, safe rendering, retention, and abuse limits. Founder fixed **count at 3** but did not set a separate support-image byte-size limit. | Security + engineering; before pilot |
| O12 | Support ratings and analytics implementation | Define denominator and reporting rules for first-response compliance, reopened tickets, rating revisions, time periods, and cross-market comparisons. Keep full historical versions while displaying the appropriate current rating. | Product + engineering; before pilot |
| O13 | Pilot readiness report | Implement a reviewable report covering bookings, direct transfers/confirmation, defects/incidents, support/SLA, and unresolved risks. Super Admin makes the final expansion decision; **do not add mandatory numerical gates** (D31). | Product + Super Admin; before expansion |
| O14 | Deployment, observability, incident response | Configure environments, secrets, monitoring, backup/restore, audit integrity, incident escalation, and tested rollback procedures for both markets. | Engineering + operations; before pilot |
| O15 | Market-specific data governance | Validate hosting, retention, access controls, account deletion/anonymization and lawful preservation of accounting/dispute records; avoid deleting records under legal hold. | Legal + engineering; before pilot |

## 4. Implementation guidance for Codex

- Treat every **D01–D31** row as an approved business requirement, not an open question.
- Implement feature flags/configuration where appropriate, but **do not silently defer approved MVP functionality** merely because the pilot is small.
- Cross-check existing approved documents, especially `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`, `07_DATABASE_AND_BACKEND_v2.1.md`, `09_UI_UX_DESIGN_SYSTEM.md`, `10_NOTIFICATIONS_AND_REVIEWS.md`, `11_TECHNICAL_ARCHITECTURE.md`, `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`, and `13_DEVELOPMENT_ROADMAP.md`.
- If an older document conflicts with a more recent explicit founder decision here, **flag the conflict and update the older specification consistently**; do not silently ship two different behaviors.
- Keep **support ticket messages**, **refund dispute messages**, **venue reviews**, and **support-service ratings** in distinct authorization and data models.
- Use market-local timezones for city/market UX and support-hour scheduling; store canonical event instants in UTC. Country switching must not mutate account identity or language preferences.
- Make critical workflows auditable: admin ticket-priority changes, country support-hour changes, SLA clock history, support rating versions, pilot readiness decisions, and all financial/admin overrides.
- For every open dependency O01–O15, track an owner, evidence, status, and release-blocking assessment. Obtain explicit confirmation where a vendor, legal professional, or operator must supply facts.

## 5. Final decision status

- **Founder questions asked:** 31
- **Founder decisions resolved:** 31 / 31
- **Founder decisions pending from this questionnaire:** 0
- **Outstanding execution/validation dependencies:** O01–O15
- **Next planned document:** `AGENTS.md` — coding-agent instructions, repository conventions, task sequencing, cross-document precedence, security constraints, and definition of done.

## 6. Supplemental founder-approved decision (2026-11-20)

| ID | Decision | Approved requirement |
|---|---|---|
| D32 | Venue Owner sign-in methods | Venue Owners may choose phone OTP or passwordless email OTP at sign-in. Email OTP must not create users and is not account recovery or phone-change verification. Fresh phone verification remains required for sensitive payment-destination actions. Super Admin email/password + mandatory TOTP is unchanged. |

Treat D32 as the historical 2026-11-20 owner sign-in decision; its owner-authentication method is superseded by D33. It does not change customer authentication or the other D01–D31 decisions.

| ID | Decision | Approved requirement |
|---|---|---|
| D33 | Venue Owner email/password and self-registration (2026-11-22; sign-in method superseded by D35) | Venue Owners may create an account. Signup creates an Auth identity only; it grants no owner role, venue membership, Super Admin access, or publication rights. The owner submits an application and must pass the existing Super Admin review/linking/activation rules before operating a field. Customer authentication, sensitive owner phone verification, and Super Admin authentication are unchanged. D35 supersedes D33 only on the owner sign-in method. |
| D34 | Owner name and contact details during onboarding (2026-11-22) | After sign-in, the venue owner enters their full name and a contact phone number in the About You onboarding step. Do not repeat the already authenticated email as an editable or read-only onboarding field; it remains the Auth account identity. The selected Iraq/Türkiye market determines the phone prefix. Save the entered name to the authenticated owner's existing `profiles.display_name` and include it in the same trusted transaction as the venue application. This adds no new identity, authorization, or venue-approval rule. |
| D35 | Venue Owner passwordless email magic links (2026-11-25) | Venue owners enter an email address and receive a one-time magic link for sign-in and self-registration. Opening the link confirms the email and authenticates the user; a new Auth identity may be created. Registration alone grants no owner role, venue membership, access to another user's application, Super Admin access, or publication rights. Owners must submit an application and pass existing Super Admin review/linking/activation rules before operating a field. This supersedes D33 only on the owner sign-in method. Customer authentication, sensitive owner phone verification, and Super Admin authentication are unchanged. |
| D36 | Venue Owner Google OAuth option (2026-11-25) | Add Google OAuth sign-in and self-registration as an additional owner method alongside D35 email magic links. OAuth may create an Auth identity but grants no owner role, venue membership, access to another user's application, Super Admin access, or publication rights. Existing application review/linking/activation rules remain. Google provider credentials and redirect allow-list entries must be configured in Supabase. Customer authentication, sensitive owner phone verification, and Super Admin authentication are unchanged. |
| D37 | Remove expired-hold booking cooldown (2026-11-27) | Do not block customer booking creation because three initial holds expired within a rolling 24-hour period; remove `booking_hold_restriction_active` enforcement and its Super Admin override path. Keep expiry events as history/analytics and keep the one-active-booking rule. If a legacy backend still returns the retired error, explain the 3 expired holds in the last 24 hours instead of showing a connection error. |
| D38 | Uniform 15-minute booking hold (2026-11-29) | Use a 15-minute initial hold for every eligible slot at least 30 minutes ahead. Remove the former 5-minute near-start hold. The receipt upload deadline, 30-minute rejected-receipt retry, minimum lead, and other booking rules are unchanged. Update approved specifications, tests, and the forward migration; do not edit an already-applied migration. |
| D39 | Temporary Super Admin publication exception while owner SMS/OTP is unavailable (2026-12-01) | A Super Admin may publish an otherwise eligible field after independently checking the submitted payment destination through a trusted source, explicitly attesting to that check, and recording a non-sensitive reason in immutable audit history. Scope the bypass to that field's publication record; do not set or imply owner phone verification. Require the current manual-check record for every unverified owner phone regardless of the separate owner payment-edit OTP setting. Do not change that setting (Development read-back: false on 2026-12-01), customer booking OTP or other publication checks; do not enable Cloud Phone Auth. Remove this temporary publication exception when secure owner SMS/OTP is restored. |

## 7. Follow-up implementation blockers

- **B02 — Reschedule price-difference outcomes:** `05_BOOKING_AND_PAYMENT_ENGINE.md` §§12.1–12.2 leaves the difference-payment window and owner approval sequencing open; `07_DATABASE_AND_BACKEND_v2.1.md` §6.1 specifies a 15-minute positive-difference proof window; `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` §6.2 leaves coupon treatment and exceptional partial refunds open. Show the proposed difference before a decision, but do not finalize a changed booking involving a price difference until those policies are reconciled.
- **B03 — Subscription proof visibility:** `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md` §4.3 permits the assigned owner to view their proof, while `07_DATABASE_AND_BACKEND_v2.1.md` §11 marks subscription proofs Super-Admin-only. Until resolved, keep evidence private to Super Admin and expose only the owner's own submission status and decision.
