"""Builds the original fighter models as rigged GLB files.

Usage: python art/build_fighters.py OUT_DIR [fighter ...]
Needs the `bpy` module. Every shape is authored here; no external meshes.
Blender axes: +X is the fighter's left, -Y is forward, +Z is up.
"""
import math
import os
import sys

import bpy
import bmesh  # Only importable once bpy has loaded.
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
CHIN = 1.515


def rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)) + (1.0,)


# ---------------------------------------------------------------- skeleton

def joints(b):
    s, a = b["shoulder"], b["arm_len"]
    j = {
        "root": ((0, 0, 0), (0, 0, 0.1), None),
        "hips": ((0, 0, 0.94), (0, 0, 1.04), "root"),
        "spine": ((0, 0, 1.04), (0, 0, 1.22), "hips"),
        "chest": ((0, 0, 1.22), (0, 0, 1.45), "spine"),
        "neck": ((0, 0.005, 1.45), (0, 0, 1.54), "chest"),
        "head": ((0, 0, 1.54), (0, 0, 1.76), "neck"),
        "hair1": ((0, 0.07, 1.72), (0, 0.13, 1.60), "head"),
        "hair2": ((0, 0.13, 1.60), (0, 0.15, 1.42), "hair1"),
        "skirt_f": ((0, -0.13, 1.00), (0, -0.16, 0.60), "hips"),
        "skirt_b": ((0, 0.13, 1.00), (0, 0.16, 0.60), "hips"),
        "cape": ((0, 0.10, 1.42), (0, 0.13, 1.10), "chest"),
    }
    for side, k in (("l", 1), ("r", -1)):
        x0, x1 = 0.17 * s * k, (0.17 * s + 0.27 * a) * k
        x2, x3 = x1 + 0.25 * a * k, x1 + (0.25 * a + 0.10) * k
        j["clavicle_" + side] = ((0.03 * k, 0, 1.40), (x0, 0, 1.40), "chest")
        j["upperarm_" + side] = ((x0, 0, 1.40), (x1, 0.006, 1.40), "clavicle_" + side)
        j["forearm_" + side] = ((x1, 0.006, 1.40), (x2, 0, 1.40), "upperarm_" + side)
        j["hand_" + side] = ((x2, 0, 1.40), (x3, 0, 1.40), "forearm_" + side)
        h = 0.095 * b["hip"] * k
        j["thigh_" + side] = ((h, 0, 0.92), (h, -0.012, 0.50), "hips")
        j["shin_" + side] = ((h, -0.012, 0.50), (h, 0.02, 0.09), "thigh_" + side)
        j["foot_" + side] = ((h, 0.02, 0.09), (h, -0.10, 0.03), "shin_" + side)
        j["toe_" + side] = ((h, -0.10, 0.03), (h, -0.17, 0.03), "foot_" + side)
    return j


def seg_dist(p, a, b):
    ab = b - a
    t = 0.0 if ab.length_squared == 0 else max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


class Rig:
    def __init__(self, build):
        self.b = build
        self.j = joints(build)
        self.seg = {n: (Vector(h), Vector(t)) for n, (h, t, _) in self.j.items()
                    if n not in ("root", "hair1", "hair2", "skirt_f", "skirt_b", "cape")}

    def weights(self, p, allow=None):
        found = []
        for name, (a, b) in self.seg.items():
            if allow and not any(name.startswith(k) for k in allow):
                continue
            if name[-2:] == "_l" and p.x < -0.03 or name[-2:] == "_r" and p.x > 0.03:
                continue
            found.append((1.0 / (seg_dist(p, a, b) + 0.012) ** 4, name))
        found.sort(reverse=True)
        found = found[:4]
        total = sum(w for w, _ in found)
        return {n: w / total for w, n in found if w / total > 0.02}


# ---------------------------------------------------------------- geometry

def tube(rings, u, v, seg=18):
    """rings: [(centre, ru, rv)]; closed at both ends."""
    vs, fs = [], []
    for c, ru, rv in rings:
        for i in range(seg):
            a = math.tau * i / seg
            vs.append(Vector(c) + u * (math.cos(a) * ru) + v * (math.sin(a) * rv))
    for r in range(len(rings) - 1):
        for i in range(seg):
            k = (i + 1) % seg
            fs.append((r * seg + i, r * seg + k, (r + 1) * seg + k, (r + 1) * seg + i))
    fs.append(tuple(reversed(range(seg))))
    fs.append(tuple(range((len(rings) - 1) * seg, len(rings) * seg)))
    return vs, fs


def path(points, seg=10):
    """points: [(position, radius)] swept with a stable frame."""
    rings, vs, fs = [], [], []
    ps = [Vector(p) for p, _ in points]
    for i, (_, r) in enumerate(points):
        d = (ps[min(i + 1, len(ps) - 1)] - ps[max(i - 1, 0)]).normalized()
        ref = Z if abs(d.dot(Z)) < 0.9 else Y
        u = d.cross(ref).normalized()
        rings.append((ps[i], u, u.cross(d).normalized(), r))
    for c, u, v, r in rings:
        for i in range(seg):
            a = math.tau * i / seg
            vs.append(c + u * (math.cos(a) * r) + v * (math.sin(a) * r))
    for r in range(len(rings) - 1):
        for i in range(seg):
            k = (i + 1) % seg
            fs.append((r * seg + i, r * seg + k, (r + 1) * seg + k, (r + 1) * seg + i))
    fs.append(tuple(reversed(range(seg))))
    fs.append(tuple(range((len(rings) - 1) * seg, len(rings) * seg)))
    return vs, fs


def ball(c, rx, ry, rz, n=12):
    c = Vector(c)
    rings = []
    for i in range(1, n):
        a = math.pi * i / n
        rings.append((c + Z * (-math.cos(a) * rz), math.sin(a) * rx, math.sin(a) * ry))
    return tube(rings, X, Y, 14)


class Shape(tuple):
    """Vertices and faces of a thinned part. `dense` looks up normals from the surface before thinning."""
    dense = None


def fuse(shapes, voxel, smooth=6, ratio=0.3):
    # Wide cloth and limbs need far fewer triangles than faces and fingers.
    ratio *= 0.36 if voxel >= 0.010 else 0.50 if voxel >= 0.0075 else 0.66
    vs, fs = [], []
    for v, f in shapes:
        o = len(vs)
        vs += v
        fs += [tuple(i + o for i in p) for p in f]
    me = bpy.data.meshes.new("tmp")
    me.from_pydata(vs, [], fs)
    ob = bpy.data.objects.new("tmp", me)
    bpy.context.collection.objects.link(ob)
    m = ob.modifiers.new("weld", "REMESH")
    m.mode, m.voxel_size = "VOXEL", voxel
    if smooth:
        m = ob.modifiers.new("soft", "SMOOTH")
        m.factor, m.iterations = 0.5, smooth
    dg = bpy.context.evaluated_depsgraph_get()
    full = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    dense = KDTree(len(full.vertices))
    normals = [v.normal.copy() for v in full.vertices]
    for v in full.vertices:
        dense.insert(v.co, v.index)
    dense.balance()
    m = ob.modifiers.new("thin", "DECIMATE")
    m.ratio = ratio
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    res = Shape(([v.co.copy() for v in out.vertices], [tuple(p.vertices) for p in out.polygons]))
    res.dense = lambda p: sum((normals[i] / (d + 0.001) for _, i, d in dense.find_n(p, 4)), Vector()).normalized()
    bpy.data.objects.remove(ob)
    return res


def slice_mesh(shape, cuts):
    """Cuts edges along paint boundaries. cuts: [(point, normal)]"""
    me = bpy.data.meshes.new("cut")
    me.from_pydata(shape[0], [], shape[1])
    bm = bmesh.new()
    bm.from_mesh(me)
    for point, normal in cuts:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, dist=1e-5, plane_co=Vector(point), plane_no=Vector(normal).normalized())
    bm.verts.index_update()
    res = [v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces]
    bm.free()
    bpy.data.meshes.remove(me)
    return res


class Model:
    def __init__(self, rig):
        self.rig, self.v, self.f, self.c, self.w, self.m = rig, [], [], [], [], []
        self.k, self.skin = [], None
        self.n = []  # Shading normals, or None where the part's own shape is good enough.

    def add(self, shape, colour, allow=None, bone=None, mat=0, cuts=(), keep=False, over=False):
        """`keep` marks parts that never change with the mirror-match palette: skin, hair, eyes.
        Cloth hanging over the legs, and anything worn on it (`over`), is marked so it wins against the leg just beneath it."""
        dense = getattr(shape, "dense", None)
        vs, fs = slice_mesh(shape, cuts) if cuts else shape
        o = len(self.v)
        for p in vs:
            self.v.append(p)
            self.n.append(dense(p) if dense else None)
            self.w.append(bone(p) if callable(bone) else dict(bone) if isinstance(bone, dict) else {bone: 1.0} if bone else self.rig.weights(p, allow))
        for f in fs:
            self.f.append(tuple(i + o for i in f))
            self.m.append(mat)
            mid = sum((vs[i] for i in f), Vector()) / len(f)
            self.c.append(colour(mid) if callable(colour) else colour)
            hangs = mid.z < 0.985 and any(n.startswith("skirt") for i in f for n in self.w[i + o])
            self.k.append(1.0 if keep or mat != 0 or bone == "head" or self.c[-1] == self.skin else 0.25 if over or hangs else 0.5)

    def tree(self):
        return BVHTree.FromPolygons(self.v, self.f)

    def decal(self, tree, rows, colour, mat=0, lift=0.0016, origin=None, direction=Y, bone="head"):
        """rows: grid of points; each is projected onto the model along `direction`."""
        vs, fs = [], []
        for row in rows:
            for p in row:
                start = Vector(p) - direction * 0.4
                hit, _, _, _ = tree.ray_cast(start, direction)
                vs.append((hit if hit else Vector(p)) - direction * lift)
        n = len(rows[0])
        for r in range(len(rows) - 1):
            for i in range(n - 1):
                a = r * n + i
                fs.append((a, a + 1, a + n + 1, a + n))
        flip = []
        for f in fs:
            nrm = (vs[f[1]] - vs[f[0]]).cross(vs[f[2]] - vs[f[0]])
            flip.append(tuple(reversed(f)) if nrm.dot(direction) > 0 else f)
        self.add((vs, flip), colour, bone=bone, mat=mat)


def lens(cx, cz, w, h, tilt=0.0, top=1.0, bottom=1.0, cols=11, rows=5):
    """Almond-shaped grid in the XZ plane."""
    out = []
    for r in range(rows):
        k = r / (rows - 1) * 2 - 1
        row = []
        for i in range(cols):
            t = i / (cols - 1) * 2 - 1
            e = max(0.0, 1 - abs(t) ** 2.2)
            z = k * h * e * (top if k > 0 else bottom)
            row.append(Vector((cx + t * w, 0, cz + z + t * tilt)))
        out.append(row)
    return out


def stroke(pts, widths, axis_a=X, axis_b=Z, sub=5):
    """Tapered brush stroke through 2D points, returned in the axis_a/axis_b plane."""
    line, ws = [], []
    for i in range(len(pts) - 1):
        for s in range(sub):
            t = s / sub
            line.append(Vector(pts[i]).lerp(Vector(pts[i + 1]), t))
            ws.append(widths[i] * (1 - t) + widths[i + 1] * t)
    line.append(Vector(pts[-1]))
    ws.append(widths[-1])
    up, mid, dn = [], [], []
    for i, p in enumerate(line):
        d = (line[min(i + 1, len(line) - 1)] - line[max(i - 1, 0)]).normalized()
        n = Vector((-d.y, d.x))
        for store, k in ((up, 1), (mid, 0), (dn, -1)):
            q = p + n * ws[i] * k
            store.append(axis_a * q.x + axis_b * q.y)
    return [up, mid, dn]


# ---------------------------------------------------------------- body parts

def torso(b, grow=0.0, lo=0.84, hi=1.52):
    c, w, h, s = b["chest"], b["waist"], b["hip"], b["shoulder"]
    rows = [(0.84, 0.150 * h, 0.112 * h), (0.92, 0.166 * h, 0.122 * h), (1.02, 0.142 * w, 0.108 * w),
            (1.10, 0.130 * w, 0.100 * w), (1.20, 0.150 * c, 0.112 * c), (1.31, 0.178 * s, 0.124 * c),
            (1.39, 0.172 * s, 0.106 * c), (1.44, 0.105 * s, 0.080), (1.48, 0.060, 0.060), (1.54, 0.054, 0.056)]

    def ring(z):
        for (z0, x0, y0), (z1, x1, y1) in zip(rows, rows[1:]):
            if z <= z1:
                t = (z - z0) / (z1 - z0)
                return z, x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
    mids = [r for r in rows if lo + 0.004 < r[0] < hi - 0.004]
    return tube([((0, 0.008, z), rx + grow, ry + grow) for z, rx, ry in [ring(lo)] + mids + [ring(hi)]], X, Y, 24)


def arm(b, k, grow=0.0, t0=0.0, t1=1.0):
    s, a, r = b["shoulder"], b["arm_len"], b["limb"]
    x0, length = 0.13 * s, 0.04 * s + 0.52 * a
    prof = [(0.0, 0.064), (0.12, 0.070), (0.28, 0.057), (0.46, 0.045), (0.54, 0.046), (0.66, 0.045), (0.86, 0.034), (1.0, 0.030)]
    rings = []
    for i in range(15):
        t = t0 + (t1 - t0) * i / 14
        for (p, ra), (q, rb) in zip(prof, prof[1:]):
            if p <= t <= q:
                rad = ra + (rb - ra) * (t - p) / (q - p)
                break
        rings.append((((x0 + length * t) * k, 0.003, 1.40), rad * r + grow, rad * r * 0.96 + grow))
    return tube(rings, Y, Z, 16)


def hand(b, k, fist):
    x = 0.17 * b["shoulder"] + 0.52 * b["arm_len"]
    out = [tube([((x + d) * k, 0, 1.40) and (((x + d) * k, 0, 1.40), ry, rz) for d, ry, rz in
                 ((-0.012, 0.028, 0.024), (0.02, 0.036, 0.022), (0.06, 0.042, 0.021), (0.078, 0.039, 0.019))], Y, Z, 14)]
    for i in range(4):
        y = -0.030 + i * 0.020
        n = (0.052, 0.060, 0.056, 0.044)[i]
        if fist:
            pts = [((x + 0.070) * k, y, 1.402), ((x + 0.098) * k, y, 1.392), ((x + 0.096) * k, y, 1.362), ((x + 0.066) * k, y, 1.360)]
        else:
            pts = [((x + 0.072) * k, y, 1.402), ((x + 0.072 + n * 0.55) * k, y * 1.05, 1.398), ((x + 0.072 + n) * k, y * 1.08, 1.386)]
        out.append(path([(p, 0.0108 - 0.001 * j) for j, p in enumerate(pts)], 8))
    tip = ((x + 0.075) * k, -0.040, 1.366) if fist else ((x + 0.066) * k, -0.066, 1.382)
    out.append(path([(((x + 0.012) * k, -0.026, 1.394), 0.014), (((x + 0.045) * k, -0.050, 1.384), 0.0125), (tip, 0.010)], 8))
    return out


def leg(b, k, grow=0.0, z0=0.94, z1=0.09, loose=0.0):
    h, r = 0.095 * b["hip"] * k, b["limb"]
    prof = [(0.94, 0.066, 0), (0.88, 0.080, -0.002), (0.80, 0.084, -0.004), (0.65, 0.069, -0.008), (0.52, 0.053, -0.012), (0.46, 0.050, -0.008),
            (0.38, 0.056, 0.008), (0.28, 0.049, 0.014), (0.16, 0.036, 0.018), (0.07, 0.034, 0.02)]
    rings = []
    inside = [p for p in prof if z1 < p[0] <= z0]
    after = next((p for p in prof if p[0] <= z1), prof[-1])
    t = (inside[-1][0] - z1) / (inside[-1][0] - after[0])
    inside.append((z1, inside[-1][1] + (after[1] - inside[-1][1]) * t - 0.004, inside[-1][2] + (after[2] - inside[-1][2]) * t))
    for z, rad, y in inside:
        puff = loose * math.sin(max(0.0, min(1.0, (0.94 - z) / 0.62)) * math.pi)
        rings.append(((h, y, z), rad * r + grow + puff, rad * r * 1.04 + grow + puff))
    return tube(rings, X, Y, 18)


def boot(b, k, top=0.30, wide=0.0):
    h, r = 0.095 * b["hip"] * k, b["limb"]
    g = 0.017 + wide
    g -= 0.005
    vs, fs = tube([((h, 0.012, top), 0.057 * r + g, 0.059 * r + g), ((h, 0.014, top - 0.03), 0.056 * r + g, 0.058 * r + g),
                   ((h, 0.018, 0.14), 0.042 * r + 0.008, 0.046 * r + 0.008), ((h, 0.02, 0.06), 0.044, 0.052)], X, Y, 18)
    shaft = [Vector((v.x, v.y, v.z - max(0.0, v.y) * 0.55 * max(0.0, min(1.0, (v.z - top + 0.05) / 0.05)))) for v in vs], fs
    sole = tube([((h, 0.066, 0.040), 0.026, 0.030), ((h, 0.045, 0.045), 0.040, 0.044), ((h, -0.02, 0.052), 0.043, 0.051),
                 ((h, -0.09, 0.040), 0.050, 0.039), ((h, -0.15, 0.030), 0.045, 0.029), ((h, -0.185, 0.024), 0.026, 0.018)], X, Z, 16)
    return [shaft, sole]


def head(b):
    j, w = b["jaw"], b["face"]
    rows = [(-0.004, 0.022 * j, 0.022, -0.060), (0.012, 0.040 * j, 0.044, -0.044), (0.034, 0.056 * j, 0.066, -0.026), (0.058, 0.064 * w, 0.080, -0.014),
            (0.090, 0.071 * w, 0.090, -0.004), (0.120, 0.074 * w, 0.095, 0.002), (0.150, 0.076 * w, 0.098, 0.006),
            (0.180, 0.073 * w, 0.094, 0.010), (0.206, 0.060 * w, 0.078, 0.014), (0.224, 0.040 * w, 0.052, 0.016), (0.234, 0.016, 0.020, 0.016)]
    z = CHIN
    out = [tube([((0, y, z + dz), rx, ry) for dz, rx, ry, y in rows], X, Y, 28)]
    n = b["nose"]
    out.append(path([((0, -0.086, z + 0.126), 0.007), ((0, -0.099, z + 0.105), 0.008), ((0, -0.106 - 0.004 * n, z + 0.086), 0.0105 * n), ((0, -0.094, z + 0.076), 0.010 * n)], 10))
    for k in (1, -1):
        out.append(ball((0.0105 * n * k, -0.093, z + 0.080), 0.0075 * n, 0.009, 0.007, 8))
        out.append(ball((0.040 * k, -0.060, z + 0.088), 0.022, 0.022, 0.016, 8))
    out.append(ball((0, -0.081, z + 0.050), 0.021, 0.013, 0.010, 8))
    return out


def neck(b):
    r = 0.9 + 0.1 * b["limb"]
    return tube([((0, 0.012, z), rx * r, ry * r) for z, rx, ry in
                 ((1.38, 0.085, 0.066), (1.43, 0.066, 0.062), (1.47, 0.055, 0.057), (1.52, 0.051, 0.055), (1.57, 0.050, 0.056))], X, Y, 22)


def ears(b):
    out = []
    for k in (1, -1):
        x = 0.077 * b["face"] * k
        out.append(fuse([ball((x, 0.012, CHIN + 0.110), 0.010, 0.019, 0.028, 10), ball((x * 0.97, 0.004, CHIN + 0.090), 0.009, 0.012, 0.016, 8)], 0.0045, 2, 0.5))
    return out


def face(m, spec):
    """Eyes, brows and mouth, laid on the real head surface."""
    tree = m.tree()
    z = CHIN
    for k in (1, -1):
        ex, ez, tilt = 0.031 * k, z + 0.119, 0.0022 * k * spec.get("tilt", 1.0)
        big = spec.get("eye", 1.0)
        m.decal(tree, lens(ex, ez, 0.0165 * big, 0.0085 * big, tilt), rgb("f4f0e8"), 1, 0.0022)
        m.decal(tree, lens(ex - 0.001 * k, ez + 0.0003, 0.0074 * big, 0.0080 * big, 0, cols=9), spec["iris"], 1, 0.0030)
        m.decal(tree, lens(ex - 0.001 * k, ez + 0.0003, 0.0036 * big, 0.0042 * big, 0, cols=7), rgb("16121a"), 1, 0.0036)
        lash = [((ex - 0.018 * big * k), ez - 0.001), ((ex - 0.008 * k), ez + 0.0080 * big), ((ex + 0.006 * k), ez + 0.0088 * big), ((ex + 0.0195 * big * k), ez + 0.0030)]
        m.decal(tree, stroke(lash, [0.0008, 0.0019, 0.0022, 0.0008]), rgb("1d1418"), 0, 0.0040)
        by = ez + 0.0205
        brow = [((ex - 0.018 * k), by - 0.003 - 0.003 * spec.get("stern", 1.0)), (ex, by + 0.002), ((ex + 0.022 * k), by - 0.001)]
        m.decal(tree, stroke(brow, [0.0036, 0.0034, 0.0010]), spec["brow"], 0, 0.0026)
    mouth = [(-0.019, z + 0.0500), (-0.007, z + 0.0515), (0.007, z + 0.0515), (0.019, z + 0.0500 + spec.get("smile", 0.0))]
    m.decal(tree, stroke(mouth, [0.0006, 0.0014, 0.0014, 0.0006]), spec["lip"], 0, 0.0024)
    m.decal(tree, stroke([(-0.007, z + 0.0405), (0.007, z + 0.0405)], [0.0005, 0.0005]), spec["shade"], 0, 0.0024)
    return tree


# ---------------------------------------------------------------- fighters

def juno():
    """Ice-dock boxer: compact, copper undercut, burgundy wrap vest, taped fists."""
    b = dict(shoulder=1.07, chest=1.02, waist=1.04, hip=1.04, limb=1.10, arm_len=0.98, jaw=1.06, face=1.02, nose=1.0)
    rig = Rig(b)
    m = Model(rig)
    skin, shade = rgb("d99b78"), rgb("a9654f")
    copper, dark = rgb("c5552a"), rgb("5c2a22")
    vest, trim, coal, tape = rgb("7a1f38"), rgb("e9d9bd"), rgb("34323d"), rgb("efe9dd")
    m.skin = skin

    def scalp(p):
        side = p.z > CHIN + 0.128 and p.y > -0.030 or p.z > CHIN + 0.185 and p.y > -0.055
        return dark if side else skin

    m.add(fuse(head(b), 0.0065, 5, 0.42), scalp, bone="head", cuts=[((0, 0, CHIN + 0.128), Z), ((0, 0, CHIN + 0.185), Z), ((0, -0.030, 0), Y), ((0, -0.055, 0), Y)])
    m.add(fuse([neck(b)], 0.008, 2, 0.4), skin, allow=("neck", "head", "chest"))
    for e in ears(b):
        m.add(e, skin, bone="head")
    face(m, dict(iris=rgb("3f7a4e"), brow=rgb("8a3a20"), lip=rgb("8c4038"), shade=shade, stern=1.1, smile=0.002))
    tree = m.tree()
    for x, z in ((0.020, 0.096), (0.029, 0.090), (0.038, 0.097), (0.012, 0.104), (0.045, 0.089), (0.033, 0.083)):
        for k in (1, -1):
            m.decal(tree, lens(x * k, CHIN + z, 0.0013, 0.0014, cols=5, rows=3), shade, 0, 0.0018)
    skin_parts = [torso(b, 0.0, 1.34)] + [arm(b, k) for k in (1, -1)]
    m.add(fuse(skin_parts, 0.011, 8, 0.30), skin)
    for k in (1, -1):
        m.add(fuse(hand(b, k, True), 0.0060, 4, 0.45), tape, bone="hand_" + ("l" if k > 0 else "r"))
        m.add(fuse([arm(b, k, 0.0045, 0.70, 0.985)], 0.008, 3, 0.4), tape, allow=("forearm", "hand"))
        for t in (0.74, 0.82, 0.90):
            m.add(fuse([arm(b, k, 0.0070, t, t + 0.022)], 0.006, 2, 0.4), rgb("cfc4b2"), allow=("forearm",))
        m.add(fuse(boot(b, k, 0.27), 0.010, 5, 0.35), rgb("4b2c28"), allow=("shin", "foot", "toe"))
        m.add(fuse([boot(b, k, 0.285)[0]], 0.009, 2, 0.35), lambda p: trim if p.z > 0.245 else rgb("4b2c28"), allow=("shin", "foot"), cuts=[((0, 0, 0.245), Z)])
    for k in (1, -1):
        m.add(fuse([leg(b, k, 0.012, 0.94, 0.18, 0.020)], 0.011, 8, 0.32), coal, allow=("hips", "thigh", "shin"))
    m.add(fuse([torso(b, 0.012, 0.84, 1.03)], 0.012, 5, 0.32), coal, allow=("hips", "spine", "thigh"))

    def vest_paint(p):
        lapel = 0.150 - (p.z - 1.10) * 0.44
        if p.y < 0.02 and p.z > 1.10 and abs(p.x + 0.055 - lapel) < 0.013:
            return trim
        return trim if p.z > 1.415 else vest

    m.add(fuse([torso(b, 0.014, 1.02, 1.45)], 0.010, 6, 0.40), vest_paint, allow=("hips", "spine", "chest", "clavicle"),
          cuts=[((0.095 + d, 0, 1.10), (1, 0, 0.44)) for d in (0.013, -0.013)] + [((0, 0, 1.415), Z), ((0, 0, 1.10), Z), ((0, 0.02, 0), Y)])
    m.add(fuse([torso(b, 0.024, 1.02, 1.11)], 0.010, 4, 0.40), rgb("c08a3a"), allow=("hips", "spine"))
    for dx, l in ((0.10, 0.24), (0.125, 0.18)):
        m.add(fuse([path([((dx, -0.105, 1.05), 0.013), ((dx + 0.02, -0.125, 1.05 - l * 0.5), 0.012), ((dx + 0.025, -0.120, 1.05 - l), 0.015)], 8)], 0.007, 2, 0.4),
              rgb("c08a3a"), bone={"hips": 0.6, "thigh_l": 0.4}, over=True)
    locks = []
    for i in range(7):
        x = -0.048 + i * 0.016
        lift = 0.030 - abs(i - 3.6) * 0.004
        locks.append(path([((x, -0.066, CHIN + 0.198), 0.016), ((x * 1.05 + 0.006, -0.064, CHIN + 0.218 + lift * 0.8), 0.024),
                           ((x + 0.010, -0.010, CHIN + 0.232 + lift), 0.025), ((x + 0.012, 0.050, CHIN + 0.214 + lift * 0.6), 0.023),
                           ((x + 0.012, 0.098, CHIN + 0.172), 0.013), ((x + 0.012, 0.114, CHIN + 0.140), 0.004)], 10))
    locks.append(path([((-0.050, -0.058, CHIN + 0.206), 0.014), ((0.0, -0.074, CHIN + 0.214), 0.019), ((0.052, -0.058, CHIN + 0.206), 0.014)], 10))
    locks.append(path([((0.030, -0.070, CHIN + 0.212), 0.014), ((0.052, -0.094, CHIN + 0.200), 0.011), ((0.062, -0.092, CHIN + 0.170), 0.004)], 8))
    m.add(fuse(locks, 0.0055, 2, 0.45), copper, bone="head")
    for i in (1, 3, 5):
        x = -0.048 + i * 0.016
        m.add(fuse([path([((x + 0.008, -0.052, CHIN + 0.262), 0.004), ((x + 0.018, -0.008, CHIN + 0.281), 0.008), ((x + 0.020, 0.050, CHIN + 0.256), 0.008), ((x + 0.018, 0.092, CHIN + 0.196), 0.003)], 8)], 0.0045, 1, 0.5),
              rgb("e07a44"), bone="head")
    return rig, m


def corin():
    """Kite maker: slim, auburn curls, teal and cream jacket, feather-barb markings."""
    b = dict(shoulder=0.96, chest=0.94, waist=0.92, hip=0.94, limb=0.92, arm_len=1.03, jaw=0.94, face=0.97, nose=1.05)
    rig = Rig(b)
    m = Model(rig)
    skin, shade = rgb("b97a52"), rgb("84492f")
    teal, cream, plum, auburn = rgb("1f6f78"), rgb("eee2c6"), rgb("5b3b6e"), rgb("6e2f1c")
    m.skin = skin
    m.add(fuse(head(b), 0.0065, 5, 0.42), lambda p: auburn if p.z > CHIN + 0.150 and p.y > -0.052 else skin, bone="head",
          cuts=[((0, 0, CHIN + 0.150), Z), ((0, -0.052, 0), Y)])
    m.add(fuse([neck(b)], 0.008, 2, 0.4), skin, allow=("neck", "head", "chest"))
    for e in ears(b):
        m.add(e, skin, bone="head")
    tree = face(m, dict(iris=rgb("7b5a9c"), brow=rgb("4f2114"), lip=rgb("7c3b2e"), shade=shade, stern=0.2, smile=0.004, eye=1.06, tilt=0.8))
    mark = rgb("cdb8f0")
    for k in (1, -1):
        for i in range(3):
            x, z = (0.036 + i * 0.011) * k, CHIN + 0.094 + i * 0.005
            m.decal(tree, stroke([(x, z), (x + 0.007 * k, z - 0.013), (x + 0.004 * k, z - 0.024 + i * 0.003)], [0.0006, 0.0024, 0.0005]), mark, 2, 0.0022)
    m.add(fuse([torso(b, 0.0, 1.10)] + [arm(b, k, 0, 0.30) for k in (1, -1)], 0.011, 8, 0.30), skin)
    arms = m.tree()
    for k in (1, -1):
        side = "l" if k > 0 else "r"
        x0 = 0.17 * b["shoulder"] + 0.27 * b["arm_len"]
        for i in range(5):
            x = (x0 + 0.075 + i * 0.032) * k
            for s in (1, -1):
                rows = stroke([(x, 0.001 * s), (x - 0.018 * k, 0.013 * s), (x - 0.034 * k, 0.018 * s)], [0.0034, 0.0030, 0.0006], X, Y)
                m.decal(arms, [[p + Z * 1.40 for p in r] for r in rows], mark, 2, 0.0024, direction=-Z, bone="forearm_" + side)
        m.add(fuse(hand(b, k, True), 0.0060, 4, 0.45), skin, bone="hand_" + side)
        m.add(fuse(boot(b, k, 0.31, 0.007), 0.010, 5, 0.35), plum, allow=("shin", "foot", "toe"))
    for k in (1, -1):
        m.add(fuse([leg(b, k, 0.018, 0.94, 0.21, 0.034)], 0.011, 8, 0.32), cream, allow=("hips", "thigh", "shin"))
    m.add(fuse([torso(b, 0.012, 0.84, 1.03)], 0.012, 5, 0.32), cream, allow=("hips", "spine", "thigh"))

    def jacket(p):
        if abs(p.x) > x0 - 0.020:
            return cream
        if p.y < 0.0 and abs(p.x) < 0.014 + max(0.0, p.z - 1.20) * 0.24:
            return cream
        return plum if p.z < 0.80 else teal

    skirt = tube([((0, 0.008, z), rx, ry) for z, rx, ry in ((1.10, 0.150, 0.118), (1.00, 0.168, 0.132), (0.90, 0.196, 0.154), (0.80, 0.218, 0.172), (0.765, 0.222, 0.176))], X, Y, 30)
    m.add(fuse([torso(b, 0.018, 1.02, 1.45), skirt] + [arm(b, k, 0.020, 0.0, 0.52) for k in (1, -1)], 0.0105, 5, 0.34), jacket, bone=drape(m, COAT),
          cuts=[(((x0 - 0.020) * k, 0, 0), X) for k in (1, -1)] + [((0.014 * k, 0, 1.20), (1, 0, 0)) for k in (1, -1)] + [((0.014 * k, 0, 1.20), (1, 0, -0.24 * k)) for k in (1, -1)] + [((0, 0, 1.20), Z), ((0, 0, 0.80), Z), ((0, 0, 0), Y)])
    m.add(fuse([tube([((0, 0.008, 1.40), 0.088, 0.086), ((0, 0.010, 1.455), 0.082, 0.082), ((0, 0.014, 1.495), 0.074, 0.076)], X, Y, 24)], 0.008, 3, 0.4), cream, allow=("neck", "chest"))
    m.add(fuse([torso(b, 0.040, 1.02, 1.11)], 0.010, 3, 0.40), plum, allow=("hips", "spine"))
    m.add(fuse([ball((-0.135, -0.075, 1.010), 0.036, 0.028, 0.044)], 0.007, 3, 0.4), rgb("8a5a34"), bone="hips", over=True)
    curls, n = [], 0
    for row, (z, r, count, size) in enumerate(((0.150, 0.080, 11, 0.024), (0.182, 0.076, 12, 0.027), (0.212, 0.060, 10, 0.028), (0.236, 0.034, 7, 0.028), (0.250, 0.0, 1, 0.030))):
        for i in range(count):
            a = math.tau * (i + 0.5 * (row % 2)) / count
            x, y = math.sin(a) * r, 0.012 + math.cos(a) * r * 1.16
            if row == 0 and y < 0.0 or row == 1 and y < -0.066 and abs(x) < 0.030:
                continue
            n += 1
            curls.append(ball((x, y, CHIN + z + 0.005 * math.sin(n * 2.4)), size, size, size * 0.92, 9))
    for x, z in ((-0.030, 0.196), (0.004, 0.204), (0.036, 0.194)):
        curls.append(ball((x, -0.084, CHIN + z), 0.021, 0.018, 0.019, 9))
    m.add(fuse(curls, 0.0065, 1, 0.45), auburn, bone="head")
    for x, y, z, d in ((-0.034, -0.088, 0.206, 1), (0.026, -0.090, 0.212, -1), (0.060, -0.040, 0.220, 1), (-0.052, -0.014, 0.240, -1), (0.018, -0.040, 0.264, 1)):
        m.add(fuse([path([((x - 0.012 * d, y, CHIN + z), 0.003), ((x, y - 0.007, CHIN + z + 0.010), 0.006), ((x + 0.013 * d, y - 0.002, CHIN + z + 0.004), 0.003)], 8)], 0.004, 1, 0.5), rgb("94482a"), bone="head")
    return rig, m



# ---------------------------------------------------------------- shared tailoring

COAT = ("hips", "spine", "chest", "clavicle", "upperarm", "forearm", "thigh")


def drape(m, allow, top=1.0, amount=0.55):
    """Garment weights that hand the hem over to the two swinging cloth bones."""
    def weigh(p):
        base = m.rig.weights(p, allow)
        k = max(0.0, min(1.0, (top - p.z) / 0.30)) * amount
        if k <= 0.0:
            return base
        front = max(0.0, min(1.0, 0.5 - p.y * 5.0))
        out = {n: x * (1.0 - k) for n, x in base.items()}
        out["skirt_f"], out["skirt_b"] = k * front, k * (1.0 - front)
        return {n: x for n, x in out.items() if x > 0.02}
    return weigh


def start(b, skin, spec, hair=None, line=0.104):
    """Head, neck, ears and face. The hairline slants from the brow down behind the ear."""
    rig = Rig(b)
    m = Model(rig)
    m.skin = skin
    if hair:
        m.add(fuse(head(b), 0.0065, 5, 0.42), lambda p: hair if p.z - CHIN > max(0.056, line - p.y * 1.05) else skin, bone="head",
              cuts=[((0, 0, CHIN + line), (0, 1.05, 1)), ((0, 0, CHIN + 0.056), Z)])
    else:
        m.add(fuse(head(b), 0.0065, 5, 0.42), skin, bone="head")
    tree = face(m, spec)
    m.add(fuse([neck(b)], 0.008, 2, 0.4), skin, allow=("neck", "head", "chest"))
    for e in ears(b):
        m.add(e, skin, bone="head")
    return rig, m, tree


def arms(m, b, skin, fist, glove=None, sleeve=0.0):
    """Bare arms. Under a long `sleeve` (a fraction of the arm) there is no skin that could show through a fold."""
    under = [torso(b, 0.0, 1.35)] + [arm(b, k, 0.0, sleeve - 0.10) for k in (1, -1)] if sleeve else [torso(b, 0.0, 1.10)] + [arm(b, k) for k in (1, -1)]
    m.add(fuse(under, 0.011, 8, 0.28), skin)
    for k in (1, -1):
        m.add(fuse(hand(b, k, fist), 0.0060, 4, 0.42), glove or skin, bone="hand_" + ("l" if k > 0 else "r"))


def reach(b, t):
    """Distance from the centre line to fraction t of the arm."""
    return 0.13 * b["shoulder"] + (0.04 * b["shoulder"] + 0.52 * b["arm_len"]) * t


def coat(m, b, paint, grow=0.02, lo=1.02, hi=1.45, skirt=(), to=0.0, sleeve=None, cuff=None, band=0.03, loose=0.005, cuts=(), amount=0.55, voxel=0.0105, ratio=0.34):
    """One continuous garment: body, sleeves and skirt share a single skin, so no gaps open at the shoulder."""
    seam, end = 0.185 * b["shoulder"], reach(b, to) - band
    parts = [torso(b, grow, lo, hi)] + ([arm(b, k, grow + loose, 0.0, to) for k in (1, -1)] if to else []) + ([shell(skirt)] if skirt else [])

    def colour(p):
        x = abs(p.x)
        if to and cuff and x > end and p.z > 1.2:
            return cuff
        if to and sleeve and x > seam and p.z > 1.2:
            return sleeve
        return paint(p) if callable(paint) else paint
    lines = [((v * k, 0, 0), X) for k in (1, -1) for v, on in ((end, cuff), (seam, sleeve)) if to and on]
    m.add(fuse(parts, voxel, 5, ratio), colour, bone=drape(m, COAT, amount=amount), cuts=lines + list(cuts))


def legs(m, b, cloth, shoe, loose=0.02, top=0.28, wide=0.005):
    for k in (1, -1):
        m.add(fuse([leg(b, k, 0.012, 0.94, top - 0.10, loose)], 0.011, 8, 0.28), cloth, allow=("hips", "thigh", "shin"))
        m.add(fuse(boot(b, k, top, wide), 0.010, 5, 0.32), shoe, allow=("shin", "foot", "toe"))
    m.add(fuse([torso(b, 0.012, 0.84, 1.03)], 0.012, 5, 0.30), cloth, allow=("hips", "spine", "thigh"))


def shell(rows, seg=28):
    return tube([((0, 0.008 + y, z), rx, ry) for z, rx, ry, y in rows], X, Y, seg)


def band_at(m, b, z0, z1, grow, colour, allow=("hips", "spine"), over=False):
    m.add(fuse([torso(b, grow, z0, z1)], 0.0098, 3, 0.40), colour, allow=allow, over=over)


def crop(b, grow=0.010, z0=0.120, back=0.014, slant=0.85):
    """Hair volume. Its lower edge rises toward the brow and drops toward the nape."""
    w = b["face"]
    rows = [(0.090, 0.071, 0.090, -0.002), (0.120, 0.074, 0.095, 0.002), (0.150, 0.076, 0.098, 0.006), (0.180, 0.073, 0.094, 0.010), (0.206, 0.060, 0.078, 0.014), (0.224, 0.040, 0.052, 0.016), (0.234, 0.016, 0.020, 0.016)]
    vs, fs = tube([((0, y + back, CHIN + dz + (grow * 0.8 if dz > 0.2 else 0)), rx * w + grow, ry + grow * 0.5) for dz, rx, ry, y in rows if dz >= z0], X, Y, 28)
    out = []
    for v in vs:
        fall = max(0.0, min(1.0, (CHIN + 0.206 - v.z) / (0.206 - z0)))
        out.append(Vector((v.x, v.y, v.z - (v.y - 0.010) * (slant if v.y < 0 else 0.45) * fall)))
    return out, fs


def plait(turns, ring, wave=0.008, thick=0.012, tilt=0.30, z=0.180):
    """Two strands twisted around the crown of the head."""
    out = []
    for phase in (0.0, math.pi):
        pts = []
        for i in range(turns * 8 + 1):
            a = math.tau * i / (turns * 8)
            r = 1.0 + wave * 10.0 * math.cos(turns * a + phase)
            y = 0.014 + math.cos(a) * ring[1] * r
            pts.append(((math.sin(a) * ring[0] * r, y, CHIN + z - y * tilt + wave * math.sin(turns * a + phase)), thick))
        out.append(path(pts, 7))
    return out


def round_body(b, z, a, grow):
    """Point on the torso surface at height z and angle a (0 = left, -pi/2 = front)."""
    rows = [(0.92, 0.166, 0.122), (1.02, 0.142, 0.108), (1.10, 0.130, 0.100), (1.20, 0.150, 0.112), (1.31, 0.178, 0.124), (1.39, 0.172, 0.106), (1.46, 0.105, 0.080)]
    for (z0, x0, y0), (z1, x1, y1) in zip(rows, rows[1:]):
        if z <= z1:
            t = max(0.0, (z - z0) / (z1 - z0))
            return Vector((math.cos(a) * ((x0 + (x1 - x0) * t) * b["shoulder"] + grow), 0.008 + math.sin(a) * ((y0 + (y1 - y0) * t) * b["chest"] + grow), z))
    return Vector((0, 0, z))


def hang(p):
    """Long hair swings from two bones behind the head."""
    k = max(0.0, min(1.0, (1.66 - p.z) / 0.14))
    return {"hair1": 1.0 - k, "hair2": k} if p.z < 1.66 else {"head": 1.0}


# ---------------------------------------------------------------- the rest of the roster

def ikaro():
    """Travelling glassblower: silver crop, brow goggles, copper sleeves, smoke-violet apron."""
    b = dict(shoulder=1.00, chest=0.96, waist=0.92, hip=0.94, limb=0.94, arm_len=1.04, jaw=1.00, face=0.98, nose=1.12)
    skin, shade, silver, copper, apron, shirt = rgb("8a5638"), rgb("5d3523"), rgb("cfd3d8"), rgb("b8693a"), rgb("5d5070"), rgb("d8cdb8")
    rig, m, tree = start(b, skin, dict(iris=rgb("c98a2e"), brow=rgb("9a9ea6"), lip=rgb("5e3024"), shade=shade, stern=0.4, smile=0.004), silver)
    tufts = [path([((x, -0.066, CHIN + 0.204), 0.012), ((x + 0.008, -0.050, CHIN + 0.238), 0.016), ((x + 0.014, 0.010, CHIN + 0.250), 0.015), ((x + 0.012, 0.070, CHIN + 0.226), 0.010)], 8) for x in (-0.046, -0.022, 0.002, 0.026)]
    m.add(fuse([crop(b, 0.008)] + tufts, 0.0065, 2, 0.45), silver, bone="head")
    m.add(fuse([tube([((0, 0.006, CHIN + z), 0.082, 0.105) for z in (0.168, 0.186)], X, Y, 28)], 0.005, 2, 0.4), rgb("3a2a2a"), bone="head")
    for k in (1, -1):
        for y0, y1, r, tone in ((-0.090, -0.119, 0.027, copper), (-0.112, -0.124, 0.020, rgb("e8a24c"))):
            m.add(fuse([tube([((0.031 * k, y0, CHIN + 0.177), r, r * 0.9), ((0.031 * k, y1, CHIN + 0.177), r * 0.95, r * 0.85)], X, Z, 16)], 0.0045, 2, 0.5), tone, bone="head")
        m.add(fuse([arm(b, k, 0.014, 0.50, 0.97)], 0.009, 4, 0.36), copper, allow=("forearm", "hand"))
        for t in (0.55, 0.92):
            m.add(fuse([arm(b, k, 0.020, t, t + 0.030)], 0.007, 2, 0.36), rgb("7c4122"), allow=("forearm",))
    arms(m, b, skin, False, sleeve=0.50)
    legs(m, b, rgb("4a4038"), rgb("33271f"), 0.018, 0.27)

    def paint(p):
        bib = p.y < 0.03 and p.z < 1.38 and (p.z < 1.12 or abs(p.x) < 0.112)
        strap = p.z >= 1.38 and p.y < 0.03 and 0.070 < abs(p.x) < 0.098
        return apron if bib else rgb("8a4a28") if strap else shirt
    coat(m, b, paint, 0.020, 1.00, 1.45, to=0.50, loose=0.004, cuts=[((0, 0.03, 0), Y), ((0, 0, 1.12), Z), ((0, 0, 1.38), Z)] + [((x * k, 0, 0), X) for k in (1, -1) for x in (0.112, 0.070, 0.098)])
    m.add(fuse([shell([(1.08, 0.150, 0.122, 0), (0.92, 0.186, 0.148, 0), (0.72, 0.204, 0.164, -0.004), (0.56, 0.212, 0.172, -0.006)])], 0.0115, 5, 0.34), apron, bone=drape(m, ("hips", "thigh"), 1.02, 0.6))
    band_at(m, b, 1.03, 1.09, 0.036, rgb("8a4a28"))
    m.add(fuse([path([((-0.150, -0.080, 1.06), 0.010), ((-0.176, -0.092, 0.94), 0.010), ((-0.180, -0.094, 0.78), 0.014)], 8)], 0.007, 2, 0.4), rgb("e3c27a"), bone={"hips": 0.7, "skirt_f": 0.3})
    return rig, m


def nerin():
    """Night courier: lamp-beaded braid, short saffron and ink coat."""
    b = dict(shoulder=0.92, chest=0.94, waist=0.88, hip=1.00, limb=0.92, arm_len=0.98, jaw=0.90, face=0.96, nose=0.92)
    skin, shade, ink, saffron, hair = rgb("c98f68"), rgb("935d40"), rgb("23263a"), rgb("e39a2d"), rgb("1f1a24")
    rig, m, tree = start(b, skin, dict(iris=rgb("a8662a"), brow=hair, lip=rgb("a04a42"), shade=shade, stern=0.7, smile=0.002, eye=1.12, tilt=1.7), hair)
    fringe = [path([((x0, -0.076, CHIN + 0.212), 0.014), ((x1, -0.094, CHIN + 0.186), 0.012), ((x2, -0.088, CHIN + 0.150), 0.004)], 8) for x0, x1, x2 in ((-0.006, -0.030, -0.056), (-0.030, -0.054, -0.072), (0.018, 0.042, 0.068), (0.040, 0.060, 0.076))]
    m.add(fuse([crop(b, 0.011)] + fringe, 0.0065, 2, 0.45), hair, bone="head")
    m.add(fuse([ball((0, 0.112 + 0.010 * math.sin(i * 0.5) + min(i, 4) * 0.010, CHIN + 0.150 - i * 0.045), 0.027 - i * 0.0008, 0.024, 0.031, 9) for i in range(13)], 0.0075, 1, 0.45), hair, bone=hang, keep=True)
    for i in (3, 6, 9, 12):
        m.add(ball((0, 0.150 + 0.006 * math.sin(i), CHIN + 0.170 - i * 0.045), 0.033, 0.031, 0.014, 8), rgb("ffc766"), bone=hang, keep=True)
    arms(m, b, skin, True, rgb("2c2a38"), 0.64)
    legs(m, b, ink, rgb("6a3d22"), 0.012, 0.33)
    paint = lambda p: ink if p.z < 0.965 or p.z > 1.42 or (p.y < 0 and abs(p.x - 0.045) < 0.012) else saffron
    coat(m, b, paint, 0.018, 1.02, 1.46, [(1.12, 0.136, 0.110, 0), (1.02, 0.162, 0.130, 0), (0.91, 0.190, 0.152, 0)], to=0.64, sleeve=saffron, cuff=ink, band=0.05, loose=0.006,
         cuts=[((0, 0, 0.965), Z), ((0, 0, 1.42), Z), ((0.057, 0, 0), X), ((0.033, 0, 0), X), ((0, 0, 0), Y)])
    m.add(fuse([path([(round_body(b, z, a, 0.034), 0.013) for z, a in ((1.40, -2.3), (1.28, -1.7), (1.16, -1.0), (1.04, -0.4))], 8)], 0.007, 2, 0.4), rgb("6a3d22"), allow=("spine", "chest", "hips"))
    m.add(fuse([ball((0.158, -0.074, 0.990), 0.044, 0.034, 0.050)], 0.007, 3, 0.4), rgb("8a5530"), bone="hips", over=True)
    band_at(m, b, 1.05, 1.09, 0.038, rgb("6a3d22"))
    return rig, m


def oriel():
    """Storm surveyor: cropped white curls, quilted grey and lilac coat, constellation markings."""
    b = dict(shoulder=0.98, chest=0.98, waist=0.94, hip=0.98, limb=0.95, arm_len=1.05, jaw=0.96, face=0.97, nose=1.08)
    skin, shade, grey, lilac, white, mark = rgb("cfa27c"), rgb("99694c"), rgb("747b8c"), rgb("b3a0d0"), rgb("f0eee8"), rgb("dcd2ff")
    rig, m, tree = start(b, skin, dict(iris=rgb("5d7fb0"), brow=rgb("d6d2c8"), lip=rgb("9a5a4c"), shade=shade, stern=0.6), white)
    for k in (1, -1):
        stars = [(0.030, 0.158), (0.044, 0.150), (0.054, 0.136), (0.058, 0.108), (0.050, 0.088)]
        for x, z in stars:
            m.decal(tree, lens(x * k, CHIN + z, 0.0036, 0.0042, cols=7, rows=5), mark, 2, 0.0024)
        m.decal(tree, stroke([(x * k, CHIN + z) for x, z in stars], [0.0009] * 5), mark, 2, 0.0020)
    curls = []
    for z, r, n in ((0.120, 0.080, 14), (0.148, 0.080, 14), (0.176, 0.077, 14), (0.202, 0.064, 12), (0.222, 0.042, 8), (0.236, 0.016, 4)):
        for i in range(n):
            a = math.tau * i / n + z * 40.0
            y = 0.014 + math.cos(a) * r * 1.2
            if z > 0.108 - y * 1.05 + 0.006:
                curls.append(ball((math.sin(a) * r, y, CHIN + z), 0.018, 0.018, 0.015, 8))
    m.add(fuse(curls + [crop(b, 0.004)], 0.0065, 1, 0.42), white, bone="head")
    arms(m, b, skin, True, sleeve=0.57)
    skin_tree = m.tree()
    x0 = 0.17 * b["shoulder"] + 0.27 * b["arm_len"]
    for k in (1, -1):
        side = "l" if k > 0 else "r"
        dots = [(x0 + 0.085, 0.012), (x0 + 0.115, -0.010), (x0 + 0.150, 0.008), (x0 + 0.185, -0.006), (x0 + 0.215, 0.006)]
        for x, y in dots:
            m.decal(skin_tree, [[Vector((p.x, p.z, 1.40)) for p in r] for r in lens(x * k, y, 0.0054, 0.0054, cols=7, rows=5)], mark, 2, 0.0024, direction=-Z, bone="forearm_" + side)
        m.decal(skin_tree, [[p + Z * 1.40 for p in r] for r in stroke([(x * k, y) for x, y in dots], [0.0012] * 5, X, Y)], mark, 2, 0.0020, direction=-Z, bone="forearm_" + side)
    legs(m, b, rgb("3f4354"), rgb("8d7cae"), 0.016, 0.31)
    paint = lambda p: lilac if p.z > 1.425 or (p.z * 14.0) % 1.0 < 0.10 or (p.y < 0 and abs(p.x + 0.04) < 0.012) else grey
    coat(m, b, paint, 0.024, 1.02, 1.46, [(1.10, 0.146, 0.118, 0), (0.94, 0.190, 0.150, 0.004), (0.76, 0.220, 0.176, 0.010), (0.62, 0.236, 0.194, 0.016)], to=0.57, sleeve=grey, cuff=lilac, band=0.045,
         cuts=[((0, 0, (n + d) / 14.0), Z) for n in range(9, 21) for d in (0.0, 0.10)] + [((0, 0, 1.425), Z), ((-0.028, 0, 0), X), ((-0.052, 0, 0), X), ((0, 0, 0), Y)])
    m.add(fuse([shell([(1.40, 0.092, 0.090, 0.0), (1.46, 0.086, 0.086, 0.004), (1.51, 0.080, 0.080, 0.008)])], 0.008, 3, 0.4), lilac, allow=("neck", "chest"))
    band_at(m, b, 1.04, 1.09, 0.040, rgb("4a3f66"))
    return rig, m


def castor():
    """Canal magistrate: broad plum greatcoat, brass collar, chalk-lined gloves, iron sideburns."""
    b = dict(shoulder=1.16, chest=1.14, waist=1.16, hip=1.06, limb=1.06, arm_len=1.02, jaw=1.12, face=1.05, nose=1.18)
    skin, shade, plum, brass, hair = rgb("d9ab8a"), rgb("a06f55"), rgb("4b2844"), rgb("c79a45"), rgb("4c4a52")
    rig, m, tree = start(b, skin, dict(iris=rgb("6b5a3a"), brow=hair, lip=rgb("8a4c42"), shade=shade, stern=1.5, eye=0.94), hair, 0.112)
    combed = [path([((d, -0.062, CHIN + 0.212), 0.013), ((d * 1.3, 0.000, CHIN + 0.244), 0.018), ((d * 1.2, 0.090, CHIN + 0.200), 0.013)], 8) for d in (-0.042, -0.020, 0.002, 0.024, 0.044)]
    m.add(fuse([crop(b, 0.006)] + combed, 0.0065, 2, 0.45), hair, bone="head")
    for k in (1, -1):
        m.add(fuse([path([((0.080 * k, -0.016, CHIN + 0.140), 0.010), ((0.080 * k, -0.034, CHIN + 0.090), 0.014), ((0.068 * k, -0.056, CHIN + 0.050), 0.012), ((0.052 * k, -0.070, CHIN + 0.036), 0.004)], 8)], 0.0055, 2, 0.5), hair, bone="head")
    arms(m, b, skin, True, rgb("ddd8cc"), 0.93)
    legs(m, b, rgb("2f2a34"), rgb("241d22"), 0.010, 0.35)
    paint = lambda p: rgb("6d3f5e") if p.y < 0 and p.z > 1.10 and abs(abs(p.x) - 0.030 - (p.z - 1.10) * 0.24) < 0.014 else plum
    coat(m, b, paint, 0.026, 1.02, 1.45, [(1.10, 0.176, 0.140, 0), (0.92, 0.220, 0.168, 0.004), (0.66, 0.256, 0.200, 0.010), (0.44, 0.274, 0.218, 0.016)], to=0.93, cuff=brass, band=0.035,
         cuts=[((0, 0, 0), Y), ((0, 0, 1.10), Z)] + [((k * (0.030 + d), 0, 1.10), (1, 0, -0.24 * k)) for k in (1, -1) for d in (0.014, -0.014)])
    for x in (0.066, -0.066):
        for z in (1.22, 1.13):
            m.add(ball(round_body(b, z, -math.pi / 2 + x * 5.0, 0.030), 0.013, 0.010, 0.013, 8), brass, allow=("spine", "chest"))
    m.add(fuse([shell([(1.40, 0.108, 0.098, 0.004), (1.47, 0.092, 0.090, 0.008), (1.52, 0.090, 0.088, 0.012)])], 0.008, 2, 0.4), brass, allow=("neck", "chest"))
    m.add(fuse([shell([(1.35, 0.244, 0.150, 0.006), (1.41, 0.206, 0.132, 0.006), (1.45, 0.130, 0.106, 0.006)])], 0.010, 4, 0.38), rgb("5c3454"), allow=("chest", "clavicle", "upperarm"))
    band_at(m, b, 1.03, 1.08, 0.046, rgb("2a2026"))
    m.add(ball((0, -0.168, 1.055), 0.030, 0.012, 0.026, 9), brass, bone="hips")
    return rig, m


def mirelle():
    """Bell founder: slate and coral half-cape, ripple markings on throat and arms."""
    b = dict(shoulder=0.95, chest=0.98, waist=0.90, hip=1.04, limb=0.96, arm_len=1.00, jaw=0.92, face=0.97, nose=0.98)
    skin, shade, slate, coral, hair, mark = rgb("6b4230"), rgb("462618"), rgb("4a5868"), rgb("e27c66"), rgb("17151c"), rgb("d6c6ff")
    rig, m, tree = start(b, skin, dict(iris=rgb("8c6f3a"), brow=hair, lip=rgb("4e2420"), shade=shade, stern=0.1, smile=0.002, eye=1.05, tilt=1.2), hair)
    bob = [crop(b, 0.013)] + [path([((x, y, CHIN + 0.170), 0.022), ((x * 1.08, y + 0.006, CHIN + 0.100), 0.023), ((x * 1.02, y - 0.004, CHIN + end), 0.012)], 8) for x, y, end in ((0.074, 0.006, 0.030), (0.070, 0.045, 0.024), (0.044, 0.082, 0.022), (0.0, 0.092, 0.022), (-0.044, 0.082, 0.036), (-0.070, 0.045, 0.066), (-0.074, 0.010, 0.092))]
    m.add(fuse(bob, 0.007, 2, 0.45), hair, bone="head")
    m.add(fuse([path([((0.026, -0.080, CHIN + 0.212), 0.010), ((0.060, -0.072, CHIN + 0.182), 0.013), ((0.084, -0.032, CHIN + 0.120), 0.011), ((0.084, -0.010, CHIN + 0.046), 0.004)], 8)], 0.0055, 1, 0.5), rgb("c9c6d2"), bone="head")
    arms(m, b, skin, False)
    skin_tree = m.tree()
    for i in range(3):
        rows = stroke([(math.sin(a) * (0.016 + i * 0.011), 1.482 - math.cos(a) * (0.016 + i * 0.011)) for a in [-1.1 + 2.2 * j / 6 for j in range(7)]], [0.0008, 0.0018, 0.0022, 0.0024, 0.0022, 0.0018, 0.0008], X, Z, 2)
        m.decal(skin_tree, rows, mark, 2, 0.0026, bone="neck")
    x0 = 0.17 * b["shoulder"] + 0.27 * b["arm_len"]
    for k in (1, -1):
        for i in range(5):
            r = 0.014 + i * 0.013
            pts = [((x0 + 0.225 - math.cos(a) * r * 2.4) * k, math.sin(a) * min(r, 0.030)) for a in [-1.0 + 2.0 * j / 6 for j in range(7)]]
            m.decal(skin_tree, [[p + Z * 1.40 for p in q] for q in stroke(pts, [0.0008, 0.0020, 0.0026, 0.0028, 0.0026, 0.0020, 0.0008], X, Y, 2)], mark, 2, 0.0026, direction=-Z, bone="forearm_" + ("l" if k > 0 else "r"))
    legs(m, b, rgb("30333f"), rgb("6d4636"), 0.030, 0.25)
    paint = lambda p: coral if p.z > 1.385 or p.z < 0.815 else slate
    coat(m, b, paint, 0.016, 1.02, 1.43, [(1.10, 0.134, 0.110, 0), (0.96, 0.178, 0.142, 0), (0.78, 0.216, 0.176, 0)], to=0.20, sleeve=slate, cuts=[((0, 0, 1.385), Z), ((0, 0, 0.815), Z)])

    def cape_weights(p):
        k = max(0.0, min(1.0, (1.40 - p.z) / 0.22)) * 0.75
        base = rig.weights(p, ("chest", "clavicle_l", "upperarm_l"))
        out = {n: x * (1.0 - k) for n, x in base.items()}
        out["cape"] = k
        return out
    cape = tube([((0.100, 0.012, 1.462), 0.050, 0.060), ((0.150, 0.014, 1.446), 0.110, 0.104), ((0.176, 0.020, 1.380), 0.146, 0.136), ((0.190, 0.026, 1.270), 0.160, 0.152), ((0.196, 0.034, 1.150), 0.170, 0.166), ((0.198, 0.040, 1.040), 0.178, 0.178)], X, Y, 26)
    m.add(fuse([cape], 0.0105, 4, 0.36), lambda p: slate if p.z < 1.085 else coral, bone=cape_weights, cuts=[((0, 0, 1.085), Z)])
    m.add(ball((0.050, -0.104, 1.432), 0.021, 0.012, 0.021, 9), rgb("d9b45a"), bone="chest")
    band_at(m, b, 1.03, 1.10, 0.030, rgb("7e3b36"))
    return rig, m


def bram():
    """Lighthouse keeper: enormous frame, mustard oilskin, rope harness, braided beard, watch cap."""
    b = dict(shoulder=1.26, chest=1.28, waist=1.36, hip=1.20, limb=1.24, arm_len=1.04, jaw=1.20, face=1.08, nose=1.30)
    skin, shade, oil, navy, rope, hair = rgb("5b3a2b"), rgb("3a2118"), rgb("c99a2c"), rgb("26324a"), rgb("d9c49a"), rgb("2a201e")
    rig, m, tree = start(b, skin, dict(iris=rgb("4a3a2a"), brow=hair, lip=rgb("4a2620"), shade=shade, stern=0.3, smile=0.003, eye=0.94), hair)
    m.add(fuse([crop(b, 0.018, 0.150, 0.006, 0.0)], 0.007, 3, 0.45), navy, bone="head")
    m.add(fuse([tube([((0, 0.008, CHIN + z), 0.105, 0.122) for z in (0.146, 0.180)], X, Y, 28)], 0.007, 3, 0.4), rgb("35456a"), bone="head")
    beard = [ball((0, -0.048, CHIN + 0.012), 0.060, 0.050, 0.044)] + [ball((0.050 * k, -0.040, CHIN + z), 0.032, 0.040, 0.040) for k in (1, -1) for z in (0.036, 0.072)]
    for x in (-0.034, 0.0, 0.034):
        beard += [ball((x * 1.1, -0.084 - i * 0.004, CHIN - 0.030 - i * 0.026), 0.017 - i * 0.0016, 0.015, 0.018, 8) for i in range(6)]
    m.add(fuse(beard, 0.0065, 1, 0.45), hair, bone="head")
    m.add(fuse([path([((0.0, -0.108, CHIN + 0.068), 0.011), ((0.026 * k, -0.103, CHIN + 0.064), 0.013), ((0.054 * k, -0.080, CHIN + 0.050), 0.010)], 8) for k in (1, -1)], 0.0055, 1, 0.5), hair, bone="head")
    arms(m, b, skin, True, sleeve=0.66)
    legs(m, b, navy, rgb("2b2623"), 0.022, 0.37)
    paint = lambda p: navy if p.y < 0 and abs(p.x) < 0.030 + max(0, p.z - 1.24) * 0.3 else oil
    coat(m, b, paint, 0.024, 1.02, 1.45, [(1.10, 0.194, 0.156, 0), (0.94, 0.238, 0.188, 0), (0.72, 0.270, 0.214, 0)], to=0.66, sleeve=oil, cuff=rgb("a87c1e"), band=0.05,
         cuts=[((0.030 * k, 0, 1.24), (1, 0, 0)) for k in (1, -1)] + [((0.030 * k, 0, 1.24), (1, 0, -0.3 * k)) for k in (1, -1)] + [((0, 0, 0), Y), ((0, 0, 1.24), Z)])
    for sgn in (1, -1):
        pts = [(round_body(b, 1.24 + 0.17 * math.cos(a) * sgn, a - math.pi / 2, 0.036), 0.013) for a in [math.tau * i / 26 for i in range(27)]]
        m.add(fuse([path(pts, 8)], 0.008, 1, 0.42), rope, allow=("spine", "chest"))
    for i in range(3):
        m.add(fuse([path([(round_body(b, 1.03 + i * 0.026, a, 0.050), 0.013) for a in [math.tau * j / 26 for j in range(27)]], 8)], 0.008, 1, 0.42), rope, allow=("hips", "spine"))
    m.add(fuse([path([((0.10, -0.196, 1.04), 0.012), ((0.13, -0.214, 0.92), 0.012), ((0.12, -0.220, 0.80), 0.018)], 8)], 0.007, 1, 0.42), rope, bone={"hips": 0.4, "skirt_f": 0.6})
    return rig, m


def hesta():
    """Quarry mistress: very tall, rust and bone leathers, plaited crown, stone-dust stripe."""
    b = dict(shoulder=1.12, chest=1.06, waist=0.98, hip=1.06, limb=1.06, arm_len=1.08, jaw=1.06, face=1.00, nose=1.10)
    skin, shade, rust, bone_c, hair = rgb("d8a98a"), rgb("a2705a"), rgb("9a4a2c"), rgb("e6dcc6"), rgb("b98a4e")
    rig, m, tree = start(b, skin, dict(iris=rgb("6c7a4a"), brow=rgb("86602f"), lip=rgb("9a5044"), shade=shade, stern=1.3), hair)
    m.decal(tree, stroke([(-0.060, CHIN + 0.098), (-0.020, CHIN + 0.101), (0.020, CHIN + 0.101), (0.060, CHIN + 0.098)], [0.0014, 0.0046, 0.0046, 0.0014]), bone_c, 0, 0.0018)
    m.add(fuse([crop(b, 0.007)] + plait(9, (0.083, 0.100), 0.007, 0.0125), 0.0060, 1, 0.45), hair, bone="head")
    arms(m, b, skin, True)
    paint = lambda p: bone_c if (p.y < 0 and abs(p.x) < 0.052) or p.z > 1.415 else rust
    coat(m, b, paint, 0.018, 1.02, 1.45, to=0.24, sleeve=rust, loose=0.002, cuts=[((0.052 * k, 0, 0), X) for k in (1, -1)] + [((0, 0, 0), Y), ((0, 0, 1.415), Z)])
    for k in (1, -1):
        m.add(fuse([ball((0.186 * b["shoulder"] * k, 0.004, 1.424), 0.100, 0.098, 0.064, 14)], 0.009, 3, 0.5), lambda p: bone_c if p.z < 1.412 else rust, allow=("clavicle", "upperarm"), cuts=[((0, 0, 1.412), Z)])
        m.add(fuse([arm(b, k, 0.014, 0.56, 0.96)], 0.009, 3, 0.36), rust, allow=("forearm", "hand"))
        for t in (0.60, 0.88):
            m.add(fuse([arm(b, k, 0.019, t, t + 0.026)], 0.007, 2, 0.36), bone_c, allow=("forearm",))
    legs(m, b, rgb("5a4a42"), rgb("6e3522"), 0.016, 0.39)
    for y, length, half, tone, swing in ((-1, 0.44, 0.086, rust, "skirt_f"), (1, 0.44, 0.092, rust, "skirt_b")):
        flat = [((0, 0.008 + y * (0.130 + 0.05 * t), 1.06 - length * t), half + 0.016 * t, 0.014) for t in (0.0, 0.3, 0.6, 1.0)]
        m.add(fuse([tube(flat, X, Y, 16)], 0.008, 2, 0.36), lambda p, c=tone: bone_c if p.z < 0.665 else c, bone=lambda p, w=swing: {"hips": 1.0 - min(1.0, max(0.0, (1.02 - p.z) / 0.3)) * 0.9, w: min(1.0, max(0.0, (1.02 - p.z) / 0.3)) * 0.9}, cuts=[((0, 0, 0.665), Z)], over=True)
    for k in (1, -1):
        flat = [((k * (0.176 + 0.03 * t), 0.008, 1.05 - 0.27 * t), 0.014, 0.088 - 0.012 * t) for t in (0.0, 0.35, 0.7, 1.0)]
        m.add(fuse([tube(flat, X, Y, 16)], 0.008, 2, 0.36), bone_c, allow=("hips", "thigh"), over=True)
    band_at(m, b, 1.02, 1.10, 0.034, rgb("3f2a22"), over=True)
    return rig, m


def aldous():
    """Retired kiln master: bald, great grey moustache, indigo wrap and ash shawl."""
    b = dict(shoulder=1.02, chest=1.08, waist=1.20, hip=1.02, limb=0.98, arm_len=0.98, jaw=1.10, face=1.04, nose=1.34)
    skin, shade, indigo, ash, grey = rgb("e2b596"), rgb("b07f66"), rgb("2f3a6b"), rgb("b9b2a6"), rgb("c4c2c0")
    rig, m, tree = start(b, skin, dict(iris=rgb("4a6a7a"), brow=grey, lip=rgb("a86a5c"), shade=shade, stern=-0.4, smile=0.003, eye=0.92))
    m.add(fuse([path([((0.0, -0.110, CHIN + 0.070), 0.013), ((0.026 * k, -0.110, CHIN + 0.062), 0.017), ((0.056 * k, -0.088, CHIN + 0.040), 0.015), ((0.078 * k, -0.072, CHIN + 0.010), 0.010), ((0.090 * k, -0.074, CHIN - 0.022), 0.003)], 10) for k in (1, -1)], 0.0055, 2, 0.5), grey, bone="head")
    for k in (1, -1):
        m.add(fuse([path([((0.016 * k, -0.098, CHIN + 0.140), 0.005), ((0.034 * k, -0.096, CHIN + 0.146), 0.008), ((0.054 * k, -0.078, CHIN + 0.140), 0.004)], 8)], 0.004, 1, 0.5), grey, bone="head")
    for z in (0.172, 0.188):
        m.decal(tree, stroke([(-0.030, CHIN + z), (0.0, CHIN + z + 0.003), (0.030, CHIN + z)], [0.0004, 0.0008, 0.0004]), shade, 0, 0.0020)
    arms(m, b, skin, False, sleeve=0.72)
    legs(m, b, rgb("3a3640"), rgb("3a2c28"), 0.020, 0.23)
    paint = lambda p: ash if p.y < 0.03 and p.z > 1.08 and abs(p.x + 0.050 - (0.165 - (p.z - 1.06) * 0.44)) < 0.014 else rgb("26305c") if p.z < 0.45 else indigo
    coat(m, b, paint, 0.022, 1.02, 1.45, [(1.10, 0.168, 0.140, 0), (0.92, 0.206, 0.166, 0), (0.66, 0.234, 0.190, 0.004), (0.38, 0.252, 0.208, 0.008)], to=0.72, sleeve=indigo, cuff=ash, band=0.04, loose=0.016,
         cuts=[((0.115 + d, 0, 1.06), (1, 0, 0.44)) for d in (0.014, -0.014)] + [((0, 0.03, 0), Y), ((0, 0, 1.08), Z), ((0, 0, 0.45), Z)])
    m.add(fuse([shell([(1.21, 0.252, 0.182, 0.006), (1.30, 0.258, 0.176, 0.006), (1.39, 0.226, 0.146, 0.006), (1.45, 0.140, 0.112, 0.010), (1.50, 0.094, 0.092, 0.012)])], 0.0105, 5, 0.36), lambda p: rgb("8f887e") if p.z < 1.245 else ash,
          bone=lambda p: rig.weights(p, ("chest", "clavicle", "upperarm", "spine")), cuts=[((0, 0, 1.245), Z)])
    band_at(m, b, 1.02, 1.10, 0.038, rgb("7a3f2c"))
    return rig, m


FIGHTERS = {"juno": juno, "corin": corin, "ikaro": ikaro, "nerin": nerin, "oriel": oriel, "castor": castor,
            "mirelle": mirelle, "bram": bram, "hesta": hesta, "aldous": aldous}


# ---------------------------------------------------------------- weapons (along +Z, grip end at the origin)

def turned(rows, seg=14):
    return tube([((0, 0, z), r, r) for z, r in rows], X, Y, seg)


def reel_staff():
    """Kite-reel staff: ash pole, a drum of line near the top, folded paper vanes at the tip."""
    m = Model(None)
    wood, brass, line, paper, plum = rgb("a87446"), rgb("c79a45"), rgb("efe6d2"), rgb("1f8a92"), rgb("5b3b6e")
    m.add(turned([(0.0, 0.012), (0.02, 0.017), (0.80, 0.0165), (1.56, 0.014), (1.60, 0.006)]), wood, bone="staff")
    for z in (0.03, 1.10, 1.36):
        m.add(turned([(z, 0.021), (z + 0.03, 0.021)]), brass, bone="staff")
    for z in (0.42, 0.98):
        m.add(turned([(z, 0.0195), (z + 0.16, 0.0195)]), plum, bone="staff")
    for z0, z1, r, c in ((1.150, 1.166, 0.074, wood), (1.166, 1.294, 0.050, line), (1.294, 1.310, 0.074, wood)):
        m.add(turned([(z0, r), (z1, r)], 20), c, bone="reel")
    for i in range(4):
        a = math.tau * i / 4
        d, n = Vector((math.cos(a), math.sin(a), 0)), Vector((-math.sin(a), math.cos(a), 0))
        vs = [d * 0.012 + Z * 1.42, d * 0.115 + Z * 1.49, d * 0.040 + Z * 1.64, d * 0.012 + Z * 1.58]
        vs = [v + n * 0.004 for v in vs] + [v - n * 0.004 for v in vs]
        m.add((vs, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]), paper if i % 2 else line, bone="staff")
    return m


def vane_staff():
    """Weathervane staff: dark pole, brass arrow and crescent, three spinning cups."""
    m = Model(None)
    wood, brass, steel, lilac = rgb("4c4152"), rgb("c9a04c"), rgb("aab2c4"), rgb("b3a0d0")
    m.add(turned([(0.0, 0.010), (0.03, 0.017), (0.80, 0.0165), (1.62, 0.013), (1.66, 0.004)]), wood, bone="staff")
    for z in (0.05, 1.20, 1.52):
        m.add(turned([(z, 0.021), (z + 0.03, 0.021)]), brass, bone="staff")
    for z in (0.42, 0.98):
        m.add(turned([(z, 0.0195), (z + 0.16, 0.0195)]), lilac, bone="staff")
    m.add(path([((-0.150, 0, 1.44), 0.008), ((0.130, 0, 1.44), 0.008)], 8), brass, bone="staff")
    for pts in ([(0.120, 1.40), (0.205, 1.44), (0.120, 1.48)], [(-0.205, 1.385), (-0.130, 1.44), (-0.205, 1.495), (-0.150, 1.44)]):
        n = len(pts)
        vs = [Vector((x, 0.005, z)) for x, z in pts] + [Vector((x, -0.005, z)) for x, z in pts]
        m.add((vs, [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]), brass, bone="staff")
    for i in range(3):
        a = math.tau * i / 3
        d = Vector((math.cos(a), math.sin(a), 0))
        m.add(path([(Z * 1.27, 0.005), (d * 0.090 + Z * 1.27, 0.005)], 6), steel, bone="reel")
        m.add(ball(d * 0.100 + Z * 1.27, 0.024, 0.024, 0.022, 8), steel, bone="reel")
    return m


def slat():
    """One bronze blade of a folding buckler. Seven of them fan out from the hub into a round guard."""
    m = Model(None)
    bronze, edge, hub = rgb("b07a3c"), rgb("e3b566"), rgb("6d4a28")
    pts = [(-0.030, -0.02), (-0.072, 0.13), (-0.090, 0.205), (0.0, 0.245), (0.090, 0.205), (0.072, 0.13), (0.030, -0.02)]
    n = len(pts)
    vs = [Vector((x, 0.004 + 0.022 * (1 - (z / 0.245) ** 2), z)) for x, z in pts] + [Vector((x, -0.004 + 0.022 * (1 - (z / 0.245) ** 2), z)) for x, z in pts]
    m.add((vs, [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, i + n, (i + 1) % n + n, (i + 1) % n) for i in range(n)]), bronze, bone="staff")
    m.add(path([((-0.086, 0.012, 0.204), 0.006), ((0.0, 0.010, 0.241), 0.006), ((0.086, 0.012, 0.204), 0.006)], 6), edge, bone="staff")
    m.add(path([((0, 0.030, 0.0), 0.005), ((0, 0.016, 0.205), 0.004)], 6), edge, bone="staff")
    m.add(ball((0, 0.026, 0), 0.030, 0.014, 0.030, 9), hub, bone="staff")
    return m


WEAPONS = {"reel_staff": reel_staff, "vane_staff": vane_staff, "slat": slat}


def export_weapon(name, out_dir):
    """Static meshes, one object per moving part."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = WEAPONS[name]()
    material = bpy.data.materials.new("body")
    owner = [next(iter(w)) for w in m.w]
    for part in sorted(set(owner)):
        ids = [i for i, o in enumerate(owner) if o == part]
        where = {v: n for n, v in enumerate(ids)}
        faces = [(f, c) for f, c in zip(m.f, m.c) if f[0] in where]
        me = bpy.data.meshes.new(part)
        me.from_pydata([m.v[i] for i in ids], [], [tuple(where[i] for i in f) for f, _ in faces])
        me.materials.append(material)
        col = me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
        for poly, (_, c) in zip(me.polygons, faces):
            for i in poly.loop_indices:
                col.data[i].color_srgb = c
        me.color_attributes.active_color = col
        ob = bpy.data.objects.new(part, me)
        bpy.context.collection.objects.link(ob)
    save(os.path.join(out_dir, name + ".glb"))
    print("BUILT %s verts=%d" % (name, len(m.v)))


# ---------------------------------------------------------------- export

def save(path_out):
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    want = dict(export_format="GLB", export_yup=True, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    bpy.ops.export_scene.gltf(filepath=path_out, **{k: v for k, v in want.items() if k in known})


def export(name, out_dir):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rig, m = FIGHTERS[name]()
    arm_data = bpy.data.armatures.new("rig")
    arm_ob = bpy.data.objects.new(name + "_rig", arm_data)
    bpy.context.collection.objects.link(arm_ob)
    bpy.context.view_layer.objects.active = arm_ob
    bpy.ops.object.mode_set(mode="EDIT")
    for n, (h, t, parent) in rig.j.items():
        e = arm_data.edit_bones.new(n)
        e.head, e.tail = h, t
        if parent:
            e.parent = arm_data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    me = bpy.data.meshes.new(name)
    me.from_pydata(m.v, [], m.f)
    for mat in ("body", "eye", "mark"):
        me.materials.append(bpy.data.materials.new(mat))
    me.polygons.foreach_set("material_index", m.m)
    me.polygons.foreach_set("use_smooth", [True] * len(m.f))
    col = me.color_attributes.new(name="Col", type="BYTE_COLOR", domain="CORNER")
    for poly, c, keep in zip(me.polygons, m.c, m.k):
        c = c[:3] + (keep,)
        for i in poly.loop_indices:
            col.data[i].color_srgb = c
    me.color_attributes.active_color = col
    ob = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(ob)
    groups = {n: ob.vertex_groups.new(name=n) for n in rig.j}
    for i, w in enumerate(m.w):
        for n, x in w.items():
            groups[n].add([i], x, "REPLACE")
    ob.parent = arm_ob
    ob.modifiers.new("rig", "ARMATURE").object = arm_ob
    me.update()
    me.normals_split_custom_set_from_vertices([n if n else v.normal for n, v in zip(m.n, me.vertices)])
    path_out = os.path.join(out_dir, name + ".glb")
    save(path_out)
    tris = sum(len(f) - 2 for f in m.f)
    print("BUILT %s verts=%d tris=%d size=%dKB" % (name, len(m.v), tris, os.path.getsize(path_out) // 1024))


if __name__ == "__main__":
    out = sys.argv[1]
    for item in sys.argv[2:] or [*FIGHTERS, *WEAPONS]:
        (export_weapon if item in WEAPONS else export)(item, out)
