"""Dartex Age: birimlerin (köylü, asker, atlı, hayvan, kuşatma) low-poly 3D modelleri.

Her birim için 8 kare: 0 bekleme, 1-4 yürüme, 5-7 saldırı/çalışma.
İki şerit çıkar: renkli resim ve takım rengi maskesi (oyun maskeyi takım rengine boyar).
Kullanım: python3 units3d.py <çıktı_klasörü> [birim ...]
"""
import bpy, math, sys, os, json
from mathutils import Vector

sys.argv = [sys.argv[0]] + sys.argv[1:]
OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/blend/units'
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)

import importlib.util
spec = importlib.util.spec_from_file_location('b3', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'build3d.py'))
b3 = importlib.util.module_from_spec(spec)
_argv = sys.argv
sys.argv = [sys.argv[0], '/tmp/_b3dummy']
spec.loader.exec_module(b3)
sys.argv = _argv

PX = 56            # piksel / Blender birimi
YAW = math.radians(-50)   # yüzü sağa ve kameraya dönük
NFR = 8

TEAM = None
M = None


def team_mat():
    m = bpy.data.materials.get('TEAM')
    if m:
        return m
    m = bpy.data.materials.new('TEAM')
    m.use_nodes = True
    bs = m.node_tree.nodes['Principled BSDF']
    bs.inputs['Base Color'].default_value = (0.85, 0.85, 0.85, 1)
    bs.inputs['Roughness'].default_value = 0.8
    return m


def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None)
    e.location = loc
    bpy.context.scene.collection.objects.link(e)
    if parent:
        e.parent = parent
    return e


def attach(o, parent):
    """Nesneyi ebeveyne bağla (dünya konumu korunarak)."""
    mw = o.matrix_world.copy()
    o.parent = parent
    o.matrix_parent_inverse = parent.matrix_world.inverted()
    o.matrix_world = mw
    return o


def part(fn, parent, *a, **k):
    bpy.context.view_layer.update()
    o = fn(*a, **k)
    bpy.context.view_layer.update()
    return attach(o, parent)


class Rig:
    pass


def humanoid(root, tunic, legs_col=None, skin=None, hair=None, robe=False, z0=0.0, sitting=False):
    """İnsan: kalça z0+0.85. Eklemler: lhip rhip lsh rsh. İleri yön +X."""
    r = Rig()
    skin = skin or b3.mat('skin', (0.86, 0.66, 0.50), 0.7)
    hair = hair or b3.mat('hair', (0.22, 0.14, 0.08), 0.9)
    legs_col = legs_col or b3.mat('trousers', (0.30, 0.24, 0.18), 0.9)
    bpy.context.view_layer.update()
    hz = z0 + 0.85
    r.lhip = empty('lhip', (0, 0.12, hz), root)
    r.rhip = empty('rhip', (0, -0.12, hz), root)
    bpy.context.view_layer.update()
    if not robe:
        for hip, sy in ((r.lhip, 0.12), (r.rhip, -0.12)):
            part(b3.box, hip, 0, sy, hz - 0.8, 0.17, 0.16, 0.8, legs_col)
            part(b3.box, hip, 0.04, sy, hz - 0.8, 0.24, 0.17, 0.1, M['dark'])
    else:
        part(b3.cyl, root, 0, 0, z0, 0.33, 0.95, tunic, n=12, r2=0.22)
    part(b3.box, root, 0, 0, hz, 0.3, 0.46, 0.62, tunic)
    part(b3.box, root, 0, 0, hz, 0.32, 0.48, 0.1, M['dark'])      # kemer
    head = empty('head', (0, 0, hz + 0.8), root)
    bpy.context.view_layer.update()
    part(b3.sphere, head, 0, 0, hz + 0.8, 0.17, skin)
    part(b3.sphere, head, -0.03, 0, hz + 0.86, 0.165, hair, sz=0.75)
    part(b3.box, head, 0.16, 0.06, hz + 0.82, 0.03, 0.035, 0.035, M['window'])   # göz
    part(b3.box, head, 0.16, -0.06, hz + 0.82, 0.03, 0.035, 0.035, M['window'])
    r.head = head
    sz = hz + 0.58
    r.lsh = empty('lsh', (0, 0.3, sz), root)
    r.rsh = empty('rsh', (0, -0.3, sz), root)
    bpy.context.view_layer.update()
    for sh, sy in ((r.lsh, 0.3), (r.rsh, -0.3)):
        part(b3.box, sh, 0, sy, sz - 0.58, 0.13, 0.13, 0.58, tunic)
        part(b3.sphere, sh, 0, sy, sz - 0.62, 0.075, skin)
    r.hz = hz
    r.sz = sz
    return r


def walk_pose(r, f, amp=28, arm=22):
    if f == 0:
        return
    ph = (f - 1) / 4 * 2 * math.pi + math.pi / 4
    a = math.radians(amp) * math.sin(ph)
    r.lhip.rotation_euler.y = a
    r.rhip.rotation_euler.y = -a
    r.lsh.rotation_euler.y = -math.radians(arm) * math.sin(ph)
    r.rsh.rotation_euler.y = math.radians(arm) * math.sin(ph)


def swing_pose(r, f, arm='r'):
    """Saldırı kareleri 5,6,7: kol yukarıdan öne iner."""
    k = f - 5
    ang = [-150, -75, 10][k]
    sh = r.rsh if arm == 'r' else r.lsh
    sh.rotation_euler.y = math.radians(ang)


def tool(r, kind):
    """Sağ ele alet: kind = axe, spear, sword, staff, bow, hammer."""
    sh = r.rsh
    hz = r.sz - 0.62
    if kind == 'spear':
        part(b3.cyl, sh, 0.05, -0.32, hz - 0.5, 0.025, 2.0, M['dark'], n=6)
        part(b3.cyl, sh, 0.05, -0.32, hz + 1.5, 0.06, 0.22, M['iron'], n=6, r2=0.0)
    elif kind == 'sword':
        part(b3.box, sh, 0.05, -0.32, hz - 0.05, 0.06, 0.04, 0.2, M['dark'])
        part(b3.box, sh, 0.05, -0.32, hz + 0.15, 0.07, 0.03, 0.75, M['iron'])
        part(b3.box, sh, 0.05, -0.32, hz + 0.1, 0.25, 0.05, 0.05, M['gold'])
    elif kind == 'axe' or kind == 'hammer':
        part(b3.cyl, sh, 0.05, -0.32, hz - 0.1, 0.03, 0.7, M['wood'], n=6)
        if kind == 'axe':
            part(b3.box, sh, 0.14, -0.32, hz + 0.45, 0.2, 0.04, 0.16, M['iron'])
        else:
            part(b3.box, sh, 0.05, -0.32, hz + 0.5, 0.26, 0.12, 0.12, M['iron'])
    elif kind == 'staff':
        part(b3.cyl, sh, 0.05, -0.32, hz - 0.6, 0.03, 1.9, M['wood'], n=6)
        part(b3.sphere, sh, 0.05, -0.32, hz + 1.35, 0.09, M['gold'])


def shield(r, mat_face):
    sh = r.lsh
    o = part(b3.cyl, sh, 0.12, 0.36, r.sz - 0.45, 0.26, 0.06, mat_face, n=16, rot=(math.radians(90), 0, 0))
    part(b3.cyl, sh, 0.12, 0.40, r.sz - 0.45, 0.07, 0.04, M['iron'], n=10, rot=(math.radians(90), 0, 0))
    return o


def helmet(r, mat_h, crest=None):
    part(b3.sphere, r.head, 0, 0, r.hz + 0.86, 0.19, mat_h, sz=0.8)
    part(b3.box, r.head, 0.15, 0, r.hz + 0.74, 0.03, 0.04, 0.16, mat_h)
    if crest is not None:
        part(b3.box, r.head, -0.02, 0, r.hz + 1.02, 0.36, 0.05, 0.12, crest)


# ---------------------------------------------------------------- birimler
def u_villager(root, f):
    r = humanoid(root, TEAM)
    part(b3.cyl, r.head, -0.02, 0, r.hz + 0.92, 0.2, 0.08, b3.mat('straw', (0.85, 0.72, 0.40), 0.9), n=12, r2=0.12)
    tool(r, 'axe')
    walk_pose(r, f)
    if f >= 5:
        swing_pose(r, f)
    return r


def u_spearman(root, f):
    r = humanoid(root, TEAM)
    helmet(r, b3.mat('leather', (0.45, 0.30, 0.18), 0.8))
    tool(r, 'spear')
    shield(r, M['wood'])
    walk_pose(r, f, arm=12)
    if f >= 5:
        k = f - 5
        r.rsh.rotation_euler.y = math.radians([-80, -95, -105][k])
        r.rsh.location.x += [-0.1, 0.1, 0.3][k]
    else:
        r.rsh.rotation_euler.y = math.radians(-20)
    return r


def u_archer(root, f):
    r = humanoid(root, TEAM)
    part(b3.sphere, r.head, -0.03, 0, r.hz + 0.88, 0.19, b3.mat('hood', (0.30, 0.38, 0.22), 0.9), sz=0.85)
    # sadak
    part(b3.cyl, root, -0.2, 0.1, r.hz + 0.1, 0.07, 0.6, M['wood'], n=8, rot=(0, math.radians(20), 0))
    # yay (sol elde)
    bow = bpy.data.objects.new('bowe', None)
    bpy.context.scene.collection.objects.link(bow)
    walk_pose(r, f, arm=10)
    aim = f >= 5
    r.lsh.rotation_euler.y = math.radians(-85 if aim else -25)
    bpy.context.view_layer.update()
    hand = r.lsh.matrix_world @ Vector((0, 0, -0.62))
    for i in range(7):
        a = (i - 3) / 3 * 0.9
        seg = b3.box(hand.x + math.cos(a) * 0.08 + 0.02, hand.y, hand.z + math.sin(a) * 0.5, 0.05, 0.04, 0.16, M['dark'])
        attach(seg, r.lsh)
    if aim:
        k = f - 5
        r.rsh.rotation_euler.y = math.radians(-85)
        r.rsh.location.x -= [0.05, 0.2, 0.32][k]
    return r


def u_priest(root, f):
    robe = b3.mat('robe', (0.92, 0.90, 0.84), 0.85)
    r = humanoid(root, robe, robe=True)
    part(b3.box, root, 0.17, 0, r.hz - 0.7, 0.03, 0.12, 1.3, TEAM)   # stola
    tool(r, 'staff')
    if f >= 5:
        k = f - 5
        r.lsh.rotation_euler.y = math.radians([-60, -120, -160][k])
        r.rsh.rotation_euler.y = math.radians([-30, -50, -70][k])
    elif f > 0:
        r.lsh.rotation_euler.y = math.radians(15 * math.sin((f - 1) / 4 * 2 * math.pi))
    return r


def u_guard(root, f):
    r = humanoid(root, TEAM, legs_col=M['iron'])
    part(b3.box, root, 0, 0, r.hz + 0.3, 0.34, 0.5, 0.3, M['iron'])     # zırh
    helmet(r, M['iron'], crest=TEAM)
    tool(r, 'sword')
    shield(r, TEAM)
    walk_pose(r, f, amp=22, arm=10)
    if f >= 5:
        swing_pose(r, f)
    return r


def horse(root, f, coat, blanket=True, gallop=True):
    bpy.context.view_layer.update()
    part(b3.sphere, root, 0, 0, 1.05, 0.52, coat, sz=0.62).scale.x = 1.55
    part(b3.cyl, root, 0.62, 0, 1.2, 0.17, 0.62, coat, n=10, rot=(0, math.radians(35), 0))
    hd = part(b3.box, root, 0.92, 0, 1.55, 0.42, 0.2, 0.2, coat)
    part(b3.box, root, 0.85, 0, 1.68, 0.12, 0.08, 0.14, coat)
    part(b3.box, root, 0.95, 0, 1.6, 0.03, 0.22, 0.04, M['window'])
    part(b3.box, root, 0.6, 0, 1.45, 0.45, 0.06, 0.18, b3.mat('mane', (0.15, 0.1, 0.06), 0.9))
    part(b3.box, root, -0.82, 0, 0.82, 0.08, 0.08, 0.5, b3.mat('mane', (0.15, 0.1, 0.06), 0.9))
    if blanket:
        part(b3.box, root, -0.05, 0, 1.0, 0.7, 0.68, 0.38, TEAM)
    legs = []
    for lx, ly in ((0.48, 0.17), (0.48, -0.17), (-0.48, 0.17), (-0.48, -0.17)):
        hp = empty('hleg', (lx, ly, 0.85), root)
        bpy.context.view_layer.update()
        part(b3.box, hp, lx, ly, 0.0, 0.12, 0.12, 0.85, coat)
        part(b3.box, hp, lx, ly, 0.0, 0.14, 0.14, 0.08, M['dark'])
        legs.append(hp)
    if 1 <= f <= 4:
        ph = (f - 1) / 4 * 2 * math.pi + math.pi / 4
        a = math.radians(30 if gallop else 20)
        for i, hp in enumerate(legs):
            s = 1 if i in (0, 3) else -1
            hp.rotation_euler.y = a * math.sin(ph) * s
    return legs


def u_scout(root, f):
    horse(root, f, b3.mat('coat2', (0.62, 0.42, 0.24), 0.8))
    rider = empty('rider', (0, 0, 0.75), root)
    bpy.context.view_layer.update()
    r = humanoid(rider, TEAM, z0=0.75)
    r.lhip.rotation_euler.x = math.radians(-40)
    r.rhip.rotation_euler.x = math.radians(40)
    part(b3.sphere, r.head, -0.03, 0, r.hz + 0.86, 0.18, b3.mat('leather', (0.45, 0.30, 0.18), 0.8), sz=0.7)
    tool(r, 'spear')
    r.rsh.rotation_euler.y = math.radians(-60 if f < 5 else [-100, -80, -60][f - 5])
    return r


def u_horseman(root, f):
    horse(root, f, b3.mat('coat1', (0.30, 0.20, 0.12), 0.8))
    rider = empty('rider', (0, 0, 0.75), root)
    bpy.context.view_layer.update()
    r = humanoid(rider, TEAM, z0=0.75, legs_col=M['iron'])
    r.lhip.rotation_euler.x = math.radians(-40)
    r.rhip.rotation_euler.x = math.radians(40)
    part(b3.box, rider, 0, 0, r.hz + 0.3, 0.34, 0.5, 0.3, M['iron'])
    helmet(r, M['iron'], crest=TEAM)
    tool(r, 'sword')
    shield(r, TEAM)
    if f >= 5:
        swing_pose(r, f)
    return r


def quad(root, f, body, dark, size=1.0, kind='deer'):
    s = size
    bpy.context.view_layer.update()
    b = part(b3.sphere, root, 0, 0, 0.74 * s, 0.34 * s, body, sz=0.62)
    b.scale.x = 1.75
    head = empty('qhead', (0.5 * s, 0, 0.85 * s), root)
    bpy.context.view_layer.update()
    down = f >= 5
    if kind == 'sheep':
        part(b3.sphere, head, 0.55 * s, 0, 0.8 * s, 0.17 * s, dark)
    else:
        part(b3.cyl, head, 0.55 * s, 0, 0.85 * s, 0.1 * s, 0.4 * s, body, n=8, rot=(0, math.radians(40), 0))
        part(b3.box, head, 0.78 * s, 0, 1.12 * s, 0.3 * s, 0.15 * s, 0.15 * s, body)
        part(b3.box, head, 0.92 * s, 0, 1.1 * s, 0.06 * s, 0.1 * s, 0.07 * s, dark)
        part(b3.box, head, 0.8 * s, 0.05, 1.17 * s, 0.03, 0.03, 0.03, M['window'])
        part(b3.box, head, 0.8 * s, -0.05, 1.17 * s, 0.03, 0.03, 0.03, M['window'])
        if kind == 'deer':
            for sy in (0.06, -0.06):
                part(b3.cyl, head, 0.72 * s, sy, 1.2 * s, 0.015, 0.35 * s, M['logs'], n=5)
                part(b3.cyl, head, 0.68 * s, sy * 2.5, 1.38 * s, 0.012, 0.2 * s, M['logs'], n=5, rot=(math.radians(50 if sy > 0 else -50), 0, 0))
        if kind == 'wolf':
            for sy in (0.06, -0.06):
                part(b3.cyl, head, 0.72 * s, sy, 1.2 * s, 0.04, 0.1 * s, body, n=4, r2=0.0)
    if down:
        head.rotation_euler.y = math.radians([30, 50, 30][f - 5])
    tail_len = 0.35 if kind == 'wolf' else 0.12
    part(b3.cyl, root, -0.62 * s, 0, 0.72 * s, 0.05 * s, tail_len * s, dark if kind != 'sheep' else body, n=6,
         rot=(0, math.radians(-60), 0))
    legs = []
    for lx, ly in ((0.32, 0.12), (0.32, -0.12), (-0.32, 0.12), (-0.32, -0.12)):
        hp = empty('qleg', (lx * s, ly * s, 0.55 * s), root)
        bpy.context.view_layer.update()
        part(b3.box, hp, lx * s, ly * s, 0.0, 0.07 * s, 0.07 * s, 0.55 * s, dark if kind == 'sheep' else body)
        legs.append(hp)
    if 1 <= f <= 4:
        ph = (f - 1) / 4 * 2 * math.pi + math.pi / 4
        for i, hp in enumerate(legs):
            sg = 1 if i in (0, 3) else -1
            hp.rotation_euler.y = math.radians(28) * math.sin(ph) * sg


def u_deer(root, f):
    quad(root, f, b3.mat('deer', (0.48, 0.28, 0.13), 0.85), b3.mat('deer2', (0.28, 0.16, 0.07), 0.85), 1.1, 'deer')


def u_wolf(root, f):
    quad(root, f, b3.mat('wolf', (0.45, 0.45, 0.47), 0.9), b3.mat('wolf2', (0.25, 0.25, 0.27), 0.9), 0.9, 'wolf')


def u_sheep(root, f):
    quad(root, f, b3.mat('wool', (0.92, 0.90, 0.84), 0.95), b3.mat('sheepface', (0.18, 0.15, 0.13), 0.9), 0.8, 'sheep')
    bpy.context.view_layer.update()
    for i in range(6):
        a = i / 6 * 2 * math.pi
        part(b3.sphere, root, math.cos(a) * 0.22, math.sin(a) * 0.14, 0.7 + 0.12 * (i % 2), 0.2,
             b3.mat('wool', (0.92, 0.90, 0.84), 0.95))


def u_ram(root, f):
    w = M['wood']
    part(b3.box, root, 0, 0, 0.35, 1.8, 0.9, 0.12, w)
    for px in (-0.75, 0.75):
        for py in (-0.42, 0.42):
            part(b3.box, root, px, py, 0.45, 0.1, 0.1, 0.75, M['dark'])
    part(b3.prism, root, 0, 0, 1.2, 1.9, 1.0, 0.7, M['hide'], 'x', over=0.08)
    part(b3.box, root, 0, 0, 1.25, 1.95, 1.06, 0.12, TEAM)
    thr = 0.0 if f < 5 else [0.0, 0.35, 0.1][f - 5]
    part(b3.cyl, root, 0.9 + thr, 0, 0.75, 0.14, 1.6, M['logs'], n=10, rot=(0, math.radians(90), 0))
    part(b3.sphere, root, 1.72 + thr, 0, 0.75, 0.17, M['iron'])
    rot = (f % 4) * math.radians(22)
    for px in (-0.6, 0.6):
        for py in (-0.52, 0.52):
            part(b3.cyl, root, px, py, 0.3, 0.3, 0.1, M['logs'], n=10, rot=(math.radians(90), rot, 0))


def u_trebuchet(root, f):
    w = M['wood']
    part(b3.box, root, 0, 0, 0.3, 2.0, 1.0, 0.14, w)
    for py in (-0.45, 0.45):
        for px in (-0.5, 0.5):
            part(b3.box, root, px * 0.6, py, 0.4, 0.12, 0.12, 1.9, M['dark']).rotation_euler = (0, math.radians(-14 if px < 0 else 14), 0)
    part(b3.cyl, root, 0, 0, 2.2, 0.08, 1.1, M['iron'], n=8, rot=(math.radians(90), 0, 0))
    arm = empty('arm', (0, 0, 2.2), root)
    bpy.context.view_layer.update()
    part(b3.box, arm, -0.9, 0, 2.15, 2.8, 0.14, 0.14, w)
    part(b3.box, arm, 0.55, 0, 1.75, 0.5, 0.5, 0.5, M['stone2'])   # karşı ağırlık
    part(b3.box, root, 0, 0, 0.45, 0.5, 0.7, 0.25, TEAM)
    ang = [-28, -28, -26, -28, -30, -28, 10, 55][f]
    arm.rotation_euler.y = math.radians(ang)
    rot = (f % 4) * math.radians(22)
    for px in (-0.7, 0.7):
        for py in (-0.56, 0.56):
            part(b3.cyl, root, px, py, 0.3, 0.3, 0.1, M['logs'], n=10, rot=(math.radians(90), rot, 0))


def u_swordsman(root, f):
    r = humanoid(root, TEAM)
    helmet(r, M['iron'])
    tool(r, 'sword')
    shield(r, TEAM)
    walk_pose(r, f, arm=12)
    if f >= 5:
        swing_pose(r, f)
    return r


def u_skirmisher(root, f):
    """Ciritçi: kısa mızrak fırlatan, yuvarlak kalkanlı hafif piyade."""
    r = humanoid(root, TEAM)
    part(b3.box, r.head, 0.0, 0, r.hz + 0.88, 0.37, 0.37, 0.07, M['red'])
    sh = r.rsh
    hz = r.sz - 0.62
    if f != 7:
        part(b3.cyl, sh, 0.05, -0.32, hz - 0.35, 0.02, 1.2, M['wood'], n=6)
        part(b3.cyl, sh, 0.05, -0.32, hz + 0.85, 0.05, 0.16, M['iron'], n=6, r2=0.0)
    for i in range(3):
        part(b3.cyl, root, -0.2, -0.08 + i * 0.08, r.hz + 0.1, 0.018, 0.95, M['wood'], n=5)
    shield(r, M['hide'])
    walk_pose(r, f, arm=12)
    if f >= 5:
        swing_pose(r, f)
    return r


def u_mangonel(root, f):
    """Taş atar: tekerlekli kasa, kollu mancınık."""
    w = M['wood']
    part(b3.box, root, 0, 0, 0.35, 1.7, 0.9, 0.16, w)
    part(b3.box, root, 0, 0, 0.5, 0.5, 0.94, 0.12, TEAM)
    for py in (-0.36, 0.36):
        part(b3.box, root, 0.35, py, 0.5, 0.13, 0.13, 0.85, M['dark'])
    part(b3.box, root, 0.35, 0, 1.25, 0.16, 0.85, 0.14, M['hide'])
    arm = empty('arm', (-0.1, 0, 0.6), root)
    bpy.context.view_layer.update()
    part(b3.box, arm, -0.75, 0, 0.56, 1.4, 0.12, 0.1, w)
    part(b3.cyl, arm, -1.4, 0, 0.62, 0.22, 0.12, M['dark'], n=12)
    if f != 7:
        part(b3.sphere, arm, -1.4, 0, 0.82, 0.18, M['rock'])
    arm.rotation_euler.y = math.radians([12, 12, 12, 12, 12, 12, 60, 95][f])
    rot = (f % 4) * math.radians(22)
    for px in (-0.6, 0.6):
        for py in (-0.52, 0.52):
            part(b3.cyl, root, px, py, 0.3, 0.3, 0.1, M['logs'], n=10, rot=(math.radians(90), rot, 0))


def u_cart(root, f):
    """Ticaret arabası: at + tenteli yük arabası."""
    hr = empty('hr', (0, 0, 0), root)
    bpy.context.view_layer.update()
    horse(hr, f, b3.mat('coat3', (0.52, 0.36, 0.22), 0.8), blanket=False, gallop=False)
    hr.location.x = 1.0
    bpy.context.view_layer.update()
    part(b3.box, root, -0.95, 0, 0.45, 1.3, 0.85, 0.12, M['wood'])
    for py in (-0.4, 0.4):
        part(b3.box, root, -0.95, py, 0.57, 1.3, 0.06, 0.3, M['wood'])
        part(b3.box, root, 0.1, py * 0.6, 0.6, 1.1, 0.06, 0.06, M['dark'])
    part(b3.cyl, root, -0.95, 0, 0.85, 0.44, 1.25, M['canvas'], n=14, rot=(0, math.radians(90), 0))
    part(b3.cyl, root, -0.95, 0, 0.85, 0.455, 0.22, TEAM, n=14, rot=(0, math.radians(90), 0))
    rot = (f % 4) * math.radians(22)
    for px in (-1.35, -0.55):
        for py in (-0.5, 0.5):
            part(b3.cyl, root, px, py, 0.32, 0.32, 0.08, M['logs'], n=10, rot=(math.radians(90), rot, 0))


def u_horsearcher(root, f):
    horse(root, f, b3.mat('coat4', (0.72, 0.60, 0.45), 0.8))
    rider = empty('rider', (0, 0, 0.75), root)
    bpy.context.view_layer.update()
    r = humanoid(rider, TEAM, z0=0.75)
    r.lhip.rotation_euler.x = math.radians(-40)
    r.rhip.rotation_euler.x = math.radians(40)
    part(b3.cyl, r.head, 0, 0, r.hz + 0.9, 0.2, 0.22, b3.mat('furhat', (0.35, 0.22, 0.12), 0.95), n=10, r2=0.08)
    r.lsh.rotation_euler.y = math.radians(-85 if f >= 5 else -45)
    bpy.context.view_layer.update()
    hand = r.lsh.matrix_world @ Vector((0, 0, -0.62))
    for i in range(7):
        a = (i - 3) / 3 * 0.9
        attach(b3.box(hand.x + math.cos(a) * 0.08 + 0.02, hand.y, hand.z + math.sin(a) * 0.45, 0.05, 0.04, 0.15, M['dark']), r.lsh)
    if f >= 5:
        r.rsh.rotation_euler.y = math.radians(-85)
        r.rsh.location.x -= [0.05, 0.2, 0.32][f - 5]
    return r


def u_longbow(root, f):
    r = humanoid(root, TEAM)
    part(b3.cyl, r.head, 0, 0, r.hz + 0.88, 0.27, 0.05, b3.mat('brim', (0.20, 0.32, 0.16), 0.9), n=14)
    part(b3.cyl, r.head, 0, 0, r.hz + 0.92, 0.16, 0.16, b3.mat('brim', (0.20, 0.32, 0.16), 0.9), n=12, r2=0.1)
    part(b3.box, root, -0.19, 0, r.hz - 0.35, 0.04, 0.46, 0.95, b3.mat('cape', (0.18, 0.30, 0.15), 0.9))
    walk_pose(r, f, arm=10)
    r.lsh.rotation_euler.y = math.radians(-85 if f >= 5 else -25)
    bpy.context.view_layer.update()
    hand = r.lsh.matrix_world @ Vector((0, 0, -0.62))
    for i in range(9):
        a = (i - 4) / 4 * 0.85
        attach(b3.box(hand.x + math.cos(a) * 0.1 + 0.02, hand.y, hand.z + math.sin(a) * 0.85, 0.05, 0.04, 0.2, M['wood']), r.lsh)
    if f >= 5:
        r.rsh.rotation_euler.y = math.radians(-85)
        r.rsh.location.x -= [0.05, 0.2, 0.32][f - 5]
    return r


def u_rockguard(root, f):
    r = humanoid(root, TEAM, legs_col=M['iron'])
    part(b3.box, root, 0, 0, r.hz + 0.05, 0.42, 0.58, 0.55, M['iron'])
    part(b3.box, root, 0.215, 0, r.hz + 0.05, 0.02, 0.2, 0.5, TEAM)
    helmet(r, M['iron'])
    tool(r, 'hammer')
    sh = r.lsh
    part(b3.box, sh, 0.2, 0.38, r.sz - 1.0, 0.45, 0.07, 1.0, M['stone2'])
    part(b3.box, sh, 0.2, 0.42, r.sz - 0.75, 0.2, 0.03, 0.5, TEAM)
    walk_pose(r, f, amp=20, arm=6)
    if f >= 5:
        swing_pose(r, f)
    return r


def u_raider(root, f):
    skinb = b3.mat('skin', (0.86, 0.66, 0.50), 0.7)
    r = humanoid(root, skinb, legs_col=TEAM, hair=b3.mat('redhair', (0.55, 0.22, 0.08), 0.9))
    part(b3.box, root, 0, 0, r.hz + 0.3, 0.31, 0.47, 0.1, b3.mat('warpaint', (0.15, 0.35, 0.65), 0.8))
    part(b3.box, root, 0, 0, r.hz - 0.02, 0.36, 0.5, 0.16, TEAM)
    tool(r, 'axe')
    walk_pose(r, f, amp=36, arm=28)
    part(b3.cyl, r.lsh, 0.05, 0.32, r.sz - 0.72, 0.03, 0.6, M['wood'], n=6)
    part(b3.box, r.lsh, 0.14, 0.32, r.sz - 0.25, 0.2, 0.04, 0.16, M['iron'])
    if f >= 5:
        swing_pose(r, f)
        r.lsh.rotation_euler.y = math.radians([10, -120, -60][f - 5])
    return r


def u_hammerer(root, f):
    r = humanoid(root, TEAM)
    part(b3.box, root, 0.03, 0, r.hz - 0.3, 0.32, 0.4, 0.8, b3.mat('apron', (0.32, 0.20, 0.11), 0.9))
    part(b3.sphere, r.head, 0.06, 0, r.hz + 0.68, 0.14, b3.mat('beard', (0.25, 0.14, 0.07), 0.95))
    helmet(r, M['iron'], crest=TEAM)
    sh = r.rsh
    hz = r.sz - 0.62
    part(b3.cyl, sh, 0.05, -0.32, hz - 0.2, 0.035, 1.25, M['wood'], n=6)
    part(b3.box, sh, 0.05, -0.32, hz + 0.9, 0.5, 0.26, 0.26, M['iron'])
    walk_pose(r, f, amp=22, arm=8)
    if f >= 5:
        swing_pose(r, f)
        r.lsh.rotation_euler.y = r.rsh.rotation_euler.y
    return r



def hull(root, L, W, H, m, rim):
    """Ucu sivri tekne gövdesi (+X ön), alt kenarı su çizgisinde."""
    import bmesh
    N = 12
    bm = bmesh.new()
    rings = []
    for i in range(N + 1):
        t = i / N
        x = -L / 2 + t * L
        w = W / 2 * (0.62 + 0.38 * math.sin(min(1, t / 0.45) * math.pi / 2)) if t < 0.45 else W / 2 * math.cos((t - 0.45) / 0.55 * math.pi / 2) ** 0.75
        w = max(w, 0.02)
        z = H * (1 + 0.55 * abs(t - 0.42) ** 1.7 * 3.2)
        rings.append([bm.verts.new(p) for p in ((x, -w * 0.72, 0), (x + 0.02, -w, z), (x + 0.02, w, z), (x, w * 0.72, 0))])
    for a, b in zip(rings, rings[1:]):
        bm.faces.new((a[0], b[0], b[1], a[1]))
        bm.faces.new((a[2], b[2], b[3], a[3]))
        # güverte biraz aşağıda
        q = [bm.verts.new((v.co.x, v.co.y * 0.9, v.co.z - H * 0.35)) for v in (a[1], b[1], b[2], a[2])]
        bm.faces.new(q)
    bm.faces.new((rings[0][0], rings[0][1], rings[0][2], rings[0][3]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = b3._obj_from_bm(bm, 'hull', m)
    sol = o.modifiers.new('s', 'SOLIDIFY')
    sol.thickness = 0.07
    bpy.context.view_layer.update()
    attach(o, root)
    # küpeşte
    for i, (a, b) in enumerate(zip(range(N), range(1, N + 1))):
        for sy in (-1, 1):
            def P(k):
                t = k / N
                w = W / 2 * (0.62 + 0.38 * math.sin(min(1, t / 0.45) * math.pi / 2)) if t < 0.45 else W / 2 * math.cos((t - 0.45) / 0.55 * math.pi / 2) ** 0.75
                return Vector((-L / 2 + t * L, sy * max(w, 0.02), H * (1 + 0.55 * abs(t - 0.42) ** 1.7 * 3.2)))
            p, q = P(a), P(b)
            beam(root, p, q, 0.05, rim)


def beam(root, p, q, r, m):
    d = q - p
    bpy.context.view_layer.update()
    o = b3.cyl(0, 0, 0, r, d.length + r, m, n=6, rot=(0, 0, 0))
    o.rotation_euler = d.to_track_quat('Z', 'Y').to_euler()
    o.location = (p + q) / 2
    bpy.context.view_layer.update()
    attach(o, root)


def sail(root, x, z0, z1, w, bulge, stripes, yaw=20):
    """Rüzgârla şişmiş kare yelken; dikey takım renkli şeritler."""
    import bmesh
    cloth = b3.mat('sail', (0.95, 0.90, 0.78), 0.9, 'plain', 3, (0.86, 0.79, 0.64))
    nx, nz = 10, 8
    for k in range(nx):
        bm = bmesh.new()
        vs = []
        for i in (k, k + 1):
            for j in range(nz + 1):
                a, b = i / nx, j / nz
                y = (a - 0.5) * w * (1 - 0.08 * b)
                vs.append(bm.verts.new((bulge * math.sin(a * math.pi) ** 0.6 * math.sin((0.12 + 0.8 * (1 - b)) * math.pi) if 0 < a < 1 else 0, y, z0 + (z1 - z0) * b)))
        for j in range(nz):
            bm.faces.new((vs[j], vs[j + 1], vs[nz + 2 + j], vs[nz + 1 + j]))
        o = b3._obj_from_bm(bm, 'sail', TEAM if k in stripes else cloth)
        for p in o.data.polygons:
            p.use_smooth = True
        o.rotation_euler.z = math.radians(yaw)
        o.location.x = x
        bpy.context.view_layer.update()
        attach(o, root)
    r = math.radians(yaw)
    v = Vector((-math.sin(r), math.cos(r), 0)) * (w / 2 + 0.08)
    c = Vector((x, 0, z1))
    beam(root, c - v, c + v, 0.04, M['dark'])


def u_warship(root, f):
    hull(root, 3.3, 1.05, 0.42, M['wood'], M['dark'])
    part(b3.cyl, root, 0.05, 0, 0.15, 0.065, 2.35, M['dark'], n=8)
    sail(root, 0.12, 0.85, 2.25, 1.75, 0.38, (0, 1, 4, 5, 8, 9))
    part(b3.box, root, 0.05, 0, 2.4, 0.3, 0.02, 0.2, TEAM)
    for i in range(5):
        x = -1.05 + i * 0.42
        for sy in (-1, 1):
            o = part(b3.cyl, root, x, sy * 0.53, 0.42, 0.17, 0.06, TEAM, n=14, rot=(math.radians(90), 0, 0))
            part(b3.sphere, root, x, sy * 0.57, 0.42, 0.055, M['gold'])
            beam(root, Vector((x + 0.2, sy * 0.45, 0.4)), Vector((x + 0.02, sy * 1.05, 0.03)), 0.025, M['logs'])
    # pruva başı ve kıç kulesi
    beam(root, Vector((1.5, 0, 0.6)), Vector((1.85, 0, 1.15)), 0.08, M['dark'])
    part(b3.sphere, root, 1.9, 0, 1.22, 0.13, M['gold'])
    part(b3.box, root, -1.3, 0, 0.45, 0.5, 0.7, 0.35, M['logs'])
    part(b3.crenels, root, -1.3, 0, 0.8, 0.5, 0.7, M['wood'], 0.12, 0.13) if False else None
    part(b3.box, root, -1.3, 0, 0.8, 0.56, 0.76, 0.06, M['dark'])
    part(b3.cyl, root, -1.3, 0, 0.86, 0.09, 0.42, TEAM, n=8)
    part(b3.sphere, root, -1.3, 0, 1.36, 0.1, b3.mat('skin', (0.86, 0.66, 0.50), 0.7))


def u_fishship(root, f):
    hull(root, 2.35, 0.95, 0.34, M['logs'], M['wood'])
    part(b3.cyl, root, 0.25, 0, 0.1, 0.05, 1.75, M['dark'], n=8)
    sail(root, 0.3, 0.75, 1.75, 1.15, 0.26, (4, 5))
    part(b3.box, root, 0.25, 0, 1.82, 0.22, 0.02, 0.15, TEAM)
    # ağ sepeti, balıklar ve balıkçı
    part(b3.cyl, root, -0.35, 0.1, 0.2, 0.22, 0.24, M['hay'], n=12)
    fish = b3.mat('fish', (0.55, 0.70, 0.80), 0.4)
    for i in range(4):
        part(b3.sphere, root, -0.42 + i * 0.05, 0.02 + (i % 2) * 0.14, 0.46, 0.08, fish)
    part(b3.cyl, root, -0.8, 0, 0.2, 0.12, 0.5, TEAM, n=10, r2=0.09)
    part(b3.sphere, root, -0.8, 0, 0.82, 0.12, b3.mat('skin', (0.86, 0.66, 0.50), 0.7))
    part(b3.cyl, root, -0.8, 0, 0.88, 0.2, 0.04, M['hay'], n=12)
    beam(root, Vector((-0.75, -0.15, 0.55)), Vector((-0.45, -0.85, 1.15)), 0.02, M['dark'])


SHIPS = ('warship', 'fishship')
# gemi kareleri yöndür: sağ, sağ-aşağı, aşağı, sağ-yukarı, yukarı (sol yönler aynalanır)
SHIP_YAW = [-12, -45, -90, 42, 90]

UNITS = {
    'warship': u_warship,
    'fishship': u_fishship,
    'swordsman': u_swordsman,
    'skirmisher': u_skirmisher,
    'mangonel': u_mangonel,
    'cart': u_cart,
    'horsearcher': u_horsearcher,
    'longbow': u_longbow,
    'rockguard': u_rockguard,
    'raider': u_raider,
    'hammerer': u_hammerer,
    'villager': u_villager,
    'spearman': u_spearman,
    'archer': u_archer,
    'priest': u_priest,
    'guard': u_guard,
    'scout': u_scout,
    'horseman': u_horseman,
    'deer': u_deer,
    'wolf': u_wolf,
    'sheep': u_sheep,
    'ram': u_ram,
    'trebuchet': u_trebuchet,
}
NO_TEAM = {'deer', 'wolf', 'sheep'}


UNIT_SUN = Vector((0.38, 0.16, -0.91)).normalized()


def build(name, f):
    global TEAM, M
    b3.SUN_DIR = UNIT_SUN
    b3.reset()
    b3._mats.clear()
    M = b3.M()
    b3.MAT = M
    TEAM = team_mat()
    root = empty('root', (0, 0, 0))
    UNITS[name](root, f)
    # modeli düz kurduktan sonra döndür (tüm parçalar köke bağlı)
    root.rotation_euler.z = math.radians(SHIP_YAW[f]) if name in SHIPS else YAW
    if name in ('villager', 'spearman', 'archer', 'priest', 'guard'):
        if 1 <= f <= 4:
            root.location.z = 0.03 * abs(math.sin((f - 1) / 4 * 2 * math.pi))
    bpy.context.view_layer.update()


def frame_bounds():
    sc = bpy.context.scene
    R = Vector((1, 0, 0))
    U = Vector((0, math.cos(math.radians(40)), math.sin(math.radians(40))))
    deps = bpy.context.evaluated_depsgraph_get()
    xs, ys = [], []
    for o in sc.objects:
        if o.type != 'MESH' or o.name == 'ground':
            continue
        oe = o.evaluated_get(deps)
        me = oe.to_mesh()
        for v in me.vertices:
            p = oe.matrix_world @ v.co
            for q in (p, p + b3.SUN_DIR * (-p.z / b3.SUN_DIR.z) if p.z > 0.01 else p):
                xs.append(q.dot(R))
                ys.append(q.dot(U))
        oe.to_mesh_clear()
    return min(xs), max(xs), min(ys), max(ys)


def setup_cam(x0, x1, y0, y1):
    sc = bpy.context.scene
    R = Vector((1, 0, 0))
    U = Vector((0, math.cos(math.radians(40)), math.sin(math.radians(40))))
    w, h = x1 - x0, y1 - y0
    cam = bpy.data.cameras.new('cam')
    cam.type = 'ORTHO'
    cam.ortho_scale = max(w, h)
    cam.sensor_fit = 'HORIZONTAL' if w >= h else 'VERTICAL'
    co = bpy.data.objects.new('cam', cam)
    sc.collection.objects.link(co)
    sc.camera = co
    F = Vector((0, math.cos(b3.EL), -math.sin(b3.EL)))
    co.location = R * ((x0 + x1) / 2) + U * ((y0 + y1) / 2) - F * 30
    co.rotation_euler = (math.radians(40), 0, 0)
    sc.render.resolution_x = int(round(w * PX))
    sc.render.resolution_y = int(round(h * PX))
    sc.cycles.samples = 28


def render_frame(name, f, bounds, path_base, path_mask):
    build(name, f)
    setup_cam(*bounds)
    sc = bpy.context.scene
    sc.render.filepath = path_base
    bpy.ops.render.render(write_still=True)
    g = sc.objects['ground']
    g.hide_render = True
    obj = path_base.replace('.png', '_obj.png')
    sc.render.filepath = obj
    bpy.ops.render.render(write_still=True)
    b3._soften_shadow(path_base, obj, k=0.45)
    if name not in NO_TEAM:
        # maske: takım malzemesi dışındaki her şey "holdout" (saydam ama örter)
        hold = bpy.data.materials.new('HOLD')
        hold.use_nodes = True
        nt = hold.node_tree
        for n in list(nt.nodes):
            nt.nodes.remove(n)
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        ho = nt.nodes.new('ShaderNodeHoldout')
        nt.links.new(ho.outputs[0], out.inputs[0])
        for o in sc.objects:
            if o.type != 'MESH' or o.name == 'ground':
                continue
            for i, slot in enumerate(o.material_slots):
                if slot.material and slot.material.name != 'TEAM':
                    o.material_slots[i].material = hold
        sc.render.filepath = path_mask
        bpy.ops.render.render(write_still=True)
    g.hide_render = False


if __name__ == '__main__':
    from PIL import Image
    man_path = os.path.join(OUT, 'units.json')
    man = json.load(open(man_path)) if os.path.exists(man_path) else {}
    for name in UNITS:
        if ONLY and name not in ONLY:
            continue
        NFR = len(SHIP_YAW) if name in SHIPS else 8
        # tüm kareleri kapsayan ortak çerçeve
        bx = [1e9, -1e9, 1e9, -1e9]
        for f in range(NFR):
            build(name, f)
            x0, x1, y0, y1 = frame_bounds()
            bx = [min(bx[0], x0), max(bx[1], x1), min(bx[2], y0), max(bx[3], y1)]
        m = 0.12
        bounds = (bx[0] - m, bx[1] + m, bx[2] - m, bx[3] + m)
        fr, mk = [], []
        for f in range(NFR):
            pb = os.path.join(OUT, f'_{name}_{f}.png')
            pm = os.path.join(OUT, f'_{name}_{f}_m.png')
            render_frame(name, f, bounds, pb, pm)
            fr.append(Image.open(pb).convert('RGBA'))
            if os.path.exists(pm):
                mk.append(Image.open(pm).convert('RGBA'))
        W, H = fr[0].size
        strip = Image.new('RGBA', (W * NFR, H))
        for i, im in enumerate(fr):
            strip.paste(im, (i * W, 0))
        strip.save(os.path.join(OUT, f'{name}.png'))
        if mk:
            ms = Image.new('RGBA', (W * NFR, H))
            for i, im in enumerate(mk):
                ms.paste(im, (i * W, 0))
            ms.save(os.path.join(OUT, f'{name}_m.png'))
        R0 = 0 - bounds[0]
        U0 = bounds[3] - 0
        man[name] = {'w': W, 'h': H, 'ax': round(R0 * PX, 1), 'ay': round(U0 * PX, 1), 'mask': bool(mk)}
        for f in range(NFR):
            for suf in ('', '_m'):
                p = os.path.join(OUT, f'_{name}_{f}{suf}.png')
                if os.path.exists(p):
                    os.remove(p)
        print('OK', name, man[name])
    man['_px'] = PX
    json.dump(man, open(man_path, 'w'), indent=1)

