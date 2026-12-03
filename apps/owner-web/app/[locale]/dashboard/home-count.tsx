'use client';

import { useEffect, useState } from 'react';

export function HomeCount({ value, prefix = '', suffix = '', locale }: { value: number; prefix?: string; suffix?: string; locale: string }) {
  const [shown, setShown] = useState(0);
  useEffect(() => {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      queueMicrotask(() => setShown(value));
      return;
    }
    const start = performance.now();
    let frame = 0;
    const step = (now: number) => {
      const progress = Math.min(1, (now - start) / 900);
      setShown(Math.round(value * (1 - Math.pow(1 - progress, 3))));
      if (progress < 1) frame = requestAnimationFrame(step);
    };
    frame = requestAnimationFrame(step);
    return () => cancelAnimationFrame(frame);
  }, [value]);
  return <>{prefix}{new Intl.NumberFormat(locale).format(shown)}{suffix}</>;
}
