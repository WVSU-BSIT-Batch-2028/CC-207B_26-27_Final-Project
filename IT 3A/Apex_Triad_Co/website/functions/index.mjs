import { getApps, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
import { getFirestore } from 'firebase-admin/firestore';
import { logger } from 'firebase-functions';
import { onRequest } from 'firebase-functions/v2/https';
import { defineSecret } from 'firebase-functions/params';
import { createOwnerAccessHandler } from './owner-access.mjs';
import { createReceiptExtractionHandler } from './receipt-extraction.mjs';

if (getApps().length === 0) {
  initializeApp();
}

const identity = {
  verifyIdToken: (token, checkRevoked) =>
    getAuth().verifyIdToken(token, checkRevoked),
  getRole: async uid => {
    const user = await getFirestore().doc(`users/${uid}`).get();
    return user.exists ? user.data()?.role ?? null : null;
  },
  reportError: (message, error) =>
    logger.error(message, {
      code: error?.code ?? 'unknown',
      status: Number.isInteger(error?.status) ? error.status : null,
      type: error?.type ?? null,
      model: error?.model ?? null,
      providerMessage: error?.providerMessage ?? null
    })
};

export const verifyOwnerAccess = onRequest(
  {
    region: 'asia-southeast1',
    maxInstances: 3,
    timeoutSeconds: 15,
    memory: '256MiB'
  },
  createOwnerAccessHandler(identity)
);

const geminiApiKey = defineSecret('GEMINI_API_KEY');

export const extractPurchaseReceipt = onRequest(
  {
    region: 'asia-southeast1',
    maxInstances: 2,
    concurrency: 1,
    timeoutSeconds: 60,
    memory: '512MiB',
    secrets: [geminiApiKey]
  },
  createReceiptExtractionHandler({
    ...identity,
    getApiKey: () => geminiApiKey.value()
  })
);
