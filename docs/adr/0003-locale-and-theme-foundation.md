# ADR 0003: Locale and theme foundation

Status: accepted for Phase 0 (technical choice implementing D07–D09).

Flutter uses ARB generated localizations, system locale with English fallback, and persisted manual overrides via shared preferences. Next.js routes by locale with server-rendered `lang`/`dir`; a root redirect reads a saved language cookie or `Accept-Language`, and client preference controls persist the language and theme. CSS follows `prefers-color-scheme` unless manually overridden. Arabic is RTL. Market selection is independent and deferred to Phase 2.
