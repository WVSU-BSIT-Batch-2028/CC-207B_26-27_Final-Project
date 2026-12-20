import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { FieldValue, getFirestore } from 'firebase-admin/firestore';

const projectId = process.env.FIREBASE_PROJECT_ID;

if (!projectId) {
  throw new Error('Set FIREBASE_PROJECT_ID to your Firebase project ID.');
}

const areas = [
  ['P-1', 23],
  ['P-2', 22],
  ['P-3', 61],
  ['P-4', 25],
  ['P-5', 15],
  ['P-6', 19],
  ['P-7', 14],
  ['P-8', 18],
  ['P-9', 10],
  ['P-10', 11],
  ['P-11', 20],
  ['P-12', 6],
  ['P-13', 15],
  ['P-14', 19],
  ['P-15', 25],
  ['P-16', 8],
  ['P-17', 26],
  ['P-18', 30],
];

const expectedTotal = areas.reduce((sum, [, capacity]) => sum + capacity, 0);

if (expectedTotal !== 367) {
  throw new Error(`The listed capacities total ${expectedTotal}, not 367.`);
}

initializeApp({
  credential: applicationDefault(),
  projectId,
});

const db = getFirestore();

async function main() {
  const slots = areas.flatMap(([areaId, capacity]) =>
    Array.from({ length: capacity }, (_, index) => {
      const slotId = `${areaId}-${String(index + 1).padStart(2, '0')}`;
      return {
        areaId,
        slotId,
        ref: db.collection('parking_slots').doc(slotId),
      };
    }),
  );

  const snapshots = await db.getAll(...slots.map((slot) => slot.ref));
  const missing = [];

  for (let i = 0; i < slots.length; i++) {
    const expected = slots[i];
    const snapshot = snapshots[i];

    if (!snapshot.exists) {
      missing.push(expected);
      continue;
    }

    const data = snapshot.data();
    if (data.areaId !== expected.areaId || data.slotId !== expected.slotId) {
      throw new Error(
        `Unexpected areaId/slotId in ${snapshot.ref.path}. No writes were made.`,
      );
    }
  }

  if (missing.length === 0) {
    console.log(`All ${slots.length} slots exist. Nothing changed.`);
    return;
  }

  const batch = db.batch();

  for (const slot of missing) {
    batch.create(slot.ref, {
      areaId: slot.areaId,
      slotId: slot.slotId,
      status: 'available',
      plate: null,
      passNumber: null,
      vehicleId: null,
      sessionId: null,
      countsTowardCapacity: false,
      updatedAt: FieldValue.serverTimestamp(),
    });
  }

  await batch.commit();
  console.log(
    `Created ${missing.length} slots. ` +
      `${slots.length - missing.length} existing slots were left unchanged.`,
  );
}

main().catch((error) => {
  console.error('Slot seeding failed:', error);
  process.exitCode = 1;
});