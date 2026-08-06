import bpy
import bmesh
import math

# ── Утилиты ──────────────────────────────────────────────────────────────────
def purge(name):
    if name in bpy.data.objects:
        o = bpy.data.objects[name]
        m = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        if isinstance(m, bpy.types.Mesh) and m.users == 0:
            bpy.data.meshes.remove(m)


def mat(name, rgba, rough=0.55):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    if b:
        b.inputs["Base Color"].default_value = rgba
        b.inputs["Roughness"].default_value = rough
    m.diffuse_color = rgba  # цвет для SOLID-вьюпорта (и как fallback)
    return m


def new_obj(name, bm, material):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(material)
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    return o


def teardrop(len_mult=1.5, taper=0.52, top=0.70, bot=0.52, dip=0.10, r=0.5,
             u=40, v=28):
    """Приплюснутая «капля»: морда +Y, Z верх. Возвращает bmesh."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=r)
    for vv in bm.verts:
        x, y, z = vv.co
        y *= len_mult
        yn = max(-1.0, min(1.0, y / (r * len_mult)))
        t = 1.0 - taper * (yn ** 1.6) if yn > 0 else 1.0 + 0.14 * (-yn)
        x *= t
        z *= top if z >= 0 else bot
        z -= dip * max(0.0, yn) ** 1.5
        vv.co = (x, y, z)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def bisect_keep(bm, z, keep_top, inner_mat_index=None):
    """Режем плоскостью z=const, оставляем верх/низ, дырку заклеиваем."""
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    res = bmesh.ops.bisect_plane(
        bm, geom=geom, dist=1e-6, plane_co=(0, 0, z), plane_no=(0, 0, 1),
        clear_inner=not keep_top, clear_outer=keep_top)
    cut = [e for e in res['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
    fill = bmesh.ops.edgeloop_fill(bm, edges=cut)
    if inner_mat_index is not None:
        for f in fill.get('faces', []):
            f.material_index = inner_mat_index
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


# ── Материалы ────────────────────────────────────────────────────────────────
M_HEAD = mat("SnakeHeadMat", (0.19, 0.48, 0.27, 1.0), 0.6)
M_MOUTH = mat("SnakeMouthMat", (0.35, 0.09, 0.11, 1.0), 0.7)   # тёмная пасть
M_WHITE = mat("SnakeEyeWhite", (0.93, 0.94, 0.90, 1.0), 0.35)
M_PUPIL = mat("SnakePupil", (0.03, 0.03, 0.03, 1.0), 0.3)
M_TONGUE = mat("SnakeTongue", (0.72, 0.17, 0.30, 1.0), 0.5)

for n in ["Head_Upper", "Head_Jaw", "Eye_L", "Eye_R", "Pupil_L", "Pupil_R",
          "Tongue"]:
    purge(n)

MOUTHZ = 0.02  # плоскость рта

# ── Верхняя часть головы (череп + верхняя губа) ──────────────────────────────
bm = teardrop(len_mult=1.55, taper=0.5, top=0.72, bot=0.5, dip=0.12)
me = bpy.data.meshes.new("Head_Upper")
# добавим слот тёмного нёба
bm2 = bm
upper = None
me.materials.append(M_HEAD)
me.materials.append(M_MOUTH)
bisect_keep(bm2, MOUTHZ, keep_top=True, inner_mat_index=1)  # нёбо = тёмное
bm2.to_mesh(me)
bm2.free()
for p in me.polygons:
    p.use_smooth = True
upper = bpy.data.objects.new("Head_Upper", me)
bpy.context.collection.objects.link(upper)

# ── Нижняя челюсть (отдельный объект, короче — верхняя губа нависает) ─────────
bm = teardrop(len_mult=1.42, taper=0.55, top=0.5, bot=0.5, dip=0.05)
me = bpy.data.meshes.new("Head_Jaw")
me.materials.append(M_HEAD)
me.materials.append(M_MOUTH)
bisect_keep(bm, MOUTHZ, keep_top=False, inner_mat_index=1)  # дно рта = тёмное
bm.to_mesh(me)
bm.free()
for p in me.polygons:
    p.use_smooth = True
jaw = bpy.data.objects.new("Head_Jaw", me)
bpy.context.collection.objects.link(jaw)
# Ставим точку опоры (origin) в шарнир — задняя часть челюсти, у плоскости рта.
bpy.context.scene.cursor.location = (0.0, -0.45, MOUTHZ)
bpy.ops.object.select_all(action='DESELECT')
jaw.select_set(True)
bpy.context.view_layer.objects.active = jaw
bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
bpy.context.scene.cursor.location = (0.0, 0.0, 0.0)

# ── Глаза + зрачки (по бокам-сверху) ─────────────────────────────────────────
def ball(name, radius, loc, material, squash=(1, 1, 1)):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=14, radius=radius)
    for vv in bm.verts:
        vv.co.x *= squash[0]; vv.co.y *= squash[1]; vv.co.z *= squash[2]
    o = new_obj(name, bm, material)
    o.location = loc
    return o


EYE = (0.35, 0.24, 0.18)  # x, y, z — по бокам, чуть вперёд (не на макушке)
eyeL = ball("Eye_L", 0.115, (EYE[0], EYE[1], EYE[2]), M_WHITE, (1, 1, 0.9))
eyeR = ball("Eye_R", 0.115, (-EYE[0], EYE[1], EYE[2]), M_WHITE, (1, 1, 0.9))
# Зрачки на наружной стороне глаза (снаружи-вперёд), как смотрят вбок у змей.
pupL = ball("Pupil_L", 0.052, (EYE[0] + 0.055, EYE[1] + 0.03, EYE[2] + 0.02),
            M_PUPIL)
pupR = ball("Pupil_R", 0.052, (-EYE[0] - 0.055, EYE[1] + 0.03, EYE[2] + 0.02),
            M_PUPIL)

# ── Язык (раздвоенный, тонкий) ───────────────────────────────────────────────
def tongue_mesh():
    """Плоский раздвоенный язык: ствол + два симметричных уса. z чуть над дном рта."""
    bm = bmesh.new()
    z = MOUTHZ + 0.03
    def V(x, y):
        return bm.verts.new((x, y, z))
    # Ствол.
    a, b = V(-0.045, 0.72), V(0.045, 0.72)
    c, d = V(0.04, 1.00), V(-0.04, 1.00)
    bm.faces.new([a, b, c, d])
    fork = V(0.0, 0.98)  # точка развилки
    # Левый ус.
    l_tip1, l_tip2 = V(0.17, 1.28), V(0.11, 1.28)
    bm.faces.new([fork, c, l_tip1, l_tip2])
    # Правый ус (зеркально, обратная намотка).
    r_tip1, r_tip2 = V(-0.17, 1.28), V(-0.11, 1.28)
    bm.faces.new([fork, r_tip2, r_tip1, d])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


tongue = new_obj("Tongue", tongue_mesh(), M_TONGUE)
# Толщина языку — иначе плоский меш виден с ребра тёмной полоской и плохо
# рендерится в игре (backface culling). Solidify запекается при экспорте.
_sld = tongue.modifiers.new("Solidify", 'SOLIDIFY')
_sld.thickness = 0.03
_sld.offset = 0.0

# ── Поставить всё на пол: подбородок челюсти в z=0 ───────────────────────────
bpy.context.view_layer.update()
def world_zmin(o):
    return min((o.matrix_world @ v.co).z for v in o.data.vertices)


parts = [upper, jaw, eyeL, eyeR, pupL, pupR, tongue]
zmin = min(world_zmin(o) for o in [upper, jaw])
for o in parts:
    o.location.z -= zmin  # смещаем ГРУППУ, не ломая относительные позиции

print("v2 built:", [o.name for o in parts], "zmin was", round(zmin, 3))

# ── Экспорт GLB ──────────────────────────────────────────────────────────────
# НЕ применяем трансформы объектов: узлы (origin челюсти = шарнир, позиции глаз)
# должны сохраниться в GLB, чтобы игра могла вращать челюсть при открытии рта.
# export_apply=True запекает модификаторы (Solidify языка).
OUT = "/Users/madatbeknematjonov/MyProjects/snake/assets/models/snake_head.glb"
bpy.ops.object.select_all(action='DESELECT')
for o in parts:
    o.select_set(True)
bpy.context.view_layer.objects.active = upper
bpy.ops.export_scene.gltf(
    filepath=OUT, export_format='GLB',
    use_selection=True, export_apply=True, export_yup=True)
print("exported ->", OUT)
