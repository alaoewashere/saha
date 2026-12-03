import { NextRequest, NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

function safeNext(value: string | null) {
  if (!value || !value.startsWith('/') || value.startsWith('//') || value.includes('\\'))
    return '/en/dashboard';
  return value;
}

export async function GET(request: NextRequest) {
  const code = request.nextUrl.searchParams.get('code');
  if (!code) return NextResponse.redirect(new URL('/en/login?error=invite_link', request.url));
  const supabase = await createSupabaseServerClient();
  const { error } = await supabase.auth.exchangeCodeForSession(code);
  if (error) return NextResponse.redirect(new URL('/en/login?error=invite_link', request.url));
  const { data: { user } } = await supabase.auth.getUser();
  if (!user) return NextResponse.redirect(new URL('/en/login?error=invite_link', request.url));
  const next = safeNext(request.nextUrl.searchParams.get('next'));
  const ownerApplication = /^\/(en|tr|ar)\/(?:onboarding|dashboard\/apply)(?:\?.*)?$/.test(next);
  if (!ownerApplication) {
    const { data: active } = await supabase.rpc('touch_current_session');
    if (active !== true) {
      await supabase.auth.signOut();
      return NextResponse.redirect(new URL('/en/login?error=not_authorized', request.url));
    }
  }
  return NextResponse.redirect(new URL(next, request.url));
}
