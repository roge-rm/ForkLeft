"""Willow Timber treeline: spruce, fir, pine and aspen with alpha needle and leaf cards.

Run headless from the repo root:
    blender -b --factory-startup -P art/blender/willow_trees.py

Writes art/textures/willow_trees.png, the atlas, and art/models/willow_trees.glb with one
node per variant (spruce_a, ..., aspen_b) and a lighter `_far` copy of each for the back rows.
Each variant is one mesh on one material: trunks and branches use the bark strip at the
bottom of the atlas, foliage uses the needle and leaf tiles above it.

Trees stand on z = 0 at the origin in metres. Card normals point out from the crown so the
foliage shades like a soft mass, and vertex colours carry the species tint and a baked
darkening towards the trunk and the lower crown.
"""

import math
import os
import random
import struct
import zlib

import bpy
import numpy as np
from mathutils import Matrix, Vector

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
ATLAS = os.path.join(ROOT, "art", "textures", "willow_trees.png")
MODEL = os.path.join(ROOT, "art", "models", "willow_trees.glb")

SIZE = 1024
SS = 2  # paint at twice the size and average down for soft edges
# Atlas regions in pixels, (x, y, width, height) with y up from the bottom as Blender UVs are.
BARK = (0, 0, 1024, 128)
TILES = {
    "spruce": (0, 128, 512, 448),
    "fir": (512, 128, 512, 448),
    "pine": (0, 576, 512, 448),
    "aspen": (512, 576, 512, 448),
}


def srgb_to_linear(c):
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def hex_rgb(code):
    return tuple(int(code[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


# ---------------------------------------------------------------- atlas painting


class Canvas:
    """Premultiplied RGBA canvas, y up, painted with soft-edged strokes."""

    def __init__(self, size):
        self.size = size
        self.rgb = np.zeros((size, size, 3), np.float32)
        self.alpha = np.zeros((size, size), np.float32)
        self.clip = (0, 0, size, size)

    def _window(self, lo_x, lo_y, hi_x, hi_y):
        x0, y0 = max(int(lo_x) - 2, self.clip[0]), max(int(lo_y) - 2, self.clip[1])
        x1, y1 = min(int(hi_x) + 3, self.clip[2]), min(int(hi_y) + 3, self.clip[3])
        if x1 <= x0 or y1 <= y0:
            return None
        ys, xs = np.mgrid[y0:y1, x0:x1].astype(np.float32) + 0.5
        return (slice(y0, y1), slice(x0, x1)), xs, ys

    def _over(self, window, cover, colour):
        cover = cover.astype(np.float32)
        self.rgb[window] = self.rgb[window] * (1.0 - cover[..., None]) + np.array(colour, np.float32) * cover[..., None]
        self.alpha[window] = self.alpha[window] * (1.0 - cover) + cover

    def stroke(self, a, b, r0, r1, colour, opacity=1.0):
        """Tapered capsule from a to b, radius r0 to r1 in pixels."""
        pad = max(r0, r1) + 1
        got = self._window(min(a[0], b[0]) - pad, min(a[1], b[1]) - pad, max(a[0], b[0]) + pad, max(a[1], b[1]) + pad)
        if got is None:
            return
        window, xs, ys = got
        dx, dy = b[0] - a[0], b[1] - a[1]
        length2 = max(dx * dx + dy * dy, 1e-6)
        t = np.clip(((xs - a[0]) * dx + (ys - a[1]) * dy) / length2, 0.0, 1.0)
        dist = np.hypot(xs - (a[0] + t * dx), ys - (a[1] + t * dy))
        cover = np.clip(r0 + (r1 - r0) * t - dist + 0.5, 0.0, 1.0) * opacity
        self._over(window, cover, colour)

    def leaf(self, centre, angle, length, width, colour, vein):
        """Rounded leaf with a short point, shaded lighter on one half."""
        pad = length + 2
        got = self._window(centre[0] - pad, centre[1] - pad, centre[0] + pad, centre[1] + pad)
        if got is None:
            return
        window, xs, ys = got
        c, s = math.cos(angle), math.sin(angle)
        u = (xs - centre[0]) * c + (ys - centre[1]) * s
        v = -(xs - centre[0]) * s + (ys - centre[1]) * c
        tip = np.clip(u / length, 0.0, 1.0)
        half = width * (1.0 - tip ** 2.2 * 0.85)
        q = np.sqrt((u / length) ** 2 + (v / np.maximum(half, 0.5)) ** 2)
        cover = np.clip((1.0 - q) * min(length, width) + 0.5, 0.0, 1.0)
        light = np.clip(0.5 + v / (width * 2.4), 0.0, 1.0)
        shade = (0.86 + 0.24 * light)[..., None] * np.array(colour, np.float32)
        rib = np.clip(1.6 - np.abs(v) * 1.1, 0.0, 1.0) * (u > -length * 0.9) * (u < length * 0.7)
        shade = shade * (1.0 - rib[..., None] * 0.35) + np.array(vein, np.float32) * rib[..., None] * 0.35
        cover = cover.astype(np.float32)
        self.rgb[window] = self.rgb[window] * (1.0 - cover[..., None]) + shade * cover[..., None]
        self.alpha[window] = self.alpha[window] * (1.0 - cover) + cover

    def fill(self, region, rgb):
        x, y, w, h = (v * SS for v in region)
        self.rgb[y:y + h, x:x + w] = rgb
        self.alpha[y:y + h, x:x + w] = 1.0


def mix(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def jitter(colour, rng, amount):
    k = 1.0 + rng.uniform(-amount, amount)
    return tuple(min(1.0, c * k) for c in colour)


class Tile:
    """Maps a tile's unit square (x across, y from the twig base to the tip) onto the canvas."""

    def __init__(self, region, canvas=None):
        x, y, w, h = region
        self.x, self.y, self.w, self.h = x * SS, y * SS, w * SS, h * SS
        if canvas is not None:
            canvas.clip = (self.x + 4, self.y + 4, self.x + self.w - 4, self.y + self.h - 4)

    def p(self, u, v):
        return (self.x + u * self.w, self.y + v * self.h)


def needle_twig(canvas, tile, rng, path, needle, spread, palette, density=1.0, bare=0.0):
    """Needles both sides along a polyline in tile units. `spread` is the needle angle off
    the twig in radians, `needle` the needle length in canvas pixels."""
    points = [tile.p(*q) for q in path]
    total = sum(math.dist(points[i], points[i + 1]) for i in range(len(points) - 1))
    step = 3.6 / density
    walked = 0.0
    for i in range(len(points) - 1):
        a, b = points[i], points[i + 1]
        seg = math.dist(a, b)
        heading = math.atan2(b[1] - a[1], b[0] - a[0])
        at = 0.0
        while at < seg:
            frac = (walked + at) / total
            if frac >= bare:
                base = (a[0] + (b[0] - a[0]) * at / seg, a[1] + (b[1] - a[1]) * at / seg)
                young = max(0.0, (frac - 0.72) / 0.28)
                for side in (-1, 1, -1, 1):
                    turn = heading + side * (spread + rng.uniform(-0.45, 0.35))
                    size = needle * rng.uniform(0.75, 1.15) * (1.0 - 0.35 * max(0.0, frac - 0.8) / 0.2)
                    tip = (base[0] + math.cos(turn) * size, base[1] + math.sin(turn) * size)
                    tone = mix(palette[0], palette[1], rng.random() ** 0.8)
                    tone = mix(tone, palette[2], young * rng.uniform(0.4, 1.0))
                    canvas.stroke(base, tip, 2.0, 1.1, tone)
            at += step * rng.uniform(0.8, 1.2)
        walked += seg


def curve(a, b, bend, steps=5):
    """Polyline from a to b bowed sideways by `bend` in tile units."""
    out = []
    nx, ny = -(b[1] - a[1]), b[0] - a[0]
    length = math.hypot(nx, ny) or 1.0
    for i in range(steps + 1):
        t = i / steps
        bow = math.sin(math.pi * t) * bend
        out.append((a[0] + (b[0] - a[0]) * t + nx / length * bow, a[1] + (b[1] - a[1]) * t + ny / length * bow))
    return out


def paint_frond(canvas, region, seed, palette, twig, needle, spread, side_angle, width_curve, side_gap, density):
    """Feathery conifer spray: a main twig with alternating side twigs, all covered in needles."""
    rng = random.Random(seed)
    tile = Tile(region, canvas)
    main = curve((0.5, 0.03), (0.5 + rng.uniform(-0.03, 0.03), 0.95), rng.uniform(-0.03, 0.03), 8)
    sides = []
    v = 0.07
    flip = 1
    while v < 0.86:
        # Uneven twig lengths keep the spray outline ragged rather than leaf-shaped.
        reach = width_curve(v) * (rng.uniform(0.75, 1.2) if rng.random() > 0.12 else 0.45)
        angle = side_angle(v) + rng.uniform(-0.12, 0.12)
        start = (0.5 + (main[-1][0] - 0.5) * v, v)
        end = (start[0] + flip * math.sin(angle) * reach, min(0.97, v + math.cos(angle) * reach * tile.w / tile.h))
        end = (min(0.97, max(0.03, end[0])), end[1])
        sides.append(curve(start, end, flip * rng.uniform(-0.04, 0.02), 4))
        flip = -flip
        v += side_gap * rng.uniform(0.8, 1.25)
    # Short third-order twigs off each side twig fill the spray out.
    for path in list(sides):
        start, end = path[0], path[-1]
        length = math.dist(start, end)
        if length < 0.12:
            continue
        heading = math.atan2(end[1] - start[1], end[0] - start[0])
        for k in range(int(length / 0.07)):
            t = 0.25 + 0.7 * (k + rng.uniform(0.0, 0.6)) / max(1, int(length / 0.07))
            root = (start[0] + (end[0] - start[0]) * t, start[1] + (end[1] - start[1]) * t)
            turn = heading + (1 if k % 2 else -1) * rng.uniform(0.6, 0.9)
            reach = length * rng.uniform(0.22, 0.34) * (1.1 - t * 0.5)
            tip = (root[0] + math.cos(turn) * reach, root[1] + math.sin(turn) * reach * tile.w / tile.h)
            tip = (min(0.97, max(0.03, tip[0])), min(0.97, max(0.03, tip[1])))
            sides.append([root, tip])
    for path in sides:
        canvas.stroke(tile.p(*path[0]), tile.p(*path[-1]), 2.2, 1.0, twig)
    for i in range(len(main) - 1):
        canvas.stroke(tile.p(*main[i]), tile.p(*main[i + 1]), 4.0 - 2.5 * i / len(main), 3.6 - 2.5 * i / len(main), twig)
    for path in sides:
        needle_twig(canvas, tile, rng, path, needle, spread, palette, density)
    needle_twig(canvas, tile, rng, main, needle * 1.1, spread, palette, density)


def paint_pine(canvas, region, seed):
    """Pine branch end: a bare twig forking into upturned bottle brushes of long needles."""
    rng = random.Random(seed)
    tile = Tile(region, canvas)
    twig = hex_rgb("5a4634")
    palette = (hex_rgb("15271f"), hex_rgb("32503d"), hex_rgb("5e7b5c"))
    fork = (0.5, 0.26)
    canvas.stroke(tile.p(0.5, 0.02), tile.p(*fork), 5.0, 4.0, twig)
    # Brush start, brush end and needle scale for each shoot.
    shoots = [((0.24, 0.50), (0.18, 0.70), 0.85), ((0.40, 0.56), (0.38, 0.80), 1.0), ((0.60, 0.58), (0.64, 0.82), 0.95),
        ((0.76, 0.48), (0.83, 0.66), 0.8), ((0.50, 0.45), (0.51, 0.62), 0.75), ((0.31, 0.38), (0.22, 0.47), 0.6),
        ((0.69, 0.37), (0.78, 0.45), 0.6)]
    for start, end, size in shoots:
        canvas.stroke(tile.p(*fork), tile.p(*start), 3.4, 2.6, twig)
        canvas.stroke(tile.p(*start), tile.p(*end), 2.6, 1.4, twig)
    for start, end, size in shoots:
        a, b = tile.p(*start), tile.p(*end)
        heading = math.atan2(b[1] - a[1], b[0] - a[0])
        for _ in range(int(240 * size)):
            t = rng.random() ** 0.7
            base = (a[0] + (b[0] - a[0]) * t + rng.uniform(-3, 3), a[1] + (b[1] - a[1]) * t + rng.uniform(-3, 3))
            turn = heading + rng.choice((-1, 1)) * rng.uniform(0.15, 1.0) * (1.1 - 0.5 * t)
            length = rng.uniform(70, 140) * size * (1.15 - 0.4 * t)
            bend = rng.uniform(-0.2, 0.2)
            mid = (base[0] + math.cos(turn) * length * 0.55, base[1] + math.sin(turn) * length * 0.55)
            tip = (mid[0] + math.cos(turn + bend) * length * 0.45, mid[1] + math.sin(turn + bend) * length * 0.45)
            tone = mix(palette[0], palette[1], rng.random() ** 0.7)
            tone = mix(tone, palette[2], t * rng.uniform(0.0, 0.7))
            canvas.stroke(base, mid, 1.9, 1.6, tone)
            canvas.stroke(mid, tip, 1.6, 0.9, tone)


def paint_aspen(canvas, region, seed):
    """Aspen twig with round, pointed leaves in uneven clumps."""
    rng = random.Random(seed)
    tile = Tile(region, canvas)
    twig = hex_rgb("6b6a5a")
    greens = [hex_rgb("4f7428"), hex_rgb("6f8f33"), hex_rgb("8fa944"), hex_rgb("a5b552"), hex_rgb("5f8a3a")]
    vein = hex_rgb("c9d48a")
    main = curve((0.5, 0.02), (0.47, 0.92), 0.04, 6)
    branches = [main]
    for v, side in ((0.22, -1), (0.36, 1), (0.52, -1), (0.63, 1), (0.76, -1)):
        start = (0.5 + (0.47 - 0.5) * v, v)
        reach = rng.uniform(0.22, 0.36) * (1.0 - v * 0.4)
        end = (start[0] + side * reach, min(0.95, v + rng.uniform(0.10, 0.22)))
        branches.append(curve(start, end, side * 0.03, 3))
    for path in branches:
        for i in range(len(path) - 1):
            canvas.stroke(tile.p(*path[i]), tile.p(*path[i + 1]), 2.6, 1.8, twig)
    for path in branches:
        points = [tile.p(*q) for q in path]
        for i in range(len(points) - 1):
            a, b = points[i], points[i + 1]
            for _ in range(12 if path is not main else 9):
                t = rng.random()
                if path is main and (i + t) / (len(points) - 1) < 0.18:
                    continue
                base = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
                turn = math.atan2(b[1] - a[1], b[0] - a[0]) + rng.choice((-1, 1)) * rng.uniform(0.5, 1.5)
                stalk = rng.uniform(14, 30)
                hang = (base[0] + math.cos(turn) * stalk, base[1] + math.sin(turn) * stalk)
                canvas.stroke(base, hang, 1.2, 0.9, twig)
                size = rng.uniform(30, 44)
                lean = turn + rng.uniform(-0.6, 0.6)
                centre = (hang[0] + math.cos(lean) * size * 0.85, hang[1] + math.sin(lean) * size * 0.85)
                tone = jitter(rng.choice(greens), rng, 0.12)
                if rng.random() < 0.15:
                    tone = mix(tone, hex_rgb("b9c49a"), 0.5)
                canvas.leaf(centre, lean, size, size * rng.uniform(0.78, 0.95), tone, vein)


def value_noise(rng, shape, cells):
    """Smooth noise, `cells` grid points per axis, bilinear across the shape."""
    grid = np.array([[rng.random() for _ in range(cells[1] + 1)] for _ in range(cells[0] + 1)], np.float32)
    ys = np.linspace(0, cells[0], shape[0], endpoint=False)
    xs = np.linspace(0, cells[1], shape[1], endpoint=False)
    y0, x0 = ys.astype(int), xs.astype(int)
    fy, fx = (ys - y0)[:, None], (xs - x0)[None, :]
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    a = grid[y0][:, x0]
    b = grid[y0][:, x0 + 1]
    c = grid[y0 + 1][:, x0]
    d = grid[y0 + 1][:, x0 + 1]
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


def paint_bark(canvas):
    """Bottom strip: x runs up the trunk, y around it. Lower half aspen, upper half conifer."""
    rng = random.Random(7)
    x, y, w, h = (v * SS for v in BARK)
    half = h // 2
    # Conifer bark: long scaly plates split by dark furrows.
    plates = value_noise(rng, (half, w), (6, 48))
    fine = value_noise(rng, (half, w), (24, 220))
    furrow = np.abs(value_noise(rng, (half, w), (9, 30)) - 0.5) * 2.0
    tone = 0.55 + 0.35 * plates + 0.15 * fine
    tone *= np.clip(furrow * 3.0, 0.35, 1.0)
    brown = np.array(hex_rgb("6e5a48"), np.float32)
    canvas.rgb[y + half:y + h, x:x + w] = tone[..., None] * brown
    canvas.alpha[y + half:y + h, x:x + w] = 1.0
    # Aspen bark: pale and smooth with dark lenticels across the trunk and a rough foot.
    smooth = value_noise(rng, (half, w), (4, 40))
    pale = np.array(hex_rgb("d3d4c4"), np.float32) * (0.88 + 0.12 * smooth)[..., None]
    green = np.array(hex_rgb("b9c1a2"), np.float32)
    pale = pale * (1.0 - 0.3 * smooth[..., None]) + green * 0.3 * smooth[..., None]
    foot = np.clip(1.0 - np.arange(w, dtype=np.float32) / (w * 0.12), 0.0, 1.0)[None, :]
    rough = value_noise(rng, (half, w), (16, 160))
    dark = np.array(hex_rgb("3d3a34"), np.float32)
    mixk = (foot * (0.55 + 0.45 * rough))[..., None]
    canvas.rgb[y:y + half, x:x + w] = pale * (1.0 - mixk) + dark * mixk
    canvas.alpha[y:y + half, x:x + w] = 1.0
    for _ in range(420):
        cx = rng.uniform(w * 0.1, w)
        cy = rng.uniform(4, half - 4)
        length = rng.uniform(3, 14)
        canvas.stroke((x + cx, y + cy - length), (x + cx + rng.uniform(-1, 1), y + cy + length),
            rng.uniform(1.0, 2.4), 1.0, hex_rgb("2f2d28"), rng.uniform(0.5, 0.9))
    for _ in range(26):
        cx = rng.uniform(w * 0.12, w * 0.95)
        cy = rng.uniform(10, half - 10)
        canvas.leaf((x + cx, y + cy), math.pi * 0.5 + rng.uniform(-0.3, 0.3), rng.uniform(8, 16),
            rng.uniform(5, 9), hex_rgb("27251f"), hex_rgb("27251f"))


def build_atlas():
    canvas = Canvas(SIZE * SS)
    paint_bark(canvas)
    spruce = (hex_rgb("1f3326"), hex_rgb("4b6a4c"), hex_rgb("86a06a"))
    paint_frond(canvas, TILES["spruce"], 11, spruce, hex_rgb("5c4a3a"), needle=40, spread=0.8,
        side_angle=lambda v: 0.95 - 0.35 * v,
        width_curve=lambda v: 0.47 * math.sin(math.pi * min(1.0, 0.12 + v)) ** 0.7 * (1.0 - 0.35 * v),
        side_gap=0.038, density=1.2)
    fir = (hex_rgb("193126"), hex_rgb("3d6150"), hex_rgb("7f9d78"))
    paint_frond(canvas, TILES["fir"], 23, fir, hex_rgb("4f4436"), needle=42, spread=1.25,
        side_angle=lambda v: 1.05 - 0.25 * v,
        width_curve=lambda v: 0.44 * math.sin(math.pi * min(1.0, 0.2 + v * 0.95)) ** 0.5,
        side_gap=0.042, density=1.3)
    paint_pine(canvas, TILES["pine"], 37)
    paint_aspen(canvas, TILES["aspen"], 41)

    # Average down, then spread colour into the clear pixels so filtering never pulls in black.
    def down(a):
        return a.reshape(SIZE, SS, SIZE, SS, *a.shape[2:]).mean(axis=(1, 3))

    alpha = down(canvas.alpha)
    rgb = down(canvas.rgb) / np.maximum(alpha[..., None], 1e-4)
    known = alpha > 0.05
    def shift(a, dy, dx):
        out = np.zeros_like(a)
        h, w = a.shape[:2]
        out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = a[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
        return out

    for _ in range(24):
        total = np.zeros_like(rgb)
        count = np.zeros(alpha.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            count += shift(known, dy, dx)
            total += shift(rgb * known[..., None], dy, dx)
        grow = (~known) & (count > 0)
        rgb[grow] = total[grow] / count[grow][..., None]
        known = known | grow
    for name, (x, y, w, h) in TILES.items():
        block = rgb[y:y + h, x:x + w]
        mean = block[alpha[y:y + h, x:x + w] > 0.5].mean(axis=0)
        block[~known[y:y + h, x:x + w]] = mean
    # Linear-to-sRGB is not needed: everything above was painted in sRGB values.
    image = np.concatenate([np.clip(rgb, 0, 1), np.clip(alpha, 0, 1)[..., None]], axis=2)
    write_png(ATLAS, np.flipud(image))
    print("wrote", ATLAS)


def write_png(path, image):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    data = (image * 255.0 + 0.5).astype(np.uint8)
    height, width = data.shape[:2]
    raw = b"".join(b"\x00" + data[row].tobytes() for row in range(height))

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)

    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n")
        out.write(chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)))
        out.write(chunk(b"IDAT", zlib.compress(raw, 9)))
        out.write(chunk(b"IEND", b""))


# ---------------------------------------------------------------- tree geometry


# Part of each tile the cards show, (u0, u1, v0, v1), cropping the bare pine stalk.
CROP = {"pine": (0.04, 0.96, 0.24, 0.96)}


def tile_uv(name, u, v):
    """Unit tile coordinates to atlas UVs, inset a few pixels from the tile edge."""
    x, y, w, h = TILES[name]
    u0, u1, v0, v1 = CROP.get(name, (0.0, 1.0, 0.0, 1.0))
    u, v = u0 + (u1 - u0) * u, v0 + (v1 - v0) * v
    inset = 3
    return ((x + inset + u * (w - 2 * inset)) / SIZE, (y + inset + v * (h - 2 * inset)) / SIZE)


def bark_uv(aspen, along, around):
    x, y, w, h = BARK
    row = y + (2 if aspen else h // 2 + 2)
    return ((x + 2 + along * (w - 4)) / SIZE, (row + around * (h // 2 - 4)) / SIZE)


class Mesh:
    """Faces with their own corners: position, normal, UV and linear colour per corner."""

    def __init__(self):
        self.verts, self.faces, self.normals, self.uvs, self.colours = [], [], [], [], []

    def quad(self, corners, normals, uvs, colours):
        first = len(self.verts)
        self.verts.extend(corners)
        self.normals.extend(normals)
        self.uvs.extend(uvs)
        self.colours.extend(colours)
        self.faces.append(tuple(range(first, first + len(corners))))

    def triangles(self):
        return sum(len(f) - 2 for f in self.faces)

    def object(self, name, material):
        data = bpy.data.meshes.new(name)
        data.from_pydata([tuple(v) for v in self.verts], [], self.faces)
        data.materials.append(material)
        colour = data.color_attributes.new("Col", "FLOAT_COLOR", "CORNER")
        data.color_attributes.active_color = colour
        data.color_attributes.render_color_index = 0
        uv = data.uv_layers.new(name="UVMap")
        for loop in data.loops:
            uv.data[loop.index].uv = self.uvs[loop.vertex_index]
            c = self.colours[loop.vertex_index]
            colour.data[loop.index].color = (c[0], c[1], c[2], 1.0)
        data.validate()
        data.normals_split_custom_set([tuple(self.normals[loop.vertex_index]) for loop in data.loops])
        obj = bpy.data.objects.new(name, data)
        bpy.context.scene.collection.objects.link(obj)
        return obj


def perpendicular(axis):
    other = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
    side = axis.cross(other).normalized()
    return side, side.cross(axis).normalized()


def limb(mesh, points, radii, sides, aspen, tone, along=(0.0, 1.0)):
    """Tapered tube through `points`, open at both ends."""
    rings = []
    for i, p in enumerate(points):
        axis = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
        side, up = perpendicular(axis)
        rings.append([(p + (side * math.cos(k * math.tau / sides) + up * math.sin(k * math.tau / sides)) * radii[i],
            (side * math.cos(k * math.tau / sides) + up * math.sin(k * math.tau / sides))) for k in range(sides + 1)])
    for i in range(len(points) - 1):
        a = along[0] + (along[1] - along[0]) * i / (len(points) - 1)
        b = along[0] + (along[1] - along[0]) * (i + 1) / (len(points) - 1)
        for k in range(sides):
            ring0, ring1 = rings[i], rings[i + 1]
            corners = [ring0[k][0], ring0[k + 1][0], ring1[k + 1][0], ring1[k][0]]
            normals = [ring0[k][1], ring0[k + 1][1], ring1[k + 1][1], ring1[k][1]]
            uvs = [bark_uv(aspen, a, k / sides), bark_uv(aspen, a, (k + 1) / sides),
                bark_uv(aspen, b, (k + 1) / sides), bark_uv(aspen, b, k / sides)]
            shade = [tone[i]] * 2 + [tone[i + 1]] * 2
            mesh.quad(corners, normals, uvs, shade)


def card(mesh, base, direction, side, length, width, tile, shade_at, bend=0.0, rows=1, flip=False):
    """Foliage card from `base` towards `direction`, `side` across it. `bend` drops the tip by
    that many metres along a curve. `shade_at(point)` gives the corner normal and colour."""
    direction = direction.normalized()
    side = side.normalized()
    pts, uvs = [], []
    for r in range(rows + 1):
        t = r / rows
        centre = base + direction * length * t - Vector((0, 0, bend * t * t))
        for s in (-0.5, 0.5):
            pts.append(centre + side * width * s)
            uvs.append(tile_uv(tile, (0.5 - s) if flip else (0.5 + s), t))
    for r in range(rows):
        quad = [r * 2, r * 2 + 1, r * 2 + 3, r * 2 + 2]
        corners = [pts[i] for i in quad]
        shaded = [shade_at(p) for p in corners]
        mesh.quad(corners, [s[0] for s in shaded], [uvs[i] for i in quad], [s[1] for s in shaded])


def tint(base, k, warm=0.0):
    """Scale a linear colour by `k` and nudge it towards yellow (warm > 0) or blue (warm < 0)."""
    r, g, b = base
    return (min(1.0, r * k * (1 + warm * 0.5)), min(1.0, g * k * (1 + warm * 0.12)), min(1.0, b * k * (1 - warm * 0.6)))


def trunk_path(rng, height, bend, kinks=0):
    """Gently curved stem as a function of height fraction."""
    heading = rng.uniform(0, math.tau)
    sway = Vector((math.cos(heading), math.sin(heading), 0)) * bend * height
    other = Vector((-math.sin(heading), math.cos(heading), 0)) * bend * height * 0.5
    phase = rng.uniform(0, math.tau)
    kink = [(rng.uniform(0.25, 0.75), Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)) * height * 0.025)
        for _ in range(kinks)]

    def at(t):
        p = Vector((0, 0, t * height)) + sway * math.sin(math.pi * t * 0.8) + other * math.sin(math.tau * t + phase) * t
        for where, offset in kink:
            p += offset * min(1.0, max(0.0, (t - where) / 0.12))
        return p
    return at


# Species looks: linear colour multipliers applied over the painted tiles.
SPRUCE_WHITE = srgb_to_linear(hex_rgb("e9f2ec"))
SPRUCE_BLACK = srgb_to_linear(hex_rgb("b7c4bb"))
SPRUCE_BLUE = srgb_to_linear(hex_rgb("d8ecf2"))
FIR_DARK = srgb_to_linear(hex_rgb("c8d8cf"))
FIR_GREEN = srgb_to_linear(hex_rgb("e2eedf"))
PINE_YELLOW = srgb_to_linear(hex_rgb("cddfdc"))
PINE_OLIVE = srgb_to_linear(hex_rgb("bdd0cc"))
ASPEN_FRESH = srgb_to_linear(hex_rgb("ffffff"))
ASPEN_DEEP = srgb_to_linear(hex_rgb("dfe8cf"))
BARK_TONE = srgb_to_linear(hex_rgb("ffffff"))


def conifer(seed, far, height, crown_base, radius, profile, tile, colour, droop, whorl_gap, spray,
        upturn=0.25, lean_bend=0.02, gaps=0.08, club=0.0, dead=0, kinks=0, tufts=False):
    """Spruce, fir or pine. `profile(t)` is the crown radius fraction at crown height t
    (0 at the crown base, 1 at the top). Pines put tufts at the branch ends instead of
    sprays all along them."""
    rng = random.Random(seed)
    mesh = Mesh()
    stem = trunk_path(rng, height, lean_bend, kinks)
    span = height - crown_base

    def envelope(z):
        t = min(1.0, max(0.0, (z - crown_base) / span))
        return max(0.05, radius * profile(t))

    def shade(base_tone):
        def at(p):
            centre = stem(min(1.0, max(0.0, p.z / height)))
            out = Vector((p.x - centre.x, p.y - centre.y, 0.0))
            reach = out.length / envelope(p.z)
            normal = (out.normalized() if out.length > 1e-4 else Vector((0, 0, 0))) + Vector((0, 0, 0.55))
            low = min(1.0, max(0.0, (p.z - crown_base * 0.6) / (span + crown_base * 0.4)))
            k = (0.5 + 0.5 * min(1.0, reach) ** 0.8) * (0.76 + 0.24 * low)
            return normal.normalized(), tuple(c * k for c in base_tone)
        return at

    # Trunk, hidden near the top by the leader.
    rings = 3 if far else 6
    sides = 4 if far else 6
    top = 0.97 if tufts else 0.9
    points = [stem(top * i / rings) for i in range(rings + 1)]
    base_r = height * 0.019
    radii = [base_r * (1.35 if i == 0 else 1.0) * (1.0 - 0.9 * (i / rings)) ** 0.9 + 0.01 for i in range(rings + 1)]
    tones = [tuple(c * (0.55 + 0.45 * i / rings) for c in BARK_TONE) for i in range(rings + 1)]
    limb(mesh, points, radii, sides, False, tones, (0.0, top))

    # Dead stubs on the bare lower trunk.
    for _ in range(0 if far else dead):
        z = rng.uniform(0.25, crown_base * 0.95)
        turn = rng.uniform(0, math.tau)
        root = stem(z / height)
        out = Vector((math.cos(turn), math.sin(turn), rng.uniform(-0.5, 0.1))).normalized()
        length = rng.uniform(0.3, 0.9)
        limb(mesh, [root, root + out * length], [0.03, 0.008], 3, False,
            [tuple(c * 0.5 for c in BARK_TONE)] * 2, (0.2, 0.25))

    gap = whorl_gap * (1.5 if far else 1.0)
    z = crown_base
    whorl = 0
    while z < height - 0.35:
        t = (z - crown_base) / span
        reach_here = envelope(z)
        count = rng.randint(3, 4) if t > 0.6 or tufts else rng.randint(4, 6)
        if far:
            count = max(3, count - 1)
        start = whorl * 2.4 + rng.uniform(0, 1)
        for i in range(count):
            if rng.random() < gaps * (1.6 if t < 0.4 else 1.0):
                continue
            turn = start + i * math.tau / count + rng.uniform(-0.35, 0.35)
            heading = Vector((math.cos(turn), math.sin(turn), 0.0))
            length = reach_here * rng.uniform(0.72, 1.12)
            if rng.random() < 0.1:
                length *= 1.3
            root = stem(z / height)
            rise = upturn * t + rng.uniform(-0.1, 0.1) - (0.05 if not tufts else -0.25)
            fall = droop * length * (1.0 - 0.6 * t)
            tip = root + heading * length + Vector((0, 0, length * math.tan(rise) - fall))
            mid = root + heading * length * 0.5 + Vector((0, 0, length * 0.5 * math.tan(rise) - fall * 0.2))
            branch_tone = tint(colour, rng.uniform(0.86, 1.1), rng.uniform(-0.35, 0.35))
            show_wood = (not far and length > 0.55 and t < 0.75) or (tufts and not far)
            if show_wood:
                limb(mesh, [root, mid, tip] if tufts else [root, mid.lerp(tip, 0.4)],
                    [length * 0.035 + 0.012, length * 0.018 + 0.006, 0.006][:3 if tufts else 2], 3, False,
                    [tuple(c * 0.5 for c in BARK_TONE)] * (3 if tufts else 2), (0.3, 0.5))
            size = spray * (1.0 - 0.45 * t) * ((1.3 if far else 1.12) if not tufts else (1.7 if far else 1.2))
            side = heading.cross(Vector((0, 0, 1)))
            if tufts:
                # Two or three crossed tuft cards at the branch end, pointing on along the limb.
                ends = [(tip, tip - mid)]
                if length > 0.7:
                    ends.append((mid.lerp(tip, 0.4), tip - mid))
                if length > 1.0 and not far:
                    ends.append((mid.lerp(root, 0.2) + Vector((0, 0, 0.1)), mid - root))
                if not far and length > 0.6:
                    # A side shoot forking off near the end of the limb.
                    fork = mid.lerp(tip, 0.3)
                    shoot = Matrix.Rotation(rng.choice((-1, 1)) * rng.uniform(0.5, 0.9), 3, Vector((0, 0, 1))) @ (tip - mid)
                    end = fork + shoot * rng.uniform(0.7, 0.9) + Vector((0, 0, length * 0.12))
                    limb(mesh, [fork, end], [0.018, 0.006], 3, False, [tuple(c * 0.5 for c in BARK_TONE)] * 2, (0.3, 0.4))
                    ends.append((end, end - fork))
                for end, way in ends:
                    ahead = way.normalized() + Vector((0, 0, 0.35))
                    for roll in ((0.0, 1.57) if far else (0.0, 1.05, 2.1)):
                        spin = Matrix.Rotation(roll + rng.uniform(-0.3, 0.3), 3, ahead.normalized())
                        card(mesh, end - ahead.normalized() * size * 0.35, ahead, spin @ side, size * 1.15,
                            size * 1.05, tile, shade(branch_tone), flip=rng.random() < 0.5)
            else:
                along = 0.2 if far else 0.12
                k = max(1, round(length / (size * (0.5 if far else 0.36))))
                size *= 1.3 if far else 1.35
                for j in range(k):
                    s = along + (1.0 - along) * (j / k)
                    p = root.lerp(mid, s * 2) if s < 0.5 else mid.lerp(tip, (s - 0.5) * 2)
                    ahead = (tip - mid) if s >= 0.5 else (mid - root)
                    ahead = ahead.normalized()
                    swing = (1 if j % 2 else -1) * rng.uniform(0.1, 0.6) if j < k - 1 else rng.uniform(-0.15, 0.15)
                    ahead = Matrix.Rotation(swing, 3, Vector((0, 0, 1))) @ ahead
                    across = ahead.cross(Vector((0, 0, 1))).normalized()
                    roll = rng.uniform(-0.55, 0.55) if rng.random() > 0.35 else rng.choice((-1, 1)) * rng.uniform(0.95, 1.4)
                    across = Matrix.Rotation(roll, 3, ahead) @ across
                    piece = size * rng.uniform(0.85, 1.15) * (1.0 if j < k - 1 else 1.1)
                    card(mesh, p - ahead * piece * 0.12, ahead, across, piece, piece * 0.95, tile,
                        shade(tint(branch_tone, rng.uniform(0.92, 1.06))), bend=piece * droop * 0.5,
                        flip=rng.random() < 0.5)
        z += gap * rng.uniform(0.75, 1.3) * (1.0 - 0.3 * t)
        whorl += 1

    # Dark crossed cards through the core so the sky doesn't show through the middle.
    if not tufts:
        step = 1.6 if far else 0.85
        z = crown_base + 0.2
        while z < height - 0.8:
            r = envelope(z) * 0.95
            centre = stem(z / height)
            turn = rng.uniform(0, math.pi)
            for a in ((0.0,) if far else (0.0, math.pi / 2)):
                across = Vector((math.cos(turn + a), math.sin(turn + a), 0))
                core = tint(colour, 0.55)
                card(mesh, centre - Vector((0, 0, step * 0.7)), Vector((0, 0, 1)), across, step * 1.8, r * 1.9,
                    tile, shade(core), flip=rng.random() < 0.5)
            z += step * rng.uniform(0.85, 1.15)

    # Leader: crossed upright sprays at the very top, or a club of short sprays for a black spruce.
    tip_point = stem(1.0)
    leader = (0.75 if far else 0.55) * (1.0 + club) * (0.6 if tufts else 1.0)
    for a in (0.0, math.pi / 2):
        across = Vector((math.cos(a + seed), math.sin(a + seed), 0))
        card(mesh, tip_point - Vector((0, 0, leader * 0.85)), Vector((0, 0, 1)), across, leader,
            leader * (0.5 + club), tile, shade(tint(colour, 1.05, 0.2)))
    return mesh


def aspen(seed, far, height, crown_base, width, colour, lobes, lean_bend=0.03, kinks=1):
    """Aspen: pale trunk that forks into upswept limbs, with leaf cards in uneven lumps."""
    rng = random.Random(seed)
    mesh = Mesh()
    stem = trunk_path(rng, height, lean_bend, kinks)
    rings = 3 if far else 6
    sides = 4 if far else 6
    trunk_top = 0.86
    points = [stem(trunk_top * i / rings) for i in range(rings + 1)]
    base_r = height * 0.016
    radii = [base_r * (1.3 if i == 0 else 1.0) * (1.0 - 0.8 * i / rings) + 0.008 for i in range(rings + 1)]
    tones = [tuple(c * (0.7 + 0.3 * i / rings) for c in BARK_TONE) for i in range(rings + 1)]
    limb(mesh, points, radii, sides, True, tones, (0.0, trunk_top))

    crown_mid = stem(0.5 * (crown_base / height + 1.0))
    half = Vector((width * 0.5, width * 0.5, (height - crown_base) * 0.5))
    # Lumps: a few offset centres inside the crown give an uneven outline.
    lumps = []
    for i in range(lobes):
        turn = rng.uniform(0, math.tau)
        up = rng.uniform(-0.55, 0.75)
        offset = Vector((math.cos(turn) * half.x * 0.55, math.sin(turn) * half.y * 0.55, up * half.z))
        lumps.append((crown_mid + offset, rng.uniform(0.45, 0.68) * width, tint(colour, rng.uniform(0.88, 1.08),
            rng.uniform(-0.2, 0.5))))
    lumps.append((stem(0.97) - Vector((0, 0, 0.25)), width * 0.3, colour))

    def shade(lump_centre, lump_radius, tone):
        def at(p):
            out = p - crown_mid
            out = Vector((out.x / half.x, out.y / half.y, out.z / half.z))
            local = (p - lump_centre) / lump_radius
            normal = (out.normalized() * 0.6 + local * 0.6 + Vector((0, 0, 0.25))).normalized()
            reach = min(1.0, out.length)
            k = (0.5 + 0.5 * reach ** 0.8) * (0.8 + 0.2 * min(1.0, max(0.0, (p.z - crown_base) / (height - crown_base))))
            return normal, tuple(c * k for c in tone)
        return at

    # Limbs from the trunk to each lump, forking once on the way.
    for centre, r, tone in lumps:
        z = rng.uniform(crown_base, min(height * 0.8, centre.z - r * 0.2))
        root = stem(z / height)
        reach = centre + (centre - root).normalized() * r * 0.2
        bow = root.lerp(reach, 0.5) + Vector((0, 0, r * 0.15))
        if not far:
            limb(mesh, [root, bow, reach], [base_r * 0.45, base_r * 0.25, 0.008], 3, True,
                [tuple(c * 0.7 for c in BARK_TONE)] * 3, (0.4, 0.6))
            twig = bow.lerp(reach, 0.5)
            off = twig + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(0.2, 0.8))).normalized() * r * 0.6
            limb(mesh, [twig, off], [0.012, 0.004], 3, True, [tuple(c * 0.8 for c in BARK_TONE)] * 2, (0.6, 0.65))

    for centre, r, tone in lumps:
        count = (12 if far else 34) if r > width * 0.25 else (6 if far else 16)
        size = (1.2 if far else 0.95) * rng.uniform(0.9, 1.1)
        for _ in range(count):
            while True:
                q = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))
                if q.length <= 1.0:
                    break
            q = q.normalized() * (q.length ** 0.5)
            at = centre + Vector((q.x * r, q.y * r, q.z * r * 0.85))
            outward = (at - crown_mid).normalized()
            ahead = (outward * 0.6 + Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 1.0)))).normalized()
            across = ahead.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
            piece = size * rng.uniform(0.8, 1.2)
            card(mesh, at - ahead * piece * 0.5, ahead, across, piece, piece * 0.9, "aspen",
                shade(centre, r, tint(tone, rng.uniform(0.9, 1.08), rng.uniform(-0.15, 0.25))),
                flip=rng.random() < 0.5)
    return mesh


def pine_profile(t):
    # Wide to near the top, then cut off flat.
    return math.sin(math.pi * (0.2 + 0.72 * t)) ** 0.35 * (1.0 - 0.1 * t)


VARIANTS = {
    # White spruce: full, slightly convex cone with drooping sprays.
    "spruce_a": lambda far: conifer(101, far, 8.0, 0.5, 2.05, lambda t: (1.0 - t) ** 0.85, "spruce", SPRUCE_WHITE,
        droop=0.22, whorl_gap=0.42, spray=0.78, gaps=0.08),
    # Black spruce: narrow and scraggly with a denser club near the top and dead stubs below.
    "spruce_b": lambda far: conifer(202, far, 7.4, 1.6, 1.15,
        lambda t: (1.0 - t) ** 0.7 * (0.55 + 0.45 * abs(math.sin(t * 9.0))) + (0.35 if 0.78 < t < 0.9 else 0.0),
        "spruce", SPRUCE_BLACK, droop=0.3, whorl_gap=0.38, spray=0.6, gaps=0.2, club=0.4, dead=7, kinks=1),
    # Engelmann spruce: tall, bluish, uneven whorls with long reaching branches.
    "spruce_c": lambda far: conifer(303, far, 9.0, 0.9, 2.0, lambda t: (1.0 - t) ** 1.05 * (0.85 + 0.3 * math.sin(t * 13.0)),
        "spruce", SPRUCE_BLUE, droop=0.16, whorl_gap=0.5, spray=0.82, gaps=0.14, dead=3),
    # Subalpine fir: narrow spire, dense down to the ground.
    "fir_a": lambda far: conifer(404, far, 8.4, 0.25, 1.35, lambda t: (1.0 - t) ** 1.15, "fir", FIR_DARK,
        droop=0.06, whorl_gap=0.36, spray=0.7, upturn=0.35, gaps=0.05),
    # Balsam fir: broader and softer with a slight lean in the stem.
    "fir_b": lambda far: conifer(505, far, 7.2, 0.6, 1.75, lambda t: (1.0 - t) ** 0.95 * (1.0 - 0.15 * t), "fir",
        FIR_GREEN, droop=0.1, whorl_gap=0.42, spray=0.76, upturn=0.3, gaps=0.1, lean_bend=0.04),
    # Lodgepole pine: tall bare stem and a small, open crown of tufts.
    "pine_a": lambda far: conifer(606, far, 9.6, 4.4, 1.15, pine_profile, "pine", PINE_YELLOW,
        droop=0.05, whorl_gap=0.42, spray=0.62, upturn=0.3, gaps=0.18, dead=14, tufts=True),
    # Jack pine: crooked, with a lower, ragged and wider crown.
    "pine_b": lambda far: conifer(707, far, 7.6, 2.6, 1.85, lambda t: pine_profile(t) * (0.7 + 0.3 * math.sin(t * 7.0 + 1)),
        "pine", PINE_OLIVE, droop=0.08, whorl_gap=0.4, spray=0.6, upturn=0.25, gaps=0.2, dead=10, kinks=2,
        lean_bend=0.05, tufts=True),
    # Mature aspen: tall, crown in the top third.
    "aspen_a": lambda far: aspen(808, far, 9.4, 5.2, 3.2, ASPEN_FRESH, 6),
    # Young aspen: lower, narrower crown that leans to one side.
    "aspen_b": lambda far: aspen(909, far, 7.0, 3.2, 2.5, ASPEN_DEEP, 5, lean_bend=0.07, kinks=2),
}


def material():
    made = bpy.data.materials.new("willow_trees")
    made.use_nodes = True
    tree = made.node_tree
    bsdf = tree.nodes["Principled BSDF"]
    image = tree.nodes.new("ShaderNodeTexImage")
    image.image = bpy.data.images.load(ATLAS)
    tree.links.new(image.outputs["Color"], bsdf.inputs["Base Color"])
    tree.links.new(image.outputs["Alpha"], bsdf.inputs["Alpha"])
    made.blend_method = "CLIP"
    return made


def main():
    build_atlas()
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj)
    shared = material()
    spacing = 0
    for name, make in VARIANTS.items():
        for far in (False, True):
            mesh = make(far)
            label = name + ("_far" if far else "")
            obj = mesh.object(label, shared)
            obj.location = (spacing * 6.0, 12.0 if far else 0.0, 0.0)
            print("%-10s %5d triangles" % (label, mesh.triangles()))
        spacing += 1
    os.makedirs(os.path.dirname(MODEL), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=MODEL, export_format="GLB", export_yup=True, export_apply=False,
        export_texcoords=True, export_normals=True, export_tangents=False, export_vertex_color="ACTIVE",
        export_all_vertex_colors=False, export_materials="EXPORT", export_image_format="NONE",
        export_cameras=False, export_lights=False, use_selection=False)
    print("wrote", MODEL)


main()
