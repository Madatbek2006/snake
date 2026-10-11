# ============================================================================
# ПАРЯЩИЙ ОСТРОВ КЛАССИКИ — мультяшная диорама с запечённым светом
# ============================================================================
# Остров, рощи, кусты с цветами, грибы, камни, облака и малые островки
# собираются здесь ОДНИМ языком форм (пухлые сглаженные объёмы, градиент
# снизу вверх, сочная палитра) — как в Clash Royale. Окружение неподвижно,
# поэтому свет, мягкие тени и затенение в складках ЗАПЕКАЮТСЯ (Cycles) в
# текстуры, а игра рисует их без освещения движка (Material unlit).
#
# Диорама строится вокруг арены конкретного размера (kClassicSizes в игре:
# 11, 15, 21, 27 клеток по 1.5) — у каждого размера своя.
#
# Координаты: Blender X = игра X, Blender Y = −(игра Z), Blender Z = игра Y.
# Верх пола арены — z=0 (пол рисует игра), шапка острова — z=−0.3.
#
# Запуск:
#   Blender --background --factory-startup --python build_classic_island.py \
#       -- --cells 15 --preview <папка>      # быстрые превью из камер игры
#   Blender ... -- --cells 15 --bake         # запечь и выгрузить GLB
import argparse
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
MODELS = os.path.join(HERE, "..", "..", "assets", "models")

CELL = 1.5
TOP = -0.02         # шапка острова (игра Y): вровень с поляной поля
WALL_H = 1.2        # стены арены (рисует игра) — для превью


# ── Палитра (sRGB) ──────────────────────────────────────────────────────────
def lin(hexv):
    """sRGB hex → линейный RGBA для нод Blender."""
    out = []
    for i in (16, 8, 0):
        c = ((hexv >> i) & 0xFF) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


PAL = {
    "grass_lo": 0x55A836, "grass_hi": 0x7FC94A, "grass_patch": 0x8DD255,
    "lip": 0x4C9E33,
    "dirt_hi": 0xC07A45, "dirt_lo": 0x8A4E2E,
    "rock_hi": 0xB3B4D6, "rock_lo": 0x6B6C9C,
    "trunk": 0x9A623D,
    "leaf_lo": 0x237A34, "leaf_hi": 0xA9EA62,
    "pine_lo": 0x1F7D5A, "pine_hi": 0x5FD08A,
    "bush_lo": 0x3A9F3E, "bush_hi": 0x92E266,
    "cloud_hi": 0xFFFFFF, "cloud_lo": 0xBFD0FF,
    # шляпка — рыжая, как у боровика: красная путалась с яблоком-едой
    "cap": 0xC8803F, "stem": 0xF6E7C9, "dot": 0xFFF3DC,
    "moss": 0x7FD04E,
    "fl_pink": 0xFF7FB3, "fl_yellow": 0xFFD84A, "fl_white": 0xFFFFFF,
    "fl_purple": 0xB884FF, "fl_center": 0xFFB13B,
    "wall_hi": 0xD9D6EA, "wall_lo": 0x9591B8, "cap_stone": 0xEDEBF7,
    "crystal": 0x3FF0D8,
    # поляна поля: утоптанная земля, клетки — еле заметной «стрижкой»
    "clear_a": 0xCDC57F, "clear_b": 0xC6BE78, "clear_grass": 0x9CC45A,
    "clear_dirt": 0xD9B886,
    "bark_lo": 0x6E4026, "bark_hi": 0xA36A3F, "wood_end": 0xE8C48C,
    # прокси арены (только превью; в игре её рисует движок)
    "floor_a": 0xEBCF95, "floor_b": 0xD8B072, "wall": 0xC98F5E,
}


# ── Материалы ───────────────────────────────────────────────────────────────
_mats = {}


def ramp_mat(name, lo, hi, *, noise_col=None, noise_scale=3.0, axis="Z",
             stripes=None):
    """Матовый материал с градиентом по высоте объекта (Generated Z) от [lo]
    к [hi]; [noise_col] — пятна поверх (трава), [stripes] — полосы (земля)."""
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nodes, links = nt.nodes, nt.links
    bsdf = nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    tc = nodes.new("ShaderNodeTexCoord")
    sep = nodes.new("ShaderNodeSeparateXYZ")
    links.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = lin(PAL[lo])
    ramp.color_ramp.elements[1].color = lin(PAL[hi])
    links.new(sep.outputs[axis], ramp.inputs[0])
    col = ramp.outputs[0]
    if stripes is not None:
        wave = nodes.new("ShaderNodeTexWave")
        wave.wave_type = "BANDS"
        wave.bands_direction = "Z"
        wave.inputs["Scale"].default_value = stripes
        wave.inputs["Distortion"].default_value = 2.0
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        mix.blend_type = "MULTIPLY"
        mix.inputs["Factor"].default_value = 0.18
        links.new(col, mix.inputs[6])
        links.new(wave.outputs["Color"], mix.inputs[7])
        col = mix.outputs[2]
    if noise_col is not None:
        nz = nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = noise_scale
        links.new(tc.outputs["Object"], nz.inputs["Vector"])
        cr = nodes.new("ShaderNodeValToRGB")
        cr.color_ramp.elements[0].position = 0.5
        cr.color_ramp.elements[1].position = 0.68
        links.new(nz.outputs["Fac"], cr.inputs[0])
        soft = nodes.new("ShaderNodeMath")
        soft.operation = "MULTIPLY"
        soft.inputs[1].default_value = 0.55   # пятна — намёк, не камуфляж
        links.new(cr.outputs[0], soft.inputs[0])
        mix = nodes.new("ShaderNodeMix")
        mix.data_type = "RGBA"
        links.new(soft.outputs[0], mix.inputs["Factor"])
        links.new(col, mix.inputs[6])
        mix.inputs[7].default_value = lin(PAL[noise_col])
        col = mix.outputs[2]
    links.new(col, bsdf.inputs["Base Color"])
    _mats[name] = m
    return m


def flat_mat(name, key, glow=0.0):
    if name in _mats:
        return _mats[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = lin(PAL[key])
    if glow > 0:
        bsdf.inputs["Emission Color"].default_value = lin(PAL[key])
        bsdf.inputs["Emission Strength"].default_value = glow
    bsdf.inputs["Roughness"].default_value = 1.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    _mats[name] = m
    return m


# ── Геометрические кирпичики ────────────────────────────────────────────────
def link(ob, coll):
    coll.objects.link(ob)
    return ob


def mesh_ob(name, bm, mat, coll, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    if isinstance(mat, list):
        for mm in mat:
            ob.data.materials.append(mm)
    else:
        ob.data.materials.append(mat)
    return link(ob, coll)


def blob(name, loc, size, mat, coll, *, subdiv=2, lump=0.12, seed=0,
         squash=1.0):
    """Пухлый шар: икосфера с мягкой неровностью (крона, куст, облако)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=subdiv, radius=1.0)
    off = Vector((seed * 3.1, seed * 1.7, seed * 2.3))
    for v in bm.verts:
        n = noise.noise(v.co * 1.6 + off)
        v.co *= 1.0 + lump * n
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2] * squash
        v.co += Vector(loc)
    return mesh_ob(name, bm, mat, coll)


def cone_mesh(bm, base, r0, r1, h, seg=10, bend=(0, 0)):
    """Конус/цилиндр (ствол) с изгибом [bend] к верху."""
    rings = 5
    vs = []
    for k in range(rings + 1):
        t = k / rings
        r = r0 + (r1 - r0) * t
        cx = base[0] + bend[0] * t * t
        cy = base[1] + bend[1] * t * t
        z = base[2] + h * t
        vs.append([bm.verts.new((cx + math.cos(2 * math.pi * i / seg) * r,
                                 cy + math.sin(2 * math.pi * i / seg) * r, z))
                   for i in range(seg)])
    for k in range(rings):
        for i in range(seg):
            j = (i + 1) % seg
            bm.faces.new((vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]))
    return vs


def trunk(name, base, h, r, coll, rnd):
    bm = bmesh.new()
    bend = (rnd.uniform(-0.2, 0.2) * h * 0.2,
            rnd.uniform(-0.2, 0.2) * h * 0.2)
    cone_mesh(bm, base, r, r * 0.55, h, seg=9, bend=bend)
    mesh_ob(name, bm, flat_mat("trunk", "trunk"), coll)
    return (base[0] + bend[0], base[1] + bend[1], base[2] + h)


def merge_blobs(objs, name, voxel, tris):
    """Слить пересекающиеся шары в ОДНУ замкнутую оболочку (voxel remesh) и
    проредить до [tris]. Без этого внутренние поверхности шаров при
    запекании чернеют, а после прореживания торчат наружу трещинами и
    пятнами на кронах."""
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.view_layer.objects.active
    ob.name = name
    rm = ob.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = voxel
    rm.adaptivity = 0.0
    bpy.ops.object.modifier_apply(modifier=rm.name)
    sm = ob.modifiers.new("smooth", "SMOOTH")
    sm.factor = 0.5
    sm.iterations = 4
    bpy.ops.object.modifier_apply(modifier=sm.name)
    n = len(ob.data.polygons) * 2
    if n > tris:
        dec = ob.modifiers.new("dec", "DECIMATE")
        dec.ratio = tris / n
        bpy.ops.object.modifier_apply(modifier=dec.name)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


# ── Пропсы ──────────────────────────────────────────────────────────────────
def puffy_tree(x, y, z, s, coll, rnd, i):
    top = trunk(f"tree{i}_trunk", (x, y, z - 0.2), 2.4 * s, 0.32 * s,
                coll, rnd)
    leaf = ramp_mat("leaf", "leaf_lo", "leaf_hi")
    n = rnd.randint(3, 5)
    parts = []
    for k in range(n):
        a = 2 * math.pi * k / n + rnd.uniform(-0.4, 0.4)
        d = (0.0 if k == 0 else rnd.uniform(0.7, 1.05)) * s
        r = (1.55 if k == 0 else rnd.uniform(1.0, 1.3)) * s
        dz = (0.9 if k == 0 else rnd.uniform(0.1, 0.6)) * s
        parts.append(blob(f"tree{i}_c{k}",
                          (top[0] + math.cos(a) * d, top[1] + math.sin(a) * d,
                           top[2] + dz), (r, r, r * 0.9), leaf, coll,
                          subdiv=3, seed=i * 7 + k, lump=0.1))
    merge_blobs(parts, f"tree{i}_crown", 0.11 * s, int(420 * s))


def pine(x, y, z, s, coll, rnd, i):
    trunk(f"pine{i}_trunk", (x, y, z - 0.2), 1.2 * s, 0.26 * s, coll, rnd)
    mat = ramp_mat("pine", "pine_lo", "pine_hi")
    zz = z + 0.9 * s
    tiers = []
    for k, (r, h) in enumerate(((1.45, 1.7), (1.15, 1.5), (0.8, 1.3))):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=12,
                              radius1=r * s, radius2=0.05 * s, depth=h * s)
        for v in bm.verts:
            v.co.z += h * s / 2
            # пухлый низ яруса: «юбка» чуть свисает
            if v.co.z < 0.05 * s:
                v.co.z -= 0.18 * s
            v.co += Vector((x, y, zz))
        tiers.append(mesh_ob(f"pine{i}_t{k}", bm, mat, coll))
        zz += h * s * 0.55
    # слить ярусы и скруглить кромки и макушку: острый конус «по умолчанию»
    # читался заготовкой, а не мультяшной ёлкой
    merge_blobs(tiers, f"pine{i}_crown", 0.09 * s, int(380 * s))


def bush(x, y, z, s, coll, rnd, i, flowers=None):
    mat = ramp_mat("bush", "bush_lo", "bush_hi")
    n = rnd.randint(2, 4)
    parts = []
    for k in range(n):
        a = rnd.uniform(0, 2 * math.pi)
        d = (0 if k == 0 else rnd.uniform(0.35, 0.6)) * s
        r = (0.75 if k == 0 else rnd.uniform(0.45, 0.6)) * s
        parts.append(blob(f"bush{i}_{k}",
                          (x + math.cos(a) * d, y + math.sin(a) * d,
                           z + r * 0.55), (r, r, r * 0.85), mat, coll,
                          subdiv=3, seed=100 + i * 5 + k, lump=0.12))
    merge_blobs(parts, f"bush{i}", 0.07 * s, int(220 * s))
    if flowers:
        fm = flat_mat("fl_" + flowers, "fl_" + flowers, glow=0.45)
        for k in range(rnd.randint(4, 7)):
            a = rnd.uniform(0, 2 * math.pi)
            el = rnd.uniform(0.2, 1.1)
            r = 0.72 * s
            blob(f"bush{i}_f{k}",
                 (x + math.cos(a) * r * math.cos(el) * 0.95,
                  y + math.sin(a) * r * math.cos(el) * 0.95,
                  z + 0.4 * s + r * math.sin(el) * 0.8),
                 (0.13 * s,) * 3, fm, coll, subdiv=1, lump=0.0)


def rock(x, y, z, s, coll, rnd, i, moss=True):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=2.0)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=2,
                              use_grid_fill=True)
    sx, sy, sz = (rnd.uniform(0.9, 1.3), rnd.uniform(0.8, 1.1),
                  rnd.uniform(0.6, 0.9))
    off = Vector((i * 1.3, i * 0.7, 2.0))
    for v in bm.verts:
        v.co = v.co.normalized() * (0.75 + 0.25 * v.co.length / 1.7)
        v.co *= 1.0 + 0.12 * noise.noise(v.co * 1.4 + off)
        v.co.x *= sx * s
        v.co.y *= sy * s
        v.co.z *= sz * s
        v.co += Vector((x, y, z + sz * s * 0.45))
    yaw = Matrix.Rotation(rnd.uniform(0, 6.28), 4, "Z")
    bmesh.ops.transform(bm, matrix=Matrix.Translation((x, y, 0)) @ yaw
                        @ Matrix.Translation((-x, -y, 0)), verts=bm.verts)
    mesh_ob(f"rock{i}", bm, ramp_mat("rock", "rock_lo", "rock_hi"), coll)
    if moss:
        blob(f"rock{i}_moss", (x, y, z + sz * s * 1.1),
             (sx * s * 0.55, sy * s * 0.55, 0.16 * s),
             flat_mat("moss", "moss"), coll, subdiv=2, lump=0.15,
             seed=300 + i)


# ОГНИ НОЧИ: где стоят грибы и цветы — для игры (--glow-json). Ночью игра
# зажигает над ними свечение: сами они запечены в текстуру и светиться не
# умеют, а где они, знает только эта сборка.
GLOW = []


def mushroom(x, y, z, s, coll, rnd, i):
    GLOW.append({"kind": "mushroom", "pos": [x, y, z + 0.62 * s], "size": s})
    bm = bmesh.new()
    cone_mesh(bm, (x, y, z - 0.1), 0.16 * s, 0.13 * s, 0.6 * s, seg=8)
    mesh_ob(f"mush{i}_stem", bm, flat_mat("stem", "stem"), coll)
    blob(f"mush{i}_cap", (x, y, z + 0.55 * s), (0.42 * s, 0.42 * s, 0.26 * s),
         flat_mat("cap", "cap"), coll, subdiv=2, lump=0.0)
    for k in range(4):
        a = k * 1.6 + rnd.uniform(0, 0.6)
        blob(f"mush{i}_d{k}", (x + math.cos(a) * 0.24 * s,
                               y + math.sin(a) * 0.24 * s, z + 0.68 * s),
             (0.07 * s,) * 3, flat_mat("dot", "dot", glow=0.45), coll, subdiv=1,
             lump=0.0)


def flower_patch(x, y, z, coll, rnd, i, color):
    GLOW.append({"kind": "flowers", "pos": [x, y, z + 0.35], "color": color})
    fm = flat_mat("fl_" + color, "fl_" + color, glow=0.45)
    cm = flat_mat("fl_center", "fl_center", glow=0.45)
    for k in range(rnd.randint(5, 9)):
        a = rnd.uniform(0, 2 * math.pi)
        d = rnd.uniform(0, 0.9)
        fx, fy = x + math.cos(a) * d, y + math.sin(a) * d
        h = rnd.uniform(0.25, 0.45)
        GLOW.append({"kind": "flower", "pos": [fx, fy, z + h], "color": color})
        blob(f"fl{i}_{k}", (fx, fy, z + h), (0.16, 0.16, 0.08), fm, coll,
             subdiv=1, lump=0.0)
        blob(f"fl{i}_{k}c", (fx, fy, z + h + 0.06), (0.06,) * 3, cm, coll,
             subdiv=1, lump=0.0)


def grass_tuft(x, y, z, s, coll, rnd, i):
    bm = bmesh.new()
    for k in range(5):
        a = rnd.uniform(0, 2 * math.pi)
        tilt = rnd.uniform(0.1, 0.35)
        h = rnd.uniform(0.35, 0.6) * s
        base = Vector((x + math.cos(a) * 0.08, y + math.sin(a) * 0.08, z))
        tip = base + Vector((math.cos(a) * tilt * h, math.sin(a) * tilt * h,
                             h))
        side = Vector((-math.sin(a), math.cos(a), 0)) * 0.07 * s
        # Двусторонняя травинка: вторая грань на СВОИХ вершинах (bmesh не
        # даёт двух граней на одной тройке), игра отсекает задние грани.
        # ОДНА грань: пара совпадающих (или сдвинутых) граней при запекании
        # чернела. Обратную сторону рисует игра — куски с травой у неё
        # двусторонние (classic_island_store.dart).
        v1 = bm.verts.new(base - side)
        v2 = bm.verts.new(base + side)
        v3 = bm.verts.new(tip)
        bm.faces.new((v1, v2, v3))
    mesh_ob(f"tuft{i}", bm, ramp_mat("leaf", "leaf_lo", "leaf_hi"), coll,
            smooth=False)


def cloud(name, loc, s, coll, rnd, seed):
    mat = ramp_mat("cloud", "cloud_lo", "cloud_hi")
    n = rnd.randint(4, 7)
    parts = []
    for k in range(n):
        a = rnd.uniform(0, 2 * math.pi)
        d = (0 if k == 0 else rnd.uniform(0.5, 1.3)) * s
        r = (1.0 if k == 0 else rnd.uniform(0.55, 0.85)) * s
        parts.append(blob(f"{name}_{k}",
                          (loc[0] + math.cos(a) * d * 1.4,
                           loc[1] + math.sin(a) * d * 0.7,
                           loc[2] + rnd.uniform(-0.1, 0.25) * s),
                          (r, r, r * 0.7), mat, coll, subdiv=3,
                          seed=seed * 9 + k, lump=0.08))
    merge_blobs(parts, name, 0.09 * s, int(260 * s / 3))


# ── Остров ──────────────────────────────────────────────────────────────────
def island(name, R, depth, coll, seed, *, plaza=None, hills=0.0, drips=40,
           top_coll=None):
    """Пухлый парящий остров. [plaza] = (hx, hy) — ровная площадка под арену;
    за ней шапка мягко холмится на [hills]."""
    rnd = random.Random(seed)
    # Густота сетки — по размеру: островок вдали с сеткой главного острова
    # стоил 4 тыс. треугольников, а занимает на экране пару сотен пикселей.
    seg = max(20, min(72, int(R * 2.6)))
    wob = [1.0 + 0.07 * noise.noise(Vector((math.cos(a) * 1.3,
                                             math.sin(a) * 1.3, seed * 0.31)))
           for a in (2 * math.pi * i / seg for i in range(seg))]

    def top_z(x, y):
        if plaza is None:
            return TOP + hills * 0.5 * (noise.noise(Vector((x, y, seed)) * 0.15)
                                        + 0.4)
        dx = max(0.0, abs(x) - plaza[0])
        dy = max(0.0, abs(y) - plaza[1])
        d = math.hypot(dx, dy)
        w = min(1.0, d / 6.0)
        w = w * w * (3 - 2 * w)
        n = noise.noise(Vector((x * 0.12, y * 0.12, seed))) * 0.5 + 0.5
        return TOP + w * hills * n

    bm = bmesh.new()
    # шапка: полярная сетка
    nr = max(3, min(18, int(R * 0.65)))
    rings = []
    center = bm.verts.new((0, 0, top_z(0, 0)))
    for k in range(1, nr + 1):
        t = k / nr
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            r = R * wob[i] * t
            x, y = math.cos(a) * r, math.sin(a) * r
            ring.append(bm.verts.new((x, y, top_z(x, y))))
        rings.append(ring)
    # скруглённая кромка и бока: (доля радиуса, z относительно края, роль)
    rim_z = [v.co.z for v in rings[-1]]
    prof = [
        (1.035, -0.22, 0), (1.05, -0.55, 0), (1.03, -0.85, 0),  # трава
        (1.00, -1.0, 1), (0.98, -1.9, 1), (0.95, -2.8, 1),     # земля
        (0.90, -3.4, 2), (0.80, -0.30 * depth, 2), (0.62, -0.5 * depth, 2),
        (0.42, -0.68 * depth, 2), (0.22, -0.85 * depth, 2),
    ]
    side = []
    for (rf, dz, role) in prof:
        ring = []
        for i in range(seg):
            a = 2 * math.pi * i / seg
            jit = 1.0 + (rnd.uniform(-0.06, 0.06) if role == 2 else 0.0)
            r = R * wob[i] * rf * jit
            z = (rim_z[i] + dz if dz > -4 else TOP + dz)
            ring.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        side.append((ring, role))
    tip = bm.verts.new((rnd.uniform(-0.1, 0.1) * R,
                        rnd.uniform(-0.1, 0.1) * R, TOP - depth))

    def quad(a, b, c, d, mi):
        f = bm.faces.new((a, b, c, d))
        f.material_index = mi

    for i in range(seg):
        j = (i + 1) % seg
        f = bm.faces.new((center, rings[0][i], rings[0][j]))
        f.material_index = 0
    for k in range(nr - 1):
        for i in range(seg):
            j = (i + 1) % seg
            quad(rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j], 0)
    prev = rings[-1]
    for ring, role in side:
        for i in range(seg):
            j = (i + 1) % seg
            quad(prev[i], ring[i], ring[j], prev[j], role)
        prev = ring
    for i in range(seg):
        f = bm.faces.new((prev[i], tip, prev[(i + 1) % seg]))
        f.material_index = 2
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    mats = [ramp_mat("grass", "grass_lo", "grass_hi", noise_col="grass_patch",
                     noise_scale=0.12),
            ramp_mat("dirt", "dirt_lo", "dirt_hi", stripes=2.5),
            ramp_mat("rock", "rock_lo", "rock_hi")]
    if top_coll is not None:
        # Шапку — отдельным объектом: её видно с любой камеры, и в общем
        # атласе с днищем она получала четверть текстуры (~9 пикс/юнит).
        bm.faces.ensure_lookup_table()
        n_top = nr * seg
        bm_top = bm.copy()
        bm_top.faces.ensure_lookup_table()
        bmesh.ops.delete(bm_top, geom=bm_top.faces[n_top:], context="FACES")
        bmesh.ops.delete(bm, geom=bm.faces[:n_top], context="FACES_ONLY")
        mesh_ob(name + "_top", bm_top, mats, top_coll)
    ob = mesh_ob(name, bm, mats, coll)

    # «капли» травы, свисающие с кромки на землю — мультяшная кромка
    lip = flat_mat("lip", "lip")
    for k in range(drips):
        i = int(k * seg / drips + rnd.uniform(0, seg / drips * 0.6)) % seg
        a = 2 * math.pi * i / seg
        r = R * wob[i] * 1.02
        L = rnd.uniform(0.6, 1.6) * min(1.0, R / 12)
        w = rnd.uniform(0.35, 0.6) * min(1.0, R / 10)
        blob(f"{name}_drip{k}",
             (math.cos(a) * r, math.sin(a) * r, rim_z[i] - 0.6 - L * 0.45),
             (w, w, L * 0.6), lip, coll, subdiv=2 if R > 10 else 1,
             lump=0.0)
    # каменные глыбы на днище — объём «корня»
    for k in range(int(6 + R * 0.4)):
        a = rnd.uniform(0, 2 * math.pi)
        t = rnd.uniform(0.25, 0.75)
        rr = R * (0.9 - 0.7 * t)
        zz = TOP - 3.0 - (depth - 3.0) * t
        s = R * rnd.uniform(0.10, 0.18) * (1.1 - t)
        blob(f"{name}_boulder{k}", (math.cos(a) * rr, math.sin(a) * rr, zz),
             (s, s, s * 1.2), ramp_mat("rock", "rock_lo", "rock_hi"), coll,
             subdiv=2 if R > 10 else 1, lump=0.18, seed=500 + k + seed)
    return ob, top_z


# ── Стены арены ─────────────────────────────────────────────────────────────
def rounded_block(name, c, size, mat, coll, bevel=0.14):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bevel, segments=2,
                    affect="EDGES", profile=0.5)
    bmesh.ops.translate(bm, vec=c, verts=bm.verts)
    return mesh_ob(name, bm, mat, coll)


def arena_walls(H, coll, rnd):
    """Каменная кладка по контуру поля — вместо коробок из кода (там же:
    толщина 0.6, высота 1.2, ось на H+0.3). Блоки по клетке со швами,
    светлая скруглённая крышка, по углам столбы с кристаллами."""
    stone = ramp_mat("wall", "wall_lo", "wall_hi")
    cap = flat_mat("cap_stone", "cap_stone")
    cry = flat_mat("crystal", "crystal", glow=0.9)
    n = int(round(2 * H / CELL))
    k = 0
    for side in range(4):
        for i in range(n):
            t = -H + (i + 0.5) * CELL
            jit = rnd.uniform(-0.04, 0.04)
            h = 0.95 + jit
            if side < 2:
                c = (t, (H + 0.3) * (1 if side == 0 else -1), h / 2)
                sz = (CELL - 0.06, 0.6, h)
            else:
                c = ((H + 0.3) * (1 if side == 2 else -1), t, h / 2)
                sz = (0.6, CELL - 0.06, h)
            rounded_block(f"wall{k}", c, sz, stone, coll, bevel=0.12)
            k += 1
        # крышка — одна длинная скруглённая плита на сторону
        if side < 2:
            c = (0, (H + 0.3) * (1 if side == 0 else -1), 1.08)
            sz = (2 * H + 0.5, 0.74, 0.26)
        else:
            c = ((H + 0.3) * (1 if side == 2 else -1), 0, 1.08)
            sz = (0.74, 2 * H + 0.5, 0.26)
        rounded_block(f"wallcap{side}", c, sz, cap, coll, bevel=0.1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * (H + 0.3), sy * (H + 0.3)
            rounded_block(f"post{sx}{sy}", (x, y, 0.8), (1.0, 1.0, 1.6), stone,
                          coll, bevel=0.18)
            rounded_block(f"postcap{sx}{sy}", (x, y, 1.66), (1.18, 1.18, 0.24),
                          cap, coll, bevel=0.1)
            # кристалл — вытянутый октаэдр, бирюзовый акцент классики
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=6,
                                  radius1=0.32, radius2=0.0, depth=0.7)
            bmesh.ops.translate(bm, vec=(x, y, 1.78 + 0.35), verts=bm.verts)
            mesh_ob(f"cry{sx}{sy}", bm, cry, coll, smooth=False)
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=6,
                                  radius1=0.32, radius2=0.0, depth=0.3)
            bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0),
                             matrix=Matrix.Rotation(math.pi, 3, "X"))
            bmesh.ops.translate(bm, vec=(x, y, 1.78 - 0.15 + 0.0), verts=bm.verts)
            mesh_ob(f"cryb{sx}{sy}", bm, cry, coll, smooth=False)


# ── Поле — поляна на острове ────────────────────────────────────────────────
def field(H, coll):
    """Поверхность поля: утоптанная земля, к краю — проплешины травы и
    переход в луг. Клетки — разница оттенка в несколько процентов (целиться
    по ним можно, доской поле не выглядит). Край меша (H+1.5) спрятан под
    естественной кромкой."""
    m = bpy.data.materials.new("field")
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    bsdf = N["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = 1.0
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Object"], sep.inputs[0])

    def math_node(op, a, b=None):
        n = N.new("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b)):
            if v is None:
                continue
            if isinstance(v, (int, float)):
                n.inputs[i].default_value = v
            else:
                L.new(v, n.inputs[i])
        return n.outputs[0]

    # шахматка клеток: (floor((x+H)/1.5) + floor((y+H)/1.5)) mod 2
    cx = math_node("FLOOR", math_node("DIVIDE", math_node("ADD", sep.outputs[0], H), CELL))
    cy = math_node("FLOOR", math_node("DIVIDE", math_node("ADD", sep.outputs[1], H), CELL))
    chk = math_node("MODULO", math_node("ADD", cx, cy), 2.0)
    base = N.new("ShaderNodeMix")
    base.data_type = "RGBA"
    L.new(chk, base.inputs["Factor"])
    base.inputs[6].default_value = lin(PAL["clear_a"])
    base.inputs[7].default_value = lin(PAL["clear_b"])
    # пятна земли — живая поверхность, не заливка
    nz = N.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 0.35
    L.new(tc.outputs["Object"], nz.inputs["Vector"])
    # проплешины утоптанной земли — мягкими пятнами
    dr = N.new("ShaderNodeMapRange")
    L.new(nz.outputs["Fac"], dr.inputs["Value"])
    dr.inputs["From Min"].default_value = 0.52
    dr.inputs["From Max"].default_value = 0.66
    dirt = N.new("ShaderNodeMix")
    dirt.data_type = "RGBA"
    L.new(dr.outputs[0], dirt.inputs["Factor"])
    L.new(base.outputs[2], dirt.inputs[6])
    dirt.inputs[7].default_value = lin(PAL["clear_dirt"])
    # пятна сочной травы и внутри поля — поляна, а не площадка
    nz3 = N.new("ShaderNodeTexNoise")
    nz3.inputs["Scale"].default_value = 0.6
    nz3.inputs["Detail"].default_value = 4.0
    L.new(tc.outputs["Object"], nz3.inputs["Vector"])
    gp = N.new("ShaderNodeMapRange")
    L.new(nz3.outputs["Fac"], gp.inputs["Value"])
    gp.inputs["From Min"].default_value = 0.58
    gp.inputs["From Max"].default_value = 0.72
    gpm = N.new("ShaderNodeMix")
    gpm.data_type = "RGBA"
    L.new(gp.outputs[0], gpm.inputs["Factor"])
    L.new(dirt.outputs[2], gpm.inputs[6])
    gpm.inputs[7].default_value = lin(PAL["clear_grass"])
    dirt = gpm
    # к краю — трава наползает неровной кромкой
    edge = math_node("MAXIMUM", math_node("ABSOLUTE", sep.outputs[0]),
                     math_node("ABSOLUTE", sep.outputs[1]))
    nz2 = N.new("ShaderNodeTexNoise")
    nz2.inputs["Scale"].default_value = 0.9
    L.new(tc.outputs["Object"], nz2.inputs["Vector"])
    t = math_node("ADD", math_node("SUBTRACT", edge, H - 2.2),
                  math_node("MULTIPLY", nz2.outputs["Fac"], 2.2))
    g = N.new("ShaderNodeMapRange")
    L.new(t, g.inputs["Value"])
    g.inputs["From Min"].default_value = 0.8
    g.inputs["From Max"].default_value = 2.8
    grass = N.new("ShaderNodeMix")
    grass.data_type = "RGBA"
    L.new(g.outputs[0], grass.inputs["Factor"])
    L.new(dirt.outputs[2], grass.inputs[6])
    grass.inputs[7].default_value = lin(PAL["grass_lo"])
    L.new(grass.outputs[2], bsdf.inputs["Base Color"])

    bm = bmesh.new()
    e = H + 1.5
    n = int(2 * e / 0.75)
    bmesh.ops.create_grid(bm, x_segments=n, y_segments=n, size=e)
    mesh_ob("field", bm, m, coll, smooth=False)


# ── Естественная кромка поля ────────────────────────────────────────────────
def log(name, c, length, r, along_x, coll, rnd):
    """Поваленное бревно вдоль кромки: кора и светлые спилы."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=12, radius1=r,
                          radius2=r * 0.9, depth=length)
    for v in bm.verts:  # чуть неровное
        v.co.x *= 1.0 + 0.06 * noise.noise(v.co * 2.0 + Vector((c[0], c[1], 0)))
    rot = Matrix.Rotation(math.pi / 2, 4, "Y" if along_x else "X")
    bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=(c[0], c[1], r * 0.85), verts=bm.verts)
    mesh_ob(name, bm, ramp_mat("bark", "bark_lo", "bark_hi"), coll)
    end = flat_mat("wood_end", "wood_end")
    for sgn, rr in ((1, r * 0.9), (-1, r)):
        bm = bmesh.new()
        bmesh.ops.create_circle(bm, cap_ends=True, segments=12, radius=rr * 0.97)
        bmesh.ops.transform(bm, matrix=Matrix.Rotation(
            math.pi / 2 * sgn, 4, "Y" if along_x else "X"), verts=bm.verts)
        off = Vector((length / 2 * sgn, 0, 0)) if along_x else \
            Vector((0, -length / 2 * sgn, 0))
        bmesh.ops.translate(bm, vec=Vector((c[0], c[1], r * 0.85)) + off,
                            verts=bm.verts)
        mesh_ob(f"{name}_end{sgn}", bm, end, coll, smooth=False)


def stump(name, x, y, z, r, coll, rnd):
    bm = bmesh.new()
    cone_mesh(bm, (x, y, z - 0.1), r * 1.25, r, 0.75 * r + 0.3, seg=12)
    mesh_ob(name, bm, ramp_mat("bark", "bark_lo", "bark_hi"), coll)
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=12, radius=r * 0.98)
    bmesh.ops.translate(bm, vec=(x, y, z - 0.1 + 0.75 * r + 0.3), verts=bm.verts)
    mesh_ob(name + "_top", bm, flat_mat("wood_end", "wood_end"), coll,
            smooth=False)


def natural_border(H, colls2, rnd, P, colors):
    """Сплошная естественная кромка по периметру поля: валуны группами,
    живая изгородь, брёвна, пни, высокая трава — без просветов, чтобы край
    читался, и НЕ ЗАХОДЯ в игровые клетки (край поля — линия H)."""
    k = 0
    span = H + 0.9
    # Сплошные тела кромки (центр, радиус): травинка, проткнувшая куст или
    # валун, запекается изнутри чёрной — траву в них не втыкаем.
    solids = []
    tufts = []   # трава — вторым проходом, когда все тела кромки известны

    def clear_of_solids(x, y, pad=0.15):
        return all(math.hypot(x - a, y - b) > r + pad for a, b, r in solids)
    for side in range(4):
        # две стороны — в один кусок: у огромного поля кромка вчетверо длиннее,
        # и в одной текстуре её мелочь (цветы, травинки) получала по пикселю
        coll = colls2[side // 2]
        u = -span
        while u < span:
            q = rnd.random()
            if q < 0.30:
                kind, L = "hedge", rnd.uniform(1.4, 2.8)
            elif q < 0.55:
                kind, L = "rocks", rnd.uniform(1.4, 2.4)
            elif q < 0.70:
                kind, L = "log", rnd.uniform(1.8, 3.0)
            elif q < 0.80:
                kind, L = "stump", rnd.uniform(1.0, 1.4)
            else:
                kind, L = "tall", rnd.uniform(1.0, 1.6)
            out = rnd.uniform(0.0, 0.5)   # кромка не по шнурку
            L = min(L, span - u + 0.4)
            mid = u + L / 2

            def at(along, depth):
                """(вдоль стороны, наружу от края) → x, y."""
                d = H + depth + out * (0.0 if kind in ("log",) else 1.0)
                return {0: (along, d), 1: (-along, -d),
                        2: (d, -along), 3: (-d, along)}[side]
            if kind == "hedge":
                parts = []
                n = max(2, int(L / 0.7))
                for j in range(n):
                    a = mid - L / 2 + (j + 0.5) * L / n
                    r = rnd.uniform(0.5, 0.85)
                    x, y = at(a, r * 1.05 + rnd.uniform(0.0, 0.25))
                    solids.append((x, y, r))
                    parts.append(blob(f"hedge{k}_{j}", (x, y, r * 0.6),
                                      (r, r, r * 0.9),
                                      ramp_mat("bush", "bush_lo", "bush_hi"),
                                      coll, subdiv=3, seed=k * 13 + j,
                                      lump=0.12))
                merge_blobs(parts, f"hedge{k}", 0.07, int(140 * L))
                if rnd.random() < 0.6:
                    fm = flat_mat("fl_" + (c := rnd.choice(colors)), "fl_" + c, glow=0.45)
                    for j in range(int(L * 3)):
                        a = mid + rnd.uniform(-L / 2, L / 2)
                        x, y = at(a, rnd.uniform(0.15, 1.2))
                        blob(f"hedge{k}_f{j}", (x, y, rnd.uniform(0.7, 1.15)),
                             (0.12,) * 3, fm, coll, subdiv=1, lump=0.0)
            elif kind == "rocks":
                for j in range(rnd.randint(2, 3)):
                    a = mid + rnd.uniform(-L / 2 + 0.4, L / 2 - 0.4)
                    s = rnd.uniform(0.55, 0.85)
                    x, y = at(a, s * 1.4 + rnd.uniform(0.0, 0.3))
                    solids.append((x, y, s * 1.2))
                    rock(x, y, 0.0, s, coll, rnd, 7000 + k * 5 + j,
                         moss=rnd.random() < 0.6)
            elif kind == "log":
                r = rnd.uniform(0.32, 0.42)
                x, y = at(mid, r + 0.12)
                log(f"log{k}", (x, y), L, r, side < 2, coll, rnd)
                if rnd.random() < 0.5:  # грибы на бревне
                    for j in range(rnd.randint(1, 3)):
                        xx, yy = at(mid + rnd.uniform(-L / 3, L / 3), r + 0.3)
                        mushroom(xx, yy, r * 1.4, rnd.uniform(0.6, 0.9), coll,
                                 rnd, 8000 + k * 5 + j)
            elif kind == "stump":
                r = rnd.uniform(0.35, 0.5)
                x, y = at(mid, r * 1.3 + 0.1)
                stump(f"stump{k}", x, y, 0.0, r, coll, rnd)
                solids.append((*at(mid + L * 0.3, 1.0), 0.9))
                bush(*at(mid + L * 0.3, 1.0), 0.0, 0.8, coll, rnd, 9700 + k,
                     flowers=rnd.choice(colors) if rnd.random() < 0.5 else None)
            else:  # высокая трава с цветами
                fm = flat_mat("fl_" + (c := rnd.choice(colors)), "fl_" + c, glow=0.45)
                for j in range(int(L * 5)):
                    a = mid + rnd.uniform(-L / 2, L / 2)
                    x, y = at(a, rnd.uniform(0.2, 1.1))
                    tufts.append((coll, x, y, rnd.uniform(1.6, 2.4),
                                  9000 + k * 20 + j,
                                  fm if rnd.random() < 0.3 else None))
            # позади кромки иногда — пышный куст или молодое деревце (силуэт
            # кромки не ровной линией; ниже камеры за хвостом)
            if rnd.random() < 0.35:
                if rnd.random() < 0.5:
                    puffy_tree(*at(mid, 2.2), 0.0, rnd.uniform(0.55, 0.7), coll,
                               rnd, 9900 + k)
                else:
                    bush(*at(mid, 2.0), 0.0, rnd.uniform(1.1, 1.4), coll, rnd,
                         9800 + k, flowers=rnd.choice(colors))
            u += L * 0.92
            k += 1
        # угол — крупная группа валунов
        cxy = {0: (span, H + 0.9), 1: (-span, -H - 0.9),
               2: (H + 0.9, -span), 3: (-H - 0.9, span)}[side]
        for j in range(3):
            s = rnd.uniform(0.8, 1.15)
            rx = cxy[0] + rnd.uniform(-0.5, 0.5)
            ry = cxy[1] + rnd.uniform(-0.5, 0.5)
            solids.append((rx, ry, s * 1.2))
            rock(rx, ry, 0.0, s, coll, rnd, 7900 + side * 5 + j)
    for coll, x, y, sc, i, fm in tufts:
        if not clear_of_solids(x, y):
            continue
        grass_tuft(x, y, 0.0, sc, coll, rnd, i)
        if fm is not None:
            blob(f"tallfl{i}", (x, y, rnd.uniform(0.6, 0.9)), (0.12,) * 3, fm,
                 coll, subdiv=1, lump=0.0)
    # граница занята — кайма и рощи её обходят
    for side in range(4):
        for t in range(-int(span), int(span) + 1):
            x, y = {0: (t, H + 0.8), 1: (t, -H - 0.8),
                    2: (H + 0.8, t), 3: (-H - 0.8, t)}[side]
            P.take(x, y, 0.9)


# ── Сборка сцены ────────────────────────────────────────────────────────────
class Placer:
    """Раскладка без пересечений: (x, y, радиус)."""

    def __init__(self):
        self.items = []

    def free(self, x, y, r):
        return all(math.hypot(x - a, y - b) > r + c for a, b, c in self.items)

    def take(self, x, y, r):
        self.items.append((x, y, r))


def rect_dist(x, y, hx, hy):
    dx = max(0.0, abs(x) - hx)
    dy = max(0.0, abs(y) - hy)
    return math.hypot(dx, dy)


def build(cells):
    bpy.ops.wm.read_homefile(use_empty=True)
    scene = bpy.context.scene
    H = cells * CELL / 2
    corner = H * math.sqrt(2)
    R = corner + 13.5
    rnd = random.Random(cells * 101 + 7)
    colls = {}
    for n in ("ground", "island", "field", "border", "border2", "near",
              "groves", "far",
              "proxy"):
        c = bpy.data.collections.new(n)
        scene.collection.children.link(c)
        colls[n] = c

    _, top_z = island("island", R, R * 0.75, colls["island"], seed=3,
                      plaza=(H + 1.7, H + 1.7), hills=2.6, drips=int(R * 2.2),
                      top_coll=colls["ground"])

    P = Placer()
    P.take(0, 0, 0)  # арена — отдельным правилом rect_dist
    colors = ["pink", "yellow", "white", "purple"]
    natural_border(H, (colls["border"], colls["border2"]), rnd, P, colors)
    wall = H + 1.7   # внешний край кромки — от него считается кайма и рощи

    # 1) КАЙМА У СТЕН — низкое и плотное: кусты с цветами, группы грибов,
    #    камни, цветочные поляны. Прячет шов «арена — земля» и не лезет в
    #    камеру за хвостом (она висит до 8 юнитов позади головы на 5.6).
    i = 0
    colors = ["pink", "yellow", "white", "purple"]
    near = colls["near"]
    perim = 8 * (H + 1.5)
    steps = int(perim / 2.1)
    for k in range(steps):
        u = (k + rnd.uniform(0.0, 0.6)) / steps * perim
        side, along = divmod(u, 2 * (H + 1.5))
        along -= H + 1.5
        off = wall + rnd.uniform(0.3, 1.1)
        x, y = {0: (along, off), 1: (-along, -off),
                2: (off, -along), 3: (-off, along)}[int(side)]
        r = rnd.uniform(0.9, 1.3)
        if not P.free(x, y, r * 0.8):
            continue
        P.take(x, y, r * 0.8)
        z = top_z(x, y)
        kind = rnd.random()
        if kind < 0.5:
            bush(x, y, z, r, near, rnd, i,
                 flowers=rnd.choice(colors) if rnd.random() < 0.75 else None)
        elif kind < 0.65:
            rock(x, y, z, r * 0.75, near, rnd, i)
        elif kind < 0.8:
            for m in range(rnd.randint(2, 3)):  # грибы — группой
                mushroom(x + rnd.uniform(-0.6, 0.6), y + rnd.uniform(-0.6, 0.6),
                         z, rnd.uniform(1.0, 1.5), near, rnd, i * 10 + m)
        else:
            flower_patch(x, y, z, near, rnd, i, rnd.choice(colors))
        i += 1
    # второй ряд — цветочные поляны и трава чуть дальше от стен
    for k in range(int(cells * 3)):
        a = rnd.uniform(0, 2 * math.pi)
        d = rnd.uniform(2.5, 7.0)
        x = math.cos(a) * (wall + d) * 1.2
        y = math.sin(a) * (wall + d) * 1.2
        x = max(-R * 0.85, min(R * 0.85, x))
        y = max(-R * 0.85, min(R * 0.85, y))
        if rect_dist(x, y, wall, wall) < 2.2 or not P.free(x, y, 0.5):
            continue
        P.take(x, y, 0.5)
        z = top_z(x, y)
        if rnd.random() < 0.45:
            flower_patch(x, y, z, near, rnd, 3000 + k, rnd.choice(colors))
        else:
            grass_tuft(x, y, z, rnd.uniform(1.0, 1.5), near, rnd, k)

    # 2) РОЩИ — крупные деревья группами дальше 8 от стен и по краю острова:
    #    они дают средний план и силуэт на горизонте.
    g = 0
    groves = 6 + cells // 6
    def sample(lo, hi, rmax, sector=None):
        """Точка с lo <= расстояние до арены <= hi и радиусом <= rmax."""
        for _ in range(400):
            a = (rnd.uniform(0, 2 * math.pi) if sector is None
                 else 2 * math.pi * (sector + rnd.uniform(0, 1)) / groves)
            d = rnd.uniform(wall, rmax)
            x, y = math.cos(a) * d, math.sin(a) * d
            if lo <= rect_dist(x, y, wall, wall) <= hi:
                return x, y
        return None

    for k in range(groves):
        c = sample(8.5, 99, R * 0.86, sector=k)
        if c is None:
            continue
        cx, cy = c
        for t in range(rnd.randint(3, 5)):
            x = cx + rnd.uniform(-3.5, 3.5)
            y = cy + rnd.uniform(-3.5, 3.5)
            s = rnd.uniform(1.25, 1.85)
            if math.hypot(x, y) > R * 0.9 or rect_dist(x, y, wall, wall) < 8.0:
                continue
            if not P.free(x, y, 1.25 * s):
                continue
            P.take(x, y, 1.25 * s)
            z = top_z(x, y)
            (puffy_tree if rnd.random() < 0.6 else pine)(
                x, y, z, s, colls["groves"], rnd, g)
            g += 1
        # подлесок вокруг рощи
        for t in range(rnd.randint(3, 6)):
            x = cx + rnd.uniform(-5.0, 5.0)
            y = cy + rnd.uniform(-5.0, 5.0)
            if math.hypot(x, y) > R * 0.93 or not P.free(x, y, 0.9):
                continue
            if rect_dist(x, y, wall, wall) < 3.0:
                continue
            P.take(x, y, 0.9)
            z = top_z(x, y)
            q = rnd.random()
            if q < 0.55:
                bush(x, y, z, rnd.uniform(1.0, 1.4), colls["groves"], rnd,
                     1000 + g * 10 + t,
                     flowers=rnd.choice(colors) if rnd.random() < 0.5 else None)
            elif q < 0.8:
                rock(x, y, z, rnd.uniform(0.9, 1.5), colls["groves"], rnd,
                     1000 + g * 10 + t)
            else:
                flower_patch(x, y, z, colls["groves"], rnd, 4000 + g * 10 + t,
                             rnd.choice(colors))
    # невысокие деревья ближе (4.5..7.5 от стен): крона ниже камеры за
    # хвостом (5.6), зато средний план не пустой
    for k in range(12 + cells // 2):
        c = sample(4.5, 7.5, R * 0.88)
        if c is None:
            continue
        x, y = c
        s = rnd.uniform(0.75, 0.92)
        if not P.free(x, y, 1.5 * s):
            continue
        P.take(x, y, 1.5 * s)
        puffy_tree(x, y, top_z(x, y), s, colls["groves"], rnd, g)
        g += 1
    print("ISLAND trees", g)
    # камни по кромке
    for k in range(int(R / 2.0)):
        a = rnd.uniform(0, 2 * math.pi)
        d = R * rnd.uniform(0.86, 0.95)
        x, y = math.cos(a) * d, math.sin(a) * d
        if not P.free(x, y, 1.1):
            continue
        P.take(x, y, 1.1)
        rock(x, y, top_z(x, y) - 0.1, rnd.uniform(1.0, 1.8), colls["groves"],
             rnd, 2000 + k)

    # 3) Даль: островки и облака
    nis = 7
    for k in range(nis):
        a = 2 * math.pi * (k + rnd.uniform(0.2, 0.8)) / nis
        d = R + rnd.uniform(14, 48)
        x, y = math.cos(a) * d, math.sin(a) * d
        z = rnd.uniform(-10, 7)
        r = rnd.uniform(3.0, 6.5)
        ob, tz = island(f"islet{k}", r, r * 1.1, colls["far"], seed=40 + k,
                        hills=0.6, drips=int(r * 3))
        ob.location.z += z + 0.3
        for o in [o for o in colls["far"].objects
                  if o.name.startswith(f"islet{k}_")]:
            o.location.z += z + 0.3
        zz = z
        if rnd.random() < 0.8:
            (puffy_tree if rnd.random() < 0.6 else pine)(
                x * 0 + rnd.uniform(-r * 0.3, r * 0.3),
                rnd.uniform(-r * 0.3, r * 0.3), zz, r * 0.22, colls["far"],
                rnd, 5000 + k)
        # сдвинуть всё, что относится к островку, на его место
        for o in colls["far"].objects:
            if o.get("placed"):
                continue
            o.location.x += x
            o.location.y += y
            o["placed"] = True
    for k in range(14):
        a = rnd.uniform(0, 2 * math.pi)
        d = R + rnd.uniform(6, 60)
        z = rnd.uniform(-22, -6) if k < 9 else rnd.uniform(4, 14)
        cloud(f"cloud{k}", (math.cos(a) * d, math.sin(a) * d, z),
              rnd.uniform(2.5, 5.0), colls["far"], rnd, k)

    field(H, colls["field"])
    return H, R


# ── Свет и превью ───────────────────────────────────────────────────────────
def light_rig():
    scene = bpy.context.scene
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = lin(0x9FD4FF)
    bg.inputs["Strength"].default_value = 0.9
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 3.2
    sun.angle = math.radians(12)
    sun.color = lin(0xFFF0D8)[:3]
    ob = bpy.data.objects.new("sun", sun)
    scene.collection.objects.link(ob)
    # направление солнца игры (−0.35, −0.70, −0.62) в осях Blender
    d = Vector((-0.35, 0.62, -0.70)).normalized()
    ob.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def game_cam(name, eye_g, look_g):
    """Камера с вертикальным FOV 70° — как в игре; координаты игры."""
    def b(v):
        return Vector((v[0], -v[2], v[1]))
    cam = bpy.data.cameras.new(name)
    cam.sensor_fit = "VERTICAL"
    cam.angle_y = math.radians(70)
    cam.clip_end = 400
    ob = bpy.data.objects.new(name, cam)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = b(eye_g)
    ob.rotation_euler = (b(look_g) - b(eye_g)).to_track_quat(
        "-Z", "Y").to_euler()
    return ob


def preview(out_dir, H):
    scene = bpy.context.scene
    try:
        scene.render.engine = "BLENDER_EEVEE"
    except TypeError:
        scene.render.engine = "BLENDER_EEVEE_NEXT"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.view_settings.view_transform = "Standard"
    os.makedirs(out_dir, exist_ok=True)
    s = math.sin(0.22)
    c = math.cos(0.22)
    shots = {
        # 3-е лицо: голова в центре, курс −Z
        "third_center": ((-8 * s, 5.6, 8 * c), (0, 0.35, -1.6)),
        # 3-е лицо: голова у дальней стены, смотрим наружу
        "third_wall": ((-8 * s, 5.6, -H + 1.5 + 8 * c), (0, 0.35, -H - 0.1)),
        # 3-е лицо: голова у угла, курс вдоль стены
        "third_corner": ((-H + 1.5 - 8 * c, 5.6, -H + 1.5 + 8 * s),
                         (-H + 1.5 + 1.6, 0.35, -H + 1.5)),
        "top": ((0, 16.0, 3.0), (0, 0.2, -1.0)),
        "first": ((0, 0.62, H - 2), (0, -0.7, H - 6)),
        "wide": ((H * 2.2, H * 1.6, H * 2.6), (0, -2, 0)),
    }
    for name, (eye, look) in shots.items():
        scene.camera = game_cam("cam_" + name, eye, look)
        scene.render.filepath = os.path.join(out_dir, f"{name}.png")
        bpy.ops.render.render(write_still=True)


# ── Запекание и выгрузка ────────────────────────────────────────────────────
# (имя куска, коллекции, сторона текстуры, доля треугольников после прореживания)
CHUNKS = [
    ("ground", ["ground"], 1024, 1.0),
    ("island", ["island"], 512, 0.6),
    ("field", ["field"], 1024, 1.0),
    # кромку не прореживаем повторно: соседние валуны пересекаются, и после
    # прореживания их внутренние грани вылезали наружу чёрными треугольниками
    ("border", ["border"], 1024, 1.0),
    ("border2", ["border2"], 1024, 1.0),
    ("near", ["near"], 1024, 0.7),
    ("groves", ["groves"], 1024, 0.7),
    ("far", ["far"], 512, 0.6),
]


def _cycles_gpu():
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "METAL"
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
        scene.cycles.device = "GPU"
    except Exception as e:  # нет Metal — печём процессором
        print("BAKE cpu:", e)
    scene.cycles.samples = 512
    scene.cycles.use_denoising = False


def _heal_degenerate_uv(ob):
    """Грани, чья развёртка схлопнулась в линию (острые складки после
    прореживания), не получают при запекании ни одного пикселя и чернеют
    треугольником. Им отдаём точку развёртки соседней здоровой грани —
    цвет соседа вместо чёрного."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active

    def uv_area(f):
        a, b, c = (l[uv].uv for l in f.loops[:3])
        return abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) / 2

    eps = 1e-8
    bad = [f for f in bm.faces if uv_area(f) < eps]
    healed = 0
    for f in bad:
        best = None
        for e in f.edges:
            for g in e.link_faces:
                if g is not f and uv_area(g) >= eps:
                    best = g
                    break
            if best:
                break
        if best is None:
            continue
        cu = sum((l[uv].uv for l in best.loops), Vector((0, 0))) / len(best.loops)
        for l in f.loops:
            l[uv].uv = cu
        healed += 1
    bm.to_mesh(ob.data)
    bm.free()
    print(f"UVHEAL {ob.name} вырожденных={len(bad)} вылечено={healed}")


def _diag_black(ob, img):
    """Диагностика: грани, запёкшиеся почти чёрными."""
    w, h = img.size
    px = img.pixels[:]
    uv = ob.data.uv_layers.active.data
    bad = []
    for p in ob.data.polygons:
        cu = sum((uv[i].uv for i in p.loop_indices), Vector((0, 0))) / p.loop_total
        x, y = min(w - 1, int(cu.x * w)), min(h - 1, int(cu.y * h))
        k = (y * w + x) * 4
        lum = px[k] + px[k + 1] + px[k + 2]
        if lum < 0.05:
            bad.append((p.index, tuple(round(c, 2) for c in p.center),
                        tuple(round(c, 2) for c in p.normal), round(p.area, 4)))
    print(f"DIAG {ob.name} чёрных={len(bad)} из {len(ob.data.polygons)}")
    for b in bad[:12]:
        print("DIAG  ", b)


def bake_export(cells):
    _cycles_gpu()
    scene = bpy.context.scene
    out = []
    for name, colls, size, ratio in CHUNKS:
        objs = [o for c in colls for o in bpy.data.collections[c].objects
                if o.type == "MESH"]
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        for o in objs:
            o.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        bpy.ops.object.make_single_user(object=True, obdata=True)
        bpy.ops.object.transform_apply(location=True, rotation=True,
                                       scale=True)
        bpy.ops.object.join()
        ob = bpy.context.view_layer.objects.active
        ob.name = f"classic_{name}"
        mod = ob.modifiers.new("dec", "DECIMATE")
        mod.ratio = ratio
        mod.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=mod.name)
        bm = bmesh.new()
        bm.from_mesh(ob.data)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.to_mesh(ob.data)
        bm.free()

        # своя развёртка под запекание: старые UV не нужны
        while ob.data.uv_layers:
            ob.data.uv_layers.remove(ob.data.uv_layers[0])
        ob.data.uv_layers.new(name="bake")
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
        bpy.ops.uv.smart_project(angle_limit=math.radians(60),
                                 island_margin=0.006)
        bpy.ops.object.mode_set(mode="OBJECT")
        _heal_degenerate_uv(ob)

        img = bpy.data.images.new(f"classic_{cells}_{name}", size, size,
                                  alpha=False)
        for slot in ob.material_slots:
            nt = slot.material.node_tree
            node = nt.nodes.new("ShaderNodeTexImage")
            node.image = img
            for n in nt.nodes:
                n.select = False
            node.select = True
            nt.nodes.active = node
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.bake(type="COMBINED", margin=4, use_clear=True)
        if os.environ.get("BAKE_DIAG"):
            _diag_black(ob, img)

        # итоговый материал: только запечённая текстура (игра рисует unlit)
        m = bpy.data.materials.new(f"classic_{name}_baked")
        m.use_nodes = True
        nt = m.node_tree
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"],
                     nt.nodes["Principled BSDF"].inputs["Base Color"])
        ob.data.materials.clear()
        ob.data.materials.append(m)
        for p in ob.data.polygons:
            p.material_index = 0

        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        ob.select_set(True)
        path = os.path.join(MODELS, f"classic_island_{cells}_{name}.glb")
        bpy.ops.export_scene.gltf(
            filepath=path, export_format="GLB", use_selection=True,
            export_apply=True, export_yup=True, export_materials="EXPORT",
            export_image_format="JPEG", export_jpeg_quality=92,
            export_normals=False)
        tris = len(ob.data.polygons)
        out.append((name, tris, os.path.getsize(path)))
        print(f"BAKED {name} tris={tris} size={os.path.getsize(path)}")
        img.filepath_raw = os.path.join(os.environ.get("BAKE_DEBUG", "/tmp"),
                                        f"classic_{cells}_{name}.png")
        img.file_format = "PNG"
        if os.environ.get("BAKE_DEBUG"):
            img.save()
    return out


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    ap = argparse.ArgumentParser()
    ap.add_argument("--cells", type=int, default=15)
    ap.add_argument("--preview")
    ap.add_argument("--bake", action="store_true")
    ap.add_argument("--glow-json", help="куда записать огни ночи (без запекания)")
    a = ap.parse_args(argv)
    H, R = build(a.cells)
    if a.glow_json:
        # Оси игры: экспорт GLB идёт с export_yup — (x, y, z) Blender → (x, z, −y).
        import json
        out = [dict(g, pos=[round(g["pos"][0], 3), round(g["pos"][2], 3),
                            round(-g["pos"][1], 3)]) for g in GLOW]
        with open(a.glow_json, "w") as f:
            json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
        print(f"GLOW {len(out)} -> {a.glow_json}")
        return
    light_rig()
    tris = sum(sum(len(p.vertices) - 2 for p in o.data.polygons)
               for o in bpy.data.objects if o.type == "MESH"
               and o.users_collection[0].name != "proxy")
    print(f"ISLAND cells={a.cells} H={H:.2f} R={R:.2f} objects="
          f"{len(bpy.data.objects)} tris={tris}")
    if a.preview:
        preview(a.preview, H)
    if a.bake:
        bake_export(a.cells)


main()
