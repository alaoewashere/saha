'use client';
import { WebFrame } from '@saha/ui/controls';
import { usePathname } from 'next/navigation';
export function SiteFrame({
  locale,
  children,
  initialTheme,
}: {
  locale: string;
  children: React.ReactNode;
  initialTheme?: string;
}) {
  const pathname = usePathname();
  const isProtectedAdminRoute =
    /^\/(en|tr|ar)\/admin(?:\/|$)/.test(pathname) &&
    !/^\/(en|tr|ar)\/admin\/(login|reset-password)(?:\/|$)/.test(pathname);
  if (isProtectedAdminRoute) return <>{children}</>;
  return (
    <WebFrame
      locale={locale}
      admin={true}
      pathname={pathname}
      initialTheme={initialTheme}
    >
      {children}
    </WebFrame>
  );
}
