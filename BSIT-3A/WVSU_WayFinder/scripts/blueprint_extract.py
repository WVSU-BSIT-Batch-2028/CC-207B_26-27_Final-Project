#!/usr/bin/env python3
"""Finds the rooms on a WVSU blueprint PNG and the words printed in them.

Blueprints are drawn as grey (or coloured) room boxes with dark walls on a white page. This finds
each filled box (a connected region of one fill colour), and OCRs the page with tesseract so each
word can be assigned to the box it sits in. Standard library only (+ the tesseract binary).

    python3 -I scripts/blueprint_extract.py <image.png> [--out result.json]

Output JSON: image size, rooms [{id, x, y, w, h, fill, words}], loose words (outside any room).
Coordinates are pixels of the given image. Nothing is written next to the input image.
"""
import json, struct, subprocess, sys, zlib


def read_png(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    pos, idat, w = 8, [], None
    while pos < len(data):
        n, typ = struct.unpack(">I4s", data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + n]
        if typ == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            assert depth == 8 and interlace == 0 and ctype in (2, 6), f"unsupported PNG (depth {depth}, type {ctype}, interlace {interlace})"
        elif typ == b"IDAT":
            idat.append(body)
        pos += 12 + n
    bpp = 3 if ctype == 2 else 4
    raw, stride = zlib.decompress(b"".join(idat)), w * bpp
    out, prev, i = bytearray(h * stride), bytearray(stride), 0
    for y in range(h):
        f, line = raw[i], bytearray(raw[i + 1:i + 1 + stride])
        i += 1 + stride
        for x in range(stride):
            a = line[x - bpp] if x >= bpp else 0
            b = prev[x]
            c = prev[x - bpp] if x >= bpp else 0
            if f == 1: line[x] = (line[x] + a) & 255
            elif f == 2: line[x] = (line[x] + b) & 255
            elif f == 3: line[x] = (line[x] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c; pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[x] = (line[x] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        out[y * stride:(y + 1) * stride] = line
        prev = line
    return w, h, bpp, out


def classify(r, g, b):
    """0 = background/white, 1 = wall/dark, 2.. = a fill colour bucket."""
    if r > 235 and g > 235 and b > 235: return 0
    if r < 70 and g < 70 and b < 70: return 1
    return 2 + (r // 24) * 121 + (g // 24) * 11 + (b // 24)


def rooms(w, h, bpp, px, min_area):
    cls = bytearray(w * h)
    label = [0] * (w * h)
    keys = {}
    for y in range(h):
        row = y * w * bpp
        for x in range(w):
            o = row + x * bpp
            k = classify(px[o], px[o + 1], px[o + 2])
            if k >= 2:
                cls[y * w + x] = 1
                keys[y * w + x] = k
    found, nid = [], 0
    for start in range(w * h):
        if not cls[start] or label[start]: continue
        nid += 1
        key, stack, xs, ys, n = keys[start], [start], [], [], 0
        label[start] = nid
        minx = miny = 10 ** 9; maxx = maxy = -1; sr = sg = sb = 0
        while stack:
            p = stack.pop(); y, x = divmod(p, w); n += 1
            minx, maxx, miny, maxy = min(minx, x), max(maxx, x), min(miny, y), max(maxy, y)
            o = p * bpp; sr += px[o]; sg += px[o + 1]; sb += px[o + 2]
            for q in (p - 1 if x else -1, p + 1 if x < w - 1 else -1, p - w, p + w):
                if 0 <= q < w * h and cls[q] and not label[q] and abs(keys[q] - key) <= 0:
                    label[q] = nid; stack.append(q)
        bw, bh = maxx - minx + 1, maxy - miny + 1
        if n >= min_area:
            found.append({"id": nid, "x": minx, "y": miny, "w": bw, "h": bh, "area": n,
                          "fill": "#%02x%02x%02x" % (sr // n, sg // n, sb // n), "fillRatio": round(n / (bw * bh), 3)})
    return found


def ocr(path):
    tsv = subprocess.run(["tesseract", path, "-", "--psm", "11", "tsv"], capture_output=True, text=True, check=True).stdout
    words = []
    for line in tsv.splitlines()[1:]:
        c = line.split("\t")
        if len(c) == 12 and c[11].strip() and float(c[10]) >= 0:
            words.append({"text": c[11], "x": int(c[6]), "y": int(c[7]), "w": int(c[8]), "h": int(c[9]), "conf": round(float(c[10]))})
    return words


def ocr_room(w, bpp, px, r, tmpdir, scale=3):
    """Room labels are light text on a fill colour: OCR the room alone as dark-on-white, enlarged."""
    import os
    x0, y0, rw, rh = r["x"], r["y"], r["w"], r["h"]
    rows = []
    for y in range(y0, y0 + rh):
        line = bytearray()
        for x in range(x0, x0 + rw):
            o = (y * w + x) * bpp
            lum = (px[o] * 299 + px[o + 1] * 587 + px[o + 2] * 114) // 1000
            line.append(0 if lum > 215 else 255)  # light text -> black; fill and walls -> white
        line = bytes(v for v in line for _ in range(scale))
        rows.extend([line] * scale)
    pad = 20
    W, H = rw * scale + 2 * pad, rh * scale + 2 * pad
    body = b"\xff" * (W * pad) + b"".join(b"\xff" * pad + l + b"\xff" * pad for l in rows) + b"\xff" * (W * pad)
    f = os.path.join(tmpdir, f"room-{r['id']}.pgm")
    open(f, "wb").write(b"P5 %d %d 255\n" % (W, H) + body)
    psm = "5" if rh > rw * 1.6 and rw < 60 else "6"  # tall thin boxes hold vertical text (stairs)
    txt = subprocess.run(["tesseract", f, "-", "--psm", psm], capture_output=True, text=True).stdout
    os.remove(f)
    return " ".join(txt.split())


def main():
    path = sys.argv[1]
    out = sys.argv[sys.argv.index("--out") + 1] if "--out" in sys.argv else None
    w, h, bpp, px = read_png(path)
    rs = rooms(w, h, bpp, px, min_area=max(400, w * h // 4000))
    words = ocr(path)
    import tempfile
    with tempfile.TemporaryDirectory() as tmp:
        for r in rs:
            if r["w"] >= 25 and r["h"] >= 25: r["label"] = ocr_room(w, bpp, px, r, tmp)
    loose = []
    for wd in words:
        cx, cy = wd["x"] + wd["w"] / 2, wd["y"] + wd["h"] / 2
        inside = [r for r in rs if r["x"] <= cx < r["x"] + r["w"] and r["y"] <= cy < r["y"] + r["h"]]
        if inside: min(inside, key=lambda r: r["w"] * r["h"]).setdefault("words", []).append(wd)
        else: loose.append(wd)
    res = {"image": {"width": w, "height": h}, "rooms": sorted(rs, key=lambda r: (r["y"], r["x"])), "loose": loose}
    if out: open(out, "w").write(json.dumps(res, indent=1))
    for r in res["rooms"]:
        print(f'room {r["id"]:>6} x{r["x"]:>5} y{r["y"]:>5} w{r["w"]:>5} h{r["h"]:>5} fill {r["fill"]} ratio {r["fillRatio"]}  [{r.get("label", "")}]')
    print("loose:", " | ".join(f'{x["text"]}@{x["x"]},{x["y"]}' for x in loose))


if __name__ == "__main__":
    main()
