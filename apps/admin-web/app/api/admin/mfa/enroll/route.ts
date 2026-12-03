import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { mfaEnrollmentAndRecoveryEnabled } from '../../../../../lib/mfa-workflow-gate';

export const runtime = 'nodejs';

export async function POST(request: Request) {
  if (!mfaEnrollmentAndRecoveryEnabled)
    return NextResponse.json(
      { error: 'mfa_enrollment_unavailable' },
      { status: 503 },
    );
  if (request.headers.get('origin') !== new URL(request.url).origin)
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

  const { data: factors, error: factorsError } =
    await supabase.auth.mfa.listFactors();
  if (factorsError)
    return NextResponse.json(
      { error: 'factor_state_unavailable' },
      { status: 503 },
    );

  const { data: purpose, error: grantError } = await supabase.rpc(
    'begin_super_admin_factor_enrollment',
  );
  if (grantError || (purpose !== 'initial_bootstrap' && purpose !== 'recovery'))
    return NextResponse.json(
      { error: 'factor_enrollment_not_authorized' },
      { status: 403 },
    );
  if (
    purpose === 'initial_bootstrap' &&
    factors.totp.some((factor) => factor.status === 'verified')
  ) {
    await supabase.rpc('release_super_admin_factor_enrollment');
    return NextResponse.json(
      { error: 'bootstrap_only_without_verified_factor' },
      { status: 403 },
    );
  }

  const { data, error } = await supabase.auth.mfa.enroll({
    factorType: 'totp',
    issuer: 'SAHA',
  });
  if (error || !data?.totp) {
    await supabase.rpc('release_super_admin_factor_enrollment');
    return NextResponse.json(
      { error: 'factor_enrollment_failed' },
      { status: 503 },
    );
  }
  const { data: recorded, error: recordError } = await supabase.rpc(
    'record_super_admin_factor_enrollment',
    { p_factor_id: data.id },
  );
  if (recordError || recorded !== true) {
    await supabase.auth.mfa.unenroll({ factorId: data.id });
    await supabase.rpc('release_super_admin_factor_enrollment');
    return NextResponse.json(
      { error: 'factor_enrollment_not_recorded' },
      { status: 503 },
    );
  }

  return NextResponse.json(
    { factorId: data.id, qrCode: data.totp.qr_code },
    { headers: { 'Cache-Control': 'no-store, max-age=0', Pragma: 'no-cache' } },
  );
}
