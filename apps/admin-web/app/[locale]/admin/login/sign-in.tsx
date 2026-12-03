'use client';

import { useState, useSyncExternalStore } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { AuthFrame, Icon, uiCopy } from '@saha/ui';
import { createSupabaseBrowserClient } from '../../../../lib/supabase/browser';

type Stage = 'password' | 'access-code' | 'show-codes';

export function AdminSignIn({ locale }: { locale: string }) {
  const t = uiCopy(locale);
  const router = useRouter();
  const [stage, setStage] = useState<Stage>('password');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [code, setCode] = useState('');
  const [generatedCodes, setGeneratedCodes] = useState<string[]>([]);
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  const hydrated = useSyncExternalStore(
    () => () => {},
    () => true,
    () => false,
  );

  async function signIn(event: React.FormEvent) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    setMessage('');
    try {
      const supabase = createSupabaseBrowserClient();
      const { error } = await supabase.auth.signInWithPassword({
        email,
        password,
      });
      setPassword('');
      if (error) {
        setMessage(
          error.code === 'email_not_confirmed'
            ? t.emailNotConfirmed
            : error.name === 'AuthRetryableFetchError'
              ? t.connectionError
              : t.authError,
        );
        return;
      }
      setStage('access-code');
      const response = await fetch('/api/admin/access-codes/bootstrap', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{}',
        cache: 'no-store',
      });
      const result = (await response.json().catch(() => null)) as {
        bootstrapped?: boolean;
        codes?: string[];
      } | null;
      if (
        response.ok &&
        result?.bootstrapped === true &&
        Array.isArray(result.codes) &&
        result.codes.length === 3
      ) {
        setGeneratedCodes(result.codes);
        setStage('show-codes');
      } else {
        setMessage(t.accessCodeSetupUnavailable);
      }
    } catch {
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  async function verifyAccessCode(event: React.FormEvent) {
    event.preventDefault();
    if (busy) return;
    if (!/^(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})$/.test(code)) {
      setMessage(t.accessCodeFormatError);
      return;
    }
    setBusy(true);
    setMessage('');
    try {
      const response = await fetch('/api/admin/access-codes/verify', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ code }),
        cache: 'no-store',
      });
      setCode('');
      const result = (await response.json().catch(() => null)) as {
        authorized?: boolean;
        diagnostic?: string;
      } | null;
      if (!response.ok || result?.authorized !== true) {
        setMessage(
          process.env.NODE_ENV === 'development' && result?.diagnostic
            ? `${t.adminAuthorizationUnavailable} (${result.diagnostic})`
            : t.adminAuthorizationUnavailable,
        );
        return;
      }
      router.replace(`/${locale}/admin`);
      router.refresh();
    } catch {
      setCode('');
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  const title =
    stage === 'password'
      ? t.adminIntro
      : stage === 'show-codes'
        ? t.accessCodesGenerated
        : t.accessCodeTitle;
  return (
    <AuthFrame locale={locale} admin>
      <h1 className="auth-title">{title}</h1>
      <p className="auth-description">
        {stage === 'password'
          ? t.adminBody
          : stage === 'show-codes'
            ? t.accessCodesGeneratedBody
            : t.accessCodeBody}
      </p>
      {stage === 'password' ? (
        <form className="auth-form" data-hydrated={hydrated} onSubmit={signIn}>
          <label htmlFor="admin-email">
            {t.email}
            <div className="input-wrap">
              <Icon name="mail" />
              <input
                id="admin-email"
                type="email"
                dir="ltr"
                autoComplete="username"
                placeholder="you@example.com"
                value={email}
                onChange={(event) => setEmail(event.target.value)}
                required
                disabled={busy}
              />
            </div>
          </label>
          <label htmlFor="admin-password">
            {t.password}
            <div className="input-wrap">
              <Icon name="lock" />
              <input
                id="admin-password"
                type="password"
                autoComplete="current-password"
                value={password}
                onChange={(event) => setPassword(event.target.value)}
                required
                disabled={busy}
              />
            </div>
          </label>
          <button
            className="primary-button w-full"
            type="submit"
            disabled={busy}
          >
            {busy ? t.waiting : t.signIn}
            <Icon name="arrow" />
          </button>
          <Link className="auth-secondary-link" href={`/${locale}/admin/reset-password`}>
            {t.forgotPassword}
          </Link>
        </form>
      ) : stage === 'show-codes' ? (
        <section className="auth-form" aria-label={t.accessCodesGenerated}>
          <ol className="access-code-list" dir="ltr">
            {generatedCodes.map((generatedCode) => (
              <li key={generatedCode}>
                <code>{generatedCode}</code>
              </li>
            ))}
          </ol>
          <button
            className="primary-button w-full"
            type="button"
            disabled={busy}
            onClick={() => {
              setGeneratedCodes([]);
              setStage('access-code');
            }}
          >
            {t.accessCodesSaved}
            <Icon name="arrow" />
          </button>
        </section>
      ) : (
        <form className="auth-form" data-hydrated={hydrated} onSubmit={verifyAccessCode}>
          <label htmlFor="admin-access-code">
            {t.accessCodeLabel}
            <div className="input-wrap">
              <Icon name="shield" />
              <input
                id="admin-access-code"
                type="password"
                dir="ltr"
                inputMode="text"
                autoComplete="off"
                spellCheck={false}
                minLength={16}
                maxLength={43}
                pattern="(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})"
                value={code}
                onInvalid={() => setMessage(t.accessCodeFormatError)}
                onChange={(event) => {
                  setCode(event.target.value.trim());
                  setMessage('');
                }}
                required
                disabled={busy}
              />
            </div>
          </label>
          <button className="primary-button" type="submit" disabled={busy}>
            {busy ? t.waiting : t.verify}
            <Icon name="arrow" />
          </button>
        </form>
      )}
      {message && (
        <div className="auth-feedback" role="alert">
          <Icon name="shield" />
          <span>{message}</span>
        </div>
      )}
    </AuthFrame>
  );
}
