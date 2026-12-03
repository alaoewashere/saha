'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { Icon, uiCopy } from '@saha/ui';

export function AccessCodeRotation({ locale }: { locale: string }) {
  const t = uiCopy(locale);
  const router = useRouter();
  const [codes, setCodes] = useState<string[]>([]);
  const [mode, setMode] = useState<'rotation' | 'successor'>('rotation');
  const [successorUserId, setSuccessorUserId] = useState('');
  const [code, setCode] = useState('');
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);

  async function rotate() {
    if (busy || !window.confirm(t.rotateCodesConfirm)) return;
    setBusy(true);
    setMessage('');
    setMode('rotation');
    try {
      const response = await fetch('/api/admin/access-codes/rotate', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: '{}',
        cache: 'no-store',
      });
      const result = (await response.json().catch(() => null)) as {
        rotated?: boolean;
        codes?: string[];
      } | null;
      if (
        !response.ok ||
        result?.rotated !== true ||
        result.codes?.length !== 3
      ) {
        setMessage(t.authError);
        return;
      }
      setCodes(result.codes);
    } catch {
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  async function prepareSuccessor(event: React.FormEvent) {
    event.preventDefault();
    if (
      busy ||
      !/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
        successorUserId,
      )
    )
      return;
    setBusy(true);
    setMessage('');
    setMode('successor');
    try {
      const response = await fetch(
        '/api/admin/access-codes/prepare-successor',
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ successorUserId }),
          cache: 'no-store',
        },
      );
      const result = (await response.json().catch(() => null)) as {
        prepared?: boolean;
        codes?: string[];
      } | null;
      if (
        !response.ok ||
        result?.prepared !== true ||
        result.codes?.length !== 3
      ) {
        setMessage(t.authError);
        return;
      }
      setCodes(result.codes);
      setSuccessorUserId('');
    } catch {
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  async function reauthorize(event: React.FormEvent) {
    event.preventDefault();
    if (!/^(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})$/.test(code) || busy) return;
    setBusy(true);
    setMessage('');
    try {
      const response = await fetch('/api/admin/access-codes/verify', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ code }),
        cache: 'no-store',
      });
      const result = (await response.json().catch(() => null)) as {
        authorized?: boolean;
      } | null;
      setCode('');
      setCodes([]);
      if (!response.ok || result?.authorized !== true) {
        setMessage(t.adminAuthorizationUnavailable);
        return;
      }
      router.refresh();
    } catch {
      setMessage(t.connectionError);
    } finally {
      setBusy(false);
    }
  }

  return (
    <section className="mini-card access-code-panel admin-access-codes">
      <h2>{t.adminAccessCodesTitle}</h2>
      <p>{t.adminAccessCodesDescription}</p>
      {codes.length === 0 ? (
        <>
          <button
            className="secondary-button"
            type="button"
            disabled={busy}
            onClick={rotate}
          >
            {busy ? t.waiting : t.makeNewAccessCodes}
            <Icon name="shield" />
          </button>
          <details className="admin-successor-codes">
            <summary>{t.prepareSuccessorCodes}</summary>
            <form className="auth-form successor-code-form" onSubmit={prepareSuccessor}>
              <label htmlFor="successor-user-id">
                {t.successorUserId}
                <div className="input-wrap">
                  <Icon name="mail" />
                  <input
                    id="successor-user-id"
                    type="text"
                    dir="ltr"
                    autoComplete="off"
                    value={successorUserId}
                    onChange={(event) => setSuccessorUserId(event.target.value.trim())}
                    required
                  />
                </div>
              </label>
              <button className="secondary-button" type="submit" disabled={busy}>
                {busy ? t.waiting : t.prepareSuccessorCodes}
                <Icon name="shield" />
              </button>
            </form>
          </details>
        </>
      ) : (
        <>
          <ol className="access-code-list" dir="ltr">
            {codes.map((value) => (
              <li key={value}>
                <code>{value}</code>
              </li>
            ))}
          </ol>
          <p>
            {mode === 'successor'
              ? t.successorCodesDelivery
              : t.adminAccessCodesDescription}
          </p>
          {mode === 'rotation' ? (
            <form className="auth-form" onSubmit={reauthorize}>
              <label htmlFor="rotated-access-code">
                {t.accessCodeLabel}
                <div className="input-wrap">
                  <Icon name="shield" />
                  <input
                    id="rotated-access-code"
                    type="password"
                    dir="ltr"
                    autoComplete="off"
                    minLength={16}
                    maxLength={43}
                    pattern="(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})"
                    value={code}
                    onChange={(event) => setCode(event.target.value.trim())}
                    required
                  />
                </div>
              </label>
              <button className="primary-button" type="submit" disabled={busy}>
                {t.accessCodesSaved}
                <Icon name="arrow" />
              </button>
            </form>
          ) : (
            <button
              className="primary-button"
              type="button"
              onClick={() => setCodes([])}
            >
              {t.accessCodesSaved}
              <Icon name="check" />
            </button>
          )}
        </>
      )}
      {message && (
        <p className="auth-feedback" role="alert">
          {message}
        </p>
      )}
    </section>
  );
}
