'use client';

import { useEffect } from 'react';
import { usePathname, useRouter } from 'next/navigation';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

export function SessionHeartbeat() {
  const pathname = usePathname();
  const router = useRouter();

  useEffect(() => {
    let lastTouch = 0;
    let stopped = false;
    const touch = async () => {
      if (
        stopped ||
        document.visibilityState !== 'visible' ||
        Date.now() - lastTouch < 60_000
      )
        return;
      lastTouch = Date.now();
      const { data, error } = await createSupabaseBrowserClient().rpc(
        'touch_current_session',
      );
      if (!stopped && (error || data !== true)) {
        stopped = true;
        await fetch('/auth/sign-out', {
          method: 'POST',
          cache: 'no-store',
        }).catch(async () =>
          createSupabaseBrowserClient().auth.signOut({ scope: 'global' }),
        );
        router.replace(
          `/${pathname.split('/')[1]}/admin/login?error=session_expired`,
        );
      }
    };
    void touch();
    document.addEventListener('pointerdown', touch, { passive: true });
    document.addEventListener('keydown', touch);
    document.addEventListener('touchstart', touch, { passive: true });
    return () => {
      stopped = true;
      document.removeEventListener('pointerdown', touch);
      document.removeEventListener('keydown', touch);
      document.removeEventListener('touchstart', touch);
    };
  }, [pathname, router]);

  return null;
}
