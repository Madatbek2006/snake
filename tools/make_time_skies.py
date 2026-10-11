# ============================================================================
# НЕБО ВРЕМЕНИ СУТОК — панорамы 2048×1024 для классики
# ============================================================================
# Рассвет, день, закат, сумерки, ночь. Игра смешивает соседние по часам
# (lib/game/time_of_day.dart), поэтому у всех ОДИН горизонт и одно море облаков
# под островом — меняются свет и цвет, а не геометрия неба.
#
# Почему 2048 и numpy: панорама разворачивается в куб, и при грани 256 (прежнее
# небо 1024×512) звёзды и луна на экране телефона выходили квадратами. numpy
# есть в Python, встроенном в Blender, — им и запускается:
#
#   /Applications/Blender.app/Contents/Resources/5.2/python/bin/python3.13 \
#       tools/make_time_skies.py            → assets/sky/sky_<время>.png
#   … tools/make_time_skies.py night dusk   — только эти
import math
import os
import struct
import sys
import zlib

import numpy as np

W, H = 2048, 1024
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "sky")
ONLY = set(sys.argv[1:])

# Сетка направлений: u — долгота 0..1 (по кругу), v — 0 зенит … 1 надир.
U, V = np.meshgrid((np.arange(W) + 0.5) / W, (np.arange(H) + 0.5) / H)
LON = U * 2 * math.pi
LAT = (0.5 - V) * math.pi          # +π/2 зенит, 0 горизонт, −π/2 надир
DIR = np.stack([np.cos(LAT) * np.cos(LON), np.cos(LAT) * np.sin(LON), np.sin(LAT)], -1)


def hx(v):
    return np.array([(v >> 16) & 255, (v >> 8) & 255, v & 255], np.float32) / 255.0


def sdir(lon01, elev_deg):
    lo, la = lon01 * 2 * math.pi, math.radians(elev_deg)
    return np.array([math.cos(la) * math.cos(lo), math.cos(la) * math.sin(lo), math.sin(la)])


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = np.asarray(t)[..., None] if np.ndim(t) else t
    return a + (b - a) * t


# ── Шум, тайлящийся по долготе ───────────────────────────────────────────────
def value_noise(seed, cx, cy, u, v):
    """Тайлится и по долготе, и по второй оси: море облаков берёт v далеко за
    единицу (перспектива), и кламп по v тянул бы шум вертикальными полосами."""
    rnd = np.random.default_rng(seed)
    g = rnd.random((cy, cx), dtype=np.float32)
    x = (u % 1.0) * cx
    y = (v % 1.0) * cy
    xi = np.floor(x).astype(int)
    yi = np.floor(y).astype(int)
    fx, fy = x - xi, y - yi
    fx = fx * fx * (3 - 2 * fx)
    fy = fy * fy * (3 - 2 * fy)
    a = g[yi % cy, xi % cx]
    b = g[yi % cy, (xi + 1) % cx]
    c = g[(yi + 1) % cy, xi % cx]
    d = g[(yi + 1) % cy, (xi + 1) % cx]
    return (a + (b - a) * fx) + ((c + (d - c) * fx) - (a + (b - a) * fx)) * fy


def fbm(seed, u, v, base=(10, 5), octaves=5):
    s, amp, tot = 0.0, 1.0, 0.0
    for i in range(octaves):
        s = s + value_noise(seed + i * 17, base[0] * 2 ** i, base[1] * 2 ** i, u, v) * amp
        tot += amp
        amp *= 0.52
    return s / tot


# ── Небо ─────────────────────────────────────────────────────────────────────
def sky(name, *, zenith, mid, horizon, below, sun, sun_color, sun_size,
        glow_color, glow_power, cloud_lit, cloud_shadow, cloud_cover,
        sea_top, sea_bottom, stars=0.0, milky=0.0, moon=None, seed=5,
        low=None, glow_spread=0.9):
    if ONLY and name not in ONLY:
        return
    el = LAT                                  # высота над горизонтом, рад
    up = smooth(0.0, 1.0, el / (math.pi / 2))  # 0 горизонт … 1 зенит
    sdirv = sdir(*sun)
    cosang = np.clip(DIR @ sdirv, -1, 1)
    ang = np.arccos(cosang)                   # угол до светила

    # Градиент: горизонт → середина → зенит; ниже горизонта — дымка. Камера
    # классики видит неба всего градусов семь над горизонтом — [low] даёт
    # цвету смениться уже в этой полосе (закат: оранжевый → розовый).
    c = mix(mix(horizon, mid, smooth(0.0, 0.35, up)), zenith, smooth(0.25, 1.0, up))
    if low is not None:
        c = mix(c, low, smooth(0.0, 0.10, el) * (1 - smooth(0.12, 0.45, el)))
    c = np.where((el < 0)[..., None], mix(horizon, below, smooth(0.0, 0.35, -el / (math.pi / 2))), c)

    # Зарево к светилу: сильнее у горизонта и по азимуту солнца.
    near_h = np.exp(-np.abs(el) / 0.22)
    toward = np.exp(-ang / glow_spread)
    c = mix(c, glow_color, np.clip(glow_power * near_h * toward, 0, 1))

    # Облака: полоса над горизонтом, к горизонту сплющены (перспектива).
    band = smooth(0.02, 0.10, el) * (1 - smooth(0.55, 0.95, el))
    cv = np.clip(1 - el / (math.pi / 2), 0, 1) ** 2.2   # к горизонту — гуще
    n = fbm(seed, U * 1.0, cv * 1.0, base=(9, 4))
    den = smooth(1 - cloud_cover, 1 - cloud_cover + 0.22, n) * band
    # Освещённость облака — со стороны солнца: шум, сдвинутый к солнцу, ниже —
    # значит этот край «обращён к свету».
    du = np.sign(np.sin(sun[0] * 2 * math.pi - LON)) * 0.006
    n2 = fbm(seed, U + du, cv - 0.01, base=(9, 4))
    lit = np.clip((n - n2) * 9 + 0.5, 0, 1)
    rim = np.exp(-ang / 0.6)
    ccol = mix(cloud_shadow, cloud_lit, np.clip(lit * 0.8 + rim * 0.6, 0, 1))
    c = mix(c, ccol, den * 0.92)

    # Море облаков под островом — ПЛОСКОСТЬ ниже камеры: каждое направление
    # вниз проецируется на неё (расстояние 1/tg угла), и шум берётся в
    # координатах плоскости. Иначе (шум по долготе и «глубине») облака
    # тянулись лучами-потёками. Вдали — дымка горизонта, вблизи (почти под
    # ногами) слой редеет: под островом видно небо.
    dep = np.clip(-el, 1e-4, None)
    dist = np.clip(1.0 / np.tan(dep), 0.0, 400.0)
    PX, PY = dist * np.cos(LON), dist * np.sin(LON)
    L = 26.0                                   # период шума в единицах плоскости
    sn = fbm(seed + 99, PX / L, PY / L, base=(12, 12))
    sn2 = fbm(seed + 99, PX / L * 0.985, PY / L * 0.985, base=(12, 12))
    far = smooth(4.0, 22.0, dist)              # вдали — дымка (без ряби мелкого шума)
    near = smooth(0.7, 0.25, dist)             # под ногами — редеет
    sband = (el < 0) * (1 - far) * (1 - near)
    sden = smooth(0.47, 0.53, sn) * sband
    stop = np.clip((sn - sn2) * 22 + 0.62, 0, 1)
    scol = mix(sea_bottom, sea_top, stop)
    haze = (el < 0) * far * smooth(0.0, 0.02, dep) * (1 - smooth(0.25, 0.6, dep))
    c = mix(c, mix(sea_top, horizon, 0.5), haze * 0.55)
    c = mix(c, scol, sden)

    # Звёзды и Млечный Путь — до светил: луна их закрывает.
    if stars > 0:
        c = add_stars(c, el, stars, milky, seed)

    # Светило: диск и ореол.
    disk = smooth(sun_size, sun_size * 0.7, ang)
    halo = np.exp(-ang / (sun_size * 4.0)) * 0.55 + np.exp(-ang / (sun_size * 12.0)) * 0.18
    c = mix(c, sun_color, np.clip(disk + halo, 0, 1))

    if moon is not None:
        c = add_moon(c, *moon, seed=seed)

    write_png(name, c)


def add_stars(c, el, amount, milky, seed):
    rnd = np.random.default_rng(seed + 7)
    out = c.copy()
    vis = smooth(0.02, 0.25, el)                    # у горизонта тонут в дымке
    # Млечный Путь: полоса вдоль наклонного большого круга.
    axis = np.array([0.35, -0.55, 0.76])
    axis /= np.linalg.norm(axis)
    d = np.abs(DIR @ axis)
    mw = np.exp(-(d / 0.16) ** 2) * milky
    mwn = fbm(seed + 3, U * 2, V * 2, base=(24, 12), octaves=4)
    glow = mw * smooth(0.35, 0.8, mwn) * vis
    out = mix(out, np.array([0.55, 0.6, 0.85], np.float32), np.clip(glow * 0.35, 0, 1))
    # Звёзды: обычные + густая россыпь в полосе.
    count = int(9000 * amount)
    ys = rnd.integers(0, int(H * 0.5), count)
    xs = rnd.integers(0, W, count)
    extra = int(14000 * amount * milky)
    ex = rnd.integers(0, W, extra * 4)
    ey = rnd.integers(0, int(H * 0.5), extra * 4)
    keep = rnd.random(extra * 4) < mw[ey, ex]
    xs = np.concatenate([xs, ex[keep]])
    ys = np.concatenate([ys, ey[keep]])
    n = len(xs)
    br = rnd.random(n) ** 2.6                       # мало ярких, много тусклых
    tint = rnd.random(n)
    cols = np.where(tint[:, None] < 0.2, [0.75, 0.85, 1.0],
                    np.where(tint[:, None] > 0.88, [1.0, 0.86, 0.7], [1.0, 1.0, 1.0]))
    rad = 0.7 + br * 2.2
    for x, y, b, col, r in zip(xs, ys, br, cols, rad):
        k = b * vis[y, x]
        if k < 0.02:
            continue
        rr = int(math.ceil(r * 2))
        for oy in range(-rr, rr + 1):
            yy = y + oy
            if not 0 <= yy < H:
                continue
            for ox in range(-rr, rr + 1):
                f = math.exp(-(ox * ox + oy * oy) / (r * r * 0.5)) * k
                if f < 0.01:
                    continue
                xx = (x + ox) % W
                out[yy, xx] = out[yy, xx] + (np.array(col) - out[yy, xx]) * min(1.0, f)
        if b > 0.75:   # блик-крестик у самых ярких
            for s in range(2, 6):
                f = k * 0.5 * (1 - s / 6)
                for xx, yy in (((x + s) % W, y), ((x - s) % W, y), (x, y + s), (x, y - s)):
                    if 0 <= yy < H:
                        out[yy, xx] = out[yy, xx] + (1.0 - out[yy, xx]) * f
    return out


def add_moon(c, lon01, elev, size, seed):
    mdir = sdir(lon01, elev)
    ang = np.arccos(np.clip(DIR @ mdir, -1, 1))
    t = ang / size
    # Низкая луна садится в дымку над морем облаков, а не рисуется поверх.
    disk = smooth(1.0, 0.92, t) * smooth(-0.03, 0.012, LAT)
    # Кратеры — мягкие пятна шума по диску; край чуть темнее.
    cr = fbm(seed + 11, U * 40, V * 20, base=(6, 6), octaves=3)
    shade = 0.9 - 0.16 * smooth(0.5, 0.75, cr) - 0.08 * smooth(0.6, 1.0, t)
    mcol = np.stack([shade * 0.96, shade * 0.97, shade * 1.0], -1)
    halo = np.exp(-(t - 1).clip(0) / 1.6) * 0.55 + np.exp(-(t - 1).clip(0) / 7.0) * 0.28
    glow = np.array([0.62, 0.7, 0.92], np.float32)
    # Ореол и ПОД краем диска: иначе на сглаженной кромке диск смешивался
    # с голым небом, и луну обводило тёмное кольцо.
    out = mix(c, glow, np.clip(halo, 0, 1))
    # Лунная дорожка: под луной по морю облаков — светлая полоса, к нам шире
    # и слабее (как блик на воде).
    dlon = np.angle(np.exp(1j * (LON - lon01 * 2 * math.pi)))
    dep = np.clip(-LAT, 0, None)
    width = 0.012 + dep * 0.35
    path = (LAT < 0) * np.exp(-np.abs(dlon) / width) * np.exp(-dep / 0.12)
    out = mix(out, np.array([0.78, 0.85, 1.0], np.float32), np.clip(path * 0.55, 0, 1))
    return mix(out, mcol, disk)


def write_png(name, c):
    img = (np.clip(c, 0, 1) * 255 + 0.5).astype(np.uint8)
    raw = b"".join(b"\x00" + img[y].tobytes() for y in range(H))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xFFFFFFFF)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", W, H, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, f"{name}.png"), "wb") as f:
        f.write(png)
    print(f"[sky] {name}.png")


# ── Пять времён суток ────────────────────────────────────────────────────────
# Солнце встаёт на востоке (долгота 0.12) и садится на западе (0.62) — за
# спиной камеры классики в начале партии оно не стоит: смотрим на закат.
sky("sky_dawn", zenith=hx(0x3A4FA8), mid=hx(0x8C86D8), horizon=hx(0xFFB894),
    below=hx(0xE9B3C6), sun=(0.12, 3.0), sun_color=hx(0xFFE9B0), sun_size=0.045,
    glow_color=hx(0xFFC98E), glow_power=0.9,
    cloud_lit=hx(0xFFD3C2), cloud_shadow=hx(0x9C8CC9), cloud_cover=0.36,
    sea_top=hx(0xFFE0D6), sea_bottom=hx(0xB59ACB), seed=21)

sky("sky_day", zenith=hx(0x2F8FF0), mid=hx(0x5DB4FF), horizon=hx(0xCDEBFF),
    below=hx(0xA9D6FA), sun=(0.30, 58.0), sun_color=hx(0xFFFBEA), sun_size=0.035,
    glow_color=hx(0xFFFFFF), glow_power=0.15,
    cloud_lit=hx(0xFFFFFF), cloud_shadow=hx(0xC3D8F2), cloud_cover=0.34,
    sea_top=hx(0xFFFFFF), sea_bottom=hx(0xB9D9F7), seed=77)

sky("sky_sunset", zenith=hx(0x2A2E78), mid=hx(0xB4508E), horizon=hx(0xFF8B3D),
    below=hx(0xC85A6E), sun=(0.62, 2.0), sun_color=hx(0xFFE08A), sun_size=0.06,
    glow_color=hx(0xFFA040), glow_power=0.95, glow_spread=0.45,
    low=hx(0xF2648E),
    cloud_lit=hx(0xFFB46A), cloud_shadow=hx(0x6E3C7C), cloud_cover=0.40,
    sea_top=hx(0xFFAE7E), sea_bottom=hx(0x7E4A86), seed=33)

sky("sky_dusk", zenith=hx(0x111A48), mid=hx(0x37357F), horizon=hx(0xD9788F),
    below=hx(0x4E3F7C), sun=(0.64, -6.0), sun_color=hx(0xFF9D7A), sun_size=0.05,
    glow_color=hx(0xF08A8C), glow_power=0.75,
    cloud_lit=hx(0xC98AA8), cloud_shadow=hx(0x2E2A5E), cloud_cover=0.30,
    sea_top=hx(0x7A6AA8), sea_bottom=hx(0x251F4E), stars=0.45, milky=0.0, seed=44)

sky("sky_night", zenith=hx(0x050A24), mid=hx(0x0E1B4A), horizon=hx(0x2A3D7C),
    below=hx(0x16224E), sun=(0.30, -40.0), sun_color=hx(0x000000), sun_size=0.001,
    glow_color=hx(0x3A5AA8), glow_power=0.35,
    cloud_lit=hx(0x8EA2D8), cloud_shadow=hx(0x1A2550), cloud_cover=0.24,
    sea_top=hx(0x4A5F9E), sea_bottom=hx(0x10183F), stars=1.0, milky=1.0,
    moon=(0.52, 1.8, 0.045), seed=55)
