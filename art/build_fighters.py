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
                    if n not in ("root", "hair1", "hair2")}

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


def fuse(shapes, voxel, smooth=6, ratio=0.3):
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
    m = ob.modifiers.new("thin", "DECIMATE")
    m.ratio = ratio
    dg = bpy.context.evaluated_depsgraph_get()
    out = bpy.data.meshes.new_from_object(ob.evaluated_get(dg), depsgraph=dg)
    res = [v.co.copy() for v in out.vertices], [tuple(p.vertices) for p in out.polygons]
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

    def add(self, shape, colour, allow=None, bone=None, mat=0, cuts=()):
        vs, fs = slice_mesh(shape, cuts) if cuts else shape
        o = len(self.v)
        for p in vs:
            self.v.append(p)
            self.w.append(dict(bone) if isinstance(bone, dict) else {bone: 1.0} if bone else self.rig.weights(p, allow))
        for f in fs:
            self.f.append(tuple(i + o for i in f))
            self.m.append(mat)
            mid = sum((vs[i] for i in f), Vector()) / len(f)
            self.c.append(colour(mid) if callable(colour) else colour)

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
    return tube([((0, 0.008, z), rx + grow, ry + grow) for z, rx, ry in rows if lo <= z <= hi], X, Y, 24)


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
    for z, rad, y in prof:
        if z1 <= z <= z0:
            puff = loose * math.sin(max(0.0, min(1.0, (0.94 - z) / 0.62)) * math.pi)
            rings.append(((h, y, z), rad * r + grow + puff, rad * r * 1.04 + grow + puff))
    return tube(rings, X, Y, 18)


def boot(b, k, top=0.30):
    h, r = 0.095 * b["hip"] * k, b["limb"]
    g = 0.017
    shaft = tube([((h, 0.012, top), 0.058 * r + g, 0.062 * r + g), ((h, 0.014, top - 0.03), 0.056 * r + g, 0.060 * r + g),
                  ((h, 0.018, 0.14), 0.042 * r + 0.008, 0.046 * r + 0.008), ((h, 0.02, 0.06), 0.044, 0.052)], X, Y, 18)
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
    skin_parts = [torso(b, 0.0, 1.10)] + [arm(b, k) for k in (1, -1)]
    m.add(fuse(skin_parts, 0.011, 8, 0.30), skin)
    for k in (1, -1):
        m.add(fuse(hand(b, k, True), 0.0060, 4, 0.45), tape, bone="hand_" + ("l" if k > 0 else "r"))
        m.add(fuse([arm(b, k, 0.0045, 0.70, 0.985)], 0.008, 3, 0.4), tape, allow=("forearm", "hand"))
        for t in (0.74, 0.82, 0.90):
            m.add(fuse([arm(b, k, 0.0070, t, t + 0.022)], 0.006, 2, 0.4), rgb("cfc4b2"), allow=("forearm",))
        m.add(fuse(boot(b, k, 0.27), 0.010, 5, 0.35), rgb("4b2c28"), allow=("shin", "foot", "toe"))
        m.add(fuse([boot(b, k, 0.285)[0]], 0.009, 2, 0.35), lambda p: trim if p.z > 0.245 else rgb("4b2c28"), allow=("shin", "foot"), cuts=[((0, 0, 0.245), Z)])
    for k in (1, -1):
        m.add(fuse([leg(b, k, 0.012, 0.94, 0.14, 0.020)], 0.011, 8, 0.32), coal, allow=("hips", "thigh", "shin"))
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
              rgb("c08a3a"), bone={"hips": 0.6, "thigh_l": 0.4})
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
        m.add(fuse(hand(b, k, False), 0.0060, 4, 0.45), skin, bone="hand_" + side)
        m.add(fuse([arm(b, k, 0.020, 0.0, 0.52)], 0.010, 5, 0.40), lambda p: cream if abs(p.x) > x0 - 0.020 else teal, allow=("clavicle", "upperarm", "forearm"), cuts=[(((x0 - 0.020) * k, 0, 0), X)])
        m.add(fuse(boot(b, k, 0.29), 0.010, 5, 0.35), plum, allow=("shin", "foot", "toe"))
    for k in (1, -1):
        m.add(fuse([leg(b, k, 0.018, 0.94, 0.14, 0.034)], 0.011, 8, 0.32), cream, allow=("hips", "thigh", "shin"))
    m.add(fuse([torso(b, 0.012, 0.84, 1.03)], 0.012, 5, 0.32), cream, allow=("hips", "spine", "thigh"))

    def jacket(p):
        if p.y < 0.0 and abs(p.x) < 0.014 + max(0.0, p.z - 1.20) * 0.24:
            return cream
        return plum if p.z < 0.80 else teal

    skirt = tube([((0, 0.008, z), rx, ry) for z, rx, ry in ((1.10, 0.150, 0.118), (1.00, 0.168, 0.132), (0.90, 0.196, 0.154), (0.80, 0.218, 0.172), (0.765, 0.222, 0.176))], X, Y, 30)
    m.add(fuse([torso(b, 0.018, 1.02, 1.45), skirt], 0.011, 5, 0.40), jacket, allow=("hips", "spine", "chest", "clavicle", "thigh"),
          cuts=[((0.014 * k, 0, 1.20), (1, 0, 0)) for k in (1, -1)] + [((0.014 * k, 0, 1.20), (1, 0, -0.24 * k)) for k in (1, -1)] + [((0, 0, 1.20), Z), ((0, 0, 0.80), Z), ((0, 0, 0), Y)])
    m.add(fuse([tube([((0, 0.008, 1.40), 0.088, 0.086), ((0, 0.010, 1.455), 0.082, 0.082), ((0, 0.014, 1.495), 0.074, 0.076)], X, Y, 24)], 0.008, 3, 0.4), cream, allow=("neck", "chest"))
    m.add(fuse([torso(b, 0.040, 1.02, 1.11)], 0.010, 3, 0.40), plum, allow=("hips", "spine"))
    m.add(fuse([ball((-0.135, -0.075, 1.010), 0.036, 0.028, 0.044)], 0.007, 3, 0.4), rgb("8a5a34"), bone="hips")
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


FIGHTERS = {"juno": juno, "corin": corin}


# ---------------------------------------------------------------- export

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
    for poly, c in zip(me.polygons, m.c):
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
    path_out = os.path.join(out_dir, name + ".glb")
    known = bpy.ops.export_scene.gltf.get_rna_type().properties.keys()
    want = dict(export_format="GLB", export_yup=True, export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
    bpy.ops.export_scene.gltf(filepath=path_out, **{k: v for k, v in want.items() if k in known})
    tris = sum(len(f) - 2 for f in m.f)
    print("BUILT %s verts=%d tris=%d size=%dKB" % (name, len(m.v), tris, os.path.getsize(path_out) // 1024))


if __name__ == "__main__":
    out = sys.argv[1]
    for fighter in sys.argv[2:] or FIGHTERS:
        export(fighter, out)
