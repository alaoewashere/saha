# ADR 0002: Local Supabase isolation

Status: accepted for Phase 0 (technical choice).

Initialize only the local Supabase CLI structure. Do not run `supabase link`, `db push`, remote migrations, or production queries. Phase 0 contains no application schema; later migrations are forward-only, reviewed, RLS-tested, and promoted separately with explicit authorization. The local seed is intentionally empty.
