# SAHA Customer Mobile App — Implementation Plan

## Audit snapshot — 2026-11-22

### Project instructions and specifications found

The repository contains the required engineering entry point and all 15 ordered specifications:

`00_MASTER_PROJECT_CONTEXT.md`, `01_PRODUCT_REQUIREMENTS.md`, `02_CUSTOMER_APP_SPECIFICATION.md`, `03_VENUE_OWNER_DASHBOARD-2.md`, `04_SUPER_ADMIN_DASHBOARD.md`, `05_BOOKING_AND_PAYMENT_ENGINE.md`, `06_SUBSCRIPTIONS_AND_DISCOUNTS_v2.0.md`, `07_DATABASE_AND_BACKEND_v2.1.md`, `08_ROLES_PERMISSIONS_SECURITY.md`, `09_UI_UX_DESIGN_SYSTEM.md`, `10_NOTIFICATIONS_AND_REVIEWS.md`, `11_TECHNICAL_ARCHITECTURE.md`, `12_TESTING_AND_ACCEPTANCE_CRITERIA.md`, `13_DEVELOPMENT_ROADMAP.md`, and `14_PENDING_DECISIONS.md`.

`AGENTS.md`, `Project Initialization & Development Instructions/AGENTS.md`, `docs/IMPLEMENTATION_STATUS.md`, and `docs/REQUIREMENTS_TRACEABILITY.md` were also found and reviewed. The versioned subscription and backend specifications and resolved D01–D31 register are authoritative. Later approved updates D33–D36 are present in the decision register.

### Customer app inventory

Flutter is already present at `apps/customer`. Existing code includes a `MaterialApp`, token-backed light/dark themes, English/Turkish/Arabic ARBs and generated localization, market/city preference persistence, a customer tab shell, anonymous venue discovery, venue details, booking-slot browsing, favorites, and a guarded OTP/profile panel. Supabase access is isolated in `DiscoveryRepository`; public catalog reads use `cities`, `venues`, `venue_public_details`, and `browse_venue_slots`. Private booking reads require an authenticated session and call `touch_current_session` before selecting customer-scoped bookings.

The foundation is partial: there is no `go_router` or Riverpod in the current dependency set; the app uses imperative `Navigator` for details and local widget state. First-launch language/market selection is not yet a distinct completed flow. Phone OTP and booking checkout are intentionally unavailable; no customer booking creation, receipt upload, or payment confirmation path is enabled in Flutter.

### Reference and backend findings

- Screenshots supplied in the task are available as the visual reference.
- `/docs/reference/app-screens.html`, `/docs/reference/dashboard-reference.html`, and `/docs/tokens/saha_theme.dart` are absent. Existing shared tokens are in `packages/theme/tokens.json`; Flutter theme code is in `apps/customer/lib/theme/`.
- Local migrations include customer discovery and booking-related schema/functions. The hosted schema, policies, deployed functions, and storage buckets were not independently verified because the configured Supabase MCP failed OAuth token refresh. No hosted query or mutation succeeded.
- The app's current URL guard and optional live discovery test still target the retired `xnwjoevmzlnayxfyxwtr` Development project. The approved project reference is `bifarfiannbergjsgkzz`; a publishable key was not available through the failed connector and must be supplied through build-time configuration.

## Requirements and conflict map

| Area | Controlling requirement | Current status / next work |
|---|---|---|
| Guest discovery | Anonymous users may browse enabled markets/cities and published venues; market is independent of language and phone prefix. | Partially implemented; live deployment needs approved public configuration and hosted verification. |
| Booking integrity | Server is authoritative for 60-minute inventory, 1–3 consecutive hours, hold deadlines, receipts, payment verification, changes and refunds. | No client booking mutation is enabled; do not add until existing RPC contracts are verified. |
| Money and evidence | Customer pays venue owner directly; 50% deposit or 100% upfront; uploaded receipt is not verified payment. | No payment flow enabled; owner receiving destinations remain backend-provided. |
| Security and sign-in | Publishable client key only; customer phone verification remains required to complete bookings. Founder follow-up (2026-11-22) adds email/password sign-in as an additional login path. | Email/password sign-in UI and Supabase `signInWithPassword` implemented; no registration or schema/RLS change. Email provider settings, real account sign-in, and linking an email identity to a phone-verified customer remain unverified. Never use service-role credentials in Flutter. |
| Theme and locale | Shared SAHA tokens, light/dark, English/Turkish/Arabic and RTL; locale is independent of market. | Existing token-backed theme and ARBs; first-launch preference flow and M1 shell need completion. |
| Navigation | The detailed request and founder clarification specify five tabs: Home, Explore, My Bookings, Notifications, Profile. | Implemented in the foundation shell. |
| References | Requested HTML references and Dart theme path. | Files are missing; proceed from supplied screenshots and existing shared token sources. |

## Architecture and data flow

- Flutter UI presents data and invokes only approved public reads or authenticated backend operations.
- Supabase Auth is the customer identity provider; browsing remains anonymous and phone OTP is required only at booking completion, subject to verified provider configuration.
- RLS and existing database functions own authorization, inventory locking, price calculation, state transitions, deadlines, and audit history.
- Private payment evidence uses authorized Storage paths and short-lived signed access; never expose private objects through public URLs.
- Market/currency/timezone come from the selected field/market record, not device locale or phone number.

## Milestones

1. **Foundation:** finish app initialization, routing/state foundations, token themes, locale/RTL, first-launch language/market selection, tab shell, public Supabase configuration and smoke tests. Stop for founder review with light, dark, Arabic RTL and small-phone screenshots.
2. **Discovery:** real enabled markets/cities, search/filter, list/map where configured, field details and photo galleries.
3. **Booking foundation:** server-verified availability, OTP, atomic hold and booking summary; stop for review before payment evidence workflows.
4. **Payment:** server-provided receiving instructions, secure receipt upload, live customer status.
5. **Booking management:** own bookings, eligible change/cancel, refund cases and limited dispute chat.
6. **Customer experience:** eligible reviews, notifications, profile/settings, support and release hardening.

## Validation strategy

Run Flutter analyze, unit/widget tests, formatting, and platform builds for each milestone. Use only synthetic or controlled test identities for integration tests. Do not perform real payments or mutate hosted production data. Verify light/dark themes, Arabic RTL, minimum tap targets, loading/error/empty states, and the supported phone-size layouts. Do not mark a backend workflow complete until its deployed RPC/RLS/Storage behavior is verified.

## Milestone 1 checkpoint — implemented, awaiting founder review

Founder follow-up adds customer email/password sign-in. The Profile form now offers Supabase password sign-in alongside phone verification, with generic failure feedback and English/Turkish/Arabic copy. This adds no self-registration. Verified phone remains required to complete a booking; whether an email identity is already linked to the same phone-verified customer must be confirmed against the deployed Auth configuration.

Foundation work is complete locally: GoRouter/Riverpod setup, a first-run language/market/city selector using enabled records, the five-tab shell, and build-time validation that permits only the approved Supabase project URL and modern publishable key. The city query now selects the localized columns present in the checked-in schema. No customer auth flow, booking mutation, payment logic, server function, schema, or permission was changed.

Validation: `flutter analyze` passes, `dart format lib test` made no changes, and the Flutter test suite passes (`+9 ~1`; the optional live backend test is skipped without an approved URL/key). Light English and dark Arabic RTL screenshots were captured on iPhone 17 Pro; light English was also captured on iPhone 17e, with the five-tab navigation fitting the narrow screen. Direct `flutter run` on the iPhone 17 Pro and iPhone 17e simulators succeeded. `flutter build ios --simulator` separately failed in local Flutter/Xcode framework packaging. Android build could not run because this machine has no Java runtime.

Backend verification is incomplete: the configured Supabase MCP could not refresh its OAuth token, and the publishable key is unavailable. No hosted read/write was completed; local screens show honest empty/configuration states and no application data is mocked. Review screenshots and this foundation before beginning Milestone 2 (Discovery).
