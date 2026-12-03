import { createClient } from '@supabase/supabase-js';
import { NextRequest, NextResponse } from 'next/server';
import {
  MalwareScannerUnavailableError,
  receiptSignatureMatches,
  scanImageBytes,
} from '@saha/media-scanner';
import { createSupabaseStorageAdminClient } from '../../../../lib/supabase/storage-admin';

export const runtime = 'nodejs';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function allowedOrigin(request: NextRequest) {
  const origin = request.headers.get('origin');
  if (!origin) return null;
  const allowed = (process.env.SAHA_CUSTOMER_APP_ORIGINS ?? '')
    .split(',')
    .map((value) => value.trim())
    .filter(Boolean);
  return allowed.includes(origin) ? origin : null;
}

function corsHeaders(request: NextRequest) {
  const origin = allowedOrigin(request);
  const headers = new Headers();
  if (origin) {
    headers.set('Access-Control-Allow-Origin', origin);
    headers.set('Access-Control-Allow-Headers', 'authorization, content-type');
    headers.set('Access-Control-Allow-Methods', 'POST, OPTIONS');
    headers.set('Access-Control-Max-Age', '600');
    headers.set('Vary', 'Origin');
  }
  return headers;
}

function response(request: NextRequest, status: number, message: string) {
  const headers = corsHeaders(request);
  headers.set('Cache-Control', 'no-store');
  headers.set('X-Content-Type-Options', 'nosniff');
  return NextResponse.json({ error: message }, {
    status,
    headers,
  });
}

export async function OPTIONS(request: NextRequest) {
  if (request.headers.get('origin') && !allowedOrigin(request)) {
    return response(request, 403, 'origin_not_allowed');
  }
  return new NextResponse(null, { status: 204, headers: corsHeaders(request) });
}

export async function POST(request: NextRequest) {
  const authorization = request.headers.get('authorization') ?? '';
  const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return response(request, 401, 'sign_in_required');

  let body: { bookingId?: unknown; storagePath?: unknown };
  try {
    const rawBody = await request.text();
    if (rawBody.length > 4096) return response(request, 413, 'invalid_request');
    body = JSON.parse(rawBody) as { bookingId?: unknown; storagePath?: unknown };
  } catch {
    return response(request, 400, 'invalid_request');
  }
  const bookingId = typeof body.bookingId === 'string' ? body.bookingId : '';
  const storagePath = typeof body.storagePath === 'string' ? body.storagePath : '';
  if (
    !uuid.test(bookingId) || storagePath.length > 1024 ||
    !new RegExp(`^${bookingId}/[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\\.(jpg|png|pdf)$`, 'i').test(storagePath)
  ) return response(request, 400, 'invalid_request');

  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const publishableKey = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !publishableKey) return response(request, 503, 'scanner_unavailable');

  const caller = createClient(url, publishableKey, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { autoRefreshToken: false, persistSession: false },
  });
  const { data: authData, error: authError } = await caller.auth.getUser(token);
  if (authError || !authData.user || authData.user.is_anonymous) {
    return response(request, 401, 'sign_in_required');
  }

  const { data: blob, error: downloadError } = await caller.storage
    .from('booking-receipts')
    .download(storagePath);
  if (downloadError || !blob) return response(request, 403, 'receipt_not_accessible');
  const bytes = Buffer.from(await blob.arrayBuffer());
  const contentType = blob.type.toLowerCase();
  if (
    bytes.length < 12 || bytes.length > 10 * 1024 * 1024 ||
    !receiptSignatureMatches(bytes, contentType)
  ) return response(request, 422, 'receipt_file_invalid');

  let scan;
  try {
    scan = await scanImageBytes(bytes);
  } catch (error) {
    if (!(error instanceof MalwareScannerUnavailableError)) {
      console.error('Booking receipt malware scan failed unexpectedly.');
    }
    return response(request, 503, 'scanner_unavailable');
  }

  let storageAdmin;
  try {
    storageAdmin = createSupabaseStorageAdminClient();
  } catch {
    return response(request, 503, 'scanner_unavailable');
  }
  if (scan.status === 'infected') {
    const { error: removalError } = await storageAdmin.storage
      .from('booking-receipts')
      .remove([storagePath]);
    if (removalError) return response(request, 503, 'receipt_cleanup_failed');
    return response(request, 422, 'receipt_scan_blocked');
  }

  const { data: evidenceId, error: evidenceError } = await storageAdmin.rpc('record_media_scan_evidence', {
    p_bucket_id: 'booking-receipts',
    p_object_path: storagePath,
    p_sha256: scan.sha256,
    p_content_type: contentType,
    p_byte_size: bytes.length,
    p_scan_status: scan.status,
    p_scanner_engine: scan.engineVersion,
  });
  if (evidenceError || typeof evidenceId !== 'string') {
    return response(request, 503, 'scanner_unavailable');
  }
  const headers = corsHeaders(request);
  headers.set('Cache-Control', 'no-store');
  headers.set('X-Content-Type-Options', 'nosniff');
  return NextResponse.json({ status: 'clean' }, { headers });
}
