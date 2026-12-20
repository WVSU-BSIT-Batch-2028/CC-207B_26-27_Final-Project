import { randomUUID } from 'node:crypto';

const FIELDS = ['title', 'type', 'description', 'open'];

function fields(job) {
  return {
    title: job.title,
    type: job.type,
    description: job.description,
    open: Boolean(job.open)
  };
}

function sameFields(left, right) {
  return FIELDS.every(key => left[key] === right[key]);
}

function validateJob(id, data, { defaultOpen = false } = {}) {
  if (typeof id !== 'string' || !id || id.length > 128 ||
      typeof data.title !== 'string' || !data.title.trim() || data.title.length > 120 ||
      typeof data.type !== 'string' || !data.type.trim() || data.type.length > 60 ||
      typeof data.description !== 'string' || !data.description.trim() || data.description.length > 2000) {
    throw new Error(`Job ${id || '(missing id)'} has invalid vacancy fields.`);
  }
  if (data.open !== undefined && typeof data.open !== 'boolean' &&
      data.open !== 0 && data.open !== 1) {
    throw new Error(`Job ${id} has an invalid open/closed status.`);
  }
  const version = data.version === undefined ? 1 : data.version;
  if (!Number.isSafeInteger(version) || version < 1) {
    throw new Error(`Job ${id} has an invalid version.`);
  }
  return {
    id,
    title: data.title.trim(),
    type: data.type.trim(),
    description: data.description.trim(),
    open: data.open === undefined ? defaultOpen : Boolean(data.open),
    version
  };
}

export function normalizeWebsiteJob(id, data) {
  return validateJob(id, data, { defaultOpen: true });
}

function normalizeAppJob(row) {
  return validateJob(row.id, row);
}

export function ensureJobSyncSchema(db) {
  const columns = db.prepare('PRAGMA table_info(jobs)').all();
  if (!columns.some(column => column.name === 'version')) {
    db.exec('ALTER TABLE jobs ADD COLUMN version INTEGER NOT NULL DEFAULT 1');
  }
  db.exec(`CREATE TABLE IF NOT EXISTS job_sync_baselines(
    jobId TEXT PRIMARY KEY, data TEXT NOT NULL)`);
}

export function readJobBaselines(db) {
  return new Map(db.prepare('SELECT jobId,data FROM job_sync_baselines').all()
    .map(row => [row.jobId, JSON.parse(row.data)]));
}

export function planJobSync(appRows, webRows, baselines) {
  const app = new Map(appRows.map(row => {
    const job = normalizeAppJob(row);
    return [job.id, job];
  }));
  const web = new Map(webRows.map(row => {
    const job = normalizeWebsiteJob(row.id, row);
    return [job.id, job];
  }));
  const actions = [];
  const conflicts = [];
  const ids = new Set([...app.keys(), ...web.keys(), ...baselines.keys()]);

  for (const id of ids) {
    const a = app.get(id);
    const w = web.get(id);
    const baseline = baselines.get(id);

    if (!a || !w) {
      if (baseline) {
        conflicts.push({
          id,
          title: a?.title ?? w?.title ?? id,
          why: `the ${a ? 'website' : 'app'} copy is missing; vacancies are not deleted automatically`
        });
      } else if (a) {
        actions.push({ type: 'createWeb', job: a });
      } else if (w) {
        actions.push({ type: 'createApp', job: w });
      }
      continue;
    }

    if (!baseline) {
      if (sameFields(a, w)) actions.push({ type: 'saveBaseline', job: a });
      else conflicts.push({
        id,
        title: a.title,
        why: 'both sides have this vacancy but no shared sync history and their details differ'
      });
      continue;
    }

    const appChanged = !sameFields(a, baseline);
    const webChanged = !sameFields(w, baseline);
    if (appChanged && webChanged) {
      if (sameFields(a, w)) actions.push({ type: 'saveBaseline', job: a });
      else conflicts.push({
        id,
        title: a.title,
        why: 'the app and website were both edited differently since the last sync'
      });
    } else if (appChanged) {
      actions.push({ type: 'updateWeb', job: a, expected: w });
    } else if (webChanged) {
      actions.push({ type: 'updateApp', job: w, expected: a });
    }
  }

  return { actions, conflicts };
}

function saveBaseline(db, job) {
  db.prepare(`INSERT INTO job_sync_baselines(jobId,data) VALUES(?,?)
    ON CONFLICT(jobId) DO UPDATE SET data=excluded.data`)
    .run(job.id, JSON.stringify(fields(job)));
}

function auditAction(current, next) {
  return FIELDS.slice(0, 3).some(key => current && current[key] !== next[key])
    ? 'job.update'
    : 'job.status';
}

export async function applyJobSyncAction(db, firestore, action, {
  operatorUid,
  now = () => new Date().toISOString()
} = {}) {
  const job = action.job;

  if (action.type === 'saveBaseline') {
    saveBaseline(db, job);
    return 'done';
  }

  if (action.type === 'createWeb' || action.type === 'updateWeb') {
    const ref = firestore.doc(`jobs/${job.id}`);
    const outcome = await firestore.runTransaction(async tx => {
      const snap = await tx.get(ref);
      if (action.type === 'createWeb') {
        if (snap.exists) return 'skipped';
        tx.create(ref, {
          id: job.id,
          ...fields(job),
          version: job.version,
          source: 'windows',
          createdAt: now()
        });
      } else {
        if (!snap.exists) return 'skipped';
        const current = normalizeWebsiteJob(job.id, snap.data());
        if (current.version !== action.expected.version ||
            !sameFields(current, action.expected)) return 'skipped';
        tx.update(ref, {
          ...fields(job),
          version: current.version + 1,
          updatedAt: now()
        });
      }

      const actionName = action.type === 'createWeb'
        ? 'job.create'
        : auditAction(action.expected, job);
      tx.create(firestore.doc(`audit/${randomUUID()}`), {
        userId: operatorUid ?? 'owner',
        actor: 'Windows app',
        action: actionName,
        detail: `${job.title} (from the Windows app)`,
        createdAt: now()
      });
      return 'done';
    });
    if (outcome === 'done') saveBaseline(db, job);
    return outcome;
  }

  if (action.type === 'createApp' || action.type === 'updateApp') {
    db.exec('BEGIN IMMEDIATE');
    try {
      const current = db.prepare('SELECT * FROM jobs WHERE id=?').get(job.id);
      if (action.type === 'createApp') {
        if (current) {
          db.exec('ROLLBACK');
          return 'skipped';
        }
        db.prepare(`INSERT INTO jobs(id,title,type,description,open,version)
          VALUES(?,?,?,?,?,?)`).run(
          job.id, job.title, job.type, job.description, Number(job.open), job.version
        );
      } else {
        if (!current || current.version !== action.expected.version ||
            !sameFields(normalizeAppJob(current), action.expected)) {
          db.exec('ROLLBACK');
          return 'skipped';
        }
        const result = db.prepare(`UPDATE jobs SET title=?,type=?,description=?,open=?,version=version+1
          WHERE id=? AND version=?`).run(
          job.title, job.type, job.description, Number(job.open), job.id, current.version
        );
        if (!result.changes) {
          db.exec('ROLLBACK');
          return 'skipped';
        }
      }

      const name = action.type === 'createApp'
        ? 'job.create'
        : auditAction(action.expected, job);
      db.prepare('INSERT INTO audit VALUES(?,?,?,?,?,?)').run(
        randomUUID(), 'sync', 'Website sync', name,
        `${job.title} (from the website)`, now()
      );
      db.prepare("UPDATE meta SET value=CAST(value AS INTEGER)+1 WHERE key='revision'").run();
      saveBaseline(db, job);
      db.exec('COMMIT');
      return 'done';
    } catch (error) {
      db.exec('ROLLBACK');
      throw error;
    }
  }

  throw new Error(`Unknown job sync action: ${action.type}`);
}
