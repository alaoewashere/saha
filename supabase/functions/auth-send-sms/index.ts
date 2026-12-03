type SmsHookPayload = {
  user?: { phone?: unknown };
  sms?: { otp?: unknown };
};

const encoder = new TextEncoder();

function decodeBase64(value: string): Uint8Array {
  return Uint8Array.from(atob(value), (character) => character.charCodeAt(0));
}

function equalBytes(left: Uint8Array, right: Uint8Array): boolean {
  if (left.length !== right.length) return false;
  let mismatch = 0;
  for (let index = 0; index < left.length; index += 1)
    mismatch |= left[index] ^ right[index];
  return mismatch === 0;
}

async function verifyHookSignature(
  request: Request,
  body: string,
): Promise<boolean> {
  const secret = Deno.env.get('SEND_SMS_HOOK_SECRET');
  const id = request.headers.get('webhook-id');
  const timestamp = request.headers.get('webhook-timestamp');
  const signatures = request.headers.get('webhook-signature');
  if (!secret || !id || !timestamp || !signatures || !/^\d+$/.test(timestamp))
    return false;
  const sentAt = Number(timestamp);
  if (!Number.isFinite(sentAt) || Math.abs(Date.now() / 1000 - sentAt) > 300)
    return false;
  const secretBytes = decodeBase64(secret.replace(/^v1,whsec_/, ''));
  const key = await crypto.subtle.importKey(
    'raw',
    secretBytes,
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const signed = await crypto.subtle.sign(
    'HMAC',
    key,
    encoder.encode(`${id}.${timestamp}.${body}`),
  );
  const expected = new Uint8Array(signed);
  return signatures.split(' ').some((item) => {
    const [version, signature] = item.split(',', 2);
    if (version !== 'v1' || !signature) return false;
    try {
      return equalBytes(expected, decodeBase64(signature));
    } catch {
      return false;
    }
  });
}

Deno.serve(async (request) => {
  if (request.method !== 'POST')
    return new Response('method_not_allowed', { status: 405 });
  const body = await request.text();
  if (!(await verifyHookSignature(request, body)))
    return new Response('unauthorized', { status: 401 });

  let payload: SmsHookPayload;
  try {
    payload = JSON.parse(body) as SmsHookPayload;
  } catch {
    return new Response('invalid_payload', { status: 400 });
  }
  const phone = payload.user?.phone;
  const otp = payload.sms?.otp;
  if (
    typeof phone !== 'string' ||
    !/^\+(964|90)\d{7,12}$/.test(phone) ||
    typeof otp !== 'string' ||
    !/^\d{6,10}$/.test(otp)
  )
    return new Response('invalid_payload', { status: 400 });

  const supabaseUrl = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  const gatewayUrl = Deno.env.get('SAHA_SMS_GATEWAY_URL');
  const gatewayToken = Deno.env.get('SAHA_SMS_GATEWAY_TOKEN');
  const rateLimitKey = Deno.env.get('SAHA_SMS_RATE_LIMIT_HMAC_KEY');
  if (
    !supabaseUrl ||
    !serviceKey ||
    !gatewayUrl ||
    !gatewayToken ||
    !rateLimitKey
  )
    return new Response('sms_provider_not_configured', { status: 503 });

  const hmacKey = await crypto.subtle.importKey(
    'raw',
    encoder.encode(rateLimitKey),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const phoneHash = new Uint8Array(
    await crypto.subtle.sign('HMAC', hmacKey, encoder.encode(phone)),
  );
  const phoneHashHex = [...phoneHash]
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
  const authorized = await fetch(
    `${supabaseUrl}/rest/v1/rpc/authorize_saha_sms_send`,
    {
      method: 'POST',
      headers: {
        apikey: serviceKey,
        Authorization: `Bearer ${serviceKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ p_phone_hash_hex: phoneHashHex }),
    },
  );
  if (!authorized.ok || (await authorized.json()) !== true)
    return new Response('sms_rate_limited', { status: 429 });

  const sent = await fetch(gatewayUrl, {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${gatewayToken}`,
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      to: phone,
      message: `Your SAHA verification code is ${otp}.`,
    }),
  });
  if (!sent.ok) return new Response('sms_delivery_failed', { status: 502 });
  return new Response(JSON.stringify({}), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
