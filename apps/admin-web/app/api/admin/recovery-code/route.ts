import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { mfaEnrollmentAndRecoveryEnabled } from '../../../../lib/mfa-workflow-gate';
import {
  hashRecoveryCode,
  isRecoveryCodeFormat,
} from '../../../../lib/recovery-codes';

export const runtime = 'nodejs';

export async function POST(request: Request) {
  if (!mfaEnrollmentAndRecoveryEnabled)
    return NextResponse.json(
      { error: 'mfa_recovery_unavailable' },
      { status: 503 },
    );
  const origin = request.headers.get('origin');
  if (!origin || origin !== new URL(request.url).origin)
    return NextResponse.json({ error: 'invalid_origin' }, { status: 403 });
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();
  if (userError || !user)
    return NextResponse.json(
      { error: 'authentication_required' },
      { status: 401 },
    );
  const { data: active } = await supabase.rpc('touch_current_session');
  if (active !== true)
    return NextResponse.json({ error: 'session_expired' }, { status: 403 });
  let code: unknown;
  try {
    code = (await request.json()).code;
  } catch {
    return NextResponse.json({ error: 'invalid_request' }, { status: 400 });
  }
  if (!isRecoveryCodeFormat(code))
    return NextResponse.json(
      { error: 'invalid_or_used_recovery_code' },
      { status: 403 },
    );
  const codeHash = hashRecoveryCode(code);
  const { data: accepted, error } = await supabase.rpc(
    'consume_super_admin_recovery_code',
    {
      p_code_hash: codeHash,
    },
  );
  if (error || accepted !== true)
    return NextResponse.json(
      { error: 'invalid_or_used_recovery_code' },
      { status: 403 },
    );
  return NextResponse.json(
    { recoveryFactorAccepted: true },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}
