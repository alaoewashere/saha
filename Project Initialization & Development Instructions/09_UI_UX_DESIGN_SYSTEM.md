# SAHA — 09_UI_UX_DESIGN_SYSTEM.md
## Cross-Platform Design System, Interaction Patterns and Accessibility Specification

**Version:** 1.1
**Date:** 2026-11-20
**Status:** Founder-approved light/dark palettes and system/manual theme selection; unrelated design proposals remain proposals.
**Language:** English (product supports Arabic, Turkish and English)  
**Platforms:** Flutter iOS/Android customer app; Next.js responsive owner dashboard; Next.js responsive Super Admin dashboard  
**Markets:** Iraq (IQD, Asia/Baghdad) and Türkiye (TRY, Europe/Istanbul)  
**Related documents:** `00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `02_CUSTOMER_APP_SPECIFICATION.md`, `03_VENUE_OWNER_DASHBOARD.md`, `04_SUPER_ADMIN_DASHBOARD.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`, `07_DATABASE_AND_BACKEND_v2.1.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `10_NOTIFICATIONS_AND_REVIEWS.md`, `11_TECHNICAL_ARCHITECTURE.md`.

> **Implementation contract:** Business rules identified as APPROVED below come from the founder. The palettes in §3 and Light/Dark/System behavior are founder-approved as of 2026-11-20. Other typography, component shapes, navigation placements, animation durations and screen compositions remain **DESIGN PROPOSALS** unless separately approved. Do not turn proposed design into new booking, financial, role or subscription policy. **One physical football field = one independent public listing = one independent monthly subscription.** An owner can manage several fields through one account; there is no umbrella subscription for multiple fields.

---

# 1. Experience goals

Saha should make finding and booking a football field straightforward for customers, managing reservations fast for field owners, and reviewing financial/operational exceptions safe for the Super Admin.

**Approved product constraints:**
- Customers may browse without authentication; verified phone OTP is required only when finalizing a booking.
- Customer mobile experience is Flutter; owner/admin management is Next.js web.
- Iraq and Türkiye are separate market configurations, not merely translations. Market determines currency, available destinations, city/area taxonomy and legal/operational copy.
- Arabic, Turkish and English; Arabic requires full right-to-left layout and accessible numeral/currency formatting.
- Booking slots are 60-minute aligned; booking duration 1–3 contiguous hours, minimum 30-minute lead and availability through the end of the 14th local calendar day.
- Booking payments are 50% deposit or 100% upfront by direct transfer to field owner. Promo codes are eligible only for full-upfront app bookings.
- Each independently listed field has its own price, calendar, photos/video, reviews, status, subscription and owner receiving details.
- Saha does not collect customer booking transfers, and a screenshot/receipt is not proof that funds actually arrived.
- Do not show paid ranking, premium badges, or Featured placements in MVP.

**Proposed experience principles:** Clarity before cleverness; visible status and next action; transparent prices and money destinations; low-cognitive-load booking; readable RTL; graceful slow connections; strong accessibility; honest pending states; no fake urgency.

# 2. Design governance and token ownership

| Layer | Purpose | Source of truth |
|---|---|---|
| Product policies | Booking, payment, refunds, subscriptions, roles | Approved product/engine/security documents |
| Design tokens | Colors, spacing, radius, type, elevation | This file after founder visual approval |
| Component contracts | Buttons, cards, forms, status, alerts | This file and component tests |
| Platform mapping | Flutter widgets, Next.js React components | Shared semantic token JSON + platform adapters |
| Localization | Translated strings, ICU pluralization, formats | Versioned i18n catalogs and locale tests |
| Operational/legal text | Country-specific notices, consent, privacy | Legal-reviewed content per market |

**Proposed:** Store semantic tokens as machine-readable JSON and generate Flutter ThemeExtensions and CSS custom properties. Avoid hand-copying inconsistent colors across apps. Semantic role names (e.g. `surface.primary`, `status.warning`) are stable; raw hex values may change after founder approval.

# 3. Founder-approved visual direction

**Status: APPROVED — founder decision, 2026-11-20. Light: Option A (Calm Green). Dark: Option B (Sporty Dark + Volt Lime).**

Visual personality: calm, confident, sport-focused, clean, approachable; use football imagery sparingly. Prefer a neutral canvas with one restrained field-green accent. The approved palettes below control all products. Logo and font choices remain unapproved.

## 3.1 Approved color tokens — light mode

| Token | Hex | Intended usage |
|---|---|---|
| `brand.primary` | `#147D52` | Main CTAs, selected controls |
| `brand.primaryHover` | `#106641` | Hover / pressed |
| `brand.primarySoft` | `#E9F5EE` | Selected backgrounds |
| `brand.onPrimary` | `#FFFFFF` | Text on primary |
| `text.primary` | `#17221C` | Main text |
| `text.secondary` | `#536158` | Supporting text |
| `text.tertiary` | `#6F7B73` | Metadata |
| `surface.page` | `#F7F9F7` | Main page background |
| `surface.card` | `#FFFFFF` | Cards, sheets |
| `surface.subtle` | `#F0F4F0` | Secondary surfaces |
| `border.default` | `#DCE4DD` | Dividers, input outlines |
| `focus.ring` | `#147D52` | Keyboard focus |
| `status.success` | `#176D46` | Confirmed, verified |
| `status.warning` | `#8B5700` | Action needed, grace |
| `status.error` | `#B42318` | Failed, overdue, rejected |
| `status.info` | `#2057A5` | Informational states |
| `status.neutral` | `#536158` | Draft, unknown, inactive |

**Accessibility requirement:** Approved palette values must be used with appropriate foreground pairings; approval alone does not guarantee contrast. Measure actual foreground/background pairings to WCAG 2.2 AA before release; adjust token shades where needed. Never use color alone to indicate status.

## 3.2 Approved dark-mode tokens

| Token | Hex | Usage |
|---|---|---|
| `surface.page` | `#0A0F0D` | App background |
| `surface.card` | `#141C18` | Elevated surface |
| `surface.subtle` | `#0B3B24` | Secondary |
| `text.primary` | `#F2F6F3` | Main text |
| `text.secondary` | `#8FA097` | Secondary |
| `border.default` | `#30483A` | Outlines |
| `brand.primary` | `#1DB868` | Primary actions |
| `brand.highlight` | `#C8F31D` | Volt Lime emphasis and selected navigation |
| `brand.onHighlight` | `#0F1A14` | Text on lime |
| `brand.onPrimary` | `#0F1A14` | Text on accent |
| `focus.ring` | `#C8F31D` | Keyboard focus |

**APPROVED:** Follow system appearance by default and support persisted Light / Dark / System selection in all three products. Arabic RTL and language/market independence are preserved. Volt Lime `#C8F31D` is the dark emphasis/selected-navigation accent, paired with `#0F1A14` text; dark green `#0B3B24` is a supporting surface. Primary buttons use `#1DB868` with `#0F1A14` text. No unrelated product rule is changed by this approval.

Implementation source: `packages/theme/tokens.json`; `node scripts/generate-theme.mjs` generates the shared web variables and Flutter palette. Control borders, status shades and focus mappings are engineering accessibility choices, not new founder business decisions. Subtle card borders are decorative; controls use a stronger outline. Status always retains its text label.

## 3.3 Founder-approved Flutter mobile direction (2026-11-20)

The latest generated SAHA customer mobile mockup is the approved visual reference. Its image file was not found in this workspace during implementation; exact image comparison remains pending receipt of that reference. This does not revoke the approved written visual direction.

**APPROVED:** Premium, modern, energetic and spacious mobile presentation; bold heading hierarchy; rounded field cards, prominent visual hero, large touch targets and rounded bottom navigation. Use authentic field photos when verified media exists. Never substitute unrelated images as a real field photo or fabricate ratings, locations, prices or booking outcomes. Hero emphasis does not mean paid Featured ranking. Light is Option A (Calm Green); dark is Option B (Sporty Green + Volt Lime), using the shared semantic tokens above. The existing dashboard design remains approved.

Reusable mobile components include field cards, search/filter controls, availability selectors, booking progress/status displays and loading/empty/error/success feedback. Arabic RTL and Turkish/English localization remain mandatory. Exact font families, animation timings and individual screen compositions remain proposed unless separately approved. This visual decision changes no booking, payment, authentication or subscription rule.

## 3.4 Semantic states

| State | Text + icon | Suggested treatment |
|---|---|---|
| Available | “Available” + calendar/check icon | Neutral/positive |
| Held | “Temporarily reserved” + clock | Info |
| Awaiting proof | “Upload transfer receipt” + upload | Warning |
| Awaiting owner verification | “Pending owner confirmation” + clock | Warning |
| Confirmed / Paid | “Confirmed” + check | Success |
| Receipt rejected | “Receipt rejected” + alert | Error + correction CTA |
| Refund pending | “Refund in progress” + refresh | Info |
| Refund disputed | “Refund disputed” + alert | Warning/error |
| Trial | “Free trial” + calendar | Info |
| Grace period | “Grace period — expires …” + clock | Warning |
| Subscription expired | “Subscription expired” + lock | Error |
| Suspended | “Bookings paused” + shield | Error/neutral |

Use backend canonical state, not frontend-inferred payment status. Never label an uploaded receipt as “Paid” before owner or Super Admin verifies the appropriate actual transfer.

# 4. Typography — proposed

| Role | Mobile size / line height | Web size / line height | Weight |
|---|---|---|---|
| Display | 30 / 38 | 36 / 44 | 700 |
| Heading 1 | 26 / 34 | 30 / 38 | 700 |
| Heading 2 | 22 / 30 | 24 / 32 | 650 |
| Heading 3 | 18 / 26 | 20 / 28 | 650 |
| Body | 16 / 24 | 16 / 24 | 400 |
| Body small | 14 / 21 | 14 / 21 | 400 |
| Caption | 12 / 18 | 12 / 18 | 400 |
| Button | 15 / 22 | 14 / 20 | 600 |
| Numeric metric | 24 / 30 | 28 / 34 | 700 |

**Font proposal:** Arabic: Noto Sans Arabic; Latin/Turkish: Inter or system UI. Use licensed, bundled/subsetted assets if needed, with platform fallbacks. Never assume all fonts share identical metrics. Turkish characters `ÇĞİÖŞÜçğıöşü` must render accurately. Arabic diacritics and numerals must not clip. Minimum readable body size should generally remain 16sp/px on customer mobile; honor dynamic text scale.

# 5. Spacing, sizing and layout tokens — proposed

- Spacing base: 4px. Scale: `0, 4, 8, 12, 16, 20, 24, 32, 40, 48, 64`.
- Card radius: 16px mobile, 12px dashboard. Input/button radius: 10–12px. Pills: 999px.
- Mobile horizontal padding: 16px; 20–24px on larger devices.
- Dashboard content max width: 1440px, default page padding 24px desktop and 16px mobile.
- Minimum interactive target: 44×44 logical pixels (prefer 48×48 for primary touch actions).
- Input height: 48–52px; primary button height: 48–52px; compact web controls not below accessible target expectations.
- Use 1px dividers; shadows subtle; never communicate state through elevation alone.
- Responsive suggestions: `<600px` phone; `600–1023px` tablet; `>=1024px` desktop. These are implementation breakpoints, not device categories to hardcode into business logic.
- Safe-area support for iPhone notch/home indicator and Android gesture navigation; keyboard-aware bottom sheets.

# 6. Localization, RTL, currency and time

## 6.1 Language and direction
- User chooses Arabic (`ar`), Turkish (`tr`) or English (`en`); preference persists to account/device as appropriate.
- Arabic screens use RTL layout for navigation, alignment, back gestures, horizontal carousels and breadcrumbs. Do not reverse map coordinates, QR codes, phone numbers or numeric amount semantics.
- Keep phone numbers, IBANs, payment references, URLs, email addresses and code strings in isolated LTR spans within Arabic UI; use Unicode bidi isolation, not manual reversal.
- Never concatenate translated strings for sentence building; use ICU message format and named parameters.
- Translate field features, booking states, buttons, validation, error messages, receipt instructions, support content and notifications.
- Avoid untranslated English admin jargon in Arabic user-facing copy; define consistent terminology in a glossary.

## 6.2 Market, currency and timezone
- Market selection is **independent** of language, account phone prefix or device locale.
- Iraq uses IQD integer dinars. Türkiye uses TRY integer kuruş; backend amounts remain integers in minor units.
- Format with locale-aware separators and currency labels; ensure Turkish `₺` and Iraqi dinar abbreviations remain unambiguous. Never convert IQD ↔ TRY without an explicitly approved FX feature.
- All scheduling derives from field's IANA timezone (`Asia/Baghdad`, `Europe/Istanbul`), while backend stores UTC instants and the timezone/offset needed for audit.
- Show explicit date, local time and timezone when viewing another market's field. DST repeated local hours must display distinguishable offsets; nonexistent local times are not selectable.
- Booking horizon: through the **end of the 14th calendar day** in the field's local timezone, not a rolling 336 hours.
- Calendar week start may be locale-adapted after product validation; never assume the server's locale controls booking dates.

## 6.3 Suggested bilingual terminology

| Concept | Arabic | Turkish | English |
|---|---|---|---|
| Field | ملعب | Halı saha | Football field |
| Book now | احجز الآن | Şimdi rezervasyon yap | Book now |
| Available | متاح | Müsait | Available |
| Confirmed | مؤكد | Onaylandı | Confirmed |
| Deposit | عربون | Kapora | Deposit |
| Full payment | دفع كامل | Tam ödeme | Full payment |
| Transfer receipt | وصل التحويل | Havale dekontu | Transfer receipt |
| Pending owner verification | بانتظار تأكيد صاحب الملعب | Saha sahibinin onayı bekleniyor | Pending owner confirmation |
| Subscription | اشتراك | Abonelik | Subscription |
| Refund | استرجاع المبلغ | Para iadesi | Refund |
| Cancel booking | إلغاء الحجز | Rezervasyonu iptal et | Cancel booking |

**Copy governance:** Native-speaker review before production. Arabic terminology may use neutral MSA for product UI while support/marketing can use Iraqi dialect if explicitly chosen.

# 7. Accessibility and inclusive design

**Implementation acceptance target:** WCAG 2.2 AA for web; apply equivalent platform accessibility expectations for Flutter.
- Minimum 4.5:1 text contrast for normal text, 3:1 for large text and meaningful graphical controls; verify actual combinations.
- Visible focus ring, logical keyboard tab order, keyboard-usable dialogs, no keyboard traps, Escape to close where appropriate.
- Screen reader names/roles/states for all buttons, tabs, chips, cards, field photos, calendars, availability cells and progress steps.
- Never identify success/error solely by color, icons or motion. Provide readable labels.
- Support 200% browser zoom and platform text scaling without truncating amounts or CTAs; test long Turkish and Arabic strings.
- Motion reduced when OS requests reduced motion; no autoplay flashing media. Respect 3 flashes/second safety rule.
- Errors linked to fields with descriptive text and suggested recovery; announce status updates through accessible live regions.
- Do not require drag-and-drop; offer button-based alternatives for media reordering and calendar controls.
- Sensitive actions require confirmation, but do not use confusing double negatives.

# 8. Core reusable component library

All components have: default/hover/focus/pressed/disabled/loading/error states as applicable, RTL support, responsive sizing, semantic accessibility and test IDs.

| Component | Purpose | Essential contract |
|---|---|---|
| `PrimaryButton` | Main next action | Loading blocks duplicate submission; server result determines success |
| `SecondaryButton` | Nonprimary action | Never visually overpower primary |
| `DangerButton` | Destructive/financially sensitive action | Confirmation + reason when policy requires |
| `TextField` | Text input | Label, hint, validation, autocomplete, accessibility |
| `PhoneField` | OTP-ready phone | Explicit country code; not market lock |
| `OTPInput` | Verification | 5min expiry, 5 attempts, 60sec resend, server-enforced |
| `MoneyAmount` | Monetary values | Integer minor units + market currency + locale |
| `StatusBadge` | State | Text+icon+semantic color, backend-sourced |
| `FieldCard` | Search/listing | Field image, own price, rating, location, availability |
| `RatingSummary` | Review score | Individual field reviews only; “No reviews yet” when none |
| `DatePicker` | Local booking date | Field timezone, 14th-day end boundary |
| `SlotGrid` | Availability | Atomic backend inventory, distinct DST offset |
| `BookingSummary` | Checkout | Price, 50%/100%, discount, owner destination |
| `TransferInstructions` | Manual transfer | Owner name, destination, copy action, no auto-paid claim |
| `ReceiptUploader` | Evidence upload | JPG/PNG/PDF <=10MB, scan before acceptance |
| `Countdown` | Hold/retry deadline | Server timestamp; not authoritative client timer |
| `InlineAlert` | Status/exception | Severity, text, next action |
| `ConfirmationDialog` | Critical changes | Details, consequences, reason if required |
| `BottomSheet` | Mobile choices | Safe area, keyboard, accessible close |
| `DataTable` | Admin lists | Sorting, filtering, pagination, keyboard and RTL |
| `CalendarGrid` | Owner bookings | 60min cells, conflict display, week/day navigation |
| `AuditTimeline` | History | Actor, timestamp, reason, before/after |
| `EvidenceViewer` | Private receipts | Authorized access, no public URL |
| `FieldSwitcher` | Multi-field owner | Each field's own subscription/status |
| `EmptyState` | No data | Explain state and safe CTA |
| `ErrorState` | Retryable failure | Preserve user input and safe retry |
| `Skeleton` | Loading | No fabricated prices/availability |
| `NotificationCenter` | Alerts | Read/unread, deep link, server state |

# 9. Customer Flutter app — information architecture

**PROPOSED primary tabs:** Discover, Bookings, Notifications, Profile. Keep browsing accessible before sign-in. Search and field details must not be blocked by account creation.

## 9.1 Discovery / home
- Market and city/area picker; if location permission denied, rely on user-selected city/area.
- Search fields by name/area; filters: area/neighborhood, price range, rating, date/time, available slots.
- Smart mixed listing order uses distance + rating + availability; weights determined separately; no paid Featured.
- Each card represents **one football field**, not a complex with child pitch selector.
- Card shows actual hourly price in market currency, rating/review count or no-review state, location and trustworthy availability hint. Do not imply availability without authoritative data.
- Optional map/list toggle is **DESIGN PROPOSAL**; location permission should be requested contextually, not on app launch.

## 9.2 Independent field detail
- Photo gallery, approved video if available, field name, map/location, amenities, fixed price/hour, ratings/reviews, opening hours and date/slot availability.
- Show owner contact details as permitted by product policy; after confirmation show full phone/address/map.
- One field detail page has one inventory calendar. Do not add a second selector for child pitches.
- Sticky “Choose time” CTA on mobile; clearly state minimum lead and booking duration limits.

## 9.3 Booking flow — proposed step structure
1. Choose field-local date, 1–3 contiguous available hourly slots, confirm total and local time.
2. Choose payment: **50% deposit** or **100% upfront**. Explain balance due at field if deposit.
3. If 100% upfront, optionally apply one eligible customer promo code; switching to deposit removes discount with explanation.
4. Verify phone OTP if not already verified; do not force login for earlier browsing.
5. Create authoritative hold (15min or 5min depending on lead) and display server-based expiry.
6. Show **that field owner's** bank/wallet destination and beneficiary; user transfers outside app.
7. Upload receipt (valid scanned JPG/PNG/PDF ≤10MB) before hold expiry.
8. Show “Pending owner confirmation”; retain protected slot while owner reviews.
9. On rejection, explain reason and 30min replacement deadline; on underpayment, show remaining amount and 30min correction window with max 2 additional attempts.
10. Once owner verifies actual funds, show “Confirmed” with field name, local date/time, contact, address, map and payment breakdown.

**Critical copy:** “Uploading a receipt does not confirm your booking. Confirmation happens after the field owner verifies the transfer.” Never show “Paid” solely because upload completed.

## 9.4 Booking details and lifecycle
- Status timeline with server event times: hold → receipt → owner review → confirmed/completed/cancelled/refund.
- Customer reschedule only if ≥3h before original start; one successful reschedule maximum. Proposed slot protected while owner decides within 30min; if higher price, customer has 15min to transfer/upload difference, owner must verify before change finalizes. Original booking remains intact on failure.
- Preserve original **absolute promo discount** only when new slot remains eligible under original promo scope; otherwise reject the proposed change.
- Cancellation ≥3h before start: 100% verified customer money refundable. <3h: ordinarily no refund; exceptional admin decision possible.
- Refund status shows owner proof, customer confirmation/dispute and admin review. **48h customer silence is never auto-confirmation**.
- Refund-only chat is available only for refund context, not general owner messaging.
- After completed booking, allow one immutable text + 1–5-star review; no images or editing.

## 9.5 Customer profile
- Language, selected market/city, verified phone, booking history, notification preferences, privacy/account deletion.
- Do not equate country calling code with market selection.
- Show account deletion consequences accurately and note legally retained financial/booking records.

# 10. Customer screen states and microcopy

| Screen | Loading | Empty | Error/exception |
|---|---|---|---|
| Discovery | Skeleton field cards | No fields in selected area; adjust filters | Retry without resetting city |
| Search | Search progress | No matching fields; clear filters | Offline/retry |
| Field detail | Gallery/calendar skeleton | No slots available | Field unpublished/suspended |
| Slot picker | Availability loading | No eligible slots | Slot taken while selecting; refresh |
| Checkout | Recalculate price | N/A | Price/slot changed; reconfirm |
| Transfer instructions | Loading destination | Missing owner destination; block checkout | Never show invented account |
| Receipt upload | Scanning indicator | No receipt selected | Invalid file, scan failure, hold expired |
| Pending review | Live status | N/A | Owner delayed; show escalation, not fake confirmation |
| Refund | Loading case | No refund case | Dispute/review pending |
| Reviews | Loading | “No reviews yet” | Retry safely |

**Proposed tone:** Direct, factual, short; avoid “instant confirmation” promises, pressure tactics and ambiguous “success” messages.

# 11. Owner Next.js dashboard — information architecture

**APPROVED operational requirements:** One owner account can manage multiple **independent fields**; each field has its own subscription, fixed hourly price, operating hours, bookings, receiving destination, media and restrictions. No staff accounts in MVP.

**PROPOSED sidebar:** Overview, Calendar, Bookings, Payment Reviews, Manual Booking, Refunds & Disputes, My Fields, Subscription, Promotions, Reimbursements, Reports, Notifications, Settings.

## 11.1 Owner overview
- Field switcher always shows selected independent field and its own subscription state.
- Today's confirmed/completed bookings, upcoming bookings, urgent receipt verifications, change requests, refunds.
- Separate “Verified Received” from “Expected / Awaiting Verification” money; do not treat proof upload as revenue.
- Subscription badge with trial/active/grace/expired and next eligible renewal action.
- Portfolio summary is optional and **must not** blend currencies or imply one account-wide subscription.

## 11.2 Owner calendar
- Day/week/month navigation; proposed default week view.
- Show each selected field's independent 60-minute slot grid, confirmed bookings, temporary holds, manual bookings and owner closures.
- Owner may set general hours (including 24h) and close unbooked slots; cannot alter booked slots.
- Manual booking must check same inventory atomically; owner may record cash/direct transfer/unpaid, no promo.
- Explicit local timezone and DST offset when relevant.

## 11.3 Owner payment verification
- Dedicated action queue with proof preview, immutable transfer destination snapshot, amount expected/claimed, upload time, countdown/escalation and action “Verify actual receipt” or “Reject with reason.”
- Do not conflate customer-to-owner receipt verification with subscription payment proof to Saha.
- Reject proof → protected 30min retry; underpayment → protected 30min correction, max 2 additional uploads.
- Escalation threshold earlier of 30min after upload or 60min before match; immediate if uploaded within 60min.
- Confirmed paid app booking cannot be unilaterally cancelled by owner.

## 11.4 Field and subscription management
- Each field has own photo gallery (max 10), optional approved video (max 1), price, hours, features and payment destination.
- Name/address/map edits require Super Admin approval; previous public values remain until accepted.
- Photos may publish after security scanning; videos require admin review.
- Subscription card displays **30,000 IQD or 1,250 TRY per field/month**, first free calendar month, independent term, 3-day grace and renewal only after expiry.
- Owner transfers subscription fee to **Saha**, uploads proof; only Super Admin verifies actual Saha receipt and activates renewal.
- If field A expires, field B stays bookable if separately entitled.

## 11.5 Owner refund, promotion and reimbursement UX
- Refund obligations and proof upload; customer confirmation/dispute; no automatic confirmation from silence.
- Owner can explicitly consent per independent field to venue-funded customer promos; prospective withdrawal preserves eligible already-uploaded bookings.
- Saha-funded reimbursement statement: potential/eligible/frozen/due/paid; matures 24h after match, 7-day per-field settlement, Super Admin payout only.
- Debt adjustments are immutable and offset only future Saha reimbursements; never customer money.

# 12. Super Admin Next.js dashboard — information architecture

**PROPOSED grouped navigation:** Command Center, Field Operations, Booking & Refund Cases, Subscription Finance, Customer Promotions, Saha Reimbursements, Trust & Safety, Owners & Customers, Market Settings, Audit & Security.

- **Command center:** Field applications, restricted edits/videos, subscription proofs, overdue refund cases, owner payment-review escalations, reimbursements, appeals and security events.
- **Field registry:** Each row is one independently subscribed football field; field-specific publication, trial, restriction, owner, price, calendar and audit.
- **Onboarding queue:** Approve/reject independent field applications; trial begins only on first publication.
- **Media review:** Approve/reject videos after scan; photos do not need admin preapproval after scan.
- **Subscription review:** Verify owner→Saha actual money, apply only to named field, reject with reason, adjust days/price with reason/audit.
- **Promo builder:** Percent/fixed discount, cap/minimum, mandatory expiry, market/city/field scope, full-upfront-only, one confirmed use/customer/code, funder, owner consent.
- **Reimbursement:** 24h post-match eligibility, 7-day per-field anchor, disputed portion freeze, Super Admin payout and immutable proof.
- **Refund disputes:** Verify actual customer payment, obligations and proofs; no silent closure or unauthorized owner cancellation.
- **Fraud and appeals:** Evidence, proportionate field/account scope, 14-calendar-day appeal window and 7-day decision deadline.
- **Ownership transfer:** Both owners consent, incoming verified, admin reviews liability allocation; atomic transfer of exactly one field without restarting trial.
- **Security:** Mandatory email/password+TOTP, 10 single-use recovery codes, 15min inactivity and 12h absolute session.
- **Audit:** Filter actor, field, market, time, reason, before/after and evidence; do not permit history edits.

# 13. Responsive dashboard patterns

| Context | Desktop | Narrow viewport |
|---|---|---|
| Navigation | Persistent sidebar | Drawer with focus trap |
| Tables | Full columns + filters | Compact cards or horizontal accessible scroll |
| Booking calendar | Week/day with time rail | Day view with clear date navigation |
| Receipt review | Split evidence and decision pane | Stacked evidence then actions |
| Financial metrics | 3–4-column cards | Single/two-column cards |
| Critical modal | Centered dialog | Full-height sheet if needed |
| Field switcher | Sidebar/header | Persistent top selector |
| Charts | Chart + data table | Chart optional, data table accessible |

**Proposed:** Mobile dashboard views are for operational access; complex bulk administration may be optimized for desktop but core urgent actions (verify, reject, refund, subscription review) must remain accessible on small screens.

# 14. Interaction patterns and feedback

- **Loading:** Disable duplicate submit, retain existing content when refreshing, show progress with meaningful label.
- **Optimistic updates:** Only for reversible cosmetic UI such as marking notification read. Never optimistically confirm funds, bookings, subscription renewal, refunds, sanctions or payouts.
- **Network failure:** Preserve drafts and uploaded file metadata; show retry; always fetch authoritative status before re-submitting a sensitive action.
- **Idempotency:** Use backend idempotency keys for booking holds, proof submissions, subscription approval, refunds and payout mutations.
- **Undo:** Available only for safe local changes; destructive audited business actions use corrective transactions, not history deletion.
- **Countdowns:** Server-provided expiry timestamps are authority; local timer is display only, refresh after resume/reconnect and when time reaches zero.
- **Notifications:** Link to exact booking/field/case; never silently alter payment state because push was delivered.
- **Confirmations:** Display field identity, market/currency, financial consequence and reason requirement before critical admin/owner actions.
- **Sensitive data:** Mask payment references/phone numbers in lists; reveal only in authorized detail views; copy actions have descriptive labels.
- **File upload:** Client previews and validates UX constraints, server scans and validates authoritatively; a scan-pending receipt does not count as accepted proof until backend confirms registration.
- **Forms:** Inline validation on blur/submit, preserve values after failure, never lose receipt attachments because of an unrelated error.

# 15. Booking and money UI invariants

| Invariant | UX requirement |
|---|---|
| One independent field per listing | No “choose sub-pitch” step or shared subscription badge |
| Direct customer→owner transfer | Clearly label beneficiary and payment destination |
| Direct owner→Saha subscription transfer | Separate beneficiary and separate proof workflow |
| Saha→owner promo reimbursement | Separate ledger and proof workflow |
| Receipt uploaded ≠ verified | Show “Pending verification,” never “Paid” |
| Initial hold 15 minutes (D38) | Visible server-based deadline |
| Rejected receipt retry 30min | Show deadline, reason, replacement CTA |
| Underpayment 30min, max 2 additional | Show exact difference, remaining attempts |
| 50% deposit rounded up | Show deposit and remaining balance with integer math |
| 100% upfront promo only | Explain discount removed when switching to deposit |
| 3h cancellation boundary | Show refund eligibility before confirmation |
| One successful reschedule | Show policy and owner approval pending |
| Refund ≤ verified customer payment | Show exact verified amount and obligations |
| 48h customer silence | Never show auto-confirmed refund |
| Field subscription expired | Block new bookings for only that field |
| Different currencies | Never total IQD and TRY as a single currency figure |

# 16. Notifications and review presentation

**Customer:** booking confirmation, proof rejection, retry deadline, reschedule decisions, refund progress, reminders and review invitation; notification preferences subject to transactional delivery requirements.

**Owner:** dashboard + Web Push for booking actions, payment proofs, change requests, refund obligations, subscription reminders, campaign consent, reimbursement and transfer events.

**Super Admin:** dashboard + Web Push; critical events may also use email.

**Review card:** field identity, 1–5 stars, text, completion-based verification and date; immutable after submission. No image upload. “No reviews yet” when no eligible reviews. Rating average uses all individual reviews of **that field** equally.

# 17. Privacy, security and anti-deception UI

- Do not embed public URLs to private receipts, identity documents or refund proofs. Use authenticated short-lived access.
- Never display raw service-role keys, internal security secrets or customer OTPs in dashboards.
- Distinguish account deletion from financial record retention and legal hold. Use country-specific approved privacy wording.
- Admin evidence viewers show immutable original and separately timestamped supplemental documents.
- Avoid dark patterns: no prechecked owner consent for venue-funded discounts, no misleading “limited slots” claim, no fake progress.
- Financial action buttons must say what they actually do (“Approve verified subscription receipt,” not merely “Accept”).
- Account-level owner view must not allow cross-field subscription activation.
- When owner changes phone, show old/new verification and session-revocation consequences.
- Accessibility/privacy compliance and Iraq/Türkiye legal text require qualified review before launch.

# 18. Component API and implementation examples — PROPOSED TECH

## 18.1 Token schema
```json
{
  "colors": {
    "brand": {"primary": "#147D52", "onPrimary": "#FFFFFF"},
    "surface": {"page": "#F7F9F7", "card": "#FFFFFF"},
    "text": {"primary": "#17221C", "secondary": "#536158"},
    "status": {"success": "#176D46", "warning": "#8B5700", "error": "#B42318"}
  },
  "spacing": {"xs": 4, "sm": 8, "md": 16, "lg": 24, "xl": 32},
  "radius": {"input": 12, "card": 16},
  "touchTargetMin": 44
}
```

## 18.2 Proposed Flutter structure
```text
apps/customer_flutter/lib/
  app/
    app.dart
    router.dart
    theme/
      tokens.dart
      saha_theme.dart
      theme_extensions.dart
    localization/
      l10n/
  core/
    widgets/
      saha_button.dart
      status_badge.dart
      money_amount.dart
      loading_state.dart
      empty_state.dart
    formatters/
      money_formatter.dart
      field_local_time.dart
    accessibility/
  features/
    discover/
    fields/
    availability/
    booking/
    payments/
    refunds/
    reviews/
    notifications/
    profile/
```

## 18.3 Proposed Next.js shared structure
```text
packages/
  design-tokens/
    tokens.json
    tokens.dark.json
  ui-web/
    src/
      button/
      input/
      badge/
      card/
      dialog/
      data-table/
      evidence-viewer/
      field-switcher/
      calendar/
      money/
      audit-timeline/
  i18n/
    ar.json
    tr.json
    en.json
apps/
  owner-web/
  admin-web/
```

**Do not** force identical navigation between Flutter and web. Share semantic tokens, terminology and state mapping while using native-feeling interactions for each platform.

# 19. Design deliverables and handoff

**Required design artifacts before implementation:**
1. Founder-approved color and typography direction, light-mode tokens, icon style and logo decision (logo may be separately designed).
2. Mobile Flutter wireframes for discovery, search/filter, field detail, slot selection, checkout, OTP, transfer, receipt upload, pending/rejected/confirmed, booking details, reschedule, refund and review.
3. Owner dashboard wireframes for overview, field switcher, calendar, proof review, manual booking, subscription, refunds, promotions and reimbursement.
4. Super Admin dashboard wireframes for command center, field approvals, subscription proofs, refund disputes, promo campaigns, payouts, fraud/appeals, transfer and audit.
5. Component state inventory (default/loading/empty/error/success/disabled), dark-mode plan and responsive variants.
6. Arabic RTL, Turkish and English translation catalog and screenshots for critical flows.
7. Accessibility checklist and tested contrast report.
8. Handoff mapping from Figma/component names to Flutter/React implementations, if Figma is used.
9. Explicit change log separating founder-approved policies from design proposals.

**PROPOSED:** Implement a Storybook-like web component catalog and Flutter widget gallery; use golden screenshot tests for key screens across themes/locales.

# 20. Acceptance criteria — UX-T01 through UX-T64

| ID | Priority | Acceptance test |
|---|---|---|
| UX-T01 | P0 | Customer can browse field list, prices and availability without sign-in. |
| UX-T02 | P0 | OTP appears only when completing booking, not on app open. |
| UX-T03 | P0 | Each card represents one independently listed football field, with no child-pitch selection. |
| UX-T04 | P0 | One owner's multiple fields show independent prices, calendars, subscriptions and statuses. |
| UX-T05 | P0 | Expired field A is unbookable while entitled field B remains bookable. |
| UX-T06 | P0 | Arabic RTL navigation, calendar and dialogs are visually and semantically correct. |
| UX-T07 | P0 | Phone, IBAN, wallet reference and URLs remain readable LTR in Arabic UI. |
| UX-T08 | P0 | Turkish special characters render without clipping. |
| UX-T09 | P0 | Changing UI language does not silently change market/currency. |
| UX-T10 | P0 | Iraq amounts are formatted from integer IQD; Türkiye from integer kuruş. |
| UX-T11 | P0 | No IQD/TRY combined total is shown without explicit conversion. |
| UX-T12 | P0 | Field-local dates/times, timezone and DST offsets are correct. |
| UX-T13 | P0 | Nonexistent DST local hour cannot be selected; repeated hour distinguishable. |
| UX-T14 | P0 | Slot picker enforces 1–3 contiguous aligned hours and 30min lead. |
| UX-T15 | P0 | Booking horizon includes end of 14th local calendar day, not 336h rolling. |
| UX-T16 | P0 | A slot taken concurrently shows conflict and safe refresh. |
| UX-T17 | P0 | Checkout shows total, deposit/full choice, beneficiary and due balance. |
| UX-T18 | P0 | Deposit uses 50% rounded up and remaining amount accurately. |
| UX-T19 | P0 | Promo input is unavailable/cleared on deposit and manual bookings. |
| UX-T20 | P0 | One eligible code is applied only to full-upfront app checkout. |
| UX-T21 | P0 | Initial hold shows the authoritative 15min deadline (D38). |
| UX-T22 | P0 | Receipt upload does not visually imply verified payment. |
| UX-T23 | P0 | Upload rejects wrong MIME/oversize/unscanned proof. |
| UX-T24 | P0 | Rejected receipt shows reason and 30min retry deadline. |
| UX-T25 | P0 | Underpayment shows exact difference and max 2 additional attempts. |
| UX-T26 | P0 | Confirmed booking shows field phone/address/map and payment details. |
| UX-T27 | P0 | Reschedule respects 3h cutoff and one successful change limit. |
| UX-T28 | P0 | Failed price-difference verification leaves original booking intact. |
| UX-T29 | P0 | Cancellation UI shows refund of verified money only at >=3h. |
| UX-T30 | P0 | Refund proof is not auto-confirmed after 48h customer silence. |
| UX-T31 | P0 | Refund-only chat is not available as general messaging. |
| UX-T32 | P0 | Only completed booking can submit one immutable 1–5-star text review. |
| UX-T33 | P0 | No review photo upload or edit controls exist. |
| UX-T34 | P0 | No-review field displays “No reviews yet” instead of 0.0. |
| UX-T35 | P0 | Owner sees verified vs expected money separately. |
| UX-T36 | P0 | Owner cannot verify own subscription receipt. |
| UX-T37 | P0 | Owner cannot unilaterally cancel confirmed paid app booking. |
| UX-T38 | P0 | Owner calendar cannot close booked slot. |
| UX-T39 | P0 | Manual booking shares inventory and cannot use promo. |
| UX-T40 | P0 | Field photos publish after scanning; video requires admin approval. |
| UX-T41 | P0 | Restricted name/address/map edits remain pending admin review. |
| UX-T42 | P0 | Admin subscription approval applies to exactly one field. |
| UX-T43 | P0 | Subscription price shown 30,000 IQD or 1,250 TRY per field. |
| UX-T44 | P0 | Each field shows independent first-month trial, expiry and 3-day grace. |
| UX-T45 | P0 | Owner renewal is unavailable before expiry. |
| UX-T46 | P0 | Venue-funded promo consent is per individual field, never prechecked. |
| UX-T47 | P0 | Saha-funded reimbursement has distinct eligible/frozen/paid states. |
| UX-T48 | P0 | Admin payout action requires evidence and correct field attribution. |
| UX-T49 | P0 | Fraud appeal screen shows 14-day filing and 7-day decision deadlines. |
| UX-T50 | P0 | Ownership transfer preview names exactly one field and preserves history. |
| UX-T51 | P0 | Privileged admin UI requires password+TOTP and correct session expiry. |
| UX-T52 | P0 | No public receipt/identity-document URL is exposed. |
| UX-T53 | P0 | Screen reader can identify buttons, statuses and slot states. |
| UX-T54 | P0 | Web forms/dialogs are keyboard operable with visible focus. |
| UX-T55 | P0 | Text/control contrast is measured and meets WCAG 2.2 AA. |
| UX-T56 | P0 | Large text scaling/200% zoom does not hide critical actions. |
| UX-T57 | P1 | Reduced motion preference disables nonessential animation. |
| UX-T58 | P1 | Offline/retry state preserves input and avoids duplicate financial actions. |
| UX-T59 | P1 | Every major screen has useful loading, empty and error states. |
| UX-T60 | P1 | Narrow owner/admin screens preserve urgent operational workflows. |
| UX-T61 | P1 | Notifications deep-link to correct authorized field/booking/case. |
| UX-T62 | P1 | Dark mode, if implemented, maintains contrast and semantic parity. |
| UX-T63 | P1 | Visual regression screenshots cover AR/TR/EN and phone/tablet/desktop. |
| UX-T64 | P1 | No paid Featured/Premium ranking controls or labels appear in MVP. |

# 21. Founder visual review checklist

- [x] Founder approved Calm Green light and Sporty Dark + Volt Lime dark palettes (2026-11-20).
- [ ] Choose logo/icon direction and approved fonts.
- [ ] Confirm whether dark mode is required at launch or deferred.
- [ ] Review proposed mobile bottom tabs and owner/admin sidebar organization.
- [ ] Review field card, field detail and booking flow wireframes.
- [ ] Review payment destination, receipt upload and pending verification copy.
- [ ] Review independent-field owner switcher and subscription card.
- [ ] Review Super Admin queues, evidence viewer and high-risk confirmation dialogs.
- [ ] Confirm Arabic/Turkish/English terminology and RTL details.
- [ ] Confirm accessibility/contrast and responsive acceptance targets.
- [ ] Approve this document explicitly or request changes before treating proposed visual tokens as final.

---

**End of file.** Founder-approved business rules remain authoritative. This **design-system document** remains **pending explicit founder approval**.
