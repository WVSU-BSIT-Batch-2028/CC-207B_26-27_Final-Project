// WEBSUPARK: reads the vehicle pass number from a photo.
// Defines window.recognizePassImage(dataUrl) -> Promise<string>, which the
// Flutter code calls (see services/pass_recognition_service.dart).
// Tesseract.js must be loaded BEFORE this file.
//
// Pass formats: S + 3 digits (student/parent), E + 3 digits (faculty/staff),
// 3 digits (Yellow pass).
(function () {
  let workerPromise = null;

  // One photo is read at a time. If Flutter gave up waiting for a slow photo,
  // the next photo is skipped instead of piling up behind it.
  let busy = false;

  // After this long no further attempt is started for the same photo.
  const MAX_MS = 9000;

  function getWorker() {
    if (!workerPromise) {
      workerPromise = (async () => {
        const worker = await Tesseract.createWorker('eng');
        await worker.setParameters({
          // letters S and E, plus digits
          tessedit_char_whitelist: 'SE0123456789',
          tessedit_pageseg_mode:
            (Tesseract.PSM && Tesseract.PSM.SPARSE_TEXT) || '11',
        });
        return worker;
      })();
      workerPromise.catch(() => { workerPromise = null; });
    }
    return workerPromise;
  }

  function loadImage(src) {
    return new Promise((resolve, reject) => {
      const img = new Image();
      img.onload = () => resolve(img);
      img.onerror = () => reject(new Error('Could not load the photo.'));
      img.src = src;
    });
  }

  // Grayscale copy for the OCR. `invert` covers light-on-dark numbers,
  // `mirror` covers photos taken by a front (selfie) camera.
  function prepare(img, invert, mirror) {
    const longSide = Math.max(img.naturalWidth, img.naturalHeight);
    // Never enlarge the photo (slower, no new detail); shrink big ones.
    const scale = Math.min(1, Math.max(0.5, 1280 / longSide));
    const canvas = document.createElement('canvas');
    canvas.width = Math.round(img.naturalWidth * scale);
    canvas.height = Math.round(img.naturalHeight * scale);
    const ctx = canvas.getContext('2d');
    ctx.filter = invert
      ? 'grayscale(1) invert(1) contrast(1.4)'
      : 'grayscale(1) contrast(1.4)';
    if (mirror) {
      ctx.translate(canvas.width, 0);
      ctx.scale(-1, 1);
    }
    ctx.drawImage(img, 0, 0, canvas.width, canvas.height);
    return canvas;
  }

  // A pass number: a letter S/E + 3 digits ("S 921", "E456") OR 3 digits on
  // their own (Yellow pass). Finding one stops the extra attempts, which
  // makes scanning much faster.
  const hasPassNumber = (text) =>
    /(^|[^A-Z0-9])[SE]\s?[0-9]{3}([^0-9]|$)/.test(text) ||
    /(^|[^0-9])[0-9]{3}([^0-9]|$)/.test(text);

  window.recognizePassImage = async function (imageDataUrl) {
    if (busy) {
      console.warn('OCR is still busy with the previous photo. Skipping.');
      return '';
    }
    busy = true;
    try {
      const started = performance.now();
      const worker = await getWorker();
      const img = await loadImage(imageDataUrl);

      // [invert colors, mirror]
      const attempts = [[false, false], [false, true], [true, false]];
      let all = '';
      for (const [invert, mirror] of attempts) {
        if (all && performance.now() - started > MAX_MS) break;
        const text =
          (await worker.recognize(prepare(img, invert, mirror))).data.text || '';
        all += '\n' + text;
        if (hasPassNumber(text)) break;
      }
      console.log(
        'OCR read (' + Math.round(performance.now() - started) + ' ms):',
        JSON.stringify(all)
      );
      return all;
    } finally {
      busy = false;
    }
  };

  // Start the OCR engine right away (it downloads its language data once),
  // so the first scan does not have to wait for it.
  getWorker().catch((e) => console.warn('OCR: could not be preloaded:', e));
})();