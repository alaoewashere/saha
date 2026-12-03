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
      setAll(values) {
        for (const { name, value } of values) request.cookies.set(name, value);
        response = NextResponse.next({ request });
        for (const { name, value, options } of values)
          response.cookies.set(name, value, options);
      },
    },
  });
  const {
    data: { user },
  } = await supabase.auth.getUser();
  const localeAdminPath = /^\/[^/]+\/admin(?:\/|$)/.test(
    request.nextUrl.pathname,
  );
  const isLogin = /\/admin\/login\/?$/.test(request.nextUrl.pathname);
  const isPasswordRecovery = /\/admin\/reset-password\/?$/.test(
    request.nextUrl.pathname,
  );
  if (user && localeAdminPath && !isPasswordRecovery) {
    const { data: active } = await supabase.rpc('touch_current_session');
    if (active !== true && !isLogin) {
      const login = request.nextUrl.clone();
      login.pathname = `/${request.nextUrl.pathname.split('/')[1]}/admin/login`;
      login.searchParams.set('error', 'session_expired');
      return NextResponse.redirect(login);
    }
  }
  return response;
}

export const config = {
  matcher: [
    '/((?!_next/static|_next/image|favicon.ico|.*\\.(?:svg|png|jpg|jpeg|gif|webp)$).*)',
  ],
};
