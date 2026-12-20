// backend/server/website-sync.mjs
// Run this next to the Node server (separate terminal).
//   Dry run (default): reads SQLite, prints what it WOULD write, writes nothing to Firestore.
//   Live: set CLINCH_MIRROR_LIVE=1 and it mirrors every few seconds until stopped.
// Environment:
//   CLINCH_DB                      path to the same SQLite file the server uses
//   CLINCH_MIRROR_LIVE=1           actually write to Firestore
//   CLINCH_FIREBASE_OPERATOR_UID   Firebase Auth UID of the owner (optional)
//   CLINCH_MIRROR_SECONDS          seconds between rounds (default 15, minimum 5)
// Credentials come from `gcloud auth application-default login`. No key file.
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { openWebsiteSource, mirrorToWebsite } from './website-mirror.mjs';

const dbPath = resolve(process.env.CLINCH_DB ?? 'data/clinch.sqlite');
const live = process.env.CLINCH_MIRROR_LIVE === '1';
const operatorUid = process.env.CLINCH_FIREBASE_OPERATOR_UID || undefined;
const seconds = Math.max(5, Number(process.env.CLINCH_MIRROR_SECONDS ?? 15));

if (!existsSync(dbPath)) {
  console.error(`Database not found: ${dbPath}\nSet CLINCH_DB to the file the server uses.`);
  process.exit(1);
}

async function openDb(path) {
  try {
    const { DatabaseSync } = await import('node:sqlite');
    return new DatabaseSync(path);
  } catch {
    const { default: Database } = await import('better-sqlite3');
    return new Database(path);
  }
}

initializeApp({ credential: applicationDefault(), projectId: 'clinch-demo' });
const firestore = getFirestore();
const db = await openDb(dbPath);
db.exec('PRAGMA busy_timeout=5000');
const source = openWebsiteSource(db);
console.log(`${live ? 'LIVE' : 'DRY RUN'}: ${dbPath} -> Firestore clinch-demo`);

async function round() {
  for (let page = 0; page < 50; page++) {
    const result = await mirrorToWebsite(source, firestore, {
      dryRun: !live,
      increment: n => FieldValue.increment(n),
      operatorUid
    });
    if (!live) {
      if (!result.sales) console.log('No new sales to mirror.');
      else console.log(`Would mirror ${result.sales} sale(s). Stock change: ${JSON.stringify(result.stock)}`);
      if (result.missing?.length) console.log('NOT FOUND in Firestore products:', result.missing.join(', '));
      if (result.preview) console.log('First sale as the website would get it:\n' + JSON.stringify(result.preview, null, 2));
      return;
    }
    if (result.sales) console.log(`Mirrored ${result.sales} sale(s). Stock change: ${JSON.stringify(result.stock)}`);
    if (!result.more) return;
  }
}

if (!live) {
  try { await round(); } catch (e) { console.error('Stopped:', e.message); }
  console.log('Dry run finished. Nothing was written to Firestore. Set CLINCH_MIRROR_LIVE=1 to write.');
  db.close();
  process.exit(0);
}

let busy = false;
const tick = async () => {
  if (busy) return;
  busy = true;
  try { await round(); } catch (e) { console.error('Mirror round failed:', e.message); }
  finally { busy = false; }
};
await tick();
const timer = setInterval(tick, seconds * 1000);
const stop = () => { clearInterval(timer); db.close(); process.exit(0); };
process.on('SIGINT', stop);
process.on('SIGTERM', stop);