import Link from 'next/link';
import { notFound, redirect } from 'next/navigation';
import { isLocale } from '@saha/localization';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';

const copy = {
  en: {
    title: 'Your application is in review',
    intro: 'We’ll let you know when the SAHA team has reviewed your field.',
    submitted: 'Application submitted',
    review: 'Under review',
    decision: 'Decision',
    done: 'You’ll see the result here.',
    rejected: 'Your application was not approved',
    reason: 'Review note',
    edit: 'Edit and resubmit',
    resume: 'Continue your application',
    empty: 'No application was found.',
    login: 'Sign in to check your application.',
    approvedTitle: 'Your field has been approved',
    approvedIntro:
      'The application is approved. Dashboard access will appear here as soon as the venue is linked to your owner account.',
    service: 'We could not check your application right now. Please try again.',
  },
  tr: {
    title: 'Başvurunuz inceleniyor',
    intro: 'SAHA ekibi sahanızı incelediğinde size haber vereceğiz.',
    submitted: 'Başvuru gönderildi',
    review: 'İnceleniyor',
    decision: 'Karar',
    done: 'Sonucu burada görebilirsiniz.',
    rejected: 'Başvurunuz onaylanmadı',
    reason: 'İnceleme notu',
    edit: 'Düzenle ve yeniden gönder',
    resume: 'Başvurunuza devam edin',
    empty: 'Başvuru bulunamadı.',
    login: 'Başvurunuzu görmek için giriş yapın.',
    approvedTitle: 'Sahanız onaylandı',
    approvedIntro:
      'Başvurunuz onaylandı. Saha işletmeci hesabınıza bağlandığında panel erişiminiz burada açılacak.',
    service: 'Başvurunuz şu anda kontrol edilemiyor. Lütfen tekrar deneyin.',
  },
  ar: {
    title: 'طلبك قيد المراجعة',
    intro: 'سنخبرك عندما ينتهي فريق SAHA من مراجعة ملعبك.',
    submitted: 'تم إرسال الطلب',
    review: 'قيد المراجعة',
    decision: 'القرار',
    done: 'ستظهر النتيجة هنا.',
    rejected: 'لم تتم الموافقة على طلبك',
    reason: 'ملاحظة المراجعة',
    edit: 'تعديل الطلب وإعادة إرساله',
    resume: 'متابعة الطلب',
    empty: 'لم يتم العثور على طلب.',
    login: 'سجّل الدخول لمتابعة طلبك.',
    approvedTitle: 'تمت الموافقة على ملعبك',
    approvedIntro:
      'تمت الموافقة على الطلب. ستظهر إمكانية الدخول إلى لوحة التحكم هنا بعد ربط الملعب بحسابك.',
    service: 'تعذر التحقق من طلبك الآن. يرجى المحاولة مرة أخرى.',
  },
} as const;

export default async function OnboardingStatus({
  params,
}: {
  params: Promise<{ locale: string }>;
}) {
  const { locale: raw } = await params;
  if (!isLocale(raw)) notFound();
  const locale = raw as keyof typeof copy;
  const t = copy[locale];
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
  } = await supabase.auth.getUser();
  if (!user) redirect(`/${locale}/login?next=/${locale}/onboarding/status`);
  if (user.is_anonymous) redirect(`/${locale}/login`);
  const { error: sessionError } = await supabase.rpc('touch_current_session');
  if (sessionError)
    return (
      <main className="onb-status" role="alert">
        <h1>{t.service}</h1>
      </main>
    );

  const { data: app, error } = await supabase
    .from('venue_applications')
    .select('display_name,status,review_reason,market_id,created_at')
    .eq('applicant_user_id', user.id)
    .order('created_at', { ascending: false })
    .limit(1)
    .maybeSingle();
  if (error)
    return (
      <main className="onb-status" role="alert">
        <h1>{t.service}</h1>
      </main>
    );
  if (!app)
    return (
      <main className="onb-status">
        <h1>{t.empty}</h1>
        <Link href={`/${locale}/onboarding`}>{t.resume}</Link>
      </main>
    );

  if (app.status === 'changes_requested')
    redirect(`/${locale}/onboarding`);

  if (app.status === 'approved') {
    const { data: membership, error: membershipError } = await supabase
      .from('venue_memberships')
      .select('id')
      .eq('user_id', user.id)
      .is('revoked_at', null)
      .limit(1)
      .maybeSingle();
    if (membershipError)
      return (
        <main className="onb-status" role="alert">
          <h1>{t.service}</h1>
        </main>
      );
    if (membership)
      redirect(`/${locale}/onboarding/approved`);
    return (
      <main className="onb-status" aria-labelledby="status-title">
        <div className="onb-status-kicker">SAHA.</div>
        <h1 id="status-title">{t.approvedTitle}</h1>
        <p>{t.approvedIntro}</p>
        <p className="onb-status-field">
          {app.display_name} · {app.market_id}
        </p>
      </main>
    );
  }

  const rejected = app.status === 'rejected';
  return (
    <main className="onb-status" aria-labelledby="status-title">
      <div className="onb-status-kicker">SAHA.</div>
      <h1 id="status-title">{rejected ? t.rejected : t.title}</h1>
      <p>{t.intro}</p>
      {rejected && (
        <section className="onb-status-reason">
          <h2>{t.reason}</h2>
          <p>{app.review_reason || t.done}</p>
        </section>
      )}
      <ol className="onb-timeline">
        <li className="is-done">
          <span>✓</span>
          <div>
            <b>{t.submitted}</b>
            <small>
              {new Intl.DateTimeFormat(locale, { dateStyle: 'medium' }).format(
                new Date(app.created_at),
              )}
            </small>
          </div>
        </li>
        <li className={!rejected ? 'is-current' : ''}>
          <span>2</span>
          <div>
            <b>{t.review}</b>
            <small>{rejected ? t.decision : t.done}</small>
          </div>
        </li>
        <li className={rejected ? 'is-current' : ''}>
          <span>3</span>
          <div>
            <b>{t.decision}</b>
            <small>{rejected ? t.rejected : t.done}</small>
          </div>
        </li>
      </ol>
      {rejected ? (
        <Link
          className="onb-continue onb-status-cta"
          href={`/${locale}/onboarding?resubmit=1&step=name`}
        >
          {t.edit}
        </Link>
      ) : (
        <p className="onb-status-field">
          {app.display_name} · {app.market_id}
        </p>
      )}
    </main>
  );
}
