'use client';

import { useEffect, useState } from 'react';
import { useRouter } from 'next/navigation';
import { AuthFrame, Icon } from '@saha/ui';
import { createSupabaseBrowserClient } from '../../../lib/supabase/browser';

const copy = {
  en: {
    role: 'Venue owner workspace',
    title: 'Your field starts here.',
    intro: 'Sign in or create an account to list and manage your field.',
    googleButton: 'Continue with Google',
    orEmail: 'or use email',
    googleError: 'We could not start Google sign-in. Please try again shortly.',
    email: 'Email address',
    emailPrompt: 'Type your email address',
    magicLinkButton: 'Email me a sign-in link',
    magicLinkSent: 'Check your inbox for a one-time sign-in link. If you are new to SAHA, opening the link creates your account.',
    magicLinkError: 'We could not send a sign-in link. Check your email and try again shortly.',
    waiting: 'Please wait…',
    sessionExpired: 'Your session expired. Sign in again to continue.',
    sessionCheckUnavailable:
      'We could not verify your session. Please try again shortly.',
    secure: 'Your account does not receive venue access until a venue is approved and linked to it.',
    accountSignedInTitle: 'This browser is signed in to SAHA as',
    continueAsAccount: 'Continue with this account',
    switchAccount: 'Switch account',
    switchAccountError: 'We could not switch accounts. Please try again.',
  },
  tr: {
    role: 'Saha sahibi çalışma alanı',
    title: 'Sahanız burada başlar.',
    intro: 'Sahanızı listelemek ve yönetmek için giriş yapın veya hesap oluşturun.',
    googleButton: 'Google ile devam et',
    orEmail: 'veya e-posta kullanın',
    googleError: 'Google ile giriş başlatılamadı. Lütfen biraz sonra tekrar deneyin.',
    email: 'E-posta adresi',
    emailPrompt: 'E-posta adresinizi yazın',
    magicLinkButton: 'Giriş bağlantısını e-postayla gönder',
    magicLinkSent: 'Tek kullanımlık giriş bağlantısı için gelen kutunuzu kontrol edin. SAHA’da yeniyseniz, bağlantıyı açtığınızda hesabınız oluşturulur.',
    magicLinkError: 'Giriş bağlantısı gönderilemedi. E-posta adresinizi kontrol edip biraz sonra tekrar deneyin.',
    waiting: 'Lütfen bekleyin…',
    sessionExpired: 'Oturumunuz sona erdi. Devam etmek için tekrar giriş yapın.',
    sessionCheckUnavailable:
      'Oturumunuz doğrulanamadı. Lütfen kısa süre sonra tekrar deneyin.',
    secure: 'Bir saha hesabınızla eşleştirilip onaylanana kadar hesabınıza saha erişimi verilmez.',
    accountSignedInTitle: 'Bu tarayıcıda SAHA’ya şu hesapla giriş yapılmış:',
    continueAsAccount: 'Bu hesapla devam et',
    switchAccount: 'Hesap değiştir',
    switchAccountError: 'Hesap değiştirilemedi. Lütfen tekrar deneyin.',
  },
  ar: {
    role: 'مساحة مالك الملعب',
    title: 'تبدأ ساحتك من هنا.',
    intro: 'سجّل الدخول أو أنشئ حسابًا لإضافة ملعبك وإدارته.',
    googleButton: 'المتابعة باستخدام Google',
    orEmail: 'أو استخدم البريد الإلكتروني',
    googleError: 'تعذر بدء تسجيل الدخول باستخدام Google. حاول مجددًا بعد قليل.',
    email: 'البريد الإلكتروني',
    emailPrompt: 'اكتب بريدك الإلكتروني',
    magicLinkButton: 'أرسل رابط تسجيل الدخول إلى بريدي',
    magicLinkSent: 'تحقق من بريدك الوارد للحصول على رابط تسجيل دخول لمرة واحدة. إذا كنت جديدًا في SAHA، فسيُنشأ حسابك عند فتح الرابط.',
    magicLinkError: 'تعذر إرسال رابط تسجيل الدخول. تحقق من بريدك الإلكتروني وحاول مجددًا بعد قليل.',
    waiting: 'يرجى الانتظار…',
    sessionExpired: 'انتهت جلستك. سجّل الدخول مجددًا للمتابعة.',
    sessionCheckUnavailable:
      'تعذّر التحقق من جلستك. حاول مرة أخرى بعد قليل.',
    secure: 'لن يحصل حسابك على صلاحية إدارة ملعب حتى تتم الموافقة على ملعب وربطه به.',
    accountSignedInTitle: 'هذا المتصفح مسجل الدخول إلى SAHA بهذا الحساب:',
    continueAsAccount: 'المتابعة بهذا الحساب',
    switchAccount: 'تبديل الحساب',
    switchAccountError: 'تعذر تبديل الحساب. حاول مرة أخرى.',
  },
} as const;

function useTypingPrompt(text: string, paused: boolean) {
  const [prompt, setPrompt] = useState('');

  useEffect(() => {
    if (paused) return;

    const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    if (reducedMotion) {
      const timer = window.setTimeout(() => setPrompt(text), 0);
      return () => window.clearTimeout(timer);
    }

    let position = 0;
    let timer = 0;
    const typeNext = () => {
      position += 1;
      setPrompt(text.slice(0, position));
      if (position < text.length) timer = window.setTimeout(typeNext, 55);
    };
    timer = window.setTimeout(typeNext, 55);

    return () => window.clearTimeout(timer);
  }, [text, paused]);

  return paused ? '' : prompt;
}

type InitialError = 'session_expired' | 'session_check_unavailable';

export function OwnerAuthForm({
  locale,
  initialError,
  currentAccountEmail,
}: {
  locale: string;
  initialError?: InitialError;
  currentAccountEmail?: string;
}) {
  const t = copy[locale as keyof typeof copy] ?? copy.en;
  const router = useRouter();
  const [email, setEmail] = useState('');
  const [emailFocused, setEmailFocused] = useState(false);
  const [busy, setBusy] = useState(false);
  const [notice, setNotice] = useState(() =>
    initialError === 'session_expired'
      ? t.sessionExpired
      : initialError === 'session_check_unavailable'
        ? t.sessionCheckUnavailable
        : '',
  );
  const [isError, setIsError] = useState(Boolean(initialError));
  const emailPrompt = useTypingPrompt(t.emailPrompt, emailFocused || email.length > 0);

  useEffect(() => {
    if (initialError !== 'session_expired') return;
    let mounted = true;
    void createSupabaseBrowserClient()
      .auth.signOut({ scope: 'local' })
      .catch(() => undefined)
      .finally(() => {
        if (mounted) router.refresh();
      });
    return () => {
      mounted = false;
    };
  }, [initialError, router]);

  async function submit(event: React.FormEvent<HTMLFormElement>) {
    event.preventDefault();
    setBusy(true);
    setNotice('');
    setIsError(false);
    const normalizedEmail = email.trim();

    try {
      const next = `/${locale}/onboarding`;
      const { error } = await createSupabaseBrowserClient().auth.signInWithOtp({
        email: normalizedEmail,
        options: {
          shouldCreateUser: true,
          emailRedirectTo: `${window.location.origin}/auth/callback?next=${encodeURIComponent(next)}`,
        },
      });
      if (error) {
        setIsError(true);
        setNotice(t.magicLinkError);
        return;
      }
      setEmail(normalizedEmail);
      setNotice(t.magicLinkSent);
    } catch {
      setIsError(true);
      setNotice(t.magicLinkError);
    } finally {
      setBusy(false);
    }
  }

  async function signInWithGoogle() {
    setBusy(true);
    setNotice('');
    setIsError(false);
    try {
      const next = `/${locale}/onboarding`;
      const { error } = await createSupabaseBrowserClient().auth.signInWithOAuth({
        provider: 'google',
        options: {
          redirectTo: `${window.location.origin}/auth/callback?next=${encodeURIComponent(next)}`,
          queryParams: { prompt: 'select_account' },
        },
      });
      if (error) {
        setIsError(true);
        setNotice(t.googleError);
      }
    } catch {
      setIsError(true);
      setNotice(t.googleError);
    } finally {
      setBusy(false);
    }
  }

  async function switchAccount() {
    setBusy(true);
    setNotice('');
    setIsError(false);
    try {
      const { error } = await createSupabaseBrowserClient().auth.signOut({
        scope: 'local',
      });
      if (error) throw error;
      window.location.assign(`/${locale}/login`);
    } catch {
      setIsError(true);
      setNotice(t.switchAccountError);
      setBusy(false);
    }
  }

  return (
    <AuthFrame locale={locale}>
      <h1 className="auth-title">{t.title}</h1>
      <p className="auth-description">{t.intro}</p>

      {currentAccountEmail ? (
        <section className="owner-current-account" aria-live="polite">
          <p>{t.accountSignedInTitle}</p>
          <strong dir="ltr">{currentAccountEmail}</strong>
          <button
            className="primary-button w-full"
            type="button"
            onClick={() => router.push(`/${locale}/onboarding`)}
          >
            {t.continueAsAccount}
            <Icon name="arrow" />
          </button>
          <button
            className="owner-switch-account"
            type="button"
            onClick={switchAccount}
            disabled={busy}
          >
            {busy ? t.waiting : t.switchAccount}
          </button>
        </section>
      ) : (
        <>
          <button
            className="owner-google-button"
            type="button"
            onClick={signInWithGoogle}
            disabled={busy}
          >
            <span className="owner-google-mark" aria-hidden="true">G</span>
            {busy ? t.waiting : t.googleButton}
          </button>

          <div className="owner-auth-divider" role="separator">
            <span>{t.orEmail}</span>
          </div>

          <form className="auth-form owner-auth-form" onSubmit={submit}>
            <label htmlFor="owner-email">
              {t.email}
              <div className="input-wrap">
                <Icon name="mail" />
                <input
                  id="owner-email"
                  type="email"
                  dir="ltr"
                  autoComplete="email"
                  inputMode="email"
                  placeholder={emailPrompt}
                  value={email}
                  onChange={(event) => setEmail(event.target.value)}
                  onFocus={() => setEmailFocused(true)}
                  onBlur={() => setEmailFocused(false)}
                  required
                />
              </div>
            </label>

            <button className="primary-button w-full" type="submit" disabled={busy}>
              {busy ? t.waiting : t.magicLinkButton}
              <Icon name="arrow" />
            </button>
          </form>

          <p className="field-hint owner-auth-security">
            <Icon name="shield" />
            <span>{t.secure}</span>
          </p>
        </>
      )}

      {notice && (
        <div className="auth-feedback" role={isError ? 'alert' : 'status'}>
          <Icon name={isError ? 'shield' : 'mail'} />
          <span>{notice}</span>
        </div>
      )}
    </AuthFrame>
  );
}
