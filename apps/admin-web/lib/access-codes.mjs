import { randomBytes } from 'node:crypto';

export function generateSuperAdminAccessCodes() {
  const codes = new Set();
  // 96 bits of CSPRNG entropy in a copyable 16-character base64url string.
  while (codes.size < 3) codes.add(randomBytes(12).toString('base64url'));
  return [...codes];
}

export function isSuperAdminAccessCode(value) {
  return (
    typeof value === 'string' &&
    /^(?:[A-Za-z0-9_-]{16}|[A-Za-z0-9_-]{43})$/.test(value)
  );
}
