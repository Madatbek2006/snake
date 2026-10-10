# ============================================================================
# ЭТЮД: КАКОЙ ЗМЕЙКА ДОЛЖНА БЫТЬ В МУЛЬТЯШНОЙ КЛАССИКЕ
# ============================================================================
# Рендер вариантов змейки в свете парящего острова (как в игре), чтобы
# выбрать стиль глазами. Ничего не экспортирует и не сохраняет в .blend:
#   A — как сейчас (гранёные бусины логотипа, глянец);
#   B — те же формы, мультяшный матовый материал (брюхо, спинка, пятна);
#   C — округлые бусины + сглаженная голова автора;
#   D — гладкое цельное тело-труба + сглаженная голова автора.
#
# Запуск:
#   Blender --background ~/Blender/snacke_model.blend \
#       --python tools/blender/snake_style_study.py -- <папка>
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp"

# Функции деталей — из экспорта змейки (без его main()).
_src = open(os.path.join(HERE, "export_logo_snake.py"), encoding="utf-8").read()
exec(_src[: _src.rindex("\nmain()")], globals())


def lin(h):
    out = []
    for i in (16, 8, 0):
        c = ((h >> i) & 0xFF) / 255
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def toon_mat(name, back, side, belly, spots=None):
    """Матовый «мультяшный» материал: брюхо светлое, бока сочные, спинка
    светлее; [spots] — тёмные пятна только по спинке."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    N, L = nt.nodes, nt.links
    b = N["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.9
    if "Specular IOR Level" in b.inputs:
        b.inputs["Specular IOR Level"].default_value = 0.15
    tc = N.new("ShaderNodeTexCoord")
    sep = N.new("ShaderNodeSeparateXYZ")
    L.new(tc.outputs["Generated"], sep.inputs[0])
    ramp = N.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.elements[0].position = 0.0
    cr.elements[0].color = lin(belly)
    cr.elements[1].position = 1.0
    cr.elements[1].color = lin(back)
    e = cr.elements.new(0.30)
    e.color = lin(belly)
    e2 = cr.elements.new(0.42)
    e2.color = lin(side)
    L.new(sep.outputs["Z"], ramp.inputs[0])
    col = ramp.outputs[0]
    if spots is not None:
        vor = N.new("ShaderNodeTexVoronoi")
        vor.inputs["Scale"].default_value = 3.2
        L.new(tc.outputs["Object"], vor.inputs["Vector"])
        sp = N.new("ShaderNodeMapRange")
        L.new(vor.outputs["Distance"], sp.inputs["Value"])
        sp.inputs["From Min"].default_value = 0.18
        sp.inputs["From Max"].default_value = 0.24
        sp.inputs["To Min"].default_value = 1.0
        sp.inputs["To Max"].default_value = 0.0
        top = N.new("ShaderNodeMapRange")       # пятна только сверху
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
        L.new(col, mix.inputs[6])
        mix.inputs[7].default_value = lin(spots)
        col = mix.outputs[2]
    L.new(col, b.inputs["Base Color"])
    return m


def restyle(parts, mat, smooth_levels=0, bevel=0.0, eye_scale=1.0):
    """Перекрасить тело (слот 0) в [mat]; по желанию скруглить."""
    for n, o in parts.items():
        o.data.materials[0] = mat
        if bevel > 0:
            md = o.modifiers.new("bev", "BEVEL")
            md.width = bevel
            md.segments = 3
            md.limit_method = "ANGLE"
        if smooth_levels > 0:
            md = o.modifiers.new("sub", "SUBSURF")
            md.levels = md.render_levels = smooth_levels
        for p in o.data.polygons:
            p.use_smooth = bevel > 0 or smooth_levels > 0


def tube_parts(parts, mat):
    """Гладкое цельное тело: длинная труба вместо бусин (голова — автора)."""
    head = parts["LogoHead"]
    lo, hi = bounds(parts["LogoSeg"])
    w, h = (hi.x - lo.x) / 2, (hi.z - lo.z)
    total = 11.0
    segs, ring = 90, 18
    bm = bmesh.new()
    rings = []
    for i in range(segs + 1):
        t = i / segs
        y = t * total
        taper = 1.0 if t < 0.6 else max(0.18, 1 - (t - 0.6) / 0.4 * 0.82)
        rr = []
        for k in range(ring):
            a = 2 * math.pi * k / ring
            x = math.cos(a) * w * taper
            z = math.sin(a) * h * 0.5 * taper * (0.85 if math.sin(a) < 0 else 1)
            rr.append(bm.verts.new((x, y, z)))
        rings.append(rr)
    for a, b in zip(rings, rings[1:]):
        for k in range(ring):
            bm.faces.new((a[k], a[(k + 1) % ring], b[(k + 1) % ring], b[k]))
    c = bm.verts.new((0, total + 0.1, 0))
    for k in range(ring):
        bm.faces.new((rings[-1][k], rings[-1][(k + 1) % ring], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    tube = to_object(bm, "Tube", [mat])
    for p in tube.data.polygons:
        p.use_smooth = True
    return tube


def scene_rig():
    sc = bpy.context.scene
    try:
        sc.render.engine = "BLENDER_EEVEE"
    except TypeError:
        sc.render.engine = "BLENDER_EEVEE_NEXT"
    sc.view_settings.view_transform = "Standard"
    sc.render.resolution_x, sc.render.resolution_y = 900, 700
    w = bpy.data.worlds.new("sky")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = lin(0x9FD4FF)
    bg.inputs["Strength"].default_value = 0.9
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy, sun.angle = 3.2, math.radians(12)
    sun.color = lin(0xFFF0D8)[:3]
    so = bpy.data.objects.new("sun", sun)
    sc.collection.objects.link(so)
    so.rotation_euler = Vector((-0.35, 0.62, -0.70)).to_track_quat(
        "-Z", "Y").to_euler()
    # песчаная поляна поля
    bpy.ops.mesh.primitive_plane_add(size=60)
    g = bpy.context.active_object
    gm = bpy.data.materials.new("ground")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = lin(0xCDC57F)
    gm.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 1.0
    g.data.materials.append(gm)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    return cam


def shoot(cam, eye, look, path, lens=40):
    cam.data.lens = lens
    cam.location = eye
    cam.rotation_euler = (Vector(look) - Vector(eye)).to_track_quat(
        "-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    green = (0x3DBE5A, 0x2E9E48, 0xE4F2A8)
    variants = {}
    for key in "ABCD":
        parts = build_parts()
        if key == "B":
            restyle(parts, toon_mat("toonB", 0x5CD266, 0x2E9E48, 0xE4F2A8,
                                    spots=0x1F7A38), bevel=0.06)
        elif key == "C":
            restyle(parts, toon_mat("toonC", 0x5CD266, 0x2E9E48, 0xE4F2A8,
                                    spots=0x1F7A38), smooth_levels=2)
        elif key == "D":
            m = toon_mat("toonD", 0x5CD266, 0x2E9E48, 0xE4F2A8, spots=0x1F7A38)
            restyle({"LogoHead": parts["LogoHead"]}, m, smooth_levels=2)
            parts["Tube"] = tube_parts(parts, m)
        variants[key] = parts
    # раскладка: каждая змейка своей «дорожкой»
    for o in list(bpy.data.objects):
        o.hide_render = True
    cam = scene_rig()
    for i, (key, parts) in enumerate(variants.items()):
        coll = bpy.data.collections.new("v" + key)
        bpy.context.scene.collection.children.link(coll)
        ox = i * 7.0
        if key == "D":
            head = parts["LogoHead"]
            lo, hi = bounds(head)
            for nm in ("LogoHead", "Tube"):
                o = parts[nm].copy()
                o.data = parts[nm].data.copy() if nm != "LogoHead" else parts[nm].data
                coll.objects.link(o)
                o.hide_render = False
                hl = hi.y - lo.y
                o.location = (ox, 0 if nm == "LogoHead" else hl * 0.42,
                              (hi.z - lo.z) / 2 if nm == "LogoHead" else (hi.z - lo.z) * 0.45)
            continue
        # прямая цепочка по +Y (нос в −Y)
        s = 0.0
        order = ["LogoHead", "LogoNeck1", "LogoNeck2"] + ["LogoSeg"] * 6 + \
            ["LogoTail1", "LogoTail"]
        for nm in order:
            src = parts[nm]
            lo, hi = bounds(src)
            L = (hi.y - lo.y) * 0.96
            o = src.copy()
            o.data = src.data
            coll.objects.link(o)
            o.hide_render = False
            o.location = (ox, s + L / 2, (hi.z - lo.z) / 2)
            s += L
    os.makedirs(OUT, exist_ok=True)
    for i, key in enumerate(variants):
        ox = i * 7.0
        # ракурс игры (3-е лицо: сзади-сверху) и крупный план головы сбоку
        shoot(cam, (ox - 2.6, 9.5, 4.6), (ox, 2.0, 0.4), f"{OUT}/{key}_game.png")
        shoot(cam, (ox + 3.6, -2.2, 1.9), (ox, 1.2, 0.5), f"{OUT}/{key}_close.png",
              lens=45)


main()
