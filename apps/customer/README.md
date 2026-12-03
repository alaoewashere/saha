# SAHA customer app

Flutter customer experience for anonymous field discovery, search, favorites,
field details, availability and bookings. Customer phone OTP is temporarily
hidden in this Development build; its audited runtime setting allows booking
calls without phone verification, while other environments keep verification
required. Booking holds and private receipt upload are implemented. Receipt
submission now requires the automatic malware scanner. The Development database
enforces clean scan evidence; configure the owner-web scanner endpoint and
ClamAV before customer receipt submission can succeed.

The app accepts the dedicated SAHA publishing-development project for local
development. The safe launcher loads the ignored apps/customer/.env.development.local,
validates the exact project reference, and passes only the modern publishable
key to Flutter. Release builds do not accept that development project unless
explicitly compiled with the development flag.

## Run from the repository root

```sh
node scripts/customer/run.mjs prepare
node scripts/customer/run.mjs test-live
flutter devices
node scripts/customer/run.mjs run -d <device-id>
```

Local validation:

```sh
cd apps/customer
flutter pub get
flutter analyze
flutter test
```

The app follows the device locale and theme by default. Language and appearance
can also be changed from Settings. Arabic, Turkish and English are supported;
Arabic uses RTL layout.

## Google and Apple sign-in

The Auth screen uses Supabase OAuth with the mobile callback
`saha://login-callback/`. Add that exact URL to the Supabase Auth redirect
allow-list, then enable Google and Apple under Authentication → Sign In / Up →
Sign In Providers. For Google, create OAuth credentials and add the Supabase
callback URL below as an authorized redirect URI. For Apple, configure a
Services ID and signing key with the same callback URL, then add the generated
client secret in Supabase. Do not put provider secrets in Flutter.

`https://bifarfiannbergjsgkzz.supabase.co/auth/v1/callback`

Create-account mode asks for the customer's name before opening either
provider. The callback handler survives app navigation, registers the customer
session, and saves that name to Auth metadata and `profiles.display_name`.
Provider credentials and dashboard configuration are required before these
buttons can complete sign-in. Social sign-in does not replace phone OTP;
verified phone remains required to finalize a booking. See the official
[Google setup guide](https://supabase.com/docs/guides/auth/social-sign-in/auth-google),
[Apple setup guide](https://supabase.com/docs/guides/auth/social-sign-in/auth-apple),
and [mobile deep-link guide](https://supabase.com/docs/guides/auth/native-mobile-deep-linking).

Never place a privileged Supabase key in Flutter, a Dart define file, or source
