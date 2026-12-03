import test from 'node:test';
import assert from 'node:assert/strict';
import {
  classifyBackendError,
  describeBackendErrors,
} from '../lib/backend-error.ts';

test('backend errors distinguish missing schema, permissions and network failures', () => {
  assert.equal(classifyBackendError({ code: 'PGRST205' }), 'missing-schema');
  assert.equal(classifyBackendError({ code: '42P01' }), 'missing-schema');
  assert.equal(classifyBackendError({ code: '42501' }), 'permission');
  assert.equal(classifyBackendError({ status: 403 }), 'permission');
  assert.equal(classifyBackendError(new TypeError('fetch failed')), 'network');
  assert.equal(
    classifyBackendError({ message: 'unexpected failure' }),
    'unknown',
  );
});

test('backend error summary preserves the most actionable failure and empty data is not an error', () => {
  assert.equal(describeBackendErrors([]), null);
  assert.equal(
    describeBackendErrors([null, { code: 'PGRST205' }]),
    'missing-schema',
  );
  assert.equal(
    describeBackendErrors([{ code: 'PGRST205' }, { code: '42501' }]),
    'permission',
  );
});
