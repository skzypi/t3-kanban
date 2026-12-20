import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isAllowedRequest } from '../src/guard.js';

const ok = { method: 'GET', host: 'localhost:3780', origin: undefined, contentType: undefined };

test('local GET allowed', () => {
  assert.equal(isAllowedRequest(ok, 3780), true);
  assert.equal(isAllowedRequest({ ...ok, host: '127.0.0.1:3780' }, 3780), true);
});
test('rebound host rejected', () => {
  assert.equal(isAllowedRequest({ ...ok, host: 'evil.example:3780' }, 3780), false);
});
test('POST needs JSON content type and local origin', () => {
  const post = { ...ok, method: 'POST', contentType: 'application/json', origin: 'http://localhost:3780' };
  assert.equal(isAllowedRequest(post, 3780), true);
  assert.equal(isAllowedRequest({ ...post, contentType: 'text/plain' }, 3780), false);
  assert.equal(isAllowedRequest({ ...post, origin: 'https://evil.example' }, 3780), false);
  assert.equal(isAllowedRequest({ ...post, origin: undefined }, 3780), true);
});
