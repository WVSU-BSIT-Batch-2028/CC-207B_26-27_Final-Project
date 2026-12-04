// Browser file operations for schedule imports. Documents stay on this origin.
(() => {
  const asset = name => new URL('schedule_ocr/' + name, document.baseURI).href;
  const cacheName = 'wayfinder-schedule-files-v1';
  const fileKey = id => new URL('schedule-files/' + encodeURIComponent(id), document.baseURI).href;

  function eraseGridRules(canvas) {
    const {width, height} = canvas;
    const context = canvas.getContext('2d');
    const image = context.getImageData(0, 0, width, height);
    const {data} = image;
    const mask = new Uint8Array(width * height);
    const dark = p => Math.max(data[p * 4], data[p * 4 + 1], data[p * 4 + 2]) < 205;

    function markRules(length, lines, step, stride, minLength) {
      for (let line = 0; line < lines; line++) {
        const origin = line * stride;
        let start = 0;
        for (let i = 0; i <= length; i++) {
          if (i < length && dark(origin + i * step)) continue;
          if (i - start >= minLength) {
            for (let j = start; j < i; j++) {
              for (let neighbor = Math.max(0, line - 1); neighbor <= Math.min(lines - 1, line + 1); neighbor++) {
                mask[neighbor * stride + j * step] = 1;
              }
            }
          }
          start = i + 1;
        }
      }
    }
    markRules(width, height, 1, width, width * 0.07);
    markRules(height, width, width, 1, height * 0.04);
    for (let p = 0; p < mask.length; p++) {
      if (mask[p]) data[p * 4] = data[p * 4 + 1] = data[p * 4 + 2] = 255;
    }
    context.putImageData(image, 0, 0);
  }

  window.wayfinderSchedule = {
    async put(id, bytes) {
      const cache = await caches.open(cacheName);
      await cache.put(fileKey(id), new Response(bytes));
    },
    async get(id) {
      const response = await (await caches.open(cacheName)).match(fileKey(id));
      if (!response) throw new Error('Saved file unavailable');
      return new Uint8Array(await response.arrayBuffer());
    },
    async remove(id) {
      await (await caches.open(cacheName)).delete(fileKey(id));
    },
    async recognizeCells(bytes, columns, width, height, count) {
      return this.recognize(bytes, undefined, {columns, width, height, count});
    },
    async recognize(bytes, assets, cells) {
      const resolve = name => assets?.[name] ?? asset(name);
      const bitmap = await createImageBitmap(new Blob([bytes]));
      const canvas = document.createElement('canvas');
      try {
        const scale = Math.min(
          bitmap.height > bitmap.width * 2.4 ? 1 : Math.max(1, 1500 / bitmap.width),
          3500 / Math.max(bitmap.width, bitmap.height),
        );
        canvas.width = Math.max(1, Math.round(bitmap.width * scale));
        canvas.height = Math.max(1, Math.round(bitmap.height * scale));
        const context = canvas.getContext('2d');
        context.fillStyle = 'white';
        context.fillRect(0, 0, canvas.width, canvas.height);
        context.drawImage(bitmap, 0, 0, canvas.width, canvas.height);
        const pixels = context.getImageData(0, 0, canvas.width, canvas.height);
        for (let i = 0; i < pixels.data.length; i += 4) {
          const r = pixels.data[i], g = pixels.data[i + 1], b = pixels.data[i + 2];
          const light = Math.max(r, g, b);
          if (light - Math.min(r, g, b) > 24) {
            pixels.data[i] = pixels.data[i + 1] = pixels.data[i + 2] = light;
          }
        }
        context.putImageData(pixels, 0, 0);
      } finally {
        bitmap.close();
      }
      const {createWorker} = await import(/* @vite-ignore */ resolve('tesseract.esm.min.js')).then(m => m.default);
      const worker = await createWorker('eng', 1, {
        workerPath: resolve('worker.min.js'),
        corePath: resolve('tesseract-core-lstm.wasm.js'),
        langPath: assets?.langPath ?? asset(''),
        workerBlobURL: false,
      });
      try {
        const output = {text: true, blocks: true};
        const piece = ({text, bbox}) => [text, bbox.x0, bbox.y0, bbox.x1, bbox.y1];
        const blocks = data => (data.blocks || []).flatMap(block =>
          block.paragraphs.flatMap(paragraph => paragraph.lines));
        if (cells) {
          await worker.setParameters({tessedit_pageseg_mode: '6'});
          const words = [];
          for (let i = 0; i < cells.count; i++) {
            const left = (i % cells.columns) * cells.width;
            const top = Math.floor(i / cells.columns) * cells.height;
            const {data} = await worker.recognize(canvas, {
              rectangle: {left, top, width: cells.width, height: cells.height},
            }, output);
            words.push(...blocks(data).flatMap(line => line.words.map(piece)));
          }
          return JSON.stringify({words});
        }
        await worker.setParameters({tessedit_pageseg_mode: '11'});
        const {data} = await worker.recognize(canvas, {}, output);
        let lines = blocks(data);
        let words = lines.flatMap(line => line.words);
        const description = words.find(word => /^description$/i.test(word.text));
        if (!description && !words.some(word => /^faculty$/i.test(word.text)) &&
            (data.text.match(/\d{1,2}[:.]30\s*[AP]M/gi) || []).length >= 3) {
          eraseGridRules(canvas);
          const cleaned = await worker.recognize(canvas, {}, output);
          const dayCount = text => (text.match(/\b(?:Monday|Tuesday|Wednesday|Thursday|Friday|Saturday|Sunday)\b/gi) || []).length;
          if (dayCount(cleaned.data.text) >= Math.max(3, dayCount(data.text))) {
            lines = blocks(cleaned.data);
            words = lines.flatMap(line => line.words);
          }
        }
        if (description) {
          const {y0, y1} = description.bbox;
          const height = y1 - y0;
          const inHeader = word => Math.abs(word.bbox.y0 - y0) <= height;
          const hasUnits = words.some(word => inHeader(word) && /^(lec|lab|units)$/i.test(word.text));
          const hasSchedule = words.some(word => inHeader(word) && /^schedule$/i.test(word.text));
          const grid = words.find(word => word.bbox.y0 > y1 &&
            /^Monday$/i.test(word.text) &&
            words.some(other => /^Wednesday$/i.test(other.text) &&
              Math.abs(other.bbox.y0 - word.bbox.y0) < height));
          if (hasUnits && !hasSchedule && grid) {
            // A line or annotation can cover the heading or join small glyphs.
            // Read only the subject rows again as a single text block.
            const top = Math.round(y1 + height * 0.45);
            const bottom = Math.round(grid.bbox.y0 - height * 0.85);
            const numberHeader = words.find(word => inHeader(word) && word.text === '#');
            const sunday = words.find(word => /^Sunday$/i.test(word.text) &&
              Math.abs(word.bbox.y0 - grid.bbox.y0) < height);
            const left = numberHeader ? Math.max(0, Math.round(numberHeader.bbox.x0 - height * 0.55)) : 0;
            const right = sunday ? Math.min(canvas.width, Math.round(sunday.bbox.x1 + height * 3)) : canvas.width;
            if (bottom > top && right > left) {
              await worker.setParameters({tessedit_pageseg_mode: '6'});
              const focused = await worker.recognize(canvas, {
                rectangle: {left, top, width: right - left, height: bottom - top},
              }, output);
              const tableWords = blocks(focused.data).flatMap(line => line.words);
              if (tableWords.some(word => /\d:\d{2}/.test(word.text))) {
                words = words.filter(word => word.bbox.y0 < top || word.bbox.y0 >= bottom)
                  .concat(tableWords);
              }
            }
          }
        }
        return JSON.stringify({
          text: data.text, lines: lines.map(piece), words: words.map(piece),
          width: canvas.width, height: canvas.height,
        });
      } finally {
        await worker.terminate();
      }
    }
  };
})();
