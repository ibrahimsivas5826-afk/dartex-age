"""Dartex Age: gerçekçi oranlı insan ve at modelleri (eklemli, yuvarlak hatlı).

Her birim 2 satır x 14 kare: üst satır kameraya dönük, alt satır sırtı dönük.
Kareler: 0 bekleme, 1-8 yürüyüş, 9-13 saldırı/çalışma.
Kullanım: python3 humans3d.py <çıktı> [birim ...]
"""
import bpy, bmesh, math, sys, os, json
from mathutils import Vector, Matrix, Quaternion
import importlib.util
here = os.path.dirname(os.path.abspath(__file__))
_argv = sys.argv
sys.argv = [_argv[0], '/tmp/_u3dummy']
spec = importlib.util.spec_from_file_location('u3', os.path.join(here, 'units3d.py'))
u3 = importlib.util.module_from_spec(spec)
spec.loader.exec_module(u3)
sys.argv = _argv
b3 = u3.b3
OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/blend/humans'
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)
PX = 68
u3.PX = PX
NF = 14
YAWS = [math.radians(-50), math.radians(48)]
V = Vector
sin, cos, pi, rad = math.sin, math.cos, math.pi, math.radians


# ------------------------------------------------------------- malzemeler
def fabric(name, col, col2=None, rough=0.9, scale=26, bump=0.25, metal=0.0):
    m = bpy.data.materials.get(name)
    if m:
        return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bs = nt.nodes['Principled BSDF']
    bs.inputs['Roughness'].default_value = rough
    bs.inputs['Metallic'].default_value = metal
    col2 = col2 or tuple(v * 0.74 for v in col)
    tc = nt.nodes.new('ShaderNodeTexCoord')
    ns = nt.nodes.new('ShaderNodeTexNoise')
    ns.inputs['Scale'].default_value = scale * 0.35
    ns.inputs['Detail'].default_value = 5
    rp = nt.nodes.new('ShaderNodeValToRGB')
    rp.color_ramp.elements[0].position = 0.3
    rp.color_ramp.elements[1].position = 0.7
    rp.color_ramp.elements[0].color = (*col2, 1)
    rp.color_ramp.elements[1].color = (*col, 1)
    nt.links.new(tc.outputs['Object'], ns.inputs['Vector'])
    nt.links.new(ns.outputs['Fac'], rp.inputs['Fac'])
    nt.links.new(rp.outputs['Color'], bs.inputs['Base Color'])
    n2 = nt.nodes.new('ShaderNodeTexNoise')
    n2.inputs['Scale'].default_value = scale
    nt.links.new(tc.outputs['Object'], n2.inputs['Vector'])
    bp = nt.nodes.new('ShaderNodeBump')
    bp.inputs['Strength'].default_value = bump
    bp.inputs['Distance'].default_value = 0.03
    nt.links.new(n2.outputs['Fac'], bp.inputs['Height'])
    nt.links.new(bp.outputs['Normal'], bs.inputs['Normal'])
    return m


C = {}


def mats():
    C.clear()
    C.update(
        TEAM=fabric('TEAM', (0.92, 0.92, 0.92), (0.66, 0.66, 0.66)),
        skin=fabric('skin', (0.60, 0.35, 0.22), (0.50, 0.27, 0.16), 0.55, 14, 0.05),
        skin2=fabric('skin2', (0.42, 0.24, 0.14), (0.33, 0.18, 0.10), 0.55, 14, 0.05),
        hair=fabric('hair', (0.13, 0.08, 0.045), (0.06, 0.035, 0.02), 0.75, 40, 0.6),
        redhair=fabric('redhair', (0.50, 0.19, 0.06), (0.32, 0.10, 0.03), 0.75, 40, 0.6),
        grey=fabric('greyhair', (0.62, 0.60, 0.56), (0.42, 0.40, 0.38), 0.8, 40, 0.6),
        linen=fabric('linen', (0.72, 0.62, 0.45), (0.56, 0.46, 0.32)),
        white=fabric('white', (0.90, 0.87, 0.80), (0.74, 0.70, 0.62)),
        wool=fabric('wool', (0.30, 0.22, 0.15), (0.20, 0.14, 0.09)),
        green=fabric('green', (0.17, 0.26, 0.11), (0.10, 0.17, 0.06)),
        leather=fabric('leather', (0.30, 0.16, 0.075), (0.18, 0.09, 0.04), 0.6),
        boot=fabric('boot', (0.16, 0.09, 0.05), (0.09, 0.05, 0.028), 0.55),
        mail=fabric('mail', (0.52, 0.54, 0.57), (0.20, 0.21, 0.23), 0.42, 75, 1.0, 0.75),
        steel=fabric('steel', (0.74, 0.76, 0.80), (0.56, 0.58, 0.62), 0.28, 10, 0.05, 0.9),
        dsteel=fabric('dsteel', (0.42, 0.44, 0.48), (0.30, 0.32, 0.35), 0.35, 10, 0.08, 0.85),
        gold=fabric('gold', (0.95, 0.68, 0.20), (0.75, 0.48, 0.12), 0.3, 10, 0.05, 0.9),
        wood=fabric('woodh', (0.44, 0.28, 0.14), (0.30, 0.18, 0.08), 0.75, 30, 0.3),
        straw=fabric('straw', (0.80, 0.63, 0.30), (0.60, 0.44, 0.18), 0.95, 50, 0.7),
        fur=fabric('fur', (0.28, 0.18, 0.10), (0.15, 0.09, 0.05), 0.95, 45, 1.0),
        eye=fabric('eye', (0.03, 0.02, 0.02), (0.02, 0.015, 0.015), 0.3),
        paint=fabric('paint', (0.10, 0.22, 0.50), (0.08, 0.16, 0.38)),
        stone=fabric('stoneh', (0.52, 0.51, 0.49), (0.36, 0.35, 0.34), 0.9, 12, 0.8),
        rope=fabric('rope', (0.85, 0.80, 0.68)),
    )


# ------------------------------------------------------------- şekiller
def mesh(bm, m, smooth=True, sub=0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = b3._obj_from_bm(bm, 'h', m)
    if smooth:
        for p in o.data.polygons:
            p.use_smooth = True
    if sub:
        s = o.modifiers.new('s', 'SUBSURF')
        s.levels = s.render_levels = sub
    return o


def loft(rings, m, n=14, cap=True, sub=1, fold=0.0, folds=7):
    """rings: (merkez, u ekseni, v ekseni) - u,v uzunlukları yarıçap."""
    bm = bmesh.new()
    rs = []
    for i, (c, u, v) in enumerate(rings):
        r = []
        for k in range(n):
            a = 2 * pi * k / n
            f = 1 + (fold * i / max(1, len(rings) - 1)) * cos(folds * a + 0.7)
            r.append(bm.verts.new(c + (u * cos(a) + v * sin(a)) * f))
        rs.append(r)
    for a, b in zip(rs, rs[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    if cap:
        bm.faces.new(rs[0])
        bm.faces.new(rs[-1])
    return mesh(bm, m, sub=sub)


def tube(pts, rad_, m, n=12, sub=1, flat=1.0, side=V((0, 1, 0)), round_ends=True):
    """Noktalardan geçen, yarıçapı değişen kıvrımlı tüp (kol, bacak, boyun)."""
    P = [V(p) for p in pts]
    R = list(rad_)
    if round_ends:
        d0, d1 = (P[1] - P[0]).normalized(), (P[-1] - P[-2]).normalized()
        P = [P[0] - d0 * R[0] * 0.75] + P + [P[-1] + d1 * R[-1] * 0.75]
        R = [R[0] * 0.55] + R + [R[-1] * 0.55]
    rings = []
    for i, p in enumerate(P):
        t = (P[min(i + 1, len(P) - 1)] - P[max(i - 1, 0)]).normalized()
        v = side - t * side.dot(t)
        if v.length < 0.05:
            v = V((1, 0, 0)) - t * t.x
        v.normalize()
        u = v.cross(t).normalized()
        rings.append((p, u * R[i], v * R[i] * flat))
    return loft(rings, m, n, True, sub)


def ball(c, r, m, s=(1, 1, 1), rot=None):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=18, v_segments=12, radius=r)
    q = rot or Matrix.Identity(3)
    for v in bm.verts:
        v.co = q @ V((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2])) + V(c)
    return mesh(bm, m)


def rod(a, b, r, m, r2=None, n=8):
    a, b = V(a), V(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length)
    q = (b - a).to_track_quat('Z', 'Y')
    for v in bm.verts:
        v.co = q @ v.co + (a + b) / 2
    return mesh(bm, m, smooth=n > 6)


def slab(c, ax, ay, az, m, bevel=0.0):
    """Yönlü kutu: ax, ay, az tam kenar vektörleri."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = V(c) + V(ax) * v.co.x + V(ay) * v.co.y + V(az) * v.co.z
    o = mesh(bm, m, smooth=False)
    if bevel:
        md = o.modifiers.new('b', 'BEVEL')
        md.width = bevel
        md.segments = 2
    return o


# ------------------------------------------------------------- insan
def ang(pitch, out=0.0, side=1):
    """pitch 0 = aşağı, 90 = ileri, 180 = yukarı; out = yana açılma."""
    p, o = rad(pitch), rad(out)
    return V((sin(p) * cos(o), side * sin(o), -cos(p) * cos(o)))


class H:
    pass


def stand():
    return dict(l=(6, 8), r=(-5, 6), la=(8, 9, 22), ra=(8, 9, 22), lean=2, twist=0, seat=None, legout=4)


def walk(i, amp=27, arm=26, lean=5):
    ph = 2 * pi * i / 8
    P = stand()
    leg = lambda a: (amp * sin(a) + 5, 9 + 52 * max(0.0, cos(a)) ** 1.3)
    P['l'], P['r'] = leg(ph), leg(ph + pi)
    P['la'] = (-arm * sin(ph) + 4, 8, 24 + 10 * max(0, -sin(ph)))
    P['ra'] = (arm * sin(ph) + 4, 8, 24 + 10 * max(0, sin(ph)))
    P['lean'] = lean
    P['twist'] = -7 * sin(ph)
    return P


def human(P, tunic='TEAM', sleeve=None, legs='wool', boots='boot', skin='skin', hair='hair', beard=None,
          skirt=0.30, skirt_m=None, belt='leather', bulk=1.1, robe=False, bare=False, fore=None, woman=False):
    h = H()
    M_ = lambda k: C[k]
    sleeve = sleeve or tunic
    T, S = 0.46, 0.45
    seat = P.get('seat')
    lo = P.get('legout', 4)
    lean = rad(P['lean'])
    feet = []
    rel = []
    for key, sd in (('l', 1), ('r', -1)):
        th, kn = P[key]
        k = ang(th, lo, sd) * T
        a = k + ang(th - kn, lo * 0.4, sd) * S
        rel.append((sd, k, a, th, kn))
    hz = seat if seat is not None else max(-r[2].z for r in rel) + 0.075
    hip = V((0, 0, hz))
    up = V((sin(lean), 0, cos(lean)))
    fw = V((cos(lean), 0, -sin(lean)))
    tw = rad(P['twist'])
    sdv = V((-sin(tw), cos(tw), 0))
    h.hip, h.up, h.fw, h.side = hip, up, fw, sdv
    # bacaklar
    for sd, k, a, th, kn in rel:
        o = hip + V((0, sd * 0.095, 0))
        kne, ank = o + k, o + a
        if not robe:
            tube([o + V((0, 0, 0.02)), o + k * 0.45, kne, kne + (ank - kne) * 0.35, ank], [0.105 * bulk, 0.098 * bulk, 0.072, 0.075, 0.05], M_(legs))
        # çizme
        d = (ank - kne).normalized()
        tube([kne + (ank - kne) * 0.42, kne + (ank - kne) * 0.7, ank], [0.082, 0.07, 0.06], M_(boots))
        pitch = th - kn
        fd = V((cos(rad(pitch * 0.7)), 0.12 * sd, sin(rad(pitch * 0.7)))).normalized()
        tube([ank - fd * 0.045 - V((0, 0, 0.025)), ank + fd * 0.07 - V((0, 0, 0.03)), ank + fd * 0.17 - V((0, 0, 0.042))], [0.052, 0.054, 0.038], M_(boots), flat=1.05)
        feet.append(ank)
    w = 0.94 if woman else 1.0
    prof = [(-0.03, 0.115, 0.158), (0.07, 0.118, 0.160), (0.19, 0.103 * w, 0.138 * w), (0.32, 0.128, 0.172), (0.43, 0.132, 0.192 * w), (0.505, 0.105, 0.182 * w), (0.555, 0.062, 0.085)]
    rings = []
    for z, rx, ry in prof:
        t = z / 0.5
        s2 = V((-sin(tw * t), cos(tw * t), 0))
        rings.append((hip + up * z, fw * rx * bulk, s2 * ry * bulk))
    loft(rings, M_(skin if bare else tunic), 16)
    if woman:
        ball(hip + up * 0.36 + fw * 0.085, 0.085, M_(tunic), (0.8, 1.75, 0.85))
    ne = hip + up * 0.60
    h.neck = ne
    tube([hip + up * 0.52, ne, hip + up * 0.68], [0.062, 0.052, 0.05], M_(skin), sub=1)
    # etek / tunik altı
    if skirt > 0:
        km = M_(skirt_m or tunic)
        rg = []
        L = skirt if not robe else hz - 0.05
        fx = [r[1].x for r in rel]
        n = 6
        for i in range(n):
            t = i / (n - 1)
            z = 0.12 - (L + 0.12) * t
            legz = min(1.0, max(0.0, -z) / T)
            lx0, lx1 = min(fx) * legz, max(fx) * legz
            if robe and -z > T:
                q = min(1.0, (-z - T) / S)
                ax = [r[1].x * (1 - q) + r[2].x * q for r in rel]
                lx0, lx1 = min(ax), max(ax)
            cx = (lx0 + lx1) / 2
            rx = 0.114 + 0.10 * min(1, t * 1.6) + (lx1 - lx0) / 2 + (0.03 * t if robe else 0)
            ry = 0.152 + 0.075 * min(1, t * 1.8) + (0.0 if not robe else 0.06) * t
            rg.append((hip + V((cx, 0, z)), V((rx * bulk, 0, 0)), V((0, ry * bulk, 0))))
        loft(rg, km, 28, False, 1, fold=0.055, folds=8)
    if belt:
        rg = [(hip + up * z, fw * 0.116 * bulk * 1.02, sdv * 0.156 * bulk) for z in (0.095, 0.15)]
        loft(rg, M_(belt), 18, False, 0)
        slab(hip + up * 0.122 + fw * 0.119 * bulk, fw * 0.02, sdv * 0.05, up * 0.05, C['gold'])
    # baş
    hc = hip + up * 0.815 + V((0.018, 0, 0))
    h.head = hc
    ball(hc + V((0, 0, 0.012)), 0.122, M_(skin), (0.98, 0.82, 1.06))
    ball(hc + V((0.03, 0, -0.065)), 0.078, M_(skin), (0.95, 0.86, 0.85))
    ball(hc + V((0.118, 0, -0.012)), 0.022, M_(skin), (0.9, 0.75, 1.4))
    for s_ in (-1, 1):
        ball(hc + V((0.098, s_ * 0.042, 0.018)), 0.013, C['eye'], (0.6, 1.25, 0.8))
        slab(hc + V((0.102, s_ * 0.042, 0.045)), (0.015, 0, 0), (0, 0.045, 0), (0, 0, 0.011), M_(hair))
        ball(hc + V((-0.01, s_ * 0.098, 0)), 0.026, M_(skin), (0.8, 0.45, 1.2))
    if hair:
        ball(hc + V((-0.022, 0, 0.032)), 0.123, M_(hair), (0.98, 0.9, 0.98))
        if woman:
            tube([hc + V((-0.09, 0, 0.02)), hc + V((-0.13, 0, -0.12)), hc + V((-0.12, 0, -0.27))], [0.07, 0.055, 0.03], M_(hair))
    if beard:
        ball(hc + V((0.052, 0, -0.098)), 0.074, M_(beard), (0.9, 0.95, 1.05))
    # kollar
    h.hand = {}
    h.elb = {}
    for key, sd in (('la', 1), ('ra', -1)):
        p, out, el = P[key][:3]
        inw = P[key][3] if len(P[key]) > 3 else -8
        sh = hip + up * 0.475 + sdv * sd * 0.205 * bulk
        e = sh + ang(p, out, sd) * 0.295
        hd = e + ang(p + el, inw, sd) * 0.265
        sm = M_(skin if bare else sleeve)
        tube([sh - sdv * sd * 0.03, sh + (e - sh) * 0.35, e, e + (hd - e) * 0.3], [0.074 * bulk, 0.066 * bulk, 0.052, 0.052], sm)
        tube([e, e + (hd - e) * 0.35, hd], [0.05, 0.05, 0.034], M_(fore) if fore else (M_(skin) if bare else sm))
        ball(hd + (hd - e).normalized() * 0.035, 0.044, M_(skin), (1, 0.85, 1.05))
        h.hand[key] = hd + (hd - e).normalized() * 0.035
        h.elb[key] = e
    return h


# ------------------------------------------------------------- donanım
def norm(v):
    return V(v).normalized()


def spear(p, d, back=0.75, front=1.15, head=0.24):
    d = norm(d)
    rod(p - d * back, p + d * front, 0.017, C['wood'])
    e = p + d * front
    rod(e, e + d * 0.05, 0.03, C['dsteel'], 0.034)
    blade(e + d * 0.04, d, head, 0.045, 0.012)


def blade(p, d, L, w, th, m='steel', side=None):
    d = norm(d)
    s = side or d.cross(V((0, 1, 0)))
    if s.length < 0.1:
        s = d.cross(V((1, 0, 0)))
    s.normalize()
    n = d.cross(s).normalized()
    bm = bmesh.new()
    def ring(t, k):
        c = p + d * L * t
        return [bm.verts.new(c + s * w * k), bm.verts.new(c + n * th * k), bm.verts.new(c - s * w * k), bm.verts.new(c - n * th * k)]
    rs = [ring(0, 1 if L > 0.4 else 0.35), ring(0.35 if L < 0.4 else 0.75, 1 if L < 0.4 else 0.85)]
    tip = bm.verts.new(p + d * L)
    for k in range(4):
        bm.faces.new((rs[0][k], rs[0][(k + 1) % 4], rs[1][(k + 1) % 4], rs[1][k]))
        bm.faces.new((rs[1][k], rs[1][(k + 1) % 4], tip))
    bm.faces.new(rs[0])
    mesh(bm, C[m], smooth=False)


def sword(p, d, L=0.72):
    d = norm(d)
    s = d.cross(V((0, 1, 0)))
    s = s.normalized() if s.length > 0.1 else V((1, 0, 0))
    rod(p - d * 0.07, p + d * 0.06, 0.02, C['leather'])
    ball(p - d * 0.09, 0.03, C['gold'])
    rod(p + d * 0.065 - s * 0.10, p + d * 0.065 + s * 0.10, 0.017, C['gold'])
    blade(p + d * 0.07, d, L, 0.033, 0.010, side=s)


def axe(p, d, L=0.62, fw=V((1, 0, 0)), big=1.0, back=0.12, m='steel'):
    d = norm(d)
    f = fw - d * fw.dot(d)
    f = f.normalized() if f.length > 0.1 else V((0, 0, 1))
    rod(p - d * back, p + d * L, 0.018, C['wood'])
    n = d.cross(f)
    c = p + d * (L - 0.06)
    bm = bmesh.new()
    pts = [(-0.02, 0.045), (0.09, 0.05), (0.17, 0.115), (0.185, 0.0), (0.17, -0.10), (0.09, -0.045), (-0.02, -0.045)]
    A = [bm.verts.new(c + f * x * big + d * y * big + n * 0.018 * (1 - x * 4)) for x, y in pts]
    B = [bm.verts.new(c + f * x * big + d * y * big - n * 0.018 * (1 - x * 4)) for x, y in pts]
    bm.faces.new(A)
    bm.faces.new(list(reversed(B)))
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((A[i], A[j], B[j], B[i]))
    mesh(bm, C[m], smooth=False)


def disc_shield(h, face='TEAM', r=0.25, rim='dsteel', cross=None):
    p = h.hand['la']
    n = norm((0.55, 0.83, 0.05))
    c = p + n * 0.07
    a = norm(n.cross(V((0, 0, 1))))
    b = a.cross(n)
    loft([(c - n * 0.015, a * r, b * r), (c + n * 0.01, a * r, b * r), (c + n * 0.03, a * r * 0.7, b * r * 0.7), (c + n * 0.045, a * r * 0.3, b * r * 0.3)], C[face], 24, True, 0)
    loft([(c - n * 0.02, a * r * 1.05, b * r * 1.05), (c + n * 0.016, a * r * 1.05, b * r * 1.05), (c + n * 0.018, a * r * 0.92, b * r * 0.92)], C[rim], 24, False, 0)
    ball(c + n * 0.045, 0.06, C['steel'], (1, 1, 1))
    if cross:
        for u in (a, b):
            slab(c + n * 0.028, u * r * 1.7, n * 0.02, u.cross(n) * 0.055, C[cross])


def kite_shield(h, face='TEAM', W=0.23, L=0.72, m2='gold'):
    p = h.hand['la']
    n = norm((0.6, 0.8, 0))
    a = norm(n.cross(V((0, 0, 1))))
    c = p + n * 0.07
    def lay(k, off, m):
        bm = bmesh.new()
        prof = [(0.36, 0.0), (0.33, 0.7), (0.22, 0.98), (0.05, 1.0), (-0.18, 0.78), (-0.42, 0.40), (-0.62, 0.0)]
        L_ = [(z * L * k, w * W * k) for z, w in prof]
        fr, bk = [], []
        loop = [(z, w) for z, w in L_] + [(z, -w) for z, w in reversed(L_[1:-1])]
        for z, w in loop:
            curve = -0.35 * w * w / W
            fr.append(bm.verts.new(c + a * w + V((0, 0, z)) + n * (off + curve + 0.012)))
            bk.append(bm.verts.new(c + a * w + V((0, 0, z)) + n * (off + curve - 0.012)))
        ce = bm.verts.new(c + n * (off + 0.03))
        for i in range(len(loop)):
            j = (i + 1) % len(loop)
            bm.faces.new((fr[i], fr[j], ce))
            bm.faces.new((fr[i], bk[i], bk[j], fr[j]))
        bm.faces.new(bk)
        mesh(bm, C[m], smooth=False)
    lay(1.07, 0, 'dsteel')
    lay(0.94, 0.014, face)
    ball(c + n * 0.045, 0.045, C[m2])


def helm(h, kind='nasal', m='steel', crest=None):
    c = h.head
    if kind in ('nasal', 'great', 'spang'):
        ball(c + V((-0.008, 0, 0.045)), 0.136, C[m], (1.0, 0.9, 1.0))
        rod(c + V((-0.008, 0, 0.16)), c + V((-0.008, 0, 0.225)), 0.045, C[m], 0.004, 12)
        loft([(c + V((-0.006, 0, z)), V((0.143, 0, 0)), V((0, 0.128, 0))) for z in (0.028, 0.058)], C['dsteel'], 20, False, 0)
        slab(c + V((0.135, 0, -0.005)), (0.016, 0, 0), (0, 0.026, 0), (0, 0, 0.10), C[m])
        # zincir ense
        loft([(c + V((-0.02, 0, 0.035)), V((0.125, 0, 0)), V((0, 0.12, 0))), (c + V((-0.028, 0, -0.06)), V((0.118, 0, 0)), V((0, 0.125, 0))), (c + V((-0.02, 0, -0.17)), V((0.13, 0, 0)), V((0, 0.165, 0)))], C['mail'], 18, False, 1)
        ball(c + V((0.072, 0, -0.045)), 0.062, C['skin'], (0.95, 0.95, 1.1))
        for s_ in (-1, 1):
            ball(c + V((0.122, s_ * 0.036, -0.005)), 0.012, C['eye'], (0.6, 1.3, 0.8))
    elif kind == 'full':
        loft([(c + V((0, 0, z)), V((r * 1.04, 0, 0)), V((0, r * 0.92, 0))) for z, r in ((-0.15, 0.115), (-0.08, 0.132), (0.05, 0.14), (0.12, 0.118), (0.165, 0.06))], C[m], 18, True, 1)
        slab(c + V((0.137, 0, 0.012)), (0.02, 0, 0), (0, 0.16, 0), (0, 0, 0.02), C['eye'])
        slab(c + V((0.143, 0, -0.03)), (0.015, 0, 0), (0, 0.022, 0), (0, 0, 0.2), C['gold'])
    elif kind == 'cap':
        ball(c + V((-0.012, 0, 0.04)), 0.132, C[m], (1, 0.92, 0.95))
        loft([(c + V((-0.006, 0, z)), V((0.138, 0, 0)), V((0, 0.124, 0))) for z in (0.02, 0.05)], C['leather'], 20, False, 0)
        for s_ in (-1, 1):
            tube([c + V((0, s_ * 0.11, 0.03)), c + V((0.02, s_ * 0.1, -0.09))], [0.035, 0.02], C[m])
    if crest:
        for i in range(7):
            a = rad(-65 + i * 24)
            q = c + V((-0.01 - 0.15 * sin(a), 0, 0.055 + 0.15 * cos(a)))
            ball(q, 0.045, C[crest], (0.9, 0.42, 1.25))


def hood(h, m='green', cape=True):
    c = h.head
    ball(c + V((-0.03, 0, 0.03)), 0.14, C[m], (1.0, 0.92, 1.02))
    rod(c + V((-0.10, 0, 0.09)), c + V((-0.22, 0, 0.03)), 0.075, C[m], 0.01, 10)
    ball(c + V((0.045, 0, -0.02)), 0.092, C['skin'], (0.95, 0.88, 1.1))
    for s_ in (-1, 1):
        ball(c + V((0.126, s_ * 0.036, 0.005)), 0.012, C['eye'], (0.6, 1.3, 0.8))
    if cape:
        loft([(h.neck + V((0, 0, 0.05)), V((0.085, 0, 0)), V((0, 0.09, 0))), (h.neck + V((0, 0, -0.03)), V((0.13, 0, 0)), V((0, 0.18, 0))), (h.neck + V((-0.01, 0, -0.15)), V((0.165, 0, 0)), V((0, 0.265, 0)))], C[m], 22, False, 1, 0.04, 9)


def cloak(h, m='TEAM', L=0.85, sway=0.0):
    bm = bmesh.new()
    n, k = 9, 6
    g = []
    for j in range(k):
        t = j / (k - 1)
        row = []
        for i in range(n):
            u = (i / (n - 1) - 0.5) * 2
            y = u * (0.19 + 0.11 * t)
            x = -0.125 - 0.10 * t * (1 + sway) + 0.05 * abs(u) ** 2 + 0.018 * cos(u * 9) * t
            row.append(bm.verts.new(h.hip + h.up * 0.53 + V((x, y, -L * t))))
        g.append(row)
    for a, b in zip(g, g[1:]):
        for i in range(n - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    o = mesh(bm, C[m], sub=1)
    s = o.modifiers.new('so', 'SOLIDIFY')
    s.thickness = 0.02


def bow(p, size=0.5, draw=None, m='wood', fwd=V((1, 0, 0))):
    """p: tutan el; draw: kirişi çeken el."""
    pts, r = [], []
    for i in range(11):
        a = (i - 5) / 5
        pts.append(p + V((0, 0, a * size)) - fwd * (0.30 * size * a * a) + fwd * 0.02)
        r.append(0.019 - 0.009 * abs(a))
    tube(pts, r, C[m], 8, 0, round_ends=False)
    q = draw if draw is not None else (pts[0] + pts[-1]) / 2
    rod(pts[0], q, 0.0055, C['rope'], n=5)
    rod(pts[-1], q, 0.0055, C['rope'], n=5)
    if draw is not None:
        d = norm(p - draw)
        rod(draw, p + d * 0.12, 0.009, C['wood'], n=5)
        blade(p + d * 0.12, d, 0.07, 0.02, 0.008)


def quiver(h, n=5):
    a, b = h.hip + h.up * 0.10 + V((-0.17, -0.10, 0)), h.hip + h.up * 0.50 + V((-0.19, 0.10, 0))
    rod(a, b, 0.05, C['leather'], 0.062, 10)
    d = norm(b - a)
    for i in range(n):
        o = V((0.022 * cos(i * 1.3), 0.03 * sin(i * 1.3), 0))
        rod(b + o - d * 0.05, b + o + d * 0.13, 0.007, C['wood'], n=5)
        slab(b + o + d * 0.12, (0.03, 0, 0), (0, 0.008, 0), d * 0.07, C['white'])


def armor(h, m='mail', skirt=0.0, plate=False, bulk=1.14):
    prof = [(0.06, 0.124, 0.166), (0.19, 0.112, 0.15), (0.32, 0.137, 0.182), (0.43, 0.142, 0.203), (0.51, 0.115, 0.192), (0.565, 0.07, 0.09)]
    loft([(h.hip + h.up * z, h.fw * a * bulk, h.side * b * bulk) for z, a, b in prof], C[m], 18, False, 1)
    if plate:
        for s_ in (-1, 1):
            sh = h.hip + h.up * 0.51 + h.side * s_ * 0.22 * bulk
            ball(sh, 0.095, C[m], (1, 1, 0.75))
            ball(sh + h.side * s_ * 0.03 - V((0, 0, 0.05)), 0.085, C[m], (1, 0.9, 0.7))


def bow_pose(P, k):
    """Yay çekme: k 0..4 (kaldır, çek, tam çekim, bırak, indir)."""
    P['lean'] = 0
    P['twist'] = -30
    P['l'], P['r'] = (17, 10), (-15, 8)
    P['la'] = [(60, 10, 14, 6), (84, 8, 6, 4), (88, 8, 4, 4), (88, 8, 4, 4), (70, 9, 12, 5)][k]
    P['ra'] = [(62, 0, 40, 25), (72, 42, 62, -42), (66, 70, 78, -62), (58, 78, 70, -40), (40, 30, 50, 0)][k]


# saldırı kareleri: (omuz açısı, yana açılma, dirsek), silah yönü, gövde eğimi
SWING = [((95, 18, 70), (-0.2, 0, 1), -4), ((165, 14, 45), (-0.75, 0, 0.65), -8), ((120, 6, 20), (0.35, 0, 0.94), 6),
         ((62, 2, 12), (0.95, 0, -0.15), 16), ((38, 6, 25), (0.8, 0, -0.6), 11)]


def melee(P, k, two=False):
    a, d, lean = SWING[k]
    P['ra'] = a
    P['lean'] = lean
    P['twist'] = [-14, -20, 0, 18, 12][k]
    P['l'], P['r'] = [((14, 14), (-14, 10)), ((12, 14), (-16, 12)), ((22, 20), (-18, 12)), ((30, 32), (-22, 10)), ((24, 24), (-18, 10))][k]
    if two:
        P['la'] = (a[0], -8, a[2], -30)
        P['ra'] = (a[0], -8, a[2], -30)
    return V(d)


def pose(f, amp=27, arm=26, lean=5):
    if 1 <= f <= 8:
        return walk(f - 1, amp, arm, lean)
    return stand()


# ------------------------------------------------------------- birimler
def u_villager(f, woman=False):
    P = pose(f)
    d = V((0.35, 0, 0.94)) if f < 9 else melee(P, f - 9, True)
    if woman:
        h = human(P, 'TEAM', sleeve='white', skirt=0.70, skirt_m='TEAM', woman=True, hair='hair', belt='white')
        # önlük ve başörtüsü
        rg = [(h.hip + V((0.045 + 0.05 * t, 0, 0.09 - 0.55 * t)), V((0.085 + 0.09 * t, 0, 0)), V((0, 0.10 + 0.03 * t, 0))) for t in (0, 0.5, 1)]
        loft(rg, C['white'], 16, False, 1)
        ball(h.head + V((-0.025, 0, 0.038)), 0.131, C['white'], (0.98, 0.93, 0.95))
    else:
        h = human(P, 'TEAM', sleeve='linen', skirt=0.24, beard='hair', fore='skin')
        c = h.head
        loft([(c + V((-0.005, 0, z)), V((r, 0, 0)), V((0, r, 0))) for z, r in ((0.058, 0.185), (0.07, 0.178), (0.082, 0.128), (0.15, 0.115), (0.18, 0.07))], C['straw'], 22, True, 0)
        ball(h.hip + V((0.02, 0.17, 0.05)), 0.06, C['leather'], (1, 0.6, 1.1))
    if f < 9:
        axe(h.hand['ra'], (0.25, 0, 0.97), 0.50, big=0.95)
    else:
        axe((h.hand['ra'] + h.hand['la']) / 2, d, 0.60, back=0.16, big=1.0, fw=V((d.z, 0, -d.x)) * 1.0)


def u_villager2(f):
    u_villager(f, True)


def u_spearman(f):
    P = pose(f, arm=10)
    d = V((0.12, 0, 1))
    P['la'] = (30, 10, 72, -28)
    if f >= 9:
        k = f - 9
        P['ra'] = [(20, 22, 95, 0), (-12, 24, 105, 0), (45, 14, 45, 0), (78, 6, 10, 0), (45, 14, 50, 0)][k]
        P['lean'] = [0, -5, 9, 18, 8][k]
        P['l'], P['r'] = [((12, 14), (-14, 10)), ((8, 12), (-18, 14)), ((24, 24), (-20, 10)), ((34, 36), (-26, 8)), ((22, 22), (-18, 10))][k]
        d = V((1, 0, 0.05))
    else:
        P['ra'] = (P['ra'][0] * 0.5 + 18, 14, 55, 4)
    h = human(P, 'TEAM', sleeve='linen', skirt=0.28)
    armor(h, 'leather')
    helm(h, 'cap', 'dsteel')
    spear(h.hand['ra'], d, 0.85 if f < 9 else 0.7, 0.95)
    disc_shield(h, 'TEAM', 0.255, 'leather', cross='wood')


def u_swordsman(f):
    P = pose(f, arm=14)
    P['la'] = (28, 10, 76, -28)
    d = V((0.55, 0, 0.83))
    if f >= 9:
        d = melee(P, f - 9)
        P['la'] = (40, 10, 70, -24)
    else:
        P['ra'] = (P['ra'][0] * 0.6 + 12, 12, 42, 0)
    h = human(P, 'TEAM', sleeve='mail', skirt=0.34, legs='wool')
    helm(h, 'nasal', 'steel')
    sword(h.hand['ra'], d, 0.70)
    kite_shield(h)


def u_guard(f):
    P = pose(f, amp=22, arm=10)
    P['la'] = (28, 10, 76, -28)
    d = V((0.5, 0, 0.86))
    if f >= 9:
        d = melee(P, f - 9)
        P['la'] = (40, 10, 70, -24)
    else:
        P['ra'] = (P['ra'][0] * 0.6 + 12, 12, 42, 0)
    h = human(P, 'TEAM', sleeve='steel', legs='dsteel', boots='steel', skirt=0.30, bulk=1.16, fore='steel')
    armor(h, 'steel', plate=True, bulk=1.2)
    helm(h, 'full', 'steel', crest='TEAM')
    cloak(h, 'TEAM', 0.82, 0.6 if 1 <= f <= 8 else 0)
    sword(h.hand['ra'], d, 0.78)
    kite_shield(h, W=0.25, L=0.80)


def u_archer(f):
    P = pose(f, arm=12)
    P['la'] = (30, 12, 34, 6) if f < 9 else P['la']
    if f >= 9:
        bow_pose(P, f - 9)
    h = human(P, 'TEAM', sleeve='linen', skirt=0.28, fore='leather')
    armor(h, 'leather', bulk=1.1)
    hood(h, 'green')
    quiver(h)
    bow(h.hand['la'], 0.50, h.hand['ra'] if f in (10, 11) else None)


def u_longbow(f):
    P = pose(f, arm=12)
    P['la'] = (30, 12, 34, 6) if f < 9 else P['la']
    if f >= 9:
        bow_pose(P, f - 9)
    h = human(P, 'TEAM', sleeve='green', skirt=0.34, fore='leather', beard='hair')
    c = h.head
    loft([(c + V((0.01, 0, z)), V((r * 1.15, 0, 0)), V((0, r, 0))) for z, r in ((0.05, 0.19), (0.065, 0.185), (0.075, 0.13), (0.16, 0.10), (0.19, 0.05))], C['green'], 20, True, 0)
    slab(c + V((-0.05, 0.12, 0.16)), (0.02, 0, 0), (0, 0.01, 0), (-0.12, 0, 0.16), C['white'])
    cloak(h, 'green', 0.72, 0.5 if 1 <= f <= 8 else 0)
    quiver(h, 6)
    bow(h.hand['la'], 0.80, h.hand['ra'] if f in (10, 11) else None)


def u_skirmisher(f):
    P = pose(f, amp=30, arm=16)
    P['la'] = (28, 10, 74, -28)
    d = V((0.75, 0, 0.66))
    have = f != 12 and f != 13
    if f >= 9:
        melee(P, f - 9)
        d = V((1, 0, 0.25))
    else:
        P['ra'] = (P['ra'][0] * 0.5 + 30, 14, 75, 0)
    h = human(P, 'TEAM', sleeve='TEAM', skirt=0.24, legs='linen', skin='skin2', fore='skin2')
    c = h.head
    loft([(c + V((-0.008, 0, z)), V((0.129, 0, 0)), V((0, 0.115, 0))) for z in (0.045, 0.085)], C['TEAM'], 20, False, 0)
    tube([c + V((-0.12, 0, 0.06)), c + V((-0.2, 0.03, -0.02)), c + V((-0.2, 0.04, -0.12))], [0.02, 0.018, 0.012], C['TEAM'], 8, 0)
    if have:
        spear(h.hand['ra'], d, 0.45, 0.55, 0.16)
    for i in range(3):
        y = -0.07 + i * 0.07
        rod(h.hip + V((-0.17, y, -0.15)), h.hip + V((-0.21, y * 1.6, 0.85)), 0.012, C['wood'], n=6)
        blade(h.hip + V((-0.21, y * 1.6, 0.85)), V((-0.04, y * 0.6, 1)), 0.13, 0.025, 0.01)
    disc_shield(h, 'fur', 0.22, 'leather')


def u_rockguard(f):
    P = pose(f, amp=20, arm=8)
    P['la'] = (26, 12, 74, -26)
    d = V((0.4, 0, 0.92))
    if f >= 9:
        d = melee(P, f - 9)
        P['la'] = (38, 12, 68, -24)
    else:
        P['ra'] = (P['ra'][0] * 0.6 + 12, 14, 42, 0)
    h = human(P, 'TEAM', sleeve='mail', legs='mail', skirt=0.36, bulk=1.24, fore='dsteel', beard='grey')
    armor(h, 'dsteel', plate=True, bulk=1.28)
    helm(h, 'nasal', 'dsteel')
    ball(h.head + V((0.06, 0, -0.115)), 0.075, C['grey'], (0.9, 1, 1.2))
    p = h.hand['ra']
    d = norm(d)
    rod(p - d * 0.12, p + d * 0.55, 0.021, C['wood'])
    s_ = norm(d.cross(V((0, 1, 0))))
    slab(p + d * 0.55, s_ * 0.27, V((0, 0.12, 0)), d * 0.13, C['steel'], 0.012)
    # kule kalkan
    q = h.hand['la']
    n = norm((0.6, 0.8, 0))
    a = norm(n.cross(V((0, 0, 1))))
    slab(q + n * 0.08 + V((0, 0, -0.08)), a * 0.46, n * 0.05, V((0, 0, 0.92)), C['stone'], 0.025)
    slab(q + n * 0.112 + V((0, 0, -0.08)), a * 0.15, n * 0.02, V((0, 0, 0.80)), C['TEAM'])


def u_raider(f):
    P = pose(f, amp=34, arm=32, lean=11)
    d = V((0.6, 0, 0.8))
    d2 = V((0.6, 0, 0.8))
    if f >= 9:
        d = melee(P, f - 9)
        q = [(40, 12, 30), (60, 16, 60), (150, 14, 50), (110, 6, 20), (55, 4, 14)][f - 9]
        P['la'] = q
        d2 = V([(0.8, 0, 0.6), (0, 0, 1), (-0.7, 0, 0.7), (0.5, 0, 0.87), (0.95, 0, -0.2)][f - 9])
    else:
        P['la'] = (P['la'][0], 12, 42)
        P['ra'] = (P['ra'][0], 12, 42)
    h = human(P, bare=True, legs='TEAM', skirt=0.16, skirt_m='fur', hair='redhair', beard='redhair', fore='leather', bulk=1.16)
    # boyalı göğüs, kürk omuz
    loft([(h.hip + h.up * z, h.fw * 0.139 * 1.16, h.side * 0.189 * 1.16) for z in (0.35, 0.395)], C['paint'], 18, False, 0)
    loft([(h.neck + V((-0.02, 0, 0.0)), V((0.10, 0, 0)), V((0, 0.11, 0))), (h.neck + V((-0.03, 0, -0.06)), V((0.155, 0, 0)), V((0, 0.235, 0))), (h.neck + V((-0.035, 0, -0.13)), V((0.15, 0, 0)), V((0, 0.265, 0)))], C['fur'], 22, False, 1, 0.07, 11)
    axe(h.hand['ra'], d, 0.46, fw=V((d.z, 0, -d.x)), big=1.1)
    axe(h.hand['la'], d2, 0.46, fw=V((d2.z, 0, -d2.x)), big=1.1)


def u_hammerer(f):
    P = pose(f, amp=22, arm=6)
    d = V((-0.45, 0, 0.9))
    if f >= 9:
        d = melee(P, f - 9, True)
    else:
        P['ra'] = (30, 6, 82, -14)
        P['la'] = (24, 4, 60, -34)
    h = human(P, 'TEAM', sleeve='skin', skirt=0.26, bulk=1.22, beard='hair', fore='leather')
    rg = [(h.hip + h.up * z + h.fw * 0.03, h.fw * (0.135 + e) * 1.18, h.side * (0.15 + e)) for z, e in ((0.42, 0), (0.2, -0.005), (0.0, 0.01), (-0.32, 0.03))]
    loft(rg, C['leather'], 18, False, 1)
    helm(h, 'cap', 'dsteel', crest='TEAM')
    ball(h.head + V((0.055, 0, -0.13)), 0.075, C['hair'], (0.85, 1, 1.35))
    p = (h.hand['ra'] + h.hand['la']) / 2 if f >= 9 else h.hand['ra']
    d = norm(d)
    rod(p - d * 0.25, p + d * 0.72, 0.024, C['wood'])
    s_ = norm(d.cross(V((0, 1, 0))))
    slab(p + d * 0.74, s_ * 0.40, V((0, 0.19, 0)), d * 0.19, C['steel'], 0.02)
    for e in (-1, 1):
        slab(p + d * 0.74 + s_ * 0.15 * e, s_ * 0.03, V((0, 0.205, 0)), d * 0.205, C['gold'])


def u_priest(f):
    P = pose(f, amp=20, arm=14)
    if f >= 9:
        k = f - 9
        P['la'] = [(60, 14, 40), (105, 18, 40), (145, 22, 25), (150, 26, 20), (110, 18, 40)][k]
        P['ra'] = (42, 14, 48, 0)
        P['lean'] = -3
    else:
        P['ra'] = (P['ra'][0] * 0.4 + 32, 14, 55, 0)
    h = human(P, 'white', robe=True, skirt=0.6, belt='gold', beard='grey', hair='grey')
    # atkı ve pelerin
    for s_ in (-1, 1):
        a = h.hip + h.up * 0.50 + V((0.095, s_ * 0.075, 0))
        slab(h.hip + V((0.155, s_ * 0.07, 0.02)), (0.02, 0, 0), (0, 0.06, 0), (0.045, 0, -0.95), C['TEAM'])
    loft([(h.neck + V((0, 0, 0.0)), V((0.09, 0, 0)), V((0, 0.10, 0))), (h.neck + V((0, 0, -0.06)), V((0.14, 0, 0)), V((0, 0.215, 0))), (h.neck + V((-0.01, 0, -0.17)), V((0.16, 0, 0)), V((0, 0.265, 0)))], C['TEAM'], 22, False, 1, 0.04, 9)
    c = h.head
    loft([(c + V((-0.01, 0, z)), V((r, 0, 0)), V((0, r * 0.95, 0))) for z, r in ((0.05, 0.135), (0.09, 0.145), (0.14, 0.13), (0.17, 0.07))], C['white'], 20, True, 0)
    p = h.hand['ra']
    rod((p.x, p.y, 0.02), (p.x, p.y, 1.72), 0.02, C['wood'])
    ball((p.x, p.y, 1.78), 0.06, C['gold'])
    bm = bmesh.new()
    tube([V((p.x + 0.1 * cos(a), p.y, 1.80 + 0.1 * sin(a))) for a in [i * pi / 5 for i in range(11)]], [0.014] * 11, C['gold'], 6, 0, round_ends=False)
    bm.free()


# ------------------------------------------------------------- at
def horse(f, coat, mane, blanket=True, x0=0.0, armor_=False, trot=False):
    cm = fabric('coat' + str(coat), coat, tuple(v * 0.68 for v in coat), 0.5, 12, 0.08)
    mm = fabric('mane' + str(mane), mane, tuple(v * 0.6 for v in mane), 0.8, 40, 0.7)
    X = lambda x, y, z: V((x + x0, y, z))
    g = 1 <= f <= 8
    ph = 2 * pi * (f - 1) / 8 if g else 0
    bz = 0.035 * sin(ph * (2 if trot else 1)) if g else 0
    pit = (0 if trot else 0.05 * cos(ph)) if g else 0
    B = lambda x, y, z: X(x, y, z + bz + x * pit)
    if 9 <= f <= 13:
        k = [0.02, 0.05, 0.03, 0, 0][f - 9]
        bz = k
    # gövde: uzunlamasına halkalar
    prof = [(-0.80, 1.17, 0.07, 0.07), (-0.72, 1.16, 0.19, 0.17), (-0.52, 1.13, 0.265, 0.235), (-0.25, 1.09, 0.255, 0.225), (0.05, 1.07, 0.26, 0.23), (0.32, 1.10, 0.275, 0.225), (0.52, 1.15, 0.24, 0.185), (0.64, 1.18, 0.12, 0.10)]
    loft([(B(x, 0, z), V((0, 0, rz)), V((0, ry, 0))) for x, z, rz, ry in prof], cm, 18)
    nod = 0.05 * sin(ph) if g else 0
    n0, n1, n2 = B(0.45, 0, 1.22), B(0.72, 0, 1.48 + nod * 0.5), B(0.90, 0, 1.72 + nod)
    tube([n0, n1, n2], [0.20, 0.13, 0.095], cm, flat=0.72)
    he = B(1.20, 0, 1.50 + nod * 1.4)
    tube([n2 + V((-0.02, 0, 0.02)), n2 + (he - n2) * 0.35, n2 + (he - n2) * 0.8, he], [0.098, 0.088, 0.058, 0.052], cm, flat=0.80)
    ball(he + V((0.01, 0, -0.01)), 0.05, C['leather'], (1, 0.9, 0.9))
    for s_ in (-1, 1):
        rod(n2 + V((-0.02, s_ * 0.045, 0.07)), n2 + V((-0.01, s_ * 0.06, 0.20)), 0.032, cm, 0.004)
        ball(n2 + (he - n2) * 0.32 + V((0.02, s_ * 0.066, 0.03)), 0.016, C['eye'])
        # dizgin
        rod(he + V((-0.05, s_ * 0.045, 0.0)), B(0.20, s_ * 0.10, 1.50), 0.008, C['leather'], n=5)
    loft([(he + (n2 - he) * 0.28, V((0.0, 0, 0.066)), V((0, 0.056, 0))), (he + (n2 - he) * 0.36, V((0, 0, 0.072)), V((0, 0.060, 0)))], C['leather'], 12, False, 0)
    # yele
    for i in range(9):
        t = i / 8
        q = n0.lerp(n1, t * 2) if t < 0.5 else n1.lerp(n2, t * 2 - 1)
        o = norm(V((-0.75, 0, 0.62)))
        r = 0.18 - 0.09 * t
        ball(q + o * r * 0.9, 0.062, mm, (1.1, 0.42, 1.25))
    ball(n2 + V((0.05, 0, 0.07)), 0.045, mm, (1.3, 0.6, 0.8))
    # kuyruk
    sw = 0.16 if g and not trot else 0.03
    tube([B(-0.78, 0, 1.24), B(-0.92 - sw * 0.6, 0.0, 1.18), B(-0.98 - sw * 1.3, 0.02, 0.92), B(-0.96 - sw * 1.8, 0.03, 0.60)], [0.045, 0.062, 0.075, 0.02], mm)
    # bacaklar
    if trot:
        phs = {(1, 1): 0, (1, -1): pi, (-1, 1): pi, (-1, -1): 0}
    else:
        phs = {(1, 1): 0.0, (1, -1): 0.7, (-1, 1): pi + 0.1, (-1, -1): pi + 0.8}
    for (fr, sd), p0 in phs.items():
        a = ph + p0
        if g:
            am = 20 if trot else 36
            th = am * sin(a)
            kn = (38 if trot else 62) * max(0, cos(a)) ** 1.4 + 4
        elif f == 0:
            th, kn = {(1, 1): (3, 2), (1, -1): (-2, 2), (-1, 1): (-3, 4), (-1, -1): (4, 4)}[(fr, sd)]
        else:
            th, kn = (8 if fr > 0 else -5) * (1 if sd > 0 else 0.4), 6
        sgn = 1 if fr > 0 else -1
        hipp = B(0.43 * sgn, sd * 0.125, 1.02 if fr > 0 else 1.05)
        if fr > 0:
            k = hipp + ang(th, 0) * 0.47
            c_ = k + ang(th - kn, 0) * 0.36
            ft = c_ + ang(th - kn * 0.8 + 6, 0) * 0.13
            tube([hipp + V((0, 0, 0.12)), hipp + V((0, 0, -0.08)), k, k + (c_ - k) * 0.5, c_], [0.115, 0.10, 0.055, 0.040, 0.042], cm)
        else:
            k = hipp + ang(th + 16, 0) * 0.36
            hk = k + ang(th - 24 - kn * 0.6, 0) * 0.30
            c_ = hk + ang(th + 4 - kn * 0.55, 0) * 0.30
            ft = c_ + ang(th + 6 - kn * 0.5, 0) * 0.12
            tube([hipp + V((-0.02, 0, 0.10)), hipp + V((0, 0, -0.06)), k, hk, hk + (c_ - hk) * 0.5, c_], [0.15, 0.145, 0.088, 0.050, 0.040, 0.042], cm)
        dz = 0
        if not g:
            dz = -(ft.z - 0.03)
            ft = V((ft.x, ft.y, 0.045))
        tube([c_, (c_ + ft) / 2, ft], [0.042, 0.040, 0.046], C['white'] if coat[0] < 0.35 else cm)
        rod(ft + V((0, 0, 0.03)), ft + V((0.02, 0, -0.045)), 0.05, C['eye'], 0.066, 10)
    if blanket:
        rg = [(B(x, 0, 1.09), V((0, 0, 0.283)), V((0, 0.250, 0))) for x in (-0.55, -0.3, 0.0, 0.22)]
        bm = bmesh.new()
        rows = []
        for (c, u, v) in rg:
            rows.append([bm.verts.new(c + u * sin(a) + v * cos(a) + (V((0, 0, -0.10)) if s0 else V((0, 0, 0)))) for a, s0 in [(rad(t), abs(t - 90) > 95) for t in range(-10, 191, 20)]])
        for a, b in zip(rows, rows[1:]):
            for i in range(len(a) - 1):
                bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
        o = mesh(bm, C['TEAM'], sub=1)
        s = o.modifiers.new('so', 'SOLIDIFY')
        s.thickness = 0.02
        s.offset = 1
        # eyer
        tube([B(-0.27, 0, 1.44), B(-0.12, 0, 1.375), B(0.05, 0, 1.375), B(0.17, 0, 1.45)], [0.07, 0.085, 0.08, 0.05], C['leather'], flat=1.7)
        loft([(B(x, 0, 1.08), V((0, 0, 0.292)), V((0, 0.258, 0))) for x in (0.0, 0.05)], C['leather'], 18, False, 0)
    if armor_:
        loft([(B(x, 0, z), V((0, 0, rz)), V((0, ry, 0))) for x, z, rz, ry in ((0.30, 1.10, 0.30, 0.25), (0.50, 1.13, 0.29, 0.225), (0.66, 1.15, 0.20, 0.15))], C['TEAM'], 18, False, 1)
        slab(n2 + (he - n2) * 0.45 + V((0.03, 0, 0.068)), (he - n2) * 0.8, (0, 0.09, 0), (0.02, 0, 0.02), C['steel'], 0.008)
    return bz


def rider_pose(f, bz):
    P = stand()
    P['seat'] = 1.47 + bz
    P['l'] = P['r'] = (58, 70)
    P['legout'] = 26
    P['lean'] = 12 if 1 <= f <= 8 else 3
    P['la'] = (38, 4, 44, -16)
    return P


def u_scout(f):
    bz = horse(f, (0.42, 0.24, 0.11), (0.07, 0.045, 0.03))
    P = rider_pose(f, bz)
    d = V((0.35, 0, 0.94))
    P['ra'] = (18, 16, 70, 0)
    if f >= 9:
        k = f - 9
        P['ra'] = [(30, 24, 95, 0), (10, 26, 110, 0), (50, 16, 45, 0), (72, 8, 10, 0), (45, 14, 55, 0)][k]
        d = V((1, 0, -0.22))
    h = human(P, 'TEAM', sleeve='linen', skirt=0.16, fore='leather')
    armor(h, 'leather')
    helm(h, 'cap', 'leather')
    spear(h.hand['ra'], d, 0.6, 1.0)


def u_horseman(f):
    bz = horse(f, (0.15, 0.085, 0.05), (0.04, 0.03, 0.025), armor_=True)
    P = rider_pose(f, bz)
    d = V((0.45, 0, 0.89))
    P['ra'] = (24, 16, 60, 0)
    P['la'] = (28, 10, 72, -24)
    if f >= 9:
        melee(P, f - 9)
        P['l'] = P['r'] = (58, 70)
        d = V(SWING[f - 9][1])
        P['la'] = (34, 10, 70, -24)
    h = human(P, 'TEAM', sleeve='mail', legs='dsteel', boots='steel', skirt=0.16, fore='steel', bulk=1.12)
    armor(h, 'steel', plate=True, bulk=1.17)
    helm(h, 'full', 'steel', crest='TEAM')
    cloak(h, 'TEAM', 0.62, 1.8 if 1 <= f <= 8 else 0.2)
    sword(h.hand['ra'], d, 0.82)
    kite_shield(h, W=0.21, L=0.62)


def u_horsearcher(f):
    bz = horse(f, (0.58, 0.44, 0.28), (0.85, 0.78, 0.65))
    P = rider_pose(f, bz)
    P['la'] = (50, 12, 30, 6)
    P['ra'] = (35, 8, 55, 10)
    if f >= 9:
        bow_pose(P, f - 9)
        P['l'] = P['r'] = (58, 70)
    h = human(P, 'TEAM', sleeve='TEAM', skirt=0.18, fore='leather', beard='hair', skin='skin')
    armor(h, 'leather', bulk=1.1)
    c = h.head
    loft([(c + V((-0.01, 0, z)), V((r, 0, 0)), V((0, r * 0.94, 0))) for z, r in ((0.03, 0.142), (0.085, 0.15), (0.10, 0.12))], C['fur'], 20, False, 1)
    rod(c + V((-0.01, 0, 0.08)), c + V((-0.03, 0, 0.27)), 0.118, C['leather'], 0.012, 16)
    quiver(h, 6)
    bow(h.hand['la'], 0.42, h.hand['ra'] if f in (10, 11) else None)


def u_cart(f):
    horse(f, (0.36, 0.22, 0.12), (0.10, 0.06, 0.04), blanket=False, x0=0.75, trot=True)
    b3m = b3.MAT
    y = 0.42
    slab((-1.0, 0, 0.62), (1.45, 0, 0), (0, 0.86, 0), (0, 0, 0.08), C['wood'])
    for s_ in (-1, 1):
        for z in (0.72, 0.86):
            slab((-1.0, s_ * y, z), (1.45, 0, 0), (0, 0.035, 0), (0, 0, 0.11), C['wood'])
        rod((-0.35, s_ * 0.27, 0.66), (0.95, s_ * 0.27, 0.98), 0.026, C['wood'])
    slab((-1.72, 0, 0.78), (0.04, 0, 0), (0, 0.86, 0), (0, 0, 0.28), C['wood'])
    # tente
    def arc(x, r, z0=0.9):
        return [V((x, r * cos(a) * 1.0, z0 + r * 1.15 * sin(a))) for a in [pi * i / 12 for i in range(13)]]
    def skin_(xs, r, m):
        bm = bmesh.new()
        rows = [[bm.verts.new(p) for p in arc(x, r * (1 - (0.03 if i % 2 else 0)))] for i, x in enumerate(xs)]
        for a, b in zip(rows, rows[1:]):
            for i in range(12):
                bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
        o = mesh(bm, C[m], sub=1)
        s = o.modifiers.new('so', 'SOLIDIFY')
        s.thickness = 0.015
    skin_([-1.72 + i * 0.155 for i in range(10)], 0.46, 'white')
    skin_([-1.18, -1.02, -0.86], 0.485, 'TEAM')
    # tekerlek: ispitli
    rot = (f - 1) * 2 * pi / 8 / 1.0 if 1 <= f <= 8 else 0
    for wx, r in ((-1.45, 0.36), (-0.55, 0.36)):
        for s_ in (-1, 1):
            c = V((wx, s_ * 0.50, r))
            pts = [c + V((r * cos(a), 0, r * sin(a))) for a in [2 * pi * i / 20 for i in range(21)]]
            tube([p - V((0, 0, 0)) for p in pts], [0.034] * 21, C['wood'], 8, 0, round_ends=False)
            for i in range(8):
                a = -rot / 4 + i * pi / 4
                rod(c, c + V((r * cos(a), 0, r * sin(a))), 0.018, C['wood'], n=5)
            ball(c, 0.065, C['dsteel'], (1, 0.8, 1))
    # sürücü
    P = stand()
    P['seat'] = 0.98
    P['l'] = P['r'] = (72, 75)
    P['la'] = P['ra'] = (38, 4, 48, -14)
    P['lean'] = 6
    old = {id(o) for o in bpy.context.scene.objects}
    h = human(P, 'TEAM', sleeve='linen', skirt=0.12, beard='grey')
    c = h.head
    loft([(c + V((-0.005, 0, z)), V((r, 0, 0)), V((0, r, 0))) for z, r in ((0.055, 0.2), (0.07, 0.19), (0.082, 0.13), (0.15, 0.11), (0.18, 0.06))], C['straw'], 20, True, 0)
    for o in list(bpy.context.scene.objects):
        if id(o) not in old:
            o.location.x -= 0.22


UNITS = {k[2:]: v for k, v in list(globals().items()) if k.startswith('u_') and callable(v)}


def build(name, f, row):
    b3.SUN_DIR = u3.UNIT_SUN
    b3.reset()
    b3._mats.clear()
    for m in list(bpy.data.materials):
        bpy.data.materials.remove(m)
    b3.MAT = u3.M = b3.M()
    mats()
    u3.TEAM = C['TEAM']
    root = u3.empty('root', (0, 0, 0))
    UNITS[name](f)
    bpy.context.view_layer.update()
    for o in bpy.context.scene.objects:
        if o.type == 'MESH' and o.name != 'ground' and o.parent is None:
            o.parent = root
    root.rotation_euler.z = YAWS[row]
    bpy.context.view_layer.update()


u3.build = lambda name, key: build(name, key[0], key[1])


if __name__ == '__main__':
    from PIL import Image
    mp = os.path.join(OUT, 'humans.json')
    TEST = os.environ.get('TEST')
    keys = [(f, r) for r in range(2) for f in range(NF)]
    if TEST:
        keys = [(f, r) for r in range(2) for f in (0, 2, 4, 10, 11, 12)]
    nc = len(keys) // 2
    for name in UNITS:
        if ONLY and name not in ONLY:
            continue
        bx = [1e9, -1e9, 1e9, -1e9]
        for k in keys:
            u3.build(name, k)
            a = u3.frame_bounds()
            bx = [min(bx[0], a[0]), max(bx[1], a[1]), min(bx[2], a[2]), max(bx[3], a[3])]
        m = 0.06
        bo = (bx[0] - m, bx[1] + m, bx[2] - m, bx[3] + m)
        fr, mk = [], []
        for i, k in enumerate(keys):
            pb, pm = (os.path.join(OUT, f'_{name}_{i}{s}.png') for s in ('', '_m'))
            u3.render_frame(name, k, bo, pb, pm)
            fr.append(Image.open(pb).convert('RGBA').copy())
            mk.append(Image.open(pm).convert('RGBA').copy())
            for p in (pb, pm, pb.replace('.png', '_obj.png')):
                if os.path.exists(p):
                    os.remove(p)
        W, H_ = fr[0].size
        for lst, suf in ((fr, ''), (mk, '_m')):
            s = Image.new('RGBA', (W * nc, H_ * 2))
            for i, im in enumerate(lst):
                s.paste(im, ((i % nc) * W, (i // nc) * H_))
            s.save(os.path.join(OUT, f'{name}{suf}.png'))
        info = {'w': W, 'h': H_, 'ax': round(-bo[0] * PX, 1), 'ay': round(bo[3] * PX, 1)}
        import fcntl
        with open(mp, 'a+') as fh:
            fcntl.flock(fh, fcntl.LOCK_EX)
            fh.seek(0)
            t = fh.read()
            man = json.loads(t) if t else {}
            man[name] = info
            fh.seek(0)
            fh.truncate()
            json.dump(man, fh, indent=1)
        print('OK', name, info, flush=True)

