import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';
import test from 'node:test';

const source = readFileSync(new URL('../views.js', import.meta.url), 'utf8');
const sandbox = {
  ClinchIcons: { icon: () => '', logo: '' },
  ClinchDomain: {
    money: () => '',
    escapeHTML: value => String(value ?? ''),
    formatDate: () => '',
    hour: () => '',
    calendarCells: () => [],
    reservationTotal: () => 0,
    isCollectibleBooking: () => false,
    cartTotal: () => 0,
    phtDate: date => new Intl.DateTimeFormat('en-CA', {
      timeZone: 'Asia/Manila',
      year: 'numeric',
      month: '2-digit',
      day: '2-digit',
    }).format(date),
    minStartHourForDate: () => 0,
  },
};
runInNewContext(source, sandbox);

const entries = [
  {
    action: 'sale.create',
    actorName: 'Eliza Owner',
    details: { reference: 'TX-100', product: 'Coffee' },
    createdAt: '2026-12-01T04:30:00Z',
  },
  {
    action: 'booking.create',
    actor: 'Front Desk',
    detail: 'CL-200',
    createdAt: '2026-11-30T15:00:00Z',
  },
  {
    action: 'sale.create',
    actor: 'System',
    detail: 'TX-101',
    createdAt: 'invalid-date',
  },
];

test('searches audit action, actor, and details case-insensitively', () => {
  const filtered = sandbox.ClinchViews.filterAuditEntries(entries, {
    search: 'coffee',
  });

  assert.deepEqual(filtered.map(entry => entry.action), ['sale.create']);
});

test('shows a plain-language activity label', () => {
  assert.equal(
    sandbox.ClinchViews.auditActionLabel('booking.create'),
    'Reservation created',
  );
});

test('combines exact action and inclusive PHT date filters', () => {
  const filtered = sandbox.ClinchViews.filterAuditEntries(entries, {
    action: 'sale.create',
    from: '2026-12-01',
    to: '2026-12-01',
  });

  assert.equal(filtered.length, 1);
  assert.equal(filtered[0].details.reference, 'TX-100');
});

test('excludes invalid timestamps when filtering by date', () => {
  const filtered = sandbox.ClinchViews.filterAuditEntries(entries, {
    from: '2026-12-01',
    to: '2026-12-01',
  });

  assert.equal(filtered.some(entry => entry.createdAt === 'invalid-date'), false);
});

test('owner careers view exposes vacancy editing and closed status', () => {
  const html = sandbox.ClinchViews.shellView({
    user: { id: 'owner-1', name: 'Owner', role: 'owner' },
    page: 'team',
    snapshot: {
      employees: [],
      jobs: [{
        id: 'job-1',
        title: 'Barista',
        type: 'Part-time',
        description: 'Help guests',
        open: false,
      }],
      applications: [],
    },
    loading: false,
  });

  assert.match(html, /data-action="edit-job" data-id="job-1"/);
  assert.match(html, />closed</);

  const careers = sandbox.ClinchViews.shellView({
    user: { id: 'customer-1', name: 'Customer', role: 'customer' },
    page: 'jobs',
    snapshot: {
      jobs: [{
        id: 'job-1',
        title: 'Barista',
        type: 'Part-time',
        description: 'Help guests',
        open: false,
      }],
      applications: [],
    },
    loading: false,
  });
  assert.doesNotMatch(careers, /Barista/);
});
