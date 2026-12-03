import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { generateSuperAdminAccessCodes } from '../../../../../lib/access-codes.mjs';

export const runtime = 'nodejs';
const noStore = { 'Cache-Control': 'no-store, max-age=0', Pragma: 'no-cache' };

export async function POST(request: Request) {
  if (request.headers.get('origin') !== new URL(request.url).origin)
    return NextResponse.json(
      { prepared: false },
      { status: 403, headers: noStore },
    );
  const body = await request.text();
  if (body.length > 512)
    return NextResponse.json(
      { prepared: false },
      { status: 400, headers: noStore },
    );
  let payload: unknown = null;
  try {
    payload = JSON.parse(body);
  } catch {
    /* generic rejection below */
  }
  const successorUserId =
    payload &&
    typeof payload === 'object' &&
    'successorUserId' in payload &&
    typeof payload.successorUserId === 'string' &&
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(
      payload.successorUserId,
    )
      ? payload.successorUserId
      : null;
  if (!successorUserId)
    return NextResponse.json(
      { prepared: false },
      { status: 400, headers: noStore },
    );

  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();
  if (userError || !user)
    return NextResponse.json(
      { prepared: false },
      { status: 401, headers: noStore },
    );
  const { data: active, error: heartbeatError } = await supabase.rpc(
    'touch_current_session',
  );
  if (heartbeatError || active !== true)
    return NextResponse.json(
      { prepared: false },
      { status: 401, headers: noStore },
    );
  const codes = generateSuperAdminAccessCodes();
  const { data, error } = await supabase.rpc(
    'prepare_super_admin_successor_access_codes',
    {
      p_successor_user_id: successorUserId,
      p_codes: codes,
    },
  );
  if (error || data !== true)
    return NextResponse.json(
      { prepared: false },
      { status: 403, headers: noStore },
    );
  return NextResponse.json({ prepared: true, codes }, { headers: noStore });
}
