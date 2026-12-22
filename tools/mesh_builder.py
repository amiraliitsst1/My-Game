"""Small mesh-building helpers shared by the asset generator scripts."""
import math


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
