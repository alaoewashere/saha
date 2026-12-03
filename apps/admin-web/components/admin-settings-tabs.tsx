import Link from 'next/link';

export function AdminSettingsTabs({locale,active}:{locale:'en'|'tr'|'ar';active:'cities'|'safety'}) {
  const labels={en:['Cities','Safety'],tr:['Şehirler','Güvenlik'],ar:['المدن','الأمان']}[locale];
  return <nav className="admin-workspace-tabs admin-settings-tabs" role="tablist" aria-label={locale==='en'?'Settings':locale==='tr'?'Ayarlar':'الإعدادات'}>
    <Link href={`/${locale}/admin/markets-cities`} className={active==='cities'?'is-active':''} role="tab" aria-selected={active==='cities'}>{labels[0]}</Link>
    <Link href={`/${locale}/admin/security`} className={active==='safety'?'is-active':''} role="tab" aria-selected={active==='safety'}>{labels[1]}</Link>
  </nav>;
}
