# ============================================================================
# ЗМЕЙКА ЛОГОТИПА: голова — ИЗ .blend ПОЛЬЗОВАТЕЛЯ, тело и хвост — процедурно
# ============================================================================
# Голова берётся как есть из ~/Blender/snacke_model.blend (объекты Cube —
# череп с надбровьями, Cube.001 — пара глазных шаров, оба с модификатором
# Mirror). Скрипт НИЧЕГО не сохраняет в .blend пользователя: правки живут
# только в памяти запущенного Blender.
#
# Тело/хвост строятся под голову и под логотип (assets/logo.jpg):
#   • бусина — гранёный «сундучок»: большая плоская макушка, узкая фаска по
#     верхнему ребру (тот самый светлый кант на логотипе), почти отвесные
#     борта, скошенные торцы;
#   • хвост — ОДНО удлинённое сужающееся звено с тупым плоским срезом
#     (на логотипе именно так, а не цепочка уменьшающихся бусин и не шип).
#
# Оси: в .blend пользователя нос смотрит в −Y, верх — +Z (нативная конвенция
# Blender). Экспортёр движка пишет GLB с export_yup, что даёт −Y → +Z и
# +Z → +Y: ровно то, что ждёт игра (ось длины — Z, нос в +Z, верх — Y).
#
# Запуск:
#   Blender --background ~/Blender/snacke_model.blend \
#           --python tools/blender/export_logo_snake.py -- preview
#   Blender --background ~/Blender/snacke_model.blend \
#           --python tools/blender/export_logo_snake.py -- export
import json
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
PREVIEW_DIR = ("/private/tmp/claude-501/-Users-madatbeknematjonov-MyProjects-"
               "snake/625a6f3f-7696-4d40-b4d5-8d3761ccede1/scratchpad/")

# Объекты головы в .blend пользователя.
SRC_HEAD = "Cube"       # череп с надбровьями (Mirror по X)
SRC_EYES = "Cube.001"   # пара глазных шаров (Mirror по X)


# ── Палитра логотипа (замерена по assets/logo.jpg) ───────────────────────────
def srgb2lin(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def rgb(r, g, b):
    return (srgb2lin(r / 255), srgb2lin(g / 255), srgb2lin(b / 255), 1.0)


GREEN = rgb(36, 175, 105)      # доминирующий зелёный освещённых граней
EYE_WHITE = rgb(226, 232, 235)
EYE_PUPIL = rgb(8, 12, 14)


# ── Мультяшный материал тела (классика — мультяшный остров) ─────────────────
# Глянец и острые грани делали змейку «стеклянной» рядом с мягким островом.
# Теперь тело матовое, с объёмом в самом цвете: светлое брюхо, сочные бока,
# светлая спинка и тёмные пятна по спине. Запекается в текстуру (DIFFUSE),
# а игра перекрашивает её в выбранную расцветку, СОХРАНЯЯ яркость, — брюхо
# и пятна остаются при любом цвете (см. _tinted в snake_game.dart).
TOON_BACK = 0x5CD266
TOON_SIDE = 0x2E9E48
TOON_BELLY = 0xE4F2A8
TOON_SPOTS = 0x2B8C45   # мягче: тёмные мелкие читались дырочками


def _hex(h):
    return rgb((h >> 16) & 0xFF, (h >> 8) & 0xFF, h & 0xFF)


def make_toon_body(name):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    b = N["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.9
    b.inputs["Metallic"].default_value = 0.0
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = N.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[0].color = _hex(TOON_BELLY)
    cr.elements[1].position = 1.0
    cr.elements[1].color = _hex(TOON_BACK)
    cr.elements.new(0.30).color = _hex(TOON_BELLY)
    cr.elements.new(0.42).color = _hex(TOON_SIDE)
    L.new(sep.outputs["Z"], ramp.inputs[0])
    # пятна — только по спинке
    vor = N.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 2.1  # крупнее и реже
    L.new(tc.outputs["Object"], vor.inputs["Vector"])
    sp = N.new("ShaderNodeMapRange")
    L.new(vor.outputs["Distance"], sp.inputs["Value"])
    sp.inputs["From Min"].default_value = 0.24
    sp.inputs["From Max"].default_value = 0.31
    sp.inputs["To Min"].default_value = 1.0
    sp.inputs["To Max"].default_value = 0.0
    top = N.new("ShaderNodeMapRange")
    L.new(sep.outputs["Z"], top.inputs["Value"])
    top.inputs["From Min"].default_value = 0.62
    top.inputs["From Max"].default_value = 0.75
    mul = N.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    L.new(sp.outputs[0], mul.inputs[0])
    L.new(top.outputs[0], mul.inputs[1])
    mix = N.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    L.new(mul.outputs[0], mix.inputs["Factor"])
    L.new(ramp.outputs[0], mix.inputs[6])
    mix.inputs[7].default_value = _hex(TOON_SPOTS)
    L.new(mix.outputs[2], b.inputs["Base Color"])
    return m


def soften(obj, width=0.06):
    """Скруглить рёбра фаской (форма та же) и сгладить затенение: острые
    грани с бликом и давали «стекло»."""
    md = obj.modifiers.new("soft", "BEVEL")
    md.width = width
    # Один сегмент: скос + сглаженное затенение дают мягкое ребро, а три
    # сегмента раздували звено с ~100 до 816 треугольников — в длинной змейке
    # до 130 звеньев это ~100 тыс. на одну змейку.
    md.segments = 1
    md.limit_method = "ANGLE"
    md.angle_limit = math.radians(35)
    for p in obj.data.polygons:
        p.use_smooth = True


def make_mat(name, color, rough=0.55):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = color
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = 0.0
    return m


# ── Гранёная бусина ──────────────────────────────────────────────────────────
def box_section(w, h, ctop=0.26, cbot=0.16, cside=0.20):
    """Сечение «сундучка»: плоская макушка, ФАСКА по верхнему ребру (светлый
    кант логотипа), отвесные борта, скошенное дно. w/h — ПОЛУширина и
    ПОЛНАЯ высота; c* — доли фаски."""
    hh = h / 2
    tx, ty = w * ctop, hh * ctop          # верхняя фаска
    bx, by = w * cbot, hh * cbot          # нижняя фаска
    sy = hh * cside                       # где борт переходит в фаску
    return [
        (-w + tx, hh), (w - tx, hh),                  # макушка
        (w, hh - ty - sy * 0.0), (w, -hh + by),       # правый борт
        (w - bx, -hh), (-w + bx, -hh),                # дно
        (-w, -hh + by), (-w, hh - ty),                # левый борт
    ]


def loft(bm, stations, cap_lo=True, cap_hi=True):
    """Лофт по станциям [(z, w, h, yoff), …]. Торцы закрываются плоским веером
    в центр сечения — на логотипе торцы бусин именно плоские."""
    rings = []
    for (z, w, h, yoff) in stations:
        rings.append([bm.verts.new((x, y + yoff, z))
                      for (x, y) in box_section(w, h)])
    n = len(rings[0])
    for a, b in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((a[k], a[(k + 1) % n], b[(k + 1) % n], b[k]))
    if cap_lo:
        z, _, _, yoff = stations[0]
        c = bm.verts.new((0, yoff, z))
        for k in range(n):
            bm.faces.new((rings[0][(k + 1) % n], rings[0][k], c))
    if cap_hi:
        z, _, _, yoff = stations[-1]
        c = bm.verts.new((0, yoff, z))
        for k in range(n):
            bm.faces.new((rings[-1][k], rings[-1][(k + 1) % n], c))
    return rings


def finish(bm, seed, jitter=0.010, angle_deg=6.0):
    """Лёгкая ручная неровность + слияние компланарных граней: на логотипе
    бусины ровные, поэтому джиттер маленький, а угол слияния низкий (иначе
    фаски-канты растворяются в бортах и светлая полоска пропадает)."""
    rnd = random.Random(seed)
    for v in bm.verts:
        v.co.x += rnd.uniform(-jitter, jitter)
        v.co.y += rnd.uniform(-jitter, jitter)
        v.co.z += rnd.uniform(-jitter, jitter)
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(angle_deg),
                             verts=bm.verts[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])


def to_object(bm, name, mats):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for m in mats:
        me.materials.append(m)
    for p in me.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def bead(name, mat, seed, w, h, length, end=0.66, waist=1.0):
    """Бусина тела: середина полной ширины, торцы поджаты (end) — получается
    скошенный торец, как на логотипе. length — ПОЛНАЯ длина по Y (вдоль тела).

    end=0.66, а не прежние 0.84. При 0.84 торец поджимался всего на 16%, и на
    стыке двух бусин получалась ложбинка глубиной 0.08 юнита при ширине тела
    1.19 — семь процентов ширины. В кадре это не читалось: цепочка выглядела
    СПЛОШНОЙ трубой (замерено по профилю бусины). 0.66 углубляет паз вдвое,
    и стык становится настоящей границей между звеньями.
    ВНИМАНИЕ: строим вдоль −Y…+Y, но loft работает по третьей координате, так
    что здесь «z» станции = координата вдоль тела; поворот в −Y делаем ниже."""
    hl = length / 2
    bm = bmesh.new()
    loft(bm, [(-hl, w * end, h * end, 0.0),
              (-hl * 0.62, w, h, 0.0),
              (0.0, w * waist, h * waist, 0.0),
              (hl * 0.62, w, h, 0.0),
              (hl, w * end, h * end, 0.0)])
    finish(bm, seed)
    return to_object(bm, name, [mat])


def tail_tip(name, mat, seed, w, h, length, tip=0.60):
    """Хвост логотипа: ОДНО удлинённое звено, РОВНО сужающееся к тупому
    ПЛОСКОМУ срезу (не шип, не цепочка уменьшающихся бусин и не пуля —
    на логотипе конец обрублен плоской гранью)."""
    hl = length / 2
    bm = bmesh.new()
    # Прямой клин: у основания ширина бусины, дальше линейное сужение до tip.
    # Скос только у самого основания — там стык с предыдущим звеном.
    prof = [(-1.00, 0.80), (-0.90, 1.00), (-0.20, 0.87),
            (0.55, 0.72), (1.00, tip)]
    loft(bm, [(t * hl, w * s, h * s, 0.0) for (t, s) in prof])
    finish(bm, seed)
    return to_object(bm, name, [mat])


# ── Голова из .blend пользователя ────────────────────────────────────────────
def _dup_applied(name):
    """Копия объекта сцены с применёнными модификаторами (Mirror)."""
    src = bpy.data.objects[name]
    d = src.copy()
    d.data = src.data.copy()
    bpy.context.collection.objects.link(d)
    mw = d.matrix_world.copy()
    d.parent = None
    d.matrix_world = mw
    d.hide_viewport = False
    d.hide_set(False)
    bpy.ops.object.select_all(action='DESELECT')
    d.select_set(True)
    bpy.context.view_layer.objects.active = d
    for m in list(d.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=m.name)
        except Exception:
            d.modifiers.remove(m)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    return d


def bounds(obj):
    xs = [v.co.x for v in obj.data.vertices]
    ys = [v.co.y for v in obj.data.vertices]
    zs = [v.co.z for v in obj.data.vertices]
    return (Vector((min(xs), min(ys), min(zs))),
            Vector((max(xs), max(ys), max(zs))))


def build_head(green, white, black):
    """LogoHead = череп пользователя + его глаза, КАК ОН ИХ СДЕЛАЛ.

    Зрачок скрипт БОЛЬШЕ НЕ ЛЕПИТ. Раньше здесь был `add_pupils`: он приклеивал
    к белкам два кубика-пластинки, потому что в первой версии .blend зрачков не
    было вовсе. Теперь пользователь разметил их сам — в объекте глаз ([SRC_EYES])
    два слота материала, и часть полигонов отдана второму. Эту разметку и
    переносим: слот 0 → белок, слот 1 и дальше → зрачок. Свои кубики поверх
    авторских были просто мусором на модели.
    """
    skull = _dup_applied(SRC_HEAD)
    eyes = _dup_applied(SRC_EYES)

    bm = bmesh.new()
    bm.from_mesh(skull.data)
    for f in bm.faces:
        f.material_index = 0
    nf0 = len(bm.faces)
    # Материал каждого полигона глаз запоминаем ДО слияния: у bmesh индексы
    # слотов свои, а исходный объект после from_mesh мы удаляем.
    eye_slots = [p.material_index for p in eyes.data.polygons]
    bm.from_mesh(eyes.data)
    bm.faces.ensure_lookup_table()
    pupil_faces = 0
    for i, f in enumerate(bm.faces[nf0:]):
        slot = eye_slots[i] if i < len(eye_slots) else 0
        f.material_index = 1 if slot == 0 else 2
        if slot != 0:
            pupil_faces += 1
    print(f"[head] глаза автора: {len(eye_slots)} полигонов, "
          f"из них зрачок {pupil_faces}")
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    lo, hi = bounds(skull)
    neck = [v.co for v in skull.data.vertices if v.co.y > hi.y - 0.20]
    neck_w = (max(v.x for v in neck) - min(v.x for v in neck)) if neck else 0
    neck_h = (max(v.z for v in neck) - min(v.z for v in neck)) if neck else 0
    print(f"[head] size=({hi.x-lo.x:.3f},{hi.y-lo.y:.3f},{hi.z-lo.z:.3f}) "
          f"neck={neck_w:.3f}x{neck_h:.3f}")

    for o in (skull, eyes):
        md = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.meshes.remove(md)
    head = to_object(bm, "LogoHead", [green, white, black])
    return head, (hi.y - lo.y), neck_w, neck_h


# ── Сборка всех деталей ──────────────────────────────────────────────────────
def center_bounds(obj):
    """Центрируем геометрию на её bounds — как делает экспортёр движка. Высоты
    деталей РАЗНЫЕ (голова ниже бусины, хвост ниже головы), и это нормально:
    игра ставит каждую деталь брюхом на пол по её собственным bounds
    (см. _placeParts в snake_game.dart)."""
    me = obj.data
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    me.transform(Matrix.Translation((
        -(max(xs) + min(xs)) / 2, -(max(ys) + min(ys)) / 2,
        -(max(zs) + min(zs)) / 2)))


def build_parts():
    green = make_toon_body("SnakeGreen")
    white = make_mat("EyeWhite", EYE_WHITE, rough=0.30)
    black = make_mat("EyePupil", EYE_PUPIL, rough=0.35)

    head, head_len, neck_w, neck_h = build_head(green, white, black)

    # Пропорции тела ЗАМЕРЕНЫ по логотипу (assets/logo.jpg, шаг сетки 96 px):
    # ширина бусины 0.78 клетки, высота 0.66 клетки. В единицах модели это
    # делится на _robotScale (0.8) игры, т.к. клетка поля = 1.0 мира.
    CELL = 1.0 / 0.8                 # клетка поля в единицах модели
    bw = 0.78 * CELL / 2             # ПОЛУширина бусины
    bh = 0.66 * CELL                 # высота бусины
    bl = head_len * 0.50             # длина: голова ≈ две бусины (как на лого)
    print(f"[fit] бусина {bw*2:.3f}x{bh:.3f}x{bl:.3f} "
          f"(в клетках {bw*2/CELL:.2f}x{bh/CELL:.2f}x{bl/CELL:.2f}); "
          f"шея головы {neck_w:.3f}x{neck_h:.3f}")

    parts = {
        "LogoHead": head,
        # Шея: две бусины с плавным переходом от головы к телу.
        "LogoNeck1": bead("LogoNeck1", green, 11, bw * 0.94, bh * 0.94,
                          bl * 0.95),
        "LogoNeck2": bead("LogoNeck2", green, 22, bw * 0.99, bh * 0.99, bl),
        "LogoSeg": bead("LogoSeg", green, 33, bw, bh, bl),
        # Хвост: предпоследняя бусина чуть уже + длинный сужающийся конец.
        "LogoTail1": bead("LogoTail1", green, 44, bw * 0.93, bh * 0.93,
                          bl * 0.98),
        "LogoTail": tail_tip("LogoTail", green, 55, bw * 0.88, bh * 0.88,
                             bl * 1.75),
    }
    # Бусины строились вдоль ЛОКАЛЬНОЙ Z — разворачиваем их длину в −Y…+Y
    # (конвенция головы: нос в −Y).
    rot = Matrix.Rotation(math.radians(-90), 4, 'X')
    for n, o in parts.items():
        if n != "LogoHead":
            o.data.transform(rot)

    for o in parts.values():
        center_bounds(o)
        soften(o)
    for n, o in parts.items():
        lo, hi = bounds(o)
        print(f"[part] {n}: size=({hi.x-lo.x:.3f},{hi.y-lo.y:.3f},"
              f"{hi.z-lo.z:.3f}) faces={len(o.data.polygons)}")
    return parts


# ── Превью в ракурсе логотипа (ортографическая изометрия) ────────────────────
def clear_scene(keep):
    for o in list(bpy.data.objects):
        if o.name not in keep:
            bpy.data.objects.remove(o, do_unlink=True)


def chain_layout(parts):
    """Раскладка цепочки по Г-образному пути — как змейка лежит на логотипе.
    Путь идёт ПО ОСЯМ сетки (а не по диагонали): на логотипе змейка ползёт
    вдоль клеток, и только так замеры ширины сходятся с оригиналом."""
    # Как на логотипе: голова справа-внизу, длинный прогон вверх-влево (−X),
    # затем поворот вверх-вправо (+Y) к хвосту.
    C = 1.0 / 0.8   # клетка поля в единицах модели
    pts = [Vector((3.4 * C, -0.9 * C, 0)), Vector((-1.9 * C, -0.9 * C, 0)),
           Vector((-1.9 * C, 1.9 * C, 0))]
    segs = [(a, b, (b - a).length) for a, b in zip(pts, pts[1:])]
    total = sum(s[2] for s in segs)

    def sample(s):
        s = max(0.0, min(total, s))
        for i, (a, b, L) in enumerate(segs):
            if s <= L or i == len(segs) - 1:
                d = (b - a) / (L or 1)
                # Путь идёт ОТ головы К хвосту, а нос детали смотрит в −Y:
                # поворот вокруг Z переводит −Y в −d (голова смотрит вперёд).
                return a + d * min(s, L), math.atan2(-d.x, d.y)
            s -= L
        raise AssertionError

    def y_len(o):
        ys = [v.co.y for v in o.data.vertices]
        return max(ys) - min(ys)

    def put(src, s):
        o = src.copy()
        o.data = src.data.copy()
        bpy.context.collection.objects.link(o)
        pos, yaw = sample(s)
        lo, hi = bounds(src)
        # Брюхо на пол по СОБСТВЕННОЙ высоте детали — ровно как это делает
        # игра в _placeParts.
        o.location = (pos.x, pos.y, (hi.z - lo.z) / 2)
        o.rotation_euler = (0, 0, yaw)
        return o

    ov, s = 0.86, 0.0
    for name in ("LogoHead", "LogoNeck1", "LogoNeck2"):
        L = y_len(parts[name]) * ov
        put(parts[name], s + L * 0.5)
        s += L
    pitch = y_len(parts["LogoSeg"]) * 0.98
    while s + pitch < total - y_len(parts["LogoTail"]) - 0.9:
        put(parts["LogoSeg"], s + pitch * 0.5)
        s += pitch
    for name in ("LogoTail1", "LogoTail"):
        L = y_len(parts[name]) * ov
        put(parts[name], s + L * 0.5)
        s += L
    for o in parts.values():
        o.hide_render = True


# Изометрия укорачивает ЛЮБУЮ мировую ось в sqrt(2/3) раз. Клетка поля равна
# 1/0.8 единицы модели, а на логотипе она занимает 96 px при 1024² — отсюда
# ortho_scale, при котором превью и логотип меряются ОДНОЙ линейкой.
ISO_FORESHORTEN = math.sqrt(2 / 3)
LOGO_ORTHO = ISO_FORESHORTEN * (1.0 / 0.8) * 1024 / 96


def aim(cam, target, ortho_scale):
    """Изометрический ракурс логотипа: ортокамера по (1,−1,1). Мир Z-UP, так
    что ось «вверх» для to_track_quat — 'Z' (с 'Y' камера заваливается)."""
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = ortho_scale
    t = Vector(target)
    cam.location = t + Vector((1, -1, 1)).normalized() * 40
    cam.rotation_euler = (t - cam.location).to_track_quat('-Z', 'Z').to_euler()


def neon_grid(cells=13):
    """Пол логотипа: светящаяся бирюзовая подложка + тёмные плитки поверх с
    зазором. Нужен, чтобы сравнивать превью с оригиналом ПО КЛЕТКАМ."""
    C = 1.0 / 0.8
    bpy.ops.mesh.primitive_plane_add(size=cells * C * 2)
    glow = bpy.context.active_object
    m = make_mat("Neon", rgb(10, 40, 60))
    bsdf = m.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Emission Color"].default_value = rgb(60, 235, 245)
    bsdf.inputs["Emission Strength"].default_value = 3.0
    glow.data.materials.append(m)

    tile_mat = make_mat("Tile", rgb(18, 32, 54), rough=0.85)
    bm = bmesh.new()
    gap = 0.055 * C
    s = C / 2 - gap
    for i in range(-cells, cells + 1):
        for j in range(-cells, cells + 1):
            cx, cy = i * C, j * C
            vs = [bm.verts.new((cx + dx * s, cy + dy * s, 0.012))
                  for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            bm.faces.new(vs)
    to_object(bm, "Tiles", [tile_mat])


def setup_scene(grid=True):
    sc = bpy.context.scene
    if grid:
        neon_grid()
    else:
        bpy.ops.mesh.primitive_plane_add(size=60)
        bpy.context.active_object.data.materials.append(
            make_mat("Floor", rgb(16, 30, 52), rough=0.95))

    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", 'SUN'))
    bpy.context.collection.objects.link(sun)
    sun.data.energy = 3.4
    sun.data.angle = math.radians(6)
    sun.rotation_euler = (math.radians(52), 0, math.radians(38))

    fill = bpy.data.objects.new("Fill", bpy.data.lights.new("Fill", 'SUN'))
    bpy.context.collection.objects.link(fill)
    fill.data.energy = 1.1
    fill.rotation_euler = (math.radians(64), 0, math.radians(-150))

    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    bpy.context.collection.objects.link(cam)
    aim(cam, Vector((0.5, 0.3, 0.2)), LOGO_ORTHO)
    sc.camera = cam

    sc.render.resolution_x = 1024
    sc.render.resolution_y = 1024
    sc.view_settings.view_transform = 'Standard'
    try:
        sc.render.engine = 'BLENDER_EEVEE_NEXT'
    except TypeError:
        sc.render.engine = 'BLENDER_EEVEE'
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs["Color"].default_value = (*rgb(13, 26, 46)[:3], 1.0)
    bg.inputs["Strength"].default_value = 0.6
    return cam


def main():
    mode = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "preview"
    parts = build_parts()

    if mode == "preview":
        clear_scene({o.name for o in parts.values()})
        chain_layout(parts)
        cam = setup_scene()
        sc = bpy.context.scene
        sc.render.filepath = PREVIEW_DIR + "logo_iso.png"
        bpy.ops.render.render(write_still=True)
        print("ISO ->", sc.render.filepath)
        # Крупный план головы и хвоста — тем же изометрическим ракурсом.
        for tag, tgt, sc_ort in (("head", (3.6, -1.1, 0.3), LOGO_ORTHO * 0.34),
                                 ("tail", (-2.4, 2.2, 0.3), LOGO_ORTHO * 0.42)):
            aim(cam, tgt, sc_ort)
            sc.render.filepath = PREVIEW_DIR + f"logo_iso_{tag}.png"
            bpy.ops.render.render(write_still=True)
            print(tag.upper(), "->", sc.render.filepath)
        return

    # ── Экспорт: универсальный парсер движка (запекание + GLB + манифест) ────
    w = bpy.data.worlds.new("Export")
    bpy.context.scene.world = w
    w.use_nodes = True
    bg = next(n for n in w.node_tree.nodes if n.type == 'BACKGROUND')
    bg.inputs["Color"].default_value = (0.0509, 0.0509, 0.0509, 1.0)
    bg.inputs["Strength"].default_value = 1.0
    # Из сцены пользователя в манифест не должно попасть ничего лишнего:
    # исходники головы (их серый 'Material'), а также лампы и камера рабочего
    # файла — игра берёт из манифеста только материалы, но пусть он будет
    # про модель, а не про чужую сцену.
    for o in list(bpy.data.objects):
        if o.name in (SRC_HEAD, SRC_EYES) or o.type in ('LIGHT', 'CAMERA'):
            bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)

    units = [
        ("snake_head", ["LogoHead"], None),
        ("snake_neck1", ["LogoNeck1"], None),
        ("snake_neck2", ["LogoNeck2"], None),
        ("snake_body_segment", ["LogoSeg"], None),
        ("snake_tail1", ["LogoTail1"], None),
        ("snake_tail", ["LogoTail"], None),
    ]
    exec(open(ENGINE_PARSER, encoding="utf-8").read(), globals())
    print(json.dumps(export_units(units, MODELS_DIR, MANIFEST,  # noqa: F821
                                  tex_size=512)))


main()
