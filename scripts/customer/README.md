# Customer app: Development

The Flutter app opens on anonymous discovery, with Explore, device-local Favorites, My bookings and Settings. Details load public metadata and hourly availability; a selected slot can create a timed booking hold when backend eligibility allows. Customer phone OTP sign-in is temporarily hidden, and the Development database's audited runtime setting permits booking calls without customer phone verification. The production default remains OTP-required. Customers can upload a private booking receipt; the app sends it to owner-web for automatic malware scanning before submission. That path fails closed until the enforcement migration and matching server configuration are deployed.

The launcher reads ignored apps/customer/.env.development.local, validates the exact URL/reference, and writes **only URL + publishable key plus a development-only project flag** to ignored apps/customer/.env.development.json. No secret key is passed to Flutter. Create the local input file with these values:

    SAHA_ENVIRONMENT=development
    SAHA_DEV_SUPABASE_PROJECT_REF=aqoqjretewnlmigaeqnf
    SUPABASE_URL=https://aqoqjretewnlmigaeqnf.supabase.co
    SUPABASE_PUBLISHABLE_KEY=sb_publishable_replace-me
    SAHA_MEDIA_SCAN_API_URL=http://localhost:3000/api/media/scan-booking-receipt

```sh
# From the SAHA repository root:
node scripts/customer/run.mjs prepare
node scripts/customer/run.mjs run -d <device-id>
node scripts/customer/run.mjs test-live
JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home node scripts/customer/run.mjs build-android
node scripts/customer/run.mjs build-ios

# Local unit/widget tests (live test skips without explicit public configuration):
cd apps/customer
flutter analyze
flutter test
```

Use `flutter devices` to find a simulator or phone; no device deployment is automatic. The app refuses unexpected Supabase URLs. Production is never a test target. Default `flutter run` without public configuration still opens the UI with an honest configuration state.

`seed-development.mjs` creates two idempotent, explicitly labelled `[DEV TEST] Customer discovery` fields and cities in Development, with synthetic prices and hours. It requires the exact CLI link and does not overwrite unknown records. These are not real businesses, real reviews or payment destinations. They are retained so a developer can open details/availability in either market. No customer or administrative Auth identity is created by this fixture.

Public descriptions, facilities and photos come from `venue_public_details`, protected by RLS. Photos require a trusted media-verification record; no owner/client media publication endpoint exists in this slice. Without a verified photo, the card states that no photo was provided. Ratings are not fabricated. Live review aggregation and trusted media onboarding remain future work. The approved mockup image is missing from the workspace, so visual fidelity against that exact image is unverified.

Before the customer app submits a booking receipt, it uploads the image privately and calls the owner-web scanner endpoint. The local launcher passes `SAHA_MEDIA_SCAN_API_URL` into Flutter; use `http://10.0.2.2:3000/api/media/scan-booking-receipt` for the Android emulator. Keep the owner-web server on the same Development Supabase project and install ClamAV locally. The scanner-enforcement migration remains pending approval, so hosted receipt submissions must not be switched to this flow until that migration and matching app configuration are deployed together.

Migration `202611200003_customer_discovery_and_expiry.sql` adds public metadata, private subscription-term foundation, the fail-closed readiness RPC, stricter availability filtering, and a built-in pg_cron expiry job where available. The new subscription rows cannot be modified by API roles. No trial entitlement is invented for existing fields. A complete subscription/payment-destination workflow remains required; the existing hold RPC still rejects unconfigured customer checkout.
