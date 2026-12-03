import { NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../../../lib/supabase/server';
import { generateSuperAdminAccessCodes } from '../../../../../lib/access-codes.mjs';

export const runtime = 'nodejs';
const noStore = { 'Cache-Control': 'no-store, max-age=0', Pragma: 'no-cache' };

export async function POST(request: Request) {
  if (request.headers.get('origin') !== new URL(request.url).origin)
    return NextResponse.json(
      { bootstrapped: false },
      { status: 403, headers: noStore },
    );
  const supabase = await createSupabaseServerClient();
  const {
    data: { user },
    error: userError,
  } = await supabase.auth.getUser();
  if (userError || !user)
    return NextResponse.json(
      { bootstrapped: false },
      { status: 401, headers: noStore },
    );

  const { data: active, error: heartbeatError } = await supabase.rpc(
    'touch_current_session',
  );
  if (heartbeatError || active !== true)
    return NextResponse.json(
      { bootstrapped: false },
      { status: 401, headers: noStore },
    );
  const codes = generateSuperAdminAccessCodes();
  const { data, error } = await supabase.rpc(
    'bootstrap_super_admin_access_codes',
    { p_codes: codes },
  );
  if (error || data !== true)
    return NextResponse.json(
      { bootstrapped: false },
      { status: 409, headers: noStore },
    );
  return NextResponse.json({ bootstrapped: true, codes }, { headers: noStore });
}
