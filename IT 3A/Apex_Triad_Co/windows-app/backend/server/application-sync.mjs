function requiredText(value, label, max) {
  if (typeof value !== 'string' || !value.trim() || value.length > max) {
    throw new Error(`${label} is missing or invalid.`);
  }
  return value.trim();
}

function applicationDate(value) {
  let date;
  if (typeof value === 'string') {
    date = new Date(value);
  } else if (value instanceof Date) {
    date = value;
  } else if (value && typeof value.toDate === 'function') {
    date = value.toDate();
  }
  if (!(date instanceof Date) || !Number.isFinite(date.getTime())) {
    throw new Error('createdAt is missing or invalid.');
  }
  return date.toISOString();
}

export function normalizeWebsiteApplication(id, data) {
  if (typeof id !== 'string' || !id || id.length > 256 ||
      !data || typeof data !== 'object' || Array.isArray(data)) {
    throw new Error('Application document is invalid.');
  }
  if (typeof data.message !== 'string' || data.message.length > 2000) {
    throw new Error('message is missing or invalid.');
  }
  if (data.status != null &&
      (typeof data.status !== 'string' || data.status.length > 40)) {
    throw new Error('status is invalid.');
  }
  return {
    id,
    jobId: requiredText(data.jobId, 'jobId', 128),
    customerId: requiredText(data.customerId, 'customerId', 128),
    customerName: requiredText(data.customerName, 'customerName', 160),
    message: data.message.trim(),
    status: data.status?.trim() || 'received',
    createdAt: applicationDate(data.createdAt)
  };
}

export function ensureWebsiteApplicationsSchema(db) {
  db.exec(`CREATE TABLE IF NOT EXISTS website_applications(
    id TEXT PRIMARY KEY,
    jobId TEXT NOT NULL,
    customerId TEXT NOT NULL,
    customerName TEXT NOT NULL,
    message TEXT NOT NULL,
    status TEXT NOT NULL,
    createdAt TEXT NOT NULL
  );
  CREATE INDEX IF NOT EXISTS website_applications_created
    ON website_applications(createdAt DESC);`);
}

export function syncWebsiteApplicationsToApp(db, documents, { dryRun = false } = {}) {
  ensureWebsiteApplicationsSchema(db);
  const select = db.prepare(`SELECT id,jobId,customerId,customerName,message,status,createdAt
    FROM website_applications WHERE id=?`);
  const upsert = db.prepare(`INSERT INTO website_applications
    (id,jobId,customerId,customerName,message,status,createdAt)
    VALUES(?,?,?,?,?,?,?)
    ON CONFLICT(id) DO UPDATE SET
      jobId=excluded.jobId,
      customerId=excluded.customerId,
      customerName=excluded.customerName,
      message=excluded.message,
      status=excluded.status,
      createdAt=excluded.createdAt`);
  let added = 0;
  let updated = 0;
  let unchanged = 0;
  const errors = [];

  for (const document of documents) {
    let application;
    try {
      application = normalizeWebsiteApplication(document.id, document.data());
    } catch (error) {
      errors.push({ id: document.id, message: error.message });
      continue;
    }

    const current = select.get(application.id);
    if (current &&
        ['jobId', 'customerId', 'customerName', 'message', 'status', 'createdAt']
          .every(key => current[key] === application[key])) {
      unchanged++;
      continue;
    }

    if (current) updated++;
    else added++;
    if (!dryRun) {
      upsert.run(
        application.id,
        application.jobId,
        application.customerId,
        application.customerName,
        application.message,
        application.status,
        application.createdAt
      );
    }
  }

  return { total: documents.length, added, updated, unchanged, errors };
}
