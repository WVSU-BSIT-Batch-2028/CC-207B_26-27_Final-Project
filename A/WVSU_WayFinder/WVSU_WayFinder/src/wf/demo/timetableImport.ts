import readerScript from "../../../mobile/web/schedule_reader.js?url";
import tesseract from "../../../mobile/web/schedule_ocr/tesseract.esm.min.js?url";
import ocrWorker from "../../../mobile/web/schedule_ocr/worker.min.js?url";
import ocrCore from "../../../mobile/web/schedule_ocr/tesseract-core-lstm.wasm.js?url";
import english from "../../../mobile/web/schedule_ocr/eng.traineddata.gz?url";
import { parseTimetable, parseWeeklyImage, type Timetable, type Word } from "./timetableParser";
import type { Subject } from "../core";

type Ocr = { recognize(bytes: Uint8Array, assets: Record<string, string>): Promise<string> };
let reader: Promise<Ocr> | undefined;
function getReader() {
  return reader ??= new Promise<Ocr>((resolve, reject) => {
    const script = document.createElement("script");
    script.type = "module";
    script.src = readerScript;
    const failed = () => {
      reader = undefined;
      script.remove();
      reject(new Error("The local timetable reader couldn’t load. Try again."));
    };
    script.onload = () => {
      const api = (window as Window & { wayfinderSchedule?: Ocr }).wayfinderSchedule;
      if (api) resolve(api);
      else failed();
    };
    script.onerror = failed;
    document.head.append(script);
  });
}
async function readImage(file: Blob): Promise<Timetable> {
  const ocr = await getReader();
  const result = await ocr.recognize(new Uint8Array(await file.arrayBuffer()), {
    "tesseract.esm.min.js": tesseract,
    "worker.min.js": ocrWorker,
    "tesseract-core-lstm.wasm.js": ocrCore,
    langPath: new URL(".", new URL(english, document.baseURI)).href,
  });
  const { words, width, height } = JSON.parse(result) as { words: Word[]; width: number; height: number };
  const table = parseTimetable(words);
  if (table.subjects.length) return table;
  const bitmap = await createImageBitmap(file);
  try {
    const canvas = document.createElement("canvas");
    canvas.width = width;
    canvas.height = height;
    const ctx = canvas.getContext("2d");
    if (!ctx) return table;
    ctx.drawImage(bitmap, 0, 0, width, height);
    return parseWeeklyImage(words, ctx.getImageData(0, 0, width, height));
  } finally {
    bitmap.close();
  }
}

export async function importTimetable(file: File): Promise<Timetable> {
  if (!file.size || file.size > 20 * 1024 * 1024) throw new Error("Choose a timetable file up to 20 MB.");
  if (!/\.(pdf|png|jpe?g|webp)$/i.test(file.name)) throw new Error("Choose a PDF, JPG, PNG or WebP timetable.");
  if (!/\.pdf$/i.test(file.name)) return readImage(file);

  const [{ getDocument, GlobalWorkerOptions }, { default: worker }] = await Promise.all([
    import("pdfjs-dist"), import("pdfjs-dist/build/pdf.worker.min.mjs?url"),
  ]);
  GlobalWorkerOptions.workerSrc = worker;
  const pdf = getDocument({ data: new Uint8Array(await file.arrayBuffer()) });
  const subjects = new Map<string, Subject>();
  const warnings: string[] = [];
  try {
    const doc = await pdf.promise;
    if (doc.numPages > 20) throw new Error("Choose a PDF with at most 20 pages.");
    for (let index = 1; index <= doc.numPages; index++) {
      const page = await doc.getPage(index);
      const text = await page.getTextContent();
      const words: Word[] = [];
      for (const item of text.items) {
        if (!("str" in item) || !item.str.trim()) continue;
        const [, , , , x, y] = item.transform;
        const height = Math.max(1, item.height);
        const advance = item.width / item.str.length;
        for (const word of item.str.matchAll(/\S+/g)) {
          const left = x + word.index * advance;
          words.push([word[0], left, -y - height, left + word[0].length * advance, -y]);
        }
      }
      let parsed = parseTimetable(words);
      // Raster-only PDFs and grid-only first pages need the same reader as photos.
      if (!parsed.subjects.length && (index === 1 || words.length < 10)) {
        const base = page.getViewport({ scale: 1 });
        const viewport = page.getViewport({ scale: Math.min(3, 2600 / Math.max(base.width, base.height)) });
        const canvas = document.createElement("canvas");
        canvas.width = Math.ceil(viewport.width);
        canvas.height = Math.ceil(viewport.height);
        await page.render({ canvas, viewport }).promise;
        const blob = await new Promise<Blob | null>(resolve => canvas.toBlob(resolve));
        if (blob) parsed = await readImage(blob);
      }
      warnings.push(...parsed.warnings);
      for (const course of parsed.subjects) {
        const subject = subjects.get(course.code);
        if (!subject) subjects.set(course.code, course);
        else for (const meeting of course.m) {
          if (!subject.m.some(existing => existing.join("|") === meeting.join("|"))) subject.m.push(meeting);
        }
      }
    }
  } finally {
    await pdf.destroy();
  }
  return { subjects: [...subjects.values()], warnings: [...new Set(warnings)] };
}
