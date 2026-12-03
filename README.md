# SAHA

Production-oriented football field booking platform for Iraq and Türkiye. **Current state: Phase 1 identity/security foundations implemented locally; remote database migration is not applied.** The customer app is Flutter for iOS/Android; the venue owner and Super Admin dashboards are separate Next.js/TypeScript apps; Supabase PostgreSQL/Auth/Storage is the approved backend. No booking or financial workflow is available yet.

## Repository map

| Path                                                 | Purpose                                                                   |
| ---------------------------------------------------- | ------------------------------------------------------------------------- |
| `apps/customer/`                                     | Flutter customer app with Android/iOS hosts, ARB translations and themes  |
| `apps/owner-web/`                                    | Next.js owner dashboard foundation                                        |
| `apps/admin-web/`                                    | Next.js Super Admin dashboard foundation                                  |
| `packages/localization/`                             | Shared web locale strings and locale resolution                           |
| `supabase/`                                          | Local CLI config, portable PostgreSQL migration and static security tests |
| `tests/`                                             | Reserved cross-app tests                                                  |
| `docs/`                                              | Audit, plan, traceability, blockers, ADRs and status                      |
| `Project Initialization & Development Instructions/` | Founder specifications and decision history                               |

Read root `AGENTS.md` and the linked full instructions before implementing a feature. The actual owner document is `03_VENUE_OWNER_DASHBOARD-2.md`. The approved 06 v2.0 and 07 v2.1 revisions control their domains; D01–D31 are resolved. See `docs/DOCUMENTATION_AUDIT.md` for filename and precedence details.

## Prerequisites

- Node.js 24 or newer and pnpm 11.25.0 for web tooling.
- Flutter 3.44.4 / Dart 3.12.2 for the customer app. Android builds need JDK 21 and Android SDK; on this Mac use `JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home` for the build command. iOS device builds need macOS/Xcode and signing for installation; simulator builds additionally require a simulator runtime installed in Xcode.
- Supabase CLI for local configuration. Docker is needed only if you choose to run the optional local Supabase stack; Phase 1 validation does not run that stack.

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
flutter run --dart-define=SUPABASE_URL=https://your-development-project.supabase.co --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_replace-me
```

Both web and Flutter follow the system theme by default and allow manual light/dark override. Flutter saves a manual language choice; web saves the URL language in a cookie. Arabic uses RTL. Market/city selection is planned for Phase 2 and is independent of language.

The `.env.example` files contain placeholders only. Copy each web example to its app-local `.env.local` and set the Supabase development URL and publishable key:

```sh
cp apps/owner-web/.env.local.example apps/owner-web/.env.local
cp apps/admin-web/.env.local.example apps/admin-web/.env.local
```

Flutter accepts `--dart-define=SUPABASE_URL=...` and `--dart-define=SUPABASE_PUBLISHABLE_KEY=...`. Never put a secret/service-role key, database password, SMS credential, or bank detail in a client bundle. The Admin recovery-code hashes are stored only in the private schema; plaintext codes are shown once after AAL2 regeneration. OTP requests will only be delivered if the approved Supabase development project has a working provider; delivery has not been verified for Iraq or Türkiye.

`supabase init` was run locally. The Phase 1 migration is in `supabase/migrations/202611180001_phase1_identity_foundation.sql`; it has not been applied remotely. No Docker/local Supabase, cloud migration, auth settings change, function deployment, or database write was performed. Read `supabase/migrations/README.md` and `docs/PHASE_1_SECURITY_LIMITATIONS.md` before requesting remote setup approval.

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

`docs/IMPLEMENTATION_PLAN.md` defines dependency-aware phases. `docs/REQUIREMENTS_TRACEABILITY.md` maps approved requirements to specifications and acceptance checks. `docs/DECISION_BLOCKERS.md` tracks one financial policy blocker for a later phase and O01–O15 launch dependencies. `docs/PHASE_1_SECURITY_LIMITATIONS.md` records the local-only boundary and unresolved operational setup. Phase 2 requires explicit founder approval. Never infer payment status from a screenshot or client state; later backend implementation must use transactions, RLS, audit, idempotency and integer minor-unit money.
