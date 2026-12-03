import { createClient } from '@supabase/supabase-js';
import { NextRequest, NextResponse } from 'next/server';
import { MalwareScannerUnavailableError, receiptSignatureMatches, scanImageBytes } from '@saha/media-scanner';
import { createSupabaseStorageAdminClient } from '../../../../lib/supabase/storage-admin';

export const runtime = 'nodejs';
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
function json(status: number, value: Record<string, string>) {
  return NextResponse.json(value, { status, headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff' } });
}

export async function POST(request: NextRequest) {
  const token = request.headers.get('authorization')?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return json(401, { error: 'sign_in_required' });
  let body: { venueId?: unknown; storagePath?: unknown };
  try {
    const raw = await request.text();
    if (raw.length > 4096) return json(413, { error: 'invalid_request' });
    body = JSON.parse(raw) as typeof body;
  } catch { return json(400, { error: 'invalid_request' }); }
  const venueId = typeof body.venueId === 'string' ? body.venueId : '';
  const storagePath = typeof body.storagePath === 'string' ? body.storagePath : '';
  if (!uuid.test(venueId) || storagePath.length > 1024 || !new RegExp(`^${venueId}/[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\\.(jpg|png|pdf)$`, 'i').test(storagePath)) {
    return json(400, { error: 'invalid_request' });
  }
  const url = process.env.NEXT_PUBLIC_SUPABASE_URL;
  const key = process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key) return json(503, { error: 'scanner_unavailable' });
  const caller = createClient(url, key, { global: { headers: { Authorization: `Bearer ${token}` } }, auth: { autoRefreshToken: false, persistSession: false } });
  const { data: auth, error: authError } = await caller.auth.getUser(token);
  if (authError || !auth.user || auth.user.is_anonymous) return json(401, { error: 'sign_in_required' });
  const { error: ownerError } = await caller.rpc('owner_get_subscription_proof_state', { p_venue: venueId });
  if (ownerError) return json(403, { error: 'proof_not_accessible' });
  let admin;
  try { admin = createSupabaseStorageAdminClient(); } catch { return json(503, { error: 'scanner_unavailable' }); }
  const { data: blob, error: downloadError } = await admin.storage.from('subscription-proofs').download(storagePath);
  if (downloadError || !blob) return json(403, { error: 'proof_not_accessible' });
  const bytes = Buffer.from(await blob.arrayBuffer());
  const contentType = blob.type.toLowerCase();
  if (bytes.length < 12 || bytes.length > 10 * 1024 * 1024 || !receiptSignatureMatches(bytes, contentType)) return json(422, { error: 'proof_file_invalid' });
  let scan;
  try { scan = await scanImageBytes(bytes); }
  catch (error) {
    if (!(error instanceof MalwareScannerUnavailableError)) console.error('Subscription proof malware scan failed unexpectedly.');
    return json(503, { error: 'scanner_unavailable' });
  }
  if (scan.status === 'infected') {
    const { error } = await admin.storage.from('subscription-proofs').remove([storagePath]);
    return error ? json(503, { error: 'proof_cleanup_failed' }) : json(422, { error: 'proof_scan_blocked' });
  }
  const { error } = await admin.rpc('record_media_scan_evidence', {
    p_bucket_id: 'subscription-proofs', p_object_path: storagePath, p_sha256: scan.sha256,
    p_content_type: contentType, p_byte_size: bytes.length, p_scan_status: scan.status, p_scanner_engine: scan.engineVersion,
  });
  return error ? json(503, { error: 'scanner_unavailable' }) : json(200, { status: 'clean' });
}
