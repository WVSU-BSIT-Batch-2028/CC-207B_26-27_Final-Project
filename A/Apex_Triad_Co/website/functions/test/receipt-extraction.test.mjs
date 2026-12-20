import test from 'node:test';
import assert from 'node:assert/strict';
import {
  createReceiptExtractionHandler,
  ReceiptExtractionError,
  extractWithGemini
} from '../receipt-extraction.mjs';

function response() {
  return {
    statusCode: 200,
    headers: {},
    body: null,
    set(name, value) {
      this.headers[name] = value;
      return this;
    },
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(body) {
      this.body = body;
      return this;
    }
  };
}

function request(method = 'POST', authorization = 'Bearer valid', body = {}) {
  return {
    method,
    body,
    get: name => name === 'authorization' ? authorization : undefined
  };
}

const png = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10, 1]);
const image = {
  mimeType: 'image/png',
  imageBase64: png.toString('base64')
};
const extracted = {
  merchant: 'Cafe',
  date: '2026-11-30',
  currency: 'PHP',
  subtotal: '100.00',
  tax: '12.00',
  total: '112.00',
  lineItems: [{
    description: 'Coffee',
    quantity: '1',
    unitPrice: '112.00',
    amount: '112.00'
  }]
};

function handlerOptions(overrides = {}) {
  return {
    verifyIdToken: async () => ({ uid: 'owner-1' }),
    getRole: async () => 'owner',
    apiKey: 'test-key',
    extract: async () => extracted,
    ...overrides
  };
}

test('requires a POST request and verified owner before extraction', async () => {
  let called = false;
  const handler = createReceiptExtractionHandler(handlerOptions({
    extract: async () => {
      called = true;
      return extracted;
    }
  }));
  const wrongMethod = response();
  await handler(request('GET'), wrongMethod);
  assert.equal(wrongMethod.statusCode, 405);
  assert.equal(wrongMethod.headers.Allow, 'POST');

  const missingOwner = createReceiptExtractionHandler(handlerOptions({
    verifyIdToken: async () => ({ uid: 'customer-1' }),
    getRole: async () => 'customer'
  }));
  const forbidden = response();
  await missingOwner(request('POST', 'Bearer customer', image), forbidden);
  assert.equal(forbidden.statusCode, 403);
  assert.equal(called, false);
});

test('rejects invalid image bytes before calling Gemini', async () => {
  let called = false;
  const handler = createReceiptExtractionHandler(handlerOptions({
    extract: async () => {
      called = true;
      return extracted;
    }
  }));
  const result = response();
  await handler(request('POST', 'Bearer valid', {
    mimeType: 'image/png',
    imageBase64: Buffer.from('not an image').toString('base64')
  }), result);
  assert.equal(result.statusCode, 400);
  assert.equal(result.body.code, 'INVALID_IMAGE');
  assert.equal(called, false);
});

test('forwards a validated image to Gemini and returns only extracted fields', async () => {
  let input;
  const handler = createReceiptExtractionHandler(handlerOptions({
    extract: async options => {
      input = options;
      return extracted;
    }
  }));
  const result = response();
  await handler(request('POST', 'Bearer valid', image), result);
  assert.equal(result.statusCode, 200);
  assert.equal(result.headers['Cache-Control'], 'no-store');
  assert.equal(input.apiKey, 'test-key');
  assert.equal(input.imageBase64, image.imageBase64);
  assert.deepEqual(result.body, { ok: true, receipt: extracted });
});

test('does not expose provider failures or image contents', async () => {
  const handler = createReceiptExtractionHandler(handlerOptions({
    extract: async () => {
      throw new Error('provider details');
    }
  }));
  const result = response();
  await handler(request('POST', 'Bearer valid', image), result);
  assert.equal(result.statusCode, 503);
  assert.equal(result.body.code, 'AI_UNAVAILABLE');
  assert.equal(JSON.stringify(result.body).includes(image.imageBase64), false);
});

test('requests JSON output from Gemini and rejects non-receipt images', async () => {
  let sent;
  const client = {
    models: {
      generateContent: async options => {
        sent = options;
        return { text: JSON.stringify({ isReceipt: false, lineItems: [] }) };
      }
    }
  };
  await assert.rejects(
    extractWithGemini({ apiKey: 'test-key', ...image, client }),
    error => error instanceof ReceiptExtractionError && error.status === 422
  );
  assert.equal(sent.model, 'gemini-3.5-flash-lite');
  assert.equal(sent.config.responseMimeType, 'application/json');
  assert.equal(sent.config.httpOptions.timeout, 12000);
  assert.equal(sent.config.httpOptions.retryOptions.attempts, 1);
  assert.equal(sent.config.thinkingConfig.thinkingLevel, 'LOW');
  assert.equal(sent.contents[0].parts[1].inlineData.data, image.imageBase64);
});

test('retries one 503, then falls back in the configured model order', async () => {
  const models = [];
  const delays = [];
  const providerErrors = [];
  const client = {
    models: {
      generateContent: async ({ model }) => {
        models.push(model);
        if (model === 'gemini-3.5-flash-lite') {
          const error = new Error('temporarily unavailable');
          error.status = 503;
          throw error;
        }
        if (model === 'gemini-3.8-flash') {
          const error = new Error('rate limited');
          error.status = 429;
          throw error;
        }
        return {
          text: JSON.stringify({ isReceipt: true, ...extracted })
        };
      }
    }
  };
  const result = await extractWithGemini({
    apiKey: 'test-key',
    ...image,
    client,
    sleep: async milliseconds => delays.push(milliseconds),
    reportProviderError: details => providerErrors.push(details)
  });
  assert.deepEqual(models, [
    'gemini-3.5-flash-lite',
    'gemini-3.5-flash-lite',
    'gemini-3.8-flash',
    'gemini-3.6-flash'
  ]);
  assert.deepEqual(delays, [1500]);
  assert.deepEqual(providerErrors.map(error => error.status), [503, 503, 429]);
  assert.deepEqual(result, extracted);
});

test('falls back after a model request times out', async () => {
  const models = [];
  const client = {
    models: {
      generateContent: async ({ model }) => {
        models.push(model);
        if (model === 'gemini-3.5-flash-lite') {
          const error = new Error('request timeout');
          error.status = 504;
          throw error;
        }
        return {
          text: JSON.stringify({ isReceipt: true, ...extracted })
        };
      }
    }
  };
  const result = await extractWithGemini({
    apiKey: 'test-key',
    ...image,
    client,
    sleep: async () => {}
  });
  assert.deepEqual(models, ['gemini-3.5-flash-lite', 'gemini-3.8-flash']);
  assert.deepEqual(result, extracted);
});

test('logs the sanitized provider message before returning a Gemini 504', async () => {
  let reported;
  const client = {
    models: {
      generateContent: async () => {
        const error = new Error(
          `Provider timeout for test-key; request image ${image.imageBase64}`
        );
        error.status = 504;
        error.code = 'unknown';
        throw error;
      }
    }
  };
  const handler = createReceiptExtractionHandler(handlerOptions({
    extract: options => extractWithGemini({ ...options, client }),
    reportError: (message, details) => {
      reported = { message, ...details };
    }
  }));
  const result = response();
  await handler(request('POST', 'Bearer valid', image), result);
  assert.equal(result.statusCode, 504);
  assert.equal(result.body.code, 'AI_GATEWAY_TIMEOUT');
  assert.equal(reported.message, 'Gemini provider request failed.');
  assert.equal(reported.model, 'gemini-3.6-flash');
  assert.equal(reported.status, 504);
  assert.equal(reported.providerMessage,
      'Provider timeout for [REDACTED]; request image [IMAGE_REDACTED]');
});
