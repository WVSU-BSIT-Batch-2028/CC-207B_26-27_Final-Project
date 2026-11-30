import assert from 'node:assert/strict';
import test from 'node:test';
import { DatabaseSync } from 'node:sqlite';
import {
  mirrorProductsToWebsite,
  openProductSource,
  syncWebsiteProductsToApp
} from '../server/product-sync.mjs';
import {
  mirrorPurchaseReceiptsToWebsite,
  openPurchaseReceiptSource
} from '../server/purchase-receipt-sync.mjs';

function createDb() {
  const db = new DatabaseSync(':memory:');
  db.exec(`CREATE TABLE meta(key TEXT PRIMARY KEY,value TEXT NOT NULL);
    CREATE TABLE products(id TEXT PRIMARY KEY,name TEXT NOT NULL,category TEXT NOT NULL,
      price INTEGER NOT NULL,stock INTEGER NOT NULL,version INTEGER NOT NULL DEFAULT 1);
    CREATE TABLE purchase_receipts(id TEXT PRIMARY KEY,userId TEXT NOT NULL,merchant TEXT NOT NULL,
      receiptDate TEXT NOT NULL,currency TEXT NOT NULL,subtotal TEXT NOT NULL,tax TEXT NOT NULL,
      total TEXT NOT NULL,lineItems TEXT NOT NULL,createdAt TEXT NOT NULL);
    INSERT INTO meta VALUES('revision','0');`);
  return db;
}

function createFirestore(initial = {}) {
  const documents = new Map(Object.entries(initial));
  const firestore = {
    doc: path => ({ path }),
    collection(name) {
      return {
        async get() {
          const prefix = `${name}/`;
          return {
            docs: [...documents.entries()]
              .filter(([path]) => path.startsWith(prefix))
              .map(([path, value]) => ({
                id: path.slice(prefix.length),
                data: () => structuredClone(value)
              }))
          };
        }
      };
    },
    async runTransaction(work) {
      const writes = [];
      const tx = {
        async get(ref) {
          const value = documents.get(ref.path);
          return { exists: value !== undefined, data: () => structuredClone(value) };
        },
        create(ref, value) { writes.push({ type: 'create', path: ref.path, value }); },
        update(ref, value) { writes.push({ type: 'update', path: ref.path, value }); }
      };
      const result = await work(tx);
      for (const write of writes) {
        if (write.type === 'create' && documents.has(write.path)) {
          throw new Error(`Document ${write.path} already exists.`);
        }
        documents.set(write.path, write.type === 'update'
          ? { ...documents.get(write.path), ...write.value }
          : structuredClone(write.value));
      }
      return result;
    }
  };
  return { firestore, documents };
}

test('Firestore products are imported and refreshed in the app database', async () => {
  const db = createDb();
  const { firestore } = createFirestore({
    'products/existing': { name: 'Updated coffee', category: 'Drinks', price: 250, stock: 7 },
    'products/new-item': { name: 'Notebook', category: 'Supplies', price: 500, stock: 4 }
  });
  db.prepare('INSERT INTO products(id,name,category,price,stock) VALUES(?,?,?,?,?)')
    .run('existing', 'Old coffee', 'Drinks', 200, 1);

  const result = await syncWebsiteProductsToApp(db, firestore, { dryRun: false });

  assert.deepEqual(result, { products: 2, added: 1, updated: 1, preview: null });
  assert.deepEqual(
    db.prepare('SELECT id,name,category,price,stock FROM products ORDER BY id').all().map(row => ({ ...row })),
    [
      { id: 'existing', name: 'Updated coffee', category: 'Drinks', price: 250, stock: 7 },
      { id: 'new-item', name: 'Notebook', category: 'Supplies', price: 500, stock: 4 }
    ]
  );
  assert.equal(db.prepare("SELECT value FROM meta WHERE key='revision'").get().value, '1');
  db.close();
});

test('app product edits mirror to Firestore and acknowledge only successful writes', async () => {
  const db = createDb();
  const { firestore, documents } = createFirestore();
  const source = openProductSource(db);
  db.prepare('INSERT INTO product_change_journal(productId,data) VALUES(?,?)')
    .run('new-item', JSON.stringify({
      id: 'new-item', name: 'Notebook', category: 'Supplies', price: 500, stock: 4
    }));

  const result = await mirrorProductsToWebsite(source, firestore, { dryRun: false });

  assert.equal(result.changes, 1);
  assert.equal(documents.get('products/new-item').price, 500);
  assert.equal(source.read().changes.length, 0);
  db.close();
});

test('reviewed receipts mirror without image data and advance the cursor', async () => {
  const db = createDb();
  const { firestore, documents } = createFirestore();
  db.prepare('INSERT INTO purchase_receipts VALUES(?,?,?,?,?,?,?,?,?,?)').run(
    'receipt-1', 'owner-1', 'Market', '2026-11-29', 'PHP', '100.00', '12.00',
    '112.00', JSON.stringify([{ description: 'Paper', quantity: '2', unitPrice: '50.00', amount: '100.00' }]),
    '2026-11-29T10:00:00.000Z'
  );
  const source = openPurchaseReceiptSource(db);

  const result = await mirrorPurchaseReceiptsToWebsite(source, firestore, { dryRun: false });

  assert.equal(result.receipts, 1);
  assert.equal(documents.get('purchaseReceipts/receipt-1').total, '112.00');
  assert.equal(Object.hasOwn(documents.get('purchaseReceipts/receipt-1'), 'imageBase64'), false);
  assert.equal(source.read().receipts.length, 0);
  db.close();
});

test('receipt conflicts do not advance the sync cursor', async () => {
  const db = createDb();
  const { firestore } = createFirestore({
    'purchaseReceipts/receipt-1': { id: 'receipt-1', merchant: 'Different receipt' }
  });
  db.prepare('INSERT INTO purchase_receipts VALUES(?,?,?,?,?,?,?,?,?,?)').run(
    'receipt-1', 'owner-1', 'Market', '2026-11-29', 'PHP', '100.00', '12.00',
    '112.00', '[]', '2026-11-29T10:00:00.000Z'
  );
  const source = openPurchaseReceiptSource(db);

  await assert.rejects(
    mirrorPurchaseReceiptsToWebsite(source, firestore, { dryRun: false }),
    /already exists on the website with different data/
  );
  assert.equal(source.read().receipts.length, 1);
  db.close();
});
