import 'server-only';

import { createClient } from '@supabase/supabase-js';

const DEVELOPMENT_PROJECT_URL = 'https://aqoqjretewnlmigaeqnf.supabase.co';

export function createDevelopmentAuthAdminClient() {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const secret = process.env.SUPABASE_SECRET_KEY;

  if (url !== DEVELOPMENT_PROJECT_URL || !secret) {
    throw new Error('Development Supabase Auth admin configuration is unavailable');
  }

  return createClient(url, secret, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

export function hasActiveAuthBan(bannedUntil: string | null | undefined) {
  return Boolean(bannedUntil && Date.parse(bannedUntil) > Date.now());
}
