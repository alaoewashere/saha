-- Customer-selected avatars are bundled app assets; only a stable asset ID is stored.
-- Existing self-only profile RLS policies continue to govern which row may change.
BEGIN;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS avatar_id text;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.profiles'::regclass
      AND conname = 'profiles_avatar_id_valid'
  ) THEN
    ALTER TABLE public.profiles
      ADD CONSTRAINT profiles_avatar_id_valid
      CHECK (
        avatar_id IS NULL
        OR avatar_id ~ '^avatar_(0[1-9]|[1-3][0-9]|4[0-5])$'
      );
  END IF;
END;
$$;

GRANT UPDATE (avatar_id) ON TABLE public.profiles TO authenticated;

COMMENT ON COLUMN public.profiles.avatar_id IS
  'Stable ID for a bundled SAHA customer avatar asset; null means use the default avatar.';

COMMIT;
