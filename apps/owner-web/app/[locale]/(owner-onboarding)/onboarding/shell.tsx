'use client';

import { useState, type ReactNode } from 'react';
import { useRouter } from 'next/navigation';

const copy={en:{language:'Language',theme:'Theme',light:'Light',dark:'Dark',account:'Account',signedInAs:'Signed in as',switchAccount:'Switch account'},tr:{language:'Dil',theme:'Tema',light:'Açık',dark:'Koyu',account:'Hesap',signedInAs:'Oturum açan hesap',switchAccount:'Hesap değiştir'},ar:{language:'اللغة',theme:'المظهر',light:'فاتح',dark:'داكن',account:'الحساب',signedInAs:'الحساب المسجل الدخول',switchAccount:'تبديل الحساب'}} as const;
const languageNames={en:{en:'English',tr:'Türkçe',ar:'العربية'},tr:{en:'English',tr:'Türkçe',ar:'العربية'},ar:{en:'English',tr:'Türkçe',ar:'العربية'}} as const;

export function OnboardingShell({locale,children,accountEmail}:{locale:string;children:ReactNode;accountEmail:string}) {
  const t=copy[locale as keyof typeof copy]??copy.en;const router=useRouter();
  const [theme,setTheme]=useState<'light'|'dark'>(()=>typeof document==='undefined'?'light':document.documentElement.dataset.theme==='dark'||(document.documentElement.dataset.theme==='system'&&window.matchMedia('(prefers-color-scheme: dark)').matches)?'dark':'light');
  function changeTheme(next:'light'|'dark'){setTheme(next);document.documentElement.dataset.theme=next;document.cookie=`saha-theme=${next}; Path=/; Max-Age=31536000; SameSite=Lax`;try{localStorage.setItem('saha-theme',next)}catch{}}
  function changeLocale(next:string){const path=location.pathname.replace(/^\/(en|tr|ar)(?=\/|$)/,`/${next}`);router.push(`${path}${location.search}`)}
  const languageLabel=languageNames[locale as keyof typeof languageNames]??languageNames.en;
  const languageOptions=[['en','English'],['tr','Türkçe'],['ar','العربية']] as const;
  const nextTheme=theme==='light'?'dark':'light';
  return <div className="onb-shell" data-theme={theme} dir={locale==='ar'?'rtl':'ltr'}>
    <header className="onb-header"><a className="onb-wordmark" href={`/${locale}/onboarding`}>SAHA.</a><div className="onb-header-controls">
      <details className="onb-language-control">
        <summary className="onb-icon-control" aria-label={`${t.language}: ${languageLabel[locale as keyof typeof languageLabel]??languageLabel.en}`} title={t.language}>
          <svg aria-hidden="true" viewBox="0 0 24 24"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3a15 15 0 0 1 0 18M12 3a15 15 0 0 0 0 18"/></svg>
        </summary>
        <div className="onb-language-menu" role="group" aria-label={t.language}>
          {languageOptions.map(([code,name])=><button key={code} type="button" aria-pressed={locale===code} onClick={()=>changeLocale(code)}>{name}</button>)}
        </div>
      </details>
      <button className="onb-icon-control onb-theme-toggle" type="button" aria-label={`${t.theme}: ${theme==='light'?t.light:t.dark}. ${theme==='light'?t.dark:t.light}`} aria-pressed={theme==='dark'} title={`${t.theme}: ${theme==='light'?t.light:t.dark}`} onClick={()=>changeTheme(nextTheme)}>
        {theme==='light'?<svg aria-hidden="true" viewBox="0 0 24 24"><circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.93 4.93l1.42 1.42m11.3 11.3 1.42 1.42M2 12h2m16 0h2M4.93 19.07l1.42-1.42m11.3-11.3 1.42-1.42"/></svg>:<svg aria-hidden="true" viewBox="0 0 24 24"><path d="M20.2 15.2A8.7 8.7 0 0 1 8.8 3.8 8.8 8.8 0 1 0 20.2 15.2Z"/></svg>}
      </button>
      <details className="onb-account"><summary aria-label={t.account}>•••</summary><div className="onb-account-menu"><div><span>{t.signedInAs}</span><strong dir="ltr">{accountEmail}</strong></div><form action={`/auth/sign-out?next=/${locale}/login`} method="post"><button type="submit">{t.switchAccount}</button></form></div></details>
    </div></header>
    {children}
  </div>;
}
