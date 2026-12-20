import assert from 'node:assert/strict';
import test from 'node:test';
import { mkdtempSync, rmSync } from 'node:fs';
import { DatabaseSync } from 'node:sqlite';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createService } from '../server/service.mjs';
import {
  syncWebsiteApplicationsToApp
} from '../server/application-sync.mjs';

const application = (overrides = {}) => ({
  id: 'job-1_firebase-customer-1',
  data: () => ({
    jobId: 'job-1',
    customerId: 'firebase-customer-1',
    customerName: 'Avery Stone',
    message: 'I would love to help the Clinch team.',
    createdAt: '2026-12-01T10:00:00.000Z',
    ...overrides
  })
});

test('imports website applications idempotently without local user records', () => {
  const db = new DatabaseSync(':memory:');
  try {
    const docs = [application()];
    const preview = syncWebsiteApplicationsToApp(db, docs, { dryRun: true });
    assert.deepEqual(
      { added: preview.added, updated: preview.updated, errors: preview.errors },
      { added: 1, updated: 0, errors: [] }
    );
    assert.equal(
      db.prepare('SELECT COUNT(*) AS count FROM website_applications').get().count,
      0
    );

    const imported = syncWebsiteApplicationsToApp(db, docs);
    assert.deepEqual(
      { added: imported.added, updated: imported.updated, unchanged: imported.unchanged },
      { added: 1, updated: 0, unchanged: 0 }
    );
    const repeated = syncWebsiteApplicationsToApp(db, docs);
    assert.equal(repeated.unchanged, 1);

    const update = syncWebsiteApplicationsToApp(db, [
      application({ status: 'reviewed' })
    ]);
    assert.equal(update.updated, 1);
    assert.deepEqual(
      { ...db.prepare('SELECT customerId,status FROM website_applications').get() },
      { customerId: 'firebase-customer-1', status: 'reviewed' }
    );
  } finally {
    db.close();
  }
});

test('owner snapshot includes imported website applications', async () => {
  const directory = mkdtempSync(join(tmpdir(), 'clinch-applications-'));
  const dbPath = join(directory, 'clinch.sqlite');
  const service = await createService({
    dbPath,
    ownerEmail: 'owner@example.test',
    ownerPassword: 'a-long-test-password'
  });
  const syncDb = new DatabaseSync(dbPath);
  try {
    syncWebsiteApplicationsToApp(syncDb, [application()]);
    const login = await service.login({
      role: 'owner',
      email: 'owner@example.test',
      password: 'a-long-test-password',
      client: 'native'
    });
    const owner = service.authenticate(login.token, 'native').user;

    assert.deepEqual(service.snapshot(owner).applications.map(row => ({ ...row })), [{
      id: 'job-1_firebase-customer-1',
      jobId: 'job-1',
      customerId: 'firebase-customer-1',
      customerName: 'Avery Stone',
      message: 'I would love to help the Clinch team.',
      status: 'received',
      createdAt: '2026-12-01T10:00:00.000Z',
      source: 'website'
    }]);
  } finally {
    syncDb.close();
    service.close();
    rmSync(directory, { recursive: true, force: true });
  }
});

test('reports malformed website applications without importing them', () => {
  const db = new DatabaseSync(':memory:');
  try {
    const result = syncWebsiteApplicationsToApp(db, [
      {
        id: 'missing-fields',
        data: () => ({
          jobId: 'job-1',
          customerName: 'Avery Stone',
          message: 'A valid application message.'
        })
      }
    ]);
    assert.equal(result.errors.length, 1);
    assert.equal(result.errors[0].id, 'missing-fields');
    assert.match(result.errors[0].message, /customerId/);
    assert.equal(
      db.prepare('SELECT COUNT(*) AS count FROM website_applications').get().count,
      0
    );
  } finally {
    db.close();
  }
});
