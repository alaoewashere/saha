import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../../lib/supabase/server';
import { mfaEnrollmentAndRecoveryEnabled } from '../../../../lib/mfa-workflow-gate';
import {
  generateRecoveryCodes,
  hashRecoveryCode,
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
  const { data: assurance, error: assuranceError } =
    await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
  if (assuranceError || assurance.currentLevel !== 'aal2')
    return NextResponse.json({ error: 'aal2_required' }, { status: 403 });
  const codes = generateRecoveryCodes();
  const hashes = codes.map(hashRecoveryCode);
  const { error } = await supabase.rpc('replace_super_admin_recovery_codes', {
    code_hashes: hashes,
  });
  if (error)
    return NextResponse.json(
      { error: 'recovery_code_storage_failed' },
      { status: 403 },
    );
  return NextResponse.json(
    { codes },
    { headers: { 'Cache-Control': 'no-store' } },
  );
}
