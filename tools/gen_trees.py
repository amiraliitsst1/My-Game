#!/usr/bin/env python3
"""Generate three roadside tree-cluster glTF files for the endless highway.

Each cluster covers 60 m of road (z = 0..60 above the local origin) with trees
on both sides of the road (|x| >= 15 m).  Geometry is merged into one mesh per
cluster with three surfaces: bark, opaque foliage blobs and alpha-cut leaf cards.
"""
import json
import math
import os
import random
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from mesh_builder import MeshBuilder, add_loft, add_tube, add_beam  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "models")
os.makedirs(OUT, exist_ok=True)


def add_ellipsoid(mb, mat, center, radii, segs=9, rings=6, lump_seed=0, lump=0.10):
    """Lumpy UV sphere with spherical UVs for foliage blobs."""
    prim = mb.prim(mat)
    grid = []
    for r in range(rings + 1):
        v = r / rings
        phi = math.pi * v  # 0 top .. pi bottom
        row = []
        for s in range(segs):
            u = s / segs
            th = 2 * math.pi * u
            dx = math.sin(phi) * math.cos(th)
            dy = math.cos(phi)
            dz = math.sin(phi) * math.sin(th)
            k = 1.0 + lump * (
                math.sin(dx * 5.3 + lump_seed * 1.7) * math.cos(dz * 4.7 + lump_seed * 0.9)
                + 0.5 * math.sin(dy * 6.1 + lump_seed * 2.3)
            )
            p = (center[0] + dx * radii[0] * k, center[1] + dy * radii[1] * k, center[2] + dz * radii[2] * k)
            row.append(mb.vert(prim, p, (u * 3.0, v * 2.0)))
        grid.append(row)
    for r in range(rings):
        for s in range(segs):
            s2 = (s + 1) % segs
            a, b, c, d = grid[r][s], grid[r][s2], grid[r + 1][s2], grid[r + 1][s]
            pts = [prim.pos[i] for i in (a, b, c, d)]
            qc = tuple(sum(p[i] for p in pts) * 0.25 for i in range(3))
            out = (qc[0] - center[0], qc[1] - center[1], qc[2] - center[2])
            mb.oriented_tri(prim, a, b, c, out)
            mb.oriented_tri(prim, a, c, d, out)


def add_card(mb, mat, center, size, rnd):
    """Two crossed / randomly oriented alpha cards."""
    n = (rnd.uniform(-1, 1), rnd.uniform(-0.25, 0.75), rnd.uniform(-1, 1))
    ln = math.sqrt(sum(c * c for c in n)) or 1.0
    n = tuple(c / ln for c in n)
    ref = (0.0, 1.0, 0.0) if abs(n[1]) < 0.85 else (1.0, 0.0, 0.0)
    u = (n[1] * ref[2] - n[2] * ref[1], n[2] * ref[0] - n[0] * ref[2], n[0] * ref[1] - n[1] * ref[0])
    ul = math.sqrt(sum(c * c for c in u)) or 1.0
    u = tuple(c / ul for c in u)
    v = (n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0])
    h = size / 2
    p0 = tuple(center[i] - u[i] * h - v[i] * h for i in range(3))
    p1 = tuple(center[i] + u[i] * h - v[i] * h for i in range(3))
    p2 = tuple(center[i] + u[i] * h + v[i] * h for i in range(3))
    p3 = tuple(center[i] - u[i] * h + v[i] * h for i in range(3))
    prim = mb.prim(mat)
    a = mb.vert(prim, p0, (0.0, 1.0))
    b = mb.vert(prim, p1, (1.0, 1.0))
    c = mb.vert(prim, p2, (1.0, 0.0))
    d = mb.vert(prim, p3, (0.0, 0.0))
    out = n
    mb.oriented_tri(prim, a, b, c, out)
    mb.oriented_tri(prim, a, c, d, out)


def add_tree(mb, pos, scale, rnd, lod=0):
    """Broadleaf roadside tree.  lod 0 = near (blobs + cards), lod 1 = distant."""
    x, y, z = pos
    H = 8.6 * scale
    trunk_h = H * 0.36
    r0 = 0.26 * scale
    r1 = 0.13 * scale
    # trunk (slightly tapered, 2 segments to fake root flare)
    add_tube(mb, "bark", (x, y, z), (x + rnd.uniform(-0.12, 0.12) * scale, y + trunk_h * 0.55, z + rnd.uniform(-0.12, 0.12) * scale), r0 * 1.25, r0 * 0.82, sides=7)
    add_tube(mb, "bark", (x, y + trunk_h * 0.55, z), (x, y + trunk_h, z), r0 * 0.82, r1, sides=7)

    crown_y = y + H * 0.66
    crown_r = H * 0.285
    blobs = []
    n_blobs = 5 if lod == 0 else 3
    # central + satellite blobs
    blobs.append((x, crown_y + crown_r * 0.38, z, crown_r * 0.92, crown_r * 0.86, crown_r * 0.92))
    for i in range(n_blobs - 1):
        a = 2 * math.pi * i / max(1, n_blobs - 1) + rnd.uniform(-0.5, 0.5)
        rr = crown_r * rnd.uniform(0.48, 0.72)
        bx = x + math.cos(a) * rr
        bz = z + math.sin(a) * rr
        by = crown_y + rnd.uniform(-0.30, 0.22) * crown_r
        br = crown_r * rnd.uniform(0.62, 0.80)
        blobs.append((bx, by, bz, br, br * 0.9, br))

    for i, (bx, by, bz, rx, ry, rz) in enumerate(blobs):
        add_ellipsoid(mb, "leaves", (bx, by, bz), (rx, ry, rz), segs=8 if lod == 0 else 7,
                      rings=6 if lod == 0 else 5, lump_seed=rnd.randint(0, 100), lump=0.11)
        if lod == 0:
            for _ in range(3):
                ang = rnd.uniform(0, 2 * math.pi)
                elev = rnd.uniform(-0.35, 0.75)
                d = rnd.uniform(0.80, 1.02)
                cx = bx + math.cos(ang) * math.cos(elev) * rx * d
                cy = by + math.sin(elev) * ry * d
                cz = bz + math.sin(ang) * math.cos(elev) * rz * d
                add_card(mb, "leaves_card", (cx, cy, cz), rnd.uniform(2.2, 3.2) * scale, rnd)
        # branches for near trees
        if lod == 0 and i < 3:
            add_tube(mb, "bark", (x, y + trunk_h * 0.92, z), (bx, by, bz), r1 * 0.75, r1 * 0.25, sides=5)


def add_bush(mb, pos, scale, rnd):
    x, y, z = pos
    for i in range(2):
        bx = x + rnd.uniform(-0.7, 0.7) * scale
        bz = z + rnd.uniform(-0.7, 0.7) * scale
        r = rnd.uniform(0.65, 1.05) * scale
        add_ellipsoid(mb, "leaves", (bx, y + r * 0.62, bz), (r, r * 0.72, r), segs=7, rings=5,
                      lump_seed=rnd.randint(0, 100), lump=0.13)
        add_card(mb, "leaves_card", (bx, y + r * 0.9, bz), r * 2.0, rnd)
        add_card(mb, "leaves_card", (bx, y + r * 0.9, bz), r * 2.0, rnd)


def build_cluster(seed):
    rnd = random.Random(seed)
    mb = MeshBuilder()
    for side in (-1, 1):
        # main row close to the guard rail
        z = rnd.uniform(1.0, 5.0)
        while z < 59.0:
            x = side * rnd.uniform(15.8, 21.0)
            s = rnd.uniform(0.88, 1.24)
            add_tree(mb, (x, 0.0, z), s, rnd, lod=0)
            z += rnd.uniform(9.5, 13.5)
        # second row
        z = rnd.uniform(2.0, 8.0)
        while z < 58.0:
            x = side * rnd.uniform(26.0, 37.0)
            s = rnd.uniform(0.9, 1.30)
            add_tree(mb, (x, 0.0, z), s, rnd, lod=1 if rnd.random() < 0.5 else 0)
            z += rnd.uniform(13.0, 19.0)
        # background row (cheap LOD)
        z = rnd.uniform(1.0, 10.0)
        while z < 56.0:
            x = side * rnd.uniform(40.0, 78.0)
            s = rnd.uniform(1.05, 1.55)
            add_tree(mb, (x, 0.0, z), s, rnd, lod=1)
            z += rnd.uniform(14.0, 21.0)
        # roadside bushes
        for _ in range(4):
            add_bush(mb, (side * rnd.uniform(13.3, 15.0), 0.0, rnd.uniform(2.0, 58.0)), rnd.uniform(0.7, 1.15), rnd)
    mb.finalize()
    return mb


MATERIALS = [
    {"name": "bark", "baseColor": [0.20, 0.155, 0.105, 1.0], "roughness": 0.95, "metallic": 0.0},
    {"name": "leaves", "baseColor": [1.0, 1.0, 1.0, 1.0], "roughness": 0.88, "metallic": 0.0, "texture": "../textures/foliage.jpg"},
    {"name": "leaves_card", "baseColor": [1.0, 1.0, 1.0, 1.0], "roughness": 0.86, "metallic": 0.0,
     "texture": "../textures/foliage_card.png", "alphaMode": "MASK", "alphaCutoff": 0.42, "doubleSided": True},
]


def export_cluster(mb, path):
    bin_data = bytearray()
    views, accessors, primitives = [], [], []

    def add_view(data, target):
        while len(bin_data) % 4:
            bin_data.append(0)
        off = len(bin_data)
        bin_data.extend(data)
        views.append({"buffer": 0, "byteOffset": off, "byteLength": len(data), "target": target})
        return len(views) - 1

    def add_acc(view, comp, count, atype, minmax=None):
        acc = {"bufferView": view, "componentType": comp, "count": count, "type": atype}
        if minmax:
            acc["min"], acc["max"] = minmax
        accessors.append(acc)
        return len(accessors) - 1

    for mi, mat in enumerate(MATERIALS):
        prim = mb.prims.get(mat["name"])
        if not prim or not prim.idx:
            continue
        pos, nor, uv, idx = prim.pos, prim.nor, prim.uv, prim.idx
        vp = add_view(struct.pack("<%df" % (len(pos) * 3), *[c for p in pos for c in p]), 34962)
        ap = add_acc(vp, 5126, len(pos), "VEC3", ([min(p[k] for p in pos) for k in range(3)], [max(p[k] for p in pos) for k in range(3)]))
        vn = add_view(struct.pack("<%df" % (len(nor) * 3), *[c for n in nor for c in n]), 34962)
        an = add_acc(vn, 5126, len(pos), "VEC3")
        vu = add_view(struct.pack("<%df" % (len(uv) * 2), *[c for t in uv for c in t]), 34962)
        au = add_acc(vu, 5126, len(pos), "VEC2")
        vi = add_view(struct.pack("<%dI" % len(idx), *idx), 34963)
        ai = add_acc(vi, 5125, len(idx), "SCALAR")
        primitives.append({"attributes": {"POSITION": ap, "NORMAL": an, "TEXCOORD_0": au}, "indices": ai, "material": mi})

    mats = []
    images, textures = [], []
    for mat in MATERIALS:
        m = {"name": mat["name"], "pbrMetallicRoughness": {"baseColorFactor": mat["baseColor"],
             "metallicFactor": mat.get("metallic", 0.0), "roughnessFactor": mat.get("roughness", 0.9)},
             "doubleSided": bool(mat.get("doubleSided", False))}
        if "texture" in mat:
            images.append({"uri": mat["texture"]})
            textures.append({"source": len(images) - 1, "sampler": 0})
            m["pbrMetallicRoughness"]["baseColorTexture"] = {"index": len(textures) - 1}
        if "alphaMode" in mat:
            m["alphaMode"] = mat["alphaMode"]
            m["alphaCutoff"] = mat["alphaCutoff"]
        mats.append(m)
    gltf = {
        "asset": {"version": "2.0", "generator": "LayeKesh procedural tree generator"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"name": os.path.basename(path).replace(".gltf", ""), "mesh": 0}],
        "meshes": [{"name": "Trees", "primitives": primitives}],
        "materials": mats,
        "textures": textures,
        "images": images,
        "samplers": [{"magFilter": 9729, "minFilter": 9987, "wrapS": 10497, "wrapT": 10497}],
        "accessors": accessors,
        "bufferViews": views,
        "buffers": [{"uri": os.path.basename(path).replace(".gltf", ".bin"), "byteLength": len(bin_data)}],
    }
    with open(path.replace(".gltf", ".bin"), "wb") as f:
        f.write(bin_data)
    with open(path, "w") as f:
        json.dump(gltf, f, separators=(",", ":"))
    tris = sum(len(p.idx) // 3 for p in mb.prims.values())
    print(f"{os.path.basename(path)}: {tris} triangles, {len(bin_data) // 1024} KB")


def main():
    for i, letter in enumerate("abc"):
        mb = build_cluster(100 + i * 17)
        export_cluster(mb, os.path.join(OUT, f"trees_{letter}.gltf"))


if __name__ == "__main__":
    main()
