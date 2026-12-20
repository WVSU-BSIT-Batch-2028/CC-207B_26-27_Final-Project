import assert from 'node:assert/strict';
import test from 'node:test';
import { createHttpServer } from '../server/http.mjs';
import { createService } from '../server/service.mjs';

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
  return {
    service,
    server,
    token: login.token,
    baseUrl: `http://127.0.0.1:${server.address().port}`,
    close: async () => {
      await new Promise(resolve => server.close(resolve));
      service.close();
    }
  };
}

test('owner can edit and close vacancies with stale-version protection', async () => {
  const context = await setup();
  const headers = {
    Authorization: `Bearer ${context.token}`,
    'Content-Type': 'application/json'
  };
  try {
    const createdResponse = await fetch(`${context.baseUrl}/api/jobs`, {
      method: 'POST',
      headers,
      body: JSON.stringify({
        title: 'Barista',
        type: 'Part-time',
        description: 'Help guests at the study hub.'
      })
    });
    assert.equal(createdResponse.status, 201);
    const created = await createdResponse.json();
    assert.equal(created.open, 1);
    assert.equal(created.version, 1);

    const update = {
      title: 'Senior barista',
      type: 'Full-time',
      description: 'Welcome guests and keep the hub running.',
      open: false,
      version: created.version
    };
    const updatedResponse = await fetch(`${context.baseUrl}/api/jobs/${created.id}`, {
      method: 'POST',
      headers,
      body: JSON.stringify(update)
    });
    assert.equal(updatedResponse.status, 200);
    const updated = await updatedResponse.json();
    assert.equal(updated.title, 'Senior barista');
    assert.equal(updated.open, 0);
    assert.equal(updated.version, 2);

    const staleResponse = await fetch(`${context.baseUrl}/api/jobs/${created.id}`, {
      method: 'POST',
      headers,
      body: JSON.stringify(update)
    });
    assert.equal(staleResponse.status, 409);
    assert.equal((await staleResponse.json()).code, 'STALE_VERSION');
    assert.equal(context.service.snapshot(
      context.service.authenticate(context.token, 'native').user
    ).jobs[0].title, 'Senior barista');
  } finally {
    await context.close();
  }
});
