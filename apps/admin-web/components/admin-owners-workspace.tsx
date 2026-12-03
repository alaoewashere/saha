'use client';

import { useMemo, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import dialogStyles from './admin-application-details-drawer.module.css';
import styles from './owner-profile-drawer.module.css';

export type AdminOwnerRecord = {
  key: string;
  name: string;
  email: string;
  verifiedPhone: string;
  emailConfirmed: boolean;
  restricted: boolean;
  identityAvailable: boolean;
  accountCreatedAt: string | null;
  memberships: {
    id: string;
    venueId: string;
    cityId: string;
    venueName: string;
    marketId: string;
    cityName: string;
    publicationStatus: string;
    activeFrom: string;
    activeUntil: string | null;
    revokedAt: string | null;
    revokeReason: string | null;
  }[];
};

type FilterStatus =
  'all' | 'assigned' | 'active' | 'invited' | 'restricted' | 'unavailable';

const copy = {
  en: {
    title: 'Venue Owners',
    subtitle: 'Manage venue owners, account access, and field assignments.',
    refresh: 'Refresh',
    total: 'Owner accounts',
    assigned: 'With assigned fields',
    invited: 'Invitations pending',
    active: 'Active accounts',
    search: 'Search owners',
    searchHint: 'Name, email, phone, field or city',
    market: 'Market',
    city: 'City',
    account: 'Account status',
    sort: 'Sort',
    all: 'All',
    iraq: 'Iraq',
    turkey: 'Türkiye',
    newest: 'Newest assignment',
    oldest: 'Oldest assignment',
    activeLabel: 'Active',
    invitedLabel: 'Invitation pending',
    restrictedLabel: 'Restricted',
    unavailableLabel: 'Details unavailable',
    clear: 'Clear filters',
    matching: 'matching owners',
    nameUnavailable: 'Name unavailable',
    identityUnavailable:
      'Account identity is unavailable. Profile and assignment information are shown when available.',
    email: 'Email',
    phone: 'Verified phone',
    fields: 'Assigned fields',
    field: 'Field',
    marketLabel: 'Market',
    assignedOn: 'Assigned',
    accountCreated: 'Account created',
    history: 'Assignment history',
    current: 'Current assignment',
    former: 'Previous assignment',
    revoked: 'Access ended',
    revokeReason: 'Recorded reason',
    viewProfile: 'View profile',
    manageAssignment: 'Manage assignment',
    viewField: 'View field',
    transferNote:
      'Ownership changes must follow the approved, audited transfer process. Direct owner reassignment is not available here.',
    noHistory: 'No assignment history is available.',
    close: 'Close profile',
    empty: 'No venue-owner assignments match these filters.',
    none: 'No venue owners have been assigned yet.',
    error:
      'Owner information could not be loaded. Check the admin session and database connection.',
    profile: 'Owner profile',
    contactSection: 'Contact',
    fieldsOwned: 'Fields owned',
    ownership: 'Ownership',
    phoneLabel: 'Phone',
    currentlyAssigned: 'Currently assigned',
    previousAssignment: 'Previous assignment',
    noFieldAssigned: 'No field assigned yet',
    startTransfer: 'Start a transfer',
    suspendOwner: 'Suspend owner',
    transferUnavailable:
      'The ownership transfer workflow is not available yet. No changes were made.',
    suspensionUnavailable:
      'Owner suspension is not available yet. No changes were made.',
    openedOn: 'Opened',
    accessEnded: 'Access ended',
    recordedReason: 'Recorded reason',
    noEmail: 'Email unavailable',
    noPhone: 'No verified phone on file',
    noVerifiedPhone: 'No verified phone',
    detailsUnavailable: 'Account details unavailable',
  },
  tr: {
    title: 'Saha İşletmecileri',
    subtitle:
      'Saha işletmecilerini, hesap erişimini ve saha atamalarını yönetin.',
    refresh: 'Yenile',
    total: 'İşletmeci hesapları',
    assigned: 'Atanmış sahası olan',
    invited: 'Bekleyen davetler',
    active: 'Aktif hesaplar',
    search: 'İşletmecilerde ara',
    searchHint: 'Ad, e-posta, telefon, saha veya şehir',
    market: 'Pazar',
    city: 'Şehir',
    account: 'Hesap durumu',
    sort: 'Sırala',
    all: 'Tümü',
    iraq: 'Irak',
    turkey: 'Türkiye',
    newest: 'En yeni atama',
    oldest: 'En eski atama',
    activeLabel: 'Aktif',
    invitedLabel: 'Davet bekliyor',
    restrictedLabel: 'Kısıtlı',
    unavailableLabel: 'Bilgi yok',
    clear: 'Filtreleri temizle',
    matching: 'eşleşen işletmeci',
    nameUnavailable: 'Ad bilgisi yok',
    identityUnavailable:
      'Hesap kimliği kullanılamıyor. Profil ve atama bilgileri mevcutsa gösterilir.',
    email: 'E-posta',
    phone: 'Doğrulanmış telefon',
    fields: 'Atanan sahalar',
    field: 'Saha',
    marketLabel: 'Pazar',
    assignedOn: 'Atama',
    accountCreated: 'Hesap oluşturma',
    history: 'Atama geçmişi',
    current: 'Mevcut atama',
    former: 'Önceki atama',
    revoked: 'Erişim sona erdi',
    revokeReason: 'Kaydedilen gerekçe',
    viewProfile: 'Profili görüntüle',
    manageAssignment: 'Atamayı yönet',
    viewField: 'Sahayı görüntüle',
    transferNote:
      'İşletme değişiklikleri onaylı ve denetlenen devir sürecinden geçmelidir. Buradan doğrudan yeniden atama yapılamaz.',
    noHistory: 'Atama geçmişi bulunmuyor.',
    close: 'Profili kapat',
    empty: 'Bu filtrelerle eşleşen işletmeci ataması yok.',
    none: 'Henüz saha işletmecisi atanmamış.',
    error:
      'İşletmeci bilgileri yüklenemedi. Yönetici oturumunu ve veritabanı bağlantısını kontrol edin.',
    profile: 'İşletmeci profili',
    contactSection: 'İletişim',
    fieldsOwned: 'Sahip olunan sahalar',
    ownership: 'Sahiplik',
    phoneLabel: 'Telefon',
    currentlyAssigned: 'Şu anda atanmış',
    previousAssignment: 'Önceki atama',
    noFieldAssigned: 'Henüz saha atanmamış.',
    startTransfer: 'Devir başlat',
    suspendOwner: 'İşletmeciyi askıya al',
    transferUnavailable:
      'Sahiplik devri iş akışı henüz kullanılamıyor. Hiçbir değişiklik yapılmadı.',
    suspensionUnavailable:
      'İşletmeciyi askıya alma işlemi henüz kullanılamıyor. Hiçbir değişiklik yapılmadı.',
    openedOn: 'Açılış',
    accessEnded: 'Erişim sona erdi',
    recordedReason: 'Kaydedilen gerekçe',
    noEmail: 'E-posta bilgisi yok',
    noPhone: 'Dosyada doğrulanmış telefon yok',
    noVerifiedPhone: 'Doğrulanmış telefon yok',
    detailsUnavailable: 'Hesap bilgileri kullanılamıyor',
  },
  ar: {
    title: 'مالكو الملاعب',
    subtitle: 'إدارة المالكين وإمكانية الوصول وتعيينات الملاعب.',
    refresh: 'تحديث',
    total: 'حسابات المالكين',
    assigned: 'لديهم ملاعب معينة',
    invited: 'دعوات بانتظار القبول',
    active: 'حسابات نشطة',
    search: 'ابحث عن مالك',
    searchHint: 'الاسم أو البريد أو الهاتف أو الملعب أو المدينة',
    market: 'السوق',
    city: 'المدينة',
    account: 'حالة الحساب',
    sort: 'الترتيب',
    all: 'الكل',
    iraq: 'العراق',
    turkey: 'تركيا',
    newest: 'أحدث تعيين',
    oldest: 'أقدم تعيين',
    activeLabel: 'نشط',
    invitedLabel: 'الدعوة بانتظار القبول',
    restrictedLabel: 'مقيّد',
    unavailableLabel: 'التفاصيل غير متاحة',
    clear: 'مسح المرشحات',
    matching: 'مالك مطابق',
    nameUnavailable: 'الاسم غير متاح',
    identityUnavailable:
      'هوية الحساب غير متاحة. ستظهر معلومات الملف والتعيين عند توفرها.',
    email: 'البريد الإلكتروني',
    phone: 'الهاتف الموثق',
    fields: 'الملاعب المعينة',
    field: 'الملعب',
    marketLabel: 'السوق',
    assignedOn: 'تاريخ التعيين',
    accountCreated: 'إنشاء الحساب',
    history: 'سجل التعيينات',
    current: 'التعيين الحالي',
    former: 'تعيين سابق',
    revoked: 'انتهى الوصول',
    revokeReason: 'السبب المسجل',
    viewProfile: 'عرض الملف',
    manageAssignment: 'إدارة التعيين',
    viewField: 'عرض الملعب',
    transferNote:
      'يجب أن تتبع تغييرات الملكية عملية النقل المعتمدة والمسجلة. لا تتوفر إعادة التعيين المباشرة هنا.',
    noHistory: 'لا يتوفر سجل للتعيين.',
    close: 'إغلاق الملف',
    empty: 'لا توجد تعيينات تطابق هذه المرشحات.',
    none: 'لم يتم تعيين مالكي ملاعب بعد.',
    error:
      'تعذر تحميل معلومات المالكين. تحقق من جلسة المسؤول والاتصال بقاعدة البيانات.',
    profile: 'ملف المالك',
    contactSection: 'معلومات التواصل',
    fieldsOwned: 'الملاعب المملوكة',
    ownership: 'الملكية',
    phoneLabel: 'الهاتف',
    currentlyAssigned: 'معيّن حاليًا',
    previousAssignment: 'تعيين سابق',
    noFieldAssigned: 'لم يتم تعيين ملعب بعد.',
    startTransfer: 'بدء نقل الملكية',
    suspendOwner: 'تعليق المالك',
    transferUnavailable:
      'مسار نقل الملكية غير متاح بعد. لم يتم إجراء أي تغييرات.',
    suspensionUnavailable:
      'تعليق المالك غير متاح بعد. لم يتم إجراء أي تغييرات.',
    openedOn: 'تاريخ البدء',
    accessEnded: 'انتهى الوصول',
    recordedReason: 'السبب المسجل',
    noEmail: 'البريد الإلكتروني غير متاح',
    noPhone: 'لا يوجد هاتف موثق في الملف',
    noVerifiedPhone: 'لا يوجد هاتف موثق',
    detailsUnavailable: 'بيانات الحساب غير متاحة',
  },
} as const;

function Icon({
  type,
}: {
  type:
    | 'people'
    | 'field'
    | 'clock'
    | 'check'
    | 'search'
    | 'close'
    | 'pin'
    | 'contact'
    | 'globe'
    | 'shield'
    | 'info'
    | 'phoneOff'
    | 'external'
    | 'transfer'
    | 'pause'
    | 'pitch';
}) {
  const shape: Record<typeof type, ReactNode> = {
    people: (
      <>
        <circle cx="9" cy="8" r="3.5" />
        <path d="M2.5 20v-1.5A5.5 5.5 0 0 1 8 13h2a5.5 5.5 0 0 1 5.5 5.5V20M16 4.8a3.5 3.5 0 0 1 0 6.5m2 2.3a5.4 5.4 0 0 1 3.5 5.1V20" />
      </>
    ),
    field: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="2" />
        <path d="M12 4v16M3 12h3m12 0h3M12 8a4 4 0 0 1 0 8" />
      </>
    ),
    pitch: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="2" />
        <path d="M3 9h18M3 15h18M12 4v5m0 6v5" />
        <circle cx="12" cy="12" r="1.7" />
      </>
    ),
    clock: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 7v5l3 2" />
      </>
    ),
    check: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="m8 12 2.5 2.5L16 9" />
      </>
    ),
    search: (
      <>
        <circle cx="10.8" cy="10.8" r="6.8" />
        <path d="m16 16 5 5" />
      </>
    ),
    close: <path d="m6 6 12 12M18 6 6 18" />,
    pin: (
      <>
        <path d="M20 10c0 5-8 12-8 12S4 15 4 10a8 8 0 1 1 16 0Z" />
        <circle cx="12" cy="10" r="2.5" />
      </>
    ),
    contact: (
      <>
        <rect x="3" y="4" width="18" height="16" rx="2" />
        <circle cx="9" cy="10" r="2" />
        <path d="M6 16h12M15 8h3m-3 4h3" />
      </>
    ),
    globe: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M3 12h18M12 3a15 15 0 0 1 0 18M12 3a15 15 0 0 0 0 18" />
      </>
    ),
    shield: (
      <>
        <path d="M12 2 20 5v6c0 5-3.5 8.5-8 11-4.5-2.5-8-6-8-11V5l8-3Z" />
        <path d="m9 12 2 2 4-4" />
      </>
    ),
    info: (
      <>
        <circle cx="12" cy="12" r="9" />
        <path d="M12 11v5m0-8h.01" />
      </>
    ),
    phoneOff: (
      <>
        <path d="M10.7 13.3a16 16 0 0 0 3.4 2.6l1.3-1.3a2 2 0 0 1 2.1-.5 13 13 0 0 0 4 .7 2 2 0 0 1 2 2V20a2 2 0 0 1-2 2 19 19 0 0 1-8.6-3.1 19 19 0 0 1-6-6A19 19 0 0 1 4 4a2 2 0 0 1 2-2h3.5a2 2 0 0 1 2 2 13 13 0 0 0 .6 4 2 2 0 0 1-.4 2.1L10.7 13.3Z" />
        <path d="m22 2-6 6" />
      </>
    ),
    external: (
      <>
        <path d="M14 4h6v6m-11 5L20 4" />
        <path d="M18 13v5a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h5" />
      </>
    ),
    transfer: <path d="M4 7h14l-3-3m5 13H6l3 3" />,
    pause: (
      <>
        <rect x="6" y="4" width="4" height="16" rx="1" />
        <rect x="14" y="4" width="4" height="16" rx="1" />
      </>
    ),
  };
  return (
    <svg
      aria-hidden="true"
      viewBox="0 0 24 24"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.8"
      strokeLinecap="round"
      strokeLinejoin="round"
    >
      {shape[type]}
    </svg>
  );
}

function isActive(membership: AdminOwnerRecord['memberships'][number]) {
  return (
    !membership.revokedAt &&
    (!membership.activeUntil || Date.parse(membership.activeUntil) > Date.now())
  );
}

function initials(name: string, email: string) {
  const source = name.trim() || email.split('@')[0] || '';
  return (
    source
      .split(/[\s._-]+/)
      .filter(Boolean)
      .slice(0, 2)
      .map((part) => part[0]?.toLocaleUpperCase() ?? '')
      .join('') || '—'
  );
}

export default function AdminOwnersWorkspace({
  locale,
  owners,
  failed,
  identityUnavailable,
}: {
  locale: 'en' | 'tr' | 'ar';
  owners: AdminOwnerRecord[];
  failed: boolean;
  identityUnavailable: boolean;
}) {
  const t = copy[locale];
  const router = useRouter();
  const overlayRoot =
    typeof document === 'undefined'
      ? null
      : document.querySelector('.admin-v2') ?? document.body;
  const [search, setSearch] = useState('');
  const [market, setMarket] = useState('all');
  const [city, setCity] = useState('all');
  const [status, setStatus] = useState<FilterStatus>('all');
  const [sort, setSort] = useState<'newest' | 'oldest'>('newest');
  const [selected, setSelected] = useState<AdminOwnerRecord | null>(null);
  const [ownerActionNotice, setOwnerActionNotice] = useState<
    'transfer' | 'suspend' | null
  >(null);
  const cityOptions = useMemo(
    () =>
      [
        ...new Map(
          owners
            .flatMap((owner) => owner.memberships)
            .filter(
              (membership) =>
                market === 'all' || membership.marketId === market,
            )
            .map((membership) => [membership.cityId, membership.cityName]),
        ).entries(),
      ].filter(([, name]) => Boolean(name)),
    [owners, market],
  );
  const ownerStatus = (
    owner: AdminOwnerRecord,
  ): Exclude<FilterStatus, 'all'> =>
    owner.restricted
      ? 'restricted'
      : owner.identityAvailable && !owner.emailConfirmed
        ? 'invited'
        : owner.identityAvailable
          ? 'active'
          : 'unavailable';
  const filtered = useMemo(
    () =>
      owners
        .filter((owner) => {
          const assigned = owner.memberships.filter(isActive);
          const needle = search.trim().toLocaleLowerCase(locale);
          const text = [
            owner.name,
            owner.email,
            owner.verifiedPhone,
            ...owner.memberships.flatMap((membership) => [
              membership.venueName,
              membership.cityName,
            ]),
          ]
            .join(' ')
            .toLocaleLowerCase(locale);
          return (
            (!needle || text.includes(needle)) &&
            (market === 'all' ||
              assigned.some((membership) => membership.marketId === market)) &&
            (city === 'all' ||
              assigned.some((membership) => membership.cityId === city)) &&
            (status === 'all' ||
              (status === 'assigned'
                ? assigned.length > 0
                : ownerStatus(owner) === status))
          );
        })
        .sort((a, b) => {
          const dateA = Math.max(
            0,
            ...a.memberships
              .filter(isActive)
              .map((membership) => Date.parse(membership.activeFrom)),
          );
          const dateB = Math.max(
            0,
            ...b.memberships
              .filter(isActive)
              .map((membership) => Date.parse(membership.activeFrom)),
          );
          return sort === 'newest' ? dateB - dateA : dateA - dateB;
        }),
    [owners, search, market, city, status, sort, locale],
  );
  const pendingCount = owners.filter(
    (owner) =>
      owner.identityAvailable && !owner.emailConfirmed && !owner.restricted,
  ).length;
  const activeCount = owners.filter(
    (owner) =>
      owner.identityAvailable && owner.emailConfirmed && !owner.restricted,
  ).length;
  const pendingMetric = identityUnavailable ? null : pendingCount;
  const activeMetric = identityUnavailable ? null : activeCount;
  const clear = () => {
    setSearch('');
    setMarket('all');
    setCity('all');
    setStatus('all');
    setSort('newest');
  };
  const hasFilters = Boolean(
    search ||
    market !== 'all' ||
    city !== 'all' ||
    status !== 'all' ||
    sort !== 'newest',
  );
  const date = (value: string | null) =>
    value
      ? new Intl.DateTimeFormat(locale, { dateStyle: 'medium' }).format(
          new Date(value),
        )
      : '—';

  return (
    <main
      className="shell admin-entity-page admin-owner-page"
      dir={locale === 'ar' ? 'rtl' : 'ltr'}
    >
      <header className="admin-applications-heading admin-entity-heading">
        <div>
          <p className="eyebrow">SAHA · ADMIN</p>
          <h1>{t.title}</h1>
          <p>{t.subtitle}</p>
        </div>
        <button
          type="button"
          className="secondary-button admin-entity-refresh"
          onClick={() => router.refresh()}
        >
          <span aria-hidden="true">↻</span>
          {t.refresh}
        </button>
      </header>
      <section
        className="admin-applications-stats admin-entity-stats admin-owner-stats"
        aria-label={t.title}
      >
        {(
          [
            ['all', t.total, owners.length, 'people'],
            [
              'assigned',
              t.assigned,
              owners.filter((owner) => owner.memberships.some(isActive)).length,
              'field',
            ],
            ['invited', t.invited, pendingMetric, 'clock'],
            ['active', t.active, activeMetric, 'check'],
          ] as const
        ).map(([key, label, value, icon], index) => (
          <button
            type="button"
            key={`${key}-${index}`}
            className={`admin-applications-stat admin-entity-stat${status === key ? ' is-selected' : ''}`}
            onClick={() =>
              setStatus((current) => (current === key ? 'all' : key))
            }
            aria-pressed={status === key}
            disabled={value === null}
          >
            <span className="admin-applications-stat-icon">
              <Icon type={icon} />
            </span>
            <span className="admin-applications-stat-label">{label}</span>
            <strong>{value ?? '—'}</strong>
          </button>
        ))}
      </section>
      {identityUnavailable && (
        <p className="admin-applications-feedback" role="status">
          {t.identityUnavailable}
        </p>
      )}
      {failed ? (
        <section className="admin-applications-state" role="alert">
          <span className="admin-applications-state-icon">
            <Icon type="people" />
          </span>
          <h2>{t.error}</h2>
        </section>
      ) : (
        <>
          <section
            className="admin-applications-toolbar admin-entity-toolbar admin-owner-toolbar"
            aria-label={`${t.title} filters`}
          >
            <label className="admin-applications-search">
              <Icon type="search" />
              <span className="sr-only">{t.search}</span>
              <input
                type="search"
                value={search}
                onChange={(event) => setSearch(event.target.value)}
                placeholder={t.searchHint}
              />
            </label>
            <label>
              {t.market}
              <select
                value={market}
                onChange={(event) => {
                  setMarket(event.target.value);
                  setCity('all');
                }}
              >
                <option value="all">{t.all}</option>
                <option value="IQ">{t.iraq}</option>
                <option value="TR">{t.turkey}</option>
              </select>
            </label>
            <label>
              {t.city}
              <select
                value={city}
                onChange={(event) => setCity(event.target.value)}
              >
                <option value="all">{t.all}</option>
                {cityOptions.map(([id, name]) => (
                  <option value={id} key={id}>
                    {name}
                  </option>
                ))}
              </select>
            </label>
            <label>
              {t.account}
              <select
                value={status}
                onChange={(event) =>
                  setStatus(event.target.value as FilterStatus)
                }
              >
                <option value="all">{t.all}</option>
                <option value="active">{t.activeLabel}</option>
                <option value="invited">{t.invitedLabel}</option>
                <option value="restricted">{t.restrictedLabel}</option>
                <option value="unavailable">{t.unavailableLabel}</option>
              </select>
            </label>
            <label>
              {t.sort}
              <select
                value={sort}
                onChange={(event) =>
                  setSort(event.target.value as 'newest' | 'oldest')
                }
              >
                <option value="newest">{t.newest}</option>
                <option value="oldest">{t.oldest}</option>
              </select>
            </label>
            {hasFilters && (
              <button
                type="button"
                className="admin-applications-clear"
                onClick={clear}
              >
                {t.clear}
              </button>
            )}
          </section>
          <div className="admin-applications-results-row">
            <p>
              <strong>{filtered.length}</strong> {t.matching}
            </p>
          </div>
          {filtered.length ? (
            <section
              className="admin-applications-list admin-entity-grid admin-owner-grid"
              aria-live="polite"
            >
              {filtered.map((owner, index) => {
                const activeMemberships = owner.memberships.filter(isActive);
                const primaryVenue = activeMemberships[0];
                const label = ownerStatus(owner);
                const labelText =
                  label === 'active'
                    ? t.activeLabel
                    : label === 'invited'
                      ? t.invitedLabel
                      : label === 'restricted'
                        ? t.restrictedLabel
                        : t.unavailableLabel;
                return (
                  <article
                    className="admin-application-card admin-owner-card"
                    key={owner.key}
                    style={{ animationDelay: `${Math.min(index * 35, 210)}ms` }}
                    role="button"
                    tabIndex={0}
                    onClick={() => setSelected(owner)}
                    onKeyDown={(event) => {
                      if (event.target !== event.currentTarget) return;
                      if (event.key === 'Enter' || event.key === ' ') {
                        event.preventDefault();
                        setSelected(owner);
                      }
                    }}
                  >
                    <div className="admin-owner-card-top">
                      <span className="admin-owner-avatar" aria-hidden="true">
                        {initials(owner.name, owner.email)}
                      </span>
                      <span
                        className="status-pill admin-entity-status"
                        data-status={label}
                      >
                        <i aria-hidden="true" />
                        {labelText}
                      </span>
                    </div>
                    <div className="admin-owner-name">
                      <h2>{owner.name || owner.email || t.nameUnavailable}</h2>
                      {owner.name && owner.email && <p>{owner.email}</p>}
                    </div>
                    <div className="admin-owner-contact">
                      <span>
                        {owner.identityAvailable
                          ? owner.verifiedPhone || t.noPhone
                          : t.detailsUnavailable}
                      </span>
                    </div>
                    <div className="admin-owner-assignment">
                      <span>{t.fields}</span>
                      <strong>
                        {activeMemberships.length
                          ? activeMemberships
                              .map((membership) => membership.venueName)
                              .join(', ')
                          : '—'}
                      </strong>
                      {primaryVenue && (
                        <small>
                          <Icon type="pin" />
                          {[
                            primaryVenue.cityName,
                            primaryVenue.marketId === 'IQ' ? t.iraq : t.turkey,
                          ]
                            .filter(Boolean)
                            .join(' · ')}
                        </small>
                      )}
                    </div>
                    <div className="admin-owner-card-footer">
                      <button
                        type="button"
                        className="secondary-button"
                        onClick={() => setSelected(owner)}
                      >
                        {t.viewProfile}
                      </button>
                      {primaryVenue && (
                        <Link
                          className="admin-entity-text-link"
                          href={`/${locale}/admin/venues/${primaryVenue.venueId}`}
                        >
                          {t.viewField}
                        </Link>
                      )}
                    </div>
                  </article>
                );
              })}
            </section>
          ) : (
            <section className="admin-applications-state">
              <span className="admin-applications-state-icon">
                <Icon type="people" />
              </span>
              <h2>{owners.length ? t.empty : t.none}</h2>
              {hasFilters && (
                <button
                  className="secondary-button"
                  type="button"
                  onClick={clear}
                >
                  {t.clear}
                </button>
              )}
            </section>
          )}
        </>
      )}

      {selected && overlayRoot && createPortal(
        <div
          className={dialogStyles.backdrop}
          onMouseDown={(event) => {
            if (event.target === event.currentTarget) {
              setSelected(null);
              setOwnerActionNotice(null);
            }
          }}
        >
          <aside
            className={`${dialogStyles.panel} ${styles.panel}`}
            role="dialog"
            aria-modal="true"
            aria-labelledby="owner-profile-title"
            dir={locale === 'ar' ? 'rtl' : 'ltr'}
          >
            <header className={dialogStyles.header}>
              <div className={dialogStyles.headerTop}>
                <p className={dialogStyles.eyebrow}>{t.profile}</p>
                <button
                  type="button"
                  className={dialogStyles.closeButton}
                  onClick={() => {
                    setSelected(null);
                    setOwnerActionNotice(null);
                  }}
                  aria-label={t.close}
                >
                  <Icon type="close" />
                </button>
              </div>
              <div className={dialogStyles.hero}>
                <span className={styles.avatar} aria-hidden="true">
                  {initials(selected.name, selected.email)}
                </span>
                <div className={dialogStyles.heroContent}>
                  <h2 id="owner-profile-title">
                    {selected.name || selected.email || t.nameUnavailable}
                  </h2>
                  {selected.identityAvailable && !selected.verifiedPhone && (
                    <span className={styles.phoneStatus}>
                      <Icon type="phoneOff" />
                      {t.noVerifiedPhone}
                    </span>
                  )}
                </div>
              </div>
            </header>
            <div className={`${dialogStyles.scrollArea} ${styles.content}`}>
              <section className={`${dialogStyles.card} ${styles.card}`}>
                <h3 className={dialogStyles.cardHeading}>
                  <span className={dialogStyles.headingIcon}>
                    <Icon type="contact" />
                  </span>
                  {t.contactSection}
                </h3>
                <dl className={`${dialogStyles.detailsGrid} ${styles.contactRows}`}>
                  <div>
                    <dt>{t.email}</dt>
                    <dd dir="auto">
                      {selected.identityAvailable
                        ? selected.email || t.noEmail
                        : t.detailsUnavailable}
                    </dd>
                  </div>
                  <div>
                    <dt>{t.phoneLabel}</dt>
                    <dd dir="auto">
                      {selected.identityAvailable
                        ? selected.verifiedPhone || t.noPhone
                        : t.detailsUnavailable}
                    </dd>
                  </div>
                  <div>
                    <dt>{t.accountCreated}</dt>
                    <dd>{date(selected.accountCreatedAt)}</dd>
                  </div>
                </dl>
              </section>

              <section className={`${dialogStyles.card} ${styles.card}`}>
                <h3 className={dialogStyles.cardHeading}>
                  <span className={dialogStyles.headingIcon}>
                    <Icon type="pitch" />
                  </span>
                  {t.fieldsOwned}
                </h3>
                {selected.memberships.length ? (
                  <div className={styles.fieldList}>
                    {selected.memberships.map((membership) => {
                      const active = isActive(membership);
                      return (
                        <article className={styles.fieldCard} key={membership.id}>
                          <div className={styles.fieldCopy}>
                            <h4>{membership.venueName}</h4>
                            <p className={styles.location}>
                              {[
                                membership.cityName,
                                membership.marketId === 'IQ'
                                  ? t.iraq
                                  : t.turkey,
                              ]
                                .filter(Boolean)
                                .join(' · ')}
                            </p>
                            <p className={`${styles.assignment} ${active ? styles.current : ''}`}>
                              <span aria-hidden="true" />
                              {active
                                ? t.currentlyAssigned
                                : t.previousAssignment}{' '}
                              · {date(membership.activeFrom)}
                            </p>
                            {membership.revokedAt && (
                              <p className={styles.fieldMeta}>
                                {t.accessEnded}: {date(membership.revokedAt)}
                              </p>
                            )}
                            {membership.revokeReason && (
                              <p className={styles.fieldMeta}>
                                {t.recordedReason}: {membership.revokeReason}
                              </p>
                            )}
                          </div>
                          <Link
                            className={styles.viewField}
                            href={`/${locale}/admin/venues/${membership.venueId}`}
                          >
                            <Icon type="external" />
                            {t.viewField}
                          </Link>
                        </article>
                      );
                    })}
                  </div>
                ) : (
                  <p className={styles.empty}>{t.noFieldAssigned}</p>
                )}
              </section>

              <section className={`${dialogStyles.card} ${styles.card}`}>
                <h3 className={dialogStyles.cardHeading}>
                  <span className={dialogStyles.headingIcon}>
                    <Icon type="shield" />
                  </span>
                  {t.ownership}
                </h3>
                <div className={styles.notice}>
                  <Icon type="info" />
                  <p>{t.transferNote}</p>
                </div>
                <div className={styles.actions}>
                  <button
                    type="button"
                    className={styles.action}
                    onClick={() => setOwnerActionNotice('transfer')}
                  >
                    <Icon type="transfer" />
                    {t.startTransfer}
                  </button>
                  <button
                    type="button"
                    className={`${styles.action} ${styles.danger}`}
                    onClick={() => setOwnerActionNotice('suspend')}
                  >
                    <Icon type="pause" />
                    {t.suspendOwner}
                  </button>
                </div>
                {ownerActionNotice && (
                  <p className={styles.actionNotice} role="status" aria-live="polite">
                    <Icon type="info" />
                    {ownerActionNotice === 'transfer'
                      ? t.transferUnavailable
                      : t.suspensionUnavailable}
                  </p>
                )}
              </section>
            </div>
          </aside>
        </div>,
        overlayRoot,
      )}
    </main>
  );
}
