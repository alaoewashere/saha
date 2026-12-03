import assert from 'node:assert/strict';
import test from 'node:test';
import {
  generateRecoveryCodes,
  hashRecoveryCode,
  isRecoveryCodeFormat,
} from '../lib/recovery-codes.ts';

test('recovery code issuance creates ten unique high-entropy one-time values', () => {
  const codes = generateRecoveryCodes();
  assert.equal(codes.length, 10);
  assert.equal(new Set(codes).size, 10);
  assert.ok(codes.every((code) => isRecoveryCodeFormat(code)));
});

test('storage representation is a SHA-256 digest and rejects malformed input', () => {
  const code = generateRecoveryCodes()[0];
  const digest = hashRecoveryCode(code);
  assert.equal(digest.length, 64);
  assert.notEqual(digest, code);
  assert.equal(isRecoveryCodeFormat(code), true);
  assert.equal(isRecoveryCodeFormat('123456'), false);
  assert.equal(isRecoveryCodeFormat(null), false);
});
