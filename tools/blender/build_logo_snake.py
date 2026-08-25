# Генератор змейки «как на логотипе» (assets/logo.jpg): низкополигональные
# гранёные звенья-«самородки», клиновидная голова с глазами, сужающийся хвост.
# Строит детали процедурно (bmesh-лофт по сечениям + сид-джиттер + limited
# dissolve → крупные неровные грани), без исходного .blend.
#
# Запуск (headless):
#   Blender --background --factory-startup --python build_logo_snake.py -- preview
#   Blender --background --factory-startup --python build_logo_snake.py -- export
# preview → PNG-превью цепочки в ракурсе логотипа (PREVIEW_PNG);
# export  → GLB + манифест через универсальный парсер движка (export_scene.py)
#           в assets/models/ — имена файлов те же, что грузит игра.
import math
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Vector

ENGINE_PARSER = ("/Users/madatbeknematjonov/MyProjects/tiny3d/"
                 "tools/blender/export_scene.py")
MODELS_DIR = "/Users/madatbeknematjonov/MyProjects/snake/assets/models/"
MANIFEST = MODELS_DIR + "snake_materials.json"
PREVIEW_PNG = ("/private/tmp/claude-501/-Users-madatbeknematjonov-MyProjects-"
               "snake/625a6f3f-7696-4d40-b4d5-8d3761ccede1/scratchpad/"
               "logo_snake_preview.png")

# ── Палитра (sRGB → linear делает сам Blender при задании через ноды? Нет:
# base_color задаём ЛИНЕЙНЫМИ значениями; ниже — переведённые из sRGB) ───────
def srgb2lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(r, g, b):
    return (srgb2lin(r / 255), srgb2lin(g / 255), srgb2lin(b / 255), 1.0)


GREEN = rgb(47, 168, 92)        # тело: изумрудный, как на логотипе
EYE_WHITE = rgb(238, 243, 245)  # белок глаза
EYE_BLACK = rgb(12, 16, 20)     # зрачок


# ── Материалы ────────────────────────────────────────────────────────────────
def make_mat(name, color, rough=0.55):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    return m


# ── Геометрия ────────────────────────────────────────────────────────────────
# 8-точечное «чемоданное» сечение самородка: плоское дно, скошенные борта,
# срезанная плоская макушка. w/h — ПОЛУширина и полная высота.
def section_pts(w, h, topf=0.72, botf=0.86):
    # Почти куб с фасками: большая плоская макушка, чуть скошенные борта.
    return [(-w * botf, -h / 2), (-w, -h * 0.12), (-w * 0.92, h * 0.32),
            (-w * topf, h / 2), (w * topf, h / 2), (w * 0.92, h * 0.32),
            (w, -h * 0.12), (w * botf, -h / 2)]


def loft(bm, stations, cap_back=0.0, cap_front=0.0):
    """Лофт по станциям [(z, w, h, yoff), …] (z вперёд, к носу). Торцы — веером
    в центральную точку, выдвинутую на cap_back/cap_front (купол)."""
    rings = []
    for (z, w, h, yoff) in stations:
        ring = [bm.verts.new((x, y + yoff, z)) for (x, y) in section_pts(w, h)]
        rings.append(ring)
    n = len(section_pts(1, 1))
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    z0, _, _, y0 = stations[0]
    z1, _, _, y1 = stations[-1]
    c0 = bm.verts.new((0, y0, z0 - cap_back))
    c1 = bm.verts.new((0, y1, z1 + cap_front))
    for k in range(n):
        bm.faces.new((rings[0][(k + 1) % n], rings[0][k], c0))
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % n], c1))
    return rings


def facet(bm, seed, jitter=0.032, angle_deg=12.0):
    """Стиль логотипа: сид-джиттер вершин + limited dissolve → крупные
    неровные плоские грани."""
    rnd = random.Random(seed)
    for v in bm.verts:
        v.co.x += rnd.uniform(-jitter, jitter)
        v.co.y += rnd.uniform(-jitter, jitter)
        v.co.z += rnd.uniform(-jitter, jitter)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(angle_deg),
                             verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])


def bm_to_object(bm, name, mat):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(obj)
    return obj


def nugget(name, mat, seed, w, h, half_len, cap=0.06, taper=0.86):
    """Звено-«самородок»: бочонок из трёх сечений с куполами на торцах."""
    bm = bmesh.new()
    loft(bm, [(-half_len, w * taper, h * taper, 0.0),
              (0.0, w, h, 0.0),
              (half_len, w * taper, h * taper, 0.0)],
         cap_back=cap, cap_front=cap)
    facet(bm, seed)
    return bm_to_object(bm, name, mat)


def multi_nugget(name, mat, seed, specs):
    """Несколько самородков в одном меше (для хвоста): specs =
    [(zc, w, h, half_len, cap), …]."""
    bm = bmesh.new()
    for i, (zc, w, h, half_len, cap) in enumerate(specs):
        sub = bmesh.new()
        loft(sub, [(-half_len, w * 0.86, h * 0.86, 0.0),
                   (0.0, w, h, 0.0),
                   (half_len, w * 0.86, h * 0.86, 0.0)],
             cap_back=cap, cap_front=cap)
        facet(sub, seed + i)
        me = bpy.data.meshes.new("_tmp")
        sub.to_mesh(me)
        sub.free()
        me.transform(Matrix.Translation((0, 0, zc)))
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    return bm_to_object(bm, name, mat)


def eye_blob(bm_target, center, scale, seed, mat_index):
    """Гранёная «миндалина» глаза: приплюснутая икосфера, грани которой
    получают материал mat_index. Добавляется прямо в bm головы."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    rnd = random.Random(seed)
    for v in bm.verts:
        v.co.x += rnd.uniform(-0.04, 0.04)
        v.co.y += rnd.uniform(-0.04, 0.04)
        v.co.z += rnd.uniform(-0.04, 0.04)
    me = bpy.data.meshes.new("_eye")
    bm.to_mesh(me)
    bm.free()
    mtx = Matrix.Translation(center) @ Matrix.Diagonal(
        (scale[0], scale[1], scale[2], 1.0))
    me.transform(mtx)
    nf0 = len(bm_target.faces)
    bm_target.from_mesh(me)
    bpy.data.meshes.remove(me)
    bm_target.faces.ensure_lookup_table()
    for f in bm_target.faces[nf0:]:
        f.material_index = mat_index


def build_head(mat_body, mat_white, mat_black):
    """Голова с логотипа: длинный НИЗКИЙ клин гадюки — высокий затылок, долгий
    плоский скат макушки к тупому носу-«зубилу», дно плоское (лежит на полу).
    Глаз — белая грань ЗАПОДЛИЦО со скулой, в ней квадратный чёрный зрачок."""
    bm = bmesh.new()
    bottom = -0.30  # плоское дно: yoff каждой станции = bottom + h/2
    st = [(-0.92, 0.42, 0.52),   # шея (стык с neck1)
          (-0.45, 0.57, 0.62),   # затылок — самая высокая точка
          (0.00, 0.60, 0.50),    # скулы (самое широкое) — здесь глаза
          (0.50, 0.42, 0.32),    # середина морды
          (0.95, 0.24, 0.20)]    # кончик — широкое «зубило», торец плоский
    loft(bm, [(z, w, h, bottom + h / 2) for (z, w, h) in st],
         cap_back=0.05, cap_front=0.03)
    facet(bm, seed=101, jitter=0.018, angle_deg=13.0)
    # Глаза «нарисованы» на скуле: тонкий белый «осколок» ЗАПОДЛИЦО с бортом
    # (позицию стенки берём из фактического меша — джиттер её сдвигает),
    # зрачок — чёрный квадратик по центру белка, на волос наружу.
    wall = max(v.co.x for v in bm.verts
               if -0.30 < v.co.z < 0.20 and -0.05 < v.co.y < 0.15)
    for sx, s1, s2 in ((-1, 201, 202), (1, 301, 302)):
        eye_blob(bm, (sx * (wall - 0.048), 0.058, -0.04),
                 (0.055, 0.110, 0.210), s1, 1)
        eye_blob(bm, (sx * (wall - 0.004), 0.056, -0.03),
                 (0.038, 0.068, 0.078), s2, 2)
    me = bpy.data.meshes.new("LogoHead")
    bm.to_mesh(me)
    bm.free()
    for m in (mat_body, mat_white, mat_black):
        me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new("LogoHead", me)
    bpy.context.collection.objects.link(obj)
    return obj


def level_and_center(obj, body_h=0.78):
    """Игра ставит центр bounds ВСЕХ звеньев на одну высоту (пол-сегмента).
    Чтобы низкие детали (голова, хвост) стояли брюхом на полу, а не висели,
    добиваем их bounds снизу до body_h крошечным скрытым треугольником под
    телом, затем центрируем геометрию по bounds (как делает экспортёр)."""
    me = obj.data
    ys = [v.co.y for v in me.vertices]
    top, bot = max(ys), min(ys)
    if top - bot < body_h - 1e-4:
        pad = top - body_h
        bm = bmesh.new()
        bm.from_mesh(me)
        e = 0.006
        v0 = bm.verts.new((0, pad, 0))
        v1 = bm.verts.new((e, pad, 0))
        v2 = bm.verts.new((0, pad, e))
        bm.faces.new((v0, v1, v2))
        bm.to_mesh(me)
        bm.free()
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    c = Vector(((max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2,
                (max(zs) + min(zs)) / 2))
    me.transform(Matrix.Translation(-c))


def build_parts():
    """Все шесть деталей цепочки. Размеры близки к прежней робо-модели, чтобы
    раскладка по позвоночнику (перекрытия, шаг, высота брюха) не поехала."""
    green = make_mat("SnakeGreen", GREEN)
    white = make_mat("EyeWhite", EYE_WHITE, rough=0.35)
    black = make_mat("EyePupil", EYE_BLACK, rough=0.30)
    parts = {
        "LogoHead": build_head(green, white, black),
        "LogoNeck1": nugget("LogoNeck1", green, 11, 0.545, 0.74, 0.40,
                            cap=0.09, taper=0.80),
        "LogoNeck2": nugget("LogoNeck2", green, 22, 0.530, 0.78, 0.42,
                            cap=0.09, taper=0.80),
        "LogoSeg": nugget("LogoSeg", green, 33, 0.530, 0.78, 0.44,
                          cap=0.10, taper=0.80),
        "LogoTail1": nugget("LogoTail1", green, 44, 0.460, 0.68, 0.40,
                            cap=0.09, taper=0.74),
        "LogoTail": multi_nugget("LogoTail", green, 55, [
            (-0.54, 0.390, 0.58, 0.24, 0.07),
            (0.02, 0.310, 0.46, 0.20, 0.07),
            (0.52, 0.220, 0.33, 0.17, 0.10),
        ]),
    }
    for o in parts.values():
        level_and_center(o)
    return parts


# ── Превью: цепочка в позе логотипа + камера + свет ─────────────────────────
def chain_layout(parts):
    """Раскладывает копии деталей вдоль Г-образного пути (как на логотипе).
    Путь — ломаная из точек на полу; звенья идут по длине дуги."""
    # Путь ОТ ГОЛОВЫ К ХВОСТУ (сетка ~1.0), поворот как на логотипе.
    pts = [Vector((3.2, 0, 3.2)), Vector((-2.2, 0, -2.2)),
           Vector((-2.2 - 2.8, 0, -2.2 + 2.8))]
    # Дуга: накопленные длины.
    segs = [(a, b, (b - a).length) for a, b in zip(pts, pts[1:])]
    total = sum(s[2] for s in segs)

    def sample(s):
        s = max(0.0, min(total, s))
        for a, b, L in segs:
            if s <= L or (a, b, L) is segs[-1]:
                t = 0 if L == 0 else min(1.0, s / L)
                d = (b - a) / (L or 1)
                return a + (b - a) * t, math.atan2(-d.x, -d.z)
            s -= L
        raise AssertionError

    def put(src, s, y):
        o = src.copy()
        bpy.context.collection.objects.link(o)
        pos, yaw = sample(s)
        o.location = (pos.x, y, pos.z)
        o.rotation_euler = (0, yaw, 0)
        return o

    def z_len(o):
        zs = [v.co.z for v in o.data.vertices]
        return max(zs) - min(zs)

    # Как в ИГРЕ: концевые звенья с перекрытием 0.86, сегменты — почти встык
    # (шаг ≈ длина бусины), между ними читаются зазоры, как на логотипе.
    ov = 0.86
    y = 0.39  # брюхо на полу (высота сегмента 0.78)
    s = 0.0
    for name in ("LogoHead", "LogoNeck1", "LogoNeck2"):
        L = z_len(parts[name]) * ov
        put(parts[name], s + L * 0.5, y)
        s += L
    seg_pitch = z_len(parts["LogoSeg"]) * 0.98
    while s + seg_pitch < total - 2.4:
        put(parts["LogoSeg"], s + seg_pitch * 0.5, y)
        s += seg_pitch
    for name in ("LogoTail1", "LogoTail"):
        L = z_len(parts[name]) * ov
        put(parts[name], s + L * 0.5, y)
        s += L
    # Исходники убираем из вида (копии уже расставлены).
    for o in parts.values():
        o.hide_render = True
        o.hide_viewport = True


def setup_preview_scene():
    sc = bpy.context.scene
    # Пол — тёмно-синий, как фон логотипа.
    bpy.ops.mesh.primitive_plane_add(size=40)
    floor = bpy.context.active_object
    floor.data.materials.append(make_mat("Floor", rgb(13, 27, 46), rough=0.9))
    floor.rotation_euler = (math.radians(-90), 0, 0)  # XZ-плоскость, Y вверх
    floor.location = (0, 0, 0)

    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    bpy.context.collection.objects.link(sun)
    sun.data.energy = 3.2
    sun.rotation_euler = (math.radians(-55), math.radians(-30), 0)

    fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", 'AREA'))
    bpy.context.collection.objects.link(fill)
    fill.data.energy = 600
    fill.data.size = 12
    fill.location = (6, 8, 6)
    fill.rotation_euler = (math.radians(-90), 0, 0)

    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    bpy.context.collection.objects.link(cam)
    target = Vector((-0.8, 0.4, 0.2))
    cam.location = target + Vector((8.2, 6.2, 8.2))
    cam.rotation_euler = (
        (target - cam.location).to_track_quat('-Z', 'Y').to_euler())
    sc.camera = cam

    sc.render.resolution_x = 1024
    sc.render.resolution_y = 1024
    sc.render.filepath = PREVIEW_PNG
    sc.view_settings.view_transform = 'Standard'
    for eng in ('BLENDER_EEVEE_NEXT', 'BLENDER_EEVEE'):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            continue
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs["Color"].default_value = (*rgb(10, 20, 36)[:3], 1.0)
    bg.inputs["Strength"].default_value = 1.0


def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def main():
    mode = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "preview"
    clear_scene()
    parts = build_parts()
    for name, o in parts.items():
        zs = [v.co.z for v in o.data.vertices]
        xs = [v.co.x for v in o.data.vertices]
        ys = [v.co.y for v in o.data.vertices]
        print(f"{name}: size=({max(xs)-min(xs):.2f},{max(ys)-min(ys):.2f},"
              f"{max(zs)-min(zs):.2f}) tris≈{len(o.data.polygons)}")

    if mode == "preview":
        chain_layout(parts)
        setup_preview_scene()
        bpy.ops.render.render(write_still=True)
        print("PREVIEW ->", PREVIEW_PNG)
        # Крупный план головы с ракурса логотипа (сбоку-спереди-сверху).
        sc = bpy.context.scene
        cam = sc.camera
        # Голова в раскладке — первое звено пути: центр около (2.6, 0.39, 2.6),
        # курс к (-2.2,-2.2). Смотрим с правого борта чуть спереди.
        head_pos = Vector((2.75, 0.35, 2.75))
        cam.location = head_pos + Vector((3.4, 2.1, 0.2))
        cam.rotation_euler = ((head_pos - cam.location)
                              .to_track_quat('-Z', 'Y').to_euler())
        sc.render.filepath = PREVIEW_PNG.replace(".png", "_head.png")
        bpy.ops.render.render(write_still=True)
        print("HEAD ->", sc.render.filepath)
        return

    # ── Экспорт через универсальный парсер движка ────────────────────────────
    # Детали построены в конвенции ИГРЫ (Y вверх, нос по +Z), а экспорт GLB
    # (export_yup) пересчитывает из НАТИВНОЙ блендеровской (Z вверх). Поворот
    # +90° вокруг X переводит первую во вторую: Y→Z (верх), +Z→−Y (нос).
    rx = Matrix.Rotation(math.radians(90), 4, 'X')
    for o in parts.values():
        o.data.transform(rx)

    # Мир в манифест — прежний тёмно-серый ambient игры (0.0509), не превью.
    w = bpy.data.worlds.new("Export")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs["Color"].default_value = (0.0509, 0.0509, 0.0509, 1.0)
    bg.inputs["Strength"].default_value = 1.0
    units = [
        ("snake_head", ["LogoHead"], None),
        ("snake_neck1", ["LogoNeck1"], None),
        ("snake_neck2", ["LogoNeck2"], None),
        ("snake_body_segment", ["LogoSeg"], None),
        ("snake_tail1", ["LogoTail1"], None),
        ("snake_tail", ["LogoTail"], None),
    ]
    import json
    exec(open(ENGINE_PARSER, encoding="utf-8").read(), globals())
    print(json.dumps(export_units(units, MODELS_DIR, MANIFEST,  # noqa: F821
                                  tex_size=256)))


main()
