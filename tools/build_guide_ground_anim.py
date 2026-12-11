"""Rebuild anim/wicker_command_book.zip, the Guide's dropped-item art.

The ground sprite follows the vanilla `books` bank: the prefab plays the
vanilla "book_brimstone" animation, and this build supplies the `books01`
symbol with the same frame box and pivot as Klei's book frames. The picture
starts from the brimstone book in the player's installed `anim/books.zip`
(perspective, page block, ink hatching and baked shadow), recolours the
cover to the Guide's maroon leather, borrows the ribbon from the research
book frame and draws the Guide's gold glasses emblem in the cover's
perspective.

Usage:
    python3 tools/build_guide_ground_anim.py [--books PATH] [--preview DIR]
"""

import argparse
import colorsys
import io
import math
import struct
import zlib
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "autonomous_wickerbottom" / "anim" / "wicker_command_book.zip"
DEFAULT_BOOKS = (Path.home() / "Library/Application Support/Steam/steamapps/common/Don't Starve Together"
                 / "dontstarve_steam.app/Contents/data/anim/books.zip")
BUILD_NAME = "wicker_command_book"
SYMBOL = "books01"
BASE_FRAME = 0      # book_brimstone: plain leather cover
RIBBON_FRAME = 7    # book_research_station: ribbon at the head of the pages
ATLAS_SIZE = 256


# ---------------------------------------------------------------- formats

def khash(name):
    h = 0
    for c in name.lower().encode("latin1"):
        h = (c + (h << 6) + (h << 16) - h) & 0xFFFFFFFF
    return h


class Reader:
    def __init__(self, data):
        self.data, self.pos = data, 0

    def take(self, fmt):
        values = struct.unpack_from("<" + fmt, self.data, self.pos)
        self.pos += struct.calcsize("<" + fmt)
        return values if len(values) > 1 else values[0]

    def string(self):
        size = self.take("I")
        text = self.data[self.pos:self.pos + size].decode("latin1")
        self.pos += size
        return text


def read_build(data):
    r = Reader(data)
    assert data[:4] == b"BILD"
    r.pos = 4
    version, symbol_count, _frames = r.take("III")
    name = r.string()
    atlases = [r.string() for _ in range(r.take("I"))]
    symbols = []
    for _ in range(symbol_count):
        symbol_hash, count = r.take("II")
        frames = []
        for _ in range(count):
            num, duration, x, y, w, h, vstart, vcount = r.take("II4fII")
            frames.append(dict(num=num, dur=duration, x=x, y=y, w=w, h=h, vstart=vstart, vcount=vcount))
        symbols.append(dict(hash=symbol_hash, frames=frames))
    verts = [r.take("6f") for _ in range(r.take("I"))]
    names = {}
    for _ in range(r.take("I")):
        symbol_hash = r.take("I")
        names[symbol_hash] = r.string()
    for symbol in symbols:
        symbol["name"] = names.get(symbol["hash"])
    return dict(version=version, name=name, atlases=atlases, symbols=symbols, verts=verts)


def write_build(name, atlas, symbol, frame, verts):
    out = bytearray(b"BILD")
    out += struct.pack("<III", 6, 1, 1)
    out += struct.pack("<I", len(name)) + name.encode("latin1")
    out += struct.pack("<I", 1) + struct.pack("<I", len(atlas)) + atlas.encode("latin1")
    out += struct.pack("<II", khash(symbol), 1)
    out += struct.pack("<II4fII", 0, 1, frame["x"], frame["y"], frame["w"], frame["h"], 0, len(verts))
    out += struct.pack("<I", len(verts))
    for vert in verts:
        out += struct.pack("<6f", *vert)
    out += struct.pack("<I", 1) + struct.pack("<I", khash(symbol))
    out += struct.pack("<I", len(symbol)) + symbol.encode("latin1")
    return bytes(out)


def rgb565(c):
    r, g, b = (c >> 11) & 31, (c >> 5) & 63, c & 31
    return ((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2))


def read_ktex_dxt5(data):
    assert data[:4] == b"KTEX"
    header = struct.unpack_from("<I", data, 4)[0]
    assert (header >> 4) & 31 == 2, "expected a DXT5 atlas"
    mips = (header >> 13) & 31
    w, h, _pitch, size = struct.unpack_from("<HHHI", data, 8)
    block = data[8 + 10 * mips:8 + 10 * mips + size]
    px = [[[0, 0, 0, 0] for _ in range(w)] for _ in range(h)]
    i = 0
    for by in range(0, h, 4):
        for bx in range(0, w, 4):
            a0, a1 = block[i], block[i + 1]
            abits = int.from_bytes(block[i + 2:i + 8], "little")
            if a0 > a1:
                alpha = [a0, a1] + [((7 - k) * a0 + k * a1) // 7 for k in range(1, 7)]
            else:
                alpha = [a0, a1] + [((5 - k) * a0 + k * a1) // 5 for k in range(1, 5)] + [0, 255]
            c0, c1, cbits = struct.unpack_from("<HHI", block, i + 8)
            e0, e1 = rgb565(c0), rgb565(c1)
            colors = [e0, e1, tuple((2 * e0[k] + e1[k]) // 3 for k in range(3)),
                      tuple((e0[k] + 2 * e1[k]) // 3 for k in range(3))]
            for p in range(16):
                x, y = bx + p % 4, by + p // 4
                if x < w and y < h:
                    px[y][x] = list(colors[(cbits >> (2 * p)) & 3]) + [alpha[(abits >> (3 * p)) & 7]]
            i += 16
    return px


def to565(c):
    r, g, b = (min(31, max(0, int(round(c[0] * 31 / 255)))),
               min(63, max(0, int(round(c[1] * 63 / 255)))),
               min(31, max(0, int(round(c[2] * 31 / 255)))))
    return (r << 11) | (g << 5) | b


def encode_block(pixels):
    """DXT5 block from 16 premultiplied RGBA pixels."""
    alphas = [p[3] for p in pixels]
    a0, a1 = max(alphas), min(alphas)
    if a0 == a1:
        aidx = [0] * 16
    else:
        apal = [a0, a1] + [((7 - k) * a0 + k * a1) // 7 for k in range(1, 7)]
        aidx = [min(range(8), key=lambda k: abs(apal[k] - a)) for a in alphas]
    abits = 0
    for p, k in enumerate(aidx):
        abits |= k << (3 * p)

    pts = [p[:3] for p in pixels if p[3] > 0] or [[0, 0, 0]]
    mean = [sum(p[k] for p in pts) / len(pts) for k in range(3)]
    cov = [[sum((p[i] - mean[i]) * (p[j] - mean[j]) for p in pts) for j in range(3)] for i in range(3)]
    axis = [1.0, 1.0, 1.0]
    for _ in range(8):
        axis = [sum(cov[i][j] * axis[j] for j in range(3)) for i in range(3)]
        norm = math.sqrt(sum(v * v for v in axis)) or 1.0
        axis = [v / norm for v in axis]
    proj = [sum((p[k] - mean[k]) * axis[k] for k in range(3)) for p in pts]
    lo, hi = min(proj), max(proj)
    e0 = [mean[k] + hi * axis[k] for k in range(3)]
    e1 = [mean[k] + lo * axis[k] for k in range(3)]
    c0, c1 = to565(e0), to565(e1)
    if c0 < c1:
        c0, c1 = c1, c0
    if c0 == c1:
        cidx = [0] * 16
    else:
        q0, q1 = rgb565(c0), rgb565(c1)
        cpal = [q0, q1, tuple((2 * q0[k] + q1[k]) / 3 for k in range(3)),
                tuple((q0[k] + 2 * q1[k]) / 3 for k in range(3))]
        cidx = [min(range(4), key=lambda k: sum((cpal[k][j] - p[j]) ** 2 for j in range(3))) for p in pixels]
    cbits = 0
    for p, k in enumerate(cidx):
        cbits |= k << (2 * p)
    return bytes([a0, a1]) + abits.to_bytes(6, "little") + struct.pack("<HHI", c0, c1, cbits)


def downsample(px):
    h, w = len(px), len(px[0])
    nh, nw = max(1, h // 2), max(1, w // 2)
    out = []
    for y in range(nh):
        row = []
        for x in range(nw):
            acc = [0, 0, 0, 0]
            for dy in (0, 1):
                for dx in (0, 1):
                    p = px[min(h - 1, 2 * y + dy)][min(w - 1, 2 * x + dx)]
                    for k in range(4):
                        acc[k] += p[k]
            row.append([(v + 2) // 4 for v in acc])
        out.append(row)
    return out


def write_ktex_dxt5(px):
    levels = [px]
    while len(levels[-1]) > 1 or len(levels[-1][0]) > 1:
        levels.append(downsample(levels[-1]))
    header = 0 | (2 << 4) | (1 << 9) | (len(levels) << 13) | (3 << 18) | (0xFFF << 20)
    out = bytearray(b"KTEX") + struct.pack("<I", header)
    blobs = []
    for level in levels:
        h, w = len(level), len(level[0])
        blob = bytearray()
        for by in range(0, max(h, 4), 4):
            for bx in range(0, max(w, 4), 4):
                block = [level[min(h - 1, by + p // 4)][min(w - 1, bx + p % 4)] for p in range(16)]
                blob += encode_block(block)
        blobs.append(blob)
        out += struct.pack("<HHHI", w, h, max(1, (w + 3) // 4) * 16, len(blob))
    for blob in blobs:
        out += blob
    return bytes(out)


def write_png(path, px):
    h, w = len(px), len(px[0])
    raw = bytearray()
    for row in px:
        raw.append(0)
        for c in row:
            raw += bytes(max(0, min(255, int(v))) for v in c)

    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body) & 0xFFFFFFFF)

    Path(path).write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                           + chunk(b"IDAT", zlib.compress(bytes(raw), 9)) + chunk(b"IEND", b""))


# ---------------------------------------------------------------- artwork

def crop(atlas, build, index):
    frame = build["symbols"][0]["frames"][index]
    verts = build["verts"][frame["vstart"]:frame["vstart"] + frame["vcount"]]
    size = len(atlas)
    x0 = int(round(min(v[3] for v in verts) * size))
    y0 = int(round(min(v[4] for v in verts) * size))
    return [row[x0:x0 + int(frame["w"])] for row in atlas[y0:y0 + int(frame["h"])]], frame


def unpremultiply(px):
    out = []
    for row in px:
        line = []
        for r, g, b, a in row:
            if a == 0:
                line.append([0.0, 0.0, 0.0, 0.0])
            else:
                line.append([min(255.0, r * 255.0 / a), min(255.0, g * 255.0 / a), min(255.0, b * 255.0 / a), float(a)])
        out.append(line)
    return out


def premultiply(px):
    return [[[int(round(c[k] * c[3] / 255.0)) for k in range(3)] + [int(round(c[3]))] for c in row] for row in px]


LEATHER_HUE = 0.985


def recolour(c):
    r, g, b, a = c
    if a == 0:
        return c
    h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
    if s > 0.35 and (h < 0.04 or h > 0.94) and v > 0.05:
        # Brimstone red leather becomes the Guide's maroon leather.
        _, l, ss = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        r, g, b = colorsys.hls_to_rgb(LEATHER_HUE, l * 0.74, ss * 0.7)
    elif s > 0.45 and 0.04 <= h < 0.17:
        # Orange corner caps become darker leather patches.
        _, l, _ = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
        r, g, b = colorsys.hls_to_rgb(LEATHER_HUE, l * 0.5, 0.3)
    elif s < 0.2 and v > 0.5:
        # Page edges take the Guide's slightly warmer paper tone.
        r, g, b = r / 255, g / 255 * 0.985, b / 255 * 0.93
    else:
        return c
    return [r * 255, g * 255, b * 255, a]


def diff(p, q):
    return sum(abs(p[k] - q[k]) for k in range(4))


def paste_ribbon(base, other):
    """Copy the ribbon and its ink outline from the research book frame."""
    h, w = len(base), len(base[0])
    best = None
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            score = 0
            for y in range(20, 90, 2):
                for x in range(115, 200, 2):
                    yy, xx = y + dy, x + dx
                    if 0 <= yy < len(other) and 0 <= xx < len(other[0]):
                        score += diff(base[y][x], other[yy][xx])
            if best is None or score < best[0]:
                best = (score, dx, dy)
    _, dx, dy = best
    ribbon = set()
    for y in range(0, 50):
        for x in range(45, 100):
            yy, xx = y + dy, x + dx
            if not (0 <= yy < len(other) and 0 <= xx < len(other[0])):
                continue
            r, g, b, a = other[yy][xx]
            if a < 128:
                continue
            hh, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            if s > 0.35 and (hh < 0.05 or hh > 0.95) and l > 0.12:
                ribbon.add((x, y))
    mask = set()
    for x, y in ribbon:
        for oy in range(-3, 4):
            for ox in range(-3, 4):
                if ox * ox + oy * oy <= 10:
                    mask.add((x + ox, y + oy))
    for x, y in mask:
        if 0 <= x < w and 0 <= y < h:
            yy, xx = y + dy, x + dx
            if 0 <= yy < len(other) and 0 <= xx < len(other[0]):
                base[y][x] = list(other[yy][xx])
    return (dx, dy), len(ribbon)


def rounded_box(px_, py_, hx, hy, radius):
    qx, qy = abs(px_) - hx + radius, abs(py_) - hy + radius
    return math.hypot(max(qx, 0), max(qy, 0)) + min(max(qx, qy), 0) - radius


# Cover frame of the vanilla book, measured from the moon book's inset border:
# centre, the width axis (spine on the lower left toward the fore edge on the
# upper right) and the height axis (along the spine, head to tail).
COVER_CENTRE = (108.5, 82.5)
WIDTH_AXIS = (0.939, -0.343)
HEIGHT_AXIS = (0.830, 0.557)

GOLD = (226, 176, 78)
GOLD_LIGHT = (250, 218, 128)
GOLD_DARK = (168, 112, 46)
INK = (12, 6, 6)

# Glasses in cover pixels: two wide lenses joined by a short bridge, like the inventory icon.
LENS_HALF = (13.5, 7.0)
LENS_GAP = 11.0
BAND = 3.2
OUTLINE = 1.7
BRIDGE_HALF_T = 1.6


def glasses_sample(s, t):
    """Return the RGB painted at cover coordinates (s, t), 'lens' for a lens opening, or None."""
    lens_centre = LENS_GAP / 2 + LENS_HALF[0]
    ink = False
    for side in (-1, 1):
        ls = s - side * lens_centre
        outer = rounded_box(ls, t, LENS_HALF[0], LENS_HALF[1], 2.2)
        inner = rounded_box(ls, t, LENS_HALF[0] - BAND, LENS_HALF[1] - BAND, 1.0)
        if outer <= 0 and inner >= 0:
            # Lit from the upper left of the cover, as the vanilla emblems are.
            if inner < OUTLINE * 0.2 and (t > 0 or ls > 0) and t > -LENS_HALF[1] + BAND:
                return GOLD_DARK if t > 0 else GOLD
            return GOLD_LIGHT if (t < -LENS_HALF[1] + BAND * 0.9 or ls < -LENS_HALF[0] + BAND * 0.9) else GOLD
        if outer <= OUTLINE and inner >= -OUTLINE:
            ink = True
        if inner < -OUTLINE:
            return "lens"
    bridge = rounded_box(s, t + 1.0, LENS_GAP / 2 + 0.5, BRIDGE_HALF_T, 0.5)
    if bridge <= 0:
        return GOLD_DARK if t + 1.0 > 0.4 else GOLD
    if bridge <= OUTLINE:
        ink = True
    return INK if ink else None


def draw_glasses(px):
    cx, cy = COVER_CENTRE
    ux, uy = WIDTH_AXIS
    vx, vy = HEIGHT_AXIS
    det = ux * vy - uy * vx
    radius = LENS_GAP / 2 + 2 * LENS_HALF[0] + 4
    samples = 4
    for y in range(int(cy - radius), int(cy + radius) + 1):
        for x in range(int(cx - radius), int(cx + radius) + 1):
            acc = [0.0, 0.0, 0.0]
            hits = 0
            lens = 0
            for sy in range(samples):
                for sx in range(samples):
                    dx = x + (sx + 0.5) / samples - cx
                    dy = y + (sy + 0.5) / samples - cy
                    s = (dx * vy - dy * vx) / det
                    t = (ux * dy - uy * dx) / det
                    colour = glasses_sample(s, t)
                    if colour == "lens":
                        lens += 1
                    elif colour is not None:
                        hits += 1
                        for k in range(3):
                            acc[k] += colour[k]
            total = samples * samples
            base = px[y][x]
            if lens:
                # The lens openings show the cover a shade darker.
                f = 1 - 0.22 * lens / total
                base = [base[0] * f, base[1] * f, base[2] * f, base[3]]
            if hits:
                cover = hits / total
                base = [acc[k] / hits * cover + base[k] * (1 - cover) for k in range(3)] + [base[3]]
            px[y][x] = base


def build_art(books_zip):
    with ZipFile(books_zip) as archive:
        build = read_build(archive.read("build.bin"))
        atlas = read_ktex_dxt5(archive.read("atlas-0.tex"))
    assert build["symbols"][0]["name"] == SYMBOL
    base, frame = crop(atlas, build, BASE_FRAME)
    other, _ = crop(atlas, build, RIBBON_FRAME)
    base, other = unpremultiply(base), unpremultiply(other)
    art = [[recolour(c) for c in row] for row in base]
    offset, ribbon_pixels = paste_ribbon(art, other)
    draw_glasses(art)
    return premultiply(art), frame, dict(ribbon_offset=offset, ribbon_pixels=ribbon_pixels)


def package(art, frame):
    w, h = int(frame["w"]), int(frame["h"])
    atlas = [[[0, 0, 0, 0] for _ in range(ATLAS_SIZE)] for _ in range(ATLAS_SIZE)]
    for y in range(h):
        atlas[y][:w] = [list(c) for c in art[y]]
    # Same frame box and pivot as the vanilla frame; the atlas row grows downward
    # while the symbol's y grows upward, as in Klei's builds.
    x0, x1 = frame["x"] - w / 2, frame["x"] + w / 2
    y0, y1 = frame["y"] - h / 2, frame["y"] + h / 2
    u1, v1 = w / ATLAS_SIZE, h / ATLAS_SIZE
    verts = [
        (x0, y0, 0, 0, v1, 0), (x1, y0, 0, u1, v1, 0), (x0, y1, 0, 0, 0, 0),
        (x1, y0, 0, u1, v1, 0), (x1, y1, 0, u1, 0, 0), (x0, y1, 0, 0, 0, 0),
    ]
    build = write_build(BUILD_NAME, "atlas-0.tex", SYMBOL, frame, verts)
    texture = write_ktex_dxt5(atlas)
    buffer = io.BytesIO()
    with ZipFile(buffer, "w") as archive:
        for name, body in (("build.bin", build), ("atlas-0.tex", texture)):
            entry = ZipInfo(name, date_time=(1980, 1, 1, 0, 0, 0))
            entry.compress_type = ZIP_DEFLATED
            archive.writestr(entry, body)
    return buffer.getvalue()


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--books", type=Path, default=DEFAULT_BOOKS, help="vanilla anim/books.zip")
    parser.add_argument("--output", type=Path, default=OUTPUT)
    parser.add_argument("--preview", type=Path, help="also write the straight-alpha sprite PNG here")
    args = parser.parse_args()
    art, frame, info = build_art(args.books)
    args.output.write_bytes(package(art, frame))
    if args.preview:
        straight = [[[c[k] * 255 // c[3] if c[3] else 0 for k in range(3)] + [c[3]] for c in row] for row in art]
        write_png(args.preview, straight)
    print(f"Wrote {args.output} (frame {frame['w']:.0f}x{frame['h']:.0f} at {frame['x']:.3f},{frame['y']:.3f}; {info})")


if __name__ == "__main__":
    main()
