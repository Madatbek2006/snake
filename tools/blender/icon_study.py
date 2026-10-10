# ============================================================================
# ЭТЮД ИКОНКИ: несколько вариантов в мультяшном стиле классики
# ============================================================================
# Змейка — ТЕ ЖЕ детали, что в игре (голова автора из .blend, матовые бусины
# с пятнами, см. export_logo_snake.py), свет — дневной, как на острове.
# Каждый вариант — квадрат 1024² с прозрачным фоном: небо, обрезку под форму
# иконки и проверку на мелком размере делает tools/icon_sheet.py.
#
# Ничего не экспортирует и .blend автора НЕ сохраняет.
#
# Запуск:
#   Blender --background ~/Blender/snacke_model.blend \
#       --python tools/blender/icon_study.py -- <папка> [варианты, напр. ACE] [сторона]
#
# Иконка игры — вариант L («мини-остров», выбран владельцем 2026-10-11):
#   ... -- tools/icon L 2048   →  tools/make_icons.py собирает из него все
#   размеры для Android, iOS, macOS, веба и Windows.
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = ARGS[0] if ARGS else "/tmp/icons"
ONLY = ARGS[1] if len(ARGS) > 1 else "ABCDE"
# Сторона кадра: 1024 — этюд, 2048 — финальный рендер иконки.
RES = int(ARGS[2]) if len(ARGS) > 2 else 1024

# Детали змейки — из экспорта (без его main()).
_src = open(os.path.join(HERE, "export_logo_snake.py"), encoding="utf-8").read()
exec(_src[: _src.rindex("\nmain()")], globals())


def lin(h, a=1.0):
    out = []
    for i in (16, 8, 0):
        c = ((h >> i) & 0xFF) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, a)


def solid(name, hexcol, rough=0.85):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = lin(hexcol)
    b.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = 0.2
    return m


# ── Сцена ────────────────────────────────────────────────────────────────────
def scene_rig():
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x = sc.render.resolution_y = RES
    sc.render.film_transparent = True
    try:
        sc.eevee.taa_render_samples = 64 if RES <= 1024 else 256
    except AttributeError:
        pass
    w = bpy.data.worlds.new("sky")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = lin(0xB8DEFF)
    bg.inputs["Strength"].default_value = 1.0
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle = 3.4, math.radians(14)
    sun.color = lin(0xFFF0D8)[:3]
    so = bpy.data.objects.new("sun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = Vector((-0.45, 0.55, -0.70)).to_track_quat(
        "-Z", "Y").to_euler()
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, eye, look, name, lens=50, ortho=None):
    if ortho:
        cam.data.type = "ORTHO"
        cam.data.ortho_scale = ortho
    else:
        cam.data.type = "PERSP"
        cam.data.lens = lens
    cam.location = eye
    cam.rotation_euler = (Vector(look) - Vector(eye)).to_track_quat(
        "-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = os.path.join(OUT, f"{name}.png")
    bpy.ops.render.render(write_still=True)
    print(f"[icon] {name}")


# ── Предметы ─────────────────────────────────────────────────────────────────
NEW = []  # всё, что построил вариант, — убрать перед следующим


def keep(o):
    NEW.append(o)
    return o


def link(o):
    bpy.context.scene.collection.objects.link(o)
    return keep(o)


def apple(pos, r=0.55):
    """Яблоко игры: красный шар с ямкой, коричневый стебель и листик."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=40, v_segments=24, radius=r)
    for v in bm.verts:
        z = v.co.z / r
        v.co.x *= 1.0 + 0.06 * (1 - z * z)
        v.co.y *= 1.0 + 0.06 * (1 - z * z)
        v.co.z *= 0.92
        if z > 0.75:                      # ямка у стебля
            v.co.z -= (z - 0.75) * r * 0.55
    body = to_object(bm, "Apple", [solid("AppleRed", 0xF0463C, 0.55)])
    for p in body.data.polygons:
        p.use_smooth = True
    body.location = pos
    keep(body)  # to_object уже положил его в сцену
    bpy.ops.mesh.primitive_cylinder_add(radius=r * 0.09, depth=r * 0.6,
                                        location=(pos[0], pos[1], pos[2] + r * 0.85))
    stem = keep(bpy.context.active_object)
    stem.rotation_euler = (0.25, 0.1, 0)
    stem.data.materials.append(solid("Stem", 0x6B4A2A))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r * 0.32,
                                         location=(pos[0] + r * 0.28, pos[1],
                                                   pos[2] + r * 0.98))
    leaf = keep(bpy.context.active_object)
    leaf.scale = (1.0, 0.45, 0.12)
    leaf.rotation_euler = (0, -0.5, 0.4)
    leaf.data.materials.append(solid("Leaf", 0x57C23A))
    for o in (stem, leaf):
        for p in o.data.polygons:
            p.use_smooth = True
    return body


def tile(radius, top_hex=0x7BD34E, side_hex=0x8A5A36, height=0.7, square=False):
    """Платформа «кусочек острова»: трава сверху, земля по бокам."""
    if square:
        bpy.ops.mesh.primitive_cube_add(size=1)
        t = keep(bpy.context.active_object)
        t.scale = (radius, radius, height / 2)
        bpy.ops.object.transform_apply(scale=True)
        md = t.modifiers.new("bev", "BEVEL")
        md.width, md.segments = radius * 0.22, 6
    else:
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=radius,
                                            depth=height)
        t = keep(bpy.context.active_object)
        md = t.modifiers.new("bev", "BEVEL")
        md.width, md.segments = 0.25, 5
    t.location = (0, 0, -height / 2)
    top = solid("TileTop", top_hex, 0.95)
    side = solid("TileSide", side_hex, 0.95)
    t.data.materials.append(top)
    t.data.materials.append(side)
    for p in t.data.polygons:
        p.material_index = 0 if p.normal.z > 0.5 else 1
        p.use_smooth = True
    return t


# ── Змейка вдоль пути ────────────────────────────────────────────────────────
def lay_chain(parts, pts, max_segs=60, z0=0.0, tail=True, scale=1.0):
    """Цепочка деталей по ломаной [pts] (от головы к хвосту). Как в игре:
    брюхо на полу по собственной высоте детали, нос — вперёд по пути."""
    pts = [Vector((p[0], p[1], 0)) for p in pts]
    segs = [(a, b, (b - a).length) for a, b in zip(pts, pts[1:]) if (b - a).length > 1e-6]
    total = sum(s[2] for s in segs)

    def sample(s):
        s = max(0.0, min(total, s))
        for i, (a, b, L) in enumerate(segs):
            if s <= L or i == len(segs) - 1:
                d = (b - a) / L
                return a + d * min(s, L), math.atan2(-d.x, d.y)
            s -= L
        raise AssertionError

    def y_len(o):
        ys = [v.co.y for v in o.data.vertices]
        return (max(ys) - min(ys)) * scale

    placed = []

    def put(src, s):
        o = src.copy()
        o.data = src.data
        link(o)
        o.hide_render = False
        pos, yaw = sample(s)
        lo, hi = bounds(src)
        o.location = (pos.x, pos.y, z0 + (hi.z - lo.z) * scale / 2)
        o.rotation_euler = (0, 0, yaw)
        o.scale = (scale, scale, scale)
        placed.append(o)
        return o

    ov, s = 0.86, 0.0
    for name in ("LogoHead", "LogoNeck1", "LogoNeck2"):
        L = y_len(parts[name]) * ov
        put(parts[name], s + L * 0.5)
        s += L
    pitch = y_len(parts["LogoSeg"]) * 0.98
    tail_len = (y_len(parts["LogoTail1"]) + y_len(parts["LogoTail"])) * ov if tail else 0
    n = 0
    while s + pitch < total - tail_len and n < max_segs:
        put(parts["LogoSeg"], s + pitch * 0.5)
        s += pitch
        n += 1
    if tail:
        for name in ("LogoTail1", "LogoTail"):
            L = y_len(parts[name]) * ov
            put(parts[name], s + L * 0.5)
            s += L
    return placed


def arc(cx, cy, r, a0, a1, n=48):
    return [(cx + r * math.cos(a0 + (a1 - a0) * i / n),
             cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def cleanup():
    for o in NEW:
        if o.name in bpy.data.objects:
            bpy.data.objects.remove(o, do_unlink=True)
    NEW.clear()
    for c in list(bpy.data.collections):
        if c.name.startswith("mini") and not c.all_objects:
            bpy.data.collections.remove(c)


# ── Варианты ─────────────────────────────────────────────────────────────────
def v_head(parts, cam):
    """A — «Голова»: профиль, морда тянется к яблоку, тело уходит назад."""
    pts = [(0, 0), (0, 0.9)] + arc(1.7, 0.9, 1.7, math.radians(180), math.radians(70), 24)
    lay_chain(parts, pts, max_segs=12, tail=False)
    apple((0.05, -1.55, 0.6), r=0.6)
    shoot(cam, (-6.6, -1.6, 2.3), (0.3, -0.45, 0.55), "A_head", lens=50)


def load_game_island():
    """Запечённый остров классики 11×11 (как в игре), без освещения Blender."""
    files = ["ground", "island", "field", "border", "border2", "near", "groves"]
    before = set(bpy.data.objects)
    for f in files:
        p = os.path.join(ROOT, "assets", "models", f"classic_island_11_{f}.glb")
        bpy.ops.import_scene.gltf(filepath=p)
    for o in [o for o in bpy.data.objects if o not in before]:
        keep(o)
        # Свет и тени запечены в текстуры — показываем их без освещения
        # Blender, как это делает игра (иначе тень легла бы дважды).
        for slot in getattr(o, "material_slots", []):
            m = slot.material
            if m is None or not m.use_nodes:
                continue
            N, L = m.node_tree.nodes, m.node_tree.links
            b = N.get("Principled BSDF")
            out = N.get("Material Output")
            if b is None or out is None or not b.inputs["Base Color"].is_linked:
                continue
            tex = b.inputs["Base Color"].links[0].from_node
            if tex.type != "TEX_IMAGE":
                continue
            em = N.new("ShaderNodeEmission")
            L.new(tex.outputs["Color"], em.inputs["Color"])
            if tex.outputs.get("Alpha") is not None and b.inputs["Alpha"].is_linked:
                mix = N.new("ShaderNodeMixShader")
                tr = N.new("ShaderNodeBsdfTransparent")
                L.new(tex.outputs["Alpha"], mix.inputs[0])
                L.new(tr.outputs[0], mix.inputs[1])
                L.new(em.outputs[0], mix.inputs[2])
                L.new(mix.outputs[0], out.inputs["Surface"])
            else:
                L.new(em.outputs[0], out.inputs["Surface"])


# Змейка на поле игры — в его масштабе: клетка 1.5 мира = 1.25 единицы модели.
GAME = 1.5 / 1.25


def v_island(parts, cam):
    """Б — «Остров»: поле классики крупно, змейка уголком, яблоко."""
    load_game_island()
    C = 1.5
    pts = [(1.5 * C, -1.0 * C), (-2.0 * C, -1.0 * C), (-2.0 * C, 2.0 * C)]
    lay_chain(parts, pts, max_segs=8, scale=GAME)
    apple((3.4 * C, -1.0 * C, 0.55), r=0.6)
    shoot(cam, (6.5, -12.5, 10.5), (-0.6, 0.6, 0.0), "B_island", lens=50)


def v_field_ring(parts, cam):
    """М — «Кольцо на поле»: змейка свернулась вокруг яблока посреди поля."""
    load_game_island()
    R = 2.6
    pts = [(1.4, -3.1)] + arc(0, 0, R, math.radians(-60), math.radians(255), 64)
    lay_chain(parts, pts, max_segs=40, scale=GAME)
    apple((0, 0, 0.72), r=0.82)
    shoot(cam, (4.2, -11.0, 9.6), (0.2, 0.3, 0.0), "M_field_ring", lens=50)


# ── Мини-остров из кирпичиков сборки острова игры ───────────────────────────
_ISL = None


def isl():
    """build_classic_island.py — в СВОЁМ пространстве имён: у него свои lin и
    link с другими подписями."""
    global _ISL
    if _ISL is None:
        src = open(os.path.join(HERE, "build_classic_island.py"),
                   encoding="utf-8").read()
        _ISL = {"__name__": "isl",
                "__file__": os.path.join(HERE, "build_classic_island.py")}
        exec(src[: src.rindex("\nmain()")], _ISL)
    return _ISL


def mini_island(R, seed, plaza=None, deco=()):
    """Парящий островок + украшения по кромке. [deco] — (вид, угол°, радиус,
    размер). Масштаб — модели змейки (поле игры мельче в GAME раз)."""
    ns = isl()
    coll = bpy.data.collections.new(f"mini{seed}")
    bpy.context.scene.collection.children.link(coll)
    _, top_z = ns["island"](f"mini{seed}", R, R * 0.8, coll, seed=seed,
                            plaza=plaza, hills=0.0, drips=26)
    rnd = random.Random(seed)
    for k, (kind, ang, r, sz) in enumerate(deco):
        a = math.radians(ang)
        x, y = r * math.cos(a), r * math.sin(a)
        z = top_z(x, y)
        if kind == "tree":
            ns["puffy_tree"](x, y, z, sz, coll, rnd, 100 + k)
        elif kind == "pine":
            ns["pine"](x, y, z, sz, coll, rnd, 200 + k)
        elif kind == "bush":
            ns["bush"](x, y, z, sz, coll, rnd, 300 + k,
                       flowers=rnd.choice(["pink", "yellow", "white", None]))
        elif kind == "rock":
            ns["rock"](x, y, z, sz, coll, rnd, 400 + k)
        elif kind == "mush":
            ns["mushroom"](x, y, z, sz, coll, rnd, 500 + k)
        elif kind == "flowers":
            ns["flower_patch"](x, y, z, coll, rnd, 600 + k,
                               rnd.choice(["pink", "yellow", "white", "purple"]))
        elif kind == "grass":
            ns["grass_tuft"](x, y, z, sz, coll, rnd, 700 + k)
    for o in coll.all_objects:
        keep(o)
    return coll


# Кромка мини-острова: гуще сзади (+Y), спереди открыто — там змейка.
RIM = [("tree", 105, 3.75, 0.5), ("pine", 62, 3.85, 0.5), ("tree", 150, 3.6, 0.42),
       ("bush", 20, 3.8, 0.75), ("bush", 40, 3.55, 0.6), ("bush", 85, 3.5, 0.7),
       ("bush", 128, 3.75, 0.65), ("bush", 172, 3.7, 0.8), ("bush", 205, 3.85, 0.6),
       ("bush", 335, 3.85, 0.62), ("rock", 192, 3.95, 0.7), ("rock", 350, 3.9, 0.55),
       ("rock", 75, 4.0, 0.6), ("mush", 140, 3.25, 0.55), ("mush", 30, 3.3, 0.5),
       ("flowers", 230, 3.6, 1), ("flowers", 310, 3.55, 1), ("flowers", 95, 3.2, 1),
       ("grass", 250, 3.9, 1.0), ("grass", 290, 3.9, 1.0), ("grass", 160, 3.4, 1.0)]


def v_mini_ring(parts, cam):
    """Л — «Мини-остров»: парящий островок, змейка кольцом вокруг яблока."""
    mini_island(4.6, 7, deco=RIM)
    pts = [(1.25, -2.05)] + arc(0, 0, 2.05, math.radians(-60), math.radians(255), 64)
    lay_chain(parts, pts, max_segs=40)
    apple((0, 0, 0.66), r=0.7)
    shoot(cam, (-6.9, -14.1, 9.3), (0, 0.15, -1.45), "L_mini_ring", lens=50)


def v_mini_field(parts, cam):
    """П — «Мини-поле»: островок с клетчатой полянкой, змейка ползёт к яблоку."""
    C = 1.25
    mini_island(4.8, 9, plaza=(2.7, 2.7), deco=[d for d in RIM if d[0] != "mush"])
    checker(4, C, z=0.0)
    pts = [(0.5 * C, -0.5 * C), (-1.5 * C, -0.5 * C), (-1.5 * C, 1.5 * C), (0.9 * C, 1.5 * C)]
    lay_chain(parts, pts, max_segs=20)
    apple((1.5 * C, -0.5 * C, 0.45), r=0.45)
    shoot(cam, (-6.7, -14.3, 10.0), (0, 0.15, -1.4), "P_mini_field", lens=50)


def v_ring(parts, cam):
    """C — «Кольцо»: змейка свернулась вокруг яблока на травяной плитке."""
    tile(3.6)
    pts = [(1.2, -2.0)] + arc(0, 0, 2.15, math.radians(-60), math.radians(255), 64)
    lay_chain(parts, pts, max_segs=40)
    apple((0, 0, 0.62), r=0.72)
    shoot(cam, (0, -9.2, 8.6), (0, -0.2, 0.2), "C_ring", lens=50)


def v_letter(parts, cam):
    """D — «Буква S»: тело выложено буквой S, яблоко у носа."""
    t = tile(7.6, top_hex=0x7BD34E, side_hex=0x8A5A36, square=True)
    t.location.x = 0.8
    r = 1.55
    top = arc(0, r, r, math.radians(0), math.radians(270), 48)[::-1]
    bot = arc(0, -r, r, math.radians(90), math.radians(-180), 48)
    pts = [(1.6, r + 1.25)] + top + bot[1:]
    lay_chain(parts, pts, max_segs=60)
    apple((3.2, r + 1.25, 0.5), r=0.5)
    shoot(cam, (0.8, -6.5, 15.5), (0.8, 0.0, 0.0), "D_letter", lens=50)


def v_peek(parts, cam):
    """E — «Из-за яблока»: большое яблоко, голова выглядывает сбоку."""
    apple((-0.55, 0, 1.0), r=1.15)
    pts = [(0.95, -0.85), (1.15, 0.5), (0.4, 2.2), (-1.4, 2.6)]
    lay_chain(parts, pts, max_segs=6, tail=False)
    shoot(cam, (0.9, -6.0, 2.1), (0.15, 0, 0.85), "E_peek", lens=55)


def world_box(o):
    bpy.context.view_layer.update()
    cs = [o.matrix_world @ Vector(c) for c in o.bound_box]
    return (Vector((min(c.x for c in cs), min(c.y for c in cs), min(c.z for c in cs))),
            Vector((max(c.x for c in cs), max(c.y for c in cs), max(c.z for c in cs))))


def tongue(tip, length=0.5):
    """Раздвоенный язык из носа вперёд (−Y): стебель и две развилки."""
    red = solid("Tongue", 0xE8344A, 0.6)
    x, y, z = tip
    bpy.ops.mesh.primitive_cylinder_add(radius=0.045, depth=length,
                                        location=(x, y - length / 2, z))
    st = keep(bpy.context.active_object)
    st.rotation_euler = (math.pi / 2, 0, 0)
    st.data.materials.append(red)
    for side in (-1, 1):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=0.24,
                                            location=(x + side * 0.05, y - length - 0.09, z))
        f = keep(bpy.context.active_object)
        f.rotation_euler = (math.pi / 2, 0, side * 0.45)
        f.data.materials.append(red)


def checker(cells, cell, z=0.004, a=0xEADBA4, b=0xDCC78C):
    """Клетки поля игры: песок двух оттенков."""
    half = cells * cell / 2
    ma, mb = solid("SandA", a, 0.95), solid("SandB", b, 0.95)
    for i in range(cells):
        for j in range(cells):
            bpy.ops.mesh.primitive_plane_add(size=cell,
                location=(-half + (i + 0.5) * cell, -half + (j + 0.5) * cell, z))
            q = keep(bpy.context.active_object)
            q.data.materials.append(ma if (i + j) % 2 == 0 else mb)


def v_portrait(parts, cam):
    """Е — «Портрет»: морда крупно, язык наружу, тело уходит назад."""
    pts = [(0, 0), (0, 1.0)] + arc(1.5, 1.0, 1.5, math.radians(180), math.radians(60), 20)
    placed = lay_chain(parts, pts, max_segs=10, tail=False)
    lo, hi = world_box(placed[0])
    tongue((0, lo.y + 0.05, lo.z + (hi.z - lo.z) * 0.32))
    shoot(cam, (-2.5, -3.9, 1.55), (0.25, 0.05, 0.42), "F_portrait", lens=55)


def v_spiral(parts, cam):
    """Ж — «Спираль»: змейка свёрнута улиткой, голова снаружи, к яблоку."""
    tile(3.9, top_hex=0x7BD34E, side_hex=0x8A5A36)
    pts = []
    n = 120
    for k in range(n + 1):
        t = k / n
        th = math.radians(-30) + t * math.radians(720)
        r = 3.0 - t * 2.15
        pts.append((r * math.cos(th), r * math.sin(th)))
    lay_chain(parts, pts, max_segs=80)
    # нос — по касательной от начала спирали; яблоко впереди носа
    a, b = Vector((*pts[0], 0)), Vector((*pts[1], 0))
    d = (a - b).normalized()
    ap = a + d * 1.3
    apple((ap.x, ap.y, 0.5), r=0.5)
    shoot(cam, (0.0, -3.4, 15.5), (0.0, 0.1, 0.0), "G_spiral", lens=50)


def v_burrow(parts, cam):
    """З — «Из норки»: голова и шея поднимаются из норки на плитке."""
    tile(3.0, top_hex=0x7BD34E, side_hex=0x8A5A36)
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=0.78, depth=0.04,
                                        location=(0, 0.3, 0.0))
    hole = keep(bpy.context.active_object)
    hole.data.materials.append(solid("Hole", 0x2A1A10, 1.0))
    bpy.ops.mesh.primitive_torus_add(major_radius=0.86, minor_radius=0.14,
                                     location=(0, 0.3, 0.02))
    rim = keep(bpy.context.active_object)
    rim.scale = (1, 1, 0.55)
    rim.data.materials.append(solid("Rim", 0x7A5232, 0.95))
    for p in rim.data.polygons:
        p.use_smooth = True
    # шея стоймя: длина бусины вдоль Z
    z = -0.15
    for name, k in (("LogoNeck2", 1.0), ("LogoNeck1", 0.97)):
        src = parts[name]
        o = src.copy()
        o.data = src.data
        link(o)
        o.hide_render = False
        lo, hi = bounds(src)
        L = (hi.y - lo.y) * 0.86
        o.rotation_euler = (math.pi / 2, 0, 0)
        o.location = (0, 0.3, z + L / 2)
        z += L
    head = parts["LogoHead"].copy()
    head.data = parts["LogoHead"].data
    link(head)
    head.hide_render = False
    lo, hi = bounds(parts["LogoHead"])
    head.location = (0, 0.3 + (hi.y - lo.y) * 0.18, z + (hi.z - lo.z) * 0.32)
    head.rotation_euler = (math.radians(-18), math.radians(10), math.radians(-24))
    apple((1.7, -1.0, 0.5), r=0.52)
    shoot(cam, (-1.1, -6.2, 2.6), (0.3, 0.0, 1.0), "H_burrow", lens=52)


def v_field(parts, cam):
    """И — «Поле сверху»: классическая змейка по клеткам, вид сверху."""
    C = 1.25
    tile(7.4, top_hex=0x6BC448, side_hex=0x8A5A36, square=True)
    checker(5, C)
    pts = [(1 * C, -1 * C), (-1 * C, -1 * C), (-1 * C, 1 * C), (1 * C, 1 * C),
           (1 * C, 2 * C)]
    pts = [(1 * C, 0), (-1 * C, 0), (-1 * C, 2 * C), (1.6 * C, 2 * C)]
    lay_chain(parts, [(x, y - 1 * C) for x, y in pts], max_segs=40)
    apple((2 * C, -1 * C, 0.45), r=0.45)
    shoot(cam, (0.0, -0.01, 16.0), (0.0, 0.0, 0.0), "I_field", ortho=8.2)


def main():
    os.makedirs(OUT, exist_ok=True)
    parts = build_parts()
    for o in parts.values():
        o.hide_render = True
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o not in parts.values():
            o.hide_render = True
    cam = scene_rig()
    todo = {"A": v_head, "B": v_island, "C": v_ring, "D": v_letter, "E": v_peek,
            "F": v_portrait, "G": v_spiral, "H": v_burrow, "I": v_field,
            "L": v_mini_ring, "M": v_field_ring, "P": v_mini_field}
    for k, fn in todo.items():
        if k in ONLY:
            fn(parts, cam)
            cleanup()


main()
