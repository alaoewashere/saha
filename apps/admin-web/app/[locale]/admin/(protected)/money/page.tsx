import Link from 'next/link';
import { isLocale } from '@saha/localization';
import { notFound } from 'next/navigation';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { reviewSubscriptionPayment } from '../actions';
import { AdminActionForm } from '../../../../../components/admin-action-form';

const copy = {
  en: {
    title: 'Subscriptions', payments: 'Payments', description: 'Subscriptions and the payments owners send to SAHA.',
    pending: 'Payment proofs waiting for review', history: 'Payment history', all: 'All proofs',
    subscriptions: 'Field subscriptions', fields: 'Fields with a subscription', trial: 'Free trial', paid: 'Paid',
    grace: 'Grace period', restricted: 'Restricted', noProofs: 'No subscription payment proofs are available.',
    unavailable: 'Subscription data could not be loaded from the admin service.',
    fundsQuestion: 'Did the money arrive in SAHA’s account?', received: 'Amount received', reason: 'Why? (required, saved in the history)',
    howChecked: 'How did you check the bank transfer?', confirm: 'Confirm payment', reject: 'Ask the owner to send a new proof',
    amountHelp: 'Enter dinars for IQD or lira with up to two decimals for TRY.', openProof: 'Open private payment proof',
    evidenceUnavailable: 'The private proof could not be opened, so review actions are disabled.',
    accepted: 'Payment confirmed and subscription updated.', rejected: 'Proof rejected. The owner can submit another proof.',
    mismatch: 'The received amount did not match. The proof was flagged; the subscription was not extended.',
    decisionError: 'The payment could not be reviewed. Refresh and check its current status.', invalid: 'Add a reason, confirm the funds arrived, and enter the amount received.',
    status: 'Status', submitted: 'Submitted', expected: 'Expected', toCheck: 'To check', review: 'Review this payment', noFields: 'No field subscription records are available.',
    openField: 'Open field', extendTrial: 'Give 7 extra days', extensionReason: 'Why? (required, saved in the activity log)',
    extensionHint: 'Explain why this trial needs extra time.', owner: 'Owner', market: 'Market', termEnd: 'Trial ends',
    daysLeft: (count: string) => `${count} day${count === '1' ? '' : 's'} left`,
    loadingText: 'Saving…',
    lifecycle: { pending_activation: 'Not started', scheduled: 'Scheduled', trial_active: 'Free trial', active_paid: 'Paid', grace: 'Grace period', expired_restricted: 'Restricted', archived: 'Archived' },
    proofStates: { accepted: 'Accepted', rejected: 'Rejected', amount_mismatch: 'Amount mismatch' },
  },
  tr: {
    title: 'Abonelikler', payments: 'Ödemeler', description: 'Abonelikler ve saha sahiplerinin SAHA’ya gönderdiği ödemeler.',
    pending: 'İncelenecek ödeme kanıtları', history: 'Ödeme geçmişi', all: 'Tüm kanıtlar',
    subscriptions: 'Saha abonelikleri', fields: 'Aboneliği olan sahalar', trial: 'Ücretsiz deneme', paid: 'Ücretli',
    grace: 'Ek süre', restricted: 'Kısıtlı', noProofs: 'Abonelik ödeme kanıtı bulunmuyor.',
    unavailable: 'Abonelik verileri yönetim hizmetinden alınamadı.',
    fundsQuestion: 'Para SAHA hesabına ulaştı mı?', received: 'Ulaşan tutar', reason: 'Neden? (zorunlu, geçmişe kaydedilir)',
    howChecked: 'Banka transferini nasıl kontrol ettiniz?', confirm: 'Ödemeyi onayla', reject: 'Yeni kanıt iste',
    amountHelp: 'IQD için dinar, TRY için en fazla iki ondalık basamak girin.', openProof: 'Özel ödeme kanıtını aç',
    evidenceUnavailable: 'Özel kanıt açılamadı; bu nedenle inceleme işlemleri devre dışı.',
    accepted: 'Ödeme onaylandı ve abonelik güncellendi.', rejected: 'Kanıt reddedildi. Saha sahibi yeni kanıt gönderebilir.',
    mismatch: 'Ulaşan tutar beklenen tutarla eşleşmedi. Kanıt işaretlendi; abonelik uzatılmadı.',
    decisionError: 'Ödeme incelenemedi. Yenileyip güncel durumunu kontrol edin.', invalid: 'Gerekçe girin, paranın ulaştığını doğrulayın ve ulaşan tutarı yazın.',
    status: 'Durum', submitted: 'Gönderildi', expected: 'Beklenen', toCheck: 'İncelenecek', review: 'Ödemeyi incele', noFields: 'Saha aboneliği kaydı bulunmuyor.',
    openField: 'Sahayı aç', extendTrial: '7 gün ekle', extensionReason: 'Neden? (zorunlu, işlem geçmişine kaydedilir)',
    extensionHint: 'Bu deneme için neden ek süre gerektiğini açıklayın.', owner: 'Saha sahibi', market: 'Pazar', termEnd: 'Deneme bitişi',
    daysLeft: (count: string) => `${count} gün kaldı`,
    loadingText: 'Kaydediliyor…',
    lifecycle: { pending_activation: 'Başlamadı', scheduled: 'Planlandı', trial_active: 'Ücretsiz deneme', active_paid: 'Ücretli', grace: 'Ek süre', expired_restricted: 'Kısıtlı', archived: 'Arşivlendi' },
    proofStates: { accepted: 'Onaylandı', rejected: 'Reddedildi', amount_mismatch: 'Tutar uyuşmazlığı' },
  },
  ar: {
    title: 'الاشتراكات', payments: 'المدفوعات', description: 'الاشتراكات والمدفوعات التي يرسلها أصحاب الملاعب إلى ساحة.',
    pending: 'إثباتات الدفع بانتظار المراجعة', history: 'سجل المدفوعات', all: 'كل الإثباتات',
    subscriptions: 'اشتراكات الملاعب', fields: 'الملاعب ذات الاشتراك', trial: 'تجربة مجانية', paid: 'مدفوع',
    grace: 'فترة سماح', restricted: 'مقيّد', noProofs: 'لا تتوفر إثباتات دفع الاشتراك.',
    unavailable: 'تعذر تحميل بيانات الاشتراك من خدمة الإدارة.',
    fundsQuestion: 'هل وصل المال إلى حساب ساحة؟', received: 'المبلغ المستلم', reason: 'السبب (مطلوب ويُحفظ في السجل)',
    howChecked: 'كيف تحققت من التحويل البنكي؟', confirm: 'تأكيد الدفع', reject: 'اطلب إثباتًا جديدًا من المالك',
    amountHelp: 'أدخل الدنانير لـ IQD أو الليرة مع منزلتين عشريتين كحد أقصى لـ TRY.', openProof: 'افتح إثبات الدفع الخاص',
    evidenceUnavailable: 'تعذر فتح الإثبات الخاص، لذا تم تعطيل إجراءات المراجعة.',
    accepted: 'تم تأكيد الدفع وتحديث الاشتراك.', rejected: 'رُفض الإثبات. يمكن للمالك إرسال إثبات آخر.',
    mismatch: 'المبلغ المستلم غير مطابق. تم وضع علامة على الإثبات ولم يُمدد الاشتراك.',
    decisionError: 'تعذرت مراجعة الدفع. حدّث الصفحة وتحقق من حالته الحالية.', invalid: 'أدخل السبب، وأكد وصول المبلغ، ثم أدخل قيمته.',
    status: 'الحالة', submitted: 'أُرسل', expected: 'المتوقع', toCheck: 'للمراجعة', review: 'مراجعة هذا الدفع', noFields: 'لا تتوفر سجلات اشتراك للملاعب.',
    openField: 'افتح الملعب', extendTrial: 'إضافة 7 أيام', extensionReason: 'السبب (مطلوب ويُحفظ في سجل النشاط)',
    extensionHint: 'اشرح سبب الحاجة إلى تمديد هذه التجربة.', owner: 'المالك', market: 'السوق', termEnd: 'نهاية التجربة',
    daysLeft: (count: string) => `تبقى ${count} يومًا`,
    loadingText: 'جارٍ الحفظ…',
    lifecycle: { pending_activation: 'لم يبدأ', scheduled: 'مجدول', trial_active: 'تجربة مجانية', active_paid: 'مدفوع', grace: 'فترة سماح', expired_restricted: 'مقيّد', archived: 'مؤرشف' },
    proofStates: { accepted: 'مقبول', rejected: 'مرفوض', amount_mismatch: 'اختلاف المبلغ' },
  },
} as const;

type Proof = {
  proof_id: string; venue_id: string; venue_name: string; submitted_by: string; storage_path: string;
  expected_amount_minor: number | string; currency_code: 'IQD' | 'TRY'; status: string; created_at: string;
};
type Subscription = {
  venue_id: string; venue_name: string; owner_user_id: string | null; owner_name: string | null; market_id: string;
  monthly_price_minor: number | string; currency_code: 'IQD' | 'TRY'; lifecycle_status: string;
  trial_started_at: string | null; term_end_at: string | null;
};

function amount(value: number | string, currency: string, locale: string) {
  const minor = Number(value);
  const major = currency === 'TRY' ? minor / 100 : minor;
  return new Intl.NumberFormat(locale, { style: 'currency', currency, maximumFractionDigits: currency === 'TRY' ? 2 : 0 }).format(major);
}

function date(value: string, locale: string) {
  return new Intl.DateTimeFormat(locale, { dateStyle: 'medium', timeStyle: 'short' }).format(new Date(value));
}

export default async function AdminMoneyPage({
  params,
  searchParams,
}: {
  params: Promise<{ locale: string }>;
  searchParams: Promise<{ tab?: string; result?: string }>;
}) {
  const { locale: rawLocale } = await params;
  if (!isLocale(rawLocale)) notFound();
  const locale = rawLocale as 'en' | 'tr' | 'ar';
  const t = copy[locale];
  const query = await searchParams;
  const tab = query.tab === 'payments' ? 'payments' : 'subscriptions';
  const client = await createSupabaseServerClient();
  const [proofResult, subscriptionResult] = await Promise.all([
    client.rpc('admin_list_subscription_payment_proofs'),
    client.rpc('admin_list_subscriptions'),
  ]);
  const proofs = (proofResult.data ?? []) as Proof[];
  const subscriptions = (subscriptionResult.data ?? []) as Subscription[];
  const paths = [...new Set(proofs.filter((proof) => proof.status === 'pending').map((proof) => proof.storage_path))];
  const signedResult = paths.length
    ? await client.storage.from('subscription-proofs').createSignedUrls(paths, 600)
    : { data: [], error: null };
  const proofUrlByPath = new Map((signedResult.data ?? []).flatMap((item) => item.signedUrl ? [[item.path, item.signedUrl] as const] : []));
  const resultMessage = query.result === 'accepted' ? t.accepted
    : query.result === 'rejected' ? t.rejected
      : query.result === 'amount_mismatch' ? t.mismatch
        : query.result === 'invalid' ? t.invalid
          : query.result ? t.decisionError : '';
  const subscriptionFailed = Boolean(subscriptionResult.error);
  const proofFailed = Boolean(proofResult.error);
  const pending = proofs.filter((proof) => proof.status === 'pending');
  const counts = {
    all: subscriptions.length,
    trial: subscriptions.filter((item) => item.lifecycle_status === 'trial_active').length,
    paid: subscriptions.filter((item) => item.lifecycle_status === 'active_paid').length,
    grace: subscriptions.filter((item) => item.lifecycle_status === 'grace').length,
    restricted: subscriptions.filter((item) => item.lifecycle_status === 'expired_restricted').length,
  };
  // Snapshot request time once so every trial row uses the same remaining-day count.
  // eslint-disable-next-line react-hooks/purity -- This is a server-rendered request-time status.
  const requestNow = Date.now();

  return (
    <main className="shell admin-money-page" dir={locale === 'ar' ? 'rtl' : 'ltr'}>
      <div className="admin-workspace-tabs" role="tablist" aria-label={t.title}>
        <Link className={tab === 'subscriptions' ? 'is-active' : ''} href={`/${locale}/admin/money?tab=subscriptions`} role="tab" aria-selected={tab === 'subscriptions'}>{t.title}</Link>
        <Link className={tab === 'payments' ? 'is-active' : ''} href={`/${locale}/admin/money?tab=payments`} role="tab" aria-selected={tab === 'payments'}>{t.payments}{pending.length > 0 ? ` · ${pending.length}` : ''}</Link>
      </div>
      {resultMessage && <p className="admin-state-panel" role="status">{resultMessage}</p>}
      {tab === 'subscriptions' ? (
        <>
          <div className="admin-metric-grid">
            {[
              [t.fields, counts.all], [t.trial, counts.trial], [t.paid, counts.paid],
              [t.grace, counts.grace], [t.restricted, counts.restricted], [t.pending, proofFailed ? '—' : pending.length],
            ].map(([label, value]) => <article className="admin-metric-card" key={label}><span>{label}</span><strong>{subscriptionFailed && label !== t.pending ? '—' : value}</strong></article>)}
          </div>
          <section className="admin-workspace-card">
            <h2>{t.subscriptions}</h2>
            {subscriptionFailed ? <p>{t.unavailable}</p> : subscriptions.length === 0 ? <p>{t.noFields}</p> : (
              <div className="admin-data-list">
                {subscriptions.map((subscription) => {
                  const status = t.lifecycle[subscription.lifecycle_status as keyof typeof t.lifecycle] ?? subscription.lifecycle_status;
                  const daysRemaining = subscription.lifecycle_status === 'trial_active' && subscription.term_end_at
                    ? Math.max(0, Math.ceil((new Date(subscription.term_end_at).getTime() - requestNow) / 86_400_000))
                    : null;
                  const statusLabel = daysRemaining === null ? status : `${status} · ${t.daysLeft(new Intl.NumberFormat(locale).format(daysRemaining))}`;
                  return <details className="admin-reference-record" key={subscription.venue_id}>
                    <summary className="admin-reference-summary">
                      <div><strong>{subscription.venue_name}</strong></div>
                      <div><p>{subscription.owner_name ?? '—'} · {amount(subscription.monthly_price_minor, subscription.currency_code, locale)}</p></div>
                      <div><span className={`admin-status-pill${['trial_active','active_paid'].includes(subscription.lifecycle_status)?' is-good':''}`}>{statusLabel}</span></div>
                    </summary>
                    <div className="admin-reference-detail">
                      <p>{t.market}: {subscription.market_id} · {subscription.currency_code}</p>
                      {subscription.lifecycle_status === 'trial_active' && subscription.term_end_at && <p>{t.termEnd}: {date(subscription.term_end_at, locale)}</p>}
                      <Link className="admin-inline-link" href={`/${locale}/admin/venues/${subscription.venue_id}`}>{t.openField}</Link>
                      {subscription.lifecycle_status === 'trial_active' && <AdminActionForm compact rpc="admin_extend_trial" args={{p_venue_id: subscription.venue_id}}
                        reasonLabel={t.extensionReason} reasonPlaceholder={t.extensionHint} errorText={t.decisionError} loadingText={t.loadingText}
                        choices={[{label:t.extendTrial,args:{}}]}/>}
                    </div>
                  </details>;
                })}
              </div>
            )}
          </section>
        </>
      ) : (
        <>
          <section className="admin-workspace-card admin-payment-proof-list">
            {proofFailed ? <p role="status">{t.unavailable}</p> : pending.length === 0 ? <p>{t.noProofs}</p> : (
              <div className="admin-data-list">
                {pending.map((proof) => {
                  const url = proofUrlByPath.get(proof.storage_path);
                  return <details className="admin-reference-record" key={proof.proof_id}>
                    <summary className="admin-reference-summary">
                      <div><strong>{proof.venue_name}</strong></div>
                      <div><p>{amount(proof.expected_amount_minor, proof.currency_code, locale)} · {date(proof.created_at, locale)}</p></div>
                      <div><span className="admin-status-pill">{t.toCheck}</span></div>
                    </summary>
                    <div className="admin-reference-detail">
                    {url && <p><a className="admin-proof-preview" href={url} target="_blank" rel="noreferrer">{t.openProof}</a></p>}
                    {!url && <p role="status">{t.evidenceUnavailable}</p>}
                    <h3>{t.review}</h3>
                    <p>{t.fundsQuestion}</p>
                    {url && <form action={reviewSubscriptionPayment}>
                      <input type="hidden" name="locale" value={locale} />
                      <input type="hidden" name="proofId" value={proof.proof_id} />
                      <input type="hidden" name="currency" value={proof.currency_code} />
                      <label>{t.received}<input name="receivedAmount" required inputMode="decimal" dir="ltr" placeholder={proof.currency_code === 'TRY' ? '1250.00' : '30000'} /></label>
                      <p>{t.amountHelp}</p>
                      <label>{t.howChecked}<textarea name="reason" required maxLength={500} /></label>
                      <label><span><input name="confirmedFunds" type="checkbox" required /> {t.fundsQuestion}</span></label>
                      <div><button className="admin-primary-action" name="decision" value="approve">{t.confirm}</button></div>
                    </form>}
                    {url && <form action={reviewSubscriptionPayment}>
                      <input type="hidden" name="locale" value={locale} />
                      <input type="hidden" name="proofId" value={proof.proof_id} />
                      <input type="hidden" name="currency" value={proof.currency_code} />
                      <label>{t.reason}<textarea name="reason" required maxLength={500} /></label>
                      <div><button className="admin-secondary-action" name="decision" value="reject">{t.reject}</button></div>
                    </form>}
                    </div>
                  </details>;
                })}
              </div>
            )}
          </section>
          {proofs.some((proof) => proof.status !== 'pending') && <section className="admin-workspace-card">
            <h2>{t.history}</h2>
            {proofFailed ? <p>{t.unavailable}</p> : (
              <div className="admin-data-list">
                {proofs.filter((proof) => proof.status !== 'pending').map((proof) => <div className="admin-data-row" key={proof.proof_id}>
                  <strong>{proof.venue_name}</strong><p>{amount(proof.expected_amount_minor, proof.currency_code, locale)} · {date(proof.created_at, locale)}</p><span className="admin-data-meta">{t.status}: {t.proofStates[proof.status as keyof typeof t.proofStates] ?? proof.status}</span>
                </div>)}
              </div>
            )}
          </section>}
        </>
      )}
    </main>
  );
}
