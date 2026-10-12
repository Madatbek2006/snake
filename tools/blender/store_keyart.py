# ============================================================================
# ГЛАВНАЯ КАРТИНКА ДЛЯ GOOGLE PLAY — тот же мини-остров, что на иконке
# ============================================================================
# Детали — из этюда иконки (icon_study.py): голова автора из .blend, звенья
# змейки как в игре, островки и украшения из build_classic_island.py. Здесь
# только другая постановка под широкий кадр: змейка изгибается к яблоку, вдали
# висят ещё два островка. Фон прозрачный — небо с облаками рисует
# tools/store/store_banner.dart, как на главном экране игры.
#
# .blend автора НЕ сохраняется.
#
# Запуск:
#   Blender --background ~/Blender/snacke_model.blend \
#       --python tools/blender/store_keyart.py -- <папка> <ШxВ> [сдвиг] [pc]
# [сдвиг] — смещение кадра по горизонтали (доля ширины): остров уходит
# вправо, слева остаётся небо под логотип.
import math
import os
import sys

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
_ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
_OUT = _ARGS[0] if _ARGS else "/tmp/keyart"
_W, _H = (int(v) for v in (_ARGS[1] if len(_ARGS) > 1 else "2048x1000").split("x"))
_SHIFT = float(_ARGS[2]) if len(_ARGS) > 2 else -0.2
# «pc» — карточка Google Play Игр: снизу слева на неё ложится логотип, туда
# островок не ставим.
_PC = len(_ARGS) > 3 and _ARGS[3] == "pc"

# Этюд иконки без его main(): сцена, свет, острова, змейка. Аргументы ему
# подменяем, чтобы он не разбирал наши как свои.
sys.argv = sys.argv[: sys.argv.index("--") + 1] + [_OUT, "", str(_W)] \
    if "--" in sys.argv else sys.argv
_src = open(os.path.join(HERE, "icon_study.py"), encoding="utf-8").read()
exec(_src[: _src.rindex("\nmain()")], globals())


def place(coll, off, s):
    """Сдвинуть и уменьшить уже построенный островок [coll]."""
    for o in coll.all_objects:
        if o.parent is None:
            o.location = Vector(off) + o.location * s
            o.scale = o.scale * s


def s_curve():
    """Голова у яблока, тело широкой петлёй уходит назад и вправо — плавно,
    без тесных изгибов: на них звенья наползают друг на друга."""
    pts = [(0.45, -1.75), (-0.55, -1.75)]
    pts += arc(-0.55, -0.15, 1.6, math.radians(270), math.radians(90), 40)
    pts += [(0.9, 1.45)]
    pts += arc(0.9, 0.05, 1.4, math.radians(90), math.radians(20), 16)
    return pts


def keyart(parts, cam):
    mini_island(4.6, 7, deco=RIM)
    lay_chain(parts, s_curve(), max_segs=80)
    apple((1.65, -1.75, 0.66), r=0.7)
    # Дальние островки — как в небе игры: по дереву на каждом.
    place(mini_island(4.0, 11, deco=[("tree", 90, 1.2, 0.9), ("bush", 200, 2.4, 0.8),
                                     ("rock", 330, 2.6, 0.7)]), (-12, 16, 8.0) if _PC else (-11, 6, -6.5), 0.3)
    place(mini_island(4.0, 13, deco=[("pine", 80, 1.0, 0.9), ("bush", 250, 2.2, 0.8)]),
          (18, 26, -8.5), 0.26)
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = _W, _H
    # Угол обзора по высоте — как у иконки (36 мм по вертикали): остров
    # той же величины, кадр просто шире.
    cam.data.sensor_fit = "VERTICAL"
    cam.data.sensor_height = 36
    cam.data.shift_x = _SHIFT
    shoot(cam, (-6.9, -14.1, 9.3), (0, 0.15, -1.45), "keyart", lens=56)


def run():
    os.makedirs(_OUT, exist_ok=True)
    parts = build_parts()
    for o in parts.values():
        o.hide_render = True
    for o in list(bpy.data.objects):
        if o.type == "MESH" and o not in parts.values():
            o.hide_render = True
    keyart(parts, scene_rig())


run()
