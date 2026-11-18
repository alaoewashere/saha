# SAHA

Production-oriented football field booking platform for Iraq and Türkiye. **Current state: Phase 0 project foundation only.** The customer app is Flutter for iOS/Android; the venue owner and Super Admin dashboards are separate Next.js/TypeScript apps; Supabase PostgreSQL/Auth/Storage is the approved backend. No booking or financial workflow is available yet.

## Repository map

| Path                                                 | Purpose                                                                  |
| ---------------------------------------------------- | ------------------------------------------------------------------------ |
| `apps/customer/`                                     | Flutter customer app with Android/iOS hosts, ARB translations and themes |
| `apps/owner-web/`                                    | Next.js owner dashboard foundation                                       |
| `apps/admin-web/`                                    | Next.js Super Admin dashboard foundation                                 |
| `packages/localization/`                             | Shared web locale strings and locale resolution                          |
| `supabase/`                                          | Local CLI config and reserved migration/function/test directories        |
| `tests/`                                             | Reserved cross-app tests                                                 |
| `docs/`                                              | Audit, plan, traceability, blockers, ADRs and status                     |
| `Project Initialization & Development Instructions/` | Founder specifications and decision history                              |

Read root `AGENTS.md` and the linked full instructions before implementing a feature. The actual owner document is `03_VENUE_OWNER_DASHBOARD-2.md`. The approved 06 v2.0 and 07 v2.1 revisions control their domains; D01–D31 are resolved. See `docs/DOCUMENTATION_AUDIT.md` for filename and precedence details.

## Prerequisites

- Node.js 24 or newer and pnpm 11.25.0 for web tooling.
- Flutter 3.44.4 / Dart 3.12.2 for the customer app. Android builds need JDK 21 and Android SDK; on this Mac use `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` for the build command. iOS device builds need macOS/Xcode and signing for installation; simulator builds additionally require a simulator runtime installed in Xcode.
- Supabase CLI for local configuration. Docker is needed if you choose to run the local Supabase stack. No local database is required for the Phase 0 app screens.

## Local setup

```sh
pnpm install --frozen-lockfile
pnpm --filter @saha/owner-web dev
pnpm --filter @saha/admin-web dev
```

Owner opens at `http://localhost:3000`; admin opens at `http://localhost:3001`. Open each on separate terminals. Root redirects to a supported device language (`ar`, `tr`, `en`), falling back to English. These are foundation screens, not authenticated dashboards.

For Flutter:

```sh
cd apps/customer
flutter pub get
flutter gen-l10n
flutter run
```

Both web and Flutter follow the system theme by default and allow manual light/dark override. Flutter saves a manual language choice; web saves the URL language in a cookie. Arabic uses RTL. Market/city selection is planned for Phase 2 and is independent of language.

The `.env.example` files contain local placeholders only. If a later phase needs local Supabase, copy an app example to `.env.local` and insert the **local** publishable key from a local CLI instance. Do not insert production URLs, database passwords, service-role/secret keys, SMS credentials, or bank details into files or client bundles. Flutter `--dart-define` values must likewise be non-secret. No app currently reads these variables.

`supabase init` was run locally. `supabase/config.toml` and an empty `supabase/seed.sql` exist. No database migration, production link, `db push`, or live connection has been executed. Do not run `supabase link` as part of setup. A local `supabase start` is optional once Docker is installed; it is unnecessary for current screens.

## Validation

```sh
pnpm lint
pnpm typecheck
pnpm test
pnpm build
pnpm exec prettier --check .
cd apps/customer
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --debug
```

For the Android build on a machine whose default Java is newer, prefix the last command with `env JAVA_HOME=/path/to/jdk21`. This checkout uses an iOS 15 minimum deployment target. The iOS source can be compiled without signing using `flutter build ios --no-codesign`; an installable release still needs proper Apple credentials and review.

Flutter's generated `com.example` application identifiers and stock icons are scaffold placeholders. Product-approved identifiers, branding, signing and store metadata are required before distribution.

The GitHub Actions workflow runs corresponding checks on pull requests and `main`. It does not deploy or connect to Supabase production. Platform build availability depends on SDK/JDK/Xcode setup; report actual local/CI outcomes rather than assuming success.

## Next phases and safety

`docs/IMPLEMENTATION_PLAN.md` defines dependency-aware phases. `docs/REQUIREMENTS_TRACEABILITY.md` maps approved requirements to tests. `docs/DECISION_BLOCKERS.md` tracks one financial policy blocker for a later phase and O01–O15 launch dependencies. `docs/PHASE_0_FILE_MANIFEST.md` lists every created source file and the two modified inherited files. Phase 1 requires explicit founder approval. Never infer payment status from a screenshot or client state; later backend implementation must use transactions, RLS, audit, idempotency and integer minor-unit money.
