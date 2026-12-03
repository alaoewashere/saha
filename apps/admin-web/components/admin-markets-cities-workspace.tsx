'use client';

import { useMemo, useState } from 'react';
import { useRouter } from 'next/navigation';
import { Icon } from '@saha/ui';
import { setCityAvailability } from '../app/[locale]/admin/(protected)/actions';

export type AdminCityRecord = {
  id: string;
  marketId: string;
  name: string;
  enabled: boolean;
  venueCount: number | null;
  applicationCount: number | null;
};
export type AdminMarketRecord = {
  id: string;
  name: string;
  currencyCode: string;
  timezoneName: string;
  enabled: boolean;
  cities: AdminCityRecord[];
};
type Metrics = {
  markets: number | null;
  enabledCities: number | null;
  venues: number | null;
  publishedVenues: number | null;
  pendingApplications: number | null;
};
type Locale = 'en' | 'tr' | 'ar';

const copy = {
  en: {
    title: 'Markets & Cities',
    subtitle: 'Manage market availability and city coverage across SAHA.',
    refresh: 'Refresh',
    markets: 'Markets',
    enabledCities: 'Enabled cities',
    venues: 'Venues',
    published: 'Published venues',
    pending: 'Applications to review',
    search: 'Search markets and cities',
    searchHint: 'Market, city, currency or timezone',
    clear: 'Clear search',
    marketConfiguration: 'Market configuration',
    currency: 'Currency',
    timezone: 'Local timezone',
    marketState: 'Market availability',
    enabled: 'Open',
    disabled: 'Closed',
    cityCoverage: 'City coverage',
    city: 'City',
    venuesCount: 'Venues',
    fieldsCount: 'fields',
    applicationsCount: 'Applications',
    noCities: 'No cities are configured for this market.',
    noResults: 'No markets or cities match your search.',
    loadingError: 'Market configuration could not be loaded.',
    tryAgain: 'Try again',
    zeroVenues: 'No active venues yet',
    liveVenues: 'venues in this city',
    pricing: 'Subscription pricing',
    pricingUnavailable: 'Not available in the deployed backend',
    pricingHint:
      'The approved subscription policy is not connected to a live pricing configuration yet.',
    payments: 'Payment instructions',
    paymentsUnavailable: 'Not configured in the deployed backend',
    paymentsHint:
      'No market payment instructions are stored in the current configuration.',
    controlsTitle: 'Controlled configuration changes',
    controlsReadyBody:
      'City availability changes require a reason and are written to the immutable audit history. Market-wide deactivation is not available.',
    controlsBody:
      'City availability changes require the audited Super Admin backend operation. It is not deployed, so controls remain locked. Both pilot markets stay available under the approved simultaneous-market decision.',
    changesAwaiting: 'Awaiting backend approval',
    controlsReady: 'Audited actions ready',
    allResults: 'markets shown',
    manageAvailability: 'Manage availability',
    currentStatus: 'Current status',
    requestedStatus: 'Requested status',
    reason: 'Reason (required)',
    reasonHint: 'Explain why this city availability is changing.',
    saveChange: 'Save change',
    cancel: 'Cancel',
    enableEffect:
      'This makes the city available for new venue onboarding and market selection.',
    disableEffect:
      'This removes the city from new market selection. Existing published venues are protected.',
    changeSaved: 'City availability updated and audited.',
    changeError:
      'The change could not be saved. Check authorization and city eligibility.',
    invalidReason: 'Enter a reason of up to 500 characters.',
  },
  tr: {
    title: 'Pazarlar ve şehirler',
    subtitle:
      'SAHA genelinde pazar kullanılabilirliğini ve şehir kapsamını yönetin.',
    refresh: 'Yenile',
    markets: 'Pazarlar',
    enabledCities: 'Etkin şehirler',
    venues: 'Sahalar',
    published: 'Yayındaki sahalar',
    pending: 'İncelenecek başvurular',
    search: 'Pazar ve şehirlerde ara',
    searchHint: 'Pazar, şehir, para birimi veya saat dilimi',
    clear: 'Aramayı temizle',
    marketConfiguration: 'Pazar yapılandırması',
    currency: 'Para birimi',
    timezone: 'Yerel saat dilimi',
    marketState: 'Pazar kullanılabilirliği',
    enabled: 'Açık',
    disabled: 'Kapalı',
    cityCoverage: 'Şehir kapsamı',
    city: 'Şehir',
    venuesCount: 'Sahalar',
    fieldsCount: 'saha',
    applicationsCount: 'Başvurular',
    noCities: 'Bu pazar için şehir yapılandırılmamış.',
    noResults: 'Aramanızla eşleşen pazar veya şehir yok.',
    loadingError: 'Pazar yapılandırması yüklenemedi.',
    tryAgain: 'Yeniden dene',
    zeroVenues: 'Henüz etkin saha yok',
    liveVenues: 'bu şehirdeki saha',
    pricing: 'Abonelik fiyatlandırması',
    pricingUnavailable: 'Dağıtılmış arka uçta mevcut değil',
    pricingHint:
      'Onaylı abonelik politikası henüz canlı fiyatlandırma yapılandırmasına bağlı değil.',
    payments: 'Ödeme talimatları',
    paymentsUnavailable: 'Dağıtılmış arka uçta yapılandırılmadı',
    paymentsHint: 'Geçerli yapılandırmada pazar ödeme talimatları bulunmuyor.',
    controlsTitle: 'Kontrollü yapılandırma değişiklikleri',
    controlsReadyBody:
      'Şehir kullanılabilirliği değişiklikleri gerekçe gerektirir ve değiştirilemez denetim geçmişine yazılır. Pazarın tamamını devre dışı bırakma seçeneği yoktur.',
    controlsBody:
      'Şehir kullanılabilirliği değişiklikleri denetlenen Süper Yönetici arka uç işlemi gerektirir. Bu işlem dağıtılmadığı için kontroller kilitli. Onaylı eşzamanlı pazar kararına göre iki pilot pazar da açık kalır.',
    changesAwaiting: 'Arka uç onayı bekleniyor',
    controlsReady: 'Denetimli işlemler hazır',
    allResults: 'pazar gösteriliyor',
    manageAvailability: 'Kullanılabilirliği yönet',
    currentStatus: 'Mevcut durum',
    requestedStatus: 'İstenen durum',
    reason: 'Gerekçe (zorunlu)',
    reasonHint: 'Şehrin kullanılabilirlik değişikliğini açıklayın.',
    saveChange: 'Değişikliği kaydet',
    cancel: 'Vazgeç',
    enableEffect:
      'Bu işlem şehri yeni saha başvuruları ve pazar seçimi için kullanılabilir yapar.',
    disableEffect:
      'Bu işlem şehri yeni pazar seçiminden kaldırır. Yayındaki mevcut sahalar korunur.',
    changeSaved: 'Şehir kullanılabilirliği güncellendi ve denetlendi.',
    changeError:
      'Değişiklik kaydedilemedi. Yetkiyi ve şehir uygunluğunu kontrol edin.',
    invalidReason: '500 karakteri aşmayan bir gerekçe girin.',
  },
  ar: {
    title: 'الأسواق والمدن',
    subtitle: 'إدارة توفر الأسواق ونطاق المدن في SAHA.',
    refresh: 'تحديث',
    markets: 'الأسواق',
    enabledCities: 'المدن المفعلة',
    venues: 'الملاعب',
    published: 'الملاعب المنشورة',
    pending: 'طلبات بانتظار المراجعة',
    search: 'ابحث عن الأسواق والمدن',
    searchHint: 'السوق أو المدينة أو العملة أو المنطقة الزمنية',
    clear: 'مسح البحث',
    marketConfiguration: 'إعدادات السوق',
    currency: 'العملة',
    timezone: 'المنطقة الزمنية المحلية',
    marketState: 'توفر السوق',
    enabled: 'مفتوحة',
    disabled: 'مغلقة',
    cityCoverage: 'تغطية المدن',
    city: 'المدينة',
    venuesCount: 'الملاعب',
    fieldsCount: 'ملاعب',
    applicationsCount: 'الطلبات',
    noCities: 'لا توجد مدن معدة لهذا السوق.',
    noResults: 'لا توجد أسواق أو مدن تطابق البحث.',
    loadingError: 'تعذر تحميل إعدادات السوق.',
    tryAgain: 'إعادة المحاولة',
    zeroVenues: 'لا توجد ملاعب نشطة بعد',
    liveVenues: 'ملعب في هذه المدينة',
    pricing: 'أسعار الاشتراك',
    pricingUnavailable: 'غير متاح في النظام الخلفي المنشور',
    pricingHint: 'سياسة الاشتراك المعتمدة غير مرتبطة بعد بإعداد أسعار مباشر.',
    payments: 'تعليمات الدفع',
    paymentsUnavailable: 'غير معدة في النظام الخلفي المنشور',
    paymentsHint: 'لا توجد تعليمات دفع للسوق في الإعداد الحالي.',
    controlsTitle: 'تغييرات الإعدادات المضبوطة',
    controlsReadyBody:
      'تغييرات توفر المدن تتطلب سبباً وتُسجل في سجل تدقيق غير قابل للتعديل. لا يتوفر تعطيل السوق بالكامل.',
    controlsBody:
      'تغييرات توفر المدن تتطلب عملية خلفية مدققة للمشرف الفائق. لم تُنشر بعد، لذا تظل عناصر التحكم مقفلة. يظل سوقا التجربة متاحين وفق القرار المعتمد بتشغيلهما معاً.',
    changesAwaiting: 'بانتظار اعتماد النظام الخلفي',
    controlsReady: 'الإجراءات المدققة جاهزة',
    allResults: 'أسواق معروضة',
    manageAvailability: 'إدارة التوفر',
    currentStatus: 'الحالة الحالية',
    requestedStatus: 'الحالة المطلوبة',
    reason: 'السبب (مطلوب)',
    reasonHint: 'اشرح سبب تغيير توفر المدينة.',
    saveChange: 'حفظ التغيير',
    cancel: 'إلغاء',
    enableEffect:
      'سيتيح ذلك المدينة لطلبات إضافة الملاعب الجديدة واختيار السوق.',
    disableEffect:
      'سيزيل ذلك المدينة من الاختيار الجديد. ستظل الملاعب المنشورة الحالية محمية.',
    changeSaved: 'تم تحديث توفر المدينة وتسجيله في سجل التدقيق.',
    changeError: 'تعذر حفظ التغيير. تحقق من الصلاحية وأهلية المدينة.',
    invalidReason: 'أدخل سبباً لا يتجاوز 500 حرف.',
  },
} as const;

export default function MarketsCitiesWorkspace({
  locale,
  markets,
  metrics,
  failed,
  result,
  cityChangesAvailable,
}: {
  locale: Locale;
  markets: AdminMarketRecord[];
  metrics: Metrics;
  failed: boolean;
  result?: string;
  cityChangesAvailable: boolean;
}) {
  const t = copy[locale];
  const router = useRouter();
  const [query, setQuery] = useState('');
  const [selectedMarket, setSelectedMarket] = useState(markets[0]?.id ?? '');
  const [editingCity, setEditingCity] = useState<AdminCityRecord | null>(null);
  const normalized = query.trim().toLocaleLowerCase(locale);
  const visibleMarkets = useMemo(
    () =>
      markets.filter((market) => market.id === selectedMarket).flatMap((market) => {
        if (!normalized) return [market];
        const marketMatches = [
          market.name,
          market.currencyCode,
          market.timezoneName,
        ].some((value) => value.toLocaleLowerCase(locale).includes(normalized));
        if (marketMatches) return [market];
        const matchingCities = market.cities.filter((city) =>
          city.name.toLocaleLowerCase(locale).includes(normalized),
        );
        return matchingCities.length
          ? [{ ...market, cities: matchingCities }]
          : [];
      }),
    [locale, markets, normalized, selectedMarket],
  );
  const summary = [
    { label: t.markets, value: metrics.markets, icon: 'globe', tone: 'blue' },
    {
      label: t.enabledCities,
      value: metrics.enabledCities,
      icon: 'map',
      tone: 'mint',
    },
    { label: t.venues, value: metrics.venues, icon: 'pitch', tone: 'lilac' },
    {
      label: t.published,
      value: metrics.publishedVenues,
      icon: 'check',
      tone: 'cream',
    },
    {
      label: t.pending,
      value: metrics.pendingApplications,
      icon: 'clock',
      tone: 'cream',
    },
  ];

  return (
    <main
      className="shell admin-entity-page admin-markets-page"
      dir={locale === 'ar' ? 'rtl' : 'ltr'}
    >
      <header className="admin-applications-heading admin-entity-heading">
        <div>
          <p className="eyebrow">SAHA · ADMIN</p>
          <h1>{t.title}</h1>
          <p>{t.subtitle}</p>
        </div>
        <button
          className="secondary-button admin-entity-refresh"
          type="button"
          onClick={() => router.refresh()}
        >
          <Icon name="clock" />
          {t.refresh}
        </button>
      </header>

      <section
        className="admin-applications-stats admin-markets-stats"
        aria-label={t.title}
      >
        {summary.map((item) => (
          <article
            className={`admin-applications-stat admin-markets-stat is-${item.tone}`}
            key={item.label}
          >
            <span className="admin-applications-stat-icon">
              <Icon name={item.icon} />
            </span>
            <span className="admin-applications-stat-label">{item.label}</span>
            <strong>{failed ? '—' : (item.value ?? '—')}</strong>
          </article>
        ))}
      </section>

      <section
        className="admin-applications-toolbar admin-markets-toolbar"
        aria-label={t.title}
      >
        <label className="admin-applications-search">
          <Icon name="search" />
          <input
            value={query}
            onChange={(event) => setQuery(event.target.value)}
            placeholder={t.searchHint}
            aria-label={t.search}
          />
        </label>
        {query && (
          <button
            className="secondary-button admin-applications-clear"
            type="button"
            onClick={() => setQuery('')}
          >
            {t.clear}
          </button>
        )}
      </section>

      <nav className="admin-market-tabs" role="tablist" aria-label={t.marketConfiguration}>
        {markets.map((market) => <button key={market.id} type="button" role="tab" aria-selected={selectedMarket===market.id} className={selectedMarket===market.id?'is-active':''} onClick={()=>setSelectedMarket(market.id)}>{market.name} · {market.currencyCode}</button>)}
      </nav>

      {failed ? (
        <section className="admin-applications-state" role="alert">
          <span className="admin-applications-state-icon">
            <Icon name="globe" />
          </span>
          <h2>{t.loadingError}</h2>
          <button
            className="secondary-button"
            type="button"
            onClick={() => router.refresh()}
          >
            {t.tryAgain}
          </button>
        </section>
      ) : visibleMarkets.length === 0 ? (
        <section className="admin-applications-state">
          <span className="admin-applications-state-icon">
            <Icon name="search" />
          </span>
          <h2>{t.noResults}</h2>
        </section>
      ) : (
        <section
          className="admin-markets-grid"
          aria-label={t.marketConfiguration}
        >
          {visibleMarkets.map((market) => (
            <article className="admin-market-card" key={market.id}>
              <header className="admin-market-head">
                <span className="admin-market-icon">
                  <Icon name="globe" />
                </span>
                <div className="admin-market-title">
                  <p className="eyebrow">{market.id}</p>
                  <h2>{market.name}</h2>
                </div>
                <span
                  className={`admin-market-state ${market.enabled ? 'is-enabled' : 'is-disabled'}`}
                >
                  <i aria-hidden="true" />
                  {market.enabled ? t.enabled : t.disabled}
                </span>
              </header>

              <dl className="admin-market-facts">
                <div>
                  <dt>{t.currency}</dt>
                  <dd>{market.currencyCode}</dd>
                </div>
                <div>
                  <dt>{t.timezone}</dt>
                  <dd>{market.timezoneName}</dd>
                </div>
              </dl>

              <section className="admin-market-cities">
                <div className="admin-market-section-heading">
                  <h3>{t.cityCoverage}</h3>
                  <span>{market.cities.length}</span>
                </div>
                {market.cities.length === 0 ? (
                  <p className="admin-markets-note">{t.noCities}</p>
                ) : (
                  <ul>
                    {market.cities.map((city) => (
                      <li key={city.id}>
                        <span className="admin-city-name">
                          <strong>{city.name}</strong>
                          <small>
                            {city.venueCount ?? '—'} {t.fieldsCount}
                          </small>
                        </span>
                        <button
                          className={`admin-city-state ${city.enabled ? 'is-enabled' : 'is-disabled'}`}
                          type="button"
                          onClick={() => setEditingCity(city)}
                          aria-label={`${t.manageAvailability}: ${city.name}`}
                        >
                          {city.enabled ? t.enabled : t.disabled}
                        </button>
                      </li>
                    ))}
                  </ul>
                )}
              </section>

              <section className="admin-market-policy-grid">
                <div>
                  <span>{t.pricing}</span>
                  <strong>{t.pricingUnavailable}</strong>
                  <small>{t.pricingHint}</small>
                </div>
                <div>
                  <span>{t.payments}</span>
                  <strong>{t.paymentsUnavailable}</strong>
                  <small>{t.paymentsHint}</small>
                </div>
              </section>
            </article>
          ))}
        </section>
      )}

      <aside className="admin-markets-governance">
        <span className="admin-markets-governance-icon">
          <Icon name="shield" />
        </span>
        <div>
          <strong>{t.controlsTitle}</strong>
          <p>{cityChangesAvailable ? t.controlsReadyBody : t.controlsBody}</p>
        </div>
        <span
          className={`admin-market-state ${cityChangesAvailable ? 'is-enabled' : 'is-disabled'}`}
        >
          {cityChangesAvailable ? t.controlsReady : t.changesAwaiting}
        </span>
      </aside>
      {result && ['saved', 'save_error', 'invalid'].includes(result) && (
        <p
          className={`admin-applications-feedback ${result === 'saved' ? 'is-success' : 'is-error'}`}
          role="status"
        >
          {result === 'saved'
            ? t.changeSaved
            : result === 'invalid'
              ? t.invalidReason
              : t.changeError}
        </p>
      )}
      {editingCity && (
        <div
          className="admin-applications-dialog-backdrop"
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) setEditingCity(null);
          }}
        >
          <section
            className="admin-applications-dialog admin-market-dialog"
            role="dialog"
            aria-modal="true"
            aria-labelledby="admin-city-dialog-title"
            onKeyDown={(event) => {
              if (event.key === 'Escape') setEditingCity(null);
            }}
          >
            <button
              className="admin-applications-dialog-close"
              type="button"
              aria-label={t.cancel}
              onClick={() => setEditingCity(null)}
            >
              <Icon name="close" />
            </button>
            <p className="eyebrow">{editingCity.marketId}</p>
            <h3 id="admin-city-dialog-title">
              {t.manageAvailability}: {editingCity.name}
            </h3>
            <dl className="admin-market-dialog-facts">
              <div>
                <dt>{t.currentStatus}</dt>
                <dd>{editingCity.enabled ? t.enabled : t.disabled}</dd>
              </div>
              <div>
                <dt>{t.requestedStatus}</dt>
                <dd>{editingCity.enabled ? t.disabled : t.enabled}</dd>
              </div>
            </dl>
            <p className="admin-market-dialog-effect">
              {editingCity.enabled ? t.disableEffect : t.enableEffect}
            </p>
            {!cityChangesAvailable ? (
              <p className="admin-markets-feedback" role="status">
                {t.controlsBody}
              </p>
            ) : (
              <form
                className="admin-city-change-form"
                action={setCityAvailability}
              >
                <input type="hidden" name="locale" value={locale} />
                <input type="hidden" name="cityId" value={editingCity.id} />
                <input
                  type="hidden"
                  name="enabled"
                  value={String(!editingCity.enabled)}
                />
                <label>
                  {t.reason}
                  <textarea
                    name="reason"
                    required
                    minLength={1}
                    maxLength={500}
                    placeholder={t.reasonHint}
                  />
                </label>
                <div className="admin-applications-dialog-actions">
                  <button
                    className="secondary-button"
                    type="button"
                    onClick={() => setEditingCity(null)}
                  >
                    {t.cancel}
                  </button>
                  <button className="primary-button" type="submit">
                    {t.saveChange}
                  </button>
                </div>
              </form>
            )}
          </section>
        </div>
      )}
    </main>
  );
}
