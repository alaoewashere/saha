'use client';

import { useEffect, useState } from 'react';
import Link from 'next/link';
import { Icon, uiCopy } from '@saha/ui';
import { createSupabaseBrowserClient } from '../../../../lib/supabase/browser';

type Mode = 'request' | 'checking' | 'update' | 'invalid' | 'complete';

export function AdminPasswordRecovery({
  locale,
  initialRecovery,
}: {
  locale: string;
  initialRecovery: 'ready' | 'invalid' | null;
}) {
  const t = uiCopy(locale);
  const [mode, setMode] = useState<Mode>(
    initialRecovery === 'invalid'
      ? 'invalid'
      : initialRecovery === 'ready'
        ? 'checking'
        : 'request',
  );
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [confirmation, setConfirmation] = useState('');
  const [message, setMessage] = useState(
    initialRecovery === 'invalid'
      ? t.resetLinkInvalid
      : initialRecovery === 'ready'
        ? t.waiting
        : '',
  );
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (initialRecovery !== 'ready') return;

    let cancelled = false;
    void createSupabaseBrowserClient()
      .auth.getUser()
      .then(({ data, error }) => {
        if (cancelled) return;
        if (!error && data.user) {
          setMode('update');
          setMessage('');
        }
        else {
          setMode('invalid');
          setMessage(t.resetLinkInvalid);
        }
      })
      .catch(() => {
        if (!cancelled) {
          setMode('invalid');
          setMessage(t.resetLinkInvalid);
        }
      });
    return () => {
      cancelled = true;
    };
  }, [initialRecovery, t.resetLinkInvalid]);

  async function requestLink(event: React.FormEvent) {
    event.preventDefault();
    if (busy) return;
    setBusy(true);
    setMessage('');
    try {
      const supabase = createSupabaseBrowserClient();
      const callback = new URL('/auth/callback', window.location.origin);
      callback.searchParams.set('next', `/${locale}/admin/reset-password`);
      const { error } = await supabase.auth.resetPasswordForEmail(email, {
        redirectTo: callback.toString(),
      });
      if (error) {
        if (error.code === 'over_email_send_rate_limit' || error.status === 429) {
          setMessage(t.resetRateLimited);
        } else {
          setMessage(t.resetRequestError);
        }
        return;
      }
      setMessage(t.resetEmailSent);
    } catch {
      // A thrown fetch failure is a connectivity issue; API errors are handled above.
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  async function updatePassword(event: React.FormEvent) {
    event.preventDefault();
    if (busy) return;
    if (password !== confirmation) {
      setMessage(t.passwordsDoNotMatch);
      return;
    }
    setBusy(true);
    setMessage('');
    try {
      const supabase = createSupabaseBrowserClient();
      const { error } = await supabase.auth.updateUser({ password });
      setPassword('');
      setConfirmation('');
      if (error) throw error;
      const { error: signOutError } = await supabase.auth.signOut({
        scope: 'global',
      });
      if (signOutError) throw signOutError;
      setMode('complete');
      setMessage(t.passwordUpdated);
    } catch {
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  const title =
    mode === 'update'
      ? t.resetPasswordTitle
      : mode === 'complete'
        ? t.passwordUpdated
        : t.forgotPassword;

  return (
    <>
      <h1 className="auth-title">{title}</h1>
      <p className="auth-description">{t.resetPasswordBody}</p>
      {mode === 'request' ? (
        <form className="auth-form" onSubmit={requestLink}>
          <label htmlFor="admin-reset-email">
            {t.email}
            <div className="input-wrap">
              <Icon name="mail" />
              <input
                id="admin-reset-email"
                type="email"
                dir="ltr"
                autoComplete="username"
                value={email}
                onChange={(event) => setEmail(event.target.value)}
                required
                disabled={busy}
              />
            </div>
          </label>
          <button className="primary-button w-full" type="submit" disabled={busy}>
            {busy ? t.waiting : t.sendResetLink}
            <Icon name="arrow" />
          </button>
        </form>
      ) : mode === 'update' ? (
        <form className="auth-form" onSubmit={updatePassword}>
          <label htmlFor="admin-new-password">
            {t.newPassword}
            <div className="input-wrap">
              <Icon name="lock" />
              <input
                id="admin-new-password"
                type="password"
                autoComplete="new-password"
                minLength={12}
                maxLength={128}
                value={password}
                onChange={(event) => setPassword(event.target.value)}
                required
                disabled={busy}
              />
            </div>
          </label>
          <label htmlFor="admin-confirm-password">
            {t.confirmPassword}
            <div className="input-wrap">
              <Icon name="lock" />
              <input
                id="admin-confirm-password"
                type="password"
                autoComplete="new-password"
                minLength={12}
                maxLength={128}
                value={confirmation}
                onChange={(event) => setConfirmation(event.target.value)}
                required
                disabled={busy}
              />
            </div>
          </label>
          <button className="primary-button w-full" type="submit" disabled={busy}>
            {busy ? t.waiting : t.savePassword}
            <Icon name="arrow" />
          </button>
        </form>
      ) : null}
      {message && (
        <div className="auth-feedback" role="status">
          <Icon name={mode === 'invalid' ? 'shield' : 'check'} />
          <span>{message}</span>
        </div>
      )}
      <Link className="auth-secondary-link" href={`/${locale}/admin/login`}>
        {t.signIn}
      </Link>
    </>
  );
}
