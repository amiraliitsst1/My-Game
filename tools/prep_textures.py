#!/usr/bin/env python3
"""Prepare PBR textures (Poly Haven, CC0) and small FX sprites for LayeKesh.

Usage:  python3 tools/prep_textures.py [download_dir]
The optional download_dir holds the original Poly Haven files downloaded by
tools/fetch_assets.sh. Outputs go to assets/textures and assets/fx.
"""
import os
import sys
import math
import random

from PIL import Image, ImageEnhance, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = sys.argv[1] if len(sys.argv) > 1 else "/tmp/dl"
OUT_TEX = os.path.join(ROOT, "assets", "textures")
OUT_FX = os.path.join(ROOT, "assets", "fx")
os.makedirs(OUT_TEX, exist_ok=True)
os.makedirs(OUT_FX, exist_ok=True)


def process_pbr(prefix, src_prefix, size, grade):
    """Resize to `size` and apply channel grading to diffuse only."""
    diff = Image.open(os.path.join(SRC, f"{src_prefix}_diff_2k.jpg")).convert("RGB")
    diff = diff.resize((size, size), Image.LANCZOS)
    r, g, b = diff.split()
    r = r.point(lambda v: max(0, min(255, int(v * grade[0] + grade[3]))))
    g = g.point(lambda v: max(0, min(255, int(v * grade[1] + grade[4]))))
    b = b.point(lambda v: max(0, min(255, int(v * grade[2] + grade[5]))))
    diff = Image.merge("RGB", (r, g, b))
    diff.save(os.path.join(OUT_TEX, f"{prefix}_diff.jpg"), quality=88, optimize=True)

    for suffix, out in (("nor_gl", "nor"), ("arm", "arm")):
        im = Image.open(os.path.join(SRC, f"{src_prefix}_{suffix}_2k.jpg")).convert("RGB")
        im = im.resize((size, size), Image.LANCZOS)
        im.save(os.path.join(OUT_TEX, f"{prefix}_{out}.jpg"), quality=90, optimize=True)


# Asphalt 06 (Poly Haven, CC0): slightly cool grey road surface.
process_pbr("asphalt", "asphalt_06", 1024, (0.88, 0.92, 0.97, 8, 10, 12))
# Leafy Grass (Poly Haven, CC0): push toward lush roadside green.
process_pbr("grass", "leafy_grass", 1024, (0.74, 1.12, 0.72, -6, 8, 4))


def make_fx_sprites():
    rnd = random.Random(7)

    # Soft round particle (dust).
    n = 64
    dust = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    px = dust.load()
    for y in range(n):
        for x in range(n):
            dx, dy = (x - n / 2 + 0.5) / (n / 2), (y - n / 2 + 0.5) / (n / 2)
            d = math.sqrt(dx * dx + dy * dy)
            a = max(0.0, 1.0 - d) ** 1.8
            grain = 0.82 + 0.18 * rnd.random()
            px[x, y] = (235, 225, 205, int(255 * a * grain))
    dust.save(os.path.join(OUT_FX, "dust.png"))

    # Smoke puff: soft radial gradient with a noisy alpha edge.
    n = 128
    smoke = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    px = smoke.load()
    noise = Image.new("L", (n, n))
    npx = noise.load()
    for y in range(n):
        for x in range(n):
            npx[x, y] = rnd.randint(0, 255)
    noise = noise.filter(ImageFilter.GaussianBlur(5))
    npx = noise.load()
    for y in range(n):
        for x in range(n):
            dx, dy = (x - n / 2 + 0.5) / (n / 2), (y - n / 2 + 0.5) / (n / 2)
            d = math.sqrt(dx * dx + dy * dy)
            a = max(0.0, 1.0 - d) ** 1.4
            a *= 0.55 + 0.45 * (npx[x, y] / 255.0)
            c = int(150 + 70 * (npx[x, y] / 255.0))
            px[x, y] = (c, c, c, int(220 * a))
    smoke.save(os.path.join(OUT_FX, "smoke.png"))

    # Spark: hot streak.
    n = 32
    spark = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    px = spark.load()
    for y in range(n):
        for x in range(n):
            dx, dy = (x - n / 2 + 0.5) / (n / 2), (y - n / 2 + 0.5) / (n / 2)
            d = math.sqrt(dx * dx * 1.0 + dy * dy * 4.0)
            a = max(0.0, 1.0 - d) ** 1.4
            px[x, y] = (255, int(215 + 40 * a), int(120 + 100 * a), int(255 * a))
    spark.save(os.path.join(OUT_FX, "spark.png"))

    # Headlight / light glow.
    n = 64
    glow = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    px = glow.load()
    for y in range(n):
        for x in range(n):
            dx, dy = (x - n / 2 + 0.5) / (n / 2), (y - n / 2 + 0.5) / (n / 2)
            d = math.sqrt(dx * dx + dy * dy)
            a = max(0.0, 1.0 - d) ** 2.2
            px[x, y] = (255, 245, 220, int(255 * a))
    glow.save(os.path.join(OUT_FX, "glow.png"))


def make_leaf_textures():
    """Foliage look-up textures for the procedural trees (used by gen_trees.py)."""
    rnd = random.Random(11)
    n = 512
    # Opaque mottled foliage texture for crown blobs.
    base = Image.new("RGB", (n, n), (38, 66, 30))
    px = base.load()
    for y in range(n):
        for x in range(n):
            v = rnd.randint(-16, 16)
            px[x, y] = (max(0, 44 + v), max(0, 76 + v + rnd.randint(-6, 8)), max(0, 30 + v // 2))
    base = base.filter(ImageFilter.GaussianBlur(0.8))
    leaf_layer = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    ld = leaf_layer.load()
    for _ in range(2600):
        cx, cy = rnd.randint(0, n - 1), rnd.randint(0, n - 1)
        ang = rnd.uniform(0, math.pi * 2)
        length = rnd.uniform(5, 13)
        width = length * rnd.uniform(0.38, 0.6)
        shade = rnd.uniform(0.55, 1.35)
        col = (int(46 * shade + rnd.randint(-6, 8)), int(92 * shade + rnd.randint(-8, 12)), int(34 * shade))
        col = (max(0, min(255, col[0])), max(0, min(255, col[1])), max(0, min(255, col[2])))
        ca, sa = math.cos(ang), math.sin(ang)
        rr = int(max(length, width)) + 1
        for yy in range(-rr, rr + 1):
            for xx in range(-rr, rr + 1):
                u = xx * ca + yy * sa
                v = -xx * sa + yy * ca
                if (u / length) ** 2 + (v / width) ** 2 <= 1.0:
                    X, Y = (cx + xx) % n, (cy + yy) % n
                    ld[X, Y] = (col[0], col[1], col[2], 255)
    base.paste(leaf_layer, (0, 0), leaf_layer)
    base.save(os.path.join(OUT_TEX, "foliage.jpg"), quality=90)

    # Leaf cluster with alpha, for cut-out cards around the crown.
    card = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    cd = card.load()
    for _ in range(900):
        ang = rnd.uniform(0, math.pi * 2)
        rad = abs(rnd.gauss(0, 0.27)) * n
        if rad > n * 0.46:
            continue
        cx = int(n / 2 + math.cos(ang) * rad)
        cy = int(n / 2 + math.sin(ang) * rad * 0.9)
        ang2 = rnd.uniform(0, math.pi * 2)
        length = rnd.uniform(8, 19) * (1.0 - 0.45 * rad / (n * 0.46))
        width = length * rnd.uniform(0.40, 0.62)
        shade = rnd.uniform(0.6, 1.4)
        col = (max(0, min(255, int(48 * shade))), max(0, min(255, int(100 * shade + rnd.randint(-8, 10)))), max(0, min(255, int(34 * shade))))
        ca, sa = math.cos(ang2), math.sin(ang2)
        rr = int(length) + 1
        for yy in range(-rr, rr + 1):
            for xx in range(-rr, rr + 1):
                u = xx * ca + yy * sa
                v = -xx * sa + yy * ca
                if (u / length) ** 2 + (v / width) ** 2 <= 1.0:
                    X, Y = cx + xx, cy + yy
                    if 0 <= X < n and 0 <= Y < n:
                        cd[X, Y] = (col[0], col[1], col[2], 255)
    card.save(os.path.join(OUT_TEX, "foliage_card.png"))
    # A small leaf-only alpha texture for shrubs.
    card.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT_TEX, "foliage_card_small.png"))


if __name__ == "__main__":
    make_fx_sprites()
    make_leaf_textures()
    print("textures ready")
