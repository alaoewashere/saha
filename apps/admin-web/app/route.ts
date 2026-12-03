import { isLocale, preferredLocale } from '@saha/localization';
import { NextRequest, NextResponse } from 'next/server';

export function GET(request: NextRequest) {
  const saved = request.cookies.get('saha-locale')?.value;
  const locale =
    saved && isLocale(saved)
      ? saved
      : preferredLocale(request.headers.get('accept-language'));
  return NextResponse.redirect(new URL(`/${locale}/admin/login`, request.url));
}
