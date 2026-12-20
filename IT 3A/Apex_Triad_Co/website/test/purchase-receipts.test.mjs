import assert from 'node:assert/strict';
import test from 'node:test';

const escapeHTML = value => String(value ?? '').replace(/[&<>"']/g, character => ({
  '&': '&amp;',
  '<': '&lt;',
  '>': '&gt;',
  '"': '&quot;',
  "'": '&#39;'
})[character]);

globalThis.ClinchIcons = { icon: name => `<span>${escapeHTML(name)}</span>`, logo: 'Clinch' };
globalThis.ClinchDomain = {
  money: value => String(value),
  escapeHTML,
  formatDate: () => '',
  hour: value => String(value),
  calendarCells: () => [],
  reservationTotal: () => 0,
  isCollectibleBooking: () => false,
  cartTotal: () => 0,
  phtDate: () => '2026-11-30',
  minStartHourForDate: () => 8
};

await import('../views.js');
const views = globalThis.ClinchViews;

test('supplier receipt navigation is owner-only', () => {
  assert.ok(views.navItems('owner').some(([, , label]) => label === 'Supplier receipts'));
  assert.ok(!views.navItems('employee').some(([, , label]) => label === 'Supplier receipts'));
});

test('supplier receipt history renders reviewed details as escaped content', () => {
  const html = views.shellView({
    user: { id: 'owner', name: 'Owner', role: 'owner' },
    page: 'purchaseReceipts',
    snapshot: {
      demo: false,
      purchaseReceipts: [{
        id: 'receipt-1',
        merchant: '<script>alert(1)</script>',
        date: '2026-11-29',
        currency: 'PHP',
        subtotal: '100.00',
        tax: '12.00',
        total: '112.00',
        lineItems: [{ description: 'Paper', quantity: '2', unitPrice: '50.00', amount: '100.00' }],
        createdAt: '2026-11-29T10:00:00.000Z'
      }]
    },
    localDemo: false,
    offline: false,
    loading: false,
    terminal: { enabled: false }
  });

  assert.match(html, /Supplier receipts/);
  assert.match(html, /&lt;script&gt;alert\(1\)&lt;\/script&gt;/);
  assert.match(html, /PHP 112\.00/);
  assert.match(html, /Paper/);
  assert.doesNotMatch(html, /<script>alert\(1\)<\/script>/);
});

test('supplier receipt page surfaces Firestore access errors instead of showing an empty history', () => {
  const html = views.shellView({
    user: { id: 'owner', name: 'Owner', role: 'owner' },
    page: 'purchaseReceipts',
    snapshot: {
      demo: false,
      purchaseReceipts: [],
      purchaseReceiptsError: 'Could not read Firestore purchaseReceipts. Check the deployed Firestore rules and your account role.'
    },
    localDemo: false,
    offline: false,
    loading: false,
    terminal: { enabled: false }
  });

  assert.match(html, /Could not read Firestore purchaseReceipts/);
  assert.doesNotMatch(html, /No supplier receipts yet/);
});
