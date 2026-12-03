import type { ReactNode, SVGProps } from 'react';
import { useId } from 'react';
import { uiCopy } from './copy';
export { uiCopy, webCopy } from './copy';
export function Icon({
  name,
  ...props
}: SVGProps<SVGSVGElement> & { name: string }) {
  const paths: Record<string, ReactNode> = {
    home: <><path d="m3 10 9-7 9 7v10a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1V10Z" /></>,
    globe: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M3 12h18M12 3a18 18 0 0 1 0 18 18 18 0 0 1 0-18Z" />
      </>
    ),
    sun: (
      <>
        <circle cx="12" cy="12" r="4" />
        <path d="M12 2v2m0 16v2M2 12h2m16 0h2M5 5l1.5 1.5m11 11L19 19M5 19l1.5-1.5m11-11L19 5" />
      </>
    ),
    moon: <path d="M20 15.2A9 9 0 0 1 8.8 4a9 9 0 1 0 11.2 11.2Z" />,
    contrast: <><circle cx="12" cy="12" r="9" /><path d="M12 3a9 9 0 0 1 0 18V3Z" fill="currentColor" stroke="none" /></>,
    monitor: (
      <>
        <rect x="3" y="4" width="18" height="13" rx="2" />
        <path d="M8 21h8m-4-4v4" />
      </>
    ),
    check: <path d="m5 12 4 4L19 6" />,
    chevron: <path d="m8 10 4 4 4-4" />,
    arrow: <path d="M4 12h16m-6-6 6 6-6 6" />,
    shield: (
      <>
        <path d="m12 3 8 3v6c0 5-8 9-8 9s-8-4-8-9V6l8-3Z" />
        <path d="m8 12 3 3 5-6" />
      </>
    ),
    phone: (
      <>
        <rect x="6" y="2" width="12" height="20" rx="3" />
        <path d="M10 18h4" />
      </>
    ),
    calendar: (
      <>
        <rect x="3" y="5" width="18" height="16" rx="3" />
        <path d="M7 3v4m10-4v4M3 11h18m-13 4h2m4 0h2" />
      </>
    ),
    grid: (
      <>
        <rect x="3" y="3" width="7" height="7" rx="2" />
        <rect x="14" y="3" width="7" height="7" rx="2" />
        <rect x="3" y="14" width="7" height="7" rx="2" />
        <rect x="14" y="14" width="7" height="7" rx="2" />
      </>
    ),
    clock: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 7v6l4 2" />
      </>
    ),
    receipt: (
      <>
        <path d="m5 3 3 2 4-2 4 2 3-2v18l-3-2-4 2-4-2-3 2V3Z" />
        <path d="M9 9h6m-6 4h6" />
      </>
    ),
    menu: <path d="M4 6h16M4 12h16M4 18h16" />,
    search: <><circle cx="11" cy="11" r="6.5" /><path d="m16 16 4.5 4.5" /></>,
    bell: <><path d="M18 9a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9M10 21h4" /></>,
    dots: <><circle cx="5" cy="12" r="1" /><circle cx="12" cy="12" r="1" /><circle cx="19" cy="12" r="1" /></>,
    list: <><rect x="4" y="4" width="4" height="4" rx="1" /><rect x="4" y="14" width="4" height="4" rx="1" /><path d="M12 6h8M12 16h8M12 10h5M12 20h5" /></>,
    chart: <path d="M4 20V12m8 8V4m8 16v-6" />,
    users: <><path d="M16 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2" /><circle cx="10" cy="7" r="4" /><path d="M20 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75" /></>,
    map: <><path d="m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3z" /><path d="M9 3v15m6-12v15" /></>,
    credit: <><rect x="3" y="5" width="18" height="14" rx="3" /><path d="M3 10h18M7 15h3" /></>,
    settings: <><circle cx="12" cy="12" r="3" /><path d="m19.4 15 .1.1 1.4 1.1-1.4 2.4-1.7-.7a8 8 0 0 1-1.6.9l-.3 1.8h-2.8l-.3-1.8a8 8 0 0 1-1.6-.9l-1.7.7-1.4-2.4 1.4-1.1a8 8 0 0 1 0-1.9l-1.4-1.1 1.4-2.4 1.7.7a8 8 0 0 1 1.6-.9l.3-1.8h2.8l.3 1.8a8 8 0 0 1 1.6.9l1.7-.7 1.4 2.4-1.4 1.1a8 8 0 0 1-.1 1.8Z" /></>,
    close: <path d="m6 6 12 12M6 18 18 6" />,
    logout: (
      <>
        <path d="M10 4H4v16h6m3-8h8m-3-3 3 3-3 3" />
      </>
    ),
    mail: (
      <>
        <rect x="3" y="5" width="18" height="14" rx="3" />
        <path d="m3 7 9 6 9-6" />
      </>
    ),
    lock: (
      <>
        <rect x="5" y="10" width="14" height="11" rx="2" />
        <path d="M8 10V7a4 4 0 0 1 8 0v3" />
      </>
    ),
    pitch: (
      <>
        <rect x="3" y="3" width="18" height="18" rx="3" />
        <path d="M3 12h18M8 3v4h8V3M8 21v-4h8v4" />
        <circle cx="12" cy="12" r="3" />
      </>
    ),
  };
  return (
    <svg
      width="20"
      height="20"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.65"
      strokeLinecap="round"
      strokeLinejoin="round"
      className={`saha-icon ${props.className ?? ''}`}
      aria-hidden="true"
      {...props}
    >
      {paths[name] ?? paths.pitch}
    </svg>
  );
}
function FootballMark({
  id,
  x,
  y,
  scale,
  fill,
  ink,
}: {
  id: string;
  x: number;
  y: number;
  scale: number;
  fill: string;
  ink: string;
}) {
  return (
    <g transform={`translate(${x} ${y}) scale(${scale})`}>
      <defs>
        <clipPath id={id}>
          <circle r="10" />
        </clipPath>
      </defs>
      <circle r="10" fill={fill} />
      <g
        clipPath={`url(#${id})`}
        fill={ink}
        stroke={ink}
        strokeWidth=".8"
        strokeLinejoin="round"
      >
        <polygon points="0,-3.6 3.42,-1.11 2.12,2.91 -2.12,2.91 -3.42,-1.11" transform="scale(1.05)" />
        <g fill="none">
          <path d="M0 -4V-8M3.8 -1.2 7.4 -2.4M2.3 3.2 4.4 6.2M-2.3 3.2-4.4 6.2M-3.8 -1.2-7.4 -2.4" />
        </g>
        <polygon points="0,-3.6 3.42,-1.11 2.12,2.91 -2.12,2.91 -3.42,-1.11" transform="translate(5.4 -7.4) rotate(216)" />
        <polygon points="0,-3.6 3.42,-1.11 2.12,2.91 -2.12,2.91 -3.42,-1.11" transform="translate(8.7 2.8) rotate(288)" />
        <polygon points="0,-3.6 3.42,-1.11 2.12,2.91 -2.12,2.91 -3.42,-1.11" transform="translate(0 9.3)" />
        <polygon points="0,-3.6 3.42,-1.11 2.12,2.91 -2.12,2.91 -3.42,-1.11" transform="translate(-8.7 2.8) rotate(72)" />
        <polygon points="0,-3.6 3.42,-1.11 2.12,2.91 -2.12,2.91 -3.42,-1.11" transform="translate(-5.4 -7.4) rotate(144)" />
      </g>
      <circle r="10" fill="none" stroke={ink} strokeWidth=".7" />
    </g>
  );
}

export function SahaWordmark({
  className = '',
  width = 96,
  withLatin = true,
}: {
  className?: string;
  width?: number;
  withLatin?: boolean;
}) {
  const clipId = `saha-wordmark-ball-${useId().replaceAll(':', '')}`;
  return (
    <span
      className={`saha-wordmark-lockup ${className}`}
      role="img"
      aria-label="SAHA, ساحة"
      style={{ width }}
    >
      <svg className="saha-wordmark-arabic" viewBox="100 16 290 100" aria-hidden="true">
        <g fill="none" stroke="var(--ink)" strokeWidth="11" strokeLinecap="round" strokeLinejoin="round">
          <path d="M376 100 Q376 80 360 80 Q344 80 344 100 Q344 80 328 80 Q312 80 312 100 Q312 80 296 80 Q280 80 280 100 H254 Q246 100 246 92 V30" />
          <path d="M226 60 H198 Q178 60 182 76 Q186 88 206 90 Q222 92 204 100 H140" />
        </g>
        <circle cx="118" cy="52" r="6.5" fill="var(--primary)" />
        <circle cx="138" cy="52" r="6.5" fill="var(--primary)" />
        <FootballMark id={clipId} x={128} y={88} scale={1.5} fill="var(--surface)" ink="var(--ink)" />
      </svg>
      {withLatin && <span className="saha-wordmark-latin">SAHA</span>}
    </span>
  );
}

export function SahaPlayerIcon({
  className = '',
  dark = false,
}: {
  className?: string;
  dark?: boolean;
}) {
  const clipId = `saha-icon-ball-${useId().replaceAll(':', '')}`;
  const background = dark ? '#111A2B' : '#3DFF8B';
  const player = dark ? '#F2F7FF' : '#111A2B';
  const ballInk = '#111A2B';
  return (
    <svg className={`saha-player-mark ${className}`} viewBox="0 0 200 200" role="img" aria-label="SAHA football players">
      <rect width="200" height="200" fill={background} />
      <g stroke={player} strokeOpacity=".5" strokeWidth="8" strokeLinecap="round" fill="none">
        <path d="m50 80-14 9-8-13m22 4 15-4 10-13M50 108l-7 20-2 22 12 1m-3-43 10 18-2 22 12 1" />
        <path d="m150 80 14 9 8-13m-22 4-14 4-9-11m23 35 7 20 2 22-12 1m3-43-17 10-15-11" />
      </g>
      <g fill={player}>
        <rect x="39" y="72" width="22" height="40" rx="11" fillOpacity=".95" />
        <circle cx="50" cy="58" r="11" />
        <rect x="139" y="72" width="22" height="40" rx="11" fillOpacity=".95" />
        <circle cx="150" cy="58" r="11" />
      </g>
      <FootballMark id={clipId} x={104} y={72} scale={1.05} fill="#FFFFFF" ink={ballInk} />
    </svg>
  );
}

export function Brand({ small = false }: { small?: boolean }) {
  return (
    <SahaWordmark
      className={`saha-brand ${small ? 'saha-brand-small' : ''}`}
      width={small ? 64 : 86}
      withLatin
    />
  );
}
export function AuthFrame({
  locale,
  admin = false,
  children,
}: {
  locale: string;
  admin?: boolean;
  children: ReactNode;
}) {
  const t = uiCopy(locale);
  return (
    <main className={`auth-layout${admin ? ' admin-auth-layout' : ''}`}>
      <section className="auth-form-side">
        <div className="auth-content mx-auto w-full max-w-[420px]">
          <SahaWordmark
            className="auth-mobile-wordmark"
            width={100}
          />
          <span className="auth-role">
            <span className="live-dot" />
            {admin ? t.restricted : t.owner}
          </span>
          {children}
          <div className="auth-security">
            <Icon name="shield" />
            <span>{admin ? t.mfa : t.secure}</span>
          </div>
        </div>
        <div className="auth-bottom">
          <span>© {new Date().getFullYear()} SAHA</span>
          <span>{t.region}</span>
        </div>
      </section>
      <aside className="auth-brand-panel">
        <div className="panel-grain" />
        <div className="brand-panel-top">
          <SahaWordmark className="auth-panel-wordmark" width={140} />
          <span className="panel-pill">
            <span className="live-dot" /> {t.builtFor}
          </span>
          <span className="panel-index">01 / SAHA</span>
        </div>
        <div className="panel-copy">
          <h2>{t.tag}</h2>
          <p>{t.brandBody}</p>
        </div>
        <div className="pitch-art" aria-hidden="true">
          <div className="pitch-lines">
            <span className="pitch-center" />
            <span className="pitch-half" />
            <span className="pitch-goal pitch-goal-top" />
            <span className="pitch-goal pitch-goal-bottom" />
          </div>
          <div className="pitch-marker marker-one" />
          <div className="pitch-marker marker-two" />
          <div className="pitch-marker marker-three" />
        </div>
        <div className="panel-features">
          {[t.feature1, t.feature2, t.feature3].map((text, i) => (
            <div key={text}>
              <span>0{i + 1}</span>
              <p>{text}</p>
              <Icon name="arrow" />
            </div>
          ))}
        </div>
      </aside>
    </main>
  );
}
