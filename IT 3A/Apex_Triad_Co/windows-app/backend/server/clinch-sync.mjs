// backend/server/clinch-sync.mjs
// The one runner that keeps the app and the website in step:
//   sales, stock and activity log   app -> website   (website-mirror.mjs)
//   products                        both ways        (product-sync.mjs)
//   bookings and slot locks         both ways        (booking-sync.mjs)
//   job openings                    both ways        (job-sync.mjs)
//   customer applications         website -> app   (application-sync.mjs)
//   reviewed purchase receipts      app -> website   (purchase-receipt-sync.mjs)
// Dry run by default: prints what it WOULD change and writes nothing.
// Environment:
//   CLINCH_DB                      path to the SQLite file the server uses
//   CLINCH_SYNC_LIVE=1             actually write (to Firestore and to the app's database)
//   CLINCH_SYNC_ONCE=1             with LIVE: do one pass and exit
//   CLINCH_FIREBASE_OPERATOR_UID   Firebase UID of the owner, put on synced sales and log entries
//   CLINCH_MIRROR_SECONDS          seconds between passes (default 15, minimum 5)
// Credentials come from `gcloud auth application-default login`. No key file.
import { existsSync } from 'node:fs';
import { resolve } from 'node:path';
import { initializeApp, applicationDefault } from 'firebase-admin/app';
import { getFirestore, FieldValue } from 'firebase-admin/firestore';
import { openWebsiteSource, mirrorToWebsite } from './website-mirror.mjs';
import { openProductSource, mirrorProductsToWebsite, syncWebsiteProductsToApp } from './product-sync.mjs';
import { openPurchaseReceiptSource, mirrorPurchaseReceiptsToWebsite } from './purchase-receipt-sync.mjs';
import { planBookingSync, applyToWeb, applyToApp, SyncConflict } from './booking-sync.mjs';
import {
  ensureWebsiteApplicationsSchema,
  syncWebsiteApplicationsToApp
} from './application-sync.mjs';
import {
  applyJobSyncAction, ensureJobSyncSchema, normalizeWebsiteJob, planJobSync, readJobBaselines
} from './job-sync.mjs';

const dbPath = resolve(process.env.CLINCH_DB ?? 'data/clinch.sqlite');
const live = process.env.CLINCH_SYNC_LIVE === '1';
const once = process.env.CLINCH_SYNC_ONCE === '1';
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
ensureJobSyncSchema(db);
ensureWebsiteApplicationsSchema(db);
const source = openWebsiteSource(db);
const productSource = openProductSource(db);
const purchaseReceiptSource = openPurchaseReceiptSource(db);

// ---- bookings: a local copy of the website's bookings
const fromWeb = (id, d) => ({
  id, reference: d.reference, resourceId: d.resourceId, customerName: d.customerName ?? 'Website guest',
  date: d.date, startHour: d.startHour, endHour: d.endHour, total: d.total, status: d.status,
  paid: Boolean(d.paid), version: d.version ?? 1
});
const appBookings = () => db.prepare(
  'SELECT id,reference,resourceId,customerName,date,startHour,endHour,total,status,paid,version FROM bookings'
).all().map(r => ({ ...r, paid: Boolean(r.paid) }));
const appJobs = () => db.prepare(
  'SELECT id,title,type,description,open,version FROM jobs'
).all().map(job => ({ ...job, open: Boolean(job.open) }));

// Live mode keeps the copy up to date with a listener (almost no Firestore reads).
// Dry run reads once.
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

const reported = new Set();
const reportOnce = (key, text) => { if (!reported.has(key)) { reported.add(key); console.error(text); } };
let dryRunBlocked = false;

const describe = a => {
  const b = a.booking;
  return `${a.type} ${b.reference} (${b.resourceId} ${b.date} ${b.startHour}-${b.endHour}` +
    (a.status ? `, ${a.status}${a.paid ? ', paid' : ''}` : `, ${b.status}`) + ')';
};

// ---- one pass of sales, stock and activity log (app -> website)
async function salesRound() {
  for (let page = 0; page < 50; page++) {
    const result = await mirrorToWebsite(source, firestore, {
      dryRun: !live,
      increment: n => FieldValue.increment(n),
      operatorUid
    });
    if (!live) {
      if (result.conflicts?.length) {
        dryRunBlocked = true;
        console.error(
          `Sales: ${result.conflicts.length} record conflict(s); live sync would stop without writing this page.`
        );
        for (const conflict of result.conflicts) {
          console.error(`  ${conflict.reference}: ${conflict.reason}`);
        }
      } else if (result.sales) {
        console.log(`Sales: would copy ${result.sales} new sale(s). Stock change: ${JSON.stringify(result.stock)}`);
      } else if (!result.alreadyMirrored) {
        console.log('Sales: nothing new to copy.');
      }
      if (result.alreadyMirrored) {
        console.log(`Sales: ${result.alreadyMirrored} existing sale(s) match exactly; no stock change needed.`);
      }
      if (result.missing?.length) console.log('  NOT FOUND in Firestore products:', result.missing.join(', '));
      if (result.missing?.length) dryRunBlocked = true;
      if (result.preview && !result.conflicts?.length) {
        console.log('  First sale as the website would get it:\n' + JSON.stringify(result.preview, null, 2).replace(/^/gm, '  '));
      }
      return;
    }
    if (result.sales) console.log(`Sales: copied ${result.sales} sale(s). Stock change: ${JSON.stringify(result.stock)}`);
    if (result.alreadyMirrored) {
      console.log(`Sales: advanced past ${result.alreadyMirrored} already-mirrored sale(s) without changing stock.`);
    }
    if (!result.more) return;
  }
}

// ---- product catalog and stock from Firestore; explicit app edits back to Firestore
async function productsRound() {
  for (let page = 0; page < 50; page++) {
    const result = await mirrorProductsToWebsite(productSource, firestore, { dryRun: !live });
    if (!live) {
      console.log(result.changes
        ? `Products: would copy ${result.changes} app change(s). First: ${JSON.stringify(result.preview)}`
        : 'Products: no pending app changes to copy.');
      break;
    }
    if (result.changes) console.log(`Products: copied ${result.changes} app change(s).`);
    if (!result.more) break;
  }

  const result = await syncWebsiteProductsToApp(db, firestore, { dryRun: !live });
  if (!live) {
    console.log(`Website products: ${result.products} available; would add ${result.added} and update ${result.updated} in the app.`);
    if (result.preview) console.log(`  First product change: ${JSON.stringify(result.preview)}`);
  } else if (result.added || result.updated) {
    console.log(`Website products: added ${result.added} and updated ${result.updated} in the app.`);
  }
}

// ---- reviewed Windows receipt metadata -> website
async function purchaseReceiptsRound() {
  for (let page = 0; page < 50; page++) {
    const result = await mirrorPurchaseReceiptsToWebsite(purchaseReceiptSource, firestore, {
      dryRun: !live
    });
    if (!live) {
      console.log(result.receipts
        ? `Purchase receipts: would copy ${result.receipts} receipt(s).`
        : 'Purchase receipts: nothing new to copy.');
      if (result.preview) console.log('  First reviewed receipt:\n' + JSON.stringify(result.preview, null, 2).replace(/^/gm, '  '));
      return;
    }
    if (result.receipts) console.log(`Purchase receipts: copied ${result.receipts} receipt(s).`);
    if (!result.more) return;
  }
}

// ---- one pass of bookings (both ways)
async function bookingsRound() {
  const app = appBookings();
  const { actions, conflicts } = planBookingSync(app, [...web.values()]);
  if (!live) {
    if (conflicts.length) dryRunBlocked = true;
    console.log(`Bookings: ${app.length} in the app, ${web.size} on the website.`);
    console.log(`  Would change (${actions.length}):` + (actions.length ? '\n    ' + actions.map(describe).join('\n    ') : ' nothing'));
    console.log(`  Needs a person (${conflicts.length}):` + (conflicts.length ? '\n    ' + conflicts.map(c => `${c.reference}: ${c.why}`).join('\n    ') : ' nothing'));
    return;
  }
  for (const action of actions) {
    try {
      const outcome = action.type.endsWith('Web')
        ? await applyToWeb(firestore, action, { operatorUid })
        : applyToApp(db, action);
      if (outcome === 'done') console.log('Bookings: done:', describe(action));
    } catch (error) {
      const kind = error instanceof SyncConflict ? 'CONFLICT' : 'ERROR';
      reportOnce(`${action.type}:${action.booking.id}:${error.message}`, `Bookings: ${kind} ${describe(action)} - ${error.message}`);
    }
  }
  for (const c of conflicts) reportOnce(`plan:${c.id}:${c.why}`, `Bookings: NEEDS A PERSON ${c.reference}: ${c.why}`);
}

// ---- job openings (both ways, with conflicts preserved for manual resolution)
async function jobsRound() {
  const docs = (await firestore.collection('jobs').get()).docs;
  const webJobs = docs.map(doc => normalizeWebsiteJob(doc.id, doc.data()));
  const app = appJobs();
  const { actions, conflicts } = planJobSync(app, webJobs, readJobBaselines(db));
  const describeJob = action =>
    `${action.type} "${action.job.title}" (${action.job.open ? 'open' : 'closed'})`;

  if (!live) {
    if (conflicts.length) dryRunBlocked = true;
    console.log(`Job openings: ${app.length} in the app, ${webJobs.length} on the website.`);
    console.log(`  Would change (${actions.length}):` +
      (actions.length ? '\n    ' + actions.map(describeJob).join('\n    ') : ' nothing'));
    console.log(`  Needs a person (${conflicts.length}):` +
      (conflicts.length ? '\n    ' + conflicts.map(c => `${c.title}: ${c.why}`).join('\n    ') : ' nothing'));
    return;
  }

  for (const action of actions) {
    try {
      const outcome = await applyJobSyncAction(db, firestore, action, { operatorUid });
      if (outcome === 'done') console.log('Job openings: done:', describeJob(action));
    } catch (error) {
      reportOnce(`${action.type}:${action.job.id}:${error.message}`,
        `Job openings: ERROR ${describeJob(action)} - ${error.message}`);
    }
  }
  for (const conflict of conflicts) {
    reportOnce(`job-plan:${conflict.id}:${conflict.why}`,
      `Job openings: NEEDS A PERSON ${conflict.title}: ${conflict.why}`);
  }
}

// ---- website customer applications -> the owner app
async function applicationsRound() {
  const docs = (await firestore.collection('applications').get()).docs;
  const result = syncWebsiteApplicationsToApp(db, docs, { dryRun: !live });
  for (const error of result.errors) {
    reportOnce(
      `application:${error.id}:${error.message}`,
      `Website applications: could not import document ${error.id}: ${error.message}`
    );
  }
  if (!live) {
    console.log(`Website applications: ${result.total} on the website; would add ${result.added} and update ${result.updated} in the app.`);
  } else if (result.added || result.updated) {
    console.log(`Website applications: imported ${result.added} new and updated ${result.updated}.`);
  }
}

// A problem in one part never blocks the other.
async function pass() {
  for (const [name, round] of [
    ['Sales', salesRound],
    ['Products', productsRound],
    ['Purchase receipts', purchaseReceiptsRound],
    ['Bookings', bookingsRound],
    ['Job openings', jobsRound],
    ['Website applications', applicationsRound]
  ]) {
    try {
      await round();
    } catch (e) {
      if (!live) dryRunBlocked = true;
      reportOnce(`${name}:${e.message}`, `${name} stopped this pass: ${e.message}`);
    }
  }
}

if (!live) {
  await pass();
  if (dryRunBlocked) {
    console.error('\nDry run found blockers. Live sync was not started.');
    db.close();
    process.exit(1);
  }
  console.log('\nDry run finished. Nothing was written. Set CLINCH_SYNC_LIVE=1 to write.');
  db.close();
  process.exit(0);
}

console.log(`LIVE: ${dbPath} <-> Firestore clinch-demo (sales, products, receipts, bookings, job openings and applications, every ${seconds}s). Press Ctrl+C to stop.`);
let busy = false;
const run = async () => {
  if (busy) return;
  busy = true;
  try { await pass(); } finally { busy = false; }
};
await run();
if (once) { db.close(); process.exit(0); }
const timer = setInterval(run, seconds * 1000);
const stop = () => { clearInterval(timer); db.close(); process.exit(0); };
process.on('SIGINT', stop);
process.on('SIGTERM', stop);