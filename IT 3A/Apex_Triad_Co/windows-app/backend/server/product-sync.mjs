export function openProductSource(db) {
  db.exec(`CREATE TABLE IF NOT EXISTS product_change_journal(
    seq INTEGER PRIMARY KEY AUTOINCREMENT, productId TEXT NOT NULL, data TEXT NOT NULL)`);
  const page = db.prepare(
    'SELECT seq,productId,data FROM product_change_journal WHERE seq>? ORDER BY seq LIMIT 101');
  const cursor = () => Number(db.prepare(
    "SELECT value FROM meta WHERE key='productMirrorSeq'").get()?.value ?? 0);
  const save = db.prepare(
    "INSERT INTO meta(key,value) VALUES('productMirrorSeq',?) ON CONFLICT(key) DO UPDATE SET value=excluded.value");
  return {
    read() {
      const rows = page.all(cursor());
      return {
        changes: rows.slice(0, 100).map(row => ({
          seq: row.seq, productId: row.productId, data: JSON.parse(row.data)
        })),
        more: rows.length > 100
      };
    },
    acknowledge(seq) {
      save.run(String(seq));
    }
  };
}

function sameFields(actual, expected) {
  return Object.entries(expected).every(([key, value]) => actual[key] === value);
}

function normalizeProduct(id, data) {
  if (!id || id.length > 40 || typeof data.name !== 'string' || !data.name.trim() ||
      typeof data.category !== 'string' || !data.category.trim() ||
      !Number.isSafeInteger(data.price) || data.price < 0 ||
      !Number.isSafeInteger(data.stock) || data.stock < 0) {
    throw new Error(`Firestore product ${id || '(missing id)'} has invalid catalog fields.`);
  }
  return {
    id,
    name: data.name.trim(),
    category: data.category.trim(),
    price: data.price,
    stock: data.stock
  };
}

export async function mirrorProductsToWebsite(source, firestore, { dryRun = true } = {}) {
  const batch = source.read();
  if (dryRun) {
    return {
      changes: batch.changes.length,
      more: batch.more,
      preview: batch.changes[0] ?? null
    };
  }

  let copied = 0;
  for (const change of batch.changes) {
    const ref = firestore.doc(`products/${change.productId}`);
    await firestore.runTransaction(async tx => {
      const current = await tx.get(ref);
      if (Object.hasOwn(change.data, 'id')) {
        if (current.exists) {
          if (sameFields(current.data(), change.data)) return;
          throw new Error(`Product ${change.productId} already exists on the website with different data.`);
        }
        tx.create(ref, change.data);
        return;
      }
      if (!current.exists) {
        throw new Error(`Product ${change.productId} is missing from the website; app edit was not copied.`);
      }
      tx.update(ref, change.data);
    });
    source.acknowledge(change.seq);
    copied++;
  }
  return { changes: copied, more: batch.more, preview: null };
}

export async function syncWebsiteProductsToApp(db, firestore, { dryRun = true } = {}) {
  const docs = (await firestore.collection('products').get()).docs;
  const products = docs.map(doc => normalizeProduct(doc.id, doc.data()));
  const find = db.prepare('SELECT id,name,category,price,stock FROM products WHERE id=?');
  const changes = products.filter(product => {
    const current = find.get(product.id);
    return !current || !sameFields(current, product);
  });
  const added = changes.filter(product => !find.get(product.id)).length;
  const updated = changes.length - added;

  if (dryRun) {
    return { products: products.length, added, updated, preview: changes[0] ?? null };
  }

  db.exec('BEGIN IMMEDIATE');
  try {
    const insert = db.prepare(
      'INSERT INTO products(id,name,category,price,stock,version) VALUES(?,?,?,?,?,1)');
    const update = db.prepare(
      'UPDATE products SET name=?,category=?,price=?,stock=?,version=version+1 WHERE id=?');
    for (const product of changes) {
      if (find.get(product.id)) {
        update.run(product.name, product.category, product.price, product.stock, product.id);
      } else {
        insert.run(product.id, product.name, product.category, product.price, product.stock);
      }
    }
    if (changes.length) {
      db.prepare("UPDATE meta SET value=CAST(value AS INTEGER)+1 WHERE key='revision'").run();
    }
    db.exec('COMMIT');
  } catch (error) {
    db.exec('ROLLBACK');
    throw error;
  }
  return { products: products.length, added, updated, preview: null };
}
