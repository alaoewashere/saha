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

  let body: { factorId?: unknown; code?: unknown };
  try {
    body = await request.json();
  } catch {
    return NextResponse.json({ error: 'invalid_request' }, { status: 400 });
  }
  if (
    typeof body.factorId !== 'string' ||
    !/^[0-9a-f-]{36}$/i.test(body.factorId) ||
    typeof body.code !== 'string' ||
    !/^\d{6,10}$/.test(body.code)
  )
    return NextResponse.json({ error: 'invalid_request' }, { status: 400 });

  const { data: authorized, error: authorizationError } = await supabase.rpc(
    'authorize_super_admin_factor_verification',
    { p_factor_id: body.factorId },
  );
  if (authorizationError || authorized !== true)
    return NextResponse.json(
      { error: 'factor_verification_not_authorized' },
      { status: 403 },
    );

  const { data: factors, error: factorsError } =
    await supabase.auth.mfa.listFactors();
  const factor = factors?.all.find(
    (item) => item.id === body.factorId && item.factor_type === 'totp',
  );
  if (factorsError || !factor)
    return NextResponse.json(
      { error: 'pending_factor_not_found' },
      { status: 403 },
    );

  if (factor.status === 'unverified') {
    const { data: challenge, error: challengeError } =
      await supabase.auth.mfa.challenge({ factorId: body.factorId });
    if (challengeError)
      return NextResponse.json({ error: 'challenge_failed' }, { status: 403 });
    const { error: verifyError } = await supabase.auth.mfa.verify({
      factorId: body.factorId,
      challengeId: challenge.id,
      code: body.code,
    });
    if (verifyError)
      return NextResponse.json(
        { error: 'verification_failed' },
        { status: 403 },
      );
  }

  const { data: verifiedFactors, error: verifiedFactorsError } =
    await supabase.auth.mfa.listFactors();
  if (verifiedFactorsError)
    return NextResponse.json(
      { error: 'factor_state_unavailable' },
      { status: 503 },
    );
  for (const prior of verifiedFactors.totp) {
    if (prior.id === body.factorId || prior.status !== 'verified') continue;
    const { error: unenrollError } = await supabase.auth.mfa.unenroll({
      factorId: prior.id,
    });
    if (unenrollError)
      return NextResponse.json(
        { error: 'prior_factor_removal_failed' },
        { status: 503 },
      );
  }

  const { data: completed, error: completionError } = await supabase.rpc(
    'complete_super_admin_factor_enrollment',
    { p_factor_id: body.factorId },
  );
  if (completionError || completed !== true)
    return NextResponse.json(
      { error: 'factor_enrollment_completion_failed' },
      { status: 503 },
    );

  const { error: revokeError } = await supabase.rpc(
    'revoke_other_app_sessions',
  );
  if (revokeError)
    return NextResponse.json(
      { error: 'session_revocation_failed' },
      { status: 503 },
    );
  const { error: authRevokeError } = await supabase.auth.signOut({
    scope: 'others',
  });
  if (authRevokeError)
    return NextResponse.json(
      { error: 'auth_session_revocation_failed' },
      { status: 503 },
    );

  return NextResponse.json(
    { verified: true },
    { headers: { 'Cache-Control': 'no-store, max-age=0', Pragma: 'no-cache' } },
  );
}
