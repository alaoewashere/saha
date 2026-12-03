import { NextRequest, NextResponse } from 'next/server';
import { createSupabaseServerClient } from '../../../lib/supabase/server';
import {
  MalwareScannerUnavailableError,
  receiptSignatureMatches,
  scanImageBytes,
} from '@saha/media-scanner';

export const runtime = 'nodejs';

function blockedResponse(status: number, message: string) {
  return new NextResponse(message, {
    status,
    headers: {
      'Cache-Control': 'no-store',
      'Content-Type': 'text/plain; charset=utf-8',
      'Referrer-Policy': 'no-referrer',
      'X-Content-Type-Options': 'nosniff',
    },
  });
}

export async function GET(request: NextRequest) {
  const id = request.nextUrl.searchParams.get('id');
  if (!id || !/^[0-9a-f-]{36}$/i.test(id))
    return new NextResponse(null, { status: 400 });
  const client = await createSupabaseServerClient();
  const {
    data: { user },
  } = await client.auth.getUser();
  if (!user) return new NextResponse(null, { status: 401 });
  const { data: active } = await client.rpc('touch_current_session');
  if (active !== true) return new NextResponse(null, { status: 403 });
  const { data: receipt, error } = await client
    .from('booking_receipts')
    .select('storage_path')
    .eq('id', id)
    .maybeSingle();
  if (error || !receipt) return new NextResponse(null, { status: 404 });
  const { data: blob, error: downloadError } = await client.storage
    .from('booking-receipts')
    .download(receipt.storage_path);
  if (downloadError || !blob) return blockedResponse(503, 'Receipt could not be checked.');
  const bytes = Buffer.from(await blob.arrayBuffer());
  if (
    bytes.length < 12 || bytes.length > 10 * 1024 * 1024 ||
    !receiptSignatureMatches(bytes, blob.type.toLowerCase())
  ) return blockedResponse(422, 'Receipt failed its file checks.');
  try {
    const scan = await scanImageBytes(bytes);
    if (scan.status === 'infected') {
      return blockedResponse(422, 'Receipt was blocked by the automatic security scan.');
    }
  } catch (error) {
    if (error instanceof MalwareScannerUnavailableError) {
      return blockedResponse(503, 'Automatic security scanning is unavailable.');
    }
    throw error;
  }
  const { data, error: storageError } = await client.storage
    .from('booking-receipts')
    .createSignedUrl(receipt.storage_path, 60);
  if (storageError || !data) return new NextResponse(null, { status: 403 });
  return NextResponse.redirect(data.signedUrl, {
    headers: { 'Cache-Control': 'no-store', 'Referrer-Policy': 'no-referrer' },
  });
}
