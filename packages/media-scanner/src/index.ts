import { createHash } from 'node:crypto';
import { spawn } from 'node:child_process';

const MAX_SCAN_BYTES = 10 * 1024 * 1024;
const SCAN_TIMEOUT_MS = 60_000;
const MAX_SIGNATURE_AGE_MS = 7 * 24 * 60 * 60 * 1000;
const MAX_CLOCK_SKEW_MS = 24 * 60 * 60 * 1000;
const VERSION_CACHE_MS = 60 * 1000;

export type MalwareScanResult = {
  status: 'clean' | 'infected';
  sha256: string;
  engineVersion: string;
};

export class MalwareScannerUnavailableError extends Error {
  constructor() {
    super('The malware scanner is unavailable or failed.');
    this.name = 'MalwareScannerUnavailableError';
  }
}

function scannerCommand() {
  return process.env.CLAMSCAN_PATH?.trim() || 'clamscan';
}

function runClam(args: string[], input?: Buffer): Promise<{ code: number; output: string }> {
  return new Promise((resolve, reject) => {
    let child;
    try {
      child = spawn(scannerCommand(), args, { stdio: ['pipe', 'pipe', 'ignore'] });
    } catch {
      reject(new MalwareScannerUnavailableError());
      return;
    }

    let output = '';
    const timer = setTimeout(() => {
      child.kill('SIGKILL');
      reject(new MalwareScannerUnavailableError());
    }, SCAN_TIMEOUT_MS);
    timer.unref?.();

    child.stdout.setEncoding('utf8');
    child.stdout.on('data', (chunk: string) => {
      if (output.length < 4096) output += chunk.slice(0, 4096 - output.length);
    });
    child.once('error', () => {
      clearTimeout(timer);
      reject(new MalwareScannerUnavailableError());
    });
    child.once('close', (code) => {
      clearTimeout(timer);
      if (code === null) {
        reject(new MalwareScannerUnavailableError());
      } else {
        resolve({ code, output: output.trim() });
      }
    });
    child.stdin.on('error', () => undefined);
    child.stdin.end(input);
  });
}

let versionCache:
  | { checkedAt: number; promise: Promise<string> }
  | undefined;

async function getEngineVersion() {
  if (!versionCache || Date.now() - versionCache.checkedAt >= VERSION_CACHE_MS) {
    versionCache = {
      checkedAt: Date.now(),
      promise: runClam(['--version']).then(({ code, output }) => {
        const signatureDateText = output.match(/\/(\d+)\/([^/]+)$/)?.[2];
        const signatureDate = signatureDateText ? Date.parse(signatureDateText) : NaN;
        const age = Date.now() - signatureDate;
        if (
          code !== 0 || !output || output.length > 200 ||
          !Number.isFinite(signatureDate) ||
          age > MAX_SIGNATURE_AGE_MS || age < -MAX_CLOCK_SKEW_MS
        ) {
          throw new MalwareScannerUnavailableError();
        }
        return output;
      }),
    };
  }
  const current = versionCache;
  try {
    return await current.promise;
  } catch {
    if (versionCache === current) versionCache = undefined;
    throw new MalwareScannerUnavailableError();
  }
}

export async function scanImageBytes(bytes: Buffer): Promise<MalwareScanResult> {
  if (bytes.length < 1 || bytes.length > MAX_SCAN_BYTES) {
    throw new MalwareScannerUnavailableError();
  }
  const engineVersion = await getEngineVersion();
  const { code } = await runClam(['--no-summary', '--stdout', '-'], bytes);
  if (code !== 0 && code !== 1) throw new MalwareScannerUnavailableError();
  return {
    status: code === 0 ? 'clean' : 'infected',
    sha256: createHash('sha256').update(bytes).digest('hex'),
    engineVersion,
  };
}

export function scanEvidenceReference(results: MalwareScanResult[]) {
  if (results.length === 0 || results.some((result) => result.status !== 'clean')) {
    throw new MalwareScannerUnavailableError();
  }
  const engineVersion = results[0].engineVersion;
  const digest = createHash('sha256')
    .update(results.map((result) => result.sha256).join(':'))
    .digest('hex');
  return `clamav:${engineVersion.slice(0, 70)}:${digest}`;
}

export function imageSignatureMatches(bytes: Buffer, contentType: string) {
  if (contentType === 'image/jpeg') {
    return bytes.length >= 3 && bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  }
  if (contentType === 'image/png') {
    return bytes.length >= 8 && bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
  }
  if (contentType === 'image/webp') {
    return bytes.length >= 12 && bytes.toString('ascii', 0, 4) === 'RIFF' && bytes.toString('ascii', 8, 12) === 'WEBP';
  }
  if (contentType === 'image/heic') {
    return bytes.length >= 12 && bytes.toString('ascii', 4, 8) === 'ftyp' &&
      ['heic', 'heix', 'hevc', 'hevx', 'mif1', 'msf1'].includes(bytes.toString('ascii', 8, 12));
  }
  return false;
}

export function receiptSignatureMatches(bytes: Buffer, contentType: string) {
  if (contentType === 'application/pdf') {
    return bytes.length >= 8 && bytes.toString('ascii', 0, 5) === '%PDF-';
  }
  return imageSignatureMatches(bytes, contentType);
}
