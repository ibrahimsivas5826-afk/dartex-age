"""Dartex Age: low-poly 3D bina modelleri ve oyun için resim çıkarma (Blender / Cycles).

Kullanım: python3 build3d.py <çıktı_klasörü> [bina_adı ...]
Her bina için çağ 1, 2, 3 görünümü render edilir. manifest.json içinde
resim boyutu, zemin merkezi (anchor) ve bayrak noktası yazılır.
"""
import bpy, bmesh, math, sys, json, os, random
from mathutils import Vector

OUT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/blend/out'
ONLY = set(sys.argv[2:])
os.makedirs(OUT, exist_ok=True)

EL = math.radians(50)          # kamera yükselişi (oyundaki 3B eğimle aynı)
PX_PER_BU = 48                 # 1 Blender birimi = 10 oyun birimi; oyun birimi başına 4.8 piksel
SUN_DIR = Vector((0.62, 0.22, -0.75)).normalized()   # ışığın gittiği yön


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'
    sc.cycles.device = 'CPU'
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.render.film_transparent = True
    sc.view_settings.view_transform = 'Standard'
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGBA'
    w = bpy.data.worlds.new('w')
    w.use_nodes = True
    bg = w.node_tree.nodes['Background']
    bg.inputs[0].default_value = (0.62, 0.72, 0.85, 1)
    bg.inputs[1].default_value = 0.55
    sc.world = w
    sun = bpy.data.lights.new('sun', 'SUN')
    sun.energy = 3.2
    sun.angle = math.radians(6)
    sun.color = (1.0, 0.96, 0.88)
    so = bpy.data.objects.new('sun', sun)
    sc.collection.objects.link(so)
    so.rotation_euler = SUN_DIR.to_track_quat('-Z', 'Y').to_euler()
    # gölge yakalayıcı zemin
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    pl = bpy.context.active_object
    pl.name = 'ground'
    pl.is_shadow_catcher = True


_mats = {}


def mat(name, col, rough=0.8, kind='plain', scale=8.0, col2=None, metal=0.0, emit=None):
    key = (name, kind)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes['Principled BSDF']
    bsdf.inputs['Roughness'].default_value = rough
    bsdf.inputs['Metallic'].default_value = metal
    c2 = col2 or tuple(max(0, v * 0.72) for v in col)
    tc = nt.nodes.new('ShaderNodeTexCoord')
    if kind == 'plain':
        noise = nt.nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = scale
        nt.links.new(tc.outputs['Object'], noise.inputs['Vector'])
        ramp = nt.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].color = (*c2, 1)
        ramp.color_ramp.elements[1].color = (*col, 1)
        nt.links.new(noise.outputs['Fac'], ramp.inputs['Fac'])
        nt.links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    elif kind == 'brick':
        br = nt.nodes.new('ShaderNodeTexBrick')
        br.inputs['Scale'].default_value = scale
        br.inputs['Color1'].default_value = (*col, 1)
        br.inputs['Color2'].default_value = (*c2, 1)
        br.inputs['Mortar'].default_value = (col[0] * 0.55, col[1] * 0.55, col[2] * 0.55, 1)
        br.inputs['Mortar Size'].default_value = 0.025
        # tuğla sıraları yatay olsun: (x+y, z) düzlemi
        sep = nt.nodes.new('ShaderNodeSeparateXYZ')
        nt.links.new(tc.outputs['Object'], sep.inputs[0])
        add = nt.nodes.new('ShaderNodeMath')
        add.operation = 'ADD'
        nt.links.new(sep.outputs[0], add.inputs[0])
        nt.links.new(sep.outputs[1], add.inputs[1])
        comb = nt.nodes.new('ShaderNodeCombineXYZ')
        nt.links.new(add.outputs[0], comb.inputs[0])
        nt.links.new(sep.outputs[2], comb.inputs[1])
        nt.links.new(comb.outputs[0], br.inputs['Vector'])
        nt.links.new(br.outputs['Color'], bsdf.inputs['Base Color'])
        bump = nt.nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = 0.35
        nt.links.new(br.outputs['Fac'], bump.inputs['Height'])
        nt.links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    elif kind == 'stripes':   # saman, tahta
        wv = nt.nodes.new('ShaderNodeTexWave')
        wv.inputs['Scale'].default_value = scale
        wv.inputs['Distortion'].default_value = 6
        wv.wave_type = 'BANDS'
        wv.bands_direction = 'Z'
        nt.links.new(tc.outputs['Object'], wv.inputs['Vector'])
        ramp = nt.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].color = (*c2, 1)
        ramp.color_ramp.elements[1].color = (*col, 1)
        nt.links.new(wv.outputs['Fac'], ramp.inputs['Fac'])
        nt.links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
        bump = nt.nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = 0.4
        nt.links.new(wv.outputs['Fac'], bump.inputs['Height'])
        nt.links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    elif kind == 'planks':
        wv = nt.nodes.new('ShaderNodeTexWave')
        wv.inputs['Scale'].default_value = scale
        wv.inputs['Distortion'].default_value = 1.5
        wv.wave_type = 'BANDS'
        wv.bands_direction = 'X'
        nt.links.new(tc.outputs['Object'], wv.inputs['Vector'])
        ramp = nt.nodes.new('ShaderNodeValToRGB')
        ramp.color_ramp.elements[0].color = (*c2, 1)
        ramp.color_ramp.elements[1].color = (*col, 1)
        nt.links.new(wv.outputs['Fac'], ramp.inputs['Fac'])
        nt.links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    if emit:
        bsdf.inputs['Emission Color'].default_value = (*emit, 1)
        bsdf.inputs['Emission Strength'].default_value = 3.0
    _mats[key] = m
    return m


# ---------------------------------------------------------------- malzemeler
def M():
    return dict(
        thatch=mat('thatch', (0.70, 0.52, 0.22), 0.95, 'stripes', 18, (0.40, 0.27, 0.10)),
        logs=mat('logs', (0.50, 0.33, 0.18), 0.9, 'stripes', 10, (0.30, 0.19, 0.09)),
        wood=mat('wood', (0.58, 0.40, 0.22), 0.85, 'planks', 14, (0.38, 0.25, 0.12)),
        dark=mat('darkwood', (0.24, 0.15, 0.08), 0.8, 'plain', 20),
        plaster=mat('plaster', (0.86, 0.79, 0.64), 0.9, 'plain', 6, (0.72, 0.64, 0.50)),
        stone=mat('stone', (0.60, 0.57, 0.52), 0.9, 'brick', 5.5, (0.46, 0.43, 0.39)),
        stone2=mat('stone2', (0.50, 0.47, 0.42), 0.9, 'brick', 3.5, (0.36, 0.34, 0.31)),
        tile=mat('tile', (0.66, 0.24, 0.13), 0.7, 'brick', 9, (0.48, 0.16, 0.09)),
        shingle=mat('shingle', (0.45, 0.30, 0.18), 0.85, 'brick', 9, (0.32, 0.20, 0.11)),
        slate=mat('slate', (0.33, 0.38, 0.48), 0.6, 'brick', 9, (0.24, 0.27, 0.35)),
        canvas=mat('canvas', (0.88, 0.80, 0.62), 0.9, 'plain', 3, (0.75, 0.66, 0.48)),
        hide=mat('hide', (0.72, 0.55, 0.36), 0.9, 'plain', 4, (0.55, 0.40, 0.24)),
        door=mat('door', (0.14, 0.09, 0.05), 0.9, 'plain', 4),
        window=mat('window', (0.08, 0.07, 0.06), 0.4, 'plain', 4),
        rock=mat('rock', (0.55, 0.55, 0.56), 0.95, 'plain', 3, (0.38, 0.38, 0.40)),
        gold=mat('gold', (1.0, 0.78, 0.25), 0.3, 'plain', 4, (0.85, 0.6, 0.15), metal=1.0),
        iron=mat('iron', (0.55, 0.57, 0.60), 0.4, 'plain', 4, metal=0.9),
        hay=mat('hay', (0.92, 0.80, 0.40), 0.95, 'stripes', 25, (0.75, 0.6, 0.25)),
        red=mat('redcloth', (0.75, 0.15, 0.12), 0.8),
        blue=mat('bluecloth', (0.18, 0.35, 0.70), 0.8),
        green=mat('greencloth', (0.25, 0.55, 0.25), 0.8),
        yellow=mat('yellowcloth', (0.95, 0.80, 0.25), 0.8),
        white=mat('whitecloth', (0.95, 0.93, 0.88), 0.8),
        fire=mat('fire', (1.0, 0.55, 0.1), 0.5, emit=(1.0, 0.45, 0.08)),
        marble=mat('marble', (0.86, 0.84, 0.79), 0.4, 'plain', 2, (0.76, 0.73, 0.67)),
        sand=mat('sandstone', (0.74, 0.60, 0.38), 0.9, 'brick', 4, (0.60, 0.46, 0.27)),
    )


# ---------------------------------------------------------------- şekiller
def _obj_from_bm(bm, name, m):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(o)
    o.data.materials.append(m)
    return o


def box(x, y, z, w, d, h, m, name='box', bevel=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co.x = x + v.co.x * w
        v.co.y = y + v.co.y * d
        v.co.z = z + (v.co.z + 0.5) * h
    o = _obj_from_bm(bm, name, m)
    if bevel > 0:
        mod = o.modifiers.new('bv', 'BEVEL')
        mod.width = bevel
        mod.segments = 2
    return o


def prism(x, y, z, w, d, h, m, axis='x', over=0.15, name='roof'):
    """Beşik çatı: axis boyunca uzanan üçgen prizma."""
    bm = bmesh.new()
    if axis == 'x':
        hw, hd = w / 2 + over, d / 2 + over
        pts = [(-hw, -hd, 0), (hw, -hd, 0), (hw, hd, 0), (-hw, hd, 0), (-hw, 0, h), (hw, 0, h)]
        faces = [(0, 1, 5, 4), (3, 4, 5, 2), (0, 4, 3), (1, 2, 5), (0, 3, 2, 1)]
    else:
        hw, hd = w / 2 + over, d / 2 + over
        pts = [(-hw, -hd, 0), (hw, -hd, 0), (hw, hd, 0), (-hw, hd, 0), (0, -hd, h), (0, hd, h)]
        faces = [(0, 4, 5, 3), (1, 2, 5, 4), (0, 1, 4), (3, 5, 2), (0, 3, 2, 1)]
    vs = [bm.verts.new((x + p[0], y + p[1], z + p[2])) for p in pts]
    for f in faces:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    o = _obj_from_bm(bm, name, m)
    sol = o.modifiers.new('sol', 'SOLIDIFY')
    sol.thickness = 0.08
    return o


def pyramid(x, y, z, w, d, h, m, over=0.15, name='hip', top=0.0):
    bm = bmesh.new()
    hw, hd = w / 2 + over, d / 2 + over
    base = [bm.verts.new((x + a, y + b, z)) for a, b in [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]]
    if top > 0:
        t = [bm.verts.new((x + a * top, y + b * top, z + h)) for a, b in [(-hw, -hd), (hw, -hd), (hw, hd), (-hw, hd)]]
        for i in range(4):
            bm.faces.new([base[i], base[(i + 1) % 4], t[(i + 1) % 4], t[i]])
        bm.faces.new(t)
    else:
        apex = bm.verts.new((x, y, z + h))
        for i in range(4):
            bm.faces.new([base[i], base[(i + 1) % 4], apex])
    bm.faces.new(list(reversed(base)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return _obj_from_bm(bm, name, m)


def cyl(x, y, z, r, h, m, n=16, r2=None, name='cyl', rot=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=n, radius1=r, radius2=r if r2 is None else r2, depth=h)
    if rot is not None:
        # yatık silindir: kendi merkezi etrafında döndür, sonra yerine koy
        o = _obj_from_bm(bm, name, m)
        o.rotation_euler = rot
        o.location = (x, y, z)
        return o
    for v in bm.verts:
        v.co.x += x
        v.co.y += y
        v.co.z += z + h / 2
    return _obj_from_bm(bm, name, m)


def sphere(x, y, z, r, m, name='sph', sz=1.0):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=r)
    for v in bm.verts:
        v.co.z *= sz
        v.co += Vector((x, y, z))
    o = _obj_from_bm(bm, name, m)
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def crenels(x, y, z, w, d, m, s=0.28, h=0.28):
    n = max(2, int(w / (s * 2)))
    for i in range(n):
        px = x - w / 2 + (i + 0.5) * w / n
        box(px, y - d / 2 + s / 2, z, s, s, h, m)
        box(px, y + d / 2 - s / 2, z, s, s, h, m)
    n = max(2, int(d / (s * 2)))
    for i in range(n):
        py = y - d / 2 + (i + 0.5) * d / n
        box(x - w / 2 + s / 2, py, z, s, s, h, m)
        box(x + w / 2 - s / 2, py, z, s, s, h, m)


def door(x, y_front, z, w, h, m):
    box(x, y_front - 0.03, z, w, 0.08, h, m)


def window(x, y_front, z, w, h, m):
    box(x, y_front - 0.03, z, w, 0.06, h, m)


def flag(x, y, z, h=1.2):
    """Takım bayrağı direği; bayrağı oyun kendisi takım rengiyle çizer."""
    cyl(x, y, z, 0.04, h, MAT['dark'], n=6)
    e = bpy.data.objects.new('FLAG', None)
    e.location = (x, y, z + h)
    bpy.context.scene.collection.objects.link(e)


def timbers(x, y_front, z, w, h, m, n=3):
    for i in range(n + 1):
        px = x - w / 2 + i * w / n
        box(px, y_front - 0.04, z, 0.09, 0.06, h, m)
    box(x, y_front - 0.04, z + h - 0.05, w, 0.06, 0.09, m)
    box(x, y_front - 0.04, z + h * 0.45, w, 0.06, 0.08, m)


def barrel(x, y, z, r=0.22):
    cyl(x, y, z, r, r * 2.4, MAT['wood'], n=10)
    cyl(x, y, z + r * 0.4, r * 1.03, 0.05, MAT['iron'], n=10)
    cyl(x, y, z + r * 1.9, r * 1.03, 0.05, MAT['iron'], n=10)


def crate(x, y, z, s=0.4):
    box(x, y, z, s, s, s, MAT['wood'], bevel=0.02)


def walls(age, x, y, w, d, h, logs_age1=True):
    """Çağa göre gövde: 1 kütük/ahşap, 2 sıva+ahşap iskelet ve taş temel, 3 taş."""
    if age == 1:
        box(x, y, 0, w, d, h, MAT['logs'] if logs_age1 else MAT['wood'])
    elif age == 2:
        box(x, y, 0, w + 0.08, d + 0.08, 0.35, MAT['stone2'])
        box(x, y, 0.35, w, d, h - 0.35, MAT['plaster'])
        timbers(x, y - d / 2, 0.35, w, h - 0.35, MAT['dark'], n=max(2, int(w / 0.8)))
    else:
        box(x, y, 0, w, d, h, MAT['stone'])
        box(x, y, h - 0.12, w + 0.1, d + 0.1, 0.14, MAT['stone2'])


def roofmat(age):
    return MAT['thatch'] if age == 1 else (MAT['shingle'] if age == 2 else MAT['tile'])


# ---------------------------------------------------------------- binalar (ön yüz -Y)
def b_hut(age):
    walls(age, 0, 0, 2.4, 2.0, 1.3)
    prism(0, 0, 1.3, 2.4, 2.0, 1.15, roofmat(age), 'x', over=0.22)
    door(-0.35, -1.0, 0 if age == 1 else 0.05, 0.5, 0.85, MAT['door'])
    if age >= 2:
        window(0.55, -1.0, 0.75, 0.35, 0.32, MAT['window'])
    if age == 3:
        box(0.75, 0.4, 1.6, 0.35, 0.35, 1.2, MAT['stone2'])
    flag(1.25, -0.75, 0, 2.6)


def b_storage(age):
    # açık depo: direkler, çatı, sandık ve fıçılar
    for px in (-1.3, 1.3):
        for py in (-0.9, 0.9):
            box(px, py, 0, 0.16, 0.16, 1.3, MAT['dark'])
    if age >= 2:
        box(0, 0.9, 0, 2.7, 0.15, 1.3, MAT['plaster'] if age == 2 else MAT['stone'])
    prism(0, 0, 1.3, 2.8, 2.0, 0.8, roofmat(age), 'x', over=0.18)
    for i, (cx, cy) in enumerate([(-0.8, -0.2), (-0.35, -0.3), (-0.6, 0.3)]):
        crate(cx, cy, 0, 0.42)
    crate(-0.6, -0.25, 0.42, 0.38)
    barrel(0.5, -0.2, 0)
    barrel(0.95, 0.15, 0)
    box(0.7, 0.45, 0, 0.6, 0.3, 0.25, MAT['hay'])
    flag(1.45, -1.0, 0, 2.2)


def b_tent(age):  # kışla
    if age == 1:
        cyl(0, 0.1, 0, 1.6, 1.9, MAT['hide'], n=10, r2=0.05)
        cyl(0, 0.1, 1.7, 0.08, 0.6, MAT['dark'], n=6)
        door(0, -1.45, 0, 0.6, 0.9, MAT['door'])
        for a in range(5):   # kazık çit
            box(-1.9 + a * 0.2, -1.4, 0, 0.1, 0.1, 0.7, MAT['logs'])
        # silah rafı
        box(1.6, -0.9, 0.0, 0.08, 0.08, 1.0, MAT['dark'])
        box(2.0, -0.9, 0.0, 0.08, 0.08, 1.0, MAT['dark'])
        box(1.8, -0.9, 0.8, 0.5, 0.06, 0.06, MAT['dark'])
        for i in range(3):
            cyl(1.68 + i * 0.12, -0.95, 0, 0.02, 1.5, MAT['dark'], n=5)
    else:
        walls(age, 0, 0.1, 3.6, 2.2, 1.5)
        prism(0, 0.1, 1.5, 3.6, 2.2, 1.0, roofmat(age), 'x', over=0.2)
        door(0, -1.0, 0.05, 0.8, 1.0, MAT['door'])
        for wx in (-1.1, 1.1):
            window(wx, -1.0, 0.8, 0.35, 0.35, MAT['window'])
        # kalkanlar
        for i, cm in enumerate([MAT['red'], MAT['blue'], MAT['red']]):
            cyl(-0.6 + i * 0.6, -1.08, 1.15, 0.17, 0.05, cm, n=12, rot=(math.radians(90), 0, 0))
        if age == 3:
            for bx in (-1.85, 1.85):
                box(bx, -0.95, 0, 0.45, 0.45, 2.2, MAT['stone2'])
                pyramid(bx, -0.95, 2.2, 0.45, 0.45, 0.5, MAT['tile'], over=0.06)
    flag(1.9 if age == 1 else 0.0, -0.9 if age == 1 else 0.1, 0 if age == 1 else 2.5, 2.4 if age == 1 else 1.0)


def b_tower(age):
    box(0, 0, 0, 1.7, 1.7, 3.6, MAT['stone'])
    box(0, 0, 3.6, 2.0, 2.0, 0.25, MAT['stone2'])
    crenels(0, 0, 3.85, 2.0, 2.0, MAT['stone'], s=0.3, h=0.3)
    door(0, -0.85, 0, 0.55, 0.9, MAT['door'])
    for z in (1.6, 2.7):
        window(0, -0.85, z, 0.18, 0.4, MAT['window'])
    if age >= 3:
        for px in (-0.65, 0.65):
            for py in (-0.65, 0.65):
                box(px, py, 3.85, 0.1, 0.1, 0.9, MAT['dark'])
        pyramid(0, 0, 4.7, 1.6, 1.6, 0.9, MAT['tile'], over=0.1)
    flag(0, 0, 5.4 if age >= 3 else 4.1, 1.0)


def b_smith(age):
    walls(age, -0.2, 0.2, 2.6, 2.0, 1.4)
    prism(-0.2, 0.2, 1.4, 2.6, 2.0, 0.9, roofmat(age), 'x', over=0.18)
    box(0.85, 0.6, 1.5, 0.45, 0.45, 1.5, MAT['stone2'])   # baca
    door(-0.6, -0.8, 0.05, 0.55, 0.9, MAT['door'])
    # açık ocak + örs
    box(0.7, -0.9, 0, 0.8, 0.6, 0.5, MAT['stone2'])
    box(0.7, -0.95, 0.5, 0.5, 0.4, 0.08, MAT['fire'])
    box(1.5, -1.0, 0, 0.25, 0.25, 0.35, MAT['dark'])
    box(1.5, -1.0, 0.35, 0.45, 0.2, 0.15, MAT['iron'])
    for i in range(3):
        cyl(-1.45 + i * 0.25, -0.9, 0, 0.04, 0.9, MAT['iron'], n=5)
    flag(-1.4, 1.0, 0, 2.6)


def b_temple(age):
    if age <= 2:
        box(0, 0.2, 0, 3.4, 2.6, 0.3, MAT['stone2'])
        walls(2 if age == 2 else 1, 0, 0.3, 2.6, 1.9, 1.5, logs_age1=False)
        prism(0, 0.3, 1.5, 2.6, 1.9, 0.8, roofmat(max(age, 2)), 'y', over=0.25)
        pyramid(0, 0.3, 2.3, 0.8, 0.8, 0.9, roofmat(max(age, 2)), over=0.05)
        door(0, -0.65, 0.3, 0.6, 1.0, MAT['door'])
        sphere(0, 0.3, 3.25, 0.12, MAT['gold'])
    else:
        for i, s in enumerate([3.8, 3.4, 3.0]):
            box(0, 0.2, i * 0.18, s, s * 0.8, 0.18, MAT['marble'])
        box(0, 0.35, 0.54, 2.6, 1.7, 1.6, MAT['marble'])
        for i in range(6):
            cyl(-1.25 + i * 0.5, -0.7, 0.54, 0.12, 1.6, MAT['marble'], n=10)
        box(0, -0.15, 2.14, 3.0, 2.0, 0.18, MAT['marble'])
        prism(0, -0.15, 2.32, 2.9, 1.9, 0.6, MAT['tile'], 'x', over=0.1)
        door(0, -0.52, 0.54, 0.6, 1.0, MAT['door'])
        sphere(0, 0.4, 2.9, 0.35, MAT['gold'], sz=0.8)
    flag(1.6, 0.9, 0, 2.9)


def b_market(age):
    box(0, 0.4, 0, 3.6, 1.2, 1.2, MAT['wood'] if age == 1 else (MAT['plaster'] if age == 2 else MAT['stone']))
    prism(0, 0.4, 1.2, 3.6, 1.2, 0.6, roofmat(age), 'x', over=0.15)
    cloths = [MAT['red'], MAT['yellow'], MAT['blue'], MAT['green']]
    for i in range(3):
        cx = -1.2 + i * 1.2
        for px in (cx - 0.5, cx + 0.5):
            box(px, -0.9, 0, 0.08, 0.08, 1.0, MAT['dark'])
        box(cx, -0.75, 0.0, 1.0, 0.5, 0.5, MAT['wood'])
        aw = prism(cx, -0.75, 1.0, 1.1, 0.8, 0.3, cloths[(i + age) % 4], 'x', over=0.05)
        # ürünler
        for k in range(3):
            sphere(cx - 0.3 + k * 0.3, -0.85, 0.58, 0.1, [MAT['red'], MAT['yellow'], MAT['green']][k])
    barrel(1.85, -0.3, 0)
    crate(-1.9, -0.3, 0, 0.4)
    flag(1.95, 0.9, 0, 2.6)


def b_castle(age):
    box(0, 0.3, 0, 5.2, 4.2, 2.6, MAT['stone'])
    crenels(0, 0.3, 2.6, 5.2, 4.2, MAT['stone'], s=0.34, h=0.34)
    box(0, 0.6, 0, 2.6, 2.2, 4.2, MAT['stone'])       # iç kule
    crenels(0, 0.6, 4.2, 2.6, 2.2, MAT['stone'], s=0.3, h=0.32)
    pyramid(0, 0.6, 4.55, 2.2, 1.8, 1.3, MAT['slate'] if age >= 4 else MAT['tile'], over=0.08)
    for px in (-2.6, 2.6):
        for py in (-1.8, 2.4):
            cyl(px, py, 0, 0.8, 3.6, MAT['stone'], n=14)
            cyl(px, py, 3.6, 0.95, 0.25, MAT['stone2'], n=14)
            cyl(px, py, 3.85, 0.85, 1.2, MAT['tile'] if age < 4 else MAT['slate'], n=14, r2=0.02)
    # kapı
    box(0, -1.8, 0, 1.4, 0.3, 1.6, MAT['stone2'])
    door(0, -1.95, 0, 0.9, 1.3, MAT['door'])
    for wx in (-1.5, 1.5):
        window(wx, -1.82, 1.5, 0.18, 0.45, MAT['window'])
    # sancaklar
    for bx in (-0.8, 0.8):
        box(bx, -1.86, 1.4, 0.4, 0.04, 0.9, MAT['red'])
    flag(0, 0.6, 5.85, 1.0)


def b_wonder(age):
    steps = [(8.4, 0.9), (7.0, 0.9), (5.6, 0.9), (4.2, 0.9), (2.8, 0.9)]
    z = 0
    for i, (s, h) in enumerate(steps):
        box(0, 0.3, z, s, s * 0.85, h, MAT['sand'])
        box(0, 0.3, z + h - 0.08, s + 0.12, s * 0.85 + 0.12, 0.1, MAT['marble'])
        z += h
    box(0, -2.8, 0, 1.4, 2.0, 2.6, MAT['sand'])   # ön merdiven
    for i in range(10):
        box(0, -3.6 + i * 0.18, i * 0.26, 1.2, 0.2, 0.06, MAT['marble'])
    box(0, 0.3, z, 1.6, 1.4, 1.2, MAT['marble'])
    pyramid(0, 0.3, z + 1.2, 1.6, 1.4, 1.2, MAT['gold'], over=0.05)
    for px in (-1.2, 1.2):
        cyl(px, -0.9, 0.9 * 4, 0.12, 1.0, MAT['gold'], n=8)
    flag(0, 0.3, z + 2.4, 1.0)


def b_archery(age):
    walls(age, -0.9, 0.5, 2.0, 1.6, 1.3)
    prism(-0.9, 0.5, 1.3, 2.0, 1.6, 0.8, roofmat(age), 'x', over=0.18)
    door(-0.9, -0.3, 0.05, 0.5, 0.85, MAT['door'])
    # çit ve hedefler
    for i in range(7):
        box(-2.0 + i * 0.6, -1.4, 0, 0.09, 0.09, 0.6, MAT['dark'])
    box(-0.2, -1.4, 0.45, 3.6, 0.06, 0.07, MAT['dark'])
    for (tx, ty) in [(1.0, -0.2), (1.8, 0.5)]:
        for lx in (-0.25, 0.25):
            box(tx + lx, ty, 0, 0.07, 0.07, 0.9, MAT['dark']).rotation_euler = (0, math.radians(-12 if lx < 0 else 12), 0)
        for k, (r, cm) in enumerate([(0.42, MAT['white']), (0.32, MAT['red']), (0.2, MAT['white']), (0.1, MAT['red'])]):
            cyl(tx, ty - 0.12 - k * 0.012, 1.0, r, 0.05, cm, n=20, rot=(math.radians(80), 0, 0))
    flag(-1.8, 1.2, 0, 2.6)


def b_stable(age):
    walls(age, 0, 0.2, 3.6, 2.2, 1.5)
    prism(0, 0.2, 1.5, 3.6, 2.2, 1.1, MAT['shingle'] if age == 1 else roofmat(age), 'x', over=0.2)
    for dx in (-0.9, 0.5):
        box(dx, -0.92, 0.0, 0.8, 0.06, 1.1, MAT['wood'])
        box(dx, -0.96, 0.0, 0.8, 0.04, 0.08, MAT['dark'])
        box(dx, -0.96, 1.05, 0.8, 0.04, 0.08, MAT['dark'])
    # yarım kapıdan bakan at başı
    sphere(0.5, -1.05, 1.0, 0.18, MAT['logs'], sz=1.3)
    box(0.5, -1.15, 0.85, 0.16, 0.2, 0.16, MAT['logs'])
    # saman balyaları + çit
    box(1.9, -0.6, 0, 0.6, 0.5, 0.4, MAT['hay'])
    box(1.9, -0.6, 0.4, 0.6, 0.5, 0.4, MAT['hay'])
    for i in range(5):
        box(-2.3 + i * 0.45, -1.5, 0, 0.08, 0.08, 0.55, MAT['dark'])
    box(-1.4, -1.5, 0.4, 1.9, 0.05, 0.06, MAT['dark'])
    flag(-1.95, 1.1, 0, 2.8)


def b_lumber(age):
    for px in (-1.1, 1.1):
        for py in (-0.2, 0.9):
            box(px, py, 0, 0.14, 0.14, 1.2, MAT['dark'])
    prism(0, 0.35, 1.2, 2.4, 1.3, 0.6, roofmat(age), 'x', over=0.15)
    # kütük yığını
    for row in range(3):
        for i in range(4 - row):
            cyl(-0.75 + i * 0.4 + row * 0.2, -0.25, 0.19 + row * 0.33, 0.19, 1.3, MAT['logs'], n=10,
                rot=(math.radians(90), 0, 0))
    # kütük kesme taburesi + balta
    cyl(1.3, -0.9, 0, 0.28, 0.4, MAT['logs'], n=12)
    box(1.3, -0.9, 0.4, 0.04, 0.5, 0.06, MAT['dark']).rotation_euler = (math.radians(30), 0, 0)
    box(1.3, -1.12, 0.5, 0.18, 0.05, 0.14, MAT['iron'])
    flag(1.35, 1.0, 0, 2.2)


def b_mine(age):
    # kaya tepecik
    sphere(-0.3, 0.5, 0, 1.7, MAT['rock'], sz=0.7)
    sphere(0.9, 0.7, 0, 1.0, MAT['rock'], sz=0.75)
    # ahşap giriş
    box(-0.3, -0.9, 0, 0.9, 0.5, 1.0, MAT['door'])
    for px in (-0.8, 0.2):
        box(px, -1.15, 0, 0.14, 0.14, 1.15, MAT['wood'])
    box(-0.3, -1.15, 1.1, 1.2, 0.16, 0.14, MAT['wood'])
    # vagon ve ray
    box(0.9, -1.1, 0.12, 0.7, 0.5, 0.35, MAT['wood'])
    for wx in (0.65, 1.15):
        cyl(wx, -1.36, 0.12, 0.12, 0.06, MAT['iron'], n=10, rot=(math.radians(90), 0, 0))
    for k, cm in enumerate([MAT['gold'], MAT['rock'], MAT['gold']]):
        sphere(0.75 + k * 0.15, -1.1, 0.5, 0.11, cm)
    flag(1.4, 0.2, 0.6, 2.0)


def b_mill(age):
    # gövde (kanatları oyun çizer)
    cyl(0, 0.2, 0, 1.05, 2.8, MAT['stone'] if age >= 3 else (MAT['plaster'] if age == 2 else MAT['wood']), n=12, r2=0.72)
    cyl(0, 0.2, 2.8, 0.82, 0.8, roofmat(age), n=12, r2=0.05)
    door(0, -0.82, 0, 0.45, 0.85, MAT['door'])
    window(0.0, -0.66, 1.7, 0.22, 0.3, MAT['window'])
    cyl(0, -0.66, 2.4, 0.13, 0.25, MAT['dark'], n=8, rot=(math.radians(90), 0, 0))
    e = bpy.data.objects.new('HUB', None)
    e.location = (0, -0.75, 2.4)
    bpy.context.scene.collection.objects.link(e)
    for i, (sx, sy) in enumerate([(0.9, -0.7), (-0.95, -0.55)]):
        sphere(sx, sy, 0.0, 0.25, MAT['canvas'], sz=1.2)
    flag(-1.0, 0.8, 0, 2.2)


def b_hearth(age):
    """Köy merkezi (ana ev): çağa göre kütük uzun ev, ahşap iskeletli konak, taş salon."""
    if age == 1:
        box(0, 0.4, 0, 4.4, 3.0, 1.6, MAT['logs'])
        prism(0, 0.4, 1.6, 4.4, 3.0, 1.7, MAT['thatch'], 'x', over=0.3)
        box(-1.0, -1.1, 0, 1.4, 0.06, 0.1, MAT['dark'])
        # sundurma
        for px in (-0.9, 0.9):
            box(px, -1.55, 0, 0.14, 0.14, 1.3, MAT['dark'])
        prism(0, -1.55, 1.3, 2.2, 0.9, 0.35, MAT['thatch'], 'x', over=0.1)
        door(0, -1.1, 0, 0.8, 1.1, MAT['door'])
        for wx in (-1.6, 1.6):
            window(wx, -1.1, 0.7, 0.35, 0.3, MAT['window'])
        box(1.3, 0.9, 2.2, 0.45, 0.45, 1.6, MAT['stone2'])   # baca
        hub = (1.3, 0.9, 3.85)
        # odun yığını ve fıçılar
        for row in range(2):
            for i in range(3 - row):
                cyl(-2.6 + i * 0.36 + row * 0.18, -0.6, 0.17 + row * 0.3, 0.17, 1.0, MAT['logs'], n=10, rot=(math.radians(90), 0, 0))
        barrel(2.6, -0.6, 0)
        flag(-2.3, 1.6, 0, 3.4)
    elif age == 2:
        box(0, 0.4, 0, 4.8, 3.2, 0.4, MAT['stone2'])
        box(0, 0.4, 0.4, 4.6, 3.0, 2.4, MAT['plaster'])
        timbers(0, 0.4 - 1.5, 0.4, 4.6, 2.4, MAT['dark'], n=6)
        prism(0, 0.4, 2.8, 4.6, 3.0, 1.6, MAT['shingle'], 'x', over=0.3)
        # yan kanat
        box(-2.9, 0.6, 0.0, 1.4, 2.0, 1.8, MAT['plaster'])
        prism(-2.9, 0.6, 1.8, 1.4, 2.0, 0.9, MAT['shingle'], 'y', over=0.15)
        door(0, -1.1, 0.4, 0.9, 1.3, MAT['door'])
        for wx in (-1.5, 1.5):
            window(wx, -1.1, 1.0, 0.4, 0.45, MAT['window'])
            window(wx, -1.1, 2.0, 0.35, 0.35, MAT['window'])
        box(1.5, 1.0, 3.0, 0.5, 0.5, 1.8, MAT['stone2'])
        hub = (1.5, 1.0, 4.85)
        barrel(2.7, -0.7, 0)
        crate(2.4, -1.1, 0, 0.4)
        flag(0, 0.4, 4.4, 1.2)
    else:
        box(0, 0.4, 0, 5.2, 3.6, 2.6, MAT['stone'])
        box(0, 0.4, 2.5, 5.4, 3.8, 0.2, MAT['stone2'])
        prism(0, 0.4, 2.7, 5.2, 3.6, 1.5, MAT['slate'] if age >= 4 else MAT['tile'], 'x', over=0.25)
        # ön kule
        box(0, -1.2, 0, 1.8, 1.4, 3.8, MAT['stone'])
        crenels(0, -1.2, 3.8, 1.8, 1.4, MAT['stone'], s=0.26, h=0.28)
        pyramid(0, -1.2, 4.08, 1.5, 1.1, 1.3, MAT['slate'] if age >= 4 else MAT['tile'], over=0.08)
        door(0, -1.9, 0, 0.9, 1.4, MAT['door'])
        window(0, -1.9, 2.4, 0.25, 0.5, MAT['window'])
        for wx in (-1.9, 1.9):
            window(wx, -1.4, 1.1, 0.35, 0.5, MAT['window'])
            box(wx, -1.45, 1.8, 0.45, 0.04, 0.8, MAT['red'])
        box(1.9, 1.2, 2.9, 0.5, 0.5, 1.6, MAT['stone2'])
        hub = (1.9, 1.2, 4.55)
        if age >= 4:
            sphere(0, -1.2, 5.45, 0.18, MAT['gold'])
        flag(0, -1.2, 5.4, 1.0)
    e = bpy.data.objects.new('HUB', None)
    e.location = hub
    bpy.context.scene.collection.objects.link(e)


def b_workshop(age):
    walls(max(age, 2), -0.4, 0.4, 3.4, 2.2, 1.7)
    prism(-0.4, 0.4, 1.7, 3.4, 2.2, 1.1, roofmat(age), 'x', over=0.2)
    box(-0.4, -0.74, 0, 1.6, 0.08, 1.4, MAT['door'])
    for px in (-1.25, 0.45):
        box(px, -0.78, 0, 0.14, 0.1, 1.5, MAT['dark'])
    # yarım kalmış taş atar, tekerlek ve kütükler
    box(1.9, -0.8, 0.3, 1.0, 0.6, 0.12, MAT['wood'])
    for wx in (1.55, 2.25):
        cyl(wx, -1.13, 0.27, 0.27, 0.08, MAT['logs'], n=12, rot=(math.radians(90), 0, 0))
    box(1.75, -0.8, 0.42, 0.1, 0.1, 0.8, MAT['dark'])
    box(2.1, -0.8, 0.75, 1.1, 0.08, 0.08, MAT['wood'])
    for i in range(3):
        sphere(2.0 + (i % 2) * 0.35, 0.2 + i * 0.25, 0.16, 0.2, MAT['rock'])
    for i in range(3):
        cyl(-2.45, -0.1 + i * 0.36, 0.17, 0.17, 0.9, MAT['logs'], n=10, rot=(0, math.radians(90), 0))
    flag(-2.0, -0.7, 0, 3.0)


def b_university(age):
    box(0, 0.3, 0, 4.2, 2.9, 0.25, MAT['marble'])
    box(-0.5, 0.5, 0.25, 2.9, 2.0, 1.9, MAT['stone'])
    prism(-0.5, 0.5, 2.15, 2.9, 2.0, 1.0, MAT['slate'], 'x', over=0.2)
    for i in range(4):
        cyl(-1.65 + i * 0.75, -0.7, 0.25, 0.1, 1.5, MAT['marble'], n=10)
    box(-0.5, -0.65, 1.75, 2.6, 0.5, 0.16, MAT['marble'])
    door(-0.5, -0.5, 0.25, 0.6, 1.1, MAT['door'])
    # gözlem kulesi + kubbe
    cyl(1.45, 0.4, 0.25, 0.72, 2.9, MAT['stone'], n=16)
    cyl(1.45, 0.4, 3.15, 0.82, 0.18, MAT['marble'], n=16)
    sphere(1.45, 0.4, 3.3, 0.72, MAT['slate'], sz=0.85)
    sphere(1.45, 0.4, 3.95, 0.1, MAT['gold'])
    for z in (1.1, 2.2):
        window(1.45, -0.3, z, 0.25, 0.45, MAT['window'])
    flag(-1.9, 1.3, 0, 3.4)


BUILDINGS = {
    'workshop': (b_workshop, [3]),
    'university': (b_university, [3]),
    'hearth': (b_hearth, [1, 2, 3, 4]),
    'hut': (b_hut, [1, 2, 3]),
    'storage': (b_storage, [1, 2, 3]),
    'tent': (b_tent, [1, 2, 3]),
    'tower': (b_tower, [3]),
    'smith': (b_smith, [1, 2, 3]),
    'temple': (b_temple, [2, 3]),
    'market': (b_market, [1, 2, 3]),
    'castle': (b_castle, [3, 4]),
    'wonder': (b_wonder, [4]),
    'archery': (b_archery, [2, 3]),
    'stable': (b_stable, [2, 3]),
    'lumber': (b_lumber, [1, 2, 3]),
    'mine': (b_mine, [1, 2, 3]),
    'mill': (b_mill, [1, 2, 3]),
}



# ---------------------------------------------------------------- duvar parçaları
CELL = 24 / 14.0        # oyundaki duvar hücresi (24 birim), 1 BU = 14 oyun birimi
DIRS8 = {'e': 0, 'ne': 45, 'n': 90, 'nw': 135, 'w': 180, 'sw': 225, 's': 270, 'se': 315}
NOSHADOW = set()
TH, WH = 0.86, 1.0      # taş duvar kalınlığı, yüksekliği


def turned(objs, deg):
    for o in objs:
        o.rotation_euler.z += math.radians(deg)
        c, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
        x, y = o.location.x, o.location.y
        o.location.x, o.location.y = x * c - y * s_, x * s_ + y * c


def w_arm(d, stone, x0=0.0):
    """Merkezden komşu hücrenin sınırına uzanan kol."""
    diag = len(d) == 2
    L = CELL / 2 * (math.sqrt(2) if diag else 1)
    x1 = L + 0.01
    ob = []
    if stone:
        ob.append(box((x0 + x1) / 2, 0, 0, x1 - x0, TH, WH, MAT['stone']))
        ob.append(box((x0 + x1) / 2, 0, WH - 0.09, x1 - x0, TH + 0.1, 0.1, MAT['stone2']))
        ob.append(box((x0 + x1) / 2, 0, WH, x1 - x0, TH - 0.36, 0.03, MAT['sand']))
        n = 3 if diag else 2
        for i in range(n):
            px = (i + 0.5) * L / n
            if px < x0 + 0.1:
                continue
            for sy in (-1, 1):
                ob.append(box(px, sy * (TH / 2 - 0.07), WH, 0.24, 0.18, 0.24, MAT['stone']))
    else:
        n = 4 if diag else 3
        for i in range(n):
            px = (i + 0.5) * L / n
            h = 1.15 + 0.12 * ((i * 7 + 3) % 3)
            ob.append(cyl(px, 0, 0, 0.135, h, MAT['wood'], n=8))
            ob.append(cyl(px, 0, h, 0.135, 0.24, MAT['hay'], n=8, r2=0.01))
        for z in (0.35, 0.85):
            ob.append(box(x1 / 2, -0.13, z, x1, 0.07, 0.09, MAT['dark']))
            ob.append(box(x1 / 2, 0.13, z, x1, 0.07, 0.09, MAT['dark']))
    turned(ob, DIRS8[d])


def w_center():
    cyl(0, 0, 0, TH / 2, WH, MAT['stone'], n=20)
    cyl(0, 0, WH - 0.09, TH / 2 + 0.05, 0.1, MAT['stone2'], n=20)
    cyl(0, 0, WH, TH / 2 - 0.18, 0.03, MAT['sand'], n=20)


def w_tower():
    cyl(0, 0, 0, 0.72, 0.25, MAT['stone2'], n=10)
    cyl(0, 0, 0, 0.64, 1.75, MAT['stone'], n=10)
    cyl(0, 0, 1.7, 0.74, 0.16, MAT['stone2'], n=10)
    for i in range(8):
        a = i * math.pi / 4
        o = box(0.6, 0, 1.86, 0.2, 0.3, 0.27, MAT['stone'])
        turned([o], math.degrees(a))
    box(0, -0.62, 0.95, 0.09, 0.06, 0.4, MAT['window'])
    flag(0.0, 0, 1.8, 1.0)


def w_post():
    cyl(0, 0, 0, 0.21, 1.55, MAT['logs'], n=10)
    cyl(0, 0, 1.55, 0.23, 0.3, MAT['thatch'], n=10, r2=0.02)
    flag(0.12, 0, 1.4, 0.95)


def w_gate(stone, vert, opened):
    ob0 = set(bpy.context.scene.objects)
    hw = CELL / 2
    if stone:
        for sx in (-1, 1):
            box(sx * (hw - 0.2), 0, 0, 0.42, 1.05, 1.9, MAT['stone'])
            box(sx * (hw - 0.2), 0, 1.85, 0.52, 1.15, 0.12, MAT['stone2'])
            for sy in (-1, 0, 1):
                box(sx * (hw - 0.2), sy * 0.44, 1.97, 0.4, 0.2, 0.22, MAT['stone'])
        box(0, 0, 1.4, CELL - 0.7, 0.9, 0.38, MAT['stone'])
        for i in (-1, 1):
            for sy in (-1, 1):
                box(i * 0.24, sy * 0.38, 1.78, 0.22, 0.14, 0.2, MAT['stone'])
    else:
        for sx in (-1, 1):
            cyl(sx * (hw - 0.17), 0, 0, 0.17, 2.0, MAT['logs'], n=10)
            cyl(sx * (hw - 0.17), 0, 2.0, 0.19, 0.25, MAT['thatch'], n=10, r2=0.02)
        box(0, 0, 1.5, CELL - 0.2, 0.2, 0.2, MAT['dark'])
        prism(0, 0, 1.7, CELL - 0.5, 0.4, 0.3, MAT['thatch'], 'x', over=0.1)
    # kapı kanatları (merkezden açılır)
    dw = hw - 0.36
    for sx in (-1, 1):
        H = 1.38
        if opened:
            box(sx * (dw - 0.02), 0.38, 0.02, 0.08, dw, H, MAT['wood'])
        else:
            box(sx * dw / 2, -0.12, 0.02, dw - 0.02, 0.1, H, MAT['wood'])
            for z in (0.3, 0.95):
                box(sx * dw / 2, -0.19, z, dw - 0.04, 0.04, 0.09, MAT['iron'])
    ob = [o for o in bpy.context.scene.objects if o not in ob0]
    if vert:
        turned(ob, 90)
    flag(0, hw - 0.2 if vert else 0, 1.9, 0.9) if vert else flag(hw - 0.2, 0, 1.9, 0.9)


def b_farm(stage):
    soil = mat('soil', (0.36, 0.22, 0.12), 0.95, 'plain', 5, (0.26, 0.15, 0.08))
    ridge = mat('ridge', (0.46, 0.30, 0.17), 0.95, 'plain', 8, (0.34, 0.21, 0.11))
    grn = mat('sprout', (0.35, 0.58, 0.18), 0.9, 'plain', 5, (0.22, 0.42, 0.10))
    gold = mat('wheat', (0.93, 0.74, 0.25), 0.9, 'plain', 5, (0.74, 0.52, 0.14))
    S = 3.5
    box(0, 0, 0, S, S, 0.06, soil)
    rows = 7
    for r in range(rows):
        y = -S / 2 + 0.3 + r * (S - 0.6) / (rows - 1)
        cyl(0, y, 0.05, 0.12, (S - 0.24) / 1.35, ridge, n=8, rot=(0, math.radians(90), 0))
        if stage == 0:
            continue
        for i in range(15):
            x = -S / 2 + 0.28 + i * (S - 0.56) / 14 + random.uniform(-0.05, 0.05)
            yy = y + random.uniform(-0.05, 0.05)
            if stage == 1:
                cyl(x, yy, 0.12, 0.09, 0.2, grn, n=5, r2=0.01)
            elif stage == 2:
                cyl(x, yy, 0.1, 0.05, 0.34, grn, n=5, r2=0.11)
            else:
                h = random.uniform(0.3, 0.42)
                cyl(x, yy, 0.1, 0.05, h, gold, n=5, r2=0.12)
                cyl(x, yy, 0.1 + h, 0.12, 0.13, gold, n=5, r2=0.02)
    e = S / 2 + 0.06
    for i in range(5):
        t = -e + i * 2 * e / 4
        for px, py in ((t, e), (-e, t), (e, t)):
            cyl(px, py, 0, 0.055, 0.5, MAT['dark'], n=6)
    box(0, e, 0.33, 2 * e, 0.05, 0.07, MAT['logs'])
    for sx in (-e, e):
        box(sx, 0, 0.33, 0.05, 2 * e, 0.07, MAT['logs'])
    # korkuluk
    cyl(1.0, 0.7, 0, 0.05, 1.15, MAT['dark'], n=6)
    box(1.0, 0.7, 0.78, 0.75, 0.07, 0.07, MAT['dark'])
    box(1.0, 0.7, 0.5, 0.32, 0.2, 0.42, MAT['red'])
    sphere(1.0, 0.7, 1.12, 0.15, MAT['canvas'])
    cyl(1.0, 0.7, 1.2, 0.26, 0.05, MAT['thatch'], n=10)
    cyl(1.0, 0.7, 1.22, 0.14, 0.18, MAT['thatch'], n=10, r2=0.06)
    flag(-e, -e, 0, 1.1)


def b_dock(d, age):
    # iskele
    L0, L1 = 0.8, 3.55
    ob = [box((L0 + L1) / 2, 0, 0.16, L1 - L0, 1.05, 0.1, MAT['wood'])]
    for i in range(4):
        for sy in (-0.5, 0.5):
            ob.append(cyl(L0 + 0.35 + i * 0.75, sy, 0, 0.085, 0.52, MAT['logs'], n=8))
    ob.append(cyl(L1 - 0.3, 0.3, 0.26, 0.17, 0.36, MAT['wood'], n=10))
    ob.append(box(L1 - 0.75, 0.28, 0.26, 0.34, 0.34, 0.3, MAT['logs']))
    ob.append(box(L1 - 0.2, -0.35, 0.26, 0.08, 0.08, 0.85, MAT['dark']))
    ob.append(sphere(L1 - 0.2, -0.35, 1.15, 0.12, MAT['fire']))
    turned(ob, DIRS8[d])
    # depo
    a = math.radians(DIRS8[d])
    hx, hy = -0.35 * math.cos(a), -0.35 * math.sin(a)
    walls(age, hx, hy, 1.9, 1.45, 1.05)
    prism(hx, hy, 1.05, 1.9, 1.45, 0.85, roofmat(age), 'x', over=0.18)
    door(hx, hy - 0.73, 0.03, 0.62, 0.8, MAT['door'])
    # vinç
    cx, cy = hx - 1.25, hy + 0.1
    cyl(cx, cy, 0, 0.08, 1.7, MAT['dark'], n=8)
    box(cx + 0.02, cy - 0.35, 1.6, 0.09, 1.0, 0.09, MAT['dark'])
    cyl(cx + 0.02, cy - 0.8, 0.75, 0.015, 0.85, MAT['canvas'], n=5)
    box(cx + 0.02, cy - 0.8, 0.5, 0.28, 0.28, 0.26, MAT['wood'])
    barrel(hx + 0.75, hy - 0.98, 0, 0.15)
    flag(hx + 1.05, hy + 0.55, 0, 2.5)


EXTRA = {}
for _d in DIRS8:
    for _s in (True, False):
        EXTRA[f"w{'s' if _s else 'p'}_{_d}"] = (lambda d=_d, s=_s: w_arm(d, s))
        NOSHADOW.add(f"w{'s' if _s else 'p'}_{_d}")
    EXTRA[f'dock{_d}_1'] = (lambda d=_d: b_dock(d, 1))
    EXTRA[f'dock{_d}_2'] = (lambda d=_d: b_dock(d, 2))
    EXTRA[f'dock{_d}_3'] = (lambda d=_d: b_dock(d, 3))
for _d in ('sw', 's', 'se'):
    EXTRA[f'wsx_{_d}'] = (lambda d=_d: w_arm(d, True, 0.62))
    NOSHADOW.add(f'wsx_{_d}')
EXTRA['ws_c'] = w_center
NOSHADOW.add('ws_c')
EXTRA['ws_t'] = w_tower
EXTRA['wp_t'] = w_post
for _s in (True, False):
    for _v in (True, False):
        for _o in (True, False):
            EXTRA[f"gate{'s' if _s else 'p'}{'v' if _v else 'h'}{'o' if _o else 'c'}"] = (
                lambda s=_s, v=_v, o=_o: w_gate(s, v, o))
for _i in range(4):
    EXTRA[f'farm_{_i}'] = (lambda i=_i: b_farm(i))


def setup_camera_and_fit(margin=0.25):
    """Tüm nesneleri ve gölgelerini kapsayan ortografik kamera; anchor (0,0,0)."""
    sc = bpy.context.scene
    R = Vector((1, 0, 0))
    U = Vector((0, math.cos(math.radians(40)), math.sin(math.radians(40))))
    pts = []
    deps = bpy.context.evaluated_depsgraph_get()
    for o in sc.objects:
        if o.type != 'MESH' or o.name == 'ground':
            continue
        oe = o.evaluated_get(deps)
        me = oe.to_mesh()
        for v in me.vertices:
            p = oe.matrix_world @ v.co
            pts.append(p)
            if p.z > 0.01:   # gölgenin yere düştüğü nokta
                t = -p.z / SUN_DIR.z
                pts.append(p + SUN_DIR * t)
        oe.to_mesh_clear()
    xs = [p.dot(R) for p in pts]
    ys = [p.dot(U) for p in pts]
    x0, x1 = min(xs) - margin, max(xs) + margin
    y0, y1 = min(ys) - margin, max(ys) + margin
    w, h = x1 - x0, y1 - y0
    cam = bpy.data.cameras.new('cam')
    cam.type = 'ORTHO'
    cam.ortho_scale = max(w, h)
    co = bpy.data.objects.new('cam', cam)
    sc.collection.objects.link(co)
    sc.camera = co
    cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
    F = Vector((0, math.cos(EL), -math.sin(EL)))   # bakış yönü
    center = R * cx + U * cy
    co.location = center - F * 30
    co.rotation_euler = (math.radians(40), 0, 0)
    sc.render.resolution_x = max(8, int(round(w * PX_PER_BU)))
    sc.render.resolution_y = max(8, int(round(h * PX_PER_BU)))
    sc.render.resolution_percentage = 100
    cam.sensor_fit = 'HORIZONTAL' if w >= h else 'VERTICAL'

    def px(p):
        return ((p.dot(R) - x0) * PX_PER_BU, (y1 - p.dot(U)) * PX_PER_BU)

    return px


def _soften_shadow(full_path, obj_path, k=0.5):
    full = bpy.data.images.load(full_path)
    obj = bpy.data.images.load(obj_path)
    fp = list(full.pixels)
    op = obj.pixels[:]
    for i in range(0, len(fp), 4):
        oa = op[i + 3]
        if oa < 0.999:
            # nesne yoksa (ya da kenarı) bu piksel gölgedir
            sa = fp[i + 3]
            shadow = max(0.0, sa - oa) * k
            a = oa + shadow * (1 - oa)
            if a > 0:
                for c in range(3):
                    fp[i + c] = (op[i + c] * oa) / a if oa > 0 else 0.0
            fp[i + 3] = a
    full.pixels[:] = fp
    full.filepath_raw = full_path
    full.file_format = 'PNG'
    full.save()
    bpy.data.images.remove(full)
    bpy.data.images.remove(obj)
    os.remove(obj_path)


def render_one(name, fn, age, key=None):
    global MAT
    reset()
    _mats.clear()
    MAT = M()
    random.seed(1)
    fn() if key else fn(age)
    # yükseklikleri biraz abart: eğik kamerada ön yüzler daha iyi görünsün
    for o in bpy.context.scene.objects:
        if o.name in ('ground', 'sun'):
            continue
        o.location.z *= 1.35
        o.scale.z *= 1.35
    bpy.context.view_layer.update()
    px = setup_camera_and_fit()
    sc = bpy.context.scene
    out = os.path.join(OUT, f'{key or name + "_" + str(age)}.png')
    # 1) gölgeli çekim, 2) sadece nesne (gölgesiz) → gölgeyi yarı saydam yap
    sc.render.filepath = out
    g = sc.objects['ground']
    if key in NOSHADOW:
        g.hide_render = True
    bpy.ops.render.render(write_still=True)
    g.hide_render = True
    obj_out = out.replace('.png', '_obj.png')
    sc.render.filepath = obj_out
    if key not in NOSHADOW:
        bpy.ops.render.render(write_still=True)
        _soften_shadow(out, obj_out)
    g.hide_render = False
    info = {
        'w': sc.render.resolution_x,
        'h': sc.render.resolution_y,
        'ax': round(px(Vector((0, 0, 0)))[0], 1),
        'ay': round(px(Vector((0, 0, 0)))[1], 1),
    }
    f = sc.objects.get('FLAG')
    if f:
        fx, fy = px(f.location)
        info['fx'], info['fy'] = round(fx, 1), round(fy, 1)
    hub = sc.objects.get('HUB')
    if hub:
        hx, hy = px(hub.location)
        info['hx'], info['hy'] = round(hx, 1), round(hy, 1)
    return info


if __name__ == '__main__':
    man_path = os.path.join(OUT, 'manifest.json')
    manifest = json.load(open(man_path)) if os.path.exists(man_path) else {}
    for name, (fn, ages) in BUILDINGS.items():
        if ONLY and name not in ONLY:
            continue
        for age in ages:
            manifest[f'{name}_{age}'] = render_one(name, fn, age)
            print('OK', name, age, manifest[f'{name}_{age}'])
    for key, fn in EXTRA.items():
        if ONLY and not any(key.startswith(p) for p in ONLY):
            continue
        manifest[key] = render_one(key, fn, 0, key=key)
        print('OK', key, manifest[key], flush=True)
    manifest['_ppu'] = PX_PER_BU / 10.0   # oyun birimi başına piksel
    json.dump(manifest, open(man_path, 'w'), indent=1)
