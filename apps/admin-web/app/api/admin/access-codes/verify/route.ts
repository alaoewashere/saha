import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';

export const runtime = 'nodejs';
const noStore = { 'Cache-Control': 'no-store, max-age=0', Pragma: 'no-cache' };

function denied(status: number, diagnostic: string) {
  return NextResponse.json(
    {
      authorized: false,
      ...(process.env.NODE_ENV === 'development' ? { diagnostic } : {}),
    },
    { status, headers: noStore },
  );
}

export async function POST(request: Request) {
  if (request.headers.get('origin') !== new URL(request.url).origin)
    return denied(403, 'origin');
  const body = await request.text();
  if (body.length > 512) return denied(400, 'request_size');
  let payload: unknown = null;
  try {
    payload = JSON.parse(body);
  } catch {
    /* generic rejection below */
  }
  const code =
    payload &&
    typeof payload === 'object' &&
    'code' in payload &&
    typeof payload.code === 'string' &&
    /^(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})$/.test(payload.code)
      ? payload.code
      : null;
  if (!code) return denied(401, 'code_format');

  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();
  if (userError || !user) return denied(401, 'auth_session');
  const { data: active, error: heartbeatError } = await supabase.rpc(
    'touch_current_session',
  );
  if (heartbeatError || active !== true) return denied(401, 'session_activity');
  const { data, error } = await supabase.rpc('verify_super_admin_access_code', {
    p_code: code,
  });
  if (error || data !== true)
    return denied(401, error ? 'verifier_rpc_error' : 'code_rejected');
  return NextResponse.json({ authorized: true }, { headers: noStore });
}
