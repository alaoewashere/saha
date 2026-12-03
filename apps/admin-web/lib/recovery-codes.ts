import { createHash, randomBytes } from 'node:crypto';

export function generateRecoveryCodes(): string[] {
  const codes = new Set<string>();
  while (codes.size < 10) codes.add(randomBytes(16).toString('hex'));
  return [...codes];
}

export function hashRecoveryCode(code: string): string {
  return createHash('sha256').update(code, 'utf8').digest('hex');
}

export function isRecoveryCodeFormat(code: unknown): code is string {
  return typeof code === 'string' && /^[a-f0-9]{32}$/.test(code);
}
