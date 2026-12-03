import { NextResponse, type NextRequest } from 'next/server';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

export async function POST(request: NextRequest) {
  const supabase = await createSupabaseServerClient();
  await supabase.auth.signOut({ scope: 'local' });
  const candidate = request.nextUrl.searchParams.get('next');
  const next = candidate && /^\/(en|tr|ar)\/login$/.test(candidate)
    ? candidate
    : '/en/login';
  return NextResponse.redirect(new URL(next, request.url), 303);
}
