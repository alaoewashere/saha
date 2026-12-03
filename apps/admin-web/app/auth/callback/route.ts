import { NextResponse, type NextRequest } from 'next/server';
import { createSupabaseServerClient } from '../../../lib/supabase/server';

function recoveryDestination(request: NextRequest, invalid = false) {
  const next = request.nextUrl.searchParams.get('next') ?? '';
  const match = /^\/(en|tr|ar)\/admin\/reset-password$/.exec(next);
  const locale = match?.[1] ?? 'en';
  const destination = new URL(`/${locale}/admin/reset-password`, request.url);
  if (invalid) destination.searchParams.set('recovery', 'invalid');
  return destination;
}

export async function GET(request: NextRequest) {
  const code = request.nextUrl.searchParams.get('code');
  if (!code) return NextResponse.redirect(recoveryDestination(request, true));

  const supabase = await createSupabaseServerClient();
  const { error } = await supabase.auth.exchangeCodeForSession(code);
  if (error) return NextResponse.redirect(recoveryDestination(request, true));

  return NextResponse.redirect(recoveryDestination(request));
}
