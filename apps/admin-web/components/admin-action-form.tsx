'use client';

import { useState } from 'react';
import { useRouter } from 'next/navigation';
import { createSupabaseBrowserClient } from '../lib/supabase/browser';

type ActionChoice = { label: string; args: Record<string, unknown>; tone?: 'primary' | 'secondary'; amount?: number | string | null };

export function AdminActionForm({
  rpc,
  args,
  reasonLabel,
  reasonPlaceholder,
  choices,
  amountLabel,
  amountDefault,
  amountCurrency,
  amountArgument,
  amountScale = 1,
  amountStep = '1',
  errorText,
  loadingText,
  compact = false,
}: {
  rpc: string;
  args: Record<string, unknown>;
  reasonLabel: string;
  reasonPlaceholder: string;
  choices: ActionChoice[];
  amountLabel?: string;
  amountDefault?: number | string;
  amountCurrency?: string;
  amountArgument?: string;
  amountScale?: number;
  amountStep?: string;
  errorText: string;
  loadingText: string;
  compact?: boolean;
}) {
  const router = useRouter();
  const [reason, setReason] = useState('');
  const [amount, setAmount] = useState(amountDefault === undefined ? '' : String(Number(amountDefault) / amountScale));
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);

  async function run(choice: ActionChoice) {
    if (busy) return;
    if (!reason.trim()) {
      setMessage(reasonLabel);
      return;
    }
    setBusy(true);
    setMessage('');
    try {
      const supabase = createSupabaseBrowserClient() as unknown as {
        rpc: (name: string, params: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
      };
      const params: Record<string, unknown> = { ...args, ...choice.args, p_reason: reason.trim() };
      if (amountArgument && Object.prototype.hasOwnProperty.call(choice, 'amount')) params[amountArgument] = choice.amount === null ? null : Number(choice.amount);
      else if (amountArgument && amount) params[amountArgument] = Math.round(Number(amount) * amountScale);
      else if (amountArgument && !amount) params[amountArgument] = null;
      const { error } = await supabase.rpc(rpc, params);
      if (error) {
        setMessage(errorText);
        return;
      }
      setReason('');
      setMessage(choice.label);
      router.refresh();
    } catch {
      setMessage(errorText);
    } finally {
      setBusy(false);
    }
  }

  return (
    <form className={`admin-action-form${compact ? ' is-compact' : ''}`} onSubmit={(event) => event.preventDefault()}>
      {amountLabel && (
        <label>
          {amountLabel}{amountCurrency ? ` · ${amountCurrency}` : ''}
          <input type="number" min="0" step={amountStep} value={amount} onChange={(event) => setAmount(event.target.value)} />
        </label>
      )}
      <label>
        {reasonLabel}
        <textarea maxLength={500} required value={reason} onChange={(event) => setReason(event.target.value)} placeholder={reasonPlaceholder} />
      </label>
      <div className="admin-action-buttons">
        {choices.map((choice) => (
          <button key={choice.label} type="button" className={choice.tone === 'secondary' ? 'admin-secondary-action' : 'admin-primary-action'} disabled={busy} onClick={() => void run(choice)}>
            {busy ? loadingText : choice.label}
          </button>
        ))}
      </div>
      {message && <p className="admin-action-message" role="status">{message}</p>}
    </form>
  );
}

export function MarkNotificationRead({ id, label, errorText, loadingText }: {
  id: string;
  label: string;
  errorText: string;
  loadingText: string;
}) {
  const router = useRouter();
  const [message, setMessage] = useState('');
  const [busy, setBusy] = useState(false);
  async function markRead() {
    if (busy) return;
    setBusy(true);
    setMessage('');
    try {
      const supabase = createSupabaseBrowserClient() as unknown as {
        rpc: (name: string, params: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string } | null }>;
      };
      const { error } = await supabase.rpc('admin_mark_notification_read', { p_notification_id: id });
      if (error) { setMessage(errorText); return; }
      router.refresh();
    } catch {
      setMessage(errorText);
    } finally {
      setBusy(false);
    }
  }
  return <span className="admin-notification-action"><button type="button" className="admin-secondary-action" onClick={() => void markRead()} disabled={busy}>{busy?loadingText:label}</button>{message&&<small role="status">{message}</small>}</span>;
}
