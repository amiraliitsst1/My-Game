#!/usr/bin/env python3
"""Generate original, license-free 3D car models for LayeKesh as glTF 2.0 files.

Models produced (metres, +Y up, front of the car at -Z):
  peugeot405.gltf  - hero car with interior, glass, lights, trim and separate wheel nodes
  pride.gltf, pars.gltf, samand.gltf, p206.gltf, suv.gltf, sedan.gltf - traffic cars

Everything is built parametrically from lofted body sections.  The generator
needs only the Python standard library.
"""
import json
import math
import os
import struct

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT, exist_ok=True)


# --------------------------------------------------------------------------- #
#  Small vector helpers
# --------------------------------------------------------------------------- #
def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def mul(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def length(a):
    return math.sqrt(dot(a, a))


def norm(a):
    l = length(a)
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-12 else (0.0, 1.0, 0.0)


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0))) if e1 != e0 else 0.0
    return t * t * (3 - 2 * t)


# --------------------------------------------------------------------------- #
#  Mesh builder with material buckets
# --------------------------------------------------------------------------- #
class Prim:
    def __init__(self):
        self.pos = []
        self.uv = []
        self.nor = []
        self.idx = []


class MeshBuilder:
    def __init__(self):
        self.prims = {}
        self.offset = (0.0, 0.0, 0.0)

    def prim(self, mat):
        if mat not in self.prims:
            self.prims[mat] = Prim()
        return self.prims[mat]

    def vert(self, prim, p, uv=(0.0, 0.0)):
        o = self.offset
        prim.pos.append((p[0] + o[0], p[1] + o[1], p[2] + o[2]))
        prim.uv.append(uv)
        return len(prim.pos) - 1

    def oriented_tri(self, prim, i0, i1, i2, outward_hint):
        p0, p1, p2 = prim.pos[i0], prim.pos[i1], prim.pos[i2]
        n = cross(sub(p1, p0), sub(p2, p0))
        if dot(n, outward_hint) < 0:
            prim.idx.extend((i0, i2, i1))
        else:
            prim.idx.extend((i0, i1, i2))

    def quad(self, mat, a, b, c, d, outward_hint, uvs=None):
        """Flat quad with its own vertices (a,b,c,d)."""
        prim = self.prim(mat)
        uvs = uvs or [(0, 0), (1, 0), (1, 1), (0, 1)]
        ia = self.vert(prim, a, uvs[0])
        ib = self.vert(prim, b, uvs[1])
        ic = self.vert(prim, c, uvs[2])
        id_ = self.vert(prim, d, uvs[3])
        self.oriented_tri(prim, ia, ib, ic, outward_hint)
        self.oriented_tri(prim, ia, ic, id_, outward_hint)

    def finalize(self):
        for prim in self.prims.values():
            prim.nor = [(0.0, 0.0, 0.0)] * len(prim.pos)
            acc = [[0.0, 0.0, 0.0] for _ in prim.pos]
            for i in range(0, len(prim.idx), 3):
                a, b, c = prim.idx[i], prim.idx[i + 1], prim.idx[i + 2]
                n = cross(sub(prim.pos[b], prim.pos[a]), sub(prim.pos[c], prim.pos[a]))
                for k in (a, b, c):
                    acc[k][0] += n[0]
                    acc[k][1] += n[1]
                    acc[k][2] += n[2]
            prim.nor = [norm(tuple(v)) for v in acc]


def add_box(mb, mat, center, size):
    cx, cy, cz = center
    hx, hy, hz = size[0] / 2, size[1] / 2, size[2] / 2
    p = [(cx + sx * hx, cy + sy * hy, cz + sz * hz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    # indices: x*4 + y*2 + z
    def P(sx, sy, sz):
        return p[(1 if sx > 0 else 0) * 4 + (1 if sy > 0 else 0) * 2 + (1 if sz > 0 else 0)]
    faces = [
        ((1, 0, 0), [P(1, -1, -1), P(1, 1, -1), P(1, 1, 1), P(1, -1, 1)]),
        ((-1, 0, 0), [P(-1, -1, -1), P(-1, 1, -1), P(-1, 1, 1), P(-1, -1, 1)]),
        ((0, 1, 0), [P(-1, 1, -1), P(1, 1, -1), P(1, 1, 1), P(-1, 1, 1)]),
        ((0, -1, 0), [P(-1, -1, -1), P(1, -1, -1), P(1, -1, 1), P(-1, -1, 1)]),
        ((0, 0, 1), [P(-1, -1, 1), P(1, -1, 1), P(1, 1, 1), P(-1, 1, 1)]),
        ((0, 0, -1), [P(-1, -1, -1), P(1, -1, -1), P(1, 1, -1), P(-1, 1, -1)]),
    ]
    for n, pts in faces:
        mb.quad(mat, pts[0], pts[1], pts[2], pts[3], n)


def add_hexa(mb, mat, pts):
    """Flat-shaded hexahedron from 8 corner points (bottom 0-3, top 4-7)."""
    c = (0.0, 0.0, 0.0)
    for p in pts:
        c = add(c, p)
    c = mul(c, 1.0 / 8.0)
    faces = [(0, 1, 2, 3), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    for f in faces:
        a, b, d, e = (pts[i] for i in f)
        mid = mul(add(add(a, b), add(d, e)), 0.25)
        mb.quad(mat, a, b, d, e, sub(mid, c))


def add_beam(mb, mat, p0, p1, width, depth, lateral_hint=(1.0, 0.0, 0.0)):
    axis = norm(sub(p1, p0))
    lh = norm(lateral_hint)
    other = norm(cross(axis, lh))
    lat = norm(cross(other, axis))
    pts = []
    for base in (p0, p1):
        for sl, so in ((-1, -1), (-1, 1), (1, 1), (1, -1)):
            pts.append(add(add(base, mul(lat, sl * width / 2)), mul(other, so * depth / 2)))
    add_hexa(mb, mat, pts)


def add_tube(mb, mat, p0, p1, r0, r1, sides=8, smooth=True):
    axis = norm(sub(p1, p0))
    ref = (0.0, 1.0, 0.0) if abs(axis[1]) < 0.9 else (1.0, 0.0, 0.0)
    u = norm(cross(axis, ref))
    v = norm(cross(axis, u))
    prim = mb.prim(mat)
    ring0, ring1 = [], []
    for k in range(sides):
        a = 2 * math.pi * k / sides
        d = add(mul(u, math.cos(a)), mul(v, math.sin(a)))
        ring0.append(mb.vert(prim, add(p0, mul(d, r0))))
        ring1.append(mb.vert(prim, add(p1, mul(d, r1))))
    mid = mul(add(p0, p1), 0.5)
    for k in range(sides):
        k2 = (k + 1) % sides
        pts = [prim.pos[ring0[k]], prim.pos[ring0[k2]], prim.pos[ring1[k2]], prim.pos[ring1[k]]]
        qc = mul(add(add(pts[0], pts[1]), add(pts[2], pts[3])), 0.25)
        out = sub(qc, mid)
        mb.oriented_tri(prim, ring0[k], ring0[k2], ring1[k2], out)
        mb.oriented_tri(prim, ring0[k], ring1[k2], ring1[k], out)
    # end caps (flat) - reuse the ring vertices (they already include the offset)
    for ring, base, dirn in ((ring0, p0, mul(axis, -1)), (ring1, p1, axis)):
        ci = mb.vert(prim, base)
        for k in range(sides):
            mb.oriented_tri(prim, ci, ring[k], ring[(k + 1) % sides], dirn)


def add_disc(mb, mat, center, normal, radius, segs=20, thick=0.0):
    prim = mb.prim(mat)
    n = norm(normal)
    ref = (0.0, 1.0, 0.0) if abs(n[1]) < 0.9 else (1.0, 0.0, 0.0)
    u = norm(cross(n, ref))
    v = norm(cross(n, u))
    ci = mb.vert(prim, center)
    rim = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        d = add(mul(u, math.cos(a)), mul(v, math.sin(a)))
        rim.append(mb.vert(prim, add(center, mul(d, radius))))
    for k in range(segs):
        mb.oriented_tri(prim, ci, rim[k], rim[(k + 1) % segs], n)


def add_loft(mb, mat, rings, cap_start=True, cap_end=True, smooth=True, unshared_caps=False):
    """Loft through rings (list of list of points, same count). Closed rings."""
    prim = mb.prim(mat)
    n = len(rings[0])
    m = len(rings)
    grid = []
    centers = []
    for ring_i, ring in enumerate(rings):
        c = (0.0, 0.0, 0.0)
        for p in ring:
            c = add(c, p)
        centers.append(mul(c, 1.0 / n))
        grid.append([mb.vert(prim, p, (k / n, ring_i / max(1, m - 1))) for k, p in enumerate(ring)])
    for i in range(m - 1):
        for k in range(n):
            k2 = (k + 1) % n
            a, b, c, d = grid[i][k], grid[i][k2], grid[i + 1][k2], grid[i + 1][k]
            pts = [prim.pos[x] for x in (a, b, c, d)]
            qc = mul(add(add(pts[0], pts[1]), add(pts[2], pts[3])), 0.25)
            cc = mul(add(centers[i], centers[i + 1]), 0.5)
            out = sub(qc, cc)
            mb.oriented_tri(prim, a, b, c, out)
            mb.oriented_tri(prim, a, c, d, out)
    if cap_start:
        _cap(prim, rings[0], centers[0], sub(centers[0], centers[1]), mb)
    if cap_end:
        _cap(prim, rings[-1], centers[-1], sub(centers[-1], centers[-2]), mb)


def _cap(prim, ring, center, outward, mb):
    ci = mb.vert(prim, center)
    rim = [mb.vert(prim, p) for p in ring]
    n = len(ring)
    for k in range(n):
        mb.oriented_tri(prim, ci, rim[k], rim[(k + 1) % n], outward)


# --------------------------------------------------------------------------- #
#  Ring generators
# --------------------------------------------------------------------------- #
def ring_super(z, yb, yt, w, taper=0.92, n=4.2, segs=28, bottom_taper=0.90):
    """Superellipse car body section. Returns points (x, y, z)."""
    yc = (yb + yt) / 2
    hh = (yt - yb) / 2
    pts = []
    for k in range(segs):
        th = 2 * math.pi * k / segs
        c, s = math.cos(th), math.sin(th)
        x = w * (abs(c) ** (2.0 / n)) * (1 if c >= 0 else -1)
        yy = hh * (abs(s) ** (2.0 / n)) * (1 if s >= 0 else -1)
        yn = max(0.0, min(1.0, (yy / hh + 1) / 2))
        fac = lerp(bottom_taper, 1.0, smoothstep(0.0, 0.32, yn)) * lerp(1.0, taper, smoothstep(0.48, 1.0, yn))
        pts.append((x * fac, yc + yy, z))
    return pts


def ring_cabin(z, belt_y, y_top, w_belt, w_top, n=3.1, segs=24):
    """Rounded trapezoid section for the greenhouse (glass body)."""
    yb = belt_y - 0.04
    yc = (yb + y_top) / 2
    hh = (y_top - yb) / 2
    pts = []
    for k in range(segs):
        th = 2 * math.pi * k / segs
        c, s = math.cos(th), math.sin(th)
        yy = hh * (abs(s) ** (2.0 / n)) * (1 if s >= 0 else -1)
        yn = max(0.0, min(1.0, (yy / hh + 1) / 2))
        wloc = lerp(w_belt, w_top, smoothstep(0.25, 0.95, yn))
        x = wloc * (abs(c) ** (2.0 / n)) * (1 if c >= 0 else -1)
        pts.append((x, yc + yy, z))
    return pts


# --------------------------------------------------------------------------- #
#  Wheels
# --------------------------------------------------------------------------- #
def add_wheel(mb, R, half_w, rim_ratio=0.62, spokes=8, rim_mat="rim"):
    """Tyre + alloy-style rim built around the local origin, axle along X.
    The rim face sits flush with the tyre sidewall so body arch discs placed a
    few millimetres inside the tyre face never hide it."""
    rim_r = R * rim_ratio
    hw = half_w
    # Tyre profile (x offset from centre, radius)
    profile = [
        (-hw * 0.82, rim_r),
        (-hw * 0.97, rim_r + 0.03 * R),
        (-hw, R * 0.80),
        (-hw, R - 0.045 * R),
        (-hw * 0.82, R - 0.006),
        (-hw * 0.50, R),
        (hw * 0.50, R),
        (hw * 0.82, R - 0.006),
        (hw, R - 0.045 * R),
        (hw, R * 0.80),
        (hw * 0.97, rim_r + 0.03 * R),
        (hw * 0.82, rim_r),
    ]
    segs = 24
    prim = mb.prim("rubber")
    grid = []
    for (x, r) in profile:
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            p = (x, r * math.cos(a), r * math.sin(a))
            row.append(mb.vert(prim, p, (k / segs * 3.0, 0.0)))
        grid.append(row)
    for i in range(len(profile) - 1):
        for k in range(segs):
            k2 = (k + 1) % segs
            a, b, c, d = grid[i][k], grid[i][k2], grid[i + 1][k2], grid[i + 1][k]
            pa, pb, pc, pd = (prim.pos[x] for x in (a, b, c, d))
            # outward: roughly along the profile normal, away from the tyre core
            pm = prim.pos[grid[i][k]]
            pn = prim.pos[grid[i + 1][k]]
            qc2 = mul(add(pm, pn), 0.5)
            out = (qc2[0] * 0.7, qc2[1], qc2[2])
            mb.oriented_tri(prim, a, b, c, out)
            mb.oriented_tri(prim, a, c, d, out)

    # Rim faces on both sides: silver dish, dark recess, raised spokes, hub cap.
    for side in (-1, 1):
        add_disc(mb, rim_mat, (side * hw * 1.002, 0, 0), (side, 0, 0), rim_r, segs=20)
        add_disc(mb, "rim_dark", (side * hw * 1.012, 0, 0), (side, 0, 0), rim_r * 0.86, segs=20)
        for s in range(spokes):
            a = 2 * math.pi * s / spokes
            ca, sa = math.cos(a), math.sin(a)
            r_a, r_b = rim_r * 0.20, rim_r * 0.95
            width = 0.058 * (R / 0.30)
            pts = []
            for x in (side * hw * 1.000, side * hw * 1.028):
                for rr, off in ((r_a, -width / 2), (r_a, width / 2), (r_b, width * 0.42), (r_b, -width * 0.42)):
                    pts.append((x, rr * ca - off * sa, rr * sa + off * ca))
            add_hexa(mb, rim_mat, pts)
        add_disc(mb, rim_mat, (side * hw * 1.036, 0, 0), (side, 0, 0), rim_r * 0.32, segs=12)
        add_disc(mb, "chrome", (side * hw * 1.044, 0, 0), (side, 0, 0), rim_r * 0.16, segs=10)
    # Solid hub barrel in the middle of the wheel.
    add_disc(mb, "rim_dark", (hw * 0.80, 0, 0), (1, 0, 0), rim_r * 0.80, segs=16)
    add_disc(mb, "rim_dark", (-hw * 0.80, 0, 0), (-1, 0, 0), rim_r * 0.80, segs=16)


# --------------------------------------------------------------------------- #
#  Peugeot 405 (hero car)
# --------------------------------------------------------------------------- #
BODY_405 = [
    (2.205, 0.43, 0.900, 0.758, 0.94),
    (2.160, 0.35, 0.945, 0.827, 0.92),
    (2.020, 0.30, 0.975, 0.855, 0.91),
    (1.700, 0.28, 0.990, 0.861, 0.91),
    (1.450, 0.27, 0.995, 0.862, 0.91),
    (0.900, 0.26, 1.000, 0.862, 0.92),
    (0.100, 0.26, 0.995, 0.862, 0.92),
    (-0.700, 0.27, 0.972, 0.862, 0.92),
    (-1.150, 0.28, 0.955, 0.859, 0.91),
    (-1.550, 0.30, 0.925, 0.850, 0.90),
    (-1.950, 0.33, 0.895, 0.833, 0.91),
    (-2.160, 0.39, 0.845, 0.793, 0.93),
    (-2.205, 0.43, 0.790, 0.740, 0.95),
]
CABIN_405 = [
    (1.500, 0.995, 0.770),
    (1.400, 1.085, 0.770),
    (1.240, 1.205, 0.745),
    (1.050, 1.310, 0.715),
    (0.900, 1.378, 0.685),
    (0.700, 1.402, 0.668),
    (0.300, 1.410, 0.655),
    (-0.150, 1.408, 0.653),
    (-0.380, 1.392, 0.660),
    (-0.580, 1.345, 0.676),
    (-0.800, 1.245, 0.705),
    (-1.000, 1.125, 0.740),
    (-1.130, 1.035, 0.765),
    (-1.180, 0.985, 0.775),
]
BELT_405 = 0.985
BELT_W_405 = 0.790


def cabin_interp(stations, z):
    """stations: [(z, y_top, w_top)] sorted descending z. Linear interp."""
    if z >= stations[0][0]:
        return stations[0][1], stations[0][2]
    if z <= stations[-1][0]:
        return stations[-1][1], stations[-1][2]
    for i in range(len(stations) - 1):
        z0, y0, w0 = stations[i]
        z1, y1, w1 = stations[i + 1]
        if z1 <= z <= z0:
            t = (z - z0) / (z1 - z0)
            return lerp(y0, y1, t), lerp(w0, w1, t)
    return stations[-1][1], stations[-1][2]


def add_roof_patch(mb, mat, stations, belt_y, belt_w, z_from, z_to, rows=9, lift=0.020):
    """Roof skin covering only the top of the greenhouse (rounded edges)."""
    cols = 10
    prim = mb.prim(mat)
    grid = []
    for r in range(rows):
        z = lerp(z_from, z_to, r / (rows - 1))
        y_top, w_top = cabin_interp(stations, z)
        w_edge = w_top + 0.026
        row = []
        for c in range(cols + 1):
            phi = math.pi * c / cols
            s = math.sin(phi)
            x = w_edge * math.cos(phi)
            y = y_top + lift - 0.075 * (1.0 - s ** 0.75)
            row.append(mb.vert(prim, (x, y, z), (c / cols, r / (rows - 1))))
        grid.append(row)
    for r in range(rows - 1):
        for c in range(cols):
            a, b, cc, d = grid[r][c], grid[r][c + 1], grid[r + 1][c + 1], grid[r + 1][c]
            pts = [prim.pos[k] for k in (a, b, cc, d)]
            qc = mul(add(add(pts[0], pts[1]), add(pts[2], pts[3])), 0.25)
            out = (qc[0] * 0.3, 1.0, 0.0)
            mb.oriented_tri(prim, a, b, cc, out)
            mb.oriented_tri(prim, a, cc, d, out)


def build_peugeot405():
    L, W = 4.41, 1.75
    R, HW, TRACK = 0.305, 0.0975, 0.7805
    AXLE_F, AXLE_R = -1.33, 1.34

    body = MeshBuilder()
    # --- lower body shell ---
    rings = [ring_super(z, yb, yt, w, taper, n=4.2, segs=28, bottom_taper=0.90) for (z, yb, yt, w, taper) in BODY_405]
    add_loft(body, "paint", rings, cap_start=True, cap_end=True)

    # --- greenhouse (glass) ---
    c_rings = [ring_cabin(z, BELT_405, yt, BELT_W_405, wt, n=3.1, segs=24) for (z, yt, wt) in CABIN_405]
    add_loft(body, "glass", c_rings, cap_start=True, cap_end=True)

    # --- roof skin, pillars and window trim ---
    add_roof_patch(body, "paint", CABIN_405, BELT_405, BELT_W_405, 0.96, -0.42, rows=10, lift=0.022)
    for side in (-1, 1):
        sx = lambda x: x * side
        # A, B, C pillars connect the beltline to the roof edge
        add_beam(body, "paint", (sx(0.770), 1.000, -1.135), (sx(0.664), 1.262, -0.420), 0.060, 0.062)
        add_beam(body, "paint", (sx(0.774), 1.000, 1.460), (sx(0.690), 1.235, 0.965), 0.092, 0.062)
        add_beam(body, "plastic_dark", (sx(0.786), 0.985, 0.300), (sx(0.664), 1.318, 0.300), 0.070, 0.050)
        # beltline trim + roof drip rail
        add_beam(body, "plastic_dark", (sx(0.794), 1.000, 1.47), (sx(0.794), 1.000, -1.14), 0.036, 0.038, lateral_hint=(0.0, 1.0, 0.0))
        add_beam(body, "paint", (sx(0.710), 1.295, 0.96), (sx(0.676), 1.330, -0.42), 0.035, 0.050, lateral_hint=(0.0, 1.0, 0.0))
        # side rub strips
        add_beam(body, "plastic_dark", (sx(0.863), 0.600, -1.00), (sx(0.863), 0.600, 1.10), 0.026, 0.055, lateral_hint=(0.0, 1.0, 0.0))
        # door handles
        add_box(body, "plastic_dark", (sx(0.849), 0.900, -0.060), (0.030, 0.036, 0.130))
        add_box(body, "plastic_dark", (sx(0.849), 0.900, 0.690), (0.030, 0.036, 0.130))
        # mirrors
        add_beam(body, "paint", (sx(0.818), 0.998, -0.930), (sx(0.945), 1.030, -0.945), 0.060, 0.050)
        add_box(body, "paint", (sx(0.978), 1.045, -0.955), (0.112, 0.082, 0.075))
        add_box(body, "chrome", (sx(0.978), 1.045, -0.914), (0.086, 0.058, 0.010))
        # wheel arch shadows (just outside the body skin, inside the tyre face)
        add_disc(body, "plastic_dark", (sx(0.868), R, AXLE_F), (side, 0, 0), R + 0.075, segs=22)
        add_disc(body, "plastic_dark", (sx(0.868), R, AXLE_R), (side, 0, 0), R + 0.075, segs=22)

    # --- underbody + interior ---
    add_box(body, "underbody", (0, 0.235, 0.0), (1.42, 0.07, 3.90))
    add_box(body, "interior", (0, 0.985, 1.225), (1.46, 0.040, 0.38))          # parcel shelf
    add_box(body, "interior", (0, 1.010, 0.880), (1.32, 0.24, 0.16))            # rear seat back
    for sx_ in (-0.40, 0.40):
        add_box(body, "interior", (sx_, 1.185, 0.880), (0.26, 0.12, 0.10))      # rear headrests
        add_box(body, "interior", (sx_, 1.090, 0.110), (0.50, 0.42, 0.13))      # front seat backs
        add_box(body, "interior", (sx_, 1.300, 0.110), (0.26, 0.12, 0.09))      # front headrests
    add_box(body, "interior", (0, 1.000, -0.870), (1.44, 0.15, 0.36))          # dashboard
    add_box(body, "interior", (0.0, 0.955, 0.450), (1.36, 0.10, 1.10))         # cabin floor
    # steering wheel (left-hand drive)
    add_beam(body, "interior", (-0.36, 0.98, -0.64), (-0.36, 1.02, -0.72), 0.03, 0.03)
    for i in range(20):
        a0, a1 = 2 * math.pi * i / 20, 2 * math.pi * (i + 1) / 20
        rr = 0.165
        p0 = (-0.36 + rr * math.cos(a0), 1.105 + rr * 0.62 * math.sin(a0), -0.66 - rr * 0.35 * math.sin(a0) + 0.0)
        p1 = (-0.36 + rr * math.cos(a1), 1.105 + rr * 0.62 * math.sin(a1), -0.66 - rr * 0.35 * math.sin(a1))
        add_tube(body, "interior", p0, p1, 0.016, 0.016, sides=6)
    add_box(body, "plastic_dark", (0.0, 1.305, -0.575), (0.23, 0.058, 0.025))  # interior mirror

    # --- bumpers ---
    for zsign in (1, -1):
        zc = zsign * (L / 2 + 0.030)
        bar_rings = []
        # rounded bar lofted along X
        for k in range(17):
            x = lerp(-0.885, 0.885, k / 16)
            # taper the bar ends
            e = abs(x) / 0.885
            shrink = 1.0 - 0.18 * (e ** 4)
            ring = []
            cy, cz = 0.455, zc
            hy, hz = 0.095 * shrink, 0.086 * shrink
            for j in range(14):
                th = 2 * math.pi * j / 14
                c, s = math.cos(th), math.sin(th)
                yy = hy * (abs(c) ** (2 / 3.2)) * (1 if c >= 0 else -1)
                zz = hz * (abs(s) ** (2 / 3.6)) * (1 if s >= 0 else -1)
                ring.append((x, cy + yy, cz + zz))
            bar_rings.append(ring)
        add_loft(body, "bumper", bar_rings, cap_start=True, cap_end=True)
    # lower lip spoilers under bumpers
    add_box(body, "plastic_dark", (0, 0.335, L / 2 + 0.045), (1.50, 0.055, 0.13))
    add_box(body, "plastic_dark", (0, 0.335, -L / 2 - 0.045), (1.50, 0.055, 0.13))

    # --- rear details ---
    add_box(body, "plastic_dark", (0, 0.840, 2.196), (0.80, 0.165, 0.030))     # garnish panel
    add_box(body, "plastic_dark", (0, 0.650, 2.202), (0.60, 0.165, 0.030))     # plate recess
    add_box(body, "plate", (0, 0.650, 2.222), (0.50, 0.110, 0.014))            # licence plate
    for side in (-1, 1):
        sx = lambda x: x * side
        add_box(body, "light_red", (sx(0.610), 0.845, 2.206), (0.420, 0.140, 0.040))
        add_box(body, "light_amber", (sx(0.395), 0.845, 2.212), (0.075, 0.140, 0.040))
        add_box(body, "light_white", (sx(0.600), 0.762, 2.208), (0.230, 0.032, 0.036))
        # wrap-around corner segment
        add_box(body, "light_red", (sx(0.818), 0.845, 2.160), (0.058, 0.140, 0.090))
        add_box(body, "chrome", (sx(0.610), 0.922, 2.190), (0.430, 0.014, 0.030))
    add_box(body, "chrome", (0, 0.920, 2.188), (0.040, 0.018, 0.028))          # trunk key hole / badge
    add_tube(body, "rim_dark", (0.47, 0.285, 2.10), (0.47, 0.285, 2.29), 0.030, 0.030, sides=10)
    # tail lamp inner separators
    for side in (-1, 1):
        for zz in (2.228,):
            add_box(body, "plastic_dark", (side * 0.70, 0.845, zz), (0.012, 0.142, 0.012))
            add_box(body, "plastic_dark", (side * 0.52, 0.845, zz), (0.012, 0.142, 0.012))

    # --- front details ---
    add_box(body, "plastic_dark", (0, 0.710, -2.196), (0.80, 0.130, 0.034))    # grille
    for yy in (0.675, 0.710, 0.745):
        add_box(body, "chrome", (0, yy, -2.216), (0.74, 0.012, 0.016))
    add_box(body, "chrome", (0, 0.710, -2.228), (0.075, 0.055, 0.022))          # lion badge
    for side in (-1, 1):
        sx = lambda x: x * side
        add_box(body, "plastic_dark", (sx(0.545), 0.710, -2.190), (0.370, 0.160, 0.030))
        add_box(body, "light_white", (sx(0.545), 0.710, -2.206), (0.325, 0.125, 0.040))
        add_box(body, "light_amber", (sx(0.785), 0.715, -2.155), (0.080, 0.115, 0.070))
        add_box(body, "chrome", (sx(0.292), 0.710, -2.214), (0.090, 0.115, 0.012))
    add_box(body, "plate", (0, 0.505, -2.335), (0.46, 0.105, 0.014))

    body.finalize()

    # --- wheels as separate nodes ---
    wheel_nodes = []
    placements = [
        ("Wheel_FL", -TRACK, R, AXLE_F, True),
        ("Wheel_FR", TRACK, R, AXLE_F, True),
        ("Wheel_RL", -TRACK, R, AXLE_R, False),
        ("Wheel_RR", TRACK, R, AXLE_R, False),
    ]
    for name, x, y, z, front in placements:
        wb = MeshBuilder()
        add_wheel(wb, R, HW, rim_ratio=0.60, spokes=8)
        wb.finalize()
        wheel_nodes.append({"name": name, "builder": wb, "translation": (x, y, z)})

    return {"name": "Peugeot405", "body": body, "wheels": wheel_nodes}


# --------------------------------------------------------------------------- #
#  Traffic cars (parameter driven)
# --------------------------------------------------------------------------- #
def make_body_stations(spec):
    L, W = spec["L"], spec["W"]
    cl, hood_y, trunk_y = spec["clearance"], spec["hood_y"], spec["trunk_y"]
    cf, cr = spec["c_front_z"], spec["c_rear_z"]
    hw = W / 2
    st = [
        (L / 2, cl + 0.17, trunk_y - 0.065, hw * 0.86, 0.94),
        (L / 2 - 0.07, cl + 0.06, trunk_y, hw * 0.965, 0.92),
        (L / 2 - spec["trunk_len"] * 0.50, cl, trunk_y + 0.012, hw, 0.915),
        (cr, cl - 0.01, trunk_y + 0.02, hw, 0.92),
        (lerp(cr, cf, 0.5), cl - 0.012, lerp(trunk_y, hood_y, 0.55), hw, 0.92),
        (cf, cl - 0.01, hood_y + 0.02, hw, 0.92),
        (cf - spec["hood_len"] * 0.45, cl, hood_y - 0.012, hw * 0.99, 0.915),
        (-L / 2 + 0.07, cl + 0.06, hood_y - 0.07, hw * 0.955, 0.925),
        (-L / 2, cl + 0.17, hood_y - 0.145, hw * 0.86, 0.945),
    ]
    return st


def make_cabin_stations(spec):
    H = spec["H"]
    belt = spec["belt_y"]
    roof = H - 0.02
    top_w = spec["W"] / 2 * spec.get("top_frac", 0.74)
    cr, cf = spec["c_rear_z"], spec["c_front_z"]
    rfr, rff = spec["roof_rear_z"], spec["roof_front_z"]
    st = [
        (cr, belt + 0.015, top_w + 0.03),
        (lerp(cr, rfr, 0.42), lerp(belt, roof, 0.56), lerp(top_w + 0.03, top_w, 0.55)),
        (lerp(cr, rfr, 0.80), lerp(belt, roof, 0.93), lerp(top_w + 0.03, top_w, 0.92)),
        (rfr, roof, top_w),
        (lerp(rfr, rff, 0.5), roof + 0.004, top_w),
        (rff, roof - 0.004, top_w),
        (lerp(rff, cf, 0.40), lerp(roof, belt, 0.25), lerp(top_w, top_w + 0.03, 0.35)),
        (lerp(rff, cf, 0.78), lerp(roof, belt, 0.72), lerp(top_w, top_w + 0.04, 0.8)),
        (cf, belt + 0.02, top_w + 0.045),
    ]
    return st


def build_traffic(spec, detail=True):
    L, W, H = spec["L"], spec["W"], spec["H"]
    R, HW = spec["wheel_r"], spec["wheel_w"] / 2
    # Keep the tyre sidewall slightly proud of the body so the rim face is visible.
    TRACK = W / 2 + 0.012 - HW
    AXLE_F, AXLE_R = spec["axle_f"], spec["axle_r"]
    CL = spec["clearance"]
    BELT = spec["belt_y"]
    body_st = make_body_stations(spec)
    cabin_st = make_cabin_stations(spec)
    belt_w = W / 2 * 0.895
    bumper_mat = spec.get("bumper_mat", "paint")

    mb = MeshBuilder()
    segs_body = 26 if detail else 20
    rings = [ring_super(z, yb, yt, w, taper, n=spec.get("n_body", 4.0), segs=segs_body, bottom_taper=0.91)
             for (z, yb, yt, w, taper) in body_st]
    add_loft(mb, "paint", rings)
    c_segs = 22 if detail else 18
    c_rings = [ring_cabin(z, BELT, yt, belt_w, wt, n=3.2, segs=c_segs) for (z, yt, wt) in cabin_st]
    add_loft(mb, "glass", c_rings)

    # roof skin
    LIFT = 0.018
    rfr, rff = spec["roof_rear_z"], spec["roof_front_z"]
    add_roof_patch(mb, "paint", cabin_st, BELT, belt_w, rfr + 0.05, rff - 0.05, rows=6, lift=LIFT)

    top_w = spec["W"] / 2 * spec.get("top_frac", 0.74)
    cr, cf = spec["c_rear_z"], spec["c_front_z"]

    def roof_edge(z):
        yy, ww = cabin_interp(cabin_st, z)
        return yy - 0.062 + LIFT, ww + 0.012

    # pillars + trim + mirrors + arches
    for side in (-1, 1):
        sx = lambda x: x * side
        # A pillar
        ay, ax = roof_edge(rff + 0.015)
        add_beam(mb, "paint", (sx(belt_w - 0.012), BELT + 0.012, cf - 0.01), (sx(ax - 0.018), ay - 0.058, rff + 0.015), 0.060, 0.058)
        # C pillar
        c_w = 0.115 if not spec.get("hatch") else 0.085
        cy, cx = roof_edge(rfr - 0.015)
        add_beam(mb, "paint", (sx(belt_w - 0.008), BELT + 0.012, cr + 0.01), (sx(cx - 0.016), cy - 0.058, rfr - 0.015), c_w * 0.82, 0.058)
        # B pillar
        bz = lerp(rfr, rff, 0.52)
        by, bx = roof_edge(bz)
        add_beam(mb, "plastic_dark", (sx(belt_w - 0.002), BELT, bz), (sx(bx - 0.012), by - 0.018, bz), 0.065, 0.05)
        # beltline trim
        add_beam(mb, "plastic_dark", (sx(belt_w + 0.004), BELT + 0.016, cr + 0.03), (sx(belt_w + 0.004), BELT + 0.016, cf - 0.03), 0.034, 0.034, lateral_hint=(0.0, 1.0, 0.0))
        # rub strip
        add_beam(mb, "plastic_dark", (sx(W / 2 - 0.002), CL + 0.33, -L / 2 + 0.55), (sx(W / 2 - 0.002), CL + 0.33, cr + 0.05), 0.024, 0.050, lateral_hint=(0.0, 1.0, 0.0))
        # door handles
        add_box(mb, "plastic_dark", (sx(W / 2 - 0.018), BELT - 0.085, bz - 0.28), (0.028, 0.034, 0.125))
        if spec.get("hatch"):
            add_box(mb, "plastic_dark", (sx(W / 2 - 0.018), BELT - 0.085, bz + 0.42), (0.028, 0.034, 0.125))
        # mirrors
        mz = cf - 0.06
        add_beam(mb, "paint", (sx(W / 2 - 0.035), BELT + 0.015, mz), (sx(W / 2 + 0.095), BELT + 0.055, mz - 0.015), 0.065, 0.055)
        add_box(mb, "paint", (sx(W / 2 + 0.125), BELT + 0.07, mz - 0.030), (0.125, 0.095, 0.080))
        add_box(mb, "chrome", (sx(W / 2 + 0.125), BELT + 0.07, mz + 0.015), (0.090, 0.066, 0.012))
        # arches
        add_disc(mb, "plastic_dark", (sx(W / 2 + 0.006), R, AXLE_F), (side, 0, 0), R + 0.070, segs=20)
        add_disc(mb, "plastic_dark", (sx(W / 2 + 0.006), R, AXLE_R), (side, 0, 0), R + 0.070, segs=20)

    # underbody
    add_box(mb, "underbody", (0, CL + 0.015, 0.0), (W * 0.80, 0.06, L * 0.86))

    # roof rails for SUV
    if spec.get("roof_rails"):
        ry, rx = roof_edge(rfr + 0.12)
        ry2, rx2 = roof_edge(rff - 0.12)
        for side in (-1, 1):
            add_beam(mb, "plastic_dark", (side * (rx - 0.03), ry + 0.030, rfr + 0.12), (side * (rx2 - 0.03), ry2 + 0.030, rff - 0.12), 0.042, 0.036, lateral_hint=(1.0, 0.0, 0.0))

    # bumpers
    by = CL + 0.215
    bh = 0.105
    bd = 0.086
    for zsign in (1, -1):
        zc = zsign * (L / 2 + 0.020)
        bar_rings = []
        for k in range(13):
            x = lerp(-W / 2 - 0.010, W / 2 + 0.010, k / 12)
            e = abs(x) / (W / 2 + 0.010)
            shrink = 1.0 - 0.22 * (e ** 4)
            ring = []
            for j in range(12):
                th = 2 * math.pi * j / 12
                c, s = math.cos(th), math.sin(th)
                yy = bh * shrink * (abs(c) ** (2 / 3.0)) * (1 if c >= 0 else -1)
                zz = bd * shrink * (abs(s) ** (2 / 3.4)) * (1 if s >= 0 else -1)
                ring.append((x, by + yy, zc + zz))
            bar_rings.append(ring)
        add_loft(mb, bumper_mat, bar_rings)
        add_box(mb, "plastic_dark", (0, by - bh - 0.02, zc + zsign * 0.005), (W * 0.84, 0.05, 0.11))
        # grille / lower intake colour break
    # rear lights
    tail_y = spec["trunk_y"] - 0.14
    for side in (-1, 1):
        sx = lambda x: x * side
        add_box(mb, "light_red", (sx(W / 2 * 0.60), tail_y, L / 2 + 0.004), (W * 0.27, 0.130, 0.040))
        add_box(mb, "light_amber", (sx(W / 2 * 0.29), tail_y, L / 2 + 0.006), (W * 0.075, 0.115, 0.040))
        add_box(mb, "light_white", (sx(W / 2 * 0.62), tail_y - 0.078, L / 2 + 0.006), (W * 0.16, 0.030, 0.036))
    add_box(mb, "plastic_dark", (0, tail_y, L / 2 - 0.012), (W * 0.30, 0.135, 0.028))
    add_box(mb, "plate", (0, by + 0.015, L / 2 + 0.110), (0.46, 0.105, 0.012))
    # front lights + grille
    head_y = spec["hood_y"] - 0.185
    for side in (-1, 1):
        sx = lambda x: x * side
        add_box(mb, "plastic_dark", (sx(W / 2 * 0.62), head_y, -L / 2 - 0.004), (W * 0.29, 0.145, 0.032))
        add_box(mb, "light_white", (sx(W / 2 * 0.62), head_y, -L / 2 - 0.020), (W * 0.25, 0.110, 0.038))
        add_box(mb, "light_amber", (sx(W / 2 * 0.87), head_y + 0.005, -L / 2 + 0.035), (0.075, 0.105, 0.065))
    add_box(mb, "plastic_dark", (0, head_y, -L / 2 - 0.006), (W * 0.34, 0.125, 0.032))
    add_box(mb, "chrome", (0, head_y + 0.035, -L / 2 - 0.022), (W * 0.30, 0.014, 0.014))
    add_box(mb, "chrome", (0, head_y - 0.005, -L / 2 - 0.022), (W * 0.30, 0.014, 0.014))
    add_box(mb, "plate", (0, by + 0.015, -L / 2 - 0.108), (0.46, 0.105, 0.012))

    # wheels (merged)
    for (wx, wz) in ((-TRACK, AXLE_F), (TRACK, AXLE_F), (-TRACK, AXLE_R), (TRACK, AXLE_R)):
        mb.offset = (wx, R, wz)
        add_wheel(mb, R, HW, rim_ratio=spec.get("rim_ratio", 0.62), spokes=7 if not detail else 8)
    mb.offset = (0.0, 0.0, 0.0)
    mb.finalize()
    return mb


TRAFFIC_SPECS = [
    dict(name="pride", L=3.93, W=1.60, H=1.44, clearance=0.19, wheel_r=0.265, wheel_w=0.155, track=0.70,
         axle_f=-1.20, axle_r=1.22, hood_y=0.90, trunk_y=0.955, hood_len=0.82, trunk_len=0.36,
         c_front_z=-1.145, c_rear_z=1.60, roof_front_z=-0.52, roof_rear_z=1.22, belt_y=0.985,
         top_frac=0.79, hatch=True, n_body=4.6, bumper_mat="bumper", rim_ratio=0.60),
    dict(name="pars", L=4.50, W=1.74, H=1.42, clearance=0.18, wheel_r=0.300, wheel_w=0.185, track=0.775,
         axle_f=-1.34, axle_r=1.35, hood_y=0.93, trunk_y=0.98, hood_len=1.05, trunk_len=0.95,
         c_front_z=-1.20, c_rear_z=1.30, roof_front_z=-0.68, roof_rear_z=0.88, belt_y=1.00,
         top_frac=0.75, n_body=4.1, bumper_mat="paint"),
    dict(name="samand", L=4.52, W=1.76, H=1.47, clearance=0.20, wheel_r=0.300, wheel_w=0.185, track=0.78,
         axle_f=-1.32, axle_r=1.36, hood_y=0.955, trunk_y=0.995, hood_len=1.12, trunk_len=1.02,
         c_front_z=-1.14, c_rear_z=1.24, roof_front_z=-0.56, roof_rear_z=0.82, belt_y=1.02,
         top_frac=0.76, n_body=3.8, bumper_mat="paint"),
    dict(name="p206", L=3.84, W=1.66, H=1.44, clearance=0.16, wheel_r=0.280, wheel_w=0.170, track=0.73,
         axle_f=-1.22, axle_r=1.20, hood_y=0.885, trunk_y=0.99, hood_len=0.95, trunk_len=0.20,
         c_front_z=-0.97, c_rear_z=1.72, roof_front_z=-0.42, roof_rear_z=1.30, belt_y=0.995,
         top_frac=0.72, hatch=True, n_body=3.7, bumper_mat="paint"),
    dict(name="suv", L=4.60, W=1.88, H=1.76, clearance=0.28, wheel_r=0.360, wheel_w=0.220, track=0.80,
         axle_f=-1.36, axle_r=1.38, hood_y=1.06, trunk_y=1.10, hood_len=1.05, trunk_len=0.26,
         c_front_z=-1.25, c_rear_z=2.04, roof_front_z=-0.48, roof_rear_z=1.68, belt_y=1.14,
         top_frac=0.80, hatch=True, n_body=4.8, bumper_mat="paint", roof_rails=True, rim_ratio=0.60),
    dict(name="sedan", L=4.72, W=1.84, H=1.44, clearance=0.15, wheel_r=0.320, wheel_w=0.200, track=0.80,
         axle_f=-1.42, axle_r=1.40, hood_y=0.92, trunk_y=0.98, hood_len=1.20, trunk_len=1.05,
         c_front_z=-1.16, c_rear_z=1.31, roof_front_z=-0.66, roof_rear_z=0.82, belt_y=1.00,
         top_frac=0.69, n_body=3.5, bumper_mat="paint", rim_ratio=0.64),
]


# --------------------------------------------------------------------------- #
#  glTF export
# --------------------------------------------------------------------------- #
MATERIALS = {
    "paint": {"baseColor": [0.93, 0.93, 0.93, 1.0], "metallic": 0.55, "roughness": 0.24},
    "glass": {"baseColor": [0.05, 0.075, 0.09, 0.62], "metallic": 0.25, "roughness": 0.05, "alphaMode": "BLEND", "doubleSided": True},
    "plastic_dark": {"baseColor": [0.055, 0.058, 0.062, 1.0], "metallic": 0.05, "roughness": 0.62},
    "bumper": {"baseColor": [0.14, 0.15, 0.16, 1.0], "metallic": 0.0, "roughness": 0.58},
    "rubber": {"baseColor": [0.028, 0.028, 0.030, 1.0], "metallic": 0.0, "roughness": 0.94},
    "rim": {"baseColor": [0.78, 0.79, 0.80, 1.0], "metallic": 0.92, "roughness": 0.26},
    "rim_dark": {"baseColor": [0.16, 0.16, 0.17, 1.0], "metallic": 0.7, "roughness": 0.5},
    "chrome": {"baseColor": [0.90, 0.91, 0.93, 1.0], "metallic": 1.0, "roughness": 0.10},
    "light_red": {"baseColor": [0.62, 0.015, 0.02, 1.0], "metallic": 0.0, "roughness": 0.18, "emissive": [0.55, 0.015, 0.02]},
    "light_amber": {"baseColor": [0.86, 0.36, 0.03, 1.0], "metallic": 0.0, "roughness": 0.20, "emissive": [0.42, 0.16, 0.0]},
    "light_white": {"baseColor": [0.86, 0.86, 0.82, 1.0], "metallic": 0.1, "roughness": 0.14, "emissive": [0.10, 0.10, 0.075]},
    "interior": {"baseColor": [0.085, 0.088, 0.095, 1.0], "metallic": 0.0, "roughness": 0.92},
    "underbody": {"baseColor": [0.03, 0.03, 0.032, 1.0], "metallic": 0.1, "roughness": 0.9},
    "plate": {"baseColor": [0.88, 0.89, 0.86, 1.0], "metallic": 0.0, "roughness": 0.45},
}


class GltfWriter:
    def __init__(self):
        self.bin = bytearray()
        self.buffer_views = []
        self.accessors = []
        self.materials = []
        self.mat_index = {}

    def add_view(self, data, target=None):
        while len(self.bin) % 4:
            self.bin.append(0)
        offset = len(self.bin)
        self.bin.extend(data)
        view = {"buffer": 0, "byteOffset": offset, "byteLength": len(data)}
        if target:
            view["target"] = target
        self.buffer_views.append(view)
        return len(self.buffer_views) - 1

    def add_accessor(self, view, comp_type, count, atype, minmax=None):
        acc = {"bufferView": view, "componentType": comp_type, "count": count, "type": atype}
        if minmax:
            acc["min"], acc["max"] = minmax
        self.accessors.append(acc)
        return len(self.accessors) - 1

    def material(self, name):
        if name in self.mat_index:
            return self.mat_index[name]
        m = MATERIALS[name]
        mat = {
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": m["baseColor"],
                "metallicFactor": m.get("metallic", 0.0),
                "roughnessFactor": m.get("roughness", 0.5),
            },
        }
        if "emissive" in m:
            mat["emissiveFactor"] = m["emissive"]
        if m.get("alphaMode"):
            mat["alphaMode"] = m["alphaMode"]
        mat["doubleSided"] = bool(m.get("doubleSided", False))
        self.materials.append(mat)
        self.mat_index[name] = len(self.materials) - 1
        return self.mat_index[name]

    def build_mesh_primitives(self, builder):
        prims = []
        for mat_name, prim in builder.prims.items():
            pos = prim.pos
            idx = prim.idx
            if not pos or not idx:
                continue
            count = len(pos)
            pos_flat = [c for p in pos for c in p]
            pmax = [max(p[k] for p in pos) for k in range(3)]
            pmin = [min(p[k] for p in pos) for k in range(3)]
            v_pos = self.add_view(struct.pack("<%df" % len(pos_flat), *pos_flat), 34962)
            a_pos = self.add_accessor(v_pos, 5126, count, "VEC3", (pmin, pmax))
            nor_flat = [c for n in prim.nor for c in n]
            v_nor = self.add_view(struct.pack("<%df" % len(nor_flat), *nor_flat), 34962)
            a_nor = self.add_accessor(v_nor, 5126, count, "VEC3")
            uv_flat = [c for uv in prim.uv for c in uv]
            v_uv = self.add_view(struct.pack("<%df" % len(uv_flat), *uv_flat), 34962)
            a_uv = self.add_accessor(v_uv, 5126, count, "VEC2")
            if count < 65535:
                v_idx = self.add_view(struct.pack("<%dH" % len(idx), *idx), 34963)
                a_idx = self.add_accessor(v_idx, 5123, len(idx), "SCALAR")
            else:
                v_idx = self.add_view(struct.pack("<%dI" % len(idx), *idx), 34963)
                a_idx = self.add_accessor(v_idx, 5125, len(idx), "SCALAR")
            prims.append({
                "attributes": {"POSITION": a_pos, "NORMAL": a_nor, "TEXCOORD_0": a_uv},
                "indices": a_idx,
                "material": self.material(mat_name),
            })
        return prims


def export_single_car(path, name, builder):
    w = GltfWriter()
    prims = w.build_mesh_primitives(builder)
    gltf = {
        "asset": {"version": "2.0", "generator": "LayeKesh procedural car generator"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": name, "mesh": 0}],
        "meshes": [{"name": name, "primitives": prims}],
        "materials": w.materials,
        "accessors": w.accessors,
        "bufferViews": w.buffer_views,
        "buffers": [{"uri": os.path.basename(path).replace(".gltf", ".bin"), "byteLength": len(w.bin)}],
    }
    with open(path.replace(".gltf", ".bin"), "wb") as f:
        f.write(w.bin)
    with open(path, "w") as f:
        json.dump(gltf, f, separators=(",", ":"))
    tris = sum(len(p.idx) // 3 for p in builder.prims.values())
    print(f"{name}: {tris} triangles, {sum(len(p.pos) for p in builder.prims.values())} verts, {os.path.getsize(path) // 1024} KB gltf")


def export_peugeot405(car):
    name = car["name"]
    w = GltfWriter()
    nodes = []
    meshes = []
    # body mesh
    prims = w.build_mesh_primitives(car["body"])
    meshes.append({"name": "Body", "primitives": prims})
    nodes.append({"name": "Body", "mesh": 0})
    for wn in car["wheels"]:
        prims = w.build_mesh_primitives(wn["builder"])
        meshes.append({"name": wn["name"], "primitives": prims})
        nodes.append({"name": wn["name"], "mesh": len(meshes) - 1, "translation": list(wn["translation"])})
    # root node with children
    nodes.append({"name": name, "children": list(range(len(nodes)))})
    root = len(nodes) - 1
    gltf = {
        "asset": {"version": "2.0", "generator": "LayeKesh procedural car generator"},
        "scene": 0,
        "scenes": [{"nodes": [root]}],
        "nodes": nodes,
        "meshes": meshes,
        "materials": w.materials,
        "accessors": w.accessors,
        "bufferViews": w.buffer_views,
        "buffers": [{"uri": name.lower() + ".bin", "byteLength": len(w.bin)}],
    }
    path = os.path.join(OUT, name.lower() + ".gltf")
    with open(path.replace(".gltf", ".bin"), "wb") as f:
        f.write(w.bin)
    with open(path, "w") as f:
        json.dump(gltf, f, separators=(",", ":"))
    allb = [car["body"]] + [wn["builder"] for wn in car["wheels"]]
    tris = sum(sum(len(p.idx) // 3 for p in b.prims.values()) for b in allb)
    print(f"{name}: {tris} triangles, {os.path.getsize(path) // 1024} KB gltf")


def main():
    car = build_peugeot405()
    export_peugeot405(car)
    for spec in TRAFFIC_SPECS:
        mb = build_traffic(spec)
        export_single_car(os.path.join(OUT, spec["name"] + ".gltf"), spec["name"], mb)


if __name__ == "__main__":
    main()
