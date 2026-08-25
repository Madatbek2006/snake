# ============================================================================
# ЛАНДШАФТ ВОКРУГ АРЕНЫ — настоящий рельеф из Blender, а не примитивы
# ============================================================================
# Генерирует низкополигональный рельеф фрактальным шумом (mathutils.noise —
# тот же генератор, что у штатного плагина A.N.T. Landscape, только с полным
# контролем): в ЦЕНТРЕ ровное «блюдце» под игровую карту, вокруг холмы, по
# горизонту горный хребет. Пять тематических вариантов — по одному на тип
# окружения уровней (лес / пустыня / лава / льды / вода-острова).
#
# Стиль «как игра»: вершины сетки раздёрганы в плоскости (сетка не читается),
# грани плоские, цвет — три высотных пояса тремя материалами. У лавы нижний
# пояс СВЕТИТСЯ (озёра лавы между тёмными скалами).
#
# Запуск:
#   Blender --background --factory-startup --python build_landscape.py
# Пишет assets/models/landscape_<kind>.glb + landscape_materials.json.
#
# БЕЗ запекания (в отличие от модели змейки): у рельефа три ОДНОТОННЫХ пояса,
# а smart-UV десяти тысяч граней в общую текстуру превращает их в мутную кашу
# (каждый остров меньше пикселя, всё съедает margin). Цвета поясов уходят в
# манифест как есть, игра красит части сплошным цветом.
import json
import math
import random

import bpy
import bmesh
from mathutils import Matrix, Vector, noise

MODELS_DIR = "/Users/madatbeknematjonov/MyProjects/snake/assets/models/"
MANIFEST = MODELS_DIR + "landscape_materials.json"

# Геометрия (мировые единицы игры): арена ≤ ~32 в поперечнике, туман 34..90.
SPAN = 120.0     # полуразмер ландшафта
HOLE = 21.0      # радиус ровного центра (карта + стены + запас)
RIM = 30.0       # к этому радиусу рельеф плавно поднимается с нуля
GRID = 72        # вершин на сторону (шаг ~3.3; после dissolve меньше)


def srgb(r, g, b):
    return (r / 255, g / 255, b / 255, 1.0)


# Темы: (низ, середина, верх, ампл. холмов, ампл. хребта, надо ли «острова»,
#        светится ли низ)
THEMES = {
    "forest": (srgb(46, 96, 52), srgb(36, 120, 62), srgb(210, 226, 235),
               4.2, 15.0, False, False),
    "rocks": (srgb(150, 116, 72), srgb(176, 142, 92), srgb(210, 186, 140),
              3.6, 13.0, False, False),
    "lava": (srgb(255, 120, 30), srgb(64, 46, 42), srgb(38, 28, 26),
             3.8, 14.0, False, True),
    "ice": (srgb(150, 190, 214), srgb(214, 234, 244), srgb(245, 250, 253),
            3.0, 12.0, True, False),
    "water": (srgb(52, 130, 92), srgb(44, 110, 70), srgb(120, 130, 120),
              4.0, 9.0, True, False),
}


def smooth(a, b, x):
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def height(x, z, seed, hills, ridge, islands):
    d = math.hypot(x, z)
    if d < HOLE:
        return 0.0
    rise = smooth(HOLE, RIM, d)
    v = Vector((x * 0.016, z * 0.016, seed * 7.13))
    # Фрактальный шум: 4 октавы turbulence — пологие холмы.
    h = noise.turbulence(v, 4, False) * hills * rise
    # Хребет: кольцо 55..105 с рваной амплитудой (модуль шума даёт гребни).
    ring = smooth(52, 76, d) * (1 - smooth(100, 118, d))
    if ring > 0:
        rv = Vector((x * 0.045, z * 0.045, seed * 3.71 + 40))
        crest = abs(noise.noise(rv)) + 0.55 * abs(
            noise.noise(Vector((x * 0.11, z * 0.11, seed + 80))))
        h += ring * crest * ridge
    if islands:
        # Острова: над «водой» торчат только вершины рельефа.
        h = max(0.0, h - 2.6) * 1.5
    # Ниже равнины не опускаемся: турбулентность знакопеременна, а «низина»
    # под непрозрачной равниной не видна — зато ломает якорь высоты в игре.
    return max(0.0, h)


def build_land(kind, seed):
    low, mid, high, hills, ridge, islands, _glow = THEMES[kind]
    rnd = random.Random(seed * 977 + 13)

    bm = bmesh.new()
    step = 2 * SPAN / (GRID - 1)
    grid = {}
    for j in range(GRID):
        for i in range(GRID):
            x = -SPAN + i * step
            z = -SPAN + j * step
            # Раздёргиваем сетку В ПЛОСКОСТИ — иначе рельеф читается как
            # клетчатая тряпка. Край центра не трогаем: там стык с ареной.
            d0 = math.hypot(x, z)
            if HOLE + 2 < d0 < SPAN - 4:
                x += rnd.uniform(-0.42, 0.42) * step
                z += rnd.uniform(-0.42, 0.42) * step
            y = height(x, z, seed, hills, ridge, islands)
            grid[(i, j)] = bm.verts.new((x, y, z))
    for j in range(GRID - 1):
        for i in range(GRID - 1):
            a, b_ = grid[(i, j)], grid[(i + 1, j)]
            c, d = grid[(i + 1, j + 1)], grid[(i, j + 1)]
            # Диагональ через случай — ещё меньше регулярности.
            if rnd.random() < 0.5:
                bm.faces.new((a, b_, c))
                bm.faces.new((a, c, d))
            else:
                bm.faces.new((a, b_, d))
                bm.faces.new((b_, c, d))

    # Ровные области (центр, дно) склеиваем в большие грани — меньше
    # треугольников там, где рельефа нет.
    #
    # СКЛЕИВАЕМ ТОЛЬКО АБСОЛЮТНО ПЛОСКИЕ ГРАНИ, а не «почти плоские» по углу.
    # Прежний dissolve_limit(2°) хватал и кромку воды: у островов рядом с
    # нулевой высотой стоят чуть приподнятые вершины, угол между гранями там
    # меньше двух градусов, и в один n-gon попадали вершины и с нуля, и с
    # подъёма. Экспортёр режет n-gon ВЕЕРОМ — из такой смеси выходили длинные
    # тонкие клинья, торчащие из воды («иглы»). Плоская же грань, как её ни
    # режь, остаётся в своей плоскости и в кадре не видна.
    # use_verts=False НАМЕРЕННО: с ним склейка убирает вершины, ставшие
    # проходными, и граница плоского пятна спрямляется до почти коллинеарных
    # точек — а треугольник по трём почти коллинеарным вершинам это игла с
    # отношением сторон в тысячи. Лишние вершины на границе дешевле игл.
    flat_faces = [f for f in bm.faces
                  if all(abs(v.co.y) < 1e-6 for v in f.verts)]
    if flat_faces:
        bmesh.ops.dissolve_faces(bm, faces=flat_faces, use_verts=False)

    # Триангулируем САМИ, методом BEAUTY, а не веером экспортёра: у веера
    # каждый треугольник тянется от одной вершины, и на вытянутом n-gon это
    # гарантированные иглы. BEAUTY выбирает диагонали по форме.
    bmesh.ops.triangulate(bm, faces=bm.faces[:],
                          quad_method='BEAUTY', ngon_method='BEAUTY')
    # Схлопываем вырожденное. Порог 0.05 — не «машинный ноль», а доля шага
    # сетки (~3.4): всё, что тоньше пяти сантиметров мира, геометрией не
    # является, зато даёт в кадре мусорные линии.
    bmesh.ops.dissolve_degenerate(bm, dist=0.05, edges=bm.edges[:])
    # Перекладываем диагонали в сторону «толстых» треугольников (Делоне-подобно):
    # вершины остаются на местах, поверхность та же, но остатки игл от дрожания
    # сетки распрямляются в нормальные грани.
    bmesh.ops.beautify_fill(bm, faces=bm.faces[:], edges=bm.edges[:])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])

    # Высотные пояса: материал по центроиду грани. Пороги — от фактического
    # максимума, чтобы каждый пояс был виден при любой амплитуде.
    hmax = max((v.co.y for v in bm.verts), default=1.0)
    t1 = hmax * 0.18
    t2 = hmax * 0.55
    me = bpy.data.meshes.new(f"Land_{kind}")
    bm.faces.ensure_lookup_table()
    for f in bm.faces:
        cy = sum(v.co.y for v in f.verts) / len(f.verts)
        f.material_index = 0 if cy < t1 else (1 if cy < t2 else 2)
    bm.to_mesh(me)
    bm.free()
    # Рельеф построен в конвенции ИГРЫ (высота по Y); экспортёр (export_yup)
    # пересчитывает из НАТИВНОЙ блендеровской (Z вверх). Тот же поворот +90°
    # вокруг X, что у модели змейки: Y→Z (верх), +Z→−Y.
    me.transform(Matrix.Rotation(math.radians(90), 4, 'X'))

    def mat(name, color, glow=False):
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        bsdf = m.node_tree.nodes["Principled BSDF"]
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Roughness"].default_value = 0.9
        if glow:
            bsdf.inputs["Emission Color"].default_value = color
            bsdf.inputs["Emission Strength"].default_value = 4.0
        return m

    glow_low = THEMES[kind][6]
    me.materials.append(mat(f"Land{kind.capitalize()}Low", low, glow_low))
    me.materials.append(mat(f"Land{kind.capitalize()}Mid", mid))
    me.materials.append(mat(f"Land{kind.capitalize()}High", high))
    for p in me.polygons:
        p.use_smooth = False
    obj = bpy.data.objects.new(f"Land_{kind}", me)
    bpy.context.collection.objects.link(obj)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    print(f"[land] {kind}: faces={len(me.polygons)} tris≈{tris} hmax={hmax:.1f}")
    return obj


def lin2srgb(c):
    return 12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def main():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)

    manifest = {"materials": {}}
    for i, kind in enumerate(THEMES):
        obj = build_land(kind, i + 1)
        # Цвета поясов — в манифест (sRGB): игра красит части сплошняком.
        low, mid, high, _h, _r, _isl, glow = THEMES[kind]
        for suffix, col in (("Low", low), ("Mid", mid), ("High", high)):
            name = f"Land{kind.capitalize()}{suffix}"
            manifest["materials"][name] = {
                "unlit": glow and suffix == "Low",
                "emissionStrength": 4.0 if glow and suffix == "Low" else 0.0,
                # Цвета уже sRGB-доли (см. srgb()) — пишем как есть.
                "emission": [round(c, 4) for c in col[:3]]
                    if glow and suffix == "Low" else None,
                "baseColor": [round(c, 4) for c in col[:3]],
            }
        bpy.ops.object.select_all(action='DESELECT')
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.export_scene.gltf(
            filepath=f"{MODELS_DIR}landscape_{kind}.glb",
            export_format='GLB', use_selection=True, export_apply=True,
            export_yup=True)

    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1)
    print(json.dumps({k: "ok" for k in THEMES}))


main()
