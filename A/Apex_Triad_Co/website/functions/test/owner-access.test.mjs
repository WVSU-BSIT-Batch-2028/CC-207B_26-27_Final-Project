import test from 'node:test';
import assert from 'node:assert/strict';
import { createOwnerAccessHandler } from '../owner-access.mjs';

function response() {
  return {
    statusCode: 200,
    headers: {},
    body: null,
    set(name, value) {
      this.headers[name] = value;
      return this;
    },
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(body) {
      this.body = body;
      return this;
    }
  };
}

function request(method = 'POST', authorization = '') {
  return { method, get: name => name === 'authorization' ? authorization : undefined };
}

test('requires POST and a bearer token', async () => {
  const handler = createOwnerAccessHandler({
    verifyIdToken: async () => ({ uid: 'owner-1' }),
    getRole: async () => 'owner'
  });
  const wrongMethod = response();
  await handler(request('GET', 'Bearer token'), wrongMethod);
  assert.equal(wrongMethod.statusCode, 405);
  assert.equal(wrongMethod.headers.Allow, 'POST');

  const missingToken = response();
  await handler(request(), missingToken);
  assert.equal(missingToken.statusCode, 401);
});

test('rejects invalid tokens and users without the owner role', async () => {
  const invalid = createOwnerAccessHandler({
    verifyIdToken: async () => {
      const error = new Error('expired');
      error.code = 'auth/id-token-expired';
      throw error;
    },
    getRole: async () => 'owner'
  });
  const invalidResponse = response();
  await invalid(request('POST', 'Bearer expired'), invalidResponse);
  assert.equal(invalidResponse.statusCode, 401);

  const customer = createOwnerAccessHandler({
    verifyIdToken: async () => ({ uid: 'customer-1' }),
    getRole: async () => 'customer'
  });
  const customerResponse = response();
  await customer(request('POST', 'Bearer valid'), customerResponse);
  assert.equal(customerResponse.statusCode, 403);
});

test('accepts a verified owner token and returns its Firebase UID', async () => {
  let tokenArguments;
  const handler = createOwnerAccessHandler({
    verifyIdToken: async (...args) => {
      tokenArguments = args;
      return { uid: 'owner-1' };
    },
    getRole: async uid => uid === 'owner-1' ? 'owner' : null
  });
  const result = response();
  await handler(request('POST', 'Bearer valid'), result);
  assert.deepEqual(tokenArguments, ['valid', true]);
  assert.equal(result.statusCode, 200);
  assert.deepEqual(result.body, { ok: true, uid: 'owner-1' });
});

test('reports identity infrastructure failures as unavailable', async () => {
  const handler = createOwnerAccessHandler({
    verifyIdToken: async () => ({ uid: 'owner-1' }),
    getRole: async () => { throw new Error('Firestore unavailable'); }
  });
  const result = response();
  await handler(request('POST', 'Bearer valid'), result);
  assert.equal(result.statusCode, 503);
});
