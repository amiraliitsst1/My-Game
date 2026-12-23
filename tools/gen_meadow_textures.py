#!/usr/bin/env python3
"""Generate the procedural roadside plant cards used by the endless highway.

Outputs (RGBA PNG with alpha, drawn at 2x and downsampled):
  assets/textures/grass_tuft.png  - a clump of grass blades
  assets/textures/weed_tuft.png   - broad-leaf weeds with small wild flowers

Usage:  python3 tools/gen_meadow_textures.py
"""
import math
import os
import random

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures")
os.makedirs(OUT, exist_ok=True)


def lerp_col(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def draw_grass(path, seed=17, size=256, blades=40):
    rnd = random.Random(seed)
    S = size * 2
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    base_col = (26, 56, 22)
    tip_col = (104, 146, 54)
    for i in range(blades):
        bx = S * 0.5 + rnd.gauss(0, S * 0.085)
        bx = max(S * 0.18, min(S * 0.82, bx))
        h = S * rnd.uniform(0.34, 0.95)
        lean = rnd.uniform(-0.55, 0.55)
        curve = rnd.uniform(-0.35, 0.35)
        shade = rnd.uniform(0.72, 1.12)
        w0 = max(1, int(S * rnd.uniform(0.018, 0.034)))
        w1 = max(1, int(w0 * 0.22))
        col0 = tuple(min(255, int(c * shade)) for c in base_col)
        col1 = tuple(min(255, int(c * shade)) for c in tip_col)
        steps = 22
        prev = (bx, S - 1)
        for k in range(1, steps + 1):
            t = k / steps
            ang = lean + curve * t
            x = bx + math.sin(ang) * h * t + curve * h * 0.20 * t * t
            y = S - 1 - math.cos(ang) * h * t
            w = max(1, int(round(w0 + (w1 - w0) * t)))
            col = lerp_col(col0, col1, t ** 0.8)
            d.line([prev, (x, y)], fill=col + (255,), width=w)
            prev = (x, y)
    img = img.resize((size, size), Image.LANCZOS)
    img.save(path)
    print("wrote", path)


def draw_leaf(d, cx, cy, length, width, angle, col):
    ca, sa = math.cos(angle), math.sin(angle)
    pts = []
    for k in range(18):
        t = 2 * math.pi * k / 18
        lx = math.cos(t) * length * 0.5
        ly = math.sin(t) * width * 0.5 * (1.0 - 0.35 * abs(math.cos(t)))
        pts.append((cx + lx * ca - ly * sa, cy + lx * sa + ly * ca))
    d.polygon(pts, fill=col + (255,))
    # mid vein
    vein = tuple(max(0, c - 22) for c in col)
    d.line([(cx - length * 0.42 * ca, cy - length * 0.42 * sa),
            (cx + length * 0.42 * ca, cy + length * 0.42 * sa)], fill=vein + (255,), width=max(2, int(length * 0.05)))


def draw_flower(d, cx, cy, r, petal_col, centre_col):
    for k in range(6):
        a = 2 * math.pi * k / 6
        px = cx + math.cos(a) * r * 0.72
        py = cy + math.sin(a) * r * 0.72
        d.ellipse([px - r * 0.55, py - r * 0.55, px + r * 0.55, py + r * 0.55], fill=petal_col + (255,))
    d.ellipse([cx - r * 0.42, cy - r * 0.42, cx + r * 0.42, cy + r * 0.42], fill=centre_col + (255,))


def draw_weed(path, seed=31, size=256, stems=7):
    rnd = random.Random(seed)
    S = size * 2
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    for i in range(stems):
        bx = S * 0.5 + rnd.uniform(-S * 0.24, S * 0.24)
        h = S * rnd.uniform(0.42, 0.92)
        lean = rnd.uniform(-0.42, 0.42)
        shade = rnd.uniform(0.75, 1.1)
        stem_col = (min(255, int(58 * shade)), min(255, int(98 * shade)), min(255, int(40 * shade)))
        steps = 14
        pts = []
        for k in range(steps + 1):
            t = k / steps
            x = bx + math.sin(lean) * h * t + lean * 0.12 * h * t * t
            y = S - 1 - math.cos(lean) * h * t
            pts.append((x, y))
        d.line(pts, fill=stem_col + (255,), width=max(2, int(S * 0.012)))
        # leaves along the stem
        n_leaves = rnd.randint(4, 6)
        for k in range(n_leaves):
            t = 0.16 + 0.72 * k / max(1, n_leaves - 1)
            p = pts[int(t * steps)]
            side = -1 if k % 2 == 0 else 1
            ang = side * rnd.uniform(0.55, 1.05) - math.pi * 0.5 * side
            lw = rnd.uniform(0.10, 0.18) * S
            lh = lw * rnd.uniform(0.42, 0.6)
            lcol = (min(255, int(rnd.uniform(44, 72) * shade)),
                    min(255, int(rnd.uniform(92, 128) * shade)),
                    min(255, int(rnd.uniform(38, 58) * shade)))
            draw_leaf(d, p[0] + side * lw * 0.42, p[1] + lw * 0.1, lw, lh, ang + rnd.uniform(-0.2, 0.2), lcol)
        # flower on some stems
        if rnd.random() < 0.55:
            tip = pts[-1]
            r = S * rnd.uniform(0.035, 0.055)
            if rnd.random() < 0.5:
                draw_flower(d, tip[0], tip[1], r, (240, 236, 214), (236, 198, 70))
            else:
                draw_flower(d, tip[0], tip[1], r, (244, 206, 78), (176, 112, 34))
    img = img.resize((size, size), Image.LANCZOS)
    img.save(path)
    print("wrote", path)


if __name__ == "__main__":
    draw_grass(os.path.join(OUT, "grass_tuft.png"), 17)
    draw_weed(os.path.join(OUT, "weed_tuft.png"), 31)
