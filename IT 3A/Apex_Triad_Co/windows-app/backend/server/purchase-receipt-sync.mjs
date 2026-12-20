const stable = value => JSON.stringify(value, (_, item) =>
  item && typeof item === 'object' && !Array.isArray(item)
    ? Object.fromEntries(Object.entries(item).sort(([a], [b]) => a.localeCompare(b)))
    : item);

export function openPurchaseReceiptSource(db) {
  if (!db.prepare("SELECT 1 FROM sqlite_master WHERE type='table' AND name='purchase_receipts'").get()) {
    throw new Error('The API database has no purchase receipt table. Start the API with the intended database first.');
  }
  const cursor = () => db.prepare(
    "SELECT value FROM meta WHERE key='purchaseReceiptMirrorCreatedAt'").get()?.value ?? '';
  const cursorId = () => db.prepare(
    "SELECT value FROM meta WHERE key='purchaseReceiptMirrorId'").get()?.value ?? '';
  const page = db.prepare(`SELECT id,merchant,receiptDate AS date,currency,subtotal,tax,total,lineItems,createdAt
    FROM purchase_receipts
    WHERE createdAt>? OR (createdAt=? AND id>?)
    ORDER BY createdAt,id LIMIT 101`);
  const save = db.prepare(
    'INSERT INTO meta(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value');
  return {
    read() {
      const rows = page.all(cursor(), cursor(), cursorId());
      const receipts = rows.slice(0, 100).map(row => ({
        ...row,
        lineItems: JSON.parse(row.lineItems)
      }));
      const last = receipts.at(-1);
      return {
        receipts,
        more: rows.length > 100,
        cursor: last ? { createdAt: last.createdAt, id: last.id } : null,
        preview: receipts[0] ?? null
      };
    },
    acknowledge(value) {
      save.run('purchaseReceiptMirrorCreatedAt', value.createdAt);
      save.run('purchaseReceiptMirrorId', value.id);
    }
  };
}

export async function mirrorPurchaseReceiptsToWebsite(source, firestore, { dryRun = true } = {}) {
  const batch = source.read();
  if (dryRun) {
    return { receipts: batch.receipts.length, more: batch.more, preview: batch.preview };
  }

  let copied = 0;
  for (const receipt of batch.receipts) {
    const data = {
      id: receipt.id,
      merchant: receipt.merchant,
      date: receipt.date,
      currency: receipt.currency,
      subtotal: receipt.subtotal,
      tax: receipt.tax,
      total: receipt.total,
      lineItems: receipt.lineItems,
      createdAt: receipt.createdAt
    };
    const ref = firestore.doc(`purchaseReceipts/${receipt.id}`);
    await firestore.runTransaction(async tx => {
      const existing = await tx.get(ref);
      if (existing.exists) {
        if (stable(existing.data()) !== stable(data)) {
          throw new Error(`Receipt ${receipt.id} already exists on the website with different data.`);
        }
        return;
      }
      tx.create(ref, data);
    });
    source.acknowledge({ createdAt: receipt.createdAt, id: receipt.id });
    copied++;
  }
  return { receipts: copied, more: batch.more, preview: null };
}
