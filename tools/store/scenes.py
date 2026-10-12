"""Сцены скриншотов: что снимает видеокарта для каждого постера.

Змейка разложена руками (клетки поля), камера — игровая: та, что ходит за
головой в выбранном виде. Так кадр — настоящий кадр игры, а раскладка —
удачный момент партии, которого автопилот мог бы ждать долго.

Счёт на экране — ровно по длине: змейка начинает с 5 звеньев и растёт на
одно с каждым яблоком.
"""


def path(*pts):
    """Клетки тела по точкам поворота от ХВОСТА к голове; вернёт голова-первой."""
    out = [pts[0]]
    for x, z in pts[1:]:
        px, pz = out[-1]
        while (px, pz) != (x, z):
            if px != x:
                px += 1 if x > px else -1
            else:
                pz += 1 if z > pz else -1
            out.append((px, pz))
    return out[::-1]


def pose(body, apple, **kw):
    (hx, hz), (nx, nz) = body[0], body[1]
    return dict(body=[list(c) for c in body], dir=[hx - nx, hz - nz],
                apple=list(apple), hold=True, warm=40, **kw)


def score(scene):
    return len(scene['body']) - 5


# Змейка в начале партии: поворот и яблоко впереди.
_PLAY = path((2, 2), (2, 8), (7, 8), (7, 6))
# Длинная: змейка вернулась к началу поля, всё тело — впереди камеры.
_LONG = path((2, 1), (12, 1), (12, 3), (2, 3), (2, 5), (12, 5), (12, 13),
             (7, 13), (7, 12))
# Длинная для вида сверху: зигзаг вокруг головы — весь в кадре.
_COIL = path((1, 5), (13, 5), (13, 7), (1, 7), (1, 9), (13, 9), (13, 11),
             (3, 11), (3, 13), (8, 13))
# Вид из глаз: голова входит в коридор между двумя частями своего тела.
_HALL = path((9, 12), (9, 1), (5, 1), (5, 13), (7, 13), (7, 12))
# Поворот к яблоку — для вида сверху.
_TURN = path((3, 12), (3, 9), (6, 9), (6, 11), (10, 11), (10, 6), (7, 6))
# Огромное поле 27×27: широкая змейка-зигзаг.
_HUGE = path((3, 22), (22, 22), (22, 18), (5, 18), (5, 14), (20, 14),
             (20, 10), (9, 10), (9, 7))

SUMMER = dict(season='summer', tod=2)
SCENES = {
    'play':   dict(**pose(_PLAY, (7, 3)), **SUMMER, cells=15, view='third'),
    'long':   dict(**pose(_COIL, (11, 13)), **SUMMER, cells=15, view='top'),
    'eyes':   dict(**pose(_HALL, (7, 7)), **SUMMER, cells=15, view='first'),
    'top':    dict(**pose(_TURN, (5, 6)), **SUMMER, cells=15, view='top'),
    'night':  dict(**pose(_PLAY, (7, 3)), season='summer', tod=5, cells=15,
                   view='third'),
    'spring': dict(**pose(_PLAY, (7, 3)), season='spring', tod=2, cells=15,
                   view='third'),
    'summer': dict(**pose(_PLAY, (7, 3)), season='summer', tod=2, cells=15,
                   view='third'),
    'autumn': dict(**pose(_PLAY, (7, 3)), season='autumn', tod=2, cells=15,
                   view='third'),
    'winter': dict(**pose(_PLAY, (7, 3)), season='winter', tod=2, cells=15,
                   view='third'),
    'skins':  dict(**pose(_TURN, (5, 6)), **SUMMER, cells=15, view='third',
                   skin=2),
    'huge':   dict(**pose(_HUGE, (9, 4)), **SUMMER, cells=27, view='third',
                   camera=dict(eye=[8, 21, 27], look=[0, -2, -2], fov=60)),
}

# Экран игры у разных устройств (логические точки — по ним раскладывается
# интерфейс игры) и кадр, который под него снимает видеокарта.
SCREENS = {
    'phone':  dict(logical=(844, 390), frame=(2164, 1000)),
    'tablet': dict(logical=(1280, 800), frame=(2400, 1500)),
    'pc':     dict(logical=(1280, 720), frame=(2560, 1440)),
}


def shots(screens=SCREENS, scenes=SCENES):
    for sname, scr in screens.items():
        w, h = scr['frame']
        for name, sc in scenes.items():
            yield dict(name=f'{name}_{sname}', w=w, h=h, seed=3, **sc)


# ── Ролики ───────────────────────────────────────────────────────────────────
# 3D-отрывки роликов: змейку ведёт автопилот, время идёт ровно 1/60 с на
# кадр. Снимаются крупнее (2560×1440) и уменьшаются до 1920×1080 при записи.
# startScore — сколько яблок уже съедено к началу отрывка (по длине змейки).

_GROW = path((2, 12), (2, 9), (6, 9), (6, 12), (10, 12), (10, 8))


def clip(name, body, apple, frames, seed, **kw):
    c = dict(name=name, w=2560, h=1440, fps=60, frames=frames, seed=seed,
             video=[1920, 1080], warm=20, startScore=len(body) - 5,
             **{k: v for k, v in pose(body, apple).items()
                if k not in ('hold', 'warm')})
    c.update(SUMMER)
    c.update(kw)
    return c


CLIPS = [
    clip('v_intro', _PLAY, (7, 3), 240, 5, cells=15, view='third'),
    clip('v_grow', _GROW, (10, 5), 240, 7, cells=15, view='top'),
    clip('v_views', _TURN, (4, 6), 300, 9, cells=15, view='third',
         views=[dict(at=100, view='first'), dict(at=200, view='top')]),
    clip('v_night', _PLAY, (7, 3), 210, 11, cells=15, view='third', tod=5),
    clip('v_spring', _PLAY, (7, 3), 85, 13, cells=15, view='third',
         season='spring'),
    clip('v_autumn', _TURN, (4, 6), 85, 15, cells=15, view='third',
         season='autumn'),
    clip('v_winter', _PLAY, (7, 3), 85, 17, cells=15, view='third',
         season='winter'),
    clip('v_skins', _TURN, (4, 6), 180, 19, cells=15, view='third', skin=3),
]
