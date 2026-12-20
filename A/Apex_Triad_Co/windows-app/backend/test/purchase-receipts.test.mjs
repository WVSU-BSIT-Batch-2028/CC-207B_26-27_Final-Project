import assert from 'node:assert/strict';
import test from 'node:test';
import { createHttpServer } from '../server/http.mjs';
import { ApiError, createService } from '../server/service.mjs';

const receipt = {
  operationId: 'receipt-test-1',
  merchant: 'Acme Market',
  date: '2026-11-30',
  currency: 'PHP',
  subtotal: '1000.00',
  tax: '120.00',
  total: '1120.00',
  lineItems: [{
    description: 'Coffee beans',
    quantity: '2',
    unitPrice: '500.00',
    amount: '1000.00'
  }]
};

async function setup() {
  const service = await createService({
    dbPath: ':memory:',
    ownerEmail: 'owner@example.test',
    ownerPassword: 'a-long-test-password'
  });
  const login = await service.login({
    role: 'owner',
    email: 'owner@example.test',
    password: 'a-long-test-password',
    client: 'native'
  });
  const server = createHttpServer({ service });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  return {
    service,
    server,
    baseUrl,
    token: login.token,
    owner: service.authenticate(login.token, 'native').user,
    close: async () => {
      await new Promise(resolve => server.close(resolve));
      service.close();
    }
  };
}

test('owner can persist reviewed receipt fields without retaining an image', async () => {
  const context = await setup();
  try {
    const response = await fetch(`${context.baseUrl}/api/purchase-receipts`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${context.token}`,
        'Content-Type': 'application/json'
      },
      body: JSON.stringify(receipt)
    });
    assert.equal(response.status, 201);
    const result = await response.json();
    assert.equal(result.merchant, 'Acme Market');
    assert.equal(result.total, '1120.00');
    assert.equal(result.lineItems.length, 1);
    assert.equal(Object.hasOwn(result, 'imageBase64'), false);

    const snapshot = context.service.snapshot(context.owner);
    assert.equal(snapshot.purchaseReceipts.length, 1);
    assert.equal(snapshot.purchaseReceipts[0].merchant, 'Acme Market');
    assert.equal(Object.hasOwn(snapshot.purchaseReceipts[0], 'imageBase64'), false);
  } finally {
    await context.close();
  }
});

test('receipt endpoint rejects unauthenticated and non-owner writes', async () => {
  const context = await setup();
  try {
    const missing = await fetch(`${context.baseUrl}/api/purchase-receipts`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify(receipt)
    });
    assert.equal(missing.status, 401);

    assert.throws(
      () => context.service.createPurchaseReceipt(
        { id: 'employee-1', role: 'employee', name: 'Employee' },
        receipt
      ),
      error => error instanceof ApiError && error.status === 403
    );
  } finally {
    await context.close();
  }
});

test('receipt endpoint rejects image fields and invalid receipt data', async () => {
  const context = await setup();
  try {
    for (const invalid of [
      { ...receipt, imageBase64: 'must-not-be-saved' },
      { ...receipt, total: '' },
      { ...receipt, currency: 'PESO' },
      { ...receipt, date: 'not-a-date' }
    ]) {
      const response = await fetch(`${context.baseUrl}/api/purchase-receipts`, {
        method: 'POST',
        headers: {
          Authorization: `Bearer ${context.token}`,
          'Content-Type': 'application/json'
        },
        body: JSON.stringify(invalid)
      });
      assert.equal(response.status, 400);
    }
  } finally {
    await context.close();
  }
});

test('idempotent retries do not create duplicate purchase receipts', async () => {
  const context = await setup();
  try {
    const first = context.service.createPurchaseReceipt(context.owner, receipt);
    const retry = context.service.createPurchaseReceipt(context.owner, receipt);
    assert.deepEqual(retry, first);
    assert.equal(context.service.snapshot(context.owner).purchaseReceipts.length, 1);
  } finally {
    await context.close();
  }
});
