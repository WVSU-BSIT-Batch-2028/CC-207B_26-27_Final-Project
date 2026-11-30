// WEBSUPARK: Teachable Machine pass classifier.
// Defines window.classifyPassImage(dataUrl) -> Promise<string (JSON)>.
// Needs tf.min.js and teachablemachine-image.min.js loaded BEFORE this file.
let modelPromise = null;
let triedCpu = false;

// The model is loaded ONCE (even when two calls arrive together) and is
// already requested when the page opens, so the first scan does not have to
// wait for the download.
function loadModel() {
  if (!modelPromise) {
    modelPromise = (async () =>
      tmImage.load('tm_model/model.json', 'tm_model/metadata.json'))();
    modelPromise.catch(() => { modelPromise = null; }); // allow a retry
  }
  return modelPromise;
}

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.onload = () => resolve(img);
    img.onerror = () => reject(new Error('Could not load the photo.'));
    img.src = src;
  });
}

// The model only needs a small picture, so shrink it first. This is much
// faster than predicting on the full camera photo.
function toCanvas(img, maxSide = 448) {
  const scale = Math.min(1, maxSide / Math.max(img.naturalWidth, img.naturalHeight));
  const canvas = document.createElement('canvas');
  canvas.width = Math.max(1, Math.round(img.naturalWidth * scale));
  canvas.height = Math.max(1, Math.round(img.naturalHeight * scale));
  canvas.getContext('2d').drawImage(img, 0, 0, canvas.width, canvas.height);
  return canvas;
}

// NaN would become null in JSON, so every value must be a real number.
function isValid(predictions) {
  return (
    predictions.length > 0 &&
    predictions.every((p) => Number.isFinite(p.probability))
  );
}

window.classifyPassImage = async function (dataUrl) {
  let model = await loadModel();
  const canvas = toCanvas(await loadImage(dataUrl));

  let predictions = await model.predict(canvas);

  // Some computers give NaN on the WebGL backend of old TensorFlow.js.
  // Retry once on the CPU backend (slower, but correct).
  if (!isValid(predictions) && !triedCpu) {
    triedCpu = true;
    console.warn('TM: NaN on backend "' + tf.getBackend() + '". Switching to cpu.');
    await tf.setBackend('cpu');
    await tf.ready();
    modelPromise = null; // reload the model on the new backend
    model = await loadModel();
    predictions = await model.predict(canvas);
  }

  console.log(
    'TM predictions:',
    predictions
      .map((p) => p.className + ' ' + Number(p.probability).toFixed(2))
      .join(' | ')
  );

  return JSON.stringify(
    predictions.map((p) => ({
      label: p.className,
      probability: Number.isFinite(p.probability) ? p.probability : 0,
    }))
  );
};

// Start loading the model right away.
loadModel().catch((e) => console.warn('TM: model could not be preloaded:', e));