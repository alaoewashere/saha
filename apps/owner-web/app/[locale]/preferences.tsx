'use client';
import { WebFrame } from '@saha/ui/controls';
import { usePathname } from 'next/navigation';
import { OwnerShell } from './dashboard/owner-shell';
export function SiteFrame({
  locale,
  children,
  initialTheme,
  accountEmail,
  accountId,
  pendingReceiptCount,
}: {
  locale: string;
  children: React.ReactNode;
  initialTheme?: string;
  accountEmail?: string;
  accountId?: string;
  pendingReceiptCount?: number | null;
}) {
  const pathname = usePathname();
  if (/^\/(en|tr|ar)\/onboarding(?:\/|$)/.test(pathname)) return <>{children}</>;
  if (/^\/(en|tr|ar)\/dashboard(?:\/|$)/.test(pathname))
    return <OwnerShell locale={locale} initialTheme={initialTheme} accountId={accountId} pendingReceiptCount={pendingReceiptCount}>{children}</OwnerShell>;
  return (
    <WebFrame
      locale={locale}
      admin={false}
      pathname={pathname}
      initialTheme={initialTheme}
      accountEmail={accountEmail}
    >
      {children}
    </WebFrame>
  );
}
