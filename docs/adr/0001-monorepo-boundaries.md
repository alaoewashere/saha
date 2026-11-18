# ADR 0001: Monorepo boundaries

Status: accepted for Phase 0 (technical choice, not business policy).

Use one pnpm workspace for the two Next.js apps and small TypeScript packages, with Flutter as a separate SDK project in `apps/customer`. Place Supabase local config and future migrations in `supabase/`. This keeps the approved stack, avoids pretending Dart can import TS, and permits independent web/mobile CI. Later shared API contracts must have explicit Dart and TS representations and compatibility tests.
