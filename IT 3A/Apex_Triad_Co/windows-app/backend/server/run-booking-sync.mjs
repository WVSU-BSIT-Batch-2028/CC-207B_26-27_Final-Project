// backend/server/run-booking-sync.mjs
// Runs the booking sync between the app's SQLite database and the website's Firestore.
//   Dry run (default): prints what it WOULD change and writes nothing.
//   Live: set CLINCH_BOOKINGS_LIVE=1 and it syncs every few seconds until stopped.
// Environment:
//   CLINCH_DB                      path to the same SQLite file the server uses
//   CLINCH_BOOKINGS_LIVE=1         actually write
//   CLINCH_FIREBASE_OPERATOR_UID   Firebase Auth UID of the owner (used on audit entries)
//   CLINCH_MIRROR_SECONDS          seconds between passes (default 15, minimum 5)
// Credentials come from `gcloud auth application-default login`. No key file.
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';
import { planBookingSync, applyToWeb, applyToApp, SyncConflict } from './booking-sync.mjs';

const dbPath = resolve(process.env.CLINCH_DB ?? 'data/clinch.sqlite');
const live = process.env.CLINCH_BOOKINGS_LIVE === '1';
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
db.exec('PRAGMA foreign_keys=ON');

const fromWeb = (id, d) => ({
  id, reference: d.reference, resourceId: d.resourceId, customerName: d.customerName ?? 'Website guest',
  date: d.date, startHour: d.startHour, endHour: d.endHour, total: d.total, status: d.status,
  paid: Boolean(d.paid), version: d.version ?? 1
});
const appBookings = () => db.prepare(
  'SELECT id,reference,resourceId,customerName,date,startHour,endHour,total,status,paid,version FROM bookings'
).all().map(r => ({ ...r, paid: Boolean(r.paid) }));

// Live mode keeps a local copy of the website's bookings with a listener, so
// each pass costs almost no Firestore reads. Dry run reads once.
const web = new Map();
if (live) {
  await new Promise((ready, fail) => {
    let first = true;
    firestore.collection('bookings').onSnapshot(snap => {
      for (const change of snap.docChanges()) {
        if (change.type === 'removed') web.delete(change.doc.id);
        else web.set(change.doc.id, fromWeb(change.doc.id, change.doc.data()));
      }
      if (first) { first = false; ready(); }
    }, error => { console.error('Lost the Firestore listener:', error.message); fail(error); });
  });
} else {
  for (const doc of (await firestore.collection('bookings').get()).docs) web.set(doc.id, fromWeb(doc.id, doc.data()));
}

const describe = a => {
  const b = a.booking;
  return `${a.type} ${b.reference} (${b.resourceId} ${b.date} ${b.startHour}-${b.endHour}` +
    (a.status ? `, ${a.status}${a.paid ? ', paid' : ''}` : `, ${b.status}`) + ')';
};
const reported = new Set();
const reportOnce = (key, text) => { if (!reported.has(key)) { reported.add(key); console.error(text); } };

async function round() {
  const { actions, conflicts } = planBookingSync(appBookings(), [...web.values()]);
  if (!live) {
    console.log(`DRY RUN: ${appBookings().length} booking(s) in the app, ${web.size} on the website.`);
    console.log(`\nWould change (${actions.length}):` + (actions.length ? '\n  ' + actions.map(describe).join('\n  ') : ' nothing'));
    console.log(`\nNeeds a person (${conflicts.length}):` + (conflicts.length ? '\n  ' + conflicts.map(c => `${c.reference}: ${c.why}`).join('\n  ') : ' nothing'));
    return;
  }
  for (const action of actions) {
    try {
      const outcome = action.type.endsWith('Web')
        ? await applyToWeb(firestore, action, { operatorUid })
        : applyToApp(db, action);
      if (outcome === 'done') console.log('Done:', describe(action));
    } catch (error) {
      const kind = error instanceof SyncConflict ? 'CONFLICT' : 'ERROR';
      reportOnce(`${action.type}:${action.booking.id}:${error.message}`, `${kind} ${describe(action)} - ${error.message}`);
    }
  }
  for (const c of conflicts) reportOnce(`plan:${c.id}:${c.why}`, `NEEDS A PERSON ${c.reference}: ${c.why}`);
}

if (!live) {
  try { await round(); } catch (e) { console.error('Stopped:', e.message); }
  console.log('\nDry run finished. Nothing was written. Set CLINCH_BOOKINGS_LIVE=1 to write.');
  db.close();
  process.exit(0);
}

console.log(`LIVE: ${dbPath} <-> Firestore clinch-demo (bookings)`);
let busy = false;
const tick = async () => {
  if (busy) return;
  busy = true;
  try { await round(); } catch (e) { console.error('Pass failed:', e.message); }
  finally { busy = false; }
};
await tick();
const timer = setInterval(tick, seconds * 1000);
const stop = () => { clearInterval(timer); db.close(); process.exit(0); };
process.on('SIGINT', stop);
process.on('SIGTERM', stop);