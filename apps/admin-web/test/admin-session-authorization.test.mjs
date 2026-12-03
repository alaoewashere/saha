import test from 'node:test';
import assert from 'node:assert/strict';
import { isAuthorizedAdminSession } from '../lib/admin-session-authorization.mjs';

test('database role row is accepted only when the RLS-protected lookup succeeds', () => {
  assert.equal(
    isAuthorizedAdminSession({ activeRole: true, roleLookupFailed: false }),
    true,
  );
});

test('missing role and failed role lookup fail closed; AAL is not an authorization input', () => {
  for (const input of [
    { activeRole: false, roleLookupFailed: false },
    { activeRole: true, roleLookupFailed: true },
  ]) {
    assert.equal(isAuthorizedAdminSession(input), false);
  }
  assert.equal(
    isAuthorizedAdminSession({ activeRole: true, roleLookupFailed: false }),
    true,
  );
});
