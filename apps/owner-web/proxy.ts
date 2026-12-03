import { createServerClient } from '@supabase/ssr';
import { NextResponse, type NextRequest } from 'next/server';

export async function proxy(request: NextRequest) {
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key) return NextResponse.next({ request });
  let response = NextResponse.next({ request });
  const supabase = createServerClient(url, key, {
    cookies: {
      getAll: () => request.cookies.getAll(),
      setAll(cookiesToSet, headers) {
        for (const { name, value } of cookiesToSet)
          request.cookies.set(name, value);
        response = NextResponse.next({ request });
        for (const { name, value, options } of cookiesToSet)
          response.cookies.set(name, value, options);
        for (const [name, value] of Object.entries(headers ?? {}))
          response.headers.set(name, value);
      },
    },
  });
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (/^\/[^/]+\/dashboard(?:\/|$)/.test(request.nextUrl.pathname)) {
    const locale = request.nextUrl.pathname.split('/')[1];
    const redirectTo = (path: string, error?: string) => {
      const target = request.nextUrl.clone();
      target.pathname = `/${locale}/${path}`;
      target.search = '';
      if (error) target.searchParams.set('error', error);
      const redirect = NextResponse.redirect(target);
      for (const cookie of response.cookies.getAll())
        redirect.cookies.set(cookie);
      for (const name of ['cache-control', 'expires', 'pragma']) {
        const value = response.headers.get(name);
        if (value) redirect.headers.set(name, value);
      }
      return redirect;
    };
    if (!user) return redirectTo('login');
    const { data: active } = await supabase.rpc('touch_current_session');
    if (active !== true) return redirectTo('login', 'session_expired');
    const { data: memberships, error } = await supabase
      .from('venue_memberships')
      .select('venue_id,venues!inner(id)')
      .eq('user_id', user.id)
      .is('revoked_at', null)
      .limit(1);
    if (error) return redirectTo('onboarding', 'access_check_unavailable');
    if (!memberships?.length) return redirectTo('onboarding');
  }
  return response;
}

export const config = {
  matcher: [
    '/((?!_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)',
  ],
};
