import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

export async function POST(request: Request) {
  const origin = request.headers.get('origin');
  if (!origin || origin !== new URL(request.url).origin)
    return NextResponse.json({ error: 'invalid_origin' }, { status: 403 });
  const supabase = await createSupabaseServerClient();
  try {
    await supabase.rpc('revoke_current_super_admin_access_code_session');
  } finally {
    await supabase.auth.signOut({ scope: 'global' });
  }
  return NextResponse.redirect(new URL('/en/admin/login', request.url), 303);
}
